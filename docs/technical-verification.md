# Technical verification provenance — v2.31

This page summarizes **existing verification performed on 27 November 2026**, reviewed against the public download for the GitHub mirror on **28 November 2026 (WIB)**. No new compilation, backtest or forward test was run for this publication.

## Identity of the mirrored source

| Item | Value |
| --- | --- |
| Official publication | [MQL5 CodeBase #80121](https://www.mql5.com/en/code/80121) |
| Version | 2.31 |
| Filename | `GSLP_Active_Research_EA.mq5` |
| File size | 89,341 bytes |
| SHA-256 | `c22ad0d735611deabfe36a62a42562848147e3fb0ec07117dbef8d3219f57c25` |
| Dependencies | Standard MT5 `Trade/Trade.mqh`, `Trade/PositionInfo.mqh`, `Trade/OrderInfo.mqh` |

The downloaded public source matches the source hash in the earlier compile manifest. Custom modules are embedded. The source was not modified for the mirror.

## Prior compilation evidence

The previously saved compile manifest is timestamped **2026-11-27 04:12:39.392 UTC**. Its source hash matches the public file above. The corresponding native compiler log ends:

```text
Result: 0 errors, 0 warnings, 5809 ms elapsed, cpu='X64 Regular'
```

The observed MetaEditor process exit code was 1; the successful native result line and produced EX5 establish successful compilation in this record. The prior EX5 SHA-256 is `bae4b0566fc87307c02481d735e91465a4cc2f8a3232d60d2b5ba1b961f7ce08`. This repository does not claim to supply a newly compiled binary.

## Recorded MQL5 validation

The saved publication record links to [validation revision 475341](https://www.mql5.com/en/code/80121/475341#!tab=test) and records **Validation completed with no errors**, error count **0**. Site-displayed times were 27 November 2026, 04:20:06–04:21:13; their timezone was not independently established here.

The recorded validator runs include EURUSD H1 netting with 10 trades and GBPUSD M30 netting with 15 trades. XAUUSD D1 and EURUSD M1 recorded no operations. The authenticated validator view was not independently revisited during this mirror; this section reports the existing publication record.

## Prior native technical runs

All runs used an isolated portable MetaQuotes-Demo Strategy Tester in netting mode, 10,000 initial account units, leverage 1:100 and 50 ms delay. Strategy inputs were source-default trend pullback, 1.5 mean-true-range stop, 1.5R target and 0.5% risk. The dashboard was disabled and each audit run identifier differed. These were historical simulations.

| Version / test | Account currency | Closed positions | Native net | Modeled net | Modeled PF |
| --- | --- | ---: | ---: | ---: | ---: |
| v2.31 EURUSD H1 | USD | 41 | 97.81 | −171.65 | 0.856415 |
| v2.31 EURUSD H1 | EUR | 41 | 90.57 | −188.50 | 0.842462 |
| v2.30 XAUUSD M5 baseline | USD | 103 | 138.15 | −38.97 | 0.986993 |
| v2.31 XAUUSD M5 regression | USD | 103 | 138.15 | −38.97 | 0.986993 |

- **EURUSD H1:** 1 January–1 April 2026, end exclusive, generated every-tick model (`0`). These establish chart/account-currency compatibility, not real-tick performance.
- **XAUUSD M5:** 1–25 November 2026, end exclusive, real-tick model (`4`). The earlier verification found all 206 exported deal rows identical between builds after excluding only run ID. It also matched 412 native HTML trade/order rows, including SL/TP values.

The recorded verification reconciled all 17 executed inputs, unique deal IDs, closed position lifecycles, native profit, supplemental commission, estimated slippage, modeled net and modeled PF. It found zero targeted initialization, runtime or invalid-order errors in these four runs.

## Scope of the conclusion

The evidence supports the documented compatibility correction and matched gold regression. **Every short run above was negative after modeled costs.** It does not establish profitability, all-broker compatibility or safe autonomous operation in every circumstance. The longer [v2.30 research losses](research-results.md) and the missing-SL/TP-restoration limitation remain relevant.

Raw account configuration and private terminal records are not part of this public repository. This page is a readable summary of the checked prior records, not a newly generated tester report.
