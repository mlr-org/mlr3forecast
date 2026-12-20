skip_if_not_installed("rpart")

make_forecasters = function(learner = lrn("regr.rpart"), ..., horizons = 12L) {
  list(
    recursive = RecursiveForecaster$new(learner, ...),
    direct = DirectForecaster$new(learner, ..., horizons = horizons)
  )
}

test_that("Forecaster is abstract", {
  learner = Forecaster$new(lrn("regr.featureless"), lags = 1L, suffix = "abstract")
  expect_error(learner$train(tsk("airpassengers")), "Abstract")
})

test_that("Forecaster splits the graph into the features and the learner", {
  for (learner in make_forecasters(lags = 1:3)) {
    expect_class(learner, "Learner")
    expect_class(learner$features, "Graph")
    expect_identical(learner$features$ids(), "fcst.lags")
    expect_class(learner$graph, "Graph")
    expect_identical(learner$graph$ids(sorted = TRUE), c("fcst.lags", "regr.rpart"))
    expect_identical(learner$graph, learner$graph)
    expect_class(learner$learner, "LearnerRegrRpart")
    expect_identical(learner$learner, learner$graph$pipeops$regr.rpart$learner)
    expect_error(
      {
        learner$graph = NULL
      },
      "read-only"
    )
    expect_class(learner$base_learner(), "LearnerRegrRpart")
    expect_identical(learner$lags, 1:3)
    expect_identical(learner$task_type, "fcst")
    expect_subset(c("fcst.lags.lags", "regr.rpart.cp"), learner$param_set$ids())
    expect_error(
      {
        learner$features = NULL
      },
      "read-only"
    )
    expect_error(
      {
        learner$learner = NULL
      },
      "read-only"
    )
  }
  expect_identical(RecursiveForecaster$new(lrn("regr.rpart"), lags = 1:3)$id, "regr.rpart.recursive")
  expect_identical(DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 2L)$id, "regr.rpart.direct")
  expect_identical(RecursiveForecaster$new(lrn("regr.rpart"), lags = 1:3, id = "x")$id, "x")
})

test_that("Forecaster accepts a graph or a GraphLearner as learner", {
  task = tsk("airpassengers")
  graph = po("scale") %>>% lrn("regr.rpart")
  for (inner in list(graph, as_learner(graph))) {
    learner = RecursiveForecaster$new(inner, lags = 1:3)
    expect_identical(learner$graph$ids(sorted = TRUE), c("fcst.lags", "scale", "regr.rpart"))
    expect_identical(learner$features$ids(), "fcst.lags")
    expect_class(learner$base_learner(), "LearnerRegrRpart")
    expect_prediction(learner$train(task, 1:132)$predict(task, 133:144))
  }
})

test_that("Forecaster lags is a shortcut for fcst.lags in front of the learner", {
  task = tsk("airpassengers")
  for (make in list(RecursiveForecaster$new, function(...) DirectForecaster$new(..., horizons = 3L))) {
    simple = make(lrn("regr.rpart"), lags = 1:3)$train(task, 1:132)
    explicit = make(po("fcst.lags", lags = 1:3) %>>% lrn("regr.rpart"))$train(task, 1:132)
    expect_identical(explicit$features$ids(), "fcst.lags")
    expect_identical(explicit$graph$ids(sorted = TRUE), simple$graph$ids(sorted = TRUE))
    expect_identical(explicit$predict(task, 133:135)$response, simple$predict(task, 133:135)$response)
  }

  learner = RecursiveForecaster$new(po("fcst.rolling") %>>% lrn("regr.rpart"), lags = 1:3)
  expect_identical(learner$features$ids(), c("fcst.lags", "fcst.rolling"))
  expect_error(RecursiveForecaster$new(po("fcst.lags") %>>% lrn("regr.rpart"), lags = 1:3), "already contains")
  expect_error(RecursiveForecaster$new(lrn("regr.featureless"), lags = integer()), "Assertion on 'lags'")
  expect_error(RecursiveForecaster$new(lrn("regr.featureless"), lags = c(1L, 1L)), "Assertion on 'lags'")
})

