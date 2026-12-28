@tool
class_name WGLandmarks
extends Node3D
## Bogarite crystals and the shrines of the nations, for the 3D view. They grow with distance, so they
## can still be found from high above the map.

## Height of a shrine and radius of the largest ball in a pile, in metres.
const SHRINE := 46.0
const BALL := 9.0
## Up to this distance they have their real size.
const NEAR := 1300.0
## The magic moves only while a crystal is closer than this, so the view can rest.
const ALIVE := 700.0
## Balls of a pile as place and radius, against the largest ball. Home crystals have the first three.
const PILE: Array[Vector4] = [Vector4(0, 1.05, 0, 1.0), Vector4(1.38, 0.62, 0.52, 0.62), Vector4(-1.18, 0.52, 0.78, 0.5),
	Vector4(-1.02, 0.66, -0.95, 0.66), Vector4(0.62, 0.42, 1.38, 0.42), Vector4(1.0, 0.75, -1.12, 0.74), Vector4(0.44, 2.2, -0.42, 0.44)]
const PILE_SIZE := {"home": 3, "wild": 5, "deep": 7}
## Where the spheres lie on a shrine, against its height.
const SOCKETS: Array[Vector3] = [Vector3(-0.25, 0.375, 0.17), Vector3(0, 0.375, 0.17), Vector3(0.25, 0.375, 0.17)]
const SOCKET_BALL := 0.085

var terrain: WGTerrain3D
var world: WGWorld:
	set(w):
		world = w
		dirty = true
## Fills the balls and the shrines when set.
var bogarite: WGBogarite:
	set(b):
		bogarite = b
		dirty = true
var color := Color("#a45fe0")
var dirty := false
var moving := false

var _stone := ShaderMaterial.new()
var _glass := ShaderMaterial.new()
var _light := ShaderMaterial.new()
var _shrines: MultiMesh
var _beds: MultiMesh
var _balls: MultiMesh
var _glows: MultiMesh


func _init() -> void:
	_stone.shader = preload("res://addons/world_generator/view3d/prop.gdshader")
	_glass.shader = preload("res://addons/world_generator/view3d/bogarite.gdshader")
	_light.shader = preload("res://addons/world_generator/view3d/glow.gdshader")
	_shrines = _add(_shrine_mesh(), _stone)
	_beds = _add(_bed_mesh(), _stone)
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 24
	ball.rings = 12
	_balls = _add(ball, _glass)
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2, 2)
	_glows = _add(sheet, _light)


func _add(mesh: Mesh, material: Material) -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.use_custom_data = true
	m.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	add_child(node)
	return m


## Copies the view's settings and sets every landmark to its size for this distance.
func refresh(sketch: bool) -> void:
	dirty = false
	moving = false
	if world == null or terrain.relief == null:
		return
	for key in ["shape_map", "light_map", "world_size", "cells", "eye", "height_scale", "haze", "show_water", "submerged", "murk"]:
		for m: ShaderMaterial in [_stone, _glass, _light]:
			m.set_shader_parameter(key, terrain.shared(key))
	_glass.set_shader_parameter("sketch", sketch)
	var shrines := PackedFloat32Array()
	var beds := PackedFloat32Array()
	var balls := PackedFloat32Array()
	var glows := PackedFloat32Array()
	var layer := terrain.relief.layer
	for c in world.crystals:
		if c.layer != layer:
			continue
		var at := _ground(c.pos)
		var far := terrain.camera.position.distance_to(at)
		moving = moving or far < ALIVE
		var r := BALL * _growth(far) * (1.25 if c.kind == "deep" else 1.0)
		var full := bogarite.power_of(c.id) / maxf(c.power, 1.0) if bogarite else 1.0
		_put(beds, at, Vector3.ZERO, r, Vector4(1.0, 1.0, c.id * 2.4, 0.0), Color.WHITE)
		for i: int in PILE_SIZE[c.kind]:
			var spot := PILE[i]
			var off := Vector3(spot.x, spot.y, spot.z).rotated(Vector3.UP, c.id * 1.7) * r
			_put(balls, at, off, spot.w * r, Vector4(off.x, off.z, full * 0.6, i * 1.9 + c.id), color)
		_put(glows, at, Vector3(0, r, 0), r * 3.6, Vector4(0, 0, (0.08 + 0.3 * full) * (1.0 if layer < 0 else 1.7), 0), color)
	if layer < 0:
		for s in world.shrines:
			var at := _ground(s.pos)
			var far := terrain.camera.position.distance_to(at)
			var tall := SHRINE * _growth(far)
			_put(shrines, at, Vector3.ZERO, tall, Vector4(1.0, 1.0, 0.0, 0.0), Color.WHITE)
			var laid: int = bogarite.nations[s.player].shrine if bogarite and s.player < bogarite.nations.size() else 0
			moving = moving or (laid > 0 and far < ALIVE)
			for i in mini(laid, SOCKETS.size()):
				var off := SOCKETS[i] * tall
				_put(balls, at, off, SOCKET_BALL * tall, Vector4(off.x, off.z, 0.6, i * 2.0), color)
				_put(glows, at, off, SOCKET_BALL * tall * 3.6, Vector4(off.x, off.z, 0.55, 0), color)
	for pair: Array in [[_shrines, shrines], [_beds, beds], [_balls, balls], [_glows, glows]]:
		var m: MultiMesh = pair[0]
		var rows: PackedFloat32Array = pair[1]
		var n := rows.size() / 20
		if m.instance_count < n:
			m.instance_count = n + 32
		m.visible_instance_count = n
		if n > 0:
			rows.resize(m.instance_count * 20)
			m.buffer = rows


