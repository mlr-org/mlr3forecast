test_that("calendar-string freq requires a Date or POSIXct order column", {
  dt = data.table(idx = 1:6, y = as.numeric(1:6))
  expect_error(
    as_task_fcst(dt, target = "y", order = "idx", freq = "month"),
    "calendar `freq`"
  )
  # NULL infers the step of an integer index
  expect_class(as_task_fcst(dt, target = "y", order = "idx"), "TaskFcst")
  # a Date order column still accepts a calendar-string freq
  dd = data.table(d = seq(as.Date("2020-01-01"), by = "month", length.out = 6L), y = as.numeric(1:6))
  expect_class(as_task_fcst(dd, target = "y", order = "d", freq = "month"), "TaskFcst")
})

test_that("freq is inferred from the order column at construction", {
  dt = data.table(d = seq(as.Date("2020-01-01"), by = "month", length.out = 24L), y = as.numeric(1:24))
  task = as_task_fcst(dt, target = "y", order = "d")
  expect_identical(task$freq, "1 month")
  expect_null(task$extra_args$freq)
  expect_identical(stats::frequency(as.ts(task)), 12)
  # the step does not depend on the rows in use
  task$filter(1L)
  expect_identical(generate_newdata(task, 1L)$d, as.Date("2020-02-01"))

  month_end = data.table(d = seq(as.Date("2020-02-01"), by = "month", length.out = 24L) - 1L, y = 1)
  expect_identical(as_task_fcst(month_end, target = "y", order = "d")$freq, "1 month")

  # an inferred step is stored like an explicit one
  quarterly = data.table(d = seq(as.Date("2020-01-01"), by = "quarter", length.out = 12L), y = 1)
  expect_identical(as_task_fcst(quarterly, target = "y", order = "d")$freq, "1 quarter")
  yearly = data.table(d = seq(as.Date("2020-01-01"), by = "year", length.out = 6L), y = 1)
  expect_identical(as_task_fcst(yearly, target = "y", order = "d")$freq, "1 year")

  # an error if not all observations are on the inferred grid, or the series have different steps
  irregular = data.table(d = as.Date(c("2020-01-03", "2020-02-05", "2020-03-02", "2020-04-06")), y = 1)
  expect_error(as_task_fcst(irregular, target = "y", order = "d"), "irregular")
  mixed = data.table(
    id = rep(c("a", "b"), each = 6L),
    d = c(
      seq(as.Date("2020-01-01"), by = "month", length.out = 6L),
      seq(as.Date("2020-01-01"), by = "week", length.out = 6L)
    ),
    y = 1
  )
  expect_error(as_task_fcst(mixed, target = "y", order = "d", key = "id"), "different steps")
})

test_that("a given freq is checked against the order column", {
  dt = data.table(d = seq(as.Date("2020-01-01"), by = "month", length.out = 24L), y = as.numeric(1:24))
  expect_error(as_task_fcst(dt, target = "y", order = "d", freq = "2 month"), "does not match")
  expect_error(as_task_fcst(dt, target = "y", order = "d", freq = "day"), "is finer than")
  expect_error(as_task_fcst(dt, target = "y", order = "d", freq = "hour"), "sub-daily")
  expect_error(as_task_fcst(dt, target = "y", order = "d", freq = "DSTday"), "sub-daily or DST")
  # gaps are allowed
  expect_identical(as_task_fcst(dt[-(5:7)], target = "y", order = "d", freq = "month")$freq, "1 month")
  # a month-end series starting on a clamped day is on the monthly grid
  month_end = data.table(d = seq(as.Date("2020-03-01"), by = "month", length.out = 24L) - 1L, y = 1)
  expect_identical(as_task_fcst(month_end, target = "y", order = "d", freq = "month")$freq, "1 month")
})

