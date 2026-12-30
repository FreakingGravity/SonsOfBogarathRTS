@tool
class_name WGCityMeshes
extends RefCounted
## The houses, walls, streets and fields of a city, built in code. Every habit has its own kind of house, and
## every age its own things to build it from. Houses are in metres and stand on the origin with their door towards
## +Z. Walls and streets are one unit long along Z and get stretched. Whatever is white takes a color.

const STONE := Color("#969d92")
const STONE_DARK := Color("#737a72")
const WOOD := Color("#a27044")
const WOOD_DARK := Color("#6e472a")
const BONE := Color("#efe3c6")
const HOLE := Color("#241a20")
const LIGHT := Color("#ffc65a")
const GRASS := Color("#7d9f3f")
## What every age builds from: walls, the frame, roofs, what stands on the ground, and what is worth showing off.
const LOOKS := [
	{"wall": Color("#b98a5a"), "frame": Color("#efe3c6"), "roof": Color("#8a5f3c"), "base": Color("#737a72"), "show": Color("#efe3c6")},
	{"wall": Color("#cfa06a"), "frame": Color("#6e472a"), "roof": Color("#dcae52"), "base": Color("#845634"), "show": Color("#c8743a")},
	{"wall": Color("#f1e3c4"), "frame": Color("#5d3a22"), "roof": Color("#b5603c"), "base": Color("#858c82"), "show": Color("#4d5560")},
	{"wall": Color("#efe6d2"), "frame": Color("#4a2f22"), "roof": Color("#a8443a"), "base": Color("#8b8f8a"), "show": Color("#3f6f9a")},
	{"wall": Color("#b9b7a4"), "frame": Color("#7d7a6c"), "roof": Color("#5b6675"), "base": Color("#737a72"), "show": Color("#e6a532")},
	{"wall": Color("#a5563f"), "frame": Color("#e0cfa8"), "roof": Color("#46504e"), "base": Color("#5a5560"), "show": Color("#c98a3a")}]


## A house for a habit, or "seabed" (see WGTowns.style), and an age. kind is 0 to 2, or 3 for a grand one with a tower.
static func house(habit: String, age: int, kind: int) -> ArrayMesh:
	var m := WGPropMeshes.new()
	var look: Dictionary = LOOKS[clampi(age, 0, LOOKS.size() - 1)]
	match habit:
		"herd": _barn(m, look, age, kind)
		"roost": _tower(m, look, age, kind)
		"coil": _longhouse(m, look, age, kind)
		"canal": _stilts(m, look, age, kind)
		"seabed": _stilts(m, look, age, kind, false)
		"web": _cell(m, look, age, kind)
		"burrow": _mound(m, look, age, kind)
		_: _gabled(m, look, age, kind)
	return m.mesh()


## The building a player puts up for people to sleep in, in metres. It is a house of the city, only larger. Plain
## goblins of the Stone Age have their hut of hides and bones.
static func hut(habit: String, age: int) -> ArrayMesh:
	if habit == "crowd" and age <= 0:
		return WGTownMeshes.building("hut")
	var made := house(habit, age, 1)
	var arrays := made.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i] *= 1.5
	arrays[Mesh.ARRAY_VERTEX] = points
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


# --- Parts ---------------------------------------------------------------------------------

static func _box(m: WGPropMeshes, middle: Vector3, half: Vector3, color: Color) -> void:
	WGLandmarks._block(m, middle, half, color)


## A roof with its ridge along Z, over a house so wide (x) and deep (z), and the gables below it.
static func _roof(m: WGPropMeshes, foot: Vector3, half: Vector2, high: float, roof: Color, gable: Color, over := 1.1) -> void:
	var x := half.x + over
	var z := half.y + over
	var drop := over * high / half.x
	var top := foot + Vector3(0, high, 0)
	for side: float in [-1.0, 1.0]:
		var out := Vector3(side * high, half.x, 0).normalized()
		var low := foot + Vector3(side * x, -drop, 0)
		var thick := Vector3(0, 0.7, 0)
		m.quad(low + Vector3(0, 0, -z) + thick, low + Vector3(0, 0, z) + thick, top + Vector3(0, 0, z) + thick, top + Vector3(0, 0, -z) + thick, roof if side < 0.0 else roof.darkened(0.06), out)
		for end: float in [-1.0, 1.0]:
			m.quad(low + Vector3(0, 0, end * z), top + Vector3(0, 0, end * z), top + Vector3(0, 0, end * z) + thick, low + Vector3(0, 0, end * z) + thick, roof.darkened(0.25), Vector3(0, 0, end))
		m.quad(low + Vector3(0, 0, -z), low + Vector3(0, 0, z), low + Vector3(0, 0, z) + thick, low + Vector3(0, 0, -z) + thick, roof.darkened(0.25), Vector3(side, 0, 0))
		# A course of darker tiles halfway.
		var a := low.lerp(top, 0.45) + thick + out * 0.12
		var b := low.lerp(top, 0.55) + thick + out * 0.12
		m.quad(a + Vector3(0, 0, -z), a + Vector3(0, 0, z), b + Vector3(0, 0, z), b + Vector3(0, 0, -z), roof.darkened(0.16), out)
		var face := Vector3(0, 0, side)
		m.triangle(foot + Vector3(-half.x, 0, side * half.y), foot + Vector3(half.x, 0, side * half.y), top + Vector3(0, 0, side * half.y), face, face, face, gable)


static func _door(m: WGPropMeshes, at: Vector3, wide: float, high: float, frame: Color, leaf := HOLE) -> void:
	m.quad(at + Vector3(-wide, 0, 0.12), at + Vector3(wide, 0, 0.12), at + Vector3(wide, high, 0.12), at + Vector3(-wide, high, 0.12), leaf, Vector3.BACK)
	for side: float in [-1.0, 1.0]:
		m.limb(at + Vector3(side * wide, 0, 0.2), at + Vector3(side * wide, high, 0.2), 0.38, frame, 4)
	m.limb(at + Vector3(-wide - 0.5, high, 0.2), at + Vector3(wide + 0.5, high, 0.2), 0.45, frame, 4)


static func _window(m: WGPropMeshes, at: Vector3, out: Vector3, frame: Color, lit := true, size := 0.95) -> void:
	var side := Vector3.UP.cross(out)
	var up := Vector3(0, size * 1.3, 0)
	for k in 2:
		var s := size * (1.35 if k == 0 else 1.0)
		var u := up * (1.25 if k == 0 else 1.0)
		var p := at + out * (0.10 + 0.08 * k)
		m.quad(p - side * s - u, p + side * s - u, p + side * s + u, p - side * s + u, frame if k == 0 else (LIGHT if lit else HOLE), out)


static func _chimney(m: WGPropMeshes, at: Vector3, high: float, color: Color, age: int) -> void:
	_box(m, at + Vector3(0, high * 0.5, 0), Vector3(0.9, high * 0.5, 0.9), color)
	_box(m, at + Vector3(0, high, 0), Vector3(1.2, 0.35, 1.2), color.darkened(0.2))
	if age >= 5:
		_smoke(m, at + Vector3(0, high + 1.5, 0), 1.3)


