test_that("infer_freq preserves non-unit spacing", {
  step = function(secs) {
    t = as.POSIXct("2020-01-01", tz = "UTC") + seq(0, length.out = 5L, by = secs)
    f = infer_freq(t)
    as.numeric(diff(seq(t[5L], length.out = 2L, by = f)), units = "secs")
  }
  expect_identical(step(4), 4)
  expect_identical(step(90), 90)
  expect_identical(step(600), 600)
  expect_identical(step(900), 900)
  expect_identical(step(1800), 1800)
  expect_identical(step(3600), 3600)
  expect_identical(step(5400), 5400)
  expect_identical(step(172800), 172800)
  expect_identical(step(1209600), 1209600)
  expect_identical(step(2592000), 2592000) # fixed 30-day, not calendar month
  expect_identical(step(100000), 100000)
})

test_that("infer_freq honors non-unit spacing for numeric and integer order", {
  expect_equal(infer_freq(seq(0L, by = 2L, length.out = 10L)), 2)
  expect_equal(infer_freq(seq(0, by = 0.5, length.out = 10L)), 0.5)
  # unsorted input is still handled
  expect_equal(infer_freq(c(6L, 0L, 2L, 4L)), 2)
  # step-1 index keeps the historical default
  expect_equal(infer_freq(1:10), 1)
  # an integer order gets an integer step for odd and even numbers of steps
  expect_identical(infer_freq(1:30), 1L)
  expect_identical(infer_freq(1:31), 1L)
  # whole numbers get the greatest common divisor of their gaps
  expect_identical(infer_freq(c(0L, 1L, 3L)), 1L)
  expect_identical(infer_freq(c(0L, 4L, 6L, 12L)), 2L)
  expect_identical(infer_freq(c(0, 4, 6)), 2)
  expect_identical(infer_freq(c(0, 2, 4.000000001, 6)), 2)
})

test_that("infer_task_freq infers one step for all series", {
  a = seq(as.Date("2020-01-01"), by = "month", length.out = 12L)
  b = seq(as.Date("2020-01-15"), by = "month", length.out = 12L)
  series = rep(1:2, each = 12L)
  expect_identical(infer_task_freq(c(a, b), series), "1 month")
  quarterly = seq(as.Date("2020-01-01"), by = "quarter", length.out = 12L)
  expect_error(infer_task_freq(c(a, quarterly), series), "different steps")
  # a single observation carries no step
  expect_identical(infer_task_freq(c(a, b[1L]), rep(1:2, c(12L, 1L))), "1 month")
  expect_error(infer_task_freq(a[1L], 1L), "at least two observations")
  expect_identical(infer_task_freq(5L, 1L), 1L)
  expect_identical(infer_task_freq(c(1:30, 1:31), rep(1:2, c(30L, 31L))), 1L)
  expect_error(infer_task_freq(as.Date(c("2020-01-03", "2020-02-05", "2020-03-02")), rep(1L, 3L)), "irregular")
})

test_that("grid_steps counts steps from each series' first observation", {
  d = as.Date(c("2020-01-31", "2020-02-29", "2020-04-30", "2020-05-15", "2021-02-28", "2021-03-28"))
  expect_identical(grid_steps(d, c(1L, 1L, 1L, 1L, 2L, 2L), "month"), c(0, 1, 3, NA, 0, 1))
  t = seq(as.POSIXct("2024-03-30", tz = "Europe/Berlin"), by = "DSTday", length.out = 3L)
  expect_identical(grid_steps(t, rep(1L, 3L), "DSTday"), c(0, 1, 2))
  expect_identical(grid_steps(t, rep(1L, 3L), "day"), c(0, 1, NA))
  expect_identical(grid_steps(as.Date("2020-01-01") + c(0, 14, 42), rep(1L, 3L), "2 week"), c(0, 1, 3))
})

