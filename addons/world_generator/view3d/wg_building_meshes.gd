@tool
class_name WGBuildingMeshes
extends RefCounted
## The bogarite buildings, built in code from rough stone, planks, brass and straw. Sizes are in metres.
## Glass, liquid and moving parts are added by WGLandmarks.

const STONE := Color("#969d92")
const STONE_DARK := Color("#737a72")
const STONE_MID := Color("#858c82")
const WOOD := Color("#a27044")
const WOOD_DARK := Color("#6e472a")
const BRASS := Color("#cf9a3e")
const BRASS_DARK := Color("#8f6328")
const COPPER := Color("#b5603c")
const STRAW := Color("#dcae52")
const CREAM := Color("#f1e3c4")
const HOLE := Color("#241a20")
const EMBER := Color("#ff8a2b")
const CLOTH := Color("#5fa33a")

## For each tier: how high the platform is, the radius and height of the glass column on it, and the
## radius of the ball on top.
const TOWERS: Array[Dictionary] = [
	{"deck": 35.0, "tube": 4.2, "tall": 13.0, "ball": 5.6},
	{"deck": 37.0, "tube": 5.0, "tall": 18.0, "ball": 6.8},
	{"deck": 40.0, "tube": 5.6, "tall": 24.0, "ball": 8.0},
	{"deck": 44.0, "tube": 6.6, "tall": 31.0, "ball": 10.0},
]
## Balls on the corner posts of the better towers: distance, height and radius.
const POSTS := {2: Vector3(27.0, 25.5, 3.4), 3: Vector3(29.0, 37.0, 4.4)}
const LEG := 25.0

## Glass of the refinery: foot, radius, height.
const TANK := {"foot": 17.5, "radius": 7.6, "tall": 17.0}
const SIDE_TANK := {"at": Vector3(12.5, 6.0, 3.0), "radius": 2.7, "tall": 10.0}
## The orb assembly: middle and radius of the orb on its cup, and how far the claw lifts it.
const ORB := 5.2
const CUP := 17.6
const LIFT := 8.0
const SPOUT := 31.5
## Where the orbs lie in the storage.
const RACK: Array[Vector3] = [Vector3(-4.3, 9.0, 1.5), Vector3(4.3, 9.0, 1.5), Vector3(-4.3, 18.6, 1.5), Vector3(4.3, 18.6, 1.5),
	Vector3(-4.3, 28.2, 1.5), Vector3(4.3, 28.2, 1.5)]
const RACK_BALL := 3.6


