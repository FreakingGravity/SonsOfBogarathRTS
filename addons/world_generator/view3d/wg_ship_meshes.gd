@tool
class_name WGShipMeshes
extends RefCounted
## The four warships of the first age, made of what a town has lying about: hides, bones, logs, rope and one glass
## sphere of bogarite each. They are LONG metres from end to end, face -Z and stand on the origin.
## cloth() is the part that takes the color of the nation.

const LONG := 44.0
const GLASS := Color("#a45fe0")
const GLOW := Color("#d9b2ff")
const ROPE := Color("#c9a86a")


static func hull(ship: String) -> ArrayMesh:
	match ship:
		"air": return _airship()
		"dig": return _burrower()
		"dive": return _submarine()
	return _boat()


## A pair of flags, in white.
static func cloth(ship: String) -> ArrayMesh:
	var m := WGPropMeshes.new()
	match ship:
		"air":
			# A band around the balloon, and a tail.
			_hoop(m, Vector3(0, 27, -1), 10.15, 8.75, 2.4, Color.WHITE)
			_flag(m, Vector3(0, 27, 20), 11.0, 7.0)
		"dig": _flag(m, Vector3(0, 16.5, 12), 9.0, 6.0)
		"dive": _flag(m, Vector3(0, 21.5, 3), 8.0, 5.0)
		_:
			# The sail: two sheets that belly forward.
			var top := Vector3(0, 33, 0)
			for side: float in [-1.0, 1.0]:
				var a := Vector3(0, 33, -0.4)
				var b := Vector3(side * 13.0, 31.5, -0.4)
				var c := Vector3(side * 12.0, 13.0, -0.8)
				var d := Vector3(0, 12.0, -0.8)
				var mid := (a + b + c + d) * 0.25 + Vector3(0, 0, -4.0)
				for pair: Array in [[a, b], [b, c], [c, d], [d, a]]:
					var n := (pair[1] - pair[0] as Vector3).cross(mid - pair[0]).normalized()
					m.triangle(pair[0], pair[1], mid, n, n, n, Color(0.96, 0.96, 0.96) if side < 0.0 else Color.WHITE)
			_flag(m, top + Vector3(0, 6.0, 0.4), 7.0, 3.6)
	return m.mesh()


## A diving bell for one head: a copper pot, upside down, with a window. One metre wide, open below, over the origin.
static func bell() -> ArrayMesh:
	var m := WGPropMeshes.new()
	var copper := WGBuildingMeshes.COPPER
	m.cone(Vector3(0, 0.05, 0), 0.50, 0.40, 0.50, copper, 12)
	m.blob(Vector3(0, 0.55, 0), Vector3(0.40, 0.30, 0.40), copper.lightened(0.12), 0.02, 12, 6)
	m.cone(Vector3(0, 0.0, 0), 0.54, 0.54, 0.10, WGBuildingMeshes.BRASS_DARK, 12)
	m.cone(Vector3(0, 0.50, 0), 0.43, 0.43, 0.06, WGBuildingMeshes.BRASS, 12)
	m.blob(Vector3(0, 0.33, -0.42), Vector3(0.20, 0.20, 0.09), WGBuildingMeshes.BRASS, 0.0, 10, 5)
	m.blob(Vector3(0, 0.33, -0.47), Vector3(0.145, 0.145, 0.08), Color("#cfe3e8"), 0.0, 10, 5)
	# The rope by which somebody ought to be holding it.
	m.limb(Vector3(0, 0.82, 0), Vector3(0.05, 1.10, 0.04), 0.045, ROPE, 5)
	m.limb(Vector3(0.05, 1.08, 0.04), Vector3(0.20, 1.02, 0.12), 0.045, ROPE.darkened(0.1), 5)
	return m.mesh()


## A pointed cloth that flies back from its pole.
static func _flag(m: WGPropMeshes, at: Vector3, long: float, high: float) -> void:
	var a := at + Vector3(0, high * 0.5, 0)
	var b := at - Vector3(0, high * 0.5, 0)
	var c := at + Vector3(1.2, 0, long)
	m.triangle(a, c, b, Vector3.RIGHT, Vector3.RIGHT, Vector3.RIGHT, Color.WHITE)


