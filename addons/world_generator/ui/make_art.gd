@tool
class_name WGMakeArt
extends SubViewport
## Small pictures of all bases and pieces, and of what the nation has now ("home", "tool", "weapon"), drawn once
## from the same models as in the world. See WGMakes.

const CELL := Vector2i(116, 72)
const HOME := 0.040

var _order: Array[String] = []
var _cell := CELL
var _key := ""


## Draws everything again if something about it changed.
func paint(makes: WGMakes, player: int, habit: String, age: int) -> void:
	var mine := makes.of(player)
	_paint_all(makes.bases, makes.parts, mine, habit, age)


## Draws all bases and pieces for a page about them, as goblins make them.
func paint_book(tables: WGTables) -> void:
	var by := func(list: Array) -> Dictionary:
		var out := {}
		for b in list:
			out[b.id] = b
		return out
	var none := {"base": "", "parts": {}}
	_paint_all(by.call(tables.make_bases), by.call(tables.make_parts), {"home": {"base": "bone_hut", "parts": {}}, "tool": none, "weapon": none}, "crowd", 0)


func _paint_all(bases: Dictionary, parts: Dictionary, mine: Dictionary, habit: String, age: int) -> void:
	var key := str([mine.home, mine.tool, mine.weapon, habit, age, WGView3D.pixelated])
	if key == _key:
		return
	_key = key
	_cell = CELL if WGView3D.pixelated else CELL * 2
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_order.clear()
	# Animals have pictures of their own.
	_order.assign(bases.keys().filter(func(id): return not bases[id].has("animal")) + parts.keys() + Array(WGMakes.KINDS))
	size = Vector2i(_cell.x * _order.size(), _cell.y)
	_stage()
	for i in _order.size():
		var id := _order[i]
		var b: Dictionary = bases.get(id, parts.get(id, {}))
		if b.is_empty():
			if id == "home":
				var house := WGMakeMeshes.home(mine.home.base)
				_put_home(i, house if house else WGCityMeshes.hut(habit, age), mine.home.parts.values())
			elif mine[id].base != "":
				var m := WGPropMeshes.new()
				WGMakeMeshes._base(m, mine[id].base, mine[id].parts.get("head", ""))
				for slot: String in mine[id].parts:
					if slot != "bag":
						WGMakeMeshes._piece(m, mine[id].parts[slot], mine[id].base)
				_put_hand(i, m.mesh())
		elif b.for == "home":
			var house := WGMakeMeshes.home(id)
			_put_home(i, house if house else WGCityMeshes.hut(habit, age), [id] if not b.has("slots") else [])
		elif b.for in WGMakes.MACHINES:
			_put_hand(i, WGEngineMeshes.picture(b), true)
		else:
			_put_hand(i, WGMakeMeshes.picture(b), b.get("slot", "") in ["bag", "handle"])
	render_target_update_mode = SubViewport.UPDATE_ONCE


## A picture of one mesh alone, for the files of the cards.
func paint_one(mesh: Mesh) -> void:
	_order = ["one"]
	size = _cell
	_stage()
	_put_hand(0, mesh, true)
	render_target_update_mode = SubViewport.UPDATE_ONCE


func _spot(i: int) -> Vector3:
	return Vector3((i - (_order.size() - 1) * 0.5) * 1.3 * CELL.x / CELL.y, 0, 0)


func _put_home(i: int, house: ArrayMesh, parts: Array) -> void:
	var up := "stilt_feet" in parts
	var s := HOME * (0.80 if up else 0.90 if "smoke_pots" in parts else 1.0)
	var at := Transform3D(Basis(Vector3.UP, 0.35).scaled(Vector3.ONE * s), _spot(i) + Vector3(0, 0, -0.55))
	var lifted := at.translated(Vector3(0, WGMakeMeshes.LIFT * s if up else 0.0, 0))
	_put(WGMakeMeshes.off_ground(house) if up else house, lifted)
	for id: String in parts:
		_put(WGMakeMeshes.added(id), at if id == "stilt_feet" else lifted)


