@tool
class_name WGMakeMeshes
extends RefCounted
## Everything a nation makes and changes, see WGMakes: homes and what is added to them (in metres, door towards +Z),
## tools and weapons with their pieces (in the hand of a villager), and what a flood leaves behind.

const T := preload("res://addons/world_generator/view3d/wg_town_meshes.gd")
const FUR := Color("#8d6a4c")
const FUR_LIGHT := Color("#b8946c")
const MUD := Color("#8a5c3a")
const MUD_DARK := Color("#6a4429")
const CLAY := Color("#b5603c")
const SMOKE := Color("#b9b0a6")
const ICE := Color("#a9cfe0")
const CAP := Color("#a45f98")
const SPORE := Color("#7b4a92")
const REED := Color("#8f9a45")
const CORD := Color("#dcc79c")
const DUST := Color("#d9b56a")
const WATER := Color("#3f7ea3")

const GRIP := Vector3(0.27, 0.30, -0.16)
const TIP := Vector3(0.36, 0.98, 0.10)
## Where a piece for the head sits on a base, along the way from the grip to the tip.
const HEADS := {"hand_axe": 0.88, "hammer_stone": 0.90, "heavy_club": 0.98, "long_spear": 1.72}
## How high a nation on stilts lives, in metres.
const LIFT := 7.0


# --- Homes ---------------------------------------------------------------------------------

## The mesh of a home base, or null for those that look the way the nation builds.
static func home(id: String) -> ArrayMesh:
	match id:
		"hide_tent": return _tent()
		"mud_den": return _den()
	return null


## The same home without the stone it stands on, for a floor on stilts.
static func off_ground(from: ArrayMesh) -> ArrayMesh:
	var arrays := from.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i].y = maxf(points[i].y, 0.0)
	arrays[Mesh.ARRAY_VERTEX] = points
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


static func _tent() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(9.0, 18.0)
	m.cone(Vector3(0, -10, 0), 13.6, 12.6, 10.6, T.SOIL_LIGHT, 11, 0.08)
	var peak := Vector3(0.5, 17.6, -0.6)
	# Hides in two tones, sewn together, from the ground to where the poles cross.
	for i in 9:
		var a := T._way(i, 9, 0.5) * 11.4
		var b := T._way(i + 1, 9, 0.5) * 11.4
		var out := ((a + b) * 0.5 + Vector3(0, 6.5, 0)).normalized()
		var color := T.HIDE if i % 2 else T.HIDE_DARK.lightened(0.12)
		var mid := 0.52
		m.quad(a + Vector3(0, 0.4, 0), b + Vector3(0, 0.4, 0), b.lerp(peak, mid) * Vector3(0.93, 1, 0.93), a.lerp(peak, mid) * Vector3(0.93, 1, 0.93), color, out)
		m.triangle(a.lerp(peak, mid) * Vector3(0.93, 1, 0.93), b.lerp(peak, mid) * Vector3(0.93, 1, 0.93), peak, out, out, out, color.lightened(0.08))
		m.limb(a + Vector3(0, 0.2, 0), peak + (peak - a).normalized() * (4.4 + i % 3), 0.42, T.WOOD if i % 2 else T.WOOD_DARK, 5)
		m.blob(a * 1.06 + Vector3(0, 0.8, 0), Vector3(1.3, 1.0, 1.2), T.STONE if i % 2 else T.STONE_MID, 0.3, 6, 4)
	# The door flap is tied back, and a hand is painted beside it.
	m.triangle(Vector3(-3.4, 0.7, 11.5), Vector3(3.4, 0.7, 11.5), Vector3(0.1, 9.2, 6.9), Vector3.BACK, Vector3.BACK, Vector3.BACK, T.HOLE)
	m.triangle(Vector3(-3.4, 0.7, 11.8), Vector3(-6.0, 1.4, 11.6), Vector3(0.0, 9.6, 7.1), Vector3(0, 0.4, 0.9), Vector3(0, 0.4, 0.9), Vector3(0, 0.4, 0.9), T.HIDE.lightened(0.18))
	m.blob(Vector3(5.6, 5.0, 8.3), Vector3(1.2, 1.3, 0.5), Color("#b5402c"), 0.1, 7, 4)
	for i in 4:
		m.limb(Vector3(4.8 + i * 0.55, 5.8, 8.2), Vector3(4.5 + i * 0.75, 7.6 - 0.2 * absi(i - 1), 7.4), 0.24, Color("#b5402c"), 4)
	return m.mesh()


