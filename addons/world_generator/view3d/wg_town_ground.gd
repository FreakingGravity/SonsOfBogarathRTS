@tool
class_name WGTownGround
extends RefCounted
## What towns do to the ground they stand on: it is dug level under their buildings, and trodden bare where
## goblins walk. Both are only drawn. The world itself stays as it is.
##
## Once a nation can pave (WGTowns.paves), its streets and Stone Roads are laid with stone. All of it is painted into one
## picture for each town, so roads that meet flow into each other: red is how bare the ground is, green how paved.
##
## Paths grow like real ones: every new one runs to the nearest path that is there already.

## Bare ground was painted for the part of the map in cells.
signal trodden(area: Rect2)
## The relief on show has new heights.
signal leveled

## Towns whose ground is painted, and the most in the shader.
const MOST := 12
## Pixels along one side of the picture of a town, and how far it reaches from the hearth in metres.
const PIXELS := 512
const REACH := 700.0
## Up to this far from the hearth goblins leave a path to what they gather.
const WALK := 640.0
## Seconds between two looks at the towns.
const REST := 1.5

var spots := PackedVector4Array()
var bare: Texture2DArray
## True during a cutscene, when the land must not change under it.
var still := false

var _pictures: Array[Image] = []
var _keys := {}
var _slots := {}
var _thread: Thread
var _next := 0


func close() -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null


## Forgets every town.
func clear() -> void:
	close()
	_keys.clear()
	_slots.clear()
	spots.clear()


## The land has changed, so ways can run elsewhere now. Everything is painted again.
func renew() -> void:
	_keys.clear()


## How bare the ground is at a place on the map in metres, from 0 to 1.
func at(place: Vector2) -> float:
	var most := 0.0
	for i in spots.size():
		var p := ((place - Vector2(spots[i].x, spots[i].y)) / (2.0 * REACH) + Vector2(0.5, 0.5)) * PIXELS
		if p.x >= 0.0 and p.y >= 0.0 and p.x < PIXELS and p.y < PIXELS and spots[i].w > 0.0:
			most = maxf(most, _pictures[i].get_pixel(int(p.x), int(p.y)).r)
	return most


func working() -> bool:
	return _thread != null


## Looks what changed in the towns on show, and works it in without holding up the game. cities are those of
## WGTowns3D, by player.
func follow(towns: WGTowns, here: Array, world: WGWorld, terrain: WGTerrain3D, cities: Dictionary) -> void:
	if _thread or still or Time.get_ticks_msec() < _next:
		return
	_next = Time.get_ticks_msec() + int(REST * 1000.0)
	var jobs: Array[Dictionary] = []
	for t: Dictionary in here:
		var slot: int = _slots.get(t.player, _slots.size())
		if slot >= MOST:
			continue
		_slots[t.player] = slot
		var city: Dictionary = cities.get(t.player, {})
		var key := _key(towns, t, city)
		if _keys.get(t.player, 0) != key:
			_keys[t.player] = key
			jobs.append(_survey(towns, t, city, slot))
	var pads := _pads(towns, here, world, cities) if terrain.relief.layer < 0 else PackedVector4Array()
	var relief: WGRelief = terrain.relief if terrain.relief.pads != pads and terrain.relief.layer < 0 else null
	if jobs.is_empty() and relief == null:
		return
	_thread = Thread.new()
	_thread.start(_work.bind(jobs, relief, world, pads, terrain))


func _work(jobs: Array[Dictionary], relief: WGRelief, world: WGWorld, pads: PackedVector4Array, terrain: WGTerrain3D) -> void:
	for job in jobs:
		job.picture = paint(job)
	_done.call_deferred(jobs, relief, relief.leveled(world, pads) if relief else null, terrain)


func _done(jobs: Array[Dictionary], old: WGRelief, new: WGRelief, terrain: WGTerrain3D) -> void:
	if _thread == null:
		return
	_thread.wait_to_finish()
	_thread = null
	if not is_instance_valid(terrain) or terrain.relief == null:
		return
	# Somebody may have changed the land in the meantime.
	if new and terrain.relief == old and not still:
		old.take(new)
		terrain.replace_relief(old, true, true, false)
		leveled.emit()
	for job in jobs:
		while _pictures.size() <= job.slot:
			_pictures.append(Image.create_empty(PIXELS, PIXELS, false, Image.FORMAT_RG8))
			spots.append(Vector4.ZERO)
		if spots.size() <= job.slot:
			spots.resize(job.slot + 1)
		_pictures[job.slot] = job.picture
		spots[job.slot] = Vector4(job.at.x, job.at.y, REACH, 1.0)
	if bare == null and not jobs.is_empty():
		var empty: Array[Image] = []
		for i in MOST:
			empty.append(Image.create_empty(PIXELS, PIXELS, false, Image.FORMAT_RG8))
		bare = Texture2DArray.new()
		bare.create_from_images(empty)
	for job in jobs:
		bare.update_layer(job.picture, job.slot)
	if not jobs.is_empty():
		terrain.show_bare(bare, spots)
	for job in jobs:
		var side := terrain.relief.world_meters
		var middle: Vector2 = (job.at / side + Vector2(0.5, 0.5)) * terrain.relief.size
		var reach := REACH / side * terrain.relief.size
		trodden.emit(Rect2(middle - Vector2.ONE * reach, Vector2.ONE * reach * 2.0))


