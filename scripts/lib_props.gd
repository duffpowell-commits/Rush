extends Node3D
## LIBRARY PROPS (dev menu): the Foxboard library's first real consumer pull (plan R5, Dec 20, 2026).
## 15 placeholder props pulled by tools/pull_assets.py from Foxboard main @ 9081cca into assets/lib/
## (pin + hashes in assets/lib/ASSETS.lock, CI re-verifies them), placed as one kitchen line:
## fridge, cabinet, stove under its hood, prep drawer, sink, with the pass bar in front.
## Placement only: no gameplay reads this scene. The GLBs are used as pulled (never edited here);
## the food kit is modelled about 4x larger than the furniture kit, so food is placed at FOOD_SCALE.
## Status is "placeholder" in the library: these are for prototyping, not for a release look.

const UI = preload("res://scripts/ui.gd")
const LIB := "res://assets/lib/3d/props/"
const FOOD_SCALE := 0.25
const TOP := 0.45        # furniture kit counter height
const BAR_TOP := 0.42    # kitchenBar height
const BAR_Z := 0.75      # the pass sits in front of the line

## id = the library manifest id (matches ASSETS.lock). Furniture origins are their back-left floor
## corner (front faces +z); food origins are centred on the base.
const PLACED := [
	{"id": "prop.furniture.kitchen_fridge_large", "path": "furniture/kitchenFridgeLarge.glb", "pos": Vector3(-1.0, 0, -0.04)},
	{"id": "prop.furniture.kitchen_cabinet", "path": "furniture/kitchenCabinet.glb", "pos": Vector3(-0.48, 0, 0)},
	{"id": "prop.furniture.kitchen_stove", "path": "furniture/kitchenStove.glb", "pos": Vector3(-0.05, 0, 0)},
	{"id": "prop.furniture.hood_large", "path": "furniture/hoodLarge.glb", "pos": Vector3(-0.05, 0.78, -0.165)},
	{"id": "prop.furniture.kitchen_cabinet_drawer", "path": "furniture/kitchenCabinetDrawer.glb", "pos": Vector3(0.38, 0, 0)},
	{"id": "prop.furniture.kitchen_sink", "path": "furniture/kitchenSink.glb", "pos": Vector3(0.81, 0, 0)},
	{"id": "prop.furniture.kitchen_bar", "path": "furniture/kitchenBar.glb", "pos": Vector3(-0.05, 0, BAR_Z)},
	{"id": "prop.food.frying_pan", "path": "food/frying-pan.glb", "pos": Vector3(0.06, TOP, -0.12), "rot": 20.0},
	{"id": "prop.food.pot_stew", "path": "food/pot-stew.glb", "pos": Vector3(0.28, TOP, -0.26)},
	{"id": "prop.food.cutting_board", "path": "food/cutting-board.glb", "pos": Vector3(0.595, TOP, -0.2)},
	{"id": "prop.food.fish", "path": "food/fish.glb", "pos": Vector3(0.595, TOP + 0.015, -0.16)},
	{"id": "prop.food.cooking_knife_chopping", "path": "food/cooking-knife-chopping.glb", "pos": Vector3(0.6, TOP, -0.05)},
	{"id": "prop.food.plate", "path": "food/plate.glb", "pos": Vector3(0.06, BAR_TOP, BAR_Z - 0.1)},
	{"id": "prop.food.burger", "path": "food/burger.glb", "pos": Vector3(0.06, BAR_TOP + 0.022, BAR_Z - 0.1)},
	{"id": "prop.food.fries", "path": "food/fries.glb", "pos": Vector3(0.27, BAR_TOP, BAR_Z - 0.1), "rot": -25.0},
]


func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("1b1f2a")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("8a8fa3")
	e.ambient_light_energy = 0.7
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-30), 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = not get_node("/root/Settings").get_value("low_graphics")
	add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(4, 4)
	floor_mesh.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("3a3f4d")
	floor_mesh.material_override = mat
	floor_mesh.name = "Floor"
	add_child(floor_mesh)
	var props := Node3D.new()
	props.name = "Props"
	add_child(props)
	for p in PLACED:
		var node: Node3D = (load(LIB + p.path) as PackedScene).instantiate()
		node.name = String(p.id).replace(".", "_")
		node.position = p.pos
		node.rotation_degrees.y = p.get("rot", 0.0)
		if String(p.id).begins_with("prop.food."):
			node.scale = Vector3.ONE * FOOD_SCALE
		props.add_child(node)
	var wall := MeshInstance3D.new()
	var wall_quad := QuadMesh.new()
	wall_quad.size = Vector2(4, 2)
	wall.mesh = wall_quad
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color("2a2f3b")
	wall.material_override = wall_mat
	wall.position = Vector3(0.12, 1.0, -0.46)
	wall.name = "Wall"
	add_child(wall)
	# Portrait phones: hold the line's width (keep_width), so the whole line fits at 360-540 px wide.
	var cam := Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = 56
	cam.position = Vector3(0.12, 1.55, 2.2)
	add_child(cam)
	cam.look_at(Vector3(0.12, 0.36, 0.1))
	cam.current = true
	_build_ui()


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	ui.name = "UI"
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UI.theme()
	ui.add_child(root)
	var back := UI.button("BACK", func(): get_tree().change_scene_to_file("res://scenes/title.tscn"))
	back.offset_left = 24
	back.offset_right = 24 + 150
	back.offset_top = 30
	back.offset_bottom = 30 + UI.MIN_TOUCH
	root.add_child(back)
	var note := UI.label("LIBRARY PROPS\n%d Foxboard placeholders\nmain @ 9081cca" % PLACED.size(), 20, UI.DIM)
	note.name = "Note"
	note.anchor_top = 1.0
	note.anchor_bottom = 1.0
	note.anchor_right = 1.0
	note.offset_left = 24
	note.offset_right = -24
	note.offset_top = -130
	note.offset_bottom = -30
	root.add_child(note)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		get_tree().change_scene_to_file.call_deferred("res://scenes/title.tscn")


## Triangles this node draws (all MeshInstance3D surfaces under it, base LOD).
static func triangles(n: Node) -> int:
	var t := 0
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (m as MeshInstance3D).mesh
		if mesh == null:
			continue
		for s in mesh.get_surface_count():
			var a := mesh.surface_get_arrays(s)
			var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			t += (idx.size() if idx.size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return t


## World-space box around every mesh under this node.
static func world_box(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var bb: AABB = mi.global_transform * mi.mesh.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	return box


func bug_state() -> String:
	return "lib props: %d placed from Foxboard 9081cca" % PLACED.size()
