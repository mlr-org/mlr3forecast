#' @title Create Rolling Window Features of Target Variable
#' @name mlr_pipeops_fcst.rolling
#'
#' @description
#' Creates rolling-window summary statistics of the target variable as new feature columns.
#' The window ends `lag` steps of the task's frequency before the row and spans `window_size` steps,
#' so it never includes the row itself.
#' Use `window_size = Inf` for an expanding window that covers the whole series up to `lag` steps before the row.
#'
#' The windows are taken from the rows the PipeOp receives.
#' A feature is `NA` where its window reaches beyond these rows or contains a missing value,
#' i.e., for the first rows of each series and after a gap in the series.
#' No rows are dropped.
#'
#' Training and prediction work the same way, using the `funs`, `window_sizes`, and `lag` stored in the state at train
#' time.
#' To forecast with rolling features, put this PipeOp at the start of the graph of a [Forecaster]
#' such as [RecursiveForecaster],
#' which supplies the history of each series at predict time and drops the incomplete rows at train time.
#' A forecaster reads `$lookback` to pass on no more history than the features need.
#'
#' @section Parameters:
#' The parameters are the parameters inherited from [mlr3pipelines::PipeOpTaskPreproc],
#' as well as the following parameters:
#' * `funs` :: `character()`\cr
#'   Aggregation functions. Subset of `c("mean", "median", "sd", "min", "max", "sum")`. Default `"mean"`.
#' * `window_sizes` :: `numeric()`\cr
#'   Window sizes. Every combination of `funs` and `window_sizes` produces one output column. Finite sizes must be
#'   whole numbers. `Inf` requests an expanding window. Default `3L`.
#' * `lag` :: `integer(1)`\cr
#'   Number of steps between the row and the end of its window. Must be `>= 1` to avoid leakage. Default `1L`.
#'
#' @export
#' @examples
#' library(mlr3pipelines)
#' task = tsk("airpassengers")
#' po = po("fcst.rolling", funs = c("mean", "sd"), window_sizes = c(3L, 12L))
#' new_task = po$train(list(task))[[1L]]
#' new_task$head()
PipeOpFcstRolling = R6Class(
  "PipeOpFcstRolling",
  inherit = PipeOpTaskPreproc,
  public = list(
    #' @description Initializes a new instance of this Class.
    #' @param id (`character(1)`)\cr
    #'   Identifier of resulting object, default `"fcst.rolling"`.
    #' @param param_vals (named `list()`)\cr
    #'   List of hyperparameter settings, overwriting the hyperparameter settings that would
    #'   otherwise be set during construction. Default `list()`.
    initialize = function(id = "fcst.rolling", param_vals = list()) {
      param_set = ps(
        funs = p_uty(
          init = "mean",
          tags = "train",
          custom_check = crate(function(x) {
            check_subset(x, choices = c("mean", "median", "sd", "min", "max", "sum"), empty.ok = FALSE) %check&&%
              check_character(x, unique = TRUE)
          })
        ),
        window_sizes = p_uty(
          init = 3L,
          tags = "train",
          custom_check = crate(function(x) {
            ok = check_numeric(x, lower = 1, any.missing = FALSE, min.len = 1L, unique = TRUE)
            if (!isTRUE(ok)) {
              return(ok)
            }
            finite = x[is.finite(x)]
            if (!test_integerish(finite)) {
              return("Finite window sizes must be whole numbers. Use `Inf` for an expanding window")
            }
            TRUE
          })
        ),
        lag = p_int(1L, init = 1L, tags = "train")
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
    #' @field lookback (`numeric(1)`)\cr
    #' Number of steps before a row that its features reach back, i.e., `lag + max(window_sizes) - 1`.
    #' `Inf` for an expanding window.
    #' Read-only.
    lookback = function(rhs) {
      assert_ro_binding(rhs)
      pv = self$state %??% self$param_set$values
      pv$lag + max(pv$window_sizes) - 1
    }
  ),

  private = list(
    .train_task = function(task) {
      self$state = self$param_set$get_values(tags = "train")[c("funs", "window_sizes", "lag")]
      private$.rolling(task)
    },

    .predict_task = function(task) {
      private$.rolling(task)
    },

    .rolling = function(task) {
      target = task$target_names
      pv = self$state
      grid = CJ(fn = pv$funs, size = pv$window_sizes, sorted = FALSE)
      size_lbl = fifelse(is.infinite(grid$size), "expanding", sprintf("%.0f", grid$size))
      roll_spec = list(
        fn = grid$fn,
        size = grid$size,
        lag = pv$lag,
        cols = sprintf("%s_roll_%s_%s", target, grid$fn, size_lbl)
      )

      dt = fcst_grid_data(task)
      dt[,
        (roll_spec$cols) := roll_features(as.numeric(target), roll_spec),
        by = "..series",
        env = list(target = target, roll_spec = I(roll_spec))
      ]
      fcst_cbind_grid(task, dt, roll_spec$cols)
    }
  )
)

roll_feature = function(x, fn, size) {
  if (is.finite(size)) {
    switch(
      fn,
      mean = frollmean(x, n = size),
      median = frollmedian(x, n = size),
      sd = frollsd(x, n = size),
      min = frollmin(x, n = size),
      max = frollmax(x, n = size),
      sum = frollsum(x, n = size)
    )
  } else {
    switch(
      fn,
      mean = cumsum(as.double(x)) / seq_along(x),
      median = frollmedian(x, n = seq_along(x), adaptive = TRUE),
      sd = frollsd(x, n = seq_along(x), adaptive = TRUE),
      min = cummin(x),
      max = cummax(x),
      sum = cumsum(as.double(x))
    )
  }
}

roll_features = function(x, spec) {
  hist = head(x, -spec$lag)
  pad = rep.int(NA_real_, length(x) - length(hist))
  pmap(list(fn = spec$fn, size = spec$size), function(fn, size) c(pad, roll_feature(hist, fn, size)))
}

#' @include zzz.R
register_po("fcst.rolling", PipeOpFcstRolling)
