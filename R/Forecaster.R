#' @title Forecast Learner Built from a Regression Learner
#'
#' @description
#' Abstract base class for learners that turn a regression learner into a forecaster,
#' such as [RecursiveForecaster] and [DirectForecaster].
#'
#' A forecaster is built from a regression learner,
#' or from a [mlr3pipelines::Graph] that ends in one and starts with the PipeOps
#' that derive features from the history of each series,
#' e.g. [mlr_pipeops_fcst.lags] and [mlr_pipeops_fcst.rolling]:
#'
#' ```r
#' graph = po("fcst.lags", lags = 1:12) %>>% po("datefeatures") %>>% lrn("regr.rpart")
#' flrn = RecursiveForecaster$new(graph)
#' ```
#'
#' The forecaster owns everything that depends on time.
#' At train time it computes the history features on the training rows
#' and drops the rows whose features are incomplete, i.e., the first rows of each series.
#' At predict time it places the rows to predict after the observations it has stored from training,
#' so that the features see the history of each series.
#' The subclasses differ in how they forecast more than one step ahead.
#'
#' The hyperparameters are those of the PipeOps in the graph, prefixed with their ids,
#' e.g. `fcst.lags.lags` and `regr.rpart.cp`.
#'
#' @section Graph:
#' The forecaster does not run the graph as a whole, as a graph can neither see the rows before those it is given
#' nor feed predictions back into its features.
#' It splits the graph into two parts instead:
#'
#' * The first part computes the features from the history of each series and is available as `$features`.
#'   It consists of the PipeOps with a `lookback` field, i.e., [mlr_pipeops_fcst.lags] and [mlr_pipeops_fcst.rolling],
#'   and, if these are in parallel branches, the PipeOps up to the one that joins them,
#'   e.g. [mlr3pipelines::PipeOpFeatureUnion].
#'   The forecaster runs this part on the history of the series.
#' * The rest of the graph is fitted like a [mlr3pipelines::GraphLearner] on the rows to fit or predict.
#'
#' `$graph` is the whole graph and `$learner` the regression learner at its end.
#'
#' For this to work, the PipeOps that compute features from the history must come first in the graph.
#' A graph in which other PipeOps come before them or run in a branch parallel to them is rejected.
#' Everything else, e.g. [mlr_pipeops_fcst.fourier], date features, scaling, or a target transformation,
#' goes behind them.
#'
#' A custom PipeOp is treated as computing features from the history if it has a field `lookback`
#' with the number of steps its features reach back, `Inf` for the whole series.
#' Its features of a row may only depend on earlier rows of the series, and it must keep the rows it receives.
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
#' can be placed in the graph around the learner with [mlr3pipelines::ppl]`("targettrafo")`.
#' The history features are then computed on the original scale and only the learner sees the transformed target.
#' To compute the features on the transformed scale as well, or to use [mlr_pipeops_fcst.targetdiff],
#' wrap the forecaster itself:
#'
#' ```r
#' flrn = as_learner(ppl("targettrafo",
#'   graph = RecursiveForecaster$new(lrn("regr.rpart"), lags = 1:12),
#'   trafo_pipeop = po("fcst.targetdiff", lag = 1L)
#' ))
#' ```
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
      lags = NULL,
      id = NULL,
      param_vals = list(),
      predict_type = NULL,
      exclude_properties = character(),
      man = NA_character_
    ) {
      parts = fcst_split_learner(learner, lags)
      private$.features = parts$features
      private$.learner = parts$learner
      private$.edges = parts$edges
      inner = private$.learner

      super$initialize(
        id = id %??% paste0(inner$id, ".", suffix),
        task_type = "fcst",
        param_set = private$.make_param_set(),
        predict_types = inner$predict_types,
        feature_types = inner$feature_types,
        # GraphLearner advertises hotstart it does not implement
        properties = setdiff(inner$properties, c("hotstart_backward", "hotstart_forward", exclude_properties)),
        packages = unique(c("mlr3forecast", private$.features$packages, inner$packages)),
        man = man
      )
      assert_list(param_vals, names = "unique")
      if (length(param_vals) > 0L) {
        self$param_set$values = insert_named(self$param_set$values, param_vals)
      }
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
      if (!is.null(private$.features)) {
        cat_cli(cli::cli_li("Features: {private$.features$ids()}"))
      }
      lags = self$lags
      if (!is.null(lags)) {
        cat_cli(cli::cli_li("Lags: {lags}"))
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
    #' @field graph ([mlr3pipelines::Graph])\cr
    #' The untrained graph of the forecaster, including the [mlr_pipeops_fcst.lags] PipeOp added by `lags`.
    #' Read-only.
    graph = function(rhs) {
      assert_ro_binding(rhs)
      if (is.null(private$.graph)) {
        pipeops = c(private$.features$pipeops, private$.learner$graph$pipeops)
        private$.graph = fcst_build_graph(pipeops, private$.edges)
      }
      private$.graph
    },

    #' @field features ([mlr3pipelines::Graph] | `NULL`)\cr
    #' The first part of `$graph`, which derives features from the history of each series,
    #' `NULL` if there is none.
    #' Read-only.
    features = function(rhs) {
      assert_ro_binding(rhs)
      private$.features
    },

    #' @field learner ([mlr3::Learner])\cr
    #' The untrained base regression learner at the end of `$graph`.
    #' Read-only.
    learner = function(rhs) {
      assert_ro_binding(rhs)
      private$.learner$base_learner()
    },

    #' @field lags (`integer()` | `NULL`)\cr
    #' The lags of [mlr_pipeops_fcst.lags] in the graph, `NULL` if there is none.
    #' Read-only.
    lags = function(rhs) {
      assert_ro_binding(rhs)
      graph_lags(private$.features)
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
    #' The hyperparameters of the PipeOps in the graph.
    param_set = function(rhs) {
      if (is.null(private$.param_set)) {
        private$.param_set = private$.make_param_set()
      }
      if (!missing(rhs) && !identical(rhs, private$.param_set)) {
        error_input("param_set is read-only.")
      }
      private$.param_set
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
        return(get_graph_quantile_field(private$.learner$graph, "quantiles", self$id))
      }
      set_graph_quantile_field(private$.learner$graph, "quantiles", rhs, self$id)
    },

    #' @field quantile_response (`numeric(1)`)\cr
    #' The quantile to be used as response.
    quantile_response = function(rhs) {
      if (missing(rhs)) {
        return(get_graph_quantile_field(private$.learner$graph, "quantile_response", self$id))
      }
      set_graph_quantile_field(private$.learner$graph, "quantile_response", rhs, self$id)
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
      calculate_hash(super$hash, private$.features$phash, private$.learner$phash, private$.extra_hash())
    },

    #' @field phash (`character(1)`)\cr
    #' Hash (unique identifier) for this partial object, excluding the hyperparameter values.
    #' Read-only.
    phash = function(rhs) {
      assert_ro_binding(rhs)
      calculate_hash(super$phash, private$.features$phash, private$.learner$phash, private$.extra_hash())
    }
  ),

  private = list(
    # the PipeOps of the graph that compute features from the history of the series,
    # the rest of the graph as a GraphLearner, and the edges of the whole graph
    .features = NULL,
    .learner = NULL,
    .edges = NULL,
    .graph = NULL,

    deep_clone = function(name, value) {
      switch(
        name,
        .features = if (!is.null(value)) value$clone(deep = TRUE),
        .learner = value$clone(deep = TRUE),
        # rebuilt on demand from the cloned parts
        .param_set = NULL,
        .graph = NULL,
        super$deep_clone(name, value)
      )
    },

    .make_param_set = function() {
      # one flat collection over the PipeOps, internal tuning needs the values of the set that owns a parameter
      pipeops = c(private$.features$pipeops, private$.learner$graph$pipeops)
      ParamSetCollection$new(map(pipeops, "param_set"))
    },

    .extra_hash = function() {
      NULL
    },

    .base_learner = function(recursive = Inf) {
      # the GraphLearner around the learner is transparent, so base_learner(1) is the learner the user passed
      if (recursive <= 0) {
        return(self)
      }
      learner = if (is.null(self$model) || isTRUE(self$marshaled)) private$.learner else private$.trained_learner(1L)
      learner$base_learner(recursive)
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

      graph = private$.features
      learner = private$.learner
      on.exit({
        if (!is.null(graph)) {
          graph$state = NULL
        }
        learner$state = NULL
      })

      # the features graph is fitted on the training rows only
      feat = private$.featurize(frame_task, which(index$fitted), train = TRUE)
      if (!all(index$fitted)) {
        feat = private$.featurize(frame_task, seq_row(index))
      }
      learners = private$.fit(feat, index)

      set_class(
        list(features = graph$state, learners = learners, history = history, meta = meta),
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

      graph = private$.features
      learner = private$.learner
      on.exit({
        if (!is.null(graph)) {
          graph$state = NULL
        }
        learner$state = NULL
      })
      if (!is.null(graph)) {
        graph$state = model$features
      }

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

    # output of the features graph for the rows `rows` of the task, and the names of the features it added
    .featurize = function(task, rows, train = FALSE) {
      input = task$clone()
      input$row_roles$use = rows
      graph = private$.features
      if (is.null(graph)) {
        return(list(task = input, cols = character()))
      }
      output = if (train) graph$train(input)[[1L]] else graph$predict(input)[[1L]]
      if (!inherits(output, "Task") || output$nrow != length(rows)) {
        error_input(
          "The PipeOps %s of Learner '%s' must return a Task with the rows they received.",
          str_collapse(graph$ids(), quote = "'"),
          self$id
        )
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
#' and configures its `learner` to use that data via [mlr3pipelines::set_validate.GraphLearner()].
#' See [mlr3::Learner] for the meaning of `validate`.
#' Errors if the forecaster does not support validation.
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
#'   Additional arguments passed to [mlr3pipelines::set_validate.GraphLearner()], e.g. `ids`.
#'
#' @return The modified [Forecaster], invisibly.
#' @export
#' @examplesIf mlr3misc::require_namespaces("rpart", quietly = TRUE)
#' learner = RecursiveForecaster$new(lrn("regr.rpart"), lags = 1:3)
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
