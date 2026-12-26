skip_if_not_installed("rpart")

test_that("recursive_forecaster creates a RecursiveForecaster", {
  task = tsk("airpassengers")
  learner = recursive_forecaster(lrn("regr.rpart"), lags = 1:3)
  expect_class(learner, "RecursiveForecaster")
  expect_identical(learner$id, "regr.rpart.recursive")
  expect_identical(recursive_forecaster(lrn("regr.rpart"), lags = 1:3, id = "x")$id, "x")
  expect_identical(learner$param_set$values$fcst.lags.lags, 1:3)

  explicit = RecursiveForecaster$new(po("fcst.lags", lags = 1:3) %>>% lrn("regr.rpart"))
  expect_identical(
    learner$train(task, 1:132)$predict(task, 133:144)$response,
    explicit$train(task, 1:132)$predict(task, 133:144)$response
  )

  # the learner passed by the user is not modified
  base = lrn("regr.rpart")
  learner = recursive_forecaster(base, lags = 1:3)
  learner$param_set$set_values(regr.rpart.cp = 0.5)
  expect_null(base$param_set$values$cp)
})

test_that("recursive_forecaster lags", {
  # without lags, the learner is wrapped as it is
  learner = recursive_forecaster(lrn("regr.featureless"))
  expect_class(learner$learner, "LearnerRegrFeatureless")
  expect_identical(learner$id, "regr.featureless.recursive")
  expect_error(recursive_forecaster(lrn("regr.featureless"), lags = integer()), "lags")
  expect_error(recursive_forecaster(lrn("regr.featureless"), lags = c(1L, 1L)), "lags")
  expect_error(recursive_forecaster(lrn("regr.featureless"), lags = 0L), "lags")

  # lags are added to the features the graph computes itself
  graph = po("fcst.rolling", window_sizes = 6L) %>>% lrn("regr.rpart")
  expect_identical(
    recursive_forecaster(graph, lags = 1:3)$learner$graph$ids(sorted = TRUE),
    c("fcst.lags", "fcst.rolling", "regr.rpart")
  )
  expect_snapshot(recursive_forecaster(po("fcst.lags") %>>% lrn("regr.rpart"), lags = 1:3), error = TRUE)
})