static func _den() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(12.0, 10.0)
	m.cone(Vector3(0, -10, 0), 16.0, 15.0, 10.8, MUD_DARK, 12, 0.08)
	m.cone(Vector3(0, 0.6, 0), 14.6, 12.6, 4.8, MUD, 12, 0.05)
	m.cone(Vector3(0, 5.2, 0), 12.8, 8.8, 3.8, MUD.lightened(0.06), 12, 0.05)
	m.cone(Vector3(0, 8.8, 0), 9.0, 3.2, 2.4, Color("#7d9f3f"), 11, 0.10)
	# Turf that slides off the roof.
	for i in 9:
		var way := T._way(i, 9, 0.3)
		m.blob(way * (8.4 + i % 3) + Vector3(0, 8.4 - 0.5 * (i % 3), 0), Vector3(2.9, 1.1, 2.6), Color("#8fae4a") if i % 2 else Color("#6f9238"), 0.22, 7, 4)
	# A round mouth of flat stones, with a stoop in front.
	m.blob(Vector3(0, 3.6, 12.4), Vector3(3.7, 3.9, 1.8), T.HOLE, 0.0, 10, 6)
	for i in 8:
		var a := PI * (i + 0.5) / 8.0
		m.blob(Vector3(cos(a) * 4.4, 3.2 + sin(a) * 4.4, 13.2), Vector3(1.25, 1.15, 1.3), T.STONE if i % 2 else T.STONE_DARK, 0.25, 6, 4)
	m.blob(Vector3(0, 0.5, 15.2), Vector3(4.4, 0.7, 2.2), T.STONE_MID, 0.15, 7, 3)
	for side: float in [-1.0, 1.0]:
		m.limb(Vector3(side * 5.2, 0, 13.6), Vector3(side * 3.6, 9.4, 11.0), 0.7, T.WOOD_DARK, 5)
	m.cone(Vector3(-4.2, 9.2, -2.6), 1.7, 1.3, 3.6, CLAY, 7, 0.08)
	m.cone(Vector3(-4.2, 12.6, -2.6), 1.5, 1.6, 0.5, T.HOLE, 7)
	return m.mesh()


## What a piece adds to any home, at the same place and turn, or null.
static func added(id: String) -> ArrayMesh:
	var m := WGPropMeshes.new()
	match id:
		"stilt_feet": _stilts(m)
		"fur_wall": _fur_wall(m)
		"smoke_pots": _pots(m)
		"deep_well": _well(m)
		_: return null
	return m.mesh()


