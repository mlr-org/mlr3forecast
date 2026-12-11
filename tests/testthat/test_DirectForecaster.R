skip_if_not_installed("rpart")

test_that("DirectForecaster basic train/predict works", {
  task = tsk("airpassengers")
  split = partition(task, ratio = 0.8)
  learner = DirectForecaster$new(
    lrn("regr.rpart"),
    lags = 1:3,
    horizons = length(split$test)
  )

  learner$train(task, split$train)
  prediction = learner$predict(task, split$test)

  expect_class(prediction, "PredictionRegr")
  expect_length(prediction$response, length(split$test))
})

test_that("DirectForecaster predictions differ across horizons", {
  task = tsk("airpassengers")
  split = partition(task, ratio = 0.8)
  learner = DirectForecaster$new(
    lrn("regr.rpart", minsplit = 2L, cp = 0),
    lags = 1:3,
    horizons = length(split$test)
  )

  learner$train(task, split$train)
  prediction = learner$predict(task, split$test)

  expect_false(uniqueN(prediction$response) == 1L)
})

test_that("DirectForecaster works with keyed task", {
  skip_if_not_installed("tsibbledata")
  task = tsk("livestock")
  split = partition(task, ratio = 0.99)
  key = task$col_roles$key
  test_dt = task$data(rows = split$test, cols = c(key, task$col_roles$order))
  test_dt[, "..step" := seq_len(.N), by = key]
  max_step = max(test_dt[["..step"]])
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = max_step)

  learner$train(task, split$train)
  prediction = learner$predict(task, split$test)

  expect_class(prediction, "PredictionRegr")
  expect_length(prediction$response, length(split$test))
})

test_that("DirectForecaster errors when test extends past trained horizons", {
  task = tsk("airpassengers")
  split = partition(task, ratio = 0.8)
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 2)
  learner$train(task, split$train)
  expect_error(learner$predict(task, split$test), "beyond the trained horizon")
})

test_that("DirectForecaster errors on key groups without training rows", {
  dt = data.table(id = factor(rep(c("a", "b"), each = 20L)), t = rep(1:20, 2L), y = as.numeric(1:40))
  task = as_task_fcst(dt, target = "y", order = "t", key = "id")
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:2, horizons = 2)
  learner$train(task, 1:18)
  expect_error(learner$predict(task, c(19:20, 39:40)), "No training rows for key group\\(s\\) 'b'")
})

test_that("DirectForecaster scalar horizon expands to 1:H", {
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 5)
  expect_identical(learner$horizons, 1:5)
})

test_that("DirectForecaster requires nonempty unique horizons", {
  expect_error(
    DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = integer()),
    "Must have length >= 1"
  )
  expect_error(
    DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = c(1L, 1L)),
    "Contains duplicated values"
  )
})

test_that("DirectForecaster routes specific (non-contiguous) horizons by step-distance", {
  task = tsk("airpassengers")
  n = task$nrow
  train_ids = seq_len(n - 6L)
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = c(2L, 4L, 6L))
  learner$train(task, train_ids)
  expect_length(learner$model$graph_states, 3L)

  test_ids = train_ids[length(train_ids)] + c(2L, 4L, 6L)
  prediction = learner$predict(task, test_ids)
  expect_length(prediction$response, 3L)
  expect_numeric(prediction$response, any.missing = FALSE)

  expect_error(
    learner$predict(task, train_ids[length(train_ids)] + 3L),
    "step\\(s\\) 3 which were not trained"
  )
})

test_that("DirectForecaster forecast() matches in-backend predict", {
  task = tsk("airpassengers")
  flrn = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 12L)
  flrn$train(task, 1:132)

  p_backend = flrn$predict(task, 133:144)
  p_newdata = forecast(flrn, task$clone()$filter(1:132), h = 12L)
  expect_identical(p_newdata$response, p_backend$response)
})

test_that("DirectForecaster predict_newdata() matches in-backend predict for sparse horizons", {
  task = tsk("airpassengers")
  train_ids = seq_len(task$nrow - 6L)
  flrn = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = c(2L, 4L, 6L))
  flrn$train(task, train_ids)

  p_backend = flrn$predict(task, max(train_ids) + c(2L, 4L, 6L))
  train_task = task$clone()$filter(train_ids)
  newdata = generate_newdata(train_task, 6L)[c(2L, 4L, 6L)]
  p_newdata = flrn$predict_newdata(newdata, train_task)
  expect_identical(p_newdata$response, p_backend$response)
})

