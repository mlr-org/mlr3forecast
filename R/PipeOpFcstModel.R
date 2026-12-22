#' @title Base Class for PipeOps that Fit a Forecaster
#'
#' @description
#' Abstract base class for the PipeOps at the end of a forecasting graph,
#' [mlr_pipeops_fcst.recursive] and [mlr_pipeops_fcst.direct].
#' It wraps a [Forecaster] the way [mlr3pipelines::PipeOpLearner] wraps a learner.
#'
#' During training, it receives the [forecast descriptor][fcst_descriptor] built by the PipeOps in front of it,
#' e.g. [mlr_pipeops_fcst.lags], hands the described features to its forecaster,
#' and trains the forecaster on the task of the descriptor.
#' During prediction, it receives the task and returns the prediction of the forecaster.
#'
#' @section Input and output channels:
#' One input and one output channel.
#' During training, the input is a [forecast descriptor][fcst_descriptor] or a [TaskFcst], and the output is `NULL`.
#' During prediction, the input is a [TaskFcst] and the output is a [PredictionFcst].
#'
#' @section Parameters:
#' The parameters are those of the forecaster, i.e., of its regression learner.
#'
#' @export
PipeOpFcstModel = R6Class(
  "PipeOpFcstModel",
  inherit = PipeOpLearner,
  public = list(
    #' @description
    #' Creates a new instance of this [R6][R6::R6Class] class.
    #' This is an abstract class, use [mlr_pipeops_fcst.recursive] or [mlr_pipeops_fcst.direct] instead.
    #' @param learner ([Forecaster])\cr
    #'   The forecaster to fit.
    #' @param id (`character(1)`)\cr
    #'   Identifier of the resulting object.
    #' @param param_vals (named `list()`)\cr
    #'   List of hyperparameter settings, overwriting the hyperparameter settings that would
    #'   otherwise be set during construction. Default `list()`.
    initialize = function(learner, id, param_vals = list()) {
      assert_class(learner, "Forecaster")
      super$initialize(learner, id = id, param_vals = param_vals)
      set(self$input, j = "train", value = "*")
    }
  ),

  private = list(
    .train = function(inputs) {
      descriptor = as_fcst_descriptor(inputs[[1L]])
      learner = private$.learner
      if (length(learner$features) > 0L) {
        error_input(
          "The forecaster of PipeOp '%s' already has features (%s). In a graph, the features are described by the PipeOps in front of the PipeOp, e.g. po(\"fcst.lags\").",
          self$id,
          str_collapse(map_chr(learner$features, "id"), quote = "'")
        )
      }
      learner$features = descriptor$features
      # the features belong to the model, the learner stays as it was constructed
      on.exit({
        learner$features = list()
      })
      super$.train(list(descriptor$task))
    }
  )
)
