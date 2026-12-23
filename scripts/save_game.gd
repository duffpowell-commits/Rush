extends Node
## Autoload "Save": the run in progress, one JSON file. Games call Save.write(state) at every
## checkpoint and the game scene calls it again on pause and when the phone sends the app to
## the background (a call, a notification, the home button). Title shows CONTINUE when
## Save.exists(). GAME OVER calls Save.clear().
##
## Writes go to a temp file first, then replace the real one, so a kill mid-write can't leave
## a half-written save. write() says whether the save was really kept.

const Kitchen = preload("res://scripts/kitchen.gd")
## The run around the kitchen. Every save is written with all of it, so one that's missing a piece is damaged.
const BLANK := {"level": 1, "score": 0, "cash": 0, "chef_pressure": 0, "perks": [], "cook_perks": {}, "cook_xp": {},
	"mode": "week", "week": [], "week_walks": []}
const VERSION := 11   # 11 (Dec 23): this turn's UNDO ("undo", "undo_used") rides with the kitchen; 10 (Dec 1): Mon-Sat week ("mode", "week" grades); 6: paid third-cook ownership no longer expires; migrate prior hires
# 2 (Rush, Nov 25): adds "kitchen", the service in progress; "lives" dropped
# 3 (Rush, Nov 25 playtest): the kitchen gains a pass "window"; plates in a cook's hand move onto it
# 5 (Rush, Nov 25): a COLD station before the pass (PASS 3 -> 4, a 4th pan); a service saved before it
#   keeps every station open (its tickets may need saute in service 1)
# 4 (Rush, Nov 25): "cash" (banked tips) and "perks" (upgrades bought tonight) carry between services
var path := "user://run.json"
## In a browser user:// reaches the disk a moment after the game writes it, so a tab closed right after a tap
## came back a move behind (Vig, build 182). The save goes to the browser's own storage too, which keeps it on
## the spot. Every save is numbered ("_n") and the newest one wins. Unset outside a browser; tests put a stand-in here.
var browser_put := Callable()   # (key, text) -> bool: kept, and read back the same
var browser_get := Callable()   # (key) -> String: "" when there's none
var browser_drop := Callable()  # (key): forget it
## The last write() or clear() was refused because another tab has saved, or erased, the night since this one
## opened it. read() picks up the newest, and this tab is current again.
var stale := false
var _me := "%d-%d" % [Time.get_ticks_usec(), randi()]   # tells this page's saves from another tab's
var _n := -1                    # number of the last save; -1 = not looked up yet
var _n_path := ""
var _seen := ""                 # the browser's save this page last read or wrote
var _seen_n := -1               # and its number


func _init() -> void:
	if OS.has_feature("web"):
		browser_put = _js_put
		browser_get = _js_get
		browser_drop = _js_drop


func _ready() -> void:
	settle()


## A tab that closes on the spot can leave the disk's file a save behind the browser's copy, or behind its "cleared"
## marker. Each new page catches the file up before anything is tapped, so the file alone is safe to fall back on if
## the browser's storage is ever wiped or blocked (Vig, build 186).
func settle() -> void:
	var b := _shared()
	if not b.kind in ["save", "cleared"] or _pick().get("id", "") != b.id:
		return
	if FileAccess.file_exists(path) and _check(FileAccess.get_file_as_string(path)).get("id", "") == b.id:
		return
	_write_file(browser_get.call(_key()))


func exists() -> bool:
	return _pick().kind in ["save", "unreadable"]


## True once the save is really kept, in the file or in the browser. False leaves the last good save alone.
func write(state: Dictionary) -> bool:
	_count()
	stale = _is_stale()
	if stale:
		return false
	_n += 1
	var data := state.duplicate(true)
	data.merge(BLANK.duplicate(true))
	data["_version"] = VERSION
	data["_saved_at"] = Time.get_unix_time_from_system()
	data["_n"] = _n
	data["_by"] = _me
	data["_over"] = _seen_n   # the browser's save this one follows, should the browser refuse it
	var text := JSON.stringify(data)
	var in_browser := _put(text, data)
	return _write_file(text) or in_browser


