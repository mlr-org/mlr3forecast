skip_if_not_installed("rpart")

make_model_pipeops = function(learner = lrn("regr.rpart"), horizons = 12L) {
  list(
    recursive = po("fcst.recursive", learner = learner),
    direct = po("fcst.direct", learner = learner, horizons = horizons)
  )
}

# the forecaster with the features set directly, to compare the graph against
make_reference = function(pipeop, features) {
  learner = pipeop$learner$clone(deep = TRUE)
  learner$features = features
  learner
}

test_that("PipeOpFcstModel wraps a forecaster", {
  expect_error(PipeOpFcstModel$new(lrn("regr.rpart"), id = "model"), "Forecaster")
  for (pipeop in make_model_pipeops()) {
    expect_class(pipeop, c("PipeOpFcstModel", "PipeOpLearner"))
    expect_class(pipeop$learner, "Forecaster")
    expect_class(pipeop$learner$learner, "LearnerRegrRpart")
    expect_identical(pipeop$param_set$ids(), lrn("regr.rpart")$param_set$ids())
    expect_identical(pipeop$input$train, "*")
    expect_identical(pipeop$input$predict, "TaskFcst")
    expect_identical(pipeop$output$train, "NULL")
    expect_identical(pipeop$output$predict, "PredictionFcst")
  }
  expect_identical(po("fcst.recursive", learner = lrn("regr.rpart"))$id, "fcst.recursive")
  expect_identical(po("fcst.direct", learner = lrn("regr.rpart"), horizons = 2L)$id, "fcst.direct")
  expect_identical(po("fcst.recursive", learner = lrn("regr.rpart"), id = "x", cp = 0.5)$param_set$values$cp, 0.5)
  expect_class(po("fcst.recursive", learner = lrn("regr.rpart"))$learner, "RecursiveForecaster")
  direct = po("fcst.direct", learner = lrn("regr.rpart"), horizons = c(4, 2))
  expect_class(direct$learner, "DirectForecaster")
  expect_identical(direct$learner$horizons, c(2L, 4L))
  expect_error(po("fcst.recursive", learner = lrn("classif.rpart")))
  expect_error(po("fcst.direct", learner = lrn("regr.rpart"), horizons = 0L), "horizons")
})

test_that("PipeOpFcstModel makes a graph a forecast learner", {
  task = tsk("airpassengers")
  for (pipeop in make_model_pipeops()) {
    graph = po("fcst.lags", lags = 1:3) %>>% po("fcst.rolling", window_sizes = 6L) %>>% pipeop
    learner = as_learner(graph)
    expect_class(learner, "GraphLearner")
    expect_identical(learner$task_type, "fcst")
    expect_learner(learner, task = task)
    expect_subset(c("fcst.lags.lags", "fcst.rolling.window_sizes", paste0(pipeop$id, ".cp")), learner$param_set$ids())
    expect_class(learner$base_learner(), "LearnerRegrRpart")

    prediction = learner$train(task, 1:132)$predict(task, 133:144)
    expect_class(prediction, "PredictionFcst")
    features = list(po("fcst.lags", lags = 1:3), po("fcst.rolling", window_sizes = 6L))
    expected = make_reference(pipeop, features)$train(task, 1:132)$predict(task, 133:144)
    expect_identical(prediction$response, expected$response)
    expect_identical(prediction$row_ids, expected$row_ids)

    model = learner$model[[pipeop$id]]$model
    expect_class(model, "forecaster_model")
    expect_identical(map_chr(model$features, "id"), c("fcst.lags", "fcst.rolling"))
    expect_class(learner$base_learner()$model, "rpart")
  }
})

