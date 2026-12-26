skip_if_not_installed("rpart")

make_forecasters = function(learner = lrn("regr.rpart"), ..., horizons = 12L) {
  list(
    recursive = recursive_fcst(learner, ...),
    direct = direct_fcst(learner, ..., horizons = horizons)
  )
}

test_that("Forecaster is abstract", {
  learner = Forecaster$new(lrn("regr.featureless"), suffix = "abstract")
  expect_error(learner$train(tsk("airpassengers")), "Abstract")
})

test_that("Forecaster wraps a regression learner", {
  for (learner in make_forecasters()) {
    expect_class(learner, "Learner")
    expect_class(learner$learner, "LearnerRegrRpart")
    expect_class(learner$base_learner(), "LearnerRegrRpart")
    expect_identical(learner$task_type, "fcst")
    expect_identical(learner$param_set$ids(), lrn("regr.rpart")$param_set$ids())
    expect_error(
      {
        learner$learner = NULL
      },
      "read-only"
    )
  }
  expect_identical(RecursiveForecaster$new(lrn("regr.rpart"))$id, "regr.rpart.recursive")
  expect_identical(DirectForecaster$new(lrn("regr.rpart"), horizons = 2L)$id, "regr.rpart.direct")
  expect_identical(RecursiveForecaster$new(lrn("regr.rpart"), id = "x")$id, "x")

  # the learner passed by the user is not modified
  base = lrn("regr.rpart")
  learner = RecursiveForecaster$new(base)
  learner$param_set$set_values(cp = 0.5)
  expect_null(base$param_set$values$cp)
})

test_that("Forecaster accepts a graph or a GraphLearner as learner", {
  task = tsk("airpassengers")
  graph = po("fcst.lags", lags = 1:3) %>>% po("scale") %>>% lrn("regr.rpart")
  for (learner in c(make_forecasters(graph), make_forecasters(as_learner(graph)))) {
    expect_class(learner$learner, "GraphLearner")
    expect_subset(c("fcst.lags.lags", "scale.center", "regr.rpart.cp"), learner$param_set$ids())
    expect_class(learner$base_learner(), "LearnerRegrRpart")
    expect_prediction(learner$train(task, 1:132)$predict(task, 133:144))
  }
  # the graph passed by the user is not modified
  expect_null(graph$pipeops$fcst.lags$state)
})

test_that("Forecaster takes PipeOps in front of and behind the PipeOps that compute features from the history", {
  data = data.table(t = 1:40, x = as.numeric(101:140), y = 2 + sin(1:40))
  task = as_task_fcst(data, target = "y", order = "t")
  double = po("colapply", id = "double", applicator = function(x) 2 * x, affect_columns = selector_name("x"))
  log_lags = po("colapply", id = "log", applicator = log, affect_columns = selector_fcst_lags())
  graph = double %>>% po("fcst.lags", lags = 1L) %>>% log_lags
  for (learner in make_forecasters(graph %>>% LearnerRegrEcho$new("x"), horizons = 5L)) {
    learner$train(task, 1:35)
    expect_identical(learner$predict(task, 36:40)$response, 2 * data$x[36:40])
    expect_identical(learner$predict(task, 10:12)$response, 2 * data$x[10:12])
  }
  for (learner in make_forecasters(graph %>>% LearnerRegrEcho$new("y_lag_1"), horizons = 5L)) {
    expect_equal(learner$train(task, 1:35)$predict(task, 36L)$response, log(data$y[35L]))
  }
})

test_that("Forecaster computes features in parallel branches", {
  task = tsk("airpassengers")
  ops = list(po("fcst.lags", lags = 1:3), po("fcst.rolling", window_sizes = 6L))
  expected = make_forecasters(features = ops, horizons = 3L)
  # the branches drop different training rows, their order does not matter
  for (branches in list(ops, rev(ops))) {
    learners = make_forecasters(gunion(branches) %>>% po("featureunion") %>>% lrn("regr.rpart"), horizons = 3L)
    for (i in seq_along(learners)) {
      expect_identical(
        learners[[i]]$train(task, 1:132)$predict(task, 133:135)$response,
        expected[[i]]$train(task, 1:132)$predict(task, 133:135)$response
      )
    }
  }
})

