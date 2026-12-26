#' @title Forecast Learner Built from a Regression Learner
#'
#' @description
#' Abstract base class for learners that turn a regression learner into a forecaster,
#' such as [RecursiveForecaster] and [DirectForecaster].
#'
#' A forecaster wraps a learner, which is usually a graph that computes features from the history of each series,
#' e.g. with [mlr_pipeops_fcst.lags] and [mlr_pipeops_fcst.rolling]:
#'
#' ```r
#' graph = po("fcst.lags", lags = 1:12) %>>%
#'   po("fcst.rolling", window_sizes = 6L) %>>%
#'   lrn("regr.rpart")
#' flrn = recursive_forecaster(graph)
#' ```
#'
#' The forecaster owns everything that depends on time.
#' It stores the observations of the training, and places the rows to predict after them.
#' With each task it passes to `learner`, it supplies the observations the features may use,
#' see the fields `$history` and `$horizon` of [TaskFcst].
#' The subclasses differ in how they forecast more than one step ahead.
#'
#' @section Preprocessing:
#' `learner` can contain any PipeOps that work on a task.
#' PipeOps that need the features of the history, e.g. to scale or to select them,
#' come after the PipeOps that compute them:
#'
#' ```r
#' graph = po("fcst.lags", lags = 1:12) %>>% po("scale") %>>% lrn("regr.lm")
#' ```
#'
#' @section Tuning:
#' The hyperparameters are those of `learner`, so the features and the regression learner can be tuned together:
#'
#' ```r
#' graph = po("fcst.lags", lags = to_tune(p_int(1, 12, trafo = seq_len))) %>>%
#'   lrn("regr.rpart", cp = to_tune(0.001, 0.1))
#' at = auto_tuner(tnr("random_search"), recursive_forecaster(graph), rsmp("fcst.cv"), term_evals = 10)
#' ```
#'
#' This scores forecasts over the horizon of the resampling.
#' An `AutoTuner` can also be the `learner` of a forecaster.
#' It then compares predictions from the observed history,
#' i.e., one step ahead for a [RecursiveForecaster] and `h` steps ahead for horizon `h` of a [DirectForecaster],
#' which tunes each horizon separately.
#'
#' @section Rows to predict:
#' Rows the learner was fitted on get fitted values:
#' their features are computed from the observed history, as during training.
#' All other rows are forecast from the last observation before them.
#' These are usually the rows that follow the training data,
#' but can also be rows in a gap of the training data.
#' Rows used for validation are known observations, forecasts start after them.
#'
#' Rows whose features are incomplete because too few observations precede them are passed on with missing values,
#' so they can only be predicted if `learner` supports missing values, e.g. by imputing them.
#'
#' @section Target transformations:
#' A target transformation after the PipeOps that compute the features of the history,
#' e.g. [mlr_pipeops_fcst.targetscale], leaves these features on the original scale:
#'
#' ```r
#' graph = po("fcst.lags", lags = 1:12) %>>%
#'   ppl("targettrafo", graph = lrn("regr.rpart"), trafo_pipeop = po("fcst.targetscale"))
#' flrn = recursive_forecaster(graph)
#' ```
#'
#' For a [RecursiveForecaster] and a nonlinear transformation such as the log, put it around the forecaster instead.
#' Inside `learner`, each prediction is transformed back before it becomes a feature of the next step,
#' so the forecasts can grow without bound over the forecast horizon, e.g. those of a linear model.
#'
#' To compute the features on the transformed scale as well, or to use [mlr_pipeops_fcst.targetdiff],
#' put the transformation around the forecaster:
#'
#' ```r
#' flrn = as_learner(ppl("targettrafo",
#'   graph = recursive_forecaster(lrn("regr.rpart"), lags = 1:12),
#'   trafo_pipeop = po("fcst.targetdiff", lag = 1L)
#' ))
#' ```
#'
#' @section Model:
#' The `$model` is an object of class `"forecaster_model"`, a list with the elements:
#'
#' * `learners` :: `list()`\cr
#'   The `$state` of each fitted learner.
#'   Use `$learner_model` to get the fitted learners.
#' * `history` :: [data.table::data.table()]\cr
#'   The rows of the training and validation data.
#' * `meta` :: named `list()`\cr
#'   The columns and the frequency of the training task.
#'
#' @template param_forecaster
#'
#' @export
Forecaster = R6Class(
  "Forecaster",
  inherit = Learner,
  public = list(
    #' @description
    #' Creates a new instance of this [R6][R6::R6Class] class.
    #' This is an abstract class, use [RecursiveForecaster] or [DirectForecaster] instead.
    #' @param suffix (`character(1)`)\cr
    #'   Suffix of the default `id`.
    #' @param exclude_properties (`character()`)\cr
    #'   Properties of `learner` the forecaster does not take over.
    #' @param man (`character(1)`)\cr
    #'   String in the format `[pkg]::[topic]` pointing to a manual page for this object.
    initialize = function(
      learner,
      suffix,
      id = NULL,
      exclude_properties = character(),
      man = NA_character_
    ) {
      private$.learner = fcst_regr_learner(learner)
      inner = private$.learner

      super$initialize(
        id = id %??% paste0(inner$id, ".", suffix),
        task_type = "fcst",
        param_set = inner$param_set,
        predict_types = inner$predict_types,
        feature_types = inner$feature_types,
        # GraphLearner advertises hotstart it does not implement
        properties = setdiff(inner$properties, c("hotstart_backward", "hotstart_forward", exclude_properties)),
        packages = unique(c("mlr3forecast", "mlr3pipelines", inner$packages)),
        man = man
      )
      private$.predict_type = inner$predict_type
    },

    #' @description
    #' Not supported, because the features of a row depend on the rows before it.
    #' Use `$predict_newdata()` or [forecast()] instead.
    #' @param newdata (ignored).
    #' @param task (ignored).
    predict_newdata_fast = function(newdata, task = NULL) {
      error_predict_newdata_fast(self)
    },

    #' @description
    #' Marshals the model.
    #' @param ... (any)\cr
    #'   Additional arguments passed to [mlr3::marshal_model()].
    marshal = function(...) {
      learner_marshal(.learner = self, ...)
    },

    #' @description
    #' Unmarshals the model.
    #' @param ... (any)\cr
    #'   Additional arguments passed to [mlr3::unmarshal_model()].
    unmarshal = function(...) {
      learner_unmarshal(.learner = self, ...)
    },

    #' @description
    #' Feature importance of the fitted learner.
    #' A forecaster with several fitted learners, e.g. [DirectForecaster], returns a named list with one element each.
    #' @return Named `numeric()` or named `list()`.
    importance = function() {
      private$.per_learner(function(learner) learner$importance())
    },

    #' @description
    #' Features selected by the fitted learner.
    #' A forecaster with several fitted learners, e.g. [DirectForecaster], returns a named list with one element each.
    #' @return `character()` or named `list()`.
    selected_features = function() {
      private$.per_learner(function(learner) learner$selected_features())
    },

    #' @description
    #' Out-of-bag error of the fitted learner.
    #' A forecaster with several fitted learners, e.g. [DirectForecaster], returns a named list with one element each.
    #' @return `numeric(1)` or named `list()`.
    oob_error = function() {
      private$.per_learner(function(learner) learner$oob_error())
    }
  ),

  active = list(
    #' @field learner ([mlr3::Learner])\cr
    #' The untrained regression learner.
    #' Read-only.
    learner = function(rhs) {
      assert_ro_binding(rhs)
      private$.learner
    },

    #' @field learner_model ([mlr3::Learner])\cr
    #' The fitted regression learner, `NULL` if the forecaster is not trained.
    #' A forecaster with several fitted learners, e.g. [DirectForecaster], returns a named list with one element each.
    #' Read-only.
    learner_model = function(rhs) {
      assert_ro_binding(rhs)
      if (is.null(self$model)) {
        return()
      }
      private$.per_learner(identity)
    },

    #' @field native_model (any)\cr
    #' The fitted model of the base learner, `NULL` if the forecaster is not trained.
    #' A forecaster with several fitted learners, e.g. [DirectForecaster], returns a named list with one element each.
    #' Read-only.
    native_model = function(rhs) {
      assert_ro_binding(rhs)
      if (is.null(self$model)) {
        return()
      }
      private$.per_learner(function(learner) learner$base_learner()$native_model)
    },

    #' @field param_set ([paradox::ParamSet])\cr
    #' The hyperparameters of `learner`.
    param_set = function(rhs) {
      param_set = private$.learner$param_set
      if (!missing(rhs) && !identical(rhs, param_set)) {
        error_input("param_set is read-only.")
      }
      param_set
    },

    #' @field predict_type (`character(1)`)\cr
    #' Stores the currently active predict type, e.g. `"response"`.
    #' Must be an element of `$predict_types`.
    #' Defaults to the predict type of `learner`.
    predict_type = function(rhs) {
      if (missing(rhs)) {
        return(private$.predict_type)
      }
      if (rhs %nin% self$predict_types) {
        error_config("Learner '%s' does not support predict type '%s'.", self$id, rhs)
      }
      private$.learner$predict_type = rhs
      private$.predict_type = rhs
    },

    #' @field quantiles (`numeric()`)\cr
    #' Numeric vector of probabilities to be used while predicting quantiles.
    quantiles = function(rhs) {
      if (missing(rhs)) {
        return(get_quantile_field(private$.learner, "quantiles", self$id))
      }
      set_quantile_field(private$.learner, "quantiles", rhs, self$id)
    },

    #' @field quantile_response (`numeric(1)`)\cr
    #' The quantile to be used as response.
    quantile_response = function(rhs) {
      if (missing(rhs)) {
        return(get_quantile_field(private$.learner, "quantile_response", self$id))
      }
      set_quantile_field(private$.learner, "quantile_response", rhs, self$id)
    },

    #' @field marshaled (`logical(1)`)\cr
    #' Whether the model is marshaled.
    #' Read-only.
    marshaled = function(rhs) {
      assert_ro_binding(rhs)
      learner_marshaled(self)
    },

    #' @field hash (`character(1)`)\cr
    #' Hash (unique identifier) for this object.
    #' Read-only.
    hash = function(rhs) {
      assert_ro_binding(rhs)
      calculate_hash(super$hash, private$.learner$hash)
    },

    #' @field phash (`character(1)`)\cr
    #' Hash (unique identifier) for this partial object, excluding the hyperparameter values.
    #' Read-only.
    phash = function(rhs) {
      assert_ro_binding(rhs)
      calculate_hash(super$phash, private$.learner$phash)
    }
  ),

  private = list(
    .learner = NULL,

    deep_clone = function(name, value) {
      switch(
        name,
        .learner = value$clone(deep = TRUE),
        # the hyperparameters are those of the cloned learner
        .param_set = NULL,
        super$deep_clone(name, value)
      )
    },

    .base_learner = function(recursive = Inf) {
      if (recursive <= 0) {
        return(self)
      }
      learner = if (is.null(self$model) || isTRUE(self$marshaled)) private$.learner else private$.trained_learner(1L)
      learner$base_learner(recursive - 1)
    },

    .trained_learner = function(i) {
      learner = private$.learner$clone(deep = TRUE)
      learner$state = self$model$learners[[i]]
      learner
    },

    .per_learner = function(fn) {
      assert_has_model(self)
      states = self$model$learners
      out = map(seq_along(states), function(i) fn(private$.trained_learner(i)))
      if (is.null(names(states))) out[[1L]] else set_names(out, names(states))
    },

    .train = function(task) {
      meta = fcst_meta(task)
      frame = fcst_frame(task, meta)
      set(frame, j = "..fitted", value = TRUE)
      valid_task = task$internal_valid_task
      if (!is.null(valid_task)) {
        # validation rows are known observations that forecasts continue from
        valid_frame = fcst_frame(valid_task, meta)[!frame, on = c(meta$key, meta$order)]
        set(valid_frame, j = "..fitted", value = FALSE)
        frame = rbindlist(list(frame, valid_frame), use.names = TRUE, fill = TRUE)
      }
      setorderv(frame, c(meta$key, meta$order))
      history = frame[, setdiff(names(frame), meta$weights), with = FALSE]
      valid_ids = which(!frame[["..fitted"]])
      set(frame, j = "..fitted", value = NULL)

      learner_task = fcst_frame_task(frame, meta)
      learner_task$history = fcst_observations(learner_task)
      if (length(valid_ids) > 0L) {
        learner_task$internal_valid_task = valid_ids
      }

      learner = private$.learner
      on.exit({
        learner$state = NULL
      })
      learners = if (length(learner_task$feature_names) > 0L || length(history_pipeops(learner)) > 0L) {
        private$.fit(learner_task)
      } else {
        # learners that need features fail with errors that do not mention that there are none
        tryCatch(private$.fit(learner_task), error = function(e) {
          error_input(
            "Learner '%s' failed to train without features. Add features of the history, e.g. with the argument `lags` of recursive_forecaster() and direct_forecaster(), or with po(\"fcst.lags\") in front of the learner.",
            learner$id,
            parent = e
          )
        })
      }

      set_class(list(learners = learners, history = history, meta = meta), c("forecaster_model", "list"))
    },

    .predict = function(task) {
      history = self$model$history
      meta = self$model$meta
      by = c(meta$key, meta$order)

      request = fcst_frame(task, meta, weights = FALSE)
      if (anyDuplicated(request, by = by) > 0L) {
        error_input("Task '%s' has several rows for the same time point of a series.", task$id)
      }
      if (length(meta$key) > 0L) {
        assert_seen_keys(unique(history[, meta$key, with = FALSE]), request, meta$key)
      }

      learner = private$.learner
      on.exit({
        learner$state = NULL
      })

      # rows the learner was fitted on get fitted values,
      # all other rows are forecast from the known rows before them
      rows = history[request, on = by, which = TRUE]
      fitted = !is.na(rows) & history[["..fitted"]][rows]
      preds = list()
      if (any(fitted)) {
        frame_task = fcst_frame_task(copy(history), meta)
        prediction = private$.predict_rows(frame_task, rows[fitted], seq_row(history), private$.fitted_horizon())
        req = rep.int(NA_integer_, nrow(history))
        req[rows[fitted]] = which(fitted)
        preds = list(renumber_prediction(prediction, req))
      }
      if (!all(fitted)) {
        frame = history[!request[!fitted], on = by]
        set(frame, j = "..known", value = TRUE)
        unknown = request[!fitted]
        set(unknown, j = meta$target, value = NA_real_)
        set(unknown, j = "..known", value = FALSE)
        set(unknown, j = "..req", value = which(!fitted))
        frame = rbindlist(list(frame, unknown), use.names = TRUE, fill = TRUE)
        preds = c(preds, private$.forecast(frame, meta))
      }

      out = reorder_prediction(do.call(c, preds), seq_row(request))
      fcst_finalize_prediction(out, task, meta$target, meta$order, meta$key)
    },

    # prediction of the `i`-th fitted learner for the rows `rows`, `horizon` steps ahead of the rows `history`
    .predict_rows = function(task, rows, history, horizon = 1L, i = 1L) {
      learner = private$.learner
      learner$state = self$model$learners[[i]]
      as_prediction_fcst(learner$predict(fcst_learner_task(task, rows, history, horizon)))
    },

    # state of the learner fitted on the task
    .train_learner = function(task) {
      learner = private$.learner
      learner$train(task, joined_rows(learner, task))
      learner$state
    },

    # the number of steps ahead that the first learner was fitted for, which predicts the fitted values
    .fitted_horizon = function() {
      1L
    },

    # returns the list of the states of the learners fitted on the task
    .fit = function(task) {
      stopf("Abstract.")
    },

    # Returns a list of predictions for the rows of the frame that are not known, see fcst_frame_index().
    # Their row ids are the values in "..req", rows without one do not need a prediction.
    .forecast = function(frame, meta) {
      stopf("Abstract.")
    }
  )
)

