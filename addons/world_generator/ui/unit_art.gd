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


func _init() -> void:
	add_to_group(WGView3D.GROUP)


func refit() -> void:
	if _people:
		var again := _people
		_people = null
		paint(_kinds, again)


## people are the player's own, see WGTowns3D.people(). Does nothing if they are in the pictures already.
func paint(kinds: Dictionary, people: WGPeople) -> void:
	if people == _people:
		return
	_kinds = kinds
	_people = people
	_cell = CELL if WGView3D.pixelated else CELL * 2
	for c in get_children():
		c.queue_free()
	_order.clear()
	for id: String in kinds:
		if not kinds[id].has("animal"):
			_order.append(id)
	_order.append("spy")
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
		var i := _order.find(kind.id)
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