## A floor at the height of LIFT with legs far enough down for any flood, and a ladder.
static func _stilts(m: WGPropMeshes) -> void:
	m.cone(Vector3(0, LIFT - 1.3, 0), 15.4, 15.6, 1.5, T.WOOD, 11, 0.03)
	for i in 7:
		var way := T._way(i, 7, 0.5)
		m.limb(way * 15.0 + Vector3(0, -24, 0), way * 13.6 + Vector3(0, LIFT + 1.8, 0), 0.95, T.WOOD_DARK if i % 2 else T.WOOD.darkened(0.12), 6)
		var next := T._way(i + 1, 7, 0.5)
		m.limb(way * 14.6 + Vector3(0, 0.6, 0), next * 14.0 + Vector3(0, LIFT - 1.2, 0), 0.42, T.WOOD, 4)
		m.blob(way * 14.0 + Vector3(0, LIFT - 1.2, 0), Vector3(1.3, 0.6, 1.3), CORD, 0.0, 6, 3)
	for i in 9:
		var x := -12.0 + i * 3.0
		var far := sqrt(15.0 * 15.0 - x * x)
		m.limb(Vector3(x, LIFT + 0.25, -far), Vector3(x, LIFT + 0.25, far), 0.22, T.WOOD_DARK, 4)
	for side: float in [-1.0, 1.0]:
		m.limb(Vector3(side * 1.7, -3.0, 21.0), Vector3(side * 1.6, LIFT + 2.2, 15.0), 0.45, T.WOOD, 5)
	for i in 4:
		m.limb(Vector3(-2.1, 0.2 + i * 1.9, 18.9 - i * 1.15), Vector3(2.1, 0.3 + i * 1.9, 18.9 - i * 1.15), 0.34, T.BONE, 4)


static func _fur_wall(m: WGPropMeshes) -> void:
	for i in 22:
		var way := T._way(i, 22, 0.0)
		if way.z > 0.88:
			continue
		var side := Vector3.UP.cross(way).normalized()
		var color := [FUR, FUR_LIGHT, FUR.darkened(0.18)][i % 3] as Color
		for row in 2:
			var top := way * (13.0 - row * -0.7) + Vector3(0, 9.4 - row * 3.9, 0)
			var foot := way * (14.0 - row * -0.6) + Vector3(0, 4.6 - row * 4.2 + 0.5 * (i % 2), 0)
			m.quad(top - side * 2.0, top + side * 2.0, foot + side * 2.1, foot - side * 2.1, color.lightened(0.06 * row), (way + Vector3(0, 0.2, 0)).normalized())
			for k in 3:
				# The ends hang down in tufts.
				var at := foot + side * (-1.4 + k * 1.4)
				m.triangle(at - side * 0.7, at + side * 0.7, at + way * 0.5 + Vector3(0, -1.5, 0), way, way, way, color.darkened(0.12))
	for i in 11:
		var a := T._way(i, 11, 0.5) * 13.5
		var b := T._way(i + 1, 11, 0.5) * 13.5
		if a.z < 11.8 and b.z < 11.8:
			m.limb(a + Vector3(0, 9.3, 0), b + Vector3(0, 9.3, 0), 0.4, CORD, 4)


## Three clay pots on a rope between two poles, smoking.
static func _pots(m: WGPropMeshes) -> void:
	for side: float in [-1.0, 1.0]:
		m.limb(Vector3(side * 13.6, -3, 9.0), Vector3(side * 12.2, 21.5, 7.6), 0.62, T.WOOD_DARK, 5)
		m.blob(Vector3(side * 12.2, 21.6, 7.6), Vector3(1.1, 0.9, 1.1), T.BONE, 0.1, 6, 4)
	for i in 4:
		var y := [20.6, 18.4, 18.4, 20.6]
		if i < 3:
			m.limb(Vector3(-12.2 + i * 8.1, y[i], 7.6), Vector3(-4.1 + i * 8.1, y[i + 1], 7.6), 0.24, CORD, 4)
	for i in 3:
		var at := Vector3(-7.6 + i * 7.6, 14.2 - 0.9 * (i % 2), 7.8)
		m.limb(at + Vector3(0, 2.6, 0), at + Vector3(0, 4.9 + 0.6 * (i % 2), -0.2), 0.2, CORD, 4)
		m.cone(at + Vector3(0, -1.4, 0), 1.1, 2.1, 2.0, CLAY, 8)
		m.cone(at + Vector3(0, 0.6, 0), 2.1, 1.4, 1.5, CLAY.lightened(0.1), 8)
		m.cone(at + Vector3(0, 2.05, 0), 1.3, 1.1, 0.35, T.EMBER, 7)
		for k in 3:
			m.blob(at + Vector3(0.7 * k - 0.4 + 0.5 * (i % 2), 4.0 + k * 2.7, -0.7 * k), Vector3(1.2, 1.1, 1.2) * (1.0 + k * 0.35), SMOKE.lightened(0.10 * k), 0.2, 7, 4)


