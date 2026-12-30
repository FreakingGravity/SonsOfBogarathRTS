@tool
class_name WGDefenseMeshes
extends RefCounted
## What protects a town, built in code: the tower and its ballista, net cages, trenches, mines and the yard of the masons,
## and what flies out of them. Buildings are in metres, stand on the origin and turn their back (-Z) to the enemy.
## The ballista and its bolt point along +X.

const WOOD := WGTownMeshes.WOOD
const WOOD_DARK := WGTownMeshes.WOOD_DARK
const STONE := WGTownMeshes.STONE
const STONE_DARK := WGTownMeshes.STONE_DARK
const SOIL := WGTownMeshes.SOIL
const SOIL_LIGHT := WGTownMeshes.SOIL_LIGHT
const BONE := WGTownMeshes.BONE
const HIDE := WGTownMeshes.HIDE
const ROPE := Color("#d8c08a")
const SPORE := Color("#a45f98")
## How high the crew of a tower stands, in metres.
const DECK := 21.0
## How long a piece of a trench is.
const PART := 13.0


## One of the town buildings of 78_defenses.json, or null. "turret_base" is the turret without its ballista.
static func building(kind: String) -> WGPropMeshes:
	var m := WGPropMeshes.new()
	match kind:
		"mason": _mason(m)
		"turret_base": _tower(m)
		"turret":
			_tower(m)
			_ballista(m, Vector3(0, DECK, -1.0), Vector3(0.35, 0, -1.0).normalized())
		"net_cage": _cage(m)
		"mine": _mine(m)
		"trench":
			for i in 3:
				_trench(m, (i - 1) * PART)
		_: return null
	return m


static func _box(m: WGPropMeshes, middle: Vector3, half: Vector3, color: Color) -> void:
	WGLandmarks._block(m, middle, half, color)


# --- Buildings -----------------------------------------------------------------------------

## Four heavy squared legs on stones, a deck of planks, and sharpened logs towards the enemy.
static func _tower(m: WGPropMeshes) -> void:
	m.shadow(9.0, 26.0)
	m.cone(Vector3(0, -8, 0), 14.0, 12.8, 8.7, SOIL_LIGHT, 14, 0.05)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var foot := Vector3(x * 9.4, -5, z * 9.4)
			var top := Vector3(x * 7.8, DECK - 1.0, z * 7.8)
			m.beam(foot, top, 1.3, WOOD_DARK.lightened(0.05))
			for i in 3:
				m.chunk(Vector3(x * 9.4, 0.9, z * 9.4) + Vector3(cos(i * 2.1 + x), 0, sin(i * 2.1 + z)) * 1.9, Vector3(1.6, 1.5 - 0.25 * i, 1.7), STONE if i == 1 else STONE_DARK, i + int(x + z * 2.0) + 4, i * 1.9)
			# Rope where the braces meet the leg.
			m.rope(foot.lerp(top, 0.30), top - foot, 1.5, 3, ROPE, 0.3)
			m.rope(foot.lerp(top, 0.86), top - foot, 1.5, 4, ROPE, 0.3)
		m.beam(Vector3(x * 9.6, 2.6, -8.9), Vector3(x * 8.7, 17.0, 7.9), 0.62, WOOD)
		m.beam(Vector3(x * 9.0, 2.6, 8.9), Vector3(x * 8.1, 17.0, -7.9), 0.62, WOOD.darkened(0.08))
		# What carries the deck sticks out at both ends.
		m.beam(Vector3(x * 7.8, DECK - 1.9, -12.4), Vector3(x * 7.8, DECK - 1.9, 12.4), 0.85, WOOD_DARK)
	m.beam(Vector3(-8.9, 2.6, -9.6), Vector3(7.9, 17.0, -8.7), 0.62, WOOD)
	m.beam(Vector3(8.9, 2.6, -9.0), Vector3(-7.9, 17.0, -8.1), 0.62, WOOD.darkened(0.08))
	for i in 9:
		var z := -10.4 + i * 2.6
		var out := 11.0 + 0.7 * WGHash.unit(84, i)
		m.beam(Vector3(-out, DECK - 0.62, z), Vector3(11.0 + 0.7 * WGHash.unit(85, i), DECK - 0.62, z), 1.17, WOOD.darkened(0.07 * (i % 3)), Color("#d8a870"), 0.5)
	# The parapet: high in front, lower at the sides, open at the ladder.
	for i in 9:
		var x := -10.4 + i * 2.6
		var high := 4.8 if absf(x) > 4.0 else 3.0
		_stake(m, Vector3(x, DECK - 2.0, -11.4), high + 0.6 * WGHash.unit(86, i), 1.18, WOOD_DARK.lightened(0.08) if i % 2 else WOOD)
	m.beam(Vector3(-11.6, DECK + 0.9, -10.2), Vector3(11.6, DECK + 0.9, -10.2), 0.42, WOOD_DARK)
	for x: float in [-1.0, 1.0]:
		for y: float in [2.0, 4.4]:
			m.beam(Vector3(x * 11.0, DECK + y, -11.0), Vector3(x * 11.0, DECK + y - 0.3, 11.4), 0.42, WOOD)
		for z: float in [0.4, 10.8]:
			m.beam(Vector3(x * 11.0, DECK - 1.0, z), Vector3(x * 11.0, DECK + 5.4, z), 0.62, WOOD_DARK)
			m.rope(Vector3(x * 11.0, DECK + 4.2, z), Vector3.UP, 0.75, 2, ROPE, 0.24)
		# Hides on the rail, laced to it.
		for i in 3:
			var z := -9.8 + i * 3.1
			m.quad(Vector3(x * 11.6, DECK + 0.1 - 0.5 * (i % 2), z + 0.2), Vector3(x * 11.6, DECK + 0.3, z + 2.8), Vector3(x * 11.5, DECK + 4.6, z + 3.0), Vector3(x * 11.5, DECK + 4.6, z), [HIDE, HIDE.lightened(0.08), HIDE.darkened(0.1)][i], Vector3(x, 0, 0))
	for x: float in [-1.8, 1.8]:
		m.beam(Vector3(x, 0, 15.6), Vector3(x, DECK + 2.8, 11.4), 0.42, WOOD_DARK)
	for i in 9:
		var share := (i + 0.7) / 9.6
		m.beam(Vector3(-2.3, (DECK + 2.4) * share, 15.5 - 4.0 * share), Vector3(2.3, (DECK + 2.4) * share, 15.5 - 4.0 * share), 0.3, WOOD.lightened(0.1))