## A flat band around something long that lies along Z.
static func _hoop(m: WGPropMeshes, middle: Vector3, wide: float, high: float, long: float, color: Color, sides := 14) -> void:
	for i in sides:
		var a := Vector3(cos(TAU * i / sides) * wide, sin(TAU * i / sides) * high, 0)
		var b := Vector3(cos(TAU * (i + 1) / sides) * wide, sin(TAU * (i + 1) / sides) * high, 0)
		var out := Vector3(0, 0, long * 0.5)
		m.quad(middle + a - out, middle + b - out, middle + b + out, middle + a + out, color, (a + b).normalized())


static func _sphere(m: WGPropMeshes, at: Vector3, r: float) -> void:
	m.blob(at, Vector3.ONE * r, GLASS, 0.0, 10, 7)
	m.blob(at + Vector3(-r * 0.35, r * 0.5, -r * 0.45), Vector3.ONE * r * 0.42, GLOW, 0.0, 7, 5)
	m.cone(at - Vector3(0, r * 1.05, 0), r * 0.7, r * 0.85, r * 0.35, WGBuildingMeshes.BRASS_DARK, 8)


static func _eye(m: WGPropMeshes, at: Vector3, r: float, side: float) -> void:
	m.blob(at, Vector3(r * 0.5, r, r), Color("#f1e3c4"), 0.0, 9, 6)
	m.blob(at + Vector3(side * r * 0.42, -r * 0.05, -r * 0.15), Vector3(r * 0.22, r * 0.45, r * 0.45), WGTownMeshes.HOLE, 0.0, 7, 5)
	# A heavy lid. Nothing here is impressed.
	m.blob(at + Vector3(side * r * 0.12, r * 0.5, 0), Vector3(r * 0.55, r * 0.55, r * 1.1), WGTownMeshes.HIDE_DARK, 0.05, 8, 5)


static func _skull(m: WGPropMeshes, at: Vector3, s: float) -> void:
	m.blob(at, Vector3(2.0, 1.9, 2.6) * s, WGTownMeshes.BONE, 0.08, 8, 6)
	m.blob(at + Vector3(0, -0.9, -2.5) * s, Vector3(1.1, 1.0, 1.9) * s, WGTownMeshes.BONE, 0.08, 7, 5)
	for side: float in [-1.0, 1.0]:
		m.blob(at + Vector3(side * 1.25, 0.25, -1.6) * s, Vector3(0.62, 0.68, 0.6) * s, WGTownMeshes.HOLE, 0.0, 6, 4)
		# Horns that curl.
		var last := at + Vector3(side * 1.4, 1.0, 0.2) * s
		for i in 6:
			var turn := 0.3 + i * 0.85
			var next := at + Vector3(side * (3.2 + 0.3 * i), 0.6 + sin(turn) * (2.1 - 0.2 * i), 0.8 - cos(turn) * (2.1 - 0.2 * i)) * s
			m.limb(last, next, (1.0 - 0.13 * i) * s, WGTownMeshes.BONE.darkened(0.06 * i), 6)
			last = next