test_that("Forecaster splits a graph behind the PipeOps that compute features from the history", {
  split_ids = function(graph, ...) {
    learner = RecursiveForecaster$new(graph, ...)
    features = learner$features$ids(sorted = TRUE)
    list(features = features, learner = setdiff(learner$graph$ids(sorted = TRUE), features))
  }
  lags = po("fcst.lags", lags = 1:3)
  rolling = po("fcst.rolling", window_sizes = 6L)

  expect_identical(
    split_ids(lags %>>% rolling %>>% po("datefeatures") %>>% lrn("regr.rpart")),
    list(features = c("fcst.lags", "fcst.rolling"), learner = c("datefeatures", "regr.rpart"))
  )
  expect_identical(
    split_ids(as_learner(lags %>>% lrn("regr.rpart"))),
    list(features = "fcst.lags", learner = "regr.rpart")
  )
  # parallel branches belong to the features up to the PipeOp that joins them
  branches = gunion(list(lags %>>% po("colapply", applicator = log), rolling)) %>>% po("featureunion")
  expect_identical(
    split_ids(branches %>>% po("scale") %>>% lrn("regr.rpart")),
    list(features = c("fcst.lags", "fcst.rolling", "colapply", "featureunion"), learner = c("scale", "regr.rpart"))
  )
  # one output can feed several learners
  ensemble = gunion(list(po("learner", lrn("regr.rpart"), id = "a"), po("learner", lrn("regr.featureless"), id = "b")))
  expect_identical(
    split_ids(lags %>>% ensemble %>>% po("regravg", innum = 2L)),
    list(features = "fcst.lags", learner = c("a", "b", "regravg"))
  )
  inner = ppl("targettrafo", graph = lrn("regr.rpart"), trafo_pipeop = po("fcst.targetscale"))
  expect_identical(split_ids(lags %>>% inner)$features, "fcst.lags")

  # the graph passed by the user is not modified
  graph = lags %>>% lrn("regr.rpart")
  learner = RecursiveForecaster$new(graph, param_vals = list(regr.rpart.cp = 0.5))
  expect_identical(graph$ids(), c("fcst.lags", "regr.rpart"))
  expect_null(graph$param_set$values$regr.rpart.cp)
})

test_that("Forecaster rejects graphs it cannot split", {
  lags = po("fcst.lags", lags = 1:3)
  rolling = po("fcst.rolling", window_sizes = 6L)
  expect_snapshot(RecursiveForecaster$new(po("datefeatures") %>>% lags %>>% lrn("regr.rpart")), error = TRUE)
  expect_snapshot(
    RecursiveForecaster$new(gunion(list(lags, po("datefeatures"))) %>>% po("featureunion") %>>% lrn("regr.rpart")),
    error = TRUE
  )
  expect_snapshot(
    RecursiveForecaster$new(
      gunion(list(lags, rolling, po("datefeatures"))) %>>% po("featureunion") %>>% lrn("regr.rpart")
    ),
    error = TRUE
  )
  ensemble = gunion(list(
    lags %>>% po("learner", lrn("regr.rpart"), id = "a"),
    rolling %>>% po("learner", lrn("regr.rpart"), id = "b")
  ))
  expect_snapshot(RecursiveForecaster$new(ensemble %>>% po("regravg", innum = 2L)), error = TRUE)
  expect_snapshot(RecursiveForecaster$new(lags %>>% rolling), error = TRUE)
  inner = ppl("targettrafo", graph = lags %>>% lrn("regr.rpart"), trafo_pipeop = po("fcst.targetscale"))
  expect_error(RecursiveForecaster$new(inner), "come before the PipeOp")

  inner = ppl("targettrafo", graph = lrn("regr.rpart"), trafo_pipeop = po("fcst.targetdiff", lag = 1L))
  expect_snapshot(RecursiveForecaster$new(inner, lags = 1:3), error = TRUE)
  expect_error(DirectForecaster$new(inner, lags = 1:3, horizons = 3L), "PipeOpTargetTrafoDifference")

  learner = RecursiveForecaster$new(lrn("regr.rpart"), lags = 1:3)
  expect_error(RecursiveForecaster$new(learner, lags = 1:3), "already a forecaster")
  expect_error(RecursiveForecaster$new(lrn("classif.rpart"), lags = 1:3))
})

test_that("Forecaster works without features", {
  task = make_date_major_panel_task(10L)
  for (learner in make_forecasters(lrn("regr.featureless"), horizons = 2L)) {
    expect_null(learner$features)
    expect_null(learner$lags)
    prediction = learner$train(task, 1:16)$predict(task, 17:20)
    expect_r6_class(prediction, "PredictionFcst")
    expect_identical(prediction$order$order, task$data(rows = 17:20, cols = "date")[[1L]])
  }
})

