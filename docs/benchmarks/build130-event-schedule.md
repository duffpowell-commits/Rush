# Build 130: where did cross-prep go? (Nov 30)

Blitzo, build 130 (8.5/10): S5 B 12/12, S6 A+ 13/13, S7 A 16/16, and **no cross-prep from S4 through part of S8**.

**Answer: it's randomized, not absent and not hidden. No regression.** Each service from S4 rolls one of seven twists with equal odds
(`Kitchen.start`: `EVENT_IDS[rng.randi_range(0, 6)]`; S2 rolls VIP/critic, S1 and S3 none). Cross-prep is 1 in 7. Going S4-S7
without it happens **54%** of the time; S4-S8, **47%**. Blitzo's night was the common case. No code change made to the schedule.

## Same schedule as build 128

`kitchen.gd` is byte-identical between build 128 (`809d66f`) and build 130 (`6655d3a`), and build 130's `game.gd` adds no
random draws. Measured rather than assumed:

- `tools/event_schedule.gd`: the real game scene's `_new_service()` for services 1-8, 5,000 game seeds, both builds. Every
  row (seed, service, twist, ticket count, cross-prep dishes, SHA-256 of the full deal: arrivals, tables, clocks, dishes,
  ingredient flags) hashed into one digest. Build 128, build 130 and this branch all give
  `e6d09d9b0a1ecf0f3091a2f7fef71405578ba9a89dae63f629bfdd719612e66c` (40,000 identical deals). CI now checks it.

| Service | Cross-prep share (5,000 seeds) | Avg dishes needing PREP when it rolls |
|---|---:|---:|
| 4 | 13.9% | 5.6 |
| 5 | 13.9% | 6.7 |
| 6 | 14.8% | 7.2 |
| 7 | 14.0% | 8.5 |
| 8 | 14.1% | 8.9 |

First service with cross-prep: S4 697, S5 601, S6 537, S7 457, S8 371, none through S8 2,337 (of 5,000).

## Continuous natural campaigns (real taps, both builds)

`tests/natural_campaign.gd`: one continuous night per seed, S1 to S8, through the real tap and button handlers. No forced
events, no debug cash, no TUNE edits; the shop buys what it can afford in a fixed order; a loss ends the night. 40 matched
seeds on build 128 and on this branch: every row identical apart from the build-130-only "cue seen" column
([build 128](build128-campaign-natural.txt), [this branch](build130-campaign.txt), diffed in CI).

- 17/40 nights reached S8. **9 of those 17 never saw cross-prep** (seeds 3, 16, 17, 21, 24, 33, 37, 39, 40). Of 18 nights
  that reached S7, 10 had none from S4 to S7.
- Cross-prep rolled in 16 services. The live guidance showed in all 16, and the bot made exactly as many PREP actions as there
  were marked dishes every time (nothing hidden or stuck). 3 of 16 lost, vs 19 of 108 other S4+ services: same bot policy,
  descriptive only.
- The late-service AP benchmark (`tools/cross_prep_benchmark.gd`, 342 rows) is still byte-identical to build 128.

## Not changed

Event odds, ticket generation, AP, prices, perks, grades, save format v9. Forcing cross-prep (or weighting it) would be a
design change for Duff to call, not a fix. If he wants every player to meet it, options: guarantee it once in S4-S6,
or drop the repeat odds of the twist just played. Neither is built.