## A balloon of sewn hides over a wicker boat, with a ram's skull at the prow.
static func _airship() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.blob(Vector3(0, 27, -1), Vector3(9.8, 8.4, 20), WGTownMeshes.HIDE, 0.05, 14, 10)
	# Patches and seams.
	for i in 7:
		var turn := 0.4 + i * 1.4
		var z := -13.0 + i * 4.2
		var r := sqrt(maxf(1.0 - (z / 20.0) * (z / 20.0), 0.05))
		m.blob(Vector3(cos(turn) * 9.3 * r, 27 + sin(turn) * 7.9 * r, z - 1.0), Vector3(2.6, 2.4, 2.8), WGTownMeshes.HIDE_DARK if i % 2 else Color("#a37a4e"), 0.2, 7, 5)
	for z: float in [-11.0, 9.0]:
		var r := sqrt(1.0 - (z / 20.0) * (z / 20.0))
		_hoop(m, Vector3(0, 27, z - 1.0), 10.0 * r, 8.6 * r, 0.8, ROPE)
	# Fins of hide on bone at the back.
	for way: Vector3 in [Vector3(1, 0.1, 0), Vector3(-1, 0.1, 0), Vector3(0, 1, 0)]:
		var from := Vector3(0, 27, 11) + way * 5.0
		var tip := Vector3(0, 27, 21) + way * 11.5
		m.limb(from, tip, 0.7, WGTownMeshes.BONE, 5)
		var n := way.cross(Vector3.BACK).normalized()
		m.triangle(from, tip, Vector3(0, 27, 18.5) + way * 1.5, n, n, n, WGTownMeshes.HIDE_DARK)
	# The boat.
	for i in 3:
		var w := 4.2 + i * 0.5
		m.blob(Vector3(0, 9.6 + i * 1.5, 0), Vector3(w, 1.5, 11.0 + i * 0.7), WGTownMeshes.WOOD if i % 2 else WGTownMeshes.WOOD_DARK, 0.04, 12, 5)
	m.blob(Vector3(0, 13.4, 0), Vector3(3.9, 0.7, 10.4), WGTownMeshes.HOLE, 0.0, 12, 4)
	_skull(m, Vector3(0, 13.4, -13.0), 1.15)
	for side: float in [-1.0, 1.0]:
		for z: float in [-8.0, 0.0, 8.0]:
			m.limb(Vector3(side * 4.6, 13.4, z), Vector3(side * 8.2, 23.0, z * 1.25), 0.4, ROPE, 4)
		# Sacks and a shield along the rail.
		m.blob(Vector3(side * 5.3, 11.4, 5.0), Vector3(1.4, 2.0, 1.5), WGTownMeshes.STRAW, 0.15, 7, 5)
		m.blob(Vector3(side * 5.2, 11.2, -4.0), Vector3(0.7, 2.3, 2.3), WGTownMeshes.STONE_MID, 0.05, 9, 5)
		m.blob(Vector3(side * 5.8, 11.2, -4.0), Vector3(0.5, 0.8, 0.8), WGTownMeshes.BONE, 0.0, 6, 4)
	# The burner that keeps it up, and the crooked propeller.
	_sphere(m, Vector3(0, 16.0, 2.0), 2.5)
	m.limb(Vector3(0, 12, 10), Vector3(0, 12, 15), 0.9, WGBuildingMeshes.BRASS_DARK, 6)
	for i in 3:
		var turn := TAU * i / 3.0
		m.blob(Vector3(cos(turn) * 2.6, 12 + sin(turn) * 2.6, 15), Vector3(0.8 + absf(cos(turn)) * 2.0, 0.8 + absf(sin(turn)) * 2.0, 0.4), WGTownMeshes.WOOD, 0.1, 6, 4)
	return m.mesh()


## Logs under a roof of shells, behind a drill made of one enormous tooth.
static func _burrower() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(11.0, 14.0)
	# Body in plates, like a grumpy woodlouse.
	for i in 5:
		var r := 8.6 - 0.5 * absf(i - 1.5)
		m.blob(Vector3(0, 7.4, -6.0 + i * 4.6), Vector3(r * 0.95, r * 0.88, 4.6), WGTownMeshes.STONE_MID if i % 2 else WGTownMeshes.STONE_DARK, 0.05, 12, 7)
	# The drill: rings that wind up to a point.
	for i in 8:
		var t := i / 8.0
		m.blob(Vector3(sin(i * 0.9) * 0.3, 7.0, -11.0 - i * 1.55), Vector3(1.0, 1.0, 0.45) * (7.0 * (1.0 - t) + 0.6), WGTownMeshes.BONE if i % 2 else WGTownMeshes.BONE.darkened(0.14), 0.03, 10, 6)
	_hoop(m, Vector3(0, 7.2, -10.2), 8.2, 7.8, 1.6, WGBuildingMeshes.BRASS)
	for side: float in [-1.0, 1.0]:
		_eye(m, Vector3(side * 6.0, 12.0, -7.0), 2.2, side)
		# Digging claws on arms.
		for k in 3:
			var z := -4.0 + k * 6.0
			var knee := Vector3(side * 11.0, 7.0, z)
			m.limb(Vector3(side * 6.8, 5.0, z), knee, 1.3, WGTownMeshes.WOOD_DARK, 6)
			m.limb(knee, Vector3(side * 12.6, 0.4, z - 2.4), 1.1, WGTownMeshes.BONE, 6)
	# A hatch, a chimney and the sphere that turns the drill.
	m.cone(Vector3(0, 14.0, 4.0), 3.0, 2.8, 1.8, WGTownMeshes.WOOD, 9)
	m.cone(Vector3(3.8, 12.0, 11.0), 1.4, 1.2, 7.0, WGBuildingMeshes.COPPER, 7, 0.05)
	m.cone(Vector3(3.8, 18.6, 11.0), 1.8, 1.8, 1.0, WGBuildingMeshes.BRASS_DARK, 7)
	_sphere(m, Vector3(0, 16.0, -2.0), 2.4)
	m.limb(Vector3(0, 13, 12), Vector3(0, 20, 12), 0.5, WGTownMeshes.WOOD_DARK, 5)
	return m.mesh()


