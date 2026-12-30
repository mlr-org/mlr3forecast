skip_if_not_installed("nnfor")

test_that("autotest", {
  learner = lrn("fcst.mlp")
  expect_learner(learner)
  if (FALSE) {
    result = run_autotest(learner)
    expect_true(result, info = result$error)
  }
})

test_that("paramtest", {
  learner = lrn("fcst.mlp")
  exclude = c(
    "y",
    "outplot",
    "xreg",
    "model",
    "period",
    "act.fct",
    "algorithm",
    "learningrate",
    "stepmax",
    "threshold"
  )
  expect_true(run_paramtest(learner, nnfor::mlp, tag = "train", exclude = exclude))
})

test_that("mlp uses exogenous features", {
  skip_if_not_installed("withr")

  withr::local_seed(1L)
  dt = data.table(time = 1:72, x = rnorm(72L))
  set(dt, j = "y", value = 10 + 5 * dt$x + rnorm(72L, sd = 0.1))
  task = as_task_fcst(dt, target = "y", order = "time")
  learner = lrn("fcst.mlp", reps = 1L, hd = 2L, xreg.lags = list(0L), sel.lag = FALSE)
  learner$train(task, 1:60)
  pred = learner$predict(task, 61:72)
  expect_gt(cor(pred$response, dt$x[61:72]), 0.9)
})

test_that("mlp trains with the torch backend", {
  skip_if_not_installed("torch")
  task = tsk("airpassengers")
  learner = lrn("fcst.mlp", reps = 1L, hd = 2L, backend = "torch")$train(task, 1:132)
  expect_identical(learner$native_model$backend, "torch")
  pred = learner$predict(task, 133:144)
  expect_numeric(pred$response, any.missing = FALSE, len = 12L)
})

test_that("mlp accepts several seasonal periods", {
  task = tsk("airpassengers")
  learner = lrn("fcst.mlp", m = c(12, 6), reps = 1L, hd = 2L)$train(task, 1:132)
  expect_equal(sort(learner$native_model$ff), c(6, 12))
  expect_numeric(learner$predict(task, 133:144)$response, any.missing = FALSE, len = 12L)
  expect_error(lrn("fcst.mlp", m = 0), "m")
})

test_that("mlp passes training settings to neuralnet", {
  task = tsk("airpassengers")
  learner = lrn("fcst.mlp", reps = 1L, hd = 2L, act.fct = "tanh", algorithm = "rprop-", threshold = 0.05)
  learner$train(task, 1:132)
  expect_identical(attr(learner$native_model$net$act.fct, "type"), "tanh")
  expect_numeric(learner$predict(task, 133:144)$response, any.missing = FALSE, len = 12L)
})

test_that("mlp passes training settings to torch", {
  skip_if_not_installed("torch")
  task = tsk("airpassengers")
  learner = lrn(
    "fcst.mlp",
    reps = 1L,
    hd = 2L,
    backend = "torch",
    act.fct = "gelu",
    algorithm = "adam",
    learningrate = 0.01,
    stepmax = 50L
  )
  learner$train(task, 1:132)
  settings = learner$native_model$net$settings
  expect_identical(settings$act.fct, "gelu")
  expect_identical(settings$algorithm, "adam")
  expect_identical(as.numeric(settings$stepmax), 50)
  expect_numeric(learner$predict(task, 133:144)$response, any.missing = FALSE, len = 12L)
})

test_that("mlp accepts a function for hd", {
  arch = function(n_inputs) NULL
  expect_identical(lrn("fcst.mlp", hd = arch)$param_set$values$hd, arch)
  expect_error(lrn("fcst.mlp", hd = "a"), "hd")
})
