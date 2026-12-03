extends SceneTree
## RUSH-JO-001 (Dec 3): BOT SIM of the THIRD COOK (Jo) price and unlock day over the Mon-Sat week.
## Experiment only: it never changes the shipping price or gate. Jo's price and earliest unlock are
## parameters of this script; every other rule is the real kitchen.gd / upgrades.gd / game.gd perk_offer.
## Run: XDG_DATA_HOME=<tmp> godot --headless --path . --script tools/jo_pricing_sim.gd [-- seeds=200]
## Writes user://jo_pricing_days.csv (one row per campaign day). docs/JO_PRICING.md has the read-out.
##
## The campaign mirrors game.gd at PACE NORMAL: Monday is service 1 (seed 0, as the game deals it), later
## services take a seed fixed by (campaign seed, day, attempt), so every cell sees identical deals.
## The service setup copies _new_service (TUNE defaults), income copies _service_done (tips + GRADE_BONUS),
## house ease / chef pressure copy _house_reads, walk-outs copy game.gd's `gone` rule, the MVP perk pick
## uses game.gd's own perk_offer. The cooks are the greedy bot (k.bot_turn), the same one autoplay uses.
## Shop days: the shop after service n is level n+1. "Wednesday as the earliest unlock" = Jo can be bought
## in the shop at level >= 3 (after Tuesday), so he first works Wednesday.
const K = preload("res://scripts/kitchen.gd")
const U = preload("res://scripts/upgrades.gd")
const G = preload("res://scripts/game.gd")
const WEEK := 6
const PERK_PREF := ["heat_master", "pass_captain", "deep_rest", "long_stride", "walk", "plate", "fast_0", "fast_1",
	"fast_2", "run", "fast_3", "recovery", "steady", "prep"]
const EQUIP := ["meal", "lamps", "tray", "tray2", "burners_0", "burners_1", "burners_2", "burners_3", "iron", "comps"]

var game: Node   # a bare game.gd (never in the tree) for perk_offer, so perks follow the real rule


func service(n: int, sd: int, owned: Array, cp: Dictionary, ease: int, pressure: int, gone: Array) -> Dictionary:
	var k = K.new()
	var u := U.apply({"ticket_time": 9, "stress_cap": 6, "rush_stress": 1, "lives": 3}, owned)
	var t_adj: int = -ease
	var m_adj: int = 1 if ease >= 2 else (-1 if ease <= -2 else 0)
	k.ticket_time = maxi(mini(5, u.ticket_time), u.ticket_time + m_adj)
	k.ap = 3
	k.stress_cap = u.stress_cap
	k.turns = 20
	k.challenge = clampi(pressure, 0, 3) if n >= 3 else 0
	k.first_tickets = maxi(3, 7 + t_adj) + k.challenge
	k.more_tickets = 1
	k.late_ramp = 1
	k.late_big_start = 7
	k.rush_stress = u.rush_stress
	k.cast_iron = u.cast_iron
	k.tray = u.tray
	k.hires = u.hires
	k.breaks = 1
	k.prep_every = 3
	k.fox_cost = 2
	k.batch_stations = u.batch_stations
	k.cook_perks = cp.duplicate(true)
	k.gone = gone.duplicate()
	k.walk_limit = u.lives
	k.start(n, sd)
	var quits := 0
	var lost := false
	while true:
		k.bot_turn()
		k.end_turn()
		for e in k.events:
			if str(e).ends_with(" WALKED OUT"):
				quits += 1
				var qn: String = str(e).trim_suffix(" WALKED OUT")
				var house_left := 0
				for hn in ["DEV", "MO"]:
					if hn != qn and not gone.has(hn):
						house_left += 1
				if not K.TEMPS.has(qn) and not gone.has(qn) and house_left > 0:
					gone.append(qn)
		if k.walked >= u.lives or k.crew.all(func(c): return c.out):
			lost = true
			break
		if k.done:
			break
	return {"k": k, "lost": lost, "quits": quits}


func pick_perk(k, n: int, cp: Dictionary, gone: Array) -> void:
	var best := ""
	var best_acts := -1
	for cr in k.crew:
		if cr.name not in ["DEV", "MO", "JO"] or gone.has(cr.name) or cr.out:
			continue
		var a: int = int(cr.get("work", 0))
		var fewer: bool = best != "" and (cp.get(cr.name, []) as Array).size() < (cp.get(best, []) as Array).size()
		if a > 0 and (a > best_acts or (a == best_acts and fewer)):
			best = cr.name
			best_acts = a
	if best == "":
		return
	game.level = n + 1
	game.cook_perks = cp
	var offer: Array = game.perk_offer(best)
	for id in PERK_PREF:
		if offer.has(id):
			var have: Array = cp.get(best, [])
			have.append(id)
			cp[best] = have
			return


