skip_if_not_installed("rpart")

test_that("direct_forecaster creates a DirectForecaster", {
  task = tsk("airpassengers")
  learner = direct_forecaster(lrn("regr.rpart"), lags = 1:3, horizons = 3L)
  expect_class(learner, "DirectForecaster")
  expect_identical(learner$id, "regr.rpart.direct")
  expect_identical(direct_forecaster(lrn("regr.rpart"), lags = 1:3, horizons = 3L, id = "x")$id, "x")
  expect_identical(learner$horizons, 1:3)

  explicit = DirectForecaster$new(po("fcst.lags", lags = 1:3) %>>% lrn("regr.rpart"), horizons = 3L)
  expect_identical(
    learner$train(task, 1:132)$predict(task, 133:135)$response,
    explicit$train(task, 1:132)$predict(task, 133:135)$response
  )

  expect_class(direct_forecaster(lrn("regr.featureless"), horizons = 2L)$learner, "LearnerRegrFeatureless")
  expect_error(direct_forecaster(lrn("regr.featureless"), lags = 1:3), "horizons")
})
