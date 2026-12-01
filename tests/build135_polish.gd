extends SceneTree
## Build 135 candidate polish (Blitzo: late-game text, free RUN wording, shop feedback), rendered.
##   godot --path . --resolution 390x780 --script tests/build135_polish.gd -- --shots=DIR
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
	await settle()
	var font: Font = ThemeDB.fallback_font
	# A late, busy board: endless 8, a cross-prep roll found by scanning seeds (never assigned).
	game.mode = "endless"
	game.level = 8
	game.perks = ["temp", "tray"]
	game.cook_perks = {"DEV": ["walk", "run"], "MO": ["long_stride"]}
	for s in range(1, 300):
		game.rng.seed = s
		game._new_service()
		if game.k.event == "prep":
			break
	game._build()
	await settle()
	if is_instance_valid(game.twist_box):
		game.UI.close_sheet(game.twist_box)
		game.twist_box = null
	var k = game.k
	for i in 6:
		k.end_turn()
	game.sel = 0
	game._after_move()
	await settle()

	# 1. Ticket rows: the station / PREP line is at least 11 px and never wider than its box.
	var smallest := 99
	var smallest_prep := 99   # an ingredient line ("GARLIC BUTTER: COLD") has its own floor, 10 px, like the pairing test
	var prep_seen := false
	for i in mini(game.rail_tickets().size(), 4):
		var t: Dictionary = game.rail_tickets()[i]
		for line in game.ticket_accessibility_layout(game.ticket_rect(i), t):
			if line.kind == "state":
				var it: Dictionary = t.items[line.item]
				var is_prep: bool = it.has("needs") or it.get("prepped", false)
				if is_prep:
					smallest_prep = mini(smallest_prep, int(line.size))
					prep_seen = true
				else:
					smallest = mini(smallest, int(line.size))
				check(font.get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, line.size).x <= line.box.size.x, "ticket line fits: " + str(line.text))
	check(prep_seen, "a prep line was on the board (the 10 px floor checked something)")
	check(smallest >= 11 and smallest_prep >= 10, "ticket station lines at least 11 px, prep lines 10 (smallest %d / %d)" % [smallest, smallest_prep])
	# 2. Walk chips: the reason line is never under 10 px and names the perk or the cap.
	var reasons: Array = []
	for i in game.Kitchen.STATIONS.size():
		if i != k.crew[0].at and k.is_open(i) and k.move_cost(0, i) <= k.crew[0].ap:
			var why: String = game.walk_reason(0, i)
			if why != "":
				reasons.append(why)
	check(not reasons.is_empty() and reasons.all(func(w): return w.contains("FEET") or w.contains("MAX 2")), "walk reasons name Light Feet or the cap: " + str(reasons))
	await shot("late_board")

	# 3. Free RUN: a RUNNER one step from the pass with 1 AP can run it (walk 1 + free RUN).
	for c in k.crew.size():
		k.crew[c].used = []
	k.crew[0].at = 2
	k.crew[0].ap = 1
	k.crew[1].at = game.Kitchen.PASS_IX
	k.crew[1].ap = 0
	k.crew[2].at = 0
	k.crew[2].ap = 0
	k.window.append({"tid": k.tickets[0].id, "dish": k.tickets[0].items[0].dish})
	check(k.is_free(0, "RUN") and k.move_cost(0, game.Kitchen.PASS_IX) == 1, "setup: DEV is a fresh RUNNER, one AP from the pass")
	game.sel = 1
	game._after_move()
	await settle()
	check(game.act_btn.text.contains("DEV CAN RUN"), "spent MO at the pass: a RUNNER with 1 AP counts: " + game.act_btn.text.replace("\n", " / "))
	# The RUNNER's one free action already spent this turn: the button says so.
	k.crew[0].at = game.Kitchen.PASS_IX
	k.crew[0].ap = 0
	k.crew[0].used = ["walk"]
	game.sel = 0
	game._after_move()
	await settle()
	check(game.act_btn.text.contains("FREE RUN USED"), "a RUNNER who spent the free action says FREE RUN USED: " + game.act_btn.text.replace("\n", " / "))
	await shot("free_run_used")

	# 4. Shop: buying says what it bought, for how much, and the row stays in view.
	game.between = true
	game.cash = 200
	game.perks = ["temp"]
	game.level = 4
	game.open_shop()
	await settle()
	var b: Button = game.find_child("Buy_lamps", true, false)
	b.pressed.emit()
	await settle(30)
	var got: Label = game.find_child("Bank", true, false)
	var row: Button = game.find_child("Buy_lamps", true, false)
	var view := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	check(got != null and got.text.contains("HEAT LAMPS") and got.text.contains("-$40") and game.perks.has("lamps") and game.cash == 160, "shop banner names the buy and its price: " + (got.text.replace("\n", " / ") if got else "-"))
	check(row != null and row.disabled and row.text.contains("OWNED") and view.encloses(row.get_global_rect()) and view.encloses(got.get_global_rect()), "bought row OWNED and on screen")
	await shot("shop_bought")
	print("BUILD135 POLISH PASS" if failures == 0 else "BUILD135 POLISH FAIL %d" % failures)
	quit(0 if failures == 0 else 1)


func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	failures += 0 if ok else 1


func settle(n: int = 8) -> void:
	for i in n:
		await process_frame


func shot(name: String) -> void:
	if not shots.is_empty():
		DirAccess.make_dir_recursive_absolute(shots)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))
