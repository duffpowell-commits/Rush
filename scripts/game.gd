extends Control
## Rush: a dinner service played turn by turn. Rules live in scripts/kitchen.gd; this draws them
## and turns taps into moves.
##   Tap a cook to pick them. Tap a station to walk there (1 action per station). Use the big button to FIRE / PLATE / RUN. END TURN = one minute passes.
##   Every ticket out is a point. 3 tables walked in one service = GAME OVER. A service survived =
##   a grade sheet, then the next service (level) = checkpoint (autosave). Pause / focus-out saves
##   the service in progress too (kitchen.to_dict), so CONTINUE picks up the same minute.
## Foundation pieces here: PAUSE button, Android back = pause, auto-pause + save when the app
## goes to the background (call, home button), pause menu (resume / settings / bug / quit),
## GAME OVER -> try again / title, checkpoint autosave + CONTINUE, left-handed layout, low
## graphics, colorblind-safe colours with shape cues, subtitles for sound cues, vibration.

signal saved   # a checkpoint was written (or tried): autoplay and tests listen

const UI = preload("res://scripts/ui.gd")
const SettingsSheet = preload("res://scripts/settings_sheet.gd")
const BugReport = preload("res://scripts/bug_report.gd")
const ControlsLegend = preload("res://scripts/controls_legend.gd")
const Coach = preload("res://scripts/coach.gd")

const Kitchen = preload("res://scripts/kitchen.gd")
## Real art (Forge, style A "flat ink", Nov 25; docs/ART_LOG.md). Code-drawn shapes stay on top
## for every state a player must read (pans, clocks, rings), so art never carries meaning alone.
const MenuArt = preload("res://scripts/menu_art.gd")
const Upgrades = preload("res://scripts/upgrades.gd")
const HowToPlay = preload("res://scripts/how_to_play.gd")
const ART_BG := preload("res://assets/art/bg_line.jpg")
const ART_FOX := preload("res://assets/art/fox_cameo.png")   # the studio logo's fox head (Duff picked it, Nov 26)
const ART_STATIONS := [preload("res://assets/art/station_grill.png"), preload("res://assets/art/station_fryer.png"),
	preload("res://assets/art/station_saute.png"), preload("res://assets/art/station_cold.png"), preload("res://assets/art/station_pass.png")]
const CREW_SHEETS := {"DEV": preload("res://assets/art/crew/dev.png"), "MO": preload("res://assets/art/crew/mo.png"), "JO": preload("res://assets/art/crew/jo.png")}
const ART_COOKS := {"DEV": preload("res://assets/art/cook_dev.png"), "MO": preload("res://assets/art/cook_mo.png")}
const ART_DISHES := {"BURGER": preload("res://assets/art/dish_burger.png"), "STEAK": preload("res://assets/art/dish_steak.png"),
	"FRIES": preload("res://assets/art/dish_fries.png"), "WINGS": preload("res://assets/art/dish_wings.png"),
	"PASTA": preload("res://assets/art/dish_pasta.png"), "SCAMPI": preload("res://assets/art/dish_scampi.png"),
	"SALAD": preload("res://assets/art/dish_salad.png"), "CAKE": preload("res://assets/art/dish_cake.png")}
const LIVES := 3             # tables you can walk in one service

## Live sliders (DEV MENU -> TUNE). Applied when a service starts.
const TUNE := {"ticket_time": [4.0, 16.0], "crew_ap": [1.0, 5.0], "stress_cap": [2.0, 12.0],
	"service_turns": [8.0, 40.0], "first_tickets": [2.0, 14.0], "more_tickets": [0.0, 4.0],
	"rush_stress": [0.0, 3.0], "breaks": [0.0, 3.0], "prep_every": [1.0, 8.0], "fox_cost": [0.0, 3.0], "late_ramp": [0.0, 3.0], "late_big_start": [6.0, 20.0], "challenge_cap": [0.0, 5.0]}
var ticket_time := 9.0
var crew_ap := 3.0
var stress_cap := 6.0
var service_turns := 20.0
var first_tickets := 7.0
var fox_cost := 2.0          # the studio fox cameo (service 3): moves the cook chasing it loses (docs/MASCOT.md)
var prep_every := 3.0        # CROSS PREP twist: every Nth dish needs an ingredient from another station
var breaks := 1.0            # second winds a service: the first cook who'd quit takes five instead
var more_tickets := 1.0
var late_ramp := 1.0
var late_big_start := 7.0
var challenge_cap := 3.0
var rush_stress := 1.0

var level := 1               # service number
var score := 0               # tickets out, whole night
var lives := LIVES
var lives_max := LIVES     # LIVES, +1 with SECOND CHANCE
var chef_pressure := 0       # earned challenge within this saved night
var cash := 0                # tips banked tonight, spent in the SHOP between services
var twist_box: VBoxContainer   # the TONIGHT card while it's up
var perks: Array = []        # upgrades owned tonight (upgrades.gd)
var cook_xp := {}            # productive work banked on completed services
var cook_perks := {}         # cook name -> perk ids earned tonight (8.5 plan #4: level-ups, Duff's pick)
var _undo := {}               # the state before the last move this turn (8.5 plan #4: one UNDO a turn)
var _undo_used := false
var _not_saved := ""         # why the last save failed ("" = it was kept)
var undo_btn: Button
var _lvl_box: VBoxContainer   # the LEVEL UP sheet while it's up
var gone: Array = []         # cooks who walked out tonight: gone for the rest of the night (Duff's pick, Nov 26)
var mode := "week"           # "week": Monday-Saturday, services 1-6; "endless": after Saturday, or a legacy night past it
var week_grades: Array = []  # this week's grades, Monday first (a legacy save's earlier days aren't known)
var week_walks: Array = []   # tables walked each day, Monday first (-1: a legacy day, not known)
const DAYS := ["MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY"]
const WEEK_LEN := 6          # Saturday is service 6: the finale. Same formulas as any service 6.
var levelup := ""            # a cook waiting to pick a perk before the next service ("" = none)
var k: Kitchen
var sel := 0                 # selected cook
var _fresh_turn := false     # END TURN's news is on the status line until the first move of the turn
var _steam_t := 0.0          # time since the last steam redraw
var _flinch := {}            # cook -> msec until their burn flinch ends
var _crew_action := {}       # cook -> [action, animation expiry]
var _settled_station := {}   # visual station reached by each portrait
var _cook_draw := {}         # cook -> where they're drawn: they walk there instead of jumping (8.5 pass)
var _guide_pick_tid := 0
var _guide_pick_ix := -1
var pick_ix := -1            # dish on that ticket the player tapped: FIRE cooks exactly it (-1 = any)
var pick_tid := 0            # ticket the player tapped: FIRE cooks for it first (0 = most urgent)
var paused := false
var over := false
var between := false         # the grade sheet between two services is up
var rng := RandomNumberGenerator.new()

var hud: Label
var pause_btn: Button
var act_btn: Button
var rush_btn: Button
var end_btn: Button
var note: Label
var feedback: Label
var burn_warning: Label
var field: Control
var sheet_box: VBoxContainer
var _settings: Node
var _save: Node


func _ready() -> void:
	_settings = get_node("/root/Settings")
	_save = get_node("/root/Save")
	_settings.changed.connect(_on_setting)
	rng.randomize()
	var d: Dictionary = _save.read()
	if not d.is_empty():
		level = int(d.get("level", 1))
		score = int(d.get("score", 0))
		_night_before = score
		cash = int(d.get("cash", 0))
		chef_pressure = clampi(int(d.get("chef_pressure", 0)), 0, 5)
		perks = (d.get("perks", []) as Array).filter(func(p): return Upgrades.ALL.has(p))
		cook_xp = d.get("cook_xp", {}).duplicate()
		var cp: Variant = d.get("cook_perks", {})
		if cp is Dictionary:
			for nm in cp:
				cook_perks[str(nm)] = (cp[nm] as Array).map(func(x): return str(x)).filter(func(x): return Kitchen.PERKS.has(x))
		levelup = str(d.get("levelup", ""))
		gone = (d.get("gone", []) as Array).map(func(x): return str(x))
		mode = "endless" if str(d.get("mode", "week")) == "endless" else "week"
		week_grades = (d.get("week", []) as Array).map(func(x): return str(x))
		week_walks = (d.get("week_walks", []) as Array).map(func(x): return int(x))
	add_to_group("tunable")
	get_node("/root/DebugMenu").apply_tune(self)
	_new_service()
	# Pick the service in progress back up: same minute, same tickets, same tables walked.
	var mid: Variant = d.get("kitchen", {})
	if mid is Dictionary and not mid.is_empty() and int(mid.get("service", 0)) == level:
		var back := Kitchen.new()
		back.walk_limit = lives_max
		if back.from_dict(mid):
			k = back
			lives = lives_max - k.walked
			score = _night_before + k.served
			_restore_undo(d)
			var picked: Variant = d.get("sel")   # the cook you had picked
			if Kitchen.whole(picked) and picked >= 0 and picked < k.crew.size() and not k.crew[int(picked)].out:
				sel = int(picked)
	_build()
	if levelup != "":   # quit on the grade sheet with a pick owed: it comes first, then the service
		between = true
		next_service()
	checkpoint()
	get_node("/root/Audio").music_layers("music_loop", "music_busy")   # the kitchen gets louder as tickets go red
	_music_heat()


# ---------------------------------------------------------------- state + saving

## score = finished services only; the service in progress rides along in "kitchen" (its own
## served count), so a reload can't count tickets twice.
func state() -> Dictionary:
	var d := {"level": level, "score": _night_before, "cash": cash, "chef_pressure": chef_pressure, "perks": perks.duplicate(),
		"cook_perks": cook_perks.duplicate(true), "cook_xp": cook_xp.duplicate(), "levelup": levelup, "gone": gone.duplicate(),
		"mode": mode, "week": week_grades.duplicate(), "week_walks": week_walks.duplicate()}
	if k != null and not between and not over and not k.done:
		d["kitchen"] = k.to_dict()
		d["undo"] = _undo.duplicate(true)   # this turn's UNDO rides along with it (Vig, build 179)
		d["undo_used"] = _undo_used
		d["sel"] = sel
	return d


## CONTINUE hands back this turn's UNDO, or remembers it was spent. Fails closed (Codex, #73): a damaged
## move isn't offered, and a damaged "spent" counts as spent. A move from another turn is never offered.
func _restore_undo(d: Dictionary) -> void:
	var spent: Variant = d.get("undo_used")
	_undo_used = not spent is bool or spent
	if not _undo_used and _undo_ok(d.get("undo")):
		_undo = d.undo


func _undo_ok(u: Variant) -> bool:
	if not u is Dictionary or not u.has_all(["k", "sel", "pick_tid", "pick_ix", "guide_pick_tid", "guide_pick_ix"]) or not Kitchen.saved_ok(u.k):
		return false
	var was := Kitchen.new()
	if not was.from_dict(u.k) or was.service != k.service or was.turn != k.turn or was.done:
		return false
	if was.crew.map(func(c): return c.name) != k.crew.map(func(c): return c.name):
		return false
	if not Kitchen.whole(u.sel) or u.sel < 0 or u.sel >= was.crew.size():
		return false
	for pair in [["pick_tid", "pick_ix"], ["guide_pick_tid", "guide_pick_ix"]]:   # no pick, or a dish on a ticket that's up
		var tid: Variant = u[pair[0]]
		var ix: Variant = u[pair[1]]
		if not Kitchen.whole(tid) or not Kitchen.whole(ix) or ix < -1:
			return false
		var t := was.ticket(int(tid)) if tid != 0 else {}
		if (tid == 0 and ix != -1) or (tid != 0 and (t.is_empty() or ix >= t.items.size())):
			return false
	return true


func checkpoint() -> void:
	var why := "" if _save.write(state()) else ("CHANGED IN ANOTHER TAB" if _save.stale else "STORAGE FULL OR BLOCKED")
	if why != _not_saved:   # it just broke, or just came good: say so
		_not_saved = why
		if why != "":
			get_node("/root/Subs").cue("[Not saved — this night changed in another tab]" if _save.stale else "[Not saved — storage is full or blocked]")
		_show_news()
	saved.emit()


## The status line: what just happened, and NOT SAVED for as long as saves are failing.
func _show_news() -> void:
	if note != null:
		note.text = " | ".join((["NOT SAVED: " + _not_saved] if _not_saved != "" else []) + k.events)   # a bar between events: they ran together as one sentence


func bug_state() -> String:
	return "service %d turn %d out %d walked %d tickets %d paused %s over %s" % [level, k.turn, score, k.walked, k.tickets.size(), paused, over]


# ---------------------------------------------------------------- layout

func _on_setting(key: String) -> void:
	if key in ["text_size", "high_contrast", "left_handed"]:
		_build()


func _build() -> void:
	_cancel_gesture()
	for c in get_children():
		if not c.is_in_group("sheet"):
			c.queue_free()
	theme = UI.theme()
	field = Control.new()
	field.set_anchors_preset(Control.PRESET_FULL_RECT)
	var f := field
	field.draw.connect(func(): _draw_field(f))
	field.gui_input.connect(_field_input)
	field.resized.connect(_cancel_gesture)
	add_child(field)
	move_child(field, 0)
	hud = UI.label("", 22)
	hud.anchor_right = 1.0
	hud.offset_left = 190      # clear of the PAUSE button on either side
	hud.offset_right = -190
	hud.offset_top = 30
	hud.offset_bottom = 30 + UI.MIN_TOUCH
	hud.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)
	var legend := ControlsLegend.make(["pause"])
	legend.name = "Legend"
	legend.top = 30 + UI.MIN_TOUCH + 12
	add_child(legend)
	# Thumb buttons: PAUSE top corner; the action and END TURN along the bottom, END TURN on the
	# thumb's side.
	var left: bool = _settings.get_value("left_handed")
	pause_btn = UI.button("PAUSE", pause)
	MenuArt.diner_button(pause_btn)
	_corner(pause_btn, left, true, 150)
	undo_btn = UI.button("UNDO", undo)
	MenuArt.diner_button(undo_btn)
	undo_btn.name = "UndoButton"
	_corner(undo_btn, not left, true, 150)
	end_btn = UI.button("END TURN", _end_pressed, 96)
	MenuArt.diner_button(end_btn)
	end_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # the two-line burn warning at big text sizes
	end_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_corner(end_btn, not left, false, 176)
	act_btn = UI.button("FIRE", func(): act(), 96)
	MenuArt.diner_button(act_btn, true)
	act_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # big text sizes wrap onto two lines, not past the edge
	act_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN   # a taller wrapped button grows up, never off the bottom
	_corner(act_btn, left, false, 176)
	# Separate, fixed-position RUSH prevents a double tap on FIRE from rushing the pan.
	rush_btn = UI.button("RUSH", func(): act(true), 96)
	MenuArt.diner_button(rush_btn, true)
	rush_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rush_btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	rush_btn.add_theme_font_size_override("font_size", UI.font_size(18))
	rush_btn.anchor_left = 0.5
	rush_btn.anchor_right = 0.5
	rush_btn.anchor_top = 1.0
	rush_btn.anchor_bottom = 1.0
	rush_btn.offset_left = -62
	rush_btn.offset_right = 62
	rush_btn.offset_top = -40 - rush_height()
	rush_btn.offset_bottom = -40
	add_child(rush_btn)
	note = UI.label("", 15, UI.ACCENT)
	note.anchor_right = 1.0
	note.anchor_top = 1.0
	note.anchor_bottom = 1.0
	note.offset_top = -40 - 96 - 22
	note.offset_bottom = -40 - 96
	note.autowrap_mode = TextServer.AUTOWRAP_OFF
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Blitzo build 154: "TABLE 16 OUT" centred just above RUSH read as the button's label. Give the status
	# line its own dark strip so it reads as news, not a caption.
	var nsb := StyleBoxFlat.new()
	nsb.bg_color = Color(0, 0, 0, 0.72)
	nsb.content_margin_left = 8
	nsb.content_margin_right = 8
	note.add_theme_stylebox_override("normal", nsb)
	note.name = "StatusLine"
	add_child(note)
	feedback = UI.label("", 15, UI.ACCENT)
	feedback.add_theme_font_size_override("font_size", UI.font_size(17))
	feedback.name = "FeedbackStrip"
	feedback.anchor_left = 0.25  # clear of the first ticket’s NEXT WALK tab
	feedback.anchor_right = 1.0
	feedback.anchor_top = 0.0
	feedback.anchor_bottom = 0.0
	feedback.offset_left = 10
	feedback.offset_right = -10
	feedback.offset_top = _rail_y() - 24
	feedback.offset_bottom = _rail_y()
	feedback.autowrap_mode = TextServer.AUTOWRAP_OFF
	feedback.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	feedback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(feedback)
	feedback.add_theme_color_override("font_outline_color", Color.BLACK)
	feedback.add_theme_constant_override("outline_size", 5)
	burn_warning = UI.label("", 18)
	burn_warning.name = "BurnWarning"
	burn_warning.anchor_right = 1.0
	burn_warning.offset_left = 10
	burn_warning.offset_right = -10
	burn_warning.offset_top = station_rect(0).position.y - 28
	burn_warning.offset_bottom = station_rect(0).position.y
	burn_warning.autowrap_mode = TextServer.AUTOWRAP_OFF
	burn_warning.mouse_filter = Control.MOUSE_FILTER_IGNORE
	burn_warning.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var warning_style := StyleBoxFlat.new()
	warning_style.bg_color = Color.BLACK if UI.contrast() else Color("51201c")
	warning_style.set_border_width_all(2)
	warning_style.border_color = UI.ink() if UI.contrast() else UI.key("bad")
	warning_style.set_corner_radius_all(5)
	burn_warning.add_theme_stylebox_override("normal", warning_style)
	burn_warning.add_theme_color_override("font_outline_color", Color.BLACK)
	burn_warning.add_theme_constant_override("outline_size", 6)
	add_child(burn_warning)
	if field.size.x >= 900: # landscape has unused header space between the clock and corner buttons
		feedback.anchor_left = 0.0
		feedback.anchor_right = 0.5
		feedback.offset_left = 190
		feedback.offset_right = -150
		feedback.offset_top = 30
		feedback.offset_bottom = 102
		burn_warning.anchor_left = 0.5
		burn_warning.offset_left = 150
		burn_warning.offset_right = -190
		burn_warning.offset_top = 30
		burn_warning.offset_bottom = 102
	get_node("/root/Subs").compact_y = station_rect(0).position.y - 52
	for sh in get_tree().get_nodes_in_group("sheet"):   # open sheets stay on top of the rebuilt HUD
		if sh.get_parent() == self:
			move_child(sh, -1)
	# First minute: one hint, taught by doing.
	_coach_next()
	_refresh_hud()


## Put a button in a corner. right=true -> right side. top=true -> top.
func _corner(b: Button, right: bool, top: bool, w: int) -> void:
	var h := int(b.custom_minimum_size.y)
	b.anchor_left = 1.0 if right else 0.0
	b.anchor_right = b.anchor_left
	b.anchor_top = 0.0 if top else 1.0
	b.anchor_bottom = b.anchor_top
	var x := -24 - w if right else 24
	var y := 30 if top else -40 - h
	b.offset_left = x
	b.offset_right = x + w
	b.offset_top = y
	b.offset_bottom = y + h
	add_child(b)


