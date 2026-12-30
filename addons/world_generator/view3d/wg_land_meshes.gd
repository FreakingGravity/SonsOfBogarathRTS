@tool
class_name WGLandMeshes
extends RefCounted
## What stands out in the land: new hearths, what is built on deposits, and what claims and guards a border. Also the
## deposits themselves and heaps of the rare goods. Made the same way as WGTownMeshes and in the same measures: buildings
## are in metres and stand on the origin with their front towards +Z.

const FLINT := Color("#4f6f86")
const FLINT_DARK := Color("#34495c")
const FLINT_EDGE := Color("#9fbccb")
const STONE := WGTownMeshes.STONE
const STONE_DARK := WGTownMeshes.STONE_DARK
const STONE_MID := WGTownMeshes.STONE_MID
const WOOD := WGTownMeshes.WOOD
const WOOD_DARK := WGTownMeshes.WOOD_DARK
const STRAW := WGTownMeshes.STRAW
const HIDE := WGTownMeshes.HIDE
const HIDE_DARK := WGTownMeshes.HIDE_DARK
const BONE := WGTownMeshes.BONE
const HOLE := WGTownMeshes.HOLE
const EMBER := WGTownMeshes.EMBER
const SOIL := WGTownMeshes.SOIL
const SOIL_LIGHT := WGTownMeshes.SOIL_LIGHT
const THORN := Color("#5d6a35")
const GRASS := Color("#7d9f3f")


## One of the buildings, or null for a kind that is not from here.
static func building(kind: String) -> ArrayMesh:
	match kind:
		"new_hearth": return _new_hearth()
		"flint_pit": return _flint_pit()
		"hunting_lodge": return _hunting_lodge()
		"bone_dig": return _bone_dig()
		"watch_fire": return _watch_fire()
		"thorn_fence": return _thorn_fence()
		"war_camp": return _war_camp()
		"ancestor_mound": return _ancestor_mound()
	return null


## The cloth that flies at a building, in white for the color of the nation, or null.
static func cloth(kind: String) -> ArrayMesh:
	var m := WGPropMeshes.new()
	match kind:
		"new_hearth":
			m.quad(Vector3(-12.2, 27.8, -8.8), Vector3(-2.6, 28.2, -8.8), Vector3(-3.4, 17.0, -8.4), Vector3(-12.2, 18.6, -8.4), Color.WHITE, Vector3.BACK)
			m.quad(Vector3(-2.6, 28.2, -9.2), Vector3(-12.2, 27.8, -9.2), Vector3(-12.2, 18.6, -9.4), Vector3(-3.4, 17.0, -9.4), Color("#d8d8d8"), Vector3.FORWARD)
		"watch_fire":
			m.quad(Vector3(-2.6, 21.0, 6.7), Vector3(2.6, 21.0, 6.7), Vector3(2.0, 14.4, 6.9), Vector3(-2.0, 13.4, 6.9), Color.WHITE, Vector3.BACK)
		"war_camp":
			m.quad(Vector3(0.4, 22.6, -15), Vector3(9.0, 21.0, -14.6), Vector3(8.2, 15.4, -14.6), Vector3(0.4, 14.8, -15), Color.WHITE, Vector3.BACK)
			m.quad(Vector3(9.0, 21.0, -14.8), Vector3(0.4, 22.6, -15.2), Vector3(0.4, 14.8, -15.2), Vector3(8.2, 15.4, -14.8), Color("#d8d8d8"), Vector3.FORWARD)
		_:
			return null
	return m.mesh()


static func _way(i: int, of: int, turn := 0.0) -> Vector3:
	return WGTownMeshes._way(i, of, turn)


static func _fire(m: WGPropMeshes, at: Vector3, s: float) -> void:
	for i in 5:
		m.cone(at + _way(i, 5) * 1.2 * s, 1.3 * s, 0.0, (3.6 + 1.8 * (i % 3)) * s, [EMBER, Color("#ffd05a"), Color("#e8622a")][i % 3], 5, 0.1)