## A derrick that stands over the crystals. Goblins started with four poles and never stopped adding.
static func tower(tier: int) -> ArrayMesh:
	var m := WGPropMeshes.new()
	var t := TOWERS[tier]
	var deck: float = t.deck
	m.shadow(20.0, deck + 14.0)
	var wood := tier < 2
	for i in 4:
		var way := _way(i, 4, 0.5)
		var next := _way(i + 1, 4, 0.5)
		var foot := way * LEG
		var high := way * 9.0 + Vector3(0, deck, 0)
		# Stone feet, which go deep because the ground may slope.
		m.cone(foot + Vector3(0, -14, 0), 5.4 + tier * 0.6, 4.2 + tier * 0.5, 17.0 + tier * 2.0, STONE_DARK if i % 2 else STONE_MID, 7, 0.10)
		m.limb(foot, high, 2.0 + tier * 0.35, (WOOD if i % 2 else WOOD_DARK.lightened(0.12)) if wood else STONE, 5 if wood else 4)
		var a := foot.lerp(high, 0.42)
		var b := (next * LEG).lerp(next * 9.0 + Vector3(0, deck, 0), 0.42)
		if wood:
			m.limb(a, b, 1.0, WOOD_DARK)
			m.limb(b, a, 1.0, WOOD_DARK)
			m.limb(a, next * 10.5 + Vector3(0, deck - 3.0, 0), 0.8, WOOD)
		else:
			# Pointed arches between the legs.
			var top := (a + b) * 0.5 + Vector3(0, 11.0, 0)
			m.limb(a, top, 1.9, STONE_MID, 4)
			m.limb(b, top, 1.9, STONE, 4)
			m.cone(top + Vector3(0, -1.5, 0), 1.9, 1.2, 4.0, BRASS, 6)
		# A band of brass holds every leg together.
		m.cone(foot.lerp(high, 0.62) + Vector3(0, -1.0, 0), 2.7 + tier * 0.3, 2.6 + tier * 0.3, 2.0, BRASS_DARK, 7)
	# The deck.
	m.cone(Vector3(0, deck - 4.0, 0), 9.0, 12.5 + tier, 3.0, WOOD_DARK if wood else STONE_DARK, 10, 0.04)
	m.cone(Vector3(0, deck - 1.0, 0), 13.0 + tier, 13.0 + tier, 1.6, WOOD if wood else STONE, 10, 0.04)
	if tier > 0:
		# Railing.
		for i in 10:
			var p := _way(i, 10) * (12.4 + tier) + Vector3(0, deck + 0.4, 0)
			m.limb(p, p + Vector3(0, 4.0, 0), 0.5, BRASS_DARK, 4)
		ring(m, deck + 4.2, 12.4 + tier, 0.5, BRASS, 10)
	# The pipe that drinks from the crystals.
	m.cone(Vector3(0, 25.5, 0), 2.0, 1.6, deck - 28.0, COPPER, 7)
	m.cone(Vector3(0, 22.0, 0), 5.0, 2.0, 4.0, BRASS, 8, 0.05)
	_column(m, deck, t)
	if tier > 0:
		_side_tank(m, Vector3(0, deck + 0.6, 0), 9.6)
	if tier > 1:
		# A skirt of shingles under the deck.
		m.cone(Vector3(0, deck - 8.0, 0), 17.0 + tier, 11.0, 6.0, COPPER.darkened(0.1), 10, 0.10)
		m.cone(Vector3(0, deck - 5.4, 0), 14.4 + tier, 9.0, 4.4, COPPER.lightened(0.08), 10, 0.10)
		var post: Vector3 = POSTS[tier]
		for i in 4:
			var p := _way(i, 4) * post.x
			m.cone(p + Vector3(0, -12, 0), 3.8, 3.2, 15.0, STONE_DARK, 7, 0.08)
			m.cone(p + Vector3(0, 3, 0), 2.7, 2.2, post.y - post.z - 5.0, STONE, 7, 0.05)
			m.cone(p + Vector3(0, post.y - post.z - 2.2, 0), 2.4, 3.6, 2.4, BRASS, 8)
			# A copper pipe brings it all to the middle.
			m.limb(p * 0.94 + Vector3(0, post.y - post.z - 6.0, 0), _way(i, 4) * 15.0 + Vector3(0, deck - 5.0, 0), 1.1, COPPER)
	if tier > 2:
		for i in 4:
			# Banners, and round windows in a drum below the deck.
			var way := _way(i, 4)
			var side := Vector3(-way.z, 0, way.x) * 3.0
			var hang := way * 16.4 + Vector3(0, deck + 1.0, 0)
			m.quad(hang - side, hang + side, hang + side + Vector3(0, -13, 0) + way * 2.0, hang - side + Vector3(0, -11, 0) + way * 2.0, CLOTH, way)
			m.quad(hang + side, hang - side, hang - side + Vector3(0, -11, 0) + way * 2.0, hang + side + Vector3(0, -13, 0) + way * 2.0, CLOTH.darkened(0.3), -way)
	return m.mesh()


## Rods, bands and a cradle around the glass column, with the claws that hold the ball on top.
static func _column(m: WGPropMeshes, deck: float, t: Dictionary) -> void:
	var r: float = t.tube
	var foot := deck + 0.6
	m.cone(Vector3(0, foot, 0), r + 2.0, r + 1.0, 2.2, BRASS_DARK, 9)
	for i in 4:
		var p := _way(i, 4, 0.5) * (r + 0.7) + Vector3(0, foot, 0)
		m.limb(p, p + Vector3(0, t.tall + 4.0, 0), 0.6, BRASS, 4)
	ring(m, foot + 2.2 + t.tall * 0.5, r + 0.7, 0.6, BRASS_DARK, 9)
	var top: float = foot + 2.0 + t.tall
	m.cone(Vector3(0, top, 0), r + 1.2, r + 1.6, 1.4, BRASS, 9)
	m.cone(Vector3(0, top + 1.4, 0), r + 1.6, r * 0.6, 2.4, BRASS_DARK, 9)
	for i in 3:
		var way := _way(i, 3)
		var ball: float = t.ball
		var elbow := way * ball * 1.12 + Vector3(0, top + 2.6 + ball * 0.8, 0)
		m.limb(way * r * 0.6 + Vector3(0, top + 2.4, 0), elbow, 1.0, BRASS)
		m.limb(elbow, way * ball * 0.86 + Vector3(0, top + 2.6 + ball * 1.7, 0), 0.8, BRASS)


## Middle of the ball on top of a tower.
static func tower_ball(tier: int) -> float:
	return tube_foot(tier) + TOWERS[tier].tall + 3.0 + TOWERS[tier].ball


static func tube_foot(tier: int) -> float:
	return TOWERS[tier].deck + 2.6


