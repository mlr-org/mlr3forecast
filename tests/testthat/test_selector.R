test_that("selector_fcst_lags matches lag features", {
  task = tsk("airpassengers")
  new_task = po("fcst.lags", lags = c(1L, 3L, 12L))$train(list(task))[[1L]]
  selected = selector_fcst_lags()(new_task)
  expect_set_equal(selected, c("passengers_lag_1", "passengers_lag_3", "passengers_lag_12"))
})

test_that("selector_fcst_lags ignores non-lag features", {
  task = tsk("airpassengers")
  task$set_col_roles("month", add = "feature")
  new_task = po("fcst.lags", lags = 1:2)$train(list(task))[[1L]]
  selected = selector_fcst_lags()(new_task)
  expect_set_equal(selected, c("passengers_lag_1", "passengers_lag_2"))
})

test_that("selector_fcst_rolling matches rolling features", {
  task = tsk("airpassengers")
  new_task = po("fcst.rolling", funs = c("mean", "sd"), window_sizes = c(3L, 12L))$train(list(task))[[1L]]
  selected = selector_fcst_rolling()(new_task)
  expect_set_equal(
    selected,
    c(
      "passengers_roll_mean_3_lag_1",
      "passengers_roll_mean_12_lag_1",
      "passengers_roll_sd_3_lag_1",
      "passengers_roll_sd_12_lag_1"
    )
  )
})

test_that("selector_fcst_rolling matches features with a lag", {
  task = tsk("airpassengers")
  new_task = po("fcst.rolling", window_sizes = c(3L, Inf), lag = 2L)$train(list(task))[[1L]]
  expect_set_equal(
    selector_fcst_rolling()(new_task),
    c("passengers_roll_mean_3_lag_2", "passengers_roll_mean_expanding_lag_2")
  )
  expect_identical(selector_fcst_lags()(new_task), character())
})

test_that("selector_fcst_rolling matches expanding-window features", {
  task = tsk("airpassengers")
  new_task = po("fcst.rolling", funs = c("mean", "sd"), window_sizes = c(3L, Inf))$train(list(task))[[1L]]
  selected = selector_fcst_rolling()(new_task)
  expect_set_equal(
    selected,
    c(
      "passengers_roll_mean_3_lag_1",
      "passengers_roll_mean_expanding_lag_1",
      "passengers_roll_sd_3_lag_1",
      "passengers_roll_sd_expanding_lag_1"
    )
  )
})

test_that("selector_fcst_rolling ignores non-rolling features", {
  task = tsk("airpassengers")
  new_task = po("fcst.lags", lags = 1:2)$train(list(task))[[1L]]
  new_task = po("fcst.rolling", funs = "mean", window_sizes = 3L)$train(list(new_task))[[1L]]
  selected = selector_fcst_rolling()(new_task)
  expect_set_equal(selected, "passengers_roll_mean_3_lag_1")
})