test_that("Forecaster matches a graph without forecaster if its features are known for all rows to predict", {
  task = tsk("airpassengers")
  graph = po("fcst.lags", lags = 12:14) %>>% lrn("regr.rpart")
  expected = as_learner(graph)$train(task, 1:132)$predict(task, 121:144)
  learner = recursive_forecaster(graph)$train(task, 1:132)
  expect_identical(learner$predict(task, 121:144)$response, expected$response)
})

test_that("Forecaster keeps the order column apart from the feature of the same name", {
  task = as_task_fcst(data.table(t = 1:40, y = as.numeric(1:40)), target = "y", order = "t")
  task$set_col_roles("t", add_to = "feature")
  graph = po("scale") %>>% po("fcst.lags", lags = 1L) %>>% LearnerRegrEcho$new("t")
  for (learner in make_forecasters(graph, horizons = 5L)) {
    expect_equal(
      learner$train(task, 1:35)$predict(task, 36:40)$response,
      (36:40 - mean(2:35)) / sd(2:35),
      tolerance = 0.1
    )
  }
})

test_that("Forecaster returns the fitted learners", {
  task = tsk("airpassengers")
  learners = make_forecasters(lags = 1:3, horizons = 2L)
  for (learner in learners) {
    expect_null(learner$learner_model)
    learner$train(task, 1:132)
    # the wrapped learner stays untrained
    expect_null(learner$learner$model)
    expect_error(
      {
        learner$learner_model = NULL
      },
      "read-only"
    )
  }
  expect_class(learners$recursive$learner_model, "GraphLearner")
  expect_identical(learners$recursive$learner_model$model$regr.rpart$model, learners$recursive$native_model)
  expect_named(learners$direct$learner_model, c("h1", "h2"))
  expect_identical(learners$direct$learner_model$h2$model$regr.rpart$model, learners$direct$native_model$h2)
})

test_that("Forecaster predicts with the state alone", {
  task = tsk("airpassengers")
  for (learner in make_forecasters(lags = 1:3)) {
    fresh = learner$clone(deep = TRUE)
    learner$train(task, 1:132)
    fresh$state = learner$state
    expect_identical(fresh$predict(task, 133:144)$response, learner$predict(task, 133:144)$response)
  }
})

test_that("Forecaster rejects learners it cannot wrap", {
  lags = po("fcst.lags", lags = 1:3)
  diffed = ppl("targettrafo", graph = lrn("regr.rpart"), trafo_pipeop = po("fcst.targetdiff", lag = 1L))
  expect_snapshot(RecursiveForecaster$new(lags %>>% diffed), error = TRUE)
  expect_error(DirectForecaster$new(lags %>>% diffed, horizons = 3L), "PipeOpTargetTrafoDifference")
  expect_error(RecursiveForecaster$new(po("nop") %>>% as_learner(diffed)), "PipeOpTargetTrafoDifference")

  # the features would be computed on the original scale
  for (graph in list(lags %>>% lrn("regr.rpart"), as_learner(lags %>>% lrn("regr.rpart")))) {
    scaled = ppl("targettrafo", graph = graph, trafo_pipeop = po("fcst.targetscale"))
    expect_snapshot(RecursiveForecaster$new(scaled), error = TRUE)
  }

  expect_snapshot(RecursiveForecaster$new(recursive_forecaster(lrn("regr.rpart"), lags = 1:3)), error = TRUE)
  expect_error(RecursiveForecaster$new(po("nop") %>>% lrn("fcst.ets")), "'fcst.ets' already forecasts")
  expect_error(RecursiveForecaster$new(lrn("classif.rpart")), "task type 'classif'")
  expect_error(RecursiveForecaster$new(lags), "Prediction")
})