static func _side_tank(m: WGPropMeshes, at: Vector3, away: float) -> void:
	var p := at + Vector3(away, 0, 0)
	m.cone(p, 2.4, 2.4, 6.5, COPPER, 7)
	m.cone(p + Vector3(0, 6.5, 0), 2.4, 0.8, 1.6, COPPER.lightened(0.1), 7)
	m.cone(p + Vector3(0, 2.4, 0), 2.6, 2.6, 1.0, BRASS_DARK, 7)
	m.limb(p + Vector3(0, 7.4, 0), at + Vector3(away * 0.5, 9.4, 0), 0.7, BRASS)


## A stone furnace with a big glass tank on it.
static func refinery() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(15.0, 40.0)
	m.cone(Vector3(0, -14, 0), 17.0, 16.0, 16.0, STONE_DARK, 9, 0.06)
	m.cone(Vector3(0, 2, 0), 14.6, 14.2, 2.0, STONE_MID, 9, 0.05)
	m.cone(Vector3(0, 4, 0), 11.6, 9.4, 10.5, STONE, 8, 0.07)
	# Loose stones that make the wall look laid by hand.
	for i in 11:
		var way := _way(i, 11, 0.3)
		if way.z < 0.75:
			m.blob(way * (11.0 - 0.7 * (i % 3)) + Vector3(0, 6.0 + 3.0 * (i % 3), 0), Vector3(1.9, 1.3, 1.9), STONE_MID if i % 2 else STONE_DARK, 0.25, 6, 3)
	# The mouth of the fire: a pointed arch with embers.
	var front := Vector3(0, 4.0, 10.9)
	m.quad(front + Vector3(-3.2, 0, 0), front + Vector3(3.2, 0, 0), front + Vector3(3.0, 5.0, -0.6), front + Vector3(-3.0, 5.0, -0.6), HOLE, Vector3.BACK)
	m.triangle(front + Vector3(-3.0, 5.0, -0.6), front + Vector3(0, 8.4, -1.2), front + Vector3(3.0, 5.0, -0.6), Vector3.BACK, Vector3.BACK, Vector3.BACK, HOLE)
	for side: float in [-1.0, 1.0]:
		m.limb(front + Vector3(side * 3.7, -0.6, 0.2), front + Vector3(side * 3.5, 5.0, -0.3), 1.2, STONE_DARK, 4)
		m.limb(front + Vector3(side * 3.6, 4.8, -0.3), front + Vector3(0, 9.0, -0.9), 1.2, STONE_DARK, 4)
	for i in 5:
		m.blob(front + Vector3(-2.2 + i * 1.1, 0.7, 0.5), Vector3(0.9, 0.9 + 0.5 * (i % 2), 0.7), EMBER if i % 2 else Color("#ffd05a"), 0.3, 5, 3)
	# Brass seat and lid of the tank.
	m.cone(Vector3(0, 14.5, 0), 9.6, 9.0, 3.0, BRASS_DARK, 10)
	ring(m, TANK.foot + 0.2, TANK.radius + 0.3, 0.9, BRASS, 10)
	ring(m, TANK.foot + TANK.tall * 0.52, TANK.radius + 0.3, 0.6, BRASS_DARK, 10)
	for i in 5:
		var p := _way(i, 5, 0.5) * (TANK.radius + 0.5) + Vector3(0, TANK.foot, 0)
		m.limb(p, p + Vector3(0, TANK.tall * 1.3, 0), 0.55, BRASS, 4)
	var lid: float = TANK.foot + TANK.tall
	m.cone(Vector3(0, lid, 0), TANK.radius + 1.3, TANK.radius + 1.3, 1.6, BRASS, 10)
	m.cone(Vector3(0, lid + 1.6, 0), TANK.radius + 0.6, 2.2, 4.2, COPPER, 9, 0.04)
	m.cone(Vector3(0, lid + 5.6, 0), 1.8, 1.8, 2.2, BRASS_DARK, 7)
	m.blob(Vector3(0, lid + 8.6, 0), Vector3(1.7, 1.5, 1.7), BRASS, 0.0)
	# A crooked chimney on the left.
	m.limb(Vector3(-9.0, 9.0, -4.0), Vector3(-14.0, 14.0, -5.0), 2.4, COPPER, 6)
	m.cone(Vector3(-13.6, 11.5, -5.0), 2.4, 2.0, 27.0, COPPER, 7, 0.06)
	m.cone(Vector3(-13.6, 24.0, -5.0), 2.6, 2.6, 1.4, BRASS_DARK, 7)
	m.cone(Vector3(-13.6, 38.0, -5.0), 2.9, 2.9, 1.8, BRASS_DARK, 7)
	m.limb(Vector3(-13.6, 32.0, -5.0), Vector3(-5.0, lid + 3.0, -2.0), 1.2, COPPER)
	# The small tank and its pipes on the right.
	var s: Vector3 = SIDE_TANK.at
	m.cone(Vector3(s.x, 2.0, s.z), 3.8, 3.4, s.y - 2.0, WOOD_DARK, 7)
	m.cone(s + Vector3(0, -0.6, 0), 3.3, 3.3, 1.0, BRASS, 8)
	m.cone(s + Vector3(0, SIDE_TANK.tall - 0.4, 0), 3.3, 1.2, 2.0, BRASS, 8)
	m.limb(s + Vector3(0, SIDE_TANK.tall + 1.2, 0), s + Vector3(0, SIDE_TANK.tall + 7.0, -1.0), 1.0, COPPER)
	m.limb(s + Vector3(0, SIDE_TANK.tall + 6.6, -1.0), Vector3(TANK.radius, TANK.foot + 8.0, 1.0), 1.0, COPPER)
	# A gauge that nobody can read.
	m.limb(Vector3(-6.8, 11.0, 7.0), Vector3(-7.8, 11.4, 9.2), 2.9, BRASS_DARK, 9)
	m.limb(Vector3(-7.6, 11.35, 8.9), Vector3(-8.0, 11.5, 9.7), 2.6, CREAM, 9)
	m.limb(Vector3(-8.1, 11.6, 10.1), Vector3(-7.0, 12.6, 10.3), 0.35, COPPER, 4)
	# Firewood.
	for i in 5:
		m.limb(Vector3(5.0 + (i % 3) * 1.9, 4.8 + (1.6 if i > 2 else 0.0), 11.0 - (i % 2) * 0.6), Vector3(5.6 + (i % 3) * 1.9, 4.8 + (1.6 if i > 2 else 0.0), 15.0), 1.0, WOOD if i % 2 else WOOD_DARK, 6)
	return m.mesh()


