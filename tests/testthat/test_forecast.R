test_that("generate_newdata works", {
  task = tsk("airpassengers")
  newdata = generate_newdata(task)
  expect_data_table(newdata, nrows = 1L)
  expect_names(names(newdata), must.include = c("month", "passengers"))
  expect_true(allMissing(newdata$passengers))

  newdata = generate_newdata(task, n = 5L)
  expect_data_table(newdata, nrows = 5L)
  expect_true(allMissing(newdata$passengers))
})

test_that("generate_newdata works with integer order", {
  dt = data.table(time = 1:10, value = rnorm(10))
  task = as_task_fcst(dt, target = "value", order = "time")
  newdata = generate_newdata(task, n = 3L)
  expect_data_table(newdata, nrows = 3L)
  expect_identical(newdata$time, 11:13)
  expect_true(allMissing(newdata$value))
})

test_that("generate_newdata anchors on the chronologically last row when backend is unsorted", {
  dt = data.table(time = 1:10, value = rnorm(10))[c(6:10, 1:5)]
  task = as_task_fcst(dt, target = "value", order = "time")
  newdata = generate_newdata(task, n = 3L)
  expect_identical(newdata$time, 11:13)
})

test_that("a tsf with frequency but no timestamp uses an integer step", {
  skip_if_not_installed("withr")

  file = withr::local_tempfile(fileext = ".tsf")
  writeLines(c("@attribute series_name string", "@frequency yearly", "@data", "T1:10,20,30,40"), file)
  task = as_task_fcst(read_tsf(file))
  # without a real timestamp the calendar frequency must not be carried over, else seq_order would
  # do date arithmetic on the bare integer index (giving e.g. 365, 730, 1096 instead of 5, 6, 7)
  expect_identical(task$freq, 1L)
  newdata = generate_newdata(task, n = 3L)
  expect_identical(as.numeric(newdata[[task$col_roles$order]]), c(5, 6, 7))
})

test_that("generate_newdata works with Date order", {
  task = tsk("airpassengers")
  newdata = generate_newdata(task, n = 3L)
  expect_data_table(newdata, nrows = 3L)
  expect_class(newdata$month, "Date")
  # dates should be sequential
  expect_all_true(diff(newdata$month) > 0L)
})

test_that("generate_newdata clamps day-of-month without overflow", {
  month_end = as.Date(c("2020-01-31", "2020-02-29", "2020-03-31", "2020-04-30"))
  task = as_task_fcst(data.table(month = month_end, y = 1:4), target = "y", order = "month")
  expect_identical(task$freq, "1 month")
  # a series of month ends stays on month ends
  expect_identical(generate_newdata(task, n = 3L)$month, as.Date(c("2020-05-31", "2020-06-30", "2020-07-31")))
  quarter_end = as.Date(c("2020-06-30", "2020-09-30"))
  task = as_task_fcst(data.table(month = quarter_end, y = 1:2), target = "y", order = "month", freq = "quarter")
  expect_identical(generate_newdata(task, n = 2L)$month, as.Date(c("2020-12-31", "2021-03-31")))
  # a series on the 30th is clamped in February only
  on_30th = as.Date(c("2020-01-30", "2020-02-29", "2020-03-30", "2020-04-30"))
  task = as_task_fcst(data.table(month = on_30th, y = 1:4), target = "y", order = "month")
  expect_identical(generate_newdata(task, n = 3L)$month, as.Date(c("2020-05-30", "2020-06-30", "2020-07-30")))
})

test_that("generate_newdata keeps the local clock time across daylight saving time", {
  d = seq(as.POSIXct("2024-03-20", tz = "Europe/Berlin"), by = "DSTday", length.out = 20L)
  task = as_task_fcst(data.table(d = d, y = as.numeric(1:20)), target = "y", order = "d")
  expect_identical(task$freq, "1 DSTday")
  expect_identical(format(generate_newdata(task, 2L)$d), c("2024-04-09", "2024-04-10"))
})

test_that("generate_newdata preserves mid-month day-of-month", {
  mid = seq(as.Date("2020-01-15"), by = "month", length.out = 4L)
  task = as_task_fcst(data.table(month = mid, y = 1:4), target = "y", order = "month", freq = "month")
  newdata = generate_newdata(task, n = 3L)
  expect_identical(newdata$month, as.Date(c("2020-05-15", "2020-06-15", "2020-07-15")))
})