test_that("DirectForecaster forecast() matches in-backend predict on keyed task", {
  task = make_date_major_panel_task(10L)
  flrn = DirectForecaster$new(lrn("regr.rpart", minsplit = 2L, cp = 0), lags = 1:2, horizons = 2L)
  flrn$train(task, 1:16)

  p_backend = as.data.table(flrn$predict(task, 17:20))
  p_newdata = as.data.table(forecast(flrn, task$clone()$filter(1:16), h = 2L))
  setorderv(p_backend, c("id", "date"))
  setorderv(p_newdata, c("id", "date"))
  expect_identical(p_newdata$response, p_backend$response)
})

test_that("direct_forecaster helper works", {
  learner = direct_forecaster(lrn("regr.rpart"), lags = 1:3, horizons = 3)
  expect_class(learner, "DirectForecaster")
  expect_identical(learner$lags, 1:3)
  expect_identical(learner$horizons, 1:3)
})

test_that("DirectForecaster aligns row_ids and extras when storage order differs from (key, order)", {
  dt = rbindlist(list(
    data.table(
      state = factor("B", levels = c("A", "B")),
      month = seq(as.Date("2020-01-01"), by = "month", length.out = 6L),
      y = 100 + 0:5
    ),
    data.table(
      state = factor("A", levels = c("A", "B")),
      month = seq(as.Date("2020-01-01"), by = "month", length.out = 6L),
      y = 500 + 0:5
    )
  ))
  task = as_task_fcst(dt, target = "y", order = "month", key = "state", freq = "month")
  train_ids = c(1:4, 7:10)
  test_ids = c(5:6, 11:12)

  flrn = DirectForecaster$new(lrn("regr.rpart", minsplit = 2L, cp = 0), lags = 1L, horizons = 2L)
  flrn$train(task, train_ids)
  pred = as.data.table(flrn$predict(task, test_ids))

  truth_by_row = task$data(rows = pred$row_ids, cols = "y")[[1L]]
  expect_identical(pred$truth, truth_by_row)
  state_by_row = task$data(rows = pred$row_ids, cols = "state")[[1L]]
  expect_identical(pred$state, state_by_row)
})

test_that("DirectForecaster predict_type set after training applies to every horizon", {
  task = tsk("airpassengers")
  split = partition(task, ratio = 0.8)

  flrn = DirectForecaster$new(lrn("regr.featureless"), lags = 1:3, horizons = length(split$test))
  flrn$train(task, split$train)
  flrn$predict_type = "se"

  expect_identical(flrn$predict_type, "se")

  pred = flrn$predict(task, split$test)
  expect_false(allMissing(pred$se))
})

test_that("DirectForecaster rejects an unsupported predict type with a config error", {
  flrn = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 2L)
  expect_error({
    flrn$predict_type = "prob"
  }, "predict type 'prob'", class = "Mlr3ErrorConfig")
})

test_that("DirectForecaster errors on fcst.targetdiff inside the graph", {
  graph = ppl("targettrafo", graph = lrn("regr.rpart"), trafo_pipeop = po("fcst.targetdiff", lag = 1L))
  expect_snapshot(DirectForecaster$new(graph, lags = 1:3, horizons = 3), error = TRUE)
})

test_that("DirectForecaster wrapped in a target trafo inverts cumulatively", {
  dt = data.table(y = as.numeric(1:60), date = seq(as.Date("2020-01-01"), by = "day", length.out = 60L))
  task = TaskFcst$new("trend", as_data_backend(dt), target = "y", order = "date", freq = "day")
  flrn = as_learner(ppl(
    "targettrafo",
    graph = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 5L),
    trafo_pipeop = po("fcst.targetdiff", lag = 1L)
  ))
  flrn$train(task, 1:55)
  expect_identical(flrn$predict(task, 56:60)$response, as.numeric(56:60))
})

