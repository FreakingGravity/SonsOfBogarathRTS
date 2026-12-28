@tool
class_name WGCarTrail
extends Node3D
## What the car leaves behind: tire smoke, spray, jet smoke and bubbles, and skid marks on the ground.
## Old ones make room for new ones, so it never grows.

const PUFFS := 400
const MARKS := 700
const PUFF := 0
const FIREBALL := 1
const TIRE := Color("#d6d0c3")
const FOAM := Color("#eef3e9")
const BUBBLE := Color("#a9ded4")

var look := ShaderMaterial.new()
var clock := 0.0

var _puffs := MultiMesh.new()
var _marks := MultiMesh.new()
var _next_puff := 0
var _next_mark := 0
var _over := 0.0
var _rng := RandomNumberGenerator.new()


## The skid marks use the car's own material, which knows how to lie on the ground.
func setup(ground: ShaderMaterial) -> void:
	top_level = true
	look.shader = preload("res://addons/world_generator/view3d/scene_fx.gdshader")
	look.set_shader_parameter("shrinking", true)
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2, 2)
	_node(_puffs, sheet, look, PUFFS, true)
	var strip := WGPropMeshes.new()
	strip.quad(Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5), Color(0, 0, 0, 0.2), Vector3.UP)
	_node(_marks, strip.mesh(), ground, MARKS, false)


func _node(m: MultiMesh, mesh: Mesh, material: Material, count: int, painted: bool) -> void:
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = painted
	m.use_custom_data = painted
	m.mesh = mesh
	m.instance_count = count
	m.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	add_child(node)


func clear() -> void:
	clock = 0.0
	_over = 0.0
	_next_puff = 0
	_next_mark = 0
	_puffs.visible_instance_count = 0
	_marks.visible_instance_count = 0


## True while something still drifts.
func busy() -> bool:
	return clock < _over


func pass_time(delta: float) -> void:
	clock += delta
	look.set_shader_parameter("clock", clock)


func puff(kind: int, at: Vector3, speed: Vector3, life: float, sizes: Vector2, color: Color, gravity := 0.0, drag := 0.0) -> void:
	life *= _rng.randf_range(0.75, 1.25)
	var i := _next_puff % PUFFS
	_puffs.set_instance_transform(i, Transform3D(speed, Vector3(clock, life, gravity), Vector3(sizes.x, sizes.y, drag), at))
	_puffs.set_instance_color(i, color)
	_puffs.set_instance_custom_data(i, Color(kind, _rng.randf(), 0.0, 0.0))
	_next_puff += 1
	_puffs.visible_instance_count = mini(_next_puff, PUFFS)
	_over = maxf(_over, clock + life)


## A strip of rubber from one place to the next.
func mark(from: Vector3, to: Vector3, width: float) -> void:
	var way := Vector3(to.x - from.x, 0, to.z - from.z)
	var side := Vector3(-way.z, 0, way.x).normalized() * width
	# A little longer than the way, so a bend shows no gaps.
	_marks.set_instance_transform(_next_mark % MARKS, Transform3D(side, Vector3.UP, way * 1.12, (from + to) * 0.5))
	_next_mark += 1
	_marks.visible_instance_count = mini(_next_mark, MARKS)


func marks() -> int:
	return _marks.visible_instance_count


func any(size: float) -> Vector3:
	return Vector3(_rng.randf_range(-size, size), _rng.randf_range(-size, size), _rng.randf_range(-size, size))
