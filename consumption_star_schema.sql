USE ROLE ACCOUNTADMIN;
USE WAREHOUSE COMPUTE_WH;

CREATE OR REPLACE DYNAMIC TABLE FX_DW.CONSUMPTION.DIM_CURRENCY
    TARGET_LAG = '1 hour'
    WAREHOUSE = COMPUTE_WH
AS
SELECT DISTINCT
    MD5(currency_code) AS currency_key,
    currency_code
FROM (
    SELECT base_currency AS currency_code FROM FX_DW.CLEAN.CLEAN_FX_RATES
    UNION
    SELECT quote_currency AS currency_code FROM FX_DW.CLEAN.CLEAN_FX_RATES
);

CREATE OR REPLACE DYNAMIC TABLE FX_DW.CONSUMPTION.DIM_PAIR
    TARGET_LAG = '1 hour'
    WAREHOUSE = COMPUTE_WH
AS
SELECT DISTINCT
    MD5(base_currency || '/' || quote_currency) AS pair_key,
    base_currency || '/' || quote_currency AS pair_symbol,
    base_currency,
    quote_currency
FROM FX_DW.CLEAN.CLEAN_FX_RATES;

CREATE OR REPLACE DYNAMIC TABLE FX_DW.CONSUMPTION.DIM_DATE
    TARGET_LAG = '1 hour'
    WAREHOUSE = COMPUTE_WH
AS
SELECT DISTINCT
    rate_date AS date_key,
    YEAR(rate_date) AS rate_year,
    MONTH(rate_date) AS rate_month,
    DAY(rate_date) AS rate_day,
    DAYOFWEEK(rate_date) AS day_of_week
FROM FX_DW.CLEAN.CLEAN_FX_RATES
WHERE rate_date IS NOT NULL;

CREATE OR REPLACE DYNAMIC TABLE FX_DW.CONSUMPTION.FCT_FX_RATES
    TARGET_LAG = '1 hour'
    WAREHOUSE = COMPUTE_WH
AS
SELECT
    rate_date AS date_key,
    MD5(base_currency || '/' || quote_currency) AS pair_key,
    MD5(base_currency) AS base_currency_key,
    MD5(quote_currency) AS quote_currency_key,
    exchange_rate,
    DIV0(1, exchange_rate) AS inverse_rate,
    LAG(exchange_rate) OVER (
        PARTITION BY base_currency, quote_currency
        ORDER BY rate_date
    ) AS prev_day_rate,
    DIV0(
        exchange_rate - LAG(exchange_rate) OVER (
            PARTITION BY base_currency, quote_currency
            ORDER BY rate_date
        ),
        LAG(exchange_rate) OVER (
            PARTITION BY base_currency, quote_currency
            ORDER BY rate_date
        )
    ) * 100 AS daily_pct_change
FROM FX_DW.CLEAN.CLEAN_FX_RATES;