static func _smoke(m: WGPropMeshes, at: Vector3, s: float) -> void:
	for i in 3:
		m.blob(at + Vector3(1.1 * i, 1.9 * i, 0.5 * i) * s, Vector3.ONE * s * (0.8 + 0.42 * i), Color("#d9d4c6").darkened(0.05 * i), 0.18, 6, 4)


static func _flag(m: WGPropMeshes, at: Vector3, high: float, show: Color) -> void:
	m.limb(at, at + Vector3(0, high, 0), 0.32, WOOD_DARK, 4)
	for side: float in [-1.0, 1.0]:
		var off := Vector3(0, 0, 0.05 * side)
		m.triangle(at + Vector3(0, high, 0) + off, at + Vector3(4.4, high - 1.2, 0.6) + off, at + Vector3(0, high - 2.6, 0) + off, Vector3.BACK * side, Vector3.BACK * side, Vector3.BACK * side, show)


## Beams on a wall that faces out, the way carpenters show off.
static func _beams(m: WGPropMeshes, at: Vector3, out: Vector3, half: float, high: float, color: Color) -> void:
	var side := Vector3.UP.cross(out)
	var p := at + out * 0.12
	for x: float in [-1.0, 0.0, 1.0]:
		m.limb(p + side * half * x, p + side * half * x + Vector3(0, high, 0), 0.34, color, 4)
	m.limb(p - side * half, p + Vector3(0, high, 0), 0.28, color, 4)
	m.limb(p + side * half, p + Vector3(0, high, 0), 0.28, color, 4)
	m.limb(p - side * half + Vector3(0, high, 0), p + side * half + Vector3(0, high, 0), 0.38, color, 4)


# --- Houses --------------------------------------------------------------------------------

## Goblins who live close together: narrow, tall and shoulder to shoulder.
static func _gabled(m: WGPropMeshes, look: Dictionary, age: int, kind: int) -> void:
	var floors: int = [1, 1, 2, 2, 2, 3][age] + (1 if kind == 2 and age > 0 else 0)
	var high := 4.6 * floors + 0.6
	var half := Vector2(5.0 + 0.7 * (kind % 2), 6.2)
	m.shadow(7.0, high + 6.0)
	_box(m, Vector3(0, -3.6, 0), Vector3(half.x + 0.5, 4.4, half.y + 0.5), look.base)
	if age == 0:
		# Hides over a ridge pole.
		_roof(m, Vector3(0, 1.4, 0), half, 9.0 + kind, look.roof, look.wall)
		for z: float in [-7.0, 7.0]:
			for side: float in [-1.0, 1.0]:
				m.limb(Vector3(side * 6.4, 0, z), Vector3(-side * 1.2, 12.8 + kind, z), 0.55, look.frame, 5)
		_door(m, Vector3(0, 0.8, 6.3), 1.5, 5.0, look.frame)
		return
	_box(m, Vector3(0, high * 0.5 + 0.4, 0), Vector3(half.x, high * 0.5, half.y), look.wall)
	if age >= 2 and age != 4:
		# Upper floors lean out over the street.
		for f in range(1, floors):
			_box(m, Vector3(0, 0.8 + f * 4.6, 0.5), Vector3(half.x + 0.3, 0.4, half.y + 0.6), look.frame)
	if age in [2, 3]:
		for f in floors:
			_beams(m, Vector3(0, 0.9 + f * 4.6, half.y), Vector3.BACK, half.x - 0.3, 4.1, look.frame)
			for side: float in [-1.0, 1.0]:
				_beams(m, Vector3(side * half.x, 0.9 + f * 4.6, 0), Vector3(side, 0, 0), half.y - 0.3, 4.1, look.frame)
	var peak := 6.4 if age != 1 else 5.0
	_roof(m, Vector3(0, high + 0.4, 0), half, peak, look.roof, look.wall.darkened(0.05))
	if age >= 3:
		# A gable in steps.
		for i in 4:
			_box(m, Vector3(0, high + 1.2 + i * 1.9, half.y + 0.35), Vector3(half.x * (1.0 - i * 0.25), 0.95, 0.35), look.wall.lightened(0.06))
		_box(m, Vector3(0, high + 8.2, half.y + 0.35), Vector3(0.7, 0.7, 0.5), look.show)
	_door(m, Vector3(-1.6 if kind == 1 else 0.0, 0.8, half.y + 0.3), 1.35, 3.6, look.frame, HOLE if age < 3 else look.show.darkened(0.45))
	for f in floors:
		for x: float in [-3.0, 3.0]:
			_window(m, Vector3(x, 3.0 + f * 4.6, half.y + 0.35), Vector3.BACK, look.frame, (f + kind + int(x > 0.0)) % 3 != 0)
	for side: float in [-1.0, 1.0]:
		for f in floors:
			_window(m, Vector3(side * half.x, 3.0 + f * 4.6, -2.4), Vector3(side, 0, 0), look.frame, (f + kind) % 2 == 0)
	_chimney(m, Vector3(2.6, high + 2.0, -3.0), 5.6, look.base, age)
	if kind == 3:
		# The hall with its belfry.
		_belfry(m, Vector3(0, high, -2.0), look, age, 12.0 + 3.0 * age)


static func _belfry(m: WGPropMeshes, at: Vector3, look: Dictionary, age: int, tall: float) -> void:
	_box(m, at + Vector3(0, tall * 0.5, 0), Vector3(3.0, tall * 0.5, 3.0), look.wall.lightened(0.04))
	_box(m, at + Vector3(0, tall, 0), Vector3(3.6, 0.6, 3.6), look.frame)
	for a in 4:
		var way := Vector3(sin(a * PI * 0.5), 0, cos(a * PI * 0.5))
		_window(m, at + way * 3.0 + Vector3(0, tall - 3.0, 0), way, look.frame, age % 2 == 0, 1.1)
	m.cone(at + Vector3(0, tall + 0.4, 0), 4.6, 0.0, 9.0, look.roof, 4)
	_flag(m, at + Vector3(0, tall + 8.4, 0), 6.0, look.show)


