test_that("PipeOpFcstRolling drops the rows with incomplete windows", {
  task = tsk("airpassengers")
  y = task$truth()
  op = po("fcst.rolling", funs = "mean", window_sizes = 3L, lag = 2L)
  out = op$train(list(task))[[1L]]
  expect_identical(out$row_ids, 5:144)
  expected = map_dbl(5:144, function(t) mean(y[(t - 4L):(t - 2L)]))
  expect_equal(out$data(cols = "passengers_roll_mean_3_lag_2")[[1L]], expected)

  # only the rows of the task are seen
  expect_identical(op$train(list(task$clone()$filter(139:144)))[[1L]]$row_ids, 143:144)
})

test_that("PipeOpFcstRolling names the features after the lag", {
  task = tsk("airpassengers")
  graph = po("fcst.rolling", id = "roll1", window_sizes = 3L) %>>%
    po("fcst.rolling", id = "roll2", window_sizes = c(3, Inf), lag = 2L)
  out = graph$train(task)[[1L]]
  expect_identical(
    out$feature_names,
    c("passengers_roll_mean_3_lag_1", "passengers_roll_mean_3_lag_2", "passengers_roll_mean_expanding_lag_2")
  )
  data = out$data()
  expect_equal(data$passengers_roll_mean_3_lag_2[-1L], head(data$passengers_roll_mean_3_lag_1, -1L))
})

test_that("PipeOpFcstRolling leaves out windows across a gap", {
  data = data.table(t = 1:10, y = as.numeric(1:10))
  task = as_task_fcst(data[-5L], target = "y", order = "t", freq = 1L)
  out = po("fcst.rolling", funs = "sum", window_sizes = 2L)$train(list(task))[[1L]]
  out = out$data(cols = c("t", "y_roll_sum_2_lag_1"))
  expect_identical(out$t, c(3:4, 8:10))
  expect_equal(out$y_roll_sum_2_lag_1, c(3, 5, 13, 15, 17))
})

test_that("PipeOpFcstRolling adds one feature per function and window size", {
  task = tsk("airpassengers")
  y = task$truth()
  op = po("fcst.rolling", funs = c("mean", "median", "sd", "min", "max", "sum"), window_sizes = c(3L, 12L, Inf))
  out = op$train(list(task))[[1L]]
  spec = CJ(
    fn = c("mean", "median", "sd", "min", "max", "sum"),
    size = c("3", "12", "expanding"),
    sorted = FALSE
  )
  expect_identical(out$feature_names, sprintf("passengers_roll_%s_%s_lag_1", spec$fn, spec$size))
  expect_identical(out$row_ids, 13:144)

  row = out$data(rows = 100L, cols = out$feature_names)
  expected = pmap(spec, function(fn, size) get(fn)(tail(y[1:99], if (size == "expanding") 99L else as.integer(size))))
  expect_equal(unlist(row, use.names = FALSE), unlist(expected))
})

test_that("PipeOpFcstRolling works with keyed task", {
  skip_if_not_installed("tsibbledata")
  task = tsk("livestock")
  out = po("fcst.rolling", funs = "mean", window_sizes = 3L)$train(list(task))[[1L]]
  expect_subset("count_roll_mean_3_lag_1", out$feature_names)
  expect_identical(out$missings("count_roll_mean_3_lag_1"), c(count_roll_mean_3_lag_1 = 0L))
  expect_lt(out$nrow, task$nrow)
})

test_that("PipeOpFcstRolling aligns train features on date-major keyed task", {
  task = make_date_major_panel_task()
  out = po("fcst.rolling", funs = "mean", window_sizes = 2L, lag = 1L)$train(list(task))[[1L]]
  res = out$data(cols = c("id", "date", "y", "y_roll_mean_2_lag_1"))
  setorderv(res, c("id", "date"))
  full = task$data(cols = c("id", "date", "y"))
  setorderv(full, c("id", "date"))
  full[, y_roll_mean_2_lag_1 := frollmean(shift(y), 2L), by = id]
  full = full[!is.na(y_roll_mean_2_lag_1)]
  expect_equal(res$y_roll_mean_2_lag_1, full$y_roll_mean_2_lag_1)
  expect_identical(res$y, full$y)
})

test_that("PipeOpFcstRolling supports expanding windows via Inf", {
  task = tsk("airpassengers")
  y = task$truth()
  out = po("fcst.rolling", funs = c("mean", "min", "max"), window_sizes = Inf, lag = 1L)$train(list(task))[[1L]]
  # the window of the first row is empty
  expect_identical(out$row_ids, 2:144)
  data = out$data()
  expect_equal(data$passengers_roll_mean_expanding_lag_1, map_dbl(1:143, function(t) mean(y[seq_len(t)])))
  expect_identical(data$passengers_roll_min_expanding_lag_1, cummin(y[-144L]))
  expect_identical(data$passengers_roll_max_expanding_lag_1, cummax(y[-144L]))
})

test_that("PipeOpFcstRolling rejects non-integer finite window sizes", {
  snapshot_variant = if (packageVersion("paradox") >= "2.0.0") "paradox-2" else NULL
  expect_snapshot(po("fcst.rolling", window_sizes = 2.5), error = TRUE, variant = snapshot_variant)
})

test_that("PipeOpFcstRolling rejects duplicate window sizes and functions", {
  expect_error(po("fcst.rolling", window_sizes = c(3L, 3L)), "duplicated")
  expect_error(po("fcst.rolling", funs = c("mean", "mean")), "duplicated")
})

test_that("PipeOpFcstRolling is not confused by columns named like its variables", {
  roll_data = function(task) po("fcst.rolling", funs = "mean", window_sizes = 3L)$train(list(task))[[1L]]$data()
  expected = roll_data(make_named_task())
  expect_same_values(roll_data(make_named_task(target = "target")), expected)
  expect_same_values(roll_data(make_named_task(target = "series")), expected)
  expect_same_values(roll_data(make_named_task(key = "spec")), expected)
  expect_same_values(roll_data(make_named_task(key = "key_cols")), expected)
})
