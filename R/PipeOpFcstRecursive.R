#' @title Fit a Recursive Forecaster
#' @name mlr_pipeops_fcst.recursive
#'
#' @description
#' Fits a [RecursiveForecaster] on the features of the history described by the PipeOps in front of it,
#' e.g. [mlr_pipeops_fcst.lags] and [mlr_pipeops_fcst.rolling]:
#' a single learner is fitted to predict the next step,
#' then applied recursively, feeding each prediction back into the features of the next step.
#'
#' A graph that ends in this PipeOp is a forecaster once it is converted with [mlr3::as_learner()].
#' [recursive_forecaster()] builds such a learner from a learner and lags.
#' See [Forecaster] for where preprocessing goes, which rows get fitted values, and how to use target transformations.
#'
#' @inheritSection PipeOpFcstModel Input and output channels
#' @inheritSection PipeOpFcstModel Parameters
#' @inheritSection RecursiveForecaster Validation and internal tuning
#'
#' @include PipeOpFcstModel.R RecursiveForecaster.R
#' @export
#' @examplesIf mlr3misc::require_namespaces("rpart", quietly = TRUE)
#' library(mlr3pipelines)
#'
#' task = tsk("airpassengers")
#' split = partition(task, ratio = 0.8)
#'
#' graph = po("fcst.lags", lags = 1:3) %>>%
#'   po("fcst.rolling", window_sizes = 6L) %>>%
#'   po("fcst.recursive", learner = lrn("regr.rpart"))
#' flrn = as_learner(graph)
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
#'
#' # preprocessing of the history features goes into the learner
#' graph = po("fcst.lags", lags = 1:3) %>>%
#'   po("fcst.recursive", learner = po("scale") %>>% lrn("regr.rpart"))
#' flrn = as_learner(graph)
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
PipeOpFcstRecursive = R6Class(
  "PipeOpFcstRecursive",
  inherit = PipeOpFcstModel,
  public = list(
    #' @description
    #' Creates a new instance of this [R6][R6::R6Class] class.
    #' @param learner ([mlr3::Learner] | [mlr3pipelines::Graph] | [mlr3pipelines::PipeOp])\cr
    #'   The regression learner to fit, or a graph ending in one.
    #' @param id (`character(1)`)\cr
    #'   Identifier of the resulting object, default `"fcst.recursive"`.
    #' @param param_vals (named `list()`)\cr
    #'   List of hyperparameter settings, overwriting the hyperparameter settings that would
    #'   otherwise be set during construction. Default `list()`.
    initialize = function(learner, id = "fcst.recursive", param_vals = list()) {
      super$initialize(RecursiveForecaster$new(learner), id = id, param_vals = param_vals)
    }
  )
)

#' @include zzz.R
register_po("fcst.recursive", PipeOpFcstRecursive, function() list(learner = LearnerRegrFeatureless$new()))
