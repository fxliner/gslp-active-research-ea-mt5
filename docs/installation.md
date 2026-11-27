# Installation and first research run

## Requirements

- MetaTrader 5 and its MetaEditor.
- Historical data for the selected symbol and timeframe.
- The standard MT5 library: `Trade/Trade.mqh`, `Trade/PositionInfo.mqh` and `Trade/OrderInfo.mqh`.

Custom modules are embedded in [GSLP_Active_Research_EA.mq5](../src/GSLP_Active_Research_EA.mq5). No separately downloaded custom MQH files, DLLs or WebRequest allowlist are required by this source. This is an MT5 EA, not an MT4 indicator.

## Compile the source

1. Download the MQ5 file from this repository or the [official CodeBase publication](https://www.mql5.com/en/code/80121).
2. In MetaTrader 5, choose **File → Open Data Folder**.
3. Place it in `MQL5/Experts/GSLP_Active_Research/`.
4. Open the file in the matching MetaEditor and select **Compile**. Review the current compiler output.
5. Refresh **Navigator → Expert Advisors** if the compiled EA is not listed.

The public source hash is recorded in [technical verification](technical-verification.md). Existing compilation evidence was checked, but this mirror does not supply a newly compiled binary.

## Configure a first Strategy Tester run

Open **View → Strategy Tester**, select this EA and choose a single historical test. The original research reference is XAUUSD M5, a USD 10,000 initial balance and leverage 1:100. Your broker's gold symbol may have a suffix or a different name. Version 2.31 also accepts other chart symbols/timeframes and account currencies; treat those as separate experiments.

Use **Every tick based on real ticks** when the required history is available. Verify the actual report's data coverage rather than relying on the model label alone. Set an explicit date interval and record the execution delay. The long-period published experiment used 50 ms.

Review the [parameters](parameters.md) before starting:

- `AllowLiveTrading=false` is the unchanged default.
- `EnableTrading=true` permits simulated entries in the tester. On an attached demo chart it can also permit actual demo orders.
- `BrokerClock` and winter UTC offset must describe the broker's historical server clock.
- `EstCommissionPerLotRT` is in the test account currency. A value of 7 is not automatically converted from USD.
- Spread and slippage settings use **broker points**, which need not equal pips.

The optional [source-default preset](../presets/source-defaults.set) reproduces the 17 visible source defaults. The [2R diagnostic preset](../presets/pullback-2r-diagnostic.set) changes `FinalTargetR` to 2.00 and uses a distinct research identifier. These are input examples for v2.31, not a claim of exact reproduction of the earlier v2.30 research run. Check the displayed inputs after loading either file.

## Save the evidence

Save the native tester report and the EA's audit files. In Strategy Tester, `OnTester()` writes:

- `GSLP230_<ResearchRunId>_deals.csv`
- `GSLP230_<ResearchRunId>_summary.json`

The `GSLP230_` filename prefix is retained in v2.31 for compatibility. Files are written to the tester agent's file sandbox, normally its `MQL5/Files` directory. The run identifier is limited to letters, digits, underscore and hyphen, with a maximum of 48 accepted characters. Use a different identifier per experiment because the same filenames can be overwritten.

Record the source hash, exact input values, terminal build, broker, symbol specification, account currency, test dates, tick model and native delay alongside the exports. Compare native P&L and modeled P&L separately.

## If no trades appear

Confirm that trading is enabled in the test, the required history is available, and the chosen entry model actually produces signals. Check the dashboard/logs for session, spread, quote freshness, minimum-volume, ownership, recovery or margin restrictions. The pullback model needs sufficient EMA history: its source requests 202 bars. Initialization alone does not guarantee entries.

The daily-loss lock blocks new entries; it is not an emergency close. Missing SL/TP restoration after entry is not implemented. Review [research limitations](research-results.md) before changing strategy or risk inputs.
