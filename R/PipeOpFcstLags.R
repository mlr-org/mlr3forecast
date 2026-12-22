#' @title Create Lags of Target Variable
#' @name mlr_pipeops_fcst.lags
#'
#' @description
#' Describes lagged versions of the target variable as feature columns of a forecaster.
#'
#' The lag `k` of a row is the target of the row `k` steps of the task's frequency earlier in the same series.
#' It is `NA` where the task does not contain that row,
#' i.e., for the first rows of each series and after a gap in the series.
#'
#' This PipeOp computes nothing when a graph is trained, see [PipeOpFcstHistory].
#' Place it in front of [mlr_pipeops_fcst.recursive] or [mlr_pipeops_fcst.direct],
#' whose forecaster computes the lags on the history of each series and drops the incomplete rows at train time.
#' Connecting it to any other PipeOp is an error about the incompatible type `FcstDescriptor`:
#' PipeOps that work on the task, e.g. `po("datefeatures")`, go in front of this PipeOp,
#' and PipeOps that need the lags as columns, e.g. `po("scale")`, go into the learner of the forecaster,
#' see [Forecaster].
#' To add the lags to a task yourself, call `$transform()`.
#'
#' @section Parameters:
#' * `lags` :: `integer()`\cr
#'   The lags to create.
#'
#' @include PipeOpFcstHistory.R
#' @export
#' @examples
#' library(mlr3pipelines)
#' task = tsk("airpassengers")
#' po = po("fcst.lags", lags = 1:3)
#' po$transform(task)$head()
#'
#' # in a graph, the lags are computed by the forecaster at its end
#' graph = po %>>% po("fcst.recursive", learner = lrn("regr.featureless"))
#' flrn = as_learner(graph)
#' flrn$train(task, 1:132)$predict(task, 133:144)
PipeOpFcstLags = R6Class(
  "PipeOpFcstLags",
  inherit = PipeOpFcstHistory,
  public = list(
    #' @description Initializes a new instance of this Class.
    #' @param id (`character(1)`)\cr
    #'   Identifier of resulting object, default `"fcst.lags"`.
    #' @param param_vals (named `list()`)\cr
    #'   List of hyperparameter settings, overwriting the hyperparameter settings that would
    #'   otherwise be set during construction. Default `list()`.
    initialize = function(id = "fcst.lags", param_vals = list()) {
      param_set = ps(
        lags = p_uty(
          init = 1L,
          tags = "train",
          custom_check = crate(function(x) {
            check_integerish(x, lower = 1L, any.missing = FALSE, min.len = 1L, unique = TRUE)
          })
        )
      )

      super$initialize(id = id, param_set = param_set, param_vals = param_vals)
    }
  ),

  private = list(
    .lookback = function() {
      as.integer(max(self$param_set$values$lags))
    },

    .transform = function(task) {
      target = task$target_names
      lags = as.integer(self$param_set$get_values(tags = "train")$lags)
      lag_cols = sprintf("%s_lag_%i", target, lags)
      dt = fcst_grid_data(task)
      dt[,
        (lag_cols) := shift(as.numeric(target), lags),
        by = "..series",
        env = list(target = target, lags = lags)
      ]
      fcst_cbind_grid(task, dt, lag_cols)
    }
  )
)

#' @include zzz.R
register_po("fcst.lags", PipeOpFcstLags)