test_that("DirectForecaster shifts the iterative PipeOps of the graph per horizon", {
  task = tsk("airpassengers")
  graph = po("fcst.lags", lags = 1:3) %>>% po("fcst.rolling", window_sizes = 6L) %>>% lrn("regr.rpart")
  learner = DirectForecaster$new(graph, horizons = 3L)
  learner$train(task, 1:132)

  pipeops = map(learner$graph_model, function(g) g$pipeops)
  expect_identical(unname(map(pipeops, function(p) p$fcst.lags$param_set$values$lags)), list(1:3, 2:4, 3:5))
  expect_identical(unname(map(pipeops, function(p) p$fcst.lags$state$lags)), list(1:3, 2:4, 3:5))
  expect_identical(unname(map(pipeops, function(p) p$fcst.rolling$state$lag)), list(1L, 2L, 3L))
  expect_identical(learner$graph_model$h1$pipeops$fcst.lags$param_set$values$lags, 1:3)
  expect_identical(learner$param_set$values$fcst.lags.lags, 1:3)
  expect_shape(learner$model$train_tail, nrow = 6L)
  expect_prediction(learner$predict(task, 133:135))
})

test_that("DirectForecaster lags argument matches an equivalent graph", {
  task = tsk("airpassengers")
  simple = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 3L)$train(task, 1:132)
  graph = DirectForecaster$new(po("fcst.lags", lags = 1:3) %>>% lrn("regr.rpart"), horizons = 3L)$train(task, 1:132)
  expect_identical(graph$predict(task, 133:135)$response, simple$predict(task, 133:135)$response)
})

test_that("DirectForecaster keeps the full history for an expanding window", {
  task = tsk("airpassengers")
  graph = po("fcst.rolling", window_sizes = Inf) %>>% lrn("regr.rpart")
  learner = DirectForecaster$new(graph, horizons = 2L)$train(task, 1:132)
  expect_shape(learner$model$train_tail, nrow = 132L)
  expect_prediction(learner$predict(task, 133:134))
})

test_that("DirectForecaster warns without iterative PipeOps", {
  expect_warning(DirectForecaster$new(lrn("regr.rpart"), horizons = 2L), "fcst_iterative")
})

test_that("DirectForecaster without iterative PipeOps works on a keyed task", {
  task = make_date_major_panel_task(10L)
  learner = suppressWarnings(DirectForecaster$new(lrn("regr.featureless"), horizons = 2L))
  learner$train(task, 1:16)
  expect_shape(learner$model$train_tail, nrow = 0L)
  expect_prediction(learner$predict(task, 17:20))
})

test_that("DirectForecaster errors if lags would add a second fcst.lags PipeOp", {
  graph = po("fcst.lags") %>>% lrn("regr.rpart")
  expect_error(DirectForecaster$new(graph, lags = 1:3, horizons = 2L), "already contains")
})

test_that("DirectForecaster rejects iterative PipeOps without $shift() and $lookback", {
  bare = PipeOpTaskPreproc$new("bare")
  bare$properties = c(bare$properties, "fcst_iterative")
  expect_error(DirectForecaster$new(bare %>>% lrn("regr.rpart"), horizons = 2L), "must implement")
})

test_that("DirectForecaster active bindings", {
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:5, horizons = 3)
  expect_identical(learner$lags, 1:5)
  expect_identical(learner$horizons, 1:3)
  learner = suppressWarnings(DirectForecaster$new(lrn("regr.rpart"), horizons = 3))
  expect_null(learner$lags)
})

test_that("DirectForecaster exposes tunable lags in param_set", {
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 3)
  expect_subset(c("fcst.lags.lags", "regr.rpart.cp"), learner$param_set$ids())
  expect_identical(learner$param_set$values$fcst.lags.lags, 1:3)

  learner$param_set$values$fcst.lags.lags = 1:2
  expect_identical(learner$lags, 1:2)

  learner$train(tsk("airpassengers"), 1:100)
  offsets = map(learner$graph_model, function(g) g$pipeops$fcst.lags$state$lags)
  expect_identical(unname(offsets), list(1:2, 2:3, 3:4))
})

test_that("DirectForecaster batched predict aligns response and se with row order", {
  task = tsk("airpassengers")
  train_ids = 1:132
  flrn = DirectForecaster$new(lrn("regr.featureless", predict_type = "se"), lags = 1:3, horizons = 12L)
  flrn$train(task, train_ids)

  test_ids = sample(133:144)
  pred = flrn$predict(task, test_ids)
  dt = as.data.table(pred)
  expect_identical(dt$row_ids, task$row_ids[match(test_ids, task$row_ids)])
  expect_numeric(pred$response, any.missing = FALSE)
  expect_numeric(pred$se, any.missing = FALSE)
})

