#' @title Describe the Features a Forecaster Computes from the History
#'
#' @description
#' A forecast descriptor is what the PipeOps in front of a forecaster pass along while a graph is trained.
#' It holds the training task and the PipeOps that describe features of the history of each series,
#' e.g. [mlr_pipeops_fcst.lags] and [mlr_pipeops_fcst.rolling].
#' These PipeOps do not compute their features when the graph is trained.
#' They add themselves to the descriptor, and the PipeOp at the end of the graph,
#' [mlr_pipeops_fcst.recursive] or [mlr_pipeops_fcst.direct], builds the forecaster from it.
#' This way the forecaster can compute the features on the history of each series,
#' which a graph cannot see at predict time.
#'
#' `as_fcst_descriptor()` converts a forecast task into a descriptor without features.
#' The PipeOps call it on their input, so they can be placed directly behind PipeOps that return a task.
#'
#' @param task ([TaskFcst])\cr
#'   The training task.
#' @param features (list of [PipeOpFcstHistory])\cr
#'   The PipeOps that describe features of the history, in the order they are applied.
#' @param x (any)\cr
#'   Object to convert.
#' @param ... (any)\cr
#'   Additional arguments, currently ignored.
#'
#' @return Object of class `"FcstDescriptor"`, a list with the elements `task` and `features`.
#' @export
#' @examples
#' library(mlr3pipelines)
#' task = tsk("airpassengers")
#' graph = po("fcst.lags", lags = 1:3) %>>% po("fcst.rolling", window_sizes = 6L)
#' graph$train(task)[[1L]]
fcst_descriptor = function(task, features = list()) {
  assert_class(task, "TaskFcst")
  structure(list(task = task, features = assert_history_features(features)), class = "FcstDescriptor")
}

assert_history_features = function(features) {
  assert_list(features, types = "PipeOpFcstHistory", any.missing = FALSE)
  ids = map_chr(features, "id")
  if (anyDuplicated(ids) > 0L) {
    error_input(
      "The PipeOps that describe features of the history must have unique ids, but got %s more than once.",
      str_collapse(unique(ids[duplicated(ids)]), quote = "'")
    )
  }
  unname(features)
}

#' @rdname fcst_descriptor
#' @export
as_fcst_descriptor = function(x, ...) {
  UseMethod("as_fcst_descriptor")
}

#' @export
as_fcst_descriptor.FcstDescriptor = function(x, ...) {
  x
}

#' @export
as_fcst_descriptor.TaskFcst = function(x, ...) {
  fcst_descriptor(x)
}

#' @export
as_fcst_descriptor.default = function(x, ...) {
  error_input(
    "Expected a forecast task or the output of a PipeOp such as po(\"fcst.lags\"), but got an object of class %s.",
    str_collapse(class(x)[[1L]], quote = "'")
  )
}

#' @export
print.FcstDescriptor = function(x, ...) {
  cat_cli({
    cli::cli_text("<FcstDescriptor>")
    cli::cli_li("Task: {x$task$id} ({x$task$nrow} rows)")
    cli::cli_li("Features: {if (length(x$features) > 0L) map_chr(x$features, 'id') else '-'}")
  })
  invisible(x)
}
