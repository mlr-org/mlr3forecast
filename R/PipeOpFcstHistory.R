#' @title Base Class for PipeOps that Compute Features from the History of a Series
#'
#' @description
#' Abstract base class for preprocessing PipeOps that compute features from the past observations of each series,
#' such as [mlr_pipeops_fcst.lags] and [mlr_pipeops_fcst.rolling].
#'
#' During training, the features are computed from the rows of the task,
#' and rows whose features are incomplete, e.g. the first rows of each series, are dropped.
#' During prediction, they are computed from the observations of the training, which are stored in the `$state`.
#' The target of the rows to predict is therefore never used.
#'
#' This is enough for features that are known for all rows to predict, e.g. lags of at least 12 to predict 12 steps.
#' Other features need observations that do not exist yet, e.g. the lag 1 of the second step, which is an error.
#' [recursive_forecaster()] and [direct_forecaster()] turn a learner with such features into a forecaster,
#' which supplies the observations in `task$history`, see [TaskFcst].
#'
#' If several of these PipeOps are used, connect them with `%>>%`.
#' Parallel branches drop different rows, but [mlr3pipelines::PipeOpFeatureUnion] needs the rows of its first input
#' in all of them, so outside of a forecaster, the branch whose features need the most observations must come first.
#'
#' @section Input and Output Channels:
#' Input and output channels are inherited from [mlr3pipelines::PipeOpTaskPreproc].
#' The task must be a [TaskFcst].
#'
#' @section State:
#' The `$state` is a named `list` with the `$state` elements inherited from [mlr3pipelines::PipeOpTaskPreproc], and:
#'
#' * `history` :: [TaskFcst]\cr
#'   The observations of the training, which are the rows of the task and of its validation task,
#'   or `task$history` if it is set.
#' * `param_vals` :: named `list()`\cr
#'   The hyperparameter values during training.
#'
#' @section Inheriting:
#' Subclasses implement the private method `.transform_dt(dt, param_vals)`.
#' `dt` is a [data.table::data.table()] with the columns `series` (`integer()`) and `y` (`numeric()`),
#' the observations of each series in chronological order.
#' It has one row for each step of the task's frequency, in which `y` is `NA` if there is no observation.
#' `param_vals` are the hyperparameter values during training.
#'
#' The method returns a table with one row for each row of `dt` and one column for each feature.
#' A feature summarizes the series up to and including the row,
#' and should be `NA` if an observation it needs is missing.
#' A row of the task gets the features of the row `task$horizon` steps before it,
#' so a feature cannot depend on the target it is used to predict.
#' The names of the features are prefixed with the name of the target.
#'
#' If the features only depend on the most recent observations,
#' the private method `.lookback(param_vals)` can return their number, so only these are passed to `.transform_dt()`.
#'
#' @export
#' @examples
#' library(mlr3pipelines)
#'
#' # the difference between the last two observations
#' PipeOpFcstDrift = R6::R6Class("PipeOpFcstDrift",
#'   inherit = PipeOpFcstHistory,
#'   public = list(
#'     initialize = function(id = "fcst.drift", param_vals = list()) {
#'       super$initialize(id = id, param_vals = param_vals)
#'     }
#'   ),
#'   private = list(
#'     .transform_dt = function(dt, param_vals) {
#'       dt[, list(drift = y - data.table::shift(y)), by = "series"][, "drift"]
#'     }
#'   )
#' )
#'
#' task = tsk("airpassengers")
#' po = PipeOpFcstDrift$new()
#' po$train(list(task))[[1L]]$head()
#'
#' flrn = recursive_forecaster(po("fcst.lags", lags = 1:12) %>>% po %>>% lrn("regr.featureless"))
#' flrn$train(task, 1:132)$predict(task, 133:144)
PipeOpFcstHistory = R6Class(
  "PipeOpFcstHistory",
  inherit = PipeOpTaskPreproc,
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
        packages = union(c("mlr3forecast", "mlr3pipelines"), packages),
        can_subset_cols = FALSE,
        tags = "fcst"
      )
    }
  ),

  private = list(
    .train = function(inputs) {
      outputs = super$.train(inputs)
      valid_task = outputs[[1L]]$internal_valid_task
      if (!is.null(valid_task)) {
        # incomplete rows are dropped from the validation data as well
        features = valid_task$data(cols = setdiff(valid_task$feature_names, inputs[[1L]]$feature_names))
        complete = stats::complete.cases(features)
        if (any(complete)) {
          valid_task$filter(valid_task$row_ids[complete])
        } else {
          outputs[[1L]]$internal_valid_task = NULL
        }
      }
      outputs
    },

    .train_task = function(task) {
      private$.assert_task(task)
      if (is.null(task$history)) {
        task$history = fcst_observations(task)
      }
      self$state = list(history = task$history, param_vals = self$param_set$get_values(tags = "train"))

      features = private$.features(task)
      complete = stats::complete.cases(features)
      if (!any(complete)) {
        error_input(
          "The series of task '%s' are too short for the features of PipeOp '%s', no row has complete features.",
          task$id,
          self$id
        )
      }
      if (!all(complete)) {
        warn_dropped_series(task, complete, self$id)
      }
      task$cbind(features)$filter(task$row_ids[complete])
    },

    .predict_task = function(task) {
      private$.assert_task(task)
      if (is.null(task$history)) {
        history = self$state$history
        key_cols = task$col_roles$key
        if (length(key_cols) > 0L) {
          assert_seen_keys(unique(history$data(cols = key_cols)), task$data(cols = key_cols), key_cols)
        }
        task$history = history
      }
      task$cbind(private$.features(task))
    },

    .assert_task = function(task) {
      if (!inherits(task, "TaskFcst")) {
        error_input("PipeOp '%s' requires a forecast task, but task '%s' is none.", self$id, task$id)
      }
    },

    # the features of the rows of the task, computed from the observations in `task$history`
    .features = function(task) {
      param_vals = self$state$param_vals
      grid = fcst_history_grid(task, private$.lookback(param_vals))
      cols = NULL
      transform = function(y) {
        dt = private$.transform_dt(data.table(series = grid$series, y = y), param_vals)
        assert_data_table(dt, nrows = length(y), min.cols = 1L, col.names = "unique", .var.name = "features")
        # a row without a step to take the features from gets missing values
        dt = dt[grid$rows]
        setnames(dt, sprintf("%s_%s", task$target_names, names(dt)))
      }

      features = transform(grid$y)
      if (length(grid$ahead) > 0L && anyMissing(features[grid$ahead])) {
        # Features that need observations after the last one are no longer missing if there were any.
        # These all differ, because a feature can divide by their difference or standard deviation.
        filled = transform(replace(grid$y, grid$future, seq_along(grid$future)))
        unknown = is.na(features[grid$ahead]) & !is.na(filled[grid$ahead])
        if (any(unknown)) {
          error_input(
            paste0(
              "Feature(s) %s of PipeOp '%s' need observations that come after the last known one of the series. ",
              "Put the PipeOp into the learner of a forecaster, see recursive_forecaster() and direct_forecaster(), ",
              "or only use features that are known for all rows to predict, e.g. larger lags."
            ),
            str_collapse(names(features)[colSums(unknown) > 0L], quote = "'", n = 5L),
            self$id
          )
        }
      }
      features
    },

    .transform_dt = function(dt, param_vals) {
      stopf("Abstract.")
    },

    .lookback = function(param_vals) {
      Inf
    }
  )
)