test_that("Forecaster works without features", {
  task = make_date_major_panel_task(10L)
  for (learner in make_forecasters(lrn("regr.featureless"), horizons = 2L)) {
    prediction = learner$train(task, 1:16)$predict(task, 17:20)
    expect_r6_class(prediction, "PredictionFcst")
    expect_identical(prediction$order$order, task$data(rows = 17:20, cols = "date")[[1L]])
  }
  # learners that need features say so
  for (learner in make_forecasters(horizons = 2L)) {
    expect_error(learner$train(task, 1:16), "failed to train without features")
  }
})

test_that("Forecaster drops the rows with incomplete features at train time", {
  task = tsk("airpassengers")
  learner = recursive_fcst(LearnerRegrEcho$new("passengers_lag_1"), lags = c(1L, 5L))$train(task, 1:100)
  expect_identical(learner$native_model$n, 95L)
  learner = direct_fcst(LearnerRegrEcho$new("passengers_lag_1"), lags = c(1L, 5L), horizons = 3L)
  learner$train(task, 1:100)
  expect_identical(map_int(learner$native_model, "n"), c(h1 = 95L, h2 = 94L, h3 = 93L))

  # a gap in the training rows costs the rows whose lags reach into it
  learner = recursive_fcst(LearnerRegrEcho$new("passengers_lag_1"), lags = 1:2)
  learner$train(task, c(1:50, 61:100))
  expect_identical(learner$native_model$n, 86L)

  expect_snapshot(recursive_fcst(lrn("regr.rpart"), lags = 1:5)$train(task, 1:3), error = TRUE)
})

test_that("Forecaster warns and drops a panel series too short for the features", {
  data = rbind(
    data.table(date = seq(as.Date("2020-01-01"), by = "day", length.out = 10L), id = "a", y = as.numeric(1:10)),
    data.table(date = seq(as.Date("2020-01-01"), by = "day", length.out = 3L), id = "b", y = as.numeric(1:3))
  )
  data[, id := as.factor(id)]
  task = as_task_fcst(data, target = "y", order = "date", key = "id", freq = "day")
  learner = recursive_fcst(LearnerRegrEcho$new("y_lag_1"), lags = 1:5)
  expect_snapshot(learner$train(task))
  expect_identical(learner$native_model$n, 5L)
  learner = direct_fcst(LearnerRegrEcho$new("y_lag_1"), lags = 1:2, horizons = 2L)
  expect_warning(learner$train(task), "Dropped 1 series")
})

test_that("Forecaster does not see the truth of the rows it forecasts", {
  task = tsk("airpassengers")
  data = task$data(cols = c("month", "passengers"))
  data[133:144, passengers := passengers + 1000]
  changed = as_task_fcst(data, target = "passengers", order = "month")
  for (learner in make_forecasters(lags = 1:3)) {
    learner$train(task, 1:132)
    expect_identical(learner$predict(changed, 133:144)$response, learner$predict(task, 133:144)$response)
  }
})

test_that("Forecaster takes the history features from the last observation and the others from the row", {
  data = data.table(t = 1:40, x = as.numeric(101:140), y = sin(1:40))
  task = as_task_fcst(data, target = "y", order = "t")
  for (learner in make_forecasters(LearnerRegrEcho$new("y_lag_1"), lags = 1L, horizons = 5L)) {
    learner$train(task, 1:35)
    expect_identical(learner$predict(task, 36:40)$response, rep(data$y[35L], 5L))
  }
  for (learner in make_forecasters(LearnerRegrEcho$new("x"), lags = 1L, horizons = 5L)) {
    learner$train(task, 1:35)
    expect_identical(learner$predict(task, 36:40)$response, data$x[36:40])
  }
})