static func _shard(m: WGPropMeshes, at: Vector3, r: float, high: float, lean: float) -> void:
	var tip := at + Vector3(cos(lean), 0, sin(lean)) * high * 0.35 + Vector3(0, high, 0)
	m.limb(at, at.lerp(tip, 0.6), r, FLINT, 5)
	m.cone(at.lerp(tip, 0.55), r * 0.95, 0.0, high * 0.5, FLINT_EDGE, 5, 0.1)


## A smaller fire than the first one, with a cart that has come a long way and a pole with the color of the nation.
static func _new_hearth() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(16.0, 14.0)
	m.cone(Vector3(0, -12, 0), 26.0, 24.0, 13.0, SOIL_LIGHT, 13, 0.08)
	m.cone(Vector3(0, 1, 0), 23.0, 20.5, 0.8, Color("#c49a62"), 13, 0.06)
	for i in 9:
		m.blob(_way(i, 9) * 6.0 + Vector3(0, 2.0, 0), Vector3(2.1, 1.8, 2.0), [STONE, STONE_MID, STONE_DARK][i % 3], 0.3, 7, 4)
	m.cone(Vector3(0, 1.4, 0), 4.6, 4.2, 0.8, HOLE, 9)
	_fire(m, Vector3(0, 2, 0), 1.2)
	# A tall pole with a cloth that everybody can see from the old town.
	m.limb(Vector3(-13, 0, -9), Vector3(-12.4, 30, -9), 0.9, WOOD_DARK, 6)
	m.limb(Vector3(-12.6, 28, -9), Vector3(-2.0, 28.6, -9), 0.6, WOOD, 5)
	# The cart they came with.
	var at := Vector3(12.5, 1.6, -6.5)
	m.limb(at + Vector3(-4, 3, -3), at + Vector3(5, 3, -3), 0.8, WOOD_DARK, 5)
	m.limb(at + Vector3(-4, 3, 3), at + Vector3(5, 3, 3), 0.8, WOOD_DARK, 5)
	for i in 5:
		m.limb(at + Vector3(-3.4 + i * 2.0, 3.6, -3.4), at + Vector3(-3.4 + i * 2.0, 3.6, 3.4), 0.95, WOOD if i % 2 else WOOD.lightened(0.08), 5)
	for z: float in [-3.8, 3.8]:
		for i in 9:
			m.limb(at + Vector3(cos(TAU * i / 9.0) * 3.0, 3.0 + sin(TAU * i / 9.0) * 3.0, z), at + Vector3(cos(TAU * (i + 1) / 9.0) * 3.0, 3.0 + sin(TAU * (i + 1) / 9.0) * 3.0, z), 0.55, WOOD_DARK, 4)
		m.limb(at + Vector3(-2.6, 3, z), at + Vector3(2.6, 3, z), 0.35, WOOD, 4)
		m.limb(at + Vector3(0, 0.4, z), at + Vector3(0, 5.6, z), 0.35, WOOD, 4)
	m.blob(at + Vector3(-1.4, 6.0, 0), Vector3(2.4, 2.0, 2.4), HIDE, 0.15)
	m.blob(at + Vector3(2.4, 5.6, 0.6), Vector3(2.0, 1.7, 2.0), HIDE_DARK, 0.15)
	# Two tents until there are huts.
	for one: Array in [[Vector3(11, 1, 10), 0.6], [Vector3(-12, 1, 9), -0.5]]:
		_tent(m, one[0], one[1], 5.6, 8.4, HIDE)
	return m.mesh()


