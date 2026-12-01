extends SceneTree
## Dec 1: forced CROSS PREP, services 4-6, seeds 1-100, the same greedy policy as cross_prep_benchmark.gd.
## Run on the old per-station pairings and the new per-dish ones to measure the change (docs/benchmarks).
## Measure actual AP deltas rather than estimating them from action counts.
const K = preload("res://scripts/kitchen.gd")
const U = preload("res://scripts/upgrades.gd")
const EXTRA_SEEDS := [55, 71, 99, 123, 202, 404, 777, 999]
func _initialize() -> void:
	print("service,seed,policy,event,owned,grade,served,total,walked,completed,turns,move_count,move_ap,fire,plate,run,prep,work_ap,free_actions,peak_stress,burns,quits,walk_limit,marked")
	for service in range(4, 7):
		for seed_value in range(1, 101):
			for policy in ["base", "shop"]:
				run_case(service, seed_value, policy)
	print("PREP PAIRING BENCHMARK PASS")
	quit(0)
func run_case(service: int, seed_value: int, policy: String) -> void:
	var owned: Array = []
	var cash := 150
	if policy == "shop":
		for id in ["temp", "lamps", "tray", "meal"]:
			if U.can_buy(id, cash, owned, service):
				cash = U.buy(id, cash, owned, service)
	var u := U.apply({"ticket_time":9,"stress_cap":6,"rush_stress":1,"lives":3}, owned)
	var k := K.new()
	k.ticket_time = u.ticket_time
	k.stress_cap = u.stress_cap
	k.tray = u.tray
	k.hires = u.hires
	k.walk_limit = u.lives
	k.start(service, seed_value, "prep")
	var marked := 0
	for tk in k.tickets + k.incoming.map(func(inc): return inc.ticket):
		for it in tk.items:
			marked += int(it.has("needs"))
	var count := {"MOVE":0,"FIRE":0,"PLATE":0,"RUN":0,"PREP":0}
	var move_ap := 0
	var work_ap := 0
	var free := 0
	var peak := 0
	while not k.done and k.walked < k.walk_limit and not k.crew.all(func(c): return c.out):
		if policy != "idle":
			for c in k.crew.size():
				if k.crew[c].stress >= k.stress_cap - 2 and k.crew[c].hand.is_empty():
					continue
				for guard in 8:
					if not k.can_act(c):
						break
					var before: int = k.crew[c].ap
					var action := k.action_here(c, false)
					if k.act_here(c, 0, false):
						count[action] += 1
						work_ap += before - k.crew[c].ap
						free += int(before == k.crew[c].ap)
						continue
					var goal := k._bot_goal(c)
					var at: int = k.crew[c].at
					if goal < 0 or goal == at:
						break
					var step := at + signi(goal - at)
					while not k.is_open(step):
						step += signi(goal - at)
					if not k.move(c, step):
						break
					count.MOVE += 1
					move_ap += before - k.crew[c].ap
					free += int(before == k.crew[c].ap)
		k.end_turn()
		for c in k.crew:
			peak = maxi(peak, c.stress)
	var completed := k.done and k.walked < k.walk_limit and not k.crew.all(func(c): return c.out)
	print(("%d,%d,%s,%s,%s,%s,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d" % [service, seed_value, policy, k.event, "+".join(owned), k.grade(), k.served, k.total, k.walked, int(completed), k.turn, count.MOVE,move_ap,count.FIRE,count.PLATE,count.RUN,count.PREP,work_ap,free,peak,k.burns,k.crew.filter(func(c):return c.out).size(),k.walk_limit]) + ",%d" % marked)
