extends SceneTree
var failures := 0
var shots := ""
func _initialize() -> void:
	await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	game.k.start(1, 7)
	game.k.fire(0)
	game._after_move()
	check(not game.guide_cue().contains("PLATE"), "cooking cue does not promise PLATE before ready")
	check(game.guide_target() == "COOK" and game.guide_cue().contains("MO") and game.guide_cue().contains("FIRE"), "while first dish cooks, guide another cook to available work")
	check(game.occupied_status(0) == "PAN BUSY", "pan occupancy identifies the pan, not inability to walk")
	await shot("cooking")
	game.k.end_turn()
	game.k.end_turn()
	game.k.crew[0].ap = 0
	game.k.crew[1].at = 0
	game.k.crew[1].ap = 2
	game.sel = 0
	game._after_move()
	check(game.guide_target() == "COOK" and game.guide_cue().contains("MO"), "ready pan guides available second cook rather than END TURN")
	await shot("alternate_plate")
	game.k.crew[0].ap = 2
	game.k.crew[0].at = 0
	game.k.crew[1].at = 1
	game.sel = 0
	var p: Vector2 = game.station_rect(1).get_center()
	game._cook_draw[0] = p - Vector2(58, 0)
	game._cook_draw[1] = p + Vector2(58, 0)
	# Deliberate tap between two very close moving portraits, in station territory.
	var midpoint: Vector2 = (game.cook_visual_pos(0) + game.cook_visual_pos(1)) / 2.0
	var before: Dictionary = game.k.to_dict()
	game.tap(midpoint)
	check(game.k.to_dict() == before and game.sel == 0, "ambiguous moving portrait gap never becomes a station move")
	game._begin_gesture(0, midpoint)
	game._cook_draw.clear()
	game._end_gesture(0, midpoint)
	check(game.k.to_dict() == before and game.sel == 0, "ambiguous press cannot become a move when portraits animate away")
	game.levelup = "DEV"
	game.open_levelup()
	var head = game.find_child("LevelUp", true, false)
	check(head != null and head.text.contains("PERK") and not head.text.contains("LEVEL UP"), "perk reward heading does not claim level already increased")
	check(game._lvl_box.get_child(1).text.contains("LV 1 TO 2"), "perk reward shows current and earned level")
	await create_timer(0.4).timeout
	await shot("perk_reward")
	print("BUILD128 FOLLOWUP PASS" if failures == 0 else "BUILD128 FOLLOWUP FAIL %d" % failures)
	quit(0 if failures == 0 else 1)
func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	failures += 0 if ok else 1

func shot(name: String) -> void:
	if not shots.is_empty():
		DirAccess.make_dir_recursive_absolute(shots)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))
