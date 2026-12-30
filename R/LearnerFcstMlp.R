#' @include LearnerFcstNnfor.R
#' @title Multilayer Perceptron Forecast Learner
#'
#' @name mlr_learners_fcst.mlp
#'
#' @description
#' Automatic time series forecasting with a multilayer perceptron neural network, including automatic input lag
#' selection, deterministic seasonality handling, and ensemble combination across multiple training repetitions.
#' The network is trained with \CRANpkg{neuralnet} by default,
#' or with \CRANpkg{torch} if `backend = "torch"`, which requires the torch package and its libraries.
#' Calls [nnfor::mlp()] from package \CRANpkg{nnfor}.
#'
#' @template section_custom_period
#'
#' @templateVar id fcst.mlp
#' @template learner
#'
#' @references
#' `r format_bib("kourentzes2014neural")`
#'
#' @export
#' @template seealso_learner
#' @template example_slow
LearnerFcstMlp = R6Class(
  "LearnerFcstMlp",
  inherit = LearnerFcstNnfor,
  public = list(
    #' @description
    #' Creates a new instance of this [R6][R6::R6Class] class.
    initialize = function() {
      param_set = ps(
        m = p_uty(
          default = NULL,
          tags = "train",
          custom_check = crate(function(x) {
            check_numeric(x, lower = 1, finite = TRUE, any.missing = FALSE, min.len = 1L, null.ok = TRUE)
          })
        ),
        hd = p_uty(
          default = NULL,
          tags = "train",
          custom_check = crate(function(x) check_function(x) %check||% check_integerish(x, lower = 1L, null.ok = TRUE))
        ),
        reps = p_int(1L, default = 20L, tags = "train"),
        comb = p_fct(c("median", "mean", "mode"), default = "median", tags = "train"),
        lags = p_uty(
          default = NULL,
          tags = "train",
          custom_check = crate(function(x) check_integerish(x, lower = 1L, null.ok = TRUE))
        ),
        keep = p_uty(
          default = NULL,
          tags = "train",
          custom_check = crate(function(x) check_logical(x, null.ok = TRUE))
        ),
        difforder = p_uty(
          default = NULL,
          tags = "train",
          custom_check = crate(function(x) check_integerish(x, lower = 0L, null.ok = TRUE))
        ),
        sel.lag = p_lgl(default = TRUE, tags = "train"),
        allow.det.season = p_lgl(default = TRUE, tags = "train"),
        det.type = p_fct(c("auto", "bin", "trg"), default = "auto", tags = "train"),
        xreg.lags = p_uty(
          default = NULL,
          tags = "train",
          custom_check = crate(function(x) check_list(x, types = "numeric", null.ok = TRUE))
        ),
        xreg.keep = p_uty(
          default = NULL,
          tags = "train",
          custom_check = crate(function(x) check_list(x, types = "logical", null.ok = TRUE))
        ),
        hd.auto.type = p_fct(c("set", "valid", "cv", "elm"), default = "set", tags = "train"),
        hd.max = p_int(1L, special_vals = list(NULL), default = NULL, tags = "train"),
        backend = p_fct(c("neuralnet", "torch"), default = "neuralnet", tags = "train"),
        retrain = p_lgl(default = FALSE, tags = "train"),
        # additional arguments to the backend
        act.fct = p_uty(
          default = "logistic",
          tags = "train",
          custom_check = crate(function(x) check_function(x) %check||% check_string(x, min.chars = 1L))
        ),
        algorithm = p_fct(
          c("rprop+", "rprop-", "rprop", "backprop", "sag", "slr", "sgd", "adam", "adamw", "rmsprop", "adagrad"),
          default = "rprop+",
          tags = "train"
        ),
        learningrate = p_dbl(0, default = NULL, special_vals = list(NULL), tags = "train"),
        stepmax = p_int(1L, default = 100000L, tags = "train"),
        threshold = p_dbl(0, default = 0.01, tags = "train")
      )

      super$initialize(
        id = "fcst.mlp",
        param_set = param_set,
        predict_types = "response",
        feature_types = c("logical", "integer", "numeric"),
        properties = c("featureless", "exogenous"),
        packages = c("mlr3forecast", "nnfor", "forecast"),
        label = "Multilayer Perceptron",
        man = "mlr3forecast::mlr_learners_fcst.mlp"
      )
    }
  ),

  private = list(
    .fn = "mlp"
  )
)

#' @include zzz.R
register_learner("fcst.mlp", LearnerFcstMlp)
