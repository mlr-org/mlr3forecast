#' @title Create Lags of Target Variable
#' @name mlr_pipeops_fcst.lags
#'
#' @description
#' Adds lagged versions of the target variable as features.
#'
#' The lag `k` of a row is the target of the row `k` steps of the task's frequency earlier in the same series.
#' It is `NA` if the task does not contain that row,
#' i.e., for the first rows of each series and after a gap in the series.
#' Rows with missing lags are dropped during training.
#'
#' During prediction, the lags are taken from the observations of the training.
#' Lags smaller than the forecast horizon need observations that do not exist yet, which is an error.
#' To use them, put this PipeOp into the learner of a forecaster,
#' see [recursive_forecaster()], [direct_forecaster()], and [PipeOpFcstHistory].
#'
#' @section Parameters:
#' * `lags` :: `integer()`\cr
#'   The lags to create.
#'
#' @section State:
#' See [PipeOpFcstHistory].
#'
#' @include PipeOpFcstHistory.R
#' @export
#' @examples
#' library(mlr3pipelines)
#' task = tsk("airpassengers")
#' po = po("fcst.lags", lags = 1:3)
#' po$train(list(task))[[1L]]$head()
#'
#' # a forecaster supplies the observations for all steps
#' flrn = recursive_forecaster(po %>>% lrn("regr.featureless"))
#' flrn$train(task, 1:132)$predict(task, 133:144)
#'
#' # lags that are known for all rows to predict do not need one
#' learner = as_learner(po("fcst.lags", lags = 12:24) %>>% lrn("regr.featureless"))
#' learner$train(task, 1:132)$predict(task, 133:144)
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
    .lookback = function(param_vals) {
      max(param_vals$lags)
    },

    .transform_dt = function(dt, param_vals) {
      lags = as.integer(param_vals$lags)
      cols = sprintf("lag_%i", lags)
      # the last observation of a series is the lag 1 of the next step
      dt[, (cols) := shift(y, n), by = "series", env = list(y = "y", n = I(lags - 1L))]
      dt[, cols, with = FALSE]
    }
  )
)

#' @include zzz.R
register_po("fcst.lags", PipeOpFcstLags)
