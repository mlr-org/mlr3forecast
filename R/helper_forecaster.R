# key, order, and `cols` of the task's rows, one block per series in "..series", in chronological order.
# Missing steps of a series are padded with NA rows, so that positional offsets within a series are step distances.
# "..id" holds the row id, which is NA for padded rows.
fcst_grid_data = function(task, cols = task$target_names) {
  if (!inherits(task, "TaskFcst")) {
    error_input("Features of the history of a series require a forecast task, but task '%s' is none.", task$id)
  }
  key_cols = task$col_roles$key
  order_col = task$col_roles$order
  dt = task$data(cols = unique(c(key_cols, order_col, cols)))
  set(dt, j = "..id", value = task$row_ids)
  setorderv(dt, c(key_cols, order_col))
  series = if (length(key_cols) > 0L) rleidv(dt, key_cols) else rep.int(1L, nrow(dt))
  steps = grid_steps(dt[[order_col]], series, task$freq)
  if (anyNA(steps)) {
    error_input(
      "%i row(s) of task '%s' are not on the grid of its frequency (%s).",
      count_missing(steps),
      task$id,
      format(task$freq)
    )
  }

  if (any(steps != rowid(series) - 1L)) {
    n_steps = steps[cumsum(tabulate(series))] + 1
    offsets = cumsum(c(0, n_steps[-length(n_steps)]))
    pos = offsets[series] + steps + 1
    if (anyDuplicated(pos) > 0L) {
      error_input("Task '%s' has several rows for the same time point of a series.", task$id)
    }
    rows = rep.int(NA_integer_, sum(n_steps))
    rows[pos] = seq_row(dt)
    dt = dt[rows]
    series = rep.int(seq_along(n_steps), n_steps)
  }
  set(dt, j = "..series", value = series)
  dt
}

# adds the columns `cols` of a table made by fcst_grid_data() to the task
fcst_cbind_grid = function(task, dt, cols) {
  dt = dt[!is.na(dt[["..id"]]), c("..id", cols), with = FALSE]
  setnames(dt, "..id", task$backend$primary_key)
  task$cbind(dt)
}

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

# sorts the frame chronologically by series and returns the series and grid step of each row.
# Row `i` of the frame gets row id `i` in the task built by fcst_frame_task().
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
  data.table(series = series, step = step)
}

fcst_frame_task = function(frame, meta) {
  set(frame, j = "..row_id", value = seq_row(frame))
  # rows that are only there for their history, e.g. padded steps, have neither an offset nor a weight
  for (col in intersect(meta$offset, names(frame))) {
    set(frame, i = which(is.na(frame[[col]])), j = col, value = 0)
  }
  for (col in intersect(meta$weights, names(frame))) {
    set(frame, i = which(is.na(frame[[col]])), j = col, value = 1)
  }
  backend = DataBackendDataTable$new(frame, "..row_id")
  task = TaskFcst$new(meta$id, backend, target = meta$target, order = meta$order, key = meta$key, freq = meta$freq)
  roles = task$col_roles
  roles$feature = intersect(meta$features, names(frame))
  roles$offset = intersect(meta$offset, names(frame))
  roles$weights_learner = intersect(meta$weights, names(frame))
  task$col_roles = roles
  task
}

# row of the index `shift` steps before each row in its series, NA if there is none
fcst_shifted_rows = function(index, shift) {
  if (shift == 0L) {
    return(seq_row(index))
  }
  index[list(series = index$series, step = index$step - shift), on = c("series", "step"), which = TRUE]
}

# adds the history features of all rows to the output of .featurize(), from which fcst_learner_task() shifts them
fcst_add_hist = function(feat) {
  values = feat$task$data(cols = feat$cols)
  set(values, j = "..row_id", value = feat$task$row_ids)
  insert_named(feat, list(values = values))
}

# the task a learner sees for the rows `ids`: the output of the features graph,
# with the history features taken from the row `shift` steps earlier in the series
fcst_learner_task = function(feat, index, ids, shift = 0L) {
  task = feat$task$clone()
  task$row_roles$use = ids
  if (shift == 0L || length(feat$cols) == 0L) {
    return(task)
  }
  if (is.null(feat$values)) {
    feat = fcst_add_hist(feat)
  }
  rows = match(fcst_shifted_rows(index, shift)[ids], feat$values[["..row_id"]])
  hist = feat$values[rows, feat$cols, with = FALSE]
  set(hist, j = "..row_id", value = ids)
  task$select(setdiff(task$feature_names, feat$cols))$cbind(hist)
}

# rows among `ids` whose history features are complete
fcst_complete_rows = function(task, hist_cols, ids = task$row_ids) {
  if (length(hist_cols) == 0L) {
    return(ids)
  }
  ids[stats::complete.cases(task$data(rows = ids, cols = hist_cols))]
}

# number of steps before a row that the features of the graph reach back.
# PipeOps without a `lookback` field work row by row at predict time.
fcst_lookback = function(graph) {
  pipeops = keep(graph$pipeops, function(po) "lookback" %chin% names(po))
  max(0, map_dbl(pipeops, function(po) po$lookback))
}

# position of the last known row before each row in its series, NA if there is none.
# The index must be sorted by series and step.
fcst_origin_rows = function(index) {
  last = cummax(fifelse(index$known, seq_row(index), 0L))
  last[last == 0L | index$series[pmax(last, 1L)] != index$series] = NA_integer_
  last
}

