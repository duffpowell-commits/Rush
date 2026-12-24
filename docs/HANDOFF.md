# Dec 22 — settings and board readability stack brought up to main (draft, Claude)

- PR #67 holds #63 to #66: station lines, pending walks, the full NEXT and PACE rows, and a Settings list that keeps its place and scrolls by touch.
- Main `c1f8dda` merged in (Godot 4.8, Foxboard library props). This file was the only clash.
- A fresh review found the NEXT line cut mid-number at HUGE text ("10m" read as "1"). It now shows only the arrivals that fit, whole (`next_line`, `test_next_line_never_cuts_an_arrival`).
- Waiting on: Codex's look at the merge and that fix, then a play check on the Godot 4.8 build. The older play passes were on 4.7 builds.

# Dec 20 — Foxboard library R5: first real consumer pull (draft, Claude)

- Base: main `87cf9ac`. Branch `claude/foxboard-r5-consumer-pull`. Plan: Foxboard PR #26 R5.
- 15 placeholder kitchen props (+1 shared texture) pulled with `tools/pull_assets.py` (copied byte-identical
  from starter main `eb901f18`) from Foxboard main @ `9081cca`, into `assets/lib/` with `ASSETS.lock`.
  `size_budget.json` (new, provisional): 2 MB / 12,000 gameplay tris; this pull uses 356,775 B / 3,985 tris.
- Runtime: `scenes/lib_props.tscn` + `scripts/lib_props.gd` place them as one kitchen line (DEV MENU ->
  LIBRARY PROPS). Placement only: no gameplay reads it. Food kit placed at 0.25 scale (kits use different units).