test_that("Forecaster returns fitted values for the rows it was fitted on", {
  task = tsk("airpassengers")
  y = task$truth()
  lag_cols = paste0("passengers_lag_", 1:3)

  # recursive: one-step predictions from the observed history
  learner = recursive_fcst(lrn("regr.rpart"), lags = 1:3)$train(task, 1:132)
  data = as.data.table(set_names(shift(y[1:132], 1:3), lag_cols))[, passengers := y[1:132]]
  fit = lrn("regr.rpart")$train(as_task_regr(data[4:132], target = "passengers"))
  expect_identical(learner$predict(task, 4:132)$response, unname(fit$predict_newdata(data[4:132])$response))
  # rpart handles the missing lags of the first rows
  expect_identical(learner$predict(task, 1:132)$response, unname(fit$predict_newdata(data)$response))

  # direct: fitted values of the learner for the smallest horizon
  learner = direct_fcst(lrn("regr.rpart"), lags = 1:3, horizons = 2:3)$train(task, 1:132)
  data = as.data.table(set_names(shift(y[1:132], 2:4), lag_cols))[, passengers := y[1:132]]
  fit = lrn("regr.rpart")$train(as_task_regr(data[5:132], target = "passengers"))
  expect_identical(learner$predict(task, 5:132)$response, unname(fit$predict_newdata(data[5:132])$response))

  # fitted values and forecasts in one call, in the order of the rows
  learner = recursive_fcst(lrn("regr.rpart"), lags = 1:3)$train(task, 1:132)
  rows = c(140L, 100L, 133L, 5L)
  both = learner$predict(task, rows)
  expect_identical(both$row_ids, rows)
  expect_identical(both$response[c(2L, 4L)], learner$predict(task, c(100L, 5L))$response)
  expect_identical(both$response[c(3L, 1L)], learner$predict(task, 133:140)$response[c(1L, 8L)])
})

test_that("Forecaster predicts the train and test set in a resampling", {
  task = tsk("airpassengers")
  for (learner in make_forecasters(lags = 1:3, horizons = 15L)) {
    learner$predict_sets = c("train", "test")
    rr = resample(task, learner, rsmp("fcst.holdout", ratio = 0.9))
    expect_number(rr$aggregate(msr("regr.rmse", predict_sets = "train")), finite = TRUE)
    expect_number(rr$aggregate(msr("regr.rmse")), finite = TRUE)
  }
})

test_that("Forecaster forecasts rows in a gap of the training data from the last observation before them", {
  task = tsk("airpassengers")
  y = task$truth()
  for (learner in make_forecasters(LearnerRegrEcho$new("passengers_lag_1"), lags = 1L, horizons = 10L)) {
    learner$train(task, c(1:60, 71:132))
    expect_identical(learner$predict(task, 61:70)$response, rep(y[60L], 10L))
    # the rows after the gap are known again
    expect_identical(learner$predict(task, c(61:62, 133:134))$response, rep(y[c(60L, 132L)], each = 2L))
  }
})

test_that("Forecaster errors on rows it cannot place", {
  task = tsk("airpassengers")
  for (learner in make_forecasters(lags = 1:3)) {
    learner$train(task, 13:132)
    expect_error(learner$predict(task, 1:12), "No training rows before the rows to predict")
  }

  dt = data.table(id = factor(rep(c("a", "b"), each = 20L)), t = rep(1:20, 2L), y = as.numeric(1:40))
  task = as_task_fcst(dt, target = "y", order = "t", key = "id")
  for (learner in make_forecasters(lags = 1:2, horizons = 2L)) {
    learner$train(task, 1:18)
    expect_error(learner$predict(task, c(19:20, 39:40)), "not seen during training: 'b'")
    learner$train(task, c(1:18, 30:38))
    expect_error(learner$predict(task, c(19:20, 21:22)), "for key group\\(s\\) 'b'")
  }

  off_grid = as_task_fcst(data.table(t = c(1:20, 20.5), y = 0), target = "y", order = "t", freq = 0.5)
  task = as_task_fcst(data.table(t = as.numeric(1:20), y = as.numeric(1:20)), target = "y", order = "t")
  learner = recursive_fcst(lrn("regr.rpart"), lags = 1:2)$train(task)
  expect_error(learner$predict(off_grid, 21L), "not on the grid")
})

test_that("Forecaster passes rows with incomplete features on to the learner", {
  task = make_offset_task()
  for (learner in make_forecasters(LearnerRegrOffset$new(), lags = 1:3, horizons = 2L)) {
    learner$train(task, 1:35)
    expect_prediction(learner$predict(task, 10:20))
    expect_error(learner$predict(task, 1:3), "missing values")
  }
  imputing = po("imputemean") %>>% LearnerRegrOffset$new()
  for (learner in make_forecasters(imputing, lags = 1:3, horizons = 2L)) {
    expect_prediction(learner$train(task, 1:35)$predict(task, 1:35))
  }
})

