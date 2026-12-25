extends SceneTree
## Rule tests, headless: godot --headless --path . --script tests/run_tests.gd
## Last line is "ALL PASS (N)" or "FAILED k of N". Add a test_* function for every rule.
## A new test only counts once you've seen it fail (break the code, watch it go red, restore).

const Config = preload("res://scripts/config.gd")
const UI = preload("res://scripts/ui.gd")
const Updater = preload("res://scripts/updater.gd")
const BugReport = preload("res://scripts/bug_report.gd")
const Kitchen = preload("res://scripts/kitchen.gd")
const Upgrades = preload("res://scripts/upgrades.gd")

var n := 0
var bad := 0


func _initialize() -> void:
	await process_frame   # autoloads are ready after the first frame
	for m in get_method_list():
		if m.name.begins_with("test_"):
			n += 1
			var before := bad
			await call(m.name)
			print(("ok   " if bad == before else "FAIL ") + m.name)
	print("ALL PASS (%d)" % n if bad == 0 else "FAILED %d of %d" % [bad, n])
	quit(1 if bad > 0 else 0)


func check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		print("  failed: " + what)


func test_save_roundtrip() -> void:
	var save: Node = root.get_node("Save")
	save.path = "user://test_run.json"
	save.clear()
	check(not save.exists(), "no save at start")
	check(save.write({"level": 3, "score": 27, "lives": 1}), "write ok")
	var d: Dictionary = save.read()
	check(int(d.get("level")) == 3 and int(d.get("score")) == 27, "same values back")
	check(int(d.get("_version")) == save.VERSION, "version stamped")
	save.clear()
	check(not save.exists(), "cleared")
	save.path = "user://run.json"


