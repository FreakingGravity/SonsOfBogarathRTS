@tool
class_name WGEffects
## What cards do to a world. Each effect is worked out from the card's place and seed alone, so
## nothing has to be stored, and taking a card away brings back the land below it.
##
## Effects: biome (a new biome spreads), turn (biomes become other ones), ground (shape of rift,
## volcano, crater, island or hill), pits (small shell holes), water (level up or down in metres)
## and freeze (still and running water becomes ice). size scales an effect against the card.

const KINDS: PackedStringArray = ["biome", "turn", "ground", "pits", "water", "freeze"]
const SHAPES: PackedStringArray = ["rift", "volcano", "crater", "island", "hill"]


## How far a card reaches right now, in metres.
static func reach(play: Dictionary) -> float:
	return play.radius * widest(play) * grown(play)


## Size of a card's largest effect against its radius.
static func widest(play: Dictionary) -> float:
	var most := 1.0
	for e in play.effects:
		most = maxf(most, float(e.get("size", 1.0)))
	return most


## The direction a rift runs in, or zero for cards without one.
static func rift_way(play: Dictionary) -> Vector2:
	return Vector2.from_angle(WGHash.unit(play.seed, 7) * TAU) if play.effects.any(func(e): return e.get("shape", "") == "rift") else Vector2.ZERO


static func grown(play: Dictionary) -> float:
	return lerpf(0.45, 1.0, minf(float(play.age) / play.grow, 1.0)) if play.grow > 0 else 1.0


static func area_of(play: Dictionary, world_meters: float, size: int) -> Rect2i:
	var r := reach(play) * 1.18 / world_meters * size + 2.0
	var at: Vector2 = play.at * size
	return Rect2i(Vector2i((at - Vector2.ONE * r).floor()), Vector2i.ONE * ceili(r * 2.0 + 1.0)).intersection(Rect2i(0, 0, size, size))


static func moves_water(play: Dictionary) -> bool:
	return play.effects.any(func(e): return e.do == "water")


