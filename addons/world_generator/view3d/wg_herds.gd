@tool
class_name WGHerds
extends Node3D
## Draws the wild herds and the creatures of the nations, and lets them wander.
##
## Where an animal is follows from the clock alone, so nothing has to be stored or sent: with the same
## clock every player sees the same animals in the same places.

## Animals are drawn this much larger than life, or nobody would find them on a map this size.
const LARGER := 4.2
## Within this distance a herd is awake. World units.
const ALIVE := 1100.0
## Between these the herd thins out to a single, larger animal. Beyond GONE it isn't drawn.
const CROWD := Vector2(500.0, 1800.0)
const GONE := 5000.0
## Animals grow a little with the distance, but never more than this.
const MOST := 2.0
## Detail of the models: close by, and for the single animal far away.
const FINE := 34
const COARSE := 15
## How far from the middle a herd strays, how long an animal stands about, and how fast it goes.
const WAYS := {
	"graze": [30.0, 7.0, 1.0], "shy": [34.0, 4.0, 1.7], "guard": [14.0, 9.0, 0.7],
	"roam": [44.0, 1.5, 1.4], "hunt": [40.0, 2.5, 1.6], "hide": [18.0, 14.0, 0.8]}

var terrain: WGTerrain3D
var creatures: WGCreatures: set = _set_creatures
## Everything on show. Call show_world() after the world or a nation's creature changed.
var herds: Array[Dictionary] = []
var clock := 0.0
var dirty := true
## False while the view has no time to sort the herds out again. It has to say yes soon, or set dirty.
var may_sort := true
## True while the towns are played. The creatures of the nations live there then, and not in a herd beside them.
var settled := false:
	set(on):
		dirty = dirty or on != settled
		settled = on
## True while there are animals close enough to see them move.
var moving := false
var material := ShaderMaterial.new()

## By creature key: { spec, near, far (MultiMesh), stage (how many models are ready) }
var _kinds := {}
## Rows of the herds that are too far away to be seen moving, and the awake ones. Sorted out again when
## the camera has moved a little.
var _resting := {}
var _awake: Array[Dictionary] = []
var _filled := {}
var _sorted_at := Vector3.INF
var _wanted := ""
var _task := -1
var _building := {}
var _made: Array = []


func _init() -> void:
	material.shader = preload("res://addons/world_generator/view3d/creature.gdshader")


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _set_creatures(c: WGCreatures) -> void:
	creatures = c
	for key in _kinds:
		for m in ["near", "far"]:
			_kinds[key][m].queue_free()
	_kinds.clear()
	herds.clear()
	_filled.clear()
	_resting.clear()
	_awake.clear()
	dirty = true


func show_world(world: WGWorld) -> void:
	herds.clear()
	_awake.clear()
	# Many herds are of the same animal.
	var known := {}
	if creatures:
		for h in creatures.herds + creatures.own_herds(world) + creatures.spawned_herds():
			var kind: Dictionary = known.get(h.animal, {}) if not h.has("base") else {}
			if kind.is_empty():
				kind = creatures.kind_of(h)
				if h.animal != "" and not h.has("base"):
					known[h.animal] = kind
			if not _kinds.has(kind.key):
				_kinds[kind.key] = {"spec": kind, "near": _add(), "far": _add(), "stage": 0}
			var seen := h.duplicate()
			seen.kind = kind.key
			seen.name = kind.name
			herds.append(seen)
	dirty = true


func _add() -> MultiMeshInstance3D:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.use_custom_data = true
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	add_child(node)
	return node


## The herd nearest to a cell, or {} if none is close.
func herd_at(cell: Vector2, layer: int, meters: float) -> Dictionary:
	var best := {}
	var reach := meters / terrain.relief.world_meters * terrain.relief.size if terrain.relief else 0.0
	for h in herds:
		var far := cell.distance_to(h.cell)
		if h.layer == layer and far < reach and not _at_home(h):
			reach = far
			best = h
	return best


func _at_home(h: Dictionary) -> bool:
	return settled and h.get("player", -1) >= 0


