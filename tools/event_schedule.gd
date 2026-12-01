extends SceneTree
## Natural twist schedule + ticket deal, through the real game scene's own service setup.
## No forced events, no rule edits: for each game seed it sets game.rng (as a launch would after
## rng.randomize()), then calls game._new_service() for services 1..8 exactly as NEXT SERVICE does,
## and prints the event plus a digest of everything dealt. Run on two builds with the same args and
## diff the rows to compare schedules (docs/benchmarks/build130-event-schedule.md).
##   godot --headless --path . --script tools/event_schedule.gd -- --seeds=2000
var seeds := 2000
var rows := false


func _initialize() -> void:
	await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seeds="):
			seeds = int(arg.trim_prefix("--seeds="))
		if arg == "--rows":
			rows = true
	root.get_node("Save").clear()
	var game: Control = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	var per_service := {}   # service -> {event: count}
	var prep_dishes := {}   # service -> dishes marked for PREP when it's the prep night
	var none_4_7 := 0
	var none_4_8 := 0
	var first_prep := {}    # first service with prep (or 0 = none through 8)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var ev_digest := HashingContext.new()   # the twist roll alone (Dec 1: per-dish prep changes deals, never rolls)
	ev_digest.start(HashingContext.HASH_SHA256)
	if rows:
		print("seed,service,event,tickets,prep_dishes,deal_sha")
	for s in range(1, seeds + 1):
		game.rng.seed = s
		var seen_prep := 0
		for level in range(1, 9):
			game.level = level
			game._new_service()
			var k = game.k
			var ev: String = k.event
			per_service[level] = per_service.get(level, {})
			per_service[level][ev] = int(per_service[level].get(ev, 0)) + 1
			var deal: Array = []
			var marked := 0
			for inc in k.incoming:
				var items: Array = []
				for it in inc.ticket.items:
					items.append([it.dish, int(it.get("needs", -1))])
					marked += int(it.has("needs"))
				deal.append([inc.arrive, inc.ticket.table, inc.ticket.time, inc.ticket.big, items])
			for t in k.tickets:
				var items2: Array = []
				for it in t.items:
					items2.append([it.dish, int(it.get("needs", -1))])
					marked += int(it.has("needs"))
				deal.append([0, t.table, t.time, t.big, items2])
			var line := "%d,%d,%s,%d,%d,%s" % [s, level, ev, k.total, marked, JSON.stringify(deal).sha256_text().substr(0, 12)]
			digest.update(line.to_utf8_buffer())
			ev_digest.update(("%d,%d,%s,%d|" % [s, level, ev, k.total]).to_utf8_buffer())
			if rows:
				print(line)
			if ev == "prep":
				prep_dishes[level] = int(prep_dishes.get(level, 0)) + marked
				if seen_prep == 0:
					seen_prep = level
		if seen_prep == 0 or seen_prep > 7:
			none_4_7 += 1
		if seen_prep == 0:
			none_4_8 += 1
		first_prep[seen_prep] = int(first_prep.get(seen_prep, 0)) + 1
	print("SCHEDULE seeds=%d" % seeds)
	for level in range(1, 9):
		var parts: Array = []
		var evs: Array = per_service[level].keys()
		evs.sort()
		for ev in evs:
			parts.append("%s=%d" % [ev if ev != "" else "none", per_service[level][ev]])
		var pc := int(per_service[level].get("prep", 0))
		print("S%d %s | prep %.1f%%%s" % [level, " ".join(parts), 100.0 * pc / seeds,
			(" avg_prep_dishes=%.2f" % (float(prep_dishes[level]) / pc)) if pc > 0 else ""])
	print("NO PREP S4-S7: %d/%d (%.1f%%)  NO PREP S4-S8: %d/%d (%.1f%%)" % [none_4_7, seeds, 100.0 * none_4_7 / seeds, none_4_8, seeds, 100.0 * none_4_8 / seeds])
	var keys: Array = first_prep.keys()
	keys.sort()
	print("FIRST PREP SERVICE " + " ".join(keys.map(func(x): return "%s=%d" % ["none" if x == 0 else "S%d" % x, first_prep[x]])))
	print("SCHEDULE DIGEST " + digest.finish().hex_encode())
	print("EVENTS DIGEST " + ev_digest.finish().hex_encode())
	quit(0)
