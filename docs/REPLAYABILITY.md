# Replayability ideas: documented, not built (evaluate after the jam)

Blitzo, build 135: replayability 6.5/10. Every run starts the same, and an upgraded kitchen gets comfortable. Nothing below is in the code. Each needs Duff's call.

## 1. Daily seed
- One deal per calendar day, the same for everyone. Today the game seeds `game.rng` with `randomize()` on launch; a daily run would seed from the date (for example a hash of `YYYY-MM-DD`). `tools/event_schedule.gd` already shows a seed fixes every twist and ticket.
- Shows: "TODAY'S WEEK: Tue cross-prep, Thu bus tour…" on the title, plus best grade today.
- Open questions: the daily run would need its own save slot apart from the normal week. Pace and house-ease settings change the deal, so a daily run would pin them to NORMAL / 0 to be fair.
- Cost: small (seed and title row), plus a save slot.

## 2. Alternate starting crew
- Start the week with a different pair: for example MO + JO (no DEV) or DEV with one perk pre-earned. This uses the existing `cook_perks` and `hires`; there's no new cook art.
- Risk: service 1's guided opening assumes DEV at GRILL and MO at FRY. It would need a variant or stay DEV + MO for the first week.
- Cost: medium (guide copy, test fixtures, balance runs per crew).

## 3. Permanent unlocks
- Winning a week unlocks something for later weeks: a cosmetic (apron colour), a starting perk choice, or a fourth shop row. The `weeks_won` setting already counts wins on the phone.
- Risk: unlocks that change power make later weeks easier, which is the comfort problem again. Prefer choices to power.
- Cost: medium. Unlock list, title or shop UI, a save field.

## 4. Rotating shop
- Each week's shop shows a subset (for example 4 of the 11 upgrades, re-rolled per week), so no two kitchens end up the same. Prices and items stay as they are.
- Risk: a week without THIRD COOK or SERVER TRAY may be much harder. Pin those two and rotate the rest.
- Cost: small to medium. A `shown()` filter seeded per week, plus a shop line explaining the rotation.

## Suggested order after the jam
Daily seed, then rotating shop (both fight "every run is the same" without adding power), then alternate crew, then unlocks.