test_that("Forecaster supports a row-wise target transformation inside the learner", {
  task = tsk("airpassengers")
  inner = ppl("targettrafo", graph = lrn("regr.rpart"), trafo_pipeop = po("fcst.targetscale"))
  plain = make_forecasters(lags = 1:12)
  scaled = make_forecasters(inner, lags = 1:12)
  for (i in seq_along(plain)) {
    expected = plain[[i]]$train(task, 1:132)$predict(task, 133:144)
    expect_equal(scaled[[i]]$train(task, 1:132)$predict(task, 133:144)$response, expected$response)
  }
})

test_that("Forecaster forecast() matches predict()", {
  task = tsk("airpassengers")
  for (learner in make_forecasters(lags = 1:3)) {
    learner$train(task, 1:132)
    expect_identical(
      forecast(learner, task$clone()$filter(1:132), h = 12L)$response,
      learner$predict(task, 133:144)$response
    )
  }

  task = make_date_major_panel_task(10L)
  for (learner in make_forecasters(lrn("regr.rpart", minsplit = 2L, cp = 0), lags = 1:2, horizons = 2L)) {
    learner$train(task, 1:16)
    backend = as.data.table(learner$predict(task, 17:20))
    newdata = as.data.table(forecast(learner, task$clone()$filter(1:16), h = 2L))
    setorderv(backend, c("id", "date"))
    setorderv(newdata, c("id", "date"))
    expect_identical(newdata$response, backend$response)
  }
})

test_that("Forecaster returns predictions in the task's row order", {
  task = tsk("airpassengers")
  for (learner in make_forecasters(lags = 1:3)) {
    learner$train(task, 1:132)
    expected = learner$predict(task, 133:144)
    prediction = learner$predict(task, frev(133:144))
    expect_identical(prediction$row_ids, frev(133:144))
    expect_identical(prediction$truth, task$truth(frev(133:144)))
    expect_identical(prediction$response, rev(expected$response))
  }

  # storage order differs from (key, order)
  dt = data.table(t = rep(1:20, each = 2L), id = rep(c("b", "a"), 20L), y = rep(c(100, 0), 20L) + seq_len(40L))
  task = as_task_fcst(as_data_backend(dt), target = "y", order = "t", key = "id")
  test = which(dt$t > 15L)
  for (learner in make_forecasters(lags = 1:3, horizons = 5L)) {
    learner$train(task, which(dt$t <= 15L))
    prediction = as.data.table(learner$predict(task, test))
    expect_identical(prediction$row_ids, test)
    expect_identical(prediction$truth, dt$y[test])
    expect_identical(prediction$id, dt$id[test])
    expect_identical(prediction$t, dt$t[test])
  }
})

test_that("Forecaster predicts the series jointly as it would one by one", {
  task = make_date_major_panel_task(12L)
  dt = task$data(cols = c("date", "id"))
  test_dates = tail(sort(unique(dt$date)), 3L)
  test_ids = which(dt$date %in% test_dates)

  for (learner in make_forecasters(lags = 1:2, horizons = 3L)) {
    learner$train(task, setdiff(task$row_ids, test_ids))
    full = learner$predict(task, test_ids)
    for (key in c("a", "b")) {
      key_ids = which(dt$id == key & dt$date %in% test_dates)
      expect_identical(learner$predict(task, key_ids)$response, full$response[match(key_ids, full$row_ids)])
    }
    # three steps for series "a", one step for series "b"
    uneven = learner$predict(
      task,
      c(which(dt$id == "a" & dt$date %in% test_dates), which(dt$id == "b" & dt$date == test_dates[1L]))
    )
    expect_identical(uneven$response, full$response[match(uneven$row_ids, full$row_ids)])
  }
})

