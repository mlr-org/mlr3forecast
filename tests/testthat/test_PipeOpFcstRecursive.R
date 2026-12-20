test_that("PipeOpFcstRecursive is in the dictionary", {
  expect_class(po("fcst.recursive", learner = lrn("regr.featureless")), "PipeOpFcstRecursive")
  expect_error(po("fcst.recursive"), "learner")
  expect_subset("fcst.recursive", as.data.table(mlr_pipeops)$key)
})

test_that("PipeOpFcstRecursive supports validation through the graph learner", {
  task = tsk("airpassengers")
  y = task$truth()
  learner = recursive_forecaster(make_property_stub_learner(), lags = 1:3)
  expect_subset(c("validation", "internal_tuning"), learner$properties)
  set_validate(learner, validate = 0.2)
  expect_identical(learner$validate, 0.2)
  forecaster = learner$graph$pipeops$fcst.recursive$learner
  expect_identical(forecaster$validate, "predefined")
  expect_identical(forecaster$learner$validate, "predefined")
  learner$train(task)
  expect_named(learner$internal_valid_scores, "fcst.recursive.mse")
  expect_number(learner$internal_valid_scores$fcst.recursive.mse)

  task$internal_valid_task = 133:144
  set_validate(learner, validate = "predefined")
  learner$train(task)
  model = learner$model$fcst.recursive$model
  expect_identical(model$history[["..fitted"]], rep(c(TRUE, FALSE), c(132L, 12L)))
  expect_equal(learner$internal_valid_scores$fcst.recursive.mse, mean((y[133:144] - mean(y[4:132]))^2))

  set_validate(learner, validate = NULL)
  expect_null(learner$validate)
  expect_null(learner$graph$pipeops$fcst.recursive$learner$validate)

  learner = recursive_forecaster(lrn("regr.rpart"), lags = 1:3)
  expect_disjunct(learner$properties, c("internal_tuning", "validation"))
})

test_that("PipeOpFcstRecursive tunes the features and the learner together", {
  skip_if_not_installed("mlr3tuning")
  task = tsk("airpassengers")
  learner = recursive_forecaster(make_property_stub_learner(), lags = 1:3)
  learner$param_set$set_values(
    fcst.recursive.shift = to_tune(0, 1),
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
  expect_number(at$tuning_result$fcst.recursive.shift)
  lags = at$learner$model$fcst.recursive$model$features[[1L]]$param_set$values$lags
  expect_identical(lags, seq_len(at$tuning_result$fcst.lags.lags))
})

test_that("PipeOpFcstRecursive supports internal tuning through the graph learner", {
  skip_if_not_installed("mlr3tuning")
  task = tsk("airpassengers")
  learner = recursive_forecaster(make_property_stub_learner(), lags = 1:3)
  set_validate(learner, validate = "test")
  learner$param_set$set_values(
    fcst.recursive.early_stopping = TRUE,
    fcst.recursive.iter = to_tune(upper = 16L, internal = TRUE)
  )
  at = mlr3tuning::auto_tuner(
    tuner = mlr3tuning::tnr("internal"),
    learner = learner,
    resampling = rsmp("fcst.holdout", ratio = 0.8),
    measure = msr("internal_valid_score", select = "fcst.recursive.mse", minimize = TRUE),
    term_evals = 1L
  )
  at$train(task)
  internal_tuned = at$tuning_result$internal_tuned_values[[1L]]
  expect_named(internal_tuned, "fcst.recursive.iter")
  expect_identical(internal_tuned$fcst.recursive.iter, 8L)
  expect_false(at$learner$param_set$values$fcst.recursive.early_stopping)
  expect_identical(at$learner$param_set$values$fcst.recursive.iter, 8L)
})