## Adds one card to a layer of edits, inside an area. part has rise, shift, paint, water and ice.
static func apply(play: Dictionary, base: WGWorld, mix: WGEdits, area: Rect2i) -> void:
	var n := base.size
	area = area.intersection(area_of(play, base.config.world_meters, n))
	if not area.has_area():
		return
	var layer: int = play.layer
	var part := mix.layer(layer)
	var rise: PackedFloat32Array = part.rise
	var shift: PackedFloat32Array = part.shift
	var paint: PackedByteArray = part.paint
	var made: PackedFloat32Array = base.height if layer < 0 else base.underground[layer].floor
	var biome: PackedByteArray = base.biome if layer < 0 else base.underground[layer].biome
	var full := grown(play)
	for e: Dictionary in play.effects:
		var far := _distances(play, float(e.get("size", 1.0)) * full, base, area, 0.0 if e.do == "ground" else 0.24)
		var metres := float(e.get("metres", 0.0))
		var o := 0
		match str(e.do):
			"biome":
				var color := mix.brush_for(e.biome)
				for y in range(area.position.y, area.end.y):
					for i in range(y * n + area.position.x, y * n + area.end.x):
						if far[o] < 0.93 + 0.07 * WGHash.unit(play.seed, i):
							paint[i] = color
						o += 1
			"turn":
				# By paint value and by biome: what it becomes, or 0 to stay.
				var from_base := PackedInt32Array()
				var by_id := {}
				for b in base.biomes:
					var to: String = e.biomes.get(b.id, e.biomes.get(b.zone, ""))
					by_id[b.id] = mix.brush_for(to) if to != "" else 0
					from_base.append(by_id[b.id])
				var from_paint := PackedInt32Array([0])
				for id in mix.names:
					from_paint.append(by_id.get(id, 0))
				for y in range(area.position.y, area.end.y):
					for i in range(y * n + area.position.x, y * n + area.end.x):
						if far[o] < 0.8 + 0.2 * WGHash.unit(play.seed, i):
							var to := from_paint[paint[i]] if paint[i] else from_base[biome[i]]
							if to:
								paint[i] = to
						o += 1
			"water":
				var level: PackedFloat32Array = part.water
				# The sea outside the map does not move, so changes fade towards the border.
				# Hearths that this card leaves dry, in cells.
				var dry: Array = play.get("spare", []).map(func(s): return Vector3(s.x * n, s.y * n, s.z / base.config.world_meters * n))
				var border := 700.0 / base.config.world_meters * n
				for y in range(area.position.y, area.end.y):
					for x in range(area.position.x, area.end.x):
						if far[o] < 1.0:
							var inside := minf(minf(x, y), minf(n - 1 - x, n - 1 - y)) / border
							var much := metres * (1.0 - smoothstep(0.55, 1.0, far[o])) * smoothstep(0.1, 1.0, inside)
							for s: Vector3 in dry:
								much *= smoothstep(0.65, 1.2, Vector2(x + 0.5 - s.x, y + 0.5 - s.y).length() / s.z)
							level[y * n + x] += much
						o += 1
			"freeze":
				var ice: PackedByteArray = part.ice
				for y in range(area.position.y, area.end.y):
					for i in range(y * n + area.position.x, y * n + area.end.x):
						if far[o] < 0.95:
							ice[i] = 1
						o += 1
			"pits":
				# Shell holes on a jittered grid.
				var gap := maxf(170.0 / base.config.world_meters * n, 5.0)
				for y in range(area.position.y, area.end.y):
					for x in range(area.position.x, area.end.x):
						if far[o] < 0.95:
							var g := Vector2i(int(x / gap), int(y / gap))
							var at := (Vector2(g) + Vector2(0.35 + 0.3 * WGHash.unit(play.seed, 1, g.x, g.y), 0.35 + 0.3 * WGHash.unit(play.seed, 2, g.x, g.y))) * gap
							var d := Vector2(x, y).distance_to(at) / (gap * 0.34)
							if d < 1.0:
								var drop := metres * (1.0 - d * d) * minf((0.95 - far[o]) * 6.0, 1.0)
								rise[y * n + x] -= drop
								shift[y * n + x] -= drop
						o += 1
			"ground":
				var shape := str(e.get("shape", "hill"))
				var way := Vector2.from_angle(WGHash.unit(play.seed, 7) * TAU)
				var middle: Vector2 = play.at * n
				var r: float = play.radius * float(e.get("size", 1.0)) * full / base.config.world_meters * n
				for y in range(area.position.y, area.end.y):
					for x in range(area.position.x, area.end.x):
						var d := far[o]
						o += 1
						if d >= 1.0:
							continue
						var i := y * n + x
						var add := 0.0
						match shape:
							"hill":
								add = metres * (1.0 - d * d) * (1.0 - d * d)
							"volcano":
								# A cone that steepens upward, with a bowl in the top.
								add = metres * pow(1.0 - d, 1.45)
								if d < 0.17:
									add = metres * pow(0.83, 1.45) * lerpf(0.72, 1.0, (d / 0.17) * (d / 0.17))
							"crater":
								add = -metres * (1.0 - (d / 0.68) * (d / 0.68)) if d < 0.68 else metres * 0.28 * sin((d - 0.68) / 0.32 * PI)
							"island":
								var h := made[i] + rise[i]
								var top := metres * (1.0 - d * 1.5) if d < 0.67 else lerpf(0.0, h, smoothstep(0.67, 1.0, d))
								add = maxf(top + metres * 0.25 * (WGHash.unit(3, x >> 3, y >> 3) - 0.5) * float(d < 0.5), h) - h
							"rift":
								var p := Vector2(x, y) - middle
								var along := p.dot(way) / r
								var across := (p.dot(way.orthogonal()) + sin(along * 9.0 + play.seed % 7) * r * 0.05) / r
								var width := 0.13 * (1.0 - along * along)
								if width > 0.0 and absf(across) < width:
									add = -metres * (1.0 - absf(across) / width * 0.75) * (1.0 - along * along)
						if add != 0.0:
							rise[i] += add
							shift[i] += add


## Distance from the middle of a card for each cell of an area, 1 at its ragged edge.
static func _distances(play: Dictionary, scale: float, base: WGWorld, area: Rect2i, ragged: float) -> PackedFloat32Array:
	var n := base.size
	var cell := base.config.world_meters / n
	var at: Vector2 = play.at * n - Vector2(0.5, 0.5)
	var radius: float = play.radius * scale / cell
	return WGBands.run(area.size.y, func(r0: int, r1: int) -> Array:
		var noise := FastNoiseLite.new()
		noise.seed = play.seed & 0x7FFFFFFF
		noise.frequency = 1.0 / (play.radius * 0.55)
		noise.fractal_octaves = 3
		var out := PackedFloat32Array()
		out.resize((r1 - r0) * area.size.x)
		var o := 0
		for y in range(area.position.y + r0, area.position.y + r1):
			for x in range(area.position.x, area.end.x):
				var d := Vector2(x, y).distance_to(at) / radius
				if d < 1.4 and ragged > 0.0:
					d += noise.get_noise_2d(x * cell, y * cell) * ragged
				out[o] = d
				o += 1
		return [out])[0]