test_that("infer_freq detects calendar units", {
  expect_identical(infer_freq(seq(as.Date("2020-01-01"), by = "week", length.out = 10L)), "1 week")
  expect_identical(infer_freq(seq(as.Date("2020-01-01"), by = "2 week", length.out = 10L)), "2 week")
  expect_identical(infer_freq(seq(as.Date("2020-01-01"), by = "month", length.out = 24L)), "1 month")
  expect_identical(infer_freq(seq(as.Date("2020-01-01"), by = "2 month", length.out = 12L)), "2 month")
  expect_identical(infer_freq(seq(as.Date("2020-01-01"), by = "quarter", length.out = 12L)), "quarter")
  expect_identical(infer_freq(seq(as.Date("2020-01-01"), by = "6 month", length.out = 10L)), "6 month")
  expect_identical(infer_freq(seq(as.Date("2000-01-01"), by = "year", length.out = 10L)), "year")
  month_end = as.Date(c("2020-01-31", "2020-02-29", "2020-03-31", "2020-04-30", "2020-05-31"))
  expect_identical(infer_freq(month_end), "1 month")
  expect_identical(infer_freq(seq(as.Date("2020-02-01"), by = "month", length.out = 24L) - 1L), "1 month")
  expect_identical(infer_freq(seq(as.Date("2020-04-01"), by = "quarter", length.out = 8L) - 1L), "quarter")
  # a day clamped to the end of a shorter month
  expect_identical(infer_freq(as.Date(c("2020-01-30", "2020-02-29", "2020-03-30", "2020-04-30"))), "1 month")
})

test_that("infer_freq keeps the local clock time across daylight saving time", {
  dst = function(by) seq(as.POSIXct("2024-03-20", tz = "Europe/Berlin"), by = by, length.out = 30L)
  expect_identical(infer_freq(dst("DSTday")), "1 DSTday")
  expect_identical(infer_freq(dst("7 DSTday")), "7 DSTday")
  expect_identical(infer_freq(dst("hour")), "1 hour")
  # 24 hour steps that drift on the clock, and time zones without daylight saving time keep fixed days
  expect_identical(infer_freq(as.POSIXct("2024-03-20", tz = "Europe/Berlin") + 86400 * 0:29), "1 day")
  expect_identical(infer_freq(seq(as.POSIXct("2024-03-20", tz = "UTC"), by = "day", length.out = 30L)), "1 day")
})

test_that("to_tsibble_index maps calendar units and passes through the rest", {
  skip_if_not_installed("tsibble")

  d = seq(as.Date("2020-01-01"), by = "month", length.out = 4L)
  expect_class(to_tsibble_index(d, "week"), "yearweek")
  expect_class(to_tsibble_index(d, "month"), "yearmonth")
  expect_class(to_tsibble_index(d, "quarter"), "yearquarter")
  y = seq(as.Date("2000-01-01"), by = "year", length.out = 4L)
  expect_identical(to_tsibble_index(y, "year"), c(2000L, 2001L, 2002L, 2003L))
  expect_identical(to_tsibble_index(d, "day"), d)
  expect_identical(to_tsibble_index(d, 12), d)
  expect_identical(to_tsibble_index(2000:2003, "year"), 2000:2003)
})

test_that("quantiles_to_levels dedupes floating-point levels", {
  expect_identical(quantiles_to_levels(c(0.05, 0.1, 0.9, 0.95)), c(80, 90))
  expect_identical(quantiles_to_levels(c(0.05, 0.5, 0.95)), c(0, 90))
})

test_that("common_periods lists the cycles a frequency implies", {
  expect_identical(common_periods("month"), c(year = 12))
  expect_identical(common_periods("quarter"), c(year = 4))
  expect_equal(common_periods("day"), c(week = 7, year = 365.25))
  expect_identical(common_periods("hour"), c(day = 24, week = 168, year = 8766))
  expect_identical(common_periods("30 min"), c(hour = 2, day = 48, week = 336, year = 17532))
  expect_identical(common_periods("sec"), c(min = 60, hour = 3600, day = 86400, week = 604800, year = 31557600))
  # a step with no longer cycle, and a frequency without calendar meaning
  expect_length(common_periods("year"), 0L)
  expect_length(common_periods(12), 0L)
  expect_length(common_periods(NULL), 0L)
  expect_length(common_periods("nonsense"), 0L)
})

