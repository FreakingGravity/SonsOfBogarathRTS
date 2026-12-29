@tool
class_name WGGenerator
extends RefCounted
## Builds a WGWorld from a config and roll tables. Call generate() from a worker thread:
## it blocks, and spreads the heavy passes over all CPU cores.
##
## Distances in this file are in "map units". The map is always 1024 units wide, so the
## same seed keeps its layout at every grid size.

signal progress(step: String, fraction: float)

const UNITS := 1024.0
## Coarse grid for rivers and cavern tunnels, and a smaller one for travel distances.
const COARSE := 256
const NAV := 128
const REGIONS := 28
## Rock left between a cavern and whatever is above it, in metres.
const ROOF := 30.0
## Radius of the pool below a seabed entrance.
const POOL_RADIUS := 11.0
## Sea deeper than this share of the maximum rolls on the deep_ocean table.
const DEEP_SEA := 0.5
## Shares of the maximum height below which ground is a beach, and above which it is a peak.
const BEACH := 0.03
const PEAK := 0.6
## Height gained per map unit above which ground is a cliff.
const CLIFF_SLOPE := 0.028
const TERRACES := 8.0
const SEA_TERRACES := 5.0
const START_RADIUS := 56.0
const NODE_SPACING := 18.0
const START_SAFE_RADIUS := 64.0
## Nobody starts on peaks, snow or desert.
const START_FERTILITY := 0.4
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]

var tables: WGTables
var cancelled := false

var _cfg: WGConfig
var _w: WGWorld
var _n: int
## Map units per cell.
var _u: float
var _seed: int
var _regions: PackedInt32Array
var _main_land: PackedByteArray
var _main_sea: PackedByteArray
## The dry part of the first cave layer, if anybody lives there, and the cost to cross its travel tiles.
var _main_deep: PackedByteArray
var _deep_cost: PackedInt32Array
## 1 where a travel tile has enough usable land, 2 for usable seafloor, 3 for both.
var _nav_home: PackedByteArray
var _nav_cost: PackedInt32Array
var _clock: int
## Pool cells by entrance position, so each spot is only checked once.
var _pools := {}


func _init(roll_tables: WGTables = null) -> void:
	tables = roll_tables if roll_tables else WGTables.load_default()


## Returns the first world that meets the fairness target, or the fairest one found.
## Returns null if cancelled or if the tables have errors.
func generate(config: WGConfig) -> WGWorld:
	if not tables.errors.is_empty():
		return null
	_cfg = config.duplicate()
	var best: WGWorld = null
	for attempt in _cfg.max_attempts:
		_seed = _cfg.world_seed if attempt == 0 else WGHash.combine(_cfg.world_seed, attempt) & 0x7FFFFFFF
		_build(attempt)
		if cancelled:
			return null
		if best == null or _w.fairness.total > best.fairness.total:
			best = _w
		if _w.fairness.total >= _cfg.fairness_target:
			break
	best.attempts = _w.attempts
	progress.emit("Done", 1.0)
	return best


func _build(attempt: int) -> void:
	_w = WGWorld.new()
	_w.config = _cfg
	_w.final_seed = _seed
	_w.attempts = attempt + 1
	_w.size = _cfg.size
	_w.biomes = tables.biomes.duplicate(true)
	_w.resource_types = tables.resources.duplicate(true)
	_n = _cfg.size
	_pools.clear()
	_u = UNITS / _n
	var steps: Array = [["Shaping land", _make_height], ["Running rivers", _make_rivers],
		["Finding cliffs", _make_cliffs], ["Rolling biomes", _make_biomes],
		["Checking routes", _find_routes], ["Carving the underground", _make_underground],
		["Placing resources", _place_resources], ["Balancing starts", _place_starts],
		["Growing bogarite", _place_bogarite]]
	for i in steps.size():
		if cancelled:
			return
		var prefix := "" if attempt == 0 else "Reroll %d: " % attempt
		progress.emit(prefix + steps[i][0], float(i) / steps.size())
		_clock = Time.get_ticks_msec()
		steps[i][1].call()
		_w.timings[steps[i][0]] = Time.get_ticks_msec() - _clock


# --- Helpers -------------------------------------------------------------------------------

func _parallel(work: Callable) -> Array:
	return WGBands.run(_n, work)


func _noise(salt: int, wavelength: float, octaves: int, ridged := false) -> FastNoiseLite:
	var f := FastNoiseLite.new()
	f.seed = WGHash.combine(_seed, salt) & 0x7FFFFFFF
	f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	f.frequency = 1.0 / wavelength
	f.fractal_type = FastNoiseLite.FRACTAL_RIDGED if ridged else FastNoiseLite.FRACTAL_FBM
	f.fractal_octaves = octaves
	return f


## The value that the given share of the grid lies below.
func _quantile(values: PackedFloat32Array, share: float) -> float:
	var sample := PackedFloat32Array()
	var step := maxi(1, values.size() / 40000) | 1
	for i in range(0, values.size(), step):
		sample.append(values[i])
	sample.sort()
	return sample[clampi(int(share * sample.size()), 0, sample.size() - 1)]


func _filled(count: int, value: int) -> PackedInt32Array:
	var a := PackedInt32Array()
	a.resize(count)
	a.fill(value)
	return a


## Labels the 4-connected areas of a mask. Returns [labels, sizes]; label 0 is outside the mask.
func _label(mask: PackedByteArray, n: int) -> Array:
	var labels := _filled(n * n, 0)
	var sizes := PackedInt32Array([0])
	var queue := _filled(n * n, 0)
	for s in n * n:
		if mask[s] == 0 or labels[s] != 0:
			continue
		var id := sizes.size()
		var head := 0
		var tail := 1
		queue[0] = s
		labels[s] = id
		while head < tail:
			var c := queue[head]
			head += 1
			var x := c % n
			if x > 0 and mask[c - 1] and labels[c - 1] == 0:
				labels[c - 1] = id
				queue[tail] = c - 1
				tail += 1
			if x < n - 1 and mask[c + 1] and labels[c + 1] == 0:
				labels[c + 1] = id
				queue[tail] = c + 1
				tail += 1
			if c >= n and mask[c - n] and labels[c - n] == 0:
				labels[c - n] = id
				queue[tail] = c - n
				tail += 1
			if c < n * n - n and mask[c + n] and labels[c + n] == 0:
				labels[c + n] = id
				queue[tail] = c + n
				tail += 1
		sizes.append(tail)
	return [labels, sizes]


func _largest(sizes: PackedInt32Array) -> int:
	var best := 0
	for i in range(1, sizes.size()):
		if best == 0 or sizes[i] > sizes[best]:
			best = i
	return best


func _to_cell(units: Vector2) -> Vector2i:
	return Vector2i(units / _u).clamp(Vector2i.ZERO, Vector2i(_n - 1, _n - 1))


func _units_between(a: Vector2i, b: Vector2i) -> float:
	return Vector2(a - b).length() * _u


# --- Surface -------------------------------------------------------------------------------

func _make_height() -> void:
	var n := _n
	var u := _u
	var warp_x := _noise(1, 260.0, 2)
	var warp_y := _noise(2, 260.0, 2)
	var land := _noise(3, 420.0, 5)
	var base: PackedFloat32Array = _parallel(func(y0: int, y1: int) -> Array:
		var out := PackedFloat32Array()
		out.resize((y1 - y0) * n)
		var o := 0
		for y in range(y0, y1):
			var py := (y + 0.5) * u
			var ey := pow(absf(py / 512.0 - 1.0), 3.0)
			for x in n:
				var px := (x + 0.5) * u
				var v := land.get_noise_2d(px + warp_x.get_noise_2d(px, py) * 90.0,
						py + warp_y.get_noise_2d(px, py) * 90.0)
				# A rounded falloff that starts early, so noise shapes the coast, not the map border.
				var edge := pow(pow(absf(px / 512.0 - 1.0), 3.0) + ey, 1.0 / 3.0)
				out[o] = v - smoothstep(0.45, 1.05, edge) * 0.95 - smoothstep(0.88, 1.0, edge) * 0.6
				o += 1
		return [out])[0]
	var sea := _quantile(base, 1.0 - _cfg.land_amount)
	var ridges := _noise(4, 210.0, 5, true)
	var ranges := _noise(5, 300.0, 2)
	var rough := _noise(6, 60.0, 4)
	var cliffs := _noise(7, 110.0, 2)
	var range_cut := 0.45 - _cfg.mountain_amount * 0.9
	var cliff_cut := 0.55 - _cfg.cliff_amount * 1.1
	var top := _cfg.max_height_m
	var deep := _cfg.max_sea_depth_m
	_w.height = _parallel(func(y0: int, y1: int) -> Array:
		var out := base.slice(y0 * n, y1 * n)
		var o := 0
		for y in range(y0, y1):
			var py := (y + 0.5) * u
			for x in n:
				var px := (x + 0.5) * u
				var l := out[o] - sea
				if l <= 0.0:
					# A shallow shelf, a slope, then a deep plain with ridges and trenches.
					var s := -l
					var off := smoothstep(0.0, 0.12, s)
					var d := off * 0.24 + smoothstep(0.12, 0.42, s) * 0.42 \
							+ rough.get_noise_2d(px, py) * 0.16 * off
					var r := ranges.get_noise_2d(px, py)
					if r > range_cut:
						var ridge := ridges.get_noise_2d(px, py) * 0.5 + 0.5
						d -= smoothstep(range_cut, range_cut + 0.35, r) * off * ridge * ridge * 0.4
					d += smoothstep(0.18, 0.42, -r) * smoothstep(0.2, 0.45, s) * 0.35
					var t := smoothstep(cliff_cut, cliff_cut + 0.12, cliffs.get_noise_2d(px, py)) * off
					if t > 0.0:
						var level := floorf(d * SEA_TERRACES)
						d = lerpf(d, (level + smoothstep(0.42, 0.58, d * SEA_TERRACES - level)) / SEA_TERRACES, t)
					out[o] = -clampf(d, 0.004, 1.0) * deep
				else:
					var inland := smoothstep(0.0, 0.16, l)
					var h := 0.012 + (1.0 - exp(-l * 1.5)) * 0.42 \
							+ rough.get_noise_2d(px, py) * 0.09 * inland
					var r := ranges.get_noise_2d(px, py)
					if r > range_cut:
						var ridge := ridges.get_noise_2d(px, py) * 0.5 + 0.5
						h += smoothstep(range_cut, range_cut + 0.35, r) * inland * ridge * ridge * 0.75
					# Terraces make flat plateaus with cliffs. Where the terraces fade out,
					# the slope stays gentle and works as a ramp.
					var t := smoothstep(cliff_cut, cliff_cut + 0.12, cliffs.get_noise_2d(px, py))
					if t > 0.0:
						var level := floorf(h * TERRACES)
						var stepped := (level + smoothstep(0.42, 0.58, h * TERRACES - level)) / TERRACES
						h = lerpf(h, maxf(stepped, 0.012), t)
					out[o] = clampf(h, 0.004, 1.0) * top
				o += 1
		return [out])[0]


