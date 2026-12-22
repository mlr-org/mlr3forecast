#' @title Recursive Forecast Learner
#'
#' @description
#' A [Forecaster] for iterative one-step-ahead forecasting:
#' a single learner is fitted to predict the next step,
#' then applied recursively, feeding each prediction back into the features of the next step.
#'
#' This is the learner inside [mlr_pipeops_fcst.recursive], which is how it is usually used,
#' e.g. via [recursive_forecaster()].
#' The learner is fitted on features derived from the history of each series,
#' described by the PipeOps in front of that PipeOp, e.g. [mlr_pipeops_fcst.lags].
#' See [Forecaster] for where preprocessing goes, which rows get fitted values, and how to use target transformations.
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
#' Configure it with [mlr3::set_validate()] on the graph learner the forecaster is part of,
#' or with [set_validate.Forecaster()] on the forecaster itself.
#'
#' Internal tuning currently does not work for a graph learner inside another graph learner,
#' which is a limitation of \CRANpkg{mlr3pipelines}.
#' This affects two setups:
#'
#' * The graph learner of the forecaster is placed in another graph, e.g. in `ppl("targettrafo")`.
#'   Combine the graphs instead, i.e., pass the graph of the forecaster and not the graph learner, see [Forecaster].
#' * `learner` is a graph, e.g. to preprocess the features of the history.
#'   Use the forecaster without a graph around it instead and set its features directly.
#'   The parameters of the features are then not part of the parameter set and cannot be tuned.
#'
#' ```r
#' flrn = RecursiveForecaster$new(po("scale") %>>% lrn("regr.xgboost"))
#' flrn$features = list(po("fcst.lags", lags = 1:12))
#' ```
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
#' # the forecaster is the learner of po("fcst.recursive")
#' graph = po("fcst.lags", lags = 1:3) %>>%
#'   po("fcst.rolling", window_sizes = 6L) %>>%
#'   po("fcst.recursive", learner = lrn("regr.rpart"))
#' graph$pipeops$fcst.recursive$learner
#'
#' flrn = as_learner(graph)
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
RecursiveForecaster = R6Class(
  "RecursiveForecaster",
  inherit = Forecaster,
  public = list(
    #' @description
    #' Creates a new instance of this [R6][R6::R6Class] class.
    initialize = function(learner, id = NULL, predict_type = NULL) {
      super$initialize(
        learner = learner,
        id = id,
        suffix = "recursive",
        predict_type = predict_type,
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

    .fit = function(feat, index) {
      train_ids = fcst_train_rows(feat$task, feat$cols, which(index$fitted))
      valid_ids = fcst_complete_rows(feat$task, feat$cols, which(!index$fitted))
      task = fcst_learner_task(feat, index, c(train_ids, valid_ids))
      if (length(valid_ids) > 0L) {
        task$internal_valid_task = valid_ids
      }
      learner = private$.learner
      learner$train(task)
      list(learner$state)
    },

    .forecast = function(frame, task, index, meta) {
      unknown = which(!index$known)
      h = index$h[unknown]
      # the features only need the known rows within their lookback before the first row to forecast of a series
      first = rep.int(Inf, max(index$series))
      first[frev(index$series[unknown])] = frev(index$step[unknown])
      known = which(index$known & index$step >= first[index$series] - fcst_lookback(self$model$features))

      # step s of a series depends only on its history and earlier steps, so the series are predicted jointly per step
      preds = map(seq_len(max(h)), function(s) {
        ids = unknown[h == s]
        feat = private$.featurize(task, c(known, unknown[h <= s]))
        prediction = private$.predict_rows(feat, index, ids)
        # the frame belongs to this call, so writing the predictions into it by reference updates the task
        set(frame, i = ids, j = meta$target, value = prediction$response[match(ids, prediction$row_ids)])
        requested = ids[!is.na(index$req[ids])]
        if (length(requested) > 0L) prediction$filter(requested)
      })
      discard(preds, is.null)
    },

    .padding_steps = function(h) {
      seq_len(max(h))
    },

    .assert_padding = function(padding, meta) {
      exogenous = setdiff(meta$features, c(meta$key, meta$order))
      if (length(exogenous) > 0L) {
        error_input(
          "Cannot forecast across %i step(s) that are missing between the known observations and the rows to predict, because these steps need values for the feature(s) %s. Add rows for them to the task.",
          nrow(padding),
          str_collapse(exogenous, quote = "'")
        )
      }
    },

    .extract_internal_valid_scores = function() {
      self$model$learners[[1L]]$internal_valid_scores
    },

    .extract_internal_tuned_values = function() {
      self$model$learners[[1L]]$internal_tuned_values
    }
  )
)