test_that("freq errors on an irregular order column name a way out", {
  dates = as.Date(c("2020-01-03", "2020-02-05", "2020-03-02", "2020-04-06"))
  dt = data.table(d = dates, m = as.Date(format(dates, "%Y-%m-01")), i = 1:4, y = as.numeric(1:4))
  for (freq in list(NULL, "month", "day")) {
    expect_error(as_task_fcst(dt, target = "y", order = "d", freq = freq), "integer\\s+index")
  }
  expect_identical(as_task_fcst(dt, target = "y", order = "m")$freq, "1 month")
  expect_identical(as_task_fcst(dt, target = "y", order = "i")$freq, 1L)

  gaps = data.table(d = as.Date("2024-01-01") + c(0, 2, 4, 6, 7, 9, 11), y = as.numeric(1:7))
  expect_error(as_task_fcst(gaps, target = "y", order = "d"), "only\\s+has\\s+gaps")
  expect_identical(as_task_fcst(gaps, target = "y", order = "d", freq = "day")$freq, "1 day")
})

test_that("equal steps are stored alike", {
  steps = list(quarter = "3 months", year = "12 months", week = "7 days", day = "24 hours")
  iwalk(steps, function(step, unit) {
    dt = data.table(d = seq(as.Date("2020-01-01"), by = unit, length.out = 12L), y = as.numeric(1:12))
    task = as_task_fcst(dt, target = "y", order = "d", freq = step)
    expect_identical(task$freq, paste("1", unit))
    expect_identical(task$freq, as_task_fcst(dt, target = "y", order = "d")$freq)
    expect_identical(generate_newdata(task, 1L)$d, seq(dt$d[12L], by = unit, length.out = 2L)[2L])
  })
})

test_that("freq can be set and is resolved again when the order or key columns change", {
  dt = data.table(
    d = seq(as.Date("2020-01-01"), by = "month", length.out = 24L),
    w = seq(as.Date("2020-01-06"), by = "week", length.out = 24L),
    i = 1:24,
    y = as.numeric(1:24)
  )
  task = as_task_fcst(dt, target = "y", order = "d")
  task$col_roles$order = "w"
  expect_identical(task$freq, "1 week")
  task$col_roles$order = "i"
  expect_identical(task$freq, 1L)

  task = as_task_fcst(dt, target = "y", order = "d", freq = "month")
  expect_identical(task$extra_args$freq, "1 month")
  task$col_roles$order = "w"
  expect_error(task$freq, "does not match")
  task$freq = NULL
  expect_identical(task$freq, "1 week")
  expect_null(task$extra_args$freq)
  expect_error(
    {
      task$freq = "2 week"
    },
    "does not match"
  )
  task$freq = "week"
  expect_identical(task$extra_args$freq, "1 week")

  # a new backend, as in predict_newdata(), keeps the step
  task = as_task_fcst(dt, target = "y", order = "d")
  task$backend = as_data_backend(dt[24L])
  expect_identical(task$freq, "1 month")
})

test_that("view includes key and order columns", {
  skip_if_not_installed("tsibbledata")
  skip_if_not_installed("tsibble")

  task = tsk("livestock")
  v = task$view(cols = "count")
  expect_names(names(v), identical.to = c("animal", "state", "month", "count"))

  v = task$view(ordered = TRUE)
  expect_data_table(v, nrows = task$nrow)
  expect_names(names(v), must.include = c("animal", "state", "month", "count"))
})

test_that("order binding returns row_id and order columns", {
  task = tsk("airpassengers")
  o = task$order
  expect_data_table(o, nrows = task$nrow)
  expect_names(names(o), identical.to = c("row_id", "order"))
})

test_that("key binding returns row_id and key columns", {
  skip_if_not_installed("tsibbledata")
  skip_if_not_installed("tsibble")

  expect_null(tsk("airpassengers")$key)

  task = tsk("livestock")
  k = task$key
  expect_data_table(k, nrows = task$nrow)
  expect_names(names(k), identical.to = c("row_id", "animal", "state"))

  dt = data.table(
    date = rep.int(seq(as.Date("2025-01-01"), length.out = 10L), 2L),
    value = rnorm(20L),
    id = factor(rep(c("a", "b"), each = 10L))
  )
  task = as_task_fcst(dt, target = "value", order = "date", key = "id")
  expect_names(names(task$key), identical.to = c("row_id", "key"))
})

test_that("character keys are structural-only by default", {
  data = data.frame(
    date = rep(as.Date("2025-01-01") + 0:2, 2L),
    region = rep(c("north", "south"), each = 3L),
    value = rnorm(6L),
    stringsAsFactors = FALSE
  )
  task = as_task_fcst(data, target = "value", order = "date", key = "region")

  expect_identical(task$col_roles$key, "region")
  expect_disjoint(task$col_roles$key, task$feature_names)
  expect_character(task$data(cols = "region")$region)
  expect_character(task$key$key)

  task$set_col_roles("region", add_to = "feature")
  expect_subset("region", task$feature_names)
})

