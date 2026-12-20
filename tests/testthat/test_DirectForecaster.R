skip_if_not_installed("rpart")

test_that("DirectForecaster basic train/predict works", {
  task = tsk("airpassengers")
  split = partition(task, ratio = 0.8)
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = length(split$test))
  expect_class(learner, c("DirectForecaster", "Forecaster", "Learner"))
  expect_learner(learner)

  learner$train(task, split$train)
  prediction = learner$predict(task, split$test)

  expect_class(prediction, "PredictionFcst")
  expect_length(prediction$response, length(split$test))
})

test_that("DirectForecaster trains one learner per horizon on the features of the forecast origin", {
  task = tsk("airpassengers")
  y = task$truth()
  lag_cols = paste0("passengers_lag_", 1:3)
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 3L)$train(task, 1:132)
  expect_named(learner$model$learners, c("h1", "h2", "h3"))

  expected = map_dbl(1:3, function(h) {
    data = as.data.table(set_names(shift(y[1:132], h:(h + 2L)), lag_cols))[, passengers := y[1:132]]
    fit = lrn("regr.rpart")$train(as_task_regr(data[(h + 3L):132], target = "passengers"))
    fit$predict_newdata(as.data.table(set_names(as.list(y[132:130]), lag_cols)))$response
  })
  expect_identical(learner$predict(task, 133:135)$response, expected)
  # a single row needs neither the rows before it nor a contiguous grid
  expect_identical(learner$predict(task, 135L)$response, expected[3L])
  expect_identical(learner$predict(task, c(135L, 133L))$response, expected[c(3L, 1L)])
})

test_that("DirectForecaster works with keyed task", {
  skip_if_not_installed("tsibbledata")
  task = tsk("livestock")
  split = partition(task, ratio = 0.99)
  key = task$col_roles$key
  test_dt = task$data(rows = split$test, cols = c(key, task$col_roles$order))
  test_dt[, "..step" := seq_len(.N), by = key]
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = max(test_dt[["..step"]]))

  learner$train(task, split$train)
  prediction = learner$predict(task, split$test)

  expect_class(prediction, "PredictionFcst")
  expect_length(prediction$response, length(split$test))
})

test_that("DirectForecaster horizons", {
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 5)
  expect_identical(learner$horizons, 1:5)
  expect_identical(DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = c(4, 2))$horizons, c(2L, 4L))
  expect_error(
    {
      learner$horizons = 1:2
    },
    "read-only"
  )
  expect_error(DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = integer()), "Must have length >= 1")
  expect_error(DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = c(1L, 1L)), "Contains duplicated values")
  expect_error(DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 0L), "horizons")
})

test_that("DirectForecaster errors when test extends past trained horizons", {
  task = tsk("airpassengers")
  split = partition(task, ratio = 0.8)
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 2)
  learner$train(task, split$train)
  expect_snapshot(learner$predict(task, split$test), error = TRUE)
})

test_that("DirectForecaster routes specific (non-contiguous) horizons by step-distance", {
  task = tsk("airpassengers")
  train_ids = 1:138
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = c(2L, 4L, 6L))
  learner$train(task, train_ids)
  expect_named(learner$model$learners, c("h2", "h4", "h6"))

  prediction = learner$predict(task, 138L + c(2L, 4L, 6L))
  expect_numeric(prediction$response, any.missing = FALSE, len = 3L)
  expect_snapshot(learner$predict(task, 141L), error = TRUE)

  train_task = task$clone()$filter(train_ids)
  newdata = generate_newdata(train_task, 6L)[c(2L, 4L, 6L)]
  expect_identical(learner$predict_newdata(newdata, train_task)$response, prediction$response)
})

test_that("direct_forecaster helper works", {
  learner = direct_forecaster(lrn("regr.rpart"), lags = 1:3, horizons = 3)
  expect_class(learner, "DirectForecaster")
  expect_identical(learner$lags, 1:3)
  expect_identical(learner$horizons, 1:3)

  learner = direct_forecaster(lrn("regr.rpart"), horizons = 2L, features = po("fcst.rolling"), id = "x")
  expect_identical(learner$id, "x")
  expect_identical(learner$features$ids(), "fcst.rolling")
})