func _refresh_hud() -> void:
	if hud == null:
		return
	var god := " GOD" if get_node("/root/DebugMenu").god_mode else ""
	hud.text = "%s%s\n%s" % [k.clock(), god, service_title(k.service)]
	if service_ended():
		for b in [act_btn, rush_btn, end_btn]:
			b.disabled = true
			b.modulate = Color.WHITE
		act_btn.text = "SERVICE ENDED"
		rush_btn.text = "RUSH"
		fit_rush_text()
		end_btn.text = "END TURN"
		fit_button_text(act_btn, Vector2(176, 96), 24)
		fit_button_text(end_btn, Vector2(176, 96), 24)
		undo_btn.visible = false
		if is_instance_valid(feedback):
			feedback.text = ""
		burn_warning.text = ""
		burn_warning.hide()
		for ch in get_children():
			if ch.name.begins_with("Coach_"):
				ch.hide()
				ch.queue_free()
		fx.clear()
		if is_instance_valid(note):
			note.text = " | ".join(k.events)
		return
	end_btn.disabled = false

	if pick_tid != 0 and k.ticket(pick_tid).is_empty():
		pick_tid = 0   # served or walked: back to most urgent
	# The FIRE selection remains waiting-only; tutorial tracks its identity after FIRE.
	if pick_tid == 0 or pick_tid != _guide_pick_tid:
		_guide_pick_tid = pick_tid
		_guide_pick_ix = -1
	if pick_ix >= 0 and pick_tid != 0 and pick_ix < k.ticket(pick_tid).items.size():
		_guide_pick_ix = pick_ix
	if pick_tid == 0 or (pick_ix >= 0 and (pick_ix >= k.ticket(pick_tid).items.size() or k.ticket(pick_tid).items[pick_ix].state != "wait")):
		pick_ix = -1
	_sync_guide_actor()
	if not guide_cue().is_empty() or not cross_prep_cue().is_empty():
		for ch in get_children():
			if ch.name.begins_with("Coach_"):
				ch.hide()
				ch.queue_free() # The explicit checklist owns this band, including after a restored run.
	var a := k.action_here(sel, false)
	_end_armed = false   # any other move or refresh disarms the burn confirm
	end_btn.text = "END TURN"
	var quits := cooks_quitting()
	if not quits.is_empty():   # the worst news first: everyone who walks out if the turn ends now
		end_btn.text = "END TURN\n%s QUIT%s" % [" + ".join(quits), "S" if quits.size() == 1 else ""]
	var brk := cooks_breaking()
	if quits.is_empty() and not brk.is_empty():   # second wind: they'd quit, but sit out a turn instead
		end_btn.text = "END TURN\n%s TAKES 5" % brk[0]
	var burns: Array[String] = []   # every pan that burns, not just the first (8.5 pass)
	for i in k.pans.size():
		var p: Dictionary = k.pans[i]
		if not p.is_empty() and p.left <= 0 and p.sat >= k.burn_limit(p):
			burns.append(Kitchen.STATIONS[i])
	var wide := field.size.x >= 900
	burn_warning.text = ("! BURNS NEXT TURN\n" if wide else "! BURNS NEXT TURN: ") + " + ".join(burns) if not burns.is_empty() else ""
	burn_warning.visible = not burns.is_empty()
	burn_warning.add_theme_color_override("font_color", UI.ink())
	burn_warning.add_theme_font_size_override("font_size", fit_scaled_text(burn_warning.get_theme_font("font"), burn_warning.text, Vector2(burn_warning.size.x - 8, 64 if wide else 22), 28 if wide else 20))
	# The guided checklist and generic coach own the lower band only when no burn is pending.
	for ch in get_children():
		if ch.name.begins_with("Coach_") and guide_cue().is_empty() and cross_prep_cue().is_empty():
			ch.visible = wide or burns.is_empty()
	if not burns.is_empty() and quits.is_empty() and brk.is_empty():
		end_btn.text = "END TURN\n%s BURN%s" % [" + ".join(burns), "S" if burns.size() == 1 else ""]
	if end_btn.text == "END TURN" and not k.done and not between and k.tickets.is_empty() and k.incoming.is_empty():
		end_btn.text = "END TURN\nFINISH SERVICE"   # every table is out: say what the button does now
	if end_btn.text == "END TURN":   # a turn earlier (stress pass): one more worked turn after this one and they quit
		for c in k.crew.size():
			if not k.crew[c].out and stress_after(c) == k.stress_cap - 1:
				end_btn.text = "END TURN\n%s NEAR QUIT" % k.crew[c].name
				break
	act_btn.text = a if a != "" else "TAP A STATION"   # nothing to do here: say how to move
	var waiting_pan := cooking_here(sel)
	if a == "" and not waiting_pan.is_empty():   # build 130: a pan still cooking says when PLATE opens, not "tap a station"
		# Blitzo build 153: a greyed button read like an action. Say it's a wait, and what ends it.
		act_btn.text = "%s: %s UP IN %d\nWAIT: PLATE WHEN UP" % [k.crew[sel].name, waiting_pan.dish, int(waiting_pan.left)]
	if a == "" and not k.crew[sel].out and k.crew[sel].ap <= 0 and not k.has_free_walk(sel):   # say why: this cook is spent till END TURN
		act_btn.text = "%s: %s" % [k.crew[sel].name, "CHASING FOX" if k.crew[sel].get("fox", false) else ("ON BREAK" if k.crew[sel].get("brk", false) else "NO MOVES")]   # short: HUGE text wraps it over the status line
	if a == "" and not k.crew[sel].out and k.crew[sel].ap <= 0 and not k.crew[sel].get("fox", false) and not k.crew[sel].get("brk", false) \
			and k.crew[sel].at == Kitchen.PASS_IX and not k.window.is_empty():
		# Build 130 (Blitzo): "NO MOVES" beside "1 TO RUN" read as a contradiction; build 135: so did
		# "TAP A STATION" from a cook whose only free action is a step. Say who can run it, or when.
		var runner := pass_runner(sel)
		var used_free: bool = k.has_perk(sel, "run") and not (k.crew[sel].get("used", []) as Array).is_empty()
		act_btn.text = "%s: %s\n%s" % [k.crew[sel].name, "FREE RUN USED" if used_free else "NO AP TO RUN", ("%s CAN RUN" % k.crew[runner].name) if runner >= 0 else "RUNS NEXT TURN"]
	if a == "FIRE":   # say which table it cooks for, picked or not
		var fp := k.fire_pick(sel, pick_tid, pick_ix)
		act_btn.text = "FIRE T%d" % fp.t.table
		if pick_ix >= 0 and fp.t.id == pick_tid and fp.item == k.ticket(pick_tid).items[pick_ix]:
			act_btn.text = "FIRE %s" % fp.item.dish   # the tapped dish, by name
		if k.cook_time_by(sel, fp.item.dish) > fp.t.time:   # it can't be up before the table walks: say so first
			act_btn.text += ": TOO LATE"
	elif a == "PREP":   # what it pulls, and for which table
		var pp := k.prep_pick(k.crew[sel].at, pick_tid)
		act_btn.text = "%s\nT%d %s > %s" % [prep_words(pp.item), pp.t.table, pp.item.dish, Kitchen.station_of(pp.item.dish)]

	elif a == "RUN" and k.tray > 1:   # a tray: say how many plates go out on this one action
		var n := mini(k.tray, k.window.size() + (0 if k.crew[sel].hand.is_empty() else 1))
		if n > 1:
			act_btn.text = "RUN %d PLATES" % n
	if (a in ["RUN", "PLATE", "PREP"]) and k.is_free(sel, a):   # the cook's knack: this one costs no move (8.5 plan #4)
		act_btn.text += " (FREE)"
	if a != "":   # whose move this is, on the button (stress pass: taps moved the wrong cook)
		var named := "%s: %s" % [k.crew[sel].name, act_btn.text]
		act_btn.text = named   # fit_button_text shrinks/wraps rather than dropping the actor
	if a != "" and a != "RUSH" and not k.crew[sel].out and not k.crew[sel].acted:
		# The first move of a turn ends this cook's rest: say what it costs before the tap (8.5 pass).
		# PLATE empties the pan here, so its burn never lands on this cook (fresh-eyes PR #27)
		var then := k.run_stress_preview(sel) if a == "RUN" else stress_after(sel, true, k.crew[sel].at if a == "PLATE" else -1)
		if then < 0:
			then = stress_after(sel, true)
		if then >= k.stress_cap:
			act_btn.text += "\n(%s %s)" % [k.crew[sel].name, "TAKES 5" if _wind_for(sel) else "QUITS"]
		elif then > k.crew[sel].stress:
			act_btn.text += "\n+%d STRESS" % (then - k.crew[sel].stress)
		elif k.crew[sel].stress >= k.stress_cap - 3 and stress_after(sel) < k.crew[sel].stress:   # no cost, but a tired cook gives up their rest
			act_btn.text += "\nREST -%d IF IDLE" % k.rest_recovery(sel)
	act_btn.disabled = a == "" or over or between
	var can_rush := k.action_here(sel) == "RUSH" and not over and not between
	rush_btn.disabled = not can_rush
	rush_btn.text = "RUSH"
	if can_rush:
		var projected := stress_after(sel, true) + k.rush_cost()
		rush_btn.text = "RUSH\n" + (("TAKES 5" if _wind_for(sel) else "QUITS!") if projected >= k.stress_cap else ("0 STRESS" if k.rush_cost() <= 0 else "+%d STRESS" % k.rush_cost()))
	fit_rush_text()
	var next_tap := guide_target()
	# Keep the explicit cue legible without a disabled helper wrapping into crew/stress.

	if a == "" and not next_tap.is_empty() and next_tap != "ACT":
		act_btn.text = "WAIT" if next_tap == "END" else "MOVE"
	fit_button_text(act_btn, Vector2(176, 96), 24)
	fit_button_text(end_btn, Vector2(176, 96), 24)
	act_btn.modulate = Color(1.25, 1.15, 0.65) if next_tap == "ACT" else Color.WHITE
	end_btn.modulate = Color(1.25, 1.15, 0.65) if next_tap == "END" else Color.WHITE
	if undo_btn != null:   # only while there's a move to take back this turn
		undo_btn.visible = not _undo.is_empty() and not _undo_used and not k.done and not between and not over
	_show_news()


# ---------------------------------------------------------------- PLAY

## Difficulty that fits the player (Nov 25): the PACE setting plus the house's read of you.
## RELAXED: a ticket fewer, two more minutes a ticket. SLAMMED: two more tickets, a minute less.
## house_ease (-2..2): each point is a ticket fewer (or more); at +-2 a ticket's clock moves a minute too.
const PACES := ["RELAXED", "NORMAL", "SLAMMED"]


func pace_adjust() -> Dictionary:
	var pace := clampi(int(_settings.get_value("pace")), 0, 2)
	var ease := clampi(int(_settings.get_value("house_ease")), -2, 2)
	var t: int = [-1, 0, 2][pace] - ease
	var m: int = [2, 0, -1][pace] + (1 if ease >= 2 else (-1 if ease <= -2 else 0))
	return {"tickets": t, "time": m}


## Tickets the given service brings, after pace and the house's read.
func challenge_bonus(n: int) -> int:
	return clampi(chef_pressure, 0, int(challenge_cap)) if n >= 3 and int(_settings.get_value("pace")) != 0 else 0


func tickets_for(n: int) -> int:
	var base := int(first_tickets)
	return Kitchen.count_for(maxi(mini(3, base), base + pace_adjust().tickets) + challenge_bonus(n),
		int(more_tickets), n, int(late_ramp))


## After a service (or a lost night), the house reads you: a rough one eases the next, an aced one pushes it.
## Returns a line for the grade sheet ("" when nothing moved).
func _house_reads(g: String, lost: bool = false) -> String:
	var ease := clampi(int(_settings.get_value("house_ease")), -2, 2)
	var was := ease
	if lost or g in ["D", "F"]:
		ease = mini(ease + 1, 2)
	elif g in ["A+", "A"] and (k == null or k.service >= 2):
		ease = maxi(ease - 1, -2)
	var old_pressure := chef_pressure
	if int(_settings.get_value("pace")) != 0 or lost or g in ["D", "F"]:
		chef_pressure = Kitchen.pressure_after(chef_pressure, g, k.service if k != null else level, lost, int(challenge_cap))
	if ease != was:
		_settings.set_value("house_ease", ease)
	if int(_settings.get_value("pace")) != 0 and chef_pressure != old_pressure:
		return "Chef challenge rises." if chef_pressure > old_pressure else "Chef challenge eased."
	return "" if ease == was else ("The floor eases off a ticket." if ease > was else "Word's out. Busier next service.")


func _new_service() -> void:
	_guided_actor_key = ""
	_guide_pick_tid = 0
	_guide_pick_ix = -1
	_cancel_gesture()
	_crew_action.clear()
	_settled_station.clear()
	_cook_draw = {}   # a new service starts with everyone at their spot, not sliding from last service's
	rail_off = 0
	_stress_turn = -1   # hint timers count this service's turns
	_spent_turn = -1
	for ch in get_children():   # the new service's clock restarts at turn 0: so does a hint's wait
		if ch.name.begins_with("Coach_"):
			ch.set_meta("turn", 0)
	_undo = {}
	_undo_used = false
	k = Kitchen.new()
	var u := Upgrades.apply({"ticket_time": int(ticket_time), "stress_cap": int(stress_cap),
		"rush_stress": int(rush_stress), "lives": LIVES}, perks)
	var adj := pace_adjust()
	k.ticket_time = maxi(mini(5, u.ticket_time), u.ticket_time + adj.time)   # pace never pushes below 5 (TUNE can)
	k.ap = int(crew_ap)
	k.stress_cap = u.stress_cap
	k.turns = int(service_turns)
	# Later services ramp independently of purchases.
	k.challenge = challenge_bonus(level)
	k.first_tickets = maxi(mini(3, int(first_tickets)), int(first_tickets) + adj.tickets) + k.challenge
	k.more_tickets = int(more_tickets)
	k.late_ramp = int(late_ramp)
	k.late_big_start = int(late_big_start)
	k.rush_stress = u.rush_stress
	k.cast_iron = u.cast_iron
	k.tray = u.tray
	k.hires = u.hires
	k.breaks = int(breaks)
	k.prep_every = int(prep_every)
	k.fox_cost = int(fox_cost)
	k.batch_stations = u.batch_stations
	k.cook_perks = cook_perks.duplicate(true)
	k.gone = gone.duplicate()
	k.walk_limit = u.lives
	# Why: the dev menu can pin tonight's twist (CROSS PREP teaching). Empty/RANDOM leaves the roll alone.
	var forced := ""
	var dev := get_node_or_null("/root/DebugMenu")
	if dev != null:
		forced = str(dev.forced_twist)
	k.start(level, rng.randi() if level > 1 else 0, forced)
	lives_max = u.lives
	lives = lives_max
	sel = 0
	pick_tid = 0
	pick_ix = -1


## Selected cook acts where they stand (the big button only).
func act(dedicated_rush := false) -> void:
	_cancel_gesture()
	if paused or over or between:
		return
	var what := k.action_here(sel, dedicated_rush)
	if dedicated_rush and what != "RUSH":
		return
	if _fresh_turn and what != "":   # the first move of a turn clears last turn's news off the status line
		k.events.clear()
		_fresh_turn = false
	var at: int = k.crew[sel].at
	var tips_before := k.tips
	var pass_before := k.window.size()
	var held_before := 0 if k.crew[sel].hand.is_empty() else 1
	var served_before := k.served
	var before := _snap()
	if k.act_here(sel, pick_tid, dedicated_rush, pick_ix):
		_undo = before
		checkpoint()   # kept before the first spark: nothing you see is ahead of the save (Vig, build 182)
		_crew_action[sel] = [what, Time.get_ticks_msec() + 700]
		var snd: String = {"FIRE": "fire", "RUSH": "rush", "PLATE": "plate", "RUN": "bell", "PREP": "click"}.get(what, "good")
		get_node("/root/Audio").sfx(snd, 1.12 if what == "RUN" and k.served > served_before else randf_range(0.95, 1.05))
		if what == "RUSH":
			get_node("/root/Subs").cue("[Pan sizzles — rush]")
		UI.buzz(15)
		var c := station_rect(at).get_center()
		var top := Vector2(c.x, station_rect(at).position.y - 6)   # words above the box, clear of its name
		match what:
			"FIRE":
				_fx_burst(c + Vector2(0, 10), MenuArt.FLAME, 14)
				_fx_text(top, "FIRED!", MenuArt.FLAME)
			"RUSH":
				_fx_burst(c + Vector2(0, 10), MenuArt.EMBER, 22)
				_fx_text(top, "RUSHED!", MenuArt.FLAME)
			"PLATE":
				_fx_ring(c, UI.key("good"))
				var plated := k.window.size() - pass_before
				_fx_text(top, ("%d ON PASS" % plated) if plated > 0 else "PLATE WASTED", UI.key("good") if plated > 0 else UI.key("warn"))
			"PREP":
				_fx_ring(c, UI.key("info"))
				_fx_text(top, "PREPPED!", UI.key("info"))
			"RUN":
				score = k.served + _night_before
				var ran := pass_before + held_before - k.window.size()
				_fx_text(top, "%d SENT" % ran, UI.key("good"))
				_fx_ring(c, UI.key("good"))
				if k.tips > tips_before:
					_fx_text(c + Vector2(0, 30), "+$%d" % (k.tips - tips_before), UI.ACCENT)
				if k.served > served_before:   # a whole table out: the big moment
					_fx_ring(c, UI.ACCENT, 90.0)
					_fx_burst(c, UI.key("good"), 24)
					_fx_text(Vector2(field.size.x / 2, _rail_y() + 120), "TABLE OUT!", UI.ACCENT, 40)
					_shake(4.0)
	_after_move()


# ---------------------------------------------------------------- juice (Nov 25, step 3)
# Short-lived effects drawn on top of the field: sparks, rings, floating words, a screen shake.
# Words always ride along, so nothing is colour or motion alone. Low graphics keeps the words only.

var fx: Array = []           # {kind, pos, t, life, col, text, size, vel}
var shake_amt := 0.0


func _fx_text(pos: Vector2, text: String, col: Color, size: int = 28, life: float = 0.9) -> void:
	fx.append({"kind": "text", "pos": pos, "t": 0.0, "life": life, "col": col, "text": text, "size": size})
	if feedback != null:
		feedback.text = text
		feedback.add_theme_color_override("font_color", UI.ink())
		feedback.add_theme_font_size_override("font_size", fit_scaled_text(feedback.get_theme_font("font"), text, Vector2(feedback.size.x - 4, 64 if field.size.x >= 900 else 22), 30 if field.size.x >= 900 else 20))


func _fx_ring(pos: Vector2, col: Color, r: float = 60.0) -> void:
	if not _settings.get_value("low_graphics"):
		fx.append({"kind": "ring", "pos": pos, "t": 0.0, "life": 0.45, "col": col, "r": r})


func _fx_burst(pos: Vector2, col: Color, n: int) -> void:
	if _settings.get_value("low_graphics"):
		return
	for i in int(n * get_node("/root/Feel").spark_scale):   # DEV MENU -> TUNE spark_scale
		var a := randf() * TAU
		var v := Vector2(cos(a), sin(a) - 0.8) * randf_range(80.0, 220.0)
		fx.append({"kind": "spark", "pos": pos, "t": 0.0, "life": randf_range(0.35, 0.7), "col": col, "vel": v})


func _shake(amt: float) -> void:
	if not _settings.get_value("low_graphics"):
		shake_amt = maxf(shake_amt, amt * get_node("/root/Feel").shake_scale)   # TUNE shake_scale


func _tick_fx(dt: float) -> void:
	if paused:
		if field != null:
			field.position = Vector2.ZERO   # no shake left offset under the sheet
		return   # effects hold still under the pause sheet
	if k != null and not (paused or over or between) and k.tickets.any(func(t): return t.time <= 2) and not _settings.get_value("low_graphics"):
		field.queue_redraw()   # red tickets pulse (drawn in _draw_field)
	if k != null and field != null:
		var walking := false
		for c in k.crew.size():
			var to := cook_pos(c)
			var at: Vector2 = _cook_draw.get(c, to)
			if _settings.get_value("low_graphics") or at.distance_to(to) < 2.0:
				_cook_draw[c] = to
			else:
				_cook_draw[c] = at.move_toward(to, maxf(900.0 * dt, at.distance_to(to) * 12.0 * dt))
				walking = true
			if not cook_moving(c):
				_settled_station[c] = k.crew[c].at
		_steam_t += dt
		var moving := false
		if not _settings.get_value("low_graphics") and not (over or between):
			var now := Time.get_ticks_msec()
			for fc in k.crew.size():
				var cr: Dictionary = k.crew[fc]
				if not cr.out:
					moving = true
		if walking or (moving and _steam_t >= 1.0 / 15.0):
			if not walking:
				_steam_t = 0.0
			field.queue_redraw()   # a walk in progress: every frame, it's short; sprite animation: 15 a second
		elif _steam_t >= 1.0 / 15.0 and not _settings.get_value("low_graphics") and k.pans.any(func(p): return not p.is_empty()):
			_steam_t = 0.0
			field.queue_redraw()   # steam over a pan: 15 a second is plenty, and spares the battery
	if fx.is_empty() and shake_amt <= 0.0:
		return
	for e in fx:
		e.t += dt
		if e.kind == "spark":
			e.vel.y += 420.0 * dt
			e.pos += e.vel * dt
		elif e.kind == "text":
			e.pos.y -= 40.0 * dt
	fx = fx.filter(func(e): return e.t < e.life)
	if feedback != null and not fx.any(func(e): return e.kind == "text"):
		feedback.text = ""
	if shake_amt > 0.0:
		shake_amt = maxf(0.0, shake_amt - 30.0 * dt)
		field.position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake_amt
	else:
		field.position = Vector2.ZERO
	field.queue_redraw()


func _draw_fx(f: Control) -> void:
	for e in fx:
		var k01: float = e.t / e.life
		var a := 1.0 - k01
		match e.kind:
			"spark":
				f.draw_circle(e.pos, 3.0 + 3.0 * a, Color(e.col, a))
			"ring":
				f.draw_arc(e.pos, e.r * (0.4 + k01), 0.0, TAU, 32, Color(e.col, a), 6.0 * a + 1.0)
			"text":
				pass   # text is displayed in FeedbackStrip, not over tickets or station status



## One minute of service passes.
## Dec 1 (Blitzo build 145): one stray END TURN burned a pan with no warning that landed. On the first
## two days a press while a pan will burn arms the button; the second press ends the turn. Code callers
## (autoplay, the bot) call end_turn() directly and never see this.
const END_CONFIRM_DAYS := 2
var _end_armed := false

func end_confirm_needed() -> bool:
	if k == null or service_ended() or paused or over or between or not in_week() or k.service > END_CONFIRM_DAYS:   # Mon/Tue of a week only (Blitzo build 149: not endless/legacy)
		return false
	for p in k.pans:
		if not p.is_empty() and p.left <= 0 and p.sat >= k.burn_limit(p):
			return true
	return false


func _end_pressed() -> void:
	if end_confirm_needed() and not _end_armed:
		_end_armed = true
		# Blitzo build 149: a quit or TAKES 5 warning outranks the burn on this button; keep it in view
		# (the burn itself stays on the "! BURNS NEXT TURN" banner).
		var quits := cooks_quitting()
		var brk := cooks_breaking()
		var other := ("%s QUIT%s" % [" + ".join(quits), "S" if quits.size() == 1 else ""]) if not quits.is_empty() \
			else ("%s TAKES 5" % brk[0] if not brk.is_empty() else "")
		end_btn.text = ("BURNS! TAP AGAIN\n" + other) if other != "" else "BURNS! TAP\nAGAIN TO END"
		fit_button_text(end_btn, Vector2(176, 96), 24)
		# Blitzo builds 151-153: the strip gets the words, each burning pan gets a ring now and a red
		# "PLATE IT FIRST?" plate for as long as the confirm is armed (pan_warning, drawn in _draw_field).
		for i in k.pans.size():
			var bp: Dictionary = k.pans[i]
			if not bp.is_empty() and bp.left <= 0 and bp.sat >= k.burn_limit(bp):
				_fx_text(station_rect(i).get_center() - Vector2(0, 30), "PLATE IT FIRST?", UI.key("bad"), 30, 2.5)
				_fx_ring(station_rect(i).get_center(), UI.key("bad"), 70.0)   # every pan that burns, not just the first (build 152)
		get_node("/root/Audio").sfx("bad")
		return
	end_turn()