## Four-legged and stubborn: long, low and wide enough to turn around in.
static func _barn(m: WGPropMeshes, look: Dictionary, age: int, kind: int) -> void:
	var half := Vector2(5.6, 8.4)
	var high: float = [2.6, 4.0, 5.0, 5.3, 5.6, 6.6][age] + (1.4 if kind == 3 else 0.0)
	m.shadow(9.0, high + 5.0)
	_box(m, Vector3(0, -3.6, 0), Vector3(half.x + 0.5, 4.4, half.y + 0.5), look.base)
	_box(m, Vector3(0, high * 0.5 + 0.6, 0), Vector3(half.x, high * 0.5, half.y), look.wall)
	# A roof with a kink, so more hay fits below it.
	for side: float in [-1.0, 1.0]:
		var pts := [Vector3(side * 6.8, high - 0.6, 0), Vector3(side * 4.4, high + 4.4, 0), Vector3(0, high + 6.6, 0)]
		for i in 2:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var out := Vector3(side * (b.y - a.y), absf(a.x - b.x), 0).normalized()
			m.quad(a + Vector3(0, 0, -9.6), a + Vector3(0, 0, 9.6), b + Vector3(0, 0, 9.6), b + Vector3(0, 0, -9.6), look.roof.darkened(0.08 * i), out)
	for end: float in [-1.0, 1.0]:
		var z := end * half.y
		var way := Vector3(0, 0, end)
		m.quad(Vector3(-5.6, high, z), Vector3(5.6, high, z), Vector3(4.3, high + 4.3, z), Vector3(-4.3, high + 4.3, z), look.wall.darkened(0.05), way)
		m.triangle(Vector3(-4.3, high + 4.3, z), Vector3(4.3, high + 4.3, z), Vector3(0, high + 6.5, z), way, way, way, look.wall.darkened(0.05))
	_door(m, Vector3(0, 0.7, half.y + 0.1), 2.7, minf(high, 5.2), look.frame, WOOD_DARK if age else HOLE)
	if age:
		m.limb(Vector3(-2.6, 0.9, half.y + 0.5), Vector3(2.6, minf(high, 5.0), half.y + 0.5), 0.3, look.frame, 4)
		m.limb(Vector3(2.6, 0.9, half.y + 0.5), Vector3(-2.6, minf(high, 5.0), half.y + 0.5), 0.3, look.frame, 4)
	_window(m, Vector3(0, high + 3.0, half.y), Vector3.BACK, look.frame, kind == 1)
	if age in [2, 3]:
		for side: float in [-1.0, 1.0]:
			_beams(m, Vector3(side * half.x, 0.8, 0), Vector3(side, 0, 0), half.y - 0.4, high - 0.3, look.frame)
	for i in 2 + kind % 2:
		m.cone(Vector3(7.6, 0, -4.0 + i * 3.6), 1.7, 1.5, 2.6, Color("#dcae52").darkened(0.06 * i), 8, 0.06)
	if age >= 3:
		_chimney(m, Vector3(-2.6, high + 3.4, -5.0), 6.0, look.base, age)
	if kind == 3:
		# A silo, or a stack of whatever the age calls dry.
		m.cone(Vector3(-9.0, -3, -2.0), 3.6, 3.4, 15.0 + 2.0 * age, look.wall.lightened(0.05), 10)
		m.cone(Vector3(-9.0, 12.0 + 2.0 * age, -2.0), 4.4, 0.0, 5.0, look.roof, 10)
		_flag(m, Vector3(-9.0, 16.4 + 2.0 * age, -2.0), 5.0, look.show)


## Those with wings: nobody uses the stairs.
static func _tower(m: WGPropMeshes, look: Dictionary, age: int, kind: int) -> void:
	var tall: float = [13.0, 16.0, 20.0, 22.0, 24.0, 28.0][age] + kind * 3.4 + (6.0 if kind == 3 else 0.0)
	var r := 4.1 if kind != 3 else 5.0
	m.shadow(5.0, tall + 5.0)
	m.cone(Vector3(0, -8, 0), r + 1.3, r + 0.7, 9.4, look.base, 9, 0.05)
	if age == 0:
		# A nest on poles.
		for i in 5:
			var way := Vector3(cos(TAU * i / 5.0), 0, sin(TAU * i / 5.0))
			m.limb(way * 4.4, way * 2.6 + Vector3(0, tall - 3.0, 0), 0.8, WOOD if i % 2 else WOOD_DARK, 5)
		m.cone(Vector3(0, tall * 0.42, 0), 2.6, 4.2, 1.6, look.roof, 9, 0.12)
	else:
		m.cone(Vector3(0, 1.0, 0), r, r * 0.86, tall - 1.0, look.wall, 9, 0.02)
		for k in range(1, int(tall / 7.0) + 1):
			var y := minf(k * 7.0, tall - 1.0)
			m.cone(Vector3(0, y, 0), r * 1.02, r * 1.02, 0.7, look.frame, 9)
	# Ledges to land on, one for each neighbour.
	for i in 2 + kind % 2:
		var a := 0.7 + i * 2.2
		var way := Vector3(sin(a), 0, cos(a))
		var y := tall * (0.44 + 0.2 * i)
		m.cone(way * (r + 1.0) + Vector3(0, y, 0), 1.5, 2.3, 0.8, look.frame, 7)
		m.limb(way * r + Vector3(0, y - 2.6, 0), way * (r + 1.6) + Vector3(0, y, 0), 0.4, WOOD_DARK, 4)
		if age:
			m.quad(way * (r + 0.05) + Vector3(-way.z, 0, way.x) * 1.0 + Vector3(0, y + 0.8, 0), way * (r + 0.05) - Vector3(-way.z, 0, way.x) * 1.0 + Vector3(0, y + 0.8, 0),
				way * (r + 0.05) - Vector3(-way.z, 0, way.x) * 0.8 + Vector3(0, y + 4.2, 0), way * (r + 0.05) + Vector3(-way.z, 0, way.x) * 0.8 + Vector3(0, y + 4.2, 0), LIGHT if (i + kind) % 2 else HOLE, way)
	# The room on top, wider than what carries it.
	m.cone(Vector3(0, tall - 1.4, 0), r * 0.9, r + 1.5, 1.6, look.frame, 9)
	m.cone(Vector3(0, tall, 0), r + 0.9, r + 0.7, 4.6, look.wall.lightened(0.05), 9)
	for i in 4:
		var a := TAU * i / 4.0
		_window(m, Vector3(sin(a), 0, cos(a)) * (r + 0.75) + Vector3(0, tall + 2.4, 0), Vector3(sin(a), 0, cos(a)), look.frame, i % 2 == kind % 2, 0.85)
	m.cone(Vector3(0, tall + 4.4, 0), r + 2.6, 0.0, 7.4 + kind, look.roof, 9, 0.05)
	_door(m, Vector3(0, 1.0, r + 0.3), 1.0, 3.2, look.frame)
	if kind == 3:
		_flag(m, Vector3(0, tall + 13.6, 0), 6.0, look.show)
	if age >= 5:
		m.limb(Vector3(2.2, tall + 5.0, -2.2), Vector3(2.2, tall + 11.0, -2.2), 0.7, look.show, 6)
		_smoke(m, Vector3(2.4, tall + 12.6, -2.2), 1.1)


