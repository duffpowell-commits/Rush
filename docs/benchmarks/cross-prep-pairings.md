# Dish-specific CROSS PREP pairings: balance check (Dec 1)

Duff: replace station-wide ingredients with dish pairings; cake must never need steak; keep the S4 debut, the action economy and the prep frequency, and quantify any change.

## Pairings

| Dish (station) | Ingredient | Prepped at | Before (per station) |
|---|---|---|---|
| BURGER (GRILL) | BLUE CHEESE | COLD | blue cheese, COLD |
| STEAK (GRILL) | GARLIC BUTTER | COLD | blue cheese, COLD |
| FRIES (FRY) | CHEESE SAUCE | SAUTE | garlic butter, SAUTE |
| WINGS (FRY) | HOT SAUCE | SAUTE | garlic butter, SAUTE |
| PASTA (SAUTE) | PARMESAN | COLD | blue cheese, COLD |
| SCAMPI (SAUTE) | LEMON | COLD | blue cheese, COLD |
| SALAD (COLD) | STEAK STRIPS | GRILL | steak strips, GRILL |
| CAKE (COLD) | none: its prep turn passes to the next dish | — | steak strips, GRILL |

Every dish preps at the **same station** as before, so walks and AP don't move. The only rule change is that cake is exempt. Names are short so a ticket card reads at 10 px or more ("GARLIC BUTTER: COLD" at 10, others 11-12); a longer "PARMESAN & HERBS" or "LEMON & PARSLEY" fell to 8 px.

## Numbers (same greedy bot, old pairings vs new)
- **Forced CROSS PREP**, services 4-6, 100 seeds × no-shop / shop kit (`tools/prep_pairing_benchmark.gd`; [old](cross-prep-forced-old.csv), [new](cross-prep-forced-new.csv)). Survived old → new: S4 46→51 / 91→93, S5 12→12 / 82→81, S6 2→8 / 70→69. Walk AP, work AP and walks are within noise. Prep dishes per service fall about 1% (5.67→5.62 at S4, 7.18→7.12 at S6): a cake at the very end of a night has no next dish to pass its turn to.
- **Natural schedule** (`tools/event_schedule.gd`, 5,000 seeds × S1-8): the twist roll is identical (EVENTS DIGEST `c65237ed…5c039eec`, both builds). Only prep nights' deals change; average prep dishes 5.64→5.60 (S4) … 8.94→8.87 (S8).
- **Late-service CSV** (342 rows): 22 rows change, all prep nights. Prep-case survival: no-shop 7→6, shop 21→21 of 25 each.
- **40 continuous real-tap nights**: 18 reach S8 (was 17); other rows differ by a couple of dollars of tips on prep nights.

No tuning changed. The debut stays at service 4 (`Kitchen.start`, `n >= 4`), and `prep_every` stays 3.
