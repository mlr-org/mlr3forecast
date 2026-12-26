# the columns and settings of the training task from which a forecaster rebuilds tasks out of data
fcst_meta = function(task) {
  roles = task$col_roles
  list(
    id = task$id,
    target = task$target_names,
    order = roles$order,
    key = roles$key,
    features = task$feature_names,
    weights = roles$weights_learner,
    offset = roles$offset,
    freq = task$freq
  )
}

fcst_frame = function(task, meta, weights = TRUE) {
  cols = unique(c(meta$key, meta$order, meta$target, meta$features, if (weights) meta$weights, meta$offset))
  frame = task$data(cols = intersect(cols, task$col_info$id))
  # predictions fed back into an integer target must not be truncated
  if (!is.double(frame[[meta$target]])) {
    set(frame, j = meta$target, value = as.numeric(frame[[meta$target]]))
  }
  frame
}

# task with the rows of the frame, row `i` of the frame gets row id `i`
fcst_frame_task = function(frame, meta) {
  set(frame, j = "..row_id", value = seq_row(frame))
  # rows that are only there for their history, e.g. padded steps, have neither an offset nor a weight
  for (col in intersect(meta$offset, names(frame))) {
    set(frame, i = which(is.na(frame[[col]])), j = col, value = 0)
  }
  for (col in intersect(meta$weights, names(frame))) {
    set(frame, i = which(is.na(frame[[col]])), j = col, value = 1)
  }
  # PipeOps can change features, e.g. scale a numeric time index, which must not change the order or the series
  shared = intersect(c(meta$order, meta$key), meta$features)
  if (length(shared) > 0L) {
    set(frame, j = paste0("..", shared), value = frame[, shared, with = FALSE])
  }
  role_cols = function(cols) replace(cols, cols %chin% shared, paste0("..", intersect(cols, shared)))

  backend = DataBackendDataTable$new(frame, "..row_id")
  # look rows up by position, which is faster
  backend$compact_seq = TRUE
  task = TaskFcst$new(
    id = meta$id,
    backend = backend,
    target = meta$target,
    order = role_cols(meta$order),
    key = role_cols(meta$key),
    freq = meta$freq
  )
  roles = task$col_roles
  roles$feature = intersect(meta$features, names(frame))
  roles$offset = intersect(meta$offset, names(frame))
  roles$weights_learner = intersect(meta$weights, names(frame))
  task$col_roles = roles
  task
}

# Sorts a frame with the columns "..known" and "..req" chronologically by series
# and returns for each of its rows the series, the grid step, these two columns,
# the last known row at or before it (`origin`), and the number of steps since then (`h`).
fcst_frame_index = function(frame, meta) {
  setorderv(frame, c(meta$key, meta$order))
  series = if (length(meta$key) > 0L) rleidv(frame, meta$key) else rep.int(1L, nrow(frame))
  step = grid_steps(frame[[meta$order]], series, meta$freq)
  if (anyNA(step)) {
    error_input(
      "%i row(s) are not on the grid of the frequency (%s) the learner was trained with.",
      count_missing(step),
      format(meta$freq)
    )
  }

  known = frame[["..known"]]
  origin = cummax(fifelse(known, seq_along(known), 0L))
  origin[origin == 0L | series[pmax(origin, 1L)] != series] = NA_integer_
  lost = which(is.na(origin))
  if (length(lost) > 0L) {
    if (length(meta$key) == 0L) {
      error_input("No training rows before the rows to predict.")
    }
    error_input(
      "No training rows before the rows to predict for key group(s) %s.",
      str_collapse(key_labels(unique(frame[lost, meta$key, with = FALSE])), quote = "'")
    )
  }
  data.table(
    series = series,
    step = step,
    known = known,
    req = frame[["..req"]],
    origin = origin,
    h = as.integer(step - step[origin])
  )
}

# rows for the steps that are missing between the unknown rows of a frame and the last known row before them
fcst_padding = function(frame, index, meta) {
  unknown = which(!index$known)
  runs = split(unknown, index$origin[unknown])
  padding = imap(runs, function(rows, origin) {
    origin = as.integer(origin)
    h = index$h[rows]
    missing = setdiff(seq_len(max(h)), h)
    if (length(missing) == 0L) {
      return(NULL)
    }
    order = frame[[meta$order]]
    anchor = grid_anchor(order[index$series == index$series[origin]], meta$freq)
    pad = frame[rep.int(origin, length(missing)), c(meta$key, meta$order), with = FALSE]
    set(pad, j = meta$order, value = seq_order(order[origin], meta$freq, max(missing), anchor)[missing])
    pad
  })
  padding = rbindlist(padding, use.names = TRUE)
  if (nrow(padding) == 0L) {
    return(NULL)
  }
  set(padding, j = "..known", value = FALSE)
  set(padding, j = "..req", value = NA_integer_)
}

