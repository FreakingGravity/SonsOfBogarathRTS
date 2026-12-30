@tool
class_name WGVisitors
extends Node3D
## Draws the giants on their way and the dragon, wherever WGGiants and WGDragon say they are.

## They grow a little beyond this distance, so they are easier to find, but never more than MOST times.
## From further away their names show where they are. World units.
const NEAR := 1700.0
const MOST := 1.8
## Closer than this the view stays awake to see them move.
const ALIVE := 4500.0
const FINE := 62

var terrain: WGTerrain3D
var creatures: WGCreatures: set = _set_creatures
var giants: WGGiants
var dragon: WGDragon
var material := ShaderMaterial.new()
## They only show where the player sees them. Null shows them everywhere.
var fog: WGFog
var moving := false
var dirty := true
## The dragon breathes fire just now.
var burning := false
## What is on show, for the map markers and the camera: { key, name, color, at (cell), spot (middle, world), size }
var shown: Array[Dictionary] = []

var _bodies := {}
var _task := -1
var _made: Array = []
var _building := ""

signal built


func _init() -> void:
	material.shader = preload("res://addons/world_generator/view3d/creature.gdshader")


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _set_creatures(c: WGCreatures) -> void:
	creatures = c
	for key in _bodies:
		_bodies[key].queue_free()
	_bodies.clear()
	shown.clear()


func refresh(sketch: bool, clock: float) -> void:
	moving = false
	dirty = false
	burning = false
	shown.clear()
	if terrain.relief == null or creatures == null:
		return
	for key in ["shape_map", "world_size", "cells", "eye", "height_scale", "haze", "show_water", "submerged", "murk"]:
		material.set_shader_parameter(key, terrain.shared(key))
	material.set_shader_parameter("sketch", sketch)
	# Large things move slowly.
	material.set_shader_parameter("clock", clock * 0.45)
	var used := {}
	if terrain.relief.layer < 0 and visible:
		if giants:
			for v in giants.visits:
				if fog and not fog.sees(giants.whereabouts(v).at, -1):
					continue
				used[v.giant] = true
				_put_giant(v)
		if dragon and dragon.exists() and not dragon.nations.is_empty() and (fog == null or fog.sees(dragon.whereabouts().at, -1)):
			used.dragon = true
			_put_dragon()
	for key in _bodies:
		_bodies[key].visible = used.has(key)


func _put_giant(v: Dictionary) -> void:
	var kind: Dictionary = giants.kinds[v.giant]
	var now := giants.whereabouts(v)
	var at := terrain.to_world(now.at, true)
	var size := _size(kind.size, at)
	var top := terrain.surface_height(Vector2(at.x, at.z))
	var y: float = _ground(Vector2(at.x, at.z), size)
	match str(kind.home):
		"air":
			y = _over(Vector2(at.x, at.z)) + now.high + now.sunk * 500.0
		"sea":
			y = maxf(top - size * 0.42, at.y) + sin(giants.clock * 0.35) * size * 0.05 - now.sunk * size * 1.6
		_:
			# Up to the belly in water, then it swims.
			y = maxf(y, top - size * 0.5) - now.sunk * size * 1.7
	_put(v.giant, kind, now, Vector3(at.x, y, at.z), size, {"air": 0.55, "sea": 0.3}.get(str(kind.home), 0.04))


func _put_dragon() -> void:
	var now := dragon.whereabouts()
	now.pace = 0.0
	now.gone = 0.0
	burning = now.breath > 0.02
	var at := terrain.to_world(now.at)
	var size := _size(dragon.data.size, at)
	var home := _ground(Vector2(at.x, at.z), size) + WGLandmarks.HOARD_TOP * size / float(dragon.data.size)
	var y := lerpf(home, _over(Vector2(at.x, at.z)) + WGDragon.HIGH, clampf(now.high / WGDragon.HIGH, 0.0, 1.5)) if now.flying else home
	_put("dragon", dragon.data, now, Vector3(at.x, y, at.z), size, lerpf(-1.0, 0.6, clampf(now.high / 40.0, 0.0, 1.0)))


func _put(key: String, kind: Dictionary, now: Dictionary, at: Vector3, size: float, beat: float) -> void:
	shown.append({"key": key, "name": kind.name, "color": kind.get("color", "#8f978a"), "at": now.at, "spot": at + Vector3(0, size * 0.7, 0), "size": size, "yaw": now.yaw})
	moving = moving or terrain.camera.position.distance_to(at) < ALIVE
	if not _bodies.has(key):
		if _task < 0:
			_building = key
			_task = WorkerThreadPool.add_task(_sculpt.bind(creatures.make(key, [])))
		return
	var m: MultiMesh = _bodies[key].multimesh
	m.set_instance_transform(0, Transform3D(Basis(Vector3.UP, now.yaw).scaled(Vector3.ONE * size), at))
	m.set_instance_custom_data(0, Color(fposmod(now.gone * terrain.relief.world_meters / terrain.relief.size / (size * 0.75), 64.0), now.pace, beat, 0.37))


func _size(size: float, at: Vector3) -> float:
	return size * growth(terrain.camera.position.distance_to(at))


static func growth(far: float) -> float:
	return clampf(pow(far / NEAR, 0.85), 1.0, MOST)


## The ground under something wide, so it neither floats nor digs in.
func _ground(at: Vector2, size: float) -> float:
	var sum := terrain.surface_height(at, true)
	for i in 4:
		sum += terrain.surface_height(at + Vector2.from_angle(i * TAU / 4.0 + 0.5) * size * 0.45, true)
	return sum / 5.0


## The highest ground round about, for flying over it.
func _over(at: Vector2) -> float:
	var most := terrain.surface_height(at)
	for i in 8:
		most = maxf(most, terrain.surface_height(at + Vector2.from_angle(i * TAU / 8.0) * 130.0))
	return most


func _sculpt(spec: Dictionary) -> void:
	_made = WGCreatureMesh.arrays(spec, FINE)
	_on_sculpted.call_deferred()


func _on_sculpted() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if not _bodies.has(_building):
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_colors = true
		m.use_custom_data = true
		m.mesh = WGCreatureMesh.mesh_of(_made)
		m.instance_count = 1
		m.set_instance_color(0, Color.WHITE)
		var node := MultiMeshInstance3D.new()
		node.multimesh = m
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
		add_child(node)
		_bodies[_building] = node
	built.emit()


## Where one of them is now, or INF if it is gone. For a camera that follows it.
func spot_of(key: String) -> Vector3:
	for s in shown:
		if s.key == key:
			return s.spot
	return Vector3.INF