test_that("integer keys are structural-only by default", {
  data = data.frame(
    date = rep(as.Date("2025-01-01") + 0:2, 2L),
    store = rep(c(1L, 2L), each = 3L),
    value = rnorm(6L)
  )
  task = as_task_fcst(data, target = "value", order = "date", key = "store")

  expect_identical(task$col_roles$key, "store")
  expect_disjoint(task$col_roles$key, task$feature_names)
  expect_integer(task$data(cols = "store")$store)
  expect_integer(task$key$key)
})

test_that("a task needs exactly one order column", {
  dt = data.table(d = seq(as.Date("2020-01-01"), by = "day", length.out = 5L), i = 1:5, y = rnorm(5L))
  task = as_task_fcst(dt, target = "y", order = "d")
  expect_error(
    {
      task$col_roles$order = character()
    },
    "exactly one column with role 'order'",
    class = "Mlr3ErrorInput"
  )
  expect_error(
    {
      task$col_roles$order = c("d", "i")
    },
    "exactly one column with role 'order'",
    class = "Mlr3ErrorInput"
  )
  expect_identical(task$col_roles$order, "d")
})

test_that("a column may not be both order and key", {
  dt = data.table(idx = rep(1:5, 2L), store = rep(c(1L, 2L), each = 5L), y = rnorm(10L))
  expect_error(
    TaskFcst$new("t", as_data_backend(dt), target = "y", order = "idx", key = "idx"),
    "both the 'order' and the 'key' role"
  )

  task = as_task_fcst(dt, target = "y", order = "idx", key = "store")
  expect_error(
    task$set_col_roles("idx", add_to = "key"),
    "both the 'order' and the 'key' role"
  )
})

test_that("a key column may not be the target", {
  dt = data.table(idx = rep(1:5, 2L), store = rep(c(1L, 2L), each = 5L), y = rnorm(10L))
  task = as_task_fcst(dt, target = "y", order = "idx", key = "store")
  expect_error(
    task$set_col_roles("y", add_to = "key"),
    "may not also be the target"
  )
})

test_that("order and key columns may not use reserved prediction column names", {
  dt = data.table(response = 1:6, q1 = rep(c("a", "b"), each = 3L), y = rnorm(6L))
  expect_error(
    as_task_fcst(dt, target = "y", order = "response"),
    "'response'",
    class = "Mlr3ErrorInput"
  )

  setnames(dt, "response", "idx")
  expect_error(
    as_task_fcst(dt, target = "y", order = "idx", key = "q1"),
    "'q1'",
    class = "Mlr3ErrorInput"
  )

  setnames(dt, "q1", "store")
  dt[, truth := store]
  task = as_task_fcst(dt, target = "y", order = "idx", key = "store")
  expect_error(task$set_col_roles("truth", add_to = "key"), "'truth'", class = "Mlr3ErrorInput")
})

test_that("one of several key columns may not be named row_id", {
  dt = CJ(row_id = c("x", "y"), region = c("n", "s"), t = 1:6)[, y := as.numeric(.I)]
  expect_error(
    as_task_fcst(dt, target = "y", order = "t", key = c("row_id", "region")),
    "'row_id'",
    class = "Mlr3ErrorInput"
  )

  single = as_task_fcst(dt[region == "n"], target = "y", order = "t", key = "row_id")
  expect_names(names(single$key), identical.to = c("row_id", "key"))
  expect_identical(single$key$row_id, single$row_ids)
})

test_that("numeric key columns are rejected", {
  data = data.frame(
    date = rep(as.Date("2025-01-01") + 0:2, 2L),
    store = rep(c(1.5, 2.5), each = 3L),
    value = rnorm(6L)
  )
  expect_error(
    as_task_fcst(data, target = "value", order = "date", key = "store"),
    "must be character, integer, factor, or ordered"
  )
})

