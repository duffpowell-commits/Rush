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
| CAKE (COLD) | none: a cake on a prep turn skips it | — | steak strips, GRILL |

Every dish preps at the **same station** as before, so walks and AP don't move. The only rule change is that cake is exempt (Duff picked rule B below: cake skips). Names are short so a ticket card reads at 10 px or more ("GARLIC BUTTER: COLD" at 10, others 11-12); a longer "PARMESAN & HERBS" or "LEMON & PARSLEY" fell to 8 px.

## Numbers (same greedy bot, old pairings vs new)

**Forced CROSS PREP, services 4-6, 500 seeds per cell** (`tools/prep_pairing_benchmark.gd`; seeds 1-100 are in [old](cross-prep-forced-old.csv) / [new](cross-prep-forced-new.csv), seeds 101-500 were run the same way). Corrected Dec 1 after fresh-eyes review: the first version of this table came from a run before the names were shortened.

| Cake rule | S4 no-shop | S4 shop | S5 no-shop | S5 shop | S6 no-shop | S6 shop | Shop, S4-6 pooled | Prep dishes / service S4, S5, S6 |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| Old: cake takes steak strips | 47.0% | 93.8% | 8.6% | 81.6% | 4.2% | 76.2% | 83.9% ±1.9 | 5.66, 6.64, 7.17 |
| A: cake passes its turn on | 45.2% | 93.2% | 8.4% | 78.0% | 3.2% | 71.2% | 80.8% ±2.0 | 5.60, 6.58, 7.11 |
| **B: cake just skips (Duff's pick, built)** | 47.0% | 93.4% | 9.6% | 80.4% | 4.6% | 74.8% | 82.9% ±1.9 | 4.96, 5.77, 6.25 |
| C: passes on + cake keeps its minute | 45.8% | 93.2% | 8.8% | 78.0% | 3.2% | 72.4% | 81.2% ±2.0 | 5.60, 6.58, 7.11 |

(± is the 95% interval.) A keeps the prep count (-1%) but late shop-kit services come out about **3 points harder** (S5 -3.6, S6 -5.0): each cell is inside its interval, but they all lean the same way. B keeps difficulty (every cell within 1.6 points) but has about **13% fewer** prep dishes. C adds the cake's minute back and changes little. Walk AP and work AP are within about 1 AP in every variant. **Duff picked B (Dec 1)**: difficulty matches the old pairings; prep dishes are fewer because cake's turns are skipped, the same every-third-dish rule otherwise.

- **Natural schedule** (`tools/event_schedule.gd`, 5,000 seeds × S1-8): the twist roll is identical (EVENTS DIGEST `c65237ed…5c039eec`, both builds). Only prep nights' deals change; average prep dishes 5.64→4.99 (S4) … 8.94→7.85 (S8), from cake's skipped turns.
- **Late-service CSV** (342 rows): 26 rows change, all prep nights. Prep-case survival: no-shop 7→6, shop 21→20 of 25 each.
- **40 continuous real-tap nights:** 18 complete service 8 (was 17); 18 reach it in both. Other rows differ by a few dollars of tips on prep nights.

No tuning changed. The debut stays at service 4 (`Kitchen.start`, `n >= 4`), and `prep_every` stays 3.