## A pointed stone arch with a crane in it, over a cup for one orb.
static func assembly() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(14.0, 38.0)
	m.cone(Vector3(0, -14, 0), 17.5, 16.6, 16.0, STONE_DARK, 10, 0.05)
	m.cone(Vector3(0, 2, 0), 14.6, 14.2, 2.0, STONE, 10, 0.05)
	# The drum with its cup.
	m.cone(Vector3(0, 4, 0), 7.6, 6.8, 6.0, WOOD, 10, 0.03)
	ring(m, 5.0, 7.7, 0.7, BRASS_DARK, 10)
	ring(m, 9.4, 7.1, 0.7, BRASS_DARK, 10)
	m.cone(Vector3(0, 10, 0), 3.0, 4.6, 2.8, BRASS, 9)
	for i in 5:
		var way := _way(i, 5)
		m.limb(way * 4.0 + Vector3(0, 12.0, 0), way * 5.0 + Vector3(0, 14.6, 0), 0.6, BRASS_DARK, 4)
	for side: float in [-1.0, 1.0]:
		for i in 6:
			WGLandmarks._block(m, Vector3(side * (13.4 - 0.18 * i), 6.0 + i * 4.0, 0), Vector3(2.4 + 0.25 * (i % 2), 1.95, 2.9 - 0.25 * (i % 2)), STONE if i % 2 else STONE_MID)
		m.limb(Vector3(side * 12.4, 27.0, 0), Vector3(side * 8.0, 35.0, 0), 2.7, STONE, 4)
		m.limb(Vector3(side * 8.4, 34.4, 0), Vector3(0, 41.5, 0), 2.6, STONE_MID, 4)
		# Lanterns.
		m.limb(Vector3(side * 11.0, 24.0, 1.0), Vector3(side * 8.4, 24.4, 3.4), 0.5, BRASS_DARK, 4)
		m.blob(Vector3(side * 8.4, 22.4, 3.4), Vector3(1.1, 1.5, 1.1), Color("#ffd98a"), 0.0, 6, 4)
		m.cone(Vector3(side * 8.4, 23.6, 3.4), 1.5, 0.3, 1.3, BRASS_DARK, 6)
	# The winch in the point of the arch, and the pipe that brings the liquid.
	m.cone(Vector3(0, SPOUT + 0.4, 0), 2.0, 2.4, 7.4, BRASS, 8)
	m.limb(Vector3(-2.6, 36.4, 1.6), Vector3(2.6, 36.4, 1.6), 1.9, WOOD_DARK, 8)
	m.limb(Vector3(2.0, 34.0, -1.0), Vector3(15.6, 31.0, -3.4), 1.2, COPPER)
	m.cone(Vector3(15.6, 2.0, -3.4), 1.5, 1.3, 30.0, COPPER, 7)
	m.cone(Vector3(15.6, 15.0, -3.4), 2.0, 2.0, 1.4, BRASS_DARK, 7)
	# Tools on a bench.
	WGLandmarks._block(m, Vector3(-9.5, 6.8, 8.6), Vector3(3.6, 0.5, 2.0), WOOD)
	for x: float in [-12.4, -6.6]:
		m.limb(Vector3(x, 3.0, 8.6), Vector3(x, 6.6, 8.6), 0.7, WOOD_DARK, 4)
	m.blob(Vector3(-10.6, 8.2, 8.6), Vector3(1.3, 1.2, 1.3), CREAM, 0.1, 6, 3)
	m.limb(Vector3(-8.6, 7.6, 7.6), Vector3(-6.6, 7.8, 9.6), 0.4, BRASS_DARK, 4)
	return m.mesh()


