skip_if_not_installed("rpart")

test_that("RecursiveForecaster basic train/predict works", {
  task = tsk("airpassengers")
  learner = recursive_fcst(lrn("regr.rpart"), lags = 1:3)
  expect_class(learner, c("RecursiveForecaster", "Forecaster", "Learner"))

  split = partition(task, ratio = 0.8)
  learner$train(task, split$train)
  prediction = learner$predict(task, split$test)

  expect_class(prediction, "PredictionFcst")
  expect_length(prediction$response, length(split$test))
})

test_that("RecursiveForecaster feeds its predictions back into the features", {
  task = tsk("airpassengers")
  y = task$truth()
  lag_cols = paste0("passengers_lag_", 1:3)
  learner = recursive_fcst(lrn("regr.rpart"), lags = 1:3)$train(task, 1:132)

  data = as.data.table(set_names(shift(y[1:132], 1:3), lag_cols))[, passengers := y[1:132]]
  fit = lrn("regr.rpart")$train(as_task_regr(data[4:132], target = "passengers"))
  history = y[1:132]
  for (step in 1:12) {
    newdata = as.data.table(set_names(as.list(rev(tail(history, 3L))), lag_cols))
    history = c(history, fit$predict_newdata(newdata)$response)
  }
  expect_identical(learner$predict(task, 133:144)$response, unname(history[133:144]))

  # features with a limited lookback are computed on the trimmed history
  learner = recursive_fcst(
    LearnerRegrEcho$new("passengers_roll_mean_3_lag_1"),
    features = list(po("fcst.rolling", funs = "mean", window_sizes = 3L))
  )
  learner$train(task, 1:132)
  history = y[1:132]
  for (step in 1:12) {
    history = c(history, mean(tail(history, 3L)))
  }
  expect_equal(learner$predict(task, 133:144)$response, history[133:144])
})

test_that("RecursiveForecaster handles a non-unit integer index without explicit freq", {
  dt = data.table(time = seq(0L, by = 2L, length.out = 60L), value = as.numeric(1:60))
  task = as_task_fcst(dt, target = "value", order = "time")
  learner = recursive_fcst(lrn("regr.rpart"), lags = 1:3)

  split = partition(task, ratio = 0.8)
  learner$train(task, split$train)
  expect_prediction(learner$predict(task, split$test))
})

test_that("RecursiveForecaster works with keyed task", {
  task = make_date_major_panel_task(30L)
  y = task$data(cols = c("id", "date", "y"))
  learner = recursive_fcst(LearnerRegrEcho$new("y_lag_1"), lags = 1L)

  split = partition(task, ratio = 0.8)
  learner$train(task, split$train)
  prediction = as.data.table(learner$predict(task, split$test))

  last = y[split$train][, list(last = y[which.max(date)]), by = "id"]
  expect_identical(prediction$response, as.numeric(last[list(id = prediction$id), on = "id", last]))
})

test_that("RecursiveForecaster works with an integer-keyed task", {
  dates = seq(as.Date("2020-01-01"), by = "day", length.out = 30L)
  data = CJ(date = dates, store = c(1L, 2L))
  data[, y := fifelse(store == 1L, 0L, 100L) + rowid(store)]
  task = TaskFcst$new("panel", as_data_backend(data), target = "y", order = "date", key = "store", freq = "day")
  learner = recursive_fcst(lrn("regr.rpart"), lags = 1:3)

  learner$train(task)
  prediction = forecast(learner, task, h = 3L)

  expect_identical(prediction$col_roles, list(order = "date", key = "store"))
  expect_integer(prediction$key$key)
  expect_setequal(unique(prediction$key$key), c(1L, 2L))
  expect_named(as.data.table(prediction), c("store", "date", "row_ids", "truth", "response"))
})

