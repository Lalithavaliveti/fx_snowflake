
import streamlit as st
from snowflake.snowpark.context import get_active_session

session = get_active_session()
st.title("Foreign Exchange Rate Tracker")

pairs = session.sql("""
    SELECT DISTINCT pair_symbol
    FROM FX_DW.CONSUMPTION.DIM_PAIR
    ORDER BY pair_symbol
""").to_pandas()["PAIR_SYMBOL"].tolist()

if not pairs:
    st.warning("No currency pairs found in FX_DW.CONSUMPTION.DIM_PAIR yet.")
    st.stop()

selected_pair = st.selectbox("Currency pair", pairs)

history = session.sql(f"""
    SELECT
        f.date_key AS RATE_DATE,
        f.exchange_rate AS EXCHANGE_RATE,
        f.inverse_rate AS INVERSE_RATE,
        f.daily_pct_change AS DAILY_PCT_CHANGE
    FROM FX_DW.CONSUMPTION.FCT_FX_RATES f
    JOIN FX_DW.CONSUMPTION.DIM_PAIR p
      ON f.pair_key = p.pair_key
    WHERE p.pair_symbol = '{selected_pair}'
    ORDER BY f.date_key
""").to_pandas()

if not history.empty:
    latest = history.iloc[-1]
    pct = latest["DAILY_PCT_CHANGE"]
    st.metric(
        label=selected_pair,
        value=f"{latest['EXCHANGE_RATE']:.4f}",
        delta=None if pct != pct else f"{pct:.2f}%"
    )
    st.line_chart(history.set_index("RATE_DATE")["EXCHANGE_RATE"])
    st.dataframe(history, use_container_width=True)