## Floods the land inward from the sea, which gives every cell a downhill route and finds lakes.
func _make_rivers() -> void:
	var n := _n
	var g := mini(COARSE, n)
	var k := n / g
	var gg := g * g
	var h := PackedFloat32Array()
	h.resize(gg)
	for y in g:
		for x in g:
			h[y * g + x] = _w.height[(y * k + k / 2) * n + x * k + k / 2]
	var top := _cfg.max_height_m
	var buckets: Array[PackedInt32Array] = []
	buckets.resize(2049)
	var level := PackedFloat32Array(h)
	var parent := _filled(gg, -2)
	for i in gg:
		if h[i] < 0.0:
			level[i] = 0.0
			parent[i] = -1
			buckets[0].append(i)
		elif i % g == 0 or i % g == g - 1 or i < g or i >= gg - g:
			parent[i] = -1
			buckets[int(h[i] / top * 2048.0)].append(i)
	var order := PackedInt32Array()
	for b in buckets.size():
		var at := 0
		while at < buckets[b].size():
			var c := buckets[b][at]
			at += 1
			order.append(c)
			var cx := c % g
			var cy := c / g
			for d in DIRS:
				var x := cx + d.x
				var y := cy + d.y
				if x < 0 or y < 0 or x >= g or y >= g:
					continue
				var i := y * g + x
				if parent[i] != -2:
					continue
				parent[i] = c
				level[i] = maxf(h[i], level[c])
				buckets[maxi(b, int(level[i] / top * 2048.0))].append(i)
	var flow := PackedFloat32Array()
	flow.resize(gg)
	flow.fill(1.0)
	for j in range(order.size() - 1, -1, -1):
		var c := order[j]
		if parent[c] >= 0:
			flow[parent[c]] += flow[c]
	_w.water.resize(n * n)
	_w.water_level.resize(n * n)
	for i in n * n:
		if _w.height[i] < 0.0:
			_w.water[i] = WGWorld.Water.OCEAN
	_fill_lakes(h, level, g, k)
	if _cfg.river_amount <= 0.0:
		return
	# Flow is counted in coarse cells, so scale the threshold with the coarse grid.
	var need := lerpf(520.0, 60.0, _cfg.river_amount) * gg / float(COARSE * COARSE)
	var along := _filled(gg, 0)
	for c in order:
		var p := parent[c]
		if p < 0:
			continue
		along[c] = along[p] + 1
		if flow[c] < need or h[c] < 0.0:
			continue
		var a := _river_point(c, g)
		var b := _river_point(p, g)
		var width := clampf(1.3 + sqrt(flow[c] / need) * 0.8, 1.5, 6.0)
		_draw_river(a, b, level[c], level[p], width, along[c] % 16 >= 14)


func _river_point(c: int, g: int) -> Vector2:
	var s := UNITS / g
	return Vector2(c % g + 0.2 + 0.6 * WGHash.unit(_seed, 11, c), c / g + 0.2 + 0.6 * WGHash.unit(_seed, 12, c)) * s


