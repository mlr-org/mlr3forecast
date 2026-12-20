#' @title Base Class for PipeOps that Describe Features of the History
#'
#' @description
#' Abstract base class for PipeOps that describe features computed from the history of each series,
#' such as [mlr_pipeops_fcst.lags] and [mlr_pipeops_fcst.rolling].
#'
#' These PipeOps compute nothing when a graph is trained or predicts.
#' During training they add themselves to the [forecast descriptor][fcst_descriptor] they pass on,
#' and during prediction they pass the task on unchanged.
#' The PipeOp at the end of the graph, [mlr_pipeops_fcst.recursive] or [mlr_pipeops_fcst.direct],
#' hands them to its forecaster, which calls `$transform()` on the history of each series.
#' Their output can therefore only be connected to another PipeOp of this kind or to one of these two PipeOps.
#'
#' @section Input and output channels:
#' One input and one output channel.
#' During training, the input is a [TaskFcst] or a [forecast descriptor][fcst_descriptor],
#' and the output is a [forecast descriptor][fcst_descriptor].
#' During prediction, the input and the output is the task.
#'
#' @section Inheriting:
#' Subclasses implement two private methods:
#'
#' * `.transform(task)`: Returns the task with the feature columns added.
#'   It must keep all rows of the task, set a feature to `NA` where the history it needs is missing,
#'   and compute the features of a row only from earlier rows of its series.
#'   It must depend on nothing but the task and the hyperparameters, since it is called for training and prediction.
#' * `.lookback()`: Returns the number of steps before a row that its features reach back,
#'   `Inf` for the whole series.
#'
#' @export
PipeOpFcstHistory = R6Class(
  "PipeOpFcstHistory",
  inherit = PipeOp,
  public = list(
    #' @description
    #' Creates a new instance of this [R6][R6::R6Class] class.
    #' This is an abstract class.
    #' @param id (`character(1)`)\cr
    #'   Identifier of the resulting object.
    #' @param param_set ([paradox::ParamSet])\cr
    #'   The hyperparameters.
    #' @param param_vals (named `list()`)\cr
    #'   List of hyperparameter settings, overwriting the hyperparameter settings that would
    #'   otherwise be set during construction. Default `list()`.
    #' @param packages (`character()`)\cr
    #'   Packages required in addition to mlr3forecast and mlr3pipelines.
    initialize = function(id, param_set = ps(), param_vals = list(), packages = character()) {
      super$initialize(
        id = id,
        param_set = param_set,
        param_vals = param_vals,
        input = data.table(name = "input", train = "*", predict = "Task"),
        output = data.table(name = "output", train = "FcstDescriptor", predict = "Task"),
        packages = union(c("mlr3forecast", "mlr3pipelines"), packages),
        tags = "fcst"
      )
    },

    #' @description
    #' Adds the features to a task.
    #' A feature is `NA` where the rows of the task do not contain the history it needs,
    #' i.e., for the first rows of each series and after a gap in the series.
    #' No rows are dropped.
    #' @param task ([TaskFcst])\cr
    #'   The task with the rows to compute the features from.
    #' @return [TaskFcst].
    transform = function(task) {
      assert_task(task)
      private$.transform(task$clone())
    }
  ),

  active = list(
    #' @field lookback (`numeric(1)`)\cr
    #' Number of steps before a row that its features reach back, `Inf` for the whole series.
    #' A forecaster reads it to pass on no more history than the features need.
    #' Read-only.
    lookback = function(rhs) {
      assert_ro_binding(rhs)
      private$.lookback()
    }
  ),

  private = list(
    .train = function(inputs) {
      descriptor = as_fcst_descriptor(inputs[[1L]])
      feature = self$clone(deep = TRUE)
      self$state = list()
      list(fcst_descriptor(descriptor$task, c(descriptor$features, list(feature))))
    },

    .predict = function(inputs) {
      inputs
    },

    .transform = function(task) {
      stopf("Abstract.")
    },

    .lookback = function() {
      stopf("Abstract.")
    }
  )
)