## A sharpened log.
static func _stake(m: WGPropMeshes, foot: Vector3, high: float, r: float, color: Color) -> void:
	m.cone(foot, r, r * 0.94, high, color, 7)
	m.cone(foot + Vector3(0, high, 0), r * 0.94, 0.0, 2.3, color.lightened(0.24), 7)


## A bow as wide as a hut on a post that turns.
static func _ballista(m: WGPropMeshes, at: Vector3, way: Vector3) -> void:
	var side := way.cross(Vector3.UP).normalized()
	var p := func(along: float, across: float, up: float) -> Vector3: return at + way * along + side * across + Vector3(0, up, 0)
	m.cone(p.call(0, 0, 0), 2.1, 1.0, 4.6, WOOD_DARK, 7)
	m.limb(p.call(-6.8, 0, 4.3), p.call(7.0, 0, 5.4), 1.15, WOOD, 6)
	# The arms, and the thick ropes that drive them.
	for s: float in [-1.0, 1.0]:
		m.cone(p.call(4.6, s * 1.9, 3.4), 0.95, 0.95, 3.8, ROPE, 7)
		m.limb(p.call(4.6, s * 1.6, 5.3), p.call(3.4, s * 5.4, 5.6), 0.72, BONE, 6)
		m.limb(p.call(3.4, s * 5.4, 5.6), p.call(0.6, s * 8.0, 5.7), 0.52, BONE.darkened(0.05), 6)
		m.limb(p.call(0.6, s * 8.0, 5.7), p.call(-3.8, 0, 5.4), 0.2, ROPE.lightened(0.2), 4)
		m.limb(p.call(-6.0, 0, 4.4), p.call(-6.4, s * 2.0, 3.2), 0.36, WOOD_DARK, 4)
	_box(m, p.call(4.6, 0, 7.3), Vector3(1.6, 0.5, 1.6), WOOD_DARK)
	m.limb(p.call(-3.6, 0, 6.0), p.call(8.4, 0, 6.8), 0.42, WOOD.lightened(0.18), 5)
	_tip(m, p.call(8.2, 0, 6.8), way, 1.0)