## The part that moves: three brass fingers on a rod. Its middle is the middle of the orb it holds.
static func claw() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.limb(Vector3(0, 6.4, 0), Vector3(0, 19.0, 0), 0.8, BRASS_DARK, 6)
	m.cone(Vector3(0, 5.8, 0), 2.6, 1.4, 2.0, BRASS, 8)
	for i in 3:
		var way := _way(i, 3, 0.25)
		m.limb(way * 1.6 + Vector3(0, 6.4, 0), way * 5.8 + Vector3(0, 3.2, 0), 0.8, BRASS)
		m.limb(way * 5.8 + Vector3(0, 3.4, 0), way * 4.9 + Vector3(0, -1.8, 0), 0.7, BRASS)
	return m.mesh()


## A wheel of brass that rides up and down a tower's column, one metre in radius.
static func hoop() -> ArrayMesh:
	var m := WGPropMeshes.new()
	ring(m, 0.0, 1.0, 0.075, BRASS, 12)
	for i in 4:
		var way := _way(i, 4)
		m.limb(way * 0.98, way * 1.24, 0.07, COPPER, 5)
	return m.mesh()


## Shelves for the finished orbs under a straw roof.
static func storage() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(14.0, 40.0)
	m.cone(Vector3(0, -14, 0), 16.5, 15.4, 16.0, STONE_DARK, 9, 0.06)
	m.cone(Vector3(0, 2, 0), 13.4, 13.0, 1.8, STONE_MID, 9, 0.05)
	# A wall of planks at the back.
	for i in 6:
		var x := -8.3 + i * 3.3
		WGLandmarks._block(m, Vector3(x, 18.4 + 0.5 * (i % 2), -4.6), Vector3(1.55, 14.8, 0.6), WOOD_DARK if i % 2 else WOOD_DARK.lightened(0.10))
	for x: float in [-9.8, 9.8]:
		for z: float in [-4.6, 6.4]:
			m.cone(Vector3(x, 2.6, z), 1.3, 1.1, 31.5, WOOD, 6, 0.06)
		m.limb(Vector3(x, 6.0, -4.6), Vector3(x, 14.0, 6.4), 0.6, WOOD_DARK, 4)
	for k in 3:
		var y := RACK[k * 2].y - RACK_BALL - 0.9
		WGLandmarks._block(m, Vector3(0, y, 1.0), Vector3(9.6, 0.55, 5.4), WOOD if k % 2 else WOOD.darkened(0.12))
		for side in 2:
			m.cone(RACK[k * 2 + side] + Vector3(0, -RACK_BALL - 0.5, 0), 1.6, 2.6, 1.2, BRASS, 8)
	# Straw roof in rows, with a knob, like a certain hat.
	m.cone(Vector3(0, 32.4, 0), 17.0, 11.0, 4.6, STRAW.darkened(0.10), 11, 0.08)
	m.cone(Vector3(0, 35.6, 0), 12.6, 6.6, 4.6, STRAW, 11, 0.08)
	m.cone(Vector3(0, 38.8, 0), 8.0, 0.0, 6.4, STRAW.lightened(0.08), 10, 0.08)
	m.blob(Vector3(0, 45.0, 0), Vector3(1.3, 1.3, 1.3), WOOD_DARK, 0.1, 6, 4)
	# A ladder and a lantern.
	for x: float in [5.6, 9.0]:
		m.limb(Vector3(x, 3.6, 10.6), Vector3(x, 25.0, 7.2), 0.5, WOOD_DARK, 4)
	for i in 6:
		m.limb(Vector3(5.6, 6.0 + i * 3.4, 10.2 - i * 0.54), Vector3(9.0, 6.0 + i * 3.4, 10.2 - i * 0.54), 0.4, WOOD, 4)
	m.limb(Vector3(-9.8, 27.0, 6.4), Vector3(-11.6, 26.6, 9.6), 0.5, BRASS_DARK, 4)
	m.blob(Vector3(-11.6, 24.4, 9.6), Vector3(1.2, 1.6, 1.2), Color("#ffd98a"), 0.0, 6, 4)
	return m.mesh()


