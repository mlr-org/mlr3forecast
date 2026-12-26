# a feature computed by a function of the observations of a series
PipeOpFcstCustom = R6::R6Class(
  "PipeOpFcstCustom",
  inherit = PipeOpFcstHistory,
  public = list(
    fun = NULL,
    initialize = function(fun) {
      self$fun = fun
      super$initialize(id = "fcst.custom")
    }
  ),
  private = list(
    .transform_dt = function(dt, param_vals) {
      dt[, list(custom = self$fun(y)), by = "series"][, "custom"]
    }
  )
)

test_that("PipeOpFcstHistory is abstract", {
  expect_error(PipeOpFcstHistory$new("history")$train(list(tsk("airpassengers"))), "Abstract")
})

test_that("PipeOpFcstHistory computes the features from the observations it was trained on", {
  task = tsk("airpassengers")
  y = task$truth()
  op = po("fcst.lags", lags = c(3L, 5L))
  out = op$train(list(task$clone()$filter(1:132)))[[1L]]
  # rows with incomplete features are dropped
  expect_identical(out$row_ids, 6:132)
  expect_class(op$state$history, "TaskFcst")
  expect_identical(op$state$history$truth(), y[1:132])
  # the task is not modified
  expect_identical(task$feature_names, character())
  expect_null(task$history)

  # the target of the rows to predict is not used
  data = task$data(cols = c("month", "passengers"))[133:135, passengers := 0]
  newdata = as_task_fcst(data, target = "passengers", order = "month")$filter(133:135)
  out = op$predict(list(newdata))[[1L]]
  expect_identical(out$data(cols = "passengers_lag_3")[[1L]], y[130:132])
  expect_identical(out$data(cols = "passengers_lag_5")[[1L]], y[128:130])

  # training rows get the features of the training, missing ones are kept
  out = op$predict(list(task$clone()$filter(c(50L, 1L))))[[1L]]
  expect_identical(out$data(cols = "passengers_lag_3")[[1L]], c(y[47L], NA))
})

test_that("PipeOpFcstHistory ignores hyperparameters changed after training", {
  task = tsk("airpassengers")
  op = po("fcst.lags", lags = 1:2)
  op$train(list(task))
  op$param_set$set_values(lags = 1:9)
  expect_identical(op$predict(list(task))[[1L]]$feature_names, c("passengers_lag_1", "passengers_lag_2"))
})

test_that("PipeOpFcstHistory errors if a feature needs observations after the last known one", {
  task = tsk("airpassengers")
  learner = as_learner(po("fcst.lags", lags = c(1L, 3L)) %>>% lrn("regr.featureless"))
  learner$train(task, 1:132)
  expect_prediction(learner$predict(task, 133L))
  expect_snapshot(learner$predict(task, 133:135), error = TRUE)
  learner = as_learner(po("fcst.lags", lags = 3L) %>>% lrn("regr.featureless"))$train(task, 1:132)
  expect_prediction(learner$predict(task, 133:135))

  # also if all observations of a feature are unknown
  op = PipeOpFcstCustom$new(function(y) (y - shift(y)) / (shift(y) - shift(y, 2L)))
  op$train(list(task$clone()$filter(1:132)))
  expect_error(op$predict(list(task$clone()$filter(140:144))), "need observations")

  # observations that are missing from the series are not an error
  op = po("fcst.lags", lags = c(12L, 70L))
  op$train(list(task$clone()$filter(c(1:60, 71:132))))
  out = op$predict(list(task$clone()$filter(133:134)))[[1L]]
  expect_identical(out$data(cols = "passengers_lag_12")[[1L]], task$truth(121:122))
  expect_identical(out$data(cols = "passengers_lag_70")[[1L]], c(NA_real_, NA_real_))
})

