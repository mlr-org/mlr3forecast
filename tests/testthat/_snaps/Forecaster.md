# Forecaster rejects graphs it cannot split

    Code
      RecursiveForecaster$new(po("datefeatures") %>>% lags %>>% lrn("regr.rpart"))
    Condition
      Error:
      ! 
      x The PipeOp(s) 'datefeatures' come before the PipeOp(s) 'fcst.lags', which
        compute features from the history of the series and must come first in the
        graph. Move the former behind the latter.
      > Class: Mlr3ErrorInput

---

    Code
      RecursiveForecaster$new(gunion(list(lags, po("datefeatures"))) %>>% po(
        "featureunion") %>>% lrn("regr.rpart"))
    Condition
      Error:
      ! 
      x The PipeOp(s) 'datefeatures' are in a branch parallel to the PipeOp(s)
        'fcst.lags', which compute features from the history of the series and must
        come first in the graph. Move the former behind the latter.
      > Class: Mlr3ErrorInput

---

    Code
      RecursiveForecaster$new(gunion(list(lags, rolling, po("datefeatures"))) %>>% po(
        "featureunion") %>>% lrn("regr.rpart"))
    Condition
      Error:
      ! 
      x The PipeOp 'featureunion' joins the features from the history of the series
        ('fcst.lags', 'fcst.rolling') with the output of the PipeOp(s)
        'datefeatures'. Move the latter behind 'featureunion'.
      > Class: Mlr3ErrorInput

---

    Code
      RecursiveForecaster$new(ensemble %>>% po("regravg", innum = 2L))
    Condition
      Error:
      ! 
      x The outputs of the PipeOps 'fcst.lags', 'fcst.rolling', which compute
        features from the history of the series, must be joined before they reach the
        PipeOp 'a', e.g. with po("featureunion").
      > Class: Mlr3ErrorInput

---

    Code
      RecursiveForecaster$new(lags %>>% rolling)
    Condition
      Error:
      ! 
      x The PipeOp(s) 'fcst.lags', 'fcst.rolling', which compute features from the
        history of the series, must be followed by a learner.
      > Class: Mlr3ErrorInput

---

    Code
      RecursiveForecaster$new(inner, lags = 1:3)
    Condition
      Error:
      ! 
      x PipeOpTargetTrafoDifference inside a forecaster is not supported (found:
        'fcst.targetdiff'): the forecaster predicts each step on its own, so the
        differences cannot be integrated over the forecast horizon. Wrap the
        forecaster with ppl("targettrafo") instead.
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

