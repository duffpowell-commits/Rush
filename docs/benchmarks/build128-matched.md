# Build 128 matched-seed check

Baseline: PR #55, `809d66f595d77d0ddd3943a418a15769532abf2b`, complete reconstructed tree `d0357fade9a0097034653ce73c1186e567a92cfe` (34 changed blobs verified against GitHub; tree exists remotely). Candidate changes only input/presentation, help, tests and CI. No kitchen, upgrade, save or RNG changes.

`tests/next_service_counts.gd` ran with seeds 1, 7, 42, 123, 456, 999. All 18 CSV records were byte-identical between baseline and candidate: ticket counts, grades, served, walked, next-service preview, Chef pressure and house ease. See [matched rows](build128-matched.csv).

`tests/four_service_inputs.gd` seed 7 was also identical on the original tree and candidate. The candidate was run on a rendered 390×780 viewport; the baseline replay was headless. It invokes normal field tap and button handlers, with greedy decisions, not debug cash or direct gameplay mutation.

| Service | Grade | Served | Walked | Turns | Bank before purchases |
|---|---|---:|---:|---:|---:|
| 1 | A+ | 3/3 | 0 | 8 | 57 |
| 2 | B | 4/5 | 1 | 19 | 64 |
| 3 | A | 7/7 | 0 | 14 | 118 |
| 4 | A+ | 10/10 | 0 | 12 | 176 |

Purchased Jo, Server Tray, Heat Lamps and Family Meal at posted prices. Additional candidate attempts: seeds 1 and 456 completed four services; seeds 42, 123 and 999 lost at service 4 under this greedy policy. These are not player ratings or proof that every strategy wins. No balance retuning was made.
