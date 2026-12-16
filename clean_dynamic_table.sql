USE ROLE ACCOUNTADMIN;
USE WAREHOUSE COMPUTE_WH;

CREATE OR REPLACE DYNAMIC TABLE FX_DW.CLEAN.CLEAN_FX_RATES
    TARGET_LAG = '1 hour'
    WAREHOUSE = COMPUTE_WH
AS
SELECT
    TRY_TO_DATE(r.value:date::STRING)    AS rate_date,
    UPPER(TRIM(r.value:base::STRING))    AS base_currency,
    UPPER(TRIM(r.value:quote::STRING))   AS quote_currency,
    TRY_TO_DOUBLE(r.value:rate::STRING)  AS exchange_rate,
    src.INGESTED_AT                      AS ingested_at
FROM FX_DW.STAGE.RAW_FX_RATES src,
     LATERAL FLATTEN(input => src.PAYLOAD) r
WHERE r.value:base IS NOT NULL
  AND r.value:quote IS NOT NULL
  AND TRY_TO_DOUBLE(r.value:rate::STRING) > 0
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY rate_date, base_currency, quote_currency
    ORDER BY src.INGESTED_AT DESC
) = 1;
