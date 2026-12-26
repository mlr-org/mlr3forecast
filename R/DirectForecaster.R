#' @title Direct Multi-Step Forecast Learner
#'
#' @description
#' A [Forecaster] that fits a separate learner for each forecast horizon.
#' Unlike [RecursiveForecaster], predictions do not feed back into subsequent steps (no error accumulation).
#'
#' The learner for horizon `h` is fitted to predict the target from the features of the history `h` steps earlier,
#' i.e., on a task with `task$horizon = h`, see [TaskFcst].
#' For example, lags `1:3` are the lags `h:(h + 2)` of the target of the learner for horizon `h`,
#' so at predict time only observed values are needed.
#' All other features, e.g. date features, are those of the row to predict.
#'
#' [direct_forecaster()] is a shortcut to construct it.
#' See [Forecaster] for how to compute features from the history of each series, and how to use target transformations.
#'
#' @section Rows to predict:
#' Rows that follow the last observation of their series are predicted by the learner for their horizon,
#' so they must lie within the trained `horizons`.
#' Rows the learners were fitted on get the fitted values of the learner for the smallest horizon.
#'
#' @section Fitted learners:
#' `$learner` is the untrained learner shared by all horizons.
#' The model stores one fitted learner per horizon, named `h1`, `h2`, etc.,
#' and `$learner_model`, `$native_model`, `$importance()`, `$selected_features()`, and `$oob_error()`
#' return one result for each.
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
#' graph = po("fcst.lags", lags = 1:3) %>>%
#'   po("fcst.rolling", window_sizes = 6L) %>>%
#'   lrn("regr.rpart")
#' flrn = DirectForecaster$new(graph, horizons = length(split$test))
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
#'
#' # the learner fitted for the first horizon
#' flrn$learner_model$h1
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
    initialize = function(learner, horizons, id = NULL) {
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
        id = id,
        suffix = "direct",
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
    },

    #' @field hash (`character(1)`)\cr
    #' Hash (unique identifier) for this object.
    #' Read-only.
    hash = function(rhs) {
      assert_ro_binding(rhs)
      calculate_hash(super$hash, private$.horizons)
    },

    #' @field phash (`character(1)`)\cr
    #' Hash (unique identifier) for this partial object, excluding the hyperparameter values.
    #' Read-only.
    phash = function(rhs) {
      assert_ro_binding(rhs)
      calculate_hash(super$phash, private$.horizons)
    }
  ),

  private = list(
    .horizons = NULL,

    .fit = function(task) {
      horizons = private$.horizons
      states = map(horizons, function(h) {
        task$horizon = h
        withCallingHandlers(private$.train_learner(task), Mlr3WarningFcstDroppedSeries = function(w) {
          # the largest horizon drops every series that a smaller one drops
          if (h < max(horizons)) {
            invokeRestart("muffleWarning")
          }
        })
      })
      set_names(states, paste0("h", horizons))
    },

    .forecast = function(frame, meta) {
      index = fcst_frame_index(frame, meta)
      horizons = private$.horizons
      ids = which(!index$known)
      h = index$h[ids]
      if (any(h > max(horizons))) {
        error_input(
          "%i row(s) to predict are beyond the trained horizon (max %i steps).",
          sum(h > max(horizons)),
          max(horizons)
        )
      }
      if (any(h %nin% horizons)) {
        error_input(
          "The rows to predict require step(s) %s which were not trained (horizons: %s).",
          str_collapse(sort(setdiff(h, horizons))),
          str_collapse(horizons)
        )
      }

      task = fcst_frame_task(frame, meta)
      known = which(index$known)
      map(sort(unique(h)), function(s) {
        prediction = private$.predict_rows(task, ids[h == s], history = known, horizon = s, i = match(s, horizons))
        renumber_prediction(prediction, index$req)
      })
    },

    .fitted_horizon = function() {
      # the horizons are sorted
      private$.horizons[[1L]]
    }
  )
)