test_that("DirectForecaster preserves quantiles probs attribute across horizons", {
  task = tsk("airpassengers")
  split = partition(task, ratio = 0.8)
  base = lrn("regr.featureless", predict_type = "quantiles")
  base$quantiles = c(0.1, 0.5, 0.9)
  base$quantile_response = 0.5

  flrn = DirectForecaster$new(base, lags = 1:3, horizons = length(split$test))
  flrn$train(task, split$train)
  pred = flrn$predict(task, split$test)

  expect_equal(attr(pred$data$quantiles, "probs"), c(0.1, 0.5, 0.9))
  expect_number(pred$score(msr("fcst.pinball")), finite = TRUE)
})

test_that("DirectForecaster propagates quantiles to every learner in an ensemble graph", {
  graph = gunion(list(
    po("learner", lrn("regr.featureless"), id = "a"),
    po("learner", lrn("regr.featureless"), id = "b")
  )) %>>%
    po("regravg", innum = 2L)
  learner = DirectForecaster$new(graph, lags = 1:3, horizons = 3L, predict_type = "quantiles")
  learner$quantiles = c(0.1, 0.5, 0.9)
  learner$quantile_response = 0.5
  expect_equal(learner$quantiles, c(0.1, 0.5, 0.9))

  task = tsk("airpassengers")
  learner$train(task, 1:141)
  learner$quantiles = c(0.25, 0.5, 0.75)
  expect_equal(learner$quantiles, c(0.25, 0.5, 0.75))
  walk(learner$graph_model, function(g) {
    quantiles = map(graph_quantile_learners(g), "quantiles")
    expect_true(every(quantiles, function(x) identical(x, c(0.25, 0.5, 0.75))))
  })

  learner$train(task, 1:141)
  pred = learner$predict(task, 142:144)
  expect_class(pred, "PredictionFcst")
  expect_numeric(pred$response, any.missing = FALSE)
  expect_identical(pred$data$extra$month, task$data(142:144, "month")$month)
})

test_that("DirectForecaster clone has independent lags", {
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 3)
  clone = learner$clone(deep = TRUE)
  clone$param_set$values$fcst.lags.lags = 5:7
  expect_identical(clone$lags, 5:7)
  expect_identical(learner$lags, 1:3)
})

test_that("DirectForecaster deep clone does not share trained models", {
  task = tsk("airpassengers")
  learner = DirectForecaster$new(lrn("regr.featureless"), lags = 1:3, horizons = 2L)
  learner$train(task, 1:130)
  expected = learner$predict(task, 131:132)
  clone = learner$clone(deep = TRUE)

  clone$predict_type = "se"
  clone$param_set$set_values(regr.featureless.robust = TRUE)
  expect_false(allMissing(clone$predict(task, 131:132)$se))
  expect_identical(learner$predict_type, "response")
  expect_false(isTRUE(learner$param_set$values$regr.featureless.robust))
  expect_identical(learner$predict(task, 131:132)$response, expected$response)
})

test_that("DirectForecaster rejects predict_newdata_fast", {
  task = tsk("airpassengers")
  learner = DirectForecaster$new(lrn("regr.featureless"), lags = 1:3, horizons = 2L)$train(task)
  expect_error(learner$predict_newdata_fast(task$data(rows = 1:3)), "forecast()", fixed = TRUE)
})

test_that("DirectForecaster rejects duplicate lags", {
  expect_error(DirectForecaster$new(lrn("regr.featureless"), lags = c(1L, 1L), horizons = 1L), "duplicated")
})

test_that("DirectForecaster native_model returns one fitted model per horizon", {
  task = tsk("airpassengers")
  learner = direct_forecaster(lrn("regr.rpart"), lags = 1:3, horizons = c(1L, 3L, 6L))
  expect_null(learner$native_model)
  learner$train(task)
  nm = learner$native_model
  expect_names(names(nm), identical.to = c("h1", "h3", "h6"))
  expect_list(learner$model$graph_states, len = 3L)
  expect_class(nm$h1, "rpart")
})

test_that("DirectForecaster native_model returns the native model of the base learner", {
  learner = direct_forecaster(make_native_model_stub_learner(), lags = 1:3, horizons = 1:2)
  learner$train(tsk("airpassengers"))
  nm = learner$native_model
  expect_class(nm$h1, "regr_native_model_stub_fit")
  expect_class(nm$h2, "regr_native_model_stub_fit")
})

test_that("DirectForecaster model prints a compact summary", {
  task = tsk("airpassengers")
  learner = direct_forecaster(lrn("regr.rpart"), lags = 1:3, horizons = 3L)$train(task)
  out = capture.output(print(learner$model))
  expect_lte(length(out), 6L)
  expect_match(out, "direct_forecaster_model", all = FALSE)
  expect_match(out, "Horizon models: 3", all = FALSE, fixed = TRUE)
})

