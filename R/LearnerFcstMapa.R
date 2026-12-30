#' @include LearnerFcst.R
#' @title MAPA Forecast Learner
#'
#' @name mlr_learners_fcst.mapa
#'
#' @description
#' Multiple Aggregation Prediction Algorithm (MAPA), which fits an exponential smoothing model at several temporal
#' aggregation levels and combines their components.
#' Exogenous features require `type = "es"`.
#' Calls [MAPA::mapaest()] and [MAPA::mapafor()] from package \CRANpkg{MAPA}.
#'
#' @template section_custom_period
#'
#' @templateVar id fcst.mapa
#' @template learner
#'
#' @references
#' `r format_bib("kourentzes2014improving", "kourentzes2016forecasting")`
#'
#' @export
#' @template seealso_learner
#' @template example
LearnerFcstMapa = R6Class(
  "LearnerFcstMapa",
  inherit = LearnerFcst,
  public = list(
    #' @description
    #' Creates a new instance of this [R6][R6::R6Class] class.
    initialize = function() {
      param_set = ps(
        minimumAL = p_int(1L, default = 1L, tags = "train"),
        maximumAL = p_int(2L, tags = "train"),
        paral = p_int(0L, 2L, default = 0L, tags = c("train", "predict")),
        model = p_uty(
          default = "ZZZ",
          tags = "train",
          custom_check = crate(function(x) check_string(x, min.chars = 3L))
        ),
        type = p_fct(c("ets", "es"), default = "ets", tags = "train"),
        pr.comp = p_int(-1L, default = 0L, tags = "train", depends = quote(type == "es")),
        cl = p_uty(default = NULL, tags = c("train", "predict")),
        comb = p_fct(c("w.mean", "w.median", "mean", "median", "wght"), default = "w.mean", tags = "predict"),
        hybrid = p_lgl(default = TRUE, tags = "predict")
      )

      super$initialize(
        id = "fcst.mapa",
        param_set = param_set,
        predict_types = c("response", "quantiles"),
        feature_types = c("logical", "integer", "numeric"),
        properties = c("featureless", "exogenous"),
        packages = c("mlr3forecast", "MAPA"),
        label = "Multiple Aggregation Prediction Algorithm",
        man = "mlr3forecast::mlr_learners_fcst.mapa"
      )
    }
  ),

  private = list(
    .seasonal = TRUE,

    .train = function(task) {
      super$.train(task)
      pv = private$.train_values()
      type = pv$type %??% "ets"
      if (private$.has_exogenous(task) && type != "es") {
        error_config(
          "`fcst.mapa` supports exogenous features only with `type = \"es\"` (current type: \"%s\").",
          type
        )
      }
      y = private$.as_ts(task)
      xreg = private$.xreg(task)
      model = invoke(MAPA::mapaest, y = y, xreg = xreg, .args = pv)
      # mapafor() needs the training data, but the fitted model does not keep it
      insert_named(private$.set_context(model, task), list(y = y, xreg = xreg))
    },

    .mapafor = function(...) {
      pv = self$param_set$get_values(tags = "predict")
      invoke(MAPA::mapafor, y = self$model$y, mapafit = self$native_model, ..., .args = pv)
    },

    .fitted = function() {
      fitted = private$.mapafor(fh = 0L, xreg = self$model$xreg)$infor
      if (is.null(fitted)) rep.int(NA_real_, length(self$model$y)) else as.numeric(fitted)
    },

    .predict = function(task) {
      is_quantile = self$predict_type == "quantiles"
      if (is_quantile) {
        assert_quantiles(self, quantile_response = TRUE)
      }
      prediction = list(extra = as.list(task$data(cols = task$col_roles$order)))

      if (!private$.is_newdata(task)) {
        if (is_quantile) {
          error_config("Quantile prediction not supported for in-sample prediction.")
        }
        return(insert_named(prediction, list(response = private$.fitted_response(task))))
      }

      xreg = self$model$xreg
      if (!is.null(xreg)) {
        xreg = rbind(xreg, private$.newxreg(task)[, colnames(xreg), drop = FALSE])
      }

      if (!is_quantile) {
        # in-sample forecasts are only needed for intervals
        pred = private$.mapafor(fh = task$nrow, ifh = 0L, xreg = xreg)
        return(insert_named(prediction, list(response = as.numeric(pred$outfor))))
      }

      level = quantiles_to_levels(private$.quantiles) / 100
      if (any(level >= 1)) {
        error_config("Quantiles 0 and 1 are not supported by %s.", self$id)
      }
      intervals = private$.mapafor(fh = task$nrow, xreg = xreg, conf.lvl = level)$PI
      if (is.null(intervals)) {
        error_input("%s learner has too few training observations to compute prediction intervals.", self$id)
      }
      # rows are the upper bounds by descending level, followed by the lower bounds by ascending level
      n = length(level)
      pred = list(
        lower = t(intervals[n + seq_len(n), , drop = FALSE]),
        upper = t(intervals[frev(seq_len(n)), , drop = FALSE])
      )
      insert_named(prediction, list(quantiles = private$.quantiles_from_intervals(pred)))
    }
  )
)

#' @include zzz.R
register_learner("fcst.mapa", LearnerFcstMapa)
