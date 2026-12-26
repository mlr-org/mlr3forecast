# PipeOpFcstHistory errors if a feature needs observations after the last known one

    Code
      learner$predict(task, 133:135)
    Condition
      Error:
      ! 
      x Feature(s) 'passengers_lag_1' of PipeOp 'fcst.lags' need observations that
        come after the last known one of the series. Put the PipeOp into the learner
        of a forecaster, see recursive_forecaster() and direct_forecaster(), or only
        use features that are known for all rows to predict, e.g. larger lags.
      > Class: Mlr3ErrorInput
      
      This happened in PipeOp fcst.lags's $predict()

# PipeOpFcstHistory drops series that are too short

    Code
      out <- op$train(list(task))[[1L]]
    Condition
      Warning:
      
      x Dropped 1 series too short for the features of PipeOp 'fcst.lags': 'b'.
      > Class: Mlr3WarningFcstDroppedSeries
      
      This happened in PipeOp fcst.lags's $train()

---

    Code
      op$train(list(task$clone()$filter(11:13)))
    Condition
      Error:
      ! 
      x The series of task 'data' are too short for the features of PipeOp
        'fcst.lags', no row has complete features.
      > Class: Mlr3ErrorInput
      
      This happened in PipeOp fcst.lags's $train()