static func _well(m: WGPropMeshes) -> void:
	var at := Vector3(11.5, 0, 12.5)
	m.cone(at + Vector3(0, -8, 0), 5.0, 4.6, 8.6, T.SOIL_LIGHT, 9, 0.06)
	for ring in 2:
		for i in 8:
			var way := T._way(i, 8, 0.5 * ring)
			m.blob(at + way * 3.4 + Vector3(0, 1.0 + ring * 1.4, 0), Vector3(1.35, 0.85, 1.2), [T.STONE, T.STONE_MID, T.STONE_DARK][(i + ring) % 3], 0.22, 6, 4)
	m.cone(at + Vector3(0, 1.7, 0), 2.7, 2.7, 0.3, WATER, 9)
	for side: float in [-1.0, 1.0]:
		m.limb(at + Vector3(side * 3.9, 0, 0), at + Vector3(side * 3.3, 9.0, 0), 0.5, T.WOOD_DARK, 5)
	m.limb(at + Vector3(-4.4, 8.6, 0), at + Vector3(4.6, 8.8, 0), 0.55, T.WOOD, 6)
	m.limb(at + Vector3(0.3, 8.6, 0), at + Vector3(0.3, 5.0, 0), 0.16, CORD, 4)
	m.cone(at + Vector3(0.3, 3.4, 0), 0.8, 1.1, 1.7, T.HIDE_DARK, 7)


## Broken poles, wet hides and mud, for a building twelve metres wide.
static func ruin() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(8.0, 4.0)
	m.cone(Vector3(0, -10, 0), 13.6, 12.4, 10.4, MUD_DARK, 11, 0.12)
	for i in 9:
		var way := T._way(i, 9, 0.4)
		var foot := way * (6.0 + 3.6 * WGHash.unit(98, i)) + Vector3(0, 0.2, 0)
		var lean := Vector3(WGHash.unit(98, i, 1) - 0.5, 0, WGHash.unit(98, i, 2) - 0.5) * 11.0
		m.limb(foot, foot + lean + Vector3(0, 1.0 + 6.0 * WGHash.unit(98, i, 3), 0), 0.75, [T.BONE.darkened(0.12), T.WOOD_DARK, T.WOOD.darkened(0.2)][i % 3], 5)
	m.blob(Vector3(-2.4, 0.8, 1.4), Vector3(6.4, 1.7, 4.6), T.HIDE_DARK.darkened(0.15), 0.35, 9, 4)
	m.blob(Vector3(4.4, 0.7, -2.6), Vector3(4.2, 1.4, 3.6), T.HIDE.darkened(0.22), 0.35, 8, 4)
	for i in 7:
		var way := T._way(i, 7, 0.1)
		m.blob(way * (9.0 + i % 3) + Vector3(0, 0.6, 0), Vector3(1.8, 1.1, 1.5), T.STONE_DARK if i % 2 else T.STONE_MID, 0.3, 6, 4)
	m.cone(Vector3(1.5, 0.35, 6.4), 3.6, 3.4, 0.2, WATER.darkened(0.2), 9, 0.1)
	return m.mesh()


## A raft for an army, one unit wide.
static func raft() -> ArrayMesh:
	var m := WGPropMeshes.new()
	for i in 7:
		var x := -0.45 + i * 0.15
		var out := 0.52 + 0.05 * (i % 3)
		m.limb(Vector3(x, 0, -out), Vector3(x, 0.01, out), 0.085, T.WOOD if i % 2 else T.WOOD_DARK, 6)
	for z: float in [-0.32, 0.32]:
		m.limb(Vector3(-0.54, 0.09, z), Vector3(0.54, 0.09, z), 0.035, CORD, 4)
	return m.mesh()