# --- What a town needs ---------------------------------------------------------------------

## Changes when something about the ground of a town should.
func _key(towns: WGTowns, t: Dictionary, city: Dictionary) -> int:
	var key := hash([city.get("key", 0), int(city.get("far", 0.0)) / 20, int(city.get("shown", 0.0)) / 3, towns.paves(t.player)])
	for b: Dictionary in t.buildings:
		key = hash([key, b.at, int(b.done * 2.0), b.get("road", 0)])
	var home: Vector2 = t.buildings[0].at
	var walk := WALK / towns._world.cell_meters()
	for cell: Vector2i in towns._taken:
		if home.distance_to(cell) < walk:
			key = hash([key, cell, _worn(towns._taken[cell])])
	return key


## Three steps from a trail to a path, by what was carried along it.
static func _worn(taken: float) -> int:
	return 0 if taken < 12.0 else (1 if taken < 60.0 else (2 if taken < 180.0 else 3))


## Everything that wears the ground of a town down, in metres on the map: { slot, at, lines: [{ line, wide,
## much, paved }], blobs: [Vector4(x, y, radius, how much)] }.
func _survey(towns: WGTowns, t: Dictionary, city: Dictionary, slot: int) -> Dictionary:
	var world := towns._world
	var m := world.cell_meters()
	var middle := Vector2.ONE * world.size * 0.5
	var home: Vector2 = (t.buildings[0].at - middle) * m
	var lines: Array[Dictionary] = []
	var blobs := PackedVector4Array()
	# Places on a path, with how far it is from there to the hearth.
	var web := PackedVector3Array([Vector3(home.x, home.y, 0.0)])
	var plan: Dictionary = city.get("plan", {})
	var paves := towns.paves(t.player)
	var lay := func(line: PackedVector2Array, wide: float, much: float, from: float, paved := false) -> void:
		lines.append({"line": line, "wide": wide, "much": much, "paved": paved})
		var gone := from
		for i in line.size() - 1:
			var long := line[i].distance_to(line[i + 1])
			for k in ceili(long / 14.0) + 1:
				var share := minf(k * 14.0 / maxf(long, 0.01), 1.0)
				var p := line[i].lerp(line[i + 1], share)
				web.append(Vector3(p.x, p.y, gone + long * share))
			gone += long
	for way in towns.supply_lines(t.player):
		if not towns.on_ground(t.home, way.path):
			continue
		var line := PackedVector2Array()
		for i in range(way.path.size() - 1, -1, -1):
			line.append((way.path[i] - middle) * m)
		if line.size() > 1:
			# Only the best road is one of stone.
			lay.call(line, 10.0, 0.85, 0.0, paves and way.road > 0 and way.road >= towns.roads().size())
	var goals: Array[Dictionary] = []
	for b: Dictionary in t.buildings:
		if towns.kinds[b.kind].get("works", "") in ["mine", "trench"]:
			# No trodden path leads to these, or everybody would know where they are.
			continue
		var spot: Vector2 = (b.at - middle) * m
		var r := float(towns.kinds[b.kind].radius)
		blobs.append(Vector4(spot.x, spot.y, r * (1.75 if b == t.buildings[0] else 1.5), 1.0 if b == t.buildings[0] else 0.4 + 0.45 * int(b.done * 2.0) / 2.0))
		if b != t.buildings[0]:
			goals.append({"at": spot, "wide": 8.5, "much": 0.8, "stop": 0.0})
	if plan and plan.houses:
		# A city has streets, and everybody lives at one.
		var far: float = city.get("far", 0.0)
		for s: Dictionary in plan.streets:
			if s.kind == "canal":
				continue
			var line := PackedVector2Array()
			for p: Vector2 in s.line:
				if p.distance_to(t.buildings[0].at) * m > far + 6.0:
					if line.size() > 1:
						lay.call(line, s.wide * 1.1, 0.85, line[0].distance_to(home), paves)
					line = PackedVector2Array()
					continue
				line.append((p - middle) * m)
			if line.size() > 1:
				lay.call(line, s.wide * 1.1, 0.85, line[0].distance_to(home), paves)
		for i in mini(ceili(city.shown), plan.houses.size()):
			var h: Dictionary = plan.houses[i]
			var spot: Vector2 = (h.at - middle) * m
			blobs.append(Vector4(spot.x, spot.y, 14.0 * h.size, 0.6))
	var walk := WALK / m
	for cell: Vector2i in towns._taken:
		var worn := _worn(towns._taken[cell])
		if worn > 0 and t.buildings[0].at.distance_to(cell) < walk and towns.layer_at(cell) == towns.layer_of(t.player):
			var spot := (Vector2(cell) + Vector2(0.5, 0.5) - middle) * m
			goals.append({"at": spot, "wide": 4.5 + 1.2 * worn, "much": 0.42 + 0.13 * worn, "stop": 10.0})
			blobs.append(Vector4(spot.x, spot.y, 20.0, 0.2 + 0.15 * worn))
	goals.sort_custom(func(a, b): return a.at.distance_squared_to(home) < b.at.distance_squared_to(home))
	for goal in goals:
		var best := web[0]
		var least := INF
		for p in web:
			var way: float = goal.at.distance_to(Vector2(p.x, p.y)) + p.z * 0.6
			if way < least:
				least = way
				best = p
		var from := Vector2(best.x, best.y)
		if from.distance_to(goal.at) < 9.0:
			continue
		var way := towns.route(t.player, from / m + middle, goal.at / m + middle)
		if way.is_empty() or not towns.on_ground(t.home, way):
			continue
		var line := PackedVector2Array()
		if way.size() == 2:
			# Nobody walks quite straight.
			var side: Vector2 = (goal.at - from).orthogonal() * (WGHash.unit(t.player, 9701, int(goal.at.x), int(goal.at.y)) - 0.5) * 0.3
			for i in 9:
				line.append(from.lerp(goal.at, i / 8.0) + side * sin(PI * i / 8.0) + side * 0.4 * sin(TAU * i / 8.0))
		else:
			for p in way:
				line.append((p - middle) * m)
		lay.call(line, goal.wide, goal.much, best.z)
	return {"slot": slot, "at": home, "lines": lines, "blobs": blobs}


