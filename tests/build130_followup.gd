extends SceneTree
## Build 130 follow-up (Blitzo, 8.5/10): rendered checks for each fix, at the size it runs at.
##   godot --path . --resolution 390x780 --script tests/build130_followup.gd -- --shots=DIR
## Stale COOK FIRST, the level-up line's glyphs, NO AP beside TO RUN, explained walk discounts and the
## cook's own spot, a walking portrait's landing spot, stacked cooks' stress, and an early PLATE tap.
var failures := 0
var shots := ""
var game: Control


func _initialize() -> void:
	await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
	root.get_node("Save").clear()
	root.get_node("Settings").set_value("low_graphics", true)
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	var font: Font = ThemeDB.fallback_font
	game.level = 5
	game.perks = ["temp"]
	game.cook_perks = {"DEV": ["walk"]}
	game.rng.seed = 5
	game._new_service()
	game._build()
	await settle()
	if is_instance_valid(game.twist_box):
		game.UI.close_sheet(game.twist_box)
	var k = game.k
	for i in 4:
		k.end_turn()
	await settle()

	# 1. COOK FIRST: the hint and the picked tab only while two orders still have a dish to choose.
	check(game.pickable_tickets() == k.tickets.filter(func(t): return t.items.any(func(it): return it.state == "wait")).size(), "pickable orders counted from live dishes")
	var t0: Dictionary = k.tickets[0]
	game.pick_tid = t0.id
	for it in t0.items:
		it.state = "cooking"
	game._after_move()
	check(not game.ticket_has_waiting(t0), "a fully fired order has nothing left to pick")
	var hint = game.Coach.teach(game, "pick", "TAP TICKET: COOK FIRST", func(): return false)
	if hint != null:
		hint.set_meta("turn", k.turn)
	for other in k.tickets:
		if other != t0:
			for it in other.items:
				it.state = "cooking"
	game._coach_next()
	await settle()
	check(hint == null or not is_instance_valid(hint) or hint.is_queued_for_deletion(), "COOK FIRST hint leaves once fewer than two orders can be picked")
	await shot("cook_first_stale")
	for t in k.tickets:
		for it in t.items:
			it.state = "wait"
	game.pick_tid = 0

	# 2. Level-up line: every character is in the bundled font (Web has no system fallback).
	game.levelup = "DEV"
	game.open_levelup()
	await settle()
	var sub: Label = game._lvl_box.get_child(1)
	var tofu := false
	for i in sub.text.length():
		tofu = tofu or (sub.text.unicode_at(i) >= 32 and not font.has_char(sub.text.unicode_at(i)))
	check(sub.text.contains("LV 2 TO 3") and not tofu, "perk reward level line uses bundled glyphs: " + sub.text.get_slice("\n", 0))
	await shot("perk_reward_glyphs")
	game.UI.close_sheet(game._lvl_box)
	game.levelup = ""
	await settle()

	# 3. A spent cook at a full pass: no bare NO MOVES beside "1 TO RUN".
	for c in k.crew.size():
		k.crew[c].at = game.Kitchen.PASS_IX
	k.crew[0].stress = 2
	k.crew[1].stress = 4
	k.crew[2].stress = 5
	k.crew[2].ap = 0
	k.window.append({"tid": k.tickets[0].id, "dish": k.tickets[0].items[0].dish})
	game.sel = 2
	game._cook_draw.clear()
	game._after_move()
	await settle()
	check(game.act_btn.text.contains("NO AP TO RUN") and game.act_btn.text.contains("CAN RUN"), "spent JO at a full pass names who can run: " + game.act_btn.text.replace("\n", " / "))
	# 4. Stacked cooks: each meter line names its cook, the change says when, and nothing overlaps.
	var rects: Array = []
	for c in k.crew.size():
		var line: String = game.stress_line(font, c, game.stress_after(c), 60.0)
		check(line.begins_with(k.crew[c].name), "stacked stress line names the cook: " + line)
		var change: String = game.stress_change_line(font, c, game.stress_after(c), 60.0)
		check(change == "" or change.contains("IF IDLE") or change.contains("IDLE") or change.contains("END") or change.contains("REST"), "stress change says when: " + change)
		rects.append(Rect2(game.cook_visual_pos(c) - Vector2(30, 0), Vector2(60, 1)))
	for a in rects.size():
		for b in range(a + 1, rects.size()):
			check(not rects[a].intersects(rects[b]), "stacked meters keep apart")
	await shot("pass_stack")

	# 5. Walk chips: the cook's own spot says HERE; discounts say why (Light Feet, the 2 AP cap).
	k.crew[0].at = 0
	k.crew[0].ap = 3
	k.crew[0].used = []
	k.crew[1].at = 2
	k.crew[2].at = game.Kitchen.PASS_IX
	game.sel = 0
	game._after_move()
	await settle()
	check(game.walk_chip_text(font, 0, 0, 200.0) == "DEV HERE", "own station chip says HERE")
	check(game.walk_reason(0, 1) == "LIGHT FEET" and k.move_cost(0, 1) == 0, "free adjacent step names Light Feet")
	check(game.walk_reason(0, game.Kitchen.PASS_IX).contains("CAP 2"), "a four-station walk names the 2 AP cap: " + game.walk_reason(0, game.Kitchen.PASS_IX))
	k.cook_perks = {}
	k.crew[0].perks = []
	check(game.walk_reason(0, 1) == "" and game.walk_reason(0, 3) == "CAP: MAX 2 AP", "no perk: plain step, capped walk says MAX 2 AP")
	k.crew[0].perks = ["walk"]
	game._after_move()
	await settle()
	await shot("walk_chips")

	# 6. Early PLATE: the button says when; a tap on the cook's own pan says so and spends nothing.
	for t in k.tickets:   # (this seed is a cross-prep night: no ingredient waits at the grill for this check)
		for it in t.items:
			it.erase("needs")
	k.pans[0] = {"tid": k.tickets[0].id, "dish": "STEAK", "left": 2, "sat": 0, "rushed": false, "by": 0, "grace": 0}
	game._after_move()
	await settle()
	var before: Dictionary = k.to_dict()
	game.tap(game.station_rect(0).get_center())
	await settle()
	check(k.to_dict() == before, "own pan tap spends nothing")
	check(game.note.text.contains("NOT UP YET") and game.act_btn.text.contains("PLATE WHEN UP") and game.act_btn.disabled, "early PLATE says when: " + game.act_btn.text.replace("\n", " / "))
	await shot("early_plate")
	k.pans[0] = {}

	# 7. A walking portrait: tapping where it is heading picks that cook, not the station under it.
	k.crew[1].at = 1
	k.crew[1].ap = 3
	game.sel = 0
	var settled: Vector2 = game.cook_settled_pos(1)
	game._cook_draw[1] = settled + Vector2(150, 0)   # still sliding in from the right
	game._cook_draw[0] = game.cook_pos(0)
	var before_walk: Dictionary = k.to_dict()
	check(game.cook_moving(1), "portrait is mid-walk")
	game.tap(settled)
	check(game.sel == 1 and k.to_dict() == before_walk, "tap on a walking cook's landing spot selects that cook and moves nobody")
	game.sel = 0
	game._begin_gesture(0, settled)
	game._end_gesture(0, settled)
	check(game.sel == 1 and k.to_dict() == before_walk, "touch press/release on the landing spot does the same")
	game._cook_draw.clear()
	await settle()
	print("BUILD130 FOLLOWUP PASS" if failures == 0 else "BUILD130 FOLLOWUP FAIL %d" % failures)
	quit(0 if failures == 0 else 1)


func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	failures += 0 if ok else 1


func settle() -> void:
	for i in 8:
		await process_frame


func shot(name: String) -> void:
	if not shots.is_empty():
		DirAccess.make_dir_recursive_absolute(shots)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))