test_that("Forecaster passes the offset to the learner at predict", {
  task = make_offset_task()
  learner = recursive_fcst(LearnerRegrOffset$new(), lags = 1L)$train(task, 1:35)
  expect_equal(learner$predict(task, 36:40)$response, mean(sin(2:35)) + 36:40)
  learner = direct_fcst(LearnerRegrOffset$new(), lags = 1L, horizons = 5L)$train(task, 1:35)
  expect_equal(learner$predict(task, 36:40)$response, map_dbl(1:5, function(h) mean(sin((h + 1L):35))) + 36:40)
})

test_that("Forecaster attaches measure weights to the prediction", {
  dt = tsk("airpassengers")$data(cols = c("month", "passengers"))
  set(dt, j = "w", value = as.numeric(seq_row(dt)))
  task = as_task_fcst(dt, target = "passengers", order = "month", freq = "month")
  task$set_col_roles("w", roles = "weights_measure")
  split = partition(task, ratio = 0.9)

  for (learner in make_forecasters(lags = 1:3, horizons = 15L)) {
    prediction = learner$train(task, split$train)$predict(task, split$test)
    expected = task$weights_measure[list(row_id = prediction$row_ids), on = "row_id", "weight"][[1L]]
    expect_identical(prediction$weights, expected)
  }
})

test_that("Forecaster is not confused by columns named like its variables", {
  predict_response = function(make, task) {
    split = partition(task, ratio = 0.9)
    make(lrn("regr.rpart"), lags = 1:2)$train(task, split$train)$predict(task, split$test)$response
  }
  cases = list(
    list(target = "target"),
    list(key = "step"),
    list(order = "step"),
    list(key = "series"),
    list(order = "known"),
    list(key = "fitted"),
    list(order = "h")
  )
  for (make in list(recursive_fcst, function(...) direct_fcst(..., horizons = 3L))) {
    expected = predict_response(make, make_named_task())
    for (args in cases) {
      expect_identical(predict_response(make, do.call(make_named_task, args)), expected)
    }
  }
})

test_that("Forecaster param_set is the one of the learner", {
  for (learner in make_forecasters(lags = 1:3)) {
    learner$param_set$set_values(regr.rpart.cp = 0.2)
    expect_identical(learner$learner$param_set$values$regr.rpart.cp, 0.2)
    expect_error(
      {
        learner$param_set = ps()
      },
      "read-only"
    )

    clone = learner$clone(deep = TRUE)
    clone$param_set$set_values(regr.rpart.cp = 0.5)
    expect_identical(clone$learner$param_set$values$regr.rpart.cp, 0.5)
    expect_identical(learner$param_set$values$regr.rpart.cp, 0.2)
  }
})

test_that("Forecaster ignores training hyperparameters changed after training", {
  task = tsk("airpassengers")
  for (learner in make_forecasters(lags = 1:3)) {
    learner$train(task, 1:132)
    expected = learner$predict(task, 133:144)$response
    learner$param_set$set_values(fcst.lags.lags = 1:5, regr.rpart.cp = 0.9)
    expect_identical(learner$predict(task, 133:144)$response, expected)
  }
})

test_that("Forecaster propagates predict parameters changed after training", {
  task = tsk("airpassengers")
  for (learner in make_forecasters(lrn("regr.debug"), lags = 1:3)) {
    learner$train(task, 1:132)
    expect_prediction(learner$predict(task, 133:144))
    learner$param_set$values$regr.debug.error_predict = 1
    expect_error(learner$predict(task, 133:144))
    learner$param_set$values$regr.debug.error_predict = 0
    expect_prediction(learner$predict(task, 133:144))
  }
})

test_that("Forecaster deep clone does not share state", {
  task = tsk("airpassengers")
  for (learner in make_forecasters(lrn("regr.featureless"), lags = 1:3, horizons = 2L)) {
    learner$train(task, 1:130)
    expected = learner$predict(task, 131:132)
    clone = learner$clone(deep = TRUE)
    expect_false(identical(clone$state$train_task, learner$state$train_task))
    expect_false(identical(clone$learner, learner$learner))
    # the learner stays untrained, the model holds the states
    expect_null(learner$learner$model)

    clone$predict_type = "se"
    clone$param_set$set_values(regr.featureless.robust = TRUE)
    expect_false(allMissing(clone$predict(task, 131:132)$se))
    expect_identical(learner$predict_type, "response")
    expect_false(isTRUE(learner$param_set$values$regr.featureless.robust))
    expect_identical(learner$predict(task, 131:132)$response, expected$response)
  }
})

