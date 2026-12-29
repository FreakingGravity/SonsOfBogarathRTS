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
## Water depth where there is none nearby.
const DRY := -6.0
## How far the ground slopes back to its old height around a leveled place, in cells, and how deep anybody digs, in metres.
const PAD_EDGE := 1.7
const PAD_DEEP := 9.0

var layer: int
var size: int
var world_meters: float
## Red is the ground height in metres, green the water depth. Negative depth is dry land.
var shape: Image
## Red and green are the slope along x and z, blue is shadow and alpha is hollow shading.
var light: Image
## Biome colour. Alpha is 0 for solid rock in caves and for ice on the surface, otherwise 1.
var color: Image
## Lowest and highest point of each tile, from TILES x TILES down to 1 x 1.
var bounds: Array[PackedVector2Array] = []
## Which of the same tiles hold any water.
var wet: Array[PackedByteArray] = []

## The drawn ground and water depth. The bed of rivers is cut deeper here than in _raw.
var _ground: PackedFloat32Array
var _depth: PackedFloat32Array
var _raw: PackedFloat32Array
## Height of the edge of the shadow over each cell.
var _shade: PackedFloat32Array
var _rock_top := -INF
## Places where the drawn ground is dug level for buildings: x, y and radius in cells, and how thoroughly.
var pads := PackedVector4Array()


static func build(w: WGWorld, layer_index: int) -> WGRelief:
	var r := WGRelief.new()
	r.layer = layer_index
	r.size = w.size
	r.world_meters = w.config.world_meters
	r._bake(w, Rect2i(0, 0, w.size, w.size))
	return r


## The same relief after the world changed in one area. Much faster than building it again.
func updated(w: WGWorld, area: Rect2i) -> WGRelief:
	if layer >= 0 and _highest_floor(w, area) > _rock_top - WALL * 0.25:
		return build(w, layer)
	var r := copy()
	r._bake(w, area)
	return r


func copy() -> WGRelief:
	var r := WGRelief.new()
	r.layer = layer
	r.size = size
	r.world_meters = world_meters
	r.shape = shape.duplicate()
	r.light = light.duplicate()
	r.color = color.duplicate()
	for level in bounds.size():
		r.bounds.append(bounds[level].duplicate())
		r.wet.append(wet[level].duplicate())
	r._ground = _ground.duplicate()
	r._depth = _depth.duplicate()
	r._raw = _raw.duplicate()
	r._shade = _shade.duplicate()
	r._rock_top = _rock_top
	r.pads = pads.duplicate()
	return r


## The same relief with the ground leveled in other places.
func leveled(w: WGWorld, places: PackedVector4Array) -> WGRelief:
	var r := copy()
	r.pads = places
	var known := {}
	for p in pads:
		known[p] = 1
	var changed: Array[Vector4] = []
	for p in places:
		if not known.erase(p):
			changed.append(p)
	for p: Vector4 in known:
		changed.append(p)
	# Places close together are worked out in one go.
	var areas: Array[Rect2i] = []
	for p in changed:
		var reach := ceili(p.z + PAD_EDGE) + 1
		var area := Rect2i(Vector2i(floori(p.x), floori(p.y)) - Vector2i.ONE * reach, Vector2i.ONE * (reach * 2 + 1))
		var i := 0
		while i < areas.size():
			if areas[i].grow(6).intersects(area):
				area = area.merge(areas[i])
				areas.remove_at(i)
				i = 0
			else:
				i += 1
		areas.append(area)
	for area in areas:
		area = area.intersection(Rect2i(0, 0, size, size))
		if area.has_area():
			r._bake(w, area, false)
	return r


## Takes over the heights of another relief of the same land.
func take(from: WGRelief) -> void:
	shape = from.shape
	light = from.light
	bounds = from.bounds
	wet = from.wet
	_ground = from._ground
	_depth = from._depth
	_raw = from._raw
	_shade = from._shade
	pads = from.pads


