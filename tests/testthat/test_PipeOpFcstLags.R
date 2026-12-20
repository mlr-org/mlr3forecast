test_that("PipeOpFcstLags rejects non-positive lags", {
  snapshot_variant = if (packageVersion("paradox") >= "2.0.0") "paradox-2" else NULL
  expect_snapshot(po("fcst.lags", lags = 0L), error = TRUE, variant = snapshot_variant)
  expect_snapshot(po("fcst.lags", lags = c(1L, -1L)), error = TRUE, variant = snapshot_variant)
})

test_that("PipeOpFcstLags rejects duplicate lags", {
  expect_error(po("fcst.lags", lags = c(1L, 1L)), "duplicated")
})

test_that("PipeOpFcstLags lookback is the largest lag", {
  op = po("fcst.lags", lags = c(2L, 5L))
  expect_identical(op$lookback, 5L)
  expect_identical(po("fcst.lags", lags = c(1, 3))$lookback, 3L)
  expect_error(
    {
      op$lookback = 1L
    },
    "read-only"
  )

  op$param_set$values$lags = 1:9
  expect_identical(op$lookback, 9L)
})

test_that("PipeOpFcstLags aligns train features on date-major keyed task", {
  task = make_date_major_panel_task()
  out = po("fcst.lags", lags = 1L)$transform(task)
  res = out$data(cols = c("id", "date", "y", "y_lag_1"))
  setorderv(res, c("id", "date"))
  full = task$data(cols = c("id", "date", "y"))
  setorderv(full, c("id", "date"))
  full[, y_lag_1 := as.numeric(shift(y)), by = id]
  expect_identical(res$y_lag_1, full$y_lag_1)
  expect_identical(res$y, full$y)
})

test_that("PipeOpFcstLags keeps all rows and leaves lags without history missing", {
  task = tsk("airpassengers")
  y = task$truth()
  op = po("fcst.lags", lags = c(1L, 3L))
  out = op$transform(task)
  expect_identical(out$row_ids, task$row_ids)
  expect_identical(out$data(cols = "passengers_lag_1")[[1L]], c(NA, y[-144L]))
  expect_identical(out$data(cols = "passengers_lag_3")[[1L]], c(NA, NA, NA, y[1:141]))

  # only the rows of the task are seen
  out = op$transform(task$clone()$filter(140:144))
  expect_identical(out$data(cols = "passengers_lag_1")[[1L]], c(NA, y[140:143]))
})

test_that("PipeOpFcstLags counts lags in steps of the frequency", {
  data = data.table(t = 1:10, y = as.numeric(1:10))
  task = as_task_fcst(data[-5L], target = "y", order = "t", freq = 1L)
  out = po("fcst.lags", lags = 1:2)$transform(task)$data()
  expect_identical(out$y_lag_1, c(NA, 1, 2, 3, NA, 6, 7, 8, 9))
  expect_identical(out$y_lag_2, c(NA, NA, 1, 2, 4, NA, 6, 7, 8))

  keyed = rbind(data.table(id = "a", data[-5L]), data.table(id = "b", data[-(2:3)]))
  task = as_task_fcst(keyed, target = "y", order = "t", key = "id", freq = 1L)
  out = po("fcst.lags", lags = 2L)$transform(task)$data()
  expect_identical(out$y_lag_2, c(NA, NA, 1, 2, 4, NA, 6, 7, 8, NA, NA, NA, 4, 5, 6, 7, 8))
})

test_that("PipeOpFcstLags requires a forecast task", {
  expect_error(po("fcst.lags")$transform(tsk("mtcars")), "forecast task")
  expect_error(po("fcst.lags")$train(list(tsk("mtcars"))), "forecast task")
})

test_that("PipeOpFcstLags is not confused by columns named like its variables", {
  lag_data = function(task) {
    po("fcst.lags", lags = 1:2)$transform(task)$data()
  }
  expected = lag_data(make_named_task())
  expect_same_values(lag_data(make_named_task(target = "target")), expected)
  expect_same_values(lag_data(make_named_task(key = "lags")), expected)
  expect_same_values(lag_data(make_named_task(key = "key_cols")), expected)
})

test_that("PipeOpFcstLags describes its features in a graph and computes nothing", {
  task = tsk("airpassengers")
  op = po("fcst.lags", lags = 1:3)
  expect_class(op, "PipeOpFcstHistory")
  descriptor = op$train(list(task))[[1L]]
  expect_class(descriptor, "FcstDescriptor")
  expect_identical(descriptor$task, task)
  expect_identical(descriptor$features[[1L]]$param_set$values$lags, 1:3)
  expect_identical(op$state, list())
  expect_identical(op$predict(list(task))[[1L]], task)
  # the task is not modified
  expect_identical(task$feature_names, character())
})