# --- Tools and weapons ---------------------------------------------------------------------

static func _on(t: float, side := 0.0, face := 0.0) -> Vector3:
	var a := axis()
	return GRIP.lerp(TIP, t) + a[1] * side + a[2] * face


## Along the handle, to the side of it, and where the edge points.
static func axis() -> Array[Vector3]:
	var up := (TIP - GRIP).normalized()
	var face := (Vector3.FORWARD - up * Vector3.FORWARD.dot(up)).normalized()
	return [up, up.cross(face), face]


## A blade: a wedge from its thick back at a point to an edge, high along the first way and long along the second.
static func _wedge(m: WGPropMeshes, at: Vector3, up: Vector3, out: Vector3, long: float, back: float, edge: float, thick: float, color: Color) -> void:
	var side := up.cross(out).normalized() * thick * 0.5
	var a := at - up * back * 0.5
	var b := at + up * back * 0.5
	var c := at + out * long + up * edge * 0.5
	var d := at + out * long - up * edge * 0.5
	for s: float in [-1.0, 1.0]:
		m.quad(a + side * s, b + side * s, c, d, color if s > 0.0 else color.darkened(0.1), (side * s * 8.0 + out * 0.2).normalized())
	m.quad(a - side, a + side, b + side, b - side, color.darkened(0.15), -out)
	m.triangle(b - side, b + side, c, up, up, up, color.lightened(0.1))
	m.triangle(a - side, a + side, d, -up, -up, -up, color.darkened(0.2))


static func _spike(m: WGPropMeshes, from: Vector3, way: Vector3, r: float, long: float, color: Color, sides := 6) -> void:
	var up := way.normalized()
	var x := up.cross(Vector3.RIGHT if absf(up.x) < 0.8 else Vector3.UP).normalized()
	var z := up.cross(x)
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var na := x * cos(a) + z * sin(a)
		var nb := x * cos(b) + z * sin(b)
		m.triangle(from + na * r, from + nb * r, from + up * long, na, nb, (na + nb).normalized(), color if i % 2 else color.lightened(0.08))


static func _lashing(m: WGPropMeshes, t: float, r: float, color := CORD) -> void:
	for i in 3:
		m.limb(_on(t + i * 0.045 - 0.02), _on(t + i * 0.045 + 0.015), r, color if i % 2 == 0 else color.darkened(0.15), 7)


## Puts a tool or a weapon with its pieces into the hand of somebody. made is { base, parts }.
static func hold(m: WGPropMeshes, made: Dictionary, people: WGPeople) -> void:
	var from := m.points.size()
	_base(m, made.base, made.parts.get("head", ""))
	for slot: String in made.parts:
		if slot != "bag":
			_piece(m, made.parts[slot], made.base)
	people.fit(m, from, "hand")
	if made.parts.has("bag"):
		from = m.points.size()
		_piece(m, made.parts.bag, made.base)
		people.fit(m, from, "flank")


static func held(made: Dictionary, people: WGPeople) -> ArrayMesh:
	var m := WGPropMeshes.new()
	hold(m, made, people)
	return WGCreatureMesh.mesh_of(people.arrays(m))


## A name for a tool or a weapon with these pieces, or "" for none.
static func key_of(made: Dictionary) -> String:
	if made.get("base", "") == "":
		return ""
	var parts: Array = made.parts.values()
	parts.sort()
	return "%s+%s" % [made.base, "+".join(parts)]


