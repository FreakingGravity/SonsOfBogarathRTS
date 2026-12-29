@tool
class_name WGGiants
extends RefCounted
## Giant creatures that come to the map, wander across it for a while and leave again.
##
## A giant walks out of the sea at the edge of the map, climbs out of a large cave entrance or flies in.
## Its whole visit is planned when it comes: a way past some places worth a look, with rests. Where it is
## follows from the time alone. They keep away from home bases, and they don't harm anything by themselves.
## Call pass_time() every frame and listen to arrived and left.

signal arrived(visit: Dictionary)
signal left(visit: Dictionary)

const VIAS: PackedStringArray = ["edge", "cave", "sky"]
const GIANT_HOMES: PackedStringArray = ["land", "sea", "air"]
## Seconds to rise from the ground or the water, and to sink back.
const RISE := 7.0
const COARSE := 64

var kinds := {}
var rules := {}
var clock := 0.0
## Those on the map: { id, giant, path (cells), along (length up to each point), stops ([length, seconds]),
## begun, ends, speed (cells a second), via }.
var visits: Array[Dictionary] = []
## Whether new ones come by themselves.
var come := true

var _seed := 0
var _count := 0
var _next := 0.0
var _world: WGWorld
var _maps := {}


func _init(world: WGWorld, tables: WGTables) -> void:
	for g in tables.giants:
		kinds[g.id] = g
	rules = tables.giant_rules
	_seed = world.final_seed
	_next = float(rules.get("first_seconds", 60.0))
	use(world)


## After the map changed. Giants on their way keep going.
func use(world: WGWorld) -> void:
	_world = world
	_maps.clear()


func pass_time(delta: float) -> void:
	clock += delta
	for v in visits.duplicate():
		if clock >= v.ends:
			visits.erase(v)
			left.emit(v)
	if come and clock >= _next:
		if visits.size() < int(rules.get("most_at_once", 2)):
			call_one()
		_set_next()


func _set_next() -> void:
	var rest: Array = rules.get("rest_seconds", [180, 360])
	_next = clock + lerpf(rest[0], rest[1], WGHash.unit(_seed, 9001, _count))


## Brings a giant to the map now. Without an id it is a random one that isn't here yet. Returns the visit,
## or {} if none finds a way. There is only one of each, so one that is here already just goes on.
func call_one(id := "") -> Dictionary:
	for v in visits:
		if v.giant == id:
			return v
	_count += 1
	var order: Array = [id] if id != "" else kinds.keys().filter(func(k): return float(kinds[k].get("weight", 1.0)) > 0.0 and not visits.any(func(v): return v.giant == k))
	var score := {}
	for k in order:
		score[k] = -log(maxf(WGHash.unit(_seed, 9002, _count, str(k).hash()), 1e-12)) / maxf(float(kinds[k].get("weight", 1.0)), 0.001)
	order.sort_custom(func(a, b): return score[a] < score[b])
	for k in order:
		var v := _plan(k)
		if not v.is_empty():
			visits.append(v)
			arrived.emit(v)
			return v
	return {}


## Sends one away: it turns to leave from where it is.
func send_off(visit: Dictionary) -> void:
	visit.ends = minf(visit.ends, clock + RISE)


# --- Where they are ------------------------------------------------------------------------

## { at (cell), yaw, gone (cells walked), pace (0 to 1), sunk (1 is out of sight), high (metres, for flyers) }
func whereabouts(v: Dictionary, time := clock) -> Dictionary:
	var t: float = clampf(time, v.begun, v.ends) - v.begun
	var way: float = maxf(t - RISE, 0.0) * v.speed
	var pace := 1.0 if t > RISE else 0.0
	# Every stop holds it for some seconds, and it slows down and speeds up around them.
	var from := 0.0
	var to: float = v.along[-1]
	var turned := -1.0
	for s in v.stops:
		if way <= s[0]:
			to = s[0]
			pace = minf(pace, clampf((s[0] - way) / v.speed / 2.0, 0.0, 1.0))
			break
		var over: float = way - s[0]
		if over < s[1] * v.speed:
			way = s[0]
			pace = 0.0
			turned = over / (s[1] * v.speed)
			break
		from = s[0]
		way -= s[1] * v.speed
	var long: float = v.along[-1]
	way = clampf(way, 0.0, long)
	if way >= long:
		pace = 0.0
	var at := _on_path(v, way)
	# Something this long turns slowly.
	var step := maxf(float(kinds[v.giant].size) * (2.2 if kinds[v.giant].home == "air" else 0.9) / _world.cell_meters(), 0.8)
	var yaw := 0.0
	if turned < 0.0:
		yaw = _heading(v, maxf(way - step, from), minf(way + step, to))
	else:
		# It looks round while it rests, and leaves the way it goes next.
		yaw = lerp_angle(_heading(v, way - step, way), _heading(v, way, way + step), smoothstep(0.25, 0.95, turned))
	var sunk := maxf(1.0 - t / RISE, 1.0 - (v.ends - v.begun - t) / RISE)
	return {"at": at, "yaw": yaw, "gone": way, "pace": pace, "sunk": clampf(sunk, 0.0, 1.0),
		"high": 190.0 if kinds[v.giant].home == "air" else 0.0}