func end_turn() -> void:
	_cancel_gesture()
	if not (paused or over or between):
		_undo = {}   # a new turn: the last one is final, and the undo comes back
		_undo_used = false
	if paused or over or between:
		return
	rail_off = 0   # a new turn opens on the most urgent tickets
	var walked_before := k.walked
	var critic_before := k.critic
	var tickets_before: Array = k.tickets.map(func(t): return t.id)
	var stress_before: Array = k.crew.map(func(c): return c.stress)
	var red_before: Array = k.tickets.filter(func(t): return t.time <= 2).map(func(t): return t.id)
	k.end_turn(get_node("/root/DebugMenu").god_mode)
	_fresh_turn = true
	var went_red: Array = k.tickets.filter(func(t): return t.time <= 2 and not red_before.has(t.id)).map(func(t): return t.id)
	if not went_red.is_empty():   # a ticket just went red: the rail jolts, so it's felt as well as seen
		_shake(5.0)
		UI.buzz(30)
		for i in mini(rail_tickets().size(), 4):
			if went_red.has(rail_tickets()[i].id):
				_fx_ring(ticket_rect(i).get_center(), UI.key("bad"), 70.0)
	for c in k.crew.size():   # say what the turn cost, on the cook who paid it
		var d: int = k.crew[c].stress - stress_before[c]
		if d > 0 and not k.crew[c].out:
			_fx_text(cook_pos(c) + Vector2(0, -COOK_R - 30), "+%d STRESS" % d, UI.key("bad"), 24)
	if k.tickets.any(func(t): return not tickets_before.has(t.id)):
		get_node("/root/Audio").sfx("ticket", randf_range(0.95, 1.05))
		get_node("/root/Subs").cue("[Ticket printer — new order]")
	if k.walked > walked_before and not get_node("/root/DebugMenu").god_mode:
		lives = lives_max - k.walked
		get_node("/root/Audio").sfx("walk")
		get_node("/root/Audio").duck()
		get_node("/root/Subs").cue("[Chair scrapes — table walked]")
		UI.buzz(80)
		_shake(12.0)
		_fx_text(Vector2(field.size.x / 2, _rail_y() + 120), "TABLE WALKED!", UI.key("bad"), 40)
	elif k.walked > walked_before:
		k.walked = walked_before   # god mode: walked tables don't count
		k.critic = critic_before
	for e in k.events:
		if e.begins_with("BURN"):
			get_node("/root/Audio").sfx("burn")
			get_node("/root/Subs").cue("[Pan crackles — burned]")
			var bs: int = Kitchen.STATIONS.find(e.trim_prefix("BURN ON ").get_slice(",", 0))
			if bs >= 0:
				_fx_burst(station_rect(bs).get_center(), Color("6b6b6b"), 30)
				_fx_burst(station_rect(bs).get_center(), MenuArt.EMBER, 16)
				_fx_ring(station_rect(bs).get_center(), UI.key("bad"), 90.0)
				_fx_text(Vector2(station_rect(bs).get_center().x, station_rect(bs).position.y - 6), "BURNED! REFIRE", UI.key("bad"), 34)
				for fc in k.crew.size():
					if k.crew[fc].at == bs and not k.crew[fc].out:
						_flinch[fc] = Time.get_ticks_msec() + 450
				_shake(10.0)
				UI.buzz(60)
		elif e.begins_with("FOX IN THE KITCHEN"):
			_fox_t0 = Time.get_ticks_msec()
			get_node("/root/Audio").sfx("door")
			get_node("/root/Subs").cue("[Yip and clatter — fox loose!]")
			_shake(8.0)
			UI.buzz(40)
		elif e.ends_with("WALKED OUT"):
			get_node("/root/Audio").sfx("door")
			get_node("/root/Subs").cue("[Door slams — cook walked out]")
			var qn: String = e.trim_suffix(" WALKED OUT")
			var house_left := 0
			for hn in ["DEV", "MO"]:
				if hn != qn and not gone.has(hn):
					house_left += 1
			if not Kitchen.TEMPS.has(qn) and not gone.has(qn) and house_left > 0 and not get_node("/root/DebugMenu").god_mode:
				gone.append(qn)   # the last house cook always comes back next service (no empty line)   # gone for the rest of the night, not just this service (RETRY brings them back)
	if lives <= 0 or k.crew.all(func(c): return c.out):
		game_over()
		return
	if k.done:
		_service_done()
		return
	if k.crew[sel].out:
		for i in k.crew.size():
			if not k.crew[i].out:
				sel = i
	_acted()


var _night_before := 0       # tickets out in earlier services tonight


## Service survived: a grade sheet (the moment it lands), then NEXT SERVICE. The checkpoint is
## already the next service, so quitting here loses nothing.
func _service_done() -> void:
	_night_before += k.served
	score = _night_before
	var bonus: int = Kitchen.GRADE_BONUS.get(k.grade(), 10)   # every grade pays something (Duff, Nov 26)
	for cr in k.crew:
		if cr.name in ["DEV", "MO", "JO"]:
			cook_xp[cr.name] = int(cook_xp.get(cr.name, 0)) + int(cr.get("work", 0))
	levelup = mvp()
	cash += k.tips + bonus
	_record_best(level)
	get_node("/root/Audio").sfx("level")
	get_node("/root/Subs").cue(("[Chime — %s served]" % day_name(level).to_lower()) if in_week() else "[Chime — service %d complete]" % level)
	UI.buzz(40)
	_after_move()
	between = true
	_music_heat()   # the busy layer settles behind the grade sheet
	level += 1
	var g := k.grade()
	var parts := k.score_parts()
	var read := _house_reads(g)
	var week_won := false
	if mode == "week" and k.service <= WEEK_LEN:
		while week_grades.size() < k.service - 1:   # a legacy save's earlier days: played, grade not kept
			week_grades.append("OK")
		while week_walks.size() < k.service - 1:
			week_walks.append(-1)
		week_grades.append(g)
		week_walks.append(k.walked)
		if k.service == WEEK_LEN:   # Saturday served: the week is won, the night carries on as endless if wanted
			week_won = true
			mode = "endless"
	checkpoint()   # the run is saved as endless first: a kill before the stats below can't replay Saturday and count twice
	if week_won and not get_node("/root/DebugMenu").god_mode:
		_settings.set_value("weeks_won", int(_settings.get_value("weeks_won")) + 1)
		var wg := week_grade(week_grades)
		var best_w := str(_settings.get_value("best_week"))
		if wg != "" and (best_w == "" or GRADE_POINTS.get(wg, 0.0) > GRADE_POINTS.get(best_w, 0.0)):
			_settings.set_value("best_week", wg)
		_settings.set_value("best_stars", maxi(int(_settings.get_value("best_stars")), week_stars(week_grades, week_walks)))
	_grade_sheet(g, parts, read, {"service": k.service, "served": k.served, "total": k.total, "walked": k.walked, "tips": k.tips, "bonus": bonus})
	_shop_opened = false
	var shop := UI.button("", func(): open_shop())
	shop.name = "ShopButton"
	sheet_box.add_child(shop)
	_shop_label()
	# One line: the grade sheet has to fit a phone at HUGE text with the critic stamp and walks showing.
	var nxt := MenuArt.primary(UI.button(("NEXT: " + ("SAT FINALE" if level == WEEK_LEN else DAYS[level - 1])) if in_week() else ("NEXT: ENDLESS %d" % level if mode == "endless" else "NEXT SERVICE"), next_service, 96))
	nxt.name = "NextService"
	sheet_box.add_child(nxt)
	sheet_box.add_child(UI.button("TITLE", quit_to_title))   # saved: CONTINUE starts the next service
	if week_won:
		victory()


## The grade sheet's top half: the letter, the night's numbers, the points behind the letter, what's next.
## Kept tight so it fits at HUGE text with walks, the critic and the house's read all showing.
func _grade_sheet(g: String, parts: Dictionary, read: String, st: Dictionary) -> void:
	sheet_box = UI.sheet(self)
	MenuArt.diner_sheet(sheet_box)
	var week_day: bool = st.service <= WEEK_LEN and (mode == "week" or (week_grades.size() == WEEK_LEN and st.service == WEEK_LEN))
	var big_text: bool = float(_settings.text_scale()) > 1.2
	var head := UI.label((("%s DONE %d/%d" % [day_name(st.service).substr(0, 3), st.service, WEEK_LEN]) if big_text else "%s DONE" % day_name(st.service)) if week_day else "SERVICE %d DONE" % st.service, 34, UI.ACCENT)
	head.name = "SheetHead"
	sheet_box.add_child(head)
	if week_day and not big_text:   # at HUGE text the header carries the day count; the strip would push NEXT off a phone
		sheet_box.add_child(week_strip(st.service))
	var big := 72 if float(_settings.text_scale()) > 1.2 else 96
	var grade := UI.label(g, big, UI.key("good" if g in ["A+", "A", "B"] else ("warn" if g == "C" else "bad")))
	grade.name = "Grade"
	sheet_box.add_child(grade)
	_stamp(grade)
	var tl := UI.label("%d of %d out, %d walk%s\nTips $%d + $%d %s bonus" % [st.served, st.total, st.walked, "" if st.walked == 1 else "s",
		st.tips, st.get("bonus", 0), g], 24)
	tl.name = "TipsLine"
	sheet_box.add_child(tl)
	# Dec 1 (Blitzo build 145): "out 60, speed 22, pans 15" read as unexplained numbers. Each part now
	# says what earned it, with its maximum (SPEED = clock left when served). Two lines; one at LARGE/HUGE so the sheet still fits (GRADE FIT).
	_points_head = ("%d/100 POINTS: " if float(_settings.text_scale()) > 1.2 else "%d OF 100 POINTS\n") % parts.total \
		+ "SERVED %d/60, SPEED %d/25, NO BURNS %d/15%s%s" % [parts.out, parts.speed, parts.pans,
		", WALKOUTS %+d" % parts.walks if parts.walks != 0 else "", ", CRITIC %+d" % parts.critic if parts.critic != 0 else ""]
	var raw: int = parts.out + parts.speed + parts.pans + parts.walks + parts.critic
	if raw != parts.total:   # Blitzo build 149: a critic +8 on a full service summed past the 100 the header said
		if float(_settings.text_scale()) > 1.2:   # big text: a word on the header, no extra line (GRADE FIT)
			_points_head = _points_head.replace(" POINTS: ", " POINTS (%s): " % ("MAX" if raw > parts.total else "MIN"))
		else:
			_points_head += " = %d, %s %d" % [raw, "MAX" if raw > parts.total else "MIN", parts.total]
	_points_read = read
	var why := UI.label("", 18, UI.DIM)
	why.name = "Points"
	sheet_box.add_child(why)
	_refresh_points()
	if not gone.is_empty():   # who walked out stays out tonight: say it where the night is summed up
		var gl := UI.label("%s WALKED OUT: GONE FOR TONIGHT" % " + ".join(gone), 20, UI.key("bad"))
		gl.name = "Gone"
		sheet_box.add_child(gl)
	if k.critic != "":   # the critic gets their own stamp, not a number in the small print (8.5 pass)
		var cl := UI.label("CRITIC LOVED IT  +8" if k.critic == "served" else "CRITIC WALKED  -8", 28,
			UI.key("good") if k.critic == "served" else UI.key("bad"))
		cl.name = "Critic"
		sheet_box.add_child(cl)
		_stamp(cl)


## Saturday served: the week is won. KEEP COOKING leaves this card and the grade sheet (shop, perks,
## NEXT SERVICE) carries on into endless service 7 with the same formulas; NEW WEEK starts Monday fresh.
func victory() -> void:
	var box := UI.sheet(self)
	MenuArt.diner_sheet(box)
	box.name = "Victory"
	var head := UI.label("WEEK SERVED!", 44, MenuArt.FLAME)
	head.name = "VictoryHead"
	box.add_child(head)
	_stamp(head)
	if float(_settings.text_scale()) < 1.15:   # LARGE/HUGE text: the grade and stars say it; keep the buttons on a phone
		box.add_child(UI.label("Monday to Saturday, the line held.", 22))
	box.add_child(week_strip(WEEK_LEN + 1))
	var wg := week_grade(week_grades)
	var stars := week_stars(week_grades, week_walks)
	var wl := UI.label("WEEK GRADE: %s" % (wg if wg != "" else "-"), 30, UI.key("good" if wg in ["A+", "A", "B"] else ("warn" if wg == "C" else "bad")) if wg != "" else UI.DIM)
	wl.name = "WeekGrade"
	box.add_child(wl)
	box.add_child(star_row(stars))
	var walked_all := week_walks.size() >= WEEK_LEN and week_walks.all(func(w): return int(w) == 0)
	var how := UI.label("%s WEEK SERVED\n%s NO TABLE WALKED ALL WEEK\n%s WEEK GRADE A OR BETTER" % ["[X]", "[X]" if walked_all else "[ ]", "[X]" if wg in ["A+", "A"] else "[ ]"], 17, UI.DIM)
	how.name = "StarRules"
	var roomy := float(_settings.text_scale()) < 1.15   # LARGE/HUGE text: stars and grade stay, the small print goes
	if roomy:
		box.add_child(how)
	var grades: Array = week_grades.filter(func(x): return x != "OK")
	var best := ""
	for gr in ["A+", "A", "B", "C", "D", "F"]:
		if grades.has(gr):
			best = gr
			break
	var tot := UI.label(("%d tickets out  |  bank $%d%s" % [score, cash, ("  |  best day " + best) if best != "" else ""]) if float(_settings.text_scale()) < 1.15 else "%d OUT  |  $%d" % [score, cash], 22, UI.key("good"))
	tot.name = "VictoryTotals"
	tot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(tot)
	if roomy:
		box.add_child(UI.label("WEEKS SERVED ON THIS PHONE: %d" % int(_settings.get_value("weeks_won")), 18, UI.DIM))
	var keep := MenuArt.primary(UI.button("KEEP COOKING\nENDLESS SERVICE %d" % level, func(): UI.close_sheet(box), 96))
	keep.name = "KeepCooking"
	box.add_child(keep)
	var fresh := UI.button("NEW WEEK", new_week, 88)
	fresh.name = "NewWeek"
	box.add_child(fresh)
	box.add_child(UI.button("TITLE", quit_to_title))
	get_node("/root/Audio").sfx("bell", 1.0)
	get_node("/root/Subs").cue("[Pass bell rings out — week served]")
	UI.buzz(60)


var _points_head := ""   # the grade sheet's points line, kept so "Next: N tickets" can be redone
var _points_read := ""


## The points line plus the next service's load. Redone after a shop buy: upgrades bring tables.
func _refresh_points() -> void:
	var why: Label = sheet_box.get_node_or_null("Points") if sheet_box != null else null
	if why == null:
		return
	var n := tickets_for(level)
	var extra := challenge_bonus(level)
	var next := "Next: %d tickets%s." % [n, " (+%d chef)" % extra if extra > 0 else ""]
	why.text = _points_head + ("\n%s %s" % [_points_read, next] if _points_read != "" else "  " + next)


## The grade lands like a stamp: big, then slammed down with a thud and a buzz.
func _stamp(l: Control) -> void:
	if _settings.get_value("low_graphics"):
		return
	l.modulate.a = 0.0   # hidden before the wait, so it never shows at rest first
	await get_tree().process_frame   # laid out first, so the pivot is the letter's centre
	if not is_instance_valid(l):
		return
	l.pivot_offset = l.size / 2.0
	l.scale = Vector2(2.6, 2.6)
	l.modulate.a = 0.0
	var tw := l.create_tween().set_parallel()
	tw.tween_property(l, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 1.0, 0.12)
	tw.chain().tween_callback(func(): UI.buzz(40))


func _shop_label() -> void:
	var b: Button = sheet_box.get_node_or_null("ShopButton") if sheet_box != null else null
	if b != null:
		var can := Upgrades.ORDER.any(func(id): return Upgrades.can_buy(id, cash, perks, level))
		b.text = "SHOP ($%d)%s" % [cash, " NEW!" if can and not _shop_opened else ""]   # NEW until you've looked


var _shop_opened := false   # the SHOP button says NEW! until it's opened after a service


## Spend banked tips on upgrades for the rest of tonight. Each one is bought once.
func open_shop(welcome := false, bought := "", paid := 0) -> void:
	_shop_opened = true
	var box := UI.sheet(self, SHOP_W)
	MenuArt.diner_sheet(box)
	box.add_child(UI.label("KITCHEN SHOP", 30, UI.ACCENT))
	var bank := UI.label("Bank: $%d. Upgrades do not add tables." % cash, 20, UI.DIM)
	if level < 4:
		bank.text += "\nCast iron S3; advanced kit S4." if level < 3 else "\nEntree tray, burners & safety net S4."
	if not perks.has("temp"):   # build-84 review: nothing said a third cook was the answer to a busier night
		var left := 2 - gone.size()
		bank.text += "\nNext: %d tickets, %d cook%s. THIRD COOK helps." % [tickets_for(level), left, "" if left == 1 else "s"]
	bank.name = "Bank"
	bank.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Blitzo build 145/149: the panel jumped when the bank line turned into the 2-line BOUGHT stamp. Hold three
	# lines (plus the stamp's border) either way.
	bank.custom_minimum_size.y = _bank_height(bank)
	if bought != "" and Upgrades.ALL.has(bought):   # build 135: say what the money bought, in the line you read first
		bank.text = "BOUGHT: %s  -$%d\nBank: $%d" % [Upgrades.ALL[bought].name, paid, cash]
		bank.add_theme_color_override("font_color", UI.key("good"))
		var sb := StyleBoxFlat.new()   # a framed stamp, not colour alone
		sb.bg_color = Color(0, 0, 0, 0.45)
		sb.border_color = UI.key("good")
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(8)
		bank.add_theme_stylebox_override("normal", sb)
		bank.set_meta("bought", bought)
		_stamp(bank)
	box.add_child(bank)
	# Blitzo build 153: the WELCOME line only appeared after a THIRD COOK buy, so the panel grew and shifted.
	# The row is always there (blank until then), so a buy never changes the panel's height.
	var message := UI.label("WELCOME, JO!  •  JOINS THE NEXT SERVICE" if welcome else " ", 16, UI.key("good"))
	message.name = "ShopWelcome"
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(message)
	var owned: Array[String] = []
	var listed: Array = Upgrades.shown(perks, level)
	for id in Upgrades.ORDER:
		if perks.has(id) and not listed.has(id):   # owned rows already say OWNED: name only the ones that left the list
			owned.append(String(Upgrades.ALL[id].name))
	if not owned.is_empty():   # a tray upgrades in place, so the one it replaced leaves the list
		var ol := UI.label("ALSO OWNED: " + ", ".join(owned), 18, UI.key("good"))
		ol.name = "Owned"
		ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(ol)
	# The rows scroll once they'd push DONE off a phone at big text (the THIRD COOK row made six).
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", UI.GAP)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(rows)
	box.add_child(scroll)
	var big_text: bool = float(_settings.text_scale()) > 1.2
	if big_text:
		scroll.custom_minimum_size.y = 430
	elif Upgrades.shown(perks, level).size() > 6:   # DOUBLE BURNERS made seven rows: DONE fell off a phone at normal text
		scroll.custom_minimum_size.y = 560
	else:
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED   # fits as is: no scroll
	for id in Upgrades.shown(perks, level):
		var u: Dictionary = Upgrades.ALL[id]
		var b: Button
		if perks.has(id):
			b = UI.button("%s: OWNED\n%s" % [u.name, u.says], Callable(), 88)
			b.disabled = true
		else:
			var cost := Upgrades.price(id)
			var short := cash < cost   # say it in words, not just the disabled colour
			b = UI.button("%s  %s\n%s" % [u.name, ("NEED $%d" if short else "$%d") % cost, u.says], func(): buy(id, box), 88)
			b.disabled = not Upgrades.can_buy(id, cash, perks, level)
		b.name = "Buy_" + id
		b.add_theme_font_size_override("font_size", UI.font_size(20))
		rows.add_child(b)
		if id == bought:   # the row that just turned OWNED stays in view
			scroll.ensure_control_visible.call_deferred(b)
	box.add_child(UI.button("DONE", func(): UI.close_sheet(box)))


const SHOP_W := 500            # the shop sheet's width, shared by open_shop and _bank_height
const SHOP_TEXT_INSET := 40.0  # sheet panel + diner frame margins: the bank label's wrap width is SHOP_W minus this


## The shop's bank line height: the taller of the plain bank text and a BOUGHT stamp, wrapped at the sheet's
## width at the current text size, so a buy never makes the panel jump (Blitzo builds 145-150, LARGE/HUGE too).
func _bank_height(bank: Label) -> float:
	var font: Font = bank.get_theme_font("font")
	var fs := UI.font_size(20)
	var plain := "Bank: $%d. Upgrades do not add tables." % cash
	if level < 4:
		plain += "\nCast iron S3; advanced kit S4." if level < 3 else "\nEntree tray, burners & safety net S4."
	if not perks.has("temp"):
		plain += "\nNext: %d tickets, %d cooks. THIRD COOK helps." % [tickets_for(level), 2]
	var stamp := "BOUGHT: ENTREE TRAY  -$999\nBank: $9999"
	var width := bank.size.x if bank.size.x > 0.0 else SHOP_W - SHOP_TEXT_INSET   # the live wrap width once laid out
	var h := 0.0
	for t in [plain, stamp, bank.text]:
		h = maxf(h, font.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_CENTER, width, fs).y)
	return h + 12.0


func buy(id: String, box: VBoxContainer) -> void:
	var left := Upgrades.buy(id, cash, perks, level)
	if left < 0:
		return
	var previous_cash := cash
	var paid := cash - left
	cash = left
	if not _save.write(state()):
		cash = previous_cash
		perks.erase(id)
		return
	get_node("/root/Audio").sfx("level", 1.3)
	get_node("/root/Subs").cue("[Register rings — %s bought]" % Upgrades.ALL[id].name.to_lower())
	UI.buzz(25)
	_shop_label()
	_refresh_points()
	UI.close_sheet(box)
	open_shop(id == "temp", id, paid)


## Best night on this phone (shown on the title): survives GAME OVER and NEW GAME.
func _record_best(services_cleared: int) -> void:
	if get_node("/root/DebugMenu").god_mode:
		return
	if services_cleared > int(_settings.get_value("best_service")) or (services_cleared == int(_settings.get_value("best_service")) and score > int(_settings.get_value("best_tickets"))):
		_settings.set_value("best_service", services_cleared)
		_settings.set_value("best_tickets", score)


## The cook who contributed most productive work this service (all permanent crew).
## Ties go to the one with fewer perks, so both cooks grow.
func mvp() -> String:
	var best := ""
	var best_acts := -1
	for cr in k.crew:
		if cr.name not in ["DEV", "MO", "JO"] or gone.has(cr.name) or cr.out or (Kitchen.PERK_IDS.all(func(id): return (cook_perks.get(cr.name, []) as Array).has(id)) and Kitchen.advanced_for(cook_perks.get(cr.name, []), level + 1) == ""):
			continue
		var a: int = int(cr.get("work", 0))
		var fewer: bool = best != "" and (cook_perks.get(cr.name, []) as Array).size() < (cook_perks.get(best, []) as Array).size()
		if a > 0 and (a > best_acts or (a == best_acts and fewer)):
			best = cr.name
			best_acts = a
	return best