test_that("DirectForecaster attaches measure weights to the prediction", {
  dt = tsk("airpassengers")$data(cols = c("month", "passengers"))
  set(dt, j = "w", value = as.numeric(seq_row(dt)))
  task = as_task_fcst(dt, target = "passengers", order = "month", freq = "month")
  task$set_col_roles("w", roles = "weights_measure")
  split = partition(task, ratio = 0.8)

  learner = direct_forecaster(lrn("regr.rpart"), lags = 1:3, horizons = length(split$test))$train(task, split$train)
  prediction = learner$predict(task, split$test)
  expected = task$weights_measure[list(row_id = prediction$row_ids), on = "row_id", "weight"][[1L]]
  expect_identical(prediction$weights, expected)
})

test_that("DirectForecaster drops wrapped-learner properties it cannot honour", {
  learner = direct_forecaster(make_property_stub_learner(), lags = 1:3, horizons = 3L)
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
})

test_that("DirectForecaster delegates importance, selected_features, and oob_error per horizon", {
  task = tsk("airpassengers")
  learner = direct_forecaster(make_property_stub_learner(), lags = 1:3, horizons = 3L)
  expect_error(learner$importance(), "No model stored")
  expect_error(learner$selected_features(), "No model stored")
  expect_error(learner$oob_error(), "No model stored")

  learner$train(task)
  importance = learner$importance()
  expect_list(importance, types = "numeric", len = 3L)
  expect_named(importance, c("h1", "h2", "h3"))
  selected = learner$selected_features()
  expect_list(selected, types = "character", len = 3L)
  expect_named(selected, c("h1", "h2", "h3"))
  oob = learner$oob_error()
  expect_list(oob, types = "numeric", len = 3L)
  expect_named(oob, c("h1", "h2", "h3"))
})

test_that("DirectForecaster can be tuned with a validating learner", {
  skip_if_not_installed("mlr3tuning")
  task = tsk("airpassengers")
  learner = direct_forecaster(make_property_stub_learner(), lags = 1:3, horizons = 3L)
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
})

test_that("DirectForecaster hash covers horizons and graph structure", {
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 3L)
  same = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 3L)
  expect_identical(learner$hash, same$hash)
  expect_identical(learner$phash, same$phash)

  other_horizons = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 6L)
  expect_false(learner$hash == other_horizons$hash)
  expect_false(learner$phash == other_horizons$phash)

  other_values = learner$clone(deep = TRUE)
  other_values$param_set$values$regr.rpart.minsplit = 5L
  expect_false(learner$hash == other_values$hash)
  expect_identical(learner$phash, other_values$phash)
})

test_that("DirectForecaster native_model errors while marshaled", {
  task = tsk("airpassengers")
  learner = DirectForecaster$new(make_marshal_stub_learner(), lags = 1:3, horizons = 2L)
  learner$train(task, 1:140)
  expect_list(learner$native_model, len = 2L)
  expected = learner$predict(task, 141:142)

  learner$marshal()
  expect_true(learner$marshaled)
  expect_error(learner$native_model, "unmarshal", class = "Mlr3ErrorConfig")
  expect_error(learner$importance(), "unmarshal")
  expect_error(learner$selected_features(), "unmarshal")
  expect_error(learner$oob_error(), "unmarshal")

  learner$unmarshal()
  expect_list(learner$native_model, len = 2L)
  expect_identical(learner$predict(task, 141:142)$response, expected$response)
})

test_that("DirectForecaster provides a default fallback", {
  learner = DirectForecaster$new(lrn("regr.rpart"), lags = 1:3, horizons = 2L)
  fallback = default_fallback(learner)
  expect_class(fallback, "LearnerRegrFeatureless")
  expect_identical(fallback$predict_type, learner$predict_type)

  task = tsk("airpassengers")
  failing = DirectForecaster$new(lrn("regr.debug", error_train = 1), lags = 1:3, horizons = 15L)
  rr = resample(task, failing, rsmp("fcst.holdout", ratio = 0.9), encapsulate = "evaluate")
  expect_class(rr, "ResampleResult")
  expect_number(rr$aggregate())
  expect_gt(nrow(rr$errors), 0L)
})

