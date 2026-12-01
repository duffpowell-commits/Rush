extends SceneTree
var failures := 0
var shots := ""
var game: Control
func _initialize() -> void:
	await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
	root.get_node("Save").clear()
	if OS.get_cmdline_user_args().has("--huge"):
		root.get_node("Settings").set_value("text_size", 3)
		root.get_node("Settings").set_value("high_contrast", true)
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	check(game.cross_prep_cue().is_empty(), "normal opening shows no cross-prep context")
	game.level = 5
	# Use a naturally generated CROSS PREP deal, not invented ticket metadata.
	var seed_value := 1
	while seed_value < 100:
		game.k.start(5, seed_value)
		if game.k.event == "prep":
			break
		seed_value += 1
	check(game.k.event == "prep", "natural service 5 cross-prep event")
	game._after_move()
	game.tonight()
	await process_frame
	var explanation: Label
	for node in game.twist_box.get_children():
		if node is Label and node.text.to_lower().contains("no pan"):
			explanation = node
	check(explanation != null and explanation.text.contains("1 AP") and explanation.text.contains("FIRE"), "Tonight explains normal cost, no pan or carrying, then FIRE")
	check(Rect2(Vector2.ZERO, game.size).encloses(explanation.get_global_rect()), "Tonight explanation stays inside viewport")
	await shot("tonight_cross_prep")
	for node in game.twist_box.get_children():
		if node is Button and node.text == "HEARD!":
			node.pressed.emit()
			break
	await process_frame
	var target: Dictionary = {}
	for t in game.k.tickets:
		for it in t.items:
			if it.has("needs") and target.is_empty():
				target = {"t":t,"item":it}
	check(not target.is_empty(), "first marked ticket already active")
	if target.is_empty() or not game.has_method("cross_prep_cue"):
		check(false, "contextual cross-prep guidance exists")
		quit(1)
		return
	check(not game.cross_prep_cue().is_empty(), "first live cross-prep displays without selecting a ticket")
	var tid: int = target.t.id
	var dish: String = target.item.dish
	var source: int = target.item.needs
	var dest: int = game.Kitchen.DISHES[dish].st
	game.pick_tid = tid
	game._after_move()
	var cue: String = game.cross_prep_cue()
	check(cue.contains(dish) and cue.contains("PREP %s AT %s" % [game.Kitchen.PREP_FOR[dish][1], game.Kitchen.STATIONS[source]]) and cue.contains("FIRE AT " + game.Kitchen.STATIONS[dest]), "first trigger names actual dish, source PREP and destination FIRE")
	var font := ThemeDB.fallback_font
	var box := Vector2(game.field.size.x - 32, 26)
	var fs: int = game.fit_scaled_text(font, cue, box, 18)
	check(font.get_height(fs) <= box.y and font.get_string_size(cue, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= box.x, "context fits actual guide strip")
	var before: Dictionary = game.k.to_dict()
	await shot("first_cross_prep")
	check(game.k.to_dict() == before, "display does not spend AP or change rules")
	game.checkpoint()
	await reload_game()
	check(game.k.to_dict() == before and game.cross_prep_cue() == cue, "resume restores pending prep and guidance without redeal")
	await shot("resumed_cross_prep")
	# Walk through the normal field tap; the actual contextual button may prioritize other pans.
	game.tap(game.cook_visual_pos(0))
	var walk_cost: int = game.k.move_cost(0, source)
	var before_walk: int = game.k.crew[0].ap
	game.tap(game.station_rect(source).get_center())
	check(game.k.crew[0].at == source and game.k.crew[0].ap == before_walk - walk_cost, "normal station tap spends actual walking AP")
	game.pick_tid = tid
	game._after_move()
	var ap_before: int = game.k.crew[0].ap
	check(game.k.action_here(0, false) == "PREP" and game.act_btn.text.contains("PREP"), "source has contextual PREP button")
	game.act_btn.pressed.emit()
	game._after_move()
	check(game.k.crew[0].ap == ap_before - 1 and game.k.ticket(tid).items.any(func(it): return it.dish == dish and it.get("prepped",false)), "PREP costs ordinary one AP and unlocks dish")
	check(game.cross_prep_cue().contains("FIRE AT " + game.Kitchen.STATIONS[dest]), "after PREP guide directs FIRE at cooking station")
	game.checkpoint()
	await reload_game()
	check(game.k.ticket(tid).items.any(func(it): return it.dish == dish and it.get("prepped",false)) and game.cross_prep_cue().contains("FIRE AT " + game.Kitchen.STATIONS[dest]), "resume after PREP keeps ingredient complete and next action")
	await shot("prepped_resume")
	game.tap(game.cook_visual_pos(1))
	game.tap(game.station_rect(dest).get_center())
	game.pick_tid = tid
	game._after_move()
	check(game.k.crew[1].at == dest and game.k.action_here(1, false) == "FIRE" and game.act_btn.text.contains("FIRE"), "another cook can FIRE at the destination after reload")
	game.act_btn.pressed.emit()
	check(game.k.ticket(tid).items.any(func(it): return it.dish == dish and it.state == "cooking"), "normal FIRE begins the prepped dish without a carrying action")
	game.over = true
	check(game.cross_prep_cue().is_empty(), "ended service clears context")
	print("CROSS PREP CONTEXT PASS" if failures == 0 else "CROSS PREP CONTEXT FAIL")
	quit(0 if failures == 0 else 1)
func reload_game() -> void:
	root.remove_child(game)
	game.queue_free()
	await process_frame
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	failures += 0 if ok else 1
func shot(name: String) -> void:
	if not shots.is_empty():
		DirAccess.make_dir_recursive_absolute(shots)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))