## An open tube of glass, one metre high and wide.
static func tube() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for i in 20:
		var a := _way(i, 20)
		var b := _way(i + 1, 20)
		for corner: Array in [[a, 0.0], [a, 1.0], [b, 1.0], [a, 0.0], [b, 1.0], [b, 0.0]]:
			points.append(corner[0] + Vector3(0, corner[1], 0))
			normals.append(corner[0])
			uvs.append(Vector2(0, corner[1]))
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## The dragon's bed: a heap of gold with everything it ever collected, between the stumps of an arch.
static func hoard() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(66.0, 16.0)
	var gold := Color("#d79a33")
	var pale := Color("#f0c763")
	var dull := Color("#a8712a")
	# Deep feet, because the ground may slope.
	m.cone(Vector3(0, -26, 0), 84.0, 72.0, 28.0, STONE_DARK, 15, 0.12)
	m.cone(Vector3(0, 0, 0), 68.0, 50.0, 8.0, dull, 17, 0.10)
	m.cone(Vector3(0, 6, 0), 54.0, 38.0, 7.0, gold, 15, 0.10)
	for i in 26:
		var a := i * 2.399
		var far := 26.0 + 38.0 * WGHash.unit(71, i)
		var high := clampf((68.0 - far) * 0.42, 1.0, 11.0)
		m.blob(Vector3(cos(a) * far, high, sin(a) * far), Vector3(9.0, 3.4, 8.0) * (0.7 + 0.7 * WGHash.unit(72, i)), [gold, pale, dull][i % 3], 0.25, 8, 4)
	# Coins the size of cart wheels, some of them standing in the heap.
	for i in 60:
		var a := i * 2.399 + 0.8
		var far := 40.0 + 34.0 * WGHash.unit(73, i)
		var at := Vector3(cos(a) * far, clampf((70.0 - far) * 0.42, 1.5, 12.0) + 1.0, sin(a) * far)
		var way := Vector3(WGHash.unit(74, i) - 0.5, 0.35 + WGHash.unit(75, i) * 0.8, WGHash.unit(76, i) - 0.5).normalized()
		m.limb(at, at + way * 0.8, 2.6, pale if i % 3 else gold, 8)
	# Crowns, a goblet and a chest that no longer closes.
	for i in 4:
		var a := 0.5 + i * 1.7
		var at := Vector3(cos(a) * 57.0, 6.0, sin(a) * 57.0)
		m.cone(at, 4.4, 5.0, 3.6, pale, 9)
		for k in 7:
			var w := _way(k, 7) * 4.6
			m.cone(at + w + Vector3(0, 3.4, 0), 1.3, 0.0, 4.4, pale if k % 2 else gold, 4)
	m.cone(Vector3(-30, 8, 50), 3.4, 1.0, 4.0, BRASS, 8)
	m.cone(Vector3(-30, 11, 50), 1.0, 4.4, 7.0, BRASS, 8)
	var chest := Vector3(34, 6, 48)
	for x: float in [-6.0, 0.0, 6.0]:
		m.limb(chest + Vector3(x, 0, 0), chest + Vector3(x, 9, 0), 3.6, WOOD if x else WOOD_DARK, 4)
	m.blob(chest + Vector3(0, 9, 0), Vector3(8, 3.5, 5), pale, 0.3)
	m.limb(chest + Vector3(-9, 12, -5), chest + Vector3(9, 15, -7), 4.0, WOOD_DARK, 5)
	# The arch it moved in under, and what is left of the rest.
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(side * 74.0, -20, 18)
		for i in 5:
			m.cone(foot + Vector3(-side * i * i * 0.9, 20.0 * i, 0), 10.5 - i * 0.7, 10.0 - i * 0.7, 20.6, [STONE, STONE_MID, STONE_DARK][i % 3], 7, 0.10)
		if side > 0.0:
			m.limb(foot + Vector3(-14, 78, 0), foot + Vector3(-44, 106, 0), 8.0, STONE, 6)
	for i in 9:
		var a := 0.3 + i * 0.7
		var far := 78.0 + 10.0 * WGHash.unit(77, i)
		m.blob(Vector3(cos(a) * far, 1, sin(a) * far), Vector3(9, 8, 8) * (0.5 + 0.8 * WGHash.unit(78, i)), [STONE_DARK, STONE_MID][i % 2], 0.35, 7, 4)
	return m.mesh()


static func ring(m: WGPropMeshes, y: float, r: float, thick: float, color: Color, sides := 10) -> void:
	for i in sides:
		m.limb(_way(i, sides) * r + Vector3(0, y, 0), _way(i + 1, sides) * r + Vector3(0, y, 0), thick, color, 4)


static func _way(i: int, of: int, turn := 0.0) -> Vector3:
	var a := TAU * (i + turn) / of
	return Vector3(cos(a), 0, sin(a))


