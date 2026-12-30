#' @title Create Rolling Window Features of Target Variable
#' @name mlr_pipeops_fcst.rolling
#'
#' @description
#' Creates rolling-window summary statistics of the target variable as new feature columns. The window ends at position
#' `t - lag` (exclusive of the current and `lag - 1` most recent values) and its size is given by
#' `window_sizes`. Use `window_sizes = Inf` for an expanding window that grows to include all history up to `t - lag`.
#'
#' At train time rows whose window has insufficient history are `NA` and are dropped, matching
#' [PipeOpFcstLags]. Predict keeps all rows.
#'
#' At predict time rolling features are computed from the full series history,
#' using the `funs`, `window_sizes`, and `lag` stored in the state at train time.
#'
#' Like every PipeOp with the `"fcst_iterative"` property, it implements `$shift()` and `$lookback`,
#' which move its features further into the past and report how much history they need.
#'
#' @section Parameters:
#' The parameters are the parameters inherited from [mlr3pipelines::PipeOpTaskPreproc],
#' as well as the following parameters:
#' * `funs` :: `character()`\cr
#'   Aggregation functions. Subset of `c("mean", "median", "sd", "min", "max", "sum")`. Default `"mean"`.
#' * `window_sizes` :: `numeric()`\cr
#'   Window sizes. Every combination of `funs` and `window_sizes` produces one output column. Finite sizes must be
#'   whole numbers. `Inf` requests an expanding window (all history up to `t - lag`). Default `3L`.
#' * `lag` :: `integer(1)`\cr
#'   Minimum lag before the window starts. Must be `>= 1` to avoid leakage. Default `1L`.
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
      self$properties = union(self$properties, "fcst_iterative")
    },

    #' @description
    #' Shifts the features `k` steps further into the past by adding `k` to `lag`.
    #' Shifting by `h - 1` makes the features for horizon `h` use only values observed at the forecast origin.
    #' @param k (`integer(1)`)\cr
    #'   Number of steps to shift by.
    #' @return `self` (invisibly).
    shift = function(k) {
      k = assert_count(k, coerce = TRUE)
      self$param_set$values$lag = self$param_set$values$lag + k
      invisible(self)
    }
  ),

  active = list(
    #' @field lookback (`numeric(1)`)\cr
    #' Number of past observations of a series the features need, i.e., `lag + max(window_sizes) - 1`.
    #' `Inf` for an expanding window.
    #' Read-only.
    lookback = function(rhs) {
      assert_ro_binding(rhs)
      pv = self$param_set$values
      pv$lag + max(pv$window_sizes) - 1
    }
  ),

  private = list(
    .train_task = function(task) {
      pk = task$backend$primary_key
      dt = task$backend$data(
        rows = task$row_ids,
        cols = c(pk, task$target_names, task$col_roles$key, task$col_roles$order)
      )
      pv = self$param_set$get_values(tags = "train")
      self$state = pv[c("funs", "window_sizes", "lag")]
      roll_cols = private$.rolling(task, dt, self$state)
      kept = fcst_drop_incomplete(dt, roll_cols, task$col_roles$key)
      task$filter(kept[[pk]])$cbind(kept[, c(pk, roll_cols), with = FALSE])
    },

    .predict_task = function(task) {
      key_cols = task$col_roles$key
      order_cols = task$col_roles$order
      full = task$backend$data(rows = task$backend$rownames, cols = c(task$target_names, key_cols, order_cols))
      roll_cols = private$.rolling(task, full, self$state)
      active = task$data(cols = c(key_cols, order_cols))
      active_rolls = full[active, on = c(key_cols, order_cols), roll_cols, with = FALSE]
      task$cbind(active_rolls)
    },

    .rolling = function(task, dt, pv) {
      target = task$target_names
      key_cols = task$col_roles$key
      order_cols = task$col_roles$order

      grid = CJ(fn = pv$funs, size = pv$window_sizes, sorted = FALSE)
      size_lbl = fifelse(is.infinite(grid$size), "expanding", sprintf("%.0f", grid$size))
      roll_spec = list(
        fn = grid$fn,
        size = grid$size,
        lag = pv$lag,
        cols = sprintf("%s_roll_%s_%s", target, grid$fn, size_lbl)
      )

      setorderv(dt, c(key_cols, order_cols))
      dt[,
        (roll_spec$cols) := roll_features(target, roll_spec),
        by = key_cols,
        env = list(target = target, roll_spec = I(roll_spec), key_cols = I(key_cols))
      ]
      roll_spec$cols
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
