test_that("PipeOpFcstRolling lookback covers the lag and the largest window", {
  op = po("fcst.rolling", funs = c("mean", "max"), window_sizes = c(3L, 7L), lag = 2L)
  expect_identical(op$lookback, 8)
  expect_error(
    {
      op$lookback = 1L
    },
    "read-only"
  )
  expect_identical(po("fcst.rolling", window_sizes = c(3, Inf))$lookback, Inf)

  op$param_set$values$lag = 5L
  expect_identical(op$lookback, 11)
})

test_that("PipeOpFcstRolling keeps all rows and leaves incomplete windows missing", {
  task = tsk("airpassengers")
  y = task$truth()
  op = po("fcst.rolling", funs = "mean", window_sizes = 3L, lag = 2L)
  out = op$transform(task)
  expect_identical(out$row_ids, task$row_ids)
  expected = c(rep(NA, 4L), map_dbl(5:144, function(t) mean(y[(t - 4L):(t - 2L)])))
  expect_equal(out$data(cols = "passengers_roll_mean_3_lag_2")[[1L]], expected)

  # predict only sees the rows it receives
  out = op$transform(task$clone()$filter(139:144))
  expect_equal(out$data(cols = "passengers_roll_mean_3_lag_2")[[1L]], c(rep(NA, 4L), expected[143:144]))
})

test_that("PipeOpFcstRolling names the features after the lag", {
  task = tsk("airpassengers")
  graph = po("fcst.rolling", id = "roll1", window_sizes = 3L) %>>%
    po("fcst.rolling", id = "roll2", window_sizes = c(3, Inf), lag = 2L)
  out = task
  for (feature in graph$train(task)[[1L]]$features) {
    out = feature$transform(out)
  }
  expect_identical(
    out$feature_names,
    c("passengers_roll_mean_3_lag_1", "passengers_roll_mean_3_lag_2", "passengers_roll_mean_expanding_lag_2")
  )
  data = out$data()
  expect_identical(data$passengers_roll_mean_3_lag_2, shift(data$passengers_roll_mean_3_lag_1))

  learner = as_learner(graph %>>% po("fcst.recursive", learner = lrn("regr.featureless")))$train(task, 1:132)
  expect_identical(learner$model$fcst.recursive$model$learners[[1L]]$train_task$feature_names, out$feature_names)
})

test_that("PipeOpFcstRolling leaves windows across a gap missing", {
  data = data.table(t = 1:10, y = as.numeric(1:10))
  task = as_task_fcst(data[-5L], target = "y", order = "t", freq = 1L)
  out = po("fcst.rolling", funs = "sum", window_sizes = 2L)$transform(task)$data()
  expect_identical(out$y_roll_sum_2_lag_1, c(NA, NA, 3, 5, NA, NA, 13, 15, 17))
})

test_that("PipeOpFcstRolling adds one feature per function and window size", {
  task = tsk("airpassengers")
  po = po("fcst.rolling", funs = c("mean", "sd"), window_sizes = c(3L, 12L), lag = 1L)

  out = po$transform(task)
  expected = c(
    "passengers_roll_mean_3_lag_1",
    "passengers_roll_mean_12_lag_1",
    "passengers_roll_sd_3_lag_1",
    "passengers_roll_sd_12_lag_1"
  )
  expect_subset(expected, out$feature_names)
  expect_identical(out$nrow, task$nrow)

  descriptor = po$train(list(task))[[1L]]
  expect_class(descriptor, "FcstDescriptor")
  expect_identical(map_chr(descriptor$features, "id"), "fcst.rolling")
  expect_identical(po$predict(list(task))[[1L]], task)
})

test_that("PipeOpFcstRolling works with keyed task", {
  skip_if_not_installed("tsibbledata")
  task = tsk("livestock")
  po = po("fcst.rolling", funs = "mean", window_sizes = 3L)

  out = po$transform(task)
  expect_true(any(endsWith(out$feature_names, "_roll_mean_3_lag_1")))
  expect_identical(out$nrow, task$nrow)
})

test_that("PipeOpFcstRolling aligns train features on date-major keyed task", {
  task = make_date_major_panel_task()
  out = po("fcst.rolling", funs = "mean", window_sizes = 2L, lag = 1L)$transform(task)
  res = out$data(cols = c("id", "date", "y", "y_roll_mean_2_lag_1"))
  setorderv(res, c("id", "date"))
  full = task$data(cols = c("id", "date", "y"))
  setorderv(full, c("id", "date"))
  full[, y_roll_mean_2_lag_1 := frollmean(shift(y), 2L), by = id]
  expect_identical(res$y_roll_mean_2_lag_1, full$y_roll_mean_2_lag_1)
  expect_identical(res$y, full$y)
})

test_that("PipeOpFcstRolling supports expanding windows via Inf", {
  task = tsk("airpassengers")
  out = po("fcst.rolling", funs = "mean", window_sizes = Inf, lag = 1L)$transform(task)
  expect_subset("passengers_roll_mean_expanding_lag_1", out$feature_names)

  y = task$truth()
  expected = map_dbl(seq_along(y), function(t) if (t == 1L) NA_real_ else mean(y[seq_len(t - 1L)]))
  expect_equal(out$data(cols = "passengers_roll_mean_expanding_lag_1")[[1L]], expected)
})

test_that("PipeOpFcstRolling expanding min/max yield NA, not infinite, for empty windows", {
  task = tsk("airpassengers")
  po = po("fcst.rolling", funs = c("min", "max"), window_sizes = Inf, lag = 1L)
  out = po$transform(task)
  cols = c("passengers_roll_min_expanding_lag_1", "passengers_roll_max_expanding_lag_1")
  res = out$data(cols = cols)
  expect_all_equal(unlist(res[1L]), NA_real_)
  expect_all_true(is.finite(unlist(res[-1L])))
})

test_that("PipeOpFcstRolling mixes finite and expanding windows", {
  task = tsk("airpassengers")
  out = po("fcst.rolling", funs = c("mean", "sd"), window_sizes = c(3L, Inf))$transform(task)
  expected = c(
    "passengers_roll_mean_3_lag_1",
    "passengers_roll_sd_3_lag_1",
    "passengers_roll_mean_expanding_lag_1",
    "passengers_roll_sd_expanding_lag_1"
  )
  expect_subset(expected, out$feature_names)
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
  roll_data = function(task) po("fcst.rolling", funs = "mean", window_sizes = 3L)$transform(task)$data()
  expected = roll_data(make_named_task())
  expect_same_values(roll_data(make_named_task(target = "target")), expected)
  expect_same_values(roll_data(make_named_task(key = "roll_spec")), expected)
  expect_same_values(roll_data(make_named_task(key = "key_cols")), expected)
})
