# Dec 1 — Combined candidate + release APK for itch (Duff: "Yes")

One branch for Duff/Vig: the Mon-Sat week with stars (PR #59), dish-specific CROSS PREP with "cake skips" (PR #60) and the FORCE TWIST dev pin (PR #58), merged with both sides kept. Prep ingredient lines on tickets keep a 10 px floor (the pairing test's), plain station lines 11 px. The dev APK stays a debug export (DEV MENU, TUNE, in-app updates from the "dev" release) because Duff tunes from it; itch's Android channel now gets a separate **release** export signed with the same keystone, with no DEV MENU and no in-app updater (itch updates it). CI checks both APKs have the same certificate, the itch one isn't debuggable, and the release web build has no DEV MENU.

# Dec 1 — Week grade and stars (Duff: "Do d and c like you suggested")

D: the six day grades average into one week grade. C: the victory card shows 1-3 stars: week served, no table walked all week, week grade A or better. The title shows the best week and most stars. Display only: a day's walks are saved alongside its grade (`week_walks`, inside save v10, which this PR introduces). An old save's unknown days can't earn the walk star. The week now saves as endless before the weeks-won count, so a crash can't count a week twice. Saturday rules A/B still wait on Duff.

# Dec 1 — Build 135 candidate: the Mon-Sat week (prototype, no balance change)

Blitzo: 8/10 overall, replayability 6.5/10 (no goal in the endless loop, comfortable upgraded kitchens, every run starts the same). Services 1-6 are now Monday to Saturday with a Saturday finale card, a week strip, a WEEK SERVED victory screen and KEEP COOKING into endless 7+. Formulas, twists, prices and the deal are unchanged: the same 40 real-tap nights play row for row as build 135, schedule digest and late-service CSV identical. Save v10 adds `mode`/`week`; v9 saves past Saturday load as endless, earlier ones as this week (earlier grades shown OK). Finale rules (fixed twist, LAST CALL table, stars, week grade) are written up in [WEEK_FINALE_PROPOSAL](WEEK_FINALE_PROPOSAL.md) for Duff's call, not built. Daily seed, alternate crew, unlocks and rotating shop are in [REPLAYABILITY](REPLAYABILITY.md), not built. Polish: ticket station lines 11 px+ and darker, walk-chip reasons never under 10 px, free RUN counted when naming a runner and "FREE RUN USED" when it's gone, shop says what you bought. Jam build untouched; no merge or publication until Duff/Vig verify.

# Dec 1 — CROSS PREP: one ingredient per dish (Duff)

Station-wide ingredients made the cake take steak strips. Each dish now has its own believable pairing, prepped at another station (`Kitchen.PREP_FOR`); cake is exempt and simply skips a prep turn. Every dish preps at the same station as before, so walks, AP and the S4 debut hold. Passing the cake's turn on keeps the prep count (-1%) but made late shop-kit services about 3 points harder over 500 seeds; letting cake simply skip keeps difficulty but has about 13% fewer prep dishes. **Duff picked "cake skips"** (Dec 1): difficulty matches the old pairings within noise ([numbers](benchmarks/cross-prep-pairings.md)). Fresh-eyes review caught an old save with an already-prepped cake crashing its card; it now loads as a plain cake. Old active saves are moved to the new pairings on load; a saved cake prep is dropped, and its ticket keeps the minute it was given. Cards, the hint, the action button and All Orders all say the ingredient, its station and where the dish fires.
Testing: PR #58's FORCE TWIST pin drives forced CROSS PREP checks. CI adds a debug Web artifact (`web-debug-force-twist`) and a real-browser check that the release Web export (Pages/itch) opens no DEV MENU and the debug one pins CROSS PREP. **Open:** the Android APK is a debug export and has the DEV MENU (5 taps on the version), and on main it is also pushed to itch's android channel. Changing that touches signing, so it waits for Duff.

# Nov 30 — Dev menu can force tonight's service twist

Blitzo's build 130 review never saw CROSS PREP from S4 to part of S8. That is luck: from service 4 each service rolls 1 of 7 twists, so a run can easily miss it. Testers needed a way to pin the next twist, especially to check the new in-context CROSS PREP teaching, without changing the schedule for normal play.

The existing DEV MENU (debug exports and the editor only) now has FORCE TWIST (S4+). It starts on RANDOM and cycles through the seven EVENT_IDS names. The choice is session-only, like GOD MODE. When RANDOM, kitchen.start still takes the natural roll, including the same rng draw, so event-schedule digests and rule tests stay identical. A pinned id replaces the roll only from service 4 on; service 1 stays plain, service 3 keeps its fox night, and service 2 stays a mild VIP/critic roll. No balance, save, shop, or presentation changes.

# Nov 30 — Build 130 follow-up: cross-prep is luck, the screen tells the truth

Blitzo rated build 130 8.5/10 and saw no cross-prep from S4 to part of S8. Measured, not assumed: build 128 and 130 deal identical services (5,000 seeds × 8 services, one digest) and identical natural campaigns (40 seeds, real taps). Each service from S4 rolls 1 of 7 twists; no cross-prep through S7 happens 54% of the time. Not a regression, so the schedule and every balance number stay as they are. Guaranteeing it would be a design call for Duff ([report](benchmarks/build130-event-schedule.md)).
UI fixes, all presentation: COOK FIRST hint/tab only while two orders have a dish left to pick; ASCII instead of a glyph the bundled font lacks ("LV 2 TO 3"; rule test scans every script string); a spent cook at a full pass says "NO AP TO RUN" plus who can run; walk chips name the cook's own spot (HERE) and why a walk is cheap (LIGHT FEET, LONG STRIDE, CAP 2); a walking portrait's landing spot is that cook's target; stacked cooks' meters carry their name and say when the change lands; a cooking pan's button says when PLATE opens and a tap on it explains, spending nothing. The cross-prep banner now says "<STATION> FIRES FIRST, THEN PREP" when the kitchen's existing order (`action_here` fires an as-urgent dish first) would otherwise contradict it. Kitchen rules, shop, prices, perks, save v9, art untouched.

# Nov 30 — Cross-prep teaching, not a difficulty nerf

Player reports S5 cross-prep as first wall. Teach actual ingredient PREP → dish FIRE when a live ticket requires it; restore the hint from existing saved flags. Keep all AP, price, stress, grace, progression and other formulas. Matched late-service action-economy benchmark shows detours and more work; no balance adjustment without Duff’s approval.

# Nov 30 — Build 128 feedback

Keep build 128's rules, economy, save, shop, cook selection and destination nameplates. Fix the guide's state and actor checks, protect ambiguous crew gestures from station fallback, name the movement cost unit and busy pan, and label the next perk-earned level without changing progression. Matched six seeds and 18 services plus a four-service purchased-upgrade replay against the exact baseline, identical. Draft-only exact-head CI; no merge or publication.

# Nov 30 — Build 126 web-review follow-up

Keep all of PR #54. Explicit moving destination, separated animated crew hit lanes, manual selection precedence, retained tutorial dish identity and RUN priority, inline shop welcome. Matched six seeds and 18 services against build 124: same next-service counts and results, so no balancing changes. Preserve art, price, save v9 and signing. Real browser persistence validation is a PR-only CI test against the export, not equivalent to native launch checks. Build 127 found loss of saved ticket starting clocks on Continue; preserve existing t0 on read to keep the same speed score after reload, without changing v9 schema or formulas. Draft only; no merge or publication.

# Nov 29 — Build 125 presentation and tap follow-up

Owner authorized presentation/input polish relative to exact PR #53 build 125 head, and a measured S4–6 benchmark without changes to balance. Keep the existing cook grouping and saved-night confirmation. Give action feedback, caption and imminent burn warning separate placements; use an expanded header on landscape, compact portrait warning temporarily takes precedence over the coach band. Name every burn independently of quit/break forecast, retain station-level PLATE NOW and text/contrast settings. Keep intentional direct tap and drag, reject short cross-boundary releases and invisible vertical station slack. Test in the engine at the three requested sizes, with all text/contrast combinations, and keep the separate benchmark reproducible. No art, save, scoring, kitchen rules or signing changes. See HANDOFF and benchmark report. No release or merge.

# Nov 29 — Build 124 station grouping and saved-night confirmation

Owner requested focused polish after Blitzo's 8/10 review. Tested implementation `e686a5d06120022b707f713b5a36c413fdf07c03` from build 124 (`a8e18df8d7e347a5e3f22cbd8059f71d64e05a03`); the existing whole-line portrait layout is intentional to preserve independent touch targets, so clarify real station membership with outlined connectors that follow animated visual centers instead of changing the move/position rules. Keep the station text and all approved controls, fox event, tutorial, balance, artwork and perks. Distinguish display displacement after settling from the brief walk. Title Continue remains a deliberate choice; confirm discard before clearing the v9 run, with cancel prominent. Boot already leads to title, and loss clears the save; browser storage/reload itself was not verified (no Web template). Local rule 65/65, full rendered autoplay/clip, native touch and title flow at three requested resolutions, guidance and contrast at both portrait sizes, three services and deliberate loss all passed. See HANDOFF for exact results and remaining gates. No new rating, no merge or publication.

# Nov 29 — build 120 usability follow-up

Owner feedback: Blitzo 7/10, up from 6, two A+ services with zero walked. Keep mechanics and v9 saves unchanged. The final tutorial considers every eligible runner, automatically selecting on a new pass opportunity while preserving intentional selection thereafter. Do not promise a specific table for RUN: the kitchen chooses the plate. Cook portrait placement uses a shared line allocation and real visual hit coordinates; labels state actual station. Occupied pan status explains the queue and duplicate counts while preserving the timer and burn warning. CI adds the native touch and three-service fixtures; human device testing and exact remote head CI remain distinct gates. No publication or merge of this preview.

# Decisions log (catch-up file for Claude, Grok and any agent)

## 2026-11-28 — Guided service, explicit rush and forecasts (owner landscape playtest)

Duff lost service 1 after serving three tables, with two tickets expiring on the same turn. This candidate is isolated from the unmerged visual polish branches and starts at the local #49 baseline (`4a25b47`); live v0.1.116 is owner-reported, remote main could not be verified.

- **Why — walkouts:** cap simultaneous expiration penalties at the current service limit (including VIP and purchased comps), finish cleanup and stop dealing tickets after the loss. Display is clamped as a second layer. No change to the value of a VIP walk when under the cap.
- **Why — stress:** hide all next-turn forecasts once a service ends; label visible deltas `next`, or omit the delta when space cannot fit the label. Clear transient feedback on loss.
- **Why — onboarding:** normal service 1 has two one-dish tickets at opening and one later, no large tables; 3/5/7/9 default early ticket ramp, later curve unchanged. Pace still adjusts count (the Slammed first service can add follow-up tickets). Checklist follows actual Fire/Plate/Walk to Pass/Run and highlights buttons or destination station; it retires after first served table. Legacy in-progress saves remain unguided; new deals carry an optional flag.
- **Why — walking:** cap long trips at two AP rather than automate RUN, preserving the tactical pass decision and adjacent moves. Existing free-walk perks still discount that cost; no shop changes. This intentionally changes balance and may make distant trips more attractive.
- **Why — rush:** dedicated center button with explicit stress/quit warning; context cannot invoke RUSH even after firing. Keep the three controls in fixed portrait locations so double taps do not spend stress by accident.
- **Why — forecasts:** ticket rows show remaining cook turns; big ticket total sums remaining cooking work, not parallel wall-clock time or walking/serving overhead. NEXT WALK labels the earliest clock without implying it is already expiring.

Regression tests explicitly cover simultaneous expiries, upgraded/VIP limits, legacy save fields, guided milestones and stress forecast clearing. Existing tests updated only where intentional behavior/copy changed. Rendered autoplay checks actual separate RUSH button and checklist, and portrait touch checks at 360×640 and 390×780. Final exact-code run: 61/61 tests, AUTOPLAY PASS, 360×640 and 390×780 touch and four-mode All Orders PASS. Manual portrait opening A, 3/3 served, zero walks, $48 bank; screenshot evidence in offline bundle. Concurrent software-rendered autoplay had unrelated 3D turn/camera timing failures, clean isolated retry passed. Existing Godot teardown warnings remain. GitHub returned 403, no PR or release.


## 2026-11-24 — Eyes copied in from the starter (tools/eyes)
Approved by Duff on Nov 24 ("go ahead and do them both", Rush and Lethemoor; Lethemoor waits for its
other session). Same tool as starter PRs #22/#23: godot-mcp-runtime 4.0.1 (pinned) under xvfb. Rush's
smoke plays NEW GAME -> FIRE -> END TURN. First run found two first-minute problems, logged in
tasks/todo.md. Outside QUEUE NOW (tooling, not the slice).
Synced Nov 24 with starter #23/#24: warnings no longer fail a run; printerr, crashes and a quit
right after the last step do; steps carrying allowErrors still run.

## 2026-11-24 — Rush made from the starter
Duff picked Rush (kitchen tactics) from the Nov 24 games scan and chose a one-week side test next to
Lethemoor. First playable: rules in scripts/kitchen.gd, screen in game.gd, 4 rule tests, autoplay
plays a real service. Open: Duff's playtest decides whether the slice gets real art.

## 2026-11-23 — Studio publisher

Startup shows the approved weathered 3 Eyed Fox Studios logo from the studio Drive folder
during the existing boot. The player can skip the card with the button, Enter, Escape, or
Android Back. Settings → Credits names the publisher.

Newest first. Dates are America/Chicago. Each entry: what changed, why, where the idea came from,
what review found, and what is still open. Add an entry whenever a session changes how agents
work in this repo. AGENTS.md lists this file in its reading order.

## 2026-11-21: Git pre-push hook for every agent; AGENTS.md is the one rulebook (PR #11)
Approved by Duff on Nov 21 ("Build the pre-push hook", "Build the shared rulebook and fix the docs").

**What changed**
- `.githooks/pre-push` runs `.claude/hooks/guard.py --pre-push`. It blocks force pushes (any push
  that rewrites a remote branch), pushes to or deleting main/master, secret or plain key files in
  the pushed commits, and code `tools/test.sh` didn't pass on. Setup per clone:
  `git config core.hooksPath .githooks` (first step in AGENTS.md). `tools/test_push_guard.sh`
  tests it against a local bare remote (14 checks, `PUSH GUARD PASS`).
- AGENTS.md now holds the commands, standing rules, guards and layout. CLAUDE.md starts with
  `@AGENTS.md` and keeps only where things stand plus Claude-only notes. GROK_STANDARDS.md,
  standards/12-testing.md and docs/FRESH_EYES.md point to AGENTS.md and the hook.
- Short "Why" notes were added in every changed file (Duff: "write why in all files for better memory").

**Why**
- Claude Code hooks (`.claude/settings.json`) only fire inside Claude Code. Grok and other agents
  could push to main or force-push without anything stopping them. A Git hook binds every agent.
- Claude Code skips AGENTS.md when a CLAUDE.md exists unless CLAUDE.md imports it with `@AGENTS.md`.
  Rules were split: some only Claude saw, some only other agents saw. Now there's one source.
- `--no-verify` still skips the hook, so CI and the fresh-eyes gate stay the backstop.

**Research behind it** (Grok, Nov 21: X, Reddit, dev blogs on AI coding setups)
- Common advice: rules that keep getting broken become hooks, not prose (r/ClaudeCode,
  "corrected twice = a hook"; already the idea behind guard.py).
- AGENTS.md as the shared file, CLAUDE.md importing it:
  https://codexguild.com/blog/claude-md-agents-md-best-practices and Claude Code memory docs
  https://code.claude.com/docs/en/memory (the `@path` import syntax).
- Keep always-loaded files short (under about 200 lines) and point to topic files instead of copying them.
- Skipped: live Godot-editor connectors for AIs. They need a desktop editor, and Duff is phone-only.
- Ideas ranked but not built yet: a GitHub ruleset that blocks merges until CI + fresh-eyes pass
  (with an exception for the art bots that push to main), skill files for repeated chores, and
  screenshot comparison in CI.

**Review findings** (fresh-eyes, PASS on 6449e33)
- No blockers. Non-blocking notes, not fixed yet:
  - A push that only deletes code files skips the hook's test gate (`--diff-filter=ACMRT`). CI catches it.
  - If `.claude/hooks/guard.py` is missing, the hook warns and lets the push through (on purpose).
  - Pushing a new branch to a bare URL instead of a named remote counts the whole history as new,
    so the test gate may ask for tests on a doc-only branch. Rare, and it errs on the safe side.
  - In Claude Code's mode `--force-with-lease` still gets through. AGENTS.md now says so; the Git hook blocks it.

**Still open (Duff decides)**
- Hunter's Godot version: its BUILD_SPEC says 4.5-stable, while this template and standards/ use 4.6.3.
- Is Hunter the active game? Hunter's docs/PITCH.md says Lethemoor is; its QUEUE.md says Hunter
  coding was greenlit Nov 20. Both logged in hunter's QUEUE.md; nothing changed until Duff says.

## 2026-11-24: Godot 4.7.2 for every game

- Duff: "Lets go 4.7 for all of our games." 4.7.2 is the latest stable; 4.7 adds a stable Godot Android Build Environment (GABE) for exporting from the phone, HDR output and AreaLight3D. CI `GODOT_VERSION`, `config/features` and the engine lines in AGENTS.md / standards moved from 4.6.3 to 4.7.2. Older entries below keep their original version numbers as history.

## 2026-11-27 — Cook sprites and tap commands (approved plan PR #41)
- Tap a visible cook to select, tap an open reachable station to walk (even if occupied), and use
  the large action button to FIRE/PLATE/RUN/PREP/RUSH. Repeated station taps never act or swap cooks.
- A deliberate drag from a cook previews the destination and cost and uses the same movement and
  undo rules. Invalid releases, cancellation, resize, pause and focus loss spend nothing. Native
  touch owns the gesture; emulated mouse events are ignored by the field, not by the rest of the UI.
- Full-body Dev, Mo and Jo sprites are drawn with existing flat-ink art direction; see ART_LOG.
  Hit tests share the visual position, including movement and bob. Kitchen and save code unchanged.
- The previous blind review score is not changed. Fresh-eyes, CI and release verification remain gates.
