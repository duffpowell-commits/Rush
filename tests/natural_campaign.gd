extends SceneTree
## Continuous natural campaign through the real tap/button handlers, services 1..8, matched seeds.
## No forced events, no debug cash, no rule or TUNE edits: the night rolls its own twists. The shop
## buys whatever it can afford in a fixed order (a player's choice, not a difficulty change).
## Prints one CAMPAIGN row per service; a loss ends that seed's night (recorded, not retried).
##   godot --path . --resolution 390x780 --script tests/natural_campaign.gd -- --seeds=1,7,202
var game: Control
var seeds: Array = [1, 7, 13, 23, 42, 55, 71, 99, 202, 404, 456, 777]
var last := 8
const SHOP := ["temp", "tray", "lamps", "meal", "tray2", "iron", "comps", "burners_0", "burners_1", "burners_2", "burners_3"]


func _initialize() -> void:
	await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seeds="):
			seeds = Array(arg.trim_prefix("--seeds=").split(",")).map(func(x): return int(x))
		if arg.begins_with("--services="):
			last = int(arg.trim_prefix("--services="))
	print("CAMPAIGN seed,service,event,grade,served,total,walked,turns,prep_marked,prep_actions,cue_seen,bank,owned")
	var reached := 0
	for s in seeds:
		if await run_seed(int(s)):
			reached += 1
	print("CAMPAIGN DONE reached_S%d=%d/%d" % [last, reached, seeds.size()])
	quit(0)


func run_seed(seed_value: int) -> bool:
	root.get_node("Save").clear()
	root.get_node("Settings").set_value("low_graphics", true)
	game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	game.rng.seed = seed_value
	game.level = 1
	game._new_service()
	game._build()
	await process_frame
	var ok := true
	for service in range(1, last + 1):
		var marked := 0
		for inc in game.k.incoming:
			for it in inc.ticket.items:
				marked += int(it.has("needs"))
		for t in game.k.tickets:
			for it in t.items:
				marked += int(it.has("needs"))
		var preps := 0
		var cue_seen := false
		if is_instance_valid(game.twist_box):
			press_text(game.twist_box, "HEARD!")
			await process_frame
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
						break
					if game.has_method("cross_prep_cue") and not game.cross_prep_cue().is_empty():
						cue_seen = true
					var a: String = game.k.action_here(c, false)
					if a != "":
						game.act_btn.pressed.emit()
						preps += int(a == "PREP")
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
		var won: bool = game.between and not game.over
		print("CAMPAIGN %d,%d,%s,%s,%d,%d,%d,%d,%d,%d,%s,%d,%s" % [seed_value, service, game.k.event if game.k.event != "" else "none",
			game.k.grade() if won else "LOST", game.k.served, game.k.total, game.k.walked, turns, marked, preps, str(cue_seen), game.cash, "+".join(game.perks)])
		if not won:
			ok = false
			break
		if service == game.WEEK_LEN:   # Saturday: the victory card, then KEEP COOKING carries the night into endless
			var vic: Node = game.find_child("Victory", true, false)
			var keep: Node = game.find_child("KeepCooking", true, false)
			var week_won: bool = vic != null and keep != null and game.mode == "endless" and game.week_grades.size() == game.WEEK_LEN
			print("CAMPAIGN VICTORY %d,%s,%s" % [seed_value, str(week_won), "|".join(game.week_grades)])
			if keep != null:
				keep.pressed.emit()
				await process_frame
		if service == last:
			break
		var shop: Node = game.find_child("ShopButton", true, false)
		if shop != null:
			shop.pressed.emit()
			await process_frame
			for id in SHOP:
				var button: Button = game.find_child("Buy_" + id, true, false)
				if is_instance_valid(button) and not button.disabled:
					button.pressed.emit()
					await process_frame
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
	root.remove_child(game)
	game.queue_free()
	await process_frame
	return ok


func press_text(node: Node, label: String) -> bool:
	if node is Button and node.text == label:
		node.pressed.emit()
		return true
	for child in node.get_children():
		if press_text(child, label):
			return true
	return false
