test_that("fcst_descriptor holds the task and the features", {
  task = tsk("airpassengers")
  descriptor = fcst_descriptor(task)
  expect_class(descriptor, "FcstDescriptor")
  expect_identical(descriptor$task, task)
  expect_identical(descriptor$features, list())

  features = list(lags = po("fcst.lags", lags = 1:3), po("fcst.rolling"))
  descriptor = fcst_descriptor(task, features)
  expect_identical(map_chr(descriptor$features, "id"), c("fcst.lags", "fcst.rolling"))
  expect_null(names(descriptor$features))

  expect_error(fcst_descriptor(tsk("mtcars")), "TaskFcst")
  expect_error(fcst_descriptor(task, list(po("scale"))), "PipeOpFcstHistory")
  expect_snapshot(fcst_descriptor(task, list(po("fcst.lags"), po("fcst.lags"))), error = TRUE)
})

test_that("as_fcst_descriptor converts forecast tasks", {
  task = tsk("airpassengers")
  descriptor = as_fcst_descriptor(task)
  expect_class(descriptor, "FcstDescriptor")
  expect_identical(descriptor$features, list())
  expect_identical(as_fcst_descriptor(descriptor), descriptor)
  expect_snapshot(as_fcst_descriptor(tsk("mtcars")), error = TRUE)
  expect_error(as_fcst_descriptor(NULL), "forecast task")
})

test_that("fcst_descriptor print", {
  task = tsk("airpassengers")
  expect_snapshot(print(fcst_descriptor(task)))
  expect_snapshot(print(fcst_descriptor(task, list(po("fcst.lags"), po("fcst.rolling")))))
})