func test_corrupt_save_is_ignored() -> void:
	var save: Node = root.get_node("Save")
	save.path = "user://test_bad.json"
	var f := FileAccess.open(save.path, FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	check(save.read().is_empty(), "garbage save reads as empty, no crash")
	save.clear()
	save.path = "user://run.json"


func test_settings_defaults_and_persist() -> void:
	var s: Node = root.get_node("Settings")
	s.reset_for_tests()
	for k in ["music", "sfx", "vibration", "gamma", "text_size", "invert_y", "sensitivity",
			"low_graphics", "left_handed", "subtitles", "high_contrast", "colorblind"]:
		check(s.DEFAULTS.has(k), "setting exists: " + k)
	s.set_value("music", 0.25)
	s.values["music"] = 0.9
	s.load_settings()
	check(absf(float(s.get_value("music")) - 0.25) < 0.001, "music volume saved to disk")
	var bus := AudioServer.get_bus_index("Music")
	check(bus > 0, "Music bus exists at boot")
	check(AudioServer.get_bus_index("SFX") > 0, "SFX bus exists at boot")
	check(absf(AudioServer.get_bus_volume_db(bus) - linear_to_db(0.25)) < 0.1, "music slider moves the bus")
	s.reset_for_tests()
	s.save_settings()


func test_text_scale_steps() -> void:
	var s: Node = root.get_node("Settings")
	s.values["text_size"] = 3
	check(UI.font_size(20) > 20, "large text is larger")
	s.values["text_size"] = 1
	check(UI.font_size(20) == 20, "normal is unchanged")


func test_colorblind_swaps_key_colors() -> void:
	var s: Node = root.get_node("Settings")
	s.values["colorblind"] = false
	var a := UI.key("good")
	s.values["colorblind"] = true
	check(UI.key("good") != a, "colorblind palette differs")
	s.values["colorblind"] = false


func test_touch_targets() -> void:
	check(UI.MIN_TOUCH >= 62, "min touch >= 48dp (~62 base units)")
	var b := UI.button("X")
	check(b.custom_minimum_size.y >= UI.MIN_TOUCH, "buttons use the minimum")
	b.free()


func test_updater_compare() -> void:
	check(Updater.is_newer(5, 4), "newer build offered")
	check(not Updater.is_newer(4, 4), "same build not offered")
	check(not Updater.is_newer(9, 0), "editor build (0) never offered")
	check(Updater.should_offer(6, 4, 5), "build newer than the one put off is offered")
	check(not Updater.should_offer(5, 4, 5), "LATER holds for that build")
	check(Updater.should_offer(5, 4, 0), "nothing put off: newer build offered")


func test_config_paths() -> void:
	check(Config.apk_name().ends_with(".apk"), "apk name")
	check(Config.release_url().begins_with("https://github.com/") and Config.release_url().ends_with("/releases/download/dev/"), "release url")


func test_bug_report_text() -> void:
	var t := BugReport.report_text("it broke", self)
	check(t.begins_with("it broke"), "note first")
	check("build:" in t and "device:" in t, "build + device added")
	check(BugReport.issue_url(t).contains("/issues/new?"), "issue link")


func test_rush_export_keeps_referenced_art() -> void:
	var presets := ConfigFile.new()
	var result := presets.load("res://export_presets.cfg")
	check(result == OK, "read export_presets.cfg")
	if result != OK:
		return

	# Full paths and UID references in shipped text resources, plus the tutorial's
	# runtime art names. The first step has no literal res:// path in the sheet.
	var reference := RegEx.create_from_string('res://[^\\s"\']+?\\.(?:png|jpe?g|webp|svg)|uid://[a-z0-9]+')
	var sources := PackedStringArray(["res://project.godot"])
	for folder in ["scripts", "scenes", "shaders", "branding", "assets"]:
		_rush_export_sources("res://" + folder, sources)
	var tutorial = preload("res://scripts/how_to_play.gd")
	for section in ["preset.0", "preset.1"]:
		var expected := "Android" if section == "preset.0" else "Web"
		check(presets.get_value(section, "name", "") == expected, expected + " preset exists")
		var filters := PackedStringArray()
		for filter in str(presets.get_value(section, "exclude_filter", "")).split(",", false):
			filters.append(filter.strip_edges())
		check("assets/art/foxboard/*" in filters, expected + " excludes the Foxboard drafts")

		var art := {}
		for source in sources:
			if _rush_export_filter_matches(source, filters):
				continue
			for match_result in reference.search_all(FileAccess.get_file_as_string(source)):
				var path := match_result.get_string()
				if path.begins_with("uid://"):
					var id := ResourceUID.text_to_id(path)
					if not ResourceUID.has_id(id):
						continue
					path = ResourceUID.get_id_path(id)
				if path.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp", "svg"] and "%" not in path:
					art[path] = source
		for step in tutorial.STEPS:
			art["res://assets/art/%s.png" % step[0]] = "HOW TO PLAY"
		for option in presets.get_section_keys(section + ".options"):
			if option.begins_with("launcher_icons/"):
				var icon_path := str(presets.get_value(section + ".options", option))
				if not icon_path.is_empty():
					art[icon_path] = option

		for path in art:
			var reference_label := "%s: %s (%s)" % [expected, path, art[path]]
			check(ResourceLoader.exists(path, "Texture2D"), reference_label + " exists")
			check(not _rush_export_filter_matches(path, filters), reference_label + " remains in the export")


func _rush_export_sources(folder: String, sources: PackedStringArray) -> void:
	for name in DirAccess.get_files_at(folder):
		if name.get_extension() in ["gd", "gdshader", "tscn", "tres", "json", "csv", "cfg", "txt"]:
			sources.append(folder.path_join(name))
	for name in DirAccess.get_directories_at(folder):
		_rush_export_sources(folder.path_join(name), sources)


func _rush_export_filter_matches(path: String, filters: PackedStringArray) -> bool:
	for filter in filters:
		if path.trim_prefix("res://").matchn(filter) or path.matchn(filter):
			return true
	return false


# ---------------------------------------------------------------- house standards (GROK_STANDARDS.md)

## 11. Every game action works on keyboard AND gamepad, and remaps survive a restart.
func test_controls_keyboard_and_pad() -> void:
	var c: Node = root.get_node("Controls")
	for a in c.ACTIONS:
		var has_key := false
		var has_pad := false
		for e in InputMap.action_get_events(a):
			has_key = has_key or e is InputEventKey
			has_pad = has_pad or c.is_pad(e)
		check(has_key and has_pad, a + " has a key and a pad input")
	var k := InputEventKey.new()
	k.physical_keycode = KEY_G
	c.rebind("attack", k)
	var fresh: Node = load("res://scripts/controls.gd").new()
	fresh._load()
	check(fresh._custom.has("attack") and (fresh._custom.attack.key as InputEventKey).physical_keycode == KEY_G, "remap saved and loaded")
	fresh.free()
	c.reset()
	check(not InputMap.action_has_event("attack", k), "reset restores defaults")


## 9 + 12. Stats stay on the phone unless the player opts in AND an endpoint is set; a run that
## didn't close cleanly is spotted next launch.
func test_telemetry_offline_and_crash_flag() -> void:
	var t: Node = root.get_node("Telemetry")
	check(not t.allowed(), "nothing is sent by default")
	var before: int = t.events().size()
	t.event("unit_test", {"x": 1})
	check(t.events().size() == before + 1, "event kept locally")
	var f := FileAccess.open(t.RUN_FLAG, FileAccess.WRITE)
	f.store_string("Game v0.1.0")
	f = null
	var fresh: Node = load("res://scripts/telemetry.gd").new()
	root.add_child(fresh)
	check(fresh.crashed_last_run, "unclean exit detected")
	fresh.clean_exit()
	check(not FileAccess.file_exists(t.RUN_FLAG), "clean exit clears the flag")
	fresh.queue_free()
	var http := 0
	for n in root.find_children("*", "HTTPRequest", true, false):
		if t.is_ancestor_of(n):
			http += 1
	check(http == 0, "no network request without consent")


## 8. Portable assets: every model is glTF on the standard humanoid skeleton and listed in SOURCES.
func test_models_portable() -> void:
	var sources := FileAccess.get_file_as_string("res://assets/models/SOURCES.md")
	var d := DirAccess.open("res://assets/models")
	var count := 0
	for f in d.get_files():
		if f.ends_with(".import") or f.ends_with(".md"):
			continue
		count += 1
		check(f.ends_with(".glb") or f.ends_with(".gltf"), f + " is glTF")
		check(f in sources, f + " listed in SOURCES.md")
		var scene: Node = (load("res://assets/models/" + f) as PackedScene).instantiate()
		var sk := scene.find_children("*", "Skeleton3D", true, false)
		check(sk.size() == 1, f + " has one skeleton")
		if sk.size() == 1:
			for b in ["pelvis", "spine_01", "Head", "thigh_l", "calf_l", "foot_l", "upperarm_r", "hand_r"]:
				check((sk[0] as Skeleton3D).find_bone(b) >= 0, f + " has bone " + b)
			_check_model_scale(f, scene as Node3D, sk[0] as Skeleton3D)
		scene.free()
	check(count > 0, "models found")


## Normalised import: 1 unit = 1 m, root scale 1, feet on y = 0, same facing as the mannequin
## (glTF +Z forward; Character3D turns it). Catches 100x centimetre roots and floating feet.
func _check_model_scale(f: String, root: Node3D, sk: Skeleton3D) -> void:
	check(root.scale.is_equal_approx(Vector3.ONE), f + " root scale is 1")
	var xf := Transform3D.IDENTITY
	var n: Node = sk
	while n != null:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	var head := (xf * sk.get_bone_global_rest(sk.find_bone("Head"))).origin
	var foot := (xf * sk.get_bone_global_rest(sk.find_bone("foot_l"))).origin
	var toe_i := sk.find_bone("ball_l")
	var toe := (xf * sk.get_bone_global_rest(toe_i)).origin if toe_i >= 0 else foot
	check(head.y > 1.2 and head.y < 2.2, f + " is human height in metres (head at %.2f)" % head.y)
	check(minf(toe.y, foot.y) > -0.05 and minf(toe.y, foot.y) < 0.12, f + " feet on y = 0 (%.2f)" % minf(toe.y, foot.y))
	check(toe_i < 0 or toe.z > foot.z, f + " faces +Z like the mannequin")


## Texture imports are explicit: colour maps are sRGB and never normal maps; only *_n / *_normal
## files may be normal maps. (Godot's "detect" setting can flip a colour map to a normal map.)
func test_texture_imports_explicit() -> void:
	for path: String in _files("res://assets", [".png.import", ".jpg.import", ".jpeg.import", ".webp.import"]):
		var cfg := ConfigFile.new()
		if cfg.load(path) != OK:
			continue
		var base: String = path.get_file().get_basename().get_basename()
		var is_normal: bool = base.ends_with("_n") or base.ends_with("_normal")
		var nm: int = cfg.get_value("params", "compress/normal_map", 0)
		check(nm == (1 if is_normal else 2), "%s normal_map is %s (set it, don't detect)" % [path, "on" if is_normal else "off"])


func _files(dir: String, ends: Array) -> Array:
	var out := []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for f in d.get_files():
		for e in ends:
			if f.ends_with(e):
				out.append(dir + "/" + f)
	for sub in d.get_directories():
		out.append_array(_files(dir + "/" + sub, ends))
	return out


## Phone textures: 3D textures import as ETC2/ASTC (the VRAM formats Android phones read directly).
func test_mobile_texture_compression() -> void:
	check(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc", false),
		"ETC2/ASTC texture compression is on for phones")


## Atlases: a sheet + json made by tools/pack_atlas.py hands back the right piece.
func test_atlas_regions() -> void:
	var Atlas = preload("res://scripts/atlas.gd")
	var t: AtlasTexture = Atlas.tex("res://tests/fixtures/atlas_demo", "coin")
	check(t != null and t.region == Rect2(26, 0, 16, 16), "coin region read from the json")
	if t != null:
		var c := t.atlas.get_image().get_pixel(26 + 8, 8)
		check(c.r > 0.85 and c.g > 0.7 and c.b < 0.3, "coin pixel is gold (%s)" % c)
	check(Atlas.names("res://tests/fixtures/atlas_demo").size() == 3, "three images in the sheet")
	check(Atlas.tex("res://tests/fixtures/atlas_demo", "coin") == t, "atlas pieces are cached")


## Quality tiers: LOW sets low graphics + a smaller 3D render, HIGH undoes it, the pick is saved.
func test_quality_tiers() -> void:
	var Q = preload("res://scripts/quality.gd")
	var st: Node = root.get_node_or_null("Settings")
	check(st != null, "Settings autoload present")
	if st == null:
		return
	Q.apply(self, 0)
	check(st.get_value("low_graphics") == true and st.get_value("tier") == 0 and is_equal_approx(root.scaling_3d_scale, 0.7), "LOW applies")
	Q.apply(self, 2)
	check(st.get_value("low_graphics") == false and st.get_value("tier") == 2 and is_equal_approx(root.scaling_3d_scale, 1.0), "HIGH applies")
	check(Q.NAMES.size() == 3 and Q.SCALE.size() == 3, "three tiers")


## The rulebook stays split: every standards/ file is listed in the GROK_STANDARDS.md index,
## every link in the index exists, and no topic file grows past 60 lines (load only what you need).
func test_standards_index() -> void:
	var index := FileAccess.get_file_as_string("res://GROK_STANDARDS.md")
	check(index.length() > 0, "GROK_STANDARDS.md index exists")
	var d := DirAccess.open("res://standards")
	check(d != null, "standards/ folder exists")
	if d == null:
		return
	var count := 0
	for f in d.get_files():
		if not f.ends_with(".md"):
			continue
		count += 1
		check(("standards/" + f) in index, f + " is listed in the index")
		var lines := FileAccess.get_file_as_string("res://standards/" + f).split("\n").size()
		check(lines <= 60, "%s is short (%d lines)" % [f, lines])
	check(count >= 10, "topic files present")
	for m in RegEx.create_from_string("\\((standards/[^)]+)\\)").search_all(index):
		check(FileAccess.file_exists("res://" + m.get_string(1)), m.get_string(1) + " exists")


## Your own music: GAME MUSIC off mutes only the Music bus; sound effects keep playing. On iPhone
## the game mixes with other apps' audio. (Android: Godot never grabs audio focus, so Spotify etc.
## keep playing; never add a plugin that does.)
func test_play_your_own_music() -> void:
	var s: Node = root.get_node("Settings")
	var music := AudioServer.get_bus_index("Music")
	var sfx := AudioServer.get_bus_index("SFX")
	s.set_value("game_music", false)
	check(AudioServer.is_bus_mute(music) and not AudioServer.is_bus_mute(sfx), "GAME MUSIC off mutes music only")
	s.set_value("game_music", true)
	check(not AudioServer.is_bus_mute(music), "GAME MUSIC on brings it back")
	check(ProjectSettings.get_setting("audio/general/ios/mix_with_others", false), "iPhone mixes with other apps' music")


## Battery saver: paused/menu/idle = 30 fps, background = 5 fps + low-processor, play = full speed.
func test_battery_saver_states() -> void:
	var b: Node = root.get_node("Battery")
	b.set_state("saver")
	check(Engine.max_fps == 30, "saver caps at 30 fps")
	b.set_state("background")
	check(Engine.max_fps == 5 and OS.low_processor_usage_mode, "background drops to 5 fps, low-processor mode")
	b.set_state("play")
	check(Engine.max_fps == 60 and not OS.low_processor_usage_mode, "play is full speed")


## 7. Coach hints are short (no text walls).
func test_coach_hints_short() -> void:
	var re := RegEx.create_from_string('Coach\\.teach\\([^,]+,\\s*"[^"]+",\\s*"([^"]+)"')
	for f in ["res://scripts/character_test.gd", "res://scripts/game.gd"]:
		if not FileAccess.file_exists(f):
			continue
		for m in re.search_all(FileAccess.get_file_as_string(f)):
			check(m.get_string(1).split(" ", false).size() <= 4, "hint '%s' is 4 words or fewer" % m.get_string(1))
	# Rush teaches from a table of steps, not literal teach() calls.
	var g = load("res://scripts/game.gd").new()
	var steps: Array = g._coach_steps()
	check(steps.size() >= 5, "Rush has its five hints")
	var ids: Array = steps.map(func(st): return st[0])
	check(ids.has("dots") and ids.find("dots") > ids.find("end_turn"), "the action dots are taught after the first END TURN")
	check(str(steps[ids.find("run")][1]).contains("SERVES"), "the RUN hint says RUN is what serves the table")
	for st in steps:
		check(str(st[1]).split(" ", false).size() <= 4, "hint '%s' is 4 words or fewer" % st[1])
	g.free()


func test_tune_saves_applies_and_reports() -> void:
	var Tune = preload("res://scripts/tune_panel.gd")
	var feel: Node = root.get_node("Feel")
	var dm: Node = root.get_node("DebugMenu")
	Tune.clear()
	check(feel.is_in_group("tunable") and "feel" in Tune.kinds(self), "Feel is tunable")
	check(dm.tune_defaults.get("feel.shake_scale") == 1.0, "code value remembered")
	Tune.save_value("feel", "shake_scale", 2.0)
	feel.shake_scale = 1.0
	Tune.apply(feel)
	check(is_equal_approx(feel.shake_scale, 2.0), "saved value applied")
	var lines: PackedStringArray = Tune.changed_lines(self, dm.tune_defaults)
	check("feel.shake_scale = 2.0 (code 1.0)" in lines, "changed value reported: %s" % [lines])
	check("labels=tuning" in Tune.share_url("x"), "share link files a tuning issue")
	Tune.clear()
	feel.shake_scale = 1.0
	check(Tune.saved("feel", "shake_scale") == null, "reset clears saved values")


# ---------------------------------------------------------------- Rush rules (scripts/kitchen.gd)

func _kitchen() -> Kitchen:
	var k := Kitchen.new()
	k.all_open = true   # rule tests use the whole line; test_kitchen_stations_open covers the unlocks
	k.start(1)
	return k


## A dish goes the whole way: fire, cook, plate, walk to the pass, run. Ticket out, tips paid.
func test_kitchen_fire_to_table() -> void:
	var k := _kitchen()
	check(k.tickets.size() == 2 and k.tickets[0].items[0].dish == "BURGER", "first ticket is a burger")
	check(k.action_here(0) == "FIRE" and k.fire(0), "DEV fires at the grill")
	check(k.crew[0].ap == k.ap - 1, "firing costs 1 action")
	check(not k.plate(0), "can't plate a raw burger")
	k.end_turn()
	k.end_turn()
	check(k.pans[0].left == 0 and k.action_here(0) == "PLATE", "burger is up after 2 minutes")
	check(k.plate(0) and k.window.size() == 1 and k.window[0].dish == "BURGER", "plated up onto the pass window")
	check(k.move(0, Kitchen.PASS_IX) and k.crew[0].ap == 0, "long walk costs at most two actions")
	k.end_turn()
	check(k.action_here(0) == "RUN" and k.run(0), "run it from the pass")
	check(k.served == 1 and k.tips > 0 and k.ticket(1).is_empty(), "ticket out, tips paid")


## A finished pan left sitting burns: the dish goes back to wait (refire) and the cook there stresses.
func test_kitchen_burn_refires() -> void:
	var k := _kitchen()
	k.fire(0)
	for i in 2 + k.burn_after + 1:
		k.crew[0].acted = true   # stays working, so no rest
		k.end_turn()
	check(k.pans[0].is_empty(), "burnt pan is cleared")
	check(k.tickets[0].items[0].state == "wait", "dish is back to wait for a refire")
	check(k.crew[0].stress >= 2, "the grill cook took the burn (stress %d)" % k.crew[0].stress)


## Nobody cooks: tickets run out of time and walk. Working through red tickets stresses; idling rests.
func test_kitchen_walks_and_stress() -> void:
	var k := _kitchen()
	k.ticket_time = 3
	k.start(1)
	k.breaks = 0   # no second wind here: test_second_wind_and_ramp covers it
	k.crew[0].acted = true
	k.end_turn()
	check(k.crew[0].stress == 1, "worked through a red ticket: +1 stress")
	check(k.crew[1].stress == 0, "idle cook stays calm")
	k.crew[0].stress = 4
	k.end_turn()
	check(k.crew[0].stress == 2, "a turn off rests 2")
	for i in 10:
		k.end_turn()
	check(k.walked >= 1, "untouched tickets walk (%d)" % k.walked)
	k = _kitchen() # A separate live service for the stress-cap check.
	k.breaks = 0
	k.crew[1].stress = k.stress_cap - 1
	k.crew[1].acted = true
	k.tickets.append({"id": 999, "table": 9, "items": [{"dish": "FRIES", "state": "wait"}], "time": 2, "big": false})
	k.end_turn()
	check(k.crew[1].out and k.crew[1].hand.is_empty(), "at the stress cap a cook walks out")


## A cook who walks out mid-carry puts the dish back to refire, so the ticket can still go out.
func test_kitchen_walkout_drops_plate() -> void:
	var k := _kitchen()
	k.start(1)
	k.breaks = 0
	var t: Dictionary = k.tickets[0]
	t.items[0].state = "carried"
	k.crew[1].hand = {"tid": t.id, "dish": t.items[0].dish}
	k.crew[1].stress = k.stress_cap - 1
	k.crew[1].acted = true
	t.time = 2   # red, so working adds the last point of stress
	k.end_turn()
	check(k.crew[1].out and k.crew[1].hand.is_empty(), "cook walked out")
	check(t.items[0].state == "wait", "the dropped plate goes back to refire (%s)" % t.items[0].state)




## The greedy bot gets most of service 1 out: the slice is playable, not a wall.
func test_kitchen_service1_beatable() -> void:
	var k := _kitchen()
	var total := k.tickets.size() + k.incoming.size()
	var guard := 0
	while not k.done and guard < 100:
		k.bot_turn()
		k.end_turn()
		guard += 1
	check(k.done, "service ends")
	check(k.served * 10 >= total * 7, "bot served %d of %d (needs 70%%)" % [k.served, total])
	check(k.walked < 3, "bot walked %d, under the game over line" % k.walked)


## A table walks while a cook holds its plate: the plate is binned and the cook's hands are free.
func test_kitchen_walked_plate_binned() -> void:
	var k := _kitchen()
	var t: Dictionary = k.tickets[0]
	t.items[0].state = "carried"
	k.crew[0].hand = {"tid": t.id, "dish": t.items[0].dish}
	t.time = 1
	k.end_turn()
	check(k.ticket(t.id).is_empty() and k.walked == 1, "the table walked")
	check(k.crew[0].hand.is_empty(), "the dead plate left DEV's hand (%s)" % k.crew[0].hand)


## Mid-service save: to_dict -> JSON -> from_dict plays on exactly like the original.
func test_kitchen_save_resumes_same_service() -> void:
	var a := Kitchen.new()
	a.start(2, 4242)
	for i in 5:
		a.bot_turn()
		a.end_turn()
	var b := Kitchen.new()
	var j := JSON.new()
	j.parse(JSON.stringify(a.to_dict()))
	check(b.from_dict(j.data), "loads back")
	check(b.turn == a.turn and b.walked == a.walked and b.served == a.served and b.tickets.size() == a.tickets.size(),
		"same minute, tables and tickets (turn %d/%d)" % [b.turn, a.turn])
	var guard := 0
	while not a.done and guard < 60:
		a.bot_turn(); a.end_turn()
		b.bot_turn(); b.end_turn()
		guard += 1
	check(a.served == b.served and a.walked == b.walked and a.tips == b.tips and b.done,
		"plays out identically (served %d/%d, walked %d/%d)" % [a.served, b.served, a.walked, b.walked])


## Ticket starting clocks already exist in v9 saves. Losing t0 changes speed points after Continue.
func test_ticket_start_clock_survives_reload() -> void:
	var first := Kitchen.new()
	first.start(1, 0)
	first.tickets[0].t0 = 15
	first.incoming[0].ticket.t0 = 14
	first.end_turn()
	var old: Dictionary = JSON.parse_string(JSON.stringify(first.to_dict()))
	var resumed := Kitchen.new()
	check(resumed.from_dict(old), "loads active and incoming tickets")
	check(JSON.parse_string(JSON.stringify(resumed.to_dict())) == old, "active/incoming ticket clocks round-trip exactly")
	for k in [first, resumed]:
		var t: Dictionary = k.tickets[0]
		t.items[0].state = "carried"
		k.window.append({"tid": t.id, "dish": t.items[0].dish})
		k.crew[0].at = Kitchen.PASS_IX
		check(k.run(0), "run same dish after reload")
	check(is_equal_approx(first.speed, resumed.speed), "same saved order earns the same speed points after Continue")
	# Legacy saved tickets need no new field: their previous fallback is still used.
	old.tickets[0].erase("t0")
	check(resumed.from_dict(old) and not resumed.tickets[0].has("t0"), "legacy missing clock keeps fallback")


## END TURN's quit warning predicts exactly who Kitchen.end_turn walks out, on random states.
func test_quit_warning_matches_end_turn() -> void:
	var g = load("res://scripts/game.gd").new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var bad := 0
	for i in 300:
		var k := Kitchen.new()
		k.start(1 + i % 3, i)
		for t in k.tickets:
			t.time = rng.randi_range(1, 6)
		for c in k.crew:
			c.stress = rng.randi_range(0, k.stress_cap - 1)
			c.acted = rng.randf() < 0.6
			c.at = rng.randi_range(0, Kitchen.PASS_IX)
		if rng.randf() < 0.5:
			k.pans[0] = {"tid": k.tickets[0].id, "dish": k.tickets[0].items[0].dish, "left": 0,
				"sat": rng.randi_range(0, k.burn_after), "rushed": false, "by": 0}
			k.tickets[0].items[0].state = "cooking"
		k.breaks = i % 2   # half the states have tonight's second wind left
		g.k = k
		var said: Array = g.cooks_quitting()
		var resting: Array = g.cooks_breaking()
		var was_out: Array = k.crew.map(func(c): return c.out)
		var shown: Array = []
		for c in k.crew.size():
			shown.append(g.stress_after(c))
		k.end_turn()
		for c in k.crew.size():   # the meter's preview is the stress END TURN really leaves (bar a second wind)
			if not was_out[c] and not k.crew[c].brk and k.crew[c].stress != shown[c]:
				bad += 1
		var took: Array = []
		for c in k.crew.size():
			if k.crew[c].brk:
				took.append(k.crew[c].name)
		if resting != took:
			bad += 1
		var walked: Array = []
		for c in k.crew.size():
			if k.crew[c].out and not was_out[c]:
				walked.append(k.crew[c].name)
		if said != walked:
			bad += 1
	check(bad == 0, "quit warning and stress preview matched end_turn on 300 random states (%d mismatches)" % bad)
	g.free()


## 8.5 plan #3 (build-84 review: one walkout snowballed into GAME OVER): the first cook who'd quit
## in a service takes five instead, once.
func test_second_wind_and_ramp() -> void:
	var k := _kitchen()
	k.tickets = [{"id": 95, "table": 5, "items": [{"dish": "STEAK", "state": "wait"}], "time": 2, "big": false}]
	k.incoming.clear()
	k.breaks = 1
	for c in k.crew:
		c.stress = k.stress_cap - 1
		c.acted = true
	k.end_turn()
	check(k.crew[0].brk and not k.crew[0].out and k.crew[0].stress == k.stress_cap - 3 and k.crew[0].ap == 0,
		"first cook over the cap takes five: stress %d, no moves" % k.crew[0].stress)
	check(k.crew[1].out, "the second wind is spent: the next one quits")
	check(k.events.any(func(e): return e.ends_with("TAKES FIVE")), "the status line says so")
	check(not k.can_act(0), "on break: can't act")
	var back := Kitchen.new()
	check(back.from_dict(JSON.parse_string(JSON.stringify(k.to_dict()))) and back.crew[0].brk and back.breaks == 0, "a break survives a save")
	k.end_turn()
	check(not k.crew[0].brk and k.crew[0].ap == k.ap and k.crew[0].stress == k.stress_cap - 5, "back after one turn, rested")
	check(Kitchen.count_for(7, 1, 1) == 3 and Kitchen.count_for(7, 1, 2) == 5 and Kitchen.count_for(7, 1, 3) == 7
		and Kitchen.count_for(7, 1, 4) == 9 and Kitchen.count_for(7, 1, 5) == 11 and Kitchen.count_for(7, 1, 6) == 12, "ramp: 3, 5, 7, 9, 11, 12")


## 8.5 plan #4 (Duff: "make the perks earn able like a level up system"): perks ride on the cook,
## each pays off as written, and they survive a save.
func test_cook_perks() -> void:
	var k := Kitchen.new()
	k.all_open = true
	k.cook_perks = {"DEV": ["fast_0", "walk"], "MO": ["run", "plate"]}
	k.start(1)
	check(k.has_perk(0, "fast_0") and not k.has_perk(1, "fast_0") and k.crew[0].perks.size() == 2, "perks ride on the cook")
	check(k.cook_time_by(0, "STEAK") == 2 and k.cook_time_by(1, "STEAK") == 3 and k.cook_time_by(0, "FRIES") == 1, "GRILL HAND: a minute off grill dishes only")
	k.crew[0].at = 0
	check(k.move_cost(0, 2) == 1 and k.move(0, 2) and k.crew[0].ap == k.ap - 1, "LIGHT FEET: first step free (2 stops for 1)")
	check(k.move_cost(0, 0) == 2, "only the first step each turn")
	k.tickets = [{"id": 97, "table": 7, "items": [{"dish": "FRIES", "state": "carried"}, {"dish": "WINGS", "state": "carried"}], "time": 9, "big": false}]
	k.window = [{"tid": 97, "dish": "FRIES"}]
	k.crew[1].at = Kitchen.PASS_IX
	check(k.is_free(1, "RUN") and k.run(1) and k.crew[1].ap == k.ap, "RUNNER: first RUN free")
	k.window = [{"tid": 97, "dish": "WINGS"}]
	check(not k.is_free(1, "RUN") and k.run(1) and k.crew[1].ap == k.ap - 1, "the second RUN costs a move")
	var back := Kitchen.new()
	check(back.from_dict(JSON.parse_string(JSON.stringify(k.to_dict()))) and back.has_perk(1, "plate") and back.crew[1].used.has("run")
		and back.crew[0].acts == k.crew[0].acts, "perks, used freebies and work done survive a save")
	k.end_turn()
	check(k.is_free(1, "RUN") and k.move_cost(0, 0) == 1, "freebies come back each turn")
	var plain := Kitchen.new()
	plain.start(1)
	check(plain.crew.all(func(c): return c.perks.is_empty()), "cooks start a night with no perks")


## Duff, Nov 26 ("Gone for the whole night"): a house cook who walked out sits out the rest of the night.
func test_gone_for_the_night() -> void:
	var k := Kitchen.new()
	k.gone = ["MO"]
	k.start(2, 5)
	check(k.crew.size() == 1 and k.crew[0].name == "DEV" and k.crew[0].at == 0, "MO gone: DEV runs the line alone")
	var k2 := Kitchen.new()
	k2.gone = ["DEV"]
	k2.hires = 1
	k2.start(2, 5)
	check(k2.crew.size() == 2 and k2.crew[0].name == "MO" and k2.crew[0].at == 2 and k2.crew[1].name == Kitchen.TEMPS[0], "DEV gone: MO plus the temp")
	var guard := 0
	while not k2.done and guard < 60:
		k2.bot_turn()
		k2.end_turn()
		guard += 1
	check(guard < 60, "a short-handed service still plays out")
	var k3 := Kitchen.new()
	k3.gone = ["DEV", "MO"]
	k3.start(3, 5)
	check(k3.crew.size() == 1 and k3.crew[0].name == "DEV", "both gone, no temp: DEV comes back so the line is never empty")


## The game screen's save carries the service in progress, and score only counts finished services.
func test_rush_save_no_double_count() -> void:
	var g = load("res://scripts/game.gd").new()
	g.k = Kitchen.new()
	g.k.start(2, 7)
	g._night_before = 3
	g.score = 7
	var st: Dictionary = g.state()
	check(int(st.score) == 3, "mid-service save stores finished services only (%s)" % st.score)
	check(st.has("kitchen") and int(st.kitchen.service) == 2, "service in progress is saved")
	g.between = true
	check(not g.state().has("kitchen"), "between services the next service starts fresh")
	g.free()


## A v1 save (no mid-service state, had lives) still loads.
func test_save_migrates_v1() -> void:
	var sv = load("res://scripts/save_game.gd").new()
	var d: Dictionary = sv._migrate({"_version": 1, "level": 3, "score": 9, "lives": 2})
	check(int(d.level) == 3 and int(d.score) == 9 and not d.has("lives") and int(d._version) == 11, "v1 -> v11")
	sv.free()


## Difficulty curve (greedy bot, 100 seeds): service 2 is beatable, service 3 is harder still.
func test_kitchen_service_curve() -> void:
	var over := {2: 0, 3: 0}
	for n in [2, 3]:
		for sd in 100:
			var k := Kitchen.new()
			k.start(n, sd + 7)
			var guard := 0
			while not k.done and guard < 80:
				k.bot_turn()
				k.end_turn()
				guard += 1
				if k.walked >= 3 or k.crew.all(func(c): return c.out):
					over[n] += 1
					break
	check(over[2] <= 55, "service 2: bot game over in %d%% (want <= 55)" % over[2])
	check(over[3] > over[2], "service 3 is harder (%d%% vs %d%%)" % [over[3], over[2]])


## Nov 25 playtest: the player picks which ticket FIRE cooks; without a pick it's the most urgent.
func test_kitchen_pick_ticket() -> void:
	var k := _kitchen()
	k.tickets = [
		{"id": 50, "table": 5, "items": [{"dish": "STEAK", "state": "wait"}], "time": 3, "big": false},
		{"id": 60, "table": 6, "items": [{"dish": "BURGER", "state": "wait"}], "time": 9, "big": false}]
	check(k.fire_pick(0).t.id == 50, "no pick: the most urgent ticket")
	check(k.fire_pick(0, 60).t.id == 60, "picked: that ticket")
	check(k.fire_pick(0, 999).t.id == 50, "a pick with nothing at this station falls back to most urgent")
	check(k.act_here(0, 60) and k.pans[0].tid == 60 and k.pans[0].dish == "BURGER", "FIRE cooked the picked table")


## RUSH: a minute off a cooking pan, once a turn, for stress. The bot never rushes.
func test_kitchen_rush() -> void:
	var k := _kitchen()
	k.tickets = [{"id": 70, "table": 7, "items": [{"dish": "STEAK", "state": "wait"}], "time": 9, "big": false}]
	k.fire(0)
	check(k.action_here(0) == "RUSH" and k.action_here(0, false) == "", "a cooking pan offers RUSH (not to the bot)")
	var st: int = k.crew[0].stress
	check(k.rush(0) and k.pans[0].left == 2 and k.crew[0].stress == st + k.rush_stress, "rush: a minute off, stress up")
	check(not k.rush(0), "only once a turn")
	k.end_turn()
	check(k.pans[0].left == 1 and k.rush(0) and k.pans[0].left == 0, "next turn it can rush again")
	check(k.action_here(0) == "PLATE", "a 3-minute steak is up after one end of turn")


## The pass window: plates go up, any cook at the pass runs them; a walked table's plates are binned.
func test_kitchen_window() -> void:
	var k := _kitchen()
	k.tickets = [
		{"id": 80, "table": 8, "items": [{"dish": "FRIES", "state": "wait"}], "time": 9, "big": false},
		{"id": 81, "table": 9, "items": [{"dish": "SCAMPI", "state": "wait"}], "time": 1, "big": false}]
	k.move(0, 1)
	k.fire(0)
	k.crew[1].at = 2
	k.fire(1)
	k.end_turn()   # both are 1-minute dishes; table 9 walks at the end of this turn
	check(k.walked == 1, "table 9 walked")
	k.crew[1].at = 2
	check(k.pans[2].is_empty(), "its pan was cleared")
	check(k.plate(0) and k.window.size() == 1, "fries up on the window")
	check(k.crew[0].hand.is_empty(), "DEV's hands stay free")
	k.crew[1].at = Kitchen.PASS_IX
	check(k.action_here(1) == "RUN" and k.run(1) and k.served == 1, "MO runs it from the pass")
	k.window = [{"tid": 999, "dish": "PASTA"}]
	k.tickets = [{"id": 999, "table": 3, "items": [{"dish": "PASTA", "state": "carried"}], "time": 1, "big": false}]
	k.end_turn()
	check(k.window.is_empty(), "a walked table's plate leaves the window")


## A v2 save from before the window: a plate in a cook's hand moves onto the window.
func test_save_migrates_v2() -> void:
	var sv = load("res://scripts/save_game.gd").new()
	var a := Kitchen.new()
	a.start(1)
	var kd: Dictionary = a.to_dict()
	kd.erase("window")
	kd.crew[0].hand = {"tid": 1, "dish": "BURGER"}
	var d: Dictionary = sv._migrate({"_version": 2, "level": 1, "score": 0, "kitchen": kd})
	check(int(d._version) == 11 and d.kitchen.window.size() == 1 and d.kitchen.crew[0].hand.is_empty(), "hand -> window")
	var b := Kitchen.new()
	check(b.from_dict(d.kitchen) and b.window.size() == 1, "and it loads")
	sv.free()


## Grades (Nov 25): a score out of 100 (out 60, speed 25, clean pans 15, -10 a walk, critic +-8)
## lands every letter, not just A/C/F.
func test_kitchen_grade() -> void:
	var k := _kitchen()
	k.total = 6
	k.served = 6
	k.speed = 6 * 0.8
	check(k.grade() == "A+" and k.score_parts().total == 100, "6/6 fast and clean = A+ (%s)" % k.score_parts())
	k.speed = 6 * 0.55
	check(k.grade() == "B", "6/6 clean, middling speed = B now (8.5 plan #4: A needs 90; %d)" % k.score_parts().total)
	k.speed = 6 * 0.6
	check(k.grade() == "A", "6/6 clean, a bit quicker = A (%d)" % k.score_parts().total)
	check(Kitchen.GRADE_BONUS.A > Kitchen.GRADE_BONUS.B and Kitchen.GRADE_BONUS.F > 0, "every grade pays a bonus, better grades more")
	k.burns = 2
	check(k.grade() == "B", "two burns drop it to B (%d)" % k.score_parts().total)
	k.burns = 0
	k.served = 5
	k.walked = 1
	k.speed = 5 * 0.55
	check(k.grade() == "C", "one walked = C (%d)" % k.score_parts().total)
	k.total = 7
	k.served = 5
	k.walked = 2
	k.speed = 5 * 0.55
	check(k.grade() == "D", "two of seven walked = D (%d)" % k.score_parts().total)
	k.served = 0
	k.walked = 0
	k.speed = 0.0
	check(k.grade() == "F", "nothing out = F")
	var seen := {}
	for n in [1, 2, 3]:
		for sd in 60:
			var b := Kitchen.new()
			b.start(n, sd + 7)
			var guard := 0
			while not b.done and guard < 80 and b.walked < 3 and not b.crew.all(func(c): return c.out):
				b.bot_turn()
				b.end_turn()
				guard += 1
			if b.walked < 3:
				seen[b.grade()] = true
	check(seen.size() >= 5, "the bot's services land at least 5 different letters (%s)" % str(seen.keys()))


## Tips carry between services: upgrades cost cash, are bought once, and change the next service.
func test_upgrades_carry() -> void:
	var owned: Array = []
	check(Upgrades.buy("comps", 40, owned) == -1 and owned.is_empty(), "can't afford")
	check(Upgrades.buy("lamps", 70, owned) == 30 and owned == ["lamps"], "bought")
	check(Upgrades.buy("lamps", 70, owned) == -1, "only once")
	check(Upgrades.buy("nope", 999, owned) == -1, "unknown id")
	owned.append_array(["meal", "iron", "comps"])
	var u := Upgrades.apply({"ticket_time": 9, "stress_cap": 6, "rush_stress": 1, "lives": 3}, owned)
	check(u.ticket_time == 10 and u.stress_cap == 7 and u.rush_stress == 1 and u.cast_iron and u.lives == 4, "all four apply")
	for id in Upgrades.ALL:
		check(String(Upgrades.ALL[id].says).length() <= 26, id + " fits the button")
	var sv = load("res://scripts/save_game.gd").new()
	var d: Dictionary = sv._migrate({"_version": 3, "level": 2, "score": 8})
	check(int(d._version) == 11 and int(d.cash) == 0 and (d.perks as Array).is_empty(), "v3 -> v11")
	sv.free()


## Tap a dish (Duff, Nov 25): FIRE cooks that exact dish when it waits at this station; a dish
## from another station, or one already on, falls back to the table's first dish here.
func test_fire_picked_dish() -> void:
	var k := Kitchen.new()
	k.start(1, 3)
	k.tickets = [{"id": 70, "table": 7, "items": [{"dish": "BURGER", "state": "wait"},
		{"dish": "STEAK", "state": "wait"}, {"dish": "FRIES", "state": "wait"}], "time": 9, "big": false}]
	k.crew[0].at = 0
	check(k.fire_pick(0, 70, -1).item.dish == "BURGER", "no dish picked: the first grill dish")
	check(k.fire_pick(0, 70, 1).item.dish == "STEAK", "the tapped steak")
	check(k.fire_pick(0, 70, 2).item.dish == "BURGER", "fries cook at the fryer: back to the table's grill dish")
	check(k.act_here(0, 70, true, 1) and k.pans[0].dish == "STEAK" and k.tickets[0].items[1].state == "cooking", "FIRE cooked the steak")
	check(k.fire_pick(0, 70, 1).is_empty() or k.fire_pick(0, 70, 1).item.dish == "BURGER", "steak on: falls back")


## A pan remembers the cook who fired it, through a save (the screen picks that cook on a station tap).
func test_pan_owner() -> void:
	var k := Kitchen.new()
	k.start(1, 3)
	k.crew[1].at = 0
	check(k.act_here(1) and int(k.pans[0].by) == 1, "MO fired the grill pan")
	var k2 := Kitchen.new()
	k2.from_dict(JSON.parse_string(JSON.stringify(k.to_dict())))
	check(int(k2.pans[0].by) == 1, "who fired it survives a save")
	var old: Dictionary = k.to_dict()
	(old.pans[0] as Dictionary).erase("by")
	k2.from_dict(JSON.parse_string(JSON.stringify(old)))
	check(int(k2.pans[0].by) == -1, "an old save's pan has no owner")


## Trays (Duff, Nov 25): one RUN carries one plate, the server tray 2, the entree tray 4 (after the
## server tray). The most urgent table goes first and its other plates ride with it.
func test_tray_runs() -> void:
	var owned: Array = []
	check(Upgrades.apply({"ticket_time": 9, "stress_cap": 6, "rush_stress": 1, "lives": 3}, owned).tray == 1, "one plate to start")
	check(Upgrades.buy("tray2", 999, owned) == -1, "entree tray needs the server tray")
	check(Upgrades.shown(owned).has("tray") and not Upgrades.shown(owned).has("tray2"), "shop lists the server tray first")
	check(Upgrades.buy("tray", 100, owned) == 70, "server tray bought")
	check(Upgrades.shown(owned).has("tray2") and not Upgrades.shown(owned).has("tray"), "then the entree tray")
	check(Upgrades.apply({"ticket_time": 9, "stress_cap": 6, "rush_stress": 1, "lives": 3}, owned).tray == 2, "server tray = 2")
	check(Upgrades.buy("tray2", 100, owned) == 35, "entree tray bought")
	check(Upgrades.apply({"ticket_time": 9, "stress_cap": 6, "rush_stress": 1, "lives": 3}, owned).tray == Upgrades.MAX_TRAY, "entree tray = 4")
	for tray in [1, 2, 4]:
		var k := Kitchen.new()
		k.start(1, 7)
		k.tray = tray
		var b := {"id": 91, "table": 9, "items": [{"dish": "BURGER", "state": "carried"}], "time": 8, "big": false}
		var a := {"id": 92, "table": 4, "items": [{"dish": "FRIES", "state": "carried"},
			{"dish": "BURGER", "state": "carried"}], "time": 2, "big": false}
		k.tickets = [b, a]
		k.window = [{"tid": 91, "dish": "BURGER"}, {"tid": 92, "dish": "FRIES"}, {"tid": 92, "dish": "BURGER"}]
		var before := k.window.size()
		k.crew[0].at = Kitchen.PASS_IX
		var ap: int = k.crew[0].ap
		check(k.run(0) and k.crew[0].ap == ap - 1, "tray %d: one action" % tray)
		check(before - k.window.size() == mini(tray, before), "tray %d: carried %d" % [tray, mini(tray, before)])
		if tray >= 2:
			check(k.ticket(92).is_empty() and (tray > 2) == k.ticket(91).is_empty(), "tray %d: the urgent table went out whole first" % tray)
		else:
			check(not k.ticket(92).is_empty() and k.window.filter(func(w): return w.tid == 92).size() == 1, "tray 1: one plate, the urgent table's")
		var k2 := Kitchen.new()
		k2.from_dict(JSON.parse_string(JSON.stringify(k.to_dict())))
		check(k2.tray == tray, "tray %d survives a save" % tray)


## Services 2+ roll a twist; each one does what its card says, and it survives a save.
func test_kitchen_events() -> void:
	var seen := {}
	for sd in 40:
		var k := Kitchen.new()
		k.start(4, sd + 1)
		seen[k.event] = true
	check(seen.size() == Kitchen.EVENT_IDS.size() and not seen.has(""), "every twist shows up in service 4 (%s)" % [seen.keys()])
	# 8.5 plan #4: service 2 rolls a gentle twist (VIP or critic), service 3 none (cold opens).
	var mild := {}
	for sd in 30:
		var two := Kitchen.new()
		two.start(2, sd + 1)
		mild[two.event] = true
		var three := Kitchen.new()
		three.start(3, sd + 1)
		mild["s3:" + three.event] = true
	check(mild.has("vip") and mild.has("critic") and mild.size() == 3 and mild.has("s3:"), "service 2: VIP or critic only; service 3: none (%s)" % [mild.keys()])
	var one := Kitchen.new()
	one.start(1, 5)
	check(one.event == "", "service 1 is plain")
	var k := _event_kitchen("tour")
	var mid: int = k.incoming.size() / 2 - 1
	check(k.incoming[mid].arrive == k.incoming[mid + 2].arrive, "bus tour: three tables on one minute")
	k = _event_kitchen("fritz")
	check(k.cook_time("STEAK") == 4 and k.cook_time("FRIES") == 1, "fritz: grill a minute slower, fryer not")
	k = _event_kitchen("vip")
	var vt: Array = k.incoming.filter(func(inc): return inc.ticket.get("vip", false))
	check(vt.size() == 1, "one VIP ticket")
	k.tickets = [{"id": 90, "table": 9, "items": [{"dish": "FRIES", "state": "carried"}], "time": 5, "big": false, "vip": true}]
	k.window = [{"tid": 90, "dish": "FRIES"}]
	k.crew[0].at = Kitchen.PASS_IX
	k.run(0)
	check(k.tips == (2 + 5) * 3, "VIP pays triple (%d)" % k.tips)
	k.tickets = [{"id": 91, "table": 8, "items": [{"dish": "FRIES", "state": "wait"}], "time": 1, "big": false, "vip": true}]
	k.incoming.clear()
	k.end_turn()
	check(k.walked == 2, "a walked VIP counts as two")
	k = _event_kitchen("critic")
	k.served = k.total
	k.speed = k.total * 0.55
	var plain: int = k.score_parts().total
	k.critic = "served"
	check(k.score_parts().total == mini(plain + 8, 100), "serving the critic is worth 8 points")
	k.critic = "walked"
	check(k.score_parts().total == plain - 8, "walking the critic costs 8")
	# 8.5 plan #2: HEAT WAVE adds a point to working cooks every fourth turn; PARTY OF 12 swaps in a big table.
	k = _event_kitchen("heat")
	k.tickets = [{"id": 92, "table": 7, "items": [{"dish": "FRIES", "state": "wait"}], "time": 9, "big": false}]
	k.incoming.clear()
	k.turn = 1
	k.crew[0].acted = true
	k.crew[0].stress = 0
	k.crew[1].stress = 3
	k.end_turn()
	check(k.crew[0].stress == 1 and k.crew[1].stress == 1, "heat: +1 on a worker, a rester still rests (%d, %d)" % [k.crew[0].stress, k.crew[1].stress])
	k.crew[0].acted = true
	k.end_turn()
	check(k.crew[0].stress == 1, "heat skips the even turns")
	var pk := _event_kitchen("party")
	var plain_k := Kitchen.new()
	plain_k.with_events = false
	plain_k.start(2, 11)
	check(pk.total == plain_k.total and pk.incoming.size() == plain_k.incoming.size()
		and pk.incoming.filter(func(inc): return inc.ticket.big).size() > plain_k.incoming.filter(func(inc): return inc.ticket.big).size(),
		"party: a big table takes a small one's place")
	var short: Kitchen = null   # a 2-ticket night that rolls the party: it still lands mid-service, in order
	for sd in 400:
		var sk := Kitchen.new()
		sk.first_tickets = 1
		sk.start(4, sd + 1)
		if sk.event == "party":
			short = sk
			break
	check(short != null, "a short night rolls PARTY OF 12 within 400 seeds")
	if short == null:
		return
	var arr: Array = short.incoming.map(func(inc): return int(inc.arrive))
	var sorted_arr := arr.duplicate()
	sorted_arr.sort()
	check(short.incoming.any(func(inc): return inc.ticket.big and int(inc.arrive) >= short.turns / 3) and arr == sorted_arr,
		"party: mid-service on a short night, arrivals in order (%s)" % [arr])
	var back := Kitchen.new()
	var vk := _event_kitchen("vip")
	check(back.from_dict(JSON.parse_string(JSON.stringify(vk.to_dict()))) and back.event == "vip"
		and back.incoming.any(func(inc): return inc.ticket.get("vip", false)), "twist and VIP flag survive a save")


func _event_kitchen(ev: String) -> Kitchen:
	var k := Kitchen.new()
	k.with_events = false
	k.start(2, 11)
	k.event = ev
	k._set_up_event()
	return k


## The line grows by service: grill + fry, then saute (service 2), then cold (service 3). Closed
## stations take no tickets, can't be stood at, and are walked past for free.
func test_kitchen_stations_open() -> void:
	for n in [1, 2, 3]:
		var k := Kitchen.new()
		k.with_events = false
		k.start(n, 77)
		var sts := {}
		for inc in k.incoming:
			for it in inc.ticket.items:
				sts[Kitchen.DISHES[it.dish].st] = true
		for t in k.tickets:
			for it in t.items:
				sts[Kitchen.DISHES[it.dish].st] = true
		var want: Array = [[0, 1], [0, 1, 2], [0, 1, 2, 3]][n - 1]
		check(sts.keys().all(func(x): return want.has(x)), "service %d only orders from open stations (%s)" % [n, sts.keys()])
		check(k.crew.all(func(c): return k.is_open(c.at)), "service %d cooks start at open stations" % n)
	var one := Kitchen.new()
	one.start(1, 5)
	check(not one.move(0, 2) and not one.move(0, 3), "can't stand at a closed station")
	check(one.walk_cost(1, Kitchen.PASS_IX) == 1, "fry to pass skips the closed saute and cold (1 action)")
	check(one.move(1, Kitchen.PASS_IX) and one.crew[1].ap == one.ap - 1, "and it really costs 1")
	var three := Kitchen.new()
	three.start(3, 5)
	check(three.walk_cost(0, Kitchen.PASS_IX) == 2, "service 3: long walks cost two AP")
	var sv = load("res://scripts/save_game.gd").new()
	var old := Kitchen.new()
	old.all_open = true
	old.start(1, 3)
	var kd: Dictionary = old.to_dict()
	kd.pans = [{}, {}, {"tid": 1, "dish": "PASTA", "left": 1, "sat": 0, "rushed": false}]
	kd.crew[1].at = 3
	kd.erase("all_open")
	var d: Dictionary = sv._migrate({"_version": 4, "level": 1, "score": 0, "cash": 0, "perks": [], "kitchen": kd})
	var back := Kitchen.new()
	check(back.from_dict(d.kitchen) and back.crew[1].at == Kitchen.PASS_IX and back.pans[2].dish == "PASTA"
		and back.pans[3].is_empty() and back.is_open(2), "a v4 mid-service save loads onto the longer line")
	sv.free()


## IGN review (build 70): two tickets both read T22. Every ticket in a service gets its own table.
func test_table_numbers_unique() -> void:
	var dup := 0
	for seed in 200:
		var k := Kitchen.new()
		k.start(1 + seed % 5, seed)
		var tables: Array = k.tickets.map(func(t): return t.table) + k.incoming.map(func(i): return i.ticket.table)
		for t in tables:
			if tables.count(t) > 1:
				dup += 1
				break
	check(dup == 0, "no service deals two tickets the same table number (%d of 200 did)" % dup)


## 8.5 pass: the shop's THIRD COOK adds a third cook to the roster, starting at the pass; the
## second ticket lands with the first from service 2 on; service 4 is a ticket lighter.
func test_temp_cook_and_curve_tweaks() -> void:
	var owned: Array = []
	check(Upgrades.apply({}, owned).hires == 0, "no temp without the perk")
	owned.append("temp")
	check(Upgrades.apply({}, owned).hires == 1, "temp perk = one hire")
	var k := Kitchen.new()
	k.hires = 1
	k.start(2, 5)
	check(k.crew.size() == 3 and k.crew[2].at == Kitchen.PASS_IX and k.crew[2].name == Kitchen.TEMPS[0], "temp cook at the pass")
	var back := Kitchen.new()
	check(back.from_dict(JSON.parse_string(JSON.stringify(k.to_dict()))) and back.crew.size() == 3, "temp cook survives a save")
	var plain := Kitchen.new()
	plain.start(2, 5)
	check(plain.crew.size() == 2, "no hire, two cooks")
	check(plain.tickets.size() >= 2, "service 2's second ticket comes at once")
	var s1 := Kitchen.new()
	s1.start(1, 5)
	check(s1.tickets.size() == 2 and not s1.incoming.is_empty() and int(s1.incoming[0].arrive) == 4, "service 1 still eases in")
	var s3 := Kitchen.new()
	s3.start(3, 5)
	var s4 := Kitchen.new()
	s4.start(4, 5)
	check(s4.total == s3.total + 2, "service 4 resumes the ramp")


## Permanent third cook: one payment, and previous paid rentals migrate without another charge.
func test_shop_pushes_back() -> void:
	var owned: Array = []
	check(Upgrades.price("temp") == 45, "third cook costs $45")
	check(Upgrades.buy("temp", 44, owned) == -1 and owned.is_empty(), "cannot afford crew")
	check(Upgrades.buy("temp", 45, owned) == 0 and owned == ["temp"], "crew bought once")
	check(Upgrades.buy("temp", 100, owned) == -1 and owned == ["temp"], "no duplicate charge")
	check(Upgrades.load_tickets([]) == 0 and Upgrades.load_tickets(["meal"]) == 0 and Upgrades.load_tickets(["meal", "lamps"]) == 0
		and Upgrades.load_tickets(["meal", "lamps", "iron", "tray"]) == 0, "no purchase penalty")
	var sv = load("res://scripts/save_game.gd").new()
	var old: Dictionary = sv._migrate({"_version": 5, "cash": 73, "perks": ["tray"], "temp_buys": 2})
	check(int(old._version) == 11 and old.perks == ["tray", "temp"] and old.cash == 73, "past hires unlock crew without charge")
	var active: Dictionary = sv._migrate({"_version": 5, "perks": ["temp"], "temp_buys": 1})
	check(active.perks == ["temp"], "active hire migrates without duplication")
	var legacy := Kitchen.new()
	legacy.hires = 1
	legacy.start(3, 9)
	legacy.turn = 4
	var legacy_state := {"_version": 5, "level": 3, "cash": 9, "perks": ["temp"], "temp_buys": 1, "kitchen": legacy.to_dict()}
	sv.path = "user://test_crew_v5.json"
	var f := FileAccess.open(sv.path, FileAccess.WRITE)
	f.store_string(JSON.stringify(legacy_state))
	f.close()
	var restored: Dictionary = sv.read()
	var resumed := Kitchen.new()
	check(resumed.from_dict(restored.kitchen) and resumed.crew.size() == 3 and resumed.turn == 4 and restored.cash == 9,
		"legacy mid-service save restores Jo, cash and turn")
	check(sv.write(restored) and sv.read().perks == ["temp"] and not Upgrades.can_buy("temp", 100, sv.read().perks),
		"migrated ownership stays on disk and blocks another charge")
	sv.clear()
	var fresh: Dictionary = sv._migrate({"_version": 5, "perks": [], "temp_buys": 0})
	check(fresh.perks.is_empty(), "old unpaid save keeps two cooks")
	sv.free()


## CROSS PREP (Duff, Nov 26): a marked dish can't fire until a cook at its prep station pulls the
## ingredient (any station, e.g. steak strips from the grill for a salad). Saves and loads intact.
func test_cross_prep() -> void:
	var k := Kitchen.new()
	k.with_events = false
	k.start(4, 3)
	for i in k.pans.size():
		k.pans[i] = {}
	k.tickets = [{"id": 70, "table": 7, "items": [{"dish": "SALAD", "state": "wait", "needs": 0}], "time": 8, "big": false, "t0": 8}]
	k.crew[0].at = 3
	k.crew[0].ap = 3
	check(k.action_here(0) == "" and not k.fire(0), "a salad waiting on steak strips can't fire at COLD")
	check(Kitchen.prep_name(k.tickets[0].items[0]) == "STEAK STRIPS", "the salad needs steak strips")
	k.crew[0].at = 0
	check(k.action_here(0) == "PREP" and k.act_here(0), "the grill preps it")
	check(not k.tickets[0].items[0].has("needs") and k.crew[0].ap == 2, "prepped for one move")
	k.crew[0].at = 3
	check(k.action_here(0) == "FIRE" and k.fire(0), "then COLD fires it")
	var d := k.to_dict()
	var k2 := Kitchen.new()
	k.tickets[0].items.append({"dish": "PASTA", "state": "wait", "needs": 3})
	d = JSON.parse_string(JSON.stringify(k.to_dict()))
	check(k2.from_dict(d) and int(k2.tickets[0].items[1].needs) == 3, "the prep mark survives a save")
	var m := _event_kitchen("prep")
	var marked := 0
	var dishes := 0
	for inc in m.incoming:
		for it in inc.ticket.items:
			dishes += 1
			if it.has("needs"):
				marked += 1
				check(int(it.needs) != Kitchen.DISHES[it.dish].st, "prepped somewhere else")
	check(marked > 0 and marked <= (dishes + 2) / 3, "about one dish in three (%d of %d)" % [marked, dishes])


## DOUBLE BURNERS (shop): one FIRE cooks the same dish for two tables; PLATE sends both up; a
## burn refires both.
func test_double_burners() -> void:
	var k := Kitchen.new()
	k.with_events = false
	k.batch_stations = [1]
	k.start(2, 3)
	for i in k.pans.size():
		k.pans[i] = {}
	k.tickets = [{"id": 81, "table": 1, "items": [{"dish": "FRIES", "state": "wait"}], "time": 5, "big": false, "t0": 5},
		{"id": 82, "table": 2, "items": [{"dish": "FRIES", "state": "wait"}, {"dish": "WINGS", "state": "wait"}], "time": 7, "big": false, "t0": 7}]
	k.crew[0].at = 1
	k.crew[0].ap = 3
	check(k.fire(0) and k.pans[1].get("more", []) == [82], "one FIRE, fries for two tables")
	check(k.tickets[1].items[1].state == "wait", "the wings wait their turn")
	k.end_turn()
	k.crew[0].at = 1
	check(k.plate(0) and k.window.size() == 2, "PLATE puts both up")
	# The pan's first table walks: the rider's fries keep cooking for it, nothing is stuck.
	k.window.clear()
	k.tickets = [{"id": 83, "table": 3, "items": [{"dish": "FRIES", "state": "wait"}], "time": 1, "big": false, "t0": 1},
		{"id": 84, "table": 4, "items": [{"dish": "FRIES", "state": "wait"}], "time": 7, "big": false, "t0": 7}]
	k.crew[0].at = 1
	k.crew[0].ap = 3
	k.fire(0)
	k.end_turn()
	check(k.ticket(83).is_empty() and not k.pans[1].is_empty() and k.pans[1].tid == 84 and not k.pans[1].has("more"),
		"a walked first table hands the pan to the other one")
	var u := Upgrades.apply({"ticket_time": 9, "stress_cap": 6, "rush_stress": 1, "lives": 3}, ["burners_1"])
	check(u.batch_stations == [1] and k.batch_at(0) == 1 and k.batch_at(1) == 2, "the shop upgrades only the bought station")


## The studio fox (docs/MASCOT.md): on service 3 (the quiet one) it runs through halfway, and the
## calmest cook loses that turn chasing it. Once a night, never on a twist night, survives a save.
func test_fox_cameo() -> void:
	for n in [1, 2, 4, 5]:
		var q := Kitchen.new()
		q.start(n, 9)
		check(q.fox_turn == -1, "no fox in service %d" % n)
	var k := Kitchen.new()
	k.start(3, 9)
	check(k.event == "" and k.fox_turn == k.turns / 2, "service 3: the fox comes halfway")
	var guard := 0
	while k.turn < k.fox_turn - 1 and guard < 40:
		k.end_turn()
		guard += 1
	k.crew[0].stress = 4   # resting drops 2 at END TURN: MO stays the calmer one
	k.crew[1].stress = 1
	k.end_turn()
	check(k.crew[1].get("fox", false) and k.crew[1].ap == k.ap - k.fox_cost and not k.crew[0].get("fox", false) and k.crew[0].ap == k.ap,
		"the calmer cook chases it and loses %d moves" % k.fox_cost)
	check(k.events.any(func(e): return String(e).begins_with("FOX IN THE KITCHEN")), "the news line says so")
	var k2 := Kitchen.new()
	check(k2.from_dict(JSON.parse_string(JSON.stringify(k.to_dict()))) and k2.crew[1].get("fox", false) and k2.fox_turn == k.fox_turn, "a save keeps it")
	k.end_turn()
	check(not k.crew[1].get("fox", false) and k.crew[1].ap == k.ap, "one turn only")
	var plain := Kitchen.new()
	plain.with_events = false
	plain.start(3, 9)
	check(plain.fox_turn == -1, "plain services (sweeps) have no fox")


func test_tap_command() -> void:
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.k.start(1, 7)
	game.sel = 0
	game._after_move()
	var pos: Vector2 = game.cook_pos(1) + Vector2(80, 0)
	game._cook_draw[1] = pos
	var ap: int = game.k.crew[1].ap
	game.tap(pos)
	check(game.sel == 1 and game.k.crew[1].ap == ap, "visible moving cook selects without spending AP")
	game.sel = 1
	var cost: int = game.k.move_cost(1, 0)
	game.tap(game.station_rect(0).get_center())
	check(game.sel == 1 and game.k.crew[1].at == 0 and game.k.crew[1].ap == ap - cost, "occupied station moves selected cook")
	var before: Dictionary = game.k.to_dict()
	game.tap(game.station_rect(0).get_center())
	check(game.k.to_dict() == before, "same station never acts")
	game.tap(Vector2(1, game.station_rect(0).end.y + 150))
	check(game.sel == 1 and game.k.to_dict() == before, "blank tap does not select or mutate")
	game.queue_free()
	await process_frame


func test_drag_command() -> void:
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.k.start(1, 7)
	game._cook_draw.clear()
	game.sel = 0
	var start: Vector2 = game.cook_visual_pos(1)
	var target: Vector2 = game.station_rect(0).get_center()
	var ap: int = game.k.crew[1].ap
	var cost: int = game.k.move_cost(1, 0)
	var down := InputEventScreenTouch.new()
	down.index = 2
	down.pressed = true
	down.position = start
	game._field_input(down)
	var drag := InputEventScreenDrag.new()
	drag.index = 2
	drag.position = target
	game._field_input(drag)
	check(game._dragging and game.k.crew[1].ap == ap, "drag previews without committing")
	var other := InputEventScreenTouch.new()
	other.index = 3
	other.position = target
	game._field_input(other)
	check(game._dragging, "second finger cannot end active drag")
	var up := InputEventScreenTouch.new()
	up.index = 2
	up.position = target
	game._field_input(up)
	check(game.sel == 1 and game.k.crew[1].at == 0 and game.k.crew[1].ap == ap - cost, "valid touch release commits one move")
	var snapshot: Dictionary = game.k.to_dict()
	var mouse := InputEventMouseButton.new()
	mouse.device = InputEvent.DEVICE_ID_EMULATION
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = game.station_rect(1).get_center()
	mouse.pressed = true
	game._field_input(mouse)
	mouse.pressed = false
	game._field_input(mouse)
	check(game.k.to_dict() == snapshot, "emulated mouse does not double commit")
	game._cook_draw.clear()
	down.position = game.cook_visual_pos(1)
	game._field_input(down)
	game._field_input(drag)
	game._cancel_gesture()
	game._field_input(up)
	check(game.k.to_dict() == snapshot, "cancelled drag has no effect")
	game.queue_free()
	await process_frame

func test_kitchen_progression_balance() -> void:
	var k := Kitchen.new()
	k.hires = 1
	k.cook_perks = {"JO": ["run", "walk", "recovery"]}
	k.start(4, 12)
	check(k.crew[2].name == "JO" and k.has_perk(2, "recovery"), "Jo earns perks")
	k.crew[2].at = 4
	check(k.move(2, 3) and k.crew[2].ap == k.ap and k.crew[2].work == 0, "walking is not productive XP")
	check(not k.is_free(2, "RUN"), "shared free-action allowance")
	k.crew[2].stress = 4
	k.crew[2].acted = false
	k.end_turn()
	check(k.crew[2].stress == 1 and k.is_free(2, "RUN"), "veteran rest and new allowance")
	k.cast_iron = true
	k.crew[0].at = 0
	k.crew[1].at = 1
	k.pans[0] = {"tid": 1, "dish": "BURGER", "left": 2, "sat": 0, "rushed": false}
	k.pans[1] = {"tid": 2, "dish": "WINGS", "left": 2, "sat": 0, "rushed": false}
	check(k.rush(0) and k.crew[0].stress == 0 and k.rush(1) and k.crew[1].stress == 1, "one free RUSH for the whole kitchen")
	var back := Kitchen.new()
	check(back.from_dict(JSON.parse_string(JSON.stringify(k.to_dict()))) and back.cast_iron and back.iron_used, "rush allowance survives reload")
	var specialist := Kitchen.new()
	specialist.cook_perks = {"MO": ["fast_1", "steady"]}
	specialist.start(2, 4)
	specialist.tickets = [{"id": 91, "table": 7, "items": [{"dish": "FRIES", "state": "wait"}], "time": 9, "big": false}]
	specialist.crew[1].at = 1
	check(specialist.fire(1) and specialist.crew[1].work == 1, "FIRE earns productive XP")
	specialist.end_turn()
	check(specialist.is_free(1, "PLATE") and specialist.plate(1) and specialist.crew[1].ap == specialist.ap,
		"station hand quick-plates a one-minute dish")
	check(specialist.crew[1].work == 2 and not specialist.is_free(1, "PLATE") and specialist.burn_stress(1) == 1,
		"quick plate counts and Veteran reduces burns")
	var sv = load("res://scripts/save_game.gd").new()
	var old: Dictionary = sv._migrate({"_version": 6, "perks": ["burners", "temp"], "cash": 42, "cook_perks": {"DEV": ["walk"]}})
	check(old.perks.has("temp") and old.perks.has("burners_0") and old.perks.has("burners_3") and old.cash == 42, "legacy equipment grandfathered")
	check(old.cook_perks.DEV == ["walk"], "legacy earned perk retained")
	check(not Upgrades.can_buy("burners_0", 100, [], 3) and Upgrades.can_buy("burners_0", 100, [], 4), "burners open in service 4")
	check(not Upgrades.can_buy("tray2", 100, ["tray"], 3) and Upgrades.can_buy("tray2", 100, ["tray"], 4), "advanced tray opens in service 4")
	var late := Kitchen.new()
	late.with_events = false
	late.start(7, 12)
	check(late.incoming.filter(func(i): return i.ticket.big).size() == 2, "a second big table adds late-service complexity")
	var game = load("res://scripts/game.gd").new()
	game.k = Kitchen.new()
	game.k.hires = 1
	game.k.start(4, 1)
	game.k.crew[0].acts = 99
	game.k.crew[0].work = 1
	game.k.crew[2].work = 5
	check(game.mvp() == "JO", "Jo wins productive MVP even when Dev walked more")
	game.level = 4
	var offers: Array = game.perk_offer("JO")
	check(offers.size() == 3 and Kitchen.perk_role(offers[0]) != Kitchen.perk_role(offers[1]) and Kitchen.perk_role(offers[0]) != Kitchen.perk_role(offers[2]) and Kitchen.perk_role(offers[1]) != Kitchen.perk_role(offers[2]), "three role choices")
	game.free()
	sv.free()


func test_refinement_rules() -> void:
	var k := Kitchen.new()
	k.cook_perks = {"DEV": ["walk", "long_stride"], "MO": ["run", "plate"]}
	k.start(4, 12)
	k.crew[0].at = 0
	k.crew[0].ap = 0
	check(k.move(0, 2) and k.crew[0].ap == 0 and not k.move(0, 3), "long stride can use the free allowance at zero AP exactly once")
	k.crew[1].at = Kitchen.PASS_IX
	k.crew[1].ap = 0
	k.tickets = [{"id": 97, "table": 7, "items": [{"dish": "FRIES", "state": "carried"}, {"dish": "WINGS", "state": "carried"}], "time": 9, "big": false}]
	k.window = [{"tid": 97, "dish": "FRIES"}, {"tid": 97, "dish": "WINGS"}]
	check(k.action_here(1) == "RUN" and k.run(1) and k.crew[1].ap == 0 and not k.run(1), "runner works at zero AP, but only once")
	check(not k.fire(1) and not k.rush(1), "paid actions cannot go below zero AP")
	k.crew[1].used = []
	k.crew[1].brk = true
	check(not k.run(1), "a cook on break cannot use a free action")
	check(Kitchen.pressure_after(0, "A+", 1) == 0 and Kitchen.pressure_after(0, "A+", 2) == 1, "onboarding exempt, excellent service raises challenge")
	check(Kitchen.pressure_after(3, "A+", 5) == 3 and Kitchen.pressure_after(3, "F", 5, true) == 1, "challenge capped and loss eases off")
	check(Upgrades.price("temp") == 45 and Upgrades.price("tray") == 30 and not Upgrades.can_buy("comps", 999, [], 3), "Jo preserved, safety net arrives S4")
	check(Kitchen.advanced_for(["fast_0", "walk"], 4) == "heat_master" and Kitchen.advanced_for(["run"], 4) == "", "specialization unlocks after two earned perks")


func test_advanced_specialization_and_pressure_save() -> void:
	var k := Kitchen.new()
	k.with_events = false
	k.cook_perks = {"DEV": ["fast_0", "heat_master"], "MO": ["run", "pass_captain"], "JO": ["recovery", "deep_rest"]}
	k.hires = 1
	k.challenge = 2
	k.start(4, 13)
	check(k.incoming.filter(func(i): return i.ticket.big).size() == 2, "earned pressure adds large orders from S4")
	k.tickets = [{"id": 91, "table": 2, "items": [{"dish": "BURGER", "state": "wait"}], "time": 12, "big": false}]
	k.crew[0].at = 0
	check(k.fire(0) and k.burn_limit(k.pans[0]) == k.burn_after + 1, "heat master gives its specialty pan grace")
	k.crew[1].at = Kitchen.PASS_IX
	k.crew[1].stress = 5
	k.tray = 2
	k.tickets.append({"id": 92, "table": 3, "items": [{"dish": "FRIES", "state": "carried"}, {"dish": "WINGS", "state": "carried"}], "time": 9, "big": false})
	k.window = [{"tid": 92, "dish": "FRIES"}, {"tid": 92, "dish": "WINGS"}]
	k.tickets.append({"id": 93, "table": 4, "items": [{"dish": "STEAK", "state": "wait"}], "time": 3, "big": false})
	var before := k.to_dict()
	check(k.run_stress_preview(1) == 5 and k.to_dict() == before, "batched captain RUN avoids false quit warning, preview is read-only")
	check(k.run(1) and k.crew[1].stress == 4 and k.crew[1].captain_used, "captain calms on first batched run")
	k.crew[2].stress = 5
	check(k.rest_recovery(2) == 4, "veteran deep rest")
	var back := Kitchen.new()
	check(back.from_dict(JSON.parse_string(JSON.stringify(k.to_dict()))) and back.challenge == 2 and back.crew[1].captain_used and back.burn_limit(back.pans[0]) == back.burn_after + 1, "advanced active state round-trips")
	var sv = load("res://scripts/save_game.gd").new()
	var old: Dictionary = sv._migrate({"_version": 7, "level": 5, "perks": ["temp"], "cash": 71})
	check(old.chef_pressure == 0 and old.perks == ["temp"] and old.cash == 71, "old save starts neutral without losing purchases")
	sv.free()


## Why: two simultaneous expiry penalties must stop at the service's walkout limit.
func test_walkout_limit_exact() -> void:
	var k := Kitchen.new()
	k.start(1)
	k.walked = 2
	k.tickets = [{"id": 91, "table": 1, "time": 1, "big": false, "items": [{"dish": "BURGER", "state": "wait"}]},
		{"id": 92, "table": 2, "time": 1, "big": false, "items": [{"dish": "FRIES", "state": "wait"}]}]
	k.end_turn()
	check(k.walked == 3 and k.done, "simultaneous expiries end at three")


## Why: a newcomer needs a small, low-pressure practice service before big tables.
func test_guided_opening() -> void:
	var k := Kitchen.new()
	k.start(1, 17)
	check(k.total == 3 and k.tickets.size() == 2, "three small tables, two at opening")
	check(k.tickets.all(func(t): return not t.big and t.items.size() == 1) and k.incoming.all(func(i): return not i.ticket.big and i.ticket.items.size() == 1), "no big first-service orders")


## Why: a comp perk changes the cap; VIP's double penalty must not overflow it.
func test_vip_limit_and_legacy_guidance() -> void:
	var k := Kitchen.new()
	k.walk_limit = 4
	k.start(1)
	k.walked = 3
	k.tickets = [{"id": 92, "table": 2, "time": 1, "big": false, "vip": true, "items": [{"dish": "FRIES", "state": "wait"}]}]
	k.end_turn()
	check(k.walked == 4 and k.done, "VIP clipped at upgraded cap")
	var back := Kitchen.new()
	check(back.from_dict(k.to_dict()) and back.walk_limit == 4 and back.guided_opening, "new flags roundtrip")
	var legacy := k.to_dict()
	legacy.erase("walk_limit")
	legacy.erase("guided_opening")
	back = Kitchen.new()
	back.walk_limit = 4
	check(back.from_dict(legacy) and not back.guided_opening and back.walk_limit == 4, "legacy stays unguided and uses configured cap")


## Why: the displayed forecast must describe remaining work and disappear once a service ends.
func test_guided_forecasts() -> void:
	var g = load("res://scripts/game.gd").new()
	var k := Kitchen.new()
	k.start(1)
	g.k = k
	check(g.guide_step() == 0 and g.guide_target() == "ACT", "opening highlights FIRE")
	check(g.dish_turns(k.tickets[0], k.tickets[0].items[0]) == 2, "burger forecast two turns")
	k.fire(0)
	check(g.guide_step() == 1 and g.guide_target() == "COOK" and g.guide_cue().contains("FIRE"), "after fire, guide available fry cook")
	var mo_ap: int = k.crew[1].ap
	k.crew[1].ap = 0
	check(g.guide_target() == "END" and not g.guide_cue().contains("PLATE"), "only when no ready work, highlight END TURN without promising PLATE")
	k.crew[1].ap = mo_ap
	k.end_turn()
	check(g.dish_turns(k.tickets[0], k.tickets[0].items[0]) == 1, "forecast counts remaining cook time")
	k.end_turn()
	k.plate(0)
	check(g.guide_step() == 2 and g.guide_target() == "PASS", "after plate, highlight PASS")
	k.move(1, Kitchen.PASS_IX)
	g.sel = 1
	check(g.guide_step() == 3 and g.guide_target() == "ACT", "at pass, highlight RUN")
	k.run(1)
	check(g.guide_step() == 4, "after serving, checklist retires")
	k.crew[0].stress = 2
	g.over = true
	check(g.stress_after(0) == 2, "no stress forecast once game is over")
	g.free()


func test_v9_active_run_migration() -> void:
	var sv = load("res://scripts/save_game.gd").new()
	var k := Kitchen.new()
	k.start(1, 77)
	k.fire(0)
	k.end_turn()
	k.crew[1].stress = 2
	k.walked = 2
	var old := k.to_dict()
	old.erase("guided_opening")
	old.erase("walk_limit")
	var save := {"_version": 8, "level": 1, "cash": 73, "perks": ["comps", "temp"], "kitchen": old.duplicate(true)}
	var migrated: Dictionary = sv._migrate(save)
	check(migrated._version == 11 and not migrated.kitchen.get("guided_opening", true) and migrated.kitchen.get("walk_limit", 0) == 4, "v8 active run gets explicit v9 fields")
	check(migrated.kitchen.tickets == old.tickets and migrated.kitchen.crew == old.crew and migrated.kitchen.rng == old.rng and migrated.kitchen.pans == old.pans and migrated.kitchen.incoming == old.incoming and migrated.kitchen.turn == old.turn and migrated.cash == 73, "migration preserves play state")
	var already := k.to_dict()
	already.guided_opening = true
	already.walk_limit = 4
	var staged: Dictionary = sv._migrate({"_version": 8, "kitchen": already, "perks": ["comps"]})
	check(staged.kitchen.guided_opening and staged.kitchen.walk_limit == 4, "preserve recovered candidate v8 fields")
	sv.free()


func test_guide_tracks_ticket_station_and_ended_state() -> void:
	var g = load("res://scripts/game.gd").new()
	var k := Kitchen.new()
	k.start(1)
	g.k = k
	g.pick_tid = k.tickets[1].id
	check(g.guide_target() == "FRY" and g.guide_cue().contains("TAP FRY"), "explicitly picked fries guides to fry")
	g.pick_tid = 0
	k.tickets.pop_front()
	check(g.guide_target() == "FRY", "after burger walks, guide points to fries station")
	g.sel = 1
	check(g.guide_target() == "ACT", "with fry cook selected, guide points to actual fire")
	k.fire(1)
	check(g.guide_target() == "END", "actual fry pan cooking")
	k.end_turn()
	check(g.guide_target() == "ACT", "actual fry pan ready to plate")
	g.over = true
	check(g.urgent_tid() == -1 and g.cooks_quitting().is_empty() and g.cooks_breaking().is_empty() and g.next_line(ThemeDB.fallback_font, 500) == "SERVICE ENDED", "ended service has no forecasts")
	g.free()


## Fresh review of #67 (Dec 22): at HUGE the third arrival was cut mid-number, so "10m" read as "1".
func test_next_line_never_cuts_an_arrival() -> void:
	var g = load("res://scripts/game.gd").new()
	var k := Kitchen.new()
	k.start(1)
	k.incoming = [
		{"arrive": k.turn + 5, "ticket": {"items": [1, 2], "big": false}},
		{"arrive": k.turn + 8, "ticket": {"items": [1, 2, 3], "big": true}},
		{"arrive": k.turn + 10, "ticket": {"items": [1], "big": false}},
	]
	g.k = k
	var font := ThemeDB.fallback_font
	var whole := ["NEXT: 2 dishes 5m", "NEXT: 2 dishes 5m · BIG table 8m", "NEXT: 2 dishes 5m · BIG table 8m · 1 dish 10m"]
	for px in range(120, 620, 4):   # every width stands in for a text size: only whole arrivals, as many as fit
		var line: String = g.next_line(font, px)
		var w := func(v: String) -> float: return font.get_string_size(v, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.font_size(18)).x
		if line.contains(" in "):
			check(w.call(line) <= px, "the full wording is only used when it fits (%d)" % px)
			continue
		var best: String = whole[0]
		for v in whole:
			if w.call(v) <= px:
				best = v
		check(line == best, "NEXT shows the arrivals that fit, whole, at %d px: '%s'" % [px, line])
	g.free()


func test_final_guide_selects_runner() -> void:
	var g = load("res://scripts/game.gd").new()
	var k := Kitchen.new()
	k.start(1)
	g.k = k
	k.fire(0)
	k.end_turn()
	k.end_turn()
	k.plate(0)
	k.move(1, Kitchen.PASS_IX)
	g.sel = 0
	g._sync_guide_actor()
	check(g.sel == 1 and g.guide_target() == "ACT" and g.guide_cue().contains("RUN"), "another eligible runner prevents END TURN")
	check(g.guide_cue().contains(k.crew[1].name), "cue names eligible runner")
	g.sel = 0
	g._sync_guide_actor()
	check(g.sel == 0 and g.guide_target() == "COOK", "manual selection stays selected during guidance")
	k.crew[1].ap = 0
	k.crew[0].ap = 0
	g._sync_guide_actor()
	check(g.guide_target() == "END" and g._guided_actor_key.is_empty(), "spent line genuinely needs END TURN and clears cue latch")
	k.crew[1].ap = 1
	g._sync_guide_actor()
	check(g.sel == 1 and g.guide_target() == "ACT", "new RUN opportunity selects runner again")
	g.free()


func test_occupied_queue_and_expired_forecasts() -> void:
	var g = load("res://scripts/game.gd").new()
	var k := Kitchen.new()
	k.start(1)
	g.k = k
	k.fire(0)
	check(g.occupied_status(0) == "PAN BUSY", "occupied pan without queue")
	k.tickets.append({"id": 992, "table": 12, "time": 1, "items": [{"dish": k.pans[0].dish, "state": "wait"}]})
	check(g.occupied_status(0) == "1 QUEUED (1 SAME)", "same dish queued behind occupied pan")
	k.walked = k.walk_limit - 1
	for t in k.tickets:
		t.time = 1
	k.end_turn()
	check(k.walked == k.walk_limit, "simultaneous expiries cannot exceed walked cap")
	g.over = true
	for c in k.crew.size():
		check(g.stress_after(c) == k.crew[c].stress, "expired forecast equals actual stress")
	check(g.cooks_quitting().is_empty() and g.cooks_breaking().is_empty(), "expired forecast has no quit/break warnings")
	g.free()


## Build 130 (Blitzo: the level-up line showed a missing glyph). Every character inside a quoted string
## in the game's scripts must be in the bundled font: Web and some phones have no system fallback.
func test_ui_strings_use_bundled_glyphs() -> void:
	var font: Font = ThemeDB.fallback_font
	var missing: Array[String] = []
	var re := RegEx.create_from_string("\"([^\"\\\\]|\\\\.)*\"")
	var dir := DirAccess.open("res://scripts")
	for file in dir.get_files():
		if not file.ends_with(".gd"):
			continue
		var lines := FileAccess.get_file_as_string("res://scripts/" + file).split("\n")
		for ln in lines.size():
			var code: String = lines[ln].strip_edges()
			if code.begins_with("#"):
				continue
			for m in re.search_all(code):
				var text := m.get_string()
				for i in text.length():
					var u := text.unicode_at(i)
					if u > 127 and not font.has_char(u):
						missing.append("%s:%d U+%04X" % [file, ln + 1, u])
	check(missing.is_empty(), "glyphs missing from the bundled font: " + ", ".join(missing))


## Build 130: an action that can't happen never costs AP or changes anything. Random live states,
## every cook, every action and every station: a false return leaves the kitchen byte-identical.
func test_invalid_actions_never_spend() -> void:
	var refused := 0
	for seed_value in range(1, 41):
		var k := Kitchen.new()
		k.hires = 1
		k.start(4 + seed_value % 4, seed_value)
		var r := RandomNumberGenerator.new()
		r.seed = seed_value
		for step in 60:
			if k.done:
				break
			var c := r.randi_range(0, k.crew.size() - 1)
			var kinds := ["fire", "plate", "run", "prep", "rush", "move", "act"]
			var kind: String = kinds[r.randi_range(0, kinds.size() - 1)]
			var before: Dictionary = k.to_dict()
			var ok := false
			match kind:
				"fire": ok = k.fire(c)
				"plate": ok = k.plate(c)
				"run": ok = k.run(c)
				"prep": ok = k.prep(c)
				"rush": ok = k.rush(c)
				"move": ok = k.move(c, r.randi_range(-1, Kitchen.STATIONS.size()))
				"act": ok = k.act_here(c, 0, r.randf() < 0.5)
			if not ok:
				refused += 1
				check(k.to_dict() == before, "refused %s by %s changed the kitchen (seed %d step %d)" % [kind, k.crew[c].name, seed_value, step])
			if r.randf() < 0.25:
				k.end_turn()
	check(refused > 500, "enough refused actions exercised (%d)" % refused)


## Build 130 screen: a premature PLATE / own-station tap, a closed station and a too-far walk change
## nothing and spend no AP, but each says something.
func test_own_station_tap_feedback_spends_nothing() -> void:
	var g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.k.start(4, 11)
	g.k.fire(0)
	g.sel = 0
	g._after_move()
	var before: Dictionary = g.k.to_dict()
	var ap: int = g.k.crew[0].ap
	g.tap(g.station_rect(0).get_center())
	check(g.k.to_dict() == before and g.k.crew[0].ap == ap, "tap on own cooking station spends nothing")
	check(g.note.text.contains("NOT UP YET"), "own cooking station says it isn't up yet: " + g.note.text)
	check(g.act_btn.text.contains("PLATE WHEN UP") and g.act_btn.disabled, "action button says when PLATE opens: " + g.act_btn.text)
	g.k.crew[0].ap = 0
	g.k.crew[0].at = Kitchen.PASS_IX
	g.k.window.append({"tid": g.k.tickets[0].id, "dish": g.k.tickets[0].items[0].dish})
	g._after_move()
	check(g.act_btn.text.contains("NO AP TO RUN") and (g.act_btn.text.contains("CAN RUN") or g.act_btn.text.contains("NEXT TURN")), "spent cook at a full pass says who runs it: " + g.act_btn.text)
	g.queue_free()
	await process_frame



## Build 135 candidate: the Mon-Sat week. A v9 night carries on in the right mode: past Saturday it
## was already endless; on or before Saturday it's this week, with earlier grades unknown.
func test_v10_week_migration() -> void:
	var sv: Node = root.get_node("Save")
	var mid: Dictionary = sv._migrate({"_version": 9, "level": 4, "cash": 50, "perks": ["temp"]})
	check(int(mid._version) == 11 and mid.mode == "week" and (mid.week as Array).is_empty() and int(mid.level) == 4 and mid.perks == ["temp"], "v9 Thursday save -> week")
	var late: Dictionary = sv._migrate({"_version": 9, "level": 9, "cash": 300})
	check(late.mode == "endless" and int(late.level) == 9 and int(late.cash) == 300, "v9 service 9 save -> endless, nothing else touched")
	var sat: Dictionary = sv._migrate({"_version": 9, "level": 6})
	check(sat.mode == "week", "v9 Saturday save still plays the finale")


## The week's frame never changes the deal: service n in week mode and in endless deals the same
## tickets and twist (no new formulas, no stacked twists without Duff).
func test_week_frame_keeps_deal() -> void:
	var g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await process_frame
	for n in [1, 4, 6]:
		g.level = n
		g.mode = "week"
		g.rng.seed = 77 + n
		g._new_service()
		var a: Dictionary = g.k.to_dict()
		g.mode = "endless"
		g.rng.seed = 77 + n
		g._new_service()
		check(g.k.to_dict() == a, "service %d deals the same in week and endless" % n)
	g.mode = "week"
	g.level = 3
	check(g.service_title(3) == "WED 3/6" and g.service_title(6) == "SAT FINALE" and g.is_finale(6) and not g.is_finale(5), "week titles")
	g.mode = "endless"
	g.level = 7
	check(g.service_title(7) == "ENDLESS 7" and not g.in_week(), "endless title")
	g.queue_free()
	await process_frame


## Saturday served: the week is won once, the save turns endless, the next service is 7, and the
## grade sheet still offers the shop and NEXT SERVICE under the victory card.
func test_saturday_win_goes_endless() -> void:
	var st: Node = root.get_node("Settings")
	var won_before: int = int(st.get_value("weeks_won"))
	var g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.level = 6
	g.mode = "week"
	g.week_grades = ["A", "B", "A+", "C", "B"]
	g._new_service()
	g.k.served = g.k.total
	g.k.done = true
	g._service_done()
	await process_frame
	check(g.mode == "endless" and g.level == 7 and g.week_grades.size() == 6, "Saturday win: endless from service 7, six grades")
	check(int(st.get_value("weeks_won")) == won_before + 1, "weeks served counted once")
	check(g.find_child("Victory", true, false) != null and g.find_child("KeepCooking", true, false) != null and g.find_child("NextService", true, false) != null, "victory card over the grade sheet")
	var saved: Dictionary = root.get_node("Save").read()
	check(saved.get("mode", "") == "endless" and int(saved.get("level", 0)) == 7 and (saved.get("week", []) as Array).size() == 6 and (saved.get("week_walks", []) as Array).size() == 6, "saved as endless service 7 with the week's grades and walks")
	check(g.find_child("WeekGrade", true, false) != null and g.find_child("Stars", true, false) != null, "victory shows the week grade and stars")
	st.set_value("weeks_won", won_before)
	root.get_node("Save").clear()
	g.queue_free()
	await process_frame



## Duff, Dec 1 ("do d and c"): a won week's grade is its six days averaged; stars are 1 for the week,
## +1 no table walked all week (every day known), +1 week grade A or better. Display only.
func test_week_grade_and_stars() -> void:
	var G = load("res://scripts/game.gd")
	check(G.week_grade(["A+", "A+", "A+", "A+", "A+", "A+"]) == "A+" and G.week_grade(["A", "A", "A", "B", "A", "A+"]) == "A", "A weeks")
	check(G.week_grade(["C", "C", "B", "C", "D", "C"]) == "C" and G.week_grade(["F", "F", "D", "F", "F", "F"]) == "F", "low weeks")
	check(G.week_grade(["OK", "OK", "A", "B", "A", "A"]) == "A" and G.week_grade(["OK", "OK"]) == "", "unknown legacy days don't count")
	check(G.week_stars(["A", "A", "A", "A", "A", "A"], [0, 0, 0, 0, 0, 0]) == 3, "clean A week: three stars")
	check(G.week_stars(["A", "A", "A", "A", "A", "A"], [0, 0, 1, 0, 0, 0]) == 2, "one walk loses the walk star")
	check(G.week_stars(["C", "B", "C", "C", "B", "C"], [0, 0, 0, 0, 0, 0]) == 2, "no walks, C week: two stars")
	check(G.week_stars(["C", "D", "C", "C", "B", "C"], [1, 0, 0, 2, 0, 0]) == 1, "walks and a C week: one star")
	check(G.week_stars(["A", "A", "A", "A", "A", "A"], [-1, -1, 0, 0, 0, 0]) == 2, "legacy unknown walks can't claim the walk star")
## Dev menu force-twist: from service 4, a pinned EVENT_IDS key replaces the roll.
## Empty / default leaves the natural deal identical. S1 and S3 stay plain; S2 stays mild.
func test_forced_twist_pins_service_4() -> void:
	var forced := Kitchen.new()
	forced.start(4, 1, "prep")
	check(forced.event == "prep", "service 4 force prep is CROSS PREP")
	var marked := 0
	for inc in forced.incoming:
		for it in inc.ticket.items:
			marked += int(it.has("needs"))
	for ticket in forced.tickets:
		for it in ticket.items:
			marked += int(it.has("needs"))
	check(marked > 0, "forced CROSS PREP marks dishes to PREP (%d)" % marked)
	var a := Kitchen.new()
	a.start(4, 17)
	var b := Kitchen.new()
	b.start(4, 17, "")
	check(a.event == b.event and a.to_dict() == b.to_dict(), "empty force keeps the natural roll and deal")
	var s1 := Kitchen.new()
	s1.start(1, 5, "prep")
	check(s1.event == "", "force does not add a twist to service 1")
	var s3 := Kitchen.new()
	s3.start(3, 5, "heat")
	check(s3.event == "", "force does not add a twist to service 3")
	var s2 := Kitchen.new()
	s2.start(2, 5, "prep")
	check(s2.event in Kitchen.MILD_EVENTS, "service 2 stays mild when a late twist is forced")
	for ev in Kitchen.EVENT_IDS:
		var k := Kitchen.new()
		k.start(4, 3, ev)
		check(k.event == ev, "service 4 can force %s" % ev)


## Dec 1 (Duff): one believable ingredient per dish, prepped at another station; cake takes none.
func test_prep_pairings_per_dish() -> void:
	var want := {"BURGER": [3, "BLUE CHEESE"], "STEAK": [3, "GARLIC BUTTER"], "PASTA": [3, "PARMESAN"], "SALAD": [0, "STEAK STRIPS"]}
	for dish in want:
		check(Kitchen.PREP_FOR.get(dish, []) == want[dish], "%s takes %s at %s" % [dish, want[dish][1], Kitchen.STATIONS[want[dish][0]]])
	for dish in Kitchen.DISHES:
		var p: int = Kitchen.prep_station(dish)
		check(p == -1 or (p != Kitchen.DISHES[dish].st and p < Kitchen.PASS_IX), "%s is prepped at another station" % dish)
	check(Kitchen.prep_station("CAKE") == -1 and not Kitchen.PREP_FOR.has("CAKE"), "cake needs nothing")
	check(Kitchen.PREP_FOR.keys().filter(func(d): return "STEAK" in Kitchen.PREP_FOR[d][1]) == ["SALAD"], "only the salad takes steak")


## Same rule: every prep_every-th dish, except a cake, which skips its turn (Duff, Dec 1: "cake skips").
## Forced CROSS PREP, services 4-6, 120 seeds: exactly the non-cake prep slots are marked, never a cake.
func test_prep_frequency_kept() -> void:
	var marked := 0
	var slots := 0
	var cakes := 0
	for n in [4, 5, 6]:
		for s in range(1, 121):
			var k := Kitchen.new()
			k.start(n, s, "prep")
			var i := 0
			for tk in k.tickets + k.incoming.map(func(inc): return inc.ticket):   # arrival order: the rail first
				for it in tk.items:
					i += 1
					var slot: bool = i % k.prep_every == 1
					slots += int(slot and it.dish != "CAKE")
					marked += int(it.has("needs"))
					cakes += int(it.dish == "CAKE" and it.has("needs"))
					check(it.has("needs") == (slot and it.dish != "CAKE"), "marked exactly on a non-cake prep turn")
					if it.has("needs"):
						check(int(it.needs) == Kitchen.prep_station(it.dish), "marked at its own pairing")
	check(cakes == 0 and marked == slots and marked > 1000, "%d marked = %d non-cake prep turns, no cake" % [marked, slots])


## A service saved under the per-station pairings loads with each dish's own pairing; cake's is dropped.
func test_legacy_prep_save_normalises() -> void:
	var k := Kitchen.new()
	k.start(4, 9)
	var d: Dictionary = k.to_dict()
	d.tickets = [{"id": 801, "table": 3, "time": 7, "t0": 10, "big": false, "items": [
		{"dish": "CAKE", "state": "wait", "needs": 0}, {"dish": "STEAK", "state": "wait", "needs": 2}]},
		{"id": 802, "table": 4, "time": 6, "t0": 6, "big": false, "items": [{"dish": "SALAD", "state": "wait", "prepped": true}]}]
	var back := Kitchen.new()
	check(back.from_dict(d), "legacy service loads")
	var t: Dictionary = back.ticket(801)
	check(not t.items[0].has("needs") and int(t.items[1].needs) == 3 and int(t.time) == 7 and int(t.t0) == 10, "cake freed, steak's prep stays at COLD (garlic butter), clocks kept")
	check(back.ticket(802).items[0].get("prepped", false), "a prepped dish stays prepped")
	check(Kitchen.prep_name(t.items[1]) == "GARLIC BUTTER", "steak's ingredient named")



## Fresh-eyes PR #60: a cake already prepped under the old rules loads as a plain cake, and its card,
## the hint and All Orders draw without an error.
func test_legacy_prepped_cake_is_plain() -> void:
	var k := Kitchen.new()
	k.start(4, 9)
	var d: Dictionary = k.to_dict()
	d.tickets = [{"id": 811, "table": 3, "time": 7, "t0": 8, "big": false, "items": [{"dish": "CAKE", "state": "wait", "prepped": true}]}]
	var back := Kitchen.new()
	check(back.from_dict(d) and not back.ticket(811).items[0].has("prepped") and not back.ticket(811).items[0].has("needs"), "legacy prepped cake loads plain")
	var g = load("res://scenes/game.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.k.tickets = [{"id": 812, "table": 4, "time": 7, "t0": 8, "big": false, "items": [{"dish": "CAKE", "state": "wait", "prepped": true}]}]
	var lines: Array = g.ticket_accessibility_layout(g.ticket_rect(0), g.k.tickets[0])
	var rows: Array = lines.filter(func(l): return l.kind in ["dish", "state"]).map(func(l): return l.text)
	check(rows.size() == 2 and rows[0] == "CAKE 2T" and rows[1] == "COLD" and g.cross_prep_cue() == "", "a stray prepped cake draws as a plain cake, no hint: " + str(rows))
	g.queue_free()
	await process_frame


## Foxboard library R5 (Dec 20, 2026): every model in assets/lib/ASSETS.lock is placed once in the
## LIBRARY PROPS scene, loads in the engine, and its live triangle count matches the library's
## gameplay-LOD figure; the shelf stays under size_budget.json and nothing sinks below the floor.
func test_lib_props_placed() -> void:
	var lock: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/lib/ASSETS.lock"))
	var budget: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://size_budget.json"))
	check(lock.get("commit", "") == "9081cca15dba5ee14fc73d29cdea3e358eb0a62e", "lock pinned to Foxboard main 9081cca")
	var LibProps: GDScript = load("res://scripts/lib_props.gd")
	var placed := {}
	for p in LibProps.PLACED:
		placed[p.id] = int(placed.get(p.id, 0)) + 1
	var models := 0
	for id in lock.assets:
		if int(lock.assets[id].tris_play) == 0:
			continue   # the shared texture rides along as a dep
		models += 1
		check(int(placed.get(id, 0)) == 1, "%s placed exactly once" % id)
	check(models >= 15 and placed.size() == models, "%d models in the lock, %d placed" % [models, placed.size()])
	var scene: Node3D = (load("res://scenes/lib_props.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	await process_frame
	var total := 0
	for p in LibProps.PLACED:
		var node: Node3D = scene.get_node_or_null("Props/" + String(p.id).replace(".", "_"))
		check(node != null, "%s is in the scene tree" % p.id)
		if node == null or not lock.assets.has(p.id):
			continue
		var tris: int = LibProps.triangles(node)
		total += tris
		check(tris == int(lock.assets[p.id].tris_play), "%s draws %d tris, library says %d" % [p.id, tris, int(lock.assets[p.id].tris_play)])
		check(LibProps.world_box(node).position.y >= -0.001, "%s sits on or above the floor" % p.id)
	check(total > 0 and total <= int(budget.tris_play_total), "shelf %d tris within budget %d" % [total, int(budget.tris_play_total)])
	scene.queue_free()
	await process_frame


## Vig, build 179: the opening card said Friday, but a new night starts the week on Monday.
func test_intro_day_is_the_first_day() -> void:
	var intro = load("res://scripts/intro.gd")
	var first_day: String = load("res://scripts/game.gd").DAYS[0]
	check(String(intro.CARDS[0]).to_upper().begins_with(first_day + "."), "the intro opens on %s ('%s')" % [first_day, String(intro.CARDS[0]).get_slice("\n", 0)])
	for c in intro.CARDS:
		for day in load("res://scripts/game.gd").DAYS:
			check(day == first_day or not String(c).to_upper().contains(day), "no intro card names %s" % day)


## Vig, build 179: quit and CONTINUE lost the turn's UNDO. The real screen, saved and loaded again.
func test_undo_survives_continue() -> void:
	var save: Node = root.get_node("Save")
	save.path = "user://test_undo.json"
	save.clear()
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.sel = 0
	var at: int = game.k.crew[0].at
	var ap: int = game.k.crew[0].ap
	game.tap(game.station_rect(at + 1).get_center())
	check(game.k.crew[0].at == at + 1 and game.undo_btn.visible, "a walk can be taken back before quitting")
	game = await _quit_and_continue(game)
	check(game.k.crew[0].at == at + 1 and game.k.crew[0].ap < ap, "CONTINUE keeps the walk")
	check(game.undo_btn.visible, "UNDO is still there after CONTINUE")
	game.undo()
	check(game.k.crew[0].at == at and game.k.crew[0].ap == ap, "and it takes the walk back (at %d, %d moves)" % [game.k.crew[0].at, game.k.crew[0].ap])
	# Once a turn stays once a turn: quitting doesn't hand out a second one.
	game = await _quit_and_continue(game)
	game.sel = 0
	game.tap(game.station_rect(at + 1).get_center())
	check(game.k.crew[0].at == at + 1 and not game.undo_btn.visible, "a used UNDO stays used after CONTINUE")
	# END TURN is final, before and after a reload; the new turn gets its own UNDO.
	game.end_turn()
	game = await _quit_and_continue(game)
	check(not game.undo_btn.visible, "nothing to take back at the start of a turn")
	game.sel = 0
	var here: int = game.k.crew[0].at
	game.tap(game.station_rect(here - 1).get_center())
	check(game.k.crew[0].at == here - 1 and game.undo_btn.visible, "the next turn's UNDO works")
	# Saves without the new keys, or with junk in them, load with no UNDO and lose nothing else.
	for junk in [null, {}, "x", {"k": {}}, {"k": 3}]:
		game.checkpoint()
		var d: Dictionary = save.read()
		d.erase("undo")   # a v11 save with the key torn out
		if junk != null:
			d["undo"] = junk
		save.write(d)
		game = await _quit_and_continue(game, false)
		check(game.k.crew[0].at == here - 1 and not game.undo_btn.visible, "a save with undo=%s still loads" % [junk])
	# A move from another turn is never offered.
	var old: Dictionary = game._snap()
	game.end_turn()
	game.checkpoint()
	var stale: Dictionary = save.read()
	stale["undo"] = old
	save.write(stale)
	game = await _quit_and_continue(game, false)
	check(not game.undo_btn.visible, "last turn's move can't be taken back")
	game.queue_free()
	await process_frame
	save.clear()
	save.path = "user://run.json"


## Codex review of #73: a damaged save never hands back a move. Each case is one field gone wrong in a real save.
func test_undo_fails_closed_on_a_damaged_save() -> void:
	var save: Node = root.get_node("Save")
	save.path = "user://test_undo_bad.json"
	save.clear()
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.sel = 0
	var to: int = game.k.crew[0].at + 1
	game.tap(game.station_rect(to).get_center())
	game.checkpoint()
	var good: Dictionary = save.read()
	check(good.undo.k is Dictionary and good.undo_used == false, "the save holds the move and says it's unspent")
	var tid: int = int(good.kitchen.tickets[0].id)
	var bad := {
		"sel past the crew": func(d): d.undo.sel = 9,
		"sel below zero": func(d): d.undo.sel = -1,
		"sel a word": func(d): d.undo.sel = "0",
		"sel a fraction": func(d): d.undo.sel = 0.5,
		"sel gone": func(d): d.undo.erase("sel"),
		"a ticket that isn't there": func(d): d.undo.pick_tid = 4242,
		"a dish past the ticket": func(d): d.undo.pick_tid = tid; d.undo.pick_ix = 99,
		"a dish on no ticket": func(d): d.undo.pick_tid = 0; d.undo.pick_ix = 0,
		"pick_tid a list": func(d): d.undo.pick_tid = [],
		"guide ticket gone wrong": func(d): d.undo.guide_pick_tid = {},
		"guide dish past the ticket": func(d): d.undo.guide_pick_tid = tid; d.undo.guide_pick_ix = 99,
		"crew a number": func(d): d.undo.k.crew = 3,
		"a cook with no station": func(d): d.undo.k.crew[0].erase("at"),
		"a cook off the line": func(d): d.undo.k.crew[0].at = 40,
		"a cook short": func(d): d.undo.k.crew.pop_back(),
		"another cook's name": func(d): d.undo.k.crew[0].name = "NOBODY",
		"tickets a word": func(d): d.undo.k.tickets = "none",
		"a ticket with no dishes": func(d): d.undo.k.tickets[0].erase("items"),
		"pans short": func(d): d.undo.k.pans.pop_back(),
		"a pan half there": func(d): d.undo.k.pans[0] = {"tid": 1},
		"perks a number": func(d): d.undo.k.crew[0].perks = 7,
		"a perk nobody sells": func(d): d.undo.k.crew[0].perks = ["flying"],
		"a dish off the menu": func(d): d.undo.k.tickets[0].items[0].dish = "SUSHI",
		"a dish in no known state": func(d): d.undo.k.tickets[0].items[0].state = "eaten",
		"prep at no station": func(d): d.undo.k.tickets[0].items[0].needs = 40,
		"a pan cooking nothing known": func(d): d.undo.k.pans[0] = {"tid": 1, "dish": "SUSHI", "left": 1, "sat": 0},
		"an unknown plate on the pass": func(d): d.undo.k.window = [{"tid": 1, "dish": "SUSHI"}],
		"an unknown plate in hand": func(d): d.undo.k.crew[0].hand = {"tid": 1, "dish": "SUSHI"},
		"a twist that isn't one": func(d): d.undo.k.event = "flood",
		"spent, a word": func(d): d.undo_used = "no",
		"spent, a number": func(d): d.undo_used = 0,
		"spent, null": func(d): d.undo_used = null,
		"spent": func(d): d.undo_used = true,
	}
	for what in bad:
		var d: Dictionary = good.duplicate(true)
		bad[what].call(d)
		save.write(d)
		game = await _quit_and_continue(game, false)
		check(game.k.crew[0].at == to and not game.undo_btn.visible, "no UNDO, and the service still loads: %s" % what)
		game.undo()
		check(game.k.crew[0].at == to, "undo() does nothing: %s" % what)
		if str(what).begins_with("spent"):   # can't tell, or spent: none for the rest of this turn
			game.sel = 0
			game.tap(game.station_rect(to - 1).get_center())
			check(game.k.crew[0].at == to - 1 and not game.undo_btn.visible, "and the next walk gets none: %s" % what)
	save.write(good)
	game = await _quit_and_continue(game, false)
	check(game.undo_btn.visible, "the undamaged save still offers it")
	game.queue_free()
	await process_frame
	save.clear()
	save.path = "user://run.json"


## The check must never turn away a real save: every minute of 90 bot services, every twist, through JSON.
func test_saved_ok_accepts_every_real_service() -> void:
	var minutes := 0
	var refused := 0
	for n in range(1, 10):
		for sd in 10:
			var k := Kitchen.new()
			k.hires = sd % 2
			k.batch = 1 + sd % 2
			k.start(n, sd + 31)
			var guard := 0
			while not k.done and guard < 80:
				k.bot_turn()
				minutes += 1
				if not Kitchen.saved_ok(JSON.parse_string(JSON.stringify(k.to_dict()))) or not Kitchen.saved_ok(k.to_dict()):
					refused += 1
				k.end_turn()
				guard += 1
	check(minutes > 900 and refused == 0, "%d of %d real minutes refused" % [refused, minutes])


## A version 10 save (no undo keys) picks its service back up with nothing to take back, and the next move is free to undo.
func test_v11_undo_migration() -> void:
	var sv = load("res://scripts/save_game.gd").new()
	var old: Dictionary = sv._migrate({"_version": 10, "level": 2, "cash": 5, "mode": "week", "week": ["A"], "week_walks": [0]})
	check(int(old._version) == 11 and old.get("undo") == {} and old.get("undo_used") == false and old.week == ["A"] and int(old.cash) == 5, "v10 -> v11 adds an empty, unspent undo")
	sv.free()
	var save: Node = root.get_node("Save")
	save.path = "user://test_undo_v10.json"
	save.clear()
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.sel = 0
	var to: int = game.k.crew[0].at + 1
	game.tap(game.station_rect(to).get_center())
	game.checkpoint()
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(save.path))
	raw.erase("undo")
	raw.erase("undo_used")
	raw["_version"] = 10
	var f := FileAccess.open(save.path, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	game = await _quit_and_continue(game, false)
	check(game.k.crew[0].at == to and not game.undo_btn.visible, "a real v10 file loads, both keys absent, nothing to take back")
	game.sel = 0
	game.tap(game.station_rect(to - 1).get_center())
	check(game.undo_btn.visible, "and the next walk can be taken back")
	game.queue_free()
	await process_frame
	save.clear()
	save.path = "user://run.json"


## Vig, build 181: closing the browser tab without PAUSE lost the last walk, or the last minute. Every move saves
## at once now, so this drops the screen cold after each one: no pause, no quit, no focus change.
func test_every_move_is_saved_at_once() -> void:
	var save: Node = root.get_node("Save")
	save.path = "user://test_cold_close.json"
	save.clear()
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.k.guided_opening = false
	game.sel = 0
	var at: int = game.k.crew[0].at
	game.tap(game.station_rect(at + 1).get_center())
	game = await _quit_and_continue(game, false)
	check(game.k.crew[0].at == at + 1 and game.undo_btn.visible, "a walk is kept, with its UNDO")
	game.undo()
	game = await _quit_and_continue(game, false)
	check(game.k.crew[0].at == at and not game.undo_btn.visible and game._undo_used, "an UNDO is kept, and stays spent")
	game.sel = 0
	var what: String = game.k.action_here(0)
	game.act()
	check(what == "FIRE" and not game.k.pans[at].is_empty(), "a pan goes on (%s)" % what)
	game = await _quit_and_continue(game, false)
	check(not game.k.pans[at].is_empty() and int(game.k.pans[at].by) == 0, "a fired pan is kept")
	var clocks: Array = game.k.tickets.map(func(t): return t.time)
	game.end_turn()
	var after: Array = game.k.tickets.map(func(t): return t.time)
	game = await _quit_and_continue(game, false)
	check(game.k.turn == 1 and game.k.tickets.map(func(t): return t.time) == after and after != clocks, "an ended minute is kept: %s, clocks %s" % [game.k.clock(), after])
	check(not game.undo_btn.visible, "and the ended turn can't be taken back")
	game.over = true
	save.clear()
	game._after_move()
	check(not save.exists(), "a redraw alone never writes a save (GAME OVER stays cleared)")
	game.queue_free()
	await process_frame
	save.clear()
	save.path = "user://run.json"


## A stand-in for the browser's own storage, which keeps a save the moment it's handed over.
class FakeStorage:
	var kept := {}
	var full := false    # no room: a write is refused, a removal still works
	var stuck := false   # and a removal is refused too
	func put(key: String, text: String) -> bool:
		if full:
			return false
		kept[key] = text
		return true
	func drop(key: String) -> void:
		if not stuck:
			kept.erase(key)
	func fetch(key: String) -> String:
		return kept.get(key, "")


## Vig, build 182: a browser writes user:// a moment late, so a tab closed right after FIRE went back a move.
## The save goes to the browser's own storage too, and the newest one wins.
func test_browser_save_wins_when_the_file_is_late() -> void:
	var sv = load("res://scripts/save_game.gd").new()
	sv.path = "user://test_mirror.json"
	var store := FakeStorage.new()
	sv.browser_put = store.put
	sv.browser_get = store.fetch
	sv.clear()
	check(not sv.exists() and sv.read().is_empty(), "nothing saved yet")
	check(sv.write({"level": 1, "score": 1}), "first save")
	var late := FileAccess.get_file_as_string(sv.path)   # what the tab's disk still holds after a cold close
	check(sv.write({"level": 1, "score": 2}), "second save")
	_put_text(sv.path, late)
	check(int(sv.read().score) == 2, "the browser's newer save wins over a late file")
	# Storage blocked (private mode) or full: the file is newer, and it wins.
	store.full = true
	check(sv.write({"level": 1, "score": 3}), "blocked storage still saves to the file")
	check(int(sv.read().score) == 3, "and the newer file wins")
	store.full = false
	# GAME OVER clears it. A late file must not bring the lost night back.
	var lost := FileAccess.get_file_as_string(sv.path)
	sv.clear()
	_put_text(sv.path, lost)
	check(not sv.exists() and sv.read().is_empty(), "a cleared night stays cleared")
	check(sv.write({"level": 1, "score": 4}) and sv.exists() and int(sv.read().score) == 4, "the next night saves over it")
	# A new page load starts with no memory of the count.
	var again = load("res://scripts/save_game.gd").new()
	again.path = sv.path
	again.browser_put = store.put
	again.browser_get = store.fetch
	check(again.write({"level": 1, "score": 5}) and int(again.read().score) == 5, "a fresh page's first save is still the newest")
	store.kept[store.kept.keys()[0]] = "{broken"
	check(int(again.read().score) == 5, "junk in the browser's storage falls back to the file")
	again.clear()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(sv.path))
	sv.free()
	again.free()


## One browser tab: its own Save and its own file, on the storage both tabs share.
func _tab(store: FakeStorage, file: String) -> Node:
	var sv = load("res://scripts/save_game.gd").new()
	sv.path = "user://%s/run.json" % file
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://" + file))
	sv.browser_put = store.put
	sv.browser_get = store.fetch
	sv.browser_drop = store.drop
	return sv


func _drop_tab(sv: Node) -> void:
	for p in [sv.path, sv.path + ".tmp"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	sv.free()


## Codex/Vig, build 183: GAME OVER cleared the file, but a browser that refused the "cleared" marker still held the
## lost night, and CONTINUE came back.
func test_clear_sticks_when_the_browser_refuses() -> void:
	for stuck in [false, true]:
		var store := FakeStorage.new()
		var sv := _tab(store, "tab_a")
		check(sv.write({"level": 1, "score": 7}), "a night is saved")
		store.full = true
		store.stuck = stuck
		check(sv.clear(), "a refused marker: the night is still cleared, and clear() says so (stuck %s)" % stuck)
		check(not sv.exists() and sv.read().is_empty(), "no CONTINUE (stuck %s)" % stuck)
		var again := _tab(store, "tab_a")   # a new page on the same storage
		check(not again.exists() and again.read().is_empty(), "and none after a reload (stuck %s)" % stuck)
		again.free()
		_drop_tab(sv)


## Codex, build 184: an erase that nothing would take had already thrown the file away, and only this page knew.
## Now the night stays whole until something durable says it's gone, and a refusal is a refusal on every page.
func test_a_refused_clear_keeps_the_night() -> void:
	for stuck in [false, true]:
		var store := FakeStorage.new()
		var sv := _tab(store, "tab_a")
		check(sv.write({"level": 1, "score": 8}), "a night is saved")
		var file := FileAccess.get_file_as_string(sv.path)
		store.full = true
		store.stuck = stuck
		var tmp := ProjectSettings.globalize_path(sv.path + ".tmp")
		DirAccess.make_dir_absolute(tmp)   # and the file can't be replaced either
		check(not sv.clear() and not sv.stale, "nothing would take the erase: clear() says so (stuck %s)" % stuck)
		check(FileAccess.get_file_as_string(sv.path) == file, "the last good file is untouched (stuck %s)" % stuck)
		check(sv.exists() and int(sv.read().get("score", -1)) == 8, "the night is still there on this page (stuck %s)" % stuck)
		var fresh := _tab(store, "tab_a")
		check(fresh.exists() and int(fresh.read().get("score", -1)) == 8, "and on a new one (stuck %s)" % stuck)
		fresh.free()
		DirAccess.remove_absolute(tmp)
		check(sv.clear(), "once there's room it goes (stuck %s)" % stuck)
		fresh = _tab(store, "tab_a")
		check(not sv.exists() and not fresh.exists() and fresh.read().is_empty(), "everywhere (stuck %s)" % stuck)
		fresh.free()
		_drop_tab(sv)


## Vig, build 186: a tab closed at GAME OVER left the disk's file a save behind the browser's marker, and it stayed
## behind. If the browser's storage went away later, that file would have brought the lost night back.
func test_a_new_page_brings_the_file_up_to_date() -> void:
	for lost in [true, false]:
		var store := FakeStorage.new()
		var sv := _tab(store, "tab_a")
		sv.write({"level": 1, "score": 1})
		sv.write({"level": 1, "score": 2})
		var late := FileAccess.get_file_as_string(sv.path)
		if lost:
			sv.clear()
		else:
			sv.write({"level": 1, "score": 3})
		_put_text(sv.path, late)   # the tab closed before the last file reached the disk
		var page := _tab(store, "tab_a")
		page.settle()   # what the next page does as it opens, before anything is tapped
		store.kept.clear()   # later, the browser's storage is wiped
		var after := _tab(store, "tab_a")
		if lost:
			check(not after.exists() and after.read().is_empty(), "the lost night stays lost on the file alone")
		else:
			check(int(after.read().get("score", -1)) == 3, "the last move is kept on the file alone")
		for x in [page, after]:
			x.free()
		_drop_tab(sv)
	# It only ever copies the newest: a file ahead of the browser, or a damaged browser copy, changes nothing.
	var store := FakeStorage.new()
	var sv := _tab(store, "tab_a")
	sv.write({"level": 1, "score": 1})
	store.full = true
	sv.write({"level": 1, "score": 2})
	var ahead := FileAccess.get_file_as_string(sv.path)
	sv.settle()
	check(FileAccess.get_file_as_string(sv.path) == ahead, "a file ahead of the browser is left alone")
	store.kept[store.kept.keys()[0]] = "{broken"
	sv.settle()
	check(FileAccess.get_file_as_string(sv.path) == ahead, "and a damaged browser copy never replaces it")
	store.kept.clear()
	sv.settle()
	check(FileAccess.get_file_as_string(sv.path) == ahead, "nor does an empty one")
	_drop_tab(sv)


## A Save whose last step, putting the new file in the old one's place, can be made to fail.
class StuckFile extends "res://scripts/save_game.gd":
	var refuse := false
	var old_there := true   # was the old file still in place each time a new one was about to replace it?
	func _rename(from: String, to: String) -> Error:
		if not FileAccess.file_exists(path):
			old_there = false
		return FAILED if refuse else super(from, to)


## Codex, build 185: the old file was deleted before the new one took its place, so a failure in between lost both.
func test_a_failed_replace_keeps_the_old_file() -> void:
	var sv := StuckFile.new()
	sv.path = "user://test_replace.json"
	sv.clear()
	check(sv.write({"level": 1, "score": 1}), "a first save")
	sv.old_there = true
	check(sv.write({"level": 1, "score": 2}) and sv.old_there, "the old file is there right up to the moment the new one replaces it")
	sv.refuse = true
	check(not sv.write({"level": 1, "score": 3}), "a replace that fails says so")
	check(FileAccess.file_exists(sv.path) and int(sv.read().get("score", -1)) == 2, "and the last good save is still there")
	check(not FileAccess.file_exists(sv.path + ".tmp"), "with nothing half-done beside it")
	sv.refuse = false
	check(sv.write({"level": 1, "score": 4}) and int(sv.read().score) == 4, "and it recovers")
	sv.clear()
	sv.free()


## Codex, build 185: the browser holds the only up-to-date night, and nothing will take the erase. Its save used to be
## taken out to make room, and couldn't always be put back.
func test_a_refused_clear_never_drops_the_only_copy() -> void:
	for has_old_file in [false, true]:
		var store := FakeStorage.new()
		var sv := StuckFile.new()
		sv.path = "user://test_only_copy.json"
		sv.browser_put = store.put
		sv.browser_get = store.fetch
		sv.browser_drop = store.drop
		check(sv.write({"level": 1, "score": 1}), "a first move")
		sv.refuse = true
		check(sv.write({"level": 1, "score": 2}), "the browser alone has the next one")
		if not has_old_file:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(sv.path))
		var newest: String = store.kept.values()[0]
		store.full = true   # no room for the marker; taking the save out would work, and putting it back wouldn't
		check(not sv.clear(), "the erase is refused (old file %s)" % has_old_file)
		check(store.kept.values() == [newest], "the browser's copy was never touched (old file %s)" % has_old_file)
		var fresh := StuckFile.new()
		fresh.path = sv.path
		fresh.browser_put = store.put
		fresh.browser_get = store.fetch
		fresh.browser_drop = store.drop
		check(fresh.exists() and int(fresh.read().get("score", -1)) == 2, "a new page still has the newest move (old file %s)" % has_old_file)
		check(fresh.clear() and not fresh.exists() and store.kept.is_empty(), "once the file can take it, the night goes, and the browser's copy with it")
		fresh.free()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(sv.path))
		sv.free()


## Codex, build 184: saves the browser refused still moved this tab's count on, past the other tab's newer save.
func test_refused_saves_dont_hide_another_tab() -> void:
	var store := FakeStorage.new()
	var a := _tab(store, "tab_a")
	var b := _tab(store, "tab_b")
	a.write({"level": 1, "score": 1})
	b.read()
	store.full = true
	for i in 6:
		check(a.write({"level": 1, "score": 2 + i}) and not a.stale, "the browser is full for a while: A saves to its file")
	var again := _tab(store, "tab_a")
	check(int(again.read().score) == 7, "a reload finds A's file, newer than the browser's copy")
	again.free()
	store.full = false
	check(b.write({"level": 1, "score": 30}), "B gets the next save in")
	check(not a.write({"level": 1, "score": 9}) and a.stale, "A sees B's save, however many of its own were refused")
	check(not a.clear() and a.stale and int(b.read().score) == 30, "and can't erase it")
	again = _tab(store, "tab_a")
	check(int(again.read().score) == 30, "a reload of A picks B's night, not its own higher count")
	again.free()
	check(int(a.read().score) == 30 and a.write({"level": 1, "score": 31}) and not a.stale, "CONTINUE in A recovers: it takes up B's night and saves")
	check(not b.write({"level": 1, "score": 32}) and b.stale and int(b.read().score) == 31, "and B is the one behind")
	# The same for an erase that only the file took.
	store.full = true
	store.stuck = true
	b.read()
	check(b.clear() and not b.exists(), "B's erase goes in its file")
	store.full = false
	check(int(a.read().score) == 31 and a.write({"level": 1, "score": 40}), "A plays on")
	check(b.exists() and int(b.read().score) == 40, "and B's old marker doesn't hide A's newer night")
	_drop_tab(a)
	_drop_tab(b)


## Vig, build 184: GAME OVER logged "Failed to save IDB file system: undefined". The browser copies files to disk in the
## background, listing them first and reading them a moment later: a file deleted in between fails the whole copy.
## So in a browser the marker replaces the file, and nothing is ever deleted under it.
func test_a_browser_erase_never_deletes_the_file() -> void:
	var store := FakeStorage.new()
	var sv := _tab(store, "tab_a")
	check(sv.write({"level": 1, "score": 5}) and sv.clear() and not sv.exists(), "a night is saved, then lost")
	check(FileAccess.file_exists(sv.path), "the file is still there for the copy to read")
	var left: Variant = JSON.parse_string(FileAccess.get_file_as_string(sv.path)) if FileAccess.file_exists(sv.path) else {}
	check(left is Dictionary and left.get("_cleared") == true and not left.has("score"), "and it says the night is gone")
	store.kept.clear()   # even if the browser's copy is lost
	var fresh := _tab(store, "tab_a")
	check(not fresh.exists() and fresh.read().is_empty() and fresh.write({"level": 1, "score": 6}), "a new page finds no night, and can save the next one")
	fresh.free()
	_drop_tab(sv)


## Two tabs share the browser's storage. The one left behind must not save over the other's newer night, or over
## its erase. Taking the night up again (CONTINUE) is what makes a tab current.
func test_a_stale_tab_never_overwrites_a_newer_save() -> void:
	var store := FakeStorage.new()
	var a := _tab(store, "tab_a")
	var b := _tab(store, "tab_b")
	check(a.write({"level": 1, "score": 1}) and int(b.read().score) == 1, "B opens the night A saved")
	for i in 5:
		check(b.write({"level": 1, "score": 10 + i}), "B plays on")
	check(not a.write({"level": 1, "score": 2}) and a.stale, "A's older night is refused, and A knows why")
	check(int(b.read().score) == 14 and int(a.read().score) == 14, "B's newer night is kept")
	check(b.write({"level": 1, "score": 15}) and not a.clear() and a.stale, "A's GAME OVER can't erase B's newer night")
	check(int(b.read().score) == 15 and b.exists(), "it's still there")
	check(int(a.read().score) == 15 and a.write({"level": 1, "score": 16}) and not a.stale, "CONTINUE in A picks up the newest, and A can save again")
	check(not b.write({"level": 1, "score": 3}) and b.stale, "now B is the one left behind")
	check(int(b.read().score) == 16 and b.clear(), "B takes it up, then loses the night")
	check(not a.write({"level": 1, "score": 17}) and a.stale and not a.exists(), "A can't bring an erased night back")
	# The same number from two tabs at once: the one that isn't in the storage is the stale one.
	a.read()
	b.read()
	check(a.write({"level": 1, "score": 20}) and not b.write({"level": 1, "score": 21}) and int(b.read().score) == 20, "a tie goes to the save that landed")
	_drop_tab(a)
	_drop_tab(b)


## A record that parses isn't always a save. The newest whole one wins, whichever place holds it.
func test_a_damaged_newer_record_loses_to_a_whole_one() -> void:
	var store := FakeStorage.new()
	var sv := _tab(store, "tab_a")
	var k := Kitchen.new()
	k.start(1, 5)
	k.fire(0)
	check(sv.write({"level": 1, "score": 3, "cash": 40, "perks": ["tray"], "kitchen": k.to_dict()}), "a whole night in both places")
	var key: String = store.kept.keys()[0]
	var good: String = store.kept[key]
	var hurt := {
		"nothing but a number": func(d): for x in d.keys(): if x != "_n": d.erase(x),
		"level gone": func(d): d.erase("level"),
		"level zero": func(d): d.level = 0,
		"level as text": func(d): d.level = "one",
		"cash gone": func(d): d.erase("cash"),
		"cash as a list": func(d): d.cash = [],
		"perks as text": func(d): d.perks = "tray",
		"a perk that's a number": func(d): d.perks = [4],
		"cook perks as a list": func(d): d.cook_perks = [],
		"a cook's perks as text": func(d): d.cook_perks = {"DEV": "walk"},
		"week as text": func(d): d.week = "A",
		"version as a list": func(d): d._version = [],
		"version zero": func(d): d._version = 0,
		"cleared as text": func(d): d._cleared = "yes",
		"kitchen as text": func(d): d.kitchen = "open",
		"no crew": func(d): d.kitchen.erase("crew"),
		"a pan that's a number": func(d): d.kitchen.pans[0] = 3,
		"a ticket with no items": func(d): d.kitchen.tickets[0].erase("items"),
		"another service's kitchen": func(d): d.kitchen.service = 4,
	}
	for what in hurt:
		for in_browser in [true, false]:
			var d: Dictionary = JSON.parse_string(good)
			d["_n"] = int(d._n) + 5
			hurt[what].call(d)
			store.kept[key] = JSON.stringify(d) if in_browser else good
			_put_text(sv.path, good if in_browser else JSON.stringify(d))
			var got: Dictionary = sv.read()
			check(int(got.get("cash", -1)) == 40 and got.get("kitchen", {}) is Dictionary and Kitchen.saved_ok(got.get("kitchen")), "%s, newer in %s: the whole save wins" % [what, "the browser" if in_browser else "the file"])
			var next := _tab(store, "tab_a")
			next.read()
			check(next.write({"level": 1, "score": 4}) and int(next.read().score) == 4, "and the next save sticks (%s)" % what)
			next.free()
	# A number that isn't one can't win, or push the count out of range.
	for bad in [-3, 0.5, "9", [], 1e300]:
		var d: Dictionary = JSON.parse_string(good)
		d["_n"] = bad
		d["score"] = 99
		store.kept[key] = JSON.stringify(d)
		_put_text(sv.path, good)
		check(int(sv.read().get("score", -1)) == 3, "a save numbered %s is damaged" % [bad])
	# Only the kitchen is hurt, everywhere: the week, bank and upgrades are kept, and the service starts fresh.
	var half: Dictionary = JSON.parse_string(good)
	half.kitchen.pans[0] = 3
	store.kept[key] = JSON.stringify(half)
	_put_text(sv.path, JSON.stringify(half))
	var week: Dictionary = sv.read()
	check(int(week.get("cash", -1)) == 40 and week.get("perks") == ["tray"] and not week.has("kitchen") and not week.has("undo"), "a hurt kitchen costs the service, not the week")
	# Everything is hurt: the title still says so, and a new night saves over it.
	store.kept[key] = "{broken"
	_put_text(sv.path, "[1, 2]")
	check(sv.exists() and sv.read().is_empty(), "nothing readable: SAVED NIGHT UNREADABLE, not a silent NEW GAME")
	check(sv.write({"level": 1, "score": 6}) and int(sv.read().score) == 6, "and the next night saves over it")
	_drop_tab(sv)


## Old saves have no number and fewer keys. Every version still loads, from the file or the browser, and never as damaged.
func test_old_saves_are_not_called_damaged() -> void:
	var store := FakeStorage.new()
	var sv := _tab(store, "tab_a")
	var k := Kitchen.new()
	k.start(3, 9)
	k.fire(0)
	k.end_turn()
	for v in range(1, 11):
		var d := {"_version": v, "level": 3, "score": 9}
		if v < 2:
			d["lives"] = 2
		if v >= 2:
			var kd: Dictionary = JSON.parse_string(JSON.stringify(k.to_dict()))
			if v < 3:
				kd.erase("window")
			if v < 5:
				kd.erase("all_open")
				kd.pans.pop_back()
				for c in kd.crew:
					c.at = mini(int(c.at), 3)
			if v < 9:
				kd.erase("guided_opening")
				kd.erase("walk_limit")
			d["kitchen"] = kd
		if v >= 4:
			d["cash"] = 73
			d["perks"] = ["temp"]
		if v >= 7:
			d["cook_xp"] = {"DEV": 4}
		if v >= 8:
			d["chef_pressure"] = 1
		if v >= 10:
			d["mode"] = "week"
			d["week"] = ["A", "B"]
			d["week_walks"] = [0, 1]
		_put_text(sv.path, JSON.stringify(d))
		store.kept.clear()
		var got: Dictionary = sv.read()
		check(sv.exists() and int(got.get("level", 0)) == 3 and int(got.get("_version", 0)) == sv.VERSION, "v%d loads" % v)
		check(v < 2 or Kitchen.saved_ok(got.get("kitchen")), "v%d keeps its service" % v)
		check(v < 4 or int(got.get("cash", 0)) == 73, "v%d keeps its bank" % v)
	_drop_tab(sv)


## The player hears which one it is, GAME OVER in a stale tab leaves the newer night alone, and NEW WEEK or RETRY
## there goes to the title instead of dropping them into the other tab's night.
func test_stale_tab_says_so_in_the_game() -> void:
	var save: Node = root.get_node("Save")
	var kept_settings := _loss_settings()   # a lost night eases the house and counts a best night
	var store := FakeStorage.new()
	save.path = "user://test_stale_game.json"
	save.browser_put = store.put
	save.browser_get = store.fetch
	save.browser_drop = store.drop
	save.clear()
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var b := _tab(store, "tab_b")
	b.path = "user://tab_b/test_stale_game.json"   # the storage key is the file's name
	check(not b.read().is_empty() and b.write({"level": 2, "score": 30, "cash": 12}), "another tab plays on")
	game.sel = 0
	game.tap(game.station_rect(1).get_center())
	check(game.note.text.contains("CHANGED IN ANOTHER TAB"), "the status line says why ('%s')" % game.note.text)
	check(int(b.read().score) == 30, "the newer night is untouched")
	game.game_over()
	check(b.exists() and int(b.read().get("score", 0)) == 30, "GAME OVER here doesn't erase it")
	check(_says(game, "ANOTHER TAB"), "and says so on the sheet")
	check(game.next_scene(save.clear()) == "res://scenes/title.tscn" and game.next_scene(true) == "res://scenes/game.tscn", "NEW WEEK and RETRY go to the title")
	game.queue_free()
	await process_frame
	b.clear()
	_drop_tab(b)
	save.browser_put = Callable()
	save.browser_get = Callable()
	save.browser_drop = Callable()
	save.clear()
	_restore_settings(kept_settings)
	save.path = "user://run.json"


## An erase the storage refuses is said out loud, at GAME OVER and on the title, and the night is still offered.
func test_a_refused_erase_is_shown() -> void:
	var save: Node = root.get_node("Save")
	var kept_settings := _loss_settings()   # a lost night eases the house and counts a best night
	var store := FakeStorage.new()
	save.path = "user://test_refused_erase.json"
	save.browser_put = store.put
	save.browser_get = store.fetch
	save.browser_drop = store.drop
	save.clear()
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	store.full = true
	store.stuck = true
	var tmp := ProjectSettings.globalize_path(save.path + ".tmp")
	DirAccess.make_dir_absolute(tmp)
	game.game_over()
	check(_says(game, "NOT ERASED"), "GAME OVER says the night wasn't erased")
	check(game.next_scene(save.clear()) == "res://scenes/title.tscn", "NEW WEEK goes to the title, not back into the lost night")
	game.queue_free()
	await process_frame
	var title = load("res://scenes/title.tscn").instantiate()
	root.add_child(title)
	await process_frame
	title._discard_and_play()
	await process_frame
	check(_says(title, "NOT DISCARDED") and title.find_child("Continue", true, false) != null, "the title says so too, and still offers CONTINUE")
	check(not root.get_node("Loader").busy(), "and doesn't start a game over it")
	DirAccess.remove_absolute(tmp)
	title.queue_free()
	await process_frame
	store.full = false
	save.clear()
	save.browser_put = Callable()
	save.browser_get = Callable()
	save.browser_drop = Callable()
	save.clear()
	_restore_settings(kept_settings)
	save.path = "user://run.json"


func _loss_settings() -> Dictionary:
	var st: Node = root.get_node("Settings")
	var was := {}
	for key in ["house_ease", "best_service", "best_tickets"]:
		was[key] = st.get_value(key)
	return was


func _restore_settings(was: Dictionary) -> void:
	for key in was:
		root.get_node("Settings").set_value(key, was[key])


func _says(under: Node, words: String) -> bool:
	return under.find_children("*", "Label", true, false).any(func(l): return not l.is_queued_for_deletion() and l.is_visible_in_tree() and l.text.to_upper().contains(words))


## A save that can't be written keeps the last good one, and says no.
func test_failed_write_keeps_the_last_save() -> void:
	var sv = load("res://scripts/save_game.gd").new()
	sv.path = "user://test_nowrite.json"
	sv.clear()
	check(sv.write({"score": 1}), "a good save")
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(sv.path + ".tmp"))   # a folder where the temp file goes: the write must fail
	check(not sv.write({"score": 2}), "a failed write says so")
	check(int(sv.read().score) == 1, "and the last good save is still there")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(sv.path + ".tmp"))
	check(sv.write({"score": 3}) and int(sv.read().score) == 3, "and it recovers")
	sv.clear()
	sv.free()


