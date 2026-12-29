@tool
class_name WGRender
## Turns a world into flat map images.

enum View { SURFACE, HEIGHT, ROUTES, UNDERGROUND }

const WATER_COLORS := {WGWorld.Water.LAKE: Color("#3f7fa6"), WGWorld.Water.RIVER: Color("#4a90ba"),
	WGWorld.Water.FORD: Color("#c9b88a")}


## Draws the whole map, or only an area of it.
static func image(w: WGWorld, view: View, layer := 0, area := Rect2i()) -> Image:
	var n := w.size
	if not area.has_area():
		area = Rect2i(0, 0, n, n)
	var top := w.config.max_height_m
	var deep := w.config.max_sea_depth_m
	var palette := PackedColorArray()
	for b in w.biomes:
		palette.append(Color(str(b.color)))
	var cave: Dictionary = w.underground[layer] if view == View.UNDERGROUND else {}
	var ground: PackedFloat32Array = cave.floor if view == View.UNDERGROUND else w.height
	var icy := not w.ice.is_empty()
	var relief := 5.0 / (top * 1024.0 / n) if view != View.UNDERGROUND else 0.02
	var parts := []
	parts.resize(16)
	var task := WorkerThreadPool.add_group_task(func(part: int) -> void:
		var y0 := area.size.y * part / 16
		var y1 := area.size.y * (part + 1) / 16
		var out := PackedByteArray()
		out.resize((y1 - y0) * area.size.x * 3)
		var o := 0
		for k in range(y0 * area.size.x, y1 * area.size.x):
			var i := (area.position.y + k / area.size.x) * n + area.position.x + k % area.size.x
			var c: Color
			var h := ground[i]
			# Light from the upper left.
			var shade := 1.0
			if i > n and i % n > 0:
				shade = clampf(1.0 + (h * 2.0 - ground[i - 1] - ground[i - n]) * relief, 0.55, 1.35)
			# No match here: Godot 4.8 can crash when many threads run one for the first time together.
			if view == View.SURFACE:
				var kind := w.water[i]
				if kind == WGWorld.Water.OCEAN:
					# Tint towards blue so the coast stays easy to read.
					c = palette[w.biome[i]].lerp(Color("#235f8c"), 0.5).darkened(clampf(-h / deep, 0.0, 1.0) * 0.45) * lerpf(1.0, shade, 0.8)
					if w.cliff[i]:
						c = c.lerp(Color("#0d1c2b"), 0.5)
				elif kind != WGWorld.Water.NONE:
					c = WATER_COLORS[kind]
				else:
					c = palette[w.biome[i]] * shade
					if w.cliff[i]:
						c = c.lerp(Color("#3a3029"), 0.55)
				if icy and w.ice[i]:
					c = Color("#cfe0e2")
			elif view == View.HEIGHT:
				if h < 0.0:
					c = Color("#5f93b5").darkened(clampf(-h / deep, 0.0, 1.0) * 0.7)
				else:
					c = Color("#33402f").lerp(Color("#f4efe2"), h / top)
			elif view == View.ROUTES:
				if w.water[i] == WGWorld.Water.FORD:
					c = Color("#ffd23f")
				elif w.passable[i]:
					c = Color("#5fa33a") * shade
				elif w.sea_passable[i]:
					c = Color("#3f8fb0") * shade
				elif w.cliff[i]:
					c = Color("#a03c2c") if h >= 0.0 else Color("#5b3350")
				else:
					c = Color("#2f5f86")
			elif view == View.UNDERGROUND:
				c = palette[cave.biome[i]] * shade if cave.open[i] else Color("#151715")
				if cave.flooded[i]:
					c = c.lerp(Color("#0a3fae"), 0.6)
					if not (cave.flooded[i - 1] and cave.flooded[i + 1] and cave.flooded[i - n] and cave.flooded[i + n]):
						c = Color("#9ff0ff")
			out[o] = clampi(int(c.r * 255.0), 0, 255)
			out[o + 1] = clampi(int(c.g * 255.0), 0, 255)
			out[o + 2] = clampi(int(c.b * 255.0), 0, 255)
			o += 3
		parts[part] = out, 16, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(task)
	var bytes: PackedByteArray = parts[0]
	for p in range(1, 16):
		bytes.append_array(parts[p])
	return Image.create_from_data(area.size.x, area.size.y, false, Image.FORMAT_RGB8, bytes)