test_that("feature preprocessing ignores structural keys", {
  data = data.frame(
    date = as.Date("2025-01-01") + 0:5,
    region = factor(rep("HCMC", 6L)),
    value = rnorm(6L),
    covariate = rnorm(6L),
    stringsAsFactors = FALSE
  )
  task = as_task_fcst(data, target = "value", order = "date", key = "region")

  encoded = po("encode", affect_columns = selector_type("factor"))$train(list(task))[[1L]]

  expect_identical(encoded$col_roles$key, "region")
  expect_false("region" %in% encoded$feature_names)
  expect_factor(encoded$data(cols = "region")$region)
})

test_that("order column may not contain missing values", {
  dt = data.table(date = seq(as.Date("2025-01-01"), length.out = 10L), y = rnorm(10L))
  dt[5L, date := NA]
  expect_error(
    as_task_fcst(dt, target = "y", order = "date"),
    "Order column 'date' must not contain missing values"
  )
  # the role layer guards direct construction too
  expect_error(
    TaskFcst$new(id = "t", backend = dt, target = "y", order = "date"),
    "Order column 'date' contains missing values"
  )
})

test_that("order values must be unique within each series", {
  dt = data.table(date = as.Date("2025-01-01") + c(0:4, 2L), y = rnorm(6L))
  expect_error(
    TaskFcst$new(id = "t", backend = dt, target = "y", order = "date"),
    "Order column 'date' contains duplicated values"
  )
  expect_error(as_task_fcst(as_data_backend(dt), target = "y", order = "date"), "duplicated values")

  panel = data.table(date = rep(as.Date("2025-01-01") + 0:4, 2L), id = rep(c("a", "b"), each = 5L), y = rnorm(10L))
  task = as_task_fcst(panel, target = "y", order = "date", key = "id")
  expect_error({
    task$col_roles$key = character()
  }, "duplicated values")
  expect_identical(task$col_roles$key, "id")
})

test_that("key columns may not contain missing values", {
  dt = data.table(
    date = rep.int(seq(as.Date("2025-01-01"), length.out = 10L), 2L),
    value = rnorm(20L),
    id = factor(rep(c("a", "b"), each = 10L))
  )
  dt[16:20, id := NA]
  expect_error(
    as_task_fcst(dt, target = "value", order = "date", key = "id"),
    "Key column\\(s\\) 'id' must not contain missing values"
  )

  # a single NA in one column of a multi-column key
  dt = data.table(
    date = rep.int(seq(as.Date("2025-01-01"), length.out = 10L), 2L),
    value = rnorm(20L),
    id = factor(rep(c("a", "b"), each = 10L)),
    region = factor(rep(c("x", "y"), each = 10L))
  )
  dt[20L, region := NA]
  expect_error(
    as_task_fcst(dt, target = "value", order = "date", key = c("id", "region")),
    "must not contain missing values"
  )

  # the role layer reports the offending column
  expect_error(
    TaskFcst$new(id = "t", backend = dt, target = "value", order = "date", key = c("id", "region")),
    "Key column\\(s\\) 'region' contain missing values"
  )

  # assigning the key role later is checked too
  task = as_task_fcst(dt, target = "value", order = "date", key = "id")
  expect_error(
    task$set_col_roles("region", add_to = "key"),
    "missing values"
  )

  # an explicit "unknown" level is allowed
  dt = data.table(
    date = rep.int(seq(as.Date("2025-01-01"), length.out = 10L), 2L),
    value = rnorm(20L),
    id = factor(rep(c("a", "unknown"), each = 10L))
  )
  task = as_task_fcst(dt, target = "value", order = "date", key = "id")
  expect_class(task, "TaskFcst")
})

test_that("print shows the frequency", {
  task = as_task_fcst(data.table(idx = 1:5, y = rnorm(5)), target = "y", order = "idx")
  out = capture.output(print(task))
  expect_match(out, "Frequency: 1", all = FALSE)
})