static func _base(m: WGPropMeshes, id: String, head := "") -> void:
	var a := axis()
	match id:
		"hand_axe":
			m.limb(_on(-0.12), _on(1.02), 0.032, T.WOOD_DARK, 6)
			if head == "":
				_wedge(m, _on(0.86, 0, -0.06), a[0], a[2], 0.27, 0.15, 0.25, 0.10, T.STONE)
			_lashing(m, 0.80, 0.055)
		"digging_stick":
			m.limb(_on(-0.42), _on(1.24), 0.034, T.WOOD, 6)
			_spike(m, _on(-0.40), -a[0], 0.045, 0.20, T.WOOD_DARK.darkened(0.25))
			m.limb(_on(1.22, -0.13), _on(1.26, 0.13), 0.034, T.WOOD_DARK, 6)
			_lashing(m, 1.16, 0.05)
			m.limb(_on(0.10, 0, 0), _on(0.12, 0, 0.14), 0.026, T.WOOD_DARK, 5)
		"hammer_stone":
			m.limb(_on(-0.08), _on(0.94), 0.034, T.WOOD_DARK, 6)
			if head == "":
				m.blob(_on(0.94, 0, 0.02), Vector3(0.125, 0.115, 0.155), T.STONE_MID, 0.14, 9, 6)
				m.blob(_on(0.94, 0, 0.13), Vector3(0.07, 0.07, 0.06), T.STONE.lightened(0.12), 0.1, 7, 4)
			_lashing(m, 0.76, 0.055)
		"heavy_club":
			m.limb(_on(-0.06), _on(0.5), 0.038, T.WOOD_DARK, 6)
			m.limb(_on(0.40), _on(0.98), 0.092, T.WOOD, 8)
			m.blob(_on(1.02), Vector3(0.125, 0.115, 0.125), T.WOOD.lightened(0.08), 0.14, 8, 5)
			m.blob(_on(0.72, 0.075, 0.03), Vector3(0.035, 0.045, 0.035), T.WOOD_DARK, 0.0, 6, 4)
		"long_spear":
			m.limb(_on(-0.42), _on(1.66), 0.027, T.WOOD, 6)
			if head == "":
				_spike(m, _on(1.60), a[0], 0.062, 0.30, T.STONE, 5)
			_lashing(m, 1.52, 0.044)
		"throwing_stick":
			m.limb(_on(-0.10), _on(0.52, 0, 0.09), 0.036, T.WOOD.lightened(0.08), 6)
			m.limb(_on(0.50, 0, 0.09), _on(1.02, 0, -0.14), 0.044, T.WOOD.lightened(0.14), 6)
			m.blob(_on(0.51, 0, 0.09), Vector3.ONE * 0.05, T.WOOD, 0.0, 7, 4)
			for i in 2:
				m.limb(_on(0.70 + i * 0.12, 0, 0.005 - i * 0.055), _on(0.735 + i * 0.12, 0, -0.01 - i * 0.055), 0.049, Color("#b5402c"), 7)


