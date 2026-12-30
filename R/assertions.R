assert_seen_keys = function(seen, dt, key_cols) {
  unseen = unique(dt[, key_cols, with = FALSE])[!seen, on = key_cols]
  if (nrow(unseen) > 0L) {
    error_input(
      "Task has key group(s) not seen during training: %s.",
      str_collapse(key_labels(unseen, key_cols), quote = "'")
    )
  }
}

assert_unmarshaled = function(learner) {
  if (isTRUE(learner$marshaled)) {
    error_config("Model is marshaled, call $unmarshal() first.")
  }
}

assert_has_model = function(learner) {
  if (is.null(learner$model)) {
    error_learner("No model stored.")
  }
  assert_unmarshaled(learner)
}

assert_fcst_prediction_col_roles = function(col_roles, extra) {
  assert_list(col_roles, names = "unique", .var.name = "col_roles")
  assert_names(names(col_roles), permutation.of = c("order", "key"), .var.name = "names of col_roles")
  col_roles = map(col_roles, assert_character, any.missing = FALSE, unique = TRUE)
  if (length(col_roles$order) > 1L) {
    error_learner_predict("There may only be up to one extra column with role 'order'")
  }
  if (length(intersect(col_roles$order, col_roles$key)) > 0L) {
    error_learner_predict("Extra column(s) may not have both the 'order' and the 'key' role")
  }
  assert_subset(unlist(col_roles, use.names = FALSE), names(extra), .var.name = "columns in col_roles")
  if (length(col_roles$key) > 1L && "row_id" %chin% col_roles$key) {
    error_learner_predict("One of several extra columns with role 'key' may not be named 'row_id'")
  }
  # canonical element order so downstream comparisons are representation-independent
  list(order = col_roles[["order"]], key = col_roles[["key"]])
}

# nolint next: object_name_linter.
check_freq = function(x, null.ok = FALSE, numeric.ok = FALSE) {
  if (null.ok && is.null(x)) {
    return(TRUE)
  }
  is_number = test_number(x)
  if (is_number && !numeric.ok) {
    return("Must be a calendar string, not a number. Set the seasonal period via the `period` hyperparameter")
  }
  if (is_number && is.finite(x) && x > 0) {
    return(TRUE)
  }
  if (is_number) {
    return("Must be a positive number")
  }
  if (!test_string(x)) {
    return(sprintf("Must be a string%s%s", if (numeric.ok) " or a number" else "", if (null.ok) " (or NULL)" else ""))
  }
  if (is.null(parse_freq(x))) {
    return("Must be a seq()-compatible string (e.g. '1 month', 'day')")
  }
  TRUE
}

assert_freq = makeAssertionFunction(check_freq)

check_period = function(x, multiple = FALSE) {
  max_len = if (multiple) NULL else 1L
  if (is.null(x)) {
    return(TRUE)
  }
  if (test_character(x, min.len = 1L, max.len = max_len, any.missing = FALSE)) {
    unknown = x[is.na(map_dbl(x, unit_seconds))]
    if (length(unknown) == 0L) {
      return(TRUE)
    }
    return(sprintf("Unknown cycle name %s, must be e.g. 'year', 'week' or '2 day'", str_collapse(unknown, quote = "'")))
  }
  if (test_numeric(x, min.len = 1L, max.len = max_len, any.missing = FALSE, finite = TRUE) && all(x >= 1)) {
    return(TRUE)
  }
  if (multiple) {
    "Must be a vector of numbers of at least 1 or cycle names (e.g. 'year'), or NULL"
  } else {
    "Must be a number of at least 1 or a cycle name (e.g. 'year'), or NULL"
  }
}

assert_period = makeAssertionFunction(check_period)

assert_regular_grid = function(dt, order_cols, key_cols, freq) {
  if (length(key_cols) > 0L) {
    ok = dt[,
      list(..ok = test_regular_grid(order_cols, freq)),
      by = key_cols,
      env = list(order_cols = order_cols, freq = I(freq), key_cols = I(key_cols))
    ]
    bad = ok[!get("..ok")]
    if (nrow(bad) > 0L) {
      error_input(
        "Cannot extend an irregular series into the future. Offending key group(s): %s. Use a regular order index (e.g. integer steps) or fill the gaps first.",
        str_collapse(key_labels(bad, key_cols), quote = "'")
      )
    }
  } else if (!test_regular_grid(dt[[order_cols]], freq)) {
    error_input(
      "Cannot extend an irregular series into the future. Use a regular order index (e.g. integer steps) or fill the gaps first."
    )
  }
  invisible(dt)
}

test_regular_grid = function(order, freq) {
  steps = grid_steps(sort(order), rep.int(1L, length(order)), freq)
  !anyNA(steps) && all(steps == seq_along0(steps))
}

test_future_grid = function(order, origin, step, anchor) {
  expected = seq_order(origin, step, length(order), anchor)
  !anyNA(expected) && all(sort(order) == expected)
}
