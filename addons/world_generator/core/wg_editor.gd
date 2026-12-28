@tool
class_name WGEditor
extends RefCounted
## Edits a world by hand. base stays as it was generated, edits holds the changes, and world is the
## two put together, with water, cliffs, routes, resources and fairness worked out again.
##
## In a tool, call stamp() while the brush moves and finish() when it lifts, then rebuild() on a
## thread and accept() its result. A game that changes terrain during a match can do the same.

enum Tool { RAISE, LOWER, SMOOTH, FLATTEN, PAINT, DIG, FILL, ERASE }

## Free rock kept between a floor and the cave below it, and the least headroom in a cave.
const ROOF := WGGenerator.ROOF
const HEADROOM := 12.0
## Ground this far below a lake's level is flooded. Cave pools fill to the brim.
const SOAK := 0.5
const UNDO_STEPS := 100
## The sea only freezes where it is shallower than this.
const ICE_DEPTH := 45.0
## Water this shallow can be waded.
const WADE := 1.6
const PARTS: PackedStringArray = ["rise", "paint", "rock"]

var base: WGWorld
var world: WGWorld
var edits: WGEdits
## Cards of the world deck at work, on top of the edits. See WGDeck.
var plays: Array[Dictionary] = []

var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _stroke := {}
## Edits and cards together. Null until the first card is played.
var _mix: WGEdits
## Lakes and cave pools by layer: { label, lakes: [{ cells, level, owned, area }], owner }.
var _basins := {}
## Coarse maps of the nearest biome of each zone, by layer and zone.
var _nearest := {}


func _init(generated: WGWorld, hand_edits: WGEdits = null) -> void:
	base = generated
	world = generated.copy()
	edits = hand_edits.resized(generated.size) if hand_edits else WGEdits.new(generated.size)


# --- Brush ---------------------------------------------------------------------------------

## The ground of a layer as edited, before any rebuild. Rock keeps its hidden floor.
func ground(layer: int, i: int) -> float:
	var made: float = base.height[i] if layer < 0 else base.underground[layer].floor[i]
	var rise := 0.0
	if edits.layers.has(layer):
		rise = edits.layers[layer].rise[i]
	if _mix and _mix.layers.has(layer):
		rise += _mix.layers[layer].shift[i]
	return _limit(layer, made + rise) if rise != 0.0 else made


func is_open(layer: int, i: int) -> bool:
	if layer < 0:
		return true
	var rock: int = edits.layers[layer].rock[i] if edits.layers.has(layer) else 0
	return rock == 1 or (rock == 0 and base.underground[layer].open[i] == 1)


func _limit(layer: int, h: float) -> float:
	return clampf(h, -base.config.max_sea_depth_m, base.config.max_height_m) if layer < 0 else h


func begin(layer: int, tool: Tool, at: Vector2) -> void:
	var part := edits.layer(layer)
	_stroke = {"layer": layer, "tool": tool, "area": Rect2i(), "level": 0.0}
	for key in PARTS:
		_stroke[key] = part[key].duplicate()
	var c := Vector2i(at).clampi(0, base.size - 1)
	_stroke.level = ground(layer, c.y * base.size + c.x)


