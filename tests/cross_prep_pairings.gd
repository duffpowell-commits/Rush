extends SceneTree
## Dec 1 (Duff): dish-specific cross-prep, rendered. The dev menu's FORCE TWIST pin starts service 4 on
## CROSS PREP; every dish's prep ticket reads ingredient, prep station and where it fires; the button and
## the hint say the same; then whole service 4s are played through the real tap handlers.
##   godot --path . --resolution 390x780 --script tests/cross_prep_pairings.gd -- --shots=DIR [--huge]
var failures := 0
var shots := ""
var huge := false
var game: Control


func _initialize() -> void:
	await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		if arg == "--huge":
			huge = true
	var st: Node = root.get_node("Settings")
	st.set_value("low_graphics", true)
	st.set_value("text_size", 3 if huge else 1)
	var dev: Node = root.get_node("DebugMenu")
	dev.forced_twist = "prep"   # PR #58's pin, exactly what a tester taps in the DEV MENU
	await load_service4(5)
	check(game.k.service == 4 and game.k.event == "prep", "FORCE TWIST pin starts service 4 on CROSS PREP")
	var font: Font = ThemeDB.fallback_font
	var K = game.Kitchen
	var marked: Array = []
	for t in game.k.tickets + game.k.incoming.map(func(i): return i.ticket):
		for it in t.items:
			if it.has("needs"):
				marked.append(it.dish)
	check(not marked.is_empty() and not marked.has("CAKE"), "dishes marked, never cake: " + str(marked))

	# Every pairing on a card: title says where it fires, the line under it the ingredient and its station.
	var dishes: Array = K.PREP_FOR.keys()
	for page in range(0, dishes.size(), 4):
		var rail: Array = []
		for j in range(page, mini(page + 4, dishes.size())):
			var dish: String = dishes[j]
			rail.append({"id": 900 + j, "table": 40 + j, "time": 9 - j % 4, "t0": 9, "big": false,
				"items": [{"dish": dish, "state": "wait", "needs": K.prep_station(dish)}]})
		game.k.tickets = rail
		game.rail_off = 0
		game._after_move()
		await settle()
		for i in rail.size():
			var t: Dictionary = game.rail_tickets()[i]
			var dish: String = t.items[0].dish
			var lines: Array = game.ticket_accessibility_layout(game.ticket_rect(i), t)
			var title: Dictionary = lines.filter(func(l): return l.kind == "dish")[0]
			var sub: Dictionary = lines.filter(func(l): return l.kind == "state")[0]
			var want_sub := "%s: %s" % [K.PREP_FOR[dish][1], K.STATIONS[K.prep_station(dish)]]
			check(str(title.text).ends_with(">" + K.station_of(dish)) and sub.text == want_sub, "%s card: '%s' / '%s'" % [dish, title.text, sub.text])
			check(int(sub.size) >= 10 and font.get_string_size(sub.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sub.size).x <= sub.box.size.x, "%s prep line readable: %d px" % [dish, int(sub.size)])
		await shot("pairings_%d" % (page / 4 + 1))

	# Button and hint at the source station: same ingredient, same station, same destination.
	var dish := "PASTA"
	game.k.tickets = [{"id": 990, "table": 12, "time": 8, "t0": 8, "big": false, "items": [{"dish": dish, "state": "wait", "needs": K.prep_station(dish)}]}]
	for i in game.k.pans.size():
		game.k.pans[i] = {}
	game.k.crew[0].at = K.prep_station(dish)
	game.k.crew[0].ap = game.k.ap
	game.k.crew[0].used = []
	game.sel = 0
	game.pick_tid = 0
	game._after_move()
	await settle()
	var btn: String = game.act_btn.text
	var cue: String = game.cross_prep_cue()
	check(btn.contains("PREP PARMESAN AT COLD") and btn.contains("T12 PASTA > SAUTE"), "button: " + btn.replace("\n", " / "))
	check(cue == "T12 PASTA: PREP PARMESAN AT COLD, THEN FIRE AT SAUTE", "hint: " + cue)
	await shot("pasta_button")
	var ap0: int = game.k.crew[0].ap
	game.act_btn.pressed.emit()
	await settle()
	check(game.k.crew[0].ap == ap0 - 1 and game.k.ticket(990).items[0].get("prepped", false), "PREP costs 1 AP, as before")
	check(game.cross_prep_cue() == "T12 PASTA: PARMESAN READY, NOW FIRE AT SAUTE", "after PREP: " + game.cross_prep_cue())
	await shot("pasta_ready")

	# Whole service 4s on CROSS PREP through the tap handlers, with the usual first-week kit.
	var done := 0
	for s in [11, 12, 13, 14, 15, 16]:
		await load_service4(s)
		var res := await play_service()
		print("SERVICE4 seed=%d %s" % [s, res])
		done += int(res.begins_with("COMPLETE"))
		check(res.contains("cakes=0") and res.contains("prep_ok=true"), "seed %d: every marked dish prepped through taps, no cake" % s)
	check(done >= 1, "at least one forced CROSS PREP service 4 completed through taps (%d of 6)" % done)
	dev.forced_twist = ""
	st.set_value("text_size", 1)
	root.get_node("Save").clear()
	print("CROSS PREP PAIRINGS PASS" if failures == 0 else "CROSS PREP PAIRINGS FAIL %d" % failures)
	quit(0 if failures == 0 else 1)


func load_service4(seed_value: int) -> void:
	if game != null and is_instance_valid(game):
		root.remove_child(game)
		game.queue_free()
		await process_frame
	root.get_node("Save").write({"level": 4, "cash": 0, "perks": ["temp", "tray", "lamps", "meal"]})
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await settle()
	game.rng.seed = seed_value
	game._new_service()   # the same path NEXT SERVICE takes; the pin decides the twist
	game._after_move()
	if is_instance_valid(game.twist_box):
		game.UI.close_sheet(game.twist_box)
		game.twist_box = null
	await settle()


func play_service() -> String:
	var k = game.k
	var marked := 0
	var cakes := 0
	for t in k.tickets + k.incoming.map(func(i): return i.ticket):
		for it in t.items:
			marked += int(it.has("needs"))
			cakes += int(it.dish == "CAKE" and it.has("needs"))
	var preps := 0
	var turns := 0
	while not game.between and not game.over and turns < 80:
		for c in k.crew.size():
			if k.crew[c].stress >= k.stress_cap - 2 and k.crew[c].hand.is_empty():
				continue
			for guard in 8:
				if not k.can_act(c):
					break
				game.tap(game.cook_visual_pos(c))
				if game.sel != c:
					break
				var a: String = k.action_here(c, false)
				if a != "":
					game.act_btn.pressed.emit()
					preps += int(a == "PREP")
					continue
				var goal: int = k._bot_goal(c)
				var at: int = k.crew[c].at
				if goal < 0 or goal == at:
					break
				var step := at + signi(goal - at)
				while not k.is_open(step):
					step += signi(goal - at)
				game.tap(game.station_rect(step).get_center())
				if k.crew[c].at == at:
					break
		game.end_btn.pressed.emit()
		turns += 1
		await process_frame
	var left := 0
	for t in k.tickets:
		for it in t.items:
			left += int(it.has("needs"))
	var outcome := "COMPLETE %s %d/%d" % [k.grade(), k.served, k.total] if game.between and not game.over else "LOST %d/%d walked=%d" % [k.served, k.total, k.walked]
	return "%s marked=%d preps=%d cakes=%d prep_ok=%s" % [outcome, marked, preps, cakes, str(preps + left <= marked and (game.over or preps == marked))]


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