func _draw_river(a: Vector2, b: Vector2, level_a: float, level_b: float, width: float, ford: bool) -> void:
	# At least one full cell plus its corners, so nothing slips through diagonally.
	var r := maxf(width * 0.5 / _u, 0.75)
	var pa := a / _u
	var pb := b / _u
	var ab := pb - pa
	var lo := Vector2i((pa.min(pb) - Vector2(r, r)).floor()).clampi(0, _n - 1)
	var hi := Vector2i((pa.max(pb) + Vector2(r, r)).ceil()).clampi(0, _n - 1)
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			var t := clampf((p - pa).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			if p.distance_to(pa + ab * t) > r:
				continue
			var i := y * _n + x
			var kind := _w.water[i]
			if kind == WGWorld.Water.OCEAN or kind == WGWorld.Water.LAKE:
				continue
			var surface := lerpf(level_a, level_b, t)
			if kind == WGWorld.Water.NONE:
				_w.water_level[i] = surface
			else:
				_w.water_level[i] = minf(_w.water_level[i], surface)
			_w.water[i] = WGWorld.Water.FORD if ford else WGWorld.Water.RIVER
			_w.height[i] = minf(_w.height[i], _w.water_level[i] - (0.5 if ford else 4.0))


func _fill_lakes(h: PackedFloat32Array, level: PackedFloat32Array, g: int, k: int) -> void:
	var shallow := _cfg.max_height_m * 0.004
	var deep_enough := _cfg.max_height_m * 0.03
	var mask := PackedByteArray()
	mask.resize(g * g)
	for i in g * g:
		mask[i] = 1 if h[i] >= 0.0 and level[i] - h[i] > shallow else 0
	var found := _label(mask, g)
	var labels: PackedInt32Array = found[0]
	var depth := PackedFloat32Array()
	depth.resize(found[1].size())
	for i in g * g:
		depth[labels[i]] = maxf(depth[labels[i]], level[i] - h[i])
	var min_size := 14.0 * g * g / float(COARSE * COARSE)
	# Spread from the middle of each coarse tile so the shore follows the detailed terrain.
	var queue := PackedInt32Array()
	for i in g * g:
		if mask[i] == 0 or found[1][labels[i]] < min_size or depth[labels[i]] < deep_enough:
			continue
		var j := (i / g * k + k / 2) * _n + i % g * k + k / 2
		_w.water[j] = WGWorld.Water.LAKE
		_w.water_level[j] = level[i]
		queue.append(j)
	var at := 0
	var ring_end := queue.size()
	for ring in k * 3:
		while at < ring_end:
			var c := queue[at]
			at += 1
			for d in 4:
				var x := c % _n + DIRS[d].x
				var y := c / _n + DIRS[d].y
				if x < 0 or y < 0 or x >= _n or y >= _n:
					continue
				var j := y * _n + x
				if _w.water[j] == WGWorld.Water.NONE and _w.height[j] < _w.water_level[c] - 0.5:
					_w.water[j] = WGWorld.Water.LAKE
					_w.water_level[j] = _w.water_level[c]
					queue.append(j)
		ring_end = queue.size()


func _make_cliffs() -> void:
	for grid: PackedByteArray in [_w.cliff, _w.passable, _w.sea_passable]:
		grid.resize(_n * _n)
	find_cliffs(_w, Rect2i(0, 0, _n, _n))


## How many cells around a ford are kept clear.
static func ford_reach(size: int) -> int:
	return maxi(1, int(3.0 * size / UNITS))


## Marks cliffs, and which ground can be crossed, in one area of a world.
static func find_cliffs(w: WGWorld, area: Rect2i) -> void:
	var n := w.size
	var height := w.height
	var water := w.water
	var ice := w.ice
	var icy := not ice.is_empty()
	var limit := CLIFF_SLOPE * UNITS / n * w.config.max_height_m * 2.0
	var x0 := area.position.x
	var x1 := area.end.x
	var out := WGBands.run(area.size.y, func(r0: int, r1: int) -> Array:
		var y0 := area.position.y + r0
		var y1 := area.position.y + r1
		var cliff := PackedByteArray()
		cliff.resize((y1 - y0) * (x1 - x0))
		var open := cliff.duplicate()
		var seabed := cliff.duplicate()
		var o := 0
		for y in range(y0, y1):
			var up := -n if y > 0 else 0
			var down := n if y < n - 1 else 0
			for x in range(x0, x1):
				var i := y * n + x
				var kind := water[i]
				if kind == WGWorld.Water.NONE or kind == WGWorld.Water.OCEAN:
					var dx := height[i + (1 if x < n - 1 else 0)] - height[i - (1 if x > 0 else 0)]
					var dy := height[i + down] - height[i + up]
					if dx * dx + dy * dy > limit * limit:
						cliff[o] = 1
					elif kind == WGWorld.Water.OCEAN:
						seabed[o] = 1
					else:
						open[o] = 1
				elif kind == WGWorld.Water.FORD:
					open[o] = 1
				if icy and ice[i] and kind != WGWorld.Water.NONE:
					cliff[o] = 0
					open[o] = 1
				o += 1
		return [cliff, open, seabed])
	if area.size == Vector2i(n, n):
		w.cliff = out[0]
		w.passable = out[1]
		w.sea_passable = out[2]
	else:
		var o := 0
		for y in range(area.position.y, area.end.y):
			for i in range(y * n + x0, y * n + x1):
				w.cliff[i] = out[0][o]
				w.passable[i] = out[1][o]
				w.sea_passable[i] = out[2][o]
				o += 1
	# Clear the banks beside each ford, or carved gorges would seal the crossing.
	var reach := ford_reach(n)
	var near := area.grow(reach).intersection(Rect2i(0, 0, n, n))
	for cy in range(near.position.y, near.end.y):
		for cx in range(near.position.x, near.end.x):
			if water[cy * n + cx] != WGWorld.Water.FORD:
				continue
			for y in range(maxi(cy - reach, area.position.y), mini(cy + reach + 1, area.end.y)):
				for x in range(maxi(cx - reach, x0), mini(cx + reach + 1, x1)):
					var j := y * n + x
					if w.cliff[j] and water[j] == WGWorld.Water.NONE:
						w.cliff[j] = 0
						w.passable[j] = 1


# --- Biomes --------------------------------------------------------------------------------

func _region_center(rx: int, ry: int) -> Vector2:
	return Vector2(rx + 0.15 + 0.7 * WGHash.unit(_seed, 21, rx, ry),
			ry + 0.15 + 0.7 * WGHash.unit(_seed, 22, rx, ry)) * UNITS / REGIONS


## Most regions share their roll with neighbours, so the same biome wins across wide areas
## wherever the climate allows it. The rest roll alone and add variety.
func _region_roll(salt: int, rx: int, ry: int) -> int:
	if WGHash.unit(_seed, salt + 1000, rx, ry) < 0.18:
		return WGHash.combine(_seed, salt, rx, ry)
	var gx := floori((rx + WGHash.unit(_seed, salt + 1001, rx, ry) * 1.6) / 4.0)
	var gy := floori((ry + WGHash.unit(_seed, salt + 1002, rx, ry) * 1.6) / 4.0)
	return WGHash.combine(_seed, salt + 1003, gx, gy)


func _make_biomes() -> void:
	var n := _n
	var u := _u
	var heat := _noise(23, 380.0, 3)
	var wet := _noise(24, 260.0, 3)
	var span := UNITS / REGIONS
	var stride := REGIONS + 2
	var centers := PackedVector2Array()
	var land := PackedByteArray()
	var coast := PackedByteArray()
	var peak := PackedByteArray()
	var ocean := PackedByteArray()
	var abyss := PackedByteArray()
	for ry in range(-1, REGIONS + 1):
		for rx in range(-1, REGIONS + 1):
			var c := _region_center(rx, ry)
			centers.append(c)
			var cell := _to_cell(c)
			var ground := maxf(_w.height[_w.index(cell)] / _cfg.max_height_m, 0.0)
			# North is cold and south is hot.
			var temp := clampf(c.y / UNITS * 0.9 + 0.05 + heat.get_noise_2dv(c) * 0.35
					- ground * 0.45 + _cfg.temperature_shift, 0.0, 1.0)
			var moist := clampf(0.5 + wet.get_noise_2dv(c) * 1.1 + _cfg.moisture_shift, 0.0, 1.0)
			var roll := _region_roll(25, rx, ry)
			land.append(tables.roll_biome("land", temp, moist, 0, roll))
			coast.append(tables.roll_biome("coast", temp, moist, 0, roll))
			peak.append(tables.roll_biome("mountain", temp, moist, 0, roll))
			ocean.append(tables.roll_biome("ocean", temp, moist, 0, roll))
			abyss.append(tables.roll_biome("deep_ocean", temp, moist, 0, roll))
	var warp_x := _noise(26, 45.0, 3)
	var warp_y := _noise(27, 45.0, 3)
	var height := _w.height
	var beach_top := _cfg.max_height_m * BEACH
	var deep_line := -_cfg.max_sea_depth_m * DEEP_SEA
	var peak_line := _cfg.max_height_m * PEAK
	var out := _parallel(func(y0: int, y1: int) -> Array:
		var region := PackedInt32Array()
		region.resize((y1 - y0) * n)
		var biome := PackedByteArray()
		biome.resize((y1 - y0) * n)
		var o := 0
		for y in range(y0, y1):
			for x in n:
				var px := (x + 0.5) * u
				var py := (y + 0.5) * u
				var p := Vector2(px + warp_x.get_noise_2d(px, py) * 26.0,
						py + warp_y.get_noise_2d(px, py) * 26.0)
				var rx := clampi(int(p.x / span), 0, REGIONS - 1)
				var ry := clampi(int(p.y / span), 0, REGIONS - 1)
				var best := 0
				var best_d := INF
				for r in range(ry * stride, (ry + 3) * stride, stride):
					for i in range(r + rx, r + rx + 3):
						var d := p.distance_squared_to(centers[i])
						if d < best_d:
							best_d = d
							best = i
				region[o] = best
				var h := height[y0 * n + o]
				if h < deep_line:
					biome[o] = abyss[best]
				elif h < 0.0:
					biome[o] = ocean[best]
				elif h < beach_top:
					biome[o] = coast[best]
				elif h > peak_line:
					biome[o] = peak[best]
				else:
					biome[o] = land[best]
				o += 1
		return [region, biome])
	_regions = out[0]
	_w.biome = out[1]


# --- Routes --------------------------------------------------------------------------------

func _largest_area(mask: PackedByteArray) -> PackedByteArray:
	var n := _n
	var found := _label(mask, n)
	var labels: PackedInt32Array = found[0]
	var main := _largest(found[1])
	return _parallel(func(y0: int, y1: int) -> Array:
		var out := PackedByteArray()
		out.resize((y1 - y0) * n)
		for o in out.size():
			out[o] = 1 if main > 0 and labels[y0 * n + o] == main else 0
		return [out])[0]


## Travel covers land and seafloor together, because any nation can learn to cross both.
func _find_routes() -> void:
	var n := _n
	_main_land = _largest_area(_w.passable)
	_main_sea = _largest_area(_w.sea_passable)
	# Travel grid: a tile is usable if enough of it can be walked. Cost is per map unit x 10.
	var k := n / NAV
	_nav_cost = _filled(NAV * NAV, 0)
	_nav_home.clear()
	_nav_home.resize(NAV * NAV)
	var move: PackedFloat32Array = []
	for b in tables.biomes:
		move.append(maxf(float(b.get("move_cost", 1.0)), 0.1))
	for ty in NAV:
		for tx in NAV:
			var dry := 0
			var wet := 0
			var both := 0
			var cost := 0.0
			for y in range(ty * k, ty * k + k):
				for x in range(tx * k, tx * k + k):
					var i := y * n + x
					if _main_land[i]:
						dry += 1
						cost += move[_w.biome[i]]
						# Frozen sea can be used above and below the ice.
						if _main_sea[i]:
							wet += 1
							both += 1
					elif _main_sea[i]:
						wet += 1
						cost += move[_w.biome[i]]
			var need := ceili(k * k * 0.4)
			if dry + wet - both >= need:
				_nav_cost[ty * NAV + tx] = maxi(1, int(cost / (dry + wet - both) * 10.0))
			_nav_home[ty * NAV + tx] = int(dry >= need) + int(wet >= need) * 2


## The same for the first cave layer, for nations that live down there.
func _find_deep_routes() -> void:
	var k := _n / NAV
	_main_deep = PackedByteArray()
	_deep_cost = _filled(NAV * NAV, 0)
	if _w.underground.is_empty():
		return
	var cave := _w.underground[0]
	var dry: PackedByteArray = cave.open.duplicate()
	for i in dry.size():
		if cave.flooded[i]:
			dry[i] = 0
	_main_deep = _largest_area(dry)
	for ty in NAV:
		for tx in NAV:
			var free := 0
			var cost := 0.0
			for y in range(ty * k, ty * k + k):
				for x in range(tx * k, tx * k + k):
					var i := y * _n + x
					if _main_deep[i]:
						free += 1
						cost += maxf(float(tables.biomes[cave.biome[i]].get("move_cost", 1.0)), 0.1)
			if free >= ceili(k * k * 0.4):
				_deep_cost[ty * NAV + tx] = maxi(1, int(cost / free * 10.0))


func _nav_tile(cell: Vector2i) -> int:
	var k := _n / NAV
	return cell.y / k * NAV + cell.x / k


## Travel cost from a cell to every tile, or -1 where it cannot be reached.
func _travel(from: Vector2i, home := "land") -> PackedInt32Array:
	var costs := _deep_cost if home == "deep" else _nav_cost
	var dist := _filled(NAV * NAV, -1)
	var done := PackedByteArray()
	done.resize(NAV * NAV)
	var buckets: Array[PackedInt32Array] = [PackedInt32Array([_nav_tile(from)])]
	dist[_nav_tile(from)] = 0
	var b := 0
	while b < buckets.size():
		var at := 0
		while at < buckets[b].size():
			var c := buckets[b][at]
			at += 1
			if done[c]:
				continue
			done[c] = 1
			var cx := c % NAV
			var cy := c / NAV
			for j in 8:
				var x := cx + DIRS[j].x
				var y := cy + DIRS[j].y
				if x < 0 or y < 0 or x >= NAV or y >= NAV:
					continue
				var i := y * NAV + x
				if costs[i] == 0 or done[i]:
					continue
				# No cutting across blocked corners.
				if j >= 4 and (costs[cy * NAV + x] == 0 or costs[y * NAV + cx] == 0):
					continue
				var d := dist[c] + costs[i] * (14 if j >= 4 else 10) / 10
				if dist[i] < 0 or d < dist[i]:
					dist[i] = d
					while buckets.size() <= d:
						buckets.append(PackedInt32Array())
					buckets[d].append(i)
		b += 1
	return dist


# --- Underground ---------------------------------------------------------------------------

func _make_underground() -> void:
	# The layouts do not depend on each other, so each layer gets its own thread.
	var threads: Array[Thread] = []
	for layer in _cfg.underground_layers:
		threads.append(Thread.new())
		threads[layer].start(_plan_layer.bind(layer))
	var plans := threads.map(func(t: Thread): return t.wait_to_finish())
	for layer in plans.size():
		if cancelled:
			return
		var plan: Dictionary = plans[layer]
		_w.underground.append(_shape_layer(layer, plan.open, plan.field, plan.cut, 40 + layer * 10))
		if plan.wet.has(1):
			_fill_caves(_w.underground[layer], plan.wet, 24.0, layer)
	_place_shafts()


## Decides which cells of a layer are cavern and which of those are flooded.
func _plan_layer(layer: int) -> Dictionary:
	var n := _n
	var u := _u
	var salt := 40 + layer * 10
	var warp := _noise(salt, 130.0, 2)
	var halls := _noise(salt + 1, 230.0, 4)
	var field: PackedFloat32Array = _parallel(func(y0: int, y1: int) -> Array:
		var out := PackedFloat32Array()
		out.resize((y1 - y0) * n)
		var o := 0
		for y in range(y0, y1):
			var py := (y + 0.5) * u
			for x in n:
				var px := (x + 0.5) * u
				var v := halls.get_noise_2d(px + warp.get_noise_2d(px, py) * 60.0,
						py + warp.get_noise_2d(py + 5000.0, px) * 60.0)
				var edge := maxf(absf(px / 512.0 - 1.0), absf(py / 512.0 - 1.0))
				var ragged := edge + warp.get_noise_2d(px * 2.0, py * 2.0 + 900.0) * 0.22
				out[o] = v - smoothstep(0.78, 0.98, ragged) * 0.8 - (2.0 if edge > 0.97 else 0.0)
				o += 1
		return [out])[0]
	# Pillars take back about a tenth of the open space.
	var cut := _quantile(field, 1.0 - _cfg.underground_amount * 1.09)
	# Rock pillars and spurs break up the largest halls.
	var pillars := _noise(salt + 2, 34.0, 2)
	var open: PackedByteArray = _parallel(func(y0: int, y1: int) -> Array:
		var out := PackedByteArray()
		out.resize((y1 - y0) * n)
		for o in out.size():
			var v := field[y0 * n + o] - cut
			if v > 0.0 and (v < 0.05 or pillars.get_noise_2d((o % n + 0.5) * u, (y0 + o / n + 0.5) * u) < 0.42):
				out[o] = 1
		return [out])[0]
	open = _join_caverns(open)
	return {"open": open, "field": field, "cut": cut, "wet": _flood_sections(layer, open, salt)}


## Links every sizable cavern with tunnels, then seals whatever is still cut off.
func _join_caverns(open: PackedByteArray) -> PackedByteArray:
	var n := _n
	var g := mini(COARSE, n)
	var k := n / g
	# Label at full detail, then sample, so a thin wall between two caverns is not missed.
	var found := _label(open, n)
	var sizes: PackedInt32Array = found[1]
	var owner := _filled(g * g, 0)
	for i in g * g:
		owner[i] = found[0][(i / g * k + k / 2) * n + i % g * k + k / 2]
	var min_size := 24.0 * n * n / float(COARSE * COARSE)
	var from := _filled(g * g, -1)
	var steps := _filled(g * g, 0)
	var queue := PackedInt32Array()
	for i in g * g:
		if owner[i] > 0 and sizes[owner[i]] >= min_size:
			queue.append(i)
		else:
			owner[i] = 0
	# Grow all caverns outward at once. Where two meet is a short tunnel between them.
	var links := {}
	var at := 0
	while at < queue.size():
		var c := queue[at]
		at += 1
		for j in 4:
			var x := c % g + DIRS[j].x
			var y := c / g + DIRS[j].y
			if x < 2 or y < 2 or x >= g - 2 or y >= g - 2:
				continue
			var i := y * g + x
			if owner[i] == 0:
				owner[i] = owner[c]
				from[i] = c
				steps[i] = steps[c] + 1
				queue.append(i)
			elif owner[i] != owner[c]:
				var key := Vector2i(mini(owner[i], owner[c]), maxi(owner[i], owner[c]))
				var length := steps[i] + steps[c]
				if not links.has(key) or length < links[key][0]:
					links[key] = [length, c, i]
	var sorted := links.values()
	sorted.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var root := PackedInt32Array(range(sizes.size()))
	for link in sorted:
		var a := owner[link[1]]
		var b := owner[link[2]]
		while root[a] != a:
			a = root[a]
		while root[b] != b:
			b = root[b]
		# A few extra links make loops, so the underground is not one long corridor.
		if a == b and WGHash.unit(_seed, 31, link[1]) > 0.2:
			continue
		root[a] = b
		var path := PackedInt32Array()
		var c: int = link[1]
		while c >= 0:
			path.append(c)
			c = from[c]
		path.reverse()
		c = link[2]
		while c >= 0:
			path.append(c)
			c = from[c]
		_carve_tunnel(open, path, g)
	var full := _label(open, n)
	var labels: PackedInt32Array = full[0]
	var main := _largest(full[1])
	for i in n * n:
		if open[i] and labels[i] != main:
			open[i] = 0
	return open


## Follows a grid path as a smooth, wandering tunnel that starts and ends inside the caverns.
func _carve_tunnel(open: PackedByteArray, path: PackedInt32Array, g: int) -> void:
	var step := UNITS / g
	var wander := _noise(35, 55.0, 2)
	var points := PackedVector2Array()
	for c in path:
		points.append(Vector2(c % g + 0.5, c / g + 0.5) * step)
	for smoothing in 14:
		var old := points.duplicate()
		for i in range(1, points.size() - 1):
			points[i] = (old[i - 1] + old[i] * 2.0 + old[i + 1]) * 0.25
	for i in points.size():
		var p := points[i]
		var sway := sin(PI * i / maxf(points.size() - 1, 1.0)) * 22.0
		points[i] = p + Vector2(wander.get_noise_2dv(p), wander.get_noise_2d(p.y + 900.0, p.x)) * sway
	for i in points.size() - 1:
		var pieces := ceili(points[i].distance_to(points[i + 1]) / _u) + 1
		for j in pieces + 1:
			var p := points[i].lerp(points[i + 1], float(j) / pieces)
			_carve(open, p / _u, maxf((4.5 + wander.get_noise_2d(p.x, p.y + 3000.0) * 3.0) / _u, 1.5))


func _carve(open: PackedByteArray, at: Vector2, r: float) -> void:
	for y in range(maxi(int(at.y - r), 1), mini(int(at.y + r) + 2, _n - 1)):
		for x in range(maxi(int(at.x - r), 1), mini(int(at.x + r) + 2, _n - 1)):
			if at.distance_squared_to(Vector2(x + 0.5, y + 0.5)) <= r * r:
				open[y * _n + x] = 1


func _shape_layer(layer: int, open: PackedByteArray, field: PackedFloat32Array, cut: float, salt: int) -> Dictionary:
	var n := _n
	var u := _u
	var rolls := PackedByteArray()
	for r in (REGIONS + 2) * (REGIONS + 2):
		rolls.append(tables.roll_biome("underground", 0.5, 0.5, layer,
				_region_roll(32 + layer, r % (REGIONS + 2), r / (REGIONS + 2))))
	var hills := _noise(salt + 3, 90.0, 3)
	var regions := _regions
	# The layer above, which this one must stay below.
	var above: PackedFloat32Array = _w.height if layer == 0 else _w.underground[layer - 1].floor
	var bed := -(_cfg.max_sea_depth_m + 80.0) - layer * 160.0
	var last := n * n - 1
	var out := _parallel(func(y0: int, y1: int) -> Array:
		var floors := PackedFloat32Array()
		floors.resize((y1 - y0) * n)
		var ceilings := floors.duplicate()
		var biome := PackedByteArray()
		biome.resize(floors.size())
		for o in floors.size():
			var i := y0 * n + o
			var f := bed + hills.get_noise_2d((i % n + 0.5) * u, (i / n + 0.5) * u) * 30.0
			# Halls get taller away from their walls. Tunnels stay low.
			var c := f + 12.0 + smoothstep(0.0, 0.25, field[i] - cut) * 80.0
			c = minf(c, above[i] - ROOF)
			floors[o] = minf(f, c - 12.0)
			ceilings[o] = c
			# Read the region map backwards so caverns do not line up with surface biomes.
			biome[o] = rolls[regions[last - i]]
		return [floors, ceilings, biome])
	var flooded := PackedByteArray()
	flooded.resize(n * n)
	var level := PackedFloat32Array()
	level.resize(n * n)
	return {"open": open, "floor": out[0], "ceiling": out[1], "biome": out[2], "flooded": flooded, "water_level": level}


## Puts a few wide sections under water, mostly below the sea, without cutting the dry caves apart.
func _flood_sections(layer: int, open: PackedByteArray, salt: int) -> PackedByteArray:
	var wet := PackedByteArray()
	wet.resize(_n * _n)
	if _cfg.flooded_amount <= 0.0:
		return wet
	var n := _n
	var u := _u
	var water := _w.water
	var spread := _noise(salt + 4, 190.0, 2)
	var wet_noise: PackedFloat32Array = _parallel(func(y0: int, y1: int) -> Array:
		var out := PackedFloat32Array()
		out.resize((y1 - y0) * n)
		for o in out.size():
			var i := y0 * n + o
			out[o] = -9.0
			if open[i]:
				out[o] = spread.get_noise_2d((i % n + 0.5) * u, (i / n + 0.5) * u) \
						+ (0.12 if layer == 0 and water[i] == WGWorld.Water.OCEAN else 0.0)
		return [out])[0]
	var share := float(open.count(1)) / open.size() * _cfg.flooded_amount
	var cut := _quantile(wet_noise, 1.0 - share)
	for i in n * n:
		wet[i] = 1 if wet_noise[i] > cut else 0
	# Puddles are not worth having.
	var found := _label(wet, n)
	for i in n * n:
		if wet[i] and found[1][found[0][i]] < n * n / 1200:
			wet[i] = 0
	_keep_dry_connected(open, wet)
	return wet


## Dry pockets behind water are flooded if small. If a large part is cut off, the water that cuts
## it off is drained instead.
func _keep_dry_connected(open: PackedByteArray, wet: PackedByteArray) -> void:
	var n := _n
	var dry := open.duplicate()
	for i in n * n:
		if wet[i]:
			dry[i] = 0
	while wet.has(1):
		var parts := _label(dry, n)
		var labels: PackedInt32Array = parts[0]
		var sizes: PackedInt32Array = parts[1]
		if sizes.size() <= 2:
			return
		var main := _largest(sizes)
		var pools := _label(wet, n)
		var drain := {}
		for i in n * n:
			if wet[i] == 0:
				continue
			for j: int in [i - 1, i + 1, i - n, i + n]:
				if labels[j] != 0 and labels[j] != main and sizes[labels[j]] > n * n / 1200:
					drain[pools[0][i]] = true
		for i in n * n:
			if wet[i] and drain.has(pools[0][i]):
				wet[i] = 0
				dry[i] = 1
			elif drain.is_empty() and dry[i] and labels[i] != main:
				wet[i] = 1
				dry[i] = 0


## Lowers the floor of every marked area into a lake bed with one flat water surface.
func _fill_caves(cave: Dictionary, wet: PackedByteArray, depth: float, layer: int) -> void:
	var n := _n
	var pools := _label(wet, n)
	var labels: PackedInt32Array = pools[0]
	var floors: PackedFloat32Array = cave.floor
	var open: PackedByteArray = cave.open
	var level := PackedFloat32Array()
	level.resize(pools[1].size())
	level.fill(INF)
	var ring := PackedInt32Array()
	var steps := _filled(n * n, -1)
	for i in n * n:
		if wet[i] and (not wet[i - 1] or not wet[i + 1] or not wet[i - n] or not wet[i + n]):
			ring.append(i)
			steps[i] = 0
			level[labels[i]] = minf(level[labels[i]], floors[i] - 0.5)
			# The water also has to stay below the dry ground around it.
			for j: int in [i - 1, i + 1, i - n, i + n]:
				if open[j] and not wet[j]:
					level[labels[i]] = minf(level[labels[i]], floors[j] - 0.5)
	var at := 0
	while at < ring.size():
		var c := ring[at]
		at += 1
		for j: int in [c - 1, c + 1, c - n, c + n]:
			if wet[j] and steps[j] < 0:
				steps[j] = steps[c] + 1
				ring.append(j)
	var rolls := PackedByteArray()
	for r in (REGIONS + 2) * (REGIONS + 2):
		rolls.append(tables.roll_biome("flooded_cave", 0.5, 0.5, layer,
				_region_roll(36 + layer, r % (REGIONS + 2), r / (REGIONS + 2))))
	for i in ring:
		var surface := level[labels[i]]
		cave.flooded[i] = 1
		cave.water_level[i] = surface
		cave.floor[i] = minf(floors[i], surface - 1.5 - depth * smoothstep(0.0, 12.0, steps[i] * _u))
		cave.biome[i] = rolls[_regions[n * n - 1 - i]]


## The pool cells below a seabed entrance, as large as the cave allows. Empty if none fits.
func _pool_at(p: Vector2i) -> PackedInt32Array:
	if not _pools.has(p):
		_pools[p] = PackedInt32Array()
		for share: float in [1.0, 0.6, 0.35]:
			var pool := _pool_of_radius(p, maxf(POOL_RADIUS * share / _u, 1.5))
			if not pool.is_empty():
				_pools[p] = pool
				break
	return _pools[p]


## A pool of one size, or an empty list where it would block the cave, drown a shaft or touch
## other water.
func _pool_of_radius(p: Vector2i, r: float) -> PackedInt32Array:
	var none := PackedInt32Array()
	var out := PackedInt32Array()
	var cave := _w.underground[0]
	var reach := ceili(r) + 2
	if p.x <= reach or p.y <= reach or p.x >= _n - reach - 1 or p.y >= _n - reach - 1:
		return none
	for s in _w.shafts:
		if s.from == 0 and Vector2(s.pos - p).length() <= r + 2.0:
			return none
	var bank := {}
	for y in range(p.y - reach, p.y + reach + 1):
		for x in range(p.x - reach, p.x + reach + 1):
			var i := y * _n + x
			if not cave.open[i]:
				continue
			var d := Vector2(x - p.x, y - p.y).length()
			if d <= r:
				out.append(i)
			elif d <= r + 2.0:
				if cave.flooded[i]:
					return none
				bank[i] = true
	if bank.is_empty():
		return none
	# The dry bank must be one piece, so everyone can still walk past the pool.
	var queue: Array = [bank.keys()[0]]
	bank.erase(queue[0])
	while not queue.is_empty():
		var c: int = queue.pop_back()
		for next: int in [c - 1, c + 1, c - _n, c + _n]:
			if bank.erase(next):
				queue.append(next)
	return out if bank.is_empty() else none


func _place_shafts() -> void:
	for layer in _w.underground.size() - 1:
		var a: PackedByteArray = _w.underground[layer].open
		var b: PackedByteArray = _w.underground[layer + 1].open
		var spots: Array[Vector2i] = []
		for tryout in 4000:
			if spots.size() >= 12:
				break
			var p := _to_cell(Vector2(WGHash.unit(_seed, 33, tryout, layer), WGHash.unit(_seed, 34, tryout, layer)) * UNITS)
			if a[_w.index(p)] and b[_w.index(p)] and not _w.underground[layer].flooded[_w.index(p)] \
					and not _w.underground[layer + 1].flooded[_w.index(p)] and spots.all(func(s): return _units_between(s, p) > 110.0):
				spots.append(p)
				_w.shafts.append({"pos": p, "from": layer, "to": layer + 1})


# --- Resources, starts and entrances -------------------------------------------------------

func _place_resources() -> void:
	var by_id := {}
	for r in tables.resources:
		by_id[r.id] = r
	var across := int(UNITS / NODE_SPACING)
	for layer in range(-1, _w.underground.size()):
		for gy in across:
			for gx in across:
				var node := _natural_node(by_id, layer, gx, gy)
				if not node.is_empty():
					_w.resources.append(node)


func _node_roll(layer: int, gx: int, gy: int) -> int:
	return WGHash.combine(_seed, 50 + layer, gx, gy)


func _node_cell(roll: int, gx: int, gy: int) -> Vector2i:
	return _to_cell(Vector2(gx + 0.1 + 0.8 * WGHash.unit(roll, 1), gy + 0.1 + 0.8 * WGHash.unit(roll, 2)) * NODE_SPACING)


## What grows by itself at one spot of the resource grid. Empty for nothing.
func _natural_node(by_id: Dictionary, layer: int, gx: int, gy: int) -> Dictionary:
	var roll := _node_roll(layer, gx, gy)
	var p := _node_cell(roll, gx, gy)
	var i := _w.index(p)
	if _ground_kind(_w, layer, i) == 0:
		return {}
	var biome: PackedByteArray = _w.biome if layer < 0 else _w.underground[layer].biome
	var id := tables.roll_resource(tables.biomes[biome[i]], roll)
	return _node(by_id[id], p, layer, WGHash.unit(roll, 3)) if id != "" else {}


## 0 where nothing can be gathered, 1 on dry ground and in caves, 2 on the seafloor.
func _ground_kind(w: WGWorld, layer: int, i: int) -> int:
	if layer >= 0:
		return w.underground[layer].open[i]
	if w.sea_passable[i]:
		return 2
	return 1 if w.passable[i] and w.water[i] == WGWorld.Water.NONE else 0


func _node(type: Dictionary, p: Vector2i, layer: int, roll: float) -> Dictionary:
	var amount: Array = type.get("amount", [500, 500])
	return {"id": type.id, "pos": p, "layer": layer, "amount": int(lerpf(amount[0], amount[1], roll))}


func _place_starts() -> void:
	if not _cfg.homes.is_empty():
		_place_homes()
		return
	var sea_players := mini(_cfg.sea_player_count, _cfg.player_count)
	var spots := _match_homes(_start_candidates("land"), _start_candidates("sea"), sea_players)
	var natural := _w.resources
	var best := {}
	# Lay out the starts several ways on the same land before giving up on it.
	for layout in 6:
		var picked := _pick_starts(spots, sea_players, layout)
		if picked.size() < _cfg.player_count:
			break
		_w.resources = natural.duplicate()
		var result := _score_layout(picked, layout)
		if best.is_empty() or result.fairness.total > best.fairness.total:
			best = result
	if best.is_empty():
		_w.fairness = {"land": 0.0, "resources": 0.0, "rivals": 0.0, "entrances": 0.0, "total": 0.0}
		return
	_w.starts.assign(best.starts)
	_w.entrances.assign(best.entrances)
	_add_entrance_pools()
	_w.resources = best.resources
	_w.fairness = best.fairness


## The same when it is settled which nation starts where. See WGConfig.homes.
func _place_homes() -> void:
	var spots := {}
	var few := false
	if _cfg.homes.has("deep"):
		_find_deep_routes()
	for home: String in ["land", "sea", "deep"]:
		if _cfg.homes.has(home):
			spots[home] = _deep_candidates() if home == "deep" else _start_candidates(home)
			few = few or spots[home].is_empty()
	if spots.has("land") and spots.has("sea"):
		var pair := _match_homes(spots.land, spots.sea, _cfg.homes.count("sea"))
		spots.land = pair[0]
		spots.sea = pair[1]
	var natural := _w.resources
	var best := {}
	for layout in 6 if not few else 0:
		var picked := _pick_homes(spots, layout)
		if picked.is_empty():
			break
		_w.resources = natural.duplicate()
		var result := _score_layout(picked, layout)
		if best.is_empty() or result.fairness.total > best.fairness.total:
			best = result
	if best.is_empty():
		_w.fairness = {"land": 0.0, "resources": 0.0, "rivals": 0.0, "entrances": 0.0, "total": 0.0}
		return
	_w.starts.assign(best.starts)
	_w.entrances.assign(best.entrances)
	_add_entrance_pools()
	_w.resources = best.resources
	_w.fairness = best.fairness


## Tiles in the caves with much open floor around them. Halls are narrow, so the bar is lower than outside,
## and it doesn't matter what grows there: the starting kit makes up for it.
func _deep_candidates() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _main_deep.is_empty():
		return out
	var k := _n / NAV
	var sums := _deep_sums()
	var r := int(START_RADIUS / UNITS * NAV)
	var near := 2
	for y in range(r, NAV - r):
		for x in range(r, NAV - r):
			var cell := Vector2i(x * k + k / 2, y * k + k / 2)
			if _main_deep[_w.index(cell)] == 0 or _box_sum(sums, x, y, near) < (2 * near + 1) * (2 * near + 1):
				continue
			out.append({"pos": cell, "home": "deep", "land": _box_sum(sums, x, y, r) / float((2 * r + 1) * (2 * r + 1))})
	out.sort_custom(func(a, b): return a.land > b.land or (a.land == b.land and _w.index(a.pos) < _w.index(b.pos)))
	return out.slice(0, maxi(mini(out.size(), 300), out.size() / 3))


func _deep_sums() -> PackedFloat32Array:
	var s := NAV + 1
	var sums := PackedFloat32Array()
	sums.resize(s * s)
	for y in NAV:
		for x in NAV:
			var i := (y + 1) * s + x + 1
			sums[i] = float(_deep_cost[y * NAV + x] > 0) + sums[i - 1] + sums[i - s] - sums[i - s - 1]
	return sums


func _box_sum(sums: PackedFloat32Array, x: int, y: int, r: int) -> float:
	var s := NAV + 1
	return sums[(y + r + 1) * s + x + r + 1] - sums[(y - r) * s + x + r + 1] - sums[(y + r + 1) * s + x - r] + sums[(y - r) * s + x - r]


## Picks a spot for every nation in turn, as far from the others as it gets. Homes with the least room go first.
func _pick_homes(spots: Dictionary, layout: int) -> Array[Dictionary]:
	var best: Array[Dictionary] = []
	var best_gap := 0.0
	var turns := range(_cfg.homes.size())
	turns.sort_custom(func(a, b):
		var x: int = spots[_cfg.homes[a]].size()
		var y: int = spots[_cfg.homes[b]].size()
		return x < y or (x == y and a < b))
	for opening in 6:
		var roll := WGHash.combine(_seed, 61, layout, opening)
		var picked := {}
		var gap := INF
		for who: int in turns:
			var some: Array = spots[_cfg.homes[who]]
			if picked.is_empty():
				picked[who] = some[int(WGHash.unit(roll, 0) * some.size())]
				continue
			var step := maxi(1, some.size() / 300)
			var far := {}
			var far_d := 0.0
			for i in range(int(WGHash.unit(roll, 1) * step), some.size(), step):
				var d := INF
				for p: Dictionary in picked.values():
					d = minf(d, _units_between(p.pos, some[i].pos))
				if d > far_d:
					far_d = d
					far = some[i]
			if far_d < START_RADIUS * 1.5:
				break
			gap = minf(gap, far_d)
			picked[who] = far
		if picked.size() == _cfg.homes.size() and gap > best_gap:
			best_gap = gap
			best.assign(range(picked.size()).map(func(i): return picked[i]))
	return best


## Whether somebody from a home can stand on a cell and get around from there.
func _usable(home: String, i: int) -> bool:
	return _main_area(home)[i] == 1 and (home == "deep" or _w.water[i] != WGWorld.Water.FORD)


func _main_area(home: String) -> PackedByteArray:
	if home == "deep":
		return _main_deep
	return _main_sea if home == "sea" else _main_land


## Keeps only the spots of similar quality on land and in the sea, so neither side gets better ground.
func _match_homes(land: Array[Dictionary], sea: Array[Dictionary], sea_players: int) -> Array:
	if sea_players <= 0 or sea_players >= _cfg.player_count or land.is_empty() or sea.is_empty():
		return [land, sea]
	var goal := minf(land[land.size() / 4].land, sea[sea.size() / 4].land)
	var out := []
	for spots: Array[Dictionary] in [land, sea]:
		var close := spots.filter(func(s): return absf(s.land - goal) < 0.07)
		out.append(close if close.size() >= 40 else spots)
	return out


## Summed-area tables of usable ground and fertility over the travel grid, for one home.
func _land_sums(home: String) -> Array[PackedFloat32Array]:
	var bit := 2 if home == "sea" else 1
	var fertility := _fertility()
	var k := _n / NAV
	var s := NAV + 1
	var land := PackedFloat32Array()
	land.resize(s * s)
	var rich := land.duplicate()
	for y in NAV:
		for x in NAV:
			var use := 1.0 if _nav_home[y * NAV + x] & bit else 0.0
			var i := (y + 1) * s + x + 1
			var fert := use * fertility[_w.biome[(y * k + k / 2) * _n + x * k + k / 2]]
			land[i] = use + land[i - 1] + land[i - s] - land[i - s - 1]
			rich[i] = fert + rich[i - 1] + rich[i - s] - rich[i - s - 1]
	return [land, rich]


func _fertility() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for b in tables.biomes:
		out.append(float(b.get("fertility", 0.5)))
	return out


## Share of usable ground around a tile, and how fertile it is.
func _land_around(sums: Array[PackedFloat32Array], x: int, y: int) -> PackedFloat64Array:
	var land := sums[0]
	var rich := sums[1]
	var r := int(START_RADIUS / UNITS * NAV)
	var s := NAV + 1
	var a := (y - r) * s + x - r
	var b := (y - r) * s + x + r + 1
	var c := (y + r + 1) * s + x - r
	var d := (y + r + 1) * s + x + r + 1
	var area := float((2 * r + 1) * (2 * r + 1))
	return [(land[d] - land[b] - land[c] + land[a]) / area, (rich[d] - rich[b] - rich[c] + rich[a]) / area]


## Tiles in one home with plenty of open ground around them: { pos, home, land }.
func _start_candidates(home: String) -> Array[Dictionary]:
	var area_mask := _main_area(home)
	var bit := 2 if home == "sea" else 1
	var fertility := _fertility()
	var sums := _land_sums(home)
	var k := _n / NAV
	var r := int(START_RADIUS / UNITS * NAV)
	var out: Array[Dictionary] = []
	for y in range(r, NAV - r):
		for x in range(r, NAV - r):
			var cell := Vector2i(x * k + k / 2, y * k + k / 2)
			var at := _w.index(cell)
			if _nav_home[y * NAV + x] & bit == 0 or area_mask[at] == 0 or _w.water[at] == WGWorld.Water.FORD \
					or fertility[_w.biome[at]] < START_FERTILITY:
				continue
			var around := _land_around(sums, x, y)
			if around[0] >= 0.55:
				# Land counts for how much is usable and how fertile it is.
				out.append({"pos": cell, "home": home, "land": (around[0] + around[1]) * 0.5})
	out.sort_custom(func(a, b): return a.land > b.land \
			or (a.land == b.land and _w.index(a.pos) < _w.index(b.pos)))
	# The best half keeps every start decent without crowding them together.
	return out.slice(0, maxi(mini(out.size(), 400), out.size() / 2))


## Picks well-separated starts: tries many random openings and keeps the most spread out.
func _pick_starts(homes: Array, sea_players: int, layout: int) -> Array[Dictionary]:
	var best: Array[Dictionary] = []
	var best_gap := 0.0
	if (sea_players > 0 and homes[1].is_empty()) or (sea_players < _cfg.player_count and homes[0].is_empty()):
		return best
	for opening in 6:
		var roll := WGHash.combine(_seed, 60, layout, opening)
		var first: Array = homes[1 if sea_players > 0 else 0]
		var picked: Array[Dictionary] = [first[int(WGHash.unit(roll, 0) * first.size())]]
		var gap := INF
		while picked.size() < _cfg.player_count:
			var spots: Array = homes[1 if picked.size() < sea_players else 0]
			var step := maxi(1, spots.size() / 300)
			var far: Dictionary
			var far_d := 0.0
			for i in range(int(WGHash.unit(roll, 1) * step), spots.size(), step):
				var d := INF
				for p in picked:
					d = minf(d, _units_between(p.pos, spots[i].pos))
				if d > far_d:
					far_d = d
					far = spots[i]
			if far_d < START_RADIUS * 1.5:
				break
			gap = minf(gap, far_d)
			picked.append(far)
		if picked.size() == _cfg.player_count and gap > best_gap:
			best_gap = gap
			best = picked
	return best


func _score_layout(picked: Array[Dictionary], layout: int) -> Dictionary:
	var starts: Array[Dictionary] = []
	var travel: Array[PackedInt32Array] = []
	# Land nations are numbered first.
	if _cfg.homes.is_empty():
		picked = picked.filter(func(p): return p.home == "land") + picked.filter(func(p): return p.home == "sea")
	for i in picked.size():
		starts.append({"player": i, "pos": picked[i].pos, "home": picked[i].home, "land": picked[i].land})
		travel.append(_travel(picked[i].pos, picked[i].home))
	_give_starter_resources(starts, layout)
	var entrances: Array[Dictionary] = []
	if not _w.underground.is_empty() and _cfg.entrance_count > 0:
		entrances = _place_entrances(starts, travel)
	var f := _measure(starts, travel, entrances)
	return {"starts": starts, "entrances": entrances, "resources": _w.resources, "fairness": f}


## Writes the scores of every start into it and returns how even they are.
func _measure(starts: Array[Dictionary], travel: Array[PackedInt32Array], entrances: Array[Dictionary]) -> Dictionary:
	var rivals: Array[float] = []
	var worth: Array[float] = []
	var gate: Array[float] = []
	var lands: Array[float] = []
	var halls: Array[float] = []
	var below: Array[float] = []
	for i in starts.size():
		var nearest := INF
		for j in starts.size():
			if i != j and (starts[i].home == "deep") == (starts[j].home == "deep"):
				var d := travel[i][_nav_tile(starts[j].pos)]
				nearest = minf(nearest, d if d >= 0 else 0.0)
		starts[i].rival_distance = nearest if nearest < INF else 0.0
		# Nobody else in the caves means nobody to be too close to.
		if nearest < INF:
			if starts[i].home == "deep":
				below.append(nearest)
			else:
				rivals.append(nearest)
		starts[i].resource_value = _resource_value(starts[i])
		worth.append(starts[i].resource_value)
		if starts[i].home == "deep":
			halls.append(starts[i].land)
		else:
			lands.append(starts[i].land)
		if not _w.underground.is_empty() and _cfg.entrance_count > 0:
			nearest = INF
			for e in entrances:
				var d := travel[i][_nav_tile(e.pos)]
				if d >= 0 and e.home == ("land" if starts[i].home == "deep" else starts[i].home):
					nearest = minf(nearest, d)
			starts[i].entrance_distance = nearest if nearest < INF else 0.0
			# Those who live in the caves have no use for a way into them.
			if starts[i].home != "deep":
				gate.append(starts[i].entrance_distance)
	var f := {"land": minf(_evenness(lands), _evenness(halls)) if halls and lands else _evenness(lands + halls), "resources": _evenness(worth), "rivals": minf(_evenness(rivals) if rivals else 1.0, _evenness(below) if below else 1.0),
		"entrances": _evenness(gate) if not gate.is_empty() else 1.0}
	f.total = f.land * 0.25 + f.resources * 0.25 + f.rivals * 0.3 + f.entrances * 0.2
	# One badly unfair part cannot hide behind a good average.
	f.total = minf(f.total, minf(minf(f.land, f.resources), minf(f.rivals, f.entrances)) + 0.25)
	return f


## Worst value as a share of the best. 1 means all are equal.
func _evenness(values: Array[float]) -> float:
	return values.min() / values.max() if values.max() > 0.0 else 0.0


## Worth of the nodes a nation can gather near its start without leaving its home environment.
func _resource_value(start: Dictionary) -> float:
	var area := _main_area(start.home)
	var layer := WGWorld.layer_of(start.home)
	var value := {}
	for r in tables.resources:
		value[r.id] = float(r.get("value", 1.0)) / maxf(float(r.get("amount", [1, 1])[1]), 1.0)
	var sum := 0.0
	for r in _w.resources:
		if r.layer == layer and _units_between(r.pos, start.pos) <= START_RADIUS and area[_w.index(r.pos)]:
			sum += r.amount * value[r.id]
	return sum


## Every start gets the same kit, then poorer starts get extra nodes until they catch up.
func _give_starter_resources(starts: Array[Dictionary], layout: int) -> void:
	var kits := {"land": [], "sea": []}
	for r in tables.resources:
		for home: String in kits:
			if str(r.get("home", "both")) in [home, "both"]:
				for i in int(r.get("starter", 0)):
					kits[home].append(r)
	var worth: Array[float] = []
	for s in starts:
		var kit: Array = kits["land" if s.home == "deep" else s.home]
		for j in kit.size():
			_add_near(s, kit[j], j, layout, 16.0, 30.0)
		worth.append(_resource_value(s))
	var target: float = worth.max()
	for s in starts:
		var kit: Array = kits["land" if s.home == "deep" else s.home]
		for j in 40:
			if kit.is_empty() or worth[s.player] >= target * 0.95:
				break
			var type: Dictionary = kit[j % kit.size()]
			if _add_near(s, type, 100 + j, layout, 30.0, START_RADIUS - 4.0):
				worth[s.player] += float(type.get("value", 1.0)) * 0.75


func _add_near(start: Dictionary, type: Dictionary, salt: int, layout: int, near: float, far: float) -> bool:
	for tryout in 40:
		var roll := WGHash.combine(_seed, 70 + layout, start.player * 1000 + salt, tryout)
		var way := Vector2.from_angle(WGHash.unit(roll, 1) * TAU) * lerpf(near, far, WGHash.unit(roll, 2))
		var p: Vector2i = start.pos + Vector2i(way / _u)
		if p.x < 0 or p.y < 0 or p.x >= _n or p.y >= _n:
			continue
		var i := _w.index(p)
		if not _usable(start.home, i):
			continue
		_w.resources.append(_node(type, p, WGWorld.layer_of(start.home), 0.7))
		return true
	return false


## One entrance in each nation's own environment at a similar travel distance from its start,
## then the rest spread over the map. The seabed only gets entrances when someone lives there.
func _place_entrances(starts: Array[Dictionary], travel: Array[PackedInt32Array]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var open: PackedByteArray = _w.underground[0].open
	# Nations in the caves are where everybody else wants to get. They only want some peace around their hearth.
	var above := starts.filter(func(s): return s.home != "deep")
	var use_sea := starts.any(func(s): return s.home == "sea")
	var spots: Array[Dictionary] = []
	for tryout in 6000:
		var p := _to_cell(Vector2(WGHash.unit(_seed, 80, tryout), WGHash.unit(_seed, 81, tryout)) * UNITS)
		var i := _w.index(p)
		var tile := _nav_tile(p)
		var dry := _main_land[i] == 1 and _w.water[i] == WGWorld.Water.NONE
		var wet := use_sea and _main_sea[i] == 1
		if (dry or wet) and open[i] and _nav_cost[tile] > 0 \
				and starts.all(func(s): return _units_between(s.pos, p) >= START_SAFE_RADIUS):
			var under_water: bool = _w.underground[0].flooded[i] == 1
			# Caves are dry, so a hole in the seabed needs water below it, and one on land must not have any.
			if (dry and not under_water) or (wet and (under_water or not _pool_at(p).is_empty())):
				spots.append({"pos": p, "tile": tile, "home": "sea" if wet else "land"})
	# Aim for the distance that the worst-placed start can manage.
	var goal := 0
	for s in above:
		var nearest := 1 << 30
		for e in spots:
			var d := travel[s.player][e.tile]
			if d >= 0 and e.home == s.home:
				nearest = mini(nearest, d)
		if nearest < 1 << 30:
			goal = maxi(goal, nearest)
	# Nobody gets an entrance much closer than that.
	spots = spots.filter(func(e): return above.all(func(s): return travel[s.player][e.tile] < 0 or travel[s.player][e.tile] >= goal * 0.9))
	for s in above:
		var pick := {}
		var off := 1 << 30
		for e in spots:
			var d := travel[s.player][e.tile]
			if d >= 0 and e.home == s.home and absi(d - goal) < off:
				off = absi(d - goal)
				pick = e
		if not pick.is_empty() and out.all(func(e): return e.pos != pick.pos):
			out.append({"pos": pick.pos, "size": "medium", "home": pick.home})
	for e in spots:
		if out.size() >= _cfg.entrance_count:
			break
		if out.all(func(o): return _units_between(o.pos, e.pos) > 60.0):
			var roll := WGHash.unit(_seed, 82, _w.index(e.pos))
			out.append({"pos": e.pos, "size": "small" if roll < 0.5 else ("medium" if roll < 0.85 else "huge"), "home": e.home})
	return out


func _add_entrance_pools() -> void:
	if _w.underground.is_empty():
		return
	var cave := _w.underground[0]
	var wet := PackedByteArray()
	wet.resize(_n * _n)
	for e in _w.entrances:
		if e.home == "sea" and not cave.flooded[_w.index(e.pos)]:
			for i in _pool_at(e.pos):
				wet[i] = 1
	if wet.has(1):
		_fill_caves(cave, wet, 3.0, 0)


# --- Bogarite ------------------------------------------------------------------------------
# Comes last and rolls its own numbers, so everything else on a seed stays as it was.

## Lays out crystals and shrines on a finished world that has none.
func add_bogarite() -> void:
	_find_routes()
	_place_bogarite()


## Every nation gets a shrine, the same crystals at the same distances from home, and the same number
## of richer ones out towards its closest rivals. The richest lie spread through the caves.
func _place_bogarite() -> void:
	_w.crystals.clear()
	_w.shrines.clear()
	_w.fairness.bogarite = 0.0
	var rules := tables.bogarite
	if _w.starts.is_empty() or rules.is_empty():
		return
	var travel: Array[PackedInt32Array] = []
	if _w.starts.any(func(s): return s.home == "deep"):
		_find_deep_routes()
	for s in _w.starts:
		travel.append(_travel(s.pos, s.home))
		_w.shrines.append({"player": s.player, "pos": _shrine_spot(s)})
		if s.home == "deep":
			_w.shrines[-1].layer = 0
	for slot in int(rules.home.count):
		var away := float(rules.home.distances[slot % rules.home.distances.size()])
		for s in _w.starts:
			_add_crystal("home", _home_spot(s, travel[s.player], slot, away), WGWorld.layer_of(s.home), s.player)
	# The same trip for everyone: half way to a rival, for the two nations closest to each other.
	var halfway := INF
	for s in _w.starts:
		if s.rival_distance > 0.0:
			halfway = minf(halfway, s.rival_distance * 0.5)
	if halfway == INF and not _cfg.homes.is_empty():
		# Everybody has a home to themselves.
		halfway = _easy_trip(3000.0)
	if halfway < INF:
		var spots: Array[Vector2i] = []
		for i in 9000:
			spots.append(_to_cell(Vector2(WGHash.unit(_seed, 110, i), WGHash.unit(_seed, 111, i)) * UNITS))
		for i in int(rules.wild.count):
			for s in _w.starts:
				_add_crystal("wild", _wild_spot(s, travel, spots, halfway), WGWorld.layer_of(s.home), s.player)
	for layer in _w.underground.size():
		for i in int(rules.deep.count) * _w.starts.size():
			_add_crystal("deep", _deep_spot(layer, i), layer, -1)
	_w.fairness.bogarite = _score_bogarite(_w.starts, travel)


func _add_crystal(kind: String, at: Vector2i, layer: int, near: int) -> void:
	if at.x < 0:
		return
	var type: Dictionary = tables.bogarite[kind]
	_w.crystals.append({"id": _w.crystals.size(), "pos": at, "layer": layer, "kind": kind,
		"power": float(type.power), "regrow": float(type.regrow), "near": near})


## Travel cost of a distance over easy ground.
func _easy_trip(metres: float) -> float:
	return metres / (_cfg.world_meters / NAV) * 10.0


func _room_for_crystal(p: Vector2i, layer: int, gap: float) -> bool:
	return _w.crystals.all(func(c): return c.layer != layer or _units_between(c.pos, p) > gap) \
			and (layer > 0 or _w.entrances.all(func(e): return _units_between(e.pos, p) > 9.0))


## A level spot close to the start.
func _shrine_spot(start: Dictionary) -> Vector2i:
	var best: Vector2i = start.pos
	var least := INF
	var high: PackedFloat32Array = _w.underground[0].floor if start.home == "deep" else _w.height
	for i in 60:
		var way := Vector2.from_angle(WGHash.unit(_seed, 100, start.player, i) * TAU) * lerpf(6.0, 12.0, WGHash.unit(_seed, 101, start.player, i))
		var p := _to_cell((Vector2(start.pos) + Vector2(0.5, 0.5)) * _u + way)
		if not _usable(start.home, _w.index(p)):
			continue
		var steep := absf(high[_w.index(p)] - high[_w.index(start.pos)])
		for d in DIRS:
			var q := (p + d * maxi(1, int(2.0 / _u))).clampi(0, _n - 1)
			steep += absf(high[_w.index(q)] - high[_w.index(p)])
		if steep < least:
			least = steep
			best = p
	return best


func _home_spot(start: Dictionary, trip: PackedInt32Array, slot: int, metres: float) -> Vector2i:
	var best := Vector2i(-1, -1)
	var least := INF
	var goal := _easy_trip(metres)
	var far := metres / _cfg.world_meters * UNITS
	for i in 500:
		var turn := WGHash.unit(_seed, 102 + slot, start.player, i) * TAU
		var reach := far * lerpf(0.45, 1.1, WGHash.unit(_seed, 106 + slot, start.player, i))
		var at := (Vector2(start.pos) + Vector2(0.5, 0.5)) * _u + Vector2.from_angle(turn) * reach
		if at.x < 0.0 or at.y < 0.0 or at.x >= UNITS or at.y >= UNITS:
			continue
		var p := _to_cell(at)
		var d := trip[_nav_tile(p)]
		if d < 0 or not _usable(start.home, _w.index(p)):
			continue
		# Both the trip and the plain distance count, because the travel grid is coarse up close.
		var off := absf(d - goal) + absf(reach / far - 1.0) * goal * 0.6
		if off < least and _room_for_crystal(p, WGWorld.layer_of(start.home), 12.0):
			least = off
			best = p
	return best


func _wild_spot(start: Dictionary, travel: Array[PackedInt32Array], spots: Array[Vector2i], halfway: float) -> Vector2i:
	var best := Vector2i(-1, -1)
	var least := INF
	for p in spots:
		var i := _w.index(p)
		var d: int = travel[start.player][_nav_tile(p)]
		if d < 0 or not _usable(start.home, i):
			continue
		var rival := INF
		for other in travel.size():
			if other != start.player and (_w.starts[other].home == "deep") == (start.home == "deep") and travel[other][_nav_tile(p)] >= 0:
				rival = minf(rival, travel[other][_nav_tile(p)])
		if rival < d:
			continue
		var off := absf(d - halfway) / halfway + (rival - d) / halfway * 0.2
		if off < least and _room_for_crystal(p, WGWorld.layer_of(start.home), 45.0):
			least = off
			best = p
	return best


## The spot furthest from the crystals already in this layer.
func _deep_spot(layer: int, turn: int) -> Vector2i:
	var best := Vector2i(-1, -1)
	var most := 0.0
	var open: PackedByteArray = _w.underground[layer].open
	var step := maxi(1, int(2.0 / _u))
	for i in 700:
		var p := _to_cell(Vector2(WGHash.unit(_seed, 120 + layer, turn, i), WGHash.unit(_seed, 130 + layer, turn, i)) * UNITS)
		if open[_w.index(p)] == 0 or DIRS.any(func(d): return open[_w.index((p + d * step).clampi(0, _n - 1))] == 0):
			continue
		var gap := UNITS * (0.5 + WGHash.unit(_seed, 140, i))
		for c in _w.crystals:
			if c.layer == layer:
				gap = minf(gap, _units_between(c.pos, p))
		if gap > most and _room_for_crystal(p, layer, 30.0) and (layer > 0 or _w.starts.all(func(s): return s.home != "deep" or _units_between(s.pos, p) > 20.0)):
			most = gap
			best = p
	return best


## How even the crystals in every nation's own environment are, counting power and the trip to it.
func _score_bogarite(starts: Array[Dictionary], travel: Array[PackedInt32Array]) -> float:
	var worth: Array[float] = []
	for s in starts:
		var sum := 0.0
		for c in _w.crystals:
			var d: int = travel[s.player][_nav_tile(c.pos)]
			if c.layer == WGWorld.layer_of(s.home) and c.near == s.player and d >= 0:
				sum += c.power / (1.0 + d / _easy_trip(1500.0))
		worth.append(sum)
	return _evenness(worth)


# --- Worlds changed by hand ----------------------------------------------------------------

## A generator set up to check a finished world, with the tables that world was made from.
static func for_world(w: WGWorld) -> WGGenerator:
	var t := WGTables.new()
	t.biomes.assign(w.biomes)
	t.resources.assign(w.resource_types)
	t.bogarite = {}
	var g := WGGenerator.new(t)
	g._cfg = w.config
	g._w = w
	g._n = w.size
	g._u = UNITS / w.size
	g._seed = w.final_seed
	return g


## Brings the resources, start scores and fairness of an edited world up to date with its ground.
## Returns a list of problems for the person editing.
func survey(w: WGWorld, base: WGWorld) -> PackedStringArray:
	_update_nodes(w, base)
	_w = w
	_find_routes()
	var warnings := PackedStringArray()
	for l in w.underground.size():
		var cave := w.underground[l]
		if cave.open == base.underground[l].open and cave.flooded == base.underground[l].flooded:
			continue
		var dry: PackedByteArray = cave.open.duplicate()
		for i in dry.size():
			if cave.flooded[i]:
				dry[i] = 0
		var cut_off := 0
		var sizes: PackedInt32Array = _label(dry, _n)[1]
		var main := _largest(sizes)
		for i in range(1, sizes.size()):
			if i != main and sizes[i] > _n * _n / 8000:
				cut_off += 1
		if cut_off > 0:
			warnings.append("Underground %d has %d part%s cut off" % [l + 1, cut_off, "" if cut_off == 1 else "s"])
	var gates: Array[Dictionary] = []
	for e in w.entrances:
		var i := w.index(e.pos)
		var cave := w.underground[0]
		if _main_area(e.home)[i] and _nav_cost[_nav_tile(e.pos)] > 0 and cave.open[i] and cave.flooded[i] == int(e.home == "sea") \
				and w.water[i] == (WGWorld.Water.OCEAN if e.home == "sea" else WGWorld.Water.NONE):
			gates.append(e)
	if gates.size() < w.entrances.size():
		var lost := w.entrances.size() - gates.size()
		warnings.append("%d entrance%s blocked" % [lost, " is" if lost == 1 else "s are"])
	var stuck := w.shafts.filter(func(s): return w.underground[s.from].open[w.index(s.pos)] == 0 or w.underground[s.to].open[w.index(s.pos)] == 0)
	if not stuck.is_empty():
		warnings.append("%d shaft%s blocked" % [stuck.size(), " is" if stuck.size() == 1 else "s are"])
	if w.starts.is_empty():
		return warnings
	var starts: Array[Dictionary] = []
	var travel: Array[PackedInt32Array] = []
	var sums := {"land": _land_sums("land"), "sea": _land_sums("sea")}
	var halls := PackedFloat32Array()
	if w.starts.any(func(s): return s.home == "deep"):
		_find_deep_routes()
		halls = _deep_sums()
	for s in w.starts:
		var start: Dictionary = s.duplicate()
		if s.home == "deep":
			var r := int(START_RADIUS / UNITS * NAV)
			start.land = _box_sum(halls, s.pos.x / (_n / NAV), s.pos.y / (_n / NAV), r) / float((2 * r + 1) * (2 * r + 1))
		else:
			var around := _land_around(sums[s.home], s.pos.x / (_n / NAV), s.pos.y / (_n / NAV))
			start.land = (around[0] + around[1]) * 0.5
		starts.append(start)
		travel.append(_travel(s.pos, s.home))
		if _main_area(s.home)[w.index(s.pos)] == 0:
			warnings.append("Nation %d cannot use its start" % (s.player + 1))
		if s.player < w.shrines.size() and _main_area(s.home)[w.index(w.shrines[s.player].pos)] == 0:
			warnings.append("Nation %d has its shrine blocked" % (s.player + 1))
	w.crystals = base.crystals.filter(func(c): return _ground_kind(w, c.layer, w.index(c.pos)) == _ground_kind(base, c.layer, base.index(c.pos)))
	w.fairness = _measure(starts, travel, gates)
	w.fairness.bogarite = _score_bogarite(starts, travel)
	w.starts = starts
	return warnings


## Rolls the resources again wherever the ground or biome changed, and drops nodes that lost their
## ground. Everything else stays exactly as generated.
func _update_nodes(w: WGWorld, base: WGWorld) -> void:
	var by_id := {}
	for r in tables.resources:
		by_id[r.id] = r
	var gone := {}
	var added: Array[Dictionary] = []
	var across := int(UNITS / NODE_SPACING)
	for layer in range(-1, w.underground.size()):
		var now: PackedByteArray = w.biome if layer < 0 else w.underground[layer].biome
		var then: PackedByteArray = base.biome if layer < 0 else base.underground[layer].biome
		for gy in across:
			for gx in across:
				var p := _node_cell(_node_roll(layer, gx, gy), gx, gy)
				var i := w.index(p)
				if now[i] == then[i] and _ground_kind(w, layer, i) == _ground_kind(base, layer, i):
					continue
				_w = base
				var old := _natural_node(by_id, layer, gx, gy)
				if not old.is_empty():
					gone[[layer, p, old.id]] = true
				_w = w
				var new := _natural_node(by_id, layer, gx, gy)
				if not new.is_empty():
					added.append(new)
	var kept: Array[Dictionary] = []
	for r in base.resources:
		var i := base.index(r.pos)
		var kind := _ground_kind(base, r.layer, i)
		if gone.erase([r.layer, r.pos, r.id]) or (kind != 0 and _ground_kind(w, r.layer, i) != kind):
			continue
		kept.append(r)
	kept.append_array(added)
	w.resources = kept
