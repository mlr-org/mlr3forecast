# mean of `score_fn(rows, train)` over the series, where `rows` are the positions of a series in `row_ids`
# and `train` is its target in the training set, in chronological order
score_series = function(task, row_ids, train_set, score_fn) {
  target = task$target_names
  key_cols = task$col_roles$key
  if (length(key_cols) == 0L) {
    train = if (!is.null(train_set)) task$data(rows = train_set, cols = target, ordered = TRUE)[[1L]]
    return(score_fn(seq_along(row_ids), train))
  }

  keys = task$data(rows = row_ids, cols = key_cols)
  groups = keys[, list(..rows = list(.I)), by = c(key_cols)]
  if (!is.null(train_set)) {
    train = task$data(rows = train_set, cols = c(key_cols, target), ordered = TRUE)
    train = train[,
      list(..train = list(target)),
      by = key_cols,
      env = list(target = target, key_cols = I(key_cols))
    ]
    unseen = groups[!train, on = key_cols]
    if (nrow(unseen) > 0L) {
      error_input(
        "Key group(s) %s have no observations in the training set.",
        str_collapse(key_labels(unseen, key_cols), quote = "'")
      )
    }
    groups = train[groups, on = key_cols]
  }

  scores = map_dbl(seq_row(groups), function(i) score_fn(groups$..rows[[i]], groups$..train[[i]]))
  mean(scores, na.rm = TRUE)
}

key_labels = function(dt, cols = names(dt)) {
  # unnamed, so a key named like an argument of paste(), e.g. `sep`, is not matched to it
  do.call(paste, c(unname(as.list(dt[, cols, with = FALSE])), sep = ":"))
}

key_table = function(dt, cols) {
  keys = unique(dt[, cols, with = FALSE])
  # sort so the deduplicated labels depend only on the key set
  setorderv(keys, cols)
  set(keys, j = "..label", value = make.unique(key_labels(keys, cols)))
  keys
}

fcst_invert_state = function(task) {
  state = list(truth = task$truth())
  key_cols = task$col_roles$key
  if (length(key_cols) > 0L) {
    layout = task$data(cols = c(key_cols, task$col_roles$order))
    set(layout, j = "..row_id", value = task$row_ids)
    state$layout = layout
  }
  state
}

fcst_drop_incomplete = function(dt, feat_cols, key_cols) {
  kept = stats::na.omit(dt, cols = feat_cols)
  if (nrow(kept) == 0L) {
    error_input("The series is too short for the requested lags or window sizes.")
  }
  if (length(key_cols) > 0L && nrow(kept) < nrow(dt)) {
    dropped = unique(dt[, key_cols, with = FALSE])[!kept, on = key_cols]
    if (nrow(dropped) > 0L) {
      labels = key_labels(dropped)
      warning_input(
        "Dropped %i series too short for the requested lags/windows: %s.",
        nrow(dropped),
        str_collapse(labels, quote = "'")
      )
    }
  }
  kept
}
