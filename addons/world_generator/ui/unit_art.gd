@tool
class_name WGUnitArt
extends SubViewport
## Small pictures of every unit for its card, drawn once from the same models as in battle.

const CELL := Vector2i(116, 72)

var _order: Array[String] = []
var _ready_to_show := false
var _kinds := {}
var _people: WGPeople
## The pictures are larger when nothing is drawn in pixels.
var _cell := CELL
## Units on a mount, a vehicle or with an engine, by machine().
var _machines := {}
var _beasts := {}


func _init() -> void:
	add_to_group(WGView3D.GROUP)


func refit() -> void:
	if _people:
		var again := _people
		_people = null
		paint(_kinds, again, _machines.values())


## The name of the picture of somebody with a machine, see WGMakes.rig().
static func machine(unit: Dictionary) -> String:
	return "%s:%s" % [unit.body, ",".join(unit.parts)]


## people are the player's own, see WGTowns3D.people(), and machines are units with a "body". Does nothing if they are
## in the pictures already.
func paint(kinds: Dictionary, people: WGPeople, machines: Array = []) -> void:
	var with := {}
	for unit: Dictionary in machines:
		if unit.has("body"):
			with[machine(unit)] = unit
	if people == _people and with.keys().all(func(id): return _machines.has(id)):
		return
	_machines = with
	_kinds = kinds
	_people = people
	_cell = CELL if WGView3D.pixelated else CELL * 2
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_order.clear()
	for id: String in kinds:
		if not kinds[id].has("animal"):
			_order.append(id)
	_order.append("spy")
	_order.append_array(with.keys())
	own_world_3d = true
	size = Vector2i(_cell.x * _order.size(), _cell.y)
	var look := ShaderMaterial.new()
	look.shader = preload("res://addons/world_generator/view3d/creature.gdshader")
	look.set_shader_parameter("on_show", true)
	var wide := 1.3 * CELL.x / CELL.y
	var box := people.near.get_aabb().size
	var bulk := maxf(box.x, box.z)
	for i in _order.size():
		var id := _order[i]
		if with.has(id):
			_put_machine(with[id], look, Vector3((i - (_order.size() - 1) * 0.5) * wide, 0, 0))
			continue
		# Three of a kind, unless one alone fills the picture and they would hide what they carry.
		if kinds.get(id, {}).has("ship"):
			var there := Transform3D(Basis(Vector3.UP, 0.85).scaled(Vector3.ONE * 0.029), Vector3((i - (_order.size() - 1) * 0.5) * wide, 0, -0.1))
			_put(WGShipMeshes.hull(kinds[id].ship), look, there)
			_put(WGShipMeshes.cloth(kinds[id].ship), look, there, Color("#c98a4b"))
			continue
		var many := 1 if id in ["chief", "spy"] or bulk > 1.0 else 3
		for k in many:
			var spot := Vector3((i - (_order.size() - 1) * 0.5) * wide + (k - (many - 1) * 0.5) * 0.52, 0, -0.42 * (k % 2) - 0.1)
			var turn := PI + 0.35 + (k - 1) * 0.25
			for mesh: Mesh in [people.near, people.meshes.get("gear_" + id, people.meshes.gear_clubs)]:
				if mesh == people.near or id != "sledges" or k == 0:
					_put(mesh, look, Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * 0.98), spot))
	var plain := StandardMaterial3D.new()
	plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plain.albedo_color = Color("#b7bd86")
	var sheet := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 6)
	sheet.mesh = plane
	sheet.position = Vector3(0, -0.02, 0)
	sheet.material_override = plain
	add_child(sheet)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.3
	camera.near = 0.05
	add_child(camera)
	camera.transform = Transform3D(Basis(), Vector3(0, 1.5, 4.0)).looking_at(Vector3(0, 0.52, 0), Vector3.UP)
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
	render_target_update_mode = SubViewport.UPDATE_ONCE
	_ready_to_show = true


