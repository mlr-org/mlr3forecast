skip_if_not_installed("rpart")

test_that("recursive_forecaster builds the graph learner", {
  task = tsk("airpassengers")
  learner = recursive_forecaster(lrn("regr.rpart"), lags = 1:3)
  expect_class(learner, "GraphLearner")
  expect_identical(learner$id, "regr.rpart.recursive")
  expect_identical(recursive_forecaster(lrn("regr.rpart"), lags = 1:3, id = "x")$id, "x")
  expect_identical(learner$graph$ids(sorted = TRUE), c("fcst.lags", "fcst.recursive"))
  expect_identical(learner$param_set$values$fcst.lags.lags, 1:3)

  explicit = as_learner(po("fcst.lags", lags = 1:3) %>>% po("fcst.recursive", learner = lrn("regr.rpart")))
  expect_identical(
    learner$train(task, 1:132)$predict(task, 133:144)$response,
    explicit$train(task, 1:132)$predict(task, 133:144)$response
  )

  # the learner passed by the user is not modified
  base = lrn("regr.rpart")
  learner = recursive_forecaster(base, lags = 1:3)
  learner$param_set$set_values(fcst.recursive.cp = 0.5)
  expect_null(base$param_set$values$cp)
})

test_that("recursive_forecaster lags", {
  learner = recursive_forecaster(lrn("regr.featureless"), lags = NULL)
  expect_identical(learner$graph$ids(), "fcst.recursive")
  expect_error(recursive_forecaster(lrn("regr.featureless")), "lags")
  expect_identical(
    recursive_forecaster(lrn("regr.featureless"), lags = c(1, 12))$param_set$values$fcst.lags.lags,
    c(1L, 12L)
  )
  expect_error(recursive_forecaster(lrn("regr.featureless"), lags = integer()), "Assertion on 'lags'")
  expect_error(recursive_forecaster(lrn("regr.featureless"), lags = c(1L, 1L)), "Assertion on 'lags'")
  expect_error(recursive_forecaster(lrn("regr.featureless"), lags = 0L), "Assertion on 'lags'")
})

test_that("recursive_forecaster takes a graph as learner", {
  task = tsk("airpassengers")
  learner = recursive_forecaster(po("scale") %>>% lrn("regr.rpart"), lags = 1:3)
  expect_subset(c("fcst.recursive.scale.center", "fcst.recursive.regr.rpart.cp"), learner$param_set$ids())
  expect_prediction(learner$train(task, 1:132)$predict(task, 133:144))
})
