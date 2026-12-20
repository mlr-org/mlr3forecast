#' @param learner ([mlr3::Learner] | [mlr3pipelines::Graph] | [mlr3pipelines::PipeOp])\cr
#'   The regression learner to fit, or a graph ending in one.
#'   PipeOps that derive features from the history of each series,
#'   e.g. [mlr_pipeops_fcst.lags] and [mlr_pipeops_fcst.rolling], must come first in the graph, see [Forecaster].
#' @param lags (`integer()` | `NULL`)\cr
#'   Lags of the target to use as features.
#'   Shortcut that adds `po("fcst.lags", lags = lags)` in front of `learner`.
#' @param id (`character(1)` | `NULL`)\cr
#'   Identifier for the new instance.
#'   Defaults to the id of the learner with the forecasting strategy as suffix, e.g. `"regr.rpart.recursive"`.
#' @param param_vals (named `list()`)\cr
#'   Hyperparameter settings, overwriting those of `learner`.
#' @param predict_type (`character(1)` | `NULL`)\cr
#'   Predict type. Defaults to the predict type of `learner`.
