# Forecaster rejects learners it cannot wrap

    Code
      RecursiveForecaster$new(lags %>>% diffed)
    Condition
      Error:
      ! 
      x PipeOpTargetTrafoDifference inside a forecaster is not supported (found:
        'fcst.targetdiff'): the forecaster predicts each step on its own, so the
        differences cannot be integrated over the forecast horizon. Put the
        forecaster into ppl("targettrafo") instead.
      > Class: Mlr3ErrorInput

---

    Code
      RecursiveForecaster$new(scaled)
    Condition
      Error:
      ! 
      x Target transformation 'fcst.targetscale' inside a forecaster must come after
        the PipeOps that compute features from the history. To compute these features
        on the transformed scale, put the forecaster into ppl("targettrafo") instead.
      > Class: Mlr3ErrorInput

---

    Code
      RecursiveForecaster$new(scaled)
    Condition
      Error:
      ! 
      x Target transformation 'fcst.targetscale' inside a forecaster must come after
        the PipeOps that compute features from the history. To compute these features
        on the transformed scale, put the forecaster into ppl("targettrafo") instead.
      > Class: Mlr3ErrorInput

---

    Code
      RecursiveForecaster$new(recursive_forecaster(lrn("regr.rpart"), lags = 1:3))
    Condition
      Error:
      ! 
      x `learner` must be a regression learner, but 'regr.rpart.recursive' already
        forecasts several steps ahead.
      > Class: Mlr3ErrorInput

# Forecaster drops the rows with incomplete features at train time

    Code
      recursive_fcst(lrn("regr.rpart"), lags = 1:5)$train(task, 1:3)
    Condition
      Error:
      ! 
      x The series of task 'airpassengers' are too short for the features of PipeOp
        'fcst.lags', no row has complete features.
      > Class: Mlr3ErrorInput
      
      This happened in PipeOp fcst.lags's $train()

# Forecaster warns and drops a panel series too short for the features

    Code
      learner$train(task)
    Condition
      Warning:
      
      x Dropped 1 series too short for the features of PipeOp 'fcst.lags': 'b'.
      > Class: Mlr3WarningFcstDroppedSeries
      
      This happened in PipeOp fcst.lags's $train()