test_that("generate_newdata steps staggered series by their common step", {
  dt = rbind(
    data.table(id = "a", d = seq(as.Date("2020-01-01"), by = "month", length.out = 12L)),
    data.table(id = "b", d = seq(as.Date("2020-01-15"), by = "month", length.out = 12L))
  )
  set(dt, j = "y", value = as.numeric(seq_len(nrow(dt))))
  task = as_task_fcst(dt, target = "y", order = "d", key = "id")
  newdata = generate_newdata(task, 2L)
  expect_identical(newdata$d, as.Date(c("2021-01-01", "2021-02-01", "2021-01-15", "2021-02-15")))
})

test_that("generate_newdata keeps month ends per series", {
  dt = data.table(
    id = rep(c("a", "b"), each = 3L),
    d = as.Date(c("2020-02-29", "2020-03-31", "2020-04-30", "2020-02-29", "2020-03-30", "2020-04-30")),
    y = as.numeric(1:6)
  )
  task = as_task_fcst(dt, target = "y", order = "d", key = "id")
  expect_identical(generate_newdata(task, 1L)$d, as.Date(c("2020-05-31", "2020-05-30")))
})

test_that("generate_newdata errors on gaps and names the affected series", {
  # the key is named like an internal variable
  dt = data.table(off = rep(c("a", "b", "c"), each = 5L), t = rep(1:5, 3L), y = as.numeric(1:15))
  task = as_task_fcst(dt[-c(3L, 13L)], target = "y", order = "t", key = "off")
  expect_error(generate_newdata(task), "'a', 'c'", class = "Mlr3ErrorInput")
  task = as_task_fcst(dt[c(1:2, 4:5), .(t, y)], target = "y", order = "t")
  expect_error(generate_newdata(task), "Cannot extend an irregular series", class = "Mlr3ErrorInput")
})

test_that("generate_newdata is not confused by key columns named like its variables", {
  for (key in c("n", "task", "freq", "V1", "key_cols", "ok")) {
    dt = data.table(t = rep(1:5, 3L), k = rep(1:3, each = 5L), y = as.numeric(1:15))
    setnames(dt, "k", key)
    task = as_task_fcst(dt, target = "y", order = "t", key = key)
    newdata = generate_newdata(task, 4L)
    expect_identical(newdata$t, rep(6:9, 3L))
    expect_identical(newdata[[key]], rep(1:3, each = 4L))
  }
})

test_that("generate_newdata works with keyed task", {
  skip_if_not_installed("tsibbledata")
  task = tsk("livestock")
  newdata = generate_newdata(task, n = 2L)
  key_cols = task$col_roles$key
  n_keys = uniqueN(task$data(cols = key_cols), by = key_cols)
  expect_data_table(newdata, nrows = 2L * n_keys)
  expect_true(allMissing(newdata[[task$target_names]]))
})

test_that("forecast() works with RecursiveForecaster", {
  skip_if_not_installed("rpart")

  task = tsk("airpassengers")
  flrn = recursive_forecaster(lrn("regr.rpart"), lags = 1:3)
  flrn$train(task)

  pred = forecast(flrn, task, h = 12L)
  expect_class(pred, "PredictionRegr")
  expect_length(pred$response, 12L)
})

test_that("forecast() works with DirectForecaster", {
  skip_if_not_installed("rpart")

  task = tsk("airpassengers")
  flrn = direct_forecaster(lrn("regr.rpart"), lags = 1:3, horizons = 6L)
  flrn$train(task)

  pred = forecast(flrn, task, h = 6L)
  expect_class(pred, "PredictionRegr")
  expect_length(pred$response, 6L)
})

test_that("forecast() works with a classic forecast learner", {
  skip_if_not_installed("forecast")

  task = tsk("airpassengers")
  flrn = lrn("fcst.mean")
  flrn$train(task)

  pred = forecast(flrn, task, h = 12L)
  expect_class(pred, "PredictionRegr")
  expect_length(pred$response, 12L)
})

test_that("forecast() rejects unused arguments", {
  expect_error(forecast(lrn("regr.featureless"), tsk("airpassengers"), typo = TRUE), "unused: typo")
})

