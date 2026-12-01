extends Control
## Intro: a few caption cards. Tap to go to the next one, SKIP to jump to the title.
## Plays once; after that boot goes straight to the title, so a second play never forces it.
## Rush's opening: three cards, then the title.

const UI = preload("res://scripts/ui.gd")
const Art = preload("res://scripts/menu_art.gd")
const CARDS := [
	"Friday. 7 PM.\nThe rail is filling up.",
	"Every ticket has a clock.\nGet the food out before it hits zero.",
	"Walk three tables and the night is over.\nPush your cooks too hard and they quit.\n\nHeard?",
]

var i := 0
var text: Label
var stamp: Label


func _ready() -> void:
	theme = UI.theme()
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			next())
	add_child(bg)
	Art.backdrop(self, load("res://assets/art/bg_line.jpg"), 0.55)
	# The caption is an order slip pinned over the kitchen.
	var card := PanelContainer.new()
	card.name = "Card"
	card.add_theme_stylebox_override("panel", Art.paper_style())
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -220
	card.offset_right = 220
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	card.rotation = -0.025
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(card)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 14)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(inner)
	stamp = UI.label("", 18, Art.EMBER)
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(stamp)
	text = UI.label("", 30, Art.PAPER_INK)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(text)
	var hint := UI.label("TAP TO CONTINUE", 18, UI.ink())
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -150
	hint.offset_bottom = -110
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)
	var tw := create_tween().set_loops()
	tw.tween_property(hint, "modulate:a", 0.35, 0.8)
	tw.tween_property(hint, "modulate:a", 1.0, 0.8)
	var skip := UI.button("SKIP", done)
	skip.anchor_left = 1.0
	skip.anchor_right = 1.0
	skip.offset_left = -170
	skip.offset_right = -24
	skip.offset_top = 28
	skip.offset_bottom = 28 + UI.MIN_TOUCH
	add_child(skip)
	_show()


func _show() -> void:
	text.text = CARDS[i]
	stamp.text = "ORDER %d OF %d" % [i + 1, CARDS.size()]
	get_node("/root/Subs").clear()


var leaving := false   # SKIP or the last card: the title is loading, so taps no longer page cards


func next() -> void:
	if leaving:
		return
	i += 1
	if i >= CARDS.size():
		done()
	else:
		_show()


func done() -> void:
	# Blitzo build 149: on the web the title takes a moment to load, so SKIP looked like it only paged one
	# card. Say it's going, and stop paging.
	if leaving:
		return
	leaving = true
	text.text = "TO THE KITCHEN..."
	stamp.text = ""
	get_node("/root/Settings").set_value("intro_seen", true)
	get_node("/root/Loader").go("res://scenes/title.tscn")
	# Blitzo builds 150-152: if the threaded load stalls, don't trap the player on a locked card. Check every
	# FALLBACK_STEP s; wait while the load is still live, but never past FALLBACK_CAP s in all.
	var t := Timer.new()   # a child timer: freed with the intro, so it never fires after we've left
	t.one_shot = true
	t.wait_time = FALLBACK_STEP
	var waited := [0.0]
	t.timeout.connect(func():
		waited[0] += FALLBACK_STEP
		var ld: Node = get_node("/root/Loader")
		var live: bool = ld.busy() and ResourceLoader.load_threaded_get_status(TITLE) == ResourceLoader.THREAD_LOAD_IN_PROGRESS
		if fallback_action(waited[0], live) == "wait":
			t.start()
			return
		ld.set("_path", "")   # take the title over from the loader, so it can't change scenes a second time
		get_tree().change_scene_to_file(TITLE))
	add_child(t)
	t.start()


const TITLE := "res://scenes/title.tscn"
const FALLBACK_STEP := 6.0
const FALLBACK_CAP := 20.0


## What the SKIP fallback does after `waited` seconds: "wait" while the title is still loading and under the
## cap, else "go" (load failed, loader idle, or it has hung past FALLBACK_CAP). Pure, so it's tested directly.
static func fallback_action(waited: float, loading: bool) -> String:
	return "wait" if loading and waited < FALLBACK_CAP else "go"


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		done()
