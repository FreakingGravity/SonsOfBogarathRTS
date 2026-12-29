@tool
class_name WGBattleField
extends RefCounted
## The land a battle is fought on, cut out of the world around one place: the same hills, water, biomes and
## trees, on a finer grid. Places on it are in metres from its middle, the same as in the 3D view.
## The land goes on beyond the part that is fought over, so there is something to look at.

const SIZE := 256
const METERS := 2048.0
const CELL := METERS / SIZE
## The fight stays this close to its middle.
const ARENA := 430.0
## Hills where the fight is are pressed down to this height, so nobody fights behind a wall of grass.
const HILLS := 30.0
## Spacing of the trees on the map, and of the grass close up. See WGScenery.
const GRASS := 12.8
const TALL: PackedStringArray = ["conifer", "broadleaf", "jungle", "acacia", "dead_tree", "mushroom", "kelp", "coral", "spire"]

## A small world of its own, so WGRelief and WGTerrain3D can draw it.
var world: WGWorld
## "land" or "sea".
var home := "land"
## In the caves, where "land" is the floor of a hall and the hills around it are rock.
var deep := false
## The middle of the fight. Usually close to the origin, unless the place is at the edge of the map.
var middle := Vector2.ZERO
## Where the attacker and the defender line up.
var starts: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
## Plants and rocks: { kind, at, tall, tint, turn }.
var plants: Array[Dictionary] = []
## Buildings of a town that stand here: { kind, at, turn, radius, player }.
var buildings: Array[Dictionary] = []
## What kind of place this is, for the deck: some of "woods", "water", "high", "cold", "hot", "wet", "sea" and "town".
var tags: PackedStringArray = []

var _corner := Vector2.ZERO
## How far the hills were pressed down. 1 leaves them as they are on the map.
var _press := 1.0
var _woods := PackedByteArray()
var _reach := PackedByteArray()
var _grid := AStarGrid2D.new()


## Cuts out the land around a cell. come is the way the attacker comes from. mound raises a hill in the middle.
## some are buildings as WGTowns keeps them, with "radius" added.
static func cut(from: WGWorld, cell: Vector2, home_of: String, come: Vector2, some: Array = [], mound := 0.0) -> WGBattleField:
	var f := WGBattleField.new()
	f.deep = home_of == "deep"
	f.home = "land" if f.deep else home_of
	from = from.ground(home_of)
	f._copy_land(from, cell, mound)
	f._copy_plants(from)
	for b: Dictionary in some:
		var at: Vector2 = b.at * from.cell_meters() - f._corner - Vector2.ONE * METERS * 0.5
		if at.distance_to(f.middle) < ARENA:
			f.buildings.append({"kind": b.kind, "at": at, "turn": b.turn, "radius": float(b.radius), "player": int(b.get("player", 0)), "habit": str(b.get("habit", "crowd")), "age": int(b.get("age", 0)), "base": str(b.get("base", ""))})
	if not f.buildings.is_empty():
		f.plants = f.plants.filter(func(p): return f.buildings.all(func(b): return p.at.distance_to(b.at) > b.radius + 10.0))
	f._find_ways(come)
	f._name_place()
	return f