## A pointed tent with its door towards +Z, turned a little.
static func _tent(m: WGPropMeshes, at: Vector3, turn: float, r: float, high: float, color: Color) -> void:
	m.cone(at, r, 0.7, high, color, 8, 0.05)
	m.cone(at, r * 1.04, r * 0.86, high * 0.16, color.darkened(0.2), 8, 0.05)
	for i in 4:
		var way := _way(i, 4, 0.3)
		m.limb(at + way * 0.5 + Vector3(0, high * 0.92, 0), at - way * 1.2 + Vector3(0, high * 1.2, 0), 0.32, WOOD_DARK, 4)
	var out := Vector3(sin(turn), 0, cos(turn))
	var side := Vector3(out.z, 0, -out.x)
	m.triangle(at + out * r * 1.02 - side * r * 0.36, at + out * r * 1.02 + side * r * 0.36, at + out * r * 0.5 + Vector3(0, high * 0.56, 0), out, out, out, HOLE)


## A stepped hole in the ground with shards of flint around it and a hoist over it.
static func _flint_pit() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(12.0, 12.0)
	m.cone(Vector3(0, -10, 0), 18.5, 16.5, 12.5, SOIL_LIGHT, 11, 0.1)
	m.cone(Vector3(0, 2.4, 0), 13.4, 12.4, 1.2, SOIL, 11, 0.08)
	m.cone(Vector3(0, 3.5, 0), 9.6, 9.2, 0.3, HOLE, 10)
	for i in 8:
		_shard(m, _way(i, 8, 0.2) * (13.6 + (i % 3)) + Vector3(0, 1.4, 0), 1.7 + 0.4 * (i % 2), 5.0 + 2.0 * (i % 3), i * 0.9)
	for x: float in [-10.5, 10.5]:
		m.limb(Vector3(x, 0, -3.5), Vector3(x * 0.9, 16.4, 0), 1.0, WOOD_DARK, 6)
		m.limb(Vector3(x, 0, 3.5), Vector3(x * 0.9, 16.4, 0), 1.0, WOOD, 6)
	m.limb(Vector3(-11.5, 16, 0), Vector3(11.5, 16, 0), 1.1, WOOD, 7)
	m.limb(Vector3(1.5, 15.6, 0), Vector3(1.5, 7.0, 0), 0.32, STRAW, 4)
	m.cone(Vector3(1.5, 4.4, 0), 1.6, 2.5, 3.0, STRAW.darkened(0.15), 8, 0.05)
	for i in 4:
		m.blob(Vector3(1.5, 7.4, 0) + _way(i, 4) * 1.1, Vector3(1.0, 0.9, 1.0), FLINT if i % 2 else FLINT_DARK, 0.4, 5, 3)
	return m.mesh()