# the rows `rows` of a task as a learner sees them, `horizon` steps ahead of the observations in the rows `history`
fcst_learner_task = function(task, rows, history, horizon = 1L) {
  observations = task$clone()
  observations$row_roles$use = history
  task = task$clone()
  task$row_roles$use = rows
  task$history = observations
  task$horizon = horizon
  task
}

# a learner or PipeOp and everything inside it, e.g. the PipeOps of a GraphLearner and the learner of an AutoTuner
learner_parts = function(x) {
  inner = if (inherits(x, "GraphLearner")) {
    unname(x$graph$pipeops)
  } else if ("learner" %chin% names(x)) {
    list(x$learner)
  }
  c(list(x), unlist(map(inner, learner_parts), recursive = FALSE))
}

# the PipeOps in a learner or PipeOp that compute features from the history of a series
history_pipeops = function(x) {
  keep(learner_parts(x), inherits, "PipeOpFcstHistory")
}

# ids of the PipeOps in the graph that receive the output of the PipeOp `id`, directly or through other PipeOps
pipeop_successors = function(graph, id) {
  edges = graph$edges
  successors = character()
  repeat {
    id = setdiff(edges$dst_id[edges$src_id %chin% id], successors)
    if (length(id) == 0L) {
      return(successors)
    }
    successors = c(successors, id)
  }
}

# The training rows with complete features in all branches that a feature union of the graph joins, `NULL` for all rows.
# Each branch only drops the rows its own features are missing for, but the branches need the same rows.
joined_rows = function(learner, task) {
  if (!inherits(learner, "GraphLearner")) {
    return()
  }
  graph = learner$graph
  unions = names(keep(graph$pipeops, inherits, "PipeOpFeatureUnion"))
  joined = keep(graph$pipeops, function(po) {
    inherits(po, "PipeOpFcstHistory") && any(unions %chin% pipeop_successors(graph, po$id))
  })
  if (length(joined) > 1L) {
    Reduce(intersect, map(joined, function(po) po$clone(deep = TRUE)$train(list(task))[[1L]]$row_ids))
  }
}

# the regression learner a forecaster fits, from what the user passed as `learner`
fcst_regr_learner = function(learner) {
  learner = as_learner(learner, clone = TRUE)
  if (learner$task_type %nin% c("regr", "fcst")) {
    error_input("`learner` must be a regression learner, but has task type '%s'.", learner$task_type)
  }
  parts = learner_parts(learner)
  forecasters = keep(parts, inherits, c("Forecaster", "LearnerFcst"))
  if (length(forecasters) > 0L) {
    error_input(
      "`learner` must be a regression learner, but %s already forecasts several steps ahead.",
      str_collapse(map_chr(forecasters, "id"), quote = "'")
    )
  }
  targetdiff = keep(parts, inherits, "PipeOpTargetTrafoDifference")
  if (length(targetdiff) > 0L) {
    error_input(
      "PipeOpTargetTrafoDifference inside a forecaster is not supported (found: %s): the forecaster predicts each step on its own, so the differences cannot be integrated over the forecast horizon. Put the forecaster into ppl(\"targettrafo\") instead.",
      str_collapse(map_chr(targetdiff, "id"), quote = "'")
    )
  }
  walk(map(keep(parts, inherits, "GraphLearner"), "graph"), assert_trafos_after_history)
  learner
}

# the observations that a forecaster passes to the PipeOps that compute features from them are on the original scale
assert_trafos_after_history = function(graph) {
  trafos = names(keep(graph$pipeops, inherits, "PipeOpTargetTrafo"))
  trafos = keep(trafos, function(id) {
    some(graph$pipeops[pipeop_successors(graph, id)], function(po) length(history_pipeops(po)) > 0L)
  })
  if (length(trafos) > 0L) {
    error_input(
      "Target transformation %s inside a forecaster must come after the PipeOps that compute features from the history. To compute these features on the transformed scale, put the forecaster into ppl(\"targettrafo\") instead.",
      str_collapse(trafos, quote = "'")
    )
  }
}
