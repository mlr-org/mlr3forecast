#' @title Split a Forecast Task into Per-Series Tasks
#' @name mlr_pipeops_fcst.splitkey
#'
#' @description
#' Splits a keyed (multi-series) [TaskFcst] into a [Multiplicity][mlr3pipelines::Multiplicity] of
#' single-series tasks, one per key combination. Subsequent PipeOps are executed once per series
#' until a [`po("fcst.unitekey")`][mlr_pipeops_fcst.unitekey] is reached, fitting one local model
#' per series instead of one global model pooled across series.
#'
#' The per-series tasks carry no key columns, so classical univariate learners (e.g.
#' `lrn("fcst.ets")`) compose as well. The key groups observed during training are stored in the
#' `$state` and the task must contain exactly the same key groups at predict time.
#'
#' Each per-series task gets an in-memory backend holding only the rows of its series.
#' The validation task and the `$history` of the task are split alike.
#'
#' @section Parameters:
#' This PipeOp has no parameters.
#'
#' @export
#' @examplesIf mlr3misc::require_namespaces("forecast", quietly = TRUE)
#' library(mlr3pipelines)
#' library(data.table)
#' dt = CJ(
#'   month = seq(as.Date("2024-01-01"), by = "month", length.out = 36L),
#'   id = factor(c("a", "b"))
#' )
#' dt[, value := rnorm(.N, mean = fifelse(id == "a", 10, 20))]
#' task = as_task_fcst(dt, target = "value", order = "month", key = "id", freq = "month")
#' graph = po("fcst.splitkey") %>>% lrn("fcst.ets") %>>% po("fcst.unitekey")
#' flrn = as_learner(graph)$train(task)
#' forecast(flrn, task, 12L)
PipeOpFcstSplitKey = R6Class(
  "PipeOpFcstSplitKey",
  inherit = PipeOp,
  public = list(
    #' @description Initializes a new instance of this Class.
    #' @param id (`character(1)`)\cr
    #'   Identifier of resulting object, default `"fcst.splitkey"`.
    #' @param param_vals (named `list()`)\cr
    #'   List of hyperparameter settings, overwriting the hyperparameter settings that would
    #'   otherwise be set during construction. Default `list()`.
    initialize = function(id = "fcst.splitkey", param_vals = list()) {
      super$initialize(
        id = id,
        param_vals = param_vals,
        packages = c("mlr3forecast", "mlr3pipelines"),
        input = data.table(name = "input", train = "TaskFcst", predict = "TaskFcst"),
        output = data.table(name = "output", train = "[TaskFcst]", predict = "[TaskFcst]"),
        tags = c("multiplicity", "fcst")
      )
    }
  ),

  private = list(
    .train = function(inputs) {
      task = inputs[[1L]]
      groups = private$.split_rows(task)
      self$state = list(keys = key_table(groups, task$col_roles$key))
      list(as.Multiplicity(private$.split(task, groups)))
    },

    .predict = function(inputs) {
      task = inputs[[1L]]
      groups = private$.split_rows(task)
      keys = self$state$keys
      key_cols = task$col_roles$key
      assert_seen_keys(keys, groups, key_cols)
      absent = keys[!groups, on = key_cols]
      if (nrow(absent) > 0L) {
        error_input(
          "Task is missing key group(s) seen during training: %s.",
          str_collapse(key_labels(absent, key_cols), quote = "'")
        )
      }
      list(as.Multiplicity(private$.split(task, groups)))
    },

    .split_rows = function(task) {
      if ("keys" %nin% task$properties) {
        error_input("%s requires a task with key columns.", self$id)
      }
      col_roles = task$col_roles
      key_cols = col_roles$key
      dt = task$data(cols = c(key_cols, col_roles$order))
      set(dt, j = "..row_id", value = task$row_ids)
      setorderv(dt, c(key_cols, col_roles$order))
      dt[, list(..rows = list(..row_id)), by = c(key_cols)]
    },

    .split = function(task, groups) {
      key_cols = task$col_roles$key
      # downstream per-series states are matched by name, so realign to the training keys
      keys = self$state$keys
      groups = groups[keys, on = key_cols, nomatch = NULL]
      valid_task = task$internal_valid_task
      history = task$history
      # split the validation task and the history alike, so each series uses its own rows only
      valid_subtasks = if (!is.null(valid_task)) private$.split(valid_task, private$.split_rows(valid_task))
      history_subtasks = if (!is.null(history)) private$.split(history, private$.split_rows(history))
      # restrict each backend to its series, so nothing downstream can mix series once the key role is gone
      backend = task$backend
      pk = backend$primary_key
      all_rows = backend$data(rows = backend$rownames, cols = c(pk, key_cols))
      all_rows = all_rows[,
        list(..backend_rows = list(pk)),
        by = key_cols,
        env = list(pk = pk, key_cols = I(key_cols))
      ]
      groups = all_rows[groups, on = key_cols]
      subtasks = pmap(list(groups$..rows, groups$..backend_rows, groups$..label), function(rows, backend_rows, label) {
        subtask = task$clone(deep = TRUE)
        subtask$backend = as_data_backend(backend$data(rows = backend_rows, cols = backend$colnames), primary_key = pk)
        subtask$id = sprintf("%s.%s", task$id, label)
        # filter keeps the given row order, so each sub-task is chronological
        subtask$filter(rows)
        # the key columns are constant within one series and keyed tasks are
        # rejected by the classical learners, so drop both roles
        subtask$set_col_roles(key_cols, remove_from = c("key", "feature"))
        subtask$extra_args$key = character()
        subtask$internal_valid_task = valid_subtasks[[label]]
        subtask$history = history_subtasks[[label]]
        subtask
      })
      set_names(subtasks, groups$..label)
    }
  )
)

#' @include zzz.R
register_po("fcst.splitkey", PipeOpFcstSplitKey)