## For somebody without legs: one long bent room under a round back.
static func _longhouse(m: WGPropMeshes, look: Dictionary, age: int, kind: int) -> void:
	var r := 4.2 + 0.35 * age
	m.shadow(8.5, r + 4.0)
	var before: Array = []
	var parts := 7
	for i in parts + 1:
		var a := lerpf(-0.62, 0.62, float(i) / parts)
		var middle := Vector3(sin(a) * 13.0, 0, (cos(a) - 1.0) * 13.0 + 1.0)
		var along := Vector3(cos(a), 0, -sin(a))
		var out := Vector3(sin(a), 0, cos(a))
		var fat := r * (0.62 + 0.38 * sin(PI * clampf(0.12 + 0.80 * i / parts, 0.0, 1.0)))
		var arc: Array = []
		for k in 8:
			var b := PI * k / 7.0
			arc.append([middle + out * cos(b) * fat + Vector3(0, sin(b) * (fat + 1.2 + 0.7 * age) - (2.0 if k in [0, 7] else 0.0), 0), out * cos(b) + Vector3(0, sin(b), 0)])
		if i:
			for k in 7:
				# Scales: every other piece is darker.
				var tone: Color = look.wall if k in [0, 6] else look.roof.darkened(0.12 * ((i + k) % 2))
				m.triangle(before[k][0], arc[k][0], arc[k + 1][0], before[k][1], arc[k][1], arc[k + 1][1], tone)
				m.triangle(before[k][0], arc[k + 1][0], before[k + 1][0], before[k][1], arc[k + 1][1], before[k + 1][1], tone)
		if i == 0 or i == parts:
			var face := along * (-1.0 if i == 0 else 1.0)
			for k in range(1, 7):
				m.triangle(middle, arc[k][0], arc[(k + 1) % 8][0], face, face, face, look.wall.darkened(0.08))
		if i % 2 == 1:
			# Ribs outside.
			for k in 7:
				m.limb(arc[k][0] + arc[k][1] * 0.1, arc[k + 1][0] + arc[k + 1][1] * 0.1, 0.42, look.frame, 4)
		before = arc
	_door(m, Vector3(0, 0.4, r + 1.25), 1.5, 3.8, look.frame)
	for x: float in [-4.4, 4.4]:
		_window(m, Vector3(x, 2.8, r + 0.15), Vector3(x * 0.07, 0, 1).normalized(), look.frame, kind != 1, 0.8)
	if age >= 2:
		_chimney(m, Vector3(-3.4, r + 1.0 + 0.7 * age, -0.4), 4.4, look.base, age)
	if kind == 3:
		# The head of the house, literally.
		var neck := Vector3(8.6, 3.0, -2.2)
		m.limb(neck, neck + Vector3(3.2, 9.0 + age, 1.0), 2.2, look.wall, 8)
		m.blob(neck + Vector3(4.4, 10.0 + age, 2.2), Vector3(2.4, 1.9, 3.2), look.roof, 0.05, 8, 5)
		for side: float in [-1.0, 1.0]:
			m.blob(neck + Vector3(4.4 + side * 1.5, 11.0 + age, 3.6), Vector3(0.6, 0.6, 0.5), LIGHT, 0.0, 6, 4)
		_flag(m, neck + Vector3(3.6, 11.4 + age, 0.6), 5.0, look.show)


## At home in water: everything stands on legs, just in case. Under the sea it sits on the ground, with no use for a boat.
static func _stilts(m: WGPropMeshes, look: Dictionary, age: int, kind: int, legs := true) -> void:
	var lift := 4.2 if legs else 0.5
	var floors: int = [1, 1, 1, 2, 2, 2][age] + (1 if kind == 2 and age > 1 else 0)
	var high := 4.4 * floors
	var half := Vector2(5.0, 5.4)
	m.shadow(6.6, high + 9.0)
	for x: float in [-4.4, 0.0, 4.4]:
		for z: float in [-5.0, 5.8]:
			# The seabed is uneven, so short posts stay below the floor there.
			m.limb(Vector3(x * 1.08, -5, z), Vector3(x, lift, z), 0.72, look.frame if age == 0 else (WOOD_DARK if age < 3 else look.base), 5)
	_box(m, Vector3(0, lift, 0.8), Vector3(6.4, 0.45, 7.2), WOOD if age < 5 else look.show.darkened(0.25))
	_box(m, Vector3(0, lift + 0.4 + high * 0.5, 0), Vector3(half.x, high * 0.5, half.y - 0.6), look.wall)
	# A roof like an upturned boat.
	_roof(m, Vector3(0, lift + high + 0.4, 0), Vector2(half.x, half.y - 0.6), 7.4, look.roof, look.wall.darkened(0.05), 1.5)
	for end: float in [-1.0, 1.0]:
		m.limb(Vector3(0, lift + high + 7.6, end * 5.6), Vector3(0, lift + high + 10.0, end * 7.6), 0.6, look.frame, 5)
	_door(m, Vector3(0, lift + 0.4, half.y - 0.5), 1.3, 3.4, look.frame)
	for x: float in [-3.2, 3.2]:
		for f in floors:
			_window(m, Vector3(x, lift + 2.8 + f * 4.4, half.y - 0.6), Vector3.BACK, look.frame, (f + kind) % 2 == 0, 0.8)
	# A ladder, and a boat tied to it.
	for side: float in [-0.9, 0.9] if legs else []:
		m.limb(Vector3(side, -1.0, 10.4), Vector3(side, lift + 0.6, 7.9), 0.28, WOOD_DARK, 4)
	for i in 3 if legs else 0:
		m.limb(Vector3(-0.9, 0.6 + i * 1.3, 9.7 - i * 0.7), Vector3(0.9, 0.6 + i * 1.3, 9.7 - i * 0.7), 0.24, WOOD, 4)
	if legs and kind != 1:
		m.blob(Vector3(5.4, 0.8, 9.8), Vector3(3.2, 1.1, 1.3), WOOD_DARK, 0.05, 8, 4)
		m.blob(Vector3(5.4, 1.5, 9.8), Vector3(2.6, 0.5, 0.9), HOLE, 0.0, 8, 4)
	if age >= 2:
		_chimney(m, Vector3(2.4, lift + high + 2.6, -2.4), 5.4, look.base, age)
	if kind == 3:
		_belfry(m, Vector3(0, lift + high, -1.6), look, age, 11.0 + 2.0 * age)


