#' @title Create Lags of Target Variable
#' @name mlr_pipeops_fcst.lags
#'
#' @description
#' Creates lagged versions of the target variable as new feature columns.
#'
#' The lag `k` of a row is the target of the row `k` steps of the task's frequency earlier in the same series,
#' looked up among the rows the PipeOp receives.
#' It is `NA` where the PipeOp did not receive that row,
#' i.e., for the first rows of each series and after a gap in the series.
#' No rows are dropped.
#'
#' Training and prediction work the same way, using the lags stored in the state at train time.
#' To forecast with lags, put this PipeOp at the start of the graph of a [Forecaster] such as [RecursiveForecaster],
#' which supplies the history of each series at predict time and drops the incomplete rows at train time.
#' A forecaster reads `$lookback` to pass on no more history than the features need.
#'
#' @section Parameters:
#' The parameters are the parameters inherited from [mlr3pipelines::PipeOpTaskPreproc],
#' as well as the following parameters:
#' * `lags` :: `integer()`\cr
#'   The lags to create.
#'
#' @export
#' @examples
#' library(mlr3pipelines)
#' task = tsk("airpassengers")
#' po = po("fcst.lags", lags = 1:3)
#' new_task = po$train(list(task))[[1L]]
#' new_task$head()
PipeOpFcstLags = R6Class(
  "PipeOpFcstLags",
  inherit = PipeOpTaskPreproc,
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

      super$initialize(
        id = id,
        param_set = param_set,
        param_vals = param_vals,
        packages = c("mlr3forecast", "mlr3pipelines"),
        can_subset_cols = FALSE,
        tags = "fcst"
      )
    }
  ),

  active = list(
    #' @field lookback (`integer(1)`)\cr
    #' Number of steps before a row that its features reach back, i.e., the largest lag.
    #' Read-only.
    lookback = function(rhs) {
      assert_ro_binding(rhs)
      as.integer(max(self$state$lags %??% self$param_set$values$lags))
    }
  ),

  private = list(
    .train_task = function(task) {
      self$state = list(lags = as.integer(self$param_set$get_values(tags = "train")$lags))
      private$.lags(task)
    },

    .predict_task = function(task) {
      private$.lags(task)
    },

    .lags = function(task) {
      target = task$target_names
      lags = self$state$lags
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
