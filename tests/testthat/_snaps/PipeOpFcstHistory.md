# PipeOpFcstHistory can only be followed by another one or a forecaster

    Code
      lags %>>% lrn("regr.rpart")
    Condition
      Error in `concat_graphs()`:
      ! Output type of PipeOp fcst.lags during training (FcstDescriptor) incompatible with input type of PipeOp regr.rpart (TaskRegr)

---

    Code
      lags %>>% po("scale")
    Condition
      Error in `concat_graphs()`:
      ! Output type of PipeOp fcst.lags during training (FcstDescriptor) incompatible with input type of PipeOp scale (Task)

