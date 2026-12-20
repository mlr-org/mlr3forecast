#' @title Direct Multi-Step Forecast Learner
#'
#' @description
#' A [Forecaster] that fits a separate learner for each forecast horizon.
#' Unlike [RecursiveForecaster], predictions do not feed back into subsequent steps (no error accumulation).
#'
#' The features that `features` derives from the history of each series, e.g. lags of the target via `lags`,
#' describe the series up to the forecast origin.
#' The learner for horizon `h` is fitted to predict the target `h` steps after the origin from these features.
#' For example, lags `1:3` are the lags `h:(h + 2)` of the target of the learner for horizon `h`,
#' so at predict time only observed values are needed.
#' All other features, e.g. those created in the graph of `learner`, are those of the row to predict.
#' See [Forecaster] for how `features` and `learner` work together and how to use target transformations.
#'
#' @section Rows to predict:
#' Rows that follow the last observation of their series are predicted by the learner for their horizon,
#' so they must lie within the trained `horizons`.
#' Rows the learners were fitted on get the fitted values of the learner for the smallest horizon.
#'
#' @section Fitted learners:
#' `$learner` is the untrained learner shared by all horizons.
#' The model stores one fitted learner per horizon, named `h1`, `h2`, etc.,
#' and `$native_model`, `$importance()`, `$selected_features()`, and `$oob_error()` return one result for each.
#' Since these do not match what mlr3 expects of the corresponding properties,
#' the forecaster does not have them and supports neither validation nor internal tuning.
#'
#' @template param_forecaster
#' @include Forecaster.R
#'
#' @export
#' @examplesIf mlr3misc::require_namespaces("rpart", quietly = TRUE)
#' \donttest{
#' library(mlr3pipelines)
#'
#' task = tsk("airpassengers")
#' split = partition(task, ratio = 0.8)
#'
#' # one model per horizon
#' flrn = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = length(split$test))
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
#'
#' # lag and rolling features
#' features = po("fcst.lags", lags = 1:3) %>>% po("fcst.rolling", window_sizes = 6L)
#' flrn = DirectForecaster$new(lrn("regr.rpart"), horizons = length(split$test), features = features)
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
#' }
DirectForecaster = R6Class(
  "DirectForecaster",
  inherit = Forecaster,
  public = list(
    #' @description
    #' Creates a new instance of this [R6][R6::R6Class] class.
    #' @param horizons (`integer()`)\cr
    #'   Either a single integer `H` (expanded to `1:H`) or an integer vector of specific horizons.
    #'   One learner is fitted per horizon.
    initialize = function(
      learner,
      lags = NULL,
      horizons,
      features = NULL,
      id = NULL,
      param_vals = list(),
      predict_type = NULL
    ) {
      horizons = assert_integerish(
        horizons,
        lower = 1L,
        any.missing = FALSE,
        min.len = 1L,
        unique = TRUE,
        coerce = TRUE
      )
      private$.horizons = if (length(horizons) == 1L) seq_len(horizons) else sort(horizons)

      super$initialize(
        learner = learner,
        features = features,
        lags = lags,
        id = id,
        suffix = "direct",
        param_vals = param_vals,
        predict_type = predict_type,
        # one learner per horizon: validation and internal tuning have no single delegate, and importance(),
        # selected_features(), and oob_error() return one result per horizon instead of the single value the
        # mlr3 property contract promises
        exclude_properties = c("importance", "internal_tuning", "oob_error", "selected_features", "validation"),
        man = "mlr3forecast::DirectForecaster"
      )
    },

    #' @description
    #' Printer.
    #' @param ... (ignored).
    print = function(...) {
      super$print()
      cat_cli(cli::cli_li("Horizons: {self$horizons}"))
    }
  ),

  active = list(
    #' @field horizons (`integer()`)\cr
    #' The horizons a learner is fitted for.
    #' Read-only.
    horizons = function(rhs) {
      assert_ro_binding(rhs)
      private$.horizons
    }
  ),

  private = list(
    .horizons = NULL,

    .extra_hash = function() {
      private$.horizons
    },

    .fit = function(feat, index) {
      horizons = private$.horizons
      learner = private$.learner
      ids = which(index$fitted)
      feat = fcst_add_hist(feat)
      states = map(horizons, function(h) {
        task = fcst_learner_task(feat, index, ids, shift = h - 1L)
        # the largest horizon drops every series that a smaller one drops
        task$filter(fcst_train_rows(task, feat$cols, warn = h == max(horizons)))
        learner$train(task)
        learner$state
      })
      set_names(states, paste0("h", horizons))
    },

    .forecast = function(frame, task, index, meta) {
      horizons = private$.horizons
      ids = which(!index$known & !is.na(index$req))
      h = index$h[ids]
      if (any(h > max(horizons))) {
        error_input(
          "%i row(s) to predict are beyond the trained horizon (max %i steps).",
          sum(h > max(horizons)),
          max(horizons)
        )
      }
      i = match(h, horizons)
      if (anyNA(i)) {
        error_input(
          "The rows to predict require step(s) %s which were not trained (horizons: %s).",
          str_collapse(sort(unique(h[is.na(i)]))),
          str_collapse(horizons)
        )
      }

      # the history features of every horizon are those of the first step after the last known observation
      feat = fcst_add_hist(private$.featurize(task, seq_row(index)))
      unname(imap(split(ids, i), function(ids, i) {
        i = as.integer(i)
        private$.predict_rows(feat, index, ids, i, shift = horizons[[i]] - 1L)
      }))
    },

    .fitted_learner = function() {
      # the horizons are sorted
      list(i = 1L, shift = private$.horizons[[1L]] - 1L)
    },

    .padding_steps = function(h) {
      1L
    }
  )
)