test_that("RecursiveForecaster does not truncate predictions fed back into integer targets", {
  skip_if_not_installed("withr")

  withr::local_seed(1)
  y = as.integer(round(100 + 10 * sin(seq_len(60) / 3) + rnorm(60, sd = 2)))
  dates = seq(as.Date("2020-01-01"), by = "day", length.out = 60L)
  make_task = function(y) {
    TaskFcst$new("t", as_data_backend(data.table(y = y, date = dates)), target = "y", order = "date", freq = "day")
  }
  task_int = make_task(y)
  task_dbl = make_task(as.numeric(y))

  flrn_int = recursive_fcst(lrn("regr.rpart"), lags = 1:3)$train(task_int, 1:50)
  flrn_dbl = recursive_fcst(lrn("regr.rpart"), lags = 1:3)$train(task_dbl, 1:50)
  expect_no_warning(p_int <- flrn_int$predict(task_int, 51:60))
  p_dbl = flrn_dbl$predict(task_dbl, 51:60)
  expect_identical(p_int$response, p_dbl$response)
})

test_that("RecursiveForecaster forecasts the steps between the last observation and the rows to predict", {
  task = tsk("airpassengers")
  learner = recursive_fcst(lrn("regr.rpart"), lags = 1:3)$train(task, 1:132)
  full = learner$predict(task, 133:144)
  expect_identical(learner$predict(task, 140:144)$response, full$response[8:12])
  expect_identical(learner$predict(task, c(134L, 144L))$response, full$response[c(2L, 12L)])

  task = make_date_major_panel_task(10L)
  learner = recursive_fcst(lrn("regr.rpart"), lags = 1:2)$train(task, 1:14)
  full = learner$predict(task, 15:20)
  expect_identical(learner$predict(task, 19:20)$response, full$response[5:6])
})

test_that("RecursiveForecaster cannot skip steps if the learner needs other features for them", {
  data = data.table(t = 1:40, x = as.numeric(101:140), y = sin(1:40))
  task = as_task_fcst(data, target = "y", order = "t")
  learner = recursive_fcst(lrn("regr.rpart"), lags = 1:2)$train(task, 1:35)
  expect_prediction(learner$predict(task, 36:40))
  expect_snapshot(learner$predict(task, 38:40), error = TRUE)
})

test_that("RecursiveForecaster exposes the base learner", {
  learner = recursive_fcst(as_learner(po("scale") %>>% lrn("regr.rpart")), lags = 1:3)
  expect_identical(learner$base_learner(0L), learner)
  expect_class(learner$base_learner(), "LearnerRegrRpart")
  expect_null(learner$native_model)

  learner$train(tsk("airpassengers"))
  expect_null(learner$learner$model)
  expect_class(learner$learner, "GraphLearner")
  expect_class(learner$base_learner()$model, "rpart")
  expect_class(learner$native_model, "rpart")

  learner = recursive_fcst(po("learner", lrn("regr.rpart"), id = "tree"), lags = 1:3)$train(tsk("airpassengers"))
  expect_class(learner$native_model, "rpart")
  learner = recursive_fcst(make_native_model_stub_learner(), lags = 1:3)$train(tsk("airpassengers"))
  expect_class(learner$native_model, "regr_native_model_stub_fit")
})

test_that("RecursiveForecaster keeps supported wrapped-learner properties", {
  learner = recursive_fcst(make_property_stub_learner(), lags = 1:3)
  expect_learner(learner)
  expect_disjunct(learner$properties, c("exogenous", "hotstart_backward", "hotstart_forward"))
  expect_subset(
    c("importance", "internal_tuning", "missings", "oob_error", "selected_features", "validation"),
    learner$properties
  )

  learner = recursive_fcst(lrn("regr.rpart"), lags = 1:3)
  expect_disjunct(
    learner$properties,
    c("hotstart_backward", "hotstart_forward", "internal_tuning", "validation")
  )
  expect_error(set_validate(learner, validate = 0.2), "validation")
  expect_error(set_validate(learner, validate = NULL), "validation")
  expect_error(
    {
      learner$validate = 0.2
    },
    "validation"
  )
})

