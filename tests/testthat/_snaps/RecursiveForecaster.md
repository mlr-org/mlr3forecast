# RecursiveForecaster cannot skip steps if the learner needs other features for them

    Code
      learner$predict(task, 38:40)
    Condition
      Error:
      ! 
      x Cannot forecast across 2 step(s) that are missing between the known
        observations and the rows to predict, because these steps need values for the
        feature(s) 'x'. Add rows for them to the task.
      > Class: Mlr3ErrorInput

