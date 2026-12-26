#' @title Recursive Forecast Learner
#'
#' @description
#' A [Forecaster] for iterative one-step-ahead forecasting:
#' a single learner is fitted to predict the next step,
#' then applied recursively, feeding each prediction back into the features of the next step.
#'
#' [recursive_forecaster()] is a shortcut to construct it.
#' See [Forecaster] for how to compute features from the history of each series, which rows get fitted values,
#' and how to use target transformations.
#'
#' @section Rows to forecast:
#' Each prediction needs the predictions of the steps before it.
#' Steps between the last observation and a row to forecast that are missing from the task are filled in,
#' which is only possible if the task has no features apart from the order and key columns.
#'
#' @section Prediction uncertainty:
#' Only the point forecast is fed back between steps, so `se`/`distr` uncertainty does not accumulate across horizons
#' and intervals are too narrow for `h > 1`.
#' For calibrated multi-step intervals, prefer [DirectForecaster].
#'
#' @section Validation and internal tuning:
#' If `learner` has the `"validation"` property, the forecaster supports validation and internal tuning as well,
#' e.g. early stopping.
#' Configure it with [mlr3::set_validate()], see [set_validate.Forecaster()].
#'
#' Internal tuning currently does not work for a forecaster inside a graph, e.g. in `ppl("targettrafo")`,
#' because of a bug in \CRANpkg{paradox}, see <https://github.com/mlr-org/paradox/issues/434>.
#'
#' @template param_forecaster
#' @include Forecaster.R
#'
#' @export
#' @examplesIf mlr3misc::require_namespaces("rpart", quietly = TRUE)
#' library(mlr3pipelines)
#'
#' task = tsk("airpassengers")
#' split = partition(task, ratio = 0.8)
#'
#' graph = po("fcst.lags", lags = 1:3) %>>%
#'   po("fcst.rolling", window_sizes = 6L) %>>%
#'   lrn("regr.rpart")
#' flrn = RecursiveForecaster$new(graph)
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
#'
#' # the fitted learner
#' flrn$learner_model
RecursiveForecaster = R6Class(
  "RecursiveForecaster",
  inherit = Forecaster,
  public = list(
    #' @description
    #' Creates a new instance of this [R6][R6::R6Class] class.
    initialize = function(learner, id = NULL) {
      super$initialize(
        learner = learner,
        id = id,
        suffix = "recursive",
        man = "mlr3forecast::RecursiveForecaster"
      )
    }
  ),

  active = list(
    #' @field parallel_predict (`logical(1)`)\cr
    #' Always `FALSE`, because each step needs the predictions of the steps before it.
    parallel_predict = function(rhs) {
      if (!missing(rhs) && assert_flag(rhs)) {
        error_input(
          "Learner '%s' does not support parallel prediction, because each step needs the predictions of the steps before it.",
          self$id
        )
      }
      FALSE
    },

    #' @field validate (`numeric(1)` | `"predefined"` | `"test"` | `NULL`)\cr
    #' How to construct the internal validation data, see [mlr3::Learner].
    #' Configure it with [mlr3::set_validate()], which also routes the validation data to `learner`.
    #' Can only be set if `learner` supports validation.
    validate = function(rhs) {
      if (!missing(rhs)) {
        if ("validation" %nin% self$properties) {
          error_config("Learner '%s' does not support validation.", self$id)
        }
        private$.validate = assert_validate(rhs)
      }
      private$.validate
    },

    #' @field internal_valid_scores (named `list()` | `NULL`)\cr
    #' The internal validation scores of `learner`, `NULL` if there are none.
    #' Read-only.
    internal_valid_scores = function(rhs) {
      assert_ro_binding(rhs)
      self$state$internal_valid_scores
    },

    #' @field internal_tuned_values (named `list()` | `NULL`)\cr
    #' The internally tuned hyperparameter values of `learner`, `NULL` if there are none.
    #' Read-only.
    internal_tuned_values = function(rhs) {
      assert_ro_binding(rhs)
      self$state$internal_tuned_values
    }
  ),

  private = list(
    .validate = NULL,

    .fit = function(task) {
      list(private$.train_learner(task))
    },

    .forecast = function(frame, meta) {
      index = fcst_frame_index(frame, meta)
      padding = fcst_padding(frame, index, meta)
      if (!is.null(padding)) {
        exogenous = setdiff(meta$features, c(meta$key, meta$order))
        if (length(exogenous) > 0L) {
          error_input(
            "Cannot forecast across %i step(s) that are missing between the known observations and the rows to predict, because these steps need values for the feature(s) %s. Add rows for them to the task.",
            nrow(padding),
            str_collapse(exogenous, quote = "'")
          )
        }
        frame = rbindlist(list(frame, padding), use.names = TRUE, fill = TRUE)
        index = fcst_frame_index(frame, meta)
      }

      task = fcst_frame_task(frame, meta)
      known = which(index$known)
      unknown = which(!index$known)
      h = index$h[unknown]
      # step s of a series depends only on its history and earlier steps, so the series are predicted jointly per step
      preds = map(seq_len(max(h)), function(s) {
        ids = unknown[h == s]
        prediction = private$.predict_rows(task, ids, history = c(known, unknown[h < s]))
        # the frame belongs to this call, so writing the predictions into it by reference updates the task
        set(frame, i = ids, j = meta$target, value = prediction$response[match(ids, prediction$row_ids)])
        requested = ids[!is.na(index$req[ids])]
        if (length(requested) > 0L) renumber_prediction(prediction$filter(requested), index$req)
      })
      discard(preds, is.null)
    },

    .extract_internal_valid_scores = function() {
      self$model$learners[[1L]]$internal_valid_scores
    },

    .extract_internal_tuned_values = function() {
      self$model$learners[[1L]]$internal_tuned_values
    }
  )
)
