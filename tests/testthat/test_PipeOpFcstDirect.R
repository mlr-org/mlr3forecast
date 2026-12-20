test_that("PipeOpFcstDirect is in the dictionary", {
  expect_class(po("fcst.direct", learner = lrn("regr.featureless"), horizons = 3L), "PipeOpFcstDirect")
  expect_error(po("fcst.direct", learner = lrn("regr.featureless")), "horizons")
  expect_subset("fcst.direct", as.data.table(mlr_pipeops)$key)
})

test_that("PipeOpFcstDirect fits one learner per horizon", {
  skip_if_not_installed("rpart")
  task = tsk("airpassengers")
  graph = po("fcst.lags", lags = 1:3) %>>% po("fcst.direct", learner = lrn("regr.rpart"), horizons = c(1L, 3L))
  learner = as_learner(graph)$train(task, 1:132)
  expect_named(learner$model$fcst.direct$model$learners, c("h1", "h3"))
  expect_prediction(learner$predict(task, c(133L, 135L)))
  expect_error(learner$predict(task, 134L), "not trained")

  # a direct forecaster offers neither validation nor internal tuning
  learner = direct_forecaster(make_property_stub_learner(), lags = 1:3, horizons = 3L)
  expect_disjunct(learner$properties, c("internal_tuning", "validation"))
})

test_that("PipeOpFcstDirect hash covers the horizons", {
  make = function(horizons) po("fcst.direct", learner = lrn("regr.featureless"), horizons = horizons)
  expect_identical(make(3L)$hash, make(1:3)$hash)
  expect_false(make(3L)$hash == make(6L)$hash)
  expect_false(make(3L)$phash == make(6L)$phash)
})
