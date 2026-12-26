#' @title Box-Cox Transform the Target Variable
#' @name mlr_pipeops_fcst.targetboxcox
#'
#' @description
#' Applies a Box-Cox transformation to the target variable to stabilize the variance,
#' producing the new target `BoxCox(y, lambda)`.
#' The transformation is pointwise and monotonic,
#' so no rows are dropped and predictions are inverted via [forecast::InvBoxCox()].
#' `lambda = 0` is the log transformation.
#' When `lambda` is `NULL` (default) it is estimated from the training data, per series on keyed tasks.
#' Predicting a series not seen during training is an error.
#'
#' Box-Cox and log transformations require strictly positive target values.
#' Non-positive values produce `NaN` or an error.
#' A negative estimated `lambda` can make [forecast::InvBoxCox()] return `NA` for upper quantiles.
#' Set `lower = 0` to avoid this.
#'
#' @section Parameters:
#' The parameters are the parameters inherited from [mlr3pipelines::PipeOpTargetTrafo], as well as the following:
#' * `lambda` :: `numeric(1)` | `NULL`\cr
#'   Box-Cox transformation parameter.
#'   `NULL` (default) estimates it from the training data, `0` is the log transformation,
#'   and any other numeric is used as a fixed value.
#' * `period` :: `character(1)` | `numeric(1)` | `NULL`\cr
#'   Seasonal period of the series when estimating `lambda`.
#'   Default `NULL`.
#' * `method` :: `character(1)`\cr
#'   Method used to estimate `lambda` when `lambda = NULL`, one of `"guerrero"` (default) or `"loglik"`.
#'   See [forecast::BoxCox.lambda()].
#' * `lower` :: `numeric(1)`\cr
#'   Lower bound for the estimated `lambda`.
#'   Default `-1`.
#' * `upper` :: `numeric(1)`\cr
#'   Upper bound for the estimated `lambda`.
#'   Default `2`.
#'
#' @template section_period
#'
#' @references
#' `r format_bib("box1964analysis", "guerrero1993time")`
#'
#' @section Limitations:
#' Inside the `learner` of a [Forecaster] such as [RecursiveForecaster],
#' this PipeOp must come after the PipeOps that compute features from the history of the target,
#' e.g. [mlr_pipeops_fcst.lags].
#' Only the target of the learner is transformed, these features are still computed from the original target.
#' With `lambda = NULL`, each horizon's model of a [DirectForecaster] then estimates its own `lambda`
#' from the rows it is trained on.
#' The forecasts of a [RecursiveForecaster] can then grow without bound over the forecast horizon,
#' because each prediction is transformed back before it becomes a feature of the next step.
#' To transform the features as well, wrap the forecaster with `ppl("targettrafo", ...)`.
#'
#' @export
#' @examplesIf mlr3misc::require_namespaces(c("rpart", "forecast"), quietly = TRUE)
#' \donttest{
#' library(mlr3pipelines)
#' task = tsk("airpassengers")
#' split = partition(task, ratio = 0.8)
#' flrn = as_learner(ppl("targettrafo",
#'   graph = direct_forecaster(lrn("regr.rpart"), lags = 1:3, horizons = length(split$test)),
#'   trafo_pipeop = po("fcst.targetboxcox")
#' ))
#' flrn$train(task, split$train)
#' flrn$predict(task, split$test)
#' }
PipeOpTargetTrafoBoxCox = R6Class(
  "PipeOpTargetTrafoBoxCox",
  inherit = PipeOpTargetTrafo,
  public = list(
    #' @description Initializes a new instance of this Class.
    #' @param id (`character(1)`)\cr
    #'   Identifier of resulting object, default `"fcst.targetboxcox"`.
    #' @param param_vals (named `list()`)\cr
    #'   List of hyperparameter settings, overwriting the hyperparameter settings that would
    #'   otherwise be set during construction. Default `list()`.
    initialize = function(id = "fcst.targetboxcox", param_vals = list()) {
      param_set = ps(
        lambda = p_dbl(default = NULL, special_vals = list(NULL), tags = "train"),
        period = p_uty(default = NULL, custom_check = check_period),
        method = p_fct(c("guerrero", "loglik"), default = "guerrero", tags = c("train", "estimate")),
        lower = p_dbl(default = -1, tags = c("train", "estimate")),
        upper = p_dbl(default = 2, tags = c("train", "estimate"))
      )

      super$initialize(
        id = id,
        param_set = param_set,
        param_vals = param_vals,
        packages = c("mlr3forecast", "mlr3pipelines", "forecast"),
        task_type_in = "TaskFcst",
        tags = "fcst"
      )
    }
  ),

  private = list(
    .get_state = function(task) {
      lambda = self$param_set$get_values(tags = "train")$lambda
      key_cols = task$col_roles$key
      if (!is.null(lambda) || length(key_cols) == 0L) {
        if (is.null(lambda)) {
          lambda = invoke(
            forecast::BoxCox.lambda,
            as.ts(task, period = self$param_set$values$period),
            .args = self$param_set$get_values(tags = "estimate")
          )
        }
        return(list(lambda = lambda))
      }
      target = task$target_names
      period = resolve_period(self$param_set$values$period, task$freq)
      args = self$param_set$get_values(tags = "estimate")
      estimate_lambda = function(y) {
        invoke(forecast::BoxCox.lambda, stats::ts(as.numeric(y), frequency = period), .args = args)
      }
      dt = task$data(cols = c(key_cols, task$col_roles$order, target))
      setorderv(dt, c(key_cols, task$col_roles$order))
      # reserved name, so a key or target named `lambda` cannot collide with the estimates
      lambdas = dt[,
        list(..lambda = estimate_lambda(target)),
        by = key_cols,
        env = list(target = target, key_cols = I(key_cols))
      ]
      list(key_cols = key_cols, lambdas = lambdas)
    },

    .transform = function(task, phase) {
      target = task$target_names
      bc_col = paste0(target, ".bc")
      lambdas = self$state$lambdas
      if (is.null(lambdas)) {
        x = task$data(cols = target)[[1L]]
        new_target = setDT(set_names(list(as.numeric(forecast::BoxCox(x, self$state$lambda))), bc_col))
        task$cbind(new_target)
      } else {
        key_cols = self$state$key_cols
        pk = task$backend$primary_key
        dt = task$backend$data(rows = task$row_ids, cols = c(pk, target, key_cols))
        if (phase == "predict") {
          assert_seen_keys(lambdas, dt, key_cols)
        }
        dt = lambdas[dt, on = key_cols]
        # BoxCox only supports a scalar lambda, so transform each series with its own value
        dt[,
          (bc_col) := as.numeric(forecast::BoxCox(target, ..lambda[1L])),
          by = key_cols,
          env = list(target = target, key_cols = I(key_cols))
        ]
        task$cbind(dt[, c(pk, bc_col), with = FALSE])
      }
      convert_task(task, target = bc_col, drop_original_target = TRUE)
    },

    .train_invert = function(task) {
      # inside a multiplicity, e.g. in ppl("fcst.local"), `self$state` holds all series again at inversion
      insert_named(fcst_invert_state(task), list(state = self$state))
    },

    .invert = function(prediction, predict_phase_state) {
      state = predict_phase_state$state
      response = prediction$data$response
      quantiles = prediction$data$quantiles
      lambdas = state$lambdas

      if (is.null(lambdas)) {
        lambda = state$lambda
        if (!is.null(response)) {
          response = invoke(forecast::InvBoxCox, response, lambda = lambda)
        }
        # Box-Cox is monotonic, so quantiles invert pointwise without crossing
        if (!is.null(quantiles)) {
          inverted_values = invoke(forecast::InvBoxCox, quantiles, lambda = lambda)
        }
      } else {
        key_cols = state$key_cols
        ids = data.table(..row_id = prediction$row_ids, ..pos = seq_along(prediction$row_ids))
        dt = predict_phase_state$layout[ids, on = "..row_id"]
        dt = lambdas[dt, on = key_cols]
        groups = dt[, list(..pos = list(..pos), ..lambda = ..lambda[1L]), by = c(key_cols)]
        inverted_values = quantiles
        for (i in seq_row(groups)) {
          jj = groups$..pos[[i]]
          lambda = groups$..lambda[[i]]
          if (!is.null(response)) {
            response[jj] = as.numeric(forecast::InvBoxCox(response[jj], lambda = lambda))
          }
          if (!is.null(quantiles)) {
            inverted_values[jj, ] = forecast::InvBoxCox(quantiles[jj, , drop = FALSE], lambda = lambda)
          }
        }
      }

      inverted = NULL
      if (!is.null(quantiles)) {
        inverted = matrix(
          inverted_values,
          nrow = nrow(quantiles),
          ncol = ncol(quantiles),
          dimnames = dimnames(quantiles)
        )
        resp_col = attr(quantiles, "response")
        setattr(inverted, "probs", attr(quantiles, "probs"))
        if (length(resp_col) > 0L) {
          setattr(inverted, "response", as.numeric(sub("^q", "", resp_col)))
        }
        response = response %??% inverted[, resp_col]
      }
      PredictionFcst$new(
        row_ids = prediction$row_ids,
        truth = predict_phase_state$truth,
        response = response,
        quantiles = inverted,
        weights = prediction$weights,
        extra = prediction$data$extra,
        col_roles = prediction$data$col_roles
      )
    }
  )
)

#' @include zzz.R
register_po("fcst.targetboxcox", PipeOpTargetTrafoBoxCox)