## Paints the ground of a town: red where nothing grows any more, and green where stones are laid as well.
static func paint(job: Dictionary) -> Image:
	var grid := PackedFloat32Array()
	grid.resize(PIXELS * PIXELS)
	var each := 2.0 * REACH / PIXELS
	var corner: Vector2 = job.at - Vector2.ONE * REACH
	for b: Vector4 in job.blobs:
		var c := (Vector2(b.x, b.y) - corner) / each - Vector2(0.5, 0.5)
		var r := b.z * 1.3 / each
		for y in range(maxi(ceili(c.y - r), 0), mini(floori(c.y + r), PIXELS - 1) + 1):
			for x in range(maxi(ceili(c.x - r), 0), mini(floori(c.x + r), PIXELS - 1) + 1):
				var much := b.w * (1.0 - smoothstep(r * 0.45, r, c.distance_to(Vector2(x, y))))
				var i := y * PIXELS + x
				# Two half bare places make a barer one.
				grid[i] = maxf(grid[i], much) + minf(grid[i], much) * 0.35
	var lines := PackedFloat32Array()
	lines.resize(grid.size())
	var stones := PackedFloat32Array()
	stones.resize(grid.size())
	for l: Dictionary in job.lines:
		var r: float = l.wide * 0.85 / each
		for i in l.line.size() - 1:
			var from: Vector2 = (l.line[i] - corner) / each - Vector2(0.5, 0.5)
			var to: Vector2 = (l.line[i + 1] - corner) / each - Vector2(0.5, 0.5)
			var parts := maxi(ceili(from.distance_to(to) / 12.0), 1)
			for k in parts:
				var a := from.lerp(to, float(k) / parts)
				var b := from.lerp(to, float(k + 1) / parts)
				for y in range(maxi(ceili(minf(a.y, b.y) - r), 0), mini(floori(maxf(a.y, b.y) + r), PIXELS - 1) + 1):
					for x in range(maxi(ceili(minf(a.x, b.x) - r), 0), mini(floori(maxf(a.x, b.x) + r), PIXELS - 1) + 1):
						var p := Vector2(x, y)
						var off := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
						var j := y * PIXELS + x
						lines[j] = maxf(lines[j], l.much * (1.0 - smoothstep(r * 0.35, r, off)))
						if l.paved:
							stones[j] = maxf(stones[j], 1.0 - smoothstep(r * 0.4, r * 0.95, off))
	var bytes := PackedByteArray()
	bytes.resize(grid.size() * 2)
	for i in grid.size():
		if grid[i] > 0.0 or lines[i] > 0.0:
			bytes[i * 2] = int(minf(maxf(grid[i], lines[i]) + minf(grid[i], lines[i]) * 0.35, 1.0) * 255.0)
			bytes[i * 2 + 1] = int(stones[i] * 255.0)
	return Image.create_from_data(PIXELS, PIXELS, false, Image.FORMAT_RG8, bytes)


## The places to level: x, y and radius in cells, and how thoroughly.
func _pads(towns: WGTowns, here: Array, world: WGWorld, cities: Dictionary) -> PackedVector4Array:
	var out := PackedVector4Array()
	var m := world.cell_meters()
	for t: Dictionary in here:
		for b: Dictionary in t.buildings:
			var first: bool = b == t.buildings[0]
			if towns.kinds[b.kind].get("works", "") in ["mine", "trench"]:
				continue
			out.append(Vector4(b.at.x, b.at.y, maxf(float(towns.kinds[b.kind].radius) * (1.15 if first else 0.85) / m, 0.9), 1.0))
		var plan: Dictionary = cities.get(t.player, {}).get("plan", {})
		if plan:
			for h: Dictionary in plan.houses:
				out.append(Vector4(h.at.x, h.at.y, 0.5, 0.7))
	return out