static func _tip(m: WGPropMeshes, at: Vector3, way: Vector3, s: float) -> void:
	var side := way.cross(Vector3.UP).normalized()
	var up := side.cross(way)
	var tip := at + way * 3.0 * s
	for i in 4:
		var turn := TAU * i / 4.0
		var a := (side * cos(turn) + up * sin(turn)) * 0.9 * s
		var b := (side * cos(turn + PI * 0.5) + up * sin(turn + PI * 0.5)) * 0.9 * s
		m.triangle(at + a, tip, at + b, a.normalized(), way, b.normalized(), Color("#6c7680") if i % 2 else Color("#4d5560"))


## A crate that holds a net wound tight between four bent poles.
static func _cage(m: WGPropMeshes) -> void:
	m.shadow(8.0, 18.0)
	m.cone(Vector3(0, -8, 0), 12.6, 11.6, 8.7, SOIL_LIGHT, 10, 0.08)
	_box(m, Vector3(0, 2.6, 0), Vector3(6.6, 2.4, 6.6), WOOD)
	for y: float in [0.9, 4.6]:
		_box(m, Vector3(0, y, 0), Vector3(7.0, 0.5, 7.0), WOOD_DARK)
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		var way := Vector3(cos(a), 0, sin(a))
		var knee := way * 11.0 + Vector3(0, 11.0, 0)
		var tip := way * 8.6 + Vector3(0, 19.0, 0)
		m.limb(way * 7.4 + Vector3(0, 3.0, 0), knee, 0.95, BONE, 6)
		m.limb(knee, tip, 0.72, BONE.darkened(0.05), 6)
		m.blob(tip, Vector3(1.5, 1.5, 1.5), STONE_DARK, 0.2, 6, 4)
		m.limb(way * 9.0 + Vector3(0, 5.6, 0), way * 4.0 + Vector3(0, 4.4, 0), 0.35, ROPE, 4)
	# The net sags into the middle.
	var at := func(x: int, y: int) -> Vector3:
		var p := Vector2(x, y) / 3.0
		return Vector3(p.x * 6.3, 18.4 - 8.6 * (1.0 - maxf(absf(p.x), absf(p.y))) - 1.6 * (1.0 - absf(p.x) * absf(p.y)), p.y * 6.3)
	for x in range(-3, 4):
		for y in range(-3, 4):
			if x < 3:
				m.limb(at.call(x, y), at.call(x + 1, y), 0.28, ROPE, 3)
			if y < 3:
				m.limb(at.call(x, y), at.call(x, y + 1), 0.28, ROPE, 3)
	for i in 3:
		m.blob(Vector3(9.0, 1.0, 3.0 + i * 2.6), Vector3(1.3, 1.1, 1.3), STONE if i % 2 else STONE_DARK, 0.3, 6, 4)


## One piece of a trench, PART metres long: a dark ditch between two banks, with stakes towards the enemy.
static func trench_part() -> ArrayMesh:
	var m := WGPropMeshes.new()
	_trench(m, 0.0)
	return m.mesh()


static func _trench(m: WGPropMeshes, x: float) -> void:
	var half := PART * 0.5 + 0.4
	m.quad(Vector3(x - half, 0.5, -5.0), Vector3(x + half, 0.5, -5.0), Vector3(x + half, 0.5, 5.0), Vector3(x - half, 0.5, 5.0), Color("#33241c"), Vector3.UP)
	m.quad(Vector3(x - half, 0.62, -1.8), Vector3(x + half, 0.62, -2.4), Vector3(x + half, 0.62, 2.2), Vector3(x - half, 0.62, 2.6), Color("#22181a"), Vector3.UP)
	for z: float in [-1.0, 1.0]:
		var top := 2.8 if z < 0.0 else 1.9
		var out := Vector3(0, 0.8, z).normalized()
		m.quad(Vector3(x - half, top, z * 6.4), Vector3(x + half, top, z * 6.4), Vector3(x + half, -1.5, z * 11.0), Vector3(x - half, -1.5, z * 11.0), SOIL_LIGHT, out)
		m.quad(Vector3(x - half, top, z * 6.4), Vector3(x + half, top, z * 6.4), Vector3(x + half, 0.3, z * 4.4), Vector3(x - half, 0.3, z * 4.4), SOIL, Vector3(0, 0.5, -z).normalized())
		for i in 3:
			m.blob(Vector3(x - 4.4 + i * 4.4, top - 0.2, z * (6.7 + 0.4 * (i % 2))), Vector3(2.0, 0.9, 1.2), SOIL_LIGHT.lightened(0.05 * (i % 2)), 0.35, 6, 3)
	for i in 4:
		var foot := Vector3(x - 4.9 + i * 3.25, 0.6, -7.0)
		var tip := foot + Vector3(0.6 * (i % 2) - 0.3, 5.0 + 0.6 * (i % 3), -4.6)
		m.limb(foot, tip, 0.5, WOOD if i % 2 else WOOD_DARK, 5)
		m.limb(tip, tip + (tip - foot).normalized() * 1.8, 0.42, WOOD.lightened(0.2), 5)