func _put(text: String, data: Dictionary) -> bool:
	if not browser_put.is_valid() or not browser_put.call(_key(), text):
		return false
	_seen = _id(data)
	_seen_n = int(data._n)
	return true


func _write_file(text: String) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("save failed: %s" % FileAccess.get_open_error())
		return false
	var ok := f.store_string(text)
	f.flush()
	ok = ok and f.get_error() == OK
	f.close()
	var abs_tmp := ProjectSettings.globalize_path(tmp)
	var abs_path := ProjectSettings.globalize_path(path)
	if not ok:   # a full disk: drop the half-written one, keep the last good one
		push_warning("save failed: couldn't write it all")
		DirAccess.remove_absolute(abs_tmp)
		return false
	if _rename(abs_tmp, abs_path) != OK:   # it takes the old file's place in one step: never a moment with neither
		push_warning("save failed: couldn't replace the old one")
		DirAccess.remove_absolute(abs_tmp)
		return false
	return true


func _rename(from: String, to: String) -> Error:
	return DirAccess.rename_absolute(from, to)


## The saved state, or {} if there's none (or it's unreadable). Reading takes the night up: this tab is current.
func read() -> Dictionary:
	settle()
	var got := _pick()
	_count(true)
	stale = false
	return got.d if got.kind == "save" else {}


## True once CONTINUE can't bring the night back, on this page or a new one. False: another tab's newer night was
## left alone (stale), or nothing would take the erase, and then the night is still whole (Codex, #73).
func clear() -> bool:
	_count()
	stale = _is_stale()
	if stale:
		return false
	_n += 1
	# A newer "nothing here", so a late file or a refused browser can't bring a lost night back.
	var mark := {"_n": _n, "_by": _me, "_over": _seen_n, "_cleared": true}
	var text := JSON.stringify(mark)
	if browser_put.is_valid():
		# The marker replaces the file. Deleting it would break the browser's copy to disk, which lists the files first
		# and reads them a moment later ("Failed to save IDB file system: undefined" at GAME OVER, Vig, build 184).
		var in_browser := _put(text, mark)
		var in_file := _write_file(text)
		if not in_browser and not in_file:
			return false   # nothing took it, and nothing was touched: the last good save is where it was
		if not in_browser and browser_drop.is_valid():   # the file has it, so the browser's old save can go, which makes room
			browser_drop.call(_key())
			_put(text, mark)
	else:
		for p in [path, path + ".tmp"]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	return not exists()


## What's saved: {"kind": "save", "d"} (migrated), or "cleared", "unreadable" or "none". There can be a file, a file
## that was being replaced (.tmp) and the browser's copy. The newest whole one wins; the browser's wins a tie, and it
## wins over a file whose own count ran on without it, once another tab has saved there since (Codex, #73).
func _pick() -> Dictionary:
	var best := {"kind": "none", "n": -1}
	var week := {"kind": "none", "n": -1}   # whole but for the kitchen: the last resort, and the service starts fresh
	var hurt := false
	var shared := _shared()
	for r in _records():
		if r.get("over", -1) >= 0 and shared.kind in ["save", "cleared"] and shared.by != r.by and shared.n > r.over:
			continue
		match r.kind:
			"save", "cleared":
				if r.n >= best.n:
					best = r
			"week":
				if r.n >= week.n:
					week = r
			"unreadable":
				hurt = true
	if best.kind != "save" and week.n > best.n:
		return {"kind": "save", "n": week.n, "d": week.d}
	return {"kind": "unreadable", "n": -1} if best.kind == "none" and hurt else best


func _records() -> Array:
	var out := []
	for p in [path + ".tmp", path]:
		if FileAccess.file_exists(p):
			out.append(_check(FileAccess.get_file_as_string(p)))
	out.append(_shared())
	return out


## The browser's copy, the one every tab sees.
func _shared() -> Dictionary:
	return _check(browser_get.call(_key()) if browser_get.is_valid() else "")