func _copy_land(from: WGWorld, cell: Vector2, mound: float) -> void:
	var m := from.cell_meters()
	var k := int(METERS / m)
	var n := SIZE
	var c0 := (Vector2i(cell.floor()) - Vector2i.ONE * (k / 2)).clampi(0, from.size - k)
	_corner = Vector2(c0) * m
	middle = cell * m - _corner - Vector2.ONE * METERS * 0.5
	var w := WGWorld.new()
	w.config = from.config.duplicate()
	w.config.size = n
	w.config.world_meters = METERS
	w.size = n
	w.biomes = from.biomes
	w.resource_types = from.resource_types
	# Heights and shores are drawn finer, everything else keeps the cell it came from.
	var rough := PackedFloat32Array()
	var wet := PackedFloat32Array()
	for y in k:
		var row := (c0.y + y) * from.size + c0.x
		rough.append_array(from.height.slice(row, row + k))
		for i in range(row, row + k):
			wet.append(1.0 if from.water[i] else 0.0)
	w.height = _finer(rough, k)
	var shore := _finer(wet, k)
	for key in ["water", "cliff", "passable", "sea_passable", "biome"]:
		var grid := PackedByteArray()
		grid.resize(n * n)
		w.set(key, grid)
	w.water_level.resize(n * n)
	var icy := not from.ice.is_empty()
	if icy:
		w.ice.resize(n * n)
	if home == "land":
		_press = _pressed(w.height, shore)
	var bumps := FastNoiseLite.new()
	bumps.seed = from.final_seed & 0x7FFFFFFF
	bumps.frequency = 0.011
	for y in n:
		var row := (c0.y + y * k / n) * from.size + c0.x
		for x in n:
			var i := y * n + x
			var j := row + x * k / n
			var kind := from.water[j]
			var h := w.height[i] * _press
			if kind and shore[i] < 0.42:
				kind = WGWorld.Water.NONE
				h = maxf(h, from.water_level[j] * _press + 0.4)
			w.water[i] = kind
			w.water_level[i] = from.water_level[j] * _press
			w.cliff[i] = from.cliff[j]
			w.passable[i] = from.passable[j]
			w.sea_passable[i] = from.sea_passable[j]
			w.biome[i] = from.biome[j]
			if icy:
				w.ice[i] = from.ice[j]
			if kind == WGWorld.Water.NONE:
				var at := (Vector2(x, y) + Vector2(0.5, 0.5)) * CELL + _corner
				h += bumps.get_noise_2dv(at) * 2.2
			if mound > 0.0 and (kind == WGWorld.Water.NONE or home == "sea"):
				var off := ((Vector2(x, y) + Vector2(0.5, 0.5)) * CELL - Vector2.ONE * METERS * 0.5).distance_to(middle)
				h += mound * exp(-pow(off / 85.0, 2.0))
				if kind:
					h = minf(h, maxf(w.water_level[i] - 6.0, w.height[i]))
			w.height[i] = h
	world = w


## How much to press the hills down, from how high they rise where the fight is.
func _pressed(high: PackedFloat32Array, shore: PackedFloat32Array) -> float:
	var some: Array[float] = []
	for y in range(0, SIZE, 3):
		for x in range(0, SIZE, 3):
			var at := (Vector2(x, y) + Vector2(0.5, 0.5)) * CELL - Vector2.ONE * METERS * 0.5
			if at.distance_to(middle) < ARENA and shore[y * SIZE + x] < 0.42:
				some.append(high[y * SIZE + x])
	if some.size() < 20:
		return 1.0
	some.sort()
	return clampf(HILLS / maxf(some[int(some.size() * 0.95)] - some[int(some.size() * 0.05)], 1.0), 0.15, 1.0)


func _finer(grid: PackedFloat32Array, k: int) -> PackedFloat32Array:
	var picture := Image.create_from_data(k, k, false, Image.FORMAT_RF, grid.to_byte_array())
	picture.resize(SIZE, SIZE, Image.INTERPOLATE_CUBIC)
	return picture.get_data().to_float32_array()


## The trees that stand here on the map, found the same way WGScenery does.
func _copy_plants(from: WGWorld) -> void:
	var known := {}
	for b in WGTables.load_default().biomes:
		known[b.id] = b.get("props", {})
	var props: Array[Dictionary] = []
	for b in world.biomes:
		props.append(b.get("props", known.get(b.id, {})))
	_plant(props, from.config.world_meters / (1 << (WGTerrain3D.LEVELS - 1)) / WGScenery.ACROSS, 100, Rect2(-METERS * 0.5, -METERS * 0.5, METERS, METERS), false)
	_plant(props, GRASS, 200, Rect2(middle - Vector2.ONE * ARENA, Vector2.ONE * ARENA * 2.0), true)
	_woods.resize(SIZE * SIZE)
	for p in plants:
		if not p.kind in TALL:
			continue
		var c := _cell(p.at)
		for y in range(maxi(c.y - 4, 0), mini(c.y + 5, SIZE)):
			for x in range(maxi(c.x - 4, 0), mini(c.x + 5, SIZE)):
				if (x - c.x) * (x - c.x) + (y - c.y) * (y - c.y) <= 18:
					_woods[y * SIZE + x] = mini(_woods[y * SIZE + x] + 1, 200)


