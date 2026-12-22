skip_if_not_installed("rpart")

test_that("direct_forecaster builds the graph learner", {
  task = tsk("airpassengers")
  learner = direct_forecaster(lrn("regr.rpart"), lags = 1:3, horizons = 3L)
  expect_class(learner, "GraphLearner")
  expect_identical(learner$id, "regr.rpart.direct")
  expect_identical(direct_forecaster(lrn("regr.rpart"), lags = 1:3, horizons = 3L, id = "x")$id, "x")
  expect_identical(learner$graph$ids(sorted = TRUE), c("fcst.lags", "fcst.direct"))
  expect_identical(learner$graph$pipeops$fcst.direct$learner$horizons, 1:3)

  graph = po("fcst.lags", lags = 1:3) %>>% po("fcst.direct", learner = lrn("regr.rpart"), horizons = 3L)
  explicit = as_learner(graph)
  expect_identical(
    learner$train(task, 1:132)$predict(task, 133:135)$response,
    explicit$train(task, 1:132)$predict(task, 133:135)$response
  )

  learner = direct_forecaster(lrn("regr.featureless"), lags = NULL, horizons = 2L)
  expect_identical(learner$graph$ids(), "fcst.direct")
  expect_error(direct_forecaster(lrn("regr.featureless"), horizons = 2L), "lags")
  expect_error(direct_forecaster(lrn("regr.featureless"), lags = 1:3), "horizons")
})
