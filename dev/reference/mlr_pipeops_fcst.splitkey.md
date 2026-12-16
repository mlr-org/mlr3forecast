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
#>  1: 2024-01-01      a  9.873629
#>  2: 2024-01-01      b 19.664328
#>  3: 2024-02-01      a 10.809600
#>  4: 2024-02-01      b 20.330714
#>  5: 2024-03-01      a 10.044088
#>  6: 2024-03-01      b 20.550176
#>  7: 2024-04-01      a 10.994590
#>  8: 2024-04-01      b 18.418843
#>  9: 2024-05-01      a  8.794472
#> 10: 2024-05-01      b 18.958682
#> 11: 2024-06-01      a  7.885569
#> 12: 2024-06-01      b 19.423596
#> 13: 2024-07-01      a 10.277904
#> 14: 2024-07-01      b 21.555112
#> 15: 2024-08-01      a  8.553466
#> 16: 2024-08-01      b 19.733738
#> 17: 2024-09-01      a 10.672612
#> 18: 2024-09-01      b 20.706357
#> 19: 2024-10-01      a 10.369423
#> 20: 2024-10-01      b 19.398873
#> 21: 2024-11-01      a 12.651589
#> 22: 2024-11-01      b 20.025063
#> 23: 2024-12-01      a  9.544923
#> 24: 2024-12-01      b 18.458190
#> 25: 2025-01-01      a  8.630730
#> 26: 2025-01-01      b 19.492140
#> 27: 2025-02-01      a  9.310838
#> 28: 2025-02-01      b 18.222273
#> 29: 2025-03-01      a 10.176791
#> 30: 2025-03-01      b 21.041223
#> 31: 2025-04-01      a  9.739858
#> 32: 2025-04-01      b 21.808933
#> 33: 2025-05-01      a 10.867382
#> 34: 2025-05-01      b 19.583947
#> 35: 2025-06-01      a 11.583588
#> 36: 2025-06-01      b 19.830842
#> 37: 2025-07-01      a 10.526362
#> 38: 2025-07-01      b 21.250212
#> 39: 2025-08-01      a  9.156291
#> 40: 2025-08-01      b 19.033869
#> 41: 2025-09-01      a 11.312166
#> 42: 2025-09-01      b 21.374838
#> 43: 2025-10-01      a 10.636419
#> 44: 2025-10-01      b 20.271622
#> 45: 2025-11-01      a  8.968066
#> 46: 2025-11-01      b 20.338043
#> 47: 2025-12-01      a  8.460960
#> 48: 2025-12-01      b 20.802306
#> 49: 2026-01-01      a 11.000451
#> 50: 2026-01-01      b 20.758766
#> 51: 2026-02-01      a  8.468540
#> 52: 2026-02-01      b 19.373943
#> 53: 2026-03-01      a  8.281308
#> 54: 2026-03-01      b 18.625009
#> 55: 2026-04-01      a  8.339555
#> 56: 2026-04-01      b 20.233427
#> 57: 2026-05-01      a 10.439698
#> 58: 2026-05-01      b 20.285362
#> 59: 2026-06-01      a 10.429278
#> 60: 2026-06-01      b 18.218281
#> 61: 2026-07-01      a  7.607247
#> 62: 2026-07-01      b 20.599862
#> 63: 2026-08-01      a 11.119392
#> 64: 2026-08-01      b 20.839292
#> 65: 2026-09-01      a 11.744712
#> 66: 2026-09-01      b 21.088644
#> 67: 2026-10-01      a 12.633831
#> 68: 2026-10-01      b 19.809756
#> 69: 2026-11-01      a 12.160899
#> 70: 2026-11-01      b 19.066177
#> 71: 2026-12-01      a 11.019445
#> 72: 2026-12-01      b 21.341287
#>          month     id     value
#>         <Date> <fctr>     <num>
task = as_task_fcst(dt, target = "value", order = "month", key = "id", freq = "month")
graph = po("fcst.splitkey") %>>% lrn("fcst.ets") %>>% po("fcst.unitekey")
flrn = as_learner(graph)$train(task)
forecast(flrn, task, 12L)
#> 
#> ── <PredictionFcst> for 24 observations: ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
#>  key      month row_ids truth response
#>    a 2027-01-01       1    NA 10.08587
#>    a 2027-02-01       2    NA 10.08587
#>    a 2027-03-01       3    NA 10.08587
#>  ---        ---     ---   ---      ---
#>    b 2027-10-01      22    NA 20.01445
#>    b 2027-11-01      23    NA 20.01445
#>    b 2027-12-01      24    NA 20.01445
```
