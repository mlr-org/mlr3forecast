test_that("PipeOpFcstLags rejects non-positive lags", {
  snapshot_variant = if (packageVersion("paradox") >= "2.0.0") "paradox-2" else NULL
  expect_snapshot(po("fcst.lags", lags = 0L), error = TRUE, variant = snapshot_variant)
  expect_snapshot(po("fcst.lags", lags = c(1L, -1L)), error = TRUE, variant = snapshot_variant)
})

test_that("PipeOpFcstLags rejects duplicate lags", {
  expect_error(po("fcst.lags", lags = c(1L, 1L)), "duplicated")
})

test_that("PipeOpFcstLags aligns train features on date-major keyed task", {
  task = make_date_major_panel_task()
  out = po("fcst.lags", lags = 1L)$train(list(task))[[1L]]
  res = out$data(cols = c("id", "date", "y", "y_lag_1"))
  setorderv(res, c("id", "date"))
  full = task$data(cols = c("id", "date", "y"))
  setorderv(full, c("id", "date"))
  full[, y_lag_1 := as.numeric(shift(y)), by = id]
  full = full[!is.na(y_lag_1)]
  expect_identical(res$y_lag_1, full$y_lag_1)
  expect_identical(res$y, full$y)
})

test_that("PipeOpFcstLags drops the rows with incomplete lags", {
  task = tsk("airpassengers")
  y = task$truth()
  op = po("fcst.lags", lags = c(1L, 3L))
  out = op$train(list(task))[[1L]]
  expect_identical(out$row_ids, 4:144)
  expect_identical(out$data(cols = "passengers_lag_1")[[1L]], y[3:143])
  expect_identical(out$data(cols = "passengers_lag_3")[[1L]], y[1:141])

  # only the rows of the task are seen
  expect_identical(op$train(list(task$clone()$filter(140:144)))[[1L]]$row_ids, 143:144)
})

test_that("PipeOpFcstLags counts lags in steps of the frequency", {
  data = data.table(t = 1:10, y = as.numeric(1:10))
  task = as_task_fcst(data[-5L], target = "y", order = "t", freq = 1L)
  out = po("fcst.lags", lags = 1:2)$train(list(task))[[1L]]$data(cols = c("t", "y_lag_1", "y_lag_2"))
  expect_identical(out$t, c(3:4, 8:10))
  expect_identical(out$y_lag_1, c(2, 3, 7, 8, 9))
  expect_identical(out$y_lag_2, c(1, 2, 6, 7, 8))

  keyed = rbind(data.table(id = "a", data[-5L]), data.table(id = "b", data[-(2:3)]))
  task = as_task_fcst(keyed, target = "y", order = "t", key = "id", freq = 1L)
  out = po("fcst.lags", lags = 2L)$train(list(task))[[1L]]$data(cols = c("t", "y_lag_2"))
  expect_identical(out$t, c(3:4, 6L, 8:10, 6:10))
  expect_identical(out$y_lag_2, c(1, 2, 4, 6, 7, 8, 4, 5, 6, 7, 8))
})

test_that("PipeOpFcstLags requires a forecast task", {
  expect_error(po("fcst.lags")$train(list(tsk("mtcars"))), "requires a forecast task")
})

test_that("PipeOpFcstLags is not confused by columns named like its variables", {
  lag_data = function(task) {
    po("fcst.lags", lags = 1:2)$train(list(task))[[1L]]$data()
  }
  expected = lag_data(make_named_task())
  expect_same_values(lag_data(make_named_task(target = "target")), expected)
  expect_same_values(lag_data(make_named_task(target = "series")), expected)
  expect_same_values(lag_data(make_named_task(key = "series")), expected)
  expect_same_values(lag_data(make_named_task(key = "key_cols")), expected)
  expect_same_values(lag_data(make_named_task(order = "step")), expected)
})