## A log boat with a figurehead that does not like water, stones along the rail and rollers for the land.
static func _boat() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(9.0, 20.0)
	# Planks: ribs of the hull as rings, from the bow to the stern.
	var rings: Array[PackedVector3Array] = []
	for i in 9:
		var t := i / 8.0
		var wide := sin(clampf(t * 0.86 + 0.07, 0.0, 1.0) * PI) * 8.2 + 0.4
		var low := 1.6 + pow(absf(t - 0.5) * 2.0, 3.0) * 6.0
		var high := 9.6 + pow(absf(t - 0.5) * 2.0, 2.0) * 5.0
		var z := lerpf(-20.0, 19.0, t)
		rings.append(PackedVector3Array([Vector3(-wide, high, z), Vector3(-wide * 0.92, lerpf(low, high, 0.5), z), Vector3(-wide * 0.5, low + 0.6, z), Vector3(0, low, z),
			Vector3(wide * 0.5, low + 0.6, z), Vector3(wide * 0.92, lerpf(low, high, 0.5), z), Vector3(wide, high, z)]))
	for i in 8:
		for k in 6:
			var color := WGTownMeshes.WOOD if (k + i / 3) % 2 else WGTownMeshes.WOOD_DARK.lightened(0.08)
			var n: Vector3 = Vector3(rings[i][k].x + rings[i][k + 1].x, -2.0, 0).normalized()
			m.quad(rings[i][k], rings[i + 1][k], rings[i + 1][k + 1], rings[i][k + 1], color, n)
		# The deck, and the rail.
		m.quad(rings[i][0] - Vector3(0, 1.6, 0), rings[i][6] - Vector3(0, 1.6, 0), rings[i + 1][6] - Vector3(0, 1.6, 0), rings[i + 1][0] - Vector3(0, 1.6, 0), WGTownMeshes.SOIL_LIGHT, Vector3.UP)
		for k: int in [0, 6]:
			m.limb(rings[i][k], rings[i + 1][k], 0.7, WGTownMeshes.WOOD_DARK, 5)
	# Shields and throwing arms.
	for side: float in [-1.0, 1.0]:
		for z: float in [-9.0, -2.0, 5.0, 12.0]:
			var at := Vector3(side * 8.4 * (1.0 - absf(z) * 0.018), 9.2, z)
			m.blob(at, Vector3(0.7, 2.5, 2.5), WGTownMeshes.HIDE if int(z) % 2 else WGTownMeshes.STONE_MID, 0.05, 9, 5)
			m.blob(at + Vector3(side * 0.6, 0, 0), Vector3(0.5, 0.8, 0.8), WGTownMeshes.BONE, 0.0, 6, 4)
		m.limb(Vector3(side * 3.0, 8.5, 9.0), Vector3(side * 7.0, 15.0, 9.0), 0.7, WGTownMeshes.WOOD, 5)
		m.blob(Vector3(side * 7.2, 15.6, 9.0), Vector3(1.4, 1.2, 1.4), WGTownMeshes.STONE, 0.15, 7, 5)
	# The mast.
	m.cone(Vector3(0, 6, 0), 1.2, 0.8, 34.0, WGTownMeshes.WOOD_DARK, 7, 0.03)
	m.limb(Vector3(-14, 32, 0), Vector3(14, 32, 0), 0.8, WGTownMeshes.WOOD, 6)
	# A goose with an opinion.
	var last := Vector3(0, 13, -19)
	for i in 4:
		var next: Vector3 = [Vector3(0, 17, -21.5), Vector3(0, 21, -21.8), Vector3(0, 24, -20.4), Vector3(0, 24.6, -22.5)][i]
		m.limb(last, next, 2.0 - i * 0.2, WGTownMeshes.BONE, 7)
		last = next
	m.blob(Vector3(0, 24.8, -22.0), Vector3(2.0, 1.9, 2.6), WGTownMeshes.BONE, 0.05, 9, 6)
	m.cone(Vector3(0, 23.6, -25.0), 1.0, 0.7, 0.9, Color("#df8431"), 6)
	m.limb(Vector3(0, 24.2, -23.6), Vector3(0, 23.6, -27.4), 1.0, Color("#df8431"), 6)
	for side: float in [-1.0, 1.0]:
		_eye(m, Vector3(side * 1.6, 25.4, -22.8), 0.85, side)
	_sphere(m, Vector3(0, 13.6, 15.0), 2.3)
	# Rollers.
	for z: float in [-11.0, 0.0, 11.0]:
		m.limb(Vector3(-8.0, 1.3, z), Vector3(8.0, 1.3, z), 1.5, WGTownMeshes.WOOD_DARK, 8)
	return m.mesh()


