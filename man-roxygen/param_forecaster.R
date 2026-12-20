#' @param learner ([mlr3::Learner] | [mlr3pipelines::Graph] | [mlr3pipelines::PipeOp])\cr
#'   The regression learner to fit, or a graph ending in one.
#'   PipeOps in the graph see the features of the history of each series as columns, see [Forecaster].
#' @param id (`character(1)` | `NULL`)\cr
#'   Identifier for the new instance.
#'   Defaults to the id of the learner with the forecasting strategy as suffix, e.g. `"regr.rpart.recursive"`.
#' @param predict_type (`character(1)` | `NULL`)\cr
#'   Predict type. Defaults to the predict type of `learner`.
