#' @title Create a Recursive Forecast Learner
#'
#' @description
#' Creates a forecaster that trains a single regression model and forecasts iteratively one step ahead,
#' feeding each prediction back into the features of the next step, e.g. the lags of the target.
#' For the direct strategy (one model per horizon) see [direct_forecaster()].
#'
#' This is a shortcut for the graph `po("fcst.lags", lags = lags) %>>% po("fcst.recursive", learner = learner)`
#' converted to a learner.
#' Build the graph yourself to use other features of the history, e.g. [mlr_pipeops_fcst.rolling],
#' see [mlr_pipeops_fcst.recursive].
#'
#' @param learner ([mlr3::Learner] | [mlr3pipelines::Graph] | [mlr3pipelines::PipeOp])\cr
#'   The regression learner to fit, or a graph ending in one.
#' @param lags (`integer()` | `NULL`)\cr
#'   Lags of the target to use as features.
#'   `NULL` for a forecaster without features of the history,
#'   which only makes sense if the task has other features or `learner` needs none.
#' @param id (`character(1)` | `NULL`)\cr
#'   Identifier of the graph learner.
#'   Defaults to the id of the learner with the forecasting strategy as suffix, e.g. `"regr.rpart.recursive"`.
#' @return [mlr3pipelines::GraphLearner].
#' @export
#' @examplesIf mlr3misc::require_namespaces("rpart", quietly = TRUE)
#' task = tsk("airpassengers")
#' split = partition(task, ratio = 0.8)
#'
#' flrn = recursive_forecaster(lrn("regr.rpart"), lags = 1:3)
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
recursive_forecaster = function(learner, lags, id = NULL) {
  fcst_graph_learner(PipeOpFcstRecursive$new(learner), lags, id)
}

# the graph learner of a forecaster PipeOp, with lags in front of it
fcst_graph_learner = function(pipeop, lags, id) {
  graph = as_graph(pipeop, clone = FALSE)
  if (!is.null(lags)) {
    lags = assert_integerish(lags, lower = 1L, any.missing = FALSE, min.len = 1L, unique = TRUE, coerce = TRUE)
    graph = PipeOpFcstLags$new(param_vals = list(lags = lags)) %>>% graph
  }
  GraphLearner$new(graph, id = id %??% pipeop$learner$id, clone_graph = FALSE)
}