test_that("RecursiveForecaster supports validation", {
  task = tsk("airpassengers")
  learner = recursive_fcst(make_property_stub_learner(), lags = 1:3)
  set_validate(learner, validate = 0.2)
  expect_identical(learner$validate, 0.2)
  expect_identical(learner$learner$validate, "predefined")

  learner$train(task)
  expect_named(learner$internal_valid_scores, "regr.stub.mse")
  expect_number(learner$internal_valid_scores$regr.stub.mse)

  # validation rows are part of the history, so the rows after them are forecast from the last of them
  split = partition(task, ratio = 0.9)
  learner$train(task, split$train)
  history = learner$model$history
  expect_identical(nrow(history), length(split$train))
  expect_lt(sum(history[["..fitted"]]), length(split$train))
  expect_r6_class(learner$predict(task, split$test), "PredictionFcst")

  set_validate(learner, validate = NULL)
  expect_null(learner$validate)
  expect_null(learner$learner$validate)
  learner$train(task)
  expect_null(learner$internal_valid_scores)
})

test_that("RecursiveForecaster supports predefined validation tasks", {
  task = tsk("airpassengers")
  y = task$truth()
  task$internal_valid_task = 133:144
  learner = recursive_fcst(make_property_stub_learner(), lags = 1:3)
  set_validate(learner, validate = "predefined")
  learner$train(task)

  # the first rows lack the lags, the validation rows are not fitted
  expect_identical(learner$native_model$mean, mean(y[4:132]))
  expect_equal(learner$internal_valid_scores$regr.stub.mse, mean((y[133:144] - mean(y[4:132]))^2))
  expect_identical(learner$model$history[["..fitted"]], rep(c(TRUE, FALSE), c(132L, 12L)))
})

test_that("RecursiveForecaster keeps the validation rows as history", {
  data = data.table(t = 1:40, x = as.numeric(101:140), y = sin(1:40))
  task = as_task_fcst(data, target = "y", order = "t")
  valid_task = task$clone()$filter(1:35)
  valid_task$internal_valid_task = 31:35
  learner = recursive_fcst(make_property_stub_learner(), lags = 1L)
  set_validate(learner, validate = "predefined")
  learner$train(valid_task)
  expect_identical(learner$native_model$mean, mean(data$y[2:30]))
  # without the validation rows the steps 31 to 35 would have to be forecast, which the feature x prevents
  expect_prediction(learner$predict(task, 36:40))
  expect_prediction(learner$predict(task, 31:40))

  learner = recursive_fcst(make_property_stub_learner(), lags = 1L)$train(valid_task)
  expect_error(learner$predict(task, 36:40), "Cannot forecast across 5 step")
})

test_that("RecursiveForecaster delegates importance, selected_features, and oob_error", {
  task = tsk("airpassengers")
  learner = recursive_fcst(make_property_stub_learner(), lags = 1:3)
  expect_error(learner$importance(), "No model stored")
  expect_error(learner$selected_features(), "No model stored")
  expect_error(learner$oob_error(), "No model stored")

  learner$train(task)
  expect_numeric(learner$importance(), names = "unique")
  expect_character(learner$selected_features(), any.missing = FALSE)
  expect_identical(learner$oob_error(), 42)

  base = learner$base_learner()
  expect_r6_class(base, "LearnerRegrPropertyStub")
  expect_false(is.null(base$model))
})