## A long roof of straw, and hides that dry on frames in front of it.
static func _hunting_lodge() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(12.0, 13.0)
	m.cone(Vector3(0, -10, 0), 18.0, 16.6, 11.0, SOIL_LIGHT, 11, 0.09)
	for x: float in [-9.5, 9.5]:
		for z: float in [-11.0, 0.0]:
			m.limb(Vector3(x, 0, z), Vector3(x, 7.0, z), 1.0, WOOD_DARK, 6)
	m.quad(Vector3(-9, 1, 0.4), Vector3(9, 1, 0.4), Vector3(9, 7, 0.4), Vector3(-9, 7, 0.4), HIDE_DARK, Vector3.BACK)
	m.quad(Vector3(-2.4, 1, 0.8), Vector3(2.4, 1, 0.8), Vector3(2.0, 6.2, 0.8), Vector3(-2.0, 6.2, 0.8), HOLE, Vector3.BACK)
	m.quad(Vector3(-12, 5.8, 2.4), Vector3(12, 5.8, 2.4), Vector3(11, 14.4, -5.5), Vector3(-11, 14.4, -5.5), STRAW, Vector3(0, 0.7, 0.7))
	m.quad(Vector3(12, 5.8, -13.4), Vector3(-12, 5.8, -13.4), Vector3(-11, 14.4, -5.5), Vector3(11, 14.4, -5.5), STRAW.darkened(0.14), Vector3(0, 0.7, -0.7))
	for x: float in [-10.6, 10.6]:
		m.triangle(Vector3(x, 5.8, 1.6), Vector3(x, 5.8, -12.6), Vector3(x, 14.0, -5.5), Vector3(signf(x), 0, 0), Vector3(signf(x), 0, 0), Vector3(signf(x), 0, 0), HIDE_DARK)
	m.limb(Vector3(-12.4, 14.6, -5.5), Vector3(12.4, 14.6, -5.5), 0.8, WOOD_DARK, 5)
	# Antlers over the door.
	for side: float in [-1.0, 1.0]:
		m.limb(Vector3(0, 8.6, 1.8), Vector3(side * 4.0, 11.4, 2.6), 0.6, BONE, 5)
		for i in 3:
			var root := Vector3(side * (1.6 + i * 1.2), 9.7 + i * 0.85, 2.2)
			m.limb(root, root + Vector3(side * 0.5, 3.2 - i * 0.5, 0.4), 0.4, BONE, 4)
	for k in 2:
		var at := Vector3(-9.0 + k * 18.0, 0.6, 9.0)
		for x: float in [-3.6, 3.6]:
			m.limb(at + Vector3(x, 0, 0), at + Vector3(x * 0.95, 9.0, 0), 0.55, WOOD, 5)
		m.limb(at + Vector3(-4.4, 8.6, 0), at + Vector3(4.4, 8.6, 0), 0.5, WOOD_DARK, 5)
		m.limb(at + Vector3(-4.2, 1.6, 0), at + Vector3(4.2, 1.6, 0), 0.5, WOOD_DARK, 5)
		var pelt := HIDE.lightened(0.1) if k else Color("#c98f5a")
		for side: float in [0.12, -0.12]:
			m.quad(at + Vector3(-2.6, 8.2, side), at + Vector3(2.6, 8.2, side), at + Vector3(2.9, 4.8, side), at + Vector3(-2.9, 4.8, side), pelt, Vector3(0, 0, signf(side)))
			m.quad(at + Vector3(-2.9, 4.8, side), at + Vector3(2.9, 4.8, side), at + Vector3(2.0, 2.0, side), at + Vector3(-2.0, 2.0, side), pelt.darkened(0.07), Vector3(0, 0, signf(side)))
	return m.mesh()


## Ribs of something enormous that stick out of a trench, with ladders and baskets.
static func _bone_dig() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(12.0, 13.0)
	m.cone(Vector3(0, -10, 0), 18.0, 16.8, 11.6, SOIL_LIGHT, 11, 0.09)
	m.cone(Vector3(0, 1.4, 0), 12.6, 12.0, 0.5, SOIL, 11, 0.06)
	m.cone(Vector3(0, 1.8, 0), 9.4, 9.0, 0.3, HOLE, 10)
	_ribs(m, Vector3(0, 0.5, 0), 1.0)
	for x: float in [-1.4, 1.4]:
		m.limb(Vector3(10.0 + x, 0, 12.0), Vector3(6.0 + x, 10.0, 6.0), 0.5, WOOD_DARK, 5)
	for i in 5:
		var at := Vector3(10, 0, 12).lerp(Vector3(6, 10, 6), (i + 0.6) / 5.6)
		m.limb(at + Vector3(-1.9, 0, 0), at + Vector3(1.9, 0, 0), 0.4, WOOD, 4)
	m.cone(Vector3(-11.5, 1, 9.5), 2.4, 3.3, 3.4, STRAW.darkened(0.12), 8, 0.05)
	for i in 4:
		m.limb(Vector3(-12.4 + i * 0.6, 3.6, 9.4), Vector3(-13.6 + i * 1.5, 7.6 - (i % 2), 9.0 + (i % 3)), 0.55, BONE if i % 2 else BONE.darkened(0.08), 5)
	return m.mesh()