## Presses the brush once. at and radius are in cells, amount is 0 to 1 per press for most tools
## and metres for raising and lowering. Returns the cells that may have changed.
func stamp(at: Vector2, radius: float, amount: float, biome_id := "") -> Rect2i:
	var n := base.size
	var layer: int = _stroke.layer
	var tool: Tool = _stroke.tool
	radius = maxf(radius, 0.75)
	# Caves keep a solid rim around the map.
	var rim := 0 if layer < 0 else 2
	var area := Rect2i(Vector2i((at - Vector2.ONE * radius).floor()), Vector2i.ONE * (ceili(radius * 2.0) + 2)) \
			.intersection(Rect2i(rim, rim, n - rim * 2, n - rim * 2))
	if not area.has_area():
		return Rect2i()
	var part := edits.layer(layer)
	var rise: PackedFloat32Array = part.rise
	var paint: PackedByteArray = part.paint
	var rock: PackedByteArray = part.rock
	var made: PackedFloat32Array = base.height if layer < 0 else base.underground[layer].floor
	var shifted := _mix != null and _mix.layers.has(layer)
	var shift: PackedFloat32Array = _mix.layers[layer].shift if shifted else PackedFloat32Array()
	var below: PackedFloat32Array = world.underground[layer + 1].floor if layer + 1 < world.underground.size() else PackedFloat32Array()
	var roof: PackedFloat32Array = world.underground[layer].ceiling if layer >= 0 else PackedFloat32Array()
	var low_end := -base.config.max_sea_depth_m if layer < 0 else -INF
	var high_end := base.config.max_height_m
	var level: float = _stroke.level
	var color := edits.brush_for(biome_id) if tool == Tool.PAINT else 0
	var zone := _zone_of_id(biome_id) if tool == Tool.PAINT else ""
	# Smoothing looks further out with a larger brush.
	var step := maxi(1, int(radius / 7.0))
	var old := _heights_around(layer, area.grow(step)) if tool == Tool.SMOOTH else PackedFloat32Array()
	var wide := area.size.x + step * 2
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var i := y * n + x
			var far := Vector2(x + 0.5, y + 0.5).distance_to(at) / radius
			if far >= 1.0:
				continue
			var soft := (1.0 - far * far) * (1.0 - far * far)
			match tool:
				Tool.PAINT:
					# A slightly ragged edge looks painted, not stamped.
					if far < 0.84 + 0.16 * WGHash.unit(3, x >> 1, y >> 1) and _paint_fits(layer, i, zone):
						paint[i] = color
					continue
				Tool.DIG, Tool.FILL:
					if layer >= 0 and far < 0.86 + 0.14 * WGHash.unit(3, x, y):
						var want := 1 if tool == Tool.DIG else 0
						rock[i] = 0 if base.underground[layer].open[i] == want else (1 if tool == Tool.DIG else 2)
					continue
				Tool.ERASE:
					rise[i] = move_toward(rise[i] * (1.0 - soft * amount), 0.0, soft * amount * 2.0)
					if far < 0.9:
						paint[i] = 0
						rock[i] = 0
					continue
			if layer >= 0 and not (rock[i] == 1 or (rock[i] == 0 and base.underground[layer].open[i] == 1)):
				continue
			var from := made[i] + (shift[i] if shifted else 0.0)
			var h := clampf(from + rise[i], low_end, high_end) if rise[i] != 0.0 else from
			var to := h
			match tool:
				Tool.RAISE:
					to = h + soft * amount
				Tool.LOWER:
					to = h - soft * amount
				Tool.FLATTEN:
					to = lerpf(h, level, minf(soft * 1.6, 1.0) * amount)
				Tool.SMOOTH:
					# Smoothing would silt up rivers, so they stay.
					if layer < 0 and base.water[i] >= WGWorld.Water.RIVER:
						continue
					var o := (y - area.position.y + step) * wide + x - area.position.x + step
					var around := (old[o - step] + old[o + step] + old[o - step * wide] + old[o + step * wide]) * 0.17 \
							+ (old[o - step * wide - step] + old[o - step * wide + step] + old[o + step * wide - step] + old[o + step * wide + step]) * 0.08
					to = lerpf(h, around, soft * amount)
			var low := low_end
			if not below.is_empty():
				low = maxf(low, below[i] + HEADROOM + ROOF)
			elif layer >= 0:
				low = from - 100.0
			var high := high_end if layer < 0 else roof[i] - HEADROOM
			to = clampf(to, minf(low, from), maxf(high, from))
			rise[i] = to - from if absf(to - from) > 0.005 else 0.0
	_stroke.area = area if not _stroke.area.has_area() else _stroke.area.merge(area)
	return area


func stroke_area() -> Rect2i:
	return _stroke.get("area", Rect2i())


## Lifts the brush and remembers the stroke for undo. Returns the changed area.
func finish() -> Rect2i:
	if _stroke.is_empty():
		return Rect2i()
	var area: Rect2i = _stroke.area
	var step := {"layer": _stroke.layer, "area": area, "before": _cut(_stroke, area), "after": _cut(edits.layer(_stroke.layer), area)}
	_stroke = {}
	if not area.has_area() or step.before == step.after:
		return Rect2i()
	_undo.append(step)
	if _undo.size() > UNDO_STEPS:
		_undo.pop_front()
	_redo.clear()
	return area


## Takes every edit off a layer. Can be undone.
func clear_layer(layer: int) -> Rect2i:
	var area := edits.used_area(layer)
	if not area.has_area():
		return area
	begin(layer, Tool.ERASE, area.position)
	_stroke.area = area
	var part := edits.layer(layer)
	for key in PARTS:
		part[key].fill(0)
	return finish()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


## Both return { layer, area }, or nothing if there is no step left.
func undo() -> Dictionary:
	return _swap(_undo, _redo, "before")