test_that("Forecaster computes features in parallel branches", {
  task = tsk("airpassengers")
  union = gunion(list(po("fcst.lags", lags = 1:3), po("fcst.rolling", window_sizes = 6L))) %>>% po("featureunion")
  chain = po("fcst.lags", lags = 1:3) %>>% po("fcst.rolling", window_sizes = 6L)
  for (make in list(RecursiveForecaster$new, function(...) DirectForecaster$new(..., horizons = 3L))) {
    expected = make(chain %>>% lrn("regr.rpart"))$train(task, 1:132)$predict(task, 133:135)
    learner = make(union %>>% lrn("regr.rpart"))$train(task, 1:132)
    expect_identical(learner$predict(task, 133:135)$response, expected$response)
  }
})

test_that("Forecaster drops the rows with incomplete features at train time", {
  task = tsk("airpassengers")
  learner = RecursiveForecaster$new(LearnerRegrEcho$new("passengers_lag_1"), lags = c(1L, 5L))$train(task, 1:100)
  expect_identical(learner$native_model$n, 95L)
  learner = DirectForecaster$new(LearnerRegrEcho$new("passengers_lag_1"), lags = c(1L, 5L), horizons = 3L)
  learner$train(task, 1:100)
  expect_identical(map_int(learner$native_model, "n"), c(h1 = 95L, h2 = 94L, h3 = 93L))

  # a gap in the training rows costs the rows whose lags reach into it
  learner = RecursiveForecaster$new(LearnerRegrEcho$new("passengers_lag_1"), lags = 1:2)
  learner$train(task, c(1:50, 61:100))
  expect_identical(learner$native_model$n, 86L)

  expect_snapshot(RecursiveForecaster$new(lrn("regr.rpart"), lags = 1:5)$train(task, 1:3), error = TRUE)
})

test_that("Forecaster warns and drops a panel series too short for the features", {
  data = rbind(
    data.table(date = seq(as.Date("2020-01-01"), by = "day", length.out = 10L), id = "a", y = as.numeric(1:10)),
    data.table(date = seq(as.Date("2020-01-01"), by = "day", length.out = 3L), id = "b", y = as.numeric(1:3))
  )
  data[, id := as.factor(id)]
  task = as_task_fcst(data, target = "y", order = "date", key = "id", freq = "day")
  learner = RecursiveForecaster$new(LearnerRegrEcho$new("y_lag_1"), lags = 1:5)
  expect_snapshot(learner$train(task))
  expect_identical(learner$native_model$n, 5L)
  learner = DirectForecaster$new(LearnerRegrEcho$new("y_lag_1"), lags = 1:2, horizons = 2L)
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
  learner = RecursiveForecaster$new(lrn("regr.rpart"), lags = 1:3)$train(task, 1:132)
  data = as.data.table(set_names(shift(y[1:132], 1:3), lag_cols))[, passengers := y[1:132]]
  fit = lrn("regr.rpart")$train(as_task_regr(data[4:132], target = "passengers"))
  expect_identical(learner$predict(task, 4:132)$response, unname(fit$predict_newdata(data[4:132])$response))
  # rpart handles the missing lags of the first rows
  expect_identical(learner$predict(task, 1:132)$response, unname(fit$predict_newdata(data)$response))

  # direct: fitted values of the learner for the smallest horizon
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 2:3)$train(task, 1:132)
  data = as.data.table(set_names(shift(y[1:132], 2:4), lag_cols))[, passengers := y[1:132]]
  fit = lrn("regr.rpart")$train(as_task_regr(data[5:132], target = "passengers"))
  expect_identical(learner$predict(task, 5:132)$response, unname(fit$predict_newdata(data[5:132])$response))

  # fitted values and forecasts in one call, in the order of the rows
  learner = RecursiveForecaster$new(lrn("regr.rpart"), lags = 1:3)$train(task, 1:132)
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
  learner = RecursiveForecaster$new(lrn("regr.rpart"), lags = 1:2)$train(task)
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
  learner = RecursiveForecaster$new(LearnerRegrOffset$new(), lags = 1L)$train(task, 1:35)
  expect_equal(learner$predict(task, 36:40)$response, mean(sin(2:35)) + 36:40)
  learner = DirectForecaster$new(LearnerRegrOffset$new(), lags = 1L, horizons = 5L)$train(task, 1:35)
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
  for (make in list(RecursiveForecaster$new, function(...) DirectForecaster$new(..., horizons = 3L))) {
    expected = predict_response(make, make_named_task())
    for (args in cases) {
      expect_identical(predict_response(make, do.call(make_named_task, args)), expected)
    }
  }
})