test_that("PipeOpFcstModel hands the features over for the training only", {
  task = tsk("airpassengers")
  for (pipeop in make_model_pipeops()) {
    learner = as_learner(po("fcst.lags", lags = 1:3) %>>% pipeop)
    hash = learner$hash
    phash = learner$phash
    learner$train(task, 1:132)
    expect_identical(learner$graph$pipeops[[pipeop$id]]$learner$features, list())
    expect_identical(learner$hash, hash)
    expect_identical(learner$phash, phash)

    # the next training uses the hyperparameters at that time
    learner$param_set$set_values(fcst.lags.lags = 1:5)
    expect_false(identical(learner$hash, hash))
    expect_identical(learner$phash, phash)
    learner$train(task, 1:132)
    expect_identical(learner$model[[pipeop$id]]$model$features[[1L]]$param_set$values$lags, 1:5)
  }
})

test_that("PipeOpFcstModel errors if its forecaster already has features", {
  task = tsk("airpassengers")
  for (pipeop in make_model_pipeops()) {
    pipeop$learner$features = list(po("fcst.lags", lags = 1:3))
    expect_error(as_learner(pipeop)$train(task, 1:132), "already has features \\('fcst.lags'\\)")
    expect_error(as_learner(po("fcst.lags", lags = 1:2) %>>% pipeop)$train(task, 1:132), "already has features")
  }
})

test_that("PipeOpFcstModel ignores hyperparameters changed after training", {
  task = tsk("airpassengers")
  for (pipeop in make_model_pipeops()) {
    learner = as_learner(po("fcst.lags", lags = 1:3) %>>% pipeop)$train(task, 1:132)
    expected = learner$predict(task, 133:144)$response
    learner$param_set$values[["fcst.lags.lags"]] = 1:2
    learner$param_set$values[[paste0(pipeop$id, ".cp")]] = 0.9
    expect_identical(learner$predict(task, 133:144)$response, expected)
  }
})

test_that("PipeOpFcstModel works without PipeOps in front of it", {
  task = make_date_major_panel_task(10L)
  for (pipeop in make_model_pipeops(lrn("regr.featureless"), horizons = 2L)) {
    learner = as_learner(pipeop)
    expect_identical(learner$task_type, "fcst")
    prediction = learner$train(task, 1:16)$predict(task, 17:20)
    expect_class(prediction, "PredictionFcst")
    expect_identical(learner$model[[pipeop$id]]$model$features, list())
    expect_error(pipeop$train(list(tsk("mtcars"))), "forecast task")
  }
})

test_that("PipeOpFcstModel says that there are no features if its learner cannot be fitted without them", {
  task = tsk("airpassengers")
  for (pipeop in make_model_pipeops()) {
    expect_error(as_learner(pipeop)$train(task, 1:132), "'regr.rpart' failed to train without features.*fcst.lags")
  }
})

test_that("PipeOpFcstModel follows PipeOps that work on the task", {
  data = data.table(t = 1:40, x = as.numeric(101:140), y = sin(1:40))
  task = as_task_fcst(data, target = "y", order = "t")
  double = po("colapply", applicator = function(x) 2 * x, affect_columns = selector_name("x"))
  for (pipeop in make_model_pipeops(LearnerRegrEcho$new("x"), horizons = 5L)) {
    learner = as_learner(double %>>% po("fcst.lags", lags = 1L) %>>% pipeop)$train(task, 1:35)
    expect_identical(learner$predict(task, 36:40)$response, 2 * data$x[36:40])
    expect_identical(learner$predict(task, 10:12)$response, 2 * data$x[10:12])
  }
})

test_that("PipeOpFcstModel takes PipeOps that need the history features in its learner", {
  task = tsk("airpassengers")
  y = task$truth()
  log_lags = po("colapply", applicator = log, affect_columns = selector_fcst_lags())
  inner = log_lags %>>% LearnerRegrEcho$new("passengers_lag_1")
  for (pipeop in make_model_pipeops(inner, horizons = 3L)) {
    learner = as_learner(po("fcst.lags", lags = 1L) %>>% pipeop)
    expect_subset(paste0(pipeop$id, ".colapply.applicator"), learner$param_set$ids())
    expect_class(learner$base_learner(), "LearnerRegrEcho")
    expect_equal(learner$train(task, 1:132)$predict(task, 133L)$response, log(y[132L]))
  }
})

