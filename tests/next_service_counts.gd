extends SceneTree
## Matched-seed comparison: run unchanged on build 124 and the candidate.
func _initialize() -> void:
	await process_frame
	var settings := root.get_node("Settings")
	var save := root.get_node("Save")
	for seed_value in [1, 7, 42, 123, 456, 999]:
		settings.set_value("pace", 1)
		settings.set_value("house_ease", 0)
		save.clear()
		var game = load("res://scenes/game.tscn").instantiate()
		root.add_child(game)
		current_scene = game
		await process_frame
		game.rng.seed = seed_value
		for service in [1, 2, 3]:
			var count: int = game.k.total
			var guard := 0
			while not game.between and not game.over and guard < 80:
				game.bot_play_turn()
				guard += 1
			var preview: int = game.tickets_for(game.level)
			print("COUNT,%d,%d,%d,%s,%d,%d,%d,%d,%d" % [seed_value, service, count, game.k.grade(), game.k.served, game.k.walked, preview, game.chef_pressure, settings.get_value("house_ease")])
			if game.over or not game.between or service == 3:
				break
			var offers: Array = game.perk_offer(game.levelup)
			game.next_service()
			if not offers.is_empty():
				game.pick_perk(offers[0])
			if is_instance_valid(game.twist_box):
				game.twist_box.queue_free()
				game.twist_box = null
			if game.k.total != preview:
				print("FAIL preview/deal mismatch")
				quit(1)
				return
			await process_frame
		root.remove_child(game)
		game.queue_free()
		await process_frame
	print("MATCHED SEED COUNTS PASS")
	quit(0)
