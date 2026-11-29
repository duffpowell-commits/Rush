extends SceneTree
## Paired independent services, same seed and starting bank, normal pace, no earned perks.
## Greedy bot does not rush. Fixed budget isolates shop effect, not campaign survival.
const K = preload("res://scripts/kitchen.gd")
const U = preload("res://scripts/upgrades.gd")
const BANK := 150
const SEEDS := [7, 13, 23, 42, 55, 71, 99, 123, 202, 404, 777, 999]

func _initialize() -> void:
	print("service,seed,shop,grade,served,total,walked,peak_stress,stress_cap,burns,quits,cash_start,cash_end,choices,completed,event")
	for n in range(4, 7):
		for sd in SEEDS:
			for shop in [false, true]:
				var owned: Array = []
				var cash := BANK
				if shop:
					for id in ["temp", "lamps", "tray", "meal"]:
						if U.can_buy(id, cash, owned, n):
							cash = U.buy(id, cash, owned, n)
				var u := U.apply({"ticket_time":9, "stress_cap":6, "rush_stress":1, "lives":3}, owned)
				var k := K.new()
				k.ticket_time = u.ticket_time
				k.stress_cap = u.stress_cap
				k.rush_stress = u.rush_stress
				k.cast_iron = u.cast_iron
				k.tray = u.tray
				k.hires = u.hires
				k.batch_stations = u.batch_stations
				k.walk_limit = u.lives
				k.start(n, sd)
				var peak := 0
				while not k.done and k.walked < k.walk_limit and not k.crew.all(func(c): return c.out):
					k.bot_turn()
					for c in k.crew:
						peak = maxi(peak, c.stress)
					k.end_turn()
					for c in k.crew:
						peak = maxi(peak, c.stress)
				var completed := k.done and k.walked < k.walk_limit and not k.crew.all(func(c): return c.out)
				# Only a surviving service pays out in the actual game. Lost runs clear the save.
				var final_cash := str(cash + k.tips + K.GRADE_BONUS[k.grade()]) if completed else "lost"
				print("%d,%d,%d,%s,%d,%d,%d,%d,%d,%d,%d,%d,%s,%s,%d,%s" % [n, sd, int(shop), k.grade(), k.served, k.total, k.walked, peak, k.stress_cap, k.burns, k.crew.filter(func(c): return c.out).size(), BANK, final_cash, "+".join(owned), int(completed), k.event])
	quit()
