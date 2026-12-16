# Foreign Exchange (FX) Rate Tracker — End-to-End Snowflake Pipeline

Automated end-to-end data pipeline that fetches foreign exchange reference rates from the Frankfurter v2 API into GitHub, loads raw JSON snapshots into Snowflake (`FX_DW`), transforms them through `STAGE`, `CLEAN`, and `CONSUMPTION` layers using Dynamic Tables, and serves an interactive Streamlit in Snowflake dashboard.

## Architecture Overview

1. **Extract (GitHub Actions):** `.github/workflows/ingest_fx_rates.yml` runs hourly (`cron: "0 * * * *"`) and on manual dispatch (`workflow_dispatch`). It calls the Frankfurter v2 rates endpoint (`api.frankfurter.dev/v2/rates` for base `USD` and quotes `EUR, GBP, JPY, CAD, CHF, AUD, INR, MXN`), verifies the payload starts with `[` (JSON array), and commits timestamped snapshots under `data/raw/YYYY/MM/DD/fx_YYYYMMDD_HHMM.json`.
2. **Sync & Land (`FX_DW.STAGE`):** Snowflake connects to `jony/fx_snow` through a Git repository stage (`FX_DW.STAGE.FX_snowflake`). Because `COPY INTO <table>` does not read directly from a Git repository stage, files are copied via `COPY FILES` into an internal stage (`FX_DW.STAGE.FX_INTERNAL_STAGE`) and loaded as `VARIANT` payloads into `FX_DW.STAGE.RAW_FX_RATES`.
3. **Clean (`FX_DW.CLEAN`):** Dynamic Table `CLEAN_FX_RATES` (`TARGET_LAG = '1 hour'`) unpacks each JSON array with `LATERAL FLATTEN`, casts dates and numeric rates safely, filters invalid rows, and deduplicates by `(rate_date, base_currency, quote_currency)` using `QUALIFY ROW_NUMBER()`.
4. **Model (`FX_DW.CONSUMPTION`):** Star schema built with Dynamic Tables (`TARGET_LAG = '1 hour'`):
   - `DIM_CURRENCY` — distinct currency codes (`currency_key`, `currency_code`)
   - `DIM_PAIR` — currency pairs (`pair_key`, `pair_symbol`, `base_currency`, `quote_currency`)
   - `DIM_DATE` — calendar attributes (`date_key`, `rate_year`, `rate_month`, `rate_day`, `day_of_week`)
   - `FCT_FX_RATES` — daily exchange rate, inverse rate, prior-day rate (`LAG`), and daily percent change
5. **Orchestrate (`TASK_LOAD_FX_FROM_GIT`):** Scheduled every `60 MINUTE` to run `ALTER GIT REPOSITORY ... FETCH`, `COPY FILES`, and `COPY INTO`.
6. **Publish (`streamlit/streamlit_app.py`):** Streamlit in Snowflake app reading from `FX_DW.CONSUMPTION` with a currency pair selector, latest rate KPI metric, trend line chart, and history table.

## Repository Structure

```text
fx_snow/
├── .github/
│   └── workflows/
│       └── ingest_fx_rates.yml
|--- assets
|    |__s1.png
|    |__s2.png
├── data/
│   └── raw/
│       └── YYYY/MM/DD/
│           └── fx_YYYYMMDD_HHMM.json
|
│-- stage_loading.sql
|-- clean_dynamic_table.sql
│-- consumption_star_schema.sql
│   └── task_automation.sql
|-- streamlit/
│   └── streamlit_app.py
└── README.md
```
```text
## Engineering trade off-s
• GitHub Actions + Git repository stage vs. S3 + Snowpipe: Storing snapshots in GitHub avoids provisioning cloud buckets, IAM roles, and event notifications, keeping setup lightweight. The trade-off is batch latency and Git repository growth over time compared to an object-store data lake.
• Two-step COPY FILES -> COPY INTO: Because COPY INTO <table> does not read directly from a Snowflake Git repository stage, JSON files copy into FX_DW.STAGE.FX_INTERNAL_STAGE first. This duplicates raw files in stage storage but gives idempotent load tracking on re-runs.
• Dynamic Tables (TARGET_LAG = '1 hour') vs. custom MERGE tasks: Dynamic Tables manage dependency refreshes across CLEAN and CONSUMPTION declaratively with less orchestration code, at the cost of periodic warehouse wake-ups while active.
• Hourly polling on reference rates: Polling every hour (cron: "0 * * * *") picks up newly published Frankfurter v2 rates without tracking publication windows, though repeated snapshots for the same rate_date require deduplication downstream.
```
```text
## Challenges solved
• HTML responses instead of JSON: A first-character check (head -c 1 "${OUT_FILE}" | grep -q '\[') fails the workflow with exit 1 before committing if the endpoint ever returns non-JSON content.
• Duplicate snapshot rows: QUALIFY ROW_NUMBER() partitioned by (rate_date, base_currency, quote_currency) and ordered by INGESTED_AT DESC keeps one row per pair per date in CLEAN_FX_RATES.
• Git integration prefix and secret scoping: Matching API_ALLOWED_PREFIXES (https://github.com), ORIGIN (https://github.com), and ALLOWED_AUTHENTICATION_SECRETS on GIT_GITHUB_API_INT resolves clone and credential errors.
• Code isolation and secret hygiene: SQL scripts and Streamlit code live under sql/ and streamlit/ (separate from data/raw/ so PATTERN = '.*\.json' skips them), with token placeholders committed instead of live secrets.
```
## Dashboard Preview

FX Rate Tracker Streamlit Dashboard (assets/s1.png,s2.png)