## For many legs: six sides, no two of them used for the same thing, and string to hold it all.
static func _cell(m: WGPropMeshes, look: Dictionary, age: int, kind: int) -> void:
	var high: float = [5.0, 6.0, 7.4, 8.2, 9.0, 11.0][age] + kind * 1.3
	var r := 6.8
	m.shadow(7.4, high + 5.0)
	m.cone(Vector3(0, -6, 0), r + 0.9, r + 0.6, 7.0, look.base, 6)
	m.cone(Vector3(0, 0.9, 0), r, r * 0.92, high, look.wall, 6)
	m.cone(Vector3(0, high * 0.5, 0), r * 1.02, r * 1.02, 0.6, look.frame, 6)
	for i in 6:
		var way := Vector3(cos(TAU * i / 6.0), 0, sin(TAU * i / 6.0))
		m.limb(way * r, way * r * 0.94 + Vector3(0, high + 0.8, 0), 0.5, look.frame, 4)
		# Legs of its own. It might leave one day.
		m.limb(way * r * 0.95 + Vector3(0, high * 0.7, 0), way * (r + 2.6) + Vector3(0, high * 0.86, 0), 0.4, look.frame, 4)
		m.limb(way * (r + 2.6) + Vector3(0, high * 0.86, 0), way * (r + 3.4) + Vector3(0, -1.0, 0), 0.34, look.frame, 4)
	m.cone(Vector3(0, high + 0.8, 0), r + 1.2, r * 0.45, 3.6, look.roof, 6)
	m.cone(Vector3(0, high + 4.3, 0), r * 0.5, 0.0, 3.2 + kind, look.roof.darkened(0.1), 6)
	var front := r * 0.90
	_door(m, Vector3(0, 0.9, front * 0.98), 1.3, 3.5, look.frame)
	for x: float in [-1.6, 0.0, 1.6]:
		m.blob(Vector3(x, 6.2 + (0.6 if x == 0.0 else 0.0), front * 0.93), Vector3(0.62, 0.62, 0.35), LIGHT if kind != 1 else HOLE, 0.0, 7, 4)
	for a: float in [1.0, 2.0, 4.0, 5.0]:
		var way := Vector3(sin(a * TAU / 6.0), 0, cos(a * TAU / 6.0))
		_window(m, way * r * 0.84 + Vector3(0, high * 0.66 + 1.0, 0), way, look.frame, int(a) % 2 == 0, 0.8)
	if age >= 3:
		_chimney(m, Vector3(2.6, high + 2.4, -1.6), 5.4, look.base, age)
	if kind == 3:
		m.limb(Vector3(0, high + 6.0, 0), Vector3(0, high + 17.0 + age, 0), 0.9, look.frame, 6)
		for i in 6:
			var way := Vector3(cos(TAU * i / 6.0), 0, sin(TAU * i / 6.0))
			m.limb(Vector3(0, high + 16.0 + age, 0), way * r + Vector3(0, high + 1.0, 0), 0.22, BONE, 4)
		_flag(m, Vector3(0, high + 16.6 + age, 0), 5.0, look.show)


## Diggers: most of the house is downstairs.
static func _mound(m: WGPropMeshes, look: Dictionary, age: int, kind: int) -> void:
	var s: float = 1.0 + 0.09 * kind
	m.shadow(8.0, 6.0)
	# Turf over a bank of earth and stones, wide and low, so nobody takes it for a bush.
	var turf := Color("#64803c") if kind != 1 else Color("#728a42")
	m.cone(Vector3(0, -5, -1.0), 11.4 * s, 9.4 * s, 6.8, Color("#7c5232"), 11, 0.10)
	m.blob(Vector3(0, 1.4, -1.0), Vector3(9.5, 5.4 + 0.3 * age, 8.8) * s, turf, 0.10, 11, 6)
	m.blob(Vector3(-5.4, 1.0, -3.8), Vector3(5.6, 3.6, 5.2) * s, turf.darkened(0.10), 0.14, 8, 5)
	for i in 7:
		var way := Vector3(cos(TAU * i / 7.0 + 0.6), 0, sin(TAU * i / 7.0 + 0.6))
		if way.z < 0.75:
			m.blob(way * 9.9 * s + Vector3(0, 1.4, -1.0), Vector3(1.6, 1.2, 1.4), look.base, 0.3, 6, 4)
	# A round door in a round frame.
	var front := 7.6 * s
	var ring := 12
	var middle := Vector3(0, 3.0, front + 0.8)
	m.cone(Vector3(0, -3.0, front - 1.4), 4.8, 4.4, 3.8, look.base, 9, 0.06)
	for i in ring:
		var a := TAU * i / ring
		var b := TAU * (i + 1) / ring
		m.triangle(middle, middle + Vector3(cos(a), sin(a), 0) * 2.5, middle + Vector3(cos(b), sin(b), 0) * 2.5, Vector3.BACK, Vector3.BACK, Vector3.BACK, [HOLE, look.wall.darkened(0.3), look.wall.darkened(0.25), look.show.darkened(0.3), look.wall][age])
		m.limb(middle + Vector3(cos(a), sin(a), 0.05) * 2.8, middle + Vector3(cos(b), sin(b), 0.05) * 2.8, 0.62, look.frame, 5)
		m.limb(middle + Vector3(cos(a) * 3.2, sin(a) * 3.2, -2.6), middle + Vector3(cos(a) * 3.0, sin(a) * 3.0, 0), 0.9, look.base, 4)
	if age:
		m.blob(middle + Vector3(1.3, 0, 0.25), Vector3.ONE * 0.35, look.show, 0.0, 6, 4)
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * 5.3 * s, 3.2, 5.6 * s)
		m.cone(at + Vector3(0, -0.2, 0), 1.5, 1.4, 0.2, look.frame, 8)
		m.blob(at + Vector3(side * 0.5, 0.2, 0.7), Vector3(1.35, 1.35, 0.8), look.frame, 0.0, 8, 5)
		m.blob(at + Vector3(side * 0.6, 0.2, 1.1), Vector3(0.95, 0.95, 0.6), LIGHT if kind != 1 else HOLE, 0.0, 8, 5)
	# Pipes for the smoke, and mushrooms where it is warm.
	for i in 1 + int(age > 1) + int(kind == 2):
		var at := Vector3(-2.4 + i * 3.0, 5.4 * s, -2.0 - i)
		m.limb(at, at + Vector3(0.5, 4.2 + age * 0.7 - i, 0), 0.95, look.base if age < 5 else look.show, 7)
		m.cone(at + Vector3(0.5, 4.8 + age * 0.7 - i, 0), 1.6, 0.2, 1.1, look.roof, 7)
		if age >= 5 and i == 0:
			_smoke(m, at + Vector3(0.8, 10.0, 0), 1.0)
	for i in 3:
		var at := Vector3(8.4 + i * 0.9, 1.0, -2.0 + i * 2.2)
		m.cone(at, 0.4, 0.35, 1.7 + 0.5 * i, BONE, 5)
		m.cone(at + Vector3(0, 1.6 + 0.5 * i, 0), 1.2, 0.2, 0.9, Color("#b5533c") if i % 2 else Color("#a45f98"), 7)
	if kind == 3:
		m.cone(Vector3(-1.0, 5.6 * s, -3.0), 3.6, 3.0, 9.0 + 1.6 * age, look.wall, 8, 0.05)
		m.cone(Vector3(-1.0, 14.4 * s + 1.6 * age, -3.0), 5.0, 0.0, 6.0, look.roof, 8, 0.08)
		_flag(m, Vector3(-1.0, 20.0 * s + 1.6 * age, -3.0), 5.0, look.show)


# --- What lies between the houses ----------------------------------------------------------

