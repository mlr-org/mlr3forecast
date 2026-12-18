# Split a Forecast Task into Per-Series Tasks

Splits a keyed (multi-series)
[TaskFcst](https://mlr3forecast.mlr-org.com/dev/reference/TaskFcst.md)
into a
[Multiplicity](https://mlr3pipelines.mlr-org.com/reference/Multiplicity.html)
of single-series tasks, one per key combination. Subsequent PipeOps are
executed once per series until a
[`po("fcst.unitekey")`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_pipeops_fcst.unitekey.md)
is reached, fitting one local model per series instead of one global
model pooled across series.

The per-series tasks carry no key columns, so classical univariate
learners (e.g. `lrn("fcst.ets")`) compose as well. The key groups
observed during training are stored in the `$state` and the task must
contain exactly the same key groups at predict time.

Each per-series task gets an in-memory backend holding only the rows of
its series. PipeOps that read history beyond the task rows, such as
[`po("fcst.lags")`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_pipeops_fcst.lags.md)
at predict time, therefore see the history of their own series only.

## Parameters

This PipeOp has no parameters.

## Super class

[`mlr3pipelines::PipeOp`](https://mlr3pipelines.mlr-org.com/reference/PipeOp.html)
-\> `PipeOpFcstSplitKey`

## Methods

### Public methods

- [`PipeOpFcstSplitKey$new()`](#method-PipeOpFcstSplitKey-initialize)

- [`PipeOpFcstSplitKey$clone()`](#method-PipeOpFcstSplitKey-clone)

Inherited methods

- [`mlr3pipelines::PipeOp$help()`](https://mlr3pipelines.mlr-org.com/reference/PipeOp.html#method-help)
- [`mlr3pipelines::PipeOp$predict()`](https://mlr3pipelines.mlr-org.com/reference/PipeOp.html#method-predict)
- [`mlr3pipelines::PipeOp$print()`](https://mlr3pipelines.mlr-org.com/reference/PipeOp.html#method-print)
- [`mlr3pipelines::PipeOp$train()`](https://mlr3pipelines.mlr-org.com/reference/PipeOp.html#method-train)

------------------------------------------------------------------------

### `PipeOpFcstSplitKey$new()`

Initializes a new instance of this Class.

#### Usage

    PipeOpFcstSplitKey$new(id = "fcst.splitkey", param_vals = list())

#### Arguments

- `id`:

  (`character(1)`)  
  Identifier of resulting object, default `"fcst.splitkey"`.

- `param_vals`:

  (named [`list()`](https://rdrr.io/r/base/list.html))  
  List of hyperparameter settings, overwriting the hyperparameter
  settings that would otherwise be set during construction. Default
  [`list()`](https://rdrr.io/r/base/list.html).

------------------------------------------------------------------------

### `PipeOpFcstSplitKey$clone()`

The objects of this class are cloneable with this method.

#### Usage

    PipeOpFcstSplitKey$clone(deep = FALSE)

#### Arguments

- `deep`:

  Whether to make a deep clone.

## Examples

``` r
library(mlr3pipelines)
library(data.table)
dt = CJ(
  month = seq(as.Date("2024-01-01"), by = "month", length.out = 36L),
  id = factor(c("a", "b"))
)
dt[, value := rnorm(.N, mean = fifelse(id == "a", 10, 20))]
#> Key: <month, id>
#>          month     id     value
#>         <Date> <fctr>     <num>
#>  1: 2024-01-01      a  9.961904
#>  2: 2024-01-01      b 20.425621
#>  3: 2024-02-01      a 10.688823
#>  4: 2024-02-01      b 20.085932
#>  5: 2024-03-01      a  9.291135
#>  6: 2024-03-01      b 19.471334
#>  7: 2024-04-01      a  8.547510
#>  8: 2024-04-01      b 18.102708
#>  9: 2024-05-01      a 10.312787
#> 10: 2024-05-01      b 17.756225
#> 11: 2024-06-01      a 11.927875
#> 12: 2024-06-01      b 20.057612
#> 13: 2024-07-01      a  9.326863
#> 14: 2024-07-01      b 18.799513
#> 15: 2024-08-01      a 10.949284
#> 16: 2024-08-01      b 18.407460
#> 17: 2024-09-01      a 10.158898
#> 18: 2024-09-01      b 19.580902
#> 19: 2024-10-01      a  9.395024
#> 20: 2024-10-01      b 21.783094
#> 21: 2024-11-01      a  9.053356
#> 22: 2024-11-01      b 20.111698
#> 23: 2024-12-01      a  9.847886
#> 24: 2024-12-01      b 19.823769
#> 25: 2025-01-01      a 10.310239
#> 26: 2025-01-01      b 19.006303
#> 27: 2025-02-01      a  9.871747
#> 28: 2025-02-01      b 20.187952
#> 29: 2025-03-01      a 10.394608
#> 30: 2025-03-01      b 18.439223
#> 31: 2025-04-01      a  9.150903
#> 32: 2025-04-01      b 18.168499
#> 33: 2025-05-01      a  9.689874
#> 34: 2025-05-01      b 19.954712
#> 35: 2025-06-01      a  9.683183
#> 36: 2025-06-01      b 20.387573
#> 37: 2025-07-01      a 10.429211
#> 38: 2025-07-01      b 19.948764
#> 39: 2025-08-01      a 11.995937
#> 40: 2025-08-01      b 18.658670
#> 41: 2025-09-01      a 11.843524
#> 42: 2025-09-01      b 20.107697
#> 43: 2025-10-01      a  9.566819
#> 44: 2025-10-01      b 19.234805
#> 45: 2025-11-01      a  7.844250
#> 46: 2025-11-01      b 19.562748
#> 47: 2025-12-01      a 10.672340
#> 48: 2025-12-01      b 20.950788
#> 49: 2026-01-01      a  9.632885
#> 50: 2026-01-01      b 20.496872
#> 51: 2026-02-01      a 10.907353
#> 52: 2026-02-01      b 20.895881
#> 53: 2026-03-01      a  9.605923
#> 54: 2026-03-01      b 19.763374
#> 55: 2026-04-01      a  9.890872
#> 56: 2026-04-01      b 18.574128
#> 57: 2026-05-01      a  8.761035
#> 58: 2026-05-01      b 21.459346
#> 59: 2026-06-01      a 11.581739
#> 60: 2026-06-01      b 19.435241
#> 61: 2026-07-01      a 10.109030
#> 62: 2026-07-01      b 20.757001
#> 63: 2026-08-01      a 10.766307
#> 64: 2026-08-01      b 21.300495
#> 65: 2026-09-01      a  8.055878
#> 66: 2026-09-01      b 20.057003
#> 67: 2026-10-01      a  9.446412
#> 68: 2026-10-01      b 20.238334
#> 69: 2026-11-01      a 11.437982
#> 70: 2026-11-01      b 20.047172
#> 71: 2026-12-01      a  9.793097
#> 72: 2026-12-01      b 18.176379
#>          month     id     value
#>         <Date> <fctr>     <num>
task = as_task_fcst(dt, target = "value", order = "month", key = "id", freq = "month")
graph = po("fcst.splitkey") %>>% lrn("fcst.ets") %>>% po("fcst.unitekey")
flrn = as_learner(graph)$train(task)
forecast(flrn, task, 12L)
#> 
#> ── <PredictionFcst> for 24 observations: ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
#>  key      month row_ids truth response
#>    a 2027-01-01       1    NA 10.02453
#>    a 2027-02-01       2    NA 10.02453
#>    a 2027-03-01       3    NA 10.02453
#>  ---        ---     ---   ---      ---
#>    b 2027-10-01      22    NA 19.72799
#>    b 2027-11-01      23    NA 19.72799
#>    b 2027-12-01      24    NA 19.72799
```
