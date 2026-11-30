# Build 124 vs build 126 follow-up — next-service ticket count

Matched six RNG seeds (1, 7, 42, 123, 456, 999), neutral pace/house history, fresh nights, deterministic greedy bot, first available MVP perk, no shop purchases. Run the same `tests/next_service_counts.gd` on both `a8e18df8d7e347a5e3f22cbd8059f71d64e05a03` (build 124) and this candidate. The script checks each next-service preview against the actual next deal and records the grade, served/walked, pressure and house ease. Both output exactly the same 18 rows ([CSV](build126-ticket-counts.csv)); no difference in ticket count, grade, walked, served, pressure or ease. A loss ends that run (seed 1 fails service 3, so its S3 preview is not a next-service deal).

- S1: 3 tickets in all six runs; S2: 5 tickets in all six.
- S3: 7, 8 or 9 tickets based on the service 2 result. A+ gives one extra pressure and shifts house ease down one; A shifts ease without earning the extra pressure. Seed 42 A+/A+/A = 3/5/9 and next preview 12, in both versions. Seed 7 A+/C/D = 3/5/7, both versions.
- Build 124 to build 126 baseline changes do not include kitchen rules or upgrade definitions. Candidate does not change these or the count formula. This evidence does not indicate an unintended regression. Leave balance alone.