test_that("default_period picks the shortest cycle worth modelling", {
  expect_identical(default_period("month"), 12)
  expect_identical(default_period("1 month"), 12)
  expect_identical(default_period("quarter"), 4)
  expect_identical(default_period("week"), 52)
  expect_identical(default_period("2 week"), 26)
  expect_identical(default_period("day"), 7)
  expect_identical(default_period("hour"), 24)
  expect_identical(default_period("year"), 1)
  # sub-daily steps step up to the day, not to the shortest cycle available
  expect_identical(default_period("30 min"), 48)
  expect_identical(default_period("min"), 1440)
  # a cycle too short to carry a seasonal shape is skipped for the next one up
  expect_identical(default_period("12 hour"), 14)
  expect_identical(default_period("2 day"), 183)
  # below a minute the hour is the natural cycle
  expect_identical(default_period("sec"), 3600)
})

test_that("default_period handles multi-count freqs", {
  expect_identical(default_period("3 months"), 4)
  expect_identical(default_period("2 month"), 6)
  expect_identical(default_period("15 mins"), 96)
  expect_identical(default_period("6 months"), 2)
  expect_identical(default_period("6 hours"), 4)
})

test_that("resolve_period counts steps per named cycle and passes numerics through", {
  expect_identical(resolve_period("year", "month"), 12)
  expect_identical(resolve_period("day", "hour"), 24)
  expect_identical(resolve_period(c("day", "week"), "hour"), c(24, 168))
  expect_identical(resolve_period(names(common_periods("sec")), "sec"), unname(common_periods("sec")))
  expect_identical(resolve_period(12, NULL), 12)
  expect_identical(resolve_period(c(24, 168), "hour"), c(24, 168))
  expect_identical(resolve_period(NULL, NULL), 1)
  expect_error(resolve_period("year", 1L), "requires a calendar `freq`")
  expect_error(resolve_period("fortnight", "day"), "Unknown `period`")
  expect_error(resolve_period("", "day"), "Unknown `period`")
  # a cycle of one step has no seasonality, a shorter one is not observed at all
  expect_identical(resolve_period("year", "year"), 1)
  expect_error(resolve_period(c("week", "year"), "month"), "'week' is shorter than")
})

test_that("resolve_measure_period returns an integer lag", {
  weekly = as_task_fcst(
    data.table(d = seq(as.Date("2020-01-06"), by = "week", length.out = 60L), y = as.numeric(1:60)),
    target = "y",
    order = "d",
    freq = "week"
  )
  expect_identical(resolve_measure_period(NULL, weekly), 52L)
  expect_identical(resolve_measure_period(7L, weekly), 7L)
  expect_identical(resolve_measure_period(NULL, tsk("airpassengers")), 12L)
  expect_identical(resolve_measure_period("year", tsk("airpassengers")), 12L)
  expect_error(resolve_measure_period("week", tsk("airpassengers")), "is shorter than")
})

test_that("parse_freq splits a calendar step and rejects everything else", {
  expect_identical(parse_freq("month"), list(n = 1L, unit = "month"))
  expect_identical(parse_freq("3 months"), list(n = 3L, unit = "month"))
  expect_identical(parse_freq("30 mins"), list(n = 30L, unit = "min"))
  expect_null(parse_freq("0 day"))
  expect_null(parse_freq("1.5 day"))
  expect_null(parse_freq("1  day"))
  expect_null(parse_freq("fortnight"))
  expect_null(parse_freq(12))
  expect_null(parse_freq(NULL))
})

test_that("canonical_freq stores a step in the largest unit that fits", {
  expect_identical(canonical_freq("months"), "1 month")
  expect_identical(canonical_freq("3 months"), "1 quarter")
  expect_identical(canonical_freq("6 months"), "2 quarter")
  expect_identical(canonical_freq("4 quarters"), "1 year")
  expect_identical(canonical_freq("14 days"), "2 week")
  expect_identical(canonical_freq("24 hours"), "1 day")
  expect_identical(canonical_freq("3600 secs"), "1 hour")
  expect_identical(canonical_freq("90 mins"), "90 min")
  # local days are not a fixed number of hours, so they have no larger unit
  expect_identical(canonical_freq("7 DSTdays"), "7 DSTday")
  expect_identical(canonical_freq(3L), 3L)
})

