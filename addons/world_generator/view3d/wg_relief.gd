@tool
class_name WGRelief
extends RefCounted
## Everything the 3D view needs to draw one layer of a world, packed into textures.
## Layer -1 is the surface with its seafloor. Cave layers are shown with the roof cut away:
## open ground sits at its real depth and solid rock is a flat top above it.

## Light comes from the north-west, this far above the horizon.
const SUN_SLOPE := 0.62
## How much taller than life the shadows are baked for. Matches the default height scale.
const BAKED_SCALE := 2.0
## Rock wall above the highest cave floor, in metres.
const WALL := 40.0
const TILES := 64

var layer: int
var size: int
var world_meters: float
## Red is the ground height in metres, green the water depth. Negative depth is dry land.
var shape: Image
## Red and green are the slope along x and z, blue is shadow and alpha is hollow shading.
var light: Image
## Biome colour. Alpha is 0 for solid rock and 1 for ground.
var color: Image
## Lowest and highest point of each tile, from TILES x TILES down to 1 x 1.
var bounds: Array[PackedVector2Array] = []
## Which of the same tiles hold any water.
var wet: Array[PackedByteArray] = []

var _ground: PackedFloat32Array
var _depth: PackedFloat32Array


static func build(w: WGWorld, layer_index: int) -> WGRelief:
	var r := WGRelief.new()
	r.layer = layer_index
	r.size = w.size
	r.world_meters = w.config.world_meters
	r._read_world(w)
	r._bake_light()
	if layer_index < 0:
		r._cut_rivers(w)
	r._bake_shape()
	r._bake_color(w)
	r._measure()
	return r


## Ground height in metres, blended between cells. x and y are cell coordinates.
func ground_at(x: float, y: float) -> float:
	return _blend(_ground, x, y)


## Height of whatever is on top: water where there is any, otherwise ground.
func top_at(x: float, y: float) -> float:
	return _blend(_ground, x, y) + maxf(_blend(_depth, x, y), 0.0)


## The curve the terrain shader draws through the cells, with water on top if wanted.
func smooth_top_at(x: float, y: float, with_water := true) -> float:
	x = clampf(x - 0.5, 1.0, size - 2.001)
	y = clampf(y - 0.5, 1.0, size - 2.001)
	var fx := _curve(x - int(x))
	var fy := _curve(y - int(y))
	var corner := (int(y) - 1) * size + int(x) - 1
	var ground := 0.0
	var depth := 0.0
	for r in 4:
		for c in 4:
			var share := fx[c] * fy[r]
			ground += _ground[corner + r * size + c] * share
			depth += _depth[corner + r * size + c] * share
	return ground + (maxf(depth, 0.0) if with_water else 0.0)


func _curve(f: float) -> Vector4:
	var g := 1.0 - f
	return Vector4(g * g * g, 4.0 - 6.0 * f * f + 3.0 * f * f * f, 4.0 - 6.0 * g * g + 3.0 * g * g * g, f * f * f) / 6.0


func _blend(a: PackedFloat32Array, x: float, y: float) -> float:
	x = clampf(x - 0.5, 0.0, size - 1.001)
	y = clampf(y - 0.5, 0.0, size - 1.001)
	var i := int(y) * size + int(x)
	var fx := x - int(x)
	return lerpf(lerpf(a[i], a[i + 1], fx), lerpf(a[i + size], a[i + size + 1], fx), y - int(y))


func _read_world(w: WGWorld) -> void:
	var n := size
	var wet: PackedByteArray
	var level: PackedFloat32Array
	if layer < 0:
		_ground = w.height.duplicate()
		wet = w.water
		level = w.water_level
	else:
		var cave := w.underground[layer]
		var open: PackedByteArray = cave.open
		var floors: PackedFloat32Array = cave.floor
		wet = cave.flooded
		level = cave.water_level
		var highest := -INF
		for i in n * n:
			if open[i]:
				highest = maxf(highest, floors[i])
		var rock := highest + WALL
		_ground = WGBands.run(n, func(y0: int, y1: int) -> Array:
			var out := floors.slice(y0 * n, y1 * n)
			for o in out.size():
				if open[y0 * n + o] == 0:
					out[o] = rock
			return [out])[0]
	var ground := _ground
	var last := n - 1
	_depth = WGBands.run(n, func(y0: int, y1: int) -> Array:
		var out := PackedFloat32Array()
		out.resize((y1 - y0) * n)
		var o := 0
		for y in range(y0, y1):
			for x in n:
				var i := y * n + x
				if wet[i]:
					out[o] = maxf(level[i] - ground[i], 0.3)
				else:
					# Carry the water level one cell inland, so the surface stays flat up to the shore.
					var carried := -INF
					for by in range(maxi(y - 1, 0), mini(y + 1, last) + 1):
						for j in range(by * n + maxi(x - 1, 0), by * n + mini(x + 1, last) + 1):
							if wet[j] and level[j] > carried:
								carried = level[j]
					out[o] = minf(carried - ground[i], -0.3) if carried > -INF else -6.0
				o += 1
		return [out])[0]


