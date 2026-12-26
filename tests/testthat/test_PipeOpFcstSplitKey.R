test_that("PipeOpFcstSplitKey splits a keyed task into per-series tasks", {
  task = make_date_major_panel_task()
  po_split = po("fcst.splitkey")
  out = po_split$train(list(task))[[1L]]
  expect_class(out, "Multiplicity")
  expect_names(names(out), identical.to = c("a", "b"))
  expect_identical(po_split$state$keys$..label, c("a", "b"))

  for (sub in out) {
    expect_r6_class(sub, "TaskFcst")
    expect_false("keys" %in% sub$properties)
    expect_identical(sub$col_roles$key, character())
    expect_false("id" %in% sub$feature_names)
    expect_identical(sub$col_roles$order, "date")
    expect_identical(sub$freq, "1 day")
    expect_subset(sub$row_ids, task$row_ids)
    # the date-major fixture stores rows interleaved, the sub-tasks must be chronological
    expect_false(is.unsorted(sub$data(cols = "date")[[1L]], strictly = TRUE))
  }
  expect_identical(out$a$data(cols = "y")[[1L]], 1:10)
  expect_identical(out$b$data(cols = "y")[[1L]], 101:110)

  # predict emits the same partition in training order
  out = po_split$predict(list(task))[[1L]]
  expect_names(names(out), identical.to = c("a", "b"))
  expect_identical(out$a$data(cols = "y")[[1L]], 1:10)
})

test_that("PipeOpFcstSplitKey supports multi-column keys", {
  data = CJ(
    date = seq(as.Date("2020-01-01"), by = "day", length.out = 5L),
    a = factor(c("x", "y")),
    b = factor(c("l", "r"))
  )
  set(data, j = "y", value = as.numeric(seq_row(data)))
  task = as_task_fcst(data, target = "y", order = "date", key = c("a", "b"), freq = "day")

  out = po("fcst.splitkey")$train(list(task))[[1L]]
  expect_class(out, "Multiplicity")
  expect_setequal(names(out), c("x:l", "x:r", "y:l", "y:r"))
  sub = out$`x:l`
  expect_identical(sub$nrow, 5L)
  expect_false("keys" %in% sub$properties)
  expect_disjoint(c("a", "b"), sub$feature_names)
})

test_that("PipeOpFcstSplitKey disambiguates multi-column key labels containing the separator", {
  task = make_colon_key_panel_task()
  po_split = po("fcst.splitkey")
  out = po_split$train(list(task))[[1L]]

  expect_length(out, 2L)
  expect_named(out, c("x:y:z", "x:y:z.1"))
  expect_equal(out[[1L]]$data(cols = "y")[[1L]], seq_len(12L))
  expect_identical(out[[2L]]$data(cols = "y")[[1L]], 100 + seq_len(12L)^2)

  pred = po_split$predict(list(task))[[1L]]
  expect_named(pred, names(out))
  expect_equal(pred[[1L]]$data(cols = "y")[[1L]], seq_len(12L))
})

test_that("PipeOpFcstSplitKey labels keys named like arguments of paste() or its variables", {
  for (key in c("sep", "collapse", "self", "keys")) {
    out = po("fcst.splitkey")$train(list(make_named_task(key = key)))[[1L]]
    expect_names(names(out), identical.to = c("1", "2"))
  }
})

test_that("PipeOpFcstSplitKey errors on tasks without keys", {
  expect_snapshot(po("fcst.splitkey")$train(list(tsk("airpassengers"))), error = TRUE)
})

test_that("PipeOpFcstSplitKey errors on unseen or missing keys at predict", {
  task = make_date_major_panel_task()
  rows_a = task$row_ids[task$data(cols = "id")[[1L]] == "a"]

  po_split = po("fcst.splitkey")
  po_split$train(list(task$clone()$filter(rows_a)))
  expect_snapshot(po_split$predict(list(task)), error = TRUE)

  po_split = po("fcst.splitkey")
  po_split$train(list(task))
  expect_snapshot(po_split$predict(list(task$clone()$filter(rows_a))), error = TRUE)
})

test_that("splitkey/unitekey graph fits one local model per series", {
  task = make_date_major_panel_task()
  flrn = recursive_forecaster(lrn("regr.featureless"), lags = 1L)
  graph = po("fcst.splitkey") %>>% po("learner", flrn) %>>% po("fcst.unitekey")
  glrn = as_learner(graph)
  expect_identical(glrn$task_type, "fcst")

  glrn$train(task)
  p = forecast(glrn, task, 3L)
  expect_r6_class(p, "PredictionFcst")
  expect_shape(p$order, nrow = 6L)
  expect_identical(as.character(p$key$key), rep(c("a", "b"), each = 3L))
  # featureless predicts each series' own train mean, a global fit would pool them
  expect_identical(p$response, rep(c(6, 106), each = 3L))
})