test_that("PipeOpFcstModel predicts the train and test set in a resampling", {
  task = tsk("airpassengers")
  for (pipeop in make_model_pipeops(horizons = 15L)) {
    learner = as_learner(po("fcst.lags", lags = 1:3) %>>% pipeop)
    learner$predict_sets = c("train", "test")
    rr = resample(task, learner, rsmp("fcst.holdout", ratio = 0.9), store_models = TRUE)
    expect_number(rr$aggregate(msr("regr.rmse", predict_sets = "train")), finite = TRUE)
    expect_number(rr$aggregate(msr("regr.rmse")), finite = TRUE)
    # a learner that only received the state predicts with the features of the model
    stored = rr$learners[[1L]]
    test = rr$resampling$test_set(1L)
    expect_identical(stored$predict(task, test)$response, rr$prediction()$response)
  }
})

test_that("PipeOpFcstModel deep clone does not share state", {
  task = tsk("airpassengers")
  for (pipeop in make_model_pipeops(lrn("regr.featureless"), horizons = 2L)) {
    learner = as_learner(po("fcst.lags", lags = 1:3) %>>% pipeop)$train(task, 1:130)
    expected = learner$predict(task, 131:132)
    clone = learner$clone(deep = TRUE)
    expect_identical(clone$predict(task, 131:132)$response, expected$response)
    clone$predict_type = "se"
    clone$param_set$values[[paste0(pipeop$id, ".robust")]] = TRUE
    expect_false(allMissing(clone$train(task, 1:130)$predict(task, 131:132)$se))
    expect_identical(learner$predict_type, "response")
    expect_identical(learner$predict(task, 131:132)$response, expected$response)
  }
})

test_that("PipeOpFcstModel predicts quantiles", {
  task = tsk("airpassengers")
  base = lrn("regr.featureless", predict_type = "quantiles")
  base$quantiles = c(0.1, 0.5, 0.9)
  base$quantile_response = 0.5
  for (pipeop in make_model_pipeops(base)) {
    learner = as_learner(po("fcst.lags", lags = 1:3) %>>% pipeop)
    expect_identical(learner$predict_type, "quantiles")
    prediction = learner$train(task, 1:132)$predict(task, sample(133:144))
    expect_equal(attr(prediction$data$quantiles, "probs"), c(0.1, 0.5, 0.9))
    expect_number(prediction$score(msr("fcst.pinball")), finite = TRUE)
  }
})

test_that("PipeOpFcstModel marshals the models of its learners", {
  task = tsk("airpassengers")
  for (pipeop in make_model_pipeops(make_marshal_stub_learner(), horizons = 2L)) {
    learner = as_learner(po("fcst.lags", lags = 1:3) %>>% pipeop)
    expect_subset("marshal", learner$properties)
    learner$train(task, 1:132)
    expected = learner$predict(task, 133:134)$response
    learner$marshal()
    expect_true(learner$marshaled)
    learner$unmarshal()
    expect_false(learner$marshaled)
    expect_identical(learner$predict(task, 133:134)$response, expected)
  }
})

test_that("PipeOpFcstModel forecast() matches predict()", {
  task = tsk("airpassengers")
  for (pipeop in make_model_pipeops()) {
    learner = as_learner(po("fcst.lags", lags = 1:3) %>>% pipeop)$train(task, 1:132)
    expect_identical(
      forecast(learner, task$clone()$filter(1:132), h = 12L)$response,
      learner$predict(task, 133:144)$response
    )
  }
})