## Three perks to choose from for a cook, the same three after a reload (seeded by night + cook).
func perk_offer(nm: String) -> Array:
	var have: Array = cook_perks.get(nm, [])
	var pool: Array = []
	for id in Kitchen.PERK_IDS:   # not owned, and a station hand only for a station open by now
		if not have.has(id) and (id != "prep" or level >= 4) and (not id.begins_with("fast_") or Kitchen.OPENS[int(id.trim_prefix("fast_"))] <= level):
			pool.append(id)
	var r := RandomNumberGenerator.new()
	r.seed = hash("%s:%d:%d" % [nm, level, have.size()])
	for i in range(pool.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var t = pool[i]
		pool[i] = pool[j]
		pool[j] = t
	# Give a role-consistent choice first when possible, with alternatives from other paths.
	var offer: Array = []
	var advanced := Kitchen.advanced_for(have, level)
	if advanced != "":
		offer.append(advanced)
	if not have.is_empty() and offer.is_empty():
		for id in pool:
			if Kitchen.perk_role(id) == Kitchen.cook_role(have):
				offer.append(id)
				break
	for id in pool:
		if not offer.has(id) and not offer.any(func(p): return Kitchen.perk_role(p) == Kitchen.perk_role(id)):
			offer.append(id)
		if offer.size() == 3:
			return offer
	for id in pool:
		if not offer.has(id):
			offer.append(id)
		if offer.size() == 3:
			break
	return offer


## LEVEL UP: pick one of three perks for the service's hardest worker, then the service starts.
func open_levelup() -> void:
	var nm := levelup
	var box := UI.sheet(self)
	MenuArt.diner_sheet(box)
	_lvl_box = box   # its own handle: a pause on top swaps sheet_box (like the twist card)
	var head := UI.label("PERK REWARD: %s" % nm, 34, UI.ACCENT)
	head.name = "LevelUp"
	box.add_child(head)
	var have: Array = cook_perks.get(nm, [])
	var sub := UI.label("LV %d TO %d  |  %d XP  |  %s\nPick a perk to gain a level%s" % [have.size() + 1, have.size() + 2, int(cook_xp.get(nm, 0)), Kitchen.cook_role(have),
		(". Has: " + ", ".join(have.map(func(id): return Kitchen.PERKS[id][0]))) if not have.is_empty() else "."], 20, UI.DIM)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(sub)
	box.add_child(UI.label("One free perk action per turn, even at 0 moves.", 18, UI.DIM))
	for id in perk_offer(nm):
		var b := UI.button("%s: %s\n%s" % ["ADVANCED" if Kitchen.ADVANCED.values().has(id) else Kitchen.perk_role(id), Kitchen.PERKS[id][0], Kitchen.PERKS[id][1]], func(): pick_perk(id), 88)
		b.name = "Perk_" + id
		b.add_theme_font_size_override("font_size", UI.font_size(20))
		box.add_child(b)
	_stamp(head)


func pick_perk(id: String) -> void:
	if levelup == "":
		return
	var have: Array = cook_perks.get(levelup, [])
	if not have.has(id):
		have.append(id)
	cook_perks[levelup] = have
	get_node("/root/Subs").cue("[Cheer — %s learns %s]" % [levelup.to_lower(), Kitchen.PERKS[id][0].to_lower()])
	get_node("/root/Audio").sfx("level", 1.2)
	UI.buzz(30)
	levelup = ""
	if is_instance_valid(_lvl_box):
		UI.close_sheet(_lvl_box)
	_lvl_box = null
	checkpoint()
	next_service()


func next_service() -> void:
	if not between:
		return
	if levelup != "" and k.crew.any(func(cr): return cr.name == levelup) and not perk_offer(levelup).is_empty():
		if not is_instance_valid(_lvl_box):
			if sheet_box != null:
				UI.close_sheet(sheet_box)   # the grade sheet makes way for the pick
				sheet_box = null
			open_levelup()
		return
	levelup = ""
	UI.close_sheet(sheet_box)
	sheet_box = null
	between = false
	_new_service()
	checkpoint()
	_after_move()
	if k.event != "" or new_station() >= 0 or is_finale(k.service):
		tonight()


## The week (build 135 candidate, Blitzo: "the endless loop lacks a goal"): services 1-6 are Monday
## to Saturday, Saturday is the finale, then a victory screen and an optional endless run.
func in_week(n: int = -1) -> bool:
	return mode == "week" and (level if n < 0 else n) <= WEEK_LEN


func day_name(n: int) -> String:
	return DAYS[n - 1] if n >= 1 and n <= WEEK_LEN else ""


func is_finale(n: int = -1) -> bool:
	return in_week(n) and (level if n < 0 else n) == WEEK_LEN


## What the top bar calls service n: "WED 3/6", "SAT FINALE", or "ENDLESS 8" (short: it shares a line
## with nothing, but HUGE text on a 360 phone wrapped "SATURDAY FINALE" into the clock).
func service_title(n: int) -> String:
	if not in_week(n):
		return "ENDLESS %d" % n if mode == "endless" else "SERVICE %d" % n
	return "SAT FINALE" if n == WEEK_LEN else "%s %d/%d" % [day_name(n).substr(0, 3), n, WEEK_LEN]


## Duff (Dec 1, "do d and c"): the week's grade and stars. Display only: nothing in a service changes.
const GRADE_POINTS := {"A+": 4.3, "A": 4.0, "B": 3.0, "C": 2.0, "D": 1.0, "F": 0.0}


## The six days averaged into one letter ("" if no day's grade is known, e.g. an old save's week).
static func week_grade(grades: Array) -> String:
	var known: Array = grades.filter(func(x): return GRADE_POINTS.has(x))
	if known.is_empty():
		return ""
	var total := 0.0
	for g in known:
		total += float(GRADE_POINTS[g])
	var avg := total / known.size()
	for pair in [["A+", 4.15], ["A", 3.5], ["B", 2.5], ["C", 1.5], ["D", 0.5]]:
		if avg >= pair[1]:
			return pair[0]
	return "F"


## Stars for a won week: 1 for serving Saturday, +1 for no table walked all week (every day known),
## +1 for a week grade of A or better.
static func week_stars(grades: Array, walks: Array) -> int:
	var stars := 1
	if walks.size() >= WEEK_LEN and walks.all(func(w): return int(w) == 0):
		stars += 1
	if week_grade(grades) in ["A+", "A"]:
		stars += 1
	return stars


## Three stars in a row, filled for earned, outlined for not: shape, not colour alone.
func star_row(earned: int) -> Control:
	var row := Control.new()
	row.name = "Stars"
	row.custom_minimum_size = Vector2(0, 64)
	row.set_meta("earned", earned)
	row.draw.connect(func():
		var gold: Color = MenuArt.FLAME
		for i in 3:
			var c := Vector2(row.size.x / 2.0 + (i - 1) * 72.0, 32.0)
			var pts := PackedVector2Array()
			for j in 10:
				var a := -PI / 2.0 + j * PI / 5.0
				pts.append(c + Vector2(cos(a), sin(a)) * (28.0 if j % 2 == 0 else 12.0))
			if i < earned:
				row.draw_colored_polygon(pts, gold)
			pts.append(pts[0])
			row.draw_polyline(pts, gold if i < earned else UI.DIM, 3.0, true))
	return row


## Six day chips, Monday first: a played day shows its grade (OK when a legacy save didn't keep it),
## today is framed, later days are dots. Shape and text, not colour alone.
func week_strip(today: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "WeekStrip"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 4)
	for i in WEEK_LEN:
		var n := i + 1
		var played := n < today or (n == today and week_grades.size() >= n)
		var g: String = (str(week_grades[i]) if i < week_grades.size() else "OK") if played else ("NOW" if n == today else "-")
		var chip := UI.label("%s\n%s" % [DAYS[i].substr(0, 3), g], 15 if float(_settings.text_scale()) < 1.15 else 12,
			UI.key("good") if played else (UI.ACCENT if n == today else UI.DIM))
		chip.name = "Day%d" % n
		chip.autowrap_mode = TextServer.AUTOWRAP_OFF   # "MON" never splits into "MO / N" at HUGE text
		chip.custom_minimum_size = Vector2(48, 0)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0.35)
		sb.set_corner_radius_all(6)
		sb.set_border_width_all(3 if n == today else (1 if played else 0))
		sb.border_color = UI.ACCENT if n == today else UI.key("good")
		chip.add_theme_stylebox_override("normal", sb)
		row.add_child(chip)
	return row


## The station that opens this service (-1 if none): the line grows by service.
func new_station() -> int:
	for i in Kitchen.OPENS.size():
		if Kitchen.OPENS[i] == k.service and Kitchen.OPENS[i] > 1 and not k.all_open:
			return i
	return -1


## The twist card at the top of a service: what's different tonight, one line.
func tonight() -> void:
	var ns := new_station()
	get_node("/root/Subs").clear()   # the twist's own cue, not the last turn's sizzle
	if k.event != "":
		get_node("/root/Subs").cue("[Bell — %s]" % Kitchen.EVENTS[k.event][0].to_lower())
	# Its own box, not sheet_box: a pause (back, focus-out) on top swaps sheet_box, and HEARD! must
	# still close this card afterwards.
	var box := UI.sheet(self)
	(box.get_meta("sheet").get_child(0) as ColorRect).color = Color(0, 0, 0, 0.9)   # Dec 1 (Blitzo): the busy board showed through
	MenuArt.diner_sheet(box)
	twist_box = box
	if is_finale(k.service):   # same rules as any service 6: the frame is what's new (finale rules wait for Duff)
		var fin := UI.label("SATURDAY FINALE", 36, MenuArt.FLAME)
		fin.name = "Finale"
		box.add_child(fin)
		box.add_child(week_strip(WEEK_LEN))
		var why := UI.label("Last service of the week. Serve it and the week is won.", 22)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(why)
	if k.challenge > 0:
		box.add_child(UI.label("CHEF CHALLENGE: +%d TABLES" % k.challenge, 22, UI.ACCENT))
	if ns >= 0:   # the line grows: a station opens tonight, with its dishes
		var dishes: Array = Kitchen.DISHES.keys().filter(func(d): return Kitchen.DISHES[d].st == ns)
		var opened := UI.label("NEW STATION: " + Kitchen.STATIONS[ns], 30, UI.ACCENT)
		opened.name = "NewStation"
		box.add_child(opened)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 12)
		for tex in [ART_STATIONS[ns]] + dishes.map(func(d): return ART_DISHES[d]):
			var pic := TextureRect.new()
			pic.texture = tex
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pic.custom_minimum_size = Vector2(64, 64)
			row.add_child(pic)
		box.add_child(row)
		box.add_child(UI.label("Now on the menu: " + " and ".join(dishes.map(func(d): return d.to_lower())) + ".", 22))
	if k.event != "":
		var ev: Array = Kitchen.EVENTS[k.event]
		box.add_child(UI.label("TONIGHT", 22, UI.DIM))
		var head := UI.label(ev[0], 36, MenuArt.FLAME)
		head.name = "Twist"
		box.add_child(head)
		if k.event == "prep":
			var explain := UI.label("PREP at the ticket’s ingredient station (1 AP; Prep Hand may be free). No pan or carrying. Then FIRE at the dish’s cooking station.", 20 if float(_settings.text_scale()) > 1.2 else 24)   # HUGE: at 24 HEARD! fell off a 360x640 screen (week_render, Dec 1)
			explain.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(explain)
		else:
			box.add_child(UI.label(ev[1], 24))
	box.add_child(MenuArt.primary(UI.button("HEARD!", func():
		UI.close_sheet(box)
		twist_box = null, 88)))


func debug_skip_level() -> void:
	if between:   # the grade sheet already banked this service: just move on (a dev skip skips the pick too)
		levelup = ""
		next_service()
		return
	_night_before += k.served
	score = _night_before
	level += 1
	checkpoint()
	_new_service()
	_after_move()


## One bot action through the real screen code, so the juice and sounds fire (the build clip uses it).
## Returns false when it ended the turn instead.
func bot_step() -> bool:
	if paused or over or between:
		return false
	for c in k.crew.size():
		if not k.can_act(c) or (k.crew[c].stress >= k.stress_cap - 2 and k.crew[c].hand.is_empty()):
			continue
		sel = c
		pick_tid = 0
		pick_ix = -1
		var what := k.action_here(c, false)
		if what != "":
			var acts_was: int = k.crew[c].acts
			act()
			if k.crew[c].acts > acts_was:
				return true
			break   # the action didn't take: end the turn rather than retry it forever
		var goal: int = k._bot_goal(c)
		if goal < 0 or goal == k.crew[c].at:
			continue
		var step: int = k.crew[c].at + signi(goal - k.crew[c].at)
		while not k.is_open(step):
			step += signi(goal - k.crew[c].at)
		if k.move(c, step):
			get_node("/root/Audio").sfx("click", 0.9)
			_acted()
			return true
	end_turn()
	return false


## The autoplay bot's turn: the greedy line cook from kitchen.gd, then END TURN.
func bot_play_turn() -> void:
	k.bot_turn()
	score = _night_before + k.served
	end_turn()


## A cook moved, acted or took a move back, or the minute ended: save it now. The save used to wait for PAUSE
## or leaving, so a browser tab closed cold lost the last walk or minute (Vig, build 181).
func _acted() -> void:
	if not between and not over:
		checkpoint()
	_after_move()


func _after_move() -> void:
	_refresh_hud()
	field.queue_redraw()
	_music_heat()


## The busy layer (sizzles, plates, the hood fan) rises under the jazz as tickets run low.
func _music_heat() -> void:
	var heat := 0.0
	if k != null and not (over or between):
		for t in k.tickets:
			heat = maxf(heat, clampf((5.0 - t.time) / 4.0, 0.0, 1.0))
		heat = maxf(heat, 0.35 * clampf(k.tickets.size() / 4.0, 0.0, 1.0))
	get_node("/root/Audio").set_intensity(heat)


var _coach_t := 0.0


func _process(dt: float) -> void:
	if is_instance_valid(note):
		note.visible = not note.text.is_empty()   # its dark strip only while there's news on it
	_tick_fx(dt)
	_coach_t += dt
	if _coach_t >= 0.25:
		_coach_t = 0.0
		_coach_next()


## Teach by doing, one hint at a time, in the order a first ticket needs them. Each shows only
## once its moment comes and goes for good once done.
var _coached := {}
var _stress_turn := -1   # turn stress first showed (its hint stays two turns)
var _spent_turn := -1    # turn a cook first ran out of moves (its hint stays till END TURN)
const COACH_TURNS := 3   # turns a hint waits for the player before it retires


func _coach_steps() -> Array:
	return [
		["fire", "TAP FIRE TO COOK", func(): return true,
			func(): return k.turn > 0 or k.pans.any(func(p): return not p.is_empty())],
		["end_turn", "TAP END TURN: COOK", func(): return k.pans.any(func(p): return not p.is_empty()),
			func(): return k.turn > 0],
		# 8.5 plan #2: taught on turn 2, not after the first table is out ("face vs station" confused service 1).
		["switch", "TAP COOK, THEN STATION", func(): return k.turn >= 1 and k.crew.size() > 1 and not k.crew[1].out,
			func(): return sel != 0 or k.crew.size() < 2 or k.crew[1].out],
		# Fresh-player review: the action dots over each cook were never noticed. After the first END TURN.
		["dots", "AP = MOVES LEFT", func(): return k.turn >= 1,
			func(): return k.turn >= 2 or k.crew.any(func(c): return not c.out and c.ap <= 0)],
		["plate", "UP! TAP PLATE", func(): return k.pans.any(func(p): return not p.is_empty() and p.left <= 0),
			func(): return not k.window.is_empty() or k.served > 0],
		["run", "PASS: RUN SERVES IT", func(): return not k.window.is_empty(),
			func(): return k.served > 0],
		# 8.5 plan #3 (build-84 review: stress went 2/6 to QUITS before it was explained).
		["stress", "FULL STRESS = QUITS", func(): return _stress_seen(),
			func(): return _stress_turn >= 0 and k.turn > _stress_turn + 1],
		["done", "DONE = NO MOVES", func(): return _spent_seen(),
			func(): return _spent_turn >= 0 and k.turn > _spent_turn],
		# Build 130 (Blitzo): only while two orders still have a dish waiting to be fired; it went stale once all were cooking.
		["pick", "TAP TICKET: COOK FIRST", func(): return pickable_tickets() >= 2,
			func(): return pick_tid != 0],
		["rest", "IDLE COOKS LOSE STRESS", func(): return k.crew.any(func(c): return not c.out and c.stress >= k.stress_cap - 3),
			func(): return false],   # nothing to do but read it: it retires after a few turns
		["rush", "RUSH IT: +STRESS", func(): return k.action_here(sel) == "RUSH",
			func(): return k.pans.any(func(p): return p.get("rushed", false))],
	]


## Orders that still have a dish waiting to fire or prep: the only ones a COOK FIRST pick can change.
## The pan at cook c's station while it's still cooking ({} when empty, ready, or c is at the pass).
func cooking_here(c: int) -> Dictionary:
	if k == null or c < 0 or c >= k.crew.size() or k.crew[c].out:
		return {}
	var s: int = k.crew[c].at
	if s >= k.pans.size() or k.pans[s].is_empty() or int(k.pans[s].left) <= 0:
		return {}
	return k.pans[s]


## Another cook who can RUN the window this turn (standing at the pass, or able to walk there), or -1.
func pass_runner(except: int) -> int:
	for c in k.crew.size():
		if c == except or k.crew[c].out or not k.can_act(c, "RUN"):
			continue
		# Build 135: a free RUN (RUNNER, unused free action) needs only the walk's AP.
		var run_ap := 0 if k.is_free(c, "RUN") else 1
		if k.crew[c].at == Kitchen.PASS_IX or (k.can_act(c, "MOVE") and k.move_cost(c, Kitchen.PASS_IX) + run_ap <= k.crew[c].ap):
			return c
	return -1


## Why a walk costs less than one AP per station (build 130, Blitzo: discounts went unexplained):
## "FEET" (LIGHT FEET: first step free), "STRIDE" (LONG STRIDE), "MAX 2" (long walks cap at 2 AP), or "".
func walk_reason(c: int, i: int) -> String:
	var from: int = k.crew[c].at
	var raw := 0
	for st in range(mini(from, i) + 1, maxi(from, i) + 1):
		raw += int(k.is_open(st))
	var capped: int = k.walk_cost(from, i)
	var perk := ""
	if k.move_cost(c, i) < capped:
		perk = "LONG STRIDE" if capped >= 2 and k.has_perk(c, "long_stride") else "LIGHT FEET"
	if capped < raw:
		return "MAX 2+" + perk.get_slice(" ", 1) if perk != "" else "MAX 2 AP"
	return perk


## The cost line of a station's walk chip, fitted to width: the cook's own spot says HERE, a discount says why.
func walk_chip_text(font: Font, c: int, i: int, width: float) -> String:
	var cr: Dictionary = k.crew[c]
	if i == cr.at:
		if displayed_station(c) != i:
			return _fit(font, "%s COMING" % cr.name, "COMING", width, 13)
		return _fit(font, "%s HERE" % cr.name, "HERE", width, 13)
	var cost: int = k.move_cost(c, i)
	if cost > cr.ap:
		return _fit(font, "TOO FAR", "FAR", width, 13)
	if cost == 0:
		return _fit(font, "FREE STEP", "FREE", width, 13)
	return _fit(font, "WALK %d AP" % cost, "%d AP" % cost, width, 13)


## The line under it: what END TURN does to this cook's stress, in words ("" when nothing changes).
func stress_change_line(font: Font, c: int, after: int, width: float) -> String:
	var delta := after - int(k.crew[c].stress)
	if delta == 0:
		return ""
	var tries: Array = ["%+d AT END TURN" % delta, "%+d AT END" % delta, "%+d END" % delta] if delta > 0 else ["%d IF IDLE" % delta, "%d IDLE" % delta, "%d REST" % delta]
	for t in tries:
		if font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.font_size(13)).x <= width:
			return t
	return tries.back()


## The words under a cook's stress meter, fitted to the gap (build 130, Blitzo: stacked cooks' "2/6 -2
## next" didn't say whose it was or when it lands). Stacked cooks carry their name; the change says
## when it happens: "+1 AT END" (END TURN adds it) or "-2 IF IDLE" (a rest takes it off).
func stress_line(font: Font, c: int, after: int, width: float) -> String:
	var cr: Dictionary = k.crew[c]
	var cap: int = maxi(1, k.stress_cap)
	var tired: bool = cr.stress >= k.stress_cap - 2
	var stacked := k.crew.any(func(o): return o != cr and not o.out and o.at == cr.at)
	var base := ("TIRED %d/%d" if tired else "STRESS %d/%d") % [cr.stress, cap]
	var named := "%s %d/%d" % [cr.name, cr.stress, cap]
	var tries: Array = ([named] if stacked else [base]) + ["%d/%d" % [cr.stress, cap]]
	for t in tries:
		if font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.font_size(14)).x <= width:
			return t
	return tries.back()


func pickable_tickets() -> int:
	return k.tickets.filter(func(t): return ticket_has_waiting(t)).size()


func ticket_has_waiting(t: Dictionary) -> bool:
	return not t.is_empty() and (t.items as Array).any(func(it): return it.state == "wait")


func _stress_seen() -> bool:
	if _stress_turn < 0 and k.crew.any(func(c): return not c.out and c.stress > 0):
		_stress_turn = k.turn
	return _stress_turn >= 0


func _spent_seen() -> bool:
	if _spent_turn < 0 and k.crew.any(func(c): return not c.out and c.ap <= 0):
		_spent_turn = k.turn
	return _spent_turn >= 0


## Follow the selected live order, or the earliest actual incomplete order when it disappears.
func guide_order() -> Dictionary:
	if k == null or not k.guided_opening or k.service != 1 or k.served > 0 or service_ended():
		return {}
	var orders := k.tickets.duplicate()
	orders.sort_custom(func(a, b): return a.time < b.time)
	var picked := k.ticket(pick_tid)
	if not picked.is_empty():
		var tracked_ix := pick_ix if pick_ix >= 0 else (_guide_pick_ix if _guide_pick_tid == pick_tid else -1)
		if tracked_ix >= 0 and tracked_ix < picked.items.size() and picked.items[tracked_ix].state != "served":
			var it: Dictionary = picked.items[tracked_ix]
			return {"ticket": picked, "item": it, "station": Kitchen.DISHES[it.dish].st}
		orders.erase(picked)
		orders.push_front(picked)
	for t in orders:
		for it in t.items:
			if it.state != "served":
				return {"ticket": t, "item": it, "station": Kitchen.DISHES[it.dish].st}
	return {}


## Prefer the selected runner, then any eligible cook already at the pass.
func guide_runner() -> int:
	var order := guide_order()
	if order.is_empty():
		return -1
	if k.action_here(sel, false) == "RUN":
		return sel
	for c in k.crew.size():
		if k.action_here(c, false) == "RUN":
			return c
	return -1


## If nobody can RUN yet, find a cook who can actually reach the pass this turn.
func guide_pass_actor() -> int:
	var order := guide_order()
	if order.is_empty():
		return -1
	var runner := guide_runner()
	if runner >= 0:
		return runner
	if order.item.state != "carried":
		return -1
	if _can_walk(sel, Kitchen.PASS_IX):
		return sel
	for c in k.crew.size():
		if _can_walk(c, Kitchen.PASS_IX):
			return c
	return -1