## Digs the ground level under buildings, softly at the edge. Shores, rivers and cliffs stay as they are.
func _level(w: WGWorld) -> void:
	var n := size
	var sums := {}
	for p in pads:
		var middle := Vector2i(floori(p.x), floori(p.y))
		if middle.x < 2 or middle.y < 2 or middle.x >= n - 2 or middle.y >= n - 2:
			continue
		var kind := w.water[middle.y * n + middle.x]
		var reach := ceili(p.z + PAD_EDGE)
		var spots := PackedInt32Array()
		var shares := PackedFloat32Array()
		var mean := 0.0
		var many := 0.0
		for y in range(maxi(middle.y - reach, 1), mini(middle.y + reach, n - 2) + 1):
			for x in range(maxi(middle.x - reach, 1), mini(middle.x + reach, n - 2) + 1):
				var i := y * n + x
				var share := 1.0 - smoothstep(p.z, p.z + PAD_EDGE, Vector2(x + 0.5 - p.x, y + 0.5 - p.y).length())
				if share <= 0.0 or w.cliff[i]:
					continue
				var alike := true
				for j: int in [i, i - 1, i + 1, i - n, i + n]:
					alike = alike and w.water[j] == kind
				if not alike:
					continue
				spots.append(i)
				shares.append(share)
				mean += w.height[i] * share
				many += share
		if many <= 0.0:
			continue
		mean /= many
		for k in spots.size():
			var some: Vector3 = sums.get(spots[k], Vector3.ZERO)
			some.x += shares[k] * mean
			some.y += shares[k]
			some.z = maxf(some.z, shares[k] * p.w)
			sums[spots[k]] = some
	for i: int in sums:
		var some: Vector3 = sums[i]
		_raw[i] += clampf(some.x / some.y - _raw[i], -PAD_DEEP, PAD_DEEP) * some.z


## What a cutscene needs to turn one relief into the next: { shape, from }. shape is the next shape
## with the water sinking level where it leaves. from is the old relief that also leaves room for the
## new heights, so nothing that rises is cut off.
static func bridge(old: WGRelief, new: WGRelief, area: Rect2i) -> Dictionary:
	var n := old.size
	area = area.grow(1).intersection(Rect2i(0, 0, n, n))
	var pairs := new.shape.get_region(area).get_data().to_float32_array()
	var o := 0
	for y in range(area.position.y, area.end.y):
		for i in range(y * n + area.position.x, y * n + area.end.x):
			if old._depth[i] > 0.0 and new._depth[i] < 0.0:
				pairs[o + 1] = clampf(old._ground[i] + old._depth[i] - new._ground[i], -400.0, -0.3)
			o += 2
	var shape_after := new.shape.duplicate()
	new._put_image(shape_after, pairs.to_byte_array(), area)
	var from := old.copy()
	for level in from.bounds.size():
		for i in from.bounds[level].size():
			var a := from.bounds[level][i]
			var b := new.bounds[level][i]
			from.bounds[level][i] = Vector2(minf(a.x, b.x), maxf(a.y, b.y))
			from.wet[level][i] |= new.wet[level][i]
	return {"shape": shape_after, "from": from}


## Shows edits that are still being drawn. exact is the relief of the editor's current world.
## Water stays level and shadows follow when the brush lifts.
func preview(exact: WGRelief, editor: WGEditor, area: Rect2i, heights: bool, colors: bool) -> void:
	area = area.intersection(Rect2i(0, 0, size, size))
	if not area.has_area():
		return
	var n := size
	var w := editor.world
	if heights:
		var o := 0
		var pairs := PackedFloat32Array()
		pairs.resize(area.get_area() * 2)
		var low := INF
		var high := -INF
		for y in range(area.position.y, area.end.y):
			for i in range(y * n + area.position.x, y * n + area.end.x):
				var raw := editor.ground(layer, i) if editor.is_open(layer, i) else _rock_top
				var rise := raw - exact._raw[i]
				var g := exact._ground[i] + rise
				var d := exact._depth[i]
				# Only ground close to water knows its level.
				if d != DRY:
					d -= rise
				_ground[i] = g
				_depth[i] = d
				pairs[o] = g
				pairs[o + 1] = d
				o += 2
				low = minf(low, g)
				high = maxf(high, g + maxf(d, 0.0))
		_put_image(shape, pairs.to_byte_array(), area)
		_stretch_bounds(area, low, high)
	if colors:
		var part := editor.edits.layer(layer)
		var icy := layer < 0 and not w.ice.is_empty()
		var palette := _palette(w)
		var by_id := {}
		for b in w.biomes.size():
			by_id[w.biomes[b].id] = b
		var biome: PackedByteArray = w.biome if layer < 0 else w.underground[layer].biome
		var bytes := PackedByteArray()
		bytes.resize(area.get_area() * 4)
		var o := 0
		for y in range(area.position.y, area.end.y):
			for i in range(y * n + area.position.x, y * n + area.end.x):
				var b := biome[i]
				if part.paint[i]:
					b = by_id.get(editor.edits.names[part.paint[i] - 1], b)
				bytes[o] = palette[b * 3]
				bytes[o + 1] = palette[b * 3 + 1]
				bytes[o + 2] = palette[b * 3 + 2]
				bytes[o + 3] = 0 if not editor.is_open(layer, i) or (icy and w.ice[i]) else 255
				o += 4
		_put_image(color, bytes, area)
		color.generate_mipmaps()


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