func redo() -> Dictionary:
	return _swap(_redo, _undo, "after")


func _swap(from: Array[Dictionary], to: Array[Dictionary], side: String) -> Dictionary:
	if from.is_empty() or not _stroke.is_empty():
		return {}
	var step: Dictionary = from.pop_back()
	to.append(step)
	var part := edits.layer(step.layer)
	var area: Rect2i = step.area
	for key in PARTS:
		var rows: Variant = step[side][key]
		var o := 0
		for y in range(area.position.y, area.end.y):
			for i in range(y * base.size + area.position.x, y * base.size + area.end.x):
				part[key][i] = rows[o]
				o += 1
	return {"layer": step.layer, "area": area}


func _cut(part: Dictionary, area: Rect2i) -> Dictionary:
	var out := {}
	for key in PARTS:
		var rows: Variant = part[key].slice(0, 0)
		for y in range(area.position.y, area.end.y):
			rows.append_array(part[key].slice(y * base.size + area.position.x, y * base.size + area.end.x))
		out[key] = rows
	return out


func _heights_around(layer: int, area: Rect2i) -> PackedFloat32Array:
	var n := base.size
	var out := PackedFloat32Array()
	var last := area.size.x
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var i := clampi(y, 0, n - 1) * n + clampi(x, 0, n - 1)
			out.append(ground(layer, i))
	if layer >= 0:
		# Hidden floor below rock says nothing about the cave beside it.
		var k := 0
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				if k % last > 0 and not is_open(layer, clampi(y, 0, n - 1) * n + clampi(x, 0, n - 1)):
					out[k] = out[k - 1]
				k += 1
	return out


func _zone_of_id(id: String) -> String:
	for b in base.biomes:
		if b.id == id:
			return b.zone
	return ""


## Sea biomes only stick to the seafloor and land biomes only to land, so coasts stay clean.
func _paint_fits(layer: int, i: int, zone: String) -> bool:
	if layer < 0:
		return (zone in ["ocean", "deep_ocean"]) == (ground(layer, i) < 0.0) and not zone in ["underground", "flooded_cave", ""]
	return is_open(layer, i) and zone == ("flooded_cave" if world.underground[layer].flooded[i] else "underground")


# --- Rebuilding ----------------------------------------------------------------------------

## Puts all edits and cards onto the world at once, for example after generating it again.
func apply_all() -> void:
	var areas := {}
	for layer: int in range(-1, base.underground.size()):
		var area := edits.used_area(layer)
		for p in plays:
			if p.layer == layer:
				var reached := WGEffects.area_of(p, base.config.world_meters, base.size)
				area = area.merge(reached) if area.has_area() else reached
		if area.has_area():
			areas[layer] = area
	if not areas.is_empty():
		accept(rebuild_all(edits, areas, plays))
		world = survey(world).world


func accept(result: Dictionary) -> void:
	world = result.world
	if result.has("mix"):
		_mix = result.mix


## Works out an area of a layer again from base and edits. Does not touch world, so it can run on a
## thread with a copy of the edits. Returns { world, areas, mix }, with the changed area of each layer.
func rebuild(with: WGEdits, layer: int, area: Rect2i) -> Dictionary:
	return rebuild_all(with, {layer: area}, plays)


## The same for several layers, given as { layer: area }, and with a list of cards at work. Give an
## earlier result as from to go on from there, before that result is accepted.
func rebuild_all(with: WGEdits, wanted: Dictionary, cards: Array[Dictionary], from := {}) -> Dictionary:
	var before: WGWorld = from.get("world", world)
	var old_mix: WGEdits = from.mix if from.has("mix") else _mix
	var w := before.copy()
	var all := Rect2i(0, 0, base.size, base.size)
	var mix: WGEdits = null
	if old_mix or not cards.is_empty():
		mix = old_mix.copy() if old_mix else _first_mix(with)
	var sum := mix if mix else with
	if not cards.any(func(p): return p.effects.any(func(e): return e.do == "freeze")):
		w.ice = PackedByteArray()
	var areas := {}
	for top in range(-1, w.underground.size()):
		if not wanted.has(top):
			continue
		var area: Rect2i = wanted[top].intersection(all)
		for l in range(top, w.underground.size()):
			# High water spreads from its source, so a flood is always worked out as a whole.
			area = _whole_floods(cards, l, area)
			if mix:
				_blend(mix, with, cards, l, area)
			var moved := _shape(w, sum, l, area)
			if l > top and not moved:
				continue
			var dirty := area
			var filled := _fill_water(w, before, sum, l, area)
			if filled.has_area():
				dirty = dirty.merge(filled)
			_color(w, sum, l, dirty)
			if l < 0:
				_freeze(w, sum, dirty)
				WGGenerator.find_cliffs(w, dirty.grow(1 + WGGenerator.ford_reach(w.size)).intersection(all))
			dirty = dirty.grow(1).intersection(all)
			areas[l] = areas[l].merge(dirty) if areas.has(l) else dirty
		before = w.copy()
	return {"world": w, "areas": areas, "mix": mix}


