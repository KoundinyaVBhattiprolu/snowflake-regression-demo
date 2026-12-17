# Snowflake regression demo

Linear regression in R on monthly order data pulled from Snowflake through a governed SQL view.

## Questions

1. How much revenue goes with each extra order?
2. Are monthly orders trending up or down over time, once each nation's normal level is taken into account?

## Data

- Source: Snowflake's free **TPC-H sample data** (`SNOWFLAKE_SAMPLE_DATA.TPCH_SF1`), which is synthetic order data.
- Aggregated by the view in [`sql/monthly_orders_control.sql`](sql/monthly_orders_control.sql): one row per nation per month,
  with order count, revenue, and 3-sigma control limits.
- 1,975 rows: 25 nations × 79 months (Jan 1992 to Jul 1998).

The CSV isn't in this repo. To recreate it, build the view, then run
`SELECT * FROM ANALYTICS_DEMO.ANALYTICS.MONTHLY_ORDERS_CONTROL;` in Snowsight and download the result as `monthly.csv` in this folder.

## How to run

```bash
Rscript regression.R
```

It uses base R only (no packages), and the plots are saved to `plots/`. Full output from my run is in [`output.txt`](output.txt).

## Models and results

![Results table](plots/results_table.png)

### Model 1: `lm(REVENUE ~ ORDERS)`

| | Value |
|---|---|
| Slope | **$151,662 per order** (95% CI $148,687 to $154,638) |
| p-value | < 0.001 |
| R² | 0.835 |
| Residual SE | $2.44M (about 2% of a typical month) |

![Model 1 fitted line](plots/m1_fitted_line.png)

Each extra order goes with about $151,700 more revenue. That matches the average order value in the data ($151,200).

**Caveat:** revenue is the sum of the order prices, so a high R² is expected. This model confirms the data is consistent. It isn't a business discovery.

| Residuals vs fitted | Normal QQ |
|---|---|
| ![](plots/m1_residuals_vs_fitted.png) | ![](plots/m1_qq.png) |

The residuals form a random cloud around zero, and the QQ plot follows the line, so a straight-line model fits.

### Model 2: `lm(ORDERS ~ as.numeric(MONTH) + NATION)`

| | Value |
|---|---|
| Trend | **+0.9 orders per nation per year** (95% CI 0.09 to 1.70) |
| p-value | 0.03 |
| R² | 0.095 (NATION alone: 0.093) |
| Residual SE | 34.6 orders |

![Model 2 trend](plots/m2_trend.png)

The trend is statistically detectable but tiny: about 0.1% a year on a base of about 759 orders.
That is far inside the ±104-order control band, so the process is effectively stable and fixed 3-sigma limits make sense.

| Residuals vs fitted | Normal QQ |
|---|---|
| ![](plots/m2_residuals_vs_fitted.png) | ![](plots/m2_qq.png) |

### Extra check: month length

Adding days-in-month (`+ DAYS`) shows about **24 more orders per extra day** (95% CI 22.6 to 25.7) and lifts R² from 0.095 to 0.40.
The only out-of-control month in the view (United Kingdom, Feb 1994: 642 orders vs a lower limit of 647) is a 28-day February.
So a better control chart would use orders per day.