func _plant(props: Array[Dictionary], spacing: float, salt: int, room: Rect2, near: bool) -> void:
	var from := Vector2i(((room.position + Vector2.ONE * METERS * 0.5 + _corner) / spacing).floor())
	var to := Vector2i(((room.end + Vector2.ONE * METERS * 0.5 + _corner) / spacing).ceil())
	for y in range(from.y, to.y):
		for x in range(from.x, to.x):
			var at := (Vector2(x, y) + Vector2(WGHash.unit(salt, 1, x, y), WGHash.unit(salt, 2, x, y))) * spacing - _corner - Vector2.ONE * METERS * 0.5
			if not room.has_point(at) or absf(at.x) > METERS * 0.49 or absf(at.y) > METERS * 0.49:
				continue
			var i := world.index(_cell(at))
			if world.cliff[i] or world.water[i] > WGWorld.Water.OCEAN:
				continue
			var share := props[world.biome[i]]
			var roll := WGHash.unit(salt, 3, x, y)
			var kind := ""
			for id: String in share:
				if (id == "tuft") != near:
					continue
				roll -= float(share[id])
				if roll < 0.0:
					kind = id
					break
			if kind == "":
				continue
			var chance := WGHash.unit(salt, 4, x, y)
			var tall := spacing * lerpf(0.62, 1.05, chance) * (0.25 if near else (0.55 if kind == "rock" else 1.0))
			var tint := Color.WHITE.lerp(Color(str(world.biomes[world.biome[i]].color)).lightened(0.35), 0.35) * lerpf(0.86, 1.08, WGHash.unit(salt, 5, x, y))
			plants.append({"kind": kind, "at": at, "tall": tall, "tint": tint, "turn": chance * TAU * 7.0})


# --- Looking things up ---------------------------------------------------------------------

func _cell(at: Vector2) -> Vector2i:
	return Vector2i(((at + Vector2.ONE * METERS * 0.5) / CELL).floor()).clampi(0, SIZE - 1)