test_that("Forecaster predict type", {
  task = tsk("airpassengers")
  for (learner in make_forecasters(lrn("regr.featureless"), lags = 1:3)) {
    learner$train(task, 1:132)
    learner$predict_type = "se"
    expect_identical(learner$predict_type, "se")
    expect_false(allMissing(learner$predict(task, 133:144)$se))
    expect_error(
      {
        learner$predict_type = "prob"
      },
      "'prob'",
      class = "Mlr3ErrorConfig"
    )
  }
  learner = RecursiveForecaster$new(lrn("regr.featureless", predict_type = "se"))
  expect_identical(learner$predict_type, "se")
  expect_identical(learner$learner$predict_type, "se")
})

test_that("Forecaster predicts quantiles", {
  task = tsk("airpassengers")
  base = lrn("regr.featureless", predict_type = "quantiles")
  base$quantiles = c(0.1, 0.5, 0.9)
  base$quantile_response = 0.5
  for (learner in make_forecasters(base, lags = 1:3)) {
    expect_identical(learner$predict_type, "quantiles")
    prediction = learner$train(task, 1:132)$predict(task, sample(133:144))
    expect_equal(attr(prediction$data$quantiles, "probs"), c(0.1, 0.5, 0.9))
    expect_number(prediction$score(msr("fcst.pinball")), finite = TRUE)
  }
})

test_that("Forecaster propagates quantiles to every learner in an ensemble graph", {
  task = tsk("airpassengers")
  ensemble = gunion(list(
    po("learner", lrn("regr.featureless"), id = "a"),
    po("learner", lrn("regr.featureless"), id = "b")
  )) %>>%
    po("regravg", innum = 2L)
  for (learner in make_forecasters(ensemble, lags = 1:3, horizons = 3L)) {
    learner$predict_type = "quantiles"
    learner$quantiles = c(0.1, 0.5, 0.9)
    learner$quantile_response = 0.5
    expect_equal(learner$quantiles, c(0.1, 0.5, 0.9))
    learner$quantiles = c(0.25, 0.5, 0.75)
    quantiles = map(quantile_learners(learner$learner), "quantiles")
    expect_length(quantiles, 2L)
    expect_true(every(quantiles, function(x) identical(x, c(0.25, 0.5, 0.75))))

    prediction = learner$train(task, 1:141)$predict(task, 142:144)
    expect_class(prediction, "PredictionFcst")
    expect_numeric(prediction$response, any.missing = FALSE)
    expect_identical(prediction$data$extra$month, task$data(142:144, "month")$month)
  }
  learner = recursive_fcst(lrn("regr.rpart"), lags = 1:3)
  expect_error({
    learner$quantiles = 0.5
  })
})

test_that("Forecaster hash covers the features, the learner, and their parameters", {
  make = function(...) recursive_fcst(..., id = "x")
  learner = make(lrn("regr.rpart"), lags = 1:3)
  expect_identical(learner$hash, make(lrn("regr.rpart"), lags = 1:3)$hash)
  expect_identical(learner$phash, make(lrn("regr.rpart"), lags = 1:3)$phash)

  # nop contributes no parameter values, so only the structure differs
  other = make(po("nop") %>>% lrn("regr.rpart"), lags = 1:3)
  expect_false(learner$hash == other$hash)
  expect_false(learner$phash == other$phash)

  other = make(lrn("regr.rpart"), lags = 1:6)
  expect_false(learner$hash == other$hash)
  expect_identical(learner$phash, other$phash)
  other = make(lrn("regr.rpart"))
  expect_false(learner$hash == other$hash)
  expect_false(learner$phash == other$phash)

  other = make(lrn("regr.rpart", cp = 0.5), lags = 1:3)
  expect_false(learner$hash == other$hash)
  expect_identical(learner$phash, other$phash)
})

