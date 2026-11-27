# GSLP Active Research EA — MetaTrader 5

**Three closed-bar entry models, transparent cost assumptions and inspectable research source.** Published by FXLINER / [ForexReview.top](https://forexreview.top/).

**Research only:** published historical experiments lost money after modeled trading costs. A profitable edge has not been demonstrated. Begin in Strategy Tester.

[Download the MQ5 source](src/GSLP_Active_Research_EA.mq5) · [Official MQL5 CodeBase](https://www.mql5.com/en/code/80121) · [Installation](docs/installation.md) · [Research results](docs/research-results.md)

![GSLP Active Research EA promotional illustration](images/hero.png)

*Promotional illustration from the official publication; not a native MetaTrader screenshot or performance evidence. Its “Open Source” artwork label does not expand the [recorded license scope](LICENSE_NOTES.md).*

## What this project contains

GSLP Active Research EA is a free public-source MetaTrader 5 Expert Advisor for comparing pullback, breakout and sweep hypotheses. The source here is an unchanged copy of the official **v2.31** publication. Custom modules are embedded in one MQ5 file; only the standard MT5 trading library is required.

Version 2.31 uses the attached chart symbol, timeframe and account currency. **XAUUSD M5 remains the historical research reference.** Compatibility on another chart does not establish a trading edge there.

## Choose one entry model

| Model | Closed-candle rule |
| --- | --- |
| Trend Pullback | An EMA20/50 trend, a candle touching EMA20, then a close beyond that pullback candle's high or low. |
| Channel Breakout | A close beyond a 12-bar channel, after the preceding close was inside its own earlier channel. |
| Sweep and Reclaim | A penetration of a 12-bar channel boundary, a close back inside, and a candle body pointing away from the swept boundary. |

One model operates at a time. Signals use completed candles, with one decision per new bar. Accepted signals use market execution and current bid/ask checks. The default stop distance is **1.5 times the prior 14-bar mean true range**, with a **1.5R** target. R describes a price-distance ratio, not guaranteed net reward after costs.

## Risk and execution controls

The default entry budget is 0.5% of equity, including estimated costs. The EA checks margin availability, spread, quote age, position ownership, recovery state and trade-server results. It permits one position within its symbol/magic scope and applies London/New York session rules with broker-clock and daylight-saving adjustments.

The 3% daily equity-loss setting blocks further entries; it does not immediately close an existing position or cap cumulative drawdown. Real-account trading is disabled by default. Demo trading can operate if the EA is attached and trading permissions are enabled.

This active research configuration has no martingale, grid or loss-driven lot escalation. Partial closing, breakeven, trailing, trade-count caps, loss-streak caps and calendar-news filtering are disabled. **Stops or targets deleted after entry are not restored automatically.**

## What the evidence shows

The published long-period **v2.30 pullback 2R diagnostic experiment** completed 1,800 positions. Its modeled result was **−USD 5,540.87**, with a modeled profit factor of **0.8756**. These figures do not describe the v2.31 default 1.5R configuration. Read the [full context, costs and limitations](docs/research-results.md).

Existing technical verification for the exact v2.31 source was reviewed for this mirror: the prior compiler record reports **0 errors and 0 warnings**, and matched gold regression checks preserved the earlier trade sequence. No new compilation, backtest or forward test was run for this GitHub publication. See [technical verification](docs/technical-verification.md).

## Start with a reproducible experiment

1. Follow the [installation guide](docs/installation.md) and compile the source in MetaEditor.
2. Select an instrument, timeframe, broker data and historical dates in Strategy Tester.
3. Review all [17 parameters](docs/parameters.md), especially account-currency commission, broker points and server time.
4. Preserve the native report and separate tester cost exports. Use a new run identifier for each experiment.

[Source-default inputs](presets/source-defaults.set) and a [pullback 2R diagnostic input example](presets/pullback-2r-diagnostic.set) are provided for convenience. They do not recreate the original historical binary or broker data.

## Developer resources

- [ForexReview.top](https://forexreview.top/) — research, trading tools and English guides.
- [ForexSignal24.com](https://forexsignal24.com/) — trading calculators and indicator resources.
- [DasarForex.top](https://dasarforex.top/) — Indonesian forex education.
- [FXLINER on MQL5](https://www.mql5.com/en/users/fxliner) — official publications and discussion.

For support, use the [CodeBase discussion](https://www.mql5.com/en/code/80121) or GitHub Issues with terminal build, symbol, timeframe and settings. Remove account identifiers from shared logs. Attribution is preserved in [THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt); see [license notes](LICENSE_NOTES.md) for its scope.
