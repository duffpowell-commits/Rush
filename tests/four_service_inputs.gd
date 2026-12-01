extends SceneTree
## Four normal services through the field tap and button handlers, no debug cash or rule mutation.
var game: Control
var shots := ""
var seed_value := 7
var service_limit := 4
func _initialize() -> void:
	await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		if arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
		if arg.begins_with("--services="):
			service_limit = int(arg.trim_prefix("--services="))
	root.get_node("Save").clear()
	root.get_node("Settings").set_value("low_graphics", true)
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	game.rng.seed = seed_value
	for service in range(1, service_limit + 1):
		var turns := 0
		while not game.between and not game.over and turns < 80:
			for c in game.k.crew.size():
				if game.k.crew[c].stress >= game.k.stress_cap - 2 and game.k.crew[c].hand.is_empty():
					continue
				for guard in 8:
					if not game.k.can_act(c):
						break
					game.tap(game.cook_visual_pos(c))
					if game.sel != c:
						fail("cook tap missed")
						return
					if game.k.action_here(c, false) != "":
						game.act_btn.pressed.emit()
						continue
					var goal: int = game.k._bot_goal(c)
					var at: int = game.k.crew[c].at
					if goal < 0 or goal == at:
						break
					var step := at + signi(goal - at)
					while not game.k.is_open(step):
						step += signi(goal - at)
					game.tap(game.station_rect(step).get_center())
					if game.k.crew[c].at == at:
						break
			game.end_btn.pressed.emit()
			turns += 1
			await process_frame
		if not game.between or game.over:
			fail("service %d incomplete served=%d/%d walked=%d turns=%d event=%s" % [service, game.k.served, game.k.total, game.k.walked, turns, game.k.event])
			return
		print("INPUT SERVICE %d grade=%s served=%d/%d walked=%d turns=%d bank=%d event=%s" % [service, game.k.grade(), game.k.served, game.k.total, game.k.walked, turns, game.cash, game.k.event])
		await shot("service_%d" % service)
		if service == service_limit:
			break
		game.find_child("ShopButton", true, false).pressed.emit()
		await process_frame
		for id in ["temp", "tray", "lamps", "meal", "tray2"]:
			var button: Button = game.find_child("Buy_" + id, true, false)
			if is_instance_valid(button) and not button.disabled:
				button.pressed.emit()
				await process_frame
				if not game.perks.has(id):
					fail("purchase not persisted: " + id)
					return
				print("INPUT BOUGHT " + id)
				await shot("shop_" + id)
		var top: Node = get_nodes_in_group("sheet").back()
		press_text(top, "DONE")
		await process_frame
		game.sheet_box.find_child("NextService", true, false).pressed.emit()
		await process_frame
		if is_instance_valid(game._lvl_box):
			for child in game._lvl_box.get_children():
				if child is Button and child.name.begins_with("Perk_"):
					child.pressed.emit()
					break
		await process_frame
		if is_instance_valid(game.twist_box):
			press_text(game.twist_box, "HEARD!")
		await process_frame
	if not game.perks.has("temp") or not game.perks.has("tray"):
		fail("required upgrades missing")
		return
	if service_limit >= 6:
		# Start a separate saved late service with the earned shop kit, then deliberately idle.
		var owned: Array = game.perks.duplicate()
		root.remove_child(game)
		game.queue_free()
		await process_frame
		root.get_node("Save").write({"level":6,"cash":0,"score":0,"perks":owned})
		game = load("res://scenes/game.tscn").instantiate()
		root.add_child(game)
		current_scene = game
		await process_frame
		for turn in 80:
			if game.over:
				break
			game.end_btn.pressed.emit()
			await process_frame
		if not game.over or game.k.walked != game.lives_max or root.get_node("Save").exists():
			fail("late deliberate loss did not clear save")
			return
		print("LATE DELIBERATE LOSS PASS walked=%d/%d" % [game.k.walked,game.lives_max])
		await shot("late_deliberate_loss")
	print("FOUR INPUT SERVICES PASS" if service_limit == 4 else "%d INPUT SERVICES PASS" % service_limit)
	quit(0)
func press_text(node: Node, label: String) -> bool:
	if node is Button and node.text == label:
		node.pressed.emit()
		return true
	for child in node.get_children():
		if press_text(child, label):
			return true
	return false
func shot(name: String) -> void:
	if not shots.is_empty():
		DirAccess.make_dir_recursive_absolute(shots)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))
func fail(message: String) -> void:
	print("FAIL " + message)
	quit(1)