# Auto-select at a new final-step opportunity, not on every refresh/manual tap.
var _guided_actor_key := ""

func _sync_guide_actor(allow_select := true) -> void:
	var order := guide_order()
	var actor := guide_pass_actor()
	var key := "" if actor < 0 else "%d:%d:%s:%s" % [order.ticket.id, order.ticket.items.find(order.item), order.item.state, "RUN" if guide_runner() >= 0 else "WALK"]
	if allow_select and not key.is_empty() and key != _guided_actor_key:
		sel = actor
	_guided_actor_key = key


func guide_step() -> int:
	var order := guide_order()
	if order.is_empty():
		return 4
	if guide_runner() >= 0:
		return 3
	match order.item.state:
		"wait": return 0
		"cooking": return 1
		"carried": return 3 if guide_runner() >= 0 or (guide_pass_actor() < 0 and k.crew[sel].at == Kitchen.PASS_IX) else 2
	return 4


## Pick a cook who can perform the next step now, or reach it with enough AP to act.
func guide_work_actor() -> int:
	var order := guide_order()
	var step := guide_step()
	if order.is_empty() or step >= 2:
		return -1
	var st: int = order.station
	var pan: Dictionary = k.pans[st]
	var needed := "PLATE" if not pan.is_empty() else "FIRE"
	var candidates: Array[int] = [sel]
	for c in k.crew.size():
		if c != sel:
			candidates.append(c)
	# A dish cooking does not mean the whole line must wait: point to a
	# different cook's available productive action while its timer counts down.
	if not pan.is_empty() and pan.left > 0:
		for c in candidates:
			if k.action_here(c, false) in ["FIRE", "PLATE", "PREP"]:
				return c
		return -1
	for c in candidates:
		if k.crew[c].at == st and k.action_here(c, false) == needed:
			return c
		if _can_walk(c, st) and k.crew[c].ap - k.move_cost(c, st) >= (0 if k.is_free(c, needed) else 1):
			return c
	return -1


func guide_actor() -> int:
	return guide_pass_actor() if guide_step() >= 2 else guide_work_actor()


func guide_target() -> String:
	var order := guide_order()
	if order.is_empty():
		return ""
	var step := guide_step()
	var actor := guide_actor()
	if actor < 0:
		return "END"
	if actor != sel:
		return "COOK"
	var st: int = order.station if step < 2 else Kitchen.PASS_IX
	if step < 2 and not k.pans[st].is_empty() and k.pans[st].left > 0:
		return "ACT" # the alternate action is already at this cook's station
	return "ACT" if k.crew[sel].at == st else Kitchen.STATIONS[st]


## What the rail says when no ticket is up (Blitzo build 153), or "" when it isn't empty.
func rail_clear_text() -> String:
	if k == null or service_ended() or not k.tickets.is_empty():
		return ""
	return "RAIL CLEAR: NEXT ORDER BELOW" if not k.incoming.is_empty() else "RAIL CLEAR: ALL ORDERS OUT"


## The guided Monday's key to the two numbers it uses, shown under its step banner, or "".
func guide_legend() -> String:
	if guide_cue().is_empty():
		return ""
	return "KEY\nBLUE NUMBER\nON A COOK =\nMOVES LEFT\n\n2T = 2 TURNS\nTO COOK"


## Text names the exact next tap even without color; size follows the accessibility setting.
func guide_cue() -> String:
	var order := guide_order()
	if order.is_empty():
		return ""
	var step := guide_step()
	var target := guide_target()
	var runner := guide_runner()
	if runner >= 0:
		return ("4/4 %s: TAP RUN" if runner == sel else "4/4 TAP %s, THEN RUN") % k.crew[runner].name
	var actor := guide_actor()
	if step < 2:
		var pan: Dictionary = k.pans[order.station]
		if not pan.is_empty() and pan.left > 0:
			if target == "COOK":
				return "%d/4 COOKING: TAP %s, THEN %s" % [step + 1, k.crew[actor].name, k.action_here(actor, false)]
			if target == "ACT":
				return "%d/4 COOKING: TAP %s" % [step + 1, k.action_here(actor, false)]
			return "%d/4 COOKING %dT: TAP END TURN" % [step + 1, pan.left]
		var verb := "PLATE" if not pan.is_empty() else "FIRE"
		if target == "COOK":
			return "%d/4 TAP %s, THEN %s" % [step + 1, k.crew[actor].name, verb if k.crew[actor].at == order.station else Kitchen.STATIONS[order.station]]
		if target == "END":
			return "%d/4 NEED MOVES: TAP END TURN" % (step + 1)
		return "%d/4 %s T%d: TAP %s" % [step + 1, verb, order.ticket.table, verb if target == "ACT" else target]
	if target == "COOK":
		return "3/4 TAP %s, THEN PASS" % k.crew[actor].name
	return "3/4 WALK TO PASS: TAP %s" % ("END TURN" if target == "END" else target)


## Context comes from the saved ticket flags, so it appears on the first actual
## cross-prep order and survives Continue without a new tutorial/save flag.
func cross_prep_order() -> Dictionary:
	if service_ended() or k.event != "prep":
		return {}
	var orders := k.tickets.duplicate()
	orders.sort_custom(func(a, b): return a.time < b.time)
	var picked := k.ticket(pick_tid)
	if not picked.is_empty():
		orders.erase(picked)
		orders.push_front(picked)
		if pick_ix >= 0 and pick_ix < picked.items.size():
			var it: Dictionary = picked.items[pick_ix]
			if it.state == "wait" and (it.has("needs") or (it.get("prepped", false) and Kitchen.PREP_FOR.has(it.dish))):
				return {"t": picked, "item": it}
	# Keep the just-prepared dish actionable until FIRE, even across reload.
	for prepared in [true, false]:
		for t in orders:
			for it in t.items:
				if it.state == "wait" and ((it.get("prepped", false) and Kitchen.PREP_FOR.has(it.dish)) if prepared else it.has("needs")):
					return {"t": t, "item": it}
	return {}


func cross_prep_cue() -> String:
	var order := cross_prep_order()
	if order.is_empty():
		return ""
	var it: Dictionary = order.item
	var dest := Kitchen.station_of(it.dish)
	if it.has("needs"):
		var src := int(it.needs)
		# Build 130: the station's own dish fires before its PREP when it is as urgent (Kitchen.action_here).
		# Say so while the picked cook stands there, so the cue never contradicts the button.
		if sel >= 0 and sel < k.crew.size() and not k.crew[sel].out and k.crew[sel].at == src and k.action_here(sel, false) == "FIRE":
			return "T%d %s: %s FIRES FIRST, THEN PREP" % [order.t.table, it.dish, Kitchen.STATIONS[src]]
		return "T%d %s: %s, THEN FIRE AT %s" % [order.t.table, it.dish, prep_words(it), dest]
	return "T%d %s: %s READY, NOW FIRE AT %s" % [order.t.table, it.dish, str(Kitchen.PREP_FOR.get(it.dish, ["", "PREP"])[1]), dest]   # (cross_prep_order skips unpaired dishes)


## One way to say a cross-prep dish everywhere (Dec 1, Duff): the ingredient, where it's prepped,
## and (on tickets, in the title) where the dish fires. "PREP BLUE CHEESE AT COLD".
func prep_words(it: Dictionary) -> String:
	return "PREP %s AT %s" % [Kitchen.prep_name(it), Kitchen.STATIONS[int(it.needs)]] if it.has("needs") else ""


func cross_prep_station() -> int:
	var order := cross_prep_order()
	return -1 if order.is_empty() else int(order.item.get("needs", Kitchen.DISHES[order.item.dish].st))