test_that("Forecaster param_set collects the parameters of features and learner", {
  for (learner in make_forecasters(lags = 1:3, param_vals = list(regr.rpart.cp = 0.2))) {
    expect_identical(learner$param_set$values$regr.rpart.cp, 0.2)
    expect_identical(learner$learner$param_set$values$cp, 0.2)
    learner$param_set$values$fcst.lags.lags = 1:2
    expect_identical(learner$lags, 1:2)
    expect_identical(learner$features$pipeops$fcst.lags$param_set$values$lags, 1:2)
    expect_error(
      {
        learner$param_set = ps()
      },
      "read-only"
    )

    clone = learner$clone(deep = TRUE)
    clone$param_set$set_values(fcst.lags.lags = 5:7, regr.rpart.cp = 0.5)
    expect_identical(clone$lags, 5:7)
    expect_identical(learner$lags, 1:2)
    expect_identical(learner$param_set$values$regr.rpart.cp, 0.2)
  }
})

test_that("Forecaster ignores training hyperparameters changed after training", {
  task = tsk("airpassengers")
  for (learner in make_forecasters(lags = 1:3)) {
    learner$train(task, 1:132)
    expected = learner$predict(task, 133:144)$response
    learner$param_set$set_values(fcst.lags.lags = 1:2, regr.rpart.cp = 0.9)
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
    expect_false(identical(clone$graph$pipeops$fcst.lags, learner$graph$pipeops$fcst.lags))
    expect_identical(clone$features$pipeops$fcst.lags, clone$graph$pipeops$fcst.lags)
    # the graph stays untrained, the model holds the states
    expect_true(every(learner$graph$pipeops, function(po) is.null(po$state)))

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
      "predict type 'prob'",
      class = "Mlr3ErrorConfig"
    )
  }
  learner = RecursiveForecaster$new(lrn("regr.featureless"), lags = 1:3, predict_type = "se")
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
  for (learner in make_forecasters(ensemble, lags = 1:3, predict_type = "quantiles", horizons = 3L)) {
    learner$quantiles = c(0.1, 0.5, 0.9)
    learner$quantile_response = 0.5
    expect_equal(learner$quantiles, c(0.1, 0.5, 0.9))
    learner$quantiles = c(0.25, 0.5, 0.75)
    quantiles = map(graph_quantile_learners(learner$graph), "quantiles")
    expect_true(every(quantiles, function(x) identical(x, c(0.25, 0.5, 0.75))))

    prediction = learner$train(task, 1:141)$predict(task, 142:144)
    expect_class(prediction, "PredictionFcst")
    expect_numeric(prediction$response, any.missing = FALSE)
    expect_identical(prediction$data$extra$month, task$data(142:144, "month")$month)
  }
  learner = RecursiveForecaster$new(lrn("regr.rpart"), lags = 1:3)
  expect_error({
    learner$quantiles = 0.5
  })
})

test_that("Forecaster hash covers the features, the learner, and their parameters", {
  make = function(...) RecursiveForecaster$new(..., id = "x")
  learner = make(lrn("regr.rpart"), lags = 1:3)
  same = make(po("fcst.lags", lags = 1:3) %>>% lrn("regr.rpart"))
  expect_identical(learner$hash, same$hash)
  expect_identical(learner$phash, same$phash)

  # nop contributes no parameter values, so only the structure differs
  other = make(po("nop") %>>% lrn("regr.rpart"), lags = 1:3)
  expect_false(learner$hash == other$hash)
  expect_false(learner$phash == other$phash)

  other = learner$clone(deep = TRUE)
  other$param_set$values$fcst.lags.lags = 1:6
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

  failing = RecursiveForecaster$new(lrn("regr.debug", error_train = 1), lags = 1:3)
  failing$encapsulate("evaluate", default_fallback(failing))
  working = RecursiveForecaster$new(lrn("regr.rpart"), lags = 1:3)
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
