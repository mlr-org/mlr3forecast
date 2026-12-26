#' @title Create a Recursive Forecast Learner
#'
#' @description
#' Creates a [RecursiveForecaster], which trains a single regression model and forecasts iteratively one step ahead,
#' feeding each prediction back into the features of the next step, e.g. the lags of the target.
#' For the direct strategy (one model per horizon) see [direct_forecaster()].
#'
#' `lags` is a shortcut that puts [`po("fcst.lags", lags = lags)`][mlr_pipeops_fcst.lags] in front of `learner`.
#' For other features of the history, e.g. [mlr_pipeops_fcst.rolling], pass a graph that computes them,
#' see [Forecaster].
#'
#' @param learner ([mlr3::Learner] | [mlr3pipelines::Graph] | [mlr3pipelines::PipeOp])\cr
#'   The regression learner to fit, or a graph ending in one.
#' @param lags (`integer()` | `NULL`)\cr
#'   Lags of the target to use as features, in addition to those `learner` computes itself.
#'   Default is `NULL`, for no additional lags.
#' @param id (`character(1)` | `NULL`)\cr
#'   Identifier for the new instance.
#'   Defaults to the id of `learner` with the forecasting strategy as suffix, e.g. `"regr.rpart.recursive"`.
#' @return [RecursiveForecaster].
#' @export
#' @examplesIf mlr3misc::require_namespaces("rpart", quietly = TRUE)
#' library(mlr3pipelines)
#'
#' task = tsk("airpassengers")
#' split = partition(task, ratio = 0.8)
#'
#' flrn = recursive_forecaster(lrn("regr.rpart"), lags = 1:3)
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
#'
#' # other features of the history
#' graph = po("fcst.lags", lags = 1:3) %>>%
#'   po("fcst.rolling", window_sizes = 6L) %>>%
#'   lrn("regr.rpart")
#' flrn = recursive_forecaster(graph)
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
recursive_forecaster = function(learner, lags = NULL, id = NULL) {
  RecursiveForecaster$new(add_lags(learner, lags), id = id %??% paste0(as_learner(learner)$id, ".recursive"))
}

# puts po("fcst.lags") in front of a learner or graph
add_lags = function(learner, lags) {
  if (is.null(lags)) {
    return(learner)
  }
  if ("fcst.lags" %chin% map_chr(history_pipeops(as_learner(learner)), "id")) {
    error_input("`learner` already contains po(\"fcst.lags\"). Set the lags there instead of in `lags`.")
  }
  po("fcst.lags", lags = lags) %>>% learner
}