func guide_font_size(font: Font, width: float) -> int:
	var size := mini(UI.font_size(18), 24)
	while size > 12 and font.get_string_size(guide_cue(), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
		size -= 1
	return size


func service_ended() -> bool:
	return over or between or k == null or k.done


## Remaining cooking work, not wall clock: parallel stations may finish faster.
func dish_turns(t: Dictionary, it: Dictionary) -> int:
	if it.state in ["carried", "served"]:
		return 0
	if it.state == "cooking":
		for pan in k.pans:
			if not pan.is_empty() and pan.dish == it.dish and (pan.tid == t.id or pan.get("more", []).has(t.id)):
				return int(pan.left)
	return k.cook_time(it.dish)


func ticket_cook_total(t: Dictionary) -> int:
	var total := 0
	for it in t.items:
		total += dish_turns(t, it)
	return total


func _coach_next() -> void:
	if burn_warning != null and not burn_warning.text.is_empty() and field.size.x < 900:
		return
	if k != null and (guide_step() < 4 or not cross_prep_cue().is_empty()):
		return # The first-ticket checklist replaces generic prompts.
	if k == null or paused or over or between or is_instance_valid(twist_box):
		return
	for ch in get_children():   # a stale COOK FIRST goes wherever it sits among the hints (build 130 review)
		if ch.name == "Coach_pick" and pickable_tickets() < 2 and not ch.is_queued_for_deletion():
			ch.queue_free()
	for ch in get_children():
		if ch.name.begins_with("Coach_") and not ch.is_queued_for_deletion():
			# A hint the player hasn't acted on in COACH_TURNS turns retires, so it never parks over
			# the line all night (RUSH IT sat through two services in the blind review).
			if k.turn - int(ch.get_meta("turn", k.turn)) >= COACH_TURNS and ch.has_method("retire"):
				ch.retire()
			elif ch.name == "Coach_pick" and pickable_tickets() < 2 and not ch.is_queued_for_deletion():
				ch.queue_free()   # build 130: stale once fewer than two orders have anything left to pick
			return
	for st in _coach_steps():
		if _coached.get(st[0], false):
			continue
		if Coach.seen(st[0]) or st[3].call():
			_coached[st[0]] = true
			continue
		if st[2].call():
			var c := Coach.teach(self, st[0], st[1], st[3])
			if c != null:
				# A hint created while a sheet is open belongs behind the modal, not over its tickets.
				# Keep normal sibling ordering so pause/settings can still stack above All Orders.
				for child in get_children():
					if child.is_in_group("sheet"):
						move_child(c, child.get_index())
						break
				c.set_meta("turn", k.turn)   # in the gap between the NEXT line and the stations, in pixels: a taller
				# phone (web, 9:19.5) stretches the canvas, and a fraction of its height landed on the station names
				c.anchor_top = 0.0
				c.anchor_bottom = 0.0
				c.add_theme_font_size_override("font_size", 19)
				c.add_theme_constant_override("outline_size", 3)
				c.offset_top = station_rect(0).position.y - 28.0   # the field sits at the origin; fits the gap under the NEXT bar
				c.offset_bottom = c.offset_top + 24.0
		return


# Layout, in field coordinates. Rail on top, the line in the middle, crew under their stations.
## The rail's tickets, most urgent first: the order the cards are drawn in.
func rail_tickets() -> Array:
	var shown: Array = k.tickets.duplicate()
	shown.sort_custom(func(a, b): return a.time < b.time)
	if rail_off >= shown.size():
		rail_off = 0   # the page emptied out: back to the most urgent
	return shown.slice(rail_off) if rail_off > 0 else shown


var rail_off := 0         # first rail card shown: tap the +N MORE badge to page past the first four
var _more_rect := Rect2()  # where that badge was drawn, for the tap


func ticket_rect(i: int) -> Rect2:
	var pad := 10.0
	var cw := (field.size.x - pad * 5.0) / 4.0
	return Rect2(pad + i * (cw + pad), _rail_y(), cw, 210.0 + rail_extra())



## The row of ticket card i under point p (the dish list drawn in _draw_field), or -1.
func dish_at(i: int, p: Vector2) -> int:
	var rail := rail_tickets()
	if i >= rail.size():
		return -1
	var r := ticket_rect(i)
	for ix in rail[i].items.size():
		if Rect2(r.position.x, r.position.y + DISH_ROW0 + ix * dish_row_height(), r.size.x, dish_row_height()).has_point(p):
			return ix
	return -1


const DISH_ROW0 := 46.0   # first dish row's top inside a ticket card (its text baseline is 20 lower)
const DISH_ROW := 35.0
const WIDE_CARD := 300.0  # a rail card at least this wide (landscape/desktop) puts dish + state on one line


# Make more room for large ticket type without moving the cooks into the thumb buttons.
func rail_extra() -> float:
	return maxf(0.0, (UI.font_size(100) - 100) * 1.2)


func dish_row_height() -> float:
	return DISH_ROW + rail_extra() / 4.0


func rush_height() -> float:
	return 110.0 if UI.font_size(100) > 100 else 96.0


## Fit the requested accessibility scale to its real text box, not a magic fixed font cap.
func fit_scaled_text(font: Font, value: String, box: Vector2, base: int) -> int:
	var lines := value.split("\n")
	var size := UI.font_size(base)
	while size > 8:
		var fits := font.get_height(size) * lines.size() <= box.y
		for line in lines:
			fits = fits and font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= box.x
		if fits:
			break
		size -= 1
	return size


## Measure wrapped button words before selecting a font, including fixed line breaks.
func button_text_fits(font: Font, value: String, box: Vector2, size: int) -> bool:
	var rows := 0
	for paragraph in value.split("\n"):
		var line := ""
		for word in paragraph.split(" ", false):
			if font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > box.x:
				return false
			var joined := word if line.is_empty() else line + " " + word
			if font.get_string_size(joined, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > box.x:
				rows += 1
				line = word
			else:
				line = joined
		rows += 1
	return rows * font.get_height(size) <= box.y


func fit_button_text(b: Button, bounds: Vector2, base: int) -> void:
	var font := b.get_theme_font("font")
	var margins := b.get_theme_stylebox("normal").get_minimum_size()
	var room := bounds - margins - Vector2(4, 4)
	var size := UI.font_size(base)
	while size > 8 and not button_text_fits(font, b.text, room, size):
		size -= 1
	b.add_theme_font_size_override("font_size", size)
	if b == act_btn or b == end_btn:   # the two corner buttons fitted to 176x96 (Blitzo build 150: keep the scope narrow)
		# Dec 1 (Blitzo build 149): a wrapped label grew the button (to 156) and it never shrank back once the
		# font fit, so the action button covered the cook's STRESS plate. Snap it back to its fitted height.
		_snap_height.call_deferred(b, bounds.y)   # deferred: the min-size cache updates after this frame


func _snap_height(b: Button, h: float) -> void:
	if not is_instance_valid(b):
		return
	var want := maxf(h, b.get_combined_minimum_size().y)
	if absf(b.size.y - want) > 0.5:
		b.offset_top = b.offset_bottom - want - 1.0   # a changed value so the size is recomputed with the new min
		b.offset_top = b.offset_bottom - want


func fit_rush_text() -> void:
	fit_button_text(rush_btn, Vector2(124, rush_height()), 18)


func ticket_text_line(kind: String, value: String, box: Rect2, base: int, item := -1) -> Dictionary:
	return {"kind": kind, "text": value, "box": box, "size": fit_scaled_text(ThemeDB.fallback_font, value, box.size, base), "item": item}


## All measured timing rows use these same non-overlapping regions for drawing and tests.
func ticket_accessibility_layout(r: Rect2, t: Dictionary) -> Array:
	var lines: Array = []
	if t.id == urgent_tid():
		lines.append(ticket_text_line("next", "NEXT WALK", Rect2(r.position + Vector2(2, -23), Vector2(r.size.x - 4, 22)), 11))
	for n in t.items.size():
		var it: Dictionary = t.items[n]
		var y: float = r.position.y + DISH_ROW0 + n * dish_row_height()
		# Blitzo build 154: a pan that's up still read "SCAMPI 0T / COOKING" on its ticket. Up = no turns, PLATE.
		var up: bool = it.state == "cooking" and dish_turns(t, it) <= 0
		var title: String = it.dish + (" %dT" % dish_turns(t, it) if not service_ended() and it.state in ["wait", "cooking"] and not up else "")
		# Build 135 (Blitzo: late tickets were hard to read): the station line gets more of the row and
		# shorter words, so it fits a size you can read on a busy rail.
		var sub: String = "UP: PLATE" if up else {"wait": Kitchen.station_of(it.dish), "cooking": "COOKING", "carried": "ON PASS", "served": "SERVED"}[it.state]
		if it.state == "wait" and (it.has("needs") or (it.get("prepped", false) and Kitchen.PREP_FOR.has(it.dish))):
			# Dec 1 (Duff): ingredient, its station and the dish's station on the card. Two lines: one won't
			# fit a 122 px card above 8 px. The title carries where it fires; the line under it, the prep.
			title += " >" + Kitchen.station_of(it.dish)
			sub = ("%s: %s" % [Kitchen.prep_name(it), Kitchen.STATIONS[int(it.needs)]]) if it.has("needs") else "%s READY" % Kitchen.PREP_FOR[it.dish][1]
		if r.size.x >= WIDE_CARD:
			# Dec 1 (Blitzo build 145): on landscape/desktop a card is ~400 wide but the two stacked lines
			# stayed 15/13. Side by side, each line gets the whole row height, so the text can grow.
			var dish_w := (r.size.x - 18) * 0.58
			var row_h := dish_row_height() - 2
			lines.append(ticket_text_line("dish", title, Rect2(r.position.x + 6, y, dish_w, row_h), 22, n))
			lines.append(ticket_text_line("state", sub, Rect2(r.position.x + 12 + dish_w, y, r.size.x - 18 - dish_w, row_h), 19, n))
			continue
		var title_h := 18.0 + rail_extra() / 6.0
		lines.append(ticket_text_line("dish", title, Rect2(r.position.x + 6, y, r.size.x - 12, title_h), 15, n))
		lines.append(ticket_text_line("state", sub, Rect2(r.position.x + 6, y + title_h, r.size.x - 12, dish_row_height() - title_h), 13, n))
	if t.big and not service_ended():
		lines.append(ticket_text_line("total", "COOK TOTAL %dT" % ticket_cook_total(t), Rect2(r.position.x + 2, r.end.y - 23, r.size.x - 4, 22), 11))
	return lines


func draw_ticket_line(f: Control, font: Font, line: Dictionary, col: Color, centered := false) -> void:
	var r: Rect2 = line.box
	var fs: int = line.size
	f.draw_string(font, r.position + Vector2(0, (r.size.y - font.get_height(fs)) / 2.0 + font.get_ascent(fs)), line.text, HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT, r.size.x, fs, col)


func _rail_y() -> float:
	return 30.0 + UI.MIN_TOUCH + 70.0


## Open stations share the width; a closed one is a narrow slot (8.5 plan #4, IGN build 89: 75 px
## stations were fiddly to hit, and in service 1 two closed stations took two fifths of the line).
const CLOSED_W := 0.42   # a closed station's share of an open one's width


func station_rect(i: int) -> Rect2:
	var w := field.size.x
	var n := Kitchen.STATIONS.size()
	var pad := 8.0
	var shares: Array = []
	var total := 0.0
	for j in n:
		var sh := 1.0 if k == null or k.is_open(j) else CLOSED_W
		shares.append(sh)
		total += sh
	var unit := (w - pad * (n + 1.0)) / total
	var x := pad
	for j in i:
		x += shares[j] * unit + pad
	var y := _rail_y() + 300.0 + rail_extra()
	return Rect2(x, y, shares[i] * unit, 170.0 - rail_extra())


## Where a tap counts as this station: its whole column, gaps split with the neighbours,
## no invisible strip above the visible station (accidental drag-release guard).
func station_hit(i: int) -> Rect2:
	var r := station_rect(i)
	return Rect2(r.position.x - 4.0, r.position.y, r.size.x + 8.0, r.size.y)


func cook_pos(c: int) -> Vector2:
	var r := station_rect(k.crew[c].at)
	if k.crew[c].out:
		return Vector2(r.get_center().x, r.end.y + 60.0)
	# Allocate space for the entire line, not just cooks sharing a station.
	# The face, AP badge, plate and hit box all fit within the spacing.
	var active: Array[int] = []
	for i in k.crew.size():
		if not k.crew[i].out:
			active.append(i)
	active.sort_custom(func(a, b): return k.crew[a].at < k.crew[b].at or (k.crew[a].at == k.crew[b].at and a < b))
	var gap := minf(124.0, (field.size.x - 112.0) / maxf(1.0, active.size() - 1))
	var positions: Array[float] = []
	for i in active.size():
		var x := station_rect(k.crew[active[i]].at).get_center().x
		positions.append(maxf(x, 56.0 if i == 0 else positions[i - 1] + gap))
	for i in range(active.size() - 1, -1, -1):
		positions[i] = minf(positions[i], field.size.x - 56.0 if i == active.size() - 1 else positions[i + 1] - gap)
	return Vector2(positions[active.find(c)], r.end.y + 60.0)


## Each cook has a separate anchor within the assigned station, even at a crowded PASS.
## Stagger the horizontal lanes so branches to displaced portraits do not hide one another.
func displayed_station(c: int) -> int:
	if cook_moving(c):
		return _settled_station.get(c, k.crew[c].at)
	return k.crew[c].at


func cook_station_link(c: int, destination := false) -> PackedVector2Array:
	var station: int = k.crew[c].at if destination else displayed_station(c)
	var r := station_rect(station)
	var pos := cook_visual_pos(c)
	var members: Array[int] = []
	for i in k.crew.size():
		var assigned: int = k.crew[i].at if destination else displayed_station(i)
		if not k.crew[i].out and assigned == station:
			members.append(i)
	var rank := members.find(c)
	var spacing := minf(28.0, (r.size.x - 24.0) / maxf(1.0, members.size() - 1))
	var anchor := r.get_center().x + (rank - (members.size() - 1) / 2.0) * spacing
	if destination:
		# Route station-to-station in the unused strip below every action label.
		# Use the near corner so a cook already at the destination keeps its own initial.
		var origin := cook_station_link(c)[0]
		var corner := r.position.x + 6.0 if origin.x < anchor else r.end.x - 6.0
		var lane := r.end.y - 5.0
		return PackedVector2Array([Vector2(corner, r.end.y), Vector2(corner, lane),
			Vector2(origin.x, lane), origin])
	var joint := r.end.y + 4.0 + rank * 10.0
	return PackedVector2Array([Vector2(anchor, r.end.y),
		Vector2(anchor, joint), Vector2(pos.x, joint), Vector2(pos.x, pos.y - 40.0)])


func _draw_pending_route(f: Control, c: int) -> void:
	var route := cook_station_link(c, true)
	f.draw_line(route[0], route[1], cook_link_color(c), 4.0)
	f.draw_dashed_line(route[1], route[2], cook_link_color(c), 4.0, 9.0, true, true)
	f.draw_line(route[2], route[3], cook_link_color(c), 4.0)


func pass_table_label(ticket: Dictionary) -> String:
	return ("!T%d" if ticket.time <= 2 else "T%d") % ticket.table


func pan_food_circle(r: Rect2, status_bottom: float) -> Rect2:
	var bottom := r.end.y - 38.0
	var radius := minf((bottom - status_bottom) / 2.0 - 2.0, 36.0)
	var center := Vector2(r.get_center().x, (status_bottom + bottom) / 2.0)
	return Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)


func pass_rows(r: Rect2, has_action: bool) -> Array[Rect2]:
	# The selected station never has a third walk-cost line. Other stations
	# reserve that header line but have no action button at their foot.
	var top := r.position.y + (40.0 if has_action else 56.0)
	var bottom := r.end.y - (38.0 if has_action else 10.0)
	var cell := minf(16.0, floorf((bottom - top) / 3.0))
	var art := Rect2(r.position.x + 4, top, r.size.x - 8, cell)
	var ids := Rect2(art.position + Vector2.DOWN * cell, art.size)
	var summary := Rect2(ids.position + Vector2.DOWN * cell, Vector2(ids.size.x, minf(25, bottom - ids.end.y)))
	return [art, ids, summary]


func cook_link_color(c: int) -> Color:
	# Identity, not state: the matching initial at the station is the non-colour cue.
	return UI.key(["info", "warn", "good"][c % 3])


const COOK_R := 36.0         # 72 wide: the touch rule


# One owner per gesture. Native touch is handled directly; Godot's emulated mouse
# events remain enabled for normal UI buttons but must not repeat field commands.
const DRAG_THRESHOLD := 18.0
var _pointer := -2  # -2 none, -1 mouse, >=0 touch index
var _press_pos := Vector2.ZERO
var _drag_pos := Vector2.ZERO
var _press_cook := -1
var _press_cook_zone := false
var _press_rail := false
var _dragging := false


func _cancel_gesture() -> void:
	_pointer = -2
	_press_cook = -1
	_press_rail = false
	_dragging = false
	if is_instance_valid(field):
		field.queue_redraw()


func _field_input(e: InputEvent) -> void:
	if paused or over or between:
		_cancel_gesture()
		return
	if e.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if e is InputEventScreenTouch:
		if e.canceled:
			if _pointer == e.index:
				_cancel_gesture()
		elif e.pressed:
			_begin_gesture(e.index, e.position)
		else:
			_end_gesture(e.index, e.position)
	elif e is InputEventScreenDrag:
		_move_gesture(e.index, e.position)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_begin_gesture(-1, e.position)
		else:
			_end_gesture(-1, e.position)
	elif e is InputEventMouseMotion:
		_move_gesture(-1, e.position)


# Capture motion and release from the owning pointer even when it leaves the field
# or crosses a HUD button. Only a field press can initiate a command.
func _input(e: InputEvent) -> void:
	if _pointer == -2 or not is_instance_valid(field):
		return
	if e.device == InputEvent.DEVICE_ID_EMULATION:
		return
	var owned := false
	if e is InputEventScreenTouch or e is InputEventScreenDrag:
		owned = e.index == _pointer and (e is InputEventScreenDrag or not e.pressed)
	elif e is InputEventMouseMotion or e is InputEventMouseButton:
		owned = _pointer == -1 and (e is InputEventMouseMotion or (e.button_index == MOUSE_BUTTON_LEFT and not e.pressed))
	if owned:
		var local: InputEvent = field.make_input_local(e)
		_field_input(local)
		get_viewport().set_input_as_handled()


func _begin_gesture(id: int, p: Vector2) -> void:
	if _pointer != -2:
		return
	_pointer = id
	_press_pos = p
	_drag_pos = p
	_press_cook = cook_at(p)
	_press_cook_zone = cook_zone(p)
	_press_rail = p.y >= _rail_y() and p.y < ticket_rect(0).end.y


func _move_gesture(id: int, p: Vector2) -> void:
	if _pointer != id:
		return
	_drag_pos = p
	if _press_cook >= 0 and p.distance_to(_press_pos) >= DRAG_THRESHOLD:
		_dragging = true
	field.queue_redraw()


func _end_gesture(id: int, p: Vector2) -> void:
	if _pointer != id:
		return
	_move_gesture(id, p)
	var c := _press_cook
	var press_cook_zone := _press_cook_zone
	var dragged := _dragging
	var delta := p - _press_pos
	var swipe := _press_rail and absf(delta.x) >= 45.0 and absf(delta.x) > absf(delta.y)
	var short_tap := p.distance_to(_press_pos) < DRAG_THRESHOLD
	var start_station := station_at(_press_pos)
	var end_station := station_at(p)
	_cancel_gesture()
	if swipe:
		if delta.x < 0 and rail_tickets().size() > 4:
			rail_off += 4
		elif delta.x > 0:
			rail_off = maxi(0, rail_off - 4)
		_after_move()
	elif dragged:
		var i := station_at(p)
		if i >= 0 and _can_walk(c, i):
			var before := _snap()
			sel = c
			if k.move(c, i):
				_sync_guide_actor(false)
				_undo = before
				_acted()
				return
		if _end_armed:   # a drag that moved nobody clears an armed END TURN confirm (Blitzo builds 150-151: only then,
			_refresh_hud()   # and only the HUD: no save, no music, no guide step beyond what any refresh does)
	elif short_tap:
		if c >= 0 and not k.crew[c].out:
			_select_cook(c)
		elif not press_cook_zone and not cook_zone(p) and (end_station < 0 or start_station == end_station):
			tap(p)


func station_at(p: Vector2) -> int:
	for i in Kitchen.STATIONS.size():
		if station_hit(i).has_point(p):
			return i
	return -1


func _can_walk(c: int, i: int) -> bool:
	return c >= 0 and c < k.crew.size() and k.can_act(c, "MOVE") and k.is_open(i) and k.crew[c].at != i and k.move_cost(c, i) <= k.crew[c].ap


func cook_visual_pos(c: int) -> Vector2:
	var pos: Vector2 = _cook_draw.get(c, cook_pos(c))
	# Portraits can cross while walking. Allocate each an independent visual/hit lane
	# in current draw order, using destination order only to break exact ties.
	if not k.crew[c].out:
		var active: Array[int] = []
		for i in k.crew.size():
			if not k.crew[i].out:
				active.append(i)
		active.sort_custom(func(a, b):
			var ax: float = _cook_draw.get(a, cook_pos(a)).x
			var bx: float = _cook_draw.get(b, cook_pos(b)).x
			return ax < bx or (is_equal_approx(ax, bx) and cook_pos(a).x < cook_pos(b).x))
		var gap := minf(116.0, (field.size.x - 112.0) / maxf(1.0, active.size() - 1))
		var xs: Array[float] = []
		for i in active.size():
			var x: float = _cook_draw.get(active[i], cook_pos(active[i])).x
			xs.append(maxf(x, 56.0 if i == 0 else xs[i - 1] + gap))
		for i in range(active.size() - 1, -1, -1):
			xs[i] = minf(xs[i], field.size.x - 56.0 if i == active.size() - 1 else xs[i + 1] - gap)
		pos.x = xs[active.find(c)]
	var cr: Dictionary = k.crew[c]
	if not _settings.get_value("low_graphics") and not cr.out:
		var tt := Time.get_ticks_msec() / 1000.0
		if cr.acted and cr.ap > 0:
			pos.y += sin(tt * 7.0 + c * 1.7) * 3.0
		if Time.get_ticks_msec() < int(_flinch.get(c, 0)):
			pos.x += sin(tt * 70.0) * 5.0
	return pos


# Crew atlas uses four columns for walk and two for other states. Rows: idle, walk, work, serve, rest.
func crew_frame(c: int) -> int:
	var cr: Dictionary = k.crew[c]
	if _cook_draw.get(c, cook_pos(c)).distance_to(cook_pos(c)) > 2.0:
		return 1
	var recent: Array = _crew_action.get(c, [])
	if not recent.is_empty() and Time.get_ticks_msec() < int(recent[1]):
		return 3 if recent[0] in ["PLATE", "RUN"] else 2
	if cr.ap <= 0 or cr.stress >= k.stress_cap - 2:
		return 4
	return 2 if cr.acted else 0


func cook_nameplate(c: int) -> String:
	var cr: Dictionary = k.crew[c]
	var moving: bool = _cook_draw.get(c, cook_pos(c)).distance_to(cook_pos(c)) > 2.0
	return "%s L%d %s%s" % [cr.name, (cr.perks as Array).size() + 1, "TO " if moving else "/ ", Kitchen.STATIONS[cr.at]]


# A small buffer around portraits absorbs ambiguous gaps instead of issuing a walk.
func cook_zone(p: Vector2) -> bool:
	for c in k.crew.size():
		if not k.crew[c].out and Rect2(cook_visual_pos(c) - Vector2(62, 55), Vector2(124, 123)).has_point(p):
			return true
		if not k.crew[c].out and cook_moving(c) and Rect2(cook_settled_pos(c) - Vector2(62, 55), Vector2(124, 123)).has_point(p):
			return true   # a walking cook's landing spot never becomes a station tap under the finger
	return false


func cook_at(p: Vector2) -> int:
	var best := -1
	var distance := INF
	var second := INF
	for c in k.crew.size():
		if k.crew[c].out:
			continue
		var pos := cook_visual_pos(c)
		var d := absf(pos.x - p.x)
		if Rect2(pos - Vector2(55, 55), Vector2(110, 123)).has_point(p):
			if d < distance:
				second = distance
				best = c
				distance = d
			else:
				second = minf(second, d)
	if best >= 0:
		return best if second - distance > 8.0 else -1
	# Build 130 (Blitzo): a walking portrait slid out from under the finger. Where it is heading
	# is that cook's target too, unless another portrait is drawn there (then nobody: ambiguous).
	return cook_heading_to(p)


## The one walking cook whose settled spot (where the portrait is going) holds p, or -1.
func cook_heading_to(p: Vector2) -> int:
	var hit := -1
	for c in k.crew.size():
		if k.crew[c].out or not cook_moving(c):
			continue
		if Rect2(cook_settled_pos(c) - Vector2(55, 55), Vector2(110, 123)).has_point(p):
			if hit >= 0:
				return -1
			hit = c
	return hit


func cook_moving(c: int) -> bool:
	return _cook_draw.has(c) and (_cook_draw[c] as Vector2).distance_to(cook_pos(c)) > 2.0


## Where cook c's portrait comes to rest: its lane once every walk has finished.
func cook_settled_pos(c: int) -> Vector2:
	var keep := _cook_draw
	_cook_draw = {}
	var pos := cook_visual_pos(c)
	_cook_draw = keep
	return pos


func _select_cook(c: int) -> void:
	sel = c
	_sync_guide_actor(false)
	get_node("/root/Audio").sfx("click")
	_acted()   # CONTINUE keeps the cook you picked, before they've moved too (Vig, build 184)


## A tap at a point on the field (also used by the autoplay bot).
func tap(p: Vector2) -> void:
	if _more_rect.has_area() and _more_rect.has_point(p):
		open_rail()
		return
	var rail := rail_tickets()
	for i in mini(rail.size(), 4):
		if ticket_rect(i).has_point(p):   # pick this table to cook first; tap again to unpick
			# A tap on a waiting dish's row picks that exact dish (Duff, Nov 25: "tap a dish").
			var ix := dish_at(i, p)
			if ix >= 0 and rail[i].items[ix].state == "wait":
				var same: bool = pick_tid == rail[i].id and pick_ix == ix
				pick_tid = 0 if same else rail[i].id
				pick_ix = -1 if same else ix
			else:
				pick_tid = 0 if pick_tid == rail[i].id else rail[i].id
				pick_ix = -1
				_guide_pick_ix = -1
			get_node("/root/Audio").sfx("click")
			_after_move()
			return
	var cook := cook_at(p)
	if cook >= 0:
		_select_cook(cook)
		return
	if cook_zone(p):
		return
	var i := station_at(p)
	if i < 0:
		return
	if not k.is_open(i):
		if note != null:
			note.text = "%s OPENS IN SERVICE %d" % [Kitchen.STATIONS[i], Kitchen.OPENS[i]]
		return
	if k.crew[sel].at == i:
		_here_feedback(i)   # actions are committed only through the contextual button; say so (build 130)
		return
	if _move_undoable(sel, i):
		_sync_guide_actor(false)
		get_node("/root/Audio").sfx("click")
		_acted()
	else:
		_too_far(i)


## The picked cook's move at their own empty station, shown on it before any tap ("FIRE BELOW"), or "".
## A station with a pan keeps its own UP!/PLATE NOW plate.
func here_action_cue(i: int) -> String:
	if k == null or service_ended() or sel < 0 or sel >= k.crew.size() or k.crew[sel].out or k.crew[sel].at != i:
		return ""
	if i < k.pans.size() and not k.pans[i].is_empty():
		return ""
	var a := k.action_here(sel, false)
	return "" if a == "" or a == "RUSH" else "%s BELOW" % a


## A tap on the station the picked cook already stands at: never an action, never AP, but never silent.
## Build 130 (Blitzo): tapping a pan before it was up did nothing and said nothing.
func _here_feedback(i: int) -> void:
	var cr: Dictionary = k.crew[sel]
	var pan := cooking_here(sel)
	var a := k.action_here(sel, false)
	var msg := ""
	var word := ""
	if not pan.is_empty():
		msg = "%s: %s NOT UP YET. PLATE IN %d" % [cr.name, pan.dish, int(pan.left)]
		word = "NOT READY"
	elif a != "":
		msg = "%s IS HERE: TAP %s BELOW" % [cr.name, a]
		word = "USE " + a
	else:
		msg = "%s IS ALREADY AT %s" % [cr.name, Kitchen.STATIONS[i]]
		word = "HERE"
	if note != null:
		note.text = msg
	var r := station_rect(i)
	_fx_text(Vector2(r.get_center().x, r.position.y - 6), word, UI.key("warn"), 22)
	if not pan.is_empty():
		get_node("/root/Audio").sfx("bad")
	field.queue_redraw()


## Inspect every active order and the NEXT demand without advancing the service.
func open_rail() -> void:
	var box := UI.sheet(self, 500)
	MenuArt.diner_sheet(box)
	box.add_child(UI.label("ALL ORDERS", 30, UI.ACCENT if UI.contrast() else MenuArt.PAPER))
	box.add_child(UI.label(next_line(ThemeDB.fallback_font, 440), 18, UI.DIM if UI.contrast() else MenuArt.PAPER))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 560
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	var orders: Array = k.tickets.duplicate()
	orders.sort_custom(func(a, b): return a.time < b.time)
	for i in orders.size():
		var t: Dictionary = orders[i]
		var parts: Array[String] = []
		for it in t.items:
			parts.append("%s (%dT) — %s" % [it.dish, dish_turns(t, it), ((prep_words(it) + " > " + Kitchen.station_of(it.dish)) if it.has("needs") else Kitchen.station_of(it.dish)) if it.state == "wait" else ("ON PASS" if it.state == "carried" else it.state.to_upper())])
		var b := UI.button("T%d  |  %d MIN%s\n%s" % [t.table, t.time, ("  URGENT" if t.time <= 2 else "") + ("  VIP" if t.get("vip", false) else ("  BIG" if t.big else "")), "\n".join(parts) + ("\nCOOK TOTAL %dT" % ticket_cook_total(t) if t.big else "")], func():
			pick_tid = t.id
			pick_ix = -1
			rail_off = (i / 4) * 4
			UI.close_sheet(box)
			_after_move(), 92)
		b.name = "Order_%d" % t.id
		b.add_theme_font_size_override("font_size", UI.font_size(18))
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		MenuArt.diner_button(b, true)
		if not UI.contrast() and t.time <= 2:
			for state in ["normal", "hover", "pressed", "focus"]:
				var ticket := b.get_theme_stylebox(state).duplicate() as StyleBoxFlat
				ticket.border_color = UI.key("bad")
				ticket.set_border_width_all(4)
				b.add_theme_stylebox_override(state, ticket)
		rows.add_child(b)
	var done_btn := UI.button("DONE", func(): UI.close_sheet(box))
	MenuArt.diner_button(done_btn)
	box.add_child(done_btn)


func _move_undoable(c: int, i: int) -> bool:
	var before := _snap()
	if k.move(c, i):
		_undo = before
		return true
	return false


func _snap() -> Dictionary:
	return {"k": k.to_dict(), "sel": sel, "pick_tid": pick_tid, "pick_ix": pick_ix, "guide_pick_tid": _guide_pick_tid, "guide_pick_ix": _guide_pick_ix}


## Take back the last move of this turn, once a turn (8.5 plan #4, IGN build 89: a mis-tap cost a move
## with no way back). END TURN can't be taken back: that's the turn's real commitment.
func undo() -> void:
	_cancel_gesture()
	if _undo.is_empty() or _undo_used or paused or over or between:
		return
	var back := Kitchen.new()
	if not back.from_dict(_undo.k):
		return
	k = back
	sel = int(_undo.sel)
	pick_tid = int(_undo.pick_tid)
	pick_ix = int(_undo.pick_ix)
	_guide_pick_tid = int(_undo.get("guide_pick_tid", 0))
	_guide_pick_ix = int(_undo.get("guide_pick_ix", -1))
	score = _night_before + k.served
	_undo = {}
	_undo_used = true
	_cook_draw = {}
	_settled_station.clear()
	_crew_action.clear()
	get_node("/root/Audio").sfx("click", 0.8)
	get_node("/root/Subs").cue("[Undo click]")
	UI.buzz(15)
	_acted()


## A walk that can't happen says why, on the station and in the status line (it used to do nothing).
func _too_far(i: int) -> void:
	var cr: Dictionary = k.crew[sel]
	if cr.out:
		return
	var need: int = k.move_cost(sel, i)
	var why := "%s: FREE WALK ONLY" % cr.name if cr.ap <= 0 and k.has_free_walk(sel) else ("%s: NO MOVES LEFT" % cr.name if cr.ap <= 0 else "TOO FAR: %s NEEDS %d MOVES, HAS %d" % [cr.name, need, cr.ap])
	if note != null:
		note.text = why
	var r := station_rect(i)
	_fx_text(Vector2(r.get_center().x, r.position.y - 6), "TOO FAR" if cr.ap > 0 else "NO MOVES", UI.key("bad"), 24)
	get_node("/root/Audio").sfx("click", 0.7)
	UI.buzz(30)
	if field != null:
		field.queue_redraw()


## Draw a texture inside a box, whole, keeping its shape (letterboxed, centred).
func _draw_fit(f: Control, tex: Texture2D, box: Rect2) -> void:
	var sz := tex.get_size()
	var sc := minf(box.size.x / sz.x, box.size.y / sz.y)
	var d := sz * sc
	f.draw_texture_rect(tex, Rect2(box.position + (box.size - d) / 2.0, d), false)


## Draw a texture filling a box, cropped to keep its shape.
func _draw_cover(f: Control, tex: Texture2D, box: Rect2) -> void:
	var sz := tex.get_size()
	var sc := maxf(box.size.x / sz.x, box.size.y / sz.y)
	var src := Rect2((sz - box.size / sc) / 2.0, box.size / sc)
	f.draw_texture_rect_region(tex, box, src)


## Cooks whose stress hits the cap if the turn ends now: the same sums as Kitchen.end_turn (a burn at
## their station +2, a worked cook +1 while a ticket will be red, an idle one rests).
func cooks_quitting() -> Array:
	var out: Array = []
	if service_ended():
		return out
	var wind: int = k.breaks
	for c in k.crew.size():
		if not k.crew[c].out and stress_after(c) >= k.stress_cap:
			if wind > 0:   # second wind: end_turn spends it on the first cook (crew order) who'd quit
				wind -= 1
				continue
			out.append(k.crew[c].name)
	return out


## The second wind would land on cook c if they hit the cap now: one is left and no cook before
## them in crew order (end_turn's order) hits the cap first (fresh-eyes PR #32).
func _wind_for(c: int) -> bool:
	if k.breaks <= 0:
		return false
	for i in c:
		if not k.crew[i].out and stress_after(i) >= k.stress_cap:
			return false
	return true


## Cooks who'd hit the cap but take five instead (second wind), in end_turn's order.
func cooks_breaking() -> Array:
	var out: Array = []
	if service_ended():
		return out
	for c in k.crew.size():
		if out.size() < k.breaks and not k.crew[c].out and stress_after(c) >= k.stress_cap:
			out.append(k.crew[c].name)
	return out


## Cook c's stress once the turn ends now (the meter shows the change before END TURN is pressed).
func stress_after(c: int, as_acted := false, emptied := -1) -> int:
	var cr: Dictionary = k.crew[c]
	var red := k.tickets.any(func(t): return t.time - 1 > 0 and t.time - 1 <= 2)
	var s: int = cr.stress
	if over or between or k.done:
		return s
	for i in k.pans.size():
		var p: Dictionary = k.pans[i]
		if not p.is_empty() and p.left <= 0 and p.sat >= k.burn_limit(p) and cr.at == i and i != emptied:
			s += k.burn_stress(c)
	return s + (1 if red else 0) + (1 if k.heat_turn() else 0) if (cr.acted or as_acted) else maxi(0, s - k.rest_recovery(c))


## Prefer full wording; compact the same ordered arrivals when space is tight, then show fewer of them.
func next_line(font: Font, width: float) -> String:
	if service_ended():
		return "SERVICE ENDED"
	var pv: Array = k.preview(3)
	if pv.is_empty():
		return "NEXT: no more tickets"
	var parts: Array[String] = []
	var compact: Array[String] = []
	for v in pv:
		var n: int = v.ticket.items.size()
		var what := "BIG table" if v.ticket.big else ("1 dish" if n == 1 else "%d dishes" % n)
		parts.append("%s in %d min" % [what, v["in"]])
		compact.append("%s %dm" % [what, v["in"]])
	var line := "NEXT: " + ", ".join(parts)
	var cnt := compact.size()
	while cnt > 0 and font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.font_size(18)).x > width:
		line = "NEXT: " + " · ".join(compact.slice(0, cnt))   # HUGE text: drop whole arrivals, a cut "10m" reads as "1"
		cnt -= 1
	return line


## A dark plate behind text that sits on art.
## The long label if it fits the width at this text size, else the short one.
func _fit(font: Font, long: String, short: String, width: float, size: int) -> String:
	return long if font.get_string_size(long, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.font_size(size)).x <= width else short


func _plate(f: Control, box: Rect2) -> void:
	f.draw_rect(box, Color(0, 0, 0, 0.62))


