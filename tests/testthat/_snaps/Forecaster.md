# Forecaster rejects learners it cannot wrap

    Code
      RecursiveForecaster$new(inner)
    Condition
      Error:
      ! 
      x PipeOpTargetTrafoDifference inside a forecaster is not supported (found:
        'fcst.targetdiff'): the forecaster predicts each step on its own, so the
        differences cannot be integrated over the forecast horizon. Wrap the graph of
        the forecaster with ppl("targettrafo") instead.
      > Class: Mlr3ErrorInput

---

    Code
      RecursiveForecaster$new(recursive_forecaster(lrn("regr.rpart"), lags = 1:3))
    Condition
      Error:
      ! 
      x `learner` already contains a forecaster (PipeOp 'fcst.recursive').
      > Class: Mlr3ErrorInput

# Forecaster drops the rows with incomplete features at train time

    Code
      recursive_fcst(lrn("regr.rpart"), lags = 1:5)$train(task, 1:3)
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

