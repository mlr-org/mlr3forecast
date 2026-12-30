#' @title Mean Directional Accuracy
#'
#' @name mlr_measures_fcst.mda
#'
#' @description
#' Measures the proportion of correctly predicted directions between successive observations in forecast tasks.
#'
#' @details
#' \deqn{
#'   \mathrm{MDA} = (a - b)\,\frac{1}{n-1}
#'     \sum_{i=2}^n \mathbf{1}\{\mathrm{sign}(y_i - y_{i-1})
#'     = \mathrm{sign}(\hat y_i - y_{i-1})\} \;+\; b
#' }{
#'   (a - b)\,\frac{1}{n-1}\sum I(\sign(y_i - y_{i-1}) = \sign(\hat y_i - y_{i-1})) + b
#' }
#' where `a` is the reward for a correct direction (default `1`), `b` is the penalty for an incorrect direction
#' (default `0`), and `n` is the number of observations.
#'
#' @references
#' `r format_bib("blaskowitz2011directional")`
#'
#' @templateVar id fcst.mda
#' @template measure
#'
#' @template seealso_measure
#' @export
MeasureFcstMDA = R6Class(
  "MeasureFcstMDA",
  inherit = MeasureRegr,
  public = list(
    #' @description
    #' Creates a new instance of this [R6][R6::R6Class] class.
    initialize = function() {
      param_set = ps(
        reward = p_dbl(init = 1, tags = "required"),
        penalty = p_dbl(init = 0, tags = "required")
      )

      super$initialize(
        id = "fcst.mda",
        param_set = param_set,
        range = c(-Inf, Inf),
        minimize = FALSE,
        packages = "mlr3forecast",
        properties = "requires_task",
        label = "Mean Directional Accuracy",
        man = "mlr3forecast::mlr_measures_fcst.mda"
      )
    }
  ),

  private = list(
    .score = function(prediction, task, ...) {
      pv = self$param_set$get_values()
      penalty = pv$penalty
      reward = pv$reward
      score_directions(prediction, task, function(correct, ...) {
        (reward - penalty) * mean(correct, na.rm = TRUE) + penalty
      })
    }
  )
)

#' @title Mean Directional Value
#'
#' @name mlr_measures_fcst.mdv
#'
#' @description
#' Measures average magnitude-weighted directional accuracy in forecast tasks.
#'
#' @details
#' \deqn{
#'   \mathrm{MDV} = \frac{1}{n-1}
#'     \sum_{i=2}^n \lvert y_i - y_{i-1}\rvert \times
#'     \begin{cases}
#'       +1, & \text{if }\mathrm{sign}(y_i - y_{i-1})
#'            = \mathrm{sign}(\hat y_i - y_{i-1}),\\
#'       -1, & \text{otherwise.}
#'     \end{cases}
#' }{
#'   \text{mean}(\lvert\Delta y\rvert \times \text{directional indicator})
#' }
#' where `n` is the number of observations.
#'
#' @references
#' `r format_bib("blaskowitz2011directional")`
#'
#' @templateVar id fcst.mdv
#' @template measure
#'
#' @template seealso_measure
#' @export
MeasureFcstMDV = R6Class(
  "MeasureFcstMDV",
  inherit = MeasureRegr,
  public = list(
    #' @description
    #' Creates a new instance of this [R6][R6::R6Class] class.
    initialize = function() {
      super$initialize(
        id = "fcst.mdv",
        range = c(-Inf, Inf),
        minimize = FALSE,
        packages = "mlr3forecast",
        properties = "requires_task",
        label = "Mean Directional Value",
        man = "mlr3forecast::mlr_measures_fcst.mdv"
      )
    }
  ),

  private = list(
    .score = function(prediction, task, ...) {
      score_directions(prediction, task, function(correct, change, ...) {
        mean(abs(change) * fifelse(correct, 1L, -1L), na.rm = TRUE)
      })
    }
  )
)

#' @title Mean Directional Percentage Value
#'
#' @name mlr_measures_fcst.mdpv
#'
#' @description
#' Measures average percentage-weighted directional accuracy in forecast tasks.
#'
#' @details
#' \deqn{
#'   \mathrm{MDPV} = \frac{1}{n-1}
#'     \sum_{i=2}^n \left\lvert\frac{y_i - y_{i-1}}{y_{i-1}}\right\rvert \times
#'     \begin{cases}
#'       +1, & \text{if }\mathrm{sign}(y_i - y_{i-1})
#'            = \mathrm{sign}(\hat y_i - y_{i-1}),\\
#'       -1, & \text{otherwise.}
#'     \end{cases}
#' }{
#'   \text{mean}\bigl(\lvert\Delta y / y_{-}\rvert \times \text{directional indicator}\bigr)
#' }
#' where `n` is the number of observations.
#'
#' @references
#' `r format_bib("blaskowitz2011directional")`
#'
#' @templateVar id fcst.mdpv
#' @template measure
#'
#' @template seealso_measure
#' @export
MeasureFcstMDPV = R6Class(
  "MeasureFcstMDPV",
  inherit = MeasureRegr,
  public = list(
    #' @description
    #' Creates a new instance of this [R6][R6::R6Class] class.
    initialize = function() {
      super$initialize(
        id = "fcst.mdpv",
        range = c(-Inf, Inf),
        minimize = FALSE,
        packages = "mlr3forecast",
        properties = "requires_task",
        label = "Mean Directional Percentage Value",
        man = "mlr3forecast::mlr_measures_fcst.mdpv"
      )
    }
  ),

  private = list(
    .score = function(prediction, task, ...) {
      score_directions(prediction, task, function(correct, change, previous) {
        mean(abs(change / previous) * fifelse(correct, 1L, -1L), na.rm = TRUE)
      })
    }
  )
)

# `correct` tells whether truth and response move in the same direction from the `previous` truth
score_directions = function(prediction, task, score_fn) {
  o = chrono_order(prediction, task)
  truth = prediction$truth[o]
  response = prediction$response[o]
  score_series(task, prediction$row_ids[o], train_set = NULL, function(rows, ...) {
    y = truth[rows]
    previous = y[-length(y)]
    change = diff(y)
    correct = sign(change) == sign(response[rows][-1L] - previous)
    score_fn(correct, change, previous)
  })
}

#' @include zzz.R
register_measure("fcst.mda", MeasureFcstMDA)
register_measure("fcst.mdv", MeasureFcstMDV)
register_measure("fcst.mdpv", MeasureFcstMDPV)