## A stretch of street, one unit wide and long. Its color comes from the instance.
static func street() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.quad(Vector3(-0.5, 0, -0.56), Vector3(0.5, 0, -0.56), Vector3(0.5, 0, 0.56), Vector3(-0.5, 0, 0.56), Color.WHITE, Vector3.UP)
	# A worn rut and a rim.
	for side: float in [-1.0, 1.0]:
		m.quad(Vector3(side * 0.20 - 0.05, 0.05, -0.56), Vector3(side * 0.20 + 0.05, 0.05, -0.56), Vector3(side * 0.20 + 0.05, 0.05, 0.56), Vector3(side * 0.20 - 0.05, 0.05, 0.56), Color(0.86, 0.85, 0.84), Vector3.UP)
		m.quad(Vector3(side * 0.5 - 0.06, 0.07, -0.56), Vector3(side * 0.5 + 0.06, 0.07, -0.56), Vector3(side * 0.5 + 0.06, 0.07, 0.56), Vector3(side * 0.5 - 0.06, 0.07, 0.56), Color(0.74, 0.72, 0.70), Vector3.UP)
	return m.mesh()


## A stretch of canal with stone banks.
static func canal() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.quad(Vector3(-0.42, 0.1, -0.56), Vector3(0.42, 0.1, -0.56), Vector3(0.42, 0.1, 0.56), Vector3(-0.42, 0.1, 0.56), Color("#4f94a0"), Vector3.UP)
	for i in 3:
		var x := -0.22 + i * 0.22
		m.quad(Vector3(x - 0.02, 0.16, -0.30 + 0.2 * i), Vector3(x + 0.02, 0.16, -0.30 + 0.2 * i), Vector3(x + 0.02, 0.16, 0.05 + 0.2 * i), Vector3(x - 0.02, 0.16, 0.05 + 0.2 * i), Color("#a9d3d0"), Vector3.UP)
	for side: float in [-1.0, 1.0]:
		_box(m, Vector3(side * 0.46, 0.2, 0), Vector3(0.05, 0.9, 0.56), STONE if side < 0.0 else STONE_DARK)
	return m.mesh()


## A stretch of wall. X is in metres, Y as well, and Z is one unit long.
static func wall(kind: String, age: int) -> ArrayMesh:
	var m := WGPropMeshes.new()
	var look: Dictionary = LOOKS[clampi(age, 0, LOOKS.size() - 1)]
	match kind:
		"fence":
			for i in 4:
				var z := -0.40 + i * 0.27
				m.limb(Vector3(0, -2, z), Vector3(0.9 - 1.8 * (i % 2), 5.0 + i % 3, z), 0.5, BONE if i % 2 else WOOD_DARK, 4)
			m.limb(Vector3(0, 2.6, -0.54), Vector3(0, 3.0, 0.54), 0.36, WOOD, 4)
		"palisade":
			for i in 7:
				var z := -0.43 + i * 0.143
				var high := 7.6 + 1.1 * WGHash.unit(90, i)
				_box(m, Vector3(0, high * 0.5 - 1.5, z), Vector3(0.8, high * 0.5 + 1.5, 0.062), WOOD if i % 2 else WOOD_DARK.lightened(0.06))
				m.quad(Vector3(-0.8, high, z - 0.06), Vector3(-0.8, high, z + 0.06), Vector3(0, high + 1.7, z), Vector3(0, high + 1.7, z), WOOD.lightened(0.14), Vector3(-1, 0.5, 0).normalized())
				m.quad(Vector3(0.8, high, z - 0.06), Vector3(0.8, high, z + 0.06), Vector3(0, high + 1.7, z), Vector3(0, high + 1.7, z), WOOD.lightened(0.04), Vector3(1, 0.5, 0).normalized())
			_box(m, Vector3(0, 5.0, 0), Vector3(1.1, 0.4, 0.52), WOOD_DARK)
		"stone":
			_box(m, Vector3(0, 3.2, 0), Vector3(1.7, 6.8, 0.52), STONE)
			_box(m, Vector3(0, 0.3, 0), Vector3(2.2, 3.4, 0.52), STONE_DARK)
			for i in 3:
				for side: float in [-1.0, 1.0]:
					_box(m, Vector3(side * 1.4, 10.9, -0.33 + i * 0.33), Vector3(0.5, 1.0, 0.09), STONE.lightened(0.07))
		"great":
			# Twice as thick, with a buttress on both sides and a roofed walk of timber on top.
			_box(m, Vector3(0, 6.2, 0), Vector3(2.9, 9.8, 0.52), STONE)
			_box(m, Vector3(0, 1.4, 0), Vector3(3.8, 5.0, 0.52), STONE_DARK)
			for side: float in [-1.0, 1.0]:
				_box(m, Vector3(side * 3.2, 5.6, 0), Vector3(1.5, 9.0, 0.11), STONE.darkened(0.08))
				m.quad(Vector3(side * 3.0, 11.0, -0.53), Vector3(side * 3.0, 11.0, 0.53), Vector3(side * 3.0, 12.4, 0.53), Vector3(side * 3.0, 12.4, -0.53), STONE_DARK, Vector3(side, 0, 0))
				_box(m, Vector3(side * 3.1, 17.0, 0), Vector3(0.45, 1.5, 0.53), WOOD if side < 0.0 else WOOD_DARK)
				for z: float in [-0.42, 0.0, 0.42]:
					m.limb(Vector3(side * 3.1, 15.6, z), Vector3(side * 3.1, 21.0, z), 0.42, WOOD_DARK, 4)
				m.quad(Vector3(side * 4.8, 19.8, -0.54), Vector3(side * 4.8, 19.8, 0.54), Vector3(0, 23.6, 0.54), Vector3(0, 23.6, -0.54), Color(look.roof).darkened(0.05 + 0.05 * side), Vector3(side * 0.62, 0.78, 0))
			_box(m, Vector3(0, 15.9, 0), Vector3(3.6, 0.35, 0.53), WOOD)
		_:
			# A slanted bank with a walk on top, and a ditch before it. Outside is towards +X.
			var face: Color = look.wall.darkened(0.04)
			m.quad(Vector3(4.6, -3, -0.53), Vector3(4.6, -3, 0.53), Vector3(1.8, 7.0, 0.53), Vector3(1.8, 7.0, -0.53), face, Vector3(1, 0.28, 0).normalized())
			m.quad(Vector3(-7.0, -2, -0.53), Vector3(-7.0, -2, 0.53), Vector3(-3.0, 6.0, 0.53), Vector3(-3.0, 6.0, -0.53), GRASS, Vector3(-1, 0.6, 0).normalized())
			m.quad(Vector3(-3.0, 6.0, -0.53), Vector3(-3.0, 6.0, 0.53), Vector3(1.0, 6.0, 0.53), Vector3(1.0, 6.0, -0.53), Color("#c49a62"), Vector3.UP)
			_box(m, Vector3(1.4, 6.6, 0), Vector3(0.75, 1.0, 0.53), face.lightened(0.12))
			_box(m, Vector3(3.0, 3.4, 0), Vector3(0.7, 0.35, 0.53), look.frame)
			m.quad(Vector3(5.2, 0.35, -0.55), Vector3(5.2, 0.35, 0.55), Vector3(12.4, 0.35, 0.55), Vector3(12.4, 0.35, -0.55), Color("#5f7a48"), Vector3.UP)
			m.quad(Vector3(6.6, 0.5, -0.55), Vector3(6.6, 0.5, 0.55), Vector3(10.8, 0.5, 0.55), Vector3(10.8, 0.5, -0.55), Color("#46583c"), Vector3.UP)
	return m.mesh()