## Steps, an altar and a pointed arch: the shrine of WGLandmarks in metres.
static func shrine() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.append_from(WGLandmarks._shrine_mesh(), 0, Transform3D(Basis.from_scale(Vector3.ONE * WGLandmarks.TOWN_SHRINE), Vector3.ZERO))
	return tool.commit()


## A warm green pool in a ring of smooth stones, with eggs in the mud and one that has already had enough of it.
static func pool() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(14.0, 12.0)
	m.cone(Vector3(0, -12, 0), 19.0, 17.0, 13.0, Color("#6f4629"), 13, 0.07)
	m.cone(Vector3(0, 0.8, 0), 13.4, 13.4, 0.9, Color("#5c7f2a"), 13)
	m.cone(Vector3(-1.0, 1.1, 0.6), 10.0, 10.0, 0.9, Color("#8fae4a"), 12)
	m.cone(Vector3(-2.0, 1.4, 1.2), 5.6, 5.6, 0.9, Color("#b9d060"), 11)
	for i in 13:
		var way := _way(i, 13)
		var s := 2.4 + 0.9 * ((i * 5) % 3)
		m.blob(way * 14.4 + Vector3(0, 1.4, 0), Vector3(s, s * 0.8, s), [STONE, STONE_MID, STONE_DARK][i % 3], 0.12, 8, 5)
	# Bubbles.
	for i in 5:
		m.blob(Vector3(cos(i * 2.4) * (3.0 + i), 2.5, sin(i * 2.4) * (3.0 + i)), Vector3.ONE * (0.6 + 0.25 * (i % 3)), Color("#dbe99a"), 0.0, 7, 4)
	# A nest of eggs, spotted, at the back.
	m.cone(Vector3(5.5, 1.2, -6.5), 6.4, 5.0, 2.6, STRAW.darkened(0.1), 10, 0.14)
	for i in 6:
		var at := Vector3(5.5, 5.2, -6.5) + _way(i, 5) * (2.9 if i < 5 else 0.0) + Vector3(0, 1.6 if i == 5 else 0.0, 0)
		m.blob(at, Vector3(1.8, 2.5, 1.8), CREAM if i % 2 else Color("#d9dcae"), 0.0, 9, 7)
		m.blob(at + Vector3(-0.6, 0.8, 1.35), Vector3(0.6, 0.7, 0.4), Color("#7d9f3f"), 0.1, 6, 4)
		m.blob(at + Vector3(0.7, -0.4, 1.45), Vector3(0.45, 0.5, 0.35), Color("#7d9f3f"), 0.1, 6, 4)
	# Somebody looks out of a broken one, unimpressed.
	var egg := Vector3(-7.4, 2.6, -5.0)
	m.cone(egg - Vector3(0, 1.0, 0), 2.2, 3.4, 3.6, CREAM, 9, 0.12)
	m.blob(egg + Vector3(0, 4.2, 0), Vector3(2.7, 2.4, 2.4), Color("#86a838"), 0.05, 10, 7)
	m.blob(egg + Vector3(0, 3.6, 2.6), Vector3(0.8, 0.8, 1.5), Color("#a9c24e"), 0.05, 7, 5)
	for side: float in [-1.0, 1.0]:
		m.limb(egg + Vector3(side * 2.2, 4.6, 0), egg + Vector3(side * 6.0, 5.6, 0.6), 0.9, Color("#7d9f3f"), 5)
		m.blob(egg + Vector3(side * 1.1, 4.9, 2.0), Vector3(0.6, 0.55, 0.4), Color("#f0d66a"), 0.0, 7, 4)
		m.blob(egg + Vector3(side * 1.1, 5.35, 2.05), Vector3(0.75, 0.35, 0.5), Color("#5c7f2a"), 0.0, 7, 4)
	# Reeds, and a ladle on a post for the one who stirs.
	for i in 9:
		var foot := Vector3(-11.0 + (i % 3) * 1.6, 1.0, 6.0 + (i / 3) * 1.8)
		m.leaf(foot, Vector3(0.12 * (i % 3 - 1), 1, 0.1), 9.0 + i % 4, 0.6, Color("#7d9f3f") if i % 2 else Color("#5c7f2a"))
		if i % 3 == 0:
			m.blob(foot + Vector3(0, 9.4, 0.4), Vector3(0.7, 1.8, 0.7), WOOD_DARK, 0.0, 6, 5)
	m.cone(Vector3(11.5, 1.0, 6.5), 0.8, 0.6, 13.0, WOOD, 6, 0.05)
	m.limb(Vector3(11.5, 12.6, 6.5), Vector3(5.0, 3.0, 4.5), 0.6, WOOD_DARK, 5)
	m.blob(Vector3(4.6, 2.6, 4.4), Vector3(1.6, 1.1, 1.6), WOOD, 0.05, 8, 4)
	return m.mesh()


