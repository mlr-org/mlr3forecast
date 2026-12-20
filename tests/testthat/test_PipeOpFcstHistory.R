PipeOpFcstFirst = R6::R6Class(
  "PipeOpFcstFirst",
  inherit = PipeOpFcstHistory,
  public = list(
    initialize = function(id = "fcst.first", param_vals = list()) {
      super$initialize(id = id, param_vals = param_vals)
    }
  ),
  private = list(
    # the first observation of each series, for all rows but the first
    .transform = function(task) {
      target = task$target_names
      dt = fcst_grid_data(task)
      dt[, "first" := c(NA_real_, rep(as.numeric(target[1L]), .N - 1L)), by = "..series", env = list(target = target)]
      fcst_cbind_grid(task, dt, "first")
    },
    .lookback = function() {
      Inf
    }
  )
)

test_that("PipeOpFcstHistory is abstract", {
  op = PipeOpFcstHistory$new("history")
  expect_error(op$transform(tsk("airpassengers")), "Abstract")
  expect_error(op$lookback, "Abstract")
})

test_that("PipeOpFcstHistory adds itself to the descriptor in the order of the graph", {
  task = tsk("airpassengers")
  lags = po("fcst.lags", lags = 1:3)
  rolling = po("fcst.rolling", window_sizes = 6L)
  descriptor = (lags %>>% rolling)$train(task)[[1L]]
  expect_class(descriptor, "FcstDescriptor")
  expect_identical(map_chr(descriptor$features, "id"), c("fcst.lags", "fcst.rolling"))
  expect_identical((rolling %>>% lags)$train(task)[[1L]]$features[[1L]]$id, "fcst.rolling")

  # the descriptor holds copies with the hyperparameters at train time
  expect_false(identical(descriptor$features[[1L]], lags))
  lags$param_set$set_values(lags = 1:5)
  expect_identical(descriptor$features[[1L]]$param_set$values$lags, 1:3)
  expect_null(descriptor$features[[1L]]$state)

  expect_class((lags %>>% po("fcst.lags", lags = 12L, id = "seasonal"))$train(task)[[1L]], "FcstDescriptor")
})

test_that("PipeOpFcstHistory passes the task on at predict time", {
  task = tsk("airpassengers")
  graph = po("fcst.lags", lags = 1:3) %>>% po("fcst.rolling", window_sizes = 6L)
  graph$train(task)
  expect_identical(graph$predict(task)[[1L]], task)
})

test_that("PipeOpFcstHistory follows PipeOps that return a task", {
  task = tsk("airpassengers")
  graph = po("fcst.fourier", K = 1L, period = 12) %>>% po("fcst.lags", lags = 1:3)
  descriptor = graph$train(task)[[1L]]
  expect_setequal(descriptor$task$feature_names, c("C1_12", "S1_12"))
  expect_identical(map_chr(descriptor$features, "id"), "fcst.lags")
})

test_that("PipeOpFcstHistory can only be followed by another one or a forecaster", {
  lags = po("fcst.lags", lags = 1:3)
  expect_snapshot(lags %>>% lrn("regr.rpart"), error = TRUE)
  expect_snapshot(lags %>>% po("scale"), error = TRUE)
  expect_class(lags %>>% po("fcst.rolling"), "Graph")
  expect_class(lags %>>% po("fcst.recursive", learner = lrn("regr.rpart")), "Graph")
})

test_that("PipeOpFcstHistory transform does not modify the task", {
  task = tsk("airpassengers")
  out = po("fcst.lags", lags = 1L)$transform(task)
  expect_identical(task$feature_names, character())
  expect_subset("passengers_lag_1", out$feature_names)
})

test_that("PipeOpFcstHistory can be subclassed", {
  task = tsk("airpassengers")
  y = task$truth()
  op = PipeOpFcstFirst$new()
  expect_identical(op$lookback, Inf)
  expect_identical(op$transform(task)$data(cols = "first")[[1L]], c(NA, rep(y[1L], 143L)))

  graph = op %>>% po("fcst.recursive", learner = LearnerRegrEcho$new("first"))
  learner = as_learner(graph)$train(task, 1:132)
  expect_identical(learner$predict(task, 133:144)$response, rep(y[1L], 12L))
  graph = PipeOpFcstFirst$new() %>>% po("fcst.direct", learner = LearnerRegrEcho$new("first"), horizons = 12L)
  learner = as_learner(graph)$train(task, 1:132)
  expect_identical(learner$predict(task, 133:144)$response, rep(y[1L], 12L))
})