test_that("a numeric order column always has a numeric freq", {
  dt = data.table(i = 1:12, y = as.numeric(1:12))
  expect_identical(as_task_fcst(dt, target = "y", order = "i")$freq, 1L)
  expect_identical(as_task_fcst(dt[1L], target = "y", order = "i")$freq, 1L)
  expect_identical(as_task_fcst(dt, target = "y", order = "i", freq = 1)$freq, 1L)
  # gaps are allowed, the step is the greatest common divisor of the gaps
  expect_identical(as_task_fcst(dt[c(1, 2, 4, 7)], target = "y", order = "i")$freq, 1L)
  expect_identical(as_task_fcst(dt[c(1, 3, 7)], target = "y", order = "i")$freq, 2L)
  expect_identical(as_task_fcst(data.table(i = seq(0, 5, by = 0.5), y = 1), target = "y", order = "i")$freq, 0.5)
  # a numeric freq is the step, not the seasonal period
  expect_error(as_task_fcst(dt, target = "y", order = "i", freq = 12), "does not match")
  dd = data.table(d = seq(as.Date("2020-01-01"), by = "month", length.out = 12L), y = 1)
  expect_error(as_task_fcst(dd, target = "y", order = "d", freq = 12), "numeric `freq`")
  mixed = data.table(id = rep(c("a", "b"), each = 6L), i = c(1:6, seq(0L, 50L, by = 10L)), y = 1)
  expect_error(as_task_fcst(mixed, target = "y", order = "i", key = "id"), "different steps")
})

test_that("as.ts works", {
  task = tsk("airpassengers")
  ts = as.ts(task)
  expect_class(ts, "ts")
  expect_length(ts, task$nrow)
  expect_identical(stats::frequency(ts), 12)
  expect_error(as.ts(task, freq = 4), "no longer takes `freq`")
})

test_that("as.ts keeps the calendar start of yearly, quarterly, and monthly tasks", {
  expect_equal(as.ts(tsk("airpassengers")), AirPassengers)
  expect_identical(stats::tsp(as.ts(tsk("lynx"))), stats::tsp(lynx))
  quarterly = as_task_fcst(
    data.table(d = seq(as.Date("2001-07-01"), by = "quarter", length.out = 6L), y = as.numeric(1:6)),
    target = "y",
    order = "d"
  )
  expect_identical(stats::start(as.ts(quarterly)), c(2001, 3))
  # without a yearly cycle the calendar has no position to map to
  expect_identical(stats::start(as.ts(tsk("airpassengers"), period = 6)), c(1, 1))
})

test_that("as.ts derives the default period from freq and accepts an explicit one", {
  daily = as_task_fcst(
    data.table(d = seq(as.Date("2020-01-01"), by = "day", length.out = 40L), y = as.numeric(1:40)),
    target = "y",
    order = "d",
    freq = "day"
  )
  expect_identical(stats::frequency(as.ts(daily)), 7)
  expect_identical(stats::frequency(as.ts(daily, period = 365)), 365)
  expect_identical(stats::frequency(as.ts(daily, period = "year")), 365.25)
  expect_error(as.ts(daily, period = c(7, 365)), "at least 1")

  # an integer index has no calendar cycle to derive or resolve a period from
  task = as_task_fcst(data.table(i = 1:24, y = as.numeric(1:24)), target = "y", order = "i")
  expect_identical(stats::frequency(as.ts(task)), 1)
  expect_identical(stats::frequency(as.ts(task, period = 12)), 12)
  expect_error(as.ts(task, period = "year"), "requires a calendar `freq`")
})

test_that("history holds the observations that features are computed from", {
  task = tsk("airpassengers")
  expect_null(task$history)
  hash = task$hash

  history = task$clone()$filter(1:132)
  task$history = history
  expect_identical(task$history, history)
  expect_identical(task$clone(deep = TRUE)$history, history)
  expect_false(task$hash == hash)
  task$history = NULL
  expect_null(task$history)
  expect_identical(task$hash, hash)

  expect_error(
    {
      task$history = tsk("mtcars")
    },
    "fcst"
  )
  expect_error(
    {
      task$history = tsk("lynx")
    },
    "its history must have"
  )
})

test_that("horizon is the number of steps ahead that the rows are forecast", {
  task = tsk("airpassengers")
  task$internal_valid_task = 133:144
  expect_identical(task$horizon, 1L)
  hash = task$hash

  task$horizon = 3
  expect_identical(task$horizon, 3L)
  expect_identical(task$internal_valid_task$horizon, 3L)
  expect_false(task$hash == hash)
  task$horizon = 1L
  expect_identical(task$hash, hash)
  expect_error(
    {
      task$horizon = 0L
    },
    ">= 1"
  )
})