#' @export
#' @method print forecaster_model
print.forecaster_model = function(x, ...) {
  cat_cli({
    cli::cli_text("<forecaster_model>")
    cli::cli_li("Target: {x$meta$target}")
    cli::cli_li("Frequency: {x$meta$freq}")
    cli::cli_li("Training rows: {sum(x$history[['..fitted']])}")
    if (!is.null(names(x$learners))) {
      cli::cli_li("Horizon models: {length(x$learners)}")
    }
  })
  invisible(x)
}

#' @export
#' @method marshal_model forecaster_model
marshal_model.forecaster_model = function(model, inplace = FALSE, ...) {
  models = map(model$learners, function(state) marshal_model(state$model, inplace = inplace, ...))
  if (!some(models, is_marshaled_model)) {
    return(model)
  }
  learners = pmap(list(state = model$learners, model = models), function(state, model) {
    insert_named(state, list(model = model))
  })
  set_class(
    list(
      marshaled = insert_named(model, list(learners = set_names(learners, names(model$learners)))),
      packages = c("mlr3pipelines", "mlr3forecast")
    ),
    c(paste0(class(model), "_marshaled"), "marshaled")
  )
}

#' @export
#' @method unmarshal_model forecaster_model_marshaled
unmarshal_model.forecaster_model_marshaled = function(model, inplace = FALSE, ...) {
  out = model$marshaled
  out$learners = map(out$learners, function(state) {
    insert_named(state, list(model = unmarshal_model(state$model, inplace = inplace, ...)))
  })
  set_class(out, c("forecaster_model", "list"))
}