func _first_mix(with: WGEdits) -> WGEdits:
	var mix := WGEdits.new(base.size)
	mix.mixed = true
	mix.names = with.names.duplicate()
	for l: int in with.layers:
		mix.layer(l).merge(with.copy().layers[l], true)
	return mix


## Puts the hand edits of an area into the mix, and the cards on top.
func _blend(mix: WGEdits, with: WGEdits, cards: Array[Dictionary], layer: int, area: Rect2i) -> void:
	var here := cards.filter(func(p): return p.layer == layer)
	if here.is_empty() and not mix.layers.has(layer) and not with.layers.has(layer):
		return
	var n := base.size
	var part := mix.layer(layer)
	var hand: Dictionary = with.layers.get(layer, {})
	var edited := not hand.is_empty()
	var colors := PackedByteArray([0])
	for id in with.names:
		colors.append(mix.brush_for(id))
	for y in range(area.position.y, area.end.y):
		for i in range(y * n + area.position.x, y * n + area.end.x):
			part.rise[i] = hand.rise[i] if edited else 0.0
			part.paint[i] = colors[hand.paint[i]] if edited else 0
			part.rock[i] = hand.rock[i] if edited else 0
			part.shift[i] = 0.0
			part.water[i] = 0.0
			part.ice[i] = 0
	for p: Dictionary in here:
		WGEffects.apply(p, base, mix, area)


func _whole_floods(cards: Array[Dictionary], layer: int, area: Rect2i) -> Rect2i:
	var grew := true
	while grew:
		grew = false
		for p in cards:
			if p.layer == layer and WGEffects.moves_water(p):
				var flood := WGEffects.area_of(p, base.config.world_meters, base.size)
				if flood.intersects(area) and not area.encloses(flood):
					area = area.merge(flood)
					grew = true
	return area


## Still and running water freezes over, and so does the shallow sea.
func _freeze(w: WGWorld, with: WGEdits, area: Rect2i) -> void:
	var part: Dictionary = with.layers.get(-1, {})
	if not part.has("ice") or not part.ice.has(1):
		return
	var n := base.size
	if w.ice.is_empty():
		w.ice.resize(n * n)
	for y in range(area.position.y, area.end.y):
		for i in range(y * n + area.position.x, y * n + area.end.x):
			w.ice[i] = int(part.ice[i] and w.water[i] != WGWorld.Water.NONE and (w.water[i] != WGWorld.Water.OCEAN or w.height[i] > -ICE_DEPTH))


## Resources, routes and fairness for the world as it is now, which takes longer than a rebuild.
## Returns { world, warnings }.
func survey(from: WGWorld) -> Dictionary:
	var w := from.copy()
	var warnings := WGGenerator.for_world(base).survey(w, base)
	return {"world": w, "warnings": warnings}


## Heights, open rock and roofs. Returns whether any floor or wall moved.
func _shape(w: WGWorld, with: WGEdits, layer: int, area: Rect2i) -> bool:
	var n := base.size
	var part: Dictionary = with.layers.get(layer, {})
	var rise: PackedFloat32Array = part.get("rise", PackedFloat32Array())
	var edited := not part.is_empty()
	var moved := false
	if layer < 0:
		var top := base.config.max_height_m
		var deep := base.config.max_sea_depth_m
		for y in range(area.position.y, area.end.y):
			for i in range(y * n + area.position.x, y * n + area.end.x):
				var h := base.height[i]
				if edited and rise[i] != 0.0:
					h = clampf(h + rise[i], -deep, top)
				if h != w.height[i]:
					w.height[i] = h
					moved = true
		return moved
	var rock: PackedByteArray = part.get("rock", PackedByteArray())
	var made := base.underground[layer]
	var cave := w.underground[layer]
	var above: PackedFloat32Array = w.height if layer == 0 else w.underground[layer - 1].floor
	var above_made: PackedFloat32Array = base.height if layer == 0 else base.underground[layer - 1].floor
	for y in range(area.position.y, area.end.y):
		for i in range(y * n + area.position.x, y * n + area.end.x):
			var roof: float = made.ceiling[i]
			if above[i] != above_made[i]:
				roof = minf(roof, above[i] - ROOF)
			var f: float = made.floor[i]
			if edited and rise[i] != 0.0:
				f += rise[i]
			f = minf(f, maxf(roof - HEADROOM, made.floor[i] if roof == made.ceiling[i] else -INF))
			var open: int = made.open[i]
			if edited and rock[i]:
				open = 1 if rock[i] == 1 else 0
			if f != cave.floor[i] or open != cave.open[i]:
				moved = true
			cave.ceiling[i] = roof
			cave.floor[i] = f
			cave.open[i] = open
	return moved