test_that("DirectForecaster print", {
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 2L)
  out = capture.output(print(learner))
  expect_match(out, "Features: fcst.lags", all = FALSE, fixed = TRUE)
  expect_match(out, "Horizons: 1 and 2", all = FALSE, fixed = TRUE)
})

test_that("DirectForecaster uses the history features of the forecast origin for rolling windows", {
  task = tsk("airpassengers")
  y = task$truth()
  features = po("fcst.rolling", funs = "mean", window_sizes = c(3L, Inf))
  learner = DirectForecaster$new(LearnerRegrEcho$new("passengers_roll_mean_3"), features = features, horizons = 4L)
  learner$train(task, 1:132)
  expect_equal(learner$predict(task, 133:136)$response, rep(mean(y[130:132]), 4L))
  learner = DirectForecaster$new(
    LearnerRegrEcho$new("passengers_roll_mean_expanding"),
    features = features,
    horizons = 4L
  )
  learner$train(task, 1:132)
  expect_equal(learner$predict(task, 133:136)$response, rep(mean(y[1:132]), 4L))
})

test_that("DirectForecaster exposes one model per horizon", {
  task = tsk("airpassengers")
  learner = direct_forecaster(lrn("regr.rpart"), lags = 1:3, horizons = c(1L, 3L, 6L))
  expect_null(learner$native_model)
  expect_identical(learner$base_learner(0L), learner)
  expect_class(learner$base_learner(), "LearnerRegrRpart")

  learner$train(task)
  expect_named(learner$native_model, c("h1", "h3", "h6"))
  expect_class(learner$native_model$h1, "rpart")
  # the base learner carries the model of the smallest horizon
  expect_identical(learner$base_learner()$model, learner$native_model$h1)

  learner = direct_forecaster(make_native_model_stub_learner(), lags = 1:3, horizons = 1:2)$train(task)
  expect_class(learner$native_model$h2, "regr_native_model_stub_fit")
})

test_that("DirectForecaster drops wrapped-learner properties it cannot honor", {
  learner = direct_forecaster(make_property_stub_learner(), lags = 1:3, horizons = 3L)
  expect_learner(learner)
  expect_disjunct(
    learner$properties,
    c(
      "hotstart_backward",
      "hotstart_forward",
      "importance",
      "internal_tuning",
      "oob_error",
      "selected_features",
      "validation"
    )
  )
  expect_subset("missings", learner$properties)
  expect_error(set_validate(learner, validate = 0.2), "validation")
})

test_that("DirectForecaster delegates importance, selected_features, and oob_error per horizon", {
  task = tsk("airpassengers")
  learner = direct_forecaster(make_property_stub_learner(), lags = 1:3, horizons = 3L)
  expect_error(learner$importance(), "No model stored")
  expect_error(learner$selected_features(), "No model stored")
  expect_error(learner$oob_error(), "No model stored")

  learner$train(task)
  expect_list(learner$importance(), types = "numeric", len = 3L)
  expect_named(learner$importance(), c("h1", "h2", "h3"))
  expect_list(learner$selected_features(), types = "character", len = 3L)
  expect_named(learner$selected_features(), c("h1", "h2", "h3"))
  expect_list(learner$oob_error(), types = "numeric", len = 3L)
  expect_named(learner$oob_error(), c("h1", "h2", "h3"))
})

test_that("DirectForecaster can be tuned", {
  skip_if_not_installed("mlr3tuning")
  task = tsk("airpassengers")
  learner = direct_forecaster(make_property_stub_learner(), lags = 1:3, horizons = 3L)
  learner$param_set$set_values(
    regr.stub.shift = to_tune(0, 1),
    fcst.lags.lags = to_tune(p_int(1L, 6L, trafo = function(x) seq_len(x)))
  )
  at = mlr3tuning::auto_tuner(
    tuner = mlr3tuning::tnr("random_search"),
    learner = learner,
    resampling = rsmp("fcst.cv", folds = 2L, horizon = 3L),
    measure = msr("regr.rmse"),
    term_evals = 2L
  )
  expect_error(at$train(task), NA)
  expect_number(at$tuning_result$regr.stub.shift)
})

test_that("DirectForecaster hash covers horizons", {
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 3L)
  same = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 3L)
  expect_identical(learner$hash, same$hash)
  expect_identical(learner$phash, same$phash)

  other = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 6L)
  expect_false(learner$hash == other$hash)
  expect_false(learner$phash == other$phash)
})