func refresh(sketch: bool) -> void:
	if terrain.relief == null or not visible:
		dirty = false
		moving = false
		return
	for key in ["shape_map", "world_size", "cells", "eye", "height_scale", "haze", "show_water", "submerged", "murk"]:
		material.set_shader_parameter(key, terrain.shared(key))
	material.set_shader_parameter("sketch", sketch)
	material.set_shader_parameter("clock", clock)
	var eye := terrain.camera.position
	if dirty or may_sort and eye.distance_to(_sorted_at) > 15.0 + absf(terrain.eye().y) * 0.05:
		_sort_out(eye)
	dirty = false
	moving = not _awake.is_empty()
	var rows := {}
	for h in _awake:
		var row: String = h.row
		if not rows.has(row):
			rows[row] = _resting.get(row, PackedFloat32Array()).duplicate()
		_put_herd(h, _kinds[h.kind].spec, h.at, eye.distance_to(Vector3(h.at.x, h.high, h.at.y)), rows[row])
	for row: String in rows:
		_fill(row, rows[row])


## Finds out which herds are in sight, and which of them are close enough to move.
func _sort_out(eye: Vector3) -> void:
	_sorted_at = eye
	_awake.clear()
	_resting.clear()
	_wanted = ""
	var closest := INF
	var layer := terrain.relief.layer
	var half := terrain.relief.world_meters * 0.5
	var scaled := terrain.relief.world_meters / terrain.relief.size
	for h in herds:
		if h.layer != layer or _at_home(h):
			continue
		var at: Vector2 = h.cell * scaled - Vector2(half, half)
		if absf(at.x - eye.x) > GONE or absf(at.y - eye.z) > GONE:
			continue
		h.at = at
		h.high = terrain.surface_height(at)
		var far := eye.distance_to(Vector3(at.x, h.high, at.y))
		if far > GONE:
			continue
		var kind: Dictionary = _kinds[h.kind]
		if kind.stage < (2 if far < CROWD.x * 1.4 else 1) and far < closest:
			closest = far
			_wanted = h.kind
		if kind.stage == 0:
			continue
		h.row = h.kind + ("+" if far < CROWD.x * 1.4 and kind.stage == 2 else "-")
		if far < ALIVE:
			_awake.append(h)
			continue
		if not _resting.has(h.row):
			_resting[h.row] = PackedFloat32Array()
		_put_herd(h, kind.spec, at, far, _resting[h.row])
	for row: String in _filled.keys():
		if not _resting.has(row):
			_fill(row, PackedFloat32Array())
	for row: String in _resting:
		_fill(row, _resting[row])
	if _wanted != "" and _task < 0:
		_building = _kinds[_wanted]
		_task = WorkerThreadPool.add_task(_sculpt.bind(_building.spec, COARSE if _building.stage == 0 else FINE))


func _sculpt(spec: Dictionary, fine: int) -> void:
	_made = WGCreatureMesh.arrays(spec, fine)
	_on_sculpted.call_deferred()


func _on_sculpted() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if is_instance_valid(_building.near):
		var node: MultiMeshInstance3D = _building.far if _building.stage == 0 else _building.near
		node.multimesh.mesh = WGCreatureMesh.mesh_of(_made)
		_building.stage += 1
	dirty = true
	# The view may have gone to sleep in the meantime.
	built.emit()


signal built


func _fill(row: String, rows: PackedFloat32Array) -> void:
	var m: MultiMesh = _kinds[row.left(-1)]["near" if row.ends_with("+") else "far"].multimesh
	if rows.is_empty():
		_filled.erase(row)
	else:
		_filled[row] = true
	var n := rows.size() / 20
	if m.instance_count < n:
		m.instance_count = n + 16
	m.visible_instance_count = n
	if n > 0:
		# A copy, because arrays are shared and the resting rows are used again next frame.
		var all := rows.duplicate()
		all.resize(m.instance_count * 20)
		m.buffer = all


