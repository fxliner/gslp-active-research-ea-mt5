# Published research results and limitations

**Verdict: RESEARCH ONLY.** The experiments described below do not establish positive expectancy after costs. These are existing historical results reviewed for the GitHub publication on **28 November 2026 (WIB)**; no new performance test was run for this mirror.

Primary public reference: [GSLP Active Research EA, MQL5 CodeBase #80121](https://www.mql5.com/en/code/80121).

## Long-period diagnostic experiment — v2.30, pullback 2R

The following table describes the earlier **v2.30 Trend Pullback with a 2R target**. The mirrored source is **v2.31**, whose default target is **1.5R**. These version and parameter differences must remain attached to any reuse of the figures.

| Setting | Recorded configuration |
| --- | --- |
| Broker/data reference | MetaQuotes-Demo |
| Instrument/timeframe | XAUUSD M5 |
| Test interval | 1 June 2025 to 25 November 2026; end date exclusive |
| Initial balance | USD 10,000 |
| Leverage | 1:100 |
| Risk budget | 0.5% of equity per entry |
| Entry/exit configuration | Trend Pullback; 1.5 prior mean-true-range stop; 2R target |
| Native tick evidence | MT5 reports recorded 100% real ticks |
| Native execution delay | 50 ms |
| Commission model | USD 7 per lot, round turn |
| Slippage model | 10 broker points per fill |

| Result | Recorded value |
| --- | ---: |
| Completed positions | 1,800 |
| Average entries per month | 101.12 |
| Native net result | −USD 2,700.20 |
| Net after supplemental modeled costs | −USD 5,540.87 |
| Profit factor after modeled costs | 0.8756 |
| Native equity drawdown | 46.94% |
| EA-observed cost-model drawdown | 64.74% |

More activity did not produce a positive result. All six tested strategy/target combinations lost money after modeled costs in training. The 2R pullback was retained as a diagnostic candidate, not a successful trading recommendation.

## Chronology and selection limits

The project records training from **1 June 2025 to 1 January 2026**, then a later historical evaluation from **1 January 2026 to 25 November 2026**, with end dates exclusive. The full-period result above is a separate continuous test; it is not the arithmetic sum of independently initialized training and later tests.

Although the diagnostic selection was locked within that comparison, the later historical period had already been seen in other research. It is therefore **not an untouched holdout**. There is no new forward result or independent three-broker robustness demonstration supporting this release.

## How modeled costs differ from native results

The tester ledger supplements native deal costs up to the stated commission allowance and adds a monetary estimate of adverse slippage. It reduces the effective equity and free margin that the EA uses for sizing and its daily guard.

The ledger **does not change native fill prices or debit the tester's actual balance**. Modeled equity drawdown is therefore a separate measurement from the native report's equity drawdown. Do not substitute one for the other. Native spread and native fees must be reconciled before applying additional costs; do not subtract the same component twice.

The 2R target is a stop/target distance ratio. It is not a guaranteed realized payoff ratio or a statement about net trade expectancy.

## What v2.31 changed

Version 2.31 removes the former Gold/M5 and USD-only initialization restrictions. It uses the attached chart and account-currency calculations while retaining the signal, sizing, stop and risk rules and all 17 input defaults. This is a compatibility correction.

Existing short technical tests found the same XAUUSD M5 sequence between the compared v2.30 and v2.31 builds. Those tests were also negative after modeled costs. See [technical verification](technical-verification.md) for the actual tested periods, tick models and results.

## Practical boundaries

The daily equity-loss threshold blocks new entries rather than closing an existing position. SL/TP removed after entry are not restored automatically. Broker contracts, minimum volume, server time, history quality, execution and gaps can change results.

Future experiments should register the hypothesis and costs before examining new data, keep versions and presets fixed, preserve native and modeled outputs, and evaluate genuinely new periods before any claim of improvement.