static func _piece(m: WGPropMeshes, id: String, base: String) -> void:
	var a := axis()
	var t := float(HEADS.get(base, 0.9))
	match id:
		"cap_knife":
			var at := _on(t - 0.04, 0, -0.04)
			_wedge(m, at, a[0], a[2], 0.20, 0.13, 0.30, 0.07, CAP)
			_wedge(m, at + a[2] * 0.19 + a[0] * 0.10, a[2], a[0], 0.20, 0.10, 0.02, 0.05, CAP.lightened(0.18))
			m.blob(at - a[2] * 0.02, Vector3(0.075, 0.07, 0.075), T.BONE, 0.1, 7, 4)
		"fish_hook":
			var last := _on(t - 0.05)
			for i in 7:
				# Up, over and back down to a barb.
				var turn := lerpf(PI, -0.45, (i + 1) / 7.0)
				var next := _on(t + 0.10) + a[2] * (0.15 + cos(turn) * 0.15) + a[0] * sin(turn) * 0.19
				m.limb(last, next, 0.036 - i * 0.002, T.BONE if i % 2 else T.BONE.darkened(0.06), 6)
				last = next
			_spike(m, last, -a[0] - a[2] * 0.25, 0.045, 0.13, T.BONE.lightened(0.05))
			_spike(m, last + a[0] * 0.04, -a[2] * 0.9 + a[0] * 0.5, 0.026, 0.09, T.BONE)
			_lashing(m, t - 0.10, 0.052)
		"ice_tooth":
			_spike(m, _on(t - 0.03), a[0] + a[2] * 0.12, 0.085, 0.36, ICE, 5)
			for i in 4:
				var way := (a[1] * cos(i * TAU / 4.0 + 0.6) + a[2] * sin(i * TAU / 4.0 + 0.6)).normalized()
				_spike(m, _on(t - 0.10) + way * 0.05, way + a[0] * 0.5, 0.05, 0.17 + 0.03 * (i % 2), ICE.darkened(0.08 * (i % 2)), 5)
		"fur_mittens":
			for side: float in [-1.0, 1.0]:
				var at := GRIP * Vector3(side, 1, 1)
				m.blob(at, Vector3(0.105, 0.115, 0.115), T.BONE.darkened(0.12), 0.10, 8, 5)
				m.blob(at + Vector3(-side * 0.075, 0.035, -0.03), Vector3(0.045, 0.055, 0.045), T.BONE.darkened(0.16), 0.05, 6, 4)
				for i in 8:
					var way := T._way(i, 8)
					m.blob(at + way * 0.095 + Vector3(0, 0.10, 0.05), Vector3(0.045, 0.05, 0.045), FUR if i % 2 else FUR_LIGHT, 0.2, 5, 3)
		"spore_bag":
			var at := _on(-0.10, 0.06, 0.05) + Vector3(0, -0.10, 0)
			m.limb(_on(0.02), at + Vector3(0, 0.10, 0), 0.014, CORD, 4)
			m.blob(at, Vector3(0.095, 0.11, 0.095), SPORE, 0.10, 8, 6)
			m.cone(at + Vector3(0, 0.08, 0), 0.05, 0.07, 0.06, SPORE.lightened(0.15), 7)
			for i in 4:
				m.blob(at + T._way(i, 4, 0.3) * 0.075 + Vector3(0, 0.02 * (i % 3) - 0.02, 0), Vector3.ONE * 0.026, Color("#e6a5e0"), 0.0, 6, 4)
				m.blob(at + Vector3(0.05 * i - 0.07, 0.20 + 0.05 * (i % 3), 0.03 * (i % 2)), Vector3.ONE * (0.022 + 0.006 * (i % 2)), Color("#c987d2"), 0.1, 5, 3)
		"dust_cloth":
			var on := 1.38 if base == "long_spear" else 0.30
			_lashing(m, on, 0.056, DUST)
			for i in 3:
				var from := _on(on + 0.04)
				var way := (Vector3(0.35 - 0.35 * i, -0.25 - 0.10 * i, 1.0)).normalized()
				var side := way.cross(Vector3.UP).normalized() * 0.055
				var mid := from + way * 0.19 + Vector3(0, 0.03, 0)
				var end := from + way * (0.36 - 0.04 * i) + Vector3(0, -0.05, 0)
				m.quad(from - side * 0.5, from + side * 0.5, mid + side, mid - side, DUST.darkened(0.1 * i), Vector3(0, 1, 0.1).normalized())
				m.quad(mid - side, mid + side, end + side * 0.6, end - side * 0.4, DUST.darkened(0.1 * i + 0.05), Vector3(0, 1, 0.1).normalized())
		"water_skin":
			var at := Vector3(-0.23, 0.27, 0.02)
			m.blob(at, Vector3(0.085, 0.125, 0.115), T.HIDE_DARK, 0.08, 9, 6)
			m.blob(at + Vector3(-0.02, 0.0, 0.0), Vector3(0.075, 0.09, 0.07), T.HIDE, 0.08, 7, 5)
			m.cone(at + Vector3(0, 0.10, -0.03), 0.045, 0.028, 0.07, T.HIDE_DARK, 7)
			m.cone(at + Vector3(0, 0.165, -0.03), 0.032, 0.026, 0.035, T.BONE, 6)
			m.limb(at + Vector3(0, 0.12, 0.03), at + Vector3(0.10, 0.22, 0.05), 0.014, CORD, 4)
		"reed_raft":
			for i in 7:
				var way := Vector3(cos(i * TAU / 6.0), sin(i * TAU / 6.0), 0) * (0.062 if i < 6 else 0.0)
				m.limb(Vector3(-0.23, 0.30, -0.23 + 0.02 * (i % 3)) + way, Vector3(-0.23, 0.31, 0.27 + 0.03 * (i % 2)) + way, 0.034, REED if i % 2 else REED.darkened(0.18), 6)
			for z: float in [-0.10, 0.14]:
				m.limb(Vector3(-0.23, 0.30, z - 0.016), Vector3(-0.23, 0.30, z + 0.016), 0.103, CORD, 9)