#' @title Configure Validation for a Forecaster
#'
#' @description
#' Sets the `$validate` field of the forecaster, which controls how the validation data is constructed,
#' and configures its `learner` to use that data.
#' See [mlr3::Learner] for the meaning of `validate`.
#' Errors if the forecaster does not support validation.
#'
#' For a forecaster inside a graph learner, call [mlr3::set_validate()] on the graph learner,
#' which configures the forecaster as well.
#'
#' A numeric ratio is split chronologically per key (via [`partition()`][mlr3::partition]),
#' so the validation set is always the most recent fraction of each series.
#' The validation rows get their features from the observed history,
#' so the validation scores measure one-step-ahead accuracy.
#'
#' @param learner ([Forecaster])\cr
#'   The forecaster to configure.
#' @param validate (`numeric(1)` | `"predefined"` | `"test"` | `NULL`)\cr
#'   How to construct the internal validation data.
#' @param ... (any)\cr
#'   Additional arguments passed to [mlr3::set_validate()] of `learner`.
#'
#' @return The modified [Forecaster], invisibly.
#' @export
#' @examplesIf mlr3misc::require_namespaces("rpart", quietly = TRUE)
#' learner = RecursiveForecaster$new(lrn("regr.rpart"))
#' "validation" %in% learner$properties
set_validate.Forecaster = function(learner, validate, ...) {
  if ("validation" %nin% learner$properties) {
    error_input("Learner '%s' does not support validation.", learner$id)
  }
  assert_validate(validate)
  set_validate(get_private(learner)$.learner, validate = if (!is.null(validate)) "predefined", ...)
  learner$validate = validate
  invisible(learner)
}

#' @export
default_fallback.Forecaster = function(learner, ...) {
  fields = c("predict_type", "quantiles", "quantile_response")
  args = map(set_names(fields), function(field) learner[[field]])
  invoke(lrn, "regr.featureless", .args = discard(args, is.null))
}