## What a cell holds before lakes and pools are filled: [kind, level].
func _dry_state(w: WGWorld, layer: int, i: int, change := 0.0) -> Vector2:
	if layer >= 0:
		return Vector2.ZERO
	var kind: int = base.water[i]
	var h := w.height[i]
	if h == base.height[i] and kind != WGWorld.Water.LAKE and change == 0.0:
		return Vector2(kind, base.water_level[i])
	if kind >= WGWorld.Water.RIVER:
		# A river sinks with its bed. Raising the bed out of the water dries it up.
		var level := base.water_level[i] + minf(h - base.height[i], 0.0) + change
		if h < level - 0.01 and level > 0.0:
			if change != 0.0:
				kind = WGWorld.Water.FORD if level - h < WADE else WGWorld.Water.RIVER
			return Vector2(kind, level)
	return Vector2(WGWorld.Water.OCEAN, maxf(change, 0.0)) if h < 0.0 else Vector2.ZERO


## Fills the sea, rivers, lakes and pools again wherever the area touches them. Lakes spread into
## ground dug below their level, and run down if it leads out. Returns the area whose water changed.
func _fill_water(w: WGWorld, before: WGWorld, with: WGEdits, layer: int, area: Rect2i) -> Rect2i:
	var n := base.size
	var kind: PackedByteArray = w.water if layer < 0 else w.underground[layer].flooded
	var level: PackedFloat32Array = w.water_level if layer < 0 else w.underground[layer].water_level
	var old_kind: PackedByteArray = before.water if layer < 0 else before.underground[layer].flooded
	var old_level: PackedFloat32Array = before.water_level if layer < 0 else before.underground[layer].water_level
	var change: PackedFloat32Array = with.layers.get(layer, {}).get("water", PackedFloat32Array())
	var changes := not change.is_empty()
	var basins := _basins_of(layer)
	var touched: Array[int] = []
	for id in basins.lakes.size():
		if basins.lakes[id].area.grow(2).intersects(area):
			touched.append(id)
	for y in range(area.position.y, area.end.y):
		for i in range(y * n + area.position.x, y * n + area.end.x):
			var s := _dry_state(w, layer, i, change[i] if changes else 0.0)
			kind[i] = int(s.x)
			level[i] = s.y
	var check := PackedInt32Array()
	for id in touched:
		var lake: Dictionary = basins.lakes[id]
		for i: int in lake.owned:
			var s := _dry_state(w, layer, i, change[i] if changes else 0.0)
			kind[i] = int(s.x)
			level[i] = s.y
			basins.owner[i] = -1
		check.append_array(lake.owned)
	for id in touched:
		_fill_basin(w, with, layer, basins, id, kind, level)
		check.append_array(basins.lakes[id].owned)
	if changes:
		_spread_flood(w, change, layer, area, kind, level)
	var low := Vector2i(n, n)
	var high := Vector2i(-1, -1)
	for i in check:
		if kind[i] != old_kind[i] or level[i] != old_level[i]:
			var p := Vector2i(i % n, i / n)
			low = low.min(p)
			high = high.max(p)
	return Rect2i(low, high - low + Vector2i.ONE) if high.x >= 0 else Rect2i()