## A jar up to its neck in the ground, with a rag for those who should not step on it.
static func _mine(m: WGPropMeshes) -> void:
	m.cone(Vector3(0, -3, 0), 7.4, 5.0, 3.9, SOIL, 9, 0.2)
	m.blob(Vector3(0, 1.0, 0), Vector3(3.2, 1.6, 3.2), Color("#b5704a"), 0.05, 9, 5)
	m.cone(Vector3(0, 2.3, 0), 1.7, 2.0, 0.9, Color("#8a5f3c"), 8)
	m.blob(Vector3(0, 3.3, 0), Vector3(1.7, 0.9, 1.7), SPORE, 0.2, 7, 4)
	for i in 5:
		var a := TAU * i / 5.0
		m.blob(Vector3(cos(a) * 4.8, 0.9, sin(a) * 4.8), Vector3(0.9, 0.6, 0.9), SPORE.lightened(0.08 * (i % 2)) if i % 2 else SOIL_LIGHT, 0.3, 5, 3)
	m.limb(Vector3(4.6, 0, 3.4), Vector3(5.2, 8.6, 3.2), 0.36, WOOD_DARK, 4)
	for z: float in [-1.0, 1.0]:
		m.triangle(Vector3(5.2, 8.4, 3.2 + 0.05 * z), Vector3(9.0, 7.2, 3.8 + 0.05 * z), Vector3(5.1, 5.8, 3.2 + 0.05 * z), Vector3(0, 0, z), Vector3(0, 0, z), Vector3(0, 0, z), Color("#c04a2e"))


## Blocks, trunks, and a crane that lifts the one onto the other.
static func _mason(m: WGPropMeshes) -> void:
	m.shadow(13.0, 14.0)
	m.cone(Vector3(0, -10, 0), 18.6, 17.6, 10.8, SOIL_LIGHT, 12, 0.07)
	for i in 3:
		_box(m, Vector3(-10.4 + i * 4.6, 2.8, -8.4), Vector3(2.1, 2.1, 2.4), STONE if i % 2 else STONE.darkened(0.08))
	for i in 2:
		_box(m, Vector3(-8.2 + i * 4.6, 7.0, -8.6), Vector3(2.1, 2.1, 2.3), STONE.lightened(0.06 * i))
	# Trunks with fresh points.
	for i in 5:
		var spot := Vector3(-13.0, 1.8 + 2.6 * (i / 3), 1.0 + (i % 3) * 2.8 + 1.4 * (i / 3))
		m.limb(spot, spot + Vector3(12.0, 0, 0), 1.35, WOOD if i % 2 else WOOD_DARK, 7)
		m.limb(spot + Vector3(12.0, 0, 0), spot + Vector3(14.6, 0, 0), 0.95, WOOD.lightened(0.2), 7)
	# The crane.
	var top := Vector3(8.6, 22.0, -1.0)
	for foot: Vector3 in [Vector3(4.0, 0, -8.0), Vector3(14.0, 0, -5.0), Vector3(8.6, 0, 7.0)]:
		m.limb(foot, top, 0.95, WOOD_DARK, 6)
	m.limb(top + Vector3(-1.6, 0.6, 0), top + Vector3(1.6, 0.6, 0), 1.0, WOOD, 6)
	m.limb(top, Vector3(8.6, 11.6, -1.6), 0.26, ROPE, 4)
	_box(m, Vector3(8.6, 9.2, -1.6), Vector3(2.3, 1.9, 2.1), STONE.lightened(0.05))
	for x: float in [-1.0, 1.0]:
		m.limb(Vector3(8.6 + x * 2.35, 7.2, 0.7), Vector3(8.6, 11.8, -1.6), 0.2, ROPE, 4)
	# A half-cut block with a wedge in it.
	_box(m, Vector3(6.0, 2.2, 11.6), Vector3(3.2, 1.6, 2.2), STONE_DARK)
	m.cone(Vector3(6.4, 3.6, 11.6), 0.5, 0.9, 2.2, WOOD, 5)
	for i in 6:
		m.blob(Vector3(-2.0 + i * 2.3, 0.9, 13.4 + sin(i * 2.1) * 1.4), Vector3(0.9, 0.6, 0.8), STONE if i % 2 else STONE_DARK, 0.4, 5, 3)


