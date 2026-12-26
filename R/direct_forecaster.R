#' @title Create a Direct Forecast Learner
#'
#' @description
#' Creates a [DirectForecaster], which trains a separate regression model per forecast horizon,
#' so predictions never feed back into one another (no error accumulation).
#' The same hyperparameters are used for every horizon.
#' For the recursive strategy (a single iterated model) see [recursive_forecaster()].
#'
#' `lags` is a shortcut that puts [`po("fcst.lags", lags = lags)`][mlr_pipeops_fcst.lags] in front of `learner`.
#' For other features of the history, e.g. [mlr_pipeops_fcst.rolling], pass a graph that computes them,
#' see [Forecaster].
#'
#' @inheritParams recursive_forecaster
#' @param horizons (`integer()`)\cr
#'   Either a single integer `H` (expanded to `1:H`) or an integer vector of specific horizons.
#'   One learner is fitted per horizon.
#' @return [DirectForecaster].
#' @export
#' @examplesIf mlr3misc::require_namespaces("rpart", quietly = TRUE)
#' task = tsk("airpassengers")
#' split = partition(task, ratio = 0.8)
#'
#' flrn = direct_forecaster(lrn("regr.rpart"), lags = 1:3, horizons = length(split$test))
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
direct_forecaster = function(learner, lags = NULL, horizons, id = NULL) {
  id = id %??% paste0(as_learner(learner)$id, ".direct")
  DirectForecaster$new(add_lags(learner, lags), horizons = horizons, id = id)
}