## A copper whale with one round window.
static func _submarine() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(8.0, 12.0)
	var copper := WGBuildingMeshes.COPPER
	m.blob(Vector3(0, 9, -2), Vector3(8.0, 7.6, 17), copper, 0.03, 14, 10)
	m.blob(Vector3(0, 6.6, -4), Vector3(7.0, 5.8, 14.5), copper.lightened(0.22), 0.03, 13, 8)
	for z: float in [-10.0, -2.0, 6.0]:
		var r := sqrt(1.0 - pow((z + 2.0) / 17.0, 2.0))
		_hoop(m, Vector3(0, 9, z), 8.25 * r, 7.85 * r, 1.0, WGBuildingMeshes.BRASS_DARK)
	for i in 12:
		var turn := TAU * i / 12.0
		m.blob(Vector3(cos(turn) * 7.9, 9 + sin(turn) * 7.5, 2.0), Vector3.ONE * 0.5, WGBuildingMeshes.BRASS, 0.0, 5, 3)
	# The window is the sphere itself, half full.
	m.blob(Vector3(0, 9.6, -17.0), Vector3(4.6, 4.6, 3.0), WGBuildingMeshes.BRASS, 0.0, 12, 6)
	m.blob(Vector3(0, 9.6, -18.0), Vector3(3.8, 3.8, 3.0), Color("#cfe3e8"), 0.0, 12, 7)
	m.blob(Vector3(0, 8.6, -18.4), Vector3(3.3, 2.5, 2.9), GLASS, 0.0, 12, 7)
	m.blob(Vector3(0, 10.4, -20.3), Vector3(1.0, 1.0, 0.5), WGTownMeshes.HOLE, 0.0, 7, 5)
	# A mouth full of rivets, and nothing to say.
	m.limb(Vector3(-4.6, 4.6, -14.6), Vector3(4.6, 4.6, -14.6), 0.7, WGTownMeshes.HOLE, 5)
	# Tail and flippers.
	m.limb(Vector3(0, 9.4, 12), Vector3(0, 11.5, 19), 3.4, copper, 8)
	for side: float in [-1.0, 1.0]:
		m.blob(Vector3(side * 4.6, 12.2, 21.0), Vector3(4.6, 0.9, 2.6), copper.darkened(0.1), 0.08, 9, 4)
		m.blob(Vector3(side * 9.4, 6.0, -5.0), Vector3(4.2, 0.9, 2.6), copper.darkened(0.12), 0.08, 9, 4)
	# The tower with its hatch and a bent spyglass.
	m.cone(Vector3(0, 15.0, 1.0), 3.8, 3.2, 4.4, copper.darkened(0.05), 9)
	m.cone(Vector3(0, 19.2, 1.0), 3.7, 3.7, 0.8, WGBuildingMeshes.BRASS, 9)
	m.limb(Vector3(1.4, 19.0, 0), Vector3(1.4, 25.0, 0), 0.7, WGBuildingMeshes.BRASS_DARK, 6)
	m.limb(Vector3(1.4, 24.8, 0.4), Vector3(1.4, 24.8, -2.4), 0.9, WGBuildingMeshes.BRASS, 6)
	m.limb(Vector3(0, 19.0, 3.0), Vector3(0, 24.4, 3.0), 0.4, WGTownMeshes.WOOD_DARK, 5)
	return m.mesh()
