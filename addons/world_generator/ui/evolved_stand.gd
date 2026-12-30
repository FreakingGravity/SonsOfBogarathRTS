@tool
class_name WGEvolvedStand
extends SubViewport
## The people of a nation on a small stage, changed by everything they learned on the Evolution branch. Every idea makes them
## a little larger, and those in GROWS add something that can be seen.

## What grows on them, by idea.
const GROWS: PackedStringArray = ["thick_skin", "third_eye", "second_nature", "larger_broods", "hive_mind"]

var yaw := PI + 0.45
## 1 when they have just changed, then they wobble until 0.
var bounce := 0.0

var _key := 0
var _look := ShaderMaterial.new()
var _stage := Node3D.new()
var _camera := Camera3D.new()
var _clock := 0.0
var _parts: Array[MultiMesh] = []


func _init() -> void:
	own_world_3d = true
	transparent_bg = true
	add_to_group(WGView3D.GROUP)
	render_target_update_mode = UPDATE_DISABLED
	process_mode = PROCESS_MODE_ALWAYS
	_look.shader = preload("res://addons/world_generator/view3d/creature.gdshader")
	_look.set_shader_parameter("on_show", true)
	add_child(_stage)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 2.0
	_camera.near = 0.05
	add_child(_camera)
	_camera.transform = Transform3D(Basis(), Vector3(0, 1.5, 4.0)).looking_at(Vector3(0, 0.62, 0), Vector3.UP)
	var sheet := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	sheet.mesh = quad
	sheet.extra_cull_margin = 16384.0
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://addons/world_generator/view3d/ink.gdshader")
	ink.render_priority = 100
	sheet.material_override = ink
	sheet.position = Vector3(0, 0, -2)
	_camera.add_child(sheet)
	refit()


func refit() -> void:
	size = Vector2i(180, 180) if WGView3D.pixelated else Vector2i(360, 360)
	msaa_3d = Viewport.MSAA_DISABLED if WGView3D.pixelated else Viewport.MSAA_4X
	WGView3D.smoothen(self, 0.0 if WGView3D.pixelated else 1.5)


## known are the ids of the evolution ideas that are learned.
func dress(people: WGPeople, known: Array) -> void:
	if not people.ready:
		return
	var key := hash([people.get_instance_id(), known])
	if key == _key:
		return
	if _key != 0:
		bounce = 1.0
	_key = key
	_parts.clear()
	for c in _stage.get_children():
		c.queue_free()
	var s := 0.92 + 0.05 * mini(known.size(), 8)
	_add(people.near, s)
	_add(WGCreatureMesh.mesh_of(WGTownMeshes.headband(people)), s, Vector3.ZERO, Color("#d8c9a4"))
	if "thick_skin" in known:
		_add(people.meshes.gear_shields, s)
	var m := WGPropMeshes.new()
	var h := WGTownMeshes._head()
	if "third_eye" in known:
		var at := WGBattleMeshes._on(h, 0.0, 0.95, 0.62)
		m.blob(at, Vector3.ONE * 0.075, Color("#f1e3c4"), 0.0, 10, 7)
		m.blob(at + h.face * 0.052, Vector3.ONE * 0.042, Color("#a45fe0"), 0.0, 8, 6)
		m.blob(at + h.face * 0.082, Vector3.ONE * 0.02, WGTownMeshes.HOLE, 0.0, 7, 5)
		people.fit(m, 0, "head")
	var mark := m.points.size()
	if "second_nature" in known:
		# Fins down the back.
		for i in 5:
			var root := Vector3(0, 0.62 - i * 0.075, 0.13 + 0.025 * i)
			m.leaf(root, Vector3(0, 0.75, 0.9), 0.24 - 0.02 * absf(i - 1.5), 0.05, Color("#3f7ea3") if i % 2 else Color("#5fb0b5"))
		people.fit(m, mark, "back")
	if not m.points.is_empty():
		_add(WGCreatureMesh.mesh_of(people.arrays(m)), s)
	if "larger_broods" in known:
		for side: float in [-1.0, 1.0]:
			_add(people.near, 0.46, Vector3(side * 0.62, 0, 0.12))
	if "hive_mind" in known:
		var net := WGPropMeshes.new()
		var last := Vector3.ZERO
		for i in 6:
			var way := Vector3(cos(i * TAU / 5.0) * 0.36, people.tall * s + 0.26 + 0.05 * (i % 2), sin(i * TAU / 5.0) * 0.36)
			if i > 0:
				net.limb(last, way, 0.012, Color("#d9b2ff"), 4)
			if i < 5:
				net.blob(way, Vector3.ONE * 0.055, Color("#a45fe0"), 0.0, 9, 6)
			last = way
		_add(WGCreatureMesh.mesh_of(WGTownMeshes._join([], net)), 1.0)
	render_target_update_mode = UPDATE_ALWAYS


func _add(mesh: Mesh, s: float, at := Vector3.ZERO, tint := Color.WHITE) -> void:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.use_custom_data = true
	m.mesh = mesh
	m.instance_count = 1
	m.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3.ONE * s), at))
	m.set_instance_color(0, tint)
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	node.material_override = _look
	node.custom_aabb = AABB(Vector3.ONE * -10.0, Vector3.ONE * 20.0)
	_stage.add_child(node)
	_parts.append(m)


func show_it(on: bool) -> void:
	render_target_update_mode = UPDATE_ALWAYS if on and not _parts.is_empty() else UPDATE_DISABLED


func _process(delta: float) -> void:
	if render_target_update_mode == UPDATE_DISABLED:
		return
	delta = minf(delta, 0.1)
	_clock += delta
	bounce = maxf(bounce - delta * 1.6, 0.0)
	var squash := 1.0 + sin(bounce * PI * 3.0) * 0.2 * bounce
	_stage.transform.basis = Basis(Vector3.UP, yaw + sin(_clock * 0.5) * 0.25).scaled(Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash)))
	_look.set_shader_parameter("clock", _clock)
	for m in _parts:
		m.set_instance_custom_data(0, Color(fposmod(_clock * 0.3, 64.0), 0.12, -1.0, 0.3))
