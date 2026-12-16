# Unite Per-Series Forecasts into One Prediction

Row-binds a
[Multiplicity](https://mlr3pipelines.mlr-org.com/reference/Multiplicity.html)
of per-series
[PredictionFcst](https://mlr3forecast.mlr-org.com/dev/reference/PredictionFcst.md)s
or regression predictions, as created downstream of
[`po("fcst.splitkey")`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_pipeops_fcst.splitkey.md),
into a single
[PredictionFcst](https://mlr3forecast.mlr-org.com/dev/reference/PredictionFcst.md).

The series identity is rebuilt from the multiplicity names in the
prediction's `extra` slot, and its role is stored in `col_roles`. This
keeps `$key`,
[`as.data.table()`](https://rdrr.io/pkg/data.table/man/as.data.table.html),
and
[`autoplot.PredictionFcst()`](https://mlr3forecast.mlr-org.com/dev/reference/autoplot.PredictionFcst.md)
working. Set `key` to the task's key column name to get predictions
column-compatible with global forecasters such as
[RecursiveForecaster](https://mlr3forecast.mlr-org.com/dev/reference/RecursiveForecaster.md),
which attach the original key column.

## Parameters

- `key` :: `character(1)`  
  Name of the rebuilt series-identity column in the prediction's `extra`
  slot. Default `"key"`.

## Super class

[`mlr3pipelines::PipeOp`](https://mlr3pipelines.mlr-org.com/reference/PipeOp.html)
-\> `PipeOpFcstUniteKey`

## Methods

### Public methods

- [`PipeOpFcstUniteKey$new()`](#method-PipeOpFcstUniteKey-initialize)

- [`PipeOpFcstUniteKey$clone()`](#method-PipeOpFcstUniteKey-clone)

Inherited methods

- [`mlr3pipelines::PipeOp$help()`](https://mlr3pipelines.mlr-org.com/reference/PipeOp.html#method-help)
- [`mlr3pipelines::PipeOp$predict()`](https://mlr3pipelines.mlr-org.com/reference/PipeOp.html#method-predict)
- [`mlr3pipelines::PipeOp$print()`](https://mlr3pipelines.mlr-org.com/reference/PipeOp.html#method-print)
- [`mlr3pipelines::PipeOp$train()`](https://mlr3pipelines.mlr-org.com/reference/PipeOp.html#method-train)

------------------------------------------------------------------------

### `PipeOpFcstUniteKey$new()`

Initializes a new instance of this Class.

#### Usage

    PipeOpFcstUniteKey$new(id = "fcst.unitekey", param_vals = list())

#### Arguments

- `id`:

  (`character(1)`)  
  Identifier of resulting object, default `"fcst.unitekey"`.

- `param_vals`:

  (named [`list()`](https://rdrr.io/r/base/list.html))  
  List of hyperparameter settings, overwriting the hyperparameter
  settings that would otherwise be set during construction. Default
  [`list()`](https://rdrr.io/r/base/list.html).

------------------------------------------------------------------------

### `PipeOpFcstUniteKey$clone()`

The objects of this class are cloneable with this method.

#### Usage

    PipeOpFcstUniteKey$clone(deep = FALSE)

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
#>  1: 2024-01-01      a  7.276095
#>  2: 2024-01-01      b 21.641173
#>  3: 2024-02-01      a  8.853595
#>  4: 2024-02-01      b 19.547893
#>  5: 2024-03-01      a  9.904529
#>  6: 2024-03-01      b 20.172211
#>  7: 2024-04-01      a 10.939184
#>  8: 2024-04-01      b 18.823693
#>  9: 2024-05-01      a  8.508470
#> 10: 2024-05-01      b 20.310038
#> 11: 2024-06-01      a  9.622961
#> 12: 2024-06-01      b 19.771789
#> 13: 2024-07-01      a  8.872255
#> 14: 2024-07-01      b 20.947096
#> 15: 2024-08-01      a 11.266049
#> 16: 2024-08-01      b 19.417801
#> 17: 2024-09-01      a  9.076606
#> 18: 2024-09-01      b 21.357688
#> 19: 2024-10-01      a 10.663589
#> 20: 2024-10-01      b 20.879731
#> 21: 2024-11-01      a  8.167590
#> 22: 2024-11-01      b 20.134182
#> 23: 2024-12-01      a 11.025094
#> 24: 2024-12-01      b 20.405866
#> 25: 2025-01-01      a  8.568438
#> 26: 2025-01-01      b 22.373748
#> 27: 2025-02-01      a 10.621234
#> 28: 2025-02-01      b 19.470046
#> 29: 2025-03-01      a  8.936606
#> 30: 2025-03-01      b 19.600348
#> 31: 2025-04-01      a  9.611916
#> 32: 2025-04-01      b 20.419497
#> 33: 2025-05-01      a 10.458964
#> 34: 2025-05-01      b 20.687216
#> 35: 2025-06-01      a  9.786188
#> 36: 2025-06-01      b 20.339528
#> 37: 2025-07-01      a  9.542750
#> 38: 2025-07-01      b 21.197475
#> 39: 2025-08-01      a  7.861504
#> 40: 2025-08-01      b 20.117832
#> 41: 2025-09-01      a  8.933420
#> 42: 2025-09-01      b 21.386817
#> 43: 2025-10-01      a  7.830268
#> 44: 2025-10-01      b 21.280541
#> 45: 2025-11-01      a  9.281925
#> 46: 2025-11-01      b 21.892411
#> 47: 2025-12-01      a 10.770209
#> 48: 2025-12-01      b 19.634834
#> 49: 2026-01-01      a 10.138251
#> 50: 2026-01-01      b 20.785749
#> 51: 2026-02-01      a  8.218624
#> 52: 2026-02-01      b 18.772834
#> 53: 2026-03-01      a  9.540696
#> 54: 2026-03-01      b 20.407581
#> 55: 2026-04-01      a  8.788119
#> 56: 2026-04-01      b 19.199438
#> 57: 2026-05-01      a  9.310355
#> 58: 2026-05-01      b 21.021021
#> 59: 2026-06-01      a 11.153261
#> 60: 2026-06-01      b 19.879510
#> 61: 2026-07-01      a 11.564554
#> 62: 2026-07-01      b 18.419789
#> 63: 2026-08-01      a 11.077237
#> 64: 2026-08-01      b 20.148459
#> 65: 2026-09-01      a  9.529001
#> 66: 2026-09-01      b 19.947565
#> 67: 2026-10-01      a  9.177461
#> 68: 2026-10-01      b 19.290409
#> 69: 2026-11-01      a  9.212307
#> 70: 2026-11-01      b 20.289749
#> 71: 2026-12-01      a 10.128889
#> 72: 2026-12-01      b 20.127709
#>          month     id     value
#>         <Date> <fctr>     <num>
task = as_task_fcst(dt, target = "value", order = "month", key = "id", freq = "month")
graph = po("fcst.splitkey") %>>% lrn("fcst.ets") %>>% po("fcst.unitekey")
flrn = as_learner(graph)$train(task)
forecast(flrn, task, 12L)
#> 
#> ── <PredictionFcst> for 24 observations: ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
#>  key      month row_ids truth  response
#>    a 2027-01-01       1    NA  9.561698
#>    a 2027-02-01       2    NA  9.561698
#>    a 2027-03-01       3    NA  9.561698
#>  ---        ---     ---   ---       ---
#>    b 2027-10-01      22    NA 20.280445
#>    b 2027-11-01      23    NA 20.280445
#>    b 2027-12-01      24    NA 20.280445
```
