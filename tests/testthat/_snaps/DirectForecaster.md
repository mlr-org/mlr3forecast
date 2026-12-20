# DirectForecaster errors when test extends past trained horizons

    Code
      learner$predict(task, split$test)
    Condition
      Error:
      ! 
      x 27 row(s) to predict are beyond the trained horizon (max 2 steps).
      > Class: Mlr3ErrorInput

# DirectForecaster routes specific (non-contiguous) horizons by step-distance

    Code
      learner$predict(task, 141L)
    Condition
      Error:
      ! 
      x The rows to predict require step(s) 3 which were not trained (horizons: 2, 4,
        6).
      > Class: Mlr3ErrorInput

