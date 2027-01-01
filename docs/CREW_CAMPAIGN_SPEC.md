# Rush crew campaign

**Design draft for Duff.** Surviving cooks carry progression forward as the player builds a stronger line across weeks. What a lost week costs is still Duff’s decision. A cook who quits leaves a real vacancy. This document changes no rules in the running game. Duff decides the open questions before coding.

**Reading key.** Locked rules come from Duff’s December decisions, including the Dec 10 “RUSH — DIRECTOR CREATIVE LOCK” as cited in the independent review of PR #76. “Today” describes the linked source on main at `19dbbed5feeb028c40505b27c802bf89d43ccedc`. Proposals illustrate how the rules could work. Every new balance value, including any change to a current default, is open for Duff.

## The active crew

**Locked.** At most three cooks work the line. Starters and hires count alike. Each cook has a distinct personality and a specialty that develops through service.

**Today.** [Kitchen.start](../scripts/kitchen.gd) starts with Dev and Mo unless they have left. [The game screen](../scripts/game.gd) knows Dev, Mo and Jo by name for portraits, experience and perk choices.

**Proposal.** A cook taking a break still occupies a place under the cap. Track each cook by a lasting identity. Give the player a reason to recognize that cook on the next shift. For example, a calm grill specialist could handle pressure at a hot station differently from an impatient runner who excels at clearing the pass. These are examples only. Show the consequence before the player chooses a cook. Changing slots or sharing a specialty never transfers experience.

## Survivors and the next week

**Locked.** Surviving cooks retain their progression and carry forward. A new week belongs to the same campaign. The lock does not settle the cost of a lost week or the exact retention terms after a loss.

**Today.** [`new_week()`, `game_over()` and `_service_done()`](../scripts/game.gd) have different effects. NEW WEEK clears the run. A loss clears it before the player chooses what to do. Winning Saturday checkpoints into endless before counting the win. Best results live separately in settings.

**Proposed transitions**

| Player choice | What happens to this campaign |
| --- | --- |
| NEW WEEK after victory | Return to Monday with survivors and departures intact. Start a fresh weekly grade and walk record. Resolve any earned perk choice exactly once. |
| NEW WEEK after loss (proposal; Duff’s answer required) | Return to Monday with permanent departures intact. Survivor progression, carryover and any loss cost follow the rule Duff approves; keeping everything at no cost is not locked. |
| RETRY after loss | Restart the lost service. Proposed carryover of earned progress, prior completed grades, purchases and bank is subject to Duff’s decision on loss costs. Give no rewards for the failed attempt. Apply all committed departures before dealing. |
| KEEP COOKING after Saturday | Continue into the existing endless mode with the same crew history. Preserve the completed week without awarding its win again on reload. |
| CONTINUE | Resume the saved decision or turn, including a pending hire or perk choice. Never silently advance past a decision. |
| Confirm a fresh campaign | Use the existing [title discard confirmation](../scripts/title.gd) as the model. Explain the loss of campaign progress before clearing it. Cancelling keeps the campaign. |

**Open for Duff.** What does losing a week cost, and exactly what survivor progression and other campaign progress carry into NEW WEEK or RETRY after a loss? Which banked tips, kitchen upgrades, pressure, fatigue and supplies carry into Monday? How does an endless run return to a new campaign week? What ends a campaign besides a confirmed reset?

## Quitting is permanent

**Locked.** A cook who quits cannot return in that campaign. A rest or second wind is temporary. Before committing the turn, the player must see who will rest, who will quit and what action can still help.

**Today.** [Kitchen’s stress resolution](../scripts/kitchen.gd) distinguishes taking five from walking out. [The game](../scripts/game.gd) exempts temps and the last house cook from `gone`. RETRY omits `gone`, and an empty line can bring Dev back in `Kitchen.start`. [The current departure test](../tests/run_tests.gd) even expects that fallback.

**Proposal.** Record every committed departure with the turn result, including simultaneous quits and quits on the losing turn. Save a recoverable loss decision before showing it. Exclude departed identities from the roster, shop, pending perk awards and future deals. A move undo cannot cross END TURN. If the last cook leaves, route through hiring before service. A player without cash must have a viable recovery path without resurrecting anyone.

**Open for Duff.** The locked rule is “hiring is a decision, not free resurrection.” Should an empty or otherwise unplayable line get an emergency hire on credit or another recovery path? A no-cost hire would loosen that locked rule and needs Duff’s explicit approval. Decide the terms, repayment rules and when that help applies. Until there is a viable crew, never start an impossible shift.

## A random hire when short

**Locked.** While the crew is below the cap, keep a random new hire in the shop with a visible personality and specialty. At capacity remove the offer. A replacement earns their own progress. Hiring is a decision, not free resurrection.

**Today.** [THIRD COOK](../scripts/upgrades.gd) costs $45 and sets `temp`. It grants a single hire. [Kitchen](../scripts/kitchen.gd) takes the first entry from `TEMPS`, so the purchase always brings Jo. Losing a cook does not create a new offer.

**Proposal.** Show the candidate, cost and practical effect beside the upcoming workload. Save the offer so reopening the shop or reloading cannot reroll it. On acceptance, check capacity and funds again, then commit the payment and recruit together. If still short, show a new eligible candidate. Declining leaves a playable route. A full or stale roster cannot be charged.

**Open for Duff.** Choose the starting crew, personality and specialty pool, draw weights, allowed repeats, refresh trigger, hire price, starting skill, perk choices, growth thresholds and maximum bonuses. Decide how an already paid Jo slot is honored after a future departure.

