extends SceneTree
## Run with tests/settings_scene_exit.sh.
## Closing Settings' owner during relayout must finish without a script error.

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var owner := Control.new()
	root.add_child(owner)
	var sheet := preload("res://scripts/settings_sheet.gd").open(owner)
	var button := sheet.find_child("text_size", true, false) as Button
	button.pressed.emit()
	owner.queue_free()
	for frame in range(4):
		await process_frame
	if is_instance_valid(owner) or not get_nodes_in_group("sheet").is_empty():
		quit(1)
		return
	print("Settings owner closed during relayout")
	quit()
