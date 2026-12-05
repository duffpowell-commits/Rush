extends SceneTree
## Live viewport touch smoke; run with --resolution 360x640 or 390x780 on a display.
## Optional -- --shots=/absolute/directory to save engine evidence.
var game: Control
var failures := 0


func _initialize() -> void:
	await process_frame
	root.get_node("Settings").set_value("low_graphics", false)
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await frames(3)
	game.k.start(1, 7)
	game._cook_draw.clear()
	game._after_move()
	await frames(3)
	var mo: Vector2 = game.cook_visual_pos(1)
	var grill: Vector2 = game.station_rect(0).get_center()
	var before: int = game.k.crew[1].ap
	await touch(mo, mo)
	check(game.sel == 1 and game.k.crew[1].ap == before, "short touch selects only")
	var grill_top: Vector2 = game.station_rect(0).position + Vector2(game.station_rect(0).size.x / 2, 0)
	await touch(grill_top - Vector2(0, 6), grill_top + Vector2(0, 6))
	check(game.k.crew[1].ap == before and game.k.crew[1].at != 0, "short drift from outside station does not move")
	await touch(grill, grill)
	check(game.sel == 1 and game.k.crew[1].at == 0 and game.k.crew[1].ap == before - 1, "occupied destination spends one AP")
	await touch(grill, grill)
	check(game.k.crew[1].ap == before - 1 and game.k.pans[0].is_empty(), "same station does nothing")
	await frames(15)
	await shot("two_cooks")
	game.k.hires = 1
	game.k.start(3, 7)
	game.level = 3
	game.sel = 0
	game._cook_draw.clear()
	game._after_move()
	await frames(3)
	var jo: Vector2 = game.cook_visual_pos(2)
	var cold: Vector2 = game.station_rect(3).get_center()
	var ap: int = game.k.crew[2].ap
	await touch(jo, cold)
	check(game.sel == 2 and game.k.crew[2].at == 3 and game.k.crew[2].ap == ap - 1, "drag commits once with emulated mouse enabled")
	game.k.crew[0].at = 0
	game.k.crew[1].at = 0
	game.k.crew[2].at = 0
	game._cook_draw.clear()
	root.get_node("Settings").set_value("text_size", 3)
	game._after_move()
	await frames(4)
	for c in game.k.crew.size():
		var p: Vector2 = game.cook_visual_pos(c)
		check(p.x >= game.COOK_R and p.x <= game.field.size.x - game.COOK_R, "edge cook stays on screen")
		await touch(p, p)
		check(game.sel == c, "edge sprite selects exact cook")
	await shot("three_cooks_huge")
	for c in game.k.crew.size():
		game.k.crew[c].at = game.Kitchen.PASS_IX
	game._cook_draw.clear()
	game._after_move()
	await frames(5)
	for c in game.k.crew.size():
		var p: Vector2 = game.cook_visual_pos(c)
		await touch(p, p)
		check(game.sel == c, "pass touch selects exact cook %d" % c)
		for o in range(c + 1, game.k.crew.size()):
			check(absf(p.x - game.cook_visual_pos(o).x) >= 86.0, "pass touch bounds separated")
	check(game.has_method("cook_station_link"), "station association has a visible connector")
	if game.has_method("cook_station_link"):
		for c in game.k.crew.size():
			var link: PackedVector2Array = game.cook_station_link(c)
			check(on_bottom_edge(game.station_rect(game.Kitchen.PASS_IX), link[0]), "settled pass connector points to actual station")
			check(absf(link[-1].x - game.cook_visual_pos(c).x) < 0.1, "connector follows visible cook")
	await shot("three_pass_huge")
	root.get_node("Settings").set_value("high_contrast", true)
	await frames(5)
	await shot("three_pass_contrast_huge")
	root.get_node("Settings").set_value("high_contrast", false)

	game.k.start(1, 7)
	game.level = 1
	game.k.fire(0)
	game.k.end_turn()
	game.k.end_turn()
	game.k.plate(0)
	game.k.move(1, game.Kitchen.PASS_IX)
	game.sel = 0
	game._cook_draw.clear()
	game._after_move()
	await frames(4)
	check(game.sel == 1 and not game.act_btn.disabled and game.act_btn.text.contains("RUN"), "final cue selects eligible runner and enables RUN")
	for child in game.get_children():
		if child.name.begins_with("Coach_"):
			check(not child.visible, "legacy coach cannot obscure guided RUN")
	var settled: Vector2 = game.cook_pos(1)
	var destination: Rect2 = game.station_rect(game.Kitchen.PASS_IX)
	# Recreate a mid-walk draw position without changing the logical move or its AP cost.
	game._cook_draw[1] = game.station_rect(1).get_center() + Vector2(0, 145)
	var moving_link: PackedVector2Array = game.cook_station_link(1)
	check(game.crew_frame(1) == 1 and on_bottom_edge(destination, moving_link[0]), "transition still associates runner with PASS")
	check(absf(moving_link[-1].x - game.cook_visual_pos(1).x) < 0.1, "moving connector follows animated portrait")
	game._cook_draw[1] = settled
	check(game.crew_frame(1) != 1 and game.k.crew[1].at == game.Kitchen.PASS_IX, "settled runner remains associated with PASS")
	# A tracked waiting dish must not hide a legal RUN for another dish on PASS.
	game.k.tickets.append({"id": 999, "table": 99, "time": 9, "big": false, "items": [{"dish": "FRIES", "state": "wait"}]})
	game.pick_tid = 999
	game.pick_ix = 0
	game._after_move()
	check(game.guide_cue().contains("RUN") and not game.guide_cue().contains("END TURN"), "RUN takes precedence over a tracked waiting dish")
	# Preserve tracked dish identity from wait through carried, even after FIRE selection clears.
	var mixed: Dictionary = game.k.ticket(999)
	mixed.items.push_front({"dish": "BURGER", "state": "wait"})
	game.pick_ix = 1
	game._after_move()
	mixed.items[1].state = "carried"
	game.k.window.append({"tid": 999, "dish": "FRIES"})
	game._after_move()
	check(game.pick_ix == -1 and game.guide_order().item.dish == "FRIES" and game.guide_order().item.state == "carried", "tracked fries stay tracked on PASS")
	check(game.guide_cue().contains("RUN"), "carried fries cue prioritizes RUN")
	game.pick_tid = 0
	game.pick_ix = -1
	game._after_move()
	game._cook_draw[1] = settled - Vector2(50, 0)
	check(game.has_method("cook_nameplate") and game.call("cook_nameplate", 1).contains("TO PASS"), "moving nameplate explicitly names destination")
	game.field.queue_redraw()
	await shot("moving_destination")
	game._cook_draw[1] = settled
	check(game.has_method("cook_nameplate") and not game.call("cook_nameplate", 1).contains("TO PASS"), "settled nameplate names membership")
	await shot("tutorial_run")
	var other: Vector2 = game.cook_visual_pos(0)
	await touch(other, other)
	check(game.sel == 0 and game.guide_cue().contains("THEN RUN"), "manual cook selection remains meaningful during final cue")
	# Ambiguous overlap must not choose a cook merely by iteration order.
	var midpoint: Vector2 = (game.cook_visual_pos(0) + game.cook_visual_pos(1)) / 2.0
	game._cook_draw[0] = midpoint - Vector2(20, 0)
	game._cook_draw[1] = midpoint + Vector2(20, 0)
	midpoint = (game.cook_visual_pos(0) + game.cook_visual_pos(1)) / 2.0
	check(game.cook_at(midpoint) == -1, "ambiguous close-cook tap rejected")
	for c in [0, 1]:
		check(game.cook_at(game.cook_visual_pos(c)) == c, "moving close cooks have independent targets")
	game._cook_draw.clear()
	game._guided_actor_key = ""
	game._select_cook(0)
	check(game.sel == 0 and game.guide_cue().contains("THEN RUN"), "explicit selection is not overwritten by stale guide actor")
	game.cash = 300
	game.open_shop()
	var buy_jo: Button = game.find_child("Buy_temp", true, false)
	buy_jo.pressed.emit()
	await frames(4)
	var welcome: Label = game.find_child("ShopWelcome", true, false)
	check(welcome != null and welcome.text.contains("JO") and game.find_child("CrewExpanded", true, false) == null, "Jo purchase stays in shop with welcome")
	await shot("shop_jo")
	for sheet in get_nodes_in_group("sheet"):
		sheet.queue_free()
	await frames(2)
	game.k.start(3, 7)
	game.level = 3
	game.k.tickets = [{"id": 990, "table": 10, "time": 8, "big": false, "items": [{"dish": "BURGER", "state": "wait"}]}, {"id": 991, "table": 11, "time": 8, "big": false, "items": [{"dish": "BURGER", "state": "wait"}]}]
	game.k.crew[0].at = 0
	game.sel = 0
	game.k.fire(0)
	game._cook_draw.clear()
	game._after_move()
	await frames(4)
	check(game.occupied_status(0) == "1 QUEUED (1 SAME)", "occupied station identifies queued duplicate")
	await shot("occupied_queue_huge")
	# Concurrent warning and feedback/caption must not obscure the controls or each other.
	var settings := root.get_node("Settings")
	var subs := root.get_node("Subs")
	for mode in ["normal", "contrast", "large", "contrast_large", "huge", "contrast_huge"]:
		settings.set_value("text_size", 3 if mode.ends_with("huge") else (2 if mode.ends_with("large") else 1))
		settings.set_value("high_contrast", mode.begins_with("contrast"))
		settings.set_value("subtitles", true)
		await frames(3)
		game.k.pans[0].left = 0
		game.k.pans[0].sat = game.k.burn_limit(game.k.pans[0])
		game.k.breaks = 0
		game.k.crew[0].stress = game.k.stress_cap - 1
		game.k.crew[0].acted = true
		game._after_move()
		game._fx_text(Vector2.ZERO, "TABLE OUT!", game.UI.ACCENT)
		subs.clear()
		subs.cue("[Pan crackles — burned]")
		await frames(3)
		check(game.burn_warning.visible and game.burn_warning.text.contains("GRILL") and game.end_btn.text.contains("QUIT"), mode + " independent burn and quit warnings")
		check(game.feedback.text == "TABLE OUT!" and subs.showing() == "Pan crackles — burned", mode + " feedback and polished caption both visible")
		var rects: Array[Rect2] = [game.feedback.get_global_rect(), game.burn_warning.get_global_rect(), subs._bg.get_global_rect(), game.act_btn.get_global_rect(), game.rush_btn.get_global_rect(), game.end_btn.get_global_rect()]
		check(game.burn_warning.get_global_rect().end.y <= game.station_rect(0).position.y + 0.1, mode + " warning clears station controls")
		for i in 3:
			for j in range(i + 1, rects.size()):
				check(not rects[i].intersects(rects[j]), mode + " separated message/control %d/%d" % [i, j])
		await shot("feedback_" + mode)
		settings.set_value("subtitles", false)
		await frames(2)
		check(subs.showing().is_empty() and game.burn_warning.visible, mode + " captions optional; warning stays")
	print("MOBILE TOUCH PASS %s" % str(root.size) if failures == 0 else "MOBILE TOUCH FAIL %d" % failures)
	quit(0 if failures == 0 else 1)


func on_bottom_edge(station: Rect2, anchor: Vector2) -> bool:
	return anchor.x >= station.position.x and anchor.x <= station.end.x and absf(anchor.y - station.end.y) <= 0.01


func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


func touch(from: Vector2, to: Vector2) -> void:
	var tr: Transform2D = root.get_final_transform() * game.field.get_global_transform()
	var e := InputEventScreenTouch.new()
	e.pressed = true
	e.position = tr * from
	Input.parse_input_event(e)
	await frames(2)
	if from != to:
		var drag := InputEventScreenDrag.new()
		drag.position = tr * to
		drag.relative = tr.basis_xform(to - from)
		Input.parse_input_event(drag)
		await frames(2)
	var up := InputEventScreenTouch.new()
	up.position = tr * to
	Input.parse_input_event(up)
	await frames(2)


func shot(name: String) -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			var path := a.trim_prefix("--shots=")
			DirAccess.make_dir_recursive_absolute(path)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(path.path_join(name + ".png"))
