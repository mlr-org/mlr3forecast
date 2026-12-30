#' @title Mean Scaled Interval Score
#'
#' @name mlr_measures_fcst.msis
#'
#' @description
#' Measures the quality of central prediction intervals, scaling the interval (Winkler) score by the
#' in-sample mean absolute error of the naive (or seasonal naive) forecast. The interval score rewards
#' narrow intervals and penalizes observations falling outside them, and the scaling makes the measure
#' comparable across series of different magnitudes. This is the prediction-interval metric used in the
#' M4 competition. Smaller scores indicate better calibrated and narrower intervals.
#'
#' @details
#' For a central interval at level `1 - alpha` with lower and upper bounds \eqn{l_i} and \eqn{u_i}
#' (the `alpha/2` and `1 - alpha/2` quantiles):
#' \deqn{
#'   \mathrm{MSIS} = \frac{\frac{1}{n} \sum_{i=1}^n (u_i - l_i)
#'     + \frac{2}{\alpha}(l_i - y_i)\mathbf{1}\{y_i < l_i\}
#'     + \frac{2}{\alpha}(y_i - u_i)\mathbf{1}\{y_i > u_i\}}
#'     {\frac{1}{T-m} \sum_{t=m+1}^T \lvert z_t - z_{t-m} \rvert}
#' }{
#'   MSIS = mean((u - l) + (2/alpha) * (max(l - y, 0) + max(y - u, 0))) / mean(|diff(z, lag = m)|)
#' }
#' where \eqn{z} is the training series, \eqn{m} is the seasonal period, and \eqn{T} is the length of
#' the training series. For keyed tasks the score is computed per series and averaged.
#' `period` is the seasonal lag of the naive benchmark, rounded to the nearest positive integer.
#'
#' @references
#' `r format_bib("gneiting2007scoring", "makridakis2020m4")`
#'
#' @template section_period
#' @templateVar id fcst.msis
#' @template measure
#'
#' @template seealso_measure
#' @export
MeasureMSIS = R6Class(
  "MeasureMSIS",
  inherit = MeasureRegr,
  public = list(
    #' @description
    #' Creates a new instance of this [R6][R6::R6Class] class.
    initialize = function() {
      param_set = ps(
        alpha = p_dbl(lower = 0, upper = 1, init = 0.05, tags = "required"),
        period = p_uty(default = NULL, custom_check = check_period)
      )

      super$initialize(
        id = "fcst.msis",
        param_set = param_set,
        predict_type = "quantiles",
        range = c(0, Inf),
        minimize = TRUE,
        packages = "mlr3forecast",
        properties = c("requires_task", "requires_train_set"),
        label = "Mean Scaled Interval Score",
        man = "mlr3forecast::mlr_measures_fcst.msis"
      )
    }
  ),

  private = list(
    .score = function(prediction, task, train_set, ...) {
      pv = self$param_set$get_values()
      alpha = pv$alpha
      period = resolve_measure_period(pv$period, task)
      quantiles = prediction$data$quantiles
      bounds = interval_bounds(quantiles, attr(quantiles, "probs"), alpha)

      truth = prediction$truth
      lt = bounds$lower
      ut = bounds$upper
      interval_score = (ut - lt) + (2 / alpha) * (pmax(lt - truth, 0) + pmax(truth - ut, 0))

      score_series(task, prediction$row_ids, train_set = train_set, function(rows, train) {
        scale = mean(abs(diff(train, lag = period)), na.rm = TRUE)
        mean(interval_score[rows], na.rm = TRUE) / scale
      })
    }
  )
)

#' @include zzz.R
register_measure("fcst.msis", MeasureMSIS)