## One record. Text that parses isn't always a save: this checks the run around the kitchen, then the kitchen, as
## the version that wrote it kept them, before anything trusts it (Codex, #73).
func _check(text: String) -> Dictionary:
	if text == "":
		return {"kind": "none", "n": -1}
	var bad := {"kind": "unreadable", "n": -1}
	var j := JSON.new()
	if j.parse(text) != OK or not j.data is Dictionary:
		return bad
	var d: Dictionary = j.data
	var num: Variant = d.get("_n", 0)   # 0: from before saves were numbered
	if not Kitchen.whole(num) or num < 0 or num > 1e15:
		return bad
	var over: Variant = d.get("_over", -1)
	var r := {"n": int(num), "id": _id(d), "by": str(d.get("_by", "")), "over": int(over) if Kitchen.whole(over) else -1}
	if d.has("_cleared"):
		return bad if not d._cleared is bool or not d._cleared else r.merged({"kind": "cleared"})
	if not _run_ok(d):
		return bad
	var whole := _kitchen_shape_ok(d.get("kitchen", {}))
	if not whole:
		d.erase("kitchen")
	d = _migrate(d)
	var kd: Dictionary = d.get("kitchen", {})
	if not kd.is_empty() and (not Kitchen.saved_ok(kd) or int(kd.service) != int(d.level)):
		whole = false
	if not whole:
		for key in ["kitchen", "undo", "undo_used", "sel"]:
			d.erase(key)
	return r.merged({"kind": "save" if whole else "week", "d": d})


## Everything but the kitchen, before _migrate() touches it. Old versions had fewer keys; what's there must be right.
static func _run_ok(d: Dictionary) -> bool:
	var v: Variant = d.get("_version", 1)
	if not Kitchen.whole(v) or v < 1 or not d.has("level") or (v >= 11 and not d.has_all(BLANK.keys())):
		return false
	for key in ["level", "score", "cash", "chef_pressure", "temp_buys"]:
		if d.has(key) and not Kitchen.whole(d[key]):
			return false
	var text := func(x): return x is String
	for key in ["perks", "gone", "week"]:
		if d.has(key) and not (d[key] is Array and d[key].all(text)):
			return false
	for key in ["mode", "levelup"]:
		if d.has(key) and not d[key] is String:
			return false
	var xp: Variant = d.get("cook_xp", {})
	var earned: Variant = d.get("cook_perks", {})
	var walks: Variant = d.get("week_walks", [])
	return d.level >= 1 and xp is Dictionary and xp.values().all(Kitchen.whole) and walks is Array and walks.all(Kitchen.whole) \
		and earned is Dictionary and earned.values().all(func(x): return x is Array and x.all(text))


## Just enough for _migrate() to read an old kitchen. Kitchen.saved_ok() checks the rest once it's up to date.
static func _kitchen_shape_ok(kd: Variant) -> bool:
	return kd is Dictionary and (kd.is_empty() or (kd.get("pans") is Array and kd.get("crew") is Array and kd.crew.all(
		func(c): return c is Dictionary and Kitchen.whole(c.get("at")) and c.get("hand") is Dictionary) and Kitchen.whole(kd.get("service"))))


static func _id(d: Dictionary) -> String:
	return "%d/%s" % [int(d.get("_n", 0)), d.get("_by", "")]   # JSON hands a number back as a float


## Has another tab saved or erased since this one last read or wrote? Only the browser's copy can say: each tab has
## its own view of the file. The numbers don't matter: saves the browser refused move this tab's count on (Codex, #73).
func _is_stale() -> bool:
	var now := _shared()
	return now.has("id") and now.id != _seen


## Carry on from the highest number kept. A new page knows none, so it looks; read() looks again.
func _count(again := false) -> void:
	if _n_path != path:
		_n_path = path
		_n = -1
	if _n >= 0 and not again:
		return
	_n = maxi(_n, 0)
	for r in _records():
		_n = maxi(_n, r.n)
	var now := _shared()
	_seen = now.get("id", "")
	_seen_n = now.n


func _key() -> String:   # every game on the studio's page shares one storage, so the key names this one
	return "rush/" + path.get_file()


