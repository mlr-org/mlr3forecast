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
#>  1: 2024-01-01      a  9.771519
#>  2: 2024-01-01      b 19.605684
#>  3: 2024-02-01      a  9.715130
#>  4: 2024-02-01      b 19.659069
#>  5: 2024-03-01      a 11.497485
#>  6: 2024-03-01      b 19.440919
#>  7: 2024-04-01      a  8.176569
#>  8: 2024-04-01      b 20.693607
#>  9: 2024-05-01      a 10.687109
#> 10: 2024-05-01      b 19.754633
#> 11: 2024-06-01      a  9.851025
#> 12: 2024-06-01      b 19.759212
#> 13: 2024-07-01      a 10.105663
#> 14: 2024-07-01      b 20.551328
#> 15: 2024-08-01      a 10.268998
#> 16: 2024-08-01      b 21.637232
#> 17: 2024-09-01      a 10.467339
#> 18: 2024-09-01      b 21.912693
#> 19: 2024-10-01      a  9.895881
#> 20: 2024-10-01      b 20.737261
#> 21: 2024-11-01      a  8.770978
#> 22: 2024-11-01      b 19.901660
#> 23: 2024-12-01      a  7.886753
#> 24: 2024-12-01      b 19.581132
#> 25: 2025-01-01      a 10.669545
#> 26: 2025-01-01      b 20.814516
#> 27: 2025-02-01      a 10.154604
#> 28: 2025-02-01      b 19.570689
#> 29: 2025-03-01      a  8.526288
#> 30: 2025-03-01      b 19.583691
#> 31: 2025-04-01      a 10.953268
#> 32: 2025-04-01      b 20.296401
#> 33: 2025-05-01      a  9.061604
#> 34: 2025-05-01      b 19.612401
#> 35: 2025-06-01      a  9.876024
#> 36: 2025-06-01      b 20.372249
#> 37: 2025-07-01      a  8.930142
#> 38: 2025-07-01      b 20.281140
#> 39: 2025-08-01      a 10.050022
#> 40: 2025-08-01      b 20.205417
#> 41: 2025-09-01      a  8.028357
#> 42: 2025-09-01      b 18.661687
#> 43: 2025-10-01      a  9.218245
#> 44: 2025-10-01      b 19.558546
#> 45: 2025-11-01      a 11.841953
#> 46: 2025-11-01      b 19.858522
#> 47: 2025-12-01      a 10.329860
#> 48: 2025-12-01      b 21.928102
#> 49: 2026-01-01      a 10.979990
#> 50: 2026-01-01      b 20.295249
#> 51: 2026-02-01      a 10.625214
#> 52: 2026-02-01      b 17.312393
#> 53: 2026-03-01      a 10.550425
#> 54: 2026-03-01      b 19.177547
#> 55: 2026-04-01      a 11.035582
#> 56: 2026-04-01      b 21.504740
#> 57: 2026-05-01      a  9.750768
#> 58: 2026-05-01      b 21.594661
#> 59: 2026-06-01      a 10.373963
#> 60: 2026-06-01      b 20.480902
#> 61: 2026-07-01      a  9.675434
#> 62: 2026-07-01      b 20.359002
#> 63: 2026-08-01      a  7.716412
#> 64: 2026-08-01      b 21.580693
#> 65: 2026-09-01      a 10.457901
#> 66: 2026-09-01      b 21.108459
#> 67: 2026-10-01      a 11.083989
#> 68: 2026-10-01      b 21.524754
#> 69: 2026-11-01      a  9.563479
#> 70: 2026-11-01      b 19.796810
#> 71: 2026-12-01      a 11.223273
#> 72: 2026-12-01      b 18.472935
#>          month     id     value
#>         <Date> <fctr>     <num>
task = as_task_fcst(dt, target = "value", order = "month", key = "id", freq = "month")
graph = po("fcst.splitkey") %>>% lrn("fcst.ets") %>>% po("fcst.unitekey")
flrn = as_learner(graph)$train(task)
forecast(flrn, task, 12L)
#> 
#> ── <PredictionFcst> for 24 observations: ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
#>  key      month row_ids truth response
#>    a 2027-01-01       1    NA  9.93820
#>    a 2027-02-01       2    NA  9.93820
#>    a 2027-03-01       3    NA  9.93820
#>  ---        ---     ---   ---      ---
#>    b 2027-10-01      22    NA 20.19963
#>    b 2027-11-01      23    NA 20.19963
#>    b 2027-12-01      24    NA 20.19963
```
