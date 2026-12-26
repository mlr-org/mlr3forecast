quantiles_to_levels = function(x) {
  sort(unique(round(abs(1 - 2 * x) * 100, 6)))
}

interval_bounds = function(quantiles, alpha) {
  if (alpha <= 0 || alpha >= 1) {
    error_config("`alpha` must lie strictly between 0 and 1, but is %s.", alpha)
  }
  probs = attr(quantiles, "probs")
  index = function(p) {
    i = which(abs(probs - p) < sqrt(.Machine$double.eps))
    if (length(i) != 1L) {
      error_input("Quantile %s is not among the predicted quantiles (%s).", p, str_collapse(probs))
    }
    i
  }
  list(lower = quantiles[, index(alpha / 2)], upper = quantiles[, index(1 - alpha / 2)])
}

# interval (Winkler) score of each observation for the central 1 - alpha interval
interval_score = function(prediction, alpha) {
  bounds = interval_bounds(prediction$data$quantiles, alpha)
  truth = prediction$truth
  lower = bounds$lower
  upper = bounds$upper
  (upper - lower) + (2 / alpha) * (pmax(lower - truth, 0) + pmax(truth - upper, 0))
}

strsplit1 = function(x, pattern) {
  strsplit(x, pattern, fixed = TRUE)[[1L]]
}

chrono_order = function(prediction, task) {
  order_col = task$col_roles$order
  if (length(order_col) == 0L) {
    return(seq_along(prediction$row_ids))
  }
  order_vals = task$data(rows = prediction$row_ids, cols = order_col)[[1L]]
  order(order_vals)
}

ordered_features = function(task, learner) {
  cols = names(learner$state$data_prototype) %??% learner$state$feature_names
  task$data(cols = intersect(cols, task$feature_names))
}

reorder_prediction = function(prediction, row_ids) {
  data = prediction$data
  ord = match(row_ids, data$row_ids)
  for (nm in names(data)) {
    x = data[[nm]]
    data[[nm]] = if (is.matrix(x)) {
      x[] = x[ord, , drop = FALSE]
      x
    } else if (length(x) == length(ord)) {
      x[ord]
    } else {
      x
    }
  }
  prediction$data = data
  prediction
}

# replaces the row ids of a prediction, which are positions in `ids`, by the elements of `ids`
renumber_prediction = function(prediction, ids) {
  prediction$data = insert_named(prediction$data, list(row_ids = ids[prediction$data$row_ids]))
  prediction
}

# the learners in `learner` that can predict quantiles, `learner` itself if it is no GraphLearner
quantile_learners = function(learner) {
  learners = if (inherits(learner, "GraphLearner")) {
    pipeops = keep(learner$graph$pipeops, inherits, "PipeOpLearner")
    unlist(map(pipeops, function(po) quantile_learners(po$learner)), recursive = FALSE, use.names = FALSE)
  } else {
    list(learner)
  }
  keep(learners, function(learner) "quantiles" %chin% learner$predict_types)
}

get_quantile_field = function(learner, field, id) {
  learners = quantile_learners(learner)
  if (length(learners) == 0L) {
    return()
  }
  values = map(learners, function(learner) learner[[field]])
  if (!every(values, function(value) identical(value, values[[1L]]))) {
    error_config("The learners of Learner '%s' use different `%s` values.", id, field)
  }
  values[[1L]]
}

set_quantile_field = function(learner, field, value, id) {
  learners = quantile_learners(learner)
  if (length(learners) == 0L) {
    error_config("Learner '%s' does not support predicting quantiles.", id)
  }
  walk(learners, function(learner) learner[[field]] = value)
}

error_predict_newdata_fast = function(learner) {
  error_input(
    "Learner '%s' does not support predict_newdata_fast(). Use predict_newdata() or forecast() instead.",
    learner$id
  )
}

fcst_finalize_prediction = function(prediction, task, target, order_cols, key_cols) {
  row_ids = task$row_ids
  data = task$data(rows = row_ids, cols = c(target, key_cols, order_cols))
  new_data = list(
    row_ids = row_ids,
    truth = data[[target]],
    extra = as.list(data[, c(key_cols, order_cols), with = FALSE]),
    col_roles = list(order = order_cols, key = key_cols)
  )
  # returning a Prediction bypasses the weights injection of as_prediction_data.list
  if ("weights_measure" %chin% task$properties) {
    new_data$weights = task$weights_measure[list(row_id = row_ids), on = "row_id", "weight"][[1L]]
  }
  prediction$data = insert_named(prediction$data, new_data)
  prediction
}

as_numeric_matrix = function(x) {
  x = as.matrix(x)
  if (is.logical(x)) {
    storage.mode(x) = "double"
  }
  x
}