## 8.5 plan #3: the one table that walks first wears URGENT (build-84 review: a busy rail was
## unreadable). Only with two or more tickets on: one ticket is urgent by default. -1 = none.
func urgent_tid() -> int:
	if service_ended() or k.tickets.is_empty():
		return -1
	var lo: Dictionary = k.tickets[0]
	for t in k.tickets:
		if t.time < lo.time:
			lo = t
	return lo.id


## Dishes waiting to be fired at station i.
func waiting_at(i: int) -> int:
	var n := 0
	for t in k.tickets:
		for it in t.items:
			if it.state == "wait" and (int(it.get("needs", -1)) == i if it.has("needs") else Kitchen.DISHES[it.dish].st == i):
				n += 1   # a dish waiting on an ingredient counts where it's prepped, not where it cooks
	return n


## Somebody working stands at station i (a station with work and nobody there goes red: N WAITING).
func occupied_status(i: int) -> String:
	if i >= k.pans.size() or k.pans[i].is_empty():
		return ""
	var count := 0
	var duplicates := 0
	for t in k.tickets:
		for it in t.items:
			if it.state == "wait" and not it.has("needs") and Kitchen.DISHES[it.dish].st == i:
				count += 1
				if it.dish == k.pans[i].dish:
					duplicates += 1
	return "%d QUEUED (%d SAME)" % [count, duplicates] if duplicates > 0 else ("%d QUEUED" % count if count > 0 else "PAN BUSY")


func manned(i: int) -> bool:
	return k.crew.any(func(cr): return not cr.out and cr.at == i)


func _draw_field(f: Control) -> void:
	f.draw_rect(Rect2(Vector2.ZERO, f.size), UI.BG)
	_draw_cover(f, ART_BG, Rect2(Vector2.ZERO, f.size))
	f.draw_rect(Rect2(Vector2.ZERO, f.size), Color(UI.BG, 0.55))   # keeps text and pieces on top readable
	var font := ThemeDB.fallback_font
	var low: bool = _settings.get_value("low_graphics")
	var ink := UI.ink()
	# --- the rail: tickets on now, then what's coming next
	var y0 := _rail_y()
	var shown: Array = rail_tickets()
	var pad := 10.0
	var urgent := urgent_tid()
	var ticket_ink := ink if UI.contrast() else MenuArt.PAPER_INK
	var ticket_dim := UI.DIM if UI.contrast() else Color("4d4236")   # build 135: darker, read on cream at a glance
	for i in mini(shown.size(), 4):
		var t: Dictionary = shown[i]
		var r := ticket_rect(i)
		var tone := "good" if t.time > 4 else ("warn" if t.time > 2 else "bad")
		f.draw_rect(r, UI.panel_color() if UI.contrast() else MenuArt.PAPER)
		if not UI.contrast():
			# A subtle order-slip edge without changing the card layout or hit area.
			f.draw_rect(r.grow(-4.0), Color("ad9477"), false, 1.0)
		f.draw_rect(r, UI.key(tone), false, 4.0 if tone == "bad" else 2.0)
		if tone == "bad" and not (paused or over or between) and not _settings.get_value("low_graphics"):   # about to walk: the frame throbs
			var throb := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 120.0)
			f.draw_rect(r.grow(3.0 + 3.0 * throb), Color(UI.key("bad"), 0.5 * throb), false, 3.0)
		if not service_ended() and t.id == pick_tid and ticket_has_waiting(t):   # picked (and something still waits to fire): a thick accent frame plus a tab on the bottom (shape, not colour alone)
			f.draw_rect(r.grow(4.0), UI.ACCENT, false, 4.0)
			if not t.big:
				f.draw_rect(Rect2(r.position.x, r.end.y - 26, r.size.x, 26), UI.ACCENT)
				draw_ticket_line(f, font, ticket_text_line("pick", "COOK FIRST", Rect2(r.position.x, r.end.y - 26, r.size.x, 26), 13), UI.BG, true)
		var header_w := (r.size.x - 12) / 3.0
		draw_ticket_line(f, font, ticket_text_line("table", "T%d" % t.table, Rect2(r.position + Vector2(6, 3), Vector2(header_w, 30)), 18), ticket_ink)
		if t.big:
			var flag := "PICK" if t.id == pick_tid and ticket_has_waiting(t) else ("VIP" if t.get("vip", false) else ("CRIT" if t.get("critic", false) else "BIG"))
			draw_ticket_line(f, font, ticket_text_line("flag", flag, Rect2(r.position + Vector2(6 + header_w, 3), Vector2(header_w, 30)), 11), ticket_ink, true)
		for tag in ["vip", "critic"]:   # tonight's twist: a word band on the bottom plus a doubled frame
			if t.get(tag, false):
				f.draw_rect(r.grow(-6.0), MenuArt.FLAME, false, 2.0)
			if t.get(tag, false) and (t.id != pick_tid or not ticket_has_waiting(t)) and not t.big:   # picked: the COOK FIRST tab wins the band
				f.draw_rect(Rect2(r.position.x, r.end.y - 26, r.size.x, 26), MenuArt.FLAME)
				f.draw_string(font, Vector2(r.position.x, r.end.y - 7), tag.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, r.size.x,
					UI.font_size(13), MenuArt.PAPER_INK)
		# Clock: number plus a shape cue (filled bars), not colour alone.
		draw_ticket_line(f, font, ticket_text_line("clock", "%d'" % t.time, Rect2(r.position + Vector2(6 + header_w * 2, 3), Vector2(header_w, 30)), 24), UI.key(tone) if UI.contrast() else UI.key(tone).darkened(0.55), true)
		for b in mini(t.time, 10):
			f.draw_rect(Rect2(r.position.x + 8 + b * ((r.size.x - 16) / 10.0), r.position.y + 36, (r.size.x - 16) / 10.0 - 2, 6), UI.key(tone))
		for line in ticket_accessibility_layout(r, t):
			var box: Rect2 = line.box
			if line.kind == "next" or line.kind == "total":
				f.draw_rect(box, (UI.key("bad") if t.time <= 2 else UI.ACCENT) if line.kind == "next" else UI.panel_color())
				draw_ticket_line(f, font, line, UI.BG if line.kind == "next" else ink, true)
				continue
			var it: Dictionary = t.items[line.item]
			if line.kind == "dish":
				if t.id == pick_tid and line.item == pick_ix:
					f.draw_rect(Rect2(box.position, Vector2(box.size.x, dish_row_height())), Color(UI.ACCENT, 0.25))
					f.draw_rect(Rect2(box.position, Vector2(4, dish_row_height())), UI.ACCENT)
				draw_ticket_line(f, font, line, ticket_dim if it.state == "served" else ticket_ink)
				if it.state == "served":
					var dw := font.get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1, line.size).x
					f.draw_line(box.position + Vector2(0, box.size.y / 2), box.position + Vector2(dw, box.size.y / 2), ticket_dim, 2.0)
			else:
				var sc: Color = UI.key("warn") if it.state == "wait" else (UI.key("info") if it.state != "served" else UI.DIM)
				if it.state == "wait" and it.has("needs"):
					sc = UI.key("bad")   # an ingredient to PREP first: the one line that changes the plan (plus its "PREP:" word)
				if not UI.contrast():
					sc = ticket_dim if it.state == "served" else sc.darkened(0.68)
				draw_ticket_line(f, font, line, sc)
	_plate(f, Rect2(pad - 6, y0 + 218 + rail_extra(), f.size.x - 2 * pad + 12, 30))
	var more_w := 0.0
	_more_rect = Rect2()
	if not service_ended() and k.tickets.size() > 4:   # tap to inspect all, swipe cards to page
		var all_t: Array = k.tickets.duplicate()
		all_t.sort_custom(func(a, b): return a.time < b.time)
		var hid: Array = all_t.slice(0, rail_off) + shown.slice(4)
		var hot := hid.any(func(t): return t.time <= 2)   # red when a ticket off screen is about to walk
		var mt := "ALL %d" % all_t.size()
		if hot:
			mt += "!"   # hot: a "!" as well as red
		more_w = font.get_string_size(mt, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.font_size(16)).x + 16
		var mr := Rect2(f.size.x - pad - more_w, y0 + 220 + rail_extra(), more_w, 26)
		f.draw_rect(mr, UI.key("bad") if hot else UI.key("warn"))
		_more_rect = mr.grow(8.0)   # a bit of slack for a thumb
		f.draw_string(font, mr.position + Vector2(0, 19), mt, HORIZONTAL_ALIGNMENT_CENTER, more_w, UI.font_size(16), UI.BG)
	_plate(f, Rect2(pad - 6, y0 - 54, f.size.x - 2 * pad + 12, 30))   # busy kitchen wall behind: text sits on plates
	f.draw_string(font, Vector2(pad, y0 - 32), "OUT %d   WALKED %d/%d   TIPS $%d" % [k.served, mini(k.walked, lives_max), lives_max, k.tips],
		HORIZONTAL_ALIGNMENT_LEFT, f.size.x - 20, UI.font_size(18), UI.key("bad") if k.walked >= lives_max - 1 else ink)
	f.draw_string(font, Vector2(pad, y0 + 240 + rail_extra()), ("SWIPE %d–%d/%d" % [rail_off + 1, mini(rail_off + 4, k.tickets.size()), k.tickets.size()] if k.tickets.size() > 4 and not service_ended() else next_line(font, f.size.x - 20 - more_w)), HORIZONTAL_ALIGNMENT_LEFT, f.size.x - 20 - more_w, UI.font_size(18), ink)
	if k.tickets.is_empty() and not service_ended():
		# Blitzo build 153: an empty rail was just blank. Say so, and point at the NEXT line under it.
		var rr := Rect2(ticket_rect(0).position, Vector2(ticket_rect(3).end.x - ticket_rect(0).position.x, 60))
		_plate(f, rr)
		var clear := rail_clear_text()
		f.draw_string(font, rr.position + Vector2(0, 38), clear, HORIZONTAL_ALIGNMENT_CENTER, rr.size.x,
			fit_scaled_text(font, clear, rr.size - Vector2(12, 8), 22), ink)
	# Dec 1 (Blitzo build 145): the guided Monday never said what the moves badge and "2T" mean. A KEY card
	# takes the last rail slot while it's empty (Monday has at most three tickets up).
	var legend := guide_legend()
	if not legend.is_empty() and rail_tickets().size() < 4:
		var kr := ticket_rect(3)
		f.draw_rect(kr, Color(0, 0, 0, 0.8))
		f.draw_rect(kr, UI.key("warn"), false, 2.0)
		var rows := legend.split("\n")
		var row_h := minf(30.0, (kr.size.y - 12) / rows.size())
		for n in rows.size():
			var lfs := fit_scaled_text(font, rows[n], Vector2(kr.size.x - 10, row_h), 18 if n == 0 else 15)
			f.draw_string(font, Vector2(kr.position.x, kr.position.y + 6 + n * row_h + (row_h - font.get_height(lfs)) / 2.0 + font.get_ascent(lfs)),
				rows[n], HORIZONTAL_ALIGNMENT_CENTER, kr.size.x, lfs, UI.key("warn") if n == 0 else ink)
	# Explicit step and tap: a dark strip, scaled text and a separate target outline.
	var cue := guide_cue()
	if cue.is_empty():
		cue = cross_prep_cue()
	if not cue.is_empty() and (f.size.x >= 900 or burn_warning == null or burn_warning.text.is_empty()):
		var box := Rect2(10, y0 + 270 + rail_extra(), f.size.x - 20, 28)
		var fs := fit_scaled_text(font, cue, box.size - Vector2(12, 2), 18) if not cross_prep_cue().is_empty() else guide_font_size(font, box.size.x - 12)
		f.draw_rect(box, Color.BLACK)
		f.draw_rect(box, ink, false, 2.0)
		f.draw_string(font, box.position + Vector2(0, (box.size.y - font.get_height(fs)) / 2.0 + font.get_ascent(fs)), cue, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, fs, ink)

	# --- the line
	for i in Kitchen.STATIONS.size():
		var r := station_rect(i)
		var here: bool = k.crew[sel].at == i
		var guided: bool = guide_target() == Kitchen.STATIONS[i] or (cross_prep_station() == i and (f.size.x >= 900 or burn_warning == null or burn_warning.text.is_empty()))
		if not k.is_open(i) and r.size.x < 60.0:   # a narrow closed slot: dim, with the service it opens in
			f.draw_rect(r, Color(UI.panel_color(), 0.45))
			f.draw_rect(r, Color("4a5878"), false, 2.0)
			_plate(f, Rect2(r.position.x + 1, r.get_center().y - 24, r.size.x - 2, 48))
			f.draw_string(font, r.get_center() + Vector2(-r.size.x / 2, -4), "OPENS", HORIZONTAL_ALIGNMENT_CENTER, r.size.x,
				UI.font_size(10), UI.DIM)
			f.draw_string(font, r.get_center() + Vector2(-r.size.x / 2, 16), "S%d" % Kitchen.OPENS[i], HORIZONTAL_ALIGNMENT_CENTER, r.size.x,
				UI.font_size(16), ink)
			continue
		if not k.is_open(i):   # not open yet tonight: dimmed, with when it opens (word, not colour alone)
			f.draw_rect(r, Color(UI.panel_color(), 0.6))
			f.draw_rect(r, Color("4a5878"), false, 2.0)
			_draw_fit(f, ART_STATIONS[i], Rect2(r.position + Vector2(6, 40), r.size - Vector2(12, 46)))
			f.draw_rect(r.grow(-2.0), Color(UI.BG, 0.72))
			f.draw_string(font, r.position + Vector2(0, 30), Kitchen.STATIONS[i], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UI.font_size(16), UI.DIM)
			_plate(f, Rect2(r.position.x + 2, r.get_center().y - 24, r.size.x - 4, 52))
			f.draw_string(font, r.get_center() + Vector2(-r.size.x / 2, -4), "CLOSED", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UI.font_size(14), ink)
			f.draw_string(font, r.get_center() + Vector2(-r.size.x / 2, 18), "SERVICE %d" % Kitchen.OPENS[i], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UI.font_size(12), UI.DIM)
			continue
		f.draw_rect(r, UI.panel_color())
		f.draw_rect(r, UI.ACCENT if here or guided else Color("4a5878"), false, 4.0 if guided else (3.0 if here else 2.0))
		_draw_fit(f, ART_STATIONS[i], Rect2(r.position + Vector2(6, 40), r.size - Vector2(12, 46)))
		f.draw_string(font, r.position + Vector2(0, 30), Kitchen.STATIONS[i] + (" x2" if i < Kitchen.PASS_IX and k.batch_at(i) == 2 else ""), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UI.font_size(14), ink)
		var here_cue := here_action_cue(i)
		if not here_cue.is_empty():
			# Dec 1 (Blitzo build 145): a tap on the cook's own station did nothing until the hint showed
			# after it. Say where the move is before the tap: on the station, in words.
			var hb := Rect2(r.position.x + 4, r.end.y - 38, r.size.x - 8, 30)
			f.draw_rect(hb, UI.ACCENT)
			f.draw_string(font, hb.position + Vector2(0, 21), here_cue, HORIZONTAL_ALIGNMENT_CENTER, hb.size.x,
				fit_scaled_text(font, here_cue, hb.size - Vector2(6, 4), 15), UI.BG)
		if i < k.pans.size() and not k.pans[i].is_empty():
			var p: Dictionary = k.pans[i]
			var up: bool = p.left <= 0
			var burning: bool = not service_ended() and up and p.sat >= k.burn_limit(p)
			var tone := ("bad" if burning else "warn") if up else "info"
			if not low and up:
				f.draw_circle(r.get_center() + Vector2(0, 20), 46.0, Color(UI.key(tone), 0.2))
			var status := occupied_status(i)
			var lines := status.split(" (")
			if lines.size() > 1:
				lines[1] = lines[1].trim_suffix(")")
			if r.size.y < 140 and lines.size() > 1:
				lines = PackedStringArray([" / ".join(lines)])
			var status_box := Rect2(r.position.x + 3, r.position.y + 37, r.size.x - 6, 15.0 * lines.size())
			var food := pan_food_circle(r, status_box.end.y)
			var radius := food.size.x / 2.0
			var pc := food.get_center()
			if not low:   # steam over a cooking pan, flame-flicker on one about to burn: the line is alive
				var tt := Time.get_ticks_msec() / 1000.0
				for w in 3:
					var ph := fposmod(tt * 0.7 + w / 3.0, 1.0)
					var sx := pc.x - 16.0 + w * 16.0 + sin(tt * 2.0 + w) * 4.0
					f.draw_circle(Vector2(sx, pc.y - 34.0 - ph * 34.0), 6.0 + ph * 6.0, Color(1, 1, 1, 0.22 * (1.0 - ph)))
				if burning:
					f.draw_arc(pc, 42.0 + sin(tt * 18.0) * 2.0, 0.0, TAU, 40, Color(MenuArt.EMBER, 0.6 + 0.4 * sin(tt * 11.0)), 3.0)
			f.draw_circle(pc, radius, Color(0.08, 0.09, 0.12, 0.85))
			f.draw_arc(pc, radius, 0.0, TAU, 40, UI.key(tone), 9.0 if burning else 5.0)   # thick ring the turn before it burns
			_draw_fit(f, ART_DISHES[p.dish], Rect2(pc - Vector2.ONE * radius * 0.78, Vector2.ONE * radius * 1.56))
			var by: int = p.get("by", -1)
			if by >= 0 and by < k.crew.size() and not k.crew[by].out:   # whose pan: the cook's initial, ringed when they're selected
				var bc := Vector2(maxf(r.position.x + 15, pc.x - radius - 13), pc.y)
				f.draw_circle(bc, 13.0, Color(0.08, 0.09, 0.12, 0.95))
				f.draw_arc(bc, 13.0, 0.0, TAU, 24, UI.ACCENT if by == sel else ink, 3.0 if by == sel else 1.5)
				f.draw_string(font, bc + Vector2(-13, 6), String(k.crew[by].name).left(1), HORIZONTAL_ALIGNMENT_CENTER, 26,
					UI.font_size(14), UI.ACCENT if by == sel else ink)
			# State in words, not colour alone: 2' cooking, UP! ready, PLATE NOW: burns at the next END TURN.
			f.draw_rect(Rect2(r.position.x + 4, r.end.y - 38, r.size.x - 8, 30), Color.BLACK)
			var st := ("PLATE NOW" if burning else "UP!") if up else "%d'" % p.left
			# Smaller text before cutting words (stress pass: "BURGER UP!" read just "UP!"); the state
			# always wins over the dish name, since the art says which dish.
			var lbl := "%s %s" % [p.dish, st]
			var fs := 15
			for cand in ([st, "PLATE!"] if burning else [lbl, st]):
				lbl = cand
				fs = 15
				while fs > 11 and font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.font_size(fs)).x > r.size.x - 8:
					fs -= 1
				if font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.font_size(fs)).x <= r.size.x - 8:
					break
			f.draw_string(font, r.position + Vector2(0, r.size.y - 16), lbl,
				HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UI.font_size(fs), ink)
			f.draw_rect(status_box, Color(0.03, 0.04, 0.06, 0.94))
			for line in lines.size():
				var status_fs := fit_scaled_text(font, lines[line], Vector2(status_box.size.x - 4, 15), 15)
				f.draw_string(font, status_box.position + Vector2(0, font.get_ascent(status_fs) + 15 * line), lines[line], HORIZONTAL_ALIGNMENT_CENTER, status_box.size.x, status_fs, ink)
		elif i < k.pans.size():
			var waiting := waiting_at(i)
			if waiting > 0 and not manned(i):   # 8.5 plan #3: dishes waiting and no cook here: red, and the frame throbs
				var th := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 160.0) if not low and not (paused or over or between) else 1.0
				f.draw_rect(r.grow(2.0), Color(UI.key("bad"), 0.45 + 0.55 * th), false, 4.0)
				_plate(f, Rect2(r.position.x + 4, r.get_center().y - 14, r.size.x - 8, 32))
				f.draw_string(font, r.get_center() + Vector2(-r.size.x / 2, 10), _fit(font, "%d WAITING" % waiting, "%d WAIT" % waiting, r.size.x - 8, 17),
					HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UI.font_size(17), UI.key("bad"))
			elif waiting > 0:   # work waiting here: what to FIRE (or PREP), and how much
				var verb := "PREP" if k.prep_pick(i).size() > 0 and k._waiting_for(i, 0).is_empty() else "FIRE"
				_plate(f, Rect2(r.position.x + 4, r.get_center().y - 14, r.size.x - 8, 32))
				f.draw_string(font, r.get_center() + Vector2(-r.size.x / 2, 10), _fit(font, "%d TO %s" % [waiting, verb], "%s %d" % [verb, waiting], r.size.x - 8, 17),
					HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UI.font_size(17), UI.key("warn"))
		elif i == Kitchen.PASS_IX:
			var count := mini(k.window.size(), 3)
			var rows := pass_rows(r, not here_cue.is_empty())
			var row := rows[0]
			var top := row.position.y
			var cell_h := row.size.y
			for w in count:
				var slot := row.size.x / count
				var x := row.position.x + slot * w
				var wt := k.ticket(k.window[w].tid)
				_draw_fit(f, ART_DISHES[k.window[w].dish], Rect2(x, top, slot, cell_h))
				if not wt.is_empty():
					var id_text := pass_table_label(wt)
					var fs := fit_scaled_text(font, id_text, Vector2(slot - 2, cell_h), 12)
					f.draw_rect(Rect2(x, top + cell_h, slot, cell_h), Color.BLACK)
					var hot: bool = wt.time <= 2
					if hot:
						f.draw_rect(Rect2(x + 3, rows[1].end.y - 2, slot - 6, 2), UI.key("bad"))
					f.draw_string(font, Vector2(x, top + cell_h + font.get_ascent(fs)), id_text, HORIZONTAL_ALIGNMENT_CENTER, slot, fs, UI.key("bad") if hot else ink)
			var up := "%d TO RUN" % k.window.size() if count > 0 else "RUN HERE"
			var run_box := rows[2]
			var fs := fit_scaled_text(font, up, run_box.size - Vector2(4, 1), 15)
			f.draw_rect(run_box, Color.BLACK)
			f.draw_string(font, run_box.position + Vector2(0, (run_box.size.y - font.get_height(fs)) / 2 + font.get_ascent(fs)), up, HORIZONTAL_ALIGNMENT_CENTER, run_box.size.x, fs, ink)
	# Walk costs (movement pass, build-73 reviews: walking ate turns unseen): with a cook picked,
	# every other open station says what getting there costs, or TOO FAR.
	var command_cook := _press_cook if _dragging else sel
	if not service_ended() and not k.crew[command_cook].out and k.can_act(command_cook, "MOVE"):   # spent: the button already says NO MOVES
		var me: Dictionary = k.crew[command_cook]
		for i in Kitchen.STATIONS.size():
			if not k.is_open(i):
				continue
			var r := station_rect(i)
			var cost: int = k.move_cost(command_cook, i)
			var far: bool = cost > me.ap
			# The chip takes over the name row while a cook is picked (name + cost): above it a coach hint
			# hid it, at the foot it hid UP! / PLATE NOW (fresh-eyes PR #30).
			var nm: String = Kitchen.STATIONS[i] + (" x2" if i < Kitchen.PASS_IX and k.batch_at(i) == 2 else "")
			var wl := walk_chip_text(font, command_cook, i, r.size.x - 8)
			var why := walk_reason(command_cook, i) if i != me.at and not far else ""
			var why_fs := 12
			while why != "" and why_fs > 10 and font.get_string_size(why, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.font_size(why_fs)).x > r.size.x - 8:
				why_fs -= 1
			if why != "" and font.get_string_size(why, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.font_size(why_fs)).x > r.size.x - 8:
				why = why.get_slice("+", 1) if why.contains("+") else why.get_slice(" ", why.get_slice_count(" ") - 1)   # build 135: never under 10 px; keep the perk word
			# two lines: the name, then the cost; a third says why a walk is cheaper than its stations (build 130)
			var chip := Rect2(r.position.x + 3, r.position.y + 3, r.size.x - 6, 52 if why != "" else 36)
			var tone_c: Color = UI.ACCENT if i == me.at else (UI.key("bad") if far else UI.key("info"))
			f.draw_rect(chip, Color(0.03, 0.04, 0.06, 0.92))
			f.draw_rect(chip, tone_c, false, 2.0)
			f.draw_string(font, chip.position + Vector2(0, 15), nm, HORIZONTAL_ALIGNMENT_CENTER, chip.size.x, UI.font_size(13), ink)
			f.draw_string(font, chip.position + Vector2(0, 31), wl, HORIZONTAL_ALIGNMENT_CENTER, chip.size.x, UI.font_size(13), tone_c)
			if why != "":
				f.draw_string(font, chip.position + Vector2(0, 47), why, HORIZONTAL_ALIGNMENT_CENTER, chip.size.x, UI.font_size(why_fs), ink)
	# Draw all dark outlines first, then distinct, thicker branches. Each anchor
	# gets its cook's initial; a shared station remains readable without colour.
	for c in k.crew.size():
		if not k.crew[c].out:
			f.draw_polyline(cook_station_link(c), Color.BLACK, 13.0, true)
	for c in k.crew.size():
		if not k.crew[c].out:
			f.draw_polyline(cook_station_link(c), cook_link_color(c), 7.0, true)
	# The pending route stays in the clear strip between action labels and station initials.
	for c in k.crew.size():
		if k.crew[c].out or displayed_station(c) == k.crew[c].at:
			continue
		_draw_pending_route(f, c)
	# --- crew
	for c in k.crew.size():
		var cr: Dictionary = k.crew[c]
		var pos := cook_visual_pos(c)
		if cr.out:   # an empty spot where they stood: name + QUIT, right where you'd look for them
			if k.crew.any(func(o): return not o.out and cook_pos(k.crew.find(o)).distance_to(pos) < COOK_R * 2.0):
				continue   # a working cook stands here now: never cover them (blind review #3)
			f.draw_circle(pos, COOK_R, Color(0.08, 0.09, 0.12, 0.85))
			f.draw_arc(pos, COOK_R, 0.0, TAU, 32, UI.key("bad"), 2.0)
			f.draw_string(font, pos + Vector2(-COOK_R - 20, -2), cr.name, HORIZONTAL_ALIGNMENT_CENTER, COOK_R * 2 + 40, UI.font_size(15), UI.DIM)
			f.draw_string(font, pos + Vector2(-COOK_R - 20, 16), "QUIT", HORIZONTAL_ALIGNMENT_CENTER, COOK_R * 2 + 40, UI.font_size(15), UI.key("bad"))
			continue
		if c == sel or (guide_target() == "COOK" and c == guide_actor()):
			f.draw_arc(pos, COOK_R + 7.0, 0.0, TAU, 48, UI.ACCENT, 4.0)
			f.draw_rect(Rect2(pos - Vector2(39, 54), Vector2(78, 104)), UI.ACCENT, false, 2.0)
		var near_cap: bool = cr.stress >= k.stress_cap - 2   # 8.5 plan #3: the face itself warns, not just the meter
		# 8.5 plan #2: who can still act, at a glance. A spent cook goes grey with DONE across the face;
		# the rest wear their moves left as a big number (the pips alone went unseen).
		var spent: bool = cr.ap <= 0 and not k.free_available(c)
		var tex: Texture2D = CREW_SHEETS.get(cr.name)
		if tex != null:
			var row := crew_frame(c)
			var frame_count := 4 if row == 1 else 2
			var frame := 0 if low else int(Time.get_ticks_msec() / 180.0) % frame_count
			f.draw_texture_rect_region(tex, Rect2(pos - Vector2(37, 54), Vector2(74, 102)), Rect2(frame * 128, row * 176, 128, 176), Color(0.65, 0.65, 0.65) if spent else Color.WHITE)
		elif ART_COOKS.has(cr.name):
			_draw_fit(f, ART_COOKS[cr.name], Rect2(pos - Vector2(36, 36), Vector2(72, 72)))
		var np := Rect2(pos.x - 55, pos.y + COOK_R + 10, 110, 22)
		if near_cap:
			f.draw_rect(np, UI.key("bad"))
		else:
			_plate(f, np)
		var name_label := cook_nameplate(c)
		var name_fs := UI.font_size(12)
		while name_fs > 10 and font.get_string_size(name_label, HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs).x > np.size.x - 4:
			name_fs -= 1
		f.draw_string(font, np.position + Vector2(0, 17), name_label, HORIZONTAL_ALIGNMENT_CENTER, np.size.x, name_fs, UI.BG if near_cap else ink)
		if near_cap:   # a red ring round the face, thick: shape as well as colour
			f.draw_arc(pos, COOK_R + 2.0, 0.0, TAU, 40, UI.key("bad"), 5.0)
		if spent:
			f.draw_circle(pos, COOK_R, Color(0, 0, 0, 0.2))
			var word := "FOX!" if cr.get("fox", false) else ("BREAK" if cr.get("brk", false) else "DONE")   # second wind / the fox: sitting out this turn
			f.draw_string_outline(font, pos + Vector2(-COOK_R, -2), word, HORIZONTAL_ALIGNMENT_CENTER, COOK_R * 2, UI.font_size(17), 5, Color(0, 0, 0, 0.9))
			f.draw_string(font, pos + Vector2(-COOK_R, -2), word, HORIZONTAL_ALIGNMENT_CENTER, COOK_R * 2, UI.font_size(17),
				UI.key("warn") if word == "BREAK" else UI.DIM)
		else:
			var bc := pos + Vector2(COOK_R - 7, -COOK_R - 5)   # bigger (build-84 review: the badge was easy to miss)
			f.draw_circle(bc, 19.0, UI.key("info"))
			f.draw_arc(bc, 19.0, 0.0, TAU, 28, Color(0, 0, 0, 0.85), 2.5)
			f.draw_string(font, bc + Vector2(-19, 9), ("0+" if cr.ap == 0 else str(cr.ap)), HORIZONTAL_ALIGNMENT_CENTER, 38, UI.font_size(22 if cr.ap == 0 else 25), Color(0.05, 0.06, 0.09))
		# Stress: one box per point up to the cap (full = they quit), and the count in words under it.
		# Blind review #3: the thin bar went unseen, and stress is what loses most first nights.
		var cap: int = maxi(1, k.stress_cap)
		# As wide as the gap to the next cook allows: two plates side by side ran together. Build 130
		# (Blitzo): stacked cooks' meters read as one, so the boxes keep to the same width as the plate.
		var pw := 100.0
		for o in k.crew.size():
			if o != c and not k.crew[o].out:
				pw = minf(pw, absf(cook_visual_pos(o).x - pos.x) - 6.0 if absf(cook_visual_pos(o).y - pos.y) < 60.0 else pw)
		pw = maxf(pw, 44.0)
		var sw := minf(76.0, pw - 4.0)
		var seg := sw / cap
		var tired: bool = cr.stress >= k.stress_cap - 2
		var tone := "bad" if tired else ("warn" if cr.stress > 0 else "good")
		# Stress pass: what END TURN will do, before it's pressed. Boxes it adds are outlined red,
		# boxes a rest takes off are outlined green.
		var after := stress_after(c)
		for b in cap:
			var box := Rect2(pos.x - sw / 2 + b * seg, pos.y + COOK_R + 34, seg - 2, 10)
			f.draw_rect(box, UI.key(tone) if b < cr.stress else Color("2b3448"))   # real stress stays filled; a rest only outlines
			if b >= cr.stress and b < after:
				f.draw_rect(box, UI.key("bad"), false, 2.0)
			elif b >= after and b < cr.stress:
				f.draw_rect(box, UI.key("good"), false, 2.0)
		if cr.hand.is_empty():   # (a carried plate's name, or the event line, sits here instead)
			var sl := stress_line(font, c, after, pw - 4)
			var sc := stress_change_line(font, c, after, pw - 4)
			if sc != "":
				_plate(f, Rect2(pos.x - pw / 2, pos.y + COOK_R + 66, pw, 18))
				f.draw_string(font, Vector2(pos.x - pw / 2, pos.y + COOK_R + 80), sc, HORIZONTAL_ALIGNMENT_CENTER, pw,
					UI.font_size(13), UI.key("bad") if after > cr.stress else UI.key("good"))
			_plate(f, Rect2(pos.x - pw / 2, pos.y + COOK_R + 44, pw, 22))
			f.draw_string(font, Vector2(pos.x - pw / 2, pos.y + COOK_R + 61), sl, HORIZONTAL_ALIGNMENT_CENTER, pw,
				UI.font_size(14), UI.key("bad") if after > cr.stress else (UI.key(tone) if cr.stress > 0 else ink))
		if not cr.hand.is_empty():   # the plate in hand, on the cook's shoulder, plus its name
			_draw_fit(f, ART_DISHES[cr.hand.dish], Rect2(pos + Vector2(COOK_R - 18, -COOK_R - 6), Vector2(40, 40)))
			_plate(f, Rect2(pos + Vector2(-50, COOK_R + 22), Vector2(100, 24)))
			f.draw_string(font, pos + Vector2(-60, COOK_R + 40), "> " + cr.hand.dish, HORIZONTAL_ALIGNMENT_CENTER, 120, UI.font_size(15), UI.key("good"))
	# Anchor labels sit on the station's lower edge. They are draw-only, not hit targets.
	for c in k.crew.size():
		if k.crew[c].out:
			continue
		var at := cook_station_link(c)[0] + Vector2.DOWN * 13.0
		var initial := String(k.crew[c].name).left(1)
		var fs := mini(UI.font_size(16), 21)
		f.draw_circle(at, 12.0, Color.BLACK)
		f.draw_arc(at, 12.0, 0.0, TAU, 24, cook_link_color(c), 3.0, true)
		f.draw_string(font, at + Vector2(-12, (font.get_ascent(fs) - font.get_descent(fs)) / 2), initial,
			HORIZONTAL_ALIGNMENT_CENTER, 24, fs, UI.ink())
	if _dragging and _press_cook >= 0:
		var i := station_at(_drag_pos)
		if i >= 0:
			var r := station_rect(i)
			var valid := _can_walk(_press_cook, i)
			var col := UI.key("good") if valid else UI.key("bad")
			f.draw_rect(r, col, false, 5.0)
			var msg := "DROP: %d MOVES" % k.move_cost(_press_cook, i) if valid else "CANCEL"
			f.draw_string_outline(font, r.position + Vector2(0, r.size.y - 12), msg, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UI.font_size(14), 5, Color.BLACK)
			f.draw_string(font, r.position + Vector2(0, r.size.y - 12), msg, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UI.font_size(14), col)
		f.draw_line(cook_visual_pos(_press_cook), _drag_pos, UI.ACCENT, 3.0)
	_draw_fox(f)
	for i in k.pans.size():   # Blitzo build 153: the armed burn confirm's warning sits on each pan, drawn last
		var pw := pan_warning(i)
		if pw.is_empty():
			continue
		var sr := station_rect(i)
		var wb := Rect2(sr.position.x + 2, sr.position.y + 38, sr.size.x - 4, 34)
		f.draw_rect(wb, UI.key("bad"))
		f.draw_rect(wb, Color.BLACK, false, 2.0)
		var wfs := fit_scaled_text(font, pw, wb.size - Vector2(6, 4), 18)
		f.draw_string(font, wb.position + Vector2(0, (wb.size.y - font.get_height(wfs)) / 2.0 + font.get_ascent(wfs)), pw,
			HORIZONTAL_ALIGNMENT_CENTER, wb.size.x, wfs, Color.WHITE)
	_draw_fx(f)


