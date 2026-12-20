# Forecaster rejects misplaced PipeOps

    Code
      RecursiveForecaster$new(po("fcst.lags", lags = 1:3) %>>% lrn("regr.rpart"))
    Condition
      Error:
      ! 
      x The PipeOp(s) 'fcst.lags' compute features from the history of the series and
        must be passed as `features`, not as part of `learner`.
      > Class: Mlr3ErrorInput

---

    Code
      RecursiveForecaster$new(lrn("regr.rpart"), features = po("fcst.lags") %>>% lrn(
        "regr.rpart"))
    Condition
      Error:
      ! 
      x `features` must only compute features, but contains the learner or target
        transformation PipeOp(s) 'regr.rpart'. Pass them as part of `learner`
        instead.
      > Class: Mlr3ErrorInput

---

    Code
      RecursiveForecaster$new(inner, lags = 1:3)
    Condition
      Error:
      ! 
      x PipeOpTargetTrafoDifference inside the learner of a forecaster is not
        supported (found: 'fcst.targetdiff'): the forecaster predicts each step on
        its own, so the differences cannot be integrated over the forecast horizon.
        Wrap the forecaster with ppl("targettrafo") instead.
      > Class: Mlr3ErrorInput

---

    Code
      DirectForecaster$new(inner, lags = 1:3, horizons = 3L)
    Condition
      Error:
      ! 
      x PipeOpTargetTrafoDifference inside the learner of a forecaster is not
        supported (found: 'fcst.targetdiff'): the forecaster predicts each step on
        its own, so the differences cannot be integrated over the forecast horizon.
        Wrap the forecaster with ppl("targettrafo") instead.
      > Class: Mlr3ErrorInput

# Forecaster drops the rows with incomplete features at train time

    Code
      RecursiveForecaster$new(lrn("regr.rpart"), lags = 1:5)$train(task, 1:3)
    Condition
      Error:
      ! 
      x The series is too short for the requested lags or window sizes.
      > Class: Mlr3ErrorInput

# Forecaster warns and drops a panel series too short for the features

    Code
      learner$train(task)
    Condition
      Warning:
      
      x Dropped 1 series too short for the requested lags/windows: 'b'.
      > Class: Mlr3WarningInput

