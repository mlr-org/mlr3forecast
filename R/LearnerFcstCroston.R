#' @include LearnerFcstForecast.R
#' @title Croston Forecast Learner
#'
#' @name mlr_learners_fcst.croston
#'
#' @description
#' Croston model.
#' Calls [forecast::croston_model()] from package \CRANpkg{forecast}.
#' `alpha` is a single smoothing parameter or a vector of two, for the demand sizes and the intervals.
#' With `opt_alpha = TRUE`, `alpha` is the starting value of the optimization.
#'
#' @template section_custom_period
#'
#' @templateVar id fcst.croston
#' @template learner
#'
#' @references
#' `r format_bib("croston1972forecasting", "shale2006forecasting", "shenstone2005stochastic", "syntetos2001bias")`
#'
#' @export
#' @template seealso_learner
#' @template example
LearnerFcstCroston = R6Class(
  "LearnerFcstCroston",
  inherit = LearnerFcstForecast,
  public = list(
    #' @description
    #' Creates a new instance of this [R6][R6::R6Class] class.
    initialize = function() {
      param_set = ps(
        alpha = p_uty(
          default = 0.1,
          tags = "train",
          custom_check = crate(function(x) {
            check_numeric(x, lower = 0, upper = 1, min.len = 1L, max.len = 2L, any.missing = FALSE)
          })
        ),
        type = p_fct(c("croston", "sba", "sbj"), default = "croston", tags = "train"),
        opt_alpha = p_lgl(default = FALSE, tags = "train"),
        opt_crit = p_fct(c("mse", "mae"), default = "mse", tags = "train", depends = quote(opt_alpha == TRUE)),
        init = p_uty(
          default = "naive",
          tags = "train",
          custom_check = crate(function(x) {
            check_choice(x, c("naive", "mean")) %check||% check_numeric(x, len = 2L, any.missing = FALSE)
          })
        )
      )

      super$initialize(
        id = "fcst.croston",
        param_set = param_set,
        predict_types = "response",
        feature_types = unname(mlr_reflections$task_feature_types),
        properties = c("featureless", "missings"),
        packages = c("mlr3forecast", "forecast"),
        label = "Croston",
        man = "mlr3forecast::mlr_learners_fcst.croston"
      )
    }
  ),

  private = list(
    .fn = "croston_model"
  )
)

#' @include zzz.R
register_learner("fcst.croston", LearnerFcstCroston)