# --- Pictures ------------------------------------------------------------------------------

## The mesh for the picture of a base, a piece, or a rare item that has to do with world cards.
static func picture(b: Dictionary, habit := "crowd", age := 0) -> ArrayMesh:
	var m := WGPropMeshes.new()
	if b.id in ["second_pebble", "loud_opinion"]:
		_item(m, b.id)
		return m.mesh()
	if b.has("slots"):
		if b.for == "home":
			var out := home(b.id)
			return out if out else WGCityMeshes.hut(habit, age)
		_base(m, b.id)
		return m.mesh()
	if b.for == "home":
		return added(b.id)
	var on: String = {"head": "hammer_stone" if b.for == "tool" else "heavy_club"}.get(b.slot, "")
	if b.slot == "head":
		# A head alone, on a stump of its handle.
		m.limb(_on(0.62), _on(0.93), 0.04, T.WOOD_DARK, 6)
	elif b.slot in ["grip", "charm"]:
		m.limb(_on(-0.2), _on(0.62), 0.036, T.WOOD, 6)
	_piece(m, b.id, on)
	return m.mesh()


static func _item(m: WGPropMeshes, id: String) -> void:
	if id == "second_pebble":
		m.blob(Vector3(0, 0.02, 0), Vector3(0.95, 0.05, 0.62), T.HIDE, 0.16, 11, 3)
		for side: float in [-1.0, 1.0]:
			m.blob(Vector3(side * 0.40, 0.26, 0.05 * side), Vector3(0.32, 0.24, 0.28), T.STONE.lightened(0.12) if side < 0.0 else Color("#8a6aa8"), 0.12, 10, 7)
			m.limb(Vector3(side * 0.40 - 0.10, 0.36, 0.28), Vector3(side * 0.40 + 0.12, 0.30, 0.30), 0.022, T.BONE, 4)
	else:
		# A horn that is mostly mouth, on a stick.
		var last := Vector3(-0.75, 0.30, 0)
		for i in 6:
			var next := Vector3(-0.75 + (i + 1) * 0.20, 0.30 + 0.018 * i * i, 0.02 * i)
			m.limb(last, next, 0.06 + i * 0.045, T.BONE if i % 2 else T.BONE.darkened(0.10), 9)
			last = next
		m.blob(last + Vector3(0.05, 0.02, 0), Vector3(0.10, 0.36, 0.36), CLAY, 0.05, 10, 6)
		m.blob(last + Vector3(0.12, 0.02, 0.02), Vector3(0.07, 0.27, 0.27), T.HOLE, 0.0, 10, 6)
		for i in 3:
			m.limb(last + Vector3(0.28, 0.30 - i * 0.28, 0.1), last + Vector3(0.44, 0.38 - i * 0.36, 0.1), 0.03, T.EMBER, 5)