# rows on the grid between the unknown rows and the known rows before them, for the steps `steps(h)` wants
# out of the steps `h` ahead that a run of unknown rows has
fcst_padding = function(frame, index, meta, steps) {
  unknown = which(!index$known)
  runs = split(unknown, index$origin[unknown])
  padding = imap(runs, function(rows, origin) {
    origin = as.integer(origin)
    h = index$step[rows] - index$step[origin]
    missing = setdiff(steps(h), h)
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
  if (nrow(padding) > 0L) padding
}

# splits what the user passed as `learner` into the PipeOps that compute features from the history of the series
# and the learner fitted on them, see the section "Graph" of ?Forecaster
fcst_split_learner = function(learner, lags = NULL) {
  lags = assert_integerish(
    lags,
    lower = 1L,
    any.missing = FALSE,
    min.len = 1L,
    unique = TRUE,
    coerce = TRUE,
    null.ok = TRUE
  )
  if (inherits(learner, "Forecaster")) {
    error_input("Learner '%s' is already a forecaster.", learner$id)
  }
  if (inherits(learner, "GraphLearner")) {
    learner = learner$graph
  } else if (inherits(learner, "Learner")) {
    assert_learner(learner, task_type = "regr")
  }
  graph = as_graph(learner, clone = TRUE)
  if (!is.null(lags)) {
    if ("fcst.lags" %chin% graph$ids()) {
      error_input(
        "The graph already contains a PipeOp with id 'fcst.lags', so `lags` cannot add another one. Either drop `lags` or remove that PipeOp from the graph."
      )
    }
    graph = po("fcst.lags", lags = lags) %>>% graph
  }

  ids = graph$ids(sorted = TRUE)
  part = fcst_history_part(graph, ids)
  edges = graph$edges
  features = if (length(part) > 0L) fcst_build_graph(graph$pipeops[ids[ids %chin% part]], edges)
  graph = fcst_build_graph(graph$pipeops[ids[ids %nin% part]], edges)

  targetdiff = names(keep(graph$pipeops, inherits, "PipeOpTargetTrafoDifference"))
  if (length(targetdiff) > 0L) {
    error_input(
      "PipeOpTargetTrafoDifference inside a forecaster is not supported (found: %s): the forecaster predicts each step on its own, so the differences cannot be integrated over the forecast horizon. Wrap the forecaster with ppl(\"targettrafo\") instead.",
      str_collapse(targetdiff, quote = "'")
    )
  }
  learner = GraphLearner$new(graph, clone_graph = FALSE)
  if (learner$task_type %nin% c("regr", "fcst")) {
    error_input("`learner` must be a regression learner, but has task type '%s'.", learner$task_type)
  }
  list(features = features, learner = learner, edges = edges)
}

# ids of the leading part of the graph that computes the features from the history of the series:
# the PipeOps with a `lookback` field and, if they sit in parallel branches, the PipeOps that join their outputs.
# This part must hand over to the rest of the graph through a single output channel.
fcst_history_part = function(graph, ids) {
  history = ids[map_lgl(graph$pipeops[ids], function(po) "lookback" %chin% names(po))]
  if (length(history) == 0L) {
    return(character())
  }
  edges = graph$edges
  quote_ids = function(x) str_collapse(x, quote = "'")

  upstream = history
  repeat {
    parents = setdiff(edges$src_id[edges$dst_id %chin% upstream], upstream)
    if (length(parents) == 0L) {
      break
    }
    upstream = c(upstream, parents)
  }
  early = setdiff(upstream, history)
  if (length(early) > 0L) {
    error_input(
      "The PipeOp(s) %s come before the PipeOp(s) %s, which compute features from the history of the series and must come first in the graph. Move the former behind the latter.",
      quote_ids(ids[ids %chin% early]),
      quote_ids(history)
    )
  }

  part = history
  repeat {
    leaving = edges[edges$src_id %chin% part & edges$dst_id %nin% part]
    if (nrow(unique(leaving, by = c("src_id", "src_channel"))) <= 1L) {
      break
    }
    # the first PipeOp behind the part in topological order can only have inputs from the part or from outside of it
    id = ids[ids %chin% leaving$dst_id][[1L]]
    if (inherits(graph$pipeops[[id]], c("PipeOpLearner", "PipeOpLearnerCV", "PipeOpTargetTrafo"))) {
      error_input(
        "The outputs of the PipeOps %s, which compute features from the history of the series, must be joined before they reach the PipeOp '%s', e.g. with po(\"featureunion\").",
        quote_ids(part),
        id
      )
    }
    foreign = setdiff(edges$src_id[edges$dst_id == id], part)
    if (length(foreign) > 0L) {
      error_input(
        "The PipeOp '%s' joins the features from the history of the series (%s) with the output of the PipeOp(s) %s. Move the latter behind '%s'.",
        id,
        quote_ids(part),
        quote_ids(foreign),
        id
      )
    }
    part = c(part, id)
  }
  if (nrow(leaving) == 0L || any(graph$output$op.id %chin% part)) {
    error_input(
      "The PipeOp(s) %s, which compute features from the history of the series, must be followed by a learner.",
      quote_ids(history)
    )
  }
  parallel = setdiff(graph$input$op.id, part)
  if (length(parallel) > 0L) {
    error_input(
      "The PipeOp(s) %s are in a branch parallel to the PipeOp(s) %s, which compute features from the history of the series and must come first in the graph. Move the former behind the latter.",
      quote_ids(parallel),
      quote_ids(part)
    )
  }
  part
}

# graph of the PipeOps `pipeops` and the edges between them, without cloning the PipeOps
fcst_build_graph = function(pipeops, edges) {
  graph = Graph$new()
  walk(pipeops, graph$add_pipeop, clone = FALSE)
  edges = edges[edges$src_id %chin% names(pipeops) & edges$dst_id %chin% names(pipeops)]
  for (i in seq_row(edges)) {
    graph$add_edge(edges$src_id[[i]], edges$dst_id[[i]], edges$src_channel[[i]], edges$dst_channel[[i]])
  }
  graph
}