## As large as it fits, with whoever rides it or stands beside it.
func _put_machine(unit: Dictionary, look: Material, at: Vector3) -> void:
	var spec := {}
	var some: Array = []
	if unit.has("mount"):
		var id: String = unit.mount.id
		if not _beasts.has(id):
			spec = WGCreatures.new(null, WGTables.load_default()).make(id, [])
			_beasts[id] = {"spec": spec, "mesh": WGCreatureMesh.mesh_of(WGCreatureMesh.arrays(spec, 26))}
		spec = _beasts[id].spec
		some = [[_beasts[id].mesh, Transform3D()], [WGCreatureMesh.mesh_of(WGEngineMeshes.hull(unit.body, unit.parts, spec)), Transform3D()]]
	else:
		some = [[WGCreatureMesh.mesh_of(WGEngineMeshes.whole(unit.body, unit.parts)), Transform3D()]]
	some.append([WGCreatureMesh.mesh_of(WGEngineMeshes.trim(unit.body, spec)), Transform3D(), Color("#c23a26")])
	var seats := WGEngineMeshes.seats(unit.body, spec)
	for spot in seats:
		for mesh: Mesh in [_people.near, _people.meshes.gear_clubs] if spot == seats[-1] else [_people.near]:
			some.append([mesh, Transform3D(Basis.from_scale(Vector3.ONE * 0.82), spot - Vector3(0, 0.08, 0))])
	if seats.is_empty():
		some.append([_people.near, Transform3D(Basis(Vector3.UP, -0.4), Vector3(-1.0, 0, 0.35))])
	var turn := Basis(Vector3.UP, PI + 0.75)
	var box := AABB()
	for n in some.size():
		var b: AABB = Transform3D(turn, Vector3.ZERO) * (some[n][1] * some[n][0].get_aabb())
		box = b if n == 0 else box.merge(b)
	var s := minf(1.95 / box.size.x, 1.2 / (box.size.y * 0.97 + box.size.z * 0.25))
	var middle := box.get_center() * Vector3(1, 0, 1)
	for one in some:
		_put(one[0], look, Transform3D(turn.scaled(Vector3.ONE * s), at - middle * s) * one[1], one[2] if one.size() > 2 else Color.WHITE)


func _put(mesh: Mesh, look: Material, where: Transform3D, tint := Color.WHITE) -> void:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.use_custom_data = true
	m.mesh = mesh
	m.instance_count = 1
	m.set_instance_transform(0, where)
	m.set_instance_color(0, tint)
	m.set_instance_custom_data(0, Color(0, 0, -1, 0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	node.material_override = look
	add_child(node)


## Draws the picture of a unit into a box, cut to fit.
func draw(canvas: CanvasItem, kind: Dictionary, box: Rect2, tint := Color.WHITE) -> void:
	var from := Rect2(Vector2.ZERO, _cell)
	var picture: Texture2D
	if kind.has("animal"):
		picture = WGDeckHud.picture("body_" + str(kind.animal.land))
		from.size = picture.get_size() if picture else Vector2.ONE
	else:
		var i := _order.find(machine(kind) if kind.has("body") else str(kind.id))
		if i >= 0 and _ready_to_show:
			picture = get_texture()
			from.position.x = i * _cell.x
	if picture == null:
		canvas.draw_rect(box, Color("#e9d3a0"))
		return
	# A narrow box shows the middle.
	var share := (box.size.x / box.size.y) / (from.size.x / from.size.y)
	if share < 1.0:
		from = Rect2(from.position + Vector2(from.size.x * (1.0 - share) * 0.5, 0), Vector2(from.size.x * share, from.size.y))
	else:
		from = Rect2(from.position + Vector2(0, from.size.y * (1.0 - 1.0 / share) * 0.5), Vector2(from.size.x, from.size.y / share))
	canvas.draw_texture_rect_region(picture, box, from, tint)