func _spot(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * CELL - Vector2.ONE * METERS * 0.5


## True if somebody can get to this place and stand there.
func stands(at: Vector2) -> bool:
	return _reach[world.index(_cell(at))] == 1


func woods(at: Vector2) -> bool:
	return _woods[world.index(_cell(at))] >= 3


func height(at: Vector2) -> float:
	return world.height[world.index(_cell(at))]


## True where feet get wet, which slows everybody down.
func ford(at: Vector2) -> bool:
	return home == "land" and world.water[world.index(_cell(at))] == WGWorld.Water.FORD


## The closest place anybody can stand.
func near(at: Vector2) -> Vector2:
	if stands(at):
		return at
	var c := _cell(at)
	for r in range(1, 60):
		var best := Vector2.INF
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				if maxi(absi(x), absi(y)) != r:
					continue
				var spot := _spot((c + Vector2i(x, y)).clampi(0, SIZE - 1))
				if stands(spot) and (best == Vector2.INF or spot.distance_squared_to(at) < best.distance_squared_to(at)):
					best = spot
		if best != Vector2.INF:
			return best
	return middle


## The way between two places, without the first one.
func way(from: Vector2, to: Vector2) -> PackedVector2Array:
	to = near(to)
	if _straight(from, to):
		return PackedVector2Array([to])
	var cells := _grid.get_id_path(_cell(near(from)), _cell(to))
	var out := PackedVector2Array()
	var last := from
	for i in range(1, cells.size() - 1):
		if not _straight(last, _spot(cells[i + 1])):
			last = _spot(cells[i])
			out.append(last)
	out.append(to)
	return out


func _straight(from: Vector2, to: Vector2) -> bool:
	var n := ceili(from.distance_to(to) / (CELL * 0.6))
	for i in range(1, n + 1):
		if not stands(from.lerp(to, float(i) / n)):
			return false
	return true


## The nearest woods to a place, not further than so many metres. INF if there are none.
func woods_near(at: Vector2, meters: float) -> Vector2:
	for i in 90:
		var spot := at + Vector2.from_angle(i * 2.4) * sqrt(i / 90.0) * meters
		if spot.distance_to(middle) < ARENA and woods(spot) and stands(spot):
			return spot
	return Vector2.INF


# --- Ways ----------------------------------------------------------------------------------

## Finds all ground that belongs together around the middle, and a place for each side to line up.
func _find_ways(come: Vector2) -> void:
	var n := SIZE
	var free := PackedByteArray()
	free.resize(n * n)
	var walk := world.sea_passable if home == "sea" else world.passable
	var least := _cell(middle - Vector2.ONE * ARENA)
	var most := _cell(middle + Vector2.ONE * ARENA)
	for y in range(maxi(least.y, 1), mini(most.y + 1, n - 1)):
		for x in range(maxi(least.x, 1), mini(most.x + 1, n - 1)):
			var i := y * n + x
			if walk[i] == 0 or (home == "land" and not world.water[i] in [WGWorld.Water.NONE, WGWorld.Water.FORD]):
				continue
			if _spot(Vector2i(x, y)).distance_to(middle) < ARENA:
				free[i] = 1
	for b in buildings:
		var c := _cell(b.at)
		var r := ceili(b.radius / CELL)
		for y in range(maxi(c.y - r, 0), mini(c.y + r + 1, n)):
			for x in range(maxi(c.x - r, 0), mini(c.x + r + 1, n)):
				if _spot(Vector2i(x, y)).distance_to(b.at) < b.radius * 0.8:
					free[y * n + x] = 0
	_reach = _flood(free)
	_grid.region = Rect2i(least, most - least + Vector2i.ONE)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	var spots: Array[Vector2] = []
	for y in range(least.y, most.y + 1):
		for x in range(least.x, most.x + 1):
			if _reach[y * n + x]:
				spots.append(_spot(Vector2i(x, y)))
			else:
				_grid.set_point_solid(Vector2i(x, y))
	if spots.is_empty():
		return
	come = come.normalized() if come.length() > 0.01 else Vector2.RIGHT
	starts[0] = _closest(spots, middle + come * 270.0)
	starts[1] = _closest(spots, middle - come * 270.0)
	if starts[0].distance_to(starts[1]) < 260.0:
		# Too narrow that way. The two ends that are furthest apart do instead.
		starts[0] = _furthest(spots, middle)
		starts[1] = _furthest(spots, starts[0])
		for i in 2:
			starts[i] = _closest(spots, starts[i].move_toward(starts[1 - i], 50.0))


## The largest piece of connected ground close to the middle.
func _flood(free: PackedByteArray) -> PackedByteArray:
	var n := SIZE
	var best := PackedByteArray()
	best.resize(n * n)
	var most := 0
	var seen := PackedByteArray()
	seen.resize(n * n)
	var c := _cell(middle)
	for r in range(0, 24, 3):
		for k in maxi(r * 4, 1):
			var from := c + Vector2i(Vector2.from_angle(TAU * k / maxi(r * 4, 1)) * r)
			var i := from.y * n + from.x
			if from.clampi(0, n - 1) != from or free[i] == 0 or seen[i]:
				continue
			var piece := PackedByteArray()
			piece.resize(n * n)
			var todo := PackedInt32Array([i])
			seen[i] = 1
			var count := 0
			while count < todo.size():
				var j := todo[count]
				count += 1
				piece[j] = 1
				for next: int in [j - 1, j + 1, j - n, j + n]:
					if free[next] and not seen[next]:
						seen[next] = 1
						todo.append(next)
			if count > most:
				most = count
				best = piece
		# Enough room to fight in.
		if most > 1500:
			break
	return best


func _closest(spots: Array[Vector2], to: Vector2) -> Vector2:
	var best := spots[0]
	for s in spots:
		if s.distance_squared_to(to) < best.distance_squared_to(to):
			best = s
	return best


func _furthest(spots: Array[Vector2], from: Vector2) -> Vector2:
	var best := spots[0]
	for s in spots:
		if s.distance_squared_to(from) > best.distance_squared_to(from):
			best = s
	return best


## Open ground in square metres.
func room() -> float:
	return _reach.count(1) * CELL * CELL


func _name_place() -> void:
	var trees := 0
	var wet := 0
	var low := INF
	var high := -INF
	var heat := 0.0
	var rain := 0.0
	var count := 0
	for y in range(0, SIZE, 2):
		for x in range(0, SIZE, 2):
			var i := y * SIZE + x
			if _reach[i] == 0:
				continue
			count += 1
			trees += int(_woods[i] >= 3)
			wet += int(world.water[i] == WGWorld.Water.FORD)
			low = minf(low, world.height[i])
			high = maxf(high, world.height[i])
			var b: Dictionary = world.biomes[world.biome[i]]
			var t: Array = b.get("temperature", [0.0, 1.0])
			var m: Array = b.get("moisture", [0.0, 1.0])
			heat += (float(t[0]) + float(t[1])) * 0.5
			rain += (float(m[0]) + float(m[1])) * 0.5
	if count == 0:
		return
	if home == "sea":
		tags.append("sea")
	if trees > count * 0.12:
		tags.append("woods")
	if wet > 6:
		tags.append("water")
	if (high - low) / _press > 28.0:
		tags.append("high")
	if home == "land":
		if heat / count < 0.33:
			tags.append("cold")
		elif heat / count > 0.64:
			tags.append("hot")
		if rain / count > 0.58:
			tags.append("wet")
	if not buildings.is_empty():
		tags.append("town")