## What stands on the corners of a wall, in metres.
static func corner(kind: String, age: int) -> ArrayMesh:
	var m := WGPropMeshes.new()
	var look: Dictionary = LOOKS[clampi(age, 0, LOOKS.size() - 1)]
	match kind:
		"fence":
			m.limb(Vector3(0, -2, 0), Vector3(0.4, 8.6, 0), 0.9, BONE, 6)
			WGTownMeshes._skull(m, Vector3(0.4, 9.4, 0), 1.7)
		"palisade":
			m.shadow(3.0, 12.0)
			for i in 4:
				var way := Vector3(1 if i % 2 else -1, 0, 1 if i / 2 else -1) * 2.4
				m.limb(way * 1.1 + Vector3(0, -2, 0), way + Vector3(0, 11.5, 0), 0.7, WOOD_DARK, 5)
			_box(m, Vector3(0, 9.6, 0), Vector3(3.2, 0.4, 3.2), WOOD)
			m.cone(Vector3(0, 13.4, 0), 4.6, 0.0, 3.8, look.roof, 4)
			for i in 4:
				var way := Vector3(1 if i % 2 else -1, 0, 1 if i / 2 else -1) * 2.5
				m.limb(way + Vector3(0, 9.6, 0), way + Vector3(0, 13.8, 0), 0.4, WOOD_DARK, 4)
		"stone":
			m.shadow(4.4, 17.0)
			m.cone(Vector3(0, -4, 0), 5.0, 4.3, 19.0, STONE, 10, 0.03)
			m.cone(Vector3(0, 14.6, 0), 4.5, 5.2, 1.4, STONE_DARK, 10)
			for i in 8:
				var way := Vector3(cos(TAU * i / 8.0), 0, sin(TAU * i / 8.0))
				m.blob(way * 4.5 + Vector3(0, 16.9, 0), Vector3(1.0, 1.1, 1.0), STONE.lightened(0.06), 0.0, 4, 3)
			for i in 4:
				var way := Vector3(cos(TAU * i / 4.0), 0, sin(TAU * i / 4.0))
				_window(m, way * 4.35 + Vector3(0, 9.6, 0), way, STONE_DARK, false, 0.55)
		"great":
			m.shadow(6.2, 30.0)
			m.cone(Vector3(0, -4, 0), 7.2, 6.0, 26.0, STONE, 11, 0.03)
			m.cone(Vector3(0, -4, 0), 8.2, 6.9, 9.0, STONE_DARK, 11, 0.05)
			m.cone(Vector3(0, 21.4, 0), 6.2, 7.2, 1.8, STONE_DARK, 11)
			m.cone(Vector3(0, 23.2, 0), 6.7, 6.7, 3.6, WOOD, 11)
			m.cone(Vector3(0, 26.4, 0), 8.6, 0.0, 8.6, look.roof, 11, 0.05)
			for i in 6:
				var way := Vector3(cos(TAU * i / 6.0), 0, sin(TAU * i / 6.0))
				_window(m, way * (6.2 if i % 2 else 6.5) + Vector3(0, 14.6 if i % 2 else 25.0, 0), way, WOOD_DARK, i % 2 == 0, 0.7)
		_:
			# A sentry box that hangs over the edge.
			m.cone(Vector3(0, 4.4, 0), 0.8, 2.2, 3.0, look.frame, 8)
			m.cone(Vector3(0, 7.4, 0), 2.0, 2.0, 4.6, look.wall.lightened(0.08), 8)
			m.cone(Vector3(0, 11.8, 0), 2.9, 0.0, 3.4, look.roof, 8)
			for i in 4:
				var way := Vector3(cos(TAU * i / 4.0), 0, sin(TAU * i / 4.0))
				_window(m, way * 1.95 + Vector3(0, 9.8, 0), way, look.frame, false, 0.4)
			if age >= 5:
				m.limb(Vector3(0, 7.8, 0), Vector3(5.0, 9.4, 0), 0.75, look.show, 7)
	return m.mesh()


## A gate, with its opening two units wide along X. Heights are in metres.
static func gate(kind: String, age: int) -> ArrayMesh:
	var m := WGPropMeshes.new()
	var look: Dictionary = LOOKS[clampi(age, 0, LOOKS.size() - 1)]
	match kind:
		"fence":
			for side: float in [-1.0, 1.0]:
				m.limb(Vector3(side * 7.0, -1, 0), Vector3(side * 8.2, 8, 0), 1.2, BONE, 6)
				m.limb(Vector3(side * 8.2, 8, 0), Vector3(side * 1.0, 14.5, 0), 0.9, BONE.darkened(0.05), 6)
			WGTownMeshes._skull(m, Vector3(0, 14.4, 0), 2.3)
		"palisade":
			for side: float in [-1.0, 1.0]:
				m.limb(Vector3(side * 7.4, -2, 0), Vector3(side * 7.4, 15.0, 0), 1.3, WOOD_DARK, 6)
				m.cone(Vector3(side * 7.4, 14.6, 0), 1.4, 0.0, 2.8, look.show, 6)
			_box(m, Vector3(0, 11.6, 0), Vector3(8.6, 0.8, 0.9), WOOD)
			_box(m, Vector3(0, 13.4, 0), Vector3(5.0, 1.2, 0.4), look.show)
		"great":
			m.shadow(10.0, 26.0)
			for side: float in [-1.0, 1.0]:
				m.cone(Vector3(side * 10.0, -4, 0), 5.8, 5.0, 28.0, STONE, 10, 0.03)
				m.cone(Vector3(side * 10.0, -4, 0), 6.8, 5.8, 8.0, STONE_DARK, 10, 0.05)
				m.cone(Vector3(side * 10.0, 23.4, 0), 5.2, 6.2, 1.8, STONE_DARK, 10)
				m.cone(Vector3(side * 10.0, 25.0, 0), 7.2, 0.0, 8.4, look.roof, 10, 0.05)
				for end: float in [-1.0, 1.0]:
					_window(m, Vector3(side * 10.0, 15.6, end * 5.2), Vector3(0, 0, end), WOOD_DARK, end > 0.0, 0.8)
				m.limb(Vector3(side * 4.4, 13.0, 4.0), Vector3(side * 1.6, 15.8, 4.0), 0.9, BONE, 6)
			_box(m, Vector3(0, 15.4, 0), Vector3(6.4, 4.4, 3.4), STONE.lightened(0.05))
			_box(m, Vector3(0, 20.4, 0), Vector3(6.4, 0.6, 4.0), WOOD_DARK)
			for i in 4:
				_box(m, Vector3(-4.2 + i * 2.8, 21.8, 0), Vector3(0.85, 1.0, 3.6), STONE.lightened(0.09))
			WGTownMeshes._skull(m, Vector3(0, 15.6, 4.4), 3.0)
			_flag(m, Vector3(0, 21.6, 0), 11.0, look.show)
		_:
			var wall_color: Color = STONE if kind == "stone" else look.wall
			m.shadow(8.0, 16.0)
			for side: float in [-1.0, 1.0]:
				_box(m, Vector3(side * 8.0, 6.0, 0), Vector3(2.8, 9.0, 3.6), wall_color)
				_box(m, Vector3(side * 8.0, 15.2, 0), Vector3(3.3, 0.6, 4.1), look.frame if kind == "star" else STONE_DARK)
				m.cone(Vector3(side * 8.0, 15.6, 0), 4.8, 0.0, 6.4, look.roof, 4)
				for end: float in [-1.0, 1.0]:
					_window(m, Vector3(side * 8.0, 9.6, end * 3.6), Vector3(0, 0, end), look.frame, end > 0.0, 0.7)
			_box(m, Vector3(0, 11.4, 0), Vector3(5.6, 2.6, 2.6), wall_color.lightened(0.05))
			for i in 4:
				_box(m, Vector3(-3.9 + i * 2.6, 14.7, 0), Vector3(0.75, 0.8, 2.8), wall_color.lightened(0.09))
			for x in 5:
				m.limb(Vector3(-4.0 + x * 2.0, 8.9, 0), Vector3(-4.0 + x * 2.0, 5.8, 0), 0.3, HOLE, 4)
			_flag(m, Vector3(0, 14.6, 0), 8.0, look.show)
	return m.mesh()