## "PLATE IT FIRST?" on station i while the END TURN burn confirm is armed and its pan would burn, or "".
func pan_warning(i: int) -> String:
	if not _end_armed or k == null or i >= k.pans.size():
		return ""
	var p: Dictionary = k.pans[i]
	return "PLATE IT FIRST?" if not p.is_empty() and p.left <= 0 and p.sat >= k.burn_limit(p) else ""


var _fox_t0 := 0   # when the fox popped up (ms), for its pop-in


## The studio fox (docs/MASCOT.md): its head pops up over the cook chasing it, for that one turn.
func _draw_fox(f: Control) -> void:
	var font := ThemeDB.fallback_font
	for c in k.crew.size():
		if not k.crew[c].get("fox", false) or k.crew[c].out:
			continue
		var pos := cook_visual_pos(c)
		var age := float(Time.get_ticks_msec() - _fox_t0) / 1000.0 if _fox_t0 > 0 else 9.0
		var pop := clampf(age / 0.35, 0.0, 1.0)
		var sz := 104.0 * (0.4 + 0.6 * pop)
		var bob := 0.0 if _settings.get_value("low_graphics") else sin(age * 6.0) * 4.0
		# Beside the cook, on the side with more room, never over their face (the autoplay shot hid MO).
		var right := pos.x < f.size.x / 2.0
		var x := pos.x + COOK_R + 26.0 if right else pos.x - COOK_R - 26.0 - sz
		var at := Vector2(clampf(x, 0.0, f.size.x - sz), pos.y - sz * 0.75 + bob)
		f.draw_texture_rect(ART_FOX, Rect2(at, Vector2(sz, sz)), false)
		if pop >= 1.0:
			_plate(f, Rect2(at.x, at.y + sz - 4, sz, 24))
			f.draw_string(font, Vector2(at.x, at.y + sz + 14), "FOX!", HORIZONTAL_ALIGNMENT_CENTER, sz, UI.font_size(16), UI.key("warn"))


# ---------------------------------------------------------------- pause + game over

func pause() -> void:
	_cancel_gesture()
	if between:
		checkpoint()   # the next service is already the checkpoint; the grade sheet stays up
		return
	if paused or over:
		return
	paused = true
	if field != null:
		field.queue_redraw()   # drop the red-ticket throb ring under the pause sheet
	checkpoint()
	get_node("/root/Subs").clear()
	sheet_box = UI.sheet(self)
	MenuArt.diner_sheet(sheet_box)
	sheet_box.add_child(UI.label("PAUSED", 30, UI.ACCENT))
	if k.event != "":
		sheet_box.add_child(UI.label("TONIGHT: " + Kitchen.EVENTS[k.event][0], 20, UI.DIM))
	sheet_box.add_child(MenuArt.primary(UI.button("RESUME", resume, 88)))
	sheet_box.add_child(UI.button("CREW", open_crew_card))
	sheet_box.add_child(UI.button("HOW TO PLAY", func(): HowToPlay.open(self)))
	sheet_box.add_child(UI.button("SETTINGS", func(): SettingsSheet.open(self)))
	sheet_box.add_child(UI.button("REPORT A BUG", func(): BugReport.open(self)))
	sheet_box.add_child(UI.button("QUIT TO TITLE", quit_to_title))


## Review every cook's role, level, productive experience and earned perks.
func open_crew_card() -> void:
	var box := UI.sheet(self, 500)
	MenuArt.diner_sheet(box)
	box.add_child(UI.label("YOUR CREW", 30, UI.ACCENT))
	box.add_child(UI.label("One free perk action per cook per turn, even at 0 moves.", 18, UI.DIM))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 460
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	for nm in ["DEV", "MO", "JO"]:
		if nm == "JO" and not perks.has("temp"):
			continue
		var have: Array = cook_perks.get(nm, [])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		rows.add_child(row)
		var atlas := AtlasTexture.new()
		atlas.atlas = CREW_SHEETS[nm]
		atlas.region = Rect2(0, 0, 128, 176)
		var pic := TextureRect.new()
		pic.texture = atlas
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(78, 108)
		row.add_child(pic)
		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var title := UI.label("%s  LV %d  |  %s" % [nm, have.size() + 1, Kitchen.cook_role(have)], 20, UI.ACCENT)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(title)
		var details := "%d XP" % int(cook_xp.get(nm, 0))
		if gone.has(nm):
			details += "  |  WALKED OUT"
		for id in have:
			details += "\n%s: %s" % [Kitchen.PERKS[id][0], Kitchen.PERKS[id][1]]
		if have.is_empty():
			details += "\nNo perks yet"
		var body := UI.label(details, 18, UI.DIM)
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_child(body)
	box.add_child(UI.button("DONE", func(): UI.close_sheet(box)))


func resume() -> void:
	UI.close_sheet(sheet_box)
	sheet_box = null
	paused = false


func quit_to_title() -> void:
	if not over:
		checkpoint()
	get_node("/root/Loader").go("res://scenes/title.tscn")


func game_over() -> void:
	over = true
	fx.clear() # No pending next-turn stress forecasts behind the loss sheet.
	var erased: bool = _save.clear()
	_record_best(level - 1)
	_house_reads("F", true)   # a lost night eases the next one a little
	_after_move()   # the board behind the sheet shows the turn that lost it
	get_node("/root/Audio").sfx("gameover")
	get_node("/root/Subs").cue("[Dishes crash — game over]")
	sheet_box = UI.sheet(self)
	MenuArt.diner_sheet(sheet_box)
	sheet_box.add_child(UI.label("GAME OVER", 40, UI.key("bad")))
	var why := "THE WHOLE LINE WALKED OUT" if k.crew.all(func(c): return c.out) else "TOO MANY TABLES WALKED"
	var reason := UI.label(why, 26, UI.key("bad"))
	reason.name = "Reason"
	sheet_box.add_child(reason)
	sheet_box.add_child(UI.label(("Lost on %s, %d tickets out this week" % [day_name(level), score]) if in_week() else ("%s, %d tickets out tonight" % [service_title(level).capitalize(), score]), 22))
	if in_week():
		sheet_box.add_child(week_strip(level))
	var fresh := UI.label("RETRY keeps your upgrades and bank.\nNEW WEEK starts back on Monday, service 1.", 20, UI.DIM)
	fresh.name = "Fresh"
	if not erased:   # say so in the same two lines, so the sheet still fits
		fresh.text = "A newer night was saved in ANOTHER TAB.\nTITLE takes you to it." if _save.stale else "This night was NOT ERASED:\nstorage is full or blocked."
	sheet_box.add_child(fresh)
	# 8.5 pass: a loss keeps a foothold. RETRY replays the service you lost with tonight's upgrades.
	var retry := MenuArt.primary(UI.button(("RETRY %s" % day_name(level)) if in_week() else "RETRY SERVICE %d" % level, retry_service, 88))
	retry.name = "Retry"
	var again := UI.button("NEW WEEK", new_week, 88)
	again.name = "NewWeek"
	var title := UI.button("TITLE", quit_to_title)
	sheet_box.add_child(retry)
	sheet_box.add_child(again)
	sheet_box.add_child(title)
	for b in [retry, again, title]:   # a tap meant for the board doesn't restart the night: a beat before they work
		b.disabled = true
		get_tree().create_timer(1.0).timeout.connect(func(): if is_instance_valid(b): b.disabled = false)


## Where NEW WEEK and RETRY go: the game, once the erase or the save they need was kept. If not, another tab has a
## newer night or the storage refused it (Codex, #73): the title offers what's there and lets the player choose.
func next_scene(kept: bool) -> String:
	return "res://scenes/game.tscn" if kept else "res://scenes/title.tscn"


func new_week() -> void:
	get_node("/root/Loader").go(next_scene(_save.clear()))


## Replay the service that was lost: same night, same bank and upgrades, fresh tickets.
func retry_service() -> void:
	var kept: bool = _save.write({"level": level, "score": _night_before, "cash": cash, "chef_pressure": chef_pressure, "perks": perks.duplicate(),
		"cook_perks": cook_perks.duplicate(true), "cook_xp": cook_xp.duplicate(), "mode": mode, "week": week_grades.duplicate(), "week_walks": week_walks.duplicate()})   # earned perks stay; a pending pick was for the service you beat; a walked-out cook comes back
	get_node("/root/Loader").go(next_scene(kept))


func _notification(what: int) -> void:
	match what:
		# The phone took the app away (call, home button, notification shade): pause + save.
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_cancel_gesture()
			pause.call_deferred()
		# Android back / back gesture: close the top sheet, else pause. Never quits.
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_go_back.call_deferred()


func _go_back() -> void:
	# Only this screen's sheets: autoload sheets (DEV MENU) come first in tree order and handle
	# their own back. A sheet on top of the pause / grade / game over sheet closes first.
	var sheets: Array = get_tree().get_nodes_in_group("sheet").filter(func(n): return n.get_parent() == self and not n.is_queued_for_deletion())
	var top: Node = sheets[-1] if sheets.size() > 0 else null
	if paused and top != null and is_instance_valid(sheet_box) and top == sheet_box.get_meta("sheet"):
		resume()   # back on the pause sheet = RESUME, even with the TONIGHT card under it
	elif not paused and top != null and is_instance_valid(twist_box) and top == twist_box.get_meta("sheet"):
		UI.close_sheet(twist_box)   # back on the TONIGHT card = HEARD!
		twist_box = null
	elif sheets.size() > 1:
		sheets[-1].queue_free()
	elif between:
		next_service()
	elif over:
		quit_to_title()
	elif paused:
		resume()
	else:
		pause()


func _exit_tree() -> void:
	var subs := get_node_or_null("/root/Subs")
	if subs != null:
		subs.lift = 0.0
		subs.compact_y = -1.0   # other screens keep the default caption spot