## Lays a tool across the picture, as large as it fits.
func _put_hand(i: int, mesh: Mesh, stands := false) -> void:
	var turn := Basis(Vector3.UP, 2.5) if stands else Basis()
	if _order[0] == "one":
		turn = Basis(Vector3.UP, 0.15)
	elif not stands:
		var a := WGMakeMeshes.axis()
		var way := Vector3(0.82, 0.57, 0)
		turn = Basis(way, Vector3(0.57, -0.82, 0.0), way.cross(Vector3(0.57, -0.82, 0.0))) * Basis(a[0], a[2], a[0].cross(a[2])).inverse()
	var box := AABB()
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for n in points.size():
		var p := turn * points[n]
		box = AABB(p, Vector3.ZERO) if n == 0 else box.expand(p)
	var s := minf(1.78 / box.size.x, 1.06 / (box.size.y * 0.87 + box.size.z * 0.5))
	var middle := Vector3(0, 0.62, 0) if not stands else Vector3(0, 0.58, 0)
	_put(mesh, Transform3D(turn.scaled(Vector3.ONE * s), _spot(i) + middle - box.get_center() * s))


func _put(mesh: Mesh, where: Transform3D) -> void:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.use_custom_data = true
	m.mesh = mesh
	m.instance_count = 1
	m.set_instance_transform(0, where)
	m.set_instance_color(0, Color.WHITE)
	m.set_instance_custom_data(0, Color(0, 0, 0, 0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	node.material_override = _look
	add_child(node)


var _look: ShaderMaterial


func _stage() -> void:
	own_world_3d = true
	_look = ShaderMaterial.new()
	_look.shader = preload("res://addons/world_generator/view3d/creature.gdshader")
	_look.set_shader_parameter("on_show", true)
	var plain := StandardMaterial3D.new()
	plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plain.albedo_color = Color("#b7bd86")
	var sheet := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(90, 4)
	sheet.mesh = plane
	sheet.position = Vector3(0, -0.01, 0)
	sheet.material_override = plain
	add_child(sheet)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.3
	camera.near = 0.05
	add_child(camera)
	camera.transform = Transform3D(Basis(), Vector3(0, 2.3, 3.6)).looking_at(Vector3(0, 0.46, 0), Vector3.UP)
	var ink_sheet := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	ink_sheet.mesh = quad
	ink_sheet.extra_cull_margin = 16384.0
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://addons/world_generator/view3d/ink.gdshader")
	ink.render_priority = 100
	ink_sheet.material_override = ink
	ink_sheet.position = Vector3(0, 0, -2)
	camera.add_child(ink_sheet)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_COLOR
	air.environment.background_color = Color("#e9d3a0")
	add_child(air)
	msaa_3d = Viewport.MSAA_DISABLED if WGView3D.pixelated else Viewport.MSAA_4X
	WGView3D.smoothen(self, 0.0 if WGView3D.pixelated else 1.5)


## Draws the picture of a base or a piece, or of "home", "tool" or "weapon", cut to fit the box.
func draw(canvas: CanvasItem, id: String, box: Rect2, tint := Color.WHITE) -> void:
	var i := _order.find(id)
	if i < 0:
		canvas.draw_rect(box, Color("#e9d3a0"))
		return
	var from := Rect2(Vector2(i * _cell.x, 0), _cell)
	var share := (box.size.x / box.size.y) / (from.size.x / from.size.y)
	if share < 1.0:
		from = Rect2(from.position + Vector2(from.size.x * (1.0 - share) * 0.5, 0), Vector2(from.size.x * share, from.size.y))
	else:
		from = Rect2(from.position + Vector2(0, from.size.y * (1.0 - 1.0 / share) * 0.5), Vector2(from.size.x, from.size.y / share))
	canvas.draw_texture_rect_region(get_texture(), box, from, tint)
