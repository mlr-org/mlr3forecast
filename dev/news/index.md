# Changelog

## mlr3forecast (development version)

- BREAKING CHANGE: The `smooth` learners no longer offer the multistep
  losses `MSEh`, `TMSE`, `GTMSE`, `MSCE`, and `GPL` or the `holdout`
  parameter, which all need a forecast horizon at training time and
  failed with the learners’ horizon of 0. `fcst.sparma` also drops the
  `LASSO` and `RIDGE` losses, which
  [`smooth::sparma()`](https://rdrr.io/pkg/smooth/man/sparma.html) does
  not implement.
- BREAKING CHANGE: Several exported R6 classes were renamed to match
  their dictionary keys, which are unchanged, e.g. `msr("fcst.mase")`
  still works. The measure classes now start with `MeasureFcst`,
  e.g. `MeasureFcstMASE` instead of `MeasureMASE`.
  `PipeOpTargetTrafoBoxCox`, `PipeOpTargetTrafoDifference`, and
  `PipeOpTargetTrafoScale` are now `PipeOpFcstTargetBoxCox`,
  `PipeOpFcstTargetDiff`, and `PipeOpFcstTargetScale`, and
  `LearnerFcstBaggedModel` is now `LearnerFcstBagged`.
- BREAKING CHANGE: `freq` is now only the step of the time index, a
  calendar string such as `"month"` for a `Date` or `POSIXct` order
  column, a number for a numeric or integer one, or `NULL` to infer it.
  A numeric `freq` used to set the seasonal period and now errors on a
  `Date` or `POSIXct` order column, set the new `period` hyperparameter
  instead.
- BREAKING CHANGE: `as.ts.TaskFcst()` takes `period` instead of `freq`.
  [`as_task_fcst()`](https://mlr3forecast.mlr-org.com/dev/reference/as_task_fcst.md)
  gives a `ts` without a calendar step, e.g. of frequency 7 or 260, an
  integer `index` column as order instead of made-up timestamps, and
  warns that its frequency is not kept.
- BREAKING CHANGE: `DirectForecaster` and
  [`direct_forecaster()`](https://mlr3forecast.mlr-org.com/dev/reference/direct_forecaster.md)
  now take lag and rolling features from the graph like
  `RecursiveForecaster`, so the same graph works with both forecasters
  and `po("fcst.rolling")` can be used with the direct strategy. The
  model for horizon `h` shifts these features `h - 1` steps into the
  past via `$shift()`. `lags` is now optional and adds `po("fcst.lags")`
  in front of the learner, so its tunable parameter is `fcst.lags.lags`
  instead of `lags`. A graph without lag or rolling features now gives a
  warning instead of an error for missing `lags`.
- BREAKING CHANGE: `DirectForecaster` and `RecursiveForecaster` now
  default to the id of the wrapped learner with the suffix `.direct` or
  `.recursive`, instead of reusing the id of the wrapped learner or
  graph, so a forecaster and the learner it wraps no longer share an id
  in benchmarks.
- BREAKING CHANGE:
  [`download_zenodo_record()`](https://mlr3forecast.mlr-org.com/dev/reference/download_zenodo_record.md)
  no longer defaults to the M3 yearly dataset. Both `record_id` and
  `dataset_name` must be supplied.
- BREAKING CHANGE:
  [`as_task_fcst()`](https://mlr3forecast.mlr-org.com/dev/reference/as_task_fcst.md)
  and `TaskFcst$new()` infer `freq` on construction if it is not given,
  so `task$freq` is never `NULL` and the default seasonal `period` no
  longer depends on whether `freq` was set. If the step cannot be
  inferred, i.e. for series with different steps, an irregular order
  column, or a `Date` or `POSIXct` order column without a series of two
  observations, construction errors and asks for `freq`. The step no
  longer changes when rows are filtered, e.g. a task filtered to a
  single row no longer forecasts daily dates. A numeric or integer order
  column always gets a step, the greatest common divisor of the gaps for
  whole numbers and `1` for single observations, and series with
  different steps are an error.
- BREAKING CHANGE:
  [`partition()`](https://mlr3.mlr-org.com/reference/partition.html) on
  a forecast task now orders a three-way split chronologically as
  training, validation, and test set, so the test set is the most recent
  data and follows the rows used for fitting and validation. Previously,
  the validation set came after the test set, so a `RecursiveForecaster`
  with this predefined validation set failed to predict the test set.
- BREAKING CHANGE: `po("fcst.targetboxcox")`, `po("fcst.targetdiff")`,
  and `po("fcst.targetscale")` now take and return a `TaskFcst` instead
  of any `TaskRegr`, so a `GraphLearner` built around them with
  `ppl("targettrafo")` is a forecast learner and can be benchmarked
  against the classical forecast learners. In turn, it can no longer
  share a
  [`benchmark()`](https://mlr3.mlr-org.com/reference/benchmark.html)
  call with plain regression learners or graphs, unless these are
  created with `GraphLearner$new(graph, task_type = "fcst")`.
- feat: The `smooth` learners gained the `"gradient"` level of
  `initial`, and `fcst.adam`, `fcst.auto_adam` and `fcst.es` gained the
  `smoother` parameter. This raises the required `smooth` version to
  4.5.2.
- feat: The forecast learners that fit on a `ts`,
  `po("fcst.targetboxcox")`, and `po("fcst.tsfeats")` gained a `period`
  hyperparameter that defaults to the seasonal period implied by the
  task’s `freq`.
- feat: `period` hyperparameters accept a cycle name resolved against
  `freq`, e.g. `period = "year"` on hourly data means `8766`, and reject
  unknown names and values below 1, as a period of 1 means no
  seasonality. This includes a cycle shorter than one step,
  e.g. `period = "week"` on monthly data.
- feat: [`as_task()`](https://mlr3.mlr-org.com/reference/as_task.html)
  now converts objects returned by
  [`read_tsf()`](https://mlr3forecast.mlr-org.com/dev/reference/read_tsf.md)
  to forecast tasks.
- feat: `TaskFcst$freq` can be set, checked against the order column, or
  set to `NULL` to infer it, and it is resolved again when the order or
  key columns change instead of keeping the step of the old columns. A
  calendar step is stored as `"<n> <unit>"` in the largest unit that
  fits, e.g. `"1 month"` for `freq = "month"` and `"1 quarter"` for
  `freq = "3 months"`, so equal steps compare equal.
- feat:
  [`as_task_fcst()`](https://mlr3forecast.mlr-org.com/dev/reference/as_task_fcst.md)
  and `TaskFcst$new()` check a given `freq` against the order column and
  error if an observation is off its grid, if it is finer than the
  spacing of the data (e.g. `"day"` on monthly data), or if it is
  sub-daily or a DST step on a `Date` column.
- feat:
  [`as_task_fcst()`](https://mlr3forecast.mlr-org.com/dev/reference/as_task_fcst.md)
  derives `freq` from a tsibble’s `yearweek`, `yearmonth`, or
  `yearquarter` index.
- feat:
  [`default_fallback()`](https://mlr3.mlr-org.com/reference/default_fallback.html)
  support for both forecasters, enabling `resample(encapsulate =)`
  without an explicit fallback.
- feat: `DirectForecaster` and
  [`direct_forecaster()`](https://mlr3forecast.mlr-org.com/dev/reference/direct_forecaster.md)
  gained the `clone_graph` argument, matching `RecursiveForecaster`.
- feat: `DirectForecaster` and `RecursiveForecaster` gained a read-only
  `$graph_model` field that exposes their wrapped graph or trained
  graphs.
- feat: `DirectForecaster` and `RecursiveForecaster` gained `$quantiles`
  and `$quantile_response` fields that configure every compatible
  learner in the wrapped graph.
- feat: `DirectForecaster` gained a read-only `$graph` field, and its
  `$base_learner()` now returns the base learner of the wrapped graph
  like for `RecursiveForecaster`, instead of the forecaster itself.
- feat:
  [`download_monash_dataset()`](https://mlr3forecast.mlr-org.com/dev/reference/download_monash_dataset.md)
  downloads Monash Forecasting Repository datasets by dataset ID from
  pinned Zenodo records and sets the `"horizon"` attribute from the
  Monash benchmark horizons for datasets whose tsf file lacks a
  `@horizon` line.
- feat:
  [`download_monash_dataset()`](https://mlr3forecast.mlr-org.com/dev/reference/download_monash_dataset.md)
  and `tsk("monash")` cache downloaded files if the new option
  `mlr3forecast.cache` is set to `TRUE` or a directory.
- feat: `fcst.auto_adam` gained the `constant`, `loss`, and `lambda`
  parameters, which are passed on to
  [`smooth::auto.adam()`](https://rdrr.io/pkg/smooth/man/adam.html).
- feat: `fcst.croston` gained the `opt_alpha`, `opt_crit`, and `init`
  parameters, and `alpha` accepts separate values for demand and
  intervals. This requires `forecast` 9.1.0.
- feat: New learners `fcst.dotm`, `fcst.dstm`, `fcst.otm`,
  `fcst.stheta`, and `fcst.stm` wrap the theta methods from
  `forecTheta`.
- feat: `fcst.elm` and `fcst.mlp` now use numeric, integer, and logical
  task features as exogenous regressors and gained the `xreg.lags` and
  `xreg.keep` parameters.
- feat: `fcst.elm` and `fcst.mlp` now accept several seasonal periods in
  `m`, e.g. `m = c(24, 168)`.
- feat: `fcst.es` and `fcst.msarima` gained the `LASSO` and `RIDGE`
  losses together with their penalty weight `lambda`.
- feat: New `po("fcst.targetscale")` centers and scales the target with
  each series’ own mean and standard deviation, or median and median
  absolute deviation with `robust = TRUE`, so global forecasters can
  learn across series on different scales. Response, standard error, and
  quantile predictions are inverted back to the original scale.
- feat: New learner `fcst.esn` wraps
  [`echos::train_esn()`](https://ahaeusser.github.io/echos/reference/train_esn.html)
  for echo state network forecasts with response and quantile
  prediction.
- feat: New learner `fcst.mapa` wraps the Multiple Aggregation
  Prediction Algorithm (MAPA) from `MAPA` with response and quantile
  prediction and exogenous regressors.
- feat: `fcst.mlp` gained the `backend` parameter to train the network
  with `torch` instead of `neuralnet`. This raises the required `nnfor`
  version to 0.10.0.
- feat: `fcst.mlp` gained the `act.fct`, `algorithm`, `learningrate`,
  `stepmax`, and `threshold` parameters, which are passed on to the
  backend, and `hd` accepts a function that defines a custom `torch`
  architecture.
- feat: `fcst.nnetar` gained the `decay`, `maxit`, `rang`, `skip`,
  `MaxNWts`, `abstol`, and `reltol` parameters, which are passed on to
  [`nnet::nnet()`](https://rdrr.io/pkg/nnet/man/nnet.html).
- feat: New learner `fcst.pts` wraps
  [`muse::pts()`](https://rdrr.io/pkg/muse/man/pts.html) for Power /
  Trend / Seasonal (PTS) structural state-space models with response and
  quantile prediction and exogenous regressors.
- feat: New learner `fcst.snaive` provides the seasonal naive forecast
  with the seasonal period taken from the `period` hyperparameter, which
  defaults to the period implied by the task’s `freq`.
- feat: `fcst.theta` gained the `type` parameter to choose between
  multiplicative and additive seasonal decomposition.
- feat:
  [`list_monash_datasets()`](https://mlr3forecast.mlr-org.com/dev/reference/list_monash_datasets.md)
  lists the Monash Forecasting Repository datasets available to
  [`download_monash_dataset()`](https://mlr3forecast.mlr-org.com/dev/reference/download_monash_dataset.md)
  and `tsk("monash")`, including their download sizes.
- feat: `po("fcst.lags")` and `po("fcst.rolling")` gained a `$shift(k)`
  method, which moves their features `k` steps further into the past,
  and a read-only `$lookback` field, the number of past observations
  their features need.
- feat: `RecursiveForecaster` is now a `GraphLearner` and exposes its
  fields and methods, e.g. `$graph`, `$pipeops`, and `$base_learner()`.
- feat: `tgen("arima")` simulates ARIMA series into a forecast task.
- feat: `tsk("monash", dataset = ...)` creates a forecast task from a
  Monash Forecasting Repository dataset.
- fix: Compatibility with new `Rcatch22` version 1.0.0, which renames
  ten catch22 features and changes most feature values, so
  `po("fcst.catch22")` returns different column names and values with
  it.
- fix: `as.ts.TaskFcst()` now keeps the calendar start of yearly,
  quarterly, and monthly tasks with a yearly seasonal period,
  e.g. January 1949 for `tsk("airpassengers")`. Previously, the series
  always started at time 1.
- fix:
  [`as_task_fcst()`](https://mlr3forecast.mlr-org.com/dev/reference/as_task_fcst.md)
  and `TaskFcst$new()` now infer a month-end series as monthly (likewise
  quarterly and yearly) and daily local clock times in a time zone with
  daylight saving time as `"1 DSTday"`, instead of leaving `freq` unset.
  [`generate_newdata()`](https://mlr3forecast.mlr-org.com/dev/reference/generate_newdata.md),
  [`forecast()`](https://generics.r-lib.org/reference/forecast.html),
  and the forecasters keep a month-end series on month ends, e.g. April
  30 is followed by May 31 instead of May 30.
- fix: The default seasonal `period` is now rounded to a whole number,
  e.g. `52` instead of `52.18` for a weekly `freq`, so that `fcst.stlm`,
  `fcst.theta`, and other learners requiring an integer period no longer
  drop the seasonality. Set `period = "year"` to keep the exact cycle.
- fix: A daily `freq` now derives a seasonal period of `7` (the weekly
  cycle) instead of the non-integer `365.25`, which blocked seasonal
  models and made scaled measures return `NaN`. Pass `period` explicitly
  to keep the annual cycle. Scores and fitted models change for daily
  tasks.
- fix: The “no model stored” error is now a learner error instead of an
  input error.
- fix: Forecast learners now raise an input error in
  `$predict_newdata_fast()` pointing to `$predict_newdata()` and
  [`forecast()`](https://generics.r-lib.org/reference/forecast.html),
  instead of failing inside `$predict()` with an unrelated error, as the
  inherited regression method does not pass the time index on.
- fix: Forecast learners now match in-sample rows to their fitted values
  by time point instead of by row id. Previously, `$predict_newdata()`
  on rows of the training period returned the fitted values of the first
  training rows, or failed for a learner trained on a subset of the
  task.
- fix: Forecast learners now return the median as quantile 0.5 instead
  of the mean, which differs from it for skewed forecast distributions,
  e.g. for the default `fcst.adam` or a learner wrapping the `forecast`
  package with `lambda` and `biasadj = TRUE`. Previously, quantile 0.5,
  and thus the response for `$quantile_response = 0.5`, could lie
  outside its neighboring quantiles. `fcst.nnetar` and the learners
  wrapping `forecTheta` now simulate the median like their other
  quantiles.
- fix: Forecast learners now convert logical exogenous features to
  numeric values before passing them to the wrapped forecasting
  packages.
- fix: Exogenous learners from `smooth` no longer advertise support for
  missing feature values.
- fix: Forecaster hashes now cover the wrapped graph’s structure and,
  for `DirectForecaster`, the `horizons`.
- fix: Learners wrapping the `forecast` package now return correct
  quantiles close to the median and support extreme quantiles. Quantiles
  0 and 1 raise an error.
- fix: Predictions of regression learners on a forecast task, e.g. of
  the `regr.featureless` fallback of a failed forecast learner, now
  carry the time index and keys. Previously, combining them with regular
  forecast predictions failed with “different extra column roles”,
  e.g. in `rr$prediction()` after a single failed resampling iteration.
- fix: Columns named like internal variables, e.g. a target column named
  `target`, `center`, or `lambda`, or a key column named `step`,
  `key_cols`, or `sep`, no longer break the forecasters, pipeops,
  resamplings,
  [`generate_newdata()`](https://mlr3forecast.mlr-org.com/dev/reference/generate_newdata.md),
  and
  [`read_tsf()`](https://mlr3forecast.mlr-org.com/dev/reference/read_tsf.md).
- fix:
  [`as_task_fcst()`](https://mlr3forecast.mlr-org.com/dev/reference/as_task_fcst.md)
  with `clone = TRUE` now returns a deep clone of a forecast task, so
  that the internal validation task is no longer shared with the
  original task.
- fix:
  [`as_task_fcst()`](https://mlr3forecast.mlr-org.com/dev/reference/as_task_fcst.md)
  coerces whole-number numeric attributes of tsf data to integer key
  columns, so datasets such as the Monash `cif_2016` dataset can be
  converted.
- fix:
  [`as_task_fcst()`](https://mlr3forecast.mlr-org.com/dev/reference/as_task_fcst.md)
  now converts tsibbles with several measured variables, keeping the
  non-target ones as features and numeric indices as numbers.
- fix:
  [`as_task_fcst()`](https://mlr3forecast.mlr-org.com/dev/reference/as_task_fcst.md)
  now converts `ts` objects of frequency 52 and 365.25 to tasks with a
  weekly or daily `Date` order column, stepping whole weeks or days from
  the start period. Previously, these conversions always failed because
  the series were mapped to fractional-year timestamps off the weekly or
  daily grid. Since 52 weeks fall short of a year, weekly dates drift
  from the `ts` time by about 1.25 days per year, and the conversion
  warns once they are a day or more apart.
- fix:
  [`as_task_fcst()`](https://mlr3forecast.mlr-org.com/dev/reference/as_task_fcst.md)
  now converts `zoo` objects with a plain numeric index, keeping it as a
  numeric `index` order column, instead of failing with an error from
  `xts`.
- fix:
  [`as_task_fcst()`](https://mlr3forecast.mlr-org.com/dev/reference/as_task_fcst.md)
  now keeps the time zone of `zoo` and `xts` objects with a `POSIXct`
  index.
- fix:
  [`as_task_fcst()`](https://mlr3forecast.mlr-org.com/dev/reference/as_task_fcst.md)
  and `TaskFcst$new()` now error if an order or key column uses a
  reserved prediction column name, i.e. `row_ids`, `truth`, `response`,
  `se`, `distr`, `weights`, or a quantile name such as `q0.5`.
  Previously, such a task failed only at prediction time or broke
  [`as.data.table()`](https://rdrr.io/pkg/data.table/man/as.data.table.html)
  of its predictions.
- fix:
  [`as_task_fcst()`](https://mlr3forecast.mlr-org.com/dev/reference/as_task_fcst.md)
  and `TaskFcst$new()` now error if one of several key columns is named
  `row_id`. Previously, `task$key` failed and `prediction$key` returned
  that key column in place of the row ids. A single key column named
  `row_id` remains supported.
- fix:
  [`autoplot()`](https://ggplot2.tidyverse.org/reference/autoplot.html)
  of a backtest prediction now connects the forecast to the last
  observation before it instead of the last observation of the task.
- fix: `DirectForecaster$predict_newdata_fast()` now raises an input
  error pointing to `$predict_newdata()` and
  [`forecast()`](https://generics.r-lib.org/reference/forecast.html),
  like `RecursiveForecaster`, instead of failing with “attempt to apply
  non-function”.
- fix: `DirectForecaster`, `po("fcst.lags")`, and `po("fcst.rolling")`
  now reject duplicate `lags`, `funs`, or `window_sizes` when they are
  set. Previously, training failed with an unclear data.table error.
- fix: `DirectForecaster` no longer ignores predict parameters changed
  or unset after training. Parameters for training changed after
  training no longer affect predictions or overwrite the values of the
  trained horizon models.
- fix: `DirectForecaster` now deep-clones its trained horizon models.
  Previously, a clone shared them with the original, so changing
  `$predict_type`, `$quantiles`, or hyperparameters of the clone, or
  predicting with it, also changed the original.
- fix: `DirectForecaster` now raises an input error naming the key
  groups without training rows when predicting them, instead of failing
  inside [`seq()`](https://rdrr.io/r/base/seq.html).
- fix: `DirectForecaster` and `RecursiveForecaster` now predict with
  graphs that return a regression prediction, e.g. ending in
  `po("regravg")`, and return a forecast prediction. Previously,
  prediction failed with “unused argument (col_roles = …)”.
- fix: `DirectForecaster` and `RecursiveForecaster` now error in
  `$native_model` on marshaled models instead of returning wrong
  objects.
- fix: `DirectForecaster` and `RecursiveForecaster` now return the
  `$native_model` of the wrapped learner in `$native_model` instead of
  its `$model`, so learners whose `$model` wraps the fitted object,
  e.g. `lrn("regr.ranger")`, yield that object itself.
- fix: `DirectForecaster` and `RecursiveForecaster` now set `$man` to
  their own help pages, so `$help()` no longer opens the `GraphLearner`
  page.
- fix: `DirectForecaster` and `RecursiveForecaster` now pass the offset
  column of a task to the wrapped learner at predict time, like a plain
  `GraphLearner`. Previously, the offset was only used for training, so
  learners such as `regr.lm` failed to predict and others such as
  `regr.xgboost` silently predicted without it.
- fix:
  [`download_zenodo_record()`](https://mlr3forecast.mlr-org.com/dev/reference/download_zenodo_record.md)
  is deprecated in favor of
  [`download_monash_dataset()`](https://mlr3forecast.mlr-org.com/dev/reference/download_monash_dataset.md)
  and warns once per session.
- fix: `fcst.adam` gained the `lambda` parameter, the weight of the
  `LASSO` and `RIDGE` penalties. Previously, these losses always used a
  weight of 0 and fit like plain `MSE`.
- fix: `fcst.ar` now accepts tasks with missing feature values, like the
  other learners that ignore features.
- fix: `fcst.arfima`, `fcst.arima`, `fcst.auto_arima`, `fcst.ets`,
  `fcst.mean`, `fcst.nnetar`, `fcst.random_walk`, `fcst.spline`,
  `fcst.stlm`, `fcst.theta`, and `fcst.tslm` now only use `lambda` for
  training, so `lambda = "auto"` no longer breaks prediction.
- fix: `fcst.arfima`, `fcst.croston`, `fcst.random_walk`, `fcst.spline`,
  and `fcst.theta` now accept tasks with features of any type, like the
  other learners without exogenous support, since they ignore features
  anyway. Previously, they rejected tasks with, e.g., factor or
  character features.
- fix: `fcst.arfima`, `fcst.auto_arima`, and `fcst.mean` now declare
  dependencies for parameters that only affect exhaustive search or
  bootstrap prediction.
- fix: `fcst.arfima` and `fcst.auto_arima` no longer switch on
  `parallel` via
  [`set_threads()`](https://mlr3.mlr-org.com/reference/set_threads.html)
  during stepwise search, where
  [`forecast::auto.arima()`](https://pkg.robjhyndman.com/forecast/reference/auto.arima.html)
  warned and fit in serial.
- fix: `fcst.arfima` and `fcst.auto_arima` now require `nmodels` to be
  at least 5, the number of starting models of the stepwise search.
  Previously, smaller values failed inside
  [`forecast::auto.arima()`](https://pkg.robjhyndman.com/forecast/reference/auto.arima.html)
  with a “subscript out of bounds” error.
- fix: `fcst.auto_ces` now accepts several values for `seasonality`, the
  candidate models to select from, and defaults to all four like
  [`smooth::auto.ces()`](https://rdrr.io/pkg/smooth/man/ces.html).
  Previously, setting it fit a single fixed model.
- fix: The model call stored by `fcst.ces`, `fcst.es`, `fcst.gum`,
  `fcst.msarima`, `fcst.sma`, `fcst.ssarima`, `fcst.auto_ces`,
  `fcst.auto_gum`, and `fcst.auto_ssarima` now names the target series
  instead of internal code, so printed models are readable.
- fix: `fcst.prophet` now raises an input error naming the feature if
  prophet reserves its name, e.g. `holidays` or `ds`.
- fix: `fcst.prophet` now raises an input error for a feature named `t`,
  and for one named `cap` or `floor` unless `growth = "logistic"`.
  Previously, prophet overwrote `t` with its own values and the learner
  silently ignored `cap` and `floor`.
- fix: `fcst.rlgt` now errors on exogenous features unless
  `method = "Stan"`, as the default Gibbs sampler silently ignored them,
  only accepts `seasonality2`, `seasonality.type`, `error.size.method`,
  `level.method`, `verbose`, and `NUM_OF_TRIALS` with `method = "Stan"`,
  and only accepts `seasonality` and `homoscedastic` with
  `method = "Gibbs"`, which `method` is now initialized to. Previously,
  Stan silently replaced `seasonality` with `period` and ignored
  `homoscedastic`.
- fix: `fcst.stlm` initializes `method` to `"ets"`, so `etsmodel` and
  `allow.multiplicative.trend` can be set without setting `method`
  first.
- fix: `fcst.stlm` now raises a configuration error instead of an input
  error for features without `method = "arima"`.
- fix: `fcst.struct_ts` no longer declares `"level"` as the default of
  `type`, since
  [`stats::StructTS()`](https://rdrr.io/r/stats/StructTS.html) fits
  `"BSM"` for seasonal series and `"trend"` otherwise.
- fix: `fcst.tscount` now raises an input error for a target that is not
  a non-negative count. Previously, it silently truncated the values.
- fix: `fcst.tslm` now errors on a target or features named `trend` or
  `season` unless `formula` is set, instead of silently confusing them
  with its built-in terms.
- fix:
  [`forecast()`](https://generics.r-lib.org/reference/forecast.html) now
  raises an input error naming the missing features if `newdata` does
  not supply every feature of `task`, instead of failing on an assertion
  inside `$predict_newdata()`.
- fix:
  [`generate_newdata()`](https://mlr3forecast.mlr-org.com/dev/reference/generate_newdata.md)
  keeps an integer time index integer instead of sometimes returning
  doubles.
- fix: `msr("fcst.acf1")`, `msr("fcst.mda")`, `msr("fcst.mdpv")`, and
  `msr("fcst.mdv")` now score series without observations in the
  training set, which they do not use. Previously, they raised an input
  error.
- fix: `msr("fcst.coverage")`, `msr("fcst.msis")`, and
  `msr("fcst.winkler")` no longer fail for an `alpha` like `0.14`, whose
  bound `1 - alpha / 2` misses the predicted quantile by floating point
  error, and reject `alpha` of 0 or 1.
- fix: `msr("fcst.wape")` now ignores rows with a missing prediction in
  the denominator too, which previously understated the error.
- fix: `po("fcst.fourier")` now computes its terms from the timestamps
  instead of the row positions, so the seasonal phase no longer shifts
  at predict time or between series.
- fix: `po("fcst.lags")` and `po("fcst.rolling")` now compute their
  predict features with the settings stored at train time, so changing
  their parameters after training, e.g. `fcst.lags.lags` of a trained
  `RecursiveForecaster`, no longer breaks prediction.
- fix: `po("fcst.unitekey")` and thus `ppl("fcst.local")` now accept
  regression predictions, e.g. from a graph ending in
  `po("targetmutate")`, and return a forecast prediction.
- fix: `po("fcst.splitkey")` and thus `ppl("fcst.local")` now give each
  per-series task a backend holding only the rows of its series, so
  `po("fcst.lags")` and `po("fcst.rolling")` no longer mix series at
  predict time. Previously, they failed for series sharing timestamps
  and silently took features from other series for interleaved
  timestamps.
- fix: `po("fcst.splitkey")` and thus `ppl("fcst.local")` now split the
  internal validation task by series too, so each per-series learner
  validates on the rows of its own series only. Previously, every series
  received the full validation task, so validation scores and early
  stopping mixed series, and `RecursiveForecaster` appended the
  validation rows of other series to its recursion history.
- fix: `po("fcst.targetboxcox")`, `po("fcst.targetdiff")`, and
  `po("fcst.targetscale")` now work inside `ppl("fcst.local")`, where
  each series gets its own transformation. Previously, the inversion
  read the state of all series and failed with unrelated errors.
- fix: `po("fcst.targetdiff")` no longer errors on quantile predictions,
  but inverts their response and drops the quantiles, like the target
  trafos of `mlr3pipelines`.
- fix: `po("fcst.targetdiff")` now differences and inverts at predict
  time with the `lag` stored at train time, so changing `lag` after
  training no longer breaks prediction.
- fix: `po("fcst.targetdiff")` now raises an input error at train time
  for a series without keys that is not longer than `lag`. Previously,
  the learner behind it failed on an empty task.
- fix: [`c()`](https://rdrr.io/r/base/c.html) of forecast predictions
  with `keep_duplicates = FALSE` now preserves quantile metadata.
  Previously, a quantile prediction with missing values that was
  completed by a fallback learner lost its response and could not be
  scored.
- fix: `PredictionFcst$filter()` now preserves quantile metadata for
  scoring and reconstruction.
- fix: `PredictionFcst` now keeps the empty `row_ids`, `truth`, and
  `response` of a prediction for zero rows. Previously, such a
  prediction lost all its predict types.
- fix:
  [`read_tsf()`](https://mlr3forecast.mlr-org.com/dev/reference/read_tsf.md)
  no longer drops series silently. It now errors if several series share
  all attribute values, of which it kept only the first, and ignores
  blank lines in the data section, which made it drop every series
  before them.
- fix:
  [`read_tsf()`](https://mlr3forecast.mlr-org.com/dev/reference/read_tsf.md)
  no longer prints the frequency and horizon of the file, which remain
  available as attributes of the returned object.
- fix: `RecursiveForecaster$native_model` now returns the fitted model
  when the learner node has a custom id. For a nested base learner, such
  as an `AutoTuner` or a `GraphLearner`, it now returns the innermost
  fitted model instead of the model of the wrapper, like
  `DirectForecaster`.
- fix: `RecursiveForecaster` now returns predictions in the task’s row
  order instead of sorted by key and time, which fixes misaligned truth
  under target trafos and lets `po("fcst.avg")` combine it with
  `DirectForecaster`.
- fix: `RecursiveForecaster` now rejects `$parallel_predict = TRUE` with
  an informative error, as each step needs the predictions of the steps
  before it. Previously, prediction failed with an unrelated error about
  the future grid.
- fix: `rsmp("fcst.cv")` and `rsmp("fcst.holdout")` no longer return
  wrong splits or fail for key or order columns named like internal
  columns, e.g. `train`, `fold`, or `row_id`.
- fix: `rsmp("fcst.cv")` and `rsmp("fcst.holdout")` now reject grouped
  tasks instead of creating invalid time-based splits.
- fix: `TaskFcst` now errors if the order column has duplicated values
  within a series, however the task is built. Previously, only
  [`as_task_fcst()`](https://mlr3forecast.mlr-org.com/dev/reference/as_task_fcst.md)
  on a data frame checked this, so `TaskFcst$new()`,
  [`as_task_fcst()`](https://mlr3forecast.mlr-org.com/dev/reference/as_task_fcst.md)
  on a `DataBackend`, and removing the key role of a task with several
  series accepted duplicated time points.
- fix: `TaskFcst` now errors if the order column role is removed.
- perf: `DirectForecaster` now stores one trained graph state per
  horizon instead of a full `GraphLearner`, which makes trained models
  about three times smaller.
- perf:
  [`generate_newdata()`](https://mlr3forecast.mlr-org.com/dev/reference/generate_newdata.md)
  checks all series of a keyed task at once, which makes it about seven
  times faster for 10,000 monthly series.
- perf: `msr("fcst.acf1")`, `msr("fcst.mase")`, `msr("fcst.mda")`,
  `msr("fcst.mdpv")`, `msr("fcst.mdv")`, `msr("fcst.msis")`, and
  `msr("fcst.rmsse")` look up all series of a keyed task at once, which
  makes `msr("fcst.mase")` about 300 times faster for 4,000 series.
- perf:
  [`read_tsf()`](https://mlr3forecast.mlr-org.com/dev/reference/read_tsf.md)
  builds calendar date indices arithmetically instead of through
  [`ISOdate()`](https://rdrr.io/r/base/ISOdatetime.html), which makes
  reading files with many series about 20 times faster.
- perf: `RecursiveForecaster` now predicts all keys jointly per step
  instead of row by row, making keyed prediction roughly `n_keys` times
  faster.

## mlr3forecast 0.2.0

CRAN release: 2026-08-24

- BREAKING CHANGE: Key columns are no longer features by default.
  Restore the feature role explicitly when needed.
- BREAKING CHANGE: `po("fcstavg")` was renamed to `po("fcst.avg")` to
  match the id prefix of the other PipeOps.
- feat: `DirectForecaster` gained `$importance()`,
  `$selected_features()`, and `$oob_error()` methods returning one
  result per horizon model, named like `$native_model`.
- feat: New learner `fcst.ar` wrapping
  [`stats::ar()`](https://rdrr.io/r/stats/ar.html), fitting
  autoregressive models by Yule-Walker, Burg, OLS, or maximum likelihood
  with optional AIC order selection.
- feat: `fcst.mean` gained the `bootstrap` and `npaths` parameters for
  empirical quantiles resampled from the residuals.
- feat: New learner `fcst.sparma` wrapping
  [`smooth::sparma()`](https://rdrr.io/pkg/smooth/man/sparma.html),
  fitting sparse ARMA models whose `orders` map to specific lags instead
  of expanding polynomials.
- feat:
  [`forecast()`](https://generics.r-lib.org/reference/forecast.html) now
  validates `newdata` as a data frame with unique column names.
- feat:
  [`partition()`](https://mlr3.mlr-org.com/reference/partition.html) now
  validates `ratio` before partitioning a `TaskFcst`.
- feat:
  [`mlr3::set_threads()`](https://mlr3.mlr-org.com/reference/set_threads.html)
  support: the `num.cores` parameter of `fcst.arfima`,
  `fcst.auto_arima`, `fcst.nnetar`, `fcst.bats`, and `fcst.tbats` now
  carries the `"threads"` tag, and setting `num.cores` to a value
  greater than one enables the corresponding parallel switch at train
  time.
- feat:
  [`pipeline_fcst_local()`](https://mlr3forecast.mlr-org.com/dev/reference/mlr_graphs_fcst.local.md)
  now accepts any object supported by
  [`as_graph()`](https://mlr3pipelines.mlr-org.com/reference/as_graph.html)
  and validates `key`.
- feat: `PredictionFcst` now stores explicit roles for extra columns in
  `$col_roles`, replacing type-based detection
  ([\#52](https://github.com/mlr-org/mlr3forecast/issues/52)).
- feat: `RecursiveForecaster` now supports validation and internal
  tuning (configure with
  [`set_validate()`](https://mlr3.mlr-org.com/reference/mlr_sugar.html))
  and delegates `$importance()`, `$selected_features()`, and
  `$oob_error()` to the wrapped graph.
- feat: `TaskFcst` now accepts character or integer keys, while tsibble,
  tsf, and tsbox converters preserve their types.
- fix: `fcst.nnetar` now declares `nnet` in its packages so parallel
  training finds `predict.nnet` on the main process.
- fix: Numeric `freq` values now represent the seasonal period, while
  the grid step is inferred from the order column.
- fix: Both forecasters no longer advertise learner properties they
  cannot honour, fixing failures when tuning with `AutoTuner`. This
  drops the hotstart properties for both and additionally validation,
  internal tuning, importance, selected features, and OOB error for
  `DirectForecaster`.
- fix: `default_measures("fcst")` now returns `regr.mse`, so forecast
  resampling and benchmark results can be aggregated without an explicit
  measure.
- fix: `DirectForecaster` now rejects empty or duplicate `horizons`
  values.
- fix: `fcst.arima`, `fcst.auto_adam`, `fcst.ets`, `fcst.gum`,
  `fcst.rlgt`, and `fcst.stlm` parameter definitions now match the
  wrapped functions’ defaults, ranges, and dependencies.
- fix: `fcst.mase`, `fcst.msis`, and `fcst.rmsse` now infer `period`
  from `task$freq` unless it is set.
- fix: `fcst.nnetar` now supports quantile predictions and uses
  `bootstrap`, `npaths`, and `innov` when simulating their prediction
  intervals.
- fix: `fcst.prophet` now supports logistic growth through a required
  `cap` task feature and an optional `floor` task feature.
- fix: `fcst.sma` now fits the complete training task and no longer
  exposes the incompatible `holdout` parameter.
- fix: `fcst.tslm` now omits `season` from its generated default formula
  for nonseasonal tasks.
- fix: `PipeOpFcstAvg` now declares its required packages and the
  `"fcst"` tag instead of dropping them.
- fix: `rsmp("fcst.holdout", n = 0)` now puts no observations into the
  training set instead of all of them.

## mlr3forecast 0.1.0

CRAN release: 2026-07-22

- Initial CRAN submission.
