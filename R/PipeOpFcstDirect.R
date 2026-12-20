#' @title Fit a Direct Forecaster
#' @name mlr_pipeops_fcst.direct
#'
#' @description
#' Fits a [DirectForecaster] on the features of the history described by the PipeOps in front of it,
#' e.g. [mlr_pipeops_fcst.lags] and [mlr_pipeops_fcst.rolling]:
#' a separate learner is fitted for each forecast horizon, so predictions never feed back into one another.
#'
#' A graph that ends in this PipeOp is a forecaster once it is converted with [mlr3::as_learner()].
#' [direct_forecaster()] builds such a learner from a learner and lags.
#' See [Forecaster] for where preprocessing goes, which rows get fitted values, and how to use target transformations.
#'
#' @inheritSection PipeOpFcstModel Input and output channels
#' @inheritSection PipeOpFcstModel Parameters
#'
#' @include PipeOpFcstModel.R DirectForecaster.R
#' @export
#' @examplesIf mlr3misc::require_namespaces("rpart", quietly = TRUE)
#' \donttest{
#' library(mlr3pipelines)
#'
#' task = tsk("airpassengers")
#' split = partition(task, ratio = 0.8)
#'
#' graph = po("fcst.lags", lags = 1:3) %>>%
#'   po("fcst.direct", learner = lrn("regr.rpart"), horizons = length(split$test))
#' flrn = as_learner(graph)
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
#' }
PipeOpFcstDirect = R6Class(
  "PipeOpFcstDirect",
  inherit = PipeOpFcstModel,
  public = list(
    #' @description
    #' Creates a new instance of this [R6][R6::R6Class] class.
    #' @param learner ([mlr3::Learner] | [mlr3pipelines::Graph] | [mlr3pipelines::PipeOp])\cr
    #'   The regression learner to fit, or a graph ending in one.
    #' @param horizons (`integer()`)\cr
    #'   Either a single integer `H` (expanded to `1:H`) or an integer vector of specific horizons.
    #'   One learner is fitted per horizon.
    #' @param id (`character(1)`)\cr
    #'   Identifier of the resulting object, default `"fcst.direct"`.
    #' @param param_vals (named `list()`)\cr
    #'   List of hyperparameter settings, overwriting the hyperparameter settings that would
    #'   otherwise be set during construction. Default `list()`.
    initialize = function(learner, horizons, id = "fcst.direct", param_vals = list()) {
      super$initialize(DirectForecaster$new(learner, horizons = horizons), id = id, param_vals = param_vals)
    }
  )
)

#' @include zzz.R
register_po("fcst.direct", PipeOpFcstDirect, function() {
  list(learner = LearnerRegrFeatureless$new(), horizons = 1L)
})
