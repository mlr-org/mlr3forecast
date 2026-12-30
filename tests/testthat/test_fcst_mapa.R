skip_if_not_installed("MAPA")

test_that("autotest", {
  learner = lrn("fcst.mapa")
  expect_learner(learner)
  # nolint next: unreachable_code_linter.
  if (FALSE) {
    result = run_autotest(learner)
    expect_true(result, info = result$error)
  }
})

test_that("paramtest", {
  learner = lrn("fcst.mapa")
  exclude = c("y", "ppy", "display", "outplot", "xreg", "period")
  expect_true(run_paramtest(learner, MAPA::mapaest, tag = "train", exclude = exclude))
  exclude = c("y", "mapafit", "fh", "ifh", "outplot", "conf.lvl", "xreg")
  expect_true(run_paramtest(learner, MAPA::mapafor, tag = "predict", exclude = exclude))
})

test_that("forecasts match direct MAPA calls", {
  task = tsk("airpassengers")
  y = as.ts(task$clone()$filter(1:132))
  learner = lrn("fcst.mapa", maximumAL = 3L, comb = "median")$train(task, 1:132)
  fit = MAPA::mapaest(y, maximumAL = 3L)
  expected = MAPA::mapafor(y, fit, fh = 12L, comb = "median", conf.lvl = c(0.5, 0.9))
  expect_identical(learner$predict(task, 133:144)$response, as.numeric(expected$outfor))
  expect_identical(learner$predict(task, 13:132)$response, expected$infor[1L, 13:132])

  learner$predict_type = "quantiles"
  learner$quantiles = c(0.05, 0.25, 0.5, 0.75, 0.95)
  learner$quantile_response = 0.5
  quantiles = learner$predict(task, 133:144)$quantiles
  expect_identical(quantiles[, 1L], unname(expected$PI["Lower 0.9", ]))
  expect_identical(quantiles[, 2L], unname(expected$PI["Lower 0.5", ]))
  expect_identical(quantiles[, 3L], as.numeric(expected$outfor))
  expect_identical(quantiles[, 4L], unname(expected$PI["Upper 0.5", ]))
  expect_identical(quantiles[, 5L], unname(expected$PI["Upper 0.9", ]))
  expect_matrix(learner$predict(task, 133L)$quantiles, nrows = 1L, ncols = 5L, any.missing = FALSE)
})

test_that("mapa uses exogenous features", {
  withr::local_seed(1L)
  dt = data.table(time = 1:72, x = rnorm(72L))
  set(dt, j = "y", value = 10 + 5 * dt$x + rnorm(72L, sd = 0.1))
  task = as_task_fcst(dt, target = "y", order = "time")
  learner = lrn("fcst.mapa", type = "es", model = "ANN", maximumAL = 2L)$train(task, 1:60)
  expect_gt(cor(learner$predict(task, 61:72)$response, dt$x[61:72]), 0.9)
  expect_error(lrn("fcst.mapa")$train(task, 1:60), "type = \"es\"", fixed = TRUE)
})

test_that("mapa fits non-seasonal series", {
  withr::local_seed(1L)
  task = as_task_fcst(data.table(time = 1:40, y = 10 + rnorm(40L)), target = "y", order = "time")
  learner = lrn("fcst.mapa")$train(task, 1:36)
  expect_numeric(learner$predict(task, 37:40)$response, any.missing = FALSE, len = 4L)
})

test_that("unsupported quantiles raise an error", {
  task = tsk("airpassengers")
  learner = lrn("fcst.mapa", predict_type = "quantiles", quantiles = c(0, 0.5), quantile_response = 0.5)
  learner$train(task, 1:36)
  expect_error(learner$predict(task, 37:38), "Quantiles 0 and 1")
  learner$quantiles = c(0.1, 0.5)
  learner$quantile_response = 0.5
  learner$train(task, 1:12)
  expect_error(learner$predict(task, 13:14), "too few training observations")
})