## The player hears about it: the status line says NOT SAVED until a save works again.
func test_not_saved_is_shown() -> void:
	var save: Node = root.get_node("Save")
	save.path = "user://test_notsaved.json"
	save.clear()
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.sel = 0
	DirAccess.make_dir_absolute(ProjectSettings.globalize_path(save.path + ".tmp"))
	game.tap(game.station_rect(1).get_center())
	check(game.k.crew[0].at == 1 and game.note.text.contains("NOT SAVED"), "a failed save shows ('%s')" % game.note.text)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save.path + ".tmp"))
	game.act()
	check(not game.note.text.contains("NOT SAVED") and int(save.read().kitchen.pans[1].tid) > 0, "the next good save clears it ('%s')" % game.note.text)
	game.queue_free()
	await process_frame
	save.clear()
	save.path = "user://run.json"


## The save is written before the sparks and sounds, so nothing the player sees is ahead of it. And CONTINUE keeps
## the cook you had picked (Vig, build 182: MO came back as DEV).
func test_saved_before_feedback_and_picked_cook_kept() -> void:
	var save: Node = root.get_node("Save")
	save.path = "user://test_order.json"
	save.clear()
	var game = load("res://scenes/game.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.sel = 0
	var seen := []
	var spy := func(): seen.append(not (save.read().kitchen.pans[0] as Dictionary).is_empty() and game.fx.is_empty())
	game.saved.connect(spy)
	game.act()
	check(seen.size() > 0 and seen[0] and game.fx.size() > 0, "FIRE was on disk before its sparks (%s, %d fx)" % [seen, game.fx.size()])
	game.tap(game.cook_pos(1))
	check(game.sel == 1, "MO is picked")
	game = await _quit_and_continue(game, false)
	check(game.sel == 1, "a cook picked and not moved yet is kept too (Vig, build 184)")
	game.tap(game.station_rect(Kitchen.PASS_IX).get_center())
	check(game.k.crew[1].at == Kitchen.PASS_IX, "MO walks")
	game = await _quit_and_continue(game, false)
	check(game.sel == 1, "CONTINUE keeps MO picked (sel %d)" % game.sel)
	for junk in [9, -1, "x", 0.5, null, []]:
		var d: Dictionary = save.read()
		d["sel"] = junk
		save.write(d)
		game = await _quit_and_continue(game, false)
		check(game.sel == 0 and game.k.crew[1].at == Kitchen.PASS_IX, "a damaged pick falls back to the first cook: %s" % [junk])
	game.queue_free()
	await process_frame
	save.clear()
	save.path = "user://run.json"


func _put_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _quit_and_continue(game: Node, save_first := true) -> Node:
	if save_first:
		game.checkpoint()
	game.queue_free()
	await process_frame
	var again: Node = load("res://scenes/game.tscn").instantiate()
	root.add_child(again)
	await process_frame
	return again
