#' @title Create a Direct Forecast Learner
#'
#' @description
#' Function to create a [DirectForecaster] object.
#' This is the recommended way to construct a direct forecaster.
#' It is a thin wrapper around `DirectForecaster$new()`.
#'
#' A direct forecaster trains a separate regression model per forecast horizon,
#' so predictions never feed back into one another (no error accumulation).
#' The same hyperparameters are used for every horizon.
#' For the recursive strategy (a single iterated model) see [recursive_forecaster()].
#'
#' @template param_forecaster
#' @param horizons (`integer()`)\cr
#'   Either a single integer `H` (expanded to `1:H`) or an integer vector of specific horizons.
#'   One learner is fitted per horizon.
#' @return [DirectForecaster].
#' @export
#' @examplesIf mlr3misc::require_namespaces("rpart", quietly = TRUE)
#' library(mlr3pipelines)
#'
#' task = tsk("airpassengers")
#' split = partition(task, ratio = 0.8)
#'
#' # one model per horizon
#' flrn = direct_forecaster(lrn("regr.rpart"), lags = 1:3, horizons = length(split$test))
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
#'
#' # lag and rolling features
#' features = po("fcst.lags", lags = 1:3) %>>% po("fcst.rolling", window_sizes = 6L)
#' flrn = direct_forecaster(lrn("regr.rpart"), horizons = length(split$test), features = features)
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
direct_forecaster = function(
  learner,
  lags = NULL,
  horizons,
  features = NULL,
  id = NULL,
  param_vals = list(),
  predict_type = NULL
) {
  DirectForecaster$new(
    learner = learner,
    lags = lags,
    horizons = horizons,
    features = features,
    id = id,
    param_vals = param_vals,
    predict_type = predict_type
  )
}