func _highest_floor(w: WGWorld, area: Rect2i) -> float:
	var highest := -INF
	var open: PackedByteArray = w.underground[layer].open
	var floors: PackedFloat32Array = w.underground[layer].floor
	for y in range(area.position.y, area.end.y):
		for i in range(y * size + area.position.x, y * size + area.end.x):
			if open[i]:
				highest = maxf(highest, floors[i])
	return highest


## Works out every picture again for one area.
func _bake(w: WGWorld, area: Rect2i, colors := true) -> void:
	var all := Rect2i(0, 0, size, size)
	if layer < 0:
		_raw = w.height.duplicate()
		_level(w)
	else:
		if area == all:
			_rock_top = _highest_floor(w, all) + WALL
			_raw = w.underground[layer].floor.duplicate()
		var open: PackedByteArray = w.underground[layer].open
		var floors: PackedFloat32Array = w.underground[layer].floor
		for y in range(area.position.y, area.end.y):
			for i in range(y * size + area.position.x, y * size + area.end.x):
				_raw[i] = floors[i] if open[i] else _rock_top
	_bake_light(_cast_shadow(area).intersection(all))
	# Water levels and river banks reach one cell further than the change.
	var near := area.grow(1).intersection(all)
	if area == all:
		_ground = _raw.duplicate()
	else:
		for y in range(near.position.y, near.end.y):
			for i in range(y * size + near.position.x, y * size + near.end.x):
				_ground[i] = _raw[i]
	_depth = _put(_depth, _read_water(w, near), near)
	if layer < 0:
		_cut_rivers(w, near)
	_bake_shape(near)
	if colors:
		_bake_color(w, area)
	_measure(near)


## Runs a job over the rows of an area. fill(first row, end row) returns [packed array].
func _rows(area: Rect2i, fill: Callable) -> Variant:
	return WGBands.run(area.size.y, func(r0: int, r1: int) -> Array:
		return [fill.call(area.position.y + r0, area.position.y + r1)])[0]


func _put(whole: PackedFloat32Array, part: PackedFloat32Array, area: Rect2i) -> PackedFloat32Array:
	if part.size() == size * size:
		return part
	var o := 0
	for y in range(area.position.y, area.end.y):
		for i in range(y * size + area.position.x, y * size + area.end.x):
			whole[i] = part[o]
			o += 1
	return whole


func _put_image(whole: Image, bytes: PackedByteArray, area: Rect2i) -> void:
	var part := Image.create_from_data(area.size.x, area.size.y, false, whole.get_format(), bytes)
	whole.blit_rect(part, Rect2i(Vector2i.ZERO, area.size), area.position)