func materials() -> Array[ShaderMaterial]:
	return [_stone, _glass, _light]


func _ground(cell: Vector2i) -> Vector3:
	return terrain.to_world(Vector2(cell) + Vector2(0.5, 0.5), true)


func _growth(far: float) -> float:
	return maxf(far / NEAR, 1.0)


func _put(rows: PackedFloat32Array, at: Vector3, off: Vector3, s: float, custom: Vector4, tint: Color) -> void:
	# The shaders add the height of the ground.
	rows.append_array([s, 0.0, 0.0, at.x + off.x, 0.0, s, 0.0, off.y, 0.0, 0.0, s, at.z + off.z,
		tint.r, tint.g, tint.b, 1.0, custom.x, custom.y, custom.z, custom.w])


## A rough bed of stone that holds a pile of balls.
static func _bed_mesh() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(2.0, 1.4)
	m.blob(Vector3(0, -0.05, 0), Vector3(1.9, 0.42, 1.7), Color("#5c5560"), 0.3, 9)
	for i in 6:
		var way := Vector3(cos(i * 1.05), 0, sin(i * 1.05))
		m.blob(way * 1.75 + Vector3(0, 0.12, 0), Vector3(0.42, 0.34 + 0.12 * (i % 3), 0.36), Color("#6d6670") if i % 2 else Color("#4f4954"), 0.35)
	return m.mesh()


## Steps, an altar with three hollows, and a pointed arch of rough stone behind it.
static func _shrine_mesh() -> ArrayMesh:
	var m := WGPropMeshes.new()
	var stone := Color("#7a8178")
	var dark := Color("#5b615b")
	m.shadow(0.5, 0.8)
	m.cone(Vector3(0, -0.25, 0), 0.62, 0.60, 0.31, dark, 10, 0.05)
	m.cone(Vector3(0, 0.06, 0), 0.50, 0.48, 0.08, stone, 10, 0.05)
	_block(m, Vector3(0, 0.22, 0.17), Vector3(0.36, 0.09, 0.10), dark)
	_block(m, Vector3(0, 0.30, 0.17), Vector3(0.40, 0.02, 0.13), stone)
	# The arch: four blocks up each side, then two leaning halves that meet in a point.
	for side: float in [-1.0, 1.0]:
		for i in 4:
			_block(m, Vector3(side * 0.33, 0.20 + i * 0.125, -0.14), Vector3(0.075 + 0.008 * (i % 2), 0.060, 0.085 - 0.006 * (i % 2)), stone if (i + int(side)) % 2 else Color("#6a716a"))
		m.limb(Vector3(side * 0.33, 0.66, -0.14), Vector3(side * 0.20, 0.86, -0.14), 0.085, stone, 4)
		m.limb(Vector3(side * 0.21, 0.85, -0.14), Vector3(0, 0.99, -0.14), 0.082, Color("#6a716a"), 4)
	for i in 3:
		m.cone(Vector3(SOCKETS[i].x, 0.315, SOCKETS[i].z), 0.075, 0.06, 0.02, Color("#4a3a55"), 8)
	return m.mesh()


static func _block(m: WGPropMeshes, middle: Vector3, half: Vector3, tint: Color) -> void:
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = half[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = half[(axis + 2) % 3]
			var c := middle + out * half[axis]
			m.quad(c - u - v, c + u - v, c + u + v, c - u + v, tint, out)