## The drawn ground is smoothed, which would fill in a narrow river between high banks. Cutting its
## bed deeper by what the banks add keeps the channel open at its real depth.
func _cut_rivers(w: WGWorld) -> void:
	var n := size
	var kind := w.water
	var level := w.water_level
	var beds := PackedInt32Array()
	var cuts := PackedFloat32Array()
	for i in n * n:
		if kind[i] < WGWorld.Water.RIVER:
			continue
		var x := i % n
		if x == 0 or x == n - 1 or i < n or i >= n * n - n:
			continue
		var bank := 0.0
		var open := 0.0
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var j := i + dy * n + dx
				var share := (4.0 if dx == 0 else 1.0) * (4.0 if dy == 0 else 1.0)
				if kind[j]:
					open += share
				else:
					bank += maxf(_ground[j] - level[i], 0.0) * share
		if bank > 0.0:
			beds.append(i)
			cuts.append(minf(bank / open, 120.0))
	for k in beds.size():
		_ground[beds[k]] -= cuts[k]
		_depth[beds[k]] += cuts[k]


func _bake_shape() -> void:
	var ground := _ground
	var depth := _depth
	var n := size
	var pairs: PackedFloat32Array = WGBands.run(n, func(y0: int, y1: int) -> Array:
		var out := PackedFloat32Array()
		out.resize((y1 - y0) * n * 2)
		var o := 0
		for i in range(y0 * n, y1 * n):
			out[o] = ground[i]
			out[o + 1] = depth[i]
			o += 2
		return [out])[0]
	shape = Image.create_from_data(n, n, false, Image.FORMAT_RGF, pairs.to_byte_array())


func _bake_light() -> void:
	var n := size
	var ground := _ground
	var cell := world_meters / n
	# Walk away from the sun, carrying the height of the shadow edge along.
	var drop := cell * sqrt(2.0) * SUN_SLOPE / BAKED_SCALE
	var shade := ground.duplicate()
	for i in range(n + 1, n * n):
		if i % n > 0:
			shade[i] = maxf(ground[i], shade[i - n - 1] - drop)
	var reach := maxi(2, n / 256)
	var texels: PackedFloat32Array = WGBands.run(n, func(y0: int, y1: int) -> Array:
		var out := PackedFloat32Array()
		out.resize((y1 - y0) * n * 4)
		var o := 0
		for y in range(y0, y1):
			var up := maxi(y - 1, 0) * n
			var down := mini(y + 1, n - 1) * n
			var far_up := maxi(y - reach, 0) * n
			var far_down := mini(y + reach, n - 1) * n
			for x in n:
				var h := ground[y * n + x]
				var left := maxi(x - 1, 0)
				var right := mini(x + 1, n - 1)
				out[o] = (ground[y * n + right] - ground[y * n + left]) / (2.0 * cell)
				out[o + 1] = (ground[down + x] - ground[up + x]) / (2.0 * cell)
				out[o + 2] = clampf((shade[y * n + x] - h) / 10.0, 0.0, 1.0)
				var around := (ground[y * n + maxi(x - reach, 0)] + ground[y * n + mini(x + reach, n - 1)]
						+ ground[far_up + x] + ground[far_down + x]) * 0.25
				out[o + 3] = clampf((around - h) / (cell * reach * 0.6), 0.0, 1.0)
				o += 4
		return [out])[0]
	light = Image.create_from_data(n, n, false, Image.FORMAT_RGBAF, texels.to_byte_array())
	light.convert(Image.FORMAT_RGBAH)
	light.generate_mipmaps()


func _bake_color(w: WGWorld) -> void:
	var n := size
	var palette := PackedByteArray()
	for b in w.biomes:
		var c := Color(str(b.color))
		palette.append_array([c.r8, c.g8, c.b8])
	var biome: PackedByteArray = w.biome if layer < 0 else w.underground[layer].biome
	var open: PackedByteArray = w.underground[layer].open if layer >= 0 else PackedByteArray()
	var cave := layer >= 0
	var bytes: PackedByteArray = WGBands.run(n, func(y0: int, y1: int) -> Array:
		var out := PackedByteArray()
		out.resize((y1 - y0) * n * 4)
		var o := 0
		for i in range(y0 * n, y1 * n):
			var p := biome[i] * 3
			out[o] = palette[p]
			out[o + 1] = palette[p + 1]
			out[o + 2] = palette[p + 2]
			out[o + 3] = 0 if cave and open[i] == 0 else 255
			o += 4
		return [out])[0]
	color = Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, bytes)
	color.generate_mipmaps()


func _measure() -> void:
	var tile := size / TILES
	var fine := PackedVector2Array()
	var fine_wet := PackedByteArray()
	for ty in TILES:
		for tx in TILES:
			var low := INF
			var high := -INF
			var any := 0
			# One extra cell on each side, because tiles blend into their neighbours.
			for y in range(maxi(ty * tile - 1, 0), mini((ty + 1) * tile + 1, size)):
				for i in range(y * size + maxi(tx * tile - 1, 0), y * size + mini((tx + 1) * tile + 1, size)):
					low = minf(low, _ground[i])
					high = maxf(high, _ground[i] + maxf(_depth[i], 0.0))
					if _depth[i] > 0.0:
						any = 1
			fine.append(Vector2(low, high))
			fine_wet.append(any)
	bounds.append(fine)
	wet.append(fine_wet)
	var n := TILES
	while n > 1:
		var from := bounds[-1]
		var next := PackedVector2Array()
		var from_wet := wet[-1]
		var next_wet := PackedByteArray()
		for y in range(0, n, 2):
			for x in range(0, n, 2):
				var i := y * n + x
				next_wet.append(from_wet[i] | from_wet[i + 1] | from_wet[i + n] | from_wet[i + n + 1])
				next.append(Vector2(
					minf(minf(from[i].x, from[i + 1].x), minf(from[i + n].x, from[i + n + 1].x)),
					maxf(maxf(from[i].y, from[i + 1].y), maxf(from[i + n].y, from[i + n + 1].y))))
		bounds.append(next)
		wet.append(next_wet)
		n /= 2