func _read_water(w: WGWorld, area: Rect2i) -> PackedFloat32Array:
	var n := size
	var ground := _raw
	var kind: PackedByteArray = w.water if layer < 0 else w.underground[layer].flooded
	var level: PackedFloat32Array = w.water_level if layer < 0 else w.underground[layer].water_level
	var last := n - 1
	return _rows(area, func(y0: int, y1: int) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		out.resize((y1 - y0) * area.size.x)
		var o := 0
		for y in range(y0, y1):
			for x in range(area.position.x, area.end.x):
				var i := y * n + x
				if kind[i]:
					out[o] = maxf(level[i] - ground[i], 0.3)
				else:
					# Carry the water level one cell inland, so the surface stays flat up to the shore.
					var carried := -INF
					for by in range(maxi(y - 1, 0), mini(y + 1, last) + 1):
						for j in range(by * n + maxi(x - 1, 0), by * n + mini(x + 1, last) + 1):
							if kind[j] and level[j] > carried:
								carried = level[j]
					out[o] = minf(carried - ground[i], -0.3) if carried > -INF else DRY
				o += 1
		return out)


## The drawn ground is smoothed, which would fill in a narrow river between high banks. Cutting its
## bed deeper by what the banks add keeps the channel open at its real depth.
func _cut_rivers(w: WGWorld, area: Rect2i) -> void:
	var n := size
	var kind := w.water
	var level := w.water_level
	var beds := PackedInt32Array()
	var cuts := PackedFloat32Array()
	var inner := area.intersection(Rect2i(1, 1, n - 2, n - 2))
	for k in inner.get_area():
		var i := (inner.position.y + k / inner.size.x) * n + inner.position.x + k % inner.size.x
		if kind[i] < WGWorld.Water.RIVER:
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
					bank += maxf(_raw[j] - level[i], 0.0) * share
		if bank > 0.0:
			beds.append(i)
			cuts.append(minf(bank / open, 120.0))
	for k in beds.size():
		_ground[beds[k]] -= cuts[k]
		_depth[beds[k]] += cuts[k]


func _bake_shape(area: Rect2i) -> void:
	var ground := _ground
	var depth := _depth
	var n := size
	if shape == null:
		shape = Image.create_empty(n, n, false, Image.FORMAT_RGF)
	var pairs: PackedFloat32Array = _rows(area, func(y0: int, y1: int) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		out.resize((y1 - y0) * area.size.x * 2)
		var o := 0
		for y in range(y0, y1):
			for i in range(y * n + area.position.x, y * n + area.end.x):
				out[o] = ground[i]
				out[o + 1] = depth[i]
				o += 2
		return out)
	_put_image(shape, pairs.to_byte_array(), area)


## Moves the shadows for a change in one area. Returns the area whose light changes.
func _cast_shadow(area: Rect2i) -> Rect2i:
	var n := size
	# Walk away from the sun, carrying the height of the shadow edge along.
	var drop := world_meters / n * sqrt(2.0) * SUN_SLOPE / BAKED_SCALE
	if _shade.is_empty():
		_shade.resize(n * n)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var i := y * n + x
			_shade[i] = maxf(_raw[i], _shade[i - n - 1] - drop) if x > 0 and y > 0 else _raw[i]
	# Follow each shadow out of the area until it ends where it did before.
	var far := area.end
	for k in area.size.x + area.size.y - 1:
		var p := Vector2i(area.position.x + k, area.end.y - 1) if k < area.size.x else Vector2i(area.end.x - 1, area.position.y + k - area.size.x)
		p += Vector2i.ONE
		while p.x < n and p.y < n:
			var i := p.y * n + p.x
			var edge := maxf(_raw[i], _shade[i - n - 1] - drop)
			if edge == _shade[i]:
				break
			_shade[i] = edge
			p += Vector2i.ONE
			far = far.max(p)
	return Rect2i(area.position, far - area.position).grow(maxi(2, n / 256))


func _bake_light(area: Rect2i) -> void:
	var n := size
	var ground := _raw
	var shade := _shade
	var cell := world_meters / n
	var reach := maxi(2, n / 256)
	if light == null:
		light = Image.create_empty(n, n, true, Image.FORMAT_RGBAH)
	var texels: PackedFloat32Array = _rows(area, func(y0: int, y1: int) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		out.resize((y1 - y0) * area.size.x * 4)
		var o := 0
		for y in range(y0, y1):
			var up := maxi(y - 1, 0) * n
			var down := mini(y + 1, n - 1) * n
			var far_up := maxi(y - reach, 0) * n
			var far_down := mini(y + reach, n - 1) * n
			for x in range(area.position.x, area.end.x):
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
		return out)
	var part := Image.create_from_data(area.size.x, area.size.y, false, Image.FORMAT_RGBAF, texels.to_byte_array())
	part.convert(Image.FORMAT_RGBAH)
	light.blit_rect(part, Rect2i(Vector2i.ZERO, area.size), area.position)
	light.generate_mipmaps()