func _heading(v: Dictionary, from: float, to: float) -> float:
	var long: float = v.along[-1]
	var ahead := _on_path(v, clampf(maxf(to, from + 0.2), 0.2, long)) - _on_path(v, clampf(minf(from, long - 0.2), 0.0, long))
	return atan2(-ahead.x, -ahead.y)


func _on_path(v: Dictionary, way: float) -> Vector2:
	var along: PackedFloat32Array = v.along
	var i := clampi(along.bsearch(way), 1, along.size() - 1)
	return v.path[i - 1].lerp(v.path[i], clampf((way - along[i - 1]) / maxf(along[i] - along[i - 1], 0.0001), 0.0, 1.0))


# --- Planning a visit ----------------------------------------------------------------------

func _plan(id: String) -> Dictionary:
	var kind: Dictionary = kinds[id]
	var home: String = kind.home
	var map := _map(home)
	var via: String = kind.via[int(WGHash.unit(_seed, 9003, _count) * kind.via.size())]
	for attempt in 8:
		var salt := _count * 97 + attempt
		var doors := _doors(via, home)
		if doors.is_empty():
			via = kind.via[(kind.via.find(via) + 1) % kind.via.size()]
			continue
		var from: Vector2i = doors[int(WGHash.unit(_seed, 9004, salt) * doors.size())]
		var points := [from]
		var some: Array = rules.get("stay_stops", [4, 7])
		var places := int(lerpf(some[0], some[1] + 0.999, WGHash.unit(_seed, 9005, salt)))
		for i in places * 4:
			if points.size() > places:
				break
			var next := Vector2i(1 + WGHash.unit(_seed, 9006, salt, i) * (COARSE - 2), 1 + WGHash.unit(_seed, 9007, salt, i) * (COARSE - 2))
			var far := Vector2(next - points[-1]).length()
			if far > COARSE * 0.12 and far < COARSE * 0.45 and _good(map, next, home) and _bends(points, next, home) and not _path(map, points[-1], next).is_empty():
				points.append(next)
		if points.size() < 3:
			continue
		# Out by the nearest door of the same kind, but not the one it came from if there is another.
		var out := doors.filter(func(d): return d != from and _bends(points, d, home) and not _path(map, points[-1], d).is_empty())
		out.sort_custom(func(a, b): return Vector2(a - points[-1]).length() < Vector2(b - points[-1]).length())
		points.append(out[0] if not out.is_empty() else from)
		return _visit(id, via, map, points, salt)
	return {}


func _visit(id: String, via: String, map: AStarGrid2D, points: Array, salt: int) -> Dictionary:
	var raw := PackedVector2Array()
	var rests: Array[int] = []
	for i in points.size() - 1:
		var part := _path(map, points[i], points[i + 1])
		for p in part.slice(0 if i == 0 else 1):
			raw.append(p)
		rests.append(raw.size() - 1)
	# Rounder corners, and a shuffle to one side so it doesn't follow the grid.
	var scaled := _world.size / float(COARSE)
	for i in range(1, raw.size() - 1):
		raw[i] += Vector2(WGHash.unit(_seed, 9008, salt, i) - 0.5, WGHash.unit(_seed, 9009, salt, i) - 0.5) * 0.5
	var path := PackedVector2Array()
	var marks: Array[int] = []
	for i in raw.size() - 1:
		var a := raw[maxi(i - 1, 0)]
		var d := raw[mini(i + 2, raw.size() - 1)]
		for k in 6:
			path.append((raw[i].cubic_interpolate(raw[i + 1], a, d, k / 6.0) + Vector2(0.5, 0.5)) * scaled)
		if (i + 1) in rests:
			marks.append(path.size())
	path.append((raw[-1] + Vector2(0.5, 0.5)) * scaled)
	if kinds[id].home == "air":
		for pass_by in 40:
			var last := path[0]
			for i in range(1, path.size() - 1):
				var here := path[i]
				path[i] = (last + here * 2.0 + path[i + 1]) * 0.25
				last = here
	var along := PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		along.append(along[-1] + maxf(path[i].distance_to(path[i - 1]), 0.001))
	var speed: float = kinds[id].speed / _world.cell_meters()
	var stops: Array = []
	var held := 0.0
	var limits: Array = rules.get("stop_seconds", [8, 20])
	if kinds[id].home != "air":
		for m in marks.slice(0, -1):
			var seconds := lerpf(limits[0], limits[1], WGHash.unit(_seed, 9010, salt, m))
			stops.append([along[mini(m, along.size() - 1)], seconds])
			held += seconds
	return {"id": _count, "giant": id, "via": via, "path": path, "along": along, "stops": stops, "speed": speed,
		"begun": clock, "ends": clock + RISE * 2.0 + held + along[-1] / speed}