test_that("DirectForecaster propagates predict parameters changed after training", {
  task = tsk("airpassengers")
  split = partition(task, ratio = 0.9)
  learner = DirectForecaster$new(lrn("regr.debug"), lags = 1:3, horizons = length(split$test))
  learner$train(task, split$train)
  expect_prediction(learner$predict(task, split$test))

  learner$param_set$values$regr.debug.error_predict = 1
  expect_error(learner$predict(task, split$test))

  learner$param_set$values$regr.debug.error_predict = 0
  expect_prediction(learner$predict(task, split$test))

  learner$param_set$values$regr.debug.error_predict = 1
  expect_error(learner$predict(task, split$test))
  learner$param_set$values$regr.debug.error_predict = NULL
  expect_prediction(learner$predict(task, split$test))
})

test_that("DirectForecaster ignores training hyperparameters changed after training", {
  task = tsk("airpassengers")
  graph = po("fcst.lags", lags = 1:3) %>>% po("fcst.rolling", window_sizes = 3L) %>>% lrn("regr.rpart")
  learner = DirectForecaster$new(graph, horizons = 2L)
  learner$train(task, 1:130)
  expected = learner$predict(task, 131:132)

  learner$param_set$set_values(regr.rpart.cp = 0.5, fcst.lags.lags = 1:5, fcst.rolling.window_sizes = 6L)
  expect_identical(learner$predict(task, 131:132)$response, expected$response)

  values = learner$graph_model$h2$param_set$values
  expect_identical(values$fcst.lags.lags, 2:4)
  expect_identical(values$fcst.rolling.window_sizes, 3L)
  expect_null(values$regr.rpart.cp)
})

test_that("DirectForecaster exposes its graph and base learner like RecursiveForecaster", {
  graph = po("fcst.lags", lags = 1:3) %>>% lrn("regr.rpart")
  direct = DirectForecaster$new(graph, horizons = 2L)
  recursive = RecursiveForecaster$new(graph)
  expect_identical(direct$graph$ids(), recursive$graph$ids())
  expect_error({
    direct$graph = graph
  })
  expect_identical(direct$base_learner(0L), direct)
  expect_r6_class(direct$base_learner(), "LearnerRegrRpart")
  expect_s3_class(direct$base_learner(1L), class(recursive$base_learner(1L)), exact = TRUE)
  expect_identical(direct$learner$id, "regr.rpart")
})

test_that("DirectForecaster clone_graph controls whether the wrapped graph is shared", {
  task = tsk("airpassengers")
  graph = po("fcst.lags", lags = 1:3) %>>% lrn("regr.rpart")

  learner = DirectForecaster$new(graph, horizons = 2L)
  learner$param_set$set_values(regr.rpart.cp = 0.5)
  expect_null(graph$param_set$values$regr.rpart.cp)

  learner = direct_forecaster(graph, horizons = 2L, clone_graph = FALSE)
  learner$param_set$set_values(regr.rpart.cp = 0.5)
  expect_identical(graph$param_set$values$regr.rpart.cp, 0.5)

  # training must neither train nor shift the shared graph
  learner$train(task, 1:100)
  expect_null(graph$state$regr.rpart)
  expect_identical(graph$param_set$values$fcst.lags.lags, 1:3)
  expect_length(learner$model$graph_states, 2L)
})

test_that("DirectForecaster passes the offset to the learner at predict", {
  task = make_offset_task()
  flrn = DirectForecaster$new(LearnerRegrOffset$new(), lags = 1L, horizons = 3L)$train(task, 1:35)
  # the model of horizon h trains on the rows with a lag of h steps and predicts the second and third step here
  expected = c(mean(sin(3:35)) + 37, mean(sin(4:35)) + 38)
  expect_equal(flrn$predict(task, 37:38)$response, expected)
})

test_that("DirectForecaster is not confused by columns named like its variables", {
  skip_if_not_installed("rpart")
  predict_response = function(task) {
    split = partition(task, ratio = 0.9)
    learner = direct_forecaster(lrn("regr.rpart"), lags = 1:2, horizons = 3L)
    learner$train(task, split$train)$predict(task, split$test)$response
  }
  expected = predict_response(make_named_task(feature = "x"))
  cases = list(
    list(target = "target"),
    list(key = "step"),
    list(key = "max_h"),
    list(key = "ord"),
    list(feature = "max_lag"),
    list(key = "key_cols"),
    list(order = "key_cols")
  )
  for (args in cases) {
    expect_identical(predict_response(do.call(make_named_task, insert_named(list(feature = "x"), args))), expected)
  }
})