test_that("forecast() overlays newdata onto the skeleton", {
  skip_if_not_installed("rpart")

  task = tsk("airpassengers")
  flrn = recursive_forecaster(lrn("regr.rpart"), lags = 1:3)
  flrn$train(task)

  last_month = task$data(cols = task$col_roles$order)[.N][[1L]]
  newdata = data.table(month = seq(last_month, length.out = 7L, by = "month")[-1L])
  pred = forecast(flrn, task, h = 6L, newdata = newdata)
  expect_length(pred$response, 6L)
})

test_that("forecast() overlays multiple exogenous columns on a keyed task", {
  skip_if_not_installed("withr")
  skip_if_not_installed("rpart")

  withr::local_seed(42L)
  dt = data.table(
    date = rep(seq(as.Date("2024-01-01"), by = "month", length.out = 24L), 2L),
    id = factor(rep(c("a", "b"), each = 24L)),
    temp = rnorm(48L, 20),
    press = rnorm(48L, 1000),
    value = rnorm(48L)
  )
  task = as_task_fcst(dt, target = "value", order = "date", key = "id", freq = "month")
  flrn = recursive_forecaster(lrn("regr.rpart"), lags = 1:3)
  flrn$train(task)

  newdata = CJ(date = seq(as.Date("2026-01-01"), by = "month", length.out = 3L), id = factor(c("a", "b")))
  set(newdata, j = "temp", value = 100)
  set(newdata, j = "press", value = 900)
  pred = forecast(flrn, task, h = 3L, newdata = newdata)
  expect_length(pred$response, 6L)
})

test_that("forecast() validates newdata alignment", {
  skip_if_not_installed("withr")
  skip_if_not_installed("rpart")

  withr::local_seed(42L)
  dt = data.table(
    date = rep(seq(as.Date("2024-01-01"), by = "month", length.out = 24L), 2L),
    id = factor(rep(c("a", "b"), each = 24L)),
    temp = rnorm(48L, 20),
    value = rnorm(48L)
  )
  task = as_task_fcst(dt, target = "value", order = "date", key = "id", freq = "month")
  flrn = recursive_forecaster(lrn("regr.rpart"), lags = 1:3)
  flrn$train(task)

  expect_error(forecast(flrn, task, h = 3L, newdata = 1), "data.frame")

  # key columns alone must not silently broadcast across all future rows
  newdata = data.table(id = factor(c("a", "b")), temp = c(100, 200))
  expect_error(forecast(flrn, task, h = 3L, newdata = newdata), "missing 'date'")

  # duplicated (order, key) combinations would make the overlay nondeterministic
  newdata = data.table(date = as.Date("2026-01-01"), id = factor(c("a", "a")), temp = c(100, 200))
  expect_error(forecast(flrn, task, h = 3L, newdata = newdata), "duplicated")

  # rows off the generated future grid must not be silently ignored
  newdata = CJ(date = as.Date(c("2026-01-15", "2026-06-01")), id = factor(c("a", "b")))
  set(newdata, j = "temp", value = 100)
  expect_error(forecast(flrn, task, h = 3L, newdata = newdata), "do not match the generated future grid")

  expect_error(forecast(flrn, task, h = 3L), "must supply the future values of the feature\\(s\\) 'temp'")
  newdata = CJ(date = seq(as.Date("2026-01-01"), by = "month", length.out = 3L), id = factor(c("a", "b")))
  expect_error(forecast(flrn, task, h = 3L, newdata = newdata), "'temp'")

  # a partial overlay covering only some future rows is still allowed
  newdata = data.table(date = as.Date("2026-01-01"), id = factor(c("a", "b")), temp = c(100, 200))
  pred = forecast(flrn, task, h = 3L, newdata = newdata)
  expect_length(pred$response, 6L)
})

test_that("forecast() works with keyed task", {
  skip_if_not_installed("tsibbledata")
  task = tsk("livestock")
  flrn = recursive_forecaster(lrn("regr.rpart"), lags = 1:3)
  flrn$train(task)

  n_keys = uniqueN(task$data(cols = task$col_roles$key))
  pred = forecast(flrn, task, h = 3L)
  expect_length(pred$response, 3L * n_keys)
})