test_that("Forecaster marshals the models of its learners", {
  task = tsk("airpassengers")
  for (learner in make_forecasters(make_marshal_stub_learner(), lags = 1:3, horizons = 2L)) {
    expect_subset("marshal", learner$properties)
    learner$train(task, 1:132)
    expected = learner$predict(task, 133:134)$response
    expect_false(learner$marshaled)
    learner$marshal()
    expect_true(learner$marshaled)
    expect_class(learner$model, "forecaster_model_marshaled")
    expect_error(learner$native_model, "marshaled")
    expect_error(learner$importance(), "marshaled")
    learner$unmarshal()
    expect_false(learner$marshaled)
    expect_class(learner$model, "forecaster_model")
    expect_identical(learner$predict(task, 133:134)$response, expected)
  }
})

test_that("Forecaster model prints a compact summary", {
  task = tsk("airpassengers")
  for (learner in make_forecasters(lags = 1:3, horizons = 2L)) {
    out = capture.output(print(learner$train(task)$model))
    expect_lte(length(out), 6L)
    expect_match(out, "forecaster_model", all = FALSE)
    expect_match(out, "Training rows: 144", all = FALSE, fixed = TRUE)
  }
  expect_match(out, "Horizon models: 2", all = FALSE, fixed = TRUE)
})

test_that("Forecaster rejects predict_newdata_fast", {
  task = tsk("airpassengers")
  for (learner in make_forecasters(lags = 1:3)) {
    learner$train(task)
    expect_error(learner$predict_newdata_fast(task$data()), "predict_newdata_fast")
  }
})

test_that("Forecaster provides a default fallback", {
  task = tsk("airpassengers")
  for (learner in make_forecasters(lags = 1:3)) {
    fallback = default_fallback(learner)
    expect_class(fallback, "LearnerRegrFeatureless")
    expect_identical(fallback$predict_type, learner$predict_type)
  }

  for (failing in make_forecasters(lrn("regr.debug", error_train = 1), lags = 1:3, horizons = 15L)) {
    rr = resample(task, failing, rsmp("fcst.holdout", ratio = 0.9), encapsulate = "evaluate")
    expect_number(rr$aggregate())
    expect_gt(nrow(rr$errors), 0L)
  }

  failing = recursive_fcst(lrn("regr.debug", error_train = 1), lags = 1:3)
  failing$encapsulate("evaluate", default_fallback(failing))
  working = recursive_fcst(lrn("regr.rpart"), lags = 1:3)
  fallback = failing$train(task, 1:130)$predict(task, 131:136)
  expect_identical(fallback$data$extra$month, task$data(131:136, "month")$month)
  combined = c(fallback, working$train(task, 1:136)$predict(task, 137:142))
  expect_class(combined, "PredictionFcst")
  expect_identical(combined$data$extra$month, task$data(131:142, "month")$month)
})

test_that("Forecaster wrapped in a target transformation", {
  task = tsk("airpassengers")
  for (learner in make_forecasters(lags = 1:12)) {
    wrapped = as_learner(ppl("targettrafo", graph = learner, trafo_pipeop = po("fcst.targetdiff", lag = 1L)))
    prediction = wrapped$train(task, 1:132)$predict(task, 133:144)
    # predictions are inverted back to the original scale, not the differenced scale
    expect_numeric(prediction$response, lower = 100, finite = TRUE, any.missing = FALSE, len = 12L)
  }

  dt = data.table(y = as.numeric(1:60), date = seq(as.Date("2020-01-01"), by = "day", length.out = 60L))
  task = TaskFcst$new("trend", as_data_backend(dt), target = "y", order = "date", freq = "day")
  for (learner in make_forecasters(lags = 1:3, horizons = 5L)) {
    wrapped = as_learner(ppl("targettrafo", graph = learner, trafo_pipeop = po("fcst.targetdiff", lag = 1L)))
    expect_identical(wrapped$train(task, 1:55)$predict(task, 56:60)$response, as.numeric(56:60))
  }
})