test_that("splitkey/unitekey graph works with resample", {
  task = make_date_major_panel_task()
  flrn = recursive_forecaster(lrn("regr.featureless"), lags = 1L)
  glrn = as_learner(po("fcst.splitkey") %>>% po("learner", flrn) %>>% po("fcst.unitekey"))

  rr = resample(task, glrn, rsmp("fcst.holdout", n = 3L))
  expect_number(rr$aggregate(msr("regr.rmse")), finite = TRUE)
  rr = resample(task, glrn, rsmp("fcst.cv", folds = 2L, horizon = 2L))
  expect_number(rr$aggregate(msr("regr.rmse")), finite = TRUE)
})

test_that("splitkey subtasks only hold the history of their own series", {
  # series a is 1, 2, ... and b is 1001, 1002, ..., so each feature must stay within its series
  shared = data.table(id = rep(c("a", "b"), each = 6L), t = rep(1:6, 2L), y = c(1:6, 1001:1006) + 0)
  interleaved = copy(shared)[, t := c(seq(1L, 11L, 2L), seq(2L, 12L, 2L))]
  ops = list(po("fcst.lags", lags = 1L), po("fcst.rolling", window_sizes = 2L, funs = "mean"))
  expected = list(c(1:5, 1001:1005) + 0, c(1.5, 2.5, 3.5, 4.5, 1001.5, 1002.5, 1003.5, 1004.5))
  for (data in list(shared, interleaved)) {
    task = as_task_fcst(data, target = "y", order = "t", key = "id")
    for (i in seq_along(ops)) {
      out = map(po("fcst.splitkey")$train(list(task))[[1L]], function(subtask) ops[[i]]$train(list(subtask))[[1L]])
      feature = setdiff(out$a$feature_names, task$feature_names)
      expect_identical(c(out$a$data()[[feature]], out$b$data()[[feature]]), expected[[i]])
    }
  }
})

test_that("splitkey subtasks only validate on their own series", {
  data = data.table(id = rep(c("a", "b"), each = 6L), t = rep(1:6, 2L), y = c(1:6, 1001:1006) + 0)
  task = as_task_fcst(data, target = "y", order = "t", key = "id")
  task$internal_valid_task = 5:6
  out = po("fcst.splitkey")$train(list(task))[[1L]]
  expect_identical(out$a$internal_valid_task$truth(), c(5, 6))
  expect_identical(out$a$internal_valid_task$col_roles$key, character())
  expect_null(out$b$internal_valid_task)
})

test_that("splitkey subtasks only use the history of the task for their own series", {
  data = data.table(id = rep(c("a", "b"), each = 6L), t = rep(1:6, 2L), y = c(1:6, 1001:1006) + 0)
  task = as_task_fcst(data, target = "y", order = "t", key = "id")
  # the second series starts after the first one
  shifted = as_task_fcst(copy(data)[id == "b", t := t + 6L], target = "y", order = "t", key = "id")
  graph = ppl("fcst.local", graph = po("fcst.lags", lags = 1L) %>>% LearnerRegrEcho$new("y_lag_1"), key = "id")
  for (task in list(task, shifted)) {
    learner = recursive_forecaster(graph)$train(task, c(1:4, 7:10))
    expect_identical(learner$predict(task, c(5:6, 11:12))$response, c(4, 4, 1004, 1004))
    expect_identical(learner$model$history$y, c(1:4, 1001:1004) + 0)
    expect_identical(learner$learner_model$model$fcst.lags$b$history$truth(), 1001:1004 + 0)
  }
})

test_that("classical learners fit local models through splitkey", {
  skip_if_not_installed("forecast")
  # monthly panel, ets warns about the non-integer seasonal period of daily data
  data = CJ(month = seq(as.Date("2020-01-01"), by = "month", length.out = 24L), id = factor(c("a", "b")))
  set(data, j = "y", value = fifelse(data$id == "a", 0, 100) + as.numeric(rowid(data$id)))
  task = as_task_fcst(data, target = "y", order = "month", key = "id", freq = "month")
  graph = po("fcst.splitkey") %>>% lrn("fcst.ets") %>>% po("fcst.unitekey")
  glrn = as_learner(graph)$train(task)
  p = forecast(glrn, task, 3L)
  expect_r6_class(p, "PredictionFcst")

  # equals training one ets per single-series task
  subtasks = po("fcst.splitkey")$train(list(task))[[1L]]
  manual = map(subtasks, function(sub) forecast(lrn("fcst.ets")$train(sub), sub, 3L))
  expect_identical(p$response, c(manual$a$response, manual$b$response))
})
