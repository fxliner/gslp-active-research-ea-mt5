# Parameter reference — v2.31

The single-file [public source](../src/GSLP_Active_Research_EA.mq5) contains exactly **17 inputs**, excluding the four group headings. The values below were checked against that source.

| Input | Source default | Meaning |
| --- | --- | --- |
| `ActiveSignalEngine` | `ACTIVE_TREND_PULLBACK` (`0`) | One engine: `0` trend pullback, `1` channel breakout, `2` sweep and reclaim. |
| `ActiveStopATR` | `1.50` | Stop-distance multiplier of the prior 14-bar arithmetic mean true range. |
| `FinalTargetR` | `1.50` | Target distance divided by initial stop distance. |
| `RiskPercent` | `0.50` | Equity percentage budget per entry, including estimated costs. |
| `DailyLossLimitPct` | `3.00` | Daily equity-loss threshold that blocks new entries. |
| `MaxSpreadPoints` | `100` | Maximum entry spread in broker points. |
| `BrokerClock` | `BROKER_EU_DST` (`1`) | Broker-time convention: fixed UTC (`0`) or European DST (`1`). |
| `BrokerWinterUTCOffsetHours` | `2` | Broker server's winter UTC offset in hours. |
| `MagicNumber` | `210931230` | EA activity identifier used with symbol/account ownership checks. |
| `EnableTrading` | `true` | Enables entry logic when the other gates permit it. |
| `AllowLiveTrading` | `false` | Keeps real-account trading disabled by default. Tester/demo operation remains possible. |
| `ShowDashboard` | `true` | Displays the chart dashboard when rendering is applicable. |
| `EstCommissionPerLotRT` | `7.0` | Estimated round-turn commission per lot, in account-currency units. |
| `EstSlippagePointsPerSide` | `10` | Estimated adverse slippage per fill, in broker points. |
| `TesterCostModel` | `true` | Enables the tester-only supplemental virtual cost ledger. |
| `ResearchRunId` | `"active"` | Audit-output label; use a distinct value for each experiment. |
| `VerboseLogs` | `false` | Enables additional diagnostic messages. |

## Calculation details

The active stop model averages true range over the 14 bars preceding the trigger candle. It is an arithmetic mean, not an assertion that this output matches a Wilder-smoothed ATR indicator. The pullback's EMA20/50 calculation uses a fixed finite history window and can differ from an indefinitely seeded native `iMA`.

`FinalTargetR` describes geometry. Actual net outcomes depend on spread, fees, swap, slippage, gaps and fills. The source defaults to **1.5R**, while the published long-period diagnostic figures used **2R**.

`EstCommissionPerLotRT=7.0` means 7 USD on a USD account, or 7 EUR on a EUR account. The input is not automatic currency conversion. Verify broker point size and contract specifications before interpreting spread or slippage values.

## Fixed policies

These policies are source constants rather than additional visible inputs:

- Channel lookback: 12 bars; mean true-range period: 14.
- One open position within the current symbol/magic scope.
- Maximum spread-to-stop ratio: 15%; maximum quote age: 30 seconds.
- Maximum free-margin allocation for sizing: 50%.
- London and New York entry windows, adjusted for the respective daylight-saving rules.
- Daily/session trade-count and consecutive-loss caps are disabled.
- Calendar-news filter, fixed US macro pause and end-of-day forced close are disabled.
- Partial closing, breakeven, trailing and loss-driven lot escalation are inactive.

The daily loss guard stops new entries. It does not close an existing position, guarantee a precise loss ceiling or constrain cumulative drawdown to the daily threshold.

## Supplied presets

| File | Difference from the 17 source defaults |
| --- | --- |
| [source-defaults.set](../presets/source-defaults.set) | None. |
| [pullback-2r-diagnostic.set](../presets/pullback-2r-diagnostic.set) | `FinalTargetR=2.00`; `ResearchRunId=github_pullback_2r_diagnostic`. |

Both retain `AllowLiveTrading=false`. These convenience presets do not include broker data, dates, deposit, leverage, tick model or delay. They have not been loaded in a new terminal test for this mirror. Confirm values in the tester Inputs panel before use.