static func _ribs(m: WGPropMeshes, at: Vector3, s: float) -> void:
	m.limb(at + Vector3(0, 1.4, -13) * s, at + Vector3(0, 1.8, 11) * s, 1.3 * s, BONE.darkened(0.1), 6)
	for i in 5:
		var z := -10.0 + i * 4.8
		var tall: float = [9.0, 13.0, 14.6, 12.6, 8.6][i]
		for side: float in [-1.0, 1.0]:
			var a := at + Vector3(side * 1.0, 1.4, z) * s
			var b := at + Vector3(side * 7.4, tall * 0.42, z + 0.4) * s
			var c := at + Vector3(side * 6.2, tall * 0.8, z + 0.9) * s
			var d := at + Vector3(side * 2.4, tall, z + 1.2) * s
			m.limb(a, b, 1.0 * s, BONE, 6)
			m.limb(b, c, 0.85 * s, BONE.darkened(0.04), 6)
			m.limb(c, d, 0.6 * s, BONE, 5)


## A platform on three legs with a fire on top.
static func _watch_fire() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(7.0, 24.0)
	m.cone(Vector3(0, -8, 0), 10.5, 9.4, 9.0, STONE_DARK, 9, 0.1)
	for i in 4:
		var way := _way(i, 4, 0.5)
		m.limb(way * 7.4, way * 4.0 + Vector3(0, 22, 0), 0.9, WOOD if i % 2 else WOOD_DARK, 6)
		var next := _way(i + 1, 4, 0.5)
		m.limb(way * 6.3 + Vector3(0, 7, 0), next * 5.2 + Vector3(0, 14, 0), 0.5, WOOD_DARK, 4)
	m.cone(Vector3(0, 21, 0), 6.0, 6.6, 1.4, WOOD, 9, 0.04)
	m.cone(Vector3(0, 22.4, 0), 3.0, 4.4, 3.0, STONE_MID, 9, 0.08)
	_fire(m, Vector3(0, 24.4, 0), 1.35)
	for i in 6:
		m.limb(Vector3(0, 1 + i * 3.4, 7.6 - i * 0.55) - Vector3(1.8, 0, 0), Vector3(0, 1 + i * 3.4, 7.6 - i * 0.55) + Vector3(1.8, 0, 0), 0.35, WOOD, 4)
	for x: float in [-1.7, 1.7]:
		m.limb(Vector3(x, 0, 8.0), Vector3(x, 21, 4.4), 0.4, WOOD_DARK, 4)
	return m.mesh()


## Two rows of thorn bushes with sharpened poles between them.
static func _thorn_fence() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(13.0, 5.0)
	for row in 2:
		for i in 7:
			var x := -18.0 + i * 6.0 + row * 3.0
			var at := Vector3(x, 1.4, -3.2 + row * 6.4 + sin(i * 2.1) * 1.1)
			m.blob(at, Vector3(3.6, 2.7, 2.9), THORN if (i + row) % 2 else THORN.darkened(0.16), 0.28, 7, 4)
			for k in 5:
				var a := k * 1.9 + i
				m.cone(at + Vector3(cos(a) * 2.2, 1.4 + 0.4 * (k % 2), sin(a) * 1.8), 0.4, 0.0, 2.6, BONE.darkened(0.12), 4, 0.2)
	for i in 8:
		var x := -19.0 + i * 5.4
		m.limb(Vector3(x, 0, -1.5), Vector3(x + 0.8, 7.0, 4.8), 0.75, WOOD if i % 2 else WOOD_DARK, 5)
		m.cone(Vector3(x + 0.8, 6.6, 4.4), 0.8, 0.0, 2.6, BONE, 5)
	return m.mesh()