test_that("PipeOpFcstModel works with keyed task", {
  task = make_date_major_panel_task(30L)
  y = task$data(cols = c("id", "date", "y"))
  split = partition(task, ratio = 0.8)
  for (pipeop in make_model_pipeops(LearnerRegrEcho$new("y_lag_1"), horizons = 6L)) {
    learner = as_learner(po("fcst.lags", lags = 1L) %>>% pipeop)$train(task, split$train)
    prediction = as.data.table(learner$predict(task, split$test))
    last = y[split$train][, list(last = y[which.max(date)]), by = "id"]
    expect_identical(prediction$response, as.numeric(last[list(id = prediction$id), on = "id", last]))
  }
})

test_that("PipeOpFcstModel can be encapsulated with a fallback", {
  task = tsk("airpassengers")
  for (pipeop in make_model_pipeops(lrn("regr.debug", error_train = 1), horizons = 15L)) {
    learner = as_learner(po("fcst.lags", lags = 1:3) %>>% pipeop)
    learner$encapsulate("evaluate", lrn("regr.featureless"))
    rr = resample(task, learner, rsmp("fcst.holdout", ratio = 0.9))
    expect_number(rr$aggregate())
    expect_gt(nrow(rr$errors), 0L)
  }
})

test_that("PipeOpFcstModel wrapped in a target transformation", {
  dt = data.table(y = as.numeric(1:60), date = seq(as.Date("2020-01-01"), by = "day", length.out = 60L))
  task = TaskFcst$new("trend", as_data_backend(dt), target = "y", order = "date", freq = "day")
  for (pipeop in make_model_pipeops(horizons = 5L)) {
    learner = as_learner(po("fcst.lags", lags = 1:3) %>>% pipeop)
    wrapped = as_learner(ppl("targettrafo", graph = learner, trafo_pipeop = po("fcst.targetdiff", lag = 1L)))
    expect_identical(wrapped$train(task, 1:55)$predict(task, 56:60)$response, as.numeric(56:60))
  }
})

test_that("PipeOpFcstModel supports a row-wise target transformation inside the learner", {
  task = tsk("airpassengers")
  inner = ppl("targettrafo", graph = lrn("regr.rpart"), trafo_pipeop = po("fcst.targetscale"))
  plain = make_model_pipeops()
  scaled = make_model_pipeops(inner)
  for (i in seq_along(plain)) {
    expected = as_learner(po("fcst.lags", lags = 1:12) %>>% plain[[i]])$train(task, 1:132)$predict(task, 133:144)
    learner = as_learner(po("fcst.lags", lags = 1:12) %>>% scaled[[i]])$train(task, 1:132)
    expect_equal(learner$predict(task, 133:144)$response, expected$response)
  }
  inner = ppl("targettrafo", graph = lrn("regr.rpart"), trafo_pipeop = po("fcst.targetdiff", lag = 1L))
  expect_error(po("fcst.recursive", learner = inner), "PipeOpTargetTrafoDifference")
})

test_that("PipeOpFcstModel averages the forecasts of several forecasters", {
  task = tsk("airpassengers")
  graph = po("fcst.lags", lags = 1:3) %>>%
    gunion(list(
      po("fcst.recursive", learner = lrn("regr.rpart"), id = "tree"),
      po("fcst.direct", learner = lrn("regr.featureless"), horizons = 12L, id = "mean")
    )) %>>%
    po("fcst.avg")
  learner = as_learner(graph)
  expect_identical(learner$task_type, "fcst")
  prediction = learner$train(task, 1:132)$predict(task, 133:144)
  expect_class(prediction, "PredictionFcst")
  tree = recursive_forecaster(lrn("regr.rpart"), lags = 1:3)$train(task, 1:132)$predict(task, 133:144)
  mean = direct_forecaster(lrn("regr.featureless"), lags = 1:3, horizons = 12L)$train(task, 1:132)$predict(
    task,
    133:144
  )
  expect_equal(prediction$response, (tree$response + mean$response) / 2)
})