func _fill_basin(w: WGWorld, with: WGEdits, layer: int, basins: Dictionary, id: int, kind: PackedByteArray, level: PackedFloat32Array) -> void:
	var n := base.size
	var lake: Dictionary = basins.lakes[id]
	var label: PackedInt32Array = basins.label
	var change: PackedFloat32Array = with.layers.get(layer, {}).get("water", PackedFloat32Array())
	var moved := 0.0
	if not change.is_empty():
		var step := maxi(1, lake.cells.size() / 64)
		for k in range(0, lake.cells.size(), step):
			moved += change[lake.cells[k]]
		moved /= ceili(float(lake.cells.size()) / step)
	var full: float = lake.level + moved
	var soak := SOAK if layer < 0 else 0.0
	var as_made: PackedFloat32Array = base.water_level if layer < 0 else base.underground[layer].water_level
	var bed: PackedFloat32Array = w.height if layer < 0 else w.underground[layer].floor
	var open: PackedByteArray = w.underground[layer].open if layer >= 0 else PackedByteArray()
	var part: Dictionary = with.layers.get(layer, {})
	var edited := not part.is_empty()
	var rise: PackedFloat32Array = part.get("rise", PackedFloat32Array())
	var rock: PackedByteArray = part.get("rock", PackedByteArray())
	var inside := PackedInt32Array()
	var seen := PackedByteArray()
	seen.resize(n * n)
	for c: int in lake.cells:
		if bed[c] < full - soak and (layer < 0 or open[c]):
			inside.append(c)
			seen[c] = 1
	# Places where the water would run out of the edited ground, as (cell, height of the way out).
	var ways_out := PackedInt32Array()
	var way_height := PackedFloat32Array()
	var at := 0
	while edited and at < inside.size():
		var c := inside[at]
		at += 1
		var x := c % n
		var own := label[c] == id
		for d in 4:
			if (d == 0 and x == 0) or (d == 1 and x == n - 1) or (d == 2 and c < n) or (d == 3 and c >= n * n - n):
				continue
			var j: int = c + [-1, 1, -n, n][d]
			if seen[j] or label[j] == id or (layer >= 0 and open[j] == 0):
				continue
			var changed := rise[j] != 0.0 or rock[j] != 0
			if own and not changed:
				# The shore as it was generated holds.
				continue
			var surface := level[j] if kind[j] else bed[j]
			if surface >= full - soak:
				continue
			if changed and kind[j] == 0:
				seen[j] = 1
				inside.append(j)
			else:
				ways_out.append(c)
				way_height.append(maxf(bed[c], surface))
	var held := PackedFloat32Array()
	if not ways_out.is_empty():
		held = _spill(inside, ways_out, way_height, bed, full)
	var owned := PackedInt32Array()
	var low := Vector2i(n, n)
	var high := Vector2i(-1, -1)
	var mark := WGWorld.Water.LAKE if layer < 0 else 1
	for k in inside.size():
		var c := inside[k]
		var p := Vector2i(c % n, c / n)
		low = low.min(p)
		high = high.max(p)
		var here := minf(full, held[k]) if not held.is_empty() else full
		if layer < 0 and here <= 0.001:
			# Drained down to the sea, which has already filled what lies below it.
			continue
		if bed[c] < here - soak:
			kind[c] = mark
			level[c] = as_made[c] if here == full and label[c] == id and moved == 0.0 else here
			basins.owner[c] = id
			owned.append(c)
	lake.owned = owned
	lake.area = lake.home if high.x < 0 else lake.home.merge(Rect2i(low, high - low + Vector2i.ONE))