## A slip of logs with the ribs of something large on it, under a crane.
static func shipyard() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(18.0, 34.0)
	m.cone(Vector3(0, -14, 0), 25.0, 23.4, 15.0, Color("#845634"), 13, 0.06)
	# The slip.
	for i in 7:
		var z := -15.0 + i * 5.2
		m.limb(Vector3(-10.0, 2.2, z), Vector3(8.0, 2.2, z), 1.2, WOOD_DARK if i % 2 else WOOD, 7)
	for x: float in [-6.0, 4.0]:
		m.limb(Vector3(x, 3.8, -18.0), Vector3(x, 3.8, 19.0), 1.0, WOOD, 6)
	# Keel and ribs, planked on one side only.
	m.limb(Vector3(-1, 5.4, -17.0), Vector3(-1, 5.4, 15.0), 1.4, WOOD_DARK, 7)
	for i in 7:
		var t := i / 6.0
		var wide := 3.0 + sin(t * PI) * 6.0
		var z := lerpf(-15.0, 13.0, t)
		for side: float in [-1.0, 1.0]:
			var low := Vector3(-1 + side * wide * 0.75, 7.0, z)
			m.limb(Vector3(-1, 5.6, z), low, 0.9, CREAM.darkened(0.05), 5)
			m.limb(low, Vector3(-1 + side * wide, 15.0, z), 0.8, CREAM.darkened(0.05), 5)
	for k in 4:
		for i in 5:
			var a := i / 6.0
			var b := (i + 1) / 6.0
			var y := 7.4 + k * 1.9
			if i + k > 5:
				continue
			WGLandmarks._block(m, Vector3(-1 - (3.0 + sin((a + b) * 0.5 * PI) * 6.0) * (0.78 + k * 0.07) - 0.6, y, lerpf(-15.0, 13.0, (a + b) * 0.5)), Vector3(0.4, 0.85, 2.5), WOOD if (i + k) % 2 else WOOD.darkened(0.14))
	# The crane: two legs, a beam, a rope and a stone that has been hanging there for a while.
	for z: float in [-6.0, 6.0]:
		m.limb(Vector3(16.0, 0.5, z), Vector3(12.0, 34.0, 0), 1.5, WOOD_DARK, 7)
	m.limb(Vector3(18.0, 28.0, 0), Vector3(-5.0, 39.0, 0), 1.4, WOOD, 7)
	m.limb(Vector3(12.0, 34.0, 0), Vector3(-4.0, 38.4, 0), 0.4, Color("#c9a86a"), 4)
	m.limb(Vector3(-4.4, 38.0, 0), Vector3(-4.4, 25.0, 0), 0.4, Color("#c9a86a"), 4)
	m.blob(Vector3(-4.4, 23.0, 0), Vector3(2.8, 2.4, 2.6), STONE_MID, 0.14, 8, 6)
	m.blob(Vector3(18.0, 26.6, 0), Vector3(2.4, 2.8, 2.4), STONE_DARK, 0.14, 8, 6)
	# Planks, a barrel, and a plan nobody follows.
	for i in 6:
		m.limb(Vector3(12.0 + (i % 3) * 1.9, 2.0 + (1.7 if i > 2 else 0.0), 9.0), Vector3(12.0 + (i % 3) * 1.9, 2.0 + (1.7 if i > 2 else 0.0), 19.0), 0.9, WOOD if i % 2 else WOOD.lightened(0.12), 5)
	m.cone(Vector3(-16.0, 0.8, 9.0), 2.6, 2.4, 6.0, WOOD, 9)
	m.limb(Vector3(-17.5, 0.8, -4.0), Vector3(-17.5, 11.0, -5.0), 0.7, WOOD_DARK, 5)
	m.limb(Vector3(-17.5, 0.8, 4.0), Vector3(-17.5, 11.0, 3.0), 0.7, WOOD_DARK, 5)
	m.quad(Vector3(-17.0, 4.0, 3.6), Vector3(-17.2, 11.4, 3.0), Vector3(-17.2, 11.4, -5.0), Vector3(-17.0, 4.0, -4.4), CREAM, Vector3.RIGHT)
	m.limb(Vector3(-16.6, 6.4, 1.6), Vector3(-16.6, 7.2, -3.0), 0.35, COPPER, 4)
	m.limb(Vector3(-16.6, 9.4, 1.0), Vector3(-16.6, 7.2, -3.0), 0.35, COPPER, 4)
	m.limb(Vector3(-16.6, 6.4, 1.6), Vector3(-16.6, 9.4, 1.0), 0.35, COPPER, 4)
	return m.mesh()
