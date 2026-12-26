#' @param learner ([mlr3::Learner] | [mlr3pipelines::Graph] | [mlr3pipelines::PipeOp])\cr
#'   The regression learner to fit, or a graph ending in one, e.g. to compute features from the history of each series.
#' @param id (`character(1)` | `NULL`)\cr
#'   Identifier for the new instance.
#'   Defaults to the id of `learner` with the forecasting strategy as suffix, e.g. `"regr.rpart.recursive"`.
