# recursive_forecaster lags

    Code
      recursive_forecaster(po("fcst.lags") %>>% lrn("regr.rpart"), lags = 1:3)
    Condition
      Error:
      ! 
      x `learner` already contains po("fcst.lags"). Set the lags there instead of in
        `lags`.
      > Class: Mlr3ErrorInput