test_that("calendar_months maps overflow-prone freqs and returns NA otherwise", {
  expect_identical(calendar_months("month"), 1L)
  expect_identical(calendar_months("2 month"), 2L)
  expect_identical(calendar_months("quarter"), 3L)
  expect_identical(calendar_months("year"), 12L)
  expect_identical(calendar_months("week"), NA_integer_)
  expect_identical(calendar_months("3 day"), NA_integer_)
  expect_identical(calendar_months(12), NA_integer_)
  # plural unit names are valid seq.Date freqs and must map like their singular form
  expect_identical(calendar_months("months"), 1L)
  expect_identical(calendar_months("2 months"), 2L)
  expect_identical(calendar_months("quarters"), 3L)
  expect_identical(calendar_months("years"), 12L)
})

test_that("seq_order clamps month-end for plural freqs too", {
  expect_identical(
    seq_order(as.Date("2020-07-31"), "2 months", 3L),
    as.Date(c("2020-09-30", "2020-11-30", "2021-01-31"))
  )
})

test_that("seq_order preserves day-of-month like seq.Date for days 1-28", {
  for (d in c("2020-01-15", "2020-01-20", "2020-01-28")) {
    expected = seq(as.Date(d), by = "month", length.out = 4L)[-1L]
    expect_identical(seq_order(as.Date(d), "month", 3L), expected)
  }
})

test_that("seq_order carries a sub-31 month-end origin forward on its day-of-month (no eom snap)", {
  # month-end anchoring is not inferred: Apr-30 is treated as the 30th, clamped where shorter
  expect_identical(
    seq_order(as.Date("2020-04-30"), "month", 3L),
    as.Date(c("2020-05-30", "2020-06-30", "2020-07-30"))
  )
  # a 28th-anchored origin (non-leap Feb-28) stays on the 28th, not snapped to month-end
  expect_identical(
    seq_order(as.Date("2021-02-28"), "month", 3L),
    as.Date(c("2021-03-28", "2021-04-28", "2021-05-28"))
  )
})

test_that("seq_order clamps days 29-31 instead of overflowing", {
  # day 31 origin lands on each target month's last day
  expect_identical(
    seq_order(as.Date("2020-01-31"), "month", 3L),
    as.Date(c("2020-02-29", "2020-03-31", "2020-04-30"))
  )
  # day 30 origin clamps only where the month is shorter
  expect_identical(
    seq_order(as.Date("2020-01-30"), "month", 3L),
    as.Date(c("2020-02-29", "2020-03-30", "2020-04-30"))
  )
  # no result ever overflows into a later month
  out = seq_order(as.Date("2021-01-31"), "month", 12L)
  expect_identical(month(out), c(2:12, 1L))
})

test_that("days_from_civil matches ISOdate", {
  grid = CJ(year = c(1900L, 1970L, 1999L, 2000L, 2024L, 2100L), month = 1:12, day = c(1L, 15L, 28L))
  expect_identical(
    days_from_civil(grid$year, grid$month, grid$day),
    as.integer(as.Date(ISOdate(grid$year, grid$month, grid$day)))
  )
})

test_that("seq_order handles quarter and year and passes other freqs to seq.Date", {
  expect_identical(
    seq_order(as.Date("2020-12-31"), "quarter", 3L),
    as.Date(c("2021-03-31", "2021-06-30", "2021-09-30"))
  )
  expect_identical(
    seq_order(as.Date("2020-02-29"), "year", 2L),
    as.Date(c("2021-02-28", "2022-02-28"))
  )
  for (f in c("week", "3 day")) {
    expect_identical(
      seq_order(as.Date("2020-01-13"), f, 3L),
      seq(as.Date("2020-01-13"), by = f, length.out = 4L)[-1L]
    )
  }
})

test_that("seq_order keeps POSIXct type, tzone and time-of-day on the calendar path", {
  origin = as.POSIXct("2020-01-31 09:30:00", tz = "UTC")
  out = seq_order(origin, "month", 3L)
  expect_s3_class(out, "POSIXct")
  expect_identical(
    out,
    as.POSIXct(c("2020-02-29 09:30:00", "2020-03-31 09:30:00", "2020-04-30 09:30:00"), tz = "UTC")
  )
  # non-calendar freqs still match seq.POSIXt exactly
  expect_identical(
    seq_order(origin, "week", 2L),
    seq(origin, by = "week", length.out = 3L)[-1L]
  )
})