test_that("RecursiveForecaster is configured for validation inside a graph learner", {
  task = tsk("airpassengers")
  y = task$truth()
  task$internal_valid_task = 133:144
  learner = as_learner(po("nop") %>>% recursive_fcst(make_property_stub_learner(), lags = 1:3, id = "flrn"))
  expect_subset(c("validation", "internal_tuning"), learner$properties)
  set_validate(learner, validate = "predefined")
  forecaster = learner$graph$pipeops$flrn$learner
  expect_identical(forecaster$validate, "predefined")
  expect_identical(forecaster$base_learner()$validate, "predefined")
  learner$train(task)
  expect_equal(learner$internal_valid_scores$flrn.regr.stub.mse, mean((y[133:144] - mean(y[4:132]))^2))

  set_validate(learner, validate = NULL)
  expect_null(learner$graph$pipeops$flrn$learner$validate)
})

test_that("RecursiveForecaster tunes the features and the learner together", {
  skip_if_not_installed("mlr3tuning")
  task = tsk("airpassengers")
  learner = recursive_fcst(make_property_stub_learner(), lags = to_tune(p_int(1L, 6L, trafo = seq_len)))
  learner$param_set$set_values(regr.stub.shift = to_tune(0, 1))
  at = mlr3tuning::auto_tuner(
    tuner = mlr3tuning::tnr("random_search"),
    learner = learner,
    resampling = rsmp("fcst.cv", folds = 2L, horizon = 3L),
    measure = msr("regr.rmse"),
    term_evals = 2L
  )
  expect_error(at$train(task), NA)
  expect_number(at$tuning_result$regr.stub.shift)
  lags = at$learner$learner_model$model$fcst.lags$param_vals$lags
  expect_identical(lags, seq_len(at$tuning_result$fcst.lags.lags))
})

test_that("RecursiveForecaster takes an AutoTuner as learner", {
  skip_if_not_installed("mlr3tuning")
  task = tsk("airpassengers")
  graph = history_graph(make_property_stub_learner(), lags = to_tune(p_int(1L, 6L, trafo = seq_len)))
  at = mlr3tuning::auto_tuner(
    tuner = mlr3tuning::tnr("random_search"),
    learner = as_learner(graph),
    resampling = rsmp("fcst.holdout", ratio = 0.8),
    measure = msr("regr.rmse"),
    term_evals = 2L
  )
  learner = recursive_forecaster(at)$train(task, 1:132)
  expect_prediction(learner$predict(task, 133:144))
  expect_class(learner$learner_model, "AutoTuner")
  expect_identical(learner$learner_model$learner$model$fcst.lags$history$nrow, 132L)
  expect_error(recursive_forecaster(at, lags = 1:3), "already contains")
})

test_that("RecursiveForecaster supports internal tuning", {
  skip_if_not_installed("mlr3tuning")
  task = tsk("airpassengers")
  learner = recursive_fcst(make_property_stub_learner(), lags = 1:3)
  set_validate(learner, validate = "test")
  learner$param_set$set_values(
    regr.stub.early_stopping = TRUE,
    regr.stub.iter = to_tune(upper = 16L, internal = TRUE)
  )
  at = mlr3tuning::auto_tuner(
    tuner = mlr3tuning::tnr("internal"),
    learner = learner,
    resampling = rsmp("fcst.holdout", ratio = 0.8),
    measure = msr("internal_valid_score", select = "regr.stub.mse", minimize = TRUE),
    term_evals = 1L
  )
  at$train(task)

  internal_tuned = at$tuning_result$internal_tuned_values[[1L]]
  expect_named(internal_tuned, "regr.stub.iter")
  expect_identical(internal_tuned$regr.stub.iter, 8L)
  # disable_in_tune switches early stopping off for the final refit
  expect_false(at$learner$param_set$values$regr.stub.early_stopping)
  expect_identical(at$learner$param_set$values$regr.stub.iter, 8L)
})

test_that("RecursiveForecaster rejects parallel prediction", {
  learner = recursive_fcst(lrn("regr.featureless"), lags = 1:3)
  expect_false(learner$parallel_predict)
  learner$parallel_predict = FALSE
  expect_error(
    {
      learner$parallel_predict = TRUE
    },
    "does not support"
  )
  expect_false(learner$parallel_predict)
})