# --- What moves ----------------------------------------------------------------------------

## The ballista of a tower by itself. It turns around the post at the origin.
static func ballista() -> ArrayMesh:
	var m := WGPropMeshes.new()
	_ballista(m, Vector3.ZERO, Vector3.RIGHT)
	return m.mesh()


## A bolt in the air, about ten metres long with its middle at the origin.
static func bolt() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.limb(Vector3(-5.0, 0, 0), Vector3(3.4, 0, 0), 0.55, WOOD.lightened(0.15), 5)
	_tip(m, Vector3(3.2, 0, 0), Vector3.RIGHT, 1.2)
	for i in 3:
		var out := Vector3(0, cos(TAU * i / 3.0), sin(TAU * i / 3.0))
		var n := out.cross(Vector3.RIGHT)
		m.triangle(Vector3(-5.2, 0, 0) + out * 1.8, Vector3(-2.0, 0, 0), Vector3(-5.0, 0, 0), n, n, n, Color("#c8743a"))
	return m.mesh()


## A net spread out flat, two units wide, with a stone in every corner.
static func net() -> ArrayMesh:
	var m := WGPropMeshes.new()
	for i in 7:
		var x := -1.0 + i / 3.0
		m.limb(Vector3(x, 0.12 * (1.0 - x * x), -1), Vector3(x, 0.12 * (1.0 - x * x), 1), 0.035, ROPE, 3)
		m.limb(Vector3(-1, 0.12 * (1.0 - x * x), x), Vector3(1, 0.12 * (1.0 - x * x), x), 0.035, ROPE, 3)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			m.blob(Vector3(x, -0.05, z), Vector3(0.14, 0.14, 0.14), STONE_DARK, 0.2, 6, 4)
	return m.mesh()


## What is left of a stretch of wall. One unit long along Z, like WGCityMeshes.wall().
static func rubble(kind: String) -> ArrayMesh:
	var m := WGPropMeshes.new()
	var wood := kind == "palisade"
	for i in 9:
		var z := -0.45 + i * 0.11
		var x := (WGHash.unit(81, i) - 0.5) * 9.0
		var tone := WGHash.unit(82, i)
		if wood:
			var tip := Vector3(x + 5.0 * (tone - 0.4), 1.6 + 1.6 * tone, z + 0.16 * (tone - 0.5))
			m.limb(Vector3(x - 1.5, 0.3, z), tip, 0.7, WOOD if i % 2 else WOOD_DARK, 4)
		else:
			_box(m, Vector3(x, 0.6 + tone, z), Vector3(1.4 + tone, 0.9 + tone * 0.6, 0.05), STONE.darkened(0.16 * tone))
	return m.mesh()


## The leaves of a gate, shut. Stands across the opening of WGCityMeshes.gate().
static func door() -> ArrayMesh:
	var m := WGPropMeshes.new()
	for i in 6:
		_box(m, Vector3(-5.0 + i * 2.0, 4.6, 0), Vector3(0.94, 5.0, 0.6), WOOD if i % 2 else WOOD.darkened(0.12))
	for y: float in [2.0, 7.0]:
		for z: float in [-1.0, 1.0]:
			_box(m, Vector3(0, y, z * 0.8), Vector3(5.8, 0.5, 0.3), WOOD_DARK)
	return m.mesh()


## A row of 20 numbers for something that points along way, for a MultiMesh of prop.gdshader. high is above the ground.
static func aimed(at: Vector2, high: float, way: Vector3, s: float, tint := Color.WHITE) -> PackedFloat32Array:
	var x := way.normalized()
	var z := x.cross(Vector3.UP).normalized() if absf(x.y) < 0.99 else Vector3.BACK
	var y := z.cross(x)
	return PackedFloat32Array([x.x * s, y.x * s, z.x * s, at.x, x.y * s, y.y * s, z.y * s, high, x.z * s, y.z * s, z.z * s, at.y,
		tint.r, tint.g, tint.b, 1.0, 1.0, 1.0, 0.0, 0.0])


## Where the pieces of a trench lie: how far each is from its middle, along its X axis.
static func parts(long: float) -> PackedFloat32Array:
	var n := maxi(roundi(long / PART), 1)
	var out := PackedFloat32Array()
	for i in n:
		out.append((i - (n - 1) * 0.5) * PART)
	return out
