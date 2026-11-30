# Build 128 late-service wall — matched verification

Blitzo's build 128 feedback: B on Services 3 and 4, one walk in S4, cross-prep in S5 was the first difficulty wall. This is owner-reported play, not an automated rating.

Cross-prep is an event from S4 onward, not guaranteed in S5. Every configured Nth dish (default 3, starting with the first) needs an ingredient from a different station. Its table receives one extra minute. PREP costs one AP (or the cook's available shared free PREP perk), uses no pan and needs no carrying. The original dish still costs FIRE, PLATE and RUN; walks also cost AP. The contextual hint is presentation-only, derived from live saved `needs`/`prepped` flags; no new save flag or cost change.

## Independent matched services

`tools/cross_prep_benchmark.gd`, 56 fixed seeds per S4–6, two policies per seed (no purchased kit, and $150 fixed budget purchasing Jo, Heat Lamps, Server Tray, Family Meal), no earned perks. Same deterministic greedy policy, adjacent walks, no RUSH. Six deliberate idle cases. All **342 rows** were byte-identical against exact build 128 (`809d66f595d77d0ddd3943a418a15769532abf2b`). CSV is [here](build128-cross-prep.csv). This isolates late services, not a prediction of human skill or campaign survival.

| Service | No shop: survived / 56 | Shop: survived / 56 | Shop avg walks | Shop avg move AP | Shop avg work AP |
|---|---:|---:|---:|---:|---:|
| 4 | 31 | 53 | 0.55 | 21.80 | 44.59 |
| 5 | 7 | 45 | 1.14 | 23.77 | 49.71 |
| 6 | 2 | 39 | 1.45 | 25.45 | 51.73 |

Shop subset of cross-prep events vs other events (not a causal matched-event comparison; small event subsets):

| Service | Prep cases survived | Mean PREP actions | Move AP prep / other | Work AP prep / other |
|---|---:|---:|---:|---:|
| 4 | 11/12 | 5.58 | 26.67 / 20.48 | 46.50 / 44.07 |
| 5 | 8/9 | 6.78 | 32.22 / 22.15 | 56.44 / 48.43 |
| 6 | 2/4 | 7.00 | 31.25 / 25.00 | 56.25 / 51.38 |

S5 cross-prep shop cases use about 10 more walking AP and 8 more work AP than other S5 events under this policy. PREP adds useful work and detours, not just a longer timer. Normal AP supply, stress, price, clock, perk and grade formulas remain unchanged. No recommendation to increase AP without Duff's approval. All six idle cases hit the existing loss cap.

## Continuous normal-input campaign

The same input-handler replay was run on both builds with seeds 1, 7, 13, 23, 55, 71, 99, 202, 404, 456, 777. Each recorded service, shop purchase, failure and completed-loss check matched exactly. [Campaign records](build128-cross-prep-campaign.txt). Only seed 202 survived all six under the greedy policy; seed 1 survived S5 then lost S6; seed 404 lost at a naturally occurring S5 cross-prep event (9/13 out, 3 walks). Others lost earlier. No cherry-picking these losses as successful runs.

Seed 202 purchases: Jo, Server Tray, Heat Lamps, Family Meal, Entree Tray. S1 A+ 3/3, S2 A+ 5/5, S3 B 9/9, S4 A 11/11, S5 C 13/14 (one walk), S6 A+ 15/15. Separate late idle run with earned kit hit 3/3 walks and cleared the save. S5 was grill-on-the-fritz and S6 heat wave for this seed, so the natural cross-prep first-trigger fixture separately tests that mechanic.
