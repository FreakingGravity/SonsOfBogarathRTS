@tool
class_name WGCreatureStand
extends SubViewport
## A small stage of its own with one creature on it, for pictures of creatures on a HUD. Tell it what to show
## and draw its texture. Models are made in a thread, one after the other for all stands together.

## Only one at a time: Godot 4.8 can crash when two threads run the same new code.
static var _at_work: WGCreatureStand

## How fine the model is made, see WGCreatureMesh.arrays().
var fine := 40
## Whether it moves. A stand that is still only draws when something changed.
var alive := true: set = _set_alive
var yaw := 0.6
## 1 when it has just landed, then it wobbles until 0.
var bounce := 0.0

var _pixels := Vector2i.ZERO
var _wanted := {}
var _shown := ""
var _making := ""
var _task := -1
var _arrays: Array = []
var _multi := MultiMesh.new()
var _camera := Camera3D.new()
var _look := ShaderMaterial.new()
var _box := AABB(Vector3(-1, 0, -1), Vector3(2, 1.4, 2))
var _clock := 0.0


func _init(pixels := Vector2i(150, 100)) -> void:
	own_world_3d = true
	transparent_bg = true
	_pixels = pixels
	add_to_group(WGView3D.GROUP)
	render_target_update_mode = UPDATE_DISABLED
	process_mode = PROCESS_MODE_ALWAYS
	_look.shader = preload("res://addons/world_generator/view3d/creature.gdshader")
	_look.set_shader_parameter("on_show", true)
	_multi.transform_format = MultiMesh.TRANSFORM_3D
	_multi.use_colors = true
	_multi.use_custom_data = true
	var node := MultiMeshInstance3D.new()
	node.multimesh = _multi
	node.material_override = _look
	node.custom_aabb = AABB(Vector3.ONE * -100.0, Vector3.ONE * 200.0)
	add_child(node)
	_camera.fov = 26.0
	_camera.near = 0.05
	add_child(_camera)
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


## Large pixels, or a smooth picture, see WGView3D.pixelated.
func refit() -> void:
	size = _pixels if WGView3D.pixelated else _pixels * 2
	msaa_3d = Viewport.MSAA_DISABLED if WGView3D.pixelated else Viewport.MSAA_4X
	WGView3D.smoothen(self, 0.0 if WGView3D.pixelated else 1.5)
	if _multi.instance_count > 0:
		_refresh()


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	if _at_work == self:
		_at_work = null


## Shows a creature as WGCreatures.make() returns it, or nothing for {}.
func show_creature(made: Dictionary) -> void:
	_wanted = made
	if made.is_empty():
		_multi.instance_count = 0
		_shown = ""
		_refresh()


## True once the creature that was asked for can be seen.
func ready_to_see() -> bool:
	return not _wanted.is_empty() and _shown == _wanted.key


## True if there is any creature to see, also while the next one is made.
func has_picture() -> bool:
	return _multi.instance_count > 0


func _set_alive(on: bool) -> void:
	alive = on
	_refresh()


func _refresh() -> void:
	render_target_update_mode = UPDATE_ALWAYS if alive and _multi.instance_count > 0 else UPDATE_ONCE


func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	if not _wanted.is_empty() and _wanted.key != _shown and _task < 0 and _at_work == null:
		_at_work = self
		_making = _wanted.key
		_task = WorkerThreadPool.add_task(_sculpt.bind(_wanted, fine))
	if not alive or _multi.instance_count == 0:
		return
	_clock += delta
	yaw += delta * 0.4
	bounce = maxf(bounce - delta * 2.2, 0.0)
	_place()


func _place() -> void:
	var squash := 1.0 + sin(bounce * PI * 3.0) * 0.16 * bounce
	_look.set_shader_parameter("clock", _clock)
	_multi.set_instance_transform(0, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash)))))
	_multi.set_instance_custom_data(0, Color(fposmod(_clock * 0.35, 64.0), 0.25, 0.12 if _wanted.get("shape", {}).get("wings", "none") != "none" else 0.0, 0.3))
	var middle := _box.get_center()
	var wide := Vector2(_box.size.x, _box.size.z).length() * 0.5
	var shape := float(size.x) / size.y
	var away := maxf(_box.size.y * 0.5 + wide * 0.30, wide * 0.92 / shape) / tan(deg_to_rad(13.0)) * 1.0 + wide * 0.15
	_camera.position = Vector3(0, middle.y, 0) + Vector3(0, sin(0.24), cos(0.24)) * away
	_camera.basis = Basis.looking_at(Vector3(0, middle.y, 0) - _camera.position)


func _sculpt(spec: Dictionary, how_fine: int) -> void:
	_arrays = WGCreatureMesh.arrays(spec, how_fine)
	_on_sculpted.call_deferred()


func _on_sculpted() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_at_work = null
	if _wanted.is_empty():
		return
	_multi.mesh = WGCreatureMesh.mesh_of(_arrays)
	_multi.instance_count = 1
	_multi.set_instance_color(0, Color.WHITE)
	_box = _multi.mesh.get_aabb()
	_shown = _making
	bounce = 1.0
	_place()
	_refresh()