## High water leaves its bed and covers the ground beside it that is not much higher or lower.
func _spread_flood(w: WGWorld, change: PackedFloat32Array, layer: int, area: Rect2i, kind: PackedByteArray, level: PackedFloat32Array) -> void:
	var n := base.size
	var bed: PackedFloat32Array = w.height if layer < 0 else w.underground[layer].floor
	var open: PackedByteArray = w.underground[layer].open if layer >= 0 else PackedByteArray()
	var queue := PackedInt32Array()
	# The level each cell's water had before it rose.
	var calm := PackedFloat32Array()
	for y in range(area.position.y, area.end.y):
		for i in range(y * n + area.position.x, y * n + area.end.x):
			if kind[i] and change[i] > SOAK:
				queue.append(i)
				calm.append(level[i] - change[i])
	var mark := WGWorld.Water.LAKE if layer < 0 else 1
	var at := 0
	while at < queue.size():
		var c := queue[at]
		var still := calm[at]
		at += 1
		var x := c % n
		for d in 4:
			if (d == 0 and x == 0) or (d == 1 and x == n - 1) or (d == 2 and c < n) or (d == 3 and c >= n * n - n):
				continue
			var j: int = c + [-1, 1, -n, n][d]
			if kind[j] or change[j] <= SOAK or bed[j] < still - change[j] * 0.25 or (layer >= 0 and open[j] == 0):
				continue
			var top := minf(still, bed[j]) + change[j]
			if top - bed[j] > SOAK:
				kind[j] = mark
				level[j] = top
				queue.append(j)
				calm.append(still)
	# Where the ground drops away the water pours off, so its surface slopes down to the edge.
	var steep := 0.12 * base.cell_meters()
	var limit := {}
	var falling := PackedInt32Array()
	for k in queue.size():
		var c := queue[k]
		var x := c % n
		if x == 0 or x == n - 1 or c < n or c >= n * n - n:
			continue
		for j: int in [c - 1, c + 1, c - n, c + n]:
			if kind[j] == 0 and (layer < 0 or open[j]) and bed[j] < level[c] - SOAK:
				limit[c] = minf(limit.get(c, INF), maxf(bed[j], bed[c]) + SOAK * 1.5)
		if limit.has(c):
			falling.append(c)
	at = 0
	while at < falling.size():
		var c := falling[at]
		at += 1
		var x := c % n
		var next: float = limit[c] + steep
		if x == 0 or x == n - 1 or c < n or c >= n * n - n:
			continue
		for j: int in [c - 1, c + 1, c - n, c + n]:
			if kind[j] and change[j] > SOAK and next < level[j] and next < limit.get(j, INF) - 0.01:
				limit[j] = next
				falling.append(j)
	for k in queue.size():
		var c := queue[k]
		if limit.has(c):
			level[c] = clampf(limit[c], maxf(calm[k], bed[c] + SOAK), maxf(level[c], bed[c] + SOAK))


## The height at which water stands in each cell once it can run out: the lowest ridge between the
## cell and a way out.
func _spill(inside: PackedInt32Array, ways_out: PackedInt32Array, way_height: PackedFloat32Array, bed: PackedFloat32Array, full: float) -> PackedFloat32Array:
	const STEPS := 1024
	var n := base.size
	var place := {}
	var lowest := full
	for k in inside.size():
		place[inside[k]] = k
		lowest = minf(lowest, bed[inside[k]])
	for h in way_height:
		lowest = minf(lowest, h)
	var fine := STEPS / maxf(full - lowest, 0.01)
	var held := PackedFloat32Array()
	held.resize(inside.size())
	held.fill(full)
	var done := PackedByteArray()
	done.resize(inside.size())
	var buckets: Array[PackedInt32Array] = []
	buckets.resize(STEPS + 1)
	for k in ways_out.size():
		var c: int = place[ways_out[k]]
		if way_height[k] < held[c]:
			held[c] = way_height[k]
			buckets[clampi(int((held[c] - lowest) * fine), 0, STEPS)].append(c)
	for b in buckets.size():
		var at := 0
		while at < buckets[b].size():
			var k := buckets[b][at]
			at += 1
			if done[k]:
				continue
			done[k] = 1
			var c := inside[k]
			for j: int in [c - 1, c + 1, c - n, c + n]:
				var m: int = place.get(j, -1)
				if m < 0 or done[m]:
					continue
				var h := maxf(bed[j], held[k])
				if h < held[m]:
					held[m] = h
					buckets[clampi(int((h - lowest) * fine), b, STEPS)].append(m)
	return held


func _basins_of(layer: int) -> Dictionary:
	if _basins.has(layer):
		return _basins[layer]
	var n := base.size
	var kind: PackedByteArray = base.water if layer < 0 else base.underground[layer].flooded
	var level: PackedFloat32Array = base.water_level if layer < 0 else base.underground[layer].water_level
	var mark := WGWorld.Water.LAKE if layer < 0 else 1
	var label := PackedInt32Array()
	label.resize(n * n)
	label.fill(-1)
	var lakes: Array[Dictionary] = []
	var from := kind.find(mark)
	while from >= 0:
		if label[from] < 0:
			var id := lakes.size()
			var cells := PackedInt32Array([from])
			label[from] = id
			var low := Vector2i(n, n)
			var high := Vector2i.ZERO
			var at := 0
			while at < cells.size():
				var c := cells[at]
				at += 1
				var p := Vector2i(c % n, c / n)
				low = low.min(p)
				high = high.max(p)
				for d in 4:
					if (d == 0 and p.x == 0) or (d == 1 and p.x == n - 1) or (d == 2 and p.y == 0) or (d == 3 and p.y == n - 1):
						continue
					var j: int = c + [-1, 1, -n, n][d]
					if label[j] < 0 and kind[j] == mark and absf(level[j] - level[c]) < 0.001:
						label[j] = id
						cells.append(j)
			var home := Rect2i(low, high - low + Vector2i.ONE)
			lakes.append({"cells": cells, "level": level[from], "owned": cells.duplicate(), "area": home, "home": home})
		from = kind.find(mark, from + 1)
	_basins[layer] = {"label": label, "lakes": lakes, "owner": label.duplicate()}
	return _basins[layer]