- Checks: `test_lib_props_placed` (every lock model placed once, loads, live tris == library tris, on the
  floor, under budget; seen red on a stub and again with one prop removed); autoplay LIB PROPS PASS.
  CI verify step NOT added: build.yml is a protected file (Duff's call). Proposed one step for him to OK:
  `python3 tools/pull_assets.py --verify --ref 9081cca15dba5ee14fc73d29cdea3e358eb0a62e --dest assets/lib`.
- Open: the props also ride inside Rush-release.apk (same Android preset; unreachable there, no DEV MENU).
  Torque/Duff: keep for the prototype, or strip `assets/lib/*` from release exports in a follow-up.
- Waiting on: Codex cross-review, then fresh-eyes. No merge or publish.

# Dec 5 — T-027 pending walk

Candidate based on frozen #63 at `fe1daef75548d67b4b60e76fda21aa29664242e0`. The solid link and initial follow the last station the portrait reached. During transit, a dashed link marks the destination. The existing movement model still decides when moves cost AP and when actions become available.

The [390×780 Godot captures](renders/pending-walk/) pair pending and arrived frames at normal and large text sizes, with high contrast off and on. The fixture taps FRY from GRILL with the last available move and two other cooks at a busy PASS. It holds the drawing clock for the pending frame and advances the existing animation for arrival. Independent normal-input phone-size review is pending.

# Dec 3 — Station assignment readability (draft, Codex)

- Parent: owner-accepted main `5234059b00df89de56a8311ea54ad9805c88b5b8`. Scope: drawing only, not a gameplay change.
- Cook-to-station connectors now have a 7-unit coloured stroke (was 4), a 13-unit dark outline (was 8), separate anchors and staggered branches for shared stations, and first-letter labels on the station edge. Existing cook names are the matching non-colour cue. No changes to Jo's art, purchase, progression, kitchen rules, touch hitboxes, saves or economy.
- [Before and after real engine captures, 390×780](renders/station-assignments/) cover two/three cooks, split stations, busy PASS, normal/contrast and large text. The new fixture failed 16 anchor-separation checks on the original renderer, then passed with distinct anchors/lanes/colours and unchanged kitchen state.
- Run `tools/test.sh`, `tools/autoplay.sh`, and `godot --path . --resolution 390x780 --script tests/station_assignment_render.gd -- --shots=DIR` (display required). CI adds the latter alongside the existing mobile touch checks.
- Next: independent exact-head review, including visual assessment of the busy PASS. No merge or release authorized. Nexus board unavailable from Cloud; builder proceeded following Duff's continuation instruction, board checkpoint/claim not recorded there.

# Dec 1 — Build 145 polish: Blitzo's top 5 (draft, Claude studio loop)

- Base: main `a974893` (#61 merged, build 145). Branch `claude/new-session-rw5gbb`. Source: Blitzo's play review of build 145 on PR #61 (7/10, all polish, no mechanics change).
- 1 Ticket text: cards >= 300 wide (`WIDE_CARD`, landscape/desktop) put dish + state side by side at full row height: 22/19 base, was 15/13 (measured 13/12 at 960x540). Phone cards unchanged.
- 2 Guided Monday KEY card in the last empty rail slot: blue number on a cook = moves left, 2T = 2 turns to cook (`guide_legend`).
- 3 The picked cook's move shows on their own empty station before a tap ("FIRE BELOW", `here_action_cue`). Station taps still never act (build 130 rule).
- 4 END TURN on days 1-2 with a pan that burns: first press arms ("BURNS! TAP AGAIN TO END" + "PLATE IT FIRST?"), second ends (`_end_pressed`, `END_CONFIRM_DAYS`). Any other move disarms. `end_turn()` from code (bot/autoplay) is never held.
- 5 Grade sheet: "97 OF 100 POINTS / SERVED 60/60, SPEED 22/25, NO BURNS 15/15" (+ walkouts/critic). TONIGHT card backdrop 0.9 (was 0.7).
- Also: CROSS PREP's TONIGHT text is 20 at HUGE (was 24). On main a Saturday CROSS PREP roll at HUGE put HEARD! 2-4 px off a 360x640 screen; CI's week_render hit it at random (run 148). `tests/build145_polish.gd` now checks every twist's Saturday card at HUGE.
- Blitzo build 149 (8/10, all five build-145 fixes confirmed in play) top 5, done: the action button snaps back to its fitted height (`_snap_height`; it stayed 156 after a wrapped label and covered Dev's STRESS plate); the armed burn confirm keeps a QUIT/TAKES 5 warning; the confirm is week-only (`in_week()`); points past 100 say "= 108, MAX 100" ("(MAX)" on the header at LARGE/HUGE, GRADE FIT); the shop bank line holds three lines so a buy doesn't jump the panel; intro SKIP leaves at once ("TO THE KITCHEN...", `leaving`). All seven new checks in `tests/build145_polish.gd` failed on `bb13816`.
- Blitzo build 150 (8/10, all build-149 fixes confirmed): the armed confirm reads "BURNS! TAP AGAIN / MO QUITS" (built from `cooks_quitting`/`cooks_breaking`, not by matching button text); `_snap_height` only on the action + END TURN buttons; a drag that moves nobody disarms the confirm; the shop bank line reserves the taller of the plain and BOUGHT texts at the live text size (`_bank_height`), tested at LARGE + HUGE; (MAX) header tested at HUGE; intro SKIP falls back to a plain scene change after 6 s if the threaded load stalls. Mo->Dev tap: no cook hit box overlaps a station hit box at 390x780 or 1280x720, so a station tap can't pick Dev; a press that starts on Dev's body picks/drags Dev (by design). Closed as not reproducible.
- Blitzo build 151 (8/10, code read; all build-150 fixes confirmed): shop width is one constant (`SHOP_W`, `SHOP_TEXT_INSET`); the intro's 6 s fallback re-arms while the title is still loading and only forces the change once the loader isn't working on it; a no-op drag only refreshes the HUD, and only when the confirm is armed; "PLATE IT FIRST?" sits on the burning pan, 30 px, 2.5 s, with a red ring. Blitzo's next play focus: Tuesday-Saturday and a burn confirm with a real quit.
- Blitzo build 152 (8/10, code read): intro SKIP fallback checks every 6 s and waits only while the title load is live, never past 20 s (`intro.gd` `fallback_action`, pure + tested; on "go" it clears the Loader's path so the title can't load twice); every pan that burns gets "PLATE IT FIRST?" + ring; `_fx_text` takes a `life`.
- Blitzo build 153 (8/10, played Mon + half Tue): text fx only ever drew in the feedback strip (`_draw_fx` skips "text"), so build 152's "on the pan" warning never showed there and its test only checked fx data. Now `pan_warning(i)` draws a red "PLATE IT FIRST?" plate on every burning pan while the confirm is armed, last in `_draw_field`; the test samples the screenshot pixel. Also: ShopWelcome row always present (blank) so a THIRD COOK buy doesn't resize the shop; waiting pan button "DEV: BURGER UP IN 1 / WAIT: PLATE WHEN UP"; empty rail says "RAIL CLEAR: NEXT ORDER BELOW" (`rail_clear_text`); PLATE right after a walk plates (tested; couldn't reproduce the dropped tap). Not done: the buy toast sitting partly behind the shop's top edge.
- Blitzo build 154 (8/10, played Mon + part Tue): a ticket whose pan is up reads "SCAMPI / UP: PLATE" (no "0T / COOKING"); the bottom status line (`note`, now "StatusLine") has its own dark strip and hides when empty, so "TABLE 16 OUT" doesn't read as RUSH's label; tested that no point on any station picks a cook with three cooks (Jo at the pass, Mo next door) at 360x640 / 390x780 / 960x540 / 1280x720; the wait cue stays 96 px and clear of STRESS at LARGE + HUGE. Not done: the buy toast behind the shop's top edge (likely the register caption), and Wed-Sat + a real quit still unplayed.
- Launcher icon (Dec 1, relayed from Duff via the implementation-lead session: "Rush approved launcher icon"; polish rounds stopped): the owner-approved skillet icon from draft PR #51 (`a49d4df`), byte-identical: `assets/launcher/` 192 legacy + 432 adaptive fg/bg/mono PNGs and their .import files, plus the four `launcher_icons/*` keys in the Android preset. Nothing else from #51. #51 can close as superseded once this lands.
- Earlier note, not looked at: Blitzo's unconfirmed "tap on FRY with Mo picked sent Dev" (couldn't reproduce from his note), and the confirm staying armed after a failed drag (harmless).
- Evidence: `tests/build145_polish.gd` (seen failing on main: 11 FAILs; passes at 360x640, 390x780, 960x540; in CI). [Renders](renders/build145-polish/).
- Waiting on: Blitzo's exact-build review on the PR, then Duff. No merge or publish.

# Dec 22 — Two old mistakes from Vig's play check of build 179 (draft, Claude)

- Base: main `929dc9a`. Branch `duff/project-thread-es7oz8`. Duff OK'd both fixes; Codex reviews.
- Intro card 1 said "Friday. 7 PM."; a new night starts the week on Monday, so it says Monday. `test_intro_day_is_the_first_day`
  ties the card to `game.gd` `DAYS[0]`.
- UNDO was lost after quit + CONTINUE: the save now carries this turn's `undo` and `undo_used` beside `kitchen`, and
  `_restore_undo` gives it back only for the same service and turn. A spent UNDO stays spent. `Save.VERSION`
  is 11: an older save migrates to an empty, unspent undo. `test_undo_survives_continue`; autoplay UNDO RESUME PASS.
- Codex's review of `f73d137`: it fails closed now. `Kitchen.saved_ok` checks the whole saved kitchen before `from_dict` reads it,
  `_undo_ok` checks the picked cook, ticket and dish, and a damaged "spent" counts as spent
  (`test_undo_fails_closed_on_a_damaged_save`, `test_saved_ok_accepts_every_real_service`, `test_v11_undo_migration`).
- Codex + Vig on `2570b20`: a browser tab closed with no PAUSE lost the last walk or minute, because only PAUSE and leaving saved.
  `_acted()` now saves after every walk, action, UNDO and END TURN (`test_every_move_is_saved_at_once`; a real cold tab close in
  `tools/web_save_check.py`, `WEB COLD CLOSE PASS`). `_after_move()` stays a redraw only. `saved_ok` also knows the menu: dishes, item
  states, prep stations, perks and twists.
- Vig on `2475465`: FIRE still went back a move in a real browser, and an instant UNDO or END TURN could too. A browser writes user://
  late and in the background, so on web the save also goes to localStorage (`rush/run.json`), which keeps it on the spot. Saves are
  numbered (`_n`), the newest wins, and a cleared night leaves a marker so a late file can't bring it back (`save_game.gd`).
  `act()` saves before its sparks. A failed write keeps the last good save and shows NOT SAVED on the status line. CONTINUE keeps the
  picked cook (`sel`). The browser test closes the tab the moment the screen shows the walk, UNDO, FIRE and END TURN.
- Vig on `1a3d373` (play check passed; source held on three points in `save_game.gd`): (1) `clear()` says whether it worked. If the
  browser refuses the "cleared" marker it drops the save and tries again, then keeps the marker in the file. (2) Two tabs: every save
  carries `_by` (which page wrote it). A tab that finds another tab's newer save or erase is `stale`: it writes and clears nothing,
  shows NOT SAVED: CHANGED IN ANOTHER TAB, and NEW WEEK / RETRY go to the title. CONTINUE makes a tab current. (3) `_check` tests the
  run and the kitchen of every record before it can win; the newest whole one does. A record hurt only in its kitchen is the last
  resort: week, bank and upgrades kept, the service starts fresh. Every v1-v10 save still loads (`test_old_saves_are_not_called_damaged`).
  Browser: `WEB TWO TABS PASS`. A tab whose browser blocks localStorage can't see other tabs (known gap).
- Codex on `3b9fce4`: (1) `clear()` leaves the last good file alone until the erase is kept somewhere. If nothing takes it, the night is
  still whole on every page, GAME OVER and the title say so, and NEW WEEK / RETRY go to the title. (2) `_is_stale` compares only which
  save the browser holds, never the count, because refused saves move a tab's own count on. A file remembers the browser save it
  follows (`_over`), so another tab's later save beats it on reload too. Two saves at the same instant are still not atomic.
- Vig's play check of `3b9fce4` (passed, two follow-ups): GAME OVER logged "Failed to save IDB file system: undefined". `clear()` deleted
  the file while Godot's background copy to disk was between listing it and reading it, which fails that whole copy. In a browser the
  marker now replaces the file and nothing is deleted. Picking a cook saves too, so CONTINUE keeps the pick before they move.
- Codex on `fca2d9a` (play check passed): a new file now takes the old one's place in one step (it was deleted first), and `clear()`
  takes the browser's save out only after the file holds the marker. If neither takes it, nothing is touched
  (`test_a_failed_replace_keeps_the_old_file`, `test_a_refused_clear_never_drops_the_only_copy`).
- Vig on `095caae` (source and play passed): after a tab closed on the spot, the disk's file stayed a save behind the browser's copy,
  so a wiped localStorage could have brought a lost night back. `settle()` now catches the file up as each page opens. The browser
  test plays to GAME OVER, wipes localStorage and checks there's no CONTINUE (`WEB GAME OVER PASS`).
- Not a bug (Vig asked): the Monday after a loss can bring a ticket fewer. `_house_reads` eases the house a point after a lost night.
- Waiting on: Codex review and a play check. No merge or publish without Duff.

# Dec 1 — Combined candidate `preview/build135-combined` (draft)

- = PR #59 (`fd5c3d4`, week + stars) merged with PR #60 (`dd16a53`, per-dish prep, cake skips, on PR #58's FORCE TWIST pin). Conflicts were the ticket line (campaign's larger words + pairing's ingredient line), test tails, CI steps and these logs; all kept from both sides.
- Ticket floor: plain station lines 11 px, prep ingredient lines 10 px (`tests/build135_polish.gd`). Campaign baseline: `docs/benchmarks/combined-campaign.txt` (gameplay rows identical to #60's, plus 18 week victories).
- APKs: `Rush.apk` (debug, DEV MENU, dev release + in-app updates, unchanged) and `Rush-release.apk` (release, same keystone, no DEV MENU, `Updater` off: `Config.dev_build()`), the one butler pushes to itch's android channel on main. Web release has no DEV MENU (browser-checked); `web-debug-force-twist` is the PR-only debug web artifact.
- Waiting on: Duff/Vig on a phone, then a merge decision. No merge or publish.

# Dec 1 — Build 135 candidate: Mon-Sat week + polish (draft)

- Base: PR #57 head `5ff0d2584d80c10b7b611dea03c0e7009aca2706` (build 135). Branch `preview/build135-campaign`. Jam build and main untouched.
- Week: services 1-6 = MON-SAT (`game.gd` `mode`, `week_grades`, `service_title`, `week_strip`, `victory`, `is_finale`). Saturday finale card; victory screen (KEEP COOKING → endless 7, NEW WEEK, TITLE); `weeks_won` setting on the title; loss says the day and offers RETRY <DAY> / NEW WEEK. Save v10 (`mode`, `week`) with migration. No formula, twist or price change.
- Evidence: 40 matched real-tap nights identical to build 135 (18 win the week, all 18 KEEP COOKING, 17 reach S8; `docs/benchmarks/build135-campaign.txt`, CI diffs it). `tests/week_render.gd` (3 sizes + HUGE): Monday to victory to endless 7, Thursday loss clears save, v9 endless and v9 mid-service resume, title CONTINUE. `tests/build135_polish.gd` (3 sizes). Rules 72/72; AUTOPLAY PASS with WEEK PASS. [Renders](renders/build135-campaign/).
- Dec 1 (Duff: "Do d and c"): week grade (six days averaged) and 1-3 stars on the victory card (served / no walks / A or better), best week + stars on the title. `week_grade`, `week_stars`, `star_row`; `week_walks` in save v10. STARS PASS in autoplay; LARGE and HUGE victory fit on 360x640.
- Waiting on Duff: Saturday rule A or B ([proposal](WEEK_FINALE_PROPOSAL.md)); replayability ideas ([doc](REPLAYABILITY.md)). Then Duff/Vig verify the candidate on a phone. No merge or publish.

# Dec 1 — Dish-specific CROSS PREP (draft, from PR #58)

- Base: PR #58 head `723ba9a` (FORCE TWIST pin), itself on build 135 `5ff0d25`. Branch `preview/cross-prep-pairings`. The Mon-Sat branch (PR #59) is untouched; a trial merge conflicts in 5 small spots, all resolvable by keeping both sides. The merged tree passes 77 rule tests, the week test and the pairing test. Two follow-ups for the integration: a combined campaign baseline, and the campaign polish test's 11 px ticket floor versus the 10 px "GARLIC BUTTER: COLD".
- Pairings: `Kitchen.PREP_FOR`, `prep_station`, `prep_name`. Cake exempt and skips its prep turn (Duff's pick: keeps difficulty; ~13% fewer prep dishes). `_ticket_from` moves legacy saved prep to the new pairing on load.
- Words: `game.prep_words()` = "PREP BLUE CHEESE AT COLD"; card title "BURGER 2T >GRILL" over "BLUE CHEESE: COLD"; hint "T8 BURGER: PREP BLUE CHEESE AT COLD, THEN FIRE AT GRILL"; button "PREP … AT COLD / T8 BURGER > GRILL"; after PREP "… READY, NOW FIRE AT GRILL".
- Tests: rules 74 (pairings, cake-skip rule, legacy saves incl. an already-prepped cake); `tests/cross_prep_pairings.gd` at 3 sizes + HUGE (every pairing card at 10 px or more, button/hint, six forced S4s played by taps, all complete); autoplay PAIRING PASS; `tools/web_devmenu_check.py` (release: no menu; debug: FORCE TWIST → CROSS PREP). [Balance](benchmarks/cross-prep-pairings.md), [renders](renders/cross-prep-pairings/).
- Android APK: the dev APK is a debug export with the DEV MENU; the combined candidate adds a release APK for itch (see the top entry). No merge or publish.

# Nov 30 — Dev menu force-twist (draft, stacked on PR #57)

- There is no STATUS.md in this repo; this handoff is the status file.
- Base: PR #57 head `5ff0d2584d80c10b7b611dea03c0e7009aca2706` on branch `ccr-b1ddf918-7ac7bj` (itself stacked on PR #56 / `preview/build128-followup` at build 130). #56 was still open, so this change sits on the current tip of that stack, not on main.
- Adds FORCE TWIST (S4+) to the existing DEV MENU: RANDOM (default) or one of the seven service twists, so a tester can pin CROSS PREP and check the in-context teaching. Session-only, dev builds only. Normal play and the event-schedule digest are unchanged when left on RANDOM. No gameplay, balance, or save changes.
- How to use: open the DEV MENU (five taps on the title version, three-finger tap, or F1), tap FORCE TWIST (S4+) until it shows the twist you want, then start or skip to a service from 4 on.
- Draft only: no merge, no publication.

# Nov 30 — Build 130 follow-up (draft, PR from exact build 130 head)

- Base: PR #56 head `6655d3afa55ad81aebacab31ad5cac4b1b327da8` (fetched from GitHub, not a reconstruction). Branch `ccr-b1ddf918-7ac7bj`. Blitzo: 8.5/10, S5 B 12/12, S6 A+ 13/13, S7 A 16/16, no cross-prep S4 to part of S8.
- Cause: randomized. 1-in-7 twist roll per service from S4; no cross-prep S4-S7 is 54%. Build 128 = 130 = this branch on 5,000-seed schedule digest and 40 matched continuous S1-S8 campaigns (17 reach S8, 9 of them never see it; it showed with guidance in all 16 services it rolled). [Report](benchmarks/build130-event-schedule.md). No schedule or balance change.
- Fixed (presentation only): stale TAP TICKET: COOK FIRST, missing → glyph, NO MOVES beside TO RUN, unexplained walk discounts/FREE STEP and own spot, walking-portrait hit targets, stacked-cook stress, silent premature PLATE taps, cross-prep banner vs button order. Invalid actions already spent nothing (now a 40-seed property test). [Renders](renders/build130-followup/).
- Checks: `tools/test.sh` 69/69 (3 new; 2 seen failing on build 130 first, the no-spend property already held); full AUTOPLAY PASS with new CROSS PREP GUIDANCE PASS + CROSS PREP TOUCH PASS (natural S4 roll, real touch walk/PREP/FIRE, AP = walks + jobs); new `tests/build130_followup.gd` at 360×640, 390×780, 960×540; every prior rendered CI check passes; late-service CSV identical. CI adds the follow-up, schedule digest and campaign diff. APK/web/browser save on CI.
- Not done: physical phone play, Blitzo rerating, Duff's release check. Draft only: no merge, no publish.

# Nov 30 — Service 5–6 cross-prep follow-up (draft)

- Blitzo reported B grades S3/S4, one walk S4 and first wall at S5 cross-prep. Keep build 129/PR #56 improvements and exact build 128 balance. The event is possible from S4, not fixed to S5.
- Tonight explains PREP at the ingredient station (ordinary 1 AP, available Prep Hand can be free), no pan or carrying; FIRE at dish station. Live banner names actual table, dish and stations (PREP source → FIRE destination), then PREPPED → FIRE. It follows live saved ticket flags rather than mutating selection or adding tutorial save fields; restores across Continue. Burn warnings retain precedence, no AP or kitchen rule changes.
- Added 18 first-trigger, actual walk/PREP/FIRE, save/resume both before and after PREP, text bounds, and ended-service checks; added six-service paid-upgrade replay and late deliberate-loss save clear. [Matched late-service benchmark](benchmarks/build128-cross-prep.md): 342 identical independent rows, 11 matched continuous attempts (seed 202 completes six, others retained as losses). [Rendered evidence](renders/cross-prep-followup/), including Huge/high-contrast. CI checks these alongside all prior checks. Physical phone remains pending; draft only, no merge/publication.

# Nov 30 — Build 128 follow-up (draft candidate)

- Exact parent requested: PR #55 `809d66f595d77d0ddd3943a418a15769532abf2b`; normal fetch was blocked, so recovered 34 changed blobs through GitHub, verified their hashes and the full remote tree `d0357fade9a0097034653ce73c1186e567a92cfe`. Remote candidate is to use the actual parent, not the local reconstruction commit.
- Reproduced premature PLATE text (step label was independent of pan readiness), unnecessary END TURN (only selected cook was checked before PASS), ambiguous moving portrait gap falling through to station taps, and reward sheet announcing LEVEL UP with current LV 1. The cue now checks actual pan and eligible cook, names the alternate cook if needed (including available FIRE while another dish cooks), and preserves manual selection and RUN priority. Ambiguous portrait press/release cannot become a station move. Walk chips name AP, help explains action points and busy pans; PAN BUSY replaces ambiguous OCCUPIED. Perk reward shows current → earned level.
- Unchanged kitchen rules, shops, prices, save v9, art, nameplate destination, and signing key. 66/66 rule tests, fail-first follow-up fixture, native touch/guidance/launch-save at 360×640, 390×780 and 960×540, menu/order sheet at 390×780. Rendered four-service input-handler replay and the original baseline produce identical seed-7 outcomes and real purchases; six matched seeds / 18 services identical. [Balance report](benchmarks/build128-matched.md), [renders](renders/build128-followup/).
- Candidate CI checks out the explicit PR head, stamps the actual checkout SHA, verifies APK signing and uploads provenance. Existing real-browser save test retained. Physical Android touch/crossing, interruptions and update-over-build-128, plus phone browser reload and accessibility, remain device checks. Do not merge or publish.

# Build 126 web-review follow-up (Nov 30)

- Exact parent PR #54 `f616098f0641bc8d4c5b0bda7718a405239b3638`. Local checkout started at build 124; pulled all 16 changed blobs from the exact GitHub revision, verified each hash; local baseline tree `af020673be695f52559b5381b730879624bda59a`. Draft only, no merge or publication.
- Animated nameplates say TO <station> until arrival. The existing outlined association follows the moving portrait. Allocate independent visual lanes when cooks cross, hit the visible portrait or nameplate, reject ambiguous midpoint taps and do not convert a release from empty space into a cook selection. Explicit selected-cook commands consume the guide opportunity instead of allowing the guide to overwrite player selection. Contextual action always identifies its cook; no kitchen logic changes.
- Guide retains the tapped dish identity independently of the waiting-only FIRE selection, through cooking and PASS, and recomputes from actual RUN availability even with a different tracked dish. Jo purchase replaces the shop contents with updated bank/owned rows and an inline welcome instead of interrupting shopping. Existing art files, prices, save v9, signing and gameplay formulas unchanged.
- Fail-first touch fixture: eight assertions failed against exact build 126, then passed; `tools/test.sh` 66/66 (new saved-clock regression), full rendered AUTOPLAY PASS and CLIP PASS; touch/guidance/launch-save all three sizes; Order Sheet and menu render at 390×780; seed 42 three services 3/5/9 served without walks, idle loss 3/3. Existing engine warnings remain. [Screenshots](renders/build126-followup/).
- Matched 6 seeds against build 124, 18 service rows identical, including actual deal, grades and next-service previews. [Report](benchmarks/build126-ticket-counts.md). No balance changes.
- First hosted build 127 passed native tests, signed APK and Web export but the actual Chromium IndexedDB comparison failed after Continue. Native round-trip isolated loss of the existing `t0` original clock on active and incoming tickets, affecting speed grade scoring for non-default ticket clocks. Fixed loader to restore recorded `t0` when present; absent legacy field still uses its previous fallback. No schema bump, new field, formula or balance change. New rule test failed twice before fix and passes afterward; original and reloaded speed scores now agree, six-seed result still identical. Repeat hosted Chromium on the new exact head; no new blind-review score.

# Build 125 desktop review follow-up (Nov 29)

- Exact remote parent `7944ddce98eec45b20e093ecb5b211e5f862d91e` (PR #53, build 125), not build 124. Offline checkout had build 124; reconstructed all eight changed files from this exact revision and verified the resulting tree `992f7231af11a3be131a521ea34d634fa4941b64`. GitHub tree creation matched local tested trees. Isolated draft follow-up only; no merge/publication.
- TABLE OUT and transient action feedback now use the top header on landscape and a dedicated strip beside NEXT WALK on portrait. Sound descriptions are polished, independently positioned, optional (turning subtitles off clears queued/active captions), and legible in contrast mode. Burn forecast names all imminent stations even when END TURN is warning of a quit or break. Landscape uses a conspicuous header panel; portrait gives the warning the coach band while it is urgent. The guided checklist returns when the burn clears. In-pan PLATE NOW remains. No artwork, rule/balance, service 1 deal, grouping, title, save schema or signing change.
- Accidental movement mechanism: a short press/release crossing a station edge previously activated the release destination (including invisible slack above stations). Station taps now require the same station at both ends and only visible station bounds vertically; intentional tap-to-move, cook selection and drag remain. Regression renders exercise drift, movement AP, multi-cook grouping, separate simultaneous warning/caption/feedback, optional captions and normal/large/huge text with contrast at 360×640, 390×780, 960×540. This is simulated native touch, not independent phone play.
- Local Godot 4.7.2: 65/65 rules, AUTOPLAY PASS, CLIP PASS, all three sizes touch/guidance/launch-save PASS; seed 42 rendered S1 A+ 3/3, S2 A+ 5/5, S3 A 9/9, no walks; idle loss 3/3 and cleared save. Existing engine audio fallback and 3D/teardown warnings. No Web export template in this offline environment; native save/reload passed but actual browser IndexedDB persistence not verified. Hosted CI/APK remain to be checked; no new blind review score.
- Separate benchmark: 72 matched independent attempts S4–6 with $150 starting bank, no shop vs Jo/lamps/tray/meal. No-shop 7/36 survived; kit 28/36. [Methods, grades, walks, peak stress, burns, cash and purchase choices](benchmarks/service46.md), [all rows](benchmarks/service46.csv). No balance edits. [Screenshot selection](renders/build125-followup/) consists of individually viewable engine captures; CI retains full PNGs.

# Build 124 focused usability candidate (Nov 29)

- Baseline: verified GitHub `main` and clean local checkout `a8e18df8d7e347a5e3f22cbd8059f71d64e05a03` (build 124, #52). Branch `preview/build124-usability`; tested implementation commit `e686a5d06120022b707f713b5a36c413fdf07c03` (local commit `d94c4846cc6681af0a4a94db030803bfee665d38`, identical Git tree `dcfd79839e13bd859331c6f88255f649502be10c`). No merge or publication.
- Blitzo reported 8/10 for build 124 (up from 7), S1 A+, S2 A on retry, S3 A+ 7/7 with no walks. Candidate has no new independent score.
- Baseline real render reproduced settled PASS portraits displaced left of PASS; this is not solely a walking animation. Cook grouping now uses outlined links from each actual station to its animated cook position; three PASS cooks share a branch. Existing position allocation, nameplates, sprite hit testing and movement rules unchanged. Touch fixture verifies moving and settled association plus three independently tappable cooks.
- Returning launches already route through splash to title (or intro then title); no automatic resume reproduced in the shared engine startup path. Continue names saved service, New Game opens a confirmation with KEEP NIGHT as primary. Cancel preserves the active save; only DISCARD & NEW GAME clears it. Unreadable saves are not silently treated as new. Save v9 unchanged, loss clears save, completed service checkpoints the next service.
- Verified locally on Godot 4.7.2 with a dedicated dummy Xorg display (Xvfb unavailable): `tools/test.sh`: 65/65, `tools/autoplay.sh`: AUTOPLAY PASS and CLIP PASS. Native simulated touch and launch/title fixture PASS at 360×640, 390×780, 960×540; guidance/accessibility PASS at both portrait sizes. Rendered seed 42: S1 A+ 3/3, S2 A+ 5/5, S3 A 9/9, zero walks; idle loss 3/3 walked and save cleared. Existing engine audio/3D/teardown warnings; no FAIL or SCRIPT ERROR in successful runs. Added CI launch fixture and log upload alongside existing renders.
- Real rendered screenshots and logs: local evidence bundle `Rush-build124-evidence` (baseline, final mobile/launch/guidance/three-service captures, complete autoplay and rules logs). No Web export template or browser persistence run available in this environment; native shared boot/Save coverage is not a Web IndexedDB test. Direct Git fetch/push blocked by disabled network (HTTP 403); GitHub connected API verified main and created identical tested Git tree. Hosted CI, fresh-eyes, signed candidate APK and independent playtest remain to be verified; do not merge or deploy.

# Build 120 focused usability candidate (Nov 29)

- Baseline: fetched `origin/main` = `4e0656253f2d88c90be2fe33dae529a50584e3e7` (build 120). Isolated branch `preview/build120-usability`; no merge or release.
- Owner-reported playtest: Blitzo rated build 120 7/10 (previously 6), two A+ services, zero walked. This is feedback, not an automated measurement of this candidate.
- Final guided step selects an eligible pass runner when that opportunity opens, names them and says RUN. An intentional portrait tap remains selected; the cue points back to the runner. If no runner is available, it finds a cook who can reach the pass before recommending END TURN.
- Cook positions allocate room across the line; each nameplate includes its actual station, so all three at PASS are individually tappable even when their portraits extend left of the station. Sprites and hit testing use the same visual center. Separation is for settled positions; movement can temporarily cross.
- Occupied pans show OCCUPIED or queued count and same-dish count, with separate lines at narrow widths. Cooking timers/burn warnings remain visible. No rule/balance/art/save/package/signing change; save format remains v9.
- Verification commands: `tools/test.sh`; `tools/autoplay.sh`; `tests/mobile_touch.gd` at 360x640, 390x780 and 960x540; `tests/guidance_render.gd` at both portrait sizes; `tests/usability_play.gd -- --seed=42` on a rendered viewport. GitHub CI now runs the touch and three-service checks on PR heads. Evidence logs and screenshots are supplied separately; exact remote CI and fresh-eyes status must be verified on the PR before any future merge.
- Local rendered 390x780 automated play seed 42 passed three consecutive services (A+ 3/3, A+ 5/5, A 9/9, zero walkouts), and separate idle loss at 3/3 walked. Seed 7 three services completed but separate loss assertion failed; retained in evidence. These are automated engine runs, not an owner device rating.

# HANDOFF: pick up Rush from here (any coding AI)

Plain log for whoever builds next: Claude, Grok, Codex or anyone else. Also read docs/DECISIONS.md
(dated decisions) and tasks/todo.md (progress) as AGENTS.md says. Update it at the end of
every chunk of work, not only at the end of a session. Rules for every agent: AGENTS.md (read it
first). Dated history of every change: CLAUDE.md "Where things stand". This file is the short
version: where we are, what's next, how to check it.

Last updated: 2026-11-26 20:00 UTC (Claude, handoff refresh against main `6e641a5`).

## Nov 28 — PR #50 accessibility sizing follow-up
- From `1d8b38b`: RUSH, dish timing lines, NEXT WALK and COOK TOTAL now measure requested font scale against actual text boxes. Larger text adds rail height while the station bottoms/cook positions remain fixed; separate footer and deadline regions prevent overlap. Wrapped thumb buttons fit their own bounds. No balance, save, art or signing changes.
- `guidance_render.gd` now checks growth, text bounds, non-overlap and matching resized dish hit rows, and captures normal/contrast/huge/combined modes. Existing build workflow runs it at 360×640 and 390×780 and uploads captures with the existing renders artifact; all prior CI steps retained. Local Godot 4.7.2: 63/63, rendered AUTOPLAY PASS, guidance/touch/All Orders at both sizes PASS; hosted CI not run.

## Nov 28 — PR #50 independent-review correction
- Continue exactly from `dc39541` (owner reports Vig recovered it into PR #50). Save v9 migrates missing active-run fields without redealing or losing purchases; existing candidate v8 fields remain intact.
- Guided tap text follows the picked/earliest live order and real station, scales with text settings, and names the step/table/control without relying on color. Ended-service buttons are neutral/disabled; next-walk, arrival and stress forecasts retire. Approved simulation, balance and artwork unchanged.
- Original 61 plus two focused rule tests: 63/63, isolated rendered AUTOPLAY PASS; guidance, native touch and four-mode All Orders renders passed at 360×640 and 390×780. No merge or publication.

## Nov 28 — guided service candidate (offline)
- Isolated gameplay candidate from local `4a25b47`, not the unmerged polish changes. Guided three-table opener, 2 AP long walk cap, dedicated RUSH, exact walkout cap, explicit stress/cook forecasts. No new shop items or price changes.
- 61/61 tests, isolated rendered autoplay, both portrait touch and All Orders checks passed. Manual guided opening A, 3/3, no walks. See dated [DECISIONS](DECISIONS.md) for why and compatibility notes. Remote GitHub 403; do not treat local candidate as a live release.

## Nov 28 — Jo shop wording
- Applied Duff’s supplied description patch: THIRD COOK ($45) now says “JO STAYS THE ENTIRE RUN”.
- The existing permanent unlock and legacy save identifier `temp` are unchanged.
- Godot 4.7.2: 57/57 rule tests and full rendered autoplay passed. CREW EXPANDED and
  CREW RESTART pass; the new copy fits the shop button ([render](renders/jo-description/shop.png)).

## Nov 27 — final diner menu consistency (candidate)
- Isolated from build 112 / `55bb072`. Title, Crew Expanded, grade, Tonight, pause, game-over,
  Settings/controls/credits, how-to-play and bug report now reuse the diner theme. Red enamel
  primary actions, cream secondary actions, warm panels, scrollbars/sliders and paper note field.
  Settings wraps long Huge-text option names so the footer stays within the viewport.
- Save v8, kitchen rules, controls, perks, balance, semantic colours, studio splash and the
  approved V4 raster assets are unchanged. ART_LOG records V4 provenance and the legacy atlas
  generator now writes 512×880 prototypes only to an explicit scratch directory.
- Four-mode native viewport bounds checks passed at 360×640, 390×780, 907×510, and 1216×684.
  Real before/after evidence: [menu renders](renders/menu_consistency/README.md).
  Both desktop sizes also reached title and Settings in the actual WebGL2 iframe export.
- Exact-head CI and fresh-eyes review still required before merge. No CrazyGames submission.

## Nov 27 — All Orders paper tickets (Duff feedback)
- Duff flagged the blue All Orders modal in the V4 preview; requested matching diner art before merge.
- Presentation-only: reuse diner sheet and cream paper ticket chrome, red enamel DONE, urgent ticket red border plus existing URGENT text. High contrast stays intact; no rules, order sort, input, save or balance changes.
- Applied the supplied All Orders ZIP to PR #47 head `d674d5d`. Kept the coach hint behind open sheets so it cannot cover urgent tickets, without changing normal modal stacking or pause controls.
- Focused `tests/order_sheet_style.gd` and `tools/test.sh` (57/57) passed. Rendered `tests/order_sheet_render.gd` and `tests/mobile_touch.gd` passed at 360x640 and 390x780. The new render test verifies urgent text, scroll to final ticket (GUI wheel on virtual X11), simulated native touch selection and DONE, unchanged kitchen state, viewport fit, and pause stacking. It covers normal, high contrast, huge, and high contrast + huge.
- Actual engine captures (top and bottom): [360x640](renders/all_orders/360x640/) and [390x780](renders/all_orders/390x780/). Diner paper, enamel controls, urgency border, and high contrast visually checked. This is not a hardware-phone or blind gameplay review.
- Duff conditionally authorized merge after matching renders, full rendered autoplay, fresh exact-head code review and CI gates. Verify the main dev build SHA after merge. No CrazyGames submission or new blind review.

## Nov 27 — v4 visual handoff (Codex)
- Isolated branch `codex/rush-handoff-v4` from build 109 / `6d389c5`; v4 ZIP supersedes v3.
  Both ZIP checksums verified and all 21 patch files applied. No conflicting Rush lease found.
  Save v8, Chef Challenge, order rail, equipment, crew perks and input rules remain unchanged.
- Godot 4.7.2: `tools/test.sh` 57/57; full rendered `tools/autoplay.sh` AUTOPLAY PASS,
  including kitchen feedback, tray, rail paging, persistent crew and Chef Challenge.
  Rendered `tests/mobile_touch.gd` passed at 360x640 and 390x780.
- High-contrast kitchen and HUGE shop checked on the 390x780 viewport: scroll range 1142
  with 430 page height, bottom rows and DONE visible. All four walk atlas columns observed
  across repeated legal station moves for each cook; raw engine captures in
  [v4 renders](renders/v4/). No additional runtime changes made beyond the ZIP.
- Autoplay completes despite existing 3D transform/exit warnings and virtual audio fallback.
  Exact-head CI and fresh-eyes code review are required on the PR; no new blind gameplay
  review, merge or release until Duff approves.

## Nov 27 — 8.5 refinement (Codex)
- Build 106 independent first-timer rated 8/10, 37/37 served, four A+ services. Review:
  `docs/reviews/firsttimer_rush_build106.md`.
- Duff approved challenge/economy/specialization/clarity/readability. Save v8 tracks earned
  Chef Challenge, cap 3; strong results add late tables, rough results ease it. Relaxed
  disables bonus pressure. Jo $45 and two-cook onboarding intact.
- More meaningful store choices (prices/gates in `upgrades.gd`); advanced primary-role
  perk after two earned perks and S4. One advanced perk per cook, no stacked freebies.
  True free actions at zero AP. Compact feedback and captions, swipe rail / ALL order view.
- Comparative retest 31,830 service attempts, full report `docs/BALANCE_REFINEMENT.md`.
  Review after deployment; no new score until real independent play.

## Nov 27 — Kitchen Progression & Balance (Codex)
- Approved follow-up to build 104 simulation audit. The $45 Jo unlock and first three
  services stay intact. Later service load ramps by stage, with two big tables from S7.
  No extra tickets simply for buying equipment.
- Store: $65 Entree Tray and $100 station-specific burners open S4. Cast Iron gives the
  kitchen one stress-free RUSH per turn. Existing paid global burners migrate to all four
  station upgrades (save v7); active legacy services keep their saved equipment.
- Dev, Mo and Jo earn productive XP for FIRE, PLATE, RUN and PREP. One service MVP perk pick,
  role-aware offers (Specialist, Expeditor, Veteran, Utility), shared single free action
  per cook per turn, and new recovery, steady hand and prep perks. Station hands help
  one-minute dishes via quick plating. Pause -> CREW shows role, level, XP and perks.
- Adjustable late difficulty lives in TUNE. Evidence: `docs/BALANCE_PROGRESSION.md`,
  `docs/renders/flow_crew_progression.png`, `flow_station_shop.png`, `flow_levelup.png`.
- Human phone playtest still needed; automated results measure comparative behavior,
  not a blind first-timer score.

## Nov 27 — permanent third cook (Codex)
- The $45 THIRD COOK upgrade is bought once per saved night. Jo starts at the pass in every
  following service, including retries; a fresh night still begins with two cooks.
- Save v6 keeps the existing upgrade id and honors paid legacy rentals via `temp_buys`.
  A currently running legacy service resumes unchanged; Jo returns at the next service.
- CREW EXPANDED celebrates the purchase with the existing crew sprites, stamp, sound and haptic.
  Rule tests and autoplay cover price, duplicate purchase, service transition and reload.
  Screenshot: [Crew Expanded](renders/flow_crew_expanded.png).

## Studio mascot (Duff, Nov 26)
- **The three-eyed fox is in every game as a rare cameo, not a pal**: a small event
  that matters but never ruins a run. Duff OKs the fox art on a card before it's built. Rule + this game's idea: `docs/MASCOT.md`.

## Where it is right now
- main = `6e641a5` (PR #36, fox cameo), **build 99 live** (`version.json` = {"code": 99, "sha": "6e641a5"}).
  Live builds:
  - Web: https://duffpowell-commits.github.io/Rush/ (gh-pages, pushed by CI on every main push;
    the gh-pages commit message reads "web build <sha7>").
  - APK: Releases -> `dev` -> `Rush.apk`; `version.json` on the same release shows `{"code", "sha"}`.
  - itch zip: `Rush_web.zip` on the `dev` release (PR #31). If a `BUTLER_API_KEY` secret exists, CI
    also pushes it to itch `3-eyedfox/rush` (channel `html5`) + the APK (`android`); the page stays a
    Draft. No secret = the step skips. Nothing goes public without Duff's yes.
- Recent merges (Nov 26): #33 8.5 plan #4, #34 cross prep + double burners + difficulty review,
  #35 mascot rule, #31 itch zip, #36 fox cameo (service 3).
- Open PRs: none. Working branch: whatever `claude/...` branch the session's harness names, reset
  from main at the start of each PR.
- Focus: **Rush is the game Duff is pushing now** (Nov 26: "Pause all of them we'll continue on
  rush"). Side test window Nov 24 to Dec 1, 2026; Duff decides keep or park on Dec 1 (kill criteria
  in docs/PITCH.md).

## The bar: 8.5 from a blind first-time player (Duff's rule, Nov 26)
Before building a round, write an "8.5 plan" (the short list a first-timer needs to score it 8.5),
get Duff's OK on it once, build it in ONE PR, then run ONE blind first-timer review and report the
score. No one-fix-per-PR loops. A "blind" reviewer plays only the live web build, reads nothing in
the repo, and plays like a new player (see "How to run a blind review").

Score history (first-timer / IGN-style / Claude):
| Build | First-timer | IGN | Claude | Main complaint |
|---|---|---|---|---|
| 70 | 7 | 7 | 7 | stress shows too late |
| 73 | 7 | 7.5 | 7.5 | moving cooks confusing |
| 76 | 7.5 | 7.5 | - | warnings, pacing, feel |
| 79 | 7 | - | - | too easy once upgraded (Temp Cook x2 + Cast Iron, stress 0) |
| 81 | not run | - | - | - |
| 84 | 7 | - | - | s1 too easy, s2 a wall (new station + twist + more tickets), busy rail hard to read, stress spikes late, losing snowballs |
| 89 | - | 7.0 | - | fiddly taps, s1-2 easy then s3 spike, cooks identical, thin animation |
Reviews: `docs/reviews/` (copies of the ones saved so far; earlier first-timer reviews 1-3 and
builds 70-76 were reported in chat only, and their findings are in CLAUDE.md).

## What builds 79 and 81 added (the last two 8.5 rounds)
- Build 79 (PR #27): TEMP COOK shop item (3rd cook, one service), service 4+ one ticket lighter,
  second ticket arrives at once from service 2, END TURN names every burn and quit, FIRE says
  TOO LATE, first move shows its stress cost, tap under a station picks its cook, window plates
  show table numbers, cooks walk, steam, red-ticket shake, critic stamp, RETRY SERVICE on game over.
- Build 81 (PR #28): TEMP COOK price doubles per hire tonight ($45, $90, $180; `temp_buys` in the
  save); every 2 upgrades add +1 table a service (`Upgrades.load_tickets`); twists HEAT WAVE
  (working cooks +1 stress on odd turns; every 4th turn since the Nov 26 difficulty review) and
  PARTY OF 12 (one extra big table; since Nov 26 it takes a small table's place); spent cooks grey
  with DONE, others show a blue moves-left number; hint "TAP FACE, THEN STATION" after turn 1.

## 8.5 plan #3 (Duff: "Build all of it", Nov 26, after the build-84 review)
- Ramp: service 2 has no twist (twists from service 3, `n >= 3` in `Kitchen.start`); acing service 1
  doesn't add a ticket to service 2 (`_house_reads`); the shop says "Next: N tickets, 2 cooks. TEMP COOK
  helps." until a temp is hired. Ticket counts live in one place: `Kitchen.count_for` (game.gd's
  `tickets_for` calls it). Tried 8 tickets in service 1: bot loss went 8% -> 26%, so it stays 7.
- Rail: the table that walks first wears a red URGENT band (`urgent_tid`); a station with waiting dishes
  and nobody there throbs red with "N WAITING" (`waiting_at`, `manned`).
- Stress: hint "FULL STRESS = QUITS" the first time stress rises; a cook 2 from the cap gets a red face
  ring and a red name plate.
- Second wind: `Kitchen.breaks` (1 a service, TUNE "breaks"): the first cook who'd quit takes five
  instead (stress to cap-3, no moves next turn, `crew.brk`, drawn BREAK). END TURN says "DEV TAKES 5";
  `cooks_quitting()` skips them and `cooks_breaking()` names them.
- Polish: bigger moves-left badge, hint "DONE = NO MOVES", COMP CARDS renamed SECOND CHANCE.
- Bot (greedy, 200 seeds, twists on): s1 7%, s2 22%, s3 50%, s4 50%, s5 73% lost (s2 was 36%).
  The bot never reaches the cap (it rests at cap-2), so the second wind doesn't move its numbers.
- Checks: WIND, URGENT, NUDGE PASS; TWIST PASS now expects no twist in service 2; test_second_wind_and_ramp.

## 8.5 plan #4 (Duff: "Build all of it" + three adds in chat, Nov 26, after the build-89 IGN review)
- Taps: open stations share the width and a closed one is a narrow "OPENS S2" slot (`station_rect`,
  `CLOSED_W`); a station's tap zone is its whole column plus a strip above (`station_hit`).
- UNDO (top corner opposite PAUSE): takes back the last move or action, once a turn (`_snap`, `undo`).
- Curve: service 2 rolls a gentle twist (`Kitchen.MILD_EVENTS`: VIP or critic), service 3 none (cold
  opens), the full set from 4. A needs 90 (was 87); speed points full at 75% of the clock left.
- Payout (Duff: "a higher rate for all grades so that if you cant make one session it doesnt
  automatically ruin the next"): `Kitchen.GRADE_BONUS` A+ $30, A $25, B $20, C $15, D/F $10 on top of tips.
- Cook perks, earned (Duff: "make the perks earn able like a level up system"): cooks start bare; after
  each service the cook with the most actions (`crew.acts`, `game.mvp()`) levels up and the player
  picks 1 of 3 (`perk_offer`, seeded so a reload offers the same three) on a LEVEL UP sheet before the
  next service. Perks: GRILL/FRY/SAUTE/COLD HAND (that station's dishes 1 min faster), RUNNER (first
  RUN each turn free), QUICK PLATE (first PLATE free), LIGHT FEET (first step free). `Kitchen.PERKS`,
  `crew.perks/used`, `game.cook_perks` + `levelup` in the save, kept by RETRY. No downsides yet.
- Quitting hurts (Duff's pick, Nov 26: "Gone for the whole night"): a house cook who walks out sits out
  every later service tonight (`game.gone`, saved; `Kitchen.gone` skips them in `start`). RETRY brings
  them back. The grade sheet says "MO WALKED OUT: GONE FOR TONIGHT"; the shop counts the cooks left.
- Feel: a working cook bobs, a cook at a burned station flinches.
- Bot (no perks, greedy, 200 seeds): s1 7%, s2 22%, s3 37%, s4 50%, s5 73% lost. Perks make a real
  night easier as it goes; the bot never earns any.
- Checks: LEVELUP, UNDO PASS; TWIST PASS expects a VIP/critic twist in service 2; test_cook_perks.

## Cross prep, double burners, difficulty review (Duff, Nov 26, in chat)
- CROSS PREP twist (`Kitchen.EVENTS.prep`, from service 4): every `prep_every`-th dish (TUNE, 3)
  needs an ingredient pulled at another station first (`PREP_FROM`: grill <- blue cheese from COLD,
  fry <- garlic butter from SAUTE, saute <- blue cheese from COLD, cold <- steak strips from GRILL).
  The item carries `needs` (station index) until a cook there taps PREP (1 move, no pan); then it
  fires as normal. Ticket rows say "PREP X at STATION"; `waiting_at` counts it where it's prepped.
  Marked tables get +1 minute. PREP PASS, test_cross_prep.
- DOUBLE BURNERS (shop, $100, a kitchen upgrade, not a cook perk, so it survives a walkout):
  `Kitchen.batch` 2, one FIRE also cooks the same dish for the next most urgent table
  (`pans[s].more`); PLATE sends both up; a burn refires both. BURNERS PASS, test_double_burners.
- Difficulty review (greedy bot, 300 seeds, random twists, no perks/shop): before s1 7, s2 24, s3 41,
  s4 57, s5 70, s6 91. Spikes were HEAT WAVE (+30 at s4) and PARTY OF 12 (+42) and the rail growing
  every service. Now: HEAT every 4th turn, the party takes a small table's place (+3 min), past
  service 5 the rail grows every other service (`count_for`). After: s1 7, s2 24, s3 41, s4 48,
  s5 67, s6 67, s7 88, s8 88; every twist within +13 of a plain s4; CROSS PREP +2. With DOUBLE
  BURNERS: s4 23, s5 41. Bot script lives only in scratch (never commit `tools/_bal_tmp.gd`).

## Studio fox cameo (Duff, Nov 26; rule in docs/MASCOT.md)
- Service 3, halfway: the logo fox's head pops up over the calmest cook, who loses 2 of 3 moves
  (`fox_cost` TUNE). Art `assets/art/fox_cameo.png` is the real logo head (Duff's pick). FOX PASS.

## Next, step by step
1. Duff plays build 99 on his phone; his notes outrank the rest. Blind reviews are paused (Duff,
   Nov 26): build fixes and merge on green CI plus a fresh-eyes check.
   Next 8.5 round, if any: plan on one card for Duff first, then one PR.
2. Done Nov 26 after build 81: grade sheet "Next: N tickets" refreshes after a shop buy; PARTY OF 12
   lands mid-service on short nights; "SKIPS REST" on a move that costs a tired cook their rest;
   walk chips now take over the station's name row (FRY / WALK 1). Bot loss rates (greedy bot, 200 seeds, all twists):
   s1 7%, s2 36%, s3 50%, s4 50%, s5 73%.
3. When reviews resume: run the blind first-timer review on the newest build, save it in
   `docs/reviews/`, add the score to the table above. Under 8.5: write the next 8.5 plan, get
   Duff's OK once, build it in one PR.
4. After Dec 1: Duff's keep/park call. If kept, QUEUE.md NEXT (M2 week of services, M3 content).

## How to build and check (cloud sandbox, Linux)
- Godot 4.8-stable Linux binary at `/usr/local/bin/godot`; fresh clone: `godot --headless --path . --import`.
- `git config core.hooksPath .githooks` once per clone (pre-push guard).
- Fast checks: `tools/test.sh` -> must print `TESTS PASS` (parse check + `tests/run_tests.gd`, 46 tests as of build 81).
- Full flow: `tools/autoplay.sh` -> last line `AUTOPLAY PASS` (~8 minutes; run it in the background).
  It rewrites `docs/renders/`; restore them before committing:
  `git checkout -- docs/renders && git clean -fq docs/renders`.
- Both must pass before every push (the guard blocks pushing code the tests didn't pass on).
- PR flow: draft PR -> fresh-context review of `git diff origin/main...HEAD` -> fix -> post a PR
  review whose body starts `FRESH-EYES REVIEW: PASS <full head sha>` (docs/FRESH_EYES.md) -> mark
  ready -> CI green (android, test, gate, fresh-eyes) -> squash-merge. Then wait until `version.json`
  and the gh-pages commit both show the merge sha before calling it live.
- Every gameplay number gets a TUNE slider; every new feature gets an autoplay PASS line and,
  for rules, a unit test.

## Where the code is
- Rules (pure, no nodes, unit-tested): `scripts/kitchen.gd` (tickets, pans, crew, stress, twists
  `EVENTS`, `end_turn`, grading), `scripts/upgrades.gd` (shop items, prices, `apply`).
- Screen: `scripts/game.gd` (drawing, taps, HUD labels, coach hints `_coach_steps`, shop, grade
  sheet, game over, save state). `stress_after()` must mirror `Kitchen.end_turn`'s stress math
  exactly; `test_quit_warning_matches_end_turn` checks it.
- Autoplay checks: `scripts/autoplay.gd` (each `_check(..., "NAME PASS (...)")`).
- Save: `scripts/save_game.gd` (bump VERSION + migrate on format changes).

## How to run a blind review
Use a fresh agent with no repo access in its instructions. It opens the web build in headless
Chromium (Playwright; args `--use-gl=swiftshader --enable-unsafe-swiftshader --ignore-gpu-blocklist`),
phone viewport 390x780 with touch, screenshots to look and taps by coordinates. It plays 3-4
services, shops as it likes, then writes: score /10, what hooked/confused/felt unfair, top 3
changes, how far it got. Never give it the target score or the change list.

## Gotchas
- Godot 4.8 `--headless` for tests; autoplay needs xvfb (the script handles it).
- Commit and push in separate commands (the Claude hook checks a push before the commit exists).
- Never force-push; the pre-push hook blocks rewriting the remote branch.
- Rule-file changes go in their own PR and say why. (Duff retired the `duff-ok` label on Dec 23, 2026.)
- Nothing posts publicly (ads, socials) without Duff's yes. No AI disclosure in marketing copy.
- Signing uses the shared keystone (secret KEYSTONE_PASS). Never make a new key.
- Shop rows sit in a ScrollContainer at big text sizes; autoplay's `_click_node` scrolls to them.

## PR #41 implementation (Nov 27, 2026; candidate, not live)
- Full-body Dev/Mo/Jo atlas, tap-to-command and optional drag. Existing rules, save format and
  stress preview calculations unchanged. Tap a cook then a station; action only from the button.
- Local real-engine autoplay: `TAP COMMAND PASS`, `DRAG COMMAND PASS`, `AUTOPLAY PASS` and
  `CLIP PASS` (15 seconds). Touch smoke: 360x640 and 390x780, including three cooks at an edge
  with huge text. Screenshots: `docs/renders/crew_*.png`. Test suite: 54 passing tests.
- Local virtual display was Xorg (Xvfb unavailable); first autoplay run hit a 3D camera timing
  check, second passed. Eyes dependency installation and release gates still need verification.
- Do not label this build live until the review, combined CI checks, APK and gh-pages SHA match.
  No fresh playtest score; Duff's blind review pause still applies.
