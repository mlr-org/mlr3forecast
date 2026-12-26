#' @title Create Rolling Window Features of Target Variable
#' @name mlr_pipeops_fcst.rolling
#'
#' @description
#' Adds rolling-window summary statistics of the target variable as features.
#' The window ends `lag` steps of the task's frequency before the row and spans `window_size` steps,
#' so it never includes the row itself.
#' Use `window_size = Inf` for an expanding window that covers the whole series up to `lag` steps before the row.
#'
#' A feature is `NA` if its window reaches beyond the rows of the task or contains a missing value,
#' i.e., for the first rows of each series and after a gap in the series.
#' Rows with missing features are dropped during training.
#'
#' During prediction, the features are computed from the observations of the training.
#' Windows that end less than the forecast horizon before the row need observations that do not exist yet,
#' which is an error.
#' To use them, put this PipeOp into the learner of a forecaster,
#' see [recursive_forecaster()], [direct_forecaster()], and [PipeOpFcstHistory].
#'
#' @section Parameters:
#' * `funs` :: `character()`\cr
#'   Aggregation functions. Subset of `c("mean", "median", "sd", "min", "max", "sum")`. Default `"mean"`.
#' * `window_sizes` :: `numeric()`\cr
#'   Window sizes. Every combination of `funs` and `window_sizes` produces one output column. Finite sizes must be
#'   whole numbers. `Inf` requests an expanding window. Default `3L`.
#' * `lag` :: `integer(1)`\cr
#'   Number of steps between the row and the end of its window. Must be `>= 1` to avoid leakage. Default `1L`.
#'
#' @section Feature names:
#' The features are named `{target}_roll_{fun}_{size}_lag_{lag}`, e.g. `passengers_roll_mean_3_lag_1`,
#' where `{size}` is `expanding` for an expanding window.
#'
#' @section State:
#' See [PipeOpFcstHistory].
#'
#' @include PipeOpFcstHistory.R
#' @export
#' @examples
#' library(mlr3pipelines)
#' task = tsk("airpassengers")
#' po = po("fcst.rolling", funs = c("mean", "sd"), window_sizes = c(3L, 12L))
#' po$train(list(task))[[1L]]$head()
#'
#' # a forecaster supplies the observations for all steps
#' flrn = recursive_forecaster(po %>>% lrn("regr.featureless"))
#' flrn$train(task, 1:132)$predict(task, 133:144)
PipeOpFcstRolling = R6Class(
  "PipeOpFcstRolling",
  inherit = PipeOpFcstHistory,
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

      super$initialize(id = id, param_set = param_set, param_vals = param_vals)
    }
  ),

  private = list(
    .lookback = function(param_vals) {
      param_vals$lag + max(param_vals$window_sizes) - 1
    },

    .transform_dt = function(dt, param_vals) {
      spec = CJ(fn = param_vals$funs, size = param_vals$window_sizes, sorted = FALSE)
      size = fifelse(is.infinite(spec$size), "expanding", sprintf("%.0f", spec$size))
      cols = sprintf("roll_%s_%s_lag_%i", spec$fn, size, param_vals$lag)
      spec = list(fn = spec$fn, size = spec$size, lag = param_vals$lag)
      dt[, (cols) := roll_features(y, spec), by = "series", env = list(y = "y", spec = I(spec))]
      dt[, cols, with = FALSE]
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
  pmap(list(fn = spec$fn, size = spec$size), function(fn, size) shift(roll_feature(x, fn, size), spec$lag - 1L))
}

#' @include zzz.R
register_po("fcst.rolling", PipeOpFcstRolling)
