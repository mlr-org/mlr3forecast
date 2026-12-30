# Forecast Learner

This learner specializes
[mlr3::LearnerRegr](https://mlr3.mlr-org.com/reference/LearnerRegr.html)
for forecasting problems:

- `task_type` is set to `"fcst"`.

- Creates
  [mlr3::Prediction](https://mlr3.mlr-org.com/reference/Prediction.html)s
  of class
  [PredictionFcst](https://mlr3forecast.mlr-org.com/dev/reference/PredictionFcst.md).

- Possible values for `predict_types` are:

  - `"response"`: Predicts a numeric response for each observation in
    the test set.

  - `"se"`: Predicts the standard error for each value of response for
    each observation in the test set.

  - `"distr"`: Probability distribution as `VectorDistribution` object
    (requires package `distr6`, available via repository
    <https://raphaels1.r-universe.dev>).

  - `"quantiles"`: Predicts quantile estimates for each observation in
    the test set. Set `$quantiles` to specify the quantiles to predict
    and `$quantile_response` to specify the response quantile. See the
    [mlr3book](https://mlr3book.mlr-org.com/chapters/chapter13/beyond_regression_and_classification.html)
    on quantile regression for more details.

Predefined learners can be found in the
[dictionary](https://mlr3misc.mlr-org.com/reference/Dictionary.html)
[mlr3::mlr_learners](https://mlr3.mlr-org.com/reference/mlr_learners.html).

## Seasonal period

The seasonal period is not stored in the task. It is set by the `period`
hyperparameter, in observations per cycle. Either a number of at least 1
such as `12`, where 1 means no seasonality, or a cycle name resolved
against the task's `freq` such as `"year"` or `"week"`. A cycle shorter
than one step, e.g. `"week"` for monthly data, is an error. The cycle
names a calendar `freq` implies and the periods they resolve to are:

|             |          |         |          |          |
|-------------|----------|---------|----------|----------|
| `freq`      | `"hour"` | `"day"` | `"week"` | `"year"` |
| `"min"`     | 60       | 1440    | 10080    | 525960   |
| `"hour"`    |          | 24      | 168      | 8766     |
| `"day"`     |          |         | 7        | 365.25   |
| `"week"`    |          |         |          | 52.18    |
| `"month"`   |          |         |          | 12       |
| `"quarter"` |          |         |          | 4        |

A multiple of a unit divides the period, e.g. `"30 min"` resolves
`"day"` to `48`. If `period` is `NULL` (default), it is the day for
sub-daily data (the hour below a minute), the week for daily data, and
the year for longer steps, skipping a cycle of fewer than four
observations for the next longer one. This gives e.g. `12` for monthly,
`4` for quarterly, `7` for daily, `24` for hourly, and `48` for
half-hourly data. The default is rounded to a whole number, as most
seasonal models require one, e.g. `52` for weekly data. Set
`period = "year"` for the exact `52.18`, e.g. for
[PipeOpFcstFourier](https://mlr3forecast.mlr-org.com/dev/reference/mlr_pipeops_fcst.fourier.md)
or `fcst.tbats`. Without a calendar `freq`, the default is `1`, i.e. no
seasonality.

Daily data without weekends has five observations per week, so the
default of `7` does not fit, and
[`forecast()`](https://generics.r-lib.org/reference/forecast.html) fails
because the missing days are gaps. Use an integer order column with
`period = 5` instead.

## See also

- Chapter in the [mlr3book](https://mlr3book.mlr-org.com/):
  <https://mlr3book.mlr-org.com/chapters/chapter2/data_and_basic_modeling.html#sec-learners>

- Package
  [mlr3learners](https://CRAN.R-project.org/package=mlr3learners) for a
  solid collection of essential learners.

- Package
  [mlr3extralearners](https://github.com/mlr-org/mlr3extralearners) for
  more learners.

- [Dictionary](https://mlr3misc.mlr-org.com/reference/Dictionary.html)
  of [Learners](https://mlr3.mlr-org.com/reference/Learner.html):
  [mlr3::mlr_learners](https://mlr3.mlr-org.com/reference/mlr_learners.html)

- `as.data.table(mlr_learners)` for a table of available
  [Learners](https://mlr3.mlr-org.com/reference/Learner.html) in the
  running session (depending on the loaded packages).

- [mlr3pipelines](https://CRAN.R-project.org/package=mlr3pipelines) to
  combine learners with pre- and postprocessing steps.

- Package [mlr3viz](https://CRAN.R-project.org/package=mlr3viz) for some
  generic visualizations.

- Extension packages for additional task types:

  - [mlr3proba](https://CRAN.R-project.org/package=mlr3proba) for
    probabilistic supervised regression and survival analysis.

  - [mlr3cluster](https://CRAN.R-project.org/package=mlr3cluster) for
    unsupervised clustering.

- [mlr3tuning](https://CRAN.R-project.org/package=mlr3tuning) for tuning
  of hyperparameters,
  [mlr3tuningspaces](https://CRAN.R-project.org/package=mlr3tuningspaces)
  for established default tuning spaces.

Other Learner:
[`mlr_learners_fcst.adam`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.adam.md),
[`mlr_learners_fcst.ar`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.ar.md),
[`mlr_learners_fcst.arfima`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.arfima.md),
[`mlr_learners_fcst.arima`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.arima.md),
[`mlr_learners_fcst.auto_adam`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.auto_adam.md),
[`mlr_learners_fcst.auto_arima`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.auto_arima.md),
[`mlr_learners_fcst.auto_ces`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.auto_ces.md),
[`mlr_learners_fcst.auto_gum`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.auto_gum.md),
[`mlr_learners_fcst.auto_msarima`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.auto_msarima.md),
[`mlr_learners_fcst.auto_ssarima`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.auto_ssarima.md),
[`mlr_learners_fcst.bagged`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.bagged.md),
[`mlr_learners_fcst.bats`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.bats.md),
[`mlr_learners_fcst.ces`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.ces.md),
[`mlr_learners_fcst.croston`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.croston.md),
[`mlr_learners_fcst.dotm`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.dotm.md),
[`mlr_learners_fcst.dstm`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.dstm.md),
[`mlr_learners_fcst.elm`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.elm.md),
[`mlr_learners_fcst.es`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.es.md),
[`mlr_learners_fcst.esn`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.esn.md),
[`mlr_learners_fcst.ets`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.ets.md),
[`mlr_learners_fcst.gum`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.gum.md),
[`mlr_learners_fcst.holt_winters`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.holt_winters.md),
[`mlr_learners_fcst.mapa`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.mapa.md),
[`mlr_learners_fcst.mean`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.mean.md),
[`mlr_learners_fcst.mlp`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.mlp.md),
[`mlr_learners_fcst.msarima`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.msarima.md),
[`mlr_learners_fcst.nnetar`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.nnetar.md),
[`mlr_learners_fcst.otm`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.otm.md),
[`mlr_learners_fcst.prophet`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.prophet.md),
[`mlr_learners_fcst.pts`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.pts.md),
[`mlr_learners_fcst.random_walk`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.random_walk.md),
[`mlr_learners_fcst.rlgt`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.rlgt.md),
[`mlr_learners_fcst.sma`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.sma.md),
[`mlr_learners_fcst.snaive`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.snaive.md),
[`mlr_learners_fcst.sparma`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.sparma.md),
[`mlr_learners_fcst.spline`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.spline.md),
[`mlr_learners_fcst.ssarima`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.ssarima.md),
[`mlr_learners_fcst.stheta`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.stheta.md),
[`mlr_learners_fcst.stlm`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.stlm.md),
[`mlr_learners_fcst.stm`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.stm.md),
[`mlr_learners_fcst.struct_ts`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.struct_ts.md),
[`mlr_learners_fcst.tbats`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.tbats.md),
[`mlr_learners_fcst.theta`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.theta.md),
[`mlr_learners_fcst.tscount`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.tscount.md),
[`mlr_learners_fcst.tslm`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_learners_fcst.tslm.md)

## Super classes

[`mlr3::Learner`](https://mlr3.mlr-org.com/reference/Learner.html) -\>
[`mlr3::LearnerRegr`](https://mlr3.mlr-org.com/reference/LearnerRegr.html)
-\> `LearnerFcst`

## Active bindings

- `native_model`:

  (any)  
  The fitted model.

## Methods

### Public methods

- [`LearnerFcst$new()`](#method-LearnerFcst-initialize)

- [`LearnerFcst$predict_newdata_fast()`](#method-LearnerFcst-predict_newdata_fast)

- [`LearnerFcst$clone()`](#method-LearnerFcst-clone)

Inherited methods

- [`mlr3::Learner$base_learner()`](https://mlr3.mlr-org.com/reference/Learner.html#method-base_learner)
- [`mlr3::Learner$configure()`](https://mlr3.mlr-org.com/reference/Learner.html#method-configure)
- [`mlr3::Learner$encapsulate()`](https://mlr3.mlr-org.com/reference/Learner.html#method-encapsulate)
- [`mlr3::Learner$format()`](https://mlr3.mlr-org.com/reference/Learner.html#method-format)
- [`mlr3::Learner$help()`](https://mlr3.mlr-org.com/reference/Learner.html#method-help)
- [`mlr3::Learner$predict()`](https://mlr3.mlr-org.com/reference/Learner.html#method-predict)
- [`mlr3::Learner$predict_newdata()`](https://mlr3.mlr-org.com/reference/Learner.html#method-predict_newdata)
- [`mlr3::Learner$print()`](https://mlr3.mlr-org.com/reference/Learner.html#method-print)
- [`mlr3::Learner$reset()`](https://mlr3.mlr-org.com/reference/Learner.html#method-reset)
- [`mlr3::Learner$selected_features()`](https://mlr3.mlr-org.com/reference/Learner.html#method-selected_features)
- [`mlr3::Learner$train()`](https://mlr3.mlr-org.com/reference/Learner.html#method-train)

------------------------------------------------------------------------

### `LearnerFcst$new()`

Creates a new instance of this
[R6](https://r6.r-lib.org/reference/R6Class.html) class.

#### Usage

    LearnerFcst$new(
      id,
      param_set = ps(),
      predict_types = "response",
      feature_types = character(),
      properties = character(),
      packages = character(),
      label = NA_character_,
      man = NA_character_
    )

#### Arguments

- `id`:

  (`character(1)`)  
  Identifier for the new instance.

- `param_set`:

  ([paradox::ParamSet](https://paradox.mlr-org.com/reference/ParamSet.html))  
  Set of hyperparameters.

- `predict_types`:

  ([`character()`](https://rdrr.io/r/base/character.html))  
  Supported predict types. Must be a subset of
  [`mlr_reflections$learner_predict_types`](https://mlr3.mlr-org.com/reference/mlr_reflections.html).

- `feature_types`:

  ([`character()`](https://rdrr.io/r/base/character.html))  
  Feature types the learner operates on. Must be a subset of
  [`mlr_reflections$task_feature_types`](https://mlr3.mlr-org.com/reference/mlr_reflections.html).

- `properties`:

  ([`character()`](https://rdrr.io/r/base/character.html))  
  Set of properties of the
  [mlr3::Learner](https://mlr3.mlr-org.com/reference/Learner.html). Must
  be a subset of
  [`mlr_reflections$learner_properties`](https://mlr3.mlr-org.com/reference/mlr_reflections.html).
  The following properties are currently standardized and understood by
  learners in [mlr3](https://CRAN.R-project.org/package=mlr3):

  - `"missings"`: The learner can handle missing values in the data.

  - `"weights"`: The learner supports observation weights.

  - `"offset"`: The learner can incorporate offset values to adjust
    predictions.

  - `"importance"`: The learner supports extraction of importance
    scores, i.e. comes with an `$importance()` extractor function (see
    section on optional extractors in
    [mlr3::Learner](https://mlr3.mlr-org.com/reference/Learner.html)).

  - `"selected_features"`: The learner supports extraction of the set of
    selected features, i.e. comes with a `$selected_features()`
    extractor function (see section on optional extractors in
    [mlr3::Learner](https://mlr3.mlr-org.com/reference/Learner.html)).

  - `"oob_error"`: The learner supports extraction of estimated out of
    bag error, i.e. comes with a `oob_error()` extractor function (see
    section on optional extractors in
    [mlr3::Learner](https://mlr3.mlr-org.com/reference/Learner.html)).

  - `"validation"`: The learner can use a validation task during
    training.

  - `"internal_tuning"`: The learner is able to internally optimize
    hyperparameters (those are also tagged with `"internal_tuning"`).

  - `"marshal"`: To save learners with this property, you need to call
    `$marshal()` first. If a learner is in a marshaled state, you call
    first need to call `$unmarshal()` to use its model, e.g. for
    prediction.

  - `"hotstart_forward"`: The learner supports to hotstart a model
    forward.

  - `"hotstart_backward"`: The learner supports hotstarting a model
    backward.

  - `"featureless"`: The learner does not use features.

- `packages`:

  ([`character()`](https://rdrr.io/r/base/character.html))  
  Set of required packages. A warning is signaled by the constructor if
  at least one of the packages is not installed, but loaded (not
  attached) later on-demand via
  [`requireNamespace()`](https://rdrr.io/r/base/ns-load.html).

- `label`:

  (`character(1)`)  
  Label for the new instance.

- `man`:

  (`character(1)`)  
  String in the format `[pkg]::[topic]` pointing to a manual page for
  this object. The referenced help package can be opened via method
  `$help()`.

------------------------------------------------------------------------

### `LearnerFcst$predict_newdata_fast()`

Not supported, the inherited
[mlr3::LearnerRegr](https://mlr3.mlr-org.com/reference/LearnerRegr.html)
method does not provide the time index a forecast needs. Use
`$predict_newdata()` or
[`forecast()`](https://generics.r-lib.org/reference/forecast.html)
instead.

#### Usage

    LearnerFcst$predict_newdata_fast(newdata, task = NULL)

#### Arguments

- `newdata`:

  (ignored).

- `task`:

  (ignored).

------------------------------------------------------------------------

### `LearnerFcst$clone()`

The objects of this class are cloneable with this method.

#### Usage

    LearnerFcst$clone(deep = FALSE)

#### Arguments

- `deep`:

  Whether to make a deep clone.

## Examples

``` r
# get all forecast learners from mlr_learners:
lrns = mlr_learners$mget(mlr_learners$keys("^fcst"))
names(lrns)
#>  [1] "fcst.adam"         "fcst.ar"           "fcst.arfima"      
#>  [4] "fcst.arima"        "fcst.auto_adam"    "fcst.auto_arima"  
#>  [7] "fcst.auto_ces"     "fcst.auto_gum"     "fcst.auto_msarima"
#> [10] "fcst.auto_ssarima" "fcst.bagged"       "fcst.bats"        
#> [13] "fcst.ces"          "fcst.croston"      "fcst.dotm"        
#> [16] "fcst.dstm"         "fcst.elm"          "fcst.es"          
#> [19] "fcst.esn"          "fcst.ets"          "fcst.gum"         
#> [22] "fcst.holt_winters" "fcst.mapa"         "fcst.mean"        
#> [25] "fcst.mlp"          "fcst.msarima"      "fcst.nnetar"      
#> [28] "fcst.otm"          "fcst.prophet"      "fcst.pts"         
#> [31] "fcst.random_walk"  "fcst.rlgt"         "fcst.sma"         
#> [34] "fcst.snaive"       "fcst.sparma"       "fcst.spline"      
#> [37] "fcst.ssarima"      "fcst.stheta"       "fcst.stlm"        
#> [40] "fcst.stm"          "fcst.struct_ts"    "fcst.tbats"       
#> [43] "fcst.theta"        "fcst.tscount"      "fcst.tslm"        

# get a specific learner from mlr_learners:
mlr_learners$get("fcst.ets")
#> 
#> ── <LearnerFcstEts> (fcst.ets): ETS ────────────────────────────────────────────
#> • Model: -
#> • Parameters: list()
#> • Packages: mlr3, mlr3forecast, and forecast
#> • Predict Types: [response] and quantiles
#> • Feature Types: logical, integer, numeric, character, factor, ordered,
#> POSIXct, and Date
#> • Encapsulation: none (fallback: -)
#> • Properties: featureless and missings
#> • Other settings: use_weights = 'error', predict_raw = 'FALSE'
lrn("fcst.auto_arima")
#> 
#> ── <LearnerFcstAutoArima> (fcst.auto_arima): Auto ARIMA ────────────────────────
#> • Model: -
#> • Parameters: list()
#> • Packages: mlr3, mlr3forecast, and forecast
#> • Predict Types: [response] and quantiles
#> • Feature Types: logical, integer, and numeric
#> • Encapsulation: none (fallback: -)
#> • Properties: exogenous, featureless, and missings
#> • Other settings: use_weights = 'error', predict_raw = 'FALSE'
```
