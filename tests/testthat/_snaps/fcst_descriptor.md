# fcst_descriptor holds the task and the features

    Code
      fcst_descriptor(task, list(po("fcst.lags"), po("fcst.lags")))
    Condition
      Error:
      ! 
      x The PipeOps that describe features of the history must have unique ids, but
        got 'fcst.lags' more than once.
      > Class: Mlr3ErrorInput

# as_fcst_descriptor converts forecast tasks

    Code
      as_fcst_descriptor(tsk("mtcars"))
    Condition
      Error:
      ! 
      x Expected a forecast task or the output of a PipeOp such as po("fcst.lags"),
        but got an object of class 'TaskRegr'.
      > Class: Mlr3ErrorInput

# fcst_descriptor print

    Code
      print(fcst_descriptor(task))
    Output
      <FcstDescriptor>
      * Task: airpassengers (144 rows)
      * Features: -

---

    Code
      print(fcst_descriptor(task, list(po("fcst.lags"), po("fcst.rolling"))))
    Output
      <FcstDescriptor>
      * Task: airpassengers (144 rows)
      * Features: fcst.lags and fcst.rolling