## Three tents around a pot, and a rack of clubs.
static func _war_camp() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(13.0, 11.0)
	m.cone(Vector3(0, -10, 0), 20.0, 18.6, 11.0, SOIL_LIGHT, 12, 0.09)
	_tent(m, Vector3(-9.5, 1, -7), 0.5, 7.6, 12.5, HIDE)
	_tent(m, Vector3(8.5, 1, -9), -0.4, 8.4, 14.0, HIDE_DARK.lightened(0.08))
	_tent(m, Vector3(13, 1, 6), -1.3, 5.6, 9.2, HIDE.lightened(0.08))
	_fire(m, Vector3(0, 1, 6), 0.8)
	for i in 3:
		m.limb(Vector3(0, 0.8, 6) + _way(i, 3) * 4.0, Vector3(0, 9.0, 6), 0.4, WOOD_DARK, 4)
	m.blob(Vector3(0, 5.6, 6), Vector3(2.2, 1.9, 2.2), HOLE.lightened(0.12), 0.05, 8, 5)
	m.limb(Vector3(-15, 0, 6), Vector3(-15, 6, 6), 0.6, WOOD_DARK, 5)
	m.limb(Vector3(-8, 0, 11), Vector3(-8, 6, 11), 0.6, WOOD_DARK, 5)
	m.limb(Vector3(-15.4, 5.6, 5.8), Vector3(-7.6, 5.6, 11.2), 0.5, WOOD, 5)
	for i in 4:
		var at := Vector3(-14, 5.4, 6.7).lerp(Vector3(-9, 5.4, 10.3), i / 3.0)
		m.limb(at + Vector3(0.9, -4.6, 0.9), at + Vector3(0, 1.0, 0), 0.35, WOOD_DARK, 4)
		m.blob(at + Vector3(-0.2, 2.2, -0.2), Vector3(1.0, 1.7, 1.0), WOOD if i % 2 else STONE_MID, 0.2, 6, 4)
	m.limb(Vector3(0, 0, -15), Vector3(0, 23, -15), 0.7, WOOD_DARK, 5)
	return m.mesh()


## A green mound with a dark door, great stones and a skull that watches the border.
static func _ancestor_mound() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(14.0, 11.0)
	m.blob(Vector3(0, 0, -1), Vector3(17.5, 12.5, 16.5), GRASS.darkened(0.12), 0.07, 14, 8)
	m.blob(Vector3(0, 3.4, -1.6), Vector3(13.8, 11.0, 13.0), GRASS, 0.07, 12, 7)
	for x: float in [-5.0, 5.0]:
		m.limb(Vector3(x, -2, 15.6), Vector3(x * 0.92, 9.6, 14.2), 2.3, STONE if x > 0 else STONE_MID, 6)
	m.limb(Vector3(-7.4, 10.8, 14.0), Vector3(7.4, 11.4, 14.0), 2.3, STONE_DARK, 7)
	m.quad(Vector3(-3.6, 0, 15.4), Vector3(3.6, 0, 15.4), Vector3(3.2, 9.4, 14.6), Vector3(-3.2, 9.4, 14.6), HOLE, Vector3.BACK)
	WGTownMeshes._skull(m, Vector3(0, 15.0, 13.0), 3.2)
	for i in 6:
		var way := _way(i, 9, 3.6)
		m.limb(way * 18.0 + Vector3(0, -2, 0), way * 17.4 + Vector3(0, 6.5 + 2.5 * (i % 2), 0), 1.7, [STONE, STONE_MID, STONE_DARK][i % 3], 6)
	return m.mesh()


# --- Deposits and heaps --------------------------------------------------------------------

