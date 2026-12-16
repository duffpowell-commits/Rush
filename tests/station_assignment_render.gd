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
		game.k.crew[1].at = 1
		game.k.crew[2].at = game.Kitchen.PASS_IX
		var target: int = game.Kitchen.PASS_IX
		game.k.crew[0].at = 0
		game.k.crew[0].ap = game.k.move_cost(0, target)
		game.sel = 0
		game._cook_draw.clear()
		game._tick_fx(0.0)
		game.tap(game.station_rect(target).get_center())
		check(game.k.crew[0].at == target and game.k.crew[0].ap == 0, "walk spends its normal cost")
		check(game.displayed_station(0) == 0, "solid link remains at origin during walk")
		check(on_bottom_edge(game.station_rect(0), game.cook_station_link(0)[0]), "solid route starts at origin")
		check(on_bottom_edge(game.station_rect(target), game.cook_station_link(0, true)[0]), "pending route leads to destination")
		var pending := game.cook_station_link(0, true) as PackedVector2Array
		check(pending.size() == 4 and pending[1].y == pending[2].y and pending[0].x == pending[1].x and pending[2].x == pending[3].x, "one uninterrupted horizontal route between two end caps")
		check(pending[3] == game.cook_station_link(0)[0], "pending path ends at current assignment")
		check(pending[0].y - pending[1].y == 5, "dash stroke stays inside unused footer strip")
		for other in [1, 2]:
			var badge: Vector2 = game.cook_station_link(other)[0] + Vector2.DOWN * 13
			for j in range(1, pending.size()):
				check(Geometry2D.get_closest_point_to_segment(badge, pending[j-1], pending[j]).distance_to(badge) > 16, "entire route clears foreign initial including shared PASS")
			var portrait: Vector2 = game.cook_visual_pos(other)
			check(pending[1].y + 2 < portrait.y - 60, "horizontal route clears portrait and raised AP badge")
		check_pass_layout(target)
		await shot("three_plates_" + mode)
		check_rendered_route_and_urgency(pending, target)
		var font := ThemeDB.fallback_font
		check(game.walk_chip_text(font, 0, target, 180).contains("COMING"), "destination chip describes a walk in progress")
		await shot("walk_pending_" + mode)
		var state: Dictionary = game.k.to_dict()
		for frame in 90:
			game._tick_fx(1.0 / 60.0)
		check(game.displayed_station(0) == target and not game.cook_moving(0), "solid link settles at destination")
		check(game.k.to_dict() == state, "arrival changes drawing only")
		check(game.walk_chip_text(font, 0, target, 180).contains("HERE"), "destination chip settles with the portrait")
		await shot("walk_arrived_" + mode)
	game.set_process(true)
	settings.set_value("low_graphics", true)


func check_pass_layout(target: int) -> void:
	game.k.tickets = []
	game.k.window = []
	for time in [1, 2, 3]:
		var ticket := {"id": 900 + time, "table": 10 + time, "time": time, "t0": 8, "big": false,
			"items": [{"dish": "BURGER", "state": "wait"}]}
		game.k.tickets.append(ticket)
		game.k.window.append({"tid": ticket.id, "dish": "BURGER"})
		check(game.pass_table_label(ticket) == ["!T11", "!T12", "T13"][time-1], "urgent marker threshold at one, two and three turns")
	game.k.pans[0] = {"dish": "BURGER", "left": 3, "sat": 0, "by": 0}
	var pan: Rect2 = game.station_rect(0)
	check(game.occupied_status(0).contains("SAME"), "two-line queue and busy pan fixture")
	var food: Rect2 = game.pan_food_circle(pan, pan.position.y + 37 + 30)
	check(food.size.x * 0.78 >= 26 and food.position.y >= pan.position.y + 67 and food.end.y <= pan.end.y - 38, "busy pan dish art keeps 26 logical pixels and clears both labels")
	var station: Rect2 = game.station_rect(target)
	for has_action in [true, false]:
		var rows: Array[Rect2] = game.pass_rows(station, has_action)
		for row in rows:
			check(station.encloses(row) and row.size.y >= 14, "PASS art, ID and RUN rows remain readable inside station")
		check(rows[0].end.y <= rows[1].position.y and rows[1].end.y <= rows[2].position.y, "PASS rows do not overlap")
		var slot: float = rows[1].size.x / 3
		var font := ThemeDB.fallback_font
		var fs: int = game.fit_scaled_text(font, "!T12", Vector2(slot - 2, rows[1].size.y), 12)
		check(fs >= 9 and font.get_string_size("!T12", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= slot - 2, "urgent ID fits one of three slots")


func check_rendered_route_and_urgency(route: PackedVector2Array, target: int) -> void:
	var image := root.get_texture().get_image()
	var tr: Transform2D = root.get_final_transform() * game.field.get_global_transform()
	var left := Vector2i(tr * route[2])
	var right := Vector2i(tr * route[1])
	var color: Color = game.cook_link_color(0)
	var gap := 0
	var longest := 0
	for x in range(left.x, right.x + 1):
		var visible := false
		for y in range(left.y - 1, left.y + 2):
			if color_distance(image.get_pixel(x, y), color) < 0.18:
				visible = true
		gap = 0 if visible else gap + 1
		longest = maxi(longest, gap)
	check(longest <= ceili(12 * tr.x.length()), "rendered dash gap stays bounded past both foreign cooks")
	var row: Rect2 = game.pass_rows(game.station_rect(target), not game.here_action_cue(target).is_empty())[1]
	var slot := row.size.x / 3
	for i in 3:
		var start := Vector2i(tr * (row.position + Vector2.RIGHT * (i * slot)))
		var finish := Vector2i(tr * (row.end - Vector2.RIGHT * ((2-i) * slot)))
		var urgent_pixels := 0
		for y in range(start.y + 1, finish.y):
			for x in range(start.x + 1, finish.x):
				if color_distance(image.get_pixel(x, y), game.UI.key("bad")) < 0.2:
					urgent_pixels += 1
		check((urgent_pixels > 0) == (i < 2), "rendered urgency colour matches the ticket threshold")


func color_distance(first: Color, second: Color) -> float:
	return Vector3(first.r, first.g, first.b).distance_to(Vector3(second.r, second.g, second.b))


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