## More orders, tired cooks and shortages

**Locked.** Demand grows. Fatigue and ingredient shortages complicate service. Every challenge needs advance warning and a way to win with the crew and resources actually available. The prior approved 86 It prototype stays isolated until Duff says otherwise; existing equipment, station and cosmetics decisions remain in force.

**Today.** [`count_for()` and `start()`](../scripts/kitchen.gd) shape arrivals and big tables. [The game](../scripts/game.gd) adjusts pace and previews the next service. Current stress and rest act within service. A fresh cook starts without stress. These systems do not define persistent fatigue or an ingredient budget.

**Proposed warnings and responses**

| Pressure | Show before commitment | A choice that can help |
| --- | --- | --- |
| Orders | Forecast ticket load, busy turns and station conflicts before shopping and service. | Assign the specialist, prep early or cover the pass. |
| Fatigue | Preview the affected cook, the next penalty and the point at which a break or quit would occur. | Rest that cook or hand off work before ending the turn. |
| Shortage | Name the ingredient, affected dishes and available alternatives before the player commits supplies. | Use an available substitute or choose a different preparation order. |
| Combined pressures | Show changes to the forecast after a hire, departure or purchase. | Keep a legal route even if the player cannot afford the offer. |

**Proposed fairness check.** For each dealt challenge, demonstrate a legal sequence that clears the service under the real action, station, stock, stress and walk rules. Check the combined deal again after a permanent departure on RETRY. If no solution can be demonstrated, soften the conflicting demand or replace it before showing the deal. Test the fallback too. A warning after the last useful choice is too late. A player can still lose through their own decisions.

**Open for Duff.** Should campaign shortages grow from the isolated 86 It prototype, or remain a separate system? Decide the growth curve and ceiling, event frequency and combinations, ticket mix and spacing, warning lead, fatigue gain, penalties and recovery, stock levels, consumption, shortage duration, replacements and restocking costs. Decide how much pressure eases after a loss and which constraints can soften first.

## A changing Saturday finale

**Locked.** Saturday should feel different from an ordinary service and vary across weeks. Announce the challenge early enough to prepare. Apply the same fairness check to the finale.

**Today.** Saturday is service 6. [The victory flow](../scripts/game.gd) already gives it a card, week grade and stars, then offers endless service 7. The deal still follows the normal service curve and twist draw. [The earlier finale proposal](WEEK_FINALE_PROPOSAL.md) leaves the gameplay choice open.

**Open for Duff. Pick a direction.**

- **Fixed hard twist.** Require a hard twist on Saturday. Vary which eligible challenge appears or how the kitchen must tackle it. Decide the pool, weights and repeat rule.
- **One big last table (open).** Replace a small ticket late in service with a large table. Vary its dishes and station demands. Decide arrival, size, patience, scoring and whether another twist can coexist.
- **Neither.** Keep the normal deal as the starting point. Choose a different changing objective before coding, such as serving a featured menu under a forecast shortage. Decide its targets and rotation.

**Proposal.** Keep the selected finale stable on reload. Vary it on the next week, and preserve the existing week grade, stars and best results. Duff decides how a retry adapts when a departing specialist makes the original deal impossible.

## Free, turn-based and upright

**Locked.** The full game is free. No ads, purchase gates, real-time countdowns or timed waits for hiring, rest or another attempt. Today’s ticket clocks advance through play. Thinking, reading warnings and putting the phone down must never spend a turn. Keep the [upright phone layout](../project.godot) and current tactical controls. Keep the current 2D kitchen. A 3D kitchen is for later. Cosmetic rewards give no power and stay separate from crew progression. The voice is dry line-cook humor in real kitchen language.

**Documentation conflict.** The older [pitch](PITCH.md) still lists a premium price of about $4.99–$6.99. The Dec 10 free-game lock supersedes it; correcting the pitch is a separate change.

## Keep both browser saves working

**Locked.** Preserve [the existing save system](../scripts/save_game.gd), including `user://run.json` and the browser’s localStorage copy, record ordering, stale-tab protection, failed-write warnings and recovery. No storage changes in this draft.

**Proposed migration.** Today’s save version is 11. A future format change must bump the version and migrate existing runs. Preserve paid hires, known departures, perks, experience, pending picks, week or endless mode, current kitchen and valid undo state. Never infer an unrecorded quit from a missing field. Keep the campaign roster, departures, offer and finale together in the existing checkpoint. Do not report a purchase, loss or rollover as saved if the write failed.

## Acceptance examples for the future build

- Lose a veteran on the last turn. Retry, reload and start another week. The veteran stays gone; the survivor retains the progression Duff approves for a loss, and any approved loss cost applies exactly once. Repeat with a hired cook and with everyone leaving together.
- Reach the shop short and broke. Recover to a winnable service. Reload before and after buying. The offer stays stable, the payment occurs once and the roster never exceeds the cap.
- Play a short-handed Saturday with fatigue and a shortage. Verify the warning precedes a useful action and replay a winning sequence. Finish the week, reload and check the win counted once. Reach a different finale next week.
- Resume older paid-hire and endless saves. Test a delayed file, a stale tab, blocked storage and a damaged copy. Check pause, resume, move undo and normal touch input on an upright phone-sized screen.
- Revisit the existing [rule tests](../tests/run_tests.gd) that assume Dev returns or Jo always joins. Preserve their legacy coverage. Add reproducible campaign cases, autoplay evidence and phone TUNE controls for approved balance values.

**Before implementation.** Duff settles the open choices and numbers. Claude reviews this specification independently. The campaign will need separate implementation and play checks.