## A deposit nobody works on yet, in metres.
static func ground(good: String) -> ArrayMesh:
	var m := WGPropMeshes.new()
	match good:
		"flint":
			m.shadow(10.0, 9.0)
			m.blob(Vector3(0, 0, 0), Vector3(13, 6.5, 11), STONE_DARK, 0.2, 10, 6)
			for i in 11:
				var far := 11.0 * sqrt(i / 11.0)
				var a := i * 2.4
				_shard(m, Vector3(cos(a) * far, 5.0 - far * 0.4, sin(a) * far), 2.0 + 0.5 * (i % 3), 12.0 - far * 0.5 + 2.0 * (i % 2), a)
		"hides":
			m.shadow(10.0, 7.0)
			# A trampled ring in the high grass, and what the hunters left.
			m.cone(Vector3(0, -6, 0), 14.0, 13.0, 6.6, SOIL_LIGHT, 11, 0.1)
			for i in 26:
				var a := i * 2.4
				var at := Vector3(cos(a), 0, sin(a)) * (12.0 + 3.4 * WGHash.unit(98, i))
				m.leaf(at, Vector3(cos(a) * 0.4, 1.4, sin(a) * 0.4), 7.0 + 2.6 * (i % 3), 0.95, STRAW if i % 3 else GRASS)
			for k in 2:
				var at := Vector3(-5.0 + k * 9.5, 0, 1.0 - k * 4.0)
				for side: float in [-1.0, 1.0]:
					var bend := at + Vector3(side * 4.6, 6.0, 0)
					m.limb(at + Vector3(side * 0.8, 1.0, 0), bend, 0.95, BONE, 6)
					m.limb(bend, bend + Vector3(side * 1.0, 6.4, 1.0), 0.7, BONE.darkened(0.05), 5)
					m.limb(bend + Vector3(0, 0.4, 0), bend + Vector3(side * 4.4, 3.4, 1.2), 0.6, BONE, 5)
				WGTownMeshes._skull(m, at + Vector3(0, 2.2, 0.6), 2.4)
		_:
			m.shadow(11.0, 10.0)
			m.cone(Vector3(0, -6, 0), 14.0, 12.0, 6.8, SOIL_LIGHT, 11, 0.1)
			_ribs(m, Vector3(0, -0.6, -1.0), 1.0)
			WGTownMeshes._skull(m, Vector3(0, 4.4, 14.5), 5.0)
	return m.mesh()


## Adds a heap of a rare good, about as large as those of WGTownMeshes.heap().
static func heap(m: WGPropMeshes, good: String) -> void:
	match good:
		"flint":
			for i in 9:
				var a := i * 2.4
				var far := 0.60 * sqrt(i / 9.0)
				m.cone(Vector3(cos(a) * far, 0.0, sin(a) * far), 0.24, 0.03, 0.95 - far * 0.7, [FLINT, FLINT_DARK, FLINT_EDGE][i % 3], 5, 0.15)
		"hides":
			for i in 5:
				var tone: Color = [HIDE, Color("#c98f5a"), HIDE_DARK][i % 3]
				m.cone(Vector3(0.05 * (i % 2), i * 0.17, 0), 0.74 - i * 0.05, 0.70 - i * 0.05, 0.15, tone, 7, 0.12)
			m.limb(Vector3(-0.72, 0.45, 0.1), Vector3(0.74, 0.45, 0.1), 0.06, STRAW, 4)
			m.limb(Vector3(-0.05, 0.92, -0.6), Vector3(-0.05, 0.92, 0.6), 0.07, STRAW, 4)
		"bone":
			for i in 7:
				var a := i * 0.95
				var from := Vector3(cos(a), 0, sin(a)) * 0.70 + Vector3(0, 0.12 + 0.10 * i, 0)
				var to := -Vector3(cos(a), 0, sin(a)) * 0.66 + Vector3(0, 0.16 + 0.10 * i, 0)
				m.limb(from, to, 0.095, BONE if i % 2 else BONE.darkened(0.08), 6)
				for end: Vector3 in [from, to]:
					m.blob(end, Vector3(0.16, 0.13, 0.16), BONE, 0.1, 6, 4)


