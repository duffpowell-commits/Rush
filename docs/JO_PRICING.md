# Jo pricing experiment (RUSH-JO-001, Dec 3): BOT SIM results

**These are greedy-bot simulation numbers, not playtests. Nothing here says how Jo feels to a person.**

Base: 09c6635 (PR #62 head, frozen; this branch only adds files). Shipping Jo there: THIRD COOK (`temp`),
$45, no unlock gate (buyable in Monday's shop, works from Tuesday), stays all week, never walks out.

## How it was run
- `tools/jo_pricing_sim.gd` plays the Mon-Sat week with the real kitchen rules (setup, income, house ease,
  chef pressure, walk-outs, MVP perk pick all copied from or calling game.gd at PACE NORMAL). Jo's price and
  earliest shop level are sim parameters only. "Wednesday unlock" = buyable in the shop after Tuesday.
- 300 campaign seeds per cell, the same seeds and the same deal per (seed, day, attempt) in every cell.
- Two modes: **strict** (a lost service ends the week) and **3 retries** (RETRY SERVICE keeps bank and kit).
- Strategies: **save** = buy nothing until Jo, Jo at the first chance, then equipment. **equip** = buy every
  affordable piece of equipment, then Jo once affordable. **nojo** = equipment only.
  (a) and (c) were meant to differ, so (a) is "equipment first, then Jo once affordable", as briefed.
- Payback day: first day where cumulative income (tips + grade bonus) minus the same seed's no-Jo income
  covers Jo's price. Counted from Monday, so what saving costs on Mon/Tue counts against Jo.
- Analysis: `tools/jo_pricing_analyze.py`. Data: `docs/jo_pricing/summary.csv`, `days.csv` (per-day means),
  `raw_days.csv.gz` (every campaign day).

## Results (300 seeds)

Strict (a loss ends the week):

| cell | week won | Jo by | week $ mean | worst-10% $ | score | A/A+ days | walks | payback by Fri | payback by Sat |
|---|---|---|---|---|---|---|---|---|---|
| no Jo | 25.7% | - | 320 | 125 | 88.1 | 58.6% | 3.80 | - | - |
| $45 Tue save (ship) | 54.7% | Tue | 485 | 210 | 91.9 | 73.4% | 2.70 | 72% | 75% |
| $45 Tue equip (ship) | 41.0% | 41% of seeds, ~Thu | 383 | 125 | 88.9 | 62.3% | 3.32 | 25% | 29% |
| **$85 Wed save** | **44.7%** | Wed | **445** | **183** | 91.2 | 71.2% | 3.03 | **48%** | **57%** |
| $100 Wed save | 43.0% | Wed | 436 | 177 | 91.2 | 71.3% | 3.04 | 42% | 50% |
| $115 Wed save | 39.7% | Wed/Thu | 424 | 171 | 91.3 | 71.4% | 3.07 | 34% | 41% |
| $85/100/115 Wed equip | 25.7% | never | 320 | 125 | 88.1 | 58.6% | 3.80 | - | - |

With 3 retries:

| cell | week won | week $ mean | worst-10% $ | score | A/A+ days | walks | payback by Fri | payback by Sat |
|---|---|---|---|---|---|---|---|---|
| no Jo | 97.3% | 525 | 438 | 83.2 | 51.2% | 6.84 | - | - |
| $45 Tue save (ship) | 100% | 629 | 546 | 90.8 | 73.0% | 3.31 | 75% | 91% |
| **$85 Wed save** | 100% | **607** | **528** | 89.8 | 70.4% | 3.89 | **19%** | **47%** |
| $100 Wed save | 100% | 605 | 520 | 89.9 | 70.3% | 4.01 | 8% | 36% |
| $115 Wed save | 100% | 603 | 514 | 89.8 | 70.2% | 4.19 | 4% | 22% |
| $85/100/115 Wed equip | 97.3% (= no Jo) | 525 | 438 | 83.2 | 51.2% | 6.84 | - | - |

Cook quits were 0 in every cell: the bot rests a cook two points from the cap, so this sim can't measure quits.

## What it says
1. **At $85 or more with a Wednesday gate, equipment-first never buys Jo** (0 of 300 seeds at every price):
   the gear list always eats the bank first. Jo becomes a deliberate save-up choice. At $45 the same
   strategy reached him on 41% of seeds.
2. **Saving for Jo beats no Jo at every tested price** on completion (strict +14 to +19 points), score
   (+3, or +6.7 with retries), A/A+ days (+12 to +19 points) and the worst 10% of weeks' income.
3. **Payback before Saturday: not met on most seeds at any tested price.** Best is $85: 48% of seeds strict,
   19% with retries. By that measure Jo is **not** "worth it" on the money alone; his case is completion and grades.
   Cheaper is better on every line: $85 > $100 > $115. Differences between neighbouring prices are near
   the noise (about ±3 points on a 300-seed rate); $85 vs $115 is clearer.
4. Saving has a worse downside on some seeds: the worst 10% of per-seed differences vs no Jo are about -$200
   strict (the save run lost early where the gear run didn't). With retries that shrinks to about -$5 at $85.
5. Every Wednesday price is a real nerf from shipping ($45, Tuesday): strict completion 55% to 45%, payback
   by Friday 72% to 48%.

## Recommendation (bot evidence only)
**$85, Wednesday earliest unlock.** It is the best of the three tested prices on every measure (completion,
income, worst-10% income, payback) while still taking Jo down from the shipping $45/Tuesday. Two caveats:
payback before Saturday holds on under half of seeds, and at $85 a buy-as-you-go player never reaches Jo,
so the shop should say he needs saving for. A human playtest is still needed before anyone calls him worth it.
