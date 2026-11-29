extends SceneTree
## Actual game scene service flow using the existing greedy bot; separate deliberate loss.
var game: Control
var shots := ""
var seed_value := 42

func _initialize() -> void:
	await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		if arg.begins_with("--seed="):
			seed_value = int(arg.trim_prefix("--seed="))
	root.get_node("Save").clear()
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	game.rng.seed = seed_value
	for service in [1, 2, 3]:
		var guard := 0
		while not game.between and not game.over and guard < 80:
			game.bot_play_turn()
			guard += 1
			await process_frame
		print("SERVICE %d grade=%s served=%d walked=%d turns=%d seed=%d" % [service, game.k.grade(), game.k.served, game.k.walked, guard, seed_value])
		await shot("service_%d" % service)
		if not game.between or game.over:
			print("FAIL three-service run")
			quit(1)
			return
		var checkpoint: Dictionary = root.get_node("Save").read()
		if int(checkpoint.get("level", 0)) != service + 1 or checkpoint.has("kitchen"):
			print("FAIL completed service checkpoint")
			quit(1)
			return
		print("PASS completed service saves next service %d" % (service + 1))
		if service < 3:
			var offers: Array = game.perk_offer(game.levelup)
			game.next_service()
			if not offers.is_empty():
				game.pick_perk(offers[0])
			if is_instance_valid(game.twist_box):
				game.twist_box.queue_free()
				game.twist_box = null
			await process_frame
	root.remove_child(game)
	game.queue_free()
	root.get_node("Save").clear()
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	for i in 80:
		if game.over:
			break
		game.end_turn()
		await process_frame
	await shot("deliberate_loss")
	if not game.over or game.k.walked != game.lives_max or root.get_node("Save").exists():
		print("FAIL deliberate loss")
		quit(1)
		return
	print("THREE SERVICES AND DELIBERATE LOSS PASS: walked %d/%d" % [game.k.walked, game.lives_max])
	quit(0)

func shot(name: String) -> void:
	if not shots.is_empty():
		DirAccess.make_dir_recursive_absolute(shots)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))
