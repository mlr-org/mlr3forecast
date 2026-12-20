#' @title Create a Recursive Forecast Learner
#'
#' @description
#' Function to create a [RecursiveForecaster] object.
#' This is the recommended way to construct a recursive forecaster.
#' It is a thin wrapper around `RecursiveForecaster$new()`.
#'
#' A recursive forecaster trains a single regression model and forecasts iteratively one step ahead,
#' feeding each prediction back into the features of the next step, e.g. the lags of the target.
#' For the direct strategy (one model per horizon) see [direct_forecaster()].
#'
#' @template param_forecaster
#' @return [RecursiveForecaster].
#' @export
#' @examplesIf mlr3misc::require_namespaces("rpart", quietly = TRUE)
#' library(mlr3pipelines)
#'
#' task = tsk("airpassengers")
#' split = partition(task, ratio = 0.8)
#'
#' # wrap a regression learner with lag features
#' flrn = recursive_forecaster(lrn("regr.rpart"), lags = 1:3)
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
#'
#' # lag and rolling features
#' features = po("fcst.lags", lags = 1:3) %>>% po("fcst.rolling", window_sizes = 6L)
#' flrn = recursive_forecaster(lrn("regr.rpart"), features = features)
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
recursive_forecaster = function(
  learner,
  lags = NULL,
  features = NULL,
  id = NULL,
  param_vals = list(),
  predict_type = NULL
) {
  RecursiveForecaster$new(
    learner = learner,
    lags = lags,
    features = features,
    id = id,
    param_vals = param_vals,
    predict_type = predict_type
  )
}