# the observations of a task and its validation task as a task without other columns
fcst_observations = function(task) {
  roles = task$col_roles
  cols = c(roles$key, roles$order, roles$target)
  data = task$data(cols = cols)
  valid_task = task$internal_valid_task
  if (!is.null(valid_task)) {
    data = rbind(data, valid_task$data(cols = cols)[!data, on = c(roles$key, roles$order)])
  }
  TaskFcst$new(task$id, as_data_backend(data), roles$target, order = roles$order, key = roles$key, freq = task$freq)
}

# The observations in `task$history` on the grid of the frequency, one block of steps for each series of the task.
# Returns the series and the observation `y` of each step, `rows`, the step that each row of the task gets its features
# from, `future`, the steps after the last observation, and `ahead`, the rows that get their features from such a step.
fcst_history_grid = function(task, lookback = Inf) {
  key_cols = task$col_roles$key
  order_col = task$col_roles$order
  history = task$history
  obs = history$data(cols = c(key_cols, order_col, task$target_names))
  new = task$data(cols = c(key_cols, order_col))

  index = rbindlist(list(obs[, c(key_cols, order_col), with = FALSE], new), use.names = TRUE)
  series = if (length(key_cols) > 0L) frankv(index, key_cols, ties.method = "dense") else rep.int(1L, nrow(index))
  step = grid_steps(index[[order_col]], series, history$freq)
  if (anyNA(step)) {
    error_input(
      "%i row(s) of task '%s' are not on the grid of its frequency (%s).",
      count_missing(step),
      task$id,
      format(history$freq)
    )
  }
  is_new = seq_along(step) > nrow(obs)
  obs = data.table(series = series[!is_new], step = step[!is_new], y = as.numeric(obs[[task$target_names]]))
  # the last step a row may use
  new = data.table(series = series[is_new], step = step[is_new] - task$horizon)

  known = obs[, list(first = min(step), last = max(step)), by = "series", env = list(step = "step")]
  blocks = new[, list(from = min(step), to = max(step)), by = "series", env = list(step = "step")]
  blocks = known[blocks, on = "series"]
  first = pmax(blocks$first, blocks$from - lookback + 1)
  n = pmax(blocks$to - first + 1, 0)
  # series without any observation
  n[is.na(n)] = 0
  offset = cumsum(n) - n

  y = rep.int(NA_real_, sum(n))
  i = match(obs$series, blocks$series)
  used = which(obs$step >= first[i] & obs$step <= blocks$to[i])
  pos = offset[i[used]] + obs$step[used] - first[i[used]] + 1
  if (anyDuplicated(pos) > 0L) {
    error_input("The history of task '%s' has several rows for the same time point of a series.", task$id)
  }
  y[pos] = obs$y[used]

  i = match(new$series, blocks$series)
  rows = offset[i] + new$step - first[i] + 1
  rows[which(new$step < first[i])] = NA_real_
  list(
    series = rep.int(seq_along(n), n),
    y = y,
    rows = rows,
    future = which(rep.int(first, n) + sequence(n) - 1 > rep.int(blocks$last, n)),
    ahead = which(new$step > blocks$last[i])
  )
}

warn_dropped_series = function(task, complete, id) {
  key_cols = task$col_roles$key
  if (length(key_cols) == 0L) {
    return(invisible())
  }
  keys = task$data(cols = key_cols)
  dropped = unique(keys)[!keys[complete], on = key_cols]
  if (nrow(dropped) > 0L) {
    warning_input(
      "Dropped %i series too short for the features of PipeOp '%s': %s.",
      nrow(dropped),
      id,
      str_collapse(key_labels(dropped), quote = "'"),
      class = "Mlr3WarningFcstDroppedSeries"
    )
  }
}