## Biomes: painted ones first, then the generated ones, then whatever grows nearby where the ground
## has become something else, such as a new island.
func _color(w: WGWorld, with: WGEdits, layer: int, area: Rect2i) -> void:
	var n := base.size
	var part: Dictionary = with.layers.get(layer, {})
	var paint: PackedByteArray = part.get("paint", PackedByteArray())
	var painted := not part.is_empty()
	var known := {}
	for b in base.biomes.size():
		known[base.biomes[b].id] = b
	# By paint value: the biome, and whether it belongs under water.
	var colors := PackedInt32Array([-1])
	var wet_color := PackedByteArray([0])
	for id in with.names:
		colors.append(known.get(id, -1))
		var zone := _zone_of_id(id)
		wet_color.append(1 if zone in ["ocean", "deep_ocean", "flooded_cave"] else 0)
	var made: PackedByteArray = base.biome if layer < 0 else base.underground[layer].biome
	var out: PackedByteArray = w.biome if layer < 0 else w.underground[layer].biome
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var i := y * n + x
			var wet: bool = w.height[i] < 0.0 if layer < 0 else w.underground[layer].flooded[i] == 1
			var color := paint[i] if painted else 0
			if color and colors[color] >= 0 and wet_color[color] == int(wet):
				out[i] = colors[color]
				continue
			var zone := ""
			if layer < 0:
				zone = _zone_at(w.height[i])
				if w.height[i] == base.height[i] or zone == _zone_at(base.height[i]):
					zone = ""
			elif wet != (base.underground[layer].flooded[i] == 1):
				zone = "flooded_cave" if wet else "underground"
			out[i] = made[i] if zone == "" else _nearby(layer, zone, x, y, made[i])


func _zone_at(h: float) -> String:
	if h < -base.config.max_sea_depth_m * WGGenerator.DEEP_SEA:
		return "deep_ocean"
	if h < 0.0:
		return "ocean"
	if h < base.config.max_height_m * WGGenerator.BEACH:
		return "coast"
	return "mountain" if h > base.config.max_height_m * WGGenerator.PEAK else "land"


## The closest generated biome of a zone, from a coarse map made the first time it is needed.
func _nearby(layer: int, zone: String, x: int, y: int, fallback: int) -> int:
	const ACROSS := 128
	var key := "%d %s" % [layer, zone]
	var n := base.size
	var k := n / ACROSS
	if not _nearest.has(key):
		var made: PackedByteArray = base.biome if layer < 0 else base.underground[layer].biome
		var fits := PackedByteArray()
		var any := -1
		for b in base.biomes.size():
			fits.append(1 if base.biomes[b].zone == zone else 0)
			if fits[b] and any < 0:
				any = b
		var map := PackedInt32Array()
		map.resize(ACROSS * ACROSS)
		map.fill(-1)
		var queue := PackedInt32Array()
		for c in ACROSS * ACROSS:
			var i := (c / ACROSS * k + k / 2) * n + c % ACROSS * k + k / 2
			if fits[made[i]] and (layer < 0 or base.underground[layer].open[i]):
				map[c] = made[i]
				queue.append(c)
		var at := 0
		while at < queue.size():
			var c := queue[at]
			at += 1
			for d: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				var p := Vector2i(c % ACROSS, c / ACROSS) + d
				if p.x >= 0 and p.y >= 0 and p.x < ACROSS and p.y < ACROSS and map[p.y * ACROSS + p.x] < 0:
					map[p.y * ACROSS + p.x] = map[c]
					queue.append(p.y * ACROSS + p.x)
		if queue.is_empty():
			map.fill(any)
		_nearest[key] = map
	# Shake the lookup a little, so borders between squares do not show.
	var shake := (Vector2(WGHash.unit(5, x >> 1, y >> 1), WGHash.unit(6, x >> 1, y >> 1)) - Vector2(0.5, 0.5)) * k
	var c := Vector2i(((Vector2(x, y) + shake) / k).floor()).clampi(0, ACROSS - 1)
	var found: int = _nearest[key][c.y * ACROSS + c.x]
	return found if found >= 0 else fallback
