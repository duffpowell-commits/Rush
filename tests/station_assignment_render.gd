extends SceneTree
## Render identical two/three-cook fixtures before and after the drawing change.
var game: Control
var failures := 0
var shots := ""
var baseline := false

func _initialize() -> void:
	await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		if arg == "--baseline":
			baseline = true
	root.get_node("Save").clear()
	var settings := root.get_node("Settings")
	settings.set_value("low_graphics", true)
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await settle()
	for count in [2, 3]:
		game.k.hires = count - 2
		game.k.start(3, 7)
		game.level = 3
		game.sel = 0
		game.k.tickets = [{"id": 901, "table": 17, "time": 8, "t0": 8, "big": false,
			"items": [{"dish": "BURGER", "state": "carried"}, {"dish": "FRIES", "state": "carried"}]}]
		game.k.window = [{"tid": 901, "dish": "BURGER"}, {"tid": 901, "dish": "FRIES"}]
		for c in count:
			game.k.crew[c].at = game.Kitchen.PASS_IX
		game._cook_draw.clear()
		game._after_move()
		check(game.k.crew.size() == count and game.k.window.size() == 2, "busy PASS fixture has requested cooks and plates")
		if is_instance_valid(game.twist_box):
			game.UI.close_sheet(game.twist_box)
			game.twist_box = null
		for mode in ["normal", "contrast", "large", "contrast_large"]:
			settings.set_value("high_contrast", mode.begins_with("contrast"))
			settings.set_value("text_size", 2 if mode.ends_with("large") else 1)
			await settle()
			var state: Dictionary = game.k.to_dict()
			var anchors: Array[Vector2] = []
			var lanes: Array[float] = []
			var colors: Array[Color] = []
			for c in count:
				var link: PackedVector2Array = game.cook_station_link(c)
				var station: Rect2 = game.station_rect(game.Kitchen.PASS_IX)
				check(station.has_point(link[0]) if baseline else on_bottom_edge(station, link[0]), "anchor belongs to PASS")
				check(absf(link[-1].x - game.cook_visual_pos(c).x) < 0.1, "link follows portrait")
				if not baseline:
					for anchor in anchors:
						check(absf(anchor.x-link[0].x) >= 24, "overlapping assignments have separated anchors")
					anchors.append(link[0])
					check(not lanes.has(link[1].y), "shared assignments have distinct branch lanes")
					lanes.append(link[1].y)
					var color: Color = game.cook_link_color(c)
					check(not colors.has(color), "shared assignments have distinct colours")
					colors.append(color)
			await shot("%d_busy_pass_%s" % [count, mode])
			check(game.k.to_dict() == state, "render-only assignment geometry")
		if count == 3 and not baseline:
			await check_walk(settings)
		for c in count:
			game.k.crew[c].at = c
		game._cook_draw.clear()
		game._after_move()
		settings.set_value("high_contrast", false)
		settings.set_value("text_size", 1)
		await settle()
		await shot("%d_split_normal" % count)
	print("STATION ASSIGNMENT PASS" if failures == 0 else "STATION ASSIGNMENT FAIL %d" % failures)
	quit(0 if failures == 0 else 1)

## Hold the drawing clock to capture a real station tap before the portrait arrives.
func check_walk(settings: Node) -> void:
	game.set_process(false)
	for mode in ["normal", "contrast", "large", "contrast_large"]:
		settings.set_value("low_graphics", false)
		settings.set_value("high_contrast", mode.begins_with("contrast"))
		settings.set_value("text_size", 2 if mode.ends_with("large") else 1)
		game.k.crew[0].at = 0
		game.k.crew[0].ap = game.k.move_cost(0, 1)
		game.sel = 0
		game._cook_draw.clear()
		game._tick_fx(0.0)
		game.tap(game.station_rect(1).get_center())
		check(game.k.crew[0].at == 1 and game.k.crew[0].ap == 0, "walk spends its normal cost")
		check(game.displayed_station(0) == 0, "solid link remains at origin during walk")
		check(on_bottom_edge(game.station_rect(0), game.cook_station_link(0)[0]), "solid route starts at origin")
		check(on_bottom_edge(game.station_rect(1), game.cook_station_link(0, true)[0]), "pending route leads to destination")
		var pending := game.cook_station_link(0, true) as PackedVector2Array
		check(pending[1].y - pending[0].y >= 20.0, "pending lane clears the station initials")
		var font := ThemeDB.fallback_font
		check(game.walk_chip_text(font, 0, 1, 180).contains("COMING"), "destination chip describes a walk in progress")
		await shot("walk_pending_" + mode)
		var state: Dictionary = game.k.to_dict()
		for frame in 90:
			game._tick_fx(1.0 / 60.0)
		check(game.displayed_station(0) == 1 and not game.cook_moving(0), "solid link settles at destination")
		check(game.k.to_dict() == state, "arrival changes drawing only")
		check(game.walk_chip_text(font, 0, 1, 180).contains("HERE"), "destination chip settles with the portrait")
		await shot("walk_arrived_" + mode)
	game.set_process(true)
	settings.set_value("low_graphics", true)


func on_bottom_edge(station: Rect2, anchor: Vector2) -> bool:
	return anchor.x >= station.position.x and anchor.x <= station.end.x and absf(anchor.y - station.end.y) <= 0.01


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL " + label)

func settle() -> void:
	for i in 8:
		await process_frame

func shot(name: String) -> void:
	game.field.queue_redraw()
	await RenderingServer.frame_post_draw
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))