func _palette(w: WGWorld) -> PackedByteArray:
	var palette := PackedByteArray()
	for b in w.biomes:
		var c := Color(str(b.color))
		palette.append_array([c.r8, c.g8, c.b8])
	return palette


func _bake_color(w: WGWorld, area: Rect2i) -> void:
	var n := size
	var palette := _palette(w)
	var biome: PackedByteArray = w.biome if layer < 0 else w.underground[layer].biome
	var open: PackedByteArray = w.underground[layer].open if layer >= 0 else PackedByteArray()
	var cave := layer >= 0
	var ice := w.ice
	var icy := not cave and not ice.is_empty()
	if color == null:
		color = Image.create_empty(n, n, true, Image.FORMAT_RGBA8)
	var bytes: PackedByteArray = _rows(area, func(y0: int, y1: int) -> PackedByteArray:
		var out := PackedByteArray()
		out.resize((y1 - y0) * area.size.x * 4)
		var o := 0
		for y in range(y0, y1):
			for i in range(y * n + area.position.x, y * n + area.end.x):
				var p := biome[i] * 3
				out[o] = palette[p]
				out[o + 1] = palette[p + 1]
				out[o + 2] = palette[p + 2]
				out[o + 3] = 0 if (cave and open[i] == 0) or (icy and ice[i]) else 255
				o += 4
		return out)
	_put_image(color, bytes, area)
	color.generate_mipmaps()


## The tiles of the finest level that touch an area.
func _tiles(area: Rect2i) -> Rect2i:
	var tile := size / TILES
	var from := (area.position - Vector2i.ONE).max(Vector2i.ZERO) / tile
	return Rect2i(from, (area.end.min(Vector2i.ONE * (size - 1)) / tile).min(Vector2i.ONE * (TILES - 1)) - from + Vector2i.ONE)


func _measure(area: Rect2i) -> void:
	if bounds.is_empty():
		var n := TILES
		while n > 0:
			var level := PackedVector2Array()
			level.resize(n * n)
			bounds.append(level)
			var level_wet := PackedByteArray()
			level_wet.resize(n * n)
			wet.append(level_wet)
			n /= 2
	var tile := size / TILES
	var tiles := _tiles(area)
	for ty in range(tiles.position.y, tiles.end.y):
		for tx in range(tiles.position.x, tiles.end.x):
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
			bounds[0][ty * TILES + tx] = Vector2(low, high)
			wet[0][ty * TILES + tx] = any
	_measure_up(tiles)


## Widens the tiles under a brush without looking at every cell again.
func _stretch_bounds(area: Rect2i, low: float, high: float) -> void:
	var tiles := _tiles(area)
	for ty in range(tiles.position.y, tiles.end.y):
		for tx in range(tiles.position.x, tiles.end.x):
			var i := ty * TILES + tx
			bounds[0][i] = Vector2(minf(bounds[0][i].x, low), maxf(bounds[0][i].y, high))
			wet[0][i] = 1
	_measure_up(tiles)


func _measure_up(tiles: Rect2i) -> void:
	var from := tiles.position
	var to := tiles.end - Vector2i.ONE
	for level in range(1, bounds.size()):
		var n := TILES >> (level - 1)
		from /= 2
		to /= 2
		for y in range(from.y, to.y + 1):
			for x in range(from.x, to.x + 1):
				var i := y * 2 * n + x * 2
				var b := bounds[level - 1]
				var q := wet[level - 1]
				wet[level][y * n / 2 + x] = q[i] | q[i + 1] | q[i + n] | q[i + n + 1]
				bounds[level][y * n / 2 + x] = Vector2(
					minf(minf(b[i].x, b[i + 1].x), minf(b[i + n].x, b[i + n + 1].x)),
					maxf(maxf(b[i].y, b[i + 1].y), maxf(b[i + n].y, b[i + n + 1].y)))
