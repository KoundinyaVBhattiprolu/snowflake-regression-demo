-- Governed view behind monthly.csv.
-- Source: Snowflake's free TPC-H sample data (SNOWFLAKE_SAMPLE_DATA.TPCH_SF1),
-- copied into ANALYTICS_DEMO.RAW (ORDERS, CUSTOMER, NATION).
-- Grain: one row per nation per month. 25 nations x 79 months = 1,975 rows.

CREATE OR REPLACE VIEW ANALYTICS_DEMO.ANALYTICS.MONTHLY_ORDERS_CONTROL
COMMENT = 'Monthly order count by nation with center line and 3-sigma control limits per nation. Excludes the last, incomplete month.'
AS
WITH m AS (
  SELECT n.n_name                         AS nation,
         DATE_TRUNC('month', o.o_orderdate) AS month,
         COUNT(*)                         AS orders,
         SUM(o.o_totalprice)              AS revenue
  FROM ANALYTICS_DEMO.RAW.ORDERS o
  JOIN ANALYTICS_DEMO.RAW.CUSTOMER c ON o.o_custkey   = c.c_custkey
  JOIN ANALYTICS_DEMO.RAW.NATION   n ON c.c_nationkey = n.n_nationkey
  -- drop the last, incomplete month (data ends 1998-08-02)
  WHERE o.o_orderdate < DATE_TRUNC('month', (SELECT MAX(o_orderdate) FROM ANALYTICS_DEMO.RAW.ORDERS))
  GROUP BY 1, 2
),
limits AS (
  SELECT nation, month, orders, revenue,
         AVG(orders) OVER (PARTITION BY nation)                                         AS center_line,
         AVG(orders) OVER (PARTITION BY nation) + 3 * STDDEV(orders) OVER (PARTITION BY nation) AS ucl,
         AVG(orders) OVER (PARTITION BY nation) - 3 * STDDEV(orders) OVER (PARTITION BY nation) AS lcl
  FROM m
)
SELECT *, IFF(orders > ucl OR orders < lcl, TRUE, FALSE) AS out_of_control
FROM limits;

-- Export for R:
-- SELECT * FROM ANALYTICS_DEMO.ANALYTICS.MONTHLY_ORDERS_CONTROL;   -> download as monthly.csv