func _path(map: AStarGrid2D, from: Vector2i, to: Vector2i) -> PackedVector2Array:
	var out := PackedVector2Array()
	for id in map.get_id_path(from, to):
		out.append(Vector2(id))
	return out


func _cell(p: Vector2i) -> Vector2i:
	return Vector2i((Vector2(p) + Vector2(0.5, 0.5)) * _world.size / COARSE)


## Flyers don't turn on the spot, so their next goal has to lie more or less ahead.
func _bends(points: Array, next: Vector2i, home: String) -> bool:
	return home != "air" or points.size() < 2 or absf(Vector2(points[-1] - points[-2]).angle_to(Vector2(next - points[-1]))) < 1.7


func _good(map: AStarGrid2D, p: Vector2i, home: String) -> bool:
	if map.is_point_solid(p) or map.get_point_weight_scale(p) > 3.5:
		return false
	return home != "land" or _world.water[_world.index(_cell(p))] != WGWorld.Water.OCEAN


## Where they come in and go out.
func _doors(via: String, home: String) -> Array:
	var out: Array = []
	var map := _map(home)
	if via == "cave":
		for e in _world.entrances:
			if e.size != "small" and e.get("home", "land") == home:
				out.append((Vector2i(e.pos) * COARSE / _world.size).clampi(0, COARSE - 1))
		return out
	for i in COARSE:
		for p: Vector2i in [Vector2i(i, 0), Vector2i(i, COARSE - 1), Vector2i(0, i), Vector2i(COARSE - 1, i)]:
			# From the sea at the rim. On a map without any, they come from beyond the hills.
			if via == "sky" or (not map.is_point_solid(p) and _world.water[_world.index(_cell(p))] == WGWorld.Water.OCEAN):
				out.append(p)
	return out


## How hard the way is for a walker, a swimmer or a flyer, on a coarse grid.
func _map(home: String) -> AStarGrid2D:
	if _maps.has(home):
		return _maps[home]
	var map := AStarGrid2D.new()
	map.region = Rect2i(0, 0, COARSE, COARSE)
	map.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	map.update()
	var keep: float = float(rules.get("keep_from_starts", 500.0)) / _world.cell_meters()
	for y in COARSE:
		for x in COARSE:
			var p := Vector2i(x, y)
			var cell := _cell(p)
			var i := _world.index(cell)
			var deep := _world.water_level[i] - _world.height[i] if _world.water[i] == WGWorld.Water.OCEAN else -1.0
			var weight := 1.0
			if home == "sea":
				map.set_point_solid(p, deep < 25.0)
				# Not too close along the shore.
				for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var there := _world.index((cell + way * _world.size / COARSE).clampi(0, _world.size - 1))
					if _world.water[there] != WGWorld.Water.OCEAN:
						weight = 3.0
			elif home == "land":
				# They wade and swim, but would rather not.
				weight = 3.0 if deep > 20.0 else (1.5 if deep > 0.0 else 1.0 + clampf(_world.height[i] / 500.0, 0.0, 2.0))
			if home != "air":
				for s in _world.starts:
					if Vector2(s.pos).distance_to(cell) < keep:
						weight = 60.0
						if home == "sea":
							map.set_point_solid(p, true)
			map.set_point_weight_scale(p, weight)
	_maps[home] = map
	return map


# --- Files ---------------------------------------------------------------------------------

func untouched() -> bool:
	return _count == 0


func to_dict() -> Dictionary:
	return {"clock": clock, "next": _next, "count": _count, "visits": visits.duplicate(true)}


static func from_dict(d: Dictionary, world: WGWorld, tables: WGTables) -> WGGiants:
	var out := WGGiants.new(world, tables)
	if d.has("visits"):
		out.clock = d.clock
		out._next = d.next
		out._count = d.count
		# The map may have another size now, and a giant may have left the tables.
		for v in d.visits:
			if out.kinds.has(v.giant) and v.path.size() == v.along.size() and Rect2(0, 0, world.size, world.size).grow(8).has_point(v.path[0]):
				out.visits.append(v.duplicate(true))
	return out
