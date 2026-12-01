extends SceneTree
## Build 145 polish (Blitzo's top 5 on PR #61, Dec 1): wide ticket text, the guided Monday's key to the
## moves badge and "T", the move shown on the cook's own station before a tap, an END TURN confirm when a
## pan would burn on the first two days, a points line that says what each part means, and a darker
## backdrop behind the TONIGHT card.
##   godot --path . --resolution 960x540 --script tests/build145_polish.gd -- --shots=DIR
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
	if is_instance_valid(game.twist_box):
		game.UI.close_sheet(game.twist_box)
		game.twist_box = null
	var k = game.k
	var font: Font = ThemeDB.fallback_font
	var wide: bool = game.ticket_rect(0).size.x >= 300.0
	print("field %s, card width %d" % [game.field.size, int(game.ticket_rect(0).size.x)])

	# 1. Ticket text: on a wide card the dish line is at least 19 and the state line 16, and both fit.
	k.tickets = [{"id": 901, "table": 17, "time": 8, "t0": 8, "big": false,
		"items": [{"dish": "BURGER", "state": "wait"}, {"dish": "FRIES", "state": "cooking"}]}]
	var dish_min := 99
	var state_min := 99
	for line in game.ticket_accessibility_layout(game.ticket_rect(0), k.tickets[0]):
		check(font.get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, line.size).x <= line.box.size.x, "ticket line fits: " + str(line.text))
		if line.kind == "dish":
			dish_min = mini(dish_min, int(line.size))
			check(game.dish_at(0, line.box.get_center()) == line.item, "dish row still taps its dish")
		if line.kind == "state":
			state_min = mini(state_min, int(line.size))
	if wide:
		check(dish_min >= 19 and state_min >= 16, "wide card: dish text >= 19, state >= 16 (got %d / %d)" % [dish_min, state_min])
	else:
		check(dish_min >= 12 and state_min >= 11, "phone card keeps its stacked lines (got %d / %d)" % [dish_min, state_min])

	# 2. Guided Monday: a key to the moves badge and "T" while the step banner shows.
	game._build()
	await settle()
	k = game.k
	check(not game.guide_cue().is_empty(), "guided Monday banner is up")
	check(game.has_method("guide_legend") and game.guide_legend().contains("MOVES LEFT") and game.guide_legend().contains("TURNS"),
		"guided Monday explains moves left and T")
	await shot("guided_legend")

	# 3. The picked cook's move is on their own station before any tap.
	var fired := false
	for c in k.crew.size():
		if k.action_here(c, false) == "FIRE":
			game.sel = c
			fired = true
			break
	game._after_move()
	if fired:
		var st: int = k.crew[game.sel].at
		check(game.has_method("here_action_cue") and game.here_action_cue(st) == "FIRE BELOW", "station shows FIRE BELOW before a tap")
		await shot("fire_below")
	else:
		check(false, "found a cook who can FIRE on Monday")

	# 4. END TURN with a pan about to burn: the first press arms, the second ends the turn (days 1-2).
	var pan_ix := -1
	for i in k.pans.size():
		if k.is_open(i) and i < 4:
			pan_ix = i
			break
	k.pans[pan_ix] = {"dish": "BURGER", "left": 0, "sat": 99, "by": 0, "tid": 901}
	var pan2 := -1   # a second pan that burns too: both get the warning (Blitzo build 152)
	for i in range(pan_ix + 1, mini(k.pans.size(), 4)):
		if k.is_open(i):
			pan2 = i
			k.pans[i] = {"dish": "FRIES", "left": 0, "sat": 99, "by": 1, "tid": 901}
			break
	game._after_move()
	var turn_before: int = k.turn
	check(game.has_method("end_confirm_needed") and game.end_confirm_needed(), "burn pending on day 1 needs a confirm")
	game.end_btn.pressed.emit()
	await settle()
	check(k.turn == turn_before, "first END TURN press did not end the turn")
	check(game.end_btn.text.contains("AGAIN"), "END TURN asks for a second tap: " + game.end_btn.text.replace("\n", " "))
	var warn_fx: Array = game.fx.filter(func(e): return e.kind == "text" and e.text == "PLATE IT FIRST?")
	check(not warn_fx.is_empty() and game.station_rect(pan_ix).grow(40).has_point(warn_fx[0].pos) and warn_fx[0].life >= 2.0,
		"PLATE IT FIRST? sits on the burning pan and stays up (Blitzo build 151)")
	check(pan2 >= 0 and warn_fx.size() == 2 and warn_fx.any(func(e): return game.station_rect(pan2).grow(40).has_point(e.pos)),
		"both burning pans get PLATE IT FIRST? (%d warnings)" % warn_fx.size())
	await shot("end_confirm")
	# Build 153: the warning is drawn ON the pan while armed. Check the screen, not just the data.
	check(game.pan_warning(pan_ix) == "PLATE IT FIRST?", "pan_warning names the burning pan while armed")
	game.field.queue_redraw()
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var sr: Rect2 = game.station_rect(pan_ix)
	var spot: Vector2 = root.get_final_transform() * (game.field.get_global_transform_with_canvas() * Vector2(sr.position.x + 8, sr.position.y + 44))
	var px: Color = img.get_pixelv(Vector2i(clampi(int(spot.x), 0, img.get_width() - 1), clampi(int(spot.y), 0, img.get_height() - 1)))
	var red: Color = game.UI.key("bad")
	check(absf(px.r - red.r) < 0.12 and absf(px.g - red.g) < 0.12 and absf(px.b - red.b) < 0.12, "red PLATE IT FIRST? plate is on screen over the pan (pixel %s)" % px)
	game.end_btn.pressed.emit()
	await settle()
	check(k.turn == turn_before + 1, "second press ends the turn")
	game.end_turn()   # code callers never see the confirm
	check(k.turn == turn_before + 2, "end_turn() from code is not held")

	# 5. Points line: says what each part is out of.
	game._grade_sheet("A", {"total": 97, "out": 60, "speed": 22, "pans": 15, "walks": 0, "critic": 0}, "", {"service": 1, "served": 3, "total": 3, "walked": 0, "tips": 25, "bonus": 30})
	game._refresh_points()
	await settle()
	var pts: Label = game.find_child("Points", true, false)
	check(pts != null and pts.text.contains("100 POINTS") and pts.text.contains("SERVED 60/60") and pts.text.contains("SPEED 22/25"), "points line explains its parts")
	await shot("points")
	game.UI.close_sheet(game.sheet_box)

	# 6. TONIGHT card backdrop is near-opaque.
	game.between = false
	k.event = "critic"
	game.tonight()
	await settle()
	if is_instance_valid(game.twist_box):
		var dim: ColorRect = game.twist_box.get_meta("sheet").get_child(0)
		check(dim.color.a >= 0.89, "TONIGHT backdrop alpha %.2f >= 0.9" % dim.color.a)
		await shot("tonight")
	else:
		check(false, "TONIGHT card opened")

	# 8. Build 149 (Blitzo): the action button keeps its fitted height after a two-line label, so it never
	# covers the cook's STRESS plate.
	if is_instance_valid(game.twist_box):
		game.UI.close_sheet(game.twist_box)
		game.twist_box = null
	game.between = false
	game.act_btn.text = "DEV: STEAK IN 2\nPLATE WHEN UP"
	game.fit_button_text(game.act_btn, Vector2(176, 96), 24)
	await settle()
	check(game.act_btn.size.y <= 97.0, "action button back to its fitted height (%.0f)" % game.act_btn.size.y)
	var fo: Vector2 = game.field.get_global_rect().position
	for c in game.k.crew.size():
		var cp: Vector2 = game.cook_visual_pos(c) + fo
		var plate := Rect2(cp.x - 50, cp.y + game.COOK_R + 44, 100, 22)
		check(not plate.intersects(game.act_btn.get_global_rect()), "cook %d STRESS plate clear of the action button" % c)
	# The burn confirm keeps a quit warning; and it is week Mon/Tue only (not endless).
	var kk = game.k
	for i in kk.pans.size():
		if kk.is_open(i) and i < 4:
			kk.pans[i] = {"dish": "BURGER", "left": 0, "sat": 99, "by": 0, "tid": 901}
			break
	game._after_move()
	var mo: int = 1
	kk.crew[mo].stress = kk.stress_cap   # worked this turn at the cap: END TURN walks MO out
	kk.crew[mo].acted = true
	var quits: Array = game.cooks_quitting() + game.cooks_breaking()
	game._end_pressed()
	check(not quits.is_empty() and game.end_btn.text.contains("BURNS") and game.end_btn.text.contains("AGAIN") and (game.end_btn.text.contains("QUIT") or game.end_btn.text.contains("TAKES 5")),
		"armed confirm keeps BURNS and the quit warning (%s): %s" % [quits, game.end_btn.text.replace("\n", " / ")])
	kk.crew[mo].stress = 0
	kk.crew[mo].acted = false
	game._after_move()
	var was_mode: String = game.mode
	game.mode = "endless"
	check(not game.end_confirm_needed(), "no burn confirm outside the week")
	game.mode = was_mode
	# Points that pass 100 say so.
	game._grade_sheet("A+", {"total": 100, "out": 60, "speed": 25, "pans": 15, "walks": 0, "critic": 8}, "", {"service": 2, "served": 4, "total": 4, "walked": 0, "tips": 40, "bonus": 30})
	game._refresh_points()
	await settle()
	var pts2: Label = game.find_child("Points", true, false)
	check(pts2 != null and pts2.text.contains("= 108, MAX 100"), "points line shows the cap: " + (pts2.text.replace("\n", " / ") if pts2 != null else "none"))
	game.UI.close_sheet(game.sheet_box)
	await settle()
	# Shop: the bank line holds its height when it turns into the BOUGHT stamp.
	game.cash = 999
	game.open_shop()
	await settle()
	var bank: Label = game.find_child("Bank", true, false)
	var h0: float = bank.size.y
	game.UI.close_sheet(bank.get_parent())
	await settle()
	game.open_shop(false, "lamps", 40)
	await settle()
	var bank2: Label = game.find_child("Bank", true, false)
	check(absf(bank2.size.y - h0) < 0.5, "shop bank line same height before/after a buy (%.0f / %.0f)" % [h0, bank2.size.y])
	await shot("shop_bought")
	game.UI.close_sheet(bank2.get_parent())
	await settle()
	# Build 153: shop panel height stays put through a THIRD COOK buy (the WELCOME row is always there).
	game.cash = 999
	game.open_shop()
	await settle()
	var pb: Label = game.find_child("Bank", true, false)
	var panel0: float = pb.get_parent().get_parent().size.y
	game.UI.close_sheet(pb.get_parent())
	await settle()
	game.open_shop(true, "temp", 45)
	await settle()
	var pb2: Label = game.find_child("Bank", true, false)
	check(absf(pb2.get_parent().get_parent().size.y - panel0) < 0.5, "shop panel same height after THIRD COOK (%.0f / %.0f)" % [panel0, pb2.get_parent().get_parent().size.y])
	game.UI.close_sheet(pb2.get_parent())
	await settle()
	# Build 153: a waiting pan says it's a wait; an empty rail says so; PLATE right after a walk plates.
	var kw = game.k
	game.between = false
	game.over = false
	var cw: int = 0
	var stw: int = kw.crew[cw].at
	kw.pans[stw] = {"dish": "BURGER", "left": 1, "sat": 0, "by": cw, "tid": 901}
	game.sel = cw
	kw.guided_opening = false   # the guided Monday swaps in its own step cue on this button
	game._after_move()
	check(game.act_btn.text.contains("WAIT") and game.act_btn.text.contains("UP IN 1"), "waiting pan's button says WAIT: " + game.act_btn.text.replace("\n", " / "))
	kw.pans[stw] = {}
	var saved_tickets: Array = kw.tickets
	kw.tickets = []
	check(game.rail_clear_text().begins_with("RAIL CLEAR"), "empty rail says RAIL CLEAR: " + game.rail_clear_text())
	kw.tickets = saved_tickets
	var other := -1
	for i in mini(kw.pans.size(), 4):
		if kw.is_open(i) and i != stw:
			other = i
			break
	kw.crew[cw].ap = 3
	kw.pans[other] = {"dish": "FRIES", "left": 0, "sat": 0, "by": cw, "tid": kw.tickets[0].id if not kw.tickets.is_empty() else 901}
	game.tap(game.station_rect(other).get_center())
	await settle()
	check(kw.crew[cw].at == other, "tap walked the cook to the pan")
	game.act()
	await settle()
	check(kw.pans[other].is_empty(), "PLATE right after the walk plates the pan (Blitzo build 153 #4)")
	# Build 154: a ticket whose pan is up says UP: PLATE (not "0T / COOKING").
	var kt = game.k
	var tk: Dictionary = {"id": 951, "table": 13, "time": 8, "t0": 8, "big": false, "items": [{"dish": "SCAMPI", "state": "cooking"}]}
	kt.tickets.append(tk)
	var sp := -1
	for i in mini(kt.pans.size(), 4):
		if kt.is_open(i) and kt.pans[i].is_empty():
			sp = i
			break
	kt.pans[sp] = {"dish": "SCAMPI", "left": 0, "sat": 0, "by": 0, "tid": 951}
	var tl: Array = game.ticket_accessibility_layout(game.ticket_rect(0), tk)
	var st_line: Array = tl.filter(func(l): return l.kind == "state")
	var d_line: Array = tl.filter(func(l): return l.kind == "dish")
	check(not st_line.is_empty() and st_line[0].text == "UP: PLATE" and not d_line[0].text.contains("0T"), "up pan's ticket says UP: PLATE (%s / %s)" % [d_line[0].text, st_line[0].text])
	kt.pans[sp] = {}
	kt.tickets.erase(tk)
	# Build 154: the status line has its own dark strip.
	var sl: Label = game.note   # by reference: a HUD rebuild renames the node
	check(sl != null and sl.has_theme_stylebox_override("normal"), "status line sits on its own strip")
	# Build 154: with three cooks (Jo at the pass, Mo next door) no point on a station picks a cook.
	if not game.perks.has("temp"):
		game.perks.append("temp")
	game._new_service()
	game._build()
	await settle()
	if is_instance_valid(game.twist_box):
		game.UI.close_sheet(game.twist_box)
		game.twist_box = null
	var k3 = game.k
	check(k3.crew.size() >= 3, "third cook on the line (%d cooks)" % k3.crew.size())
	if k3.crew.size() >= 3:
		k3.crew[2].at = game.Kitchen.PASS_IX
		k3.crew[1].at = game.Kitchen.PASS_IX - 1
		game._after_move()
		await settle()
		var hits: Array[String] = []
		for i in game.Kitchen.STATIONS.size():
			var h: Rect2 = game.station_hit(i)
			for gx in 6:
				for gy in 6:
					var pt := h.position + Vector2(h.size.x * (gx + 0.5) / 6.0, h.size.y * (gy + 0.5) / 6.0)
					if game.cook_at(pt) >= 0:
						hits.append("%s %s" % [game.Kitchen.STATIONS[i], pt])
		check(hits.is_empty(), "no point on any station picks a cook (%d hits: %s)" % [hits.size(), hits.slice(0, 3)])
	# Intro: SKIP stops paging at once.
	var intro: Control = load("res://scenes/intro.tscn").instantiate()
	root.add_child(intro)
	await settle()
	var i0: int = intro.i
	intro.done()
	intro.next()
	var IntroScript = load("res://scripts/intro.gd")
	check(IntroScript.fallback_action(6.0, true) == "wait" and IntroScript.fallback_action(12.0, true) == "wait",
		"intro fallback waits while the title is still loading")
	check(IntroScript.fallback_action(6.0, false) == "go", "intro fallback goes at once when the load failed / loader idle")
	check(IntroScript.fallback_action(24.0, true) == "go", "intro fallback gives up waiting at the cap even if the load says IN_PROGRESS")
	check(intro.has_method("done") and intro.get("leaving") == true and intro.i == i0 and intro.text.text.contains("KITCHEN"), "intro SKIP leaves at once and stops paging")
	root.get_node("Loader")._path = ""   # stay on this test's scene
	intro.queue_free()
	await settle()

	# 7. Every twist's TONIGHT card fits at HUGE text (CI's week_render only saw the one Saturday rolled:
	# CROSS PREP put HEARD! 2-4 px off a 360x640 screen).
	# LARGE (2) and HUGE (3) apply on load: rebuild the scene for each. Shop and (MAX) header at both
	# (Blitzo build 150), every twist's Saturday card at HUGE.
	for ts in [2, 3]:
		root.get_node("Settings").set_value("text_size", ts)
		game.queue_free()
		await settle()
		root.get_node("Save").clear()
		game = load("res://scenes/game.tscn").instantiate()
		root.add_child(game)
		current_scene = game
		await settle()
		if is_instance_valid(game.twist_box):
			game.UI.close_sheet(game.twist_box)
			game.twist_box = null
		var tname: String = "LARGE" if ts == 2 else "HUGE"
		game.cash = 999
		game.open_shop()
		await settle()
		var b0: Label = game.find_child("Bank", true, false)
		var hb0: float = b0.size.y
		game.UI.close_sheet(b0.get_parent())
		await settle()
		game.open_shop(false, "lamps", 40)
		await settle()
		var b1: Label = game.find_child("Bank", true, false)
		check(absf(b1.size.y - hb0) < 0.5, "%s shop bank line same height before/after a buy (%.0f / %.0f)" % [tname, hb0, b1.size.y])
		game.UI.close_sheet(b1.get_parent())
		await settle()
		game._grade_sheet("A+", {"total": 100, "out": 60, "speed": 25, "pans": 15, "walks": 0, "critic": 8}, "", {"service": 2, "served": 4, "total": 4, "walked": 0, "tips": 40, "bonus": 30})
		game._refresh_points()
		await settle()
		var p3: Label = game.find_child("Points", true, false)
		check(p3 != null and (p3.text.contains("100/100 POINTS (MAX)") if ts == 3 else (p3.text.contains("(MAX)") or p3.text.contains("= 108, MAX 100"))), "%s points line says MAX: %s" % [tname, p3.text.replace("\n", " / ") if p3 != null else "none"])
		game.UI.close_sheet(game.sheet_box)
		game.between = false
		await settle()
		var kh = game.k
		kh.guided_opening = false
		var sh: int = kh.crew[0].at
		kh.pans[sh] = {"dish": "SCAMPI", "left": 1, "sat": 0, "by": 0, "tid": 1}
		game.sel = 0
		game._after_move()
		await settle()
		await settle()
		var fo2: Vector2 = game.field.get_global_rect().position
		var clear: bool = game.act_btn.size.y <= 97.0
		for c in kh.crew.size():
			var cp2: Vector2 = game.cook_visual_pos(c) + fo2
			clear = clear and not Rect2(cp2.x - 50, cp2.y + game.COOK_R + 44, 100, 22).intersects(game.act_btn.get_global_rect())
		check(game.act_btn.text.contains("WAIT") and clear, "%s wait cue fits its button and clears STRESS (%s, h %.0f)" % [tname, game.act_btn.text.replace("\n", " / "), game.act_btn.size.y])
		kh.pans[sh] = {}
		if ts == 2:
			continue
		var view := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1.0)
		for ev in [""] + preload("res://scripts/kitchen.gd").EVENTS.keys():
			if is_instance_valid(game.twist_box):
				game.UI.close_sheet(game.twist_box)
				game.twist_box = null
			await settle()
			game.level = 6   # Saturday: the finale card is the tallest
			game.k.service = 6
			game.k.event = ev
			game.tonight()
			await settle()
			var off: Array[String] = []
			for c in game.twist_box.find_children("*", "Control", true, false):
				if (c is Button or c is Label) and c.is_visible_in_tree() and not view.encloses(c.get_global_rect()):
					off.append("%s %s" % [c.name, c.get_global_rect()])
			check(off.is_empty(), "HUGE Saturday card fits: %s %s" % [ev, off])
	root.get_node("Settings").set_value("text_size", 1)

	print("BUILD145 POLISH PASS" if failures == 0 else "BUILD145 POLISH FAIL")
	quit(0 if failures == 0 else 1)


func shot(name: String) -> void:
	if shots.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(shots)
	game.field.queue_redraw()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func settle() -> void:
	for i in 4:
		await process_frame


func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	failures += 0 if ok else 1