func _put_herd(h: Dictionary, spec: Dictionary, middle: Vector2, far: float, rows: PackedFloat32Array) -> void:
	var grow := clampf(pow(far / CROWD.x, 0.9), 1.0, MOST)
	# One animal after another leaves on the way out. The first one stays.
	var left := lerpf(h.count, 1.0, smoothstep(CROWD.x, CROWD.y, far))
	var fade := 1.0 - smoothstep(GONE * 0.75, GONE, far)
	var way: Array = WAYS[spec.mind]
	var in_water: bool = h.home in ["sea", "flooded"]
	var swims: bool = in_water and spec.shape.pairs == 0
	for i in ceili(left):
		var size: float = spec.size * LARGER * grow * minf(left - i, 1.0) * fade * (0.86 + 0.28 * WGHash.unit(h.id, 81, i))
		if size < 0.05:
			continue
		var flies: bool = spec.moves.has("air") and not in_water and (i % 3 != 1 or not spec.moves.has("land"))
		var now := soar(h, i, way) if flies else stroll(h, i, way, spec.traits.speed, swims)
		var spot: Vector2 = middle + now.at * minf(grow, 1.5)
		var bed := terrain.surface_height(spot, in_water)
		var y := bed
		if flies:
			y += (now.high if h.layer < 0 else now.high * 0.4) * sqrt(grow)
		elif swims:
			var deep := terrain.surface_height(spot) - bed
			y += clampf(minf(deep * 0.6, 34.0) * (0.25 + 0.75 * WGHash.unit(h.id, 82, i)) + sin(clock * 0.5 + i) * 1.5, 0.0, maxf(deep - size, 0.0))
		var c: float = cos(now.yaw) * size
		var s: float = sin(now.yaw) * size
		rows.append_array([c, 0.0, s, spot.x, 0.0, size, 0.0, y, -s, 0.0, c, spot.y, 1.0, 1.0, 1.0, 1.0,
			fposmod(now.gone / (size * 0.75), 64.0), now.pace, 1.0 if flies else (0.35 if swims else 0.06), WGHash.unit(h.id, 83, i)])


## Where an animal is on foot or swimming: it goes to a place, stands about, and goes to the next one.
## { at (from the middle of the herd), yaw, gone (distance walked on this way), pace (0 to 1) }
func stroll(h: Dictionary, i: int, way: Array, speed: float, swims := false) -> Dictionary:
	var stand: float = way[1] * (0.6 + 0.8 * WGHash.unit(h.id, 84, i)) * (0.25 if swims else 1.0)
	var go: float = way[0] / (3.2 * way[2] * clampf(speed, 0.5, 2.0))
	var time := clock / (go + stand) + WGHash.unit(h.id, 85, i) * 40.0
	var leg := int(time)
	var from := _place(h, i, leg, way[0])
	var to := _place(h, i, leg + 1, way[0])
	var t := clampf((time - leg) * (go + stand) / go, 0.0, 1.0)
	var moved := t * t * (3.0 - 2.0 * t)
	var before := _yaw(_place(h, i, leg - 1, way[0]), from)
	return {"at": from.lerp(to, moved), "yaw": lerp_angle(before, _yaw(from, to), smoothstep(0.0, 0.22, t)),
		"gone": from.distance_to(to) * moved, "pace": sin(t * PI)}


## Where a flying animal is: round and round, higher and lower.
func soar(h: Dictionary, i: int, way: Array) -> Dictionary:
	var a := WGHash.unit(h.id, 86, i)
	var round: float = (clock * 0.32 * way[2] * (0.8 + 0.4 * a) + a * TAU) * (1.0 if i % 2 else -1.0)
	var wide: float = way[0] * (0.7 + 0.6 * WGHash.unit(h.id, 87, i))
	var at := Vector2(cos(round), sin(round) * 0.75) * wide
	var next: float = round + (0.05 if i % 2 else -0.05)
	return {"at": at, "yaw": _yaw(at, Vector2(cos(next), sin(next) * 0.75) * wide), "gone": 0.0, "pace": 0.0,
		"high": 22.0 + 16.0 * a + sin(clock * 0.4 + a * 9.0) * 5.0}


static func _place(h: Dictionary, i: int, leg: int, reach: float) -> Vector2:
	var a := WGHash.unit(h.id, 88, i, leg) * TAU
	return Vector2(cos(a), sin(a)) * reach * sqrt(WGHash.unit(h.id, 89, i, leg))


## Models look towards -Z.
static func _yaw(from: Vector2, to: Vector2) -> float:
	return atan2(from.x - to.x, from.y - to.y)
