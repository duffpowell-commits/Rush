# Services 4–6 paired benchmark (build 125 rules)

Base: PR #53 `7944ddce98eec45b20e093ecb5b211e5f862d91e`. No balance change.
The recorded build 125 results used Godot 4.7.2.
On `main`, use Godot 4.8 to run `godot --headless --path . --script tools/service46_benchmark.gd`.
The [raw rows](service46.csv) contain all 72 attempts (12 matched seeds × 3 services × 2 shop policies).

Independent services, normal pace, default clocks/stress/AP, no inherited perks or Chef Challenge, $150 starting bank in each attempt. The stock greedy bot does not RUSH. The shop policy spends all $150 on Jo ($45), Heat Lamps ($40), Server Tray ($30), Family Meal ($35), available legally by service 4. No-shop holds the same bank. The stage is started directly, not a claim that a human could bank $150 by that stage. The paired seed controls the RNG; upgrades may alter the subsequent action path. Cash is end-of-service bank including tips and grade bonus for survivors only; lost runs clear the save. Walks are table walkouts, not cook steps. Peak stress is the largest observed cook stress after bot actions or END TURN. No cook quit in any attempt.

| Service | Shop | Completed / 12 | Grade counts | Mean walks | Mean peak stress (cap) | Mean burns | Mean ending cash, survivors |
|---|---|---:|---|---:|---:|---:|---:|
| 4 | None | 6 | B1 C1 D4 F6 | 2.17 | 3.17 (6) | 0.75 | $222.67 |
| 4 | Jo + lamps + tray + meal | 11 | A+3 A4 C2 D2 F1 | 0.75 | 1.08 (7) | 0.25 | $103.36 |
| 5 | None | 1 | D1 F11 | 2.92 | 3.83 (6) | 1.50 | $225.00 |
| 5 | Jo + lamps + tray + meal | 10 | A+2 A2 B3 C2 D1 F2 | 0.92 | 1.50 (7) | 0.17 | $114.10 |
| 6 | None | 0 | F12 | 3.00 | 4.08 (6) | 1.83 | — |
| 6 | Jo + lamps + tray + meal | 7 | A+2 A2 C3 F5 | 1.50 | 2.33 (7) | 0.25 | $116.86 |

The no-shop greedy bot falls sharply after service 4; the four affordable upgrades improve completion from 7/36 to 28/36 and reduce stress, burns and walks. Service 6 remains difficult even with this kit. These measurements are policy-specific, not a human gameplay rating or a recommendation to rebalance. An actual campaign, alternate shopping priorities, earned perks, deliberate RUSH and adaptive challenge may produce different results.