## A strip of a field, about ten metres long along X and seven deep. Kinds: crops, mushrooms, paddy, meadow.
## With crop it shows what grows there, see WGCrops. A meadow only needs the region for that.
static func field(kind: int, crop := "") -> ArrayMesh:
	if crop != "":
		return WGCropMeshes.meadow(crop) if kind == 3 else WGCropMeshes.field(crop)
	var m := WGPropMeshes.new()
	var soil := Color("#7c5232")
	match kind:
		1:
			_box(m, Vector3(0, 0.1, 0), Vector3(5.1, 0.35, 2.6), soil)
			for i in 6:
				var at := Vector3(-4.2 + i * 1.7, 0.4, sin(i * 2.3) * 1.4)
				m.cone(at, 0.45, 0.35, 1.3, BONE, 5)
				m.cone(at + Vector3(0, 1.2, 0), 1.25, 0.25, 1.0, Color("#b5533c") if i % 3 else Color("#a45f98"), 7)
		2:
			_box(m, Vector3(0, 0.0, 0), Vector3(5.15, 0.3, 3.4), Color("#5d9aa0"))
			_box(m, Vector3(0, 0.2, 3.4), Vector3(5.2, 0.5, 0.35), soil)
			for i in 9:
				m.leaf(Vector3(-4.4 + i * 1.1, 0.2, -1.6 + 1.6 * (i % 3)), Vector3(0.2, 1.4, 0.1), 2.0, 0.28, Color("#a5b955"))
		3:
			_box(m, Vector3(0, 0.02, 0), Vector3(5.15, 0.25, 3.5), Color("#84a045"))
			for i in 3:
				m.blob(Vector3(-3.4 + i * 3.2, 0.7, sin(i * 2.0) * 1.8), Vector3(1.0, 0.8, 0.9), [Color("#dcae52"), Color("#8fae4a"), Color("#a5b04e")][i], 0.2, 6, 4)
		_:
			_box(m, Vector3(0, 0.05, 0), Vector3(5.15, 0.3, 3.4), soil)
			for row: float in [-1.8, 0.0, 1.8]:
				_box(m, Vector3(0, 0.9, row), Vector3(5.1, 0.75, 0.55), Color("#d8b04c") if row else Color("#c79c3e"))
	return m.mesh()


## A round bush of the hedge between fields, one unit tall.
static func hedge() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(0.5, 0.6)
	m.blob(Vector3(0, 0.45, 0), Vector3(0.55, 0.55, 0.55), Color("#64862f"), 0.2, 7, 4)
	m.blob(Vector3(0.2, 0.75, 0.1), Vector3(0.32, 0.3, 0.32), Color("#7d9f3f"), 0.2, 6, 4)
	return m.mesh()


## The fenced yard in the middle of a farmstead, with something woolly in it. In metres.
static func yard(age: int) -> ArrayMesh:
	var m := WGPropMeshes.new()
	var look: Dictionary = LOOKS[clampi(age, 0, LOOKS.size() - 1)]
	m.cone(Vector3(0, -6, 0), 13.4, 13.0, 6.5, Color("#a88a52"), 14, 0.04)
	for i in 14:
		var a := TAU * i / 14.0
		var b := TAU * (i + 1) / 14.0
		var p := Vector3(cos(a), 0, sin(a)) * 12.4
		var q := Vector3(cos(b), 0, sin(b)) * 12.4
		m.limb(p + Vector3(0, -1, 0), p + Vector3(0, 3.6, 0), 0.4, look.frame if age != 1 else WOOD_DARK, 4)
		# Open in front.
		if i < 3 or i > 4 or true:
			m.limb(p + Vector3(0, 2.6, 0), q + Vector3(0, 2.6, 0), 0.26, WOOD, 4)
	for i in 3:
		var at := Vector3(sin(i * 2.2 + 0.4) * 6.0, 0.6, cos(i * 2.2 + 0.4) * 5.6)
		for x: float in [-0.9, 0.9]:
			for z: float in [-0.5, 0.5]:
				m.limb(at + Vector3(x, 0, z), at + Vector3(x, 1.5, z), 0.25, HOLE, 4)
		m.blob(at + Vector3(0, 2.2, 0), Vector3(1.9, 1.3, 1.25), BONE.darkened(0.04 * i), 0.22, 8, 5)
		m.blob(at + Vector3(2.0, 2.5, 0.2), Vector3(0.75, 0.7, 0.6), Color("#5c4a3c"), 0.0, 6, 4)
	_box(m, Vector3(-5.0, 1.1, -4.0), Vector3(2.6, 0.7, 0.9), WOOD_DARK)
	return m.mesh()


## A sagging rope bridge between two towers, one unit long along Z, in metres otherwise.
static func bridge() -> ArrayMesh:
	var m := WGPropMeshes.new()
	for i in 6:
		var a := -0.5 + i / 6.0
		var b := a + 1.0 / 6.0
		var low := Vector3(0, -2.4 * (1.0 - 4.0 * a * a), a)
		var next := Vector3(0, -2.4 * (1.0 - 4.0 * b * b), b)
		_box(m, (low + next) * 0.5, Vector3(0.8, 0.15, 0.07), WOOD if i % 2 else WOOD_DARK)
		for side: float in [-0.8, 0.8]:
			var up := Vector3(side, 1.5, 0)
			m.quad(low + up, next + up, next + up + Vector3(0, 0.3, 0), low + up + Vector3(0, 0.3, 0), BONE, Vector3(signf(side), 0, 0))
	return m.mesh()
