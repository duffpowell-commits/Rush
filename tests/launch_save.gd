extends SceneTree
## Isolated launch/title regression. Use a fresh XDG_DATA_HOME.
var failures := 0
var title: Control
var save: Node

func _initialize() -> void:
	await process_frame
	save = root.get_node("Save")
	save.clear()
	title = load("res://scenes/title.tscn").instantiate()
	root.add_child(title)
	current_scene = title
	await process_frame
	check(button("NEW GAME") != null and button("CONTINUE") == null, "fresh title offers new game only")
	var state := {"level": 3, "cash": 45, "score": 8, "perks": ["temp"]}
	save.write(state)
	# Re-enter the actual boot scene (same route as a returning web launch).
	var settings := root.get_node("Settings")
	settings.set_value("tier", 2)
	settings.set_value("intro_seen", true)
	await boot_to_title()
	check(save.read().get("cash") == 45, "boot leaves an existing night untouched")
	check(button("CONTINUE") != null, "saved title offers continue")
	await shot("title_continue")
	var before: Dictionary = save.read()
	button("NEW GAME").pressed.emit()
	await process_frame
	check(save.read() == before, "new game request preserves active save")
	var cancel := button("KEEP NIGHT")
	check(cancel != null, "discard requires explicit confirmation")
	await shot("title_confirm")
	if cancel != null:
		cancel.pressed.emit()
		await process_frame
		check(save.read() == before, "cancel preserves save")
		button("CONTINUE").pressed.emit()
		await wait_scene("Game")
		var game: Control = current_scene
		check(game.name == "Game" and game.level == 3 and game.cash == 45 and game.perks.has("temp"), "continue restores saved night")
		game.k.end_turn()
		game.checkpoint()
		var active: Dictionary = save.read()
		await boot_to_title()
		check(save.read() == active and button("CONTINUE") != null, "reload presents active checkpoint without changing it")
		button("CONTINUE").pressed.emit()
		await wait_scene("Game")
		game = current_scene
		check(game.k.turn == int(active.kitchen.turn) and game.cash == 45, "resume restores active turn and bank")
		game.game_over()
		await boot_to_title()
		check(not save.exists() and button("CONTINUE") == null, "lost run cannot reappear after boot")
		save.write(state)
		await boot_to_title()
		settings.set_value("high_contrast", true)
		settings.set_value("text_size", 3)
		await process_frame
		button("NEW GAME").pressed.emit()
		await process_frame
		await shot("title_confirm_contrast_huge")
		button("DISCARD").pressed.emit()
		await wait_scene("Game")
		game = current_scene
		check(game.level == 1 and game.cash == 0 and not game.perks.has("temp"), "confirmed discard starts a fresh night")
	print("LAUNCH SAVE PASS" if failures == 0 else "LAUNCH SAVE FAIL")
	quit(0 if failures == 0 else 1)

func boot_to_title() -> void:
	change_scene_to_file("res://scenes/boot.tscn")
	await wait_scene("Boot")
	current_scene.get_node("StudioSplash")._dismiss()
	await wait_scene("Title")
	title = current_scene

func wait_scene(scene_name: String) -> void:
	for i in 600:
		await process_frame
		if is_instance_valid(current_scene) and current_scene.name == scene_name:
			return
	check(false, "scene loads: " + scene_name)

func button(prefix: String) -> Button:
	for n in title.find_children("*", "Button", true, false):
		if n.text.begins_with(prefix) and not n.is_queued_for_deletion():
			return n
	return null

func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1

func shot(name: String) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			var path := arg.trim_prefix("--shots=")
			DirAccess.make_dir_recursive_absolute(path)
			for i in 5:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(path.path_join(name + ".png"))
