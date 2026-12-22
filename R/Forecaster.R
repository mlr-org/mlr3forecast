#' @title Forecast Learner Built from a Regression Learner
#'
#' @description
#' Abstract base class for learners that turn a regression learner into a forecaster,
#' such as [RecursiveForecaster] and [DirectForecaster].
#'
#' A forecaster is usually not constructed directly.
#' It is the learner inside the PipeOps [mlr_pipeops_fcst.recursive] and [mlr_pipeops_fcst.direct],
#' which stand at the end of a graph that describes the features of the history of each series:
#'
#' ```r
#' graph = po("fcst.lags", lags = 1:12) %>>%
#'   po("fcst.rolling", window_sizes = 6L) %>>%
#'   po("fcst.recursive", learner = lrn("regr.rpart"))
#' flrn = as_learner(graph)
#' ```
#'
#' [recursive_forecaster()] and [direct_forecaster()] build such a graph learner from a learner and lags.
#'
#' The PipeOps in front, e.g. [mlr_pipeops_fcst.lags] and [mlr_pipeops_fcst.rolling], compute nothing themselves.
#' They are handed to the forecaster when the graph is trained, see [fcst_descriptor()],
#' and the forecaster owns everything that depends on time.
#' At train time it computes the history features on the training rows
#' and drops the rows whose features are incomplete, i.e., the first rows of each series.
#' At predict time it places the rows to predict after the observations it has stored from training,
#' so that the features see the history of each series.
#' The subclasses differ in how they forecast more than one step ahead.
#'
#' The hyperparameters are those of `learner`.
#'
#' @section Preprocessing:
#' PipeOps that work row by row on the task, e.g. [mlr_pipeops_fcst.fourier] or date features,
#' go in front of the PipeOps that describe the history features.
#' PipeOps that need the history features as columns, e.g. scaling or feature selection,
#' go into `learner`, which can be a graph:
#'
#' ```r
#' graph = po("fcst.lags", lags = 1:12) %>>%
#'   po("fcst.recursive", learner = po("scale") %>>% lrn("regr.lm"))
#' ```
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
#' A target transformation that works row by row, e.g. [mlr_pipeops_fcst.targetscale],
#' can be placed in `learner` with [mlr3pipelines::ppl]`("targettrafo")`.
#' The history features are then computed on the original scale and only the learner sees the transformed target.
#'
#' For a [RecursiveForecaster] and a nonlinear transformation such as the log, wrap the whole graph instead.
#' Inside `learner`, each prediction is transformed back before it becomes a feature of the next step,
#' so the forecasts can grow without bound over the forecast horizon, e.g. those of a linear model.
#'
#' To compute the features on the transformed scale as well, or to use [mlr_pipeops_fcst.targetdiff],
#' wrap the whole graph:
#'
#' ```r
#' flrn = as_learner(ppl("targettrafo",
#'   graph = po("fcst.lags", lags = 1:12) %>>% po("fcst.recursive", learner = lrn("regr.rpart")),
#'   trafo_pipeop = po("fcst.targetdiff", lag = 1L)
#' ))
#' ```
#'
#' Pass the graph and not the graph learner, e.g. `recursive_forecaster(...)$graph`.
#' The result is then a single graph, which keeps the parameter ids short, e.g. `fcst.recursive.cp`,
#' and internal tuning working, see [RecursiveForecaster].
#'
#' @section Quantiles and parallel prediction:
#' A graph learner has no `$quantiles` and `$quantile_response` fields.
#' Set them on `learner` before it is passed to the forecaster,
#' or on the forecaster in the graph, e.g. `flrn$graph$pipeops$fcst.recursive$learner$quantiles`.
#'
#' With `$parallel_predict` of a graph learner, every chunk of rows is forecast on its own.
#' This gives the same predictions, but a [RecursiveForecaster] repeats the steps before each chunk,
#' which fails if the task has features apart from the order and key columns.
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
      predict_type = NULL,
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
      if (!is.null(predict_type)) {
        self$predict_type = predict_type
      }
    },

    #' @description
    #' Printer.
    #' @param ... (ignored).
    print = function(...) {
      super$print()
      features = if (is.null(self$model)) private$.features else self$model$features
      if (length(features) > 0L) {
        cat_cli(cli::cli_li("Features: {map_chr(features, 'id')}"))
      }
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
    #' @field features (list of [PipeOpFcstHistory])\cr
    #' The PipeOps that describe the features of the history of each series the next training computes,
    #' in the order they are applied.
    #' [mlr_pipeops_fcst.recursive] and [mlr_pipeops_fcst.direct] set this field for the duration of the training
    #' to the PipeOps in front of them, and error if it is already set.
    #' The features a trained forecaster uses are stored in its model.
    features = function(rhs) {
      if (missing(rhs)) {
        return(private$.features)
      }
      private$.features = map(assert_history_features(rhs), function(feature) feature$clone(deep = TRUE))
    },

    #' @field learner ([mlr3::Learner])\cr
    #' The untrained regression learner.
    #' Read-only.
    learner = function(rhs) {
      assert_ro_binding(rhs)
      private$.learner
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
      calculate_hash(super$hash, map_chr(private$.features, "hash"), private$.learner$phash, private$.extra_hash())
    },

    #' @field phash (`character(1)`)\cr
    #' Hash (unique identifier) for this partial object, excluding the hyperparameter values.
    #' Read-only.
    phash = function(rhs) {
      assert_ro_binding(rhs)
      calculate_hash(super$phash, map_chr(private$.features, "phash"), private$.learner$phash, private$.extra_hash())
    }
  ),

  private = list(
    # the PipeOps that describe the features of the history, and the regression learner fitted on them
    .features = list(),
    .learner = NULL,

    deep_clone = function(name, value) {
      switch(
        name,
        .features = map(value, function(feature) feature$clone(deep = TRUE)),
        .learner = value$clone(deep = TRUE),
        # the hyperparameters are those of the cloned learner
        .param_set = NULL,
        state = {
          value = super$deep_clone(name, value)
          if (inherits(value$model, "forecaster_model")) {
            value$model$features = map(value$model$features, function(feature) feature$clone(deep = TRUE))
          }
          value
        },
        super$deep_clone(name, value)
      )
    },

    .extra_hash = function() {
      NULL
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
      fitted = rep.int(TRUE, nrow(frame))
      valid = task$internal_valid_task
      if (!is.null(valid)) {
        # validation rows are observed history that forecasts continue from
        valid_frame = fcst_frame(valid, meta)[!frame, on = c(meta$key, meta$order)]
        fitted = rep.int(c(TRUE, FALSE), c(nrow(frame), nrow(valid_frame)))
        frame = rbindlist(list(frame, valid_frame), use.names = TRUE, fill = TRUE)
      }
      set(frame, j = "..fitted", value = fitted)
      index = fcst_frame_index(frame, meta)
      set(index, j = "fitted", value = frame[["..fitted"]])
      history = frame[, setdiff(names(frame), meta$weights), with = FALSE]
      set(frame, j = "..fitted", value = NULL)
      frame_task = fcst_frame_task(frame, meta)

      # the model gets its own features, so that changing `$features` afterwards does not change it
      features = map(private$.features, function(feature) feature$clone(deep = TRUE))
      learner = private$.learner
      on.exit({
        learner$state = NULL
      })

      feat = private$.featurize(frame_task, seq_row(index), features)
      learners = if (length(feat$task$feature_names) > 0L) {
        private$.fit(feat, index)
      } else {
        # learners that need features fail with errors that do not mention that there are none
        tryCatch(private$.fit(feat, index), error = function(e) {
          error_input(
            "Learner '%s' failed to train without features. Add features of the history, e.g. with po(\"fcst.lags\") in front of po(\"fcst.recursive\") or po(\"fcst.direct\").",
            learner$id,
            parent = e
          )
        })
      }

      set_class(
        list(features = features, learners = learners, history = history, meta = meta),
        c("forecaster_model", "list")
      )
    },

    .predict = function(task) {
      model = self$model
      meta = model$meta
      by = c(meta$key, meta$order)

      request = fcst_frame(task, meta, weights = FALSE)
      if (anyDuplicated(request, by = by) > 0L) {
        error_input("Task '%s' has several rows for the same time point of a series.", task$id)
      }
      history = copy(model$history)
      if (length(meta$key) > 0L) {
        assert_seen_keys(unique(history[, meta$key, with = FALSE]), request, meta$key)
      }

      # rows the learner was fitted on get fitted values,
      # all other rows are forecast from the known rows before them
      rows = history[request, on = by, which = TRUE]
      fitted = !is.na(rows) & history[["..fitted"]][rows]
      req = rep.int(NA_integer_, nrow(history))
      req[rows[fitted]] = which(fitted)
      set(history, j = "..req", value = req)
      set(history, j = "..known", value = TRUE)
      held_out = rows[!fitted & !is.na(rows)]
      if (length(held_out) > 0L) {
        history = history[-held_out]
      }
      unknown = request[!fitted]
      set(unknown, j = meta$target, value = NA_real_)
      set(unknown, j = "..req", value = which(!fitted))
      set(unknown, j = "..known", value = FALSE)
      set(unknown, j = "..fitted", value = FALSE)
      frame = rbindlist(list(history, unknown), use.names = TRUE, fill = TRUE)
      index = private$.predict_index(frame, meta)

      if (!all(index$known)) {
        padding = fcst_padding(frame, index, meta, private$.padding_steps)
        if (!is.null(padding)) {
          private$.assert_padding(padding, meta)
          set(padding, j = "..req", value = NA_integer_)
          set(padding, j = "..known", value = FALSE)
          set(padding, j = "..fitted", value = FALSE)
          frame = rbindlist(list(frame, padding), use.names = TRUE, fill = TRUE)
          index = private$.predict_index(frame, meta)
        }
      }
      set(frame, j = c("..req", "..known", "..fitted"), value = NULL)
      frame_task = fcst_frame_task(frame, meta)

      learner = private$.learner
      on.exit({
        learner$state = NULL
      })

      preds = list()
      ids = which(index$fitted & !is.na(index$req))
      if (length(ids) > 0L) {
        # as during training, the features of fitted rows only see fitted rows
        feat = private$.featurize(frame_task, which(index$fitted))
        fit = private$.fitted_learner()
        preds = list(private$.predict_rows(feat, index, ids, fit$i, fit$shift))
      }
      if (any(!index$known & !is.na(index$req))) {
        preds = c(preds, private$.forecast(frame, frame_task, index, meta))
      }

      requested = which(!is.na(index$req))
      out = reorder_prediction(do.call(c, preds), requested[order(index$req[requested])])
      fcst_finalize_prediction(out, task, meta$target, meta$order, meta$key)
    },

    # sorts the frame and returns, for each of its rows, the series, the grid step, the bookkeeping columns,
    # the row of the last known observation at or before it ("origin"), and the number of steps since then ("h")
    .predict_index = function(frame, meta) {
      index = fcst_frame_index(frame, meta)
      set(index, j = "known", value = frame[["..known"]])
      set(index, j = "fitted", value = frame[["..fitted"]])
      set(index, j = "req", value = frame[["..req"]])
      set(index, j = "origin", value = fcst_origin_rows(index))
      set(index, j = "h", value = as.integer(index$step - index$step[index$origin]))

      lost = which(is.na(index$origin))
      if (length(lost) > 0L) {
        if (length(meta$key) == 0L) {
          error_input("No training rows before the rows to predict.")
        }
        keys = unique(frame[lost, meta$key, with = FALSE])
        error_input(
          "No training rows before the rows to predict for key group(s) %s.",
          str_collapse(key_labels(keys), quote = "'")
        )
      }
      index
    },

    # the task with the rows `rows` and the history features computed among them, and the names of these features
    .featurize = function(task, rows, features = self$model$features) {
      input = task$clone()
      input$row_roles$use = rows
      output = input
      for (feature in features) {
        output = feature$transform(output)
        if (!inherits(output, "Task") || output$nrow != length(rows)) {
          error_input("PipeOp '%s' must return a Task with the rows it received.", feature$id)
        }
      }
      list(task = output, cols = setdiff(output$feature_names, task$feature_names))
    },

    # prediction of the `i`-th fitted learner for the rows `ids`, which takes the history features
    # from the row `shift` steps earlier
    .predict_rows = function(feat, index, ids, i = 1L, shift = 0L) {
      learner = private$.learner
      learner$state = self$model$learners[[i]]
      task = fcst_learner_task(feat, index, ids, shift)
      as_prediction_fcst(learner$predict(task))
    },

    .fitted_learner = function() {
      list(i = 1L, shift = 0L)
    },

    .padding_steps = function(h) {
      integer()
    },

    .assert_padding = function(padding, meta) {
      NULL
    },

    .fit = function(feat, index) {
      stopf("Abstract.")
    },

    .forecast = function(frame, task, index, meta) {
      stopf("Abstract.")
    }
  )
)

# training rows among `ids` whose history features are complete
fcst_train_rows = function(task, hist_cols, ids = task$row_ids, warn = TRUE) {
  kept = fcst_complete_rows(task, hist_cols, ids)
  if (length(kept) == 0L) {
    error_input("The series is too short for the requested lags or window sizes.")
  }
  key_cols = task$col_roles$key
  if (warn && length(key_cols) > 0L && length(kept) < length(ids)) {
    keys = task$data(rows = ids, cols = key_cols)
    dropped = unique(keys)[!keys[match(kept, ids)], on = key_cols]
    if (nrow(dropped) > 0L) {
      warning_input(
        "Dropped %i series too short for the requested lags/windows: %s.",
        nrow(dropped),
        str_collapse(key_labels(dropped), quote = "'")
      )
    }
  }
  kept
}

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
#' For a forecaster inside a graph learner, e.g. one made by [recursive_forecaster()],
#' call [mlr3::set_validate()] on the graph learner, which configures the forecaster as well.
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
  default_fallback(learner$learner, ...)
}