## Adds what a villager carries on its back, see WGTownMeshes.bundle().
static func pack(m: WGPropMeshes, good: String, at: Vector3) -> void:
	match good:
		"flint":
			m.cone(at + Vector3(0, -0.17, 0.05), 0.13, 0.20, 0.28, HIDE_DARK, 9, 0.04)
			for i in 6:
				m.cone(at + _way(i, 6) * 0.11 + Vector3(0, 0.06, 0.05), 0.075, 0.0, 0.26 + 0.05 * (i % 2), FLINT if i % 2 else FLINT_EDGE, 5, 0.1)
		"hides":
			for i in 3:
				m.limb(at + Vector3(-0.30, -0.08 + i * 0.13, 0.04), at + Vector3(0.30, -0.08 + i * 0.13, 0.04), 0.095, [HIDE, Color("#c98f5a"), HIDE_DARK][i], 8)
			m.limb(at + Vector3(-0.12, -0.18, 0.10), at + Vector3(-0.12, 0.28, 0.10), 0.03, STRAW, 4)
			m.limb(at + Vector3(0.12, -0.18, 0.10), at + Vector3(0.12, 0.28, 0.10), 0.03, STRAW, 4)
		"bone":
			for i in 4:
				var from := at + Vector3(-0.30, -0.10 + 0.10 * i, 0.04 + 0.05 * (i % 2))
				var to := at + Vector3(0.32, 0.02 + 0.09 * i, 0.04)
				m.limb(from, to, 0.045, BONE if i % 2 else BONE.darkened(0.08), 5)
				m.blob(from, Vector3.ONE * 0.075, BONE, 0.1, 5, 3)
				m.blob(to, Vector3.ONE * 0.075, BONE, 0.1, 5, 3)


## The mouth of a cave: rough stones around a dark hole, about 34 metres wide, open to every side it is walked into from.
static func cave_mouth() -> ArrayMesh:
	var m := WGPropMeshes.new()
	var dark := WGTownMeshes.HOLE
	m.shadow(17.0, 14.0)
	# The hole, and the steps that lead into it.
	m.cone(Vector3(0, -0.6, 1.0), 9.6, 9.0, 1.0, dark, 11)
	for i in 3:
		m.cone(Vector3(0, -0.3 + i * 0.35, 6.4 + i * 2.2), 4.6 + i * 0.5, 4.3 + i * 0.5, 0.45, WGTownMeshes.STONE_DARK.lightened(0.05 * i), 8, 0.12)
	# An arch of boulders at the back, and lumps around the rest.
	for i in 9:
		var turn := PI + PI * i / 8.0
		var high := 5.0 + 6.5 * sin(PI * i / 8.0)
		var at := Vector3(cos(turn) * 11.0, high * 0.42, sin(turn) * 7.5 + 1.0)
		m.blob(at, Vector3(3.7, high * 0.62, 3.6), [WGTownMeshes.STONE_MID, WGTownMeshes.STONE, WGTownMeshes.STONE_DARK][i % 3], 0.16, 7, 5)
	m.blob(Vector3(0, 11.2, -4.6), Vector3(7.4, 3.0, 4.0), WGTownMeshes.STONE, 0.14, 8, 5)
	m.blob(Vector3(0, 5.2, -5.0), Vector3(6.2, 5.4, 2.4), dark, 0.04, 9, 6)
	for side: float in [-1.0, 1.0]:
		m.blob(Vector3(side * 12.4, 1.4, 6.6), Vector3(2.6, 2.4, 2.4), WGTownMeshes.STONE_MID, 0.2, 7, 4)
		# A post with a rag, so that nobody falls in.
		m.limb(Vector3(side * 8.8, 0, 10.6), Vector3(side * 9.2, 9.0, 10.6), 0.5, WGTownMeshes.WOOD_DARK, 5)
	m.limb(Vector3(-9.2, 8.0, 10.6), Vector3(0, 6.6, 10.6), 0.22, WGShipMeshes.ROPE, 4)
	m.limb(Vector3(0, 6.6, 10.6), Vector3(9.2, 8.0, 10.6), 0.22, WGShipMeshes.ROPE, 4)
	return m.mesh()
