# Time Series Feature Extraction (catch22)

This `PipeOp` extracts the 22 (or 24) canonical time series
characteristics (catch22) from the target variable. For more details,
see
[`Rcatch22::catch22_all()`](https://rdrr.io/pkg/Rcatch22/man/catch22_all.html),
which is called internally on the ordered target vector.

For other time series feature extractors, see
[PipeOpFcstTsfeats](https://mlr3forecast.mlr-org.com/dev/reference/mlr_pipeops_fcst.tsfeats.md)
and
[PipeOpFcstFeasts](https://mlr3forecast.mlr-org.com/dev/reference/mlr_pipeops_fcst.feasts.md).

## Parameters

The parameters are the parameters inherited from
[mlr3pipelines::PipeOpTaskPreproc](https://mlr3pipelines.mlr-org.com/reference/PipeOpTaskPreproc.html),
as well as:

- `catch24` :: `logical(1)`  
  If `TRUE`, additionally compute the mean and standard deviation (the
  catch24 set). Default `FALSE`.

## Naming

The new columns are named `{target}_catch22_{feature}`. If the target
was called `"y"` and the feature is `"DN_HistogramMode_5"`, the
corresponding new column will be called
`"y_catch22_DN_HistogramMode_5"`.

## References

Lubba CH, Sethi SS, Knaute P, Schultz SR, Fulcher BD, Jones NS (2019).
“catch22: CAnonical Time-series CHaracteristics.” *Data Mining and
Knowledge Discovery*, **33**(6), 1821–1852.
[doi:10.1007/s10618-019-00647-x](https://doi.org/10.1007/s10618-019-00647-x)
.

## Super classes

[`mlr3pipelines::PipeOp`](https://mlr3pipelines.mlr-org.com/reference/PipeOp.html)
-\>
[`mlr3pipelines::PipeOpTaskPreproc`](https://mlr3pipelines.mlr-org.com/reference/PipeOpTaskPreproc.html)
-\> `PipeOpFcstCatch22`

## Methods

### Public methods

- [`PipeOpFcstCatch22$new()`](#method-PipeOpFcstCatch22-initialize)

- [`PipeOpFcstCatch22$clone()`](#method-PipeOpFcstCatch22-clone)

Inherited methods

- [`mlr3pipelines::PipeOp$help()`](https://mlr3pipelines.mlr-org.com/reference/PipeOp.html#method-help)
- [`mlr3pipelines::PipeOp$predict()`](https://mlr3pipelines.mlr-org.com/reference/PipeOp.html#method-predict)
- [`mlr3pipelines::PipeOp$print()`](https://mlr3pipelines.mlr-org.com/reference/PipeOp.html#method-print)
- [`mlr3pipelines::PipeOp$train()`](https://mlr3pipelines.mlr-org.com/reference/PipeOp.html#method-train)

------------------------------------------------------------------------

### `PipeOpFcstCatch22$new()`

Initializes a new instance of this Class.

#### Usage

    PipeOpFcstCatch22$new(id = "fcst.catch22", param_vals = list())

#### Arguments

- `id`:

  (`character(1)`)  
  Identifier of resulting object, default `"fcst.catch22"`.

- `param_vals`:

  (named [`list()`](https://rdrr.io/r/base/list.html))  
  List of hyperparameter settings, overwriting the hyperparameter
  settings that would otherwise be set during construction. Default
  [`list()`](https://rdrr.io/r/base/list.html).

------------------------------------------------------------------------

### `PipeOpFcstCatch22$clone()`

The objects of this class are cloneable with this method.

#### Usage

    PipeOpFcstCatch22$clone(deep = FALSE)

#### Arguments

- `deep`:

  Whether to make a deep clone.

## Examples

``` r
library(mlr3pipelines)
task = tsk("airpassengers")
po = po("fcst.catch22")
out = po$train(list(task))[[1L]]
out$head()
#>    passengers passengers_catch22_DN_HistogramMode_5 passengers_catch22_DN_HistogramMode_10 passengers_catch22_DN_OutlierInclude_p_001_mdrmd
#>         <num>                                 <num>                                  <num>                                            <num>
#> 1:        112                             -1.037781                             -0.8218862                                        0.7847222
#> 2:        118                             -1.037781                             -0.8218862                                        0.7847222
#> 3:        132                             -1.037781                             -0.8218862                                        0.7847222
#> 4:        129                             -1.037781                             -0.8218862                                        0.7847222
#> 5:        121                             -1.037781                             -0.8218862                                        0.7847222
#> 6:        135                             -1.037781                             -0.8218862                                        0.7847222
#>    passengers_catch22_DN_OutlierInclude_n_001_mdrmd passengers_catch22_CO_FirstCrossing_acf_1e_pointOfCrossing passengers_catch22_CO_FirstMin_ac
#>                                               <num>                                                      <num>                             <num>
#> 1:                                       -0.6736111                                                   27.49835                                 8
#> 2:                                       -0.6736111                                                   27.49835                                 8
#> 3:                                       -0.6736111                                                   27.49835                                 8
#> 4:                                       -0.6736111                                                   27.49835                                 8
#> 5:                                       -0.6736111                                                   27.49835                                 8
#> 6:                                       -0.6736111                                                   27.49835                                 8
#>    passengers_catch22_SP_Summaries_fft_area_5_1 passengers_catch22_SP_Summaries_fft_wq_50 passengers_catch22_FC_LocalSimple_mean3_stde
#>                                           <num>                                     <num>                                        <num>
#> 1:                                    0.9490309                                0.02454369                                    0.4030752
#> 2:                                    0.9490309                                0.02454369                                    0.4030752
#> 3:                                    0.9490309                                0.02454369                                    0.4030752
#> 4:                                    0.9490309                                0.02454369                                    0.4030752
#> 5:                                    0.9490309                                0.02454369                                    0.4030752
#> 6:                                    0.9490309                                0.02454369                                    0.4030752
#>    passengers_catch22_FC_LocalSimple_mean1_taurat passengers_catch22_MD_pNN_pnn40 passengers_catch22_SB_BinaryStats_mean_longstretch1
#>                                             <num>                           <num>                                               <num>
#> 1:                                     0.03362896                       0.8951049                                                  49
#> 2:                                     0.03362896                       0.8951049                                                  49
#> 3:                                     0.03362896                       0.8951049                                                  49
#> 4:                                     0.03362896                       0.8951049                                                  49
#> 5:                                     0.03362896                       0.8951049                                                  49
#> 6:                                     0.03362896                       0.8951049                                                  49
#>    passengers_catch22_SB_BinaryStats_diff_longstretch0 passengers_catch22_SB_MotifThree_quantile_hh passengers_catch22_CO_HistogramAMI_even_5bin_ami2
#>                                                  <num>                                        <num>                                             <num>
#> 1:                                                   4                                     1.515263                                          0.657806
#> 2:                                                   4                                     1.515263                                          0.657806
#> 3:                                                   4                                     1.515263                                          0.657806
#> 4:                                                   4                                     1.515263                                          0.657806
#> 5:                                                   4                                     1.515263                                          0.657806
#> 6:                                                   4                                     1.515263                                          0.657806
#>    passengers_catch22_CO_trev_1_num passengers_catch22_IN_AutoMutualInfoStats_40_gaussian_fmmi passengers_catch22_SB_TransitionMatrix_quantile_3_ac_sumdiagcov
#>                               <num>                                                      <num>                                                           <num>
#> 1:                     -0.002839309                                                          6                                                      0.05799114
#> 2:                     -0.002839309                                                          6                                                      0.05799114
#> 3:                     -0.002839309                                                          6                                                      0.05799114
#> 4:                     -0.002839309                                                          6                                                      0.05799114
#> 5:                     -0.002839309                                                          6                                                      0.05799114
#> 6:                     -0.002839309                                                          6                                                      0.05799114
#>    passengers_catch22_PD_PeriodicityWang_th0_01 passengers_catch22_CO_Embed2_Dist_tau_d_expfit_meandiff passengers_catch22_SC_FluctAnal_2_rsrangefit_50_1_logi_prop_r1
#>                                           <num>                                                   <num>                                                          <num>
#> 1:                                           12                                               0.3670248                                                      0.7179487
#> 2:                                           12                                               0.3670248                                                      0.7179487
#> 3:                                           12                                               0.3670248                                                      0.7179487
#> 4:                                           12                                               0.3670248                                                      0.7179487
#> 5:                                           12                                               0.3670248                                                      0.7179487
#> 6:                                           12                                               0.3670248                                                      0.7179487
#>    passengers_catch22_SC_FluctAnal_2_dfa_50_1_2_logi_prop_r1
#>                                                        <num>
#> 1:                                                       0.6
#> 2:                                                       0.6
#> 3:                                                       0.6
#> 4:                                                       0.6
#> 5:                                                       0.6
#> 6:                                                       0.6
```