func buy_equipment(cash: int, owned: Array, level: int, bought: Array) -> int:
	for id in EQUIP:
		if U.can_buy(id, cash, owned, level):
			cash = U.buy(id, cash, owned, level)
			bought.append(id)
	return cash


## One shop visit. strat: "equip" (equipment first, then Jo once affordable), "save" (buy nothing until Jo,
## Jo at the first chance on or after the unlock, then equipment), "nojo" (equipment only, never Jo).
func shop(strat: String, cash: int, owned: Array, level: int, jo_price: int, jo_level: int, bought: Array) -> int:
	var jo_ok := func(c: int) -> bool: return not owned.has("temp") and level >= jo_level and c >= jo_price
	if strat == "save" and not owned.has("temp"):
		if jo_ok.call(cash):
			cash -= jo_price
			owned.append("temp")
			bought.append("temp")
		else:
			return cash   # saving: nothing else until Jo is bought
	cash = buy_equipment(cash, owned, level, bought)
	if strat == "equip" and jo_ok.call(cash):
		cash -= jo_price
		owned.append("temp")
		bought.append("temp")
	return cash


func campaign(f: FileAccess, cell: String, strat: String, jo_price: int, jo_level: int, cs: int, retries: int) -> void:
	var owned: Array = []
	var cp := {}
	var cash := 0
	var ease := 0
	var pressure := 0
	var gone: Array = []
	var attempts_left := retries
	var attempt := 0
	var n := 1
	var jo_day := 0
	while n <= WEEK:
		var sd := 0 if (n == 1 and attempt == 0) else hash("jo:%d:%d:%d" % [cs, n, attempt]) & 0x7fffffff
		var r := service(n, sd, owned, cp, ease, pressure, gone)
		var k = r.k
		var income := 0
		var before := cash
		var bought: Array = []
		var g: String = "LOST" if r.lost else k.grade()
		var pts: int = 0 if r.lost else int(k.score_parts().total)
		var had_jo := owned.has("temp")
		if not r.lost:
			income = k.tips + int(K.GRADE_BONUS.get(g, 10))
			cash += income
			pick_perk(k, n, cp, gone)
			if g in ["D", "F"]:
				ease = mini(ease + 1, 2)
			elif g in ["A+", "A"] and n >= 2:
				ease = maxi(ease - 1, -2)
			pressure = K.pressure_after(pressure, g, n, false, 3)
			if n < WEEK:
				cash = shop(strat, cash, owned, n + 1, jo_price, jo_level, bought)
				if bought.has("temp"):
					jo_day = n + 1
		else:
			ease = mini(ease + 1, 2)   # game_over: _house_reads("F", true)
			pressure = K.pressure_after(pressure, "F", n, true, 3)
		f.store_line("%s,%s,%d,%d,%d,%d,%d,%d,%s,%d,%d,%d,%d,%d,%d,%d,%d,%s,%d,%d,%d,%d" % [cell, strat, jo_price, jo_level,
			retries, cs, n, attempt, g, pts, int(r.lost), k.served, k.total, k.walked, r.quits, income, before + income,
			"+".join(bought), cash, int(had_jo), jo_day, k.burns])
		if r.lost:
			if attempts_left <= 0:
				return
			attempts_left -= 1
			attempt += 1
			gone.clear()   # RETRY brings a walked-out cook back (retry_service doesn't save `gone`)
			continue
		n += 1


func _initialize() -> void:
	await process_frame
	var seeds := 200
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seeds="):
			seeds = int(a.trim_prefix("seeds="))
	game = G.new()
	var f := FileAccess.open("user://jo_pricing_days.csv", FileAccess.WRITE)
	f.store_line("cell,strategy,jo_price,jo_level,retries,seed,day,attempt,grade,score,lost,served,total,walked,quits,income,cash_before_shop,bought,cash_after_shop,jo_working,jo_day,burns")
	# Cells: shipping reference ($45, buyable after Monday), the three test prices with the Wednesday gate,
	# and no-Jo. Every cell runs the same campaign seeds 1..N, strict (a loss ends the week) and with 3 RETRYs.
	var cells := [["nojo", "nojo", 0, 99], ["ship45", "save", 45, 2], ["ship45", "equip", 45, 2]]
	for p in [85, 100, 115]:
		cells.append(["wed%d" % p, "save", p, 3])
		cells.append(["wed%d" % p, "equip", p, 3])
	for retries in [0, 3]:
		for c in cells:
			for cs in range(1, seeds + 1):
				campaign(f, c[0], c[1], c[2], c[3], cs, retries)
	f.close()
	game.free()
	print("JO PRICING SIM COMPLETE: ", ProjectSettings.globalize_path("user://jo_pricing_days.csv"))
	quit()