test_that("PipeOpFcstHistory uses the history and the horizon of the task", {
  task = tsk("airpassengers")
  y = task$truth()
  history = task$clone()$filter(1:140)
  op = po("fcst.lags", lags = 1L)

  train = task$clone()$filter(11:20)
  train$history = history
  out = op$train(list(train))[[1L]]
  expect_identical(out$row_ids, 11:20)
  expect_identical(out$data(cols = "passengers_lag_1")[[1L]], y[10:19])
  expect_identical(op$state$history, history)

  train$horizon = 3L
  expect_identical(op$train(list(train))[[1L]]$data(cols = "passengers_lag_1")[[1L]], y[8:17])
  test = task$clone()$filter(141:143)
  test$horizon = 3L
  expect_identical(op$predict(list(test))[[1L]]$data(cols = "passengers_lag_1")[[1L]], y[138:140])
  # the history of the task to predict takes precedence over the one of the training
  test$history = task$clone()$filter(1:138)
  expect_error(op$predict(list(test)), "need observations")
})

test_that("PipeOpFcstHistory adds the features to the validation task", {
  task = tsk("airpassengers")
  y = task$truth()
  op = po("fcst.lags", lags = 1:3)
  task$internal_valid_task = 133:144
  out = op$train(list(task))[[1L]]
  expect_identical(out$row_ids, 4:132)
  expect_identical(out$internal_valid_task$row_ids, 133:144)
  expect_identical(out$internal_valid_task$data(cols = "passengers_lag_1")[[1L]], y[132:143])
  # validation rows are known observations
  expect_identical(op$state$history$nrow, 144L)
  expect_identical(op$predict(list(task$clone()$filter(144L)))[[1L]]$data(cols = "passengers_lag_1")[[1L]], y[143L])

  # incomplete rows are dropped from the validation task as well
  task = tsk("airpassengers")
  task$internal_valid_task = c(2L, 100L)
  expect_identical(op$train(list(task))[[1L]]$internal_valid_task$row_ids, 100L)
  task = tsk("airpassengers")
  task$internal_valid_task = 2L
  expect_null(op$train(list(task))[[1L]]$internal_valid_task)
})

test_that("PipeOpFcstHistory drops series that are too short", {
  data = data.table(id = rep(c("a", "b"), c(10L, 3L)), t = c(1:10, 1:3), y = as.numeric(1:13))
  task = as_task_fcst(data, target = "y", order = "t", key = "id")
  op = po("fcst.lags", lags = 1:5)
  expect_snapshot(out <- op$train(list(task))[[1L]])
  expect_identical(out$row_ids, 6:10)
  expect_snapshot(op$train(list(task$clone()$filter(11:13))), error = TRUE)
})

test_that("PipeOpFcstHistory errors on series that were not seen during training", {
  task = make_date_major_panel_task(10L)
  ids = split(task$row_ids, task$data(cols = "id")[[1L]])
  op = po("fcst.lags", lags = 1L)
  op$train(list(task$clone()$filter(ids$a)))
  expect_error(op$predict(list(task)), "not seen during training: 'b'")
})

test_that("PipeOpFcstHistory works with other PipeOps in front of and behind it", {
  task = tsk("airpassengers")
  graph = po("fcst.fourier", K = 1L, period = 12) %>>%
    po("fcst.lags", lags = 12L) %>>%
    po("fcst.lags", lags = 13L, id = "more") %>>%
    po("scale", affect_columns = selector_fcst_lags())
  out = graph$train(task$clone()$filter(1:132))[[1L]]
  expect_setequal(out$feature_names, c("C1_12", "S1_12", "passengers_lag_12", "passengers_lag_13"))
  expect_identical(out$row_ids, 14:132)
  expect_equal(mean(out$data(cols = "passengers_lag_12")[[1L]]), 0)
  expect_all_equal(graph$predict(task$clone()$filter(133:144))[[1L]]$missings(), 0L)
})

test_that("PipeOpFcstHistory can be subclassed", {
  task = tsk("airpassengers")
  y = task$truth()
  op = PipeOpFcstCustom$new(function(y) rep.int(y[1L], length(y)))
  out = op$train(list(task))[[1L]]
  # the first row has no observation before it
  expect_identical(out$row_ids, 2:144)
  expect_identical(out$data(cols = "passengers_custom")[[1L]], rep(y[1L], 143L))

  graph = op %>>% LearnerRegrEcho$new("passengers_custom")
  for (learner in list(recursive_forecaster(graph), direct_forecaster(graph, horizons = 12L))) {
    learner$train(task, 1:132)
    expect_identical(learner$predict(task, 133:144)$response, rep(y[1L], 12L))
  }
})
