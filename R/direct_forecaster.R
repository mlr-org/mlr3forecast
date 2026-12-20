#' @title Create a Direct Forecast Learner
#'
#' @description
#' Creates a forecaster that trains a separate regression model per forecast horizon,
#' so predictions never feed back into one another (no error accumulation).
#' The same hyperparameters are used for every horizon.
#' For the recursive strategy (a single iterated model) see [recursive_forecaster()].
#'
#' This is a shortcut for the graph
#' `po("fcst.lags", lags = lags) %>>% po("fcst.direct", learner = learner, horizons = horizons)`
#' converted to a learner.
#' Build the graph yourself to use other features of the history, e.g. [mlr_pipeops_fcst.rolling],
#' see [mlr_pipeops_fcst.direct].
#'
#' @inheritParams recursive_forecaster
#' @param horizons (`integer()`)\cr
#'   Either a single integer `H` (expanded to `1:H`) or an integer vector of specific horizons.
#'   One learner is fitted per horizon.
#' @return [mlr3pipelines::GraphLearner].
#' @export
#' @examplesIf mlr3misc::require_namespaces("rpart", quietly = TRUE)
#' task = tsk("airpassengers")
#' split = partition(task, ratio = 0.8)
#'
#' flrn = direct_forecaster(lrn("regr.rpart"), lags = 1:3, horizons = length(split$test))
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
direct_forecaster = function(learner, lags = NULL, horizons, id = NULL) {
  fcst_graph_learner(PipeOpFcstDirect$new(learner, horizons = horizons), lags, id)
}