func _js_put(key: String, text: String) -> bool:
	var js := "(function(){try{localStorage.setItem(%s,%s);return localStorage.getItem(%s)===%s?1:0}catch(e){return 0}})()"
	var k := JSON.stringify(key)
	var v := JSON.stringify(text)
	return int(str(JavaScriptBridge.eval(js % [k, v, k, v], true))) == 1


func _js_drop(key: String) -> void:
	JavaScriptBridge.eval("(function(){try{localStorage.removeItem(%s)}catch(e){}})()" % JSON.stringify(key), true)


func _js_get(key: String) -> String:
	var got: Variant = JavaScriptBridge.eval("(function(){try{return localStorage.getItem(%s)||''}catch(e){return ''}})()" % JSON.stringify(key), true)
	return got if got is String else ""


## Old saves keep loading: bump VERSION and upgrade here when the save format changes.
func _migrate(d: Dictionary) -> Dictionary:
	if int(d.get("_version", 1)) < 2:
		d.erase("lives")   # v1 had no mid-service state: CONTINUE starts the saved service fresh
		d["_version"] = 2
	if int(d.get("_version", 1)) < 3:
		var kd: Variant = d.get("kitchen", null)
		if kd is Dictionary and not kd.has("window"):
			var win: Array = []
			for c in kd.get("crew", []):   # a plate in hand goes up on the window (run() still takes hands too)
				if c is Dictionary and c.get("hand", {}) is Dictionary and not c.hand.is_empty():
					win.append(c.hand)
					c.hand = {}
			kd["window"] = win
		d["_version"] = 3
	if int(d.get("_version", 1)) < 4:
		d["cash"] = 0
		d["perks"] = []
		d["_version"] = 4
	if int(d.get("_version", 1)) < 5:
		var kd5: Variant = d.get("kitchen", null)
		if kd5 is Dictionary and kd5.get("pans", []) is Array and (kd5.pans as Array).size() == 3:
			kd5.pans.append({})   # the new COLD pan sits at index 3, before the pass
			for c in kd5.get("crew", []):
				if c is Dictionary and int(c.get("at", 0)) == 3:
					c.at = 4   # was at the pass
			kd5["all_open"] = int(kd5.get("service", 1)) == 1   # only service 1 had saute closed
		d["_version"] = 5
	if int(d.get("_version", 1)) < 6:
		# Honor any previously paid hire, even if its one-service perk was already consumed.
		var owned: Array = d.get("perks", [])
		if int(d.get("temp_buys", 0)) > 0 and not owned.has("temp"):
			owned.append("temp")
		d["perks"] = owned
		d.erase("temp_buys")
		d["_version"] = 6
	if int(d.get("_version", 1)) < 7:
		# Existing owners paid for all stations; honor their purchase, no second charge.
		var old_perks: Array = d.get("perks", [])
		if old_perks.has("burners"):
			old_perks.erase("burners")
			for s in range(4):
				var id := "burners_%d" % s
				if not old_perks.has(id):
					old_perks.append(id)
		d["perks"] = old_perks
		d["cook_xp"] = {}
		d["_version"] = 7
	if int(d.get("_version", 1)) < 8:
		d["chef_pressure"] = 0
		d["_version"] = 8
	if int(d.get("_version", 1)) < 9:
		# Keep the active deal, including any guided-service v8 candidate save.
		var active: Variant = d.get("kitchen", null)
		if active is Dictionary:
			if not active.has("guided_opening"):
				active["guided_opening"] = false
			if not active.has("walk_limit"):
				active["walk_limit"] = 4 if (d.get("perks", []) as Array).has("comps") else 3
		d["_version"] = 9
	if int(d.get("_version", 1)) < 10:
		# The Mon-Sat week (build 135 candidate). A night saved past Saturday was already an endless run;
		# earlier days' grades weren't kept, so their chips read OK instead of a letter.
		d["mode"] = "endless" if int(d.get("level", 1)) > 6 else "week"
		d["week"] = []
		d["week_walks"] = []
		d["_version"] = 10
	if int(d.get("_version", 1)) < 11:
		# The turn's UNDO wasn't saved before: nothing to take back, and the next move can be.
		d["undo"] = {}
		d["undo_used"] = false
		d["_version"] = 11
	return d
