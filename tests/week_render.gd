extends SceneTree
## Build 135 candidate: the Mon-Sat week, rendered. Monday HUD, a day's grade sheet with the week
## strip, the Saturday finale card, the victory card, KEEP COOKING into endless 7, a week loss, the
## title's CONTINUE, and legacy v9 saves (mid-week mid-service, and past Saturday) resuming.
##   godot --path . --resolution 390x780 --script tests/week_render.gd -- --shots=DIR [--huge]
## Every visible button and label on each card must sit inside the viewport.
var failures := 0
var shots := ""
var huge := false
var text_index := 1
var game: Control


func _initialize() -> void:
	await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		if arg == "--huge" or arg == "--large":
			huge = true
			text_index = 3 if arg == "--huge" else 2
	var st: Node = root.get_node("Settings")
	st.set_value("low_graphics", true)
	if huge:
		st.set_value("text_size", text_index)
	var won0: int = int(st.get_value("weeks_won"))
	root.get_node("Save").clear()
	await load_game()
	check(game.mode == "week" and game.hud.text.ends_with("MON 1/6"), "new game is Monday of the week: " + game.hud.text.replace("\n", " "))
	await shot("monday")

	# Monday served: the grade sheet names the day and shows the week strip.
	await finish_service()
	var head: Label = game.find_child("SheetHead", true, false)
	check(head != null and (head.text == "MONDAY DONE" or head.text == "MON DONE 1/6") and (huge or game.find_child("WeekStrip", true, false) != null), "Monday's sheet: MONDAY DONE + week strip (day count in the header at HUGE)")
	var nxt: Button = game.find_child("NextService", true, false)
	check(nxt != null and nxt.text == "NEXT: TUESDAY", "NEXT button names Tuesday")
	check_in_view(game.sheet_box, "Monday grade sheet")
	await shot("monday_done")

	# Saturday: the finale card opens even on a night with no twist or new station.
	game.week_grades = ["A+", "A", "B", "A", "C"]
	game.level = 6
	game.levelup = ""
	game.next_service()
	await settle()
	check(game.k.service == 6 and game.find_child("Finale", true, false) != null and game.hud.text.ends_with("SAT FINALE"), "Saturday opens with the finale card")
	check_in_view(game.twist_box, "finale card")
	await shot("saturday_finale")
	if is_instance_valid(game.twist_box):
		game.UI.close_sheet(game.twist_box)
		game.twist_box = null
	await settle()

	# Saturday served: victory card over the grade sheet.
	await finish_service()
	var vic: Node = game.find_child("Victory", true, false)
	check(vic != null and game.mode == "endless" and game.level == 7 and int(st.get_value("weeks_won")) == won0 + 1, "Saturday served: victory, endless next, week counted")
	var wg: Label = game.find_child("WeekGrade", true, false)
	var stars: Node = game.find_child("Stars", true, false)
	var rules: Label = game.find_child("StarRules", true, false)
	check(wg != null and wg.text == "WEEK GRADE: " + game.week_grade(game.week_grades) and stars != null and int(stars.get_meta("earned")) == game.week_stars(game.week_grades, game.week_walks)
		and (huge or (rules != null and rules.text.begins_with("[X] WEEK SERVED"))), "victory: week grade %s, %d star(s), rules listed" % [wg.text if wg else "-", int(stars.get_meta("earned")) if stars else -1])
	check(str(st.get_value("best_week")) == game.week_grade(game.week_grades) or str(st.get_value("best_week")) != "", "best week recorded")
	check_in_view(vic, "victory card")
	await settle(30)
	await shot("victory")
	var keep: Button = game.find_child("KeepCooking", true, false)
	keep.pressed.emit()
	await settle()
	nxt = game.find_child("NextService", true, false)
	check(nxt != null and nxt.text == "NEXT: ENDLESS 7", "under the victory card the sheet goes on to endless 7")
	game.levelup = ""
	nxt.pressed.emit()
	await settle()
	if is_instance_valid(game.twist_box):
		game.UI.close_sheet(game.twist_box)
		game.twist_box = null
	await settle()
	check(game.k.service == 7 and game.hud.text.ends_with("ENDLESS 7") and not game.between, "endless service 7 running")
	await shot("endless_7")

	# A loss mid-week: the day, the strip, RETRY <DAY>, NEW WEEK.
	root.get_node("Save").write({"level": 4, "cash": 40, "perks": ["temp"], "mode": "week", "week": ["A", "B", "C"]})
	await load_game()
	check(game.hud.text.ends_with("THU 4/6"), "saved Thursday resumes as Thursday")
	var turns := 0
	while not game.over and turns < 120:
		game.end_btn.pressed.emit()
		await process_frame
		turns += 1
	await create_timer(1.2).timeout
	var retry: Button = game.find_child("Retry", true, false)
	check(game.over and retry != null and retry.text == "RETRY THURSDAY" and game.find_child("NewWeek", true, false) != null and not root.get_node("Save").exists(), "week loss: RETRY THURSDAY, NEW WEEK, save cleared")
	check_in_view(game.sheet_box, "game over")
	await shot("thursday_lost")

	# Legacy v9 saves: past Saturday plays on as endless; mid-week mid-service picks up the same minute.
	write_raw({"_version": 9, "level": 8, "score": 90, "cash": 120, "perks": ["temp", "tray"]})
	await load_game()
	check(game.mode == "endless" and game.level == 8 and game.hud.text.ends_with("ENDLESS 8") and game.cash == 120, "v9 service-8 save resumes as endless 8")
	var mid: Object = Kitchen().new()
	mid.start(3, 33)
	mid.end_turn()
	mid.end_turn()
	var mid_d: Dictionary = mid.call("to_dict")
	write_raw({"_version": 9, "level": 3, "score": 8, "cash": 20, "perks": ["temp"], "kitchen": mid_d})
	await load_game()
	check(game.mode == "week" and game.k.turn == 2 and game.hud.text.ends_with("WED 3/6") and game.k.to_dict().tickets == mid_d.tickets, "v9 mid-service Wednesday resumes the same minute as week")
	await shot("legacy_wednesday")

	# Title: CONTINUE names the day; WEEKS SERVED shows once one is won.
	root.get_node("Save").write({"level": 5, "mode": "week", "week": ["A", "A", "B", "C"]})
	root.remove_child(game)
	game.queue_free()
	var title: Control = load("res://scenes/title.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await settle(20)
	var cont: Button = title.find_child("Continue", true, false)
	var wins: Label = title.find_child("WeeksWon", true, false)
	check(cont != null and cont.text == "CONTINUE: FRIDAY 5/6" and wins != null and wins.text.contains("BEST WEEK") and wins.text.contains("STARS"), "title: CONTINUE: FRIDAY 5/6, WEEKS SERVED, best week + stars: " + (wins.text if wins else "-"))
	await shot("title_friday")
	st.set_value("weeks_won", won0)
	st.set_value("best_week", "")
	st.set_value("best_stars", 0)
	st.set_value("text_size", 1)
	root.get_node("Save").clear()
	print("WEEK RENDER PASS" if failures == 0 else "WEEK RENDER FAIL %d" % failures)
	quit(0 if failures == 0 else 1)


func Kitchen() -> GDScript:
	return load("res://scripts/kitchen.gd")


func load_game() -> void:
	if game != null and is_instance_valid(game):
		root.remove_child(game)
		game.queue_free()
		await process_frame
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await settle()
	if is_instance_valid(game.twist_box):
		game.UI.close_sheet(game.twist_box)
		game.twist_box = null
	await settle()


## End the current service as served (the rules for serving are tested elsewhere; this is the frame).
func finish_service() -> void:
	game.k.served = game.k.total
	game.k.done = true
	game._service_done()
	await settle(12)


func write_raw(d: Dictionary) -> void:
	var f := FileAccess.open(root.get_node("Save").path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()


func check_in_view(node: Node, what: String) -> void:
	if node == null or not is_instance_valid(node):
		check(false, what + ": not shown")
		return
	var view := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1.0)
	var out: Array[String] = []
	for c in node.find_children("*", "Control", true, false):
		if (c is Button or c is Label) and c.is_visible_in_tree() and not view.encloses(c.get_global_rect()):
			var in_scroll := false
			var p: Node = c.get_parent()
			while p != null:
				in_scroll = in_scroll or p is ScrollContainer
				p = p.get_parent()
			if not in_scroll:
				out.append("%s %s" % [c.name, str(c.get_global_rect())])
	check(out.is_empty(), "%s inside the viewport %s" % [what, "" if out.is_empty() else str(out)])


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
