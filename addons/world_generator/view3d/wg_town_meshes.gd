@tool
class_name WGTownMeshes
extends RefCounted
## Everything in a stone age town, built in code from hide, bone, wood and rough stone. Buildings are in
## metres and stand on the origin with their door towards +Z. Villagers are about one unit tall, face -Z
## and move with creature.gdshader. Whatever is white takes the color of its nation.

const STONE := Color("#969d92")
const STONE_DARK := Color("#737a72")
const STONE_MID := Color("#858c82")
const WOOD := Color("#a27044")
const WOOD_DARK := Color("#6e472a")
const STRAW := Color("#dcae52")
const HIDE := Color("#b98a5a")
const HIDE_DARK := Color("#8a5f3c")
const BONE := Color("#efe3c6")
const HOLE := Color("#241a20")
const EMBER := Color("#ff8a2b")
const SOIL := Color("#6f4629")
const SOIL_LIGHT := Color("#845634")
const SKIN := {"main": "#86a838", "belly": "#a9c24e", "mark": "#5c7f2a", "horn": "#d8c9a4", "eye": "#f0d66a", "pattern": "spots", "glow": "#ffb347"}
## A short body with a big nose, thick arms and ears that stick out.
const GOBLIN := {"length": 0.10, "chest": 0.17, "waist": 0.165, "hip": 0.15, "wide": 1.12, "rise": 0.25, "sag": -0.02, "leg": 0.27, "pairs": 1,
	"stance": "bird", "leg_thick": 0.080, "foot": "paw", "arms": 0.46, "neck": 0.05, "neck_up": 66.0, "neck_thick": 0.085, "head": 0.175,
	"snout": 0.05, "snout_thick": 0.095, "snout_down": 12.0, "nose": "none", "ears": "goblin", "ear": 0.24, "eye": 0.040, "eye_high": 0.34,
	"mood": 0.35, "tail": 0.0}


## What later ages use instead of hide, bone and straw. The Stone Age keeps what it has.
static func building(kind: String, age := 0) -> ArrayMesh:
	var made := _building(kind)
	if age <= 0:
		return made
	var look: Dictionary = WGCityMeshes.LOOKS[clampi(age, 0, WGCityMeshes.LOOKS.size() - 1)]
	var swap := {HIDE: look.wall, HIDE_DARK: look.roof, BONE: look.show, STRAW: look.roof}
	var arrays := made.surface_get_arrays(0)
	var paint: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i in paint.size():
		# Trodden ground stays trodden ground.
		if paint[i].a < 0.5 or paint[i].is_equal_approx(Color("#c49a62")):
			continue
		for from: Color in swap:
			var c := paint[i]
			# Lighter and darker shades of it as well.
			var share := c.v / from.v
			if absf(c.h - from.h) < 0.03 and absf(c.s - from.s) < 0.14 and share > 0.7 and share < 1.3:
				paint[i] = Color(minf(swap[from].r * share, 1.0), minf(swap[from].g * share, 1.0), minf(swap[from].b * share, 1.0), c.a)
				break
	arrays[Mesh.ARRAY_COLOR] = paint
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


static func _building(kind: String) -> ArrayMesh:
	match kind:
		"hearth": return _hearth()
		"hut": return _hut()
		"camp": return _camp()
		"garden": return _garden()
		"bench": return _bench()
		"totem": return _totem()
		"guild": return _guild()
		"market": return _market()
		"yard": return _yard()
		"rock": return _rock()
		"pool": return WGBuildingMeshes.pool()
		"refinery": return WGBuildingMeshes.refinery()
		"assembly": return WGBuildingMeshes.assembly()
		"storage": return WGBuildingMeshes.storage()
		"tower": return WGBuildingMeshes.tower(0)
		"shrine": return WGBuildingMeshes.shrine()
		"shipyard": return WGBuildingMeshes.shipyard()
	var out := WGLandMeshes.building(kind)
	if out:
		return out
	var guard := WGDefenseMeshes.building(kind)
	return guard.mesh() if guard else _hut()


## A wide ring of stones around a fire, seats made of logs, and an arch of tusks.
static func _hearth() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(17.0, 16.0)
	m.cone(Vector3(0, -12, 0), 27.0, 25.0, 13.0, SOIL_LIGHT, 13, 0.08)
	m.cone(Vector3(0, 1, 0), 24.6, 22.0, 0.8, Color("#c49a62"), 13, 0.06)
	for i in 11:
		var way := _way(i, 11)
		m.blob(way * 7.2 + Vector3(0, 2.2, 0), Vector3(2.5, 2.0 + 0.5 * (i % 3), 2.3), [STONE, STONE_MID, STONE_DARK][i % 3], 0.3, 7, 4)
	m.cone(Vector3(0, 1.4, 0), 5.6, 5.0, 0.8, HOLE, 9)
	for i in 5:
		var way := _way(i, 5, 0.2)
		m.limb(way * 4.6 + Vector3(0, 2.0, 0), Vector3(0, 7.4, 0) - way * 0.8, 0.9, WOOD_DARK if i % 2 else WOOD)
	for i in 7:
		var way := _way(i, 7) * 1.8
		m.cone(way + Vector3(0, 2.0, 0), 1.7, 0.0, 5.0 + 2.4 * (i % 3), [EMBER, Color("#ffd05a"), Color("#e8622a")][i % 3], 5, 0.1)
	# Logs to sit on.
	for i in 4:
		var a := _way(i, 4, 0.62)
		var side := Vector3(-a.z, 0, a.x) * 4.6
		m.limb(a * 14.0 - side + Vector3(0, 2.8, 0), a * 14.0 + side + Vector3(0, 2.8, 0), 1.7, WOOD if i % 2 else WOOD_DARK.lightened(0.1), 7)
	# Two tusks taller than any goblin has a right to own, tied together at the tips.
	for side: float in [-1.0, 1.0]:
		var path := [Vector3(side * 15.5, 0, -15.0), Vector3(side * 17.2, 8, -15.4), Vector3(side * 15.4, 16, -15.4), Vector3(side * 10.4, 22.6, -15.0), Vector3(side * 2.0, 26.4, -14.6)]
		for i in 4:
			m.limb(path[i], path[i + 1], 2.5 - i * 0.42, BONE if i % 2 else BONE.darkened(0.07), 7)
		m.cone(Vector3(side * 15.5, -4, -15.0), 4.2, 3.2, 7.0, STONE_DARK, 7, 0.15)
	m.blob(Vector3(0, 26.2, -14.6), Vector3(2.4, 1.8, 1.9), HIDE_DARK, 0.2, 6, 4)
	_skull(m, Vector3(0, 21.6, -13.6), 3.0)
	m.limb(Vector3(0, 26, -14.4), Vector3(0, 23.6, -13.8), 0.35, HIDE_DARK, 4)
	return m.mesh()


## A round hut of hides over a frame of bones, with a crooked smoke hole.
static func _hut() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(10.0, 17.0)
	m.cone(Vector3(0, -10, 0), 14.4, 13.6, 11.2, STONE_DARK, 10, 0.08)
	for i in 10:
		var way := _way(i, 10, 0.5)
		if way.z < 0.86:
			m.blob(way * 12.4 + Vector3(0, 1.8, 0), Vector3(2.4, 1.9, 2.1), STONE if i % 2 else STONE_MID, 0.3, 6, 4)
	m.cone(Vector3(0, 1.0, 0), 11.8, 10.4, 5.6, HIDE_DARK, 9, 0.05)
	m.cone(Vector3(0, 6.4, 0), 11.0, 7.4, 5.4, HIDE, 9, 0.07)
	m.cone(Vector3(0.4, 11.4, 0), 8.2, 2.4, 5.2, HIDE.lightened(0.08), 9, 0.08)
	m.cone(Vector3(0.6, 16.2, 0), 1.7, 1.9, 0.9, HOLE, 7)
	# Ribs hold the hides down.
	for i in 6:
		var way := _way(i, 6, 0.25)
		var foot := way * 12.0 + Vector3(0, 1.0, 0)
		var knee := way * 11.2 + Vector3(0, 7.4, 0)
		m.limb(foot, knee, 0.85, BONE, 5)
		m.limb(knee, way * 7.0 + Vector3(0.3, 12.6, 0), 0.7, BONE.darkened(0.05), 5)
		m.limb(way * 7.1 + Vector3(0.3, 12.4, 0), Vector3(0.5, 19.4 + (i % 3), 0) - way * 2.0, 0.55, BONE, 5)
	# The door: two bones, a hide and darkness.
	m.quad(Vector3(-3.2, 0.8, 12.3), Vector3(3.2, 0.8, 12.3), Vector3(2.4, 8.6, 11.2), Vector3(-2.4, 8.6, 11.2), HOLE, Vector3.BACK)
	m.limb(Vector3(-3.8, 0.4, 12.6), Vector3(-2.2, 9.6, 11.8), 0.9, BONE, 6)
	m.limb(Vector3(3.8, 0.4, 12.6), Vector3(2.2, 9.6, 11.8), 0.9, BONE, 6)
	m.limb(Vector3(-4.6, 9.2, 11.9), Vector3(4.6, 9.8, 11.9), 0.8, WOOD_DARK, 5)
	m.quad(Vector3(-3.0, 9.2, 12.5), Vector3(0.0, 9.4, 12.5), Vector3(-1.4, 3.2, 13.5), Vector3(-4.0, 3.8, 13.3), HIDE.lightened(0.12), Vector3(0, 0.3, 1).normalized())
	_skull(m, Vector3(0, 11.4, 12.0), 1.7)
	return m.mesh()


## A lean-to of straw on four posts. What was dropped here lies under it.
static func _camp() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(12.0, 14.0)
	m.cone(Vector3(0, -10, 0), 17.0, 16.0, 10.8, SOIL_LIGHT, 11, 0.09)
	for x: float in [-10.5, 10.5]:
		m.limb(Vector3(x, 0, -8.0), Vector3(x * 0.97, 10.0, -8.0), 1.3, WOOD_DARK, 6)
		m.limb(Vector3(x, 0, 8.0), Vector3(x * 0.98, 16.5, 8.0), 1.3, WOOD, 6)
		m.limb(Vector3(x, 9.6, -9.0), Vector3(x, 16.8, 9.4), 0.9, WOOD_DARK, 5)
	m.limb(Vector3(-12.4, 16.6, 8.2), Vector3(12.4, 16.4, 8.2), 1.0, WOOD, 5)
	# Bundles of straw, laid from low to high.
	for row in 4:
		for i in 7:
			var z := -10.6 + row * 5.0
			var x := -11.4 + i * 3.8 + (0.6 if row % 2 else 0.0)
			var tone := STRAW.darkened(0.16 * WGHash.unit(95, row, i))
			m.limb(Vector3(x, 10.4 + row * 2.1 + 2.7, z + 6.4), Vector3(x + 0.5, 10.4 + row * 2.1 - 0.6, z - 0.8), 2.1, tone, 6)
	# Stakes on the weather side, and a pot.
	for i in 6:
		m.limb(Vector3(-9.0 + i * 3.6, 0.4, -9.4), Vector3(-9.0 + i * 3.6 + 0.4, 7.6 + (i * 7 % 3), -9.6), 1.0, WOOD if i % 2 else WOOD_DARK, 5)
	m.cone(Vector3(13.6, 0.6, 5.0), 1.8, 2.6, 2.6, Color("#a8583a"), 8)
	m.cone(Vector3(13.6, 3.2, 5.0), 2.6, 1.7, 1.4, Color("#b5603c"), 8)
	return m.mesh()


## Raised beds with fat mushrooms, a fence of sticks and somebody made of straw who watches over them.
static func _garden() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(9.0, 7.0)
	m.cone(Vector3(0, -10, 0), 17.4, 16.6, 10.7, SOIL_LIGHT, 12, 0.07)
	for bed in 3:
		var z := -8.6 + bed * 8.2
		var half := 10.6 if bed == 1 else 8.4
		m.limb(Vector3(-half, 0.8, z), Vector3(half * 1.3, 0.8, z), 2.5, SOIL, 7)
		for i in 5:
			var x := lerpf(-half + 1.0, half - 1.0, i / 4.0)
			var tall := 2.6 + 2.2 * WGHash.unit(96, bed, i)
			var foot := Vector3(x, 2.0, z + 0.8 * sin(i * 2.0))
			m.cone(foot, 0.9, 0.7, tall, Color("#e3d3ac"), 6)
			var cap := Color("#b5533c") if (i + bed) % 3 else Color("#a45f98")
			m.cone(foot + Vector3(0, tall - 0.3, 0), 2.3, 1.7, 0.8, cap.darkened(0.08), 8, 0.06)
			m.cone(foot + Vector3(0, tall + 0.4, 0), 1.9, 0.3, 1.4, cap, 8, 0.06)
	for i in 12:
		var way := _way(i, 12, 0.5)
		if way.z > 0.9:
			continue
		var p := way * 16.0
		m.limb(p + Vector3(0, -1, 0), p + Vector3(0.3, 5.2 + (i % 3) * 0.7, 0), 0.65, WOOD if i % 2 else WOOD_DARK, 5)
		if _way(i + 1, 12, 0.5).z <= 0.9:
			m.limb(p + Vector3(0, 3.6, 0), _way(i + 1, 12, 0.5) * 16.0 + Vector3(0, 3.2, 0), 0.4, WOOD_DARK, 4)
	var pole := Vector3(11.0, 0, -3.6)
	m.limb(pole, pole + Vector3(0, 11, 0), 0.7, WOOD_DARK, 5)
	m.limb(pole + Vector3(-4.4, 7.4, 0), pole + Vector3(4.4, 8.4, 0), 0.6, WOOD, 5)
	m.cone(pole + Vector3(0, 3.6, 0), 3.0, 1.6, 5.0, STRAW, 7, 0.2)
	m.blob(pole + Vector3(0, 10.4, 0), Vector3(1.8, 1.9, 1.7), HIDE, 0.12, 7, 5)
	m.cone(pole + Vector3(0, 11.4, 0), 3.2, 0.4, 2.2, STRAW.darkened(0.08), 8, 0.1)
	return m.mesh()


## A slab on two rocks, flint everywhere, and an axe nobody dares to pull out of the block.
static func _bench() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(10.0, 8.0)
	m.cone(Vector3(0, -10, 0), 14.6, 13.8, 10.8, SOIL_LIGHT, 10, 0.08)
	for x: float in [-6.4, 6.0]:
		m.blob(Vector3(x, 2.4, -1.0), Vector3(3.0, 2.9, 3.4), STONE_DARK, 0.3, 7, 4)
	WGLandmarks._block(m, Vector3(0, 6.0, -1.0), Vector3(10.4, 1.1, 4.4), STONE)
	WGLandmarks._block(m, Vector3(0.6, 7.3, -1.2), Vector3(9.4, 0.3, 3.8), STONE.lightened(0.08))
	for i in 7:
		var x := -7.4 + i * 2.5
		m.cone(Vector3(x, 7.4, -1.0 + sin(i * 2.3) * 1.8), 0.9, 0.0, 1.8 + (i % 3) * 0.5, Color("#4d5560") if i % 2 else Color("#6c7680"), 4, 0.3)
	# The chopping block.
	m.cone(Vector3(7.8, 0.4, 7.0), 3.4, 3.1, 4.0, WOOD, 9, 0.05)
	m.limb(Vector3(7.8, 4.6, 7.0), Vector3(11.0, 11.4, 5.6), 0.6, WOOD_DARK, 5)
	m.limb(Vector3(6.6, 5.6, 7.4), Vector3(9.8, 6.6, 6.6), 1.3, STONE_DARK, 5)
	# Hides hung up to dry.
	m.limb(Vector3(-11.4, 0, 4.4), Vector3(-10.6, 13.0, 4.2), 0.8, WOOD_DARK, 5)
	m.limb(Vector3(-2.4, 0, 6.8), Vector3(-2.0, 13.4, 6.4), 0.8, WOOD_DARK, 5)
	m.limb(Vector3(-12.0, 12.6, 4.0), Vector3(-1.0, 13.0, 6.8), 0.6, WOOD, 5)
	for i in 2:
		var a := Vector3(-10.2 + i * 4.3, 12.6, 4.6 + i * 1.1)
		var across := Vector3(3.6, 0.2, 0.92)
		var drop := Vector3(0, -7.0 - i, 0.6)
		var out := Vector3(-0.25, 0.1, 1).normalized()
		m.quad(a, a + across, a + across * 1.1 + drop, a - across * 0.1 + drop * 0.86, HIDE if i else HIDE.lightened(0.14), out)
	for i in 6:
		m.blob(Vector3(-3.0 + i * 1.7, 0.9, 8.4 + sin(i * 1.7) * 2.0), Vector3(1.0, 0.7, 0.9), Color("#5d6670") if i % 2 else STONE, 0.4, 5, 3)
	return m.mesh()


## A long hall of logs under one big roof of hides, with a chair before the door that everybody wants to sit on.
static func _guild() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(13.0, 18.0)
	m.cone(Vector3(0, -10, 0), 19.0, 18.0, 10.8, SOIL_LIGHT, 12, 0.07)
	m.cone(Vector3(0, 0.7, 11.0), 7.6, 7.0, 0.5, Color("#c49a62"), 10, 0.07)
	# Walls of logs on top of each other.
	for row in 3:
		for side: float in [-1.0, 1.0]:
			m.limb(Vector3(side * 9.6, 2.0 + row * 2.5, -14.0), Vector3(side * 9.6, 2.0 + row * 2.5, 6.6), 1.45, WOOD if (row + int(side)) % 2 else WOOD_DARK, 6)
		m.limb(Vector3(-10.4, 2.0 + row * 2.5, -13.0), Vector3(10.4, 2.0 + row * 2.5, -13.0), 1.4, WOOD_DARK, 6)
	# The front: darkness between two short walls.
	m.quad(Vector3(-9.4, 0.8, 5.4), Vector3(9.4, 0.8, 5.4), Vector3(9.4, 8.6, 5.4), Vector3(-9.4, 8.6, 5.4), WOOD_DARK.darkened(0.12), Vector3.BACK)
	m.quad(Vector3(-9.4, 8.6, 5.4), Vector3(9.4, 8.6, 5.4), Vector3(0.3, 19.6, 5.4), Vector3(-0.3, 19.6, 5.4), HIDE_DARK, Vector3.BACK)
	m.quad(Vector3(-3.6, 0.8, 5.9), Vector3(3.6, 0.8, 5.9), Vector3(2.8, 9.6, 5.9), Vector3(-2.8, 9.6, 5.9), HOLE, Vector3.BACK)
	for side: float in [-1.0, 1.0]:
		m.limb(Vector3(side * 4.4, 0.4, 6.2), Vector3(side * 3.0, 10.6, 6.2), 1.0, BONE, 6)
	m.limb(Vector3(-5.0, 10.2, 6.4), Vector3(5.0, 10.4, 6.4), 0.9, WOOD, 5)
	# The roof, in lanes of hide that somebody sewed together.
	for lane in 4:
		var z := -15.6 + lane * 6.0
		var tone := HIDE.lightened(0.09) if lane % 2 else HIDE
		for side: float in [-1.0, 1.0]:
			var out := Vector3(side * 0.74, 0.67, 0)
			var low := Vector3(side * 12.6, 6.6, 0)
			var high := Vector3(0, 20.0, 0)
			m.quad(low + Vector3(0, 0, z), low + Vector3(0, 0, z + 6.2), high + Vector3(0, 0, z + 6.2), high + Vector3(0, 0, z), tone, out)
			m.quad(low + Vector3(0, 0, z), low + Vector3(0, 0, z + 6.2), high + Vector3(0, 0, z + 6.2), high + Vector3(0, 0, z), HIDE_DARK.darkened(0.2), -out)
	for i in 5:
		var z := -15.6 + i * 6.0
		for side: float in [-1.0, 1.0]:
			m.limb(Vector3(side * 13.0, 6.4, z), Vector3(-side * 1.8, 21.8, z), 0.7, BONE if i % 2 else WOOD_DARK, 5)
	m.limb(Vector3(0, 20.2, -16.4), Vector3(0, 20.4, 10.4), 0.9, WOOD_DARK, 6)
	# Two tusks over the door.
	for side: float in [-1.0, 1.0]:
		var path := [Vector3(side * 1.0, 19.6, 9.0), Vector3(side * 5.2, 21.4, 9.6), Vector3(side * 8.0, 25.4, 9.8), Vector3(side * 7.4, 29.8, 9.4)]
		for i in 3:
			m.limb(path[i], path[i + 1], 1.5 - i * 0.42, BONE if i % 2 else BONE.darkened(0.07), 6)
	_skull(m, Vector3(0, 17.4, 9.4), 2.5)
	# The chair.
	m.blob(Vector3(0, 1.8, 13.4), Vector3(3.0, 1.8, 2.4), STONE, 0.15, 8, 4)
	m.blob(Vector3(0, 3.5, 13.4), Vector3(2.5, 0.5, 2.0), HIDE_DARK, 0.1, 8, 3)
	for side: float in [-1.0, 1.0]:
		m.limb(Vector3(side * 2.2, 2.0, 11.6), Vector3(side * 2.7, 10.0, 10.8), 0.7, WOOD, 5)
		m.cone(Vector3(side * 2.7, 9.8, 10.8), 0.9, 0.0, 2.0, BONE, 5)
	m.quad(Vector3(-2.2, 3.4, 11.7), Vector3(2.2, 3.4, 11.7), Vector3(2.6, 8.8, 11.0), Vector3(-2.6, 8.8, 11.0), STRAW, Vector3(0, 0.15, 1).normalized())
	# Poles with a rag for each army.
	for i in 3:
		var foot := Vector3([-14.4, 14.6, -12.4][i], 0.4, [8.0, 7.0, 13.4][i])
		var tall: float = [15.0, 13.4, 11.0][i]
		var rag: Color = [Color("#b5522e"), Color("#4f7c8f"), Color("#d99a2b")][i]
		m.limb(foot, foot + Vector3(0.3, tall, 0), 0.6, WOOD_DARK, 5)
		for face: float in [-1.0, 1.0]:
			m.quad(foot + Vector3(0.4, tall - 5.6, 0), foot + Vector3(5.6, tall - 5.0, 0.8), foot + Vector3(5.2, tall - 0.8, 0.4), foot + Vector3(0.4, tall - 0.4, 0), rag, Vector3(0, 0, face))
	return m.mesh()


## Two stalls under striped awnings around an open square, with goods on the tables, scales, and a sledge ready to leave.
static func _market() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(14.0, 14.0)
	m.cone(Vector3(0, -10, 0), 20.0, 19.0, 10.8, SOIL_LIGHT, 12, 0.07)
	m.cone(Vector3(0, 0.7, 3.0), 11.0, 10.4, 0.5, Color("#c49a62"), 12, 0.06)
	var red := Color("#b5442f")
	for stall in 2:
		var side := -1.0 if stall == 0 else 1.0
		var mid := Vector3(side * 8.6, 0, -5.0 if stall == 0 else -3.0)
		var high := 13.6 if stall == 0 else 12.0
		for x: float in [-6.4, 6.4]:
			m.limb(mid + Vector3(x, 0, -5.4), mid + Vector3(x, high, -5.4), 0.8, WOOD_DARK, 5)
			m.limb(mid + Vector3(x, 0, 5.0), mid + Vector3(x, high - 4.0, 5.2), 0.7, WOOD, 5)
		m.limb(mid + Vector3(-7.4, high, -5.4), mid + Vector3(7.4, high, -5.4), 0.6, WOOD, 5)
		m.limb(mid + Vector3(-7.4, high - 4.0, 5.2), mid + Vector3(7.4, high - 4.0, 5.2), 0.6, WOOD, 5)
		# The awning, in stripes that hang over at the front.
		var out := Vector3(0, 0.93, 0.36)
		for i in 6:
			var a := mid.x - 7.8 + i * 2.6
			var tone := red if i % 2 == stall else BONE
			var back := Vector3(a, high + 0.7, mid.z - 6.2)
			var front := Vector3(a, high - 3.6, mid.z + 6.6)
			var wide := Vector3(2.62, 0, 0)
			m.quad(front, front + wide, back + wide, back, tone, out)
			m.quad(front - Vector3(0, 0.12, 0), front + wide - Vector3(0, 0.12, 0), back + wide - Vector3(0, 0.12, 0), back - Vector3(0, 0.12, 0), tone.darkened(0.35), -out)
			m.quad(front + Vector3(0.2, -2.2, 0.25), front + wide + Vector3(-0.2, -2.2, 0.25), front + wide, front, tone.darkened(0.08), Vector3.BACK)
		# The table and what lies on it.
		WGLandmarks._block(m, mid + Vector3(0, 4.4, 2.0), Vector3(6.2, 0.5, 2.3), WOOD)
		for x: float in [-5.2, 5.2]:
			m.limb(mid + Vector3(x, 0, 2.0), mid + Vector3(x, 4.2, 2.0), 0.8, WOOD_DARK, 5)
		for i in 3:
			var at := mid + Vector3(-4.0 + i * 4.0, 4.9, 2.0)
			if (i + stall) % 3 == 0:
				m.cone(at, 1.1, 1.7, 1.6, STRAW.darkened(0.12), 8, 0.04)
				for k in 5:
					m.blob(at + _way(k, 4) * (0.8 if k < 4 else 0.0) + Vector3(0, 1.8, 0), Vector3.ONE * 0.7, Color("#c8402f") if k % 2 else Color("#a45f98"), 0.1, 6, 4)
			elif (i + stall) % 3 == 1:
				for k in 3:
					m.limb(at + Vector3(-1.5, 0.5 + 0.9 * float(k == 2), -0.6 + k * 1.1 - 1.6 * float(k == 2)), at + Vector3(1.5, 0.5 + 0.9 * float(k == 2), -0.6 + k * 1.1 - 1.6 * float(k == 2)), 0.5, WOOD_DARK.lightened(0.12), 6)
			else:
				for k in 3:
					m.blob(at + _way(k, 3) * 0.9 + Vector3(0, 0.6, 0), Vector3(0.9, 0.8, 0.8), [STONE, STONE_MID, STONE_DARK][k], 0.3, 6, 4)
	# Scales on a post in the middle.
	m.limb(Vector3(0, 0, 1.0), Vector3(0, 11.0, 1.0), 0.8, WOOD_DARK, 6)
	m.limb(Vector3(-4.2, 10.4, 1.0), Vector3(4.2, 9.4, 1.0), 0.45, BONE, 5)
	for side: float in [-1.0, 1.0]:
		var tip := Vector3(side * 4.0, 9.9 - side * 0.5, 1.0)
		for x: float in [-1.2, 1.2]:
			m.limb(tip, tip + Vector3(x, -3.4, 0), 0.14, HIDE_DARK, 4)
		m.cone(tip + Vector3(0, -4.0, 0), 0.9, 1.7, 0.7, STRAW, 8)
	# A loaded sledge and some baskets.
	for side: float in [-1.0, 1.0]:
		m.limb(Vector3(1.0 + side * 2.0, 1.4, 8.0), Vector3(1.0 + side * 2.0, 1.4, 15.4), 0.5, WOOD_DARK, 5)
	for i in 4:
		m.limb(Vector3(-1.4, 1.9, 8.8 + i * 1.9), Vector3(3.4, 1.9, 8.8 + i * 1.9), 0.45, WOOD, 5)
	WGLandmarks._block(m, Vector3(1.0, 3.6, 10.6), Vector3(1.7, 1.5, 1.7), WOOD.lightened(0.1))
	m.blob(Vector3(1.0, 3.2, 14.0), Vector3(1.8, 1.4, 1.5), HIDE, 0.1, 7, 4)
	for i in 3:
		var at := Vector3(-7.6 + i * 2.7, 0.9, 11.4 - i * 1.2)
		m.cone(at, 1.2, 1.6, 2.2, STRAW.darkened(0.1 * i), 8, 0.04)
	return m.mesh()


## A trodden ring with stakes around it, a straw man who has seen things, and clubs to choose from.
static func _yard() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(9.0, 10.0)
	m.cone(Vector3(0, -10, 0), 16.4, 15.6, 10.8, SOIL_LIGHT, 12, 0.07)
	m.cone(Vector3(0, 0.7, 0), 13.0, 12.4, 0.5, Color("#c49a62"), 12, 0.07)
	for i in 14:
		var way := _way(i, 14, 0.5)
		if way.z > 0.75:
			continue
		var p := way * 15.0
		var tall := 6.0 + 2.2 * WGHash.unit(92, i)
		m.limb(p + Vector3(0, -1, 0), p + way * 1.2 + Vector3(0, tall, 0), 1.0, WOOD if i % 2 else WOOD_DARK, 6)
		m.cone(p + way * 1.2 + Vector3(0, tall - 0.3, 0), 1.0, 0.0, 2.0, WOOD.lightened(0.15), 6)
	# The straw man. An arrow, a lean and no head for heights.
	var foot := Vector3(-3.4, 0.8, -3.0)
	m.limb(foot, foot + Vector3(0.8, 12.0, 0), 0.8, WOOD_DARK, 6)
	m.limb(foot + Vector3(-5.0, 7.6, 0.4), foot + Vector3(6.0, 8.8, 0.4), 0.7, WOOD, 5)
	m.cone(foot + Vector3(0.2, 3.4, 0), 3.2, 2.0, 6.0, STRAW, 8, 0.18)
	for side: float in [-1.0, 1.0]:
		m.limb(foot + Vector3(0.4 + side * 2.0, 8.2 + side * 0.4, 0.4), foot + Vector3(0.5 + side * 5.2, 8.2 + side * 0.6, 0.4), 1.2, STRAW.darkened(0.1), 6)
	m.blob(foot + Vector3(0.8, 11.8, 0.2), Vector3(2.2, 2.3, 2.1), HIDE, 0.12, 8, 5)
	for side: float in [-1.0, 1.0]:
		m.blob(foot + Vector3(0.8 + side * 0.8, 12.3, 2.1), Vector3(0.45, 0.5, 0.3), HOLE, 0.0, 6, 3)
	m.limb(foot + Vector3(-0.2, 11.0, 2.0), foot + Vector3(1.8, 10.7, 2.0), 0.28, HOLE, 4)
	# A rack of clubs.
	for x: float in [3.4, 11.4]:
		m.limb(Vector3(x, 0.4, -6.4), Vector3(x, 7.4, -7.2), 0.8, WOOD_DARK, 5)
	m.limb(Vector3(2.6, 6.8, -7.0), Vector3(12.2, 7.0, -7.0), 0.6, WOOD, 5)
	for i in 3:
		var x := 4.8 + i * 2.6
		m.limb(Vector3(x, 1.4, -4.2), Vector3(x, 5.6, -6.2), 0.5, WOOD, 5)
		m.limb(Vector3(x, 5.2, -6.0), Vector3(x, 9.4, -7.2), 1.1, BONE if i % 2 else WOOD_DARK.lightened(0.1), 7)
	_skull(m, Vector3(7.4, 2.2, 6.0), 1.6)
	return m.mesh()


## A big smooth stone with a worn seat on top and everything that ever occurred to anybody scratched into it.
static func _rock() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(10.0, 16.0)
	m.cone(Vector3(0, -10, 0), 15.4, 14.4, 10.8, SOIL_LIGHT, 11, 0.08)
	m.blob(Vector3(-1.0, 5.6, -2.0), Vector3(9.6, 8.6, 8.2), STONE, 0.10, 11, 7)
	m.blob(Vector3(-1.0, 12.4, -2.4), Vector3(5.6, 3.6, 5.0), STONE.lightened(0.06), 0.08, 9, 5)
	m.blob(Vector3(-1.0, 15.6, -1.6), Vector3(3.6, 0.7, 3.0), HIDE, 0.10, 9, 4)
	# Drawings: a spiral, a fish with legs, and something with corners.
	for i in 13:
		var a := i * 0.62
		var b := (i + 1) * 0.62
		var from := Vector3(-3.6 + cos(a) * (0.5 + i * 0.19), 6.4 + sin(a) * (0.5 + i * 0.19), 6.35 - i * 0.05)
		var to := Vector3(-3.6 + cos(b) * (0.69 + i * 0.19), 6.4 + sin(b) * (0.69 + i * 0.19), 6.30 - i * 0.05)
		m.limb(from, to, 0.34, Color("#b5522e"), 4)
	for i in 4:
		m.limb(Vector3(2.2 + (i % 2) * 2.8, 7.6 - (i / 2) * 2.6, 5.9 - (i % 2) * 0.9), Vector3(2.2 + (1 - i / 2) * (2.8 if i % 2 == 0 else 0.0) + (2.8 if i % 2 else 0.0) * float(i / 2 == 0), 5.0 + (1 - i / 2) * 2.6, 5.7), 0.30, Color("#33302c"), 4)
	# Steps, a candle stub, and paper balls made of hide.
	for i in 3:
		m.blob(Vector3(8.0 - i * 1.7, 1.6 + i * 2.9, 1.0 - i * 0.6), Vector3(2.5, 1.5, 2.4), STONE_MID, 0.15, 7, 4)
	m.cone(Vector3(4.2, 12.4, 0.6), 0.8, 0.7, 2.0, BONE, 7, 0.1)
	m.cone(Vector3(4.2, 14.4, 0.6), 0.42, 0.0, 1.3, EMBER, 6)
	for i in 5:
		var way := _way(i, 5, 0.2)
		m.blob(Vector3(way.x * 9.0 - 1.0, 1.4, 6.6 + absf(way.z) * 4.0), Vector3(1.1, 0.9, 1.0), HIDE.lightened(0.10 * (i % 2)), 0.45, 5, 4)
	return m.mesh()


## Three faces on top of each other. None of them is pleased to see you.
static func _totem() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(6.0, 30.0)
	m.cone(Vector3(0, -10, 0), 8.8, 7.6, 12.0, STONE_DARK, 9, 0.12)
	var tones := [WOOD_DARK.lightened(0.05), WOOD, WOOD.lightened(0.10)]
	for k in 3:
		var y := 2.0 + k * 9.0
		var r := 5.0 - k * 0.55
		m.cone(Vector3(0, y, 0), r, r * 0.95, 8.6, tones[k], 9, 0.03)
		m.cone(Vector3(0, y + 8.2, 0), r * 1.12, r * 1.05, 1.1, WOOD_DARK, 9)
		# Brow, eyes, nose and a wide shut mouth.
		m.limb(Vector3(-r * 0.86, y + 6.6, r * 0.62), Vector3(r * 0.86, y + 6.6 - 0.5 * (k % 2), r * 0.62), 1.0, WOOD_DARK, 5)
		for side: float in [-1.0, 1.0]:
			m.blob(Vector3(side * r * 0.42, y + 5.1, r * 0.86), Vector3(1.15, 0.85, 0.6), BONE, 0.0, 7, 4)
			m.blob(Vector3(side * r * 0.42, y + 4.9, r * 0.86 + 0.5), Vector3(0.45, 0.5, 0.3), HOLE, 0.0, 6, 3)
			m.limb(Vector3(side * r * 0.9, y + 5.0, 0), Vector3(side * (r + 3.6 - k * 0.5), y + 6.6, -0.6), 0.9, tones[k], 5)
		m.blob(Vector3(0, y + 3.7, r * 0.98), Vector3(1.3, 1.5, 1.7), tones[k].lightened(0.1), 0.1, 7, 5)
		m.limb(Vector3(-r * 0.55, y + 1.5, r * 0.80), Vector3(r * 0.55, y + 1.7, r * 0.80), 0.6, HOLE, 5)
	for side: float in [-1.0, 1.0]:
		m.limb(Vector3(side * 2.6, 29.0, 0), Vector3(side * 6.6, 32.4, 0), 1.2, BONE, 6)
		m.limb(Vector3(side * 6.4, 32.2, 0), Vector3(side * 6.8, 37.4, 0.6), 0.85, BONE, 6)
	return m.mesh()


static func _skull(m: WGPropMeshes, at: Vector3, s: float) -> void:
	m.blob(at, Vector3(1.0, 0.85, 0.85) * s, BONE, 0.06, 8, 5)
	m.blob(at + Vector3(0, -0.62, 0.42) * s, Vector3(0.52, 0.62, 0.55) * s, BONE.darkened(0.05), 0.05, 7, 4)
	for side: float in [-1.0, 1.0]:
		m.blob(at + Vector3(side * 0.42, -0.10, 0.72) * s, Vector3(0.24, 0.26, 0.18) * s, HOLE, 0.0, 6, 4)
		m.limb(at + Vector3(side * 0.75, 0.25, 0) * s, at + Vector3(side * 1.7, 0.75, 0.1) * s, 0.24 * s, BONE.darkened(0.08), 5)


## Stakes and rope around a place where something is going up.
static func site() -> ArrayMesh:
	var m := WGPropMeshes.new()
	for i in 8:
		var p := _way(i, 8) * 0.95
		m.limb(p + Vector3(0, -0.3, 0), p + Vector3(0.01, 0.22 + 0.04 * (i % 3), 0), 0.035, WOOD if i % 2 else WOOD_DARK, 5)
		m.limb(p + Vector3(0, 0.15, 0), _way(i + 1, 8) * 0.95 + Vector3(0, 0.14, 0), 0.014, STRAW, 4)
	for i in 3:
		m.limb(Vector3(0.45, 0.05 + 0.06 * (i / 2), 0.62 + 0.09 * (i % 2)), Vector3(0.95, 0.05 + 0.06 * (i / 2), 0.36 + 0.09 * (i % 2)), 0.05, WOOD, 6)
	return m.mesh()


## Poles and planks around something that is being built, one unit wide and tall.
static func scaffold() -> ArrayMesh:
	var m := WGPropMeshes.new()
	var posts: Array[Vector3] = []
	for i in 6:
		posts.append(_way(i, 6) * (0.92 + 0.05 * (i % 2)))
		m.limb(posts[i], posts[i] * 0.94 + Vector3(0.02, 0.86 + 0.06 * (i * 5 % 3), 0), 0.028, WOOD if i % 2 else WOOD_DARK, 5)
	for i in 6:
		var a := posts[i]
		var b := posts[(i + 1) % 6]
		for high: float in [0.36, 0.72]:
			if (i + int(high * 3.0)) % 4 < 3:
				m.limb(a * 1.03 + Vector3(0, high, 0), b * 1.03 + Vector3(0, high + 0.03 * (i % 2), 0), 0.020, STRAW if i % 3 == 0 else WOOD, 4)
	# A ladder that somebody will fall off.
	for side: float in [-0.07, 0.07]:
		m.limb(Vector3(1.18, 0, side + 0.3), Vector3(0.84, 0.80, side + 0.3), 0.018, WOOD_DARK, 4)
	for i in 5:
		var up := 0.12 + i * 0.15
		m.limb(Vector3(1.18 - up * 0.42, up, 0.22), Vector3(1.18 - up * 0.42, up, 0.38), 0.014, WOOD, 4)
	return m.mesh()


## Heaps of goods, about one unit wide.
static func heap(good: String) -> ArrayMesh:
	var m := WGPropMeshes.new()
	match good:
		"wood":
			for row in 3:
				for i in 4 - row:
					m.limb(Vector3(-0.75, 0.16 + row * 0.27, (i - (3 - row) * 0.5) * 0.32), Vector3(0.80, 0.16 + row * 0.27, (i - (3 - row) * 0.5) * 0.32 + 0.03), 0.17, WOOD if (i + row) % 2 else WOOD_DARK.lightened(0.08), 7)
		"stone":
			for i in 9:
				var a := i * 2.4
				var far := 0.62 * sqrt(i / 9.0)
				m.blob(Vector3(cos(a) * far, 0.62 - far * 0.75, sin(a) * far), Vector3(0.30, 0.24, 0.27), [STONE, STONE_MID, STONE_DARK][i % 3], 0.3, 6, 4)
		"flint", "hides", "bone":
			WGLandMeshes.heap(m, good)
		_:
			# Baskets of mushrooms and berries.
			for k in 3:
				var at: Vector3 = [Vector3(-0.38, 0, 0.15), Vector3(0.40, 0, 0.22), Vector3(0.04, 0, -0.42)][k]
				m.cone(at, 0.25, 0.36, 0.40, STRAW.darkened(0.12), 8, 0.04)
				m.cone(at + Vector3(0, 0.36, 0), 0.39, 0.39, 0.07, WOOD_DARK, 8)
				for i in 6:
					var way := _way(i, 5) * (0.20 if i < 5 else 0.0)
					m.blob(at + way + Vector3(0, 0.46 + (0.09 if i == 5 else 0.0), 0), Vector3(0.14, 0.12, 0.14), Color("#c8402f") if (i + k) % 3 else Color("#a45f98"), 0.1, 6, 4)
	return m.mesh()


## What stands where something can be gathered, about one unit tall.
static func source(id: String) -> ArrayMesh:
	var m := WGPropMeshes.new()
	match id:
		"wood":
			# A stump, felled trunks, and a tree that knows it is next.
			m.shadow(0.36, 1.0)
			m.cone(Vector3(-0.42, -0.1, 0.30), 0.17, 0.14, 0.30, WOOD_DARK, 8, 0.1)
			m.cone(Vector3(-0.42, 0.20, 0.30), 0.14, 0.13, 0.015, STRAW, 8)
			for i in 3:
				var y := 0.10 + (0.17 if i == 2 else 0.0)
				var z := 0.44 - 0.20 * i if i < 2 else 0.34
				m.limb(Vector3(0.02, y, z), Vector3(0.78, y, z + 0.05), 0.10, WOOD if i % 2 else WOOD_DARK.lightened(0.1), 7)
			m.cone(Vector3(0.05, -0.1, -0.30), 0.10, 0.06, 0.62, Color("#7a5030"), 6)
			m.blob(Vector3(0.05, 0.78, -0.30), Vector3(0.40, 0.32, 0.40), Color("#6f9238"), 0.16)
			m.blob(Vector3(-0.17, 0.66, -0.18), Vector3(0.24, 0.20, 0.24), Color("#7d9f3f"), 0.18)
			m.blob(Vector3(0.10, 1.00, -0.32), Vector3(0.24, 0.19, 0.24), Color("#8fae4a"), 0.16)
		"stone":
			m.shadow(0.55, 0.35)
			m.blob(Vector3(0, 0.22, -0.1), Vector3(0.52, 0.48, 0.42), STONE, 0.34, 8, 5)
			m.blob(Vector3(0.44, 0.12, 0.20), Vector3(0.28, 0.26, 0.26), STONE_MID, 0.34)
			m.blob(Vector3(-0.44, 0.10, 0.18), Vector3(0.26, 0.24, 0.25), STONE_DARK, 0.34)
			for i in 4:
				m.blob(Vector3(-0.2 + i * 0.17, 0.05, 0.50 + 0.06 * (i % 2)), Vector3(0.09, 0.07, 0.08), STONE.lightened(0.08), 0.4, 5, 3)
		"kelp":
			for i in 11:
				var a := i * 2.4
				m.leaf(Vector3(cos(a), 0, sin(a)) * 0.34 * sqrt(i / 11.0), Vector3(cos(a + 1.0) * 0.25, 1.4, sin(a + 1.0) * 0.25), 0.8 + 0.05 * (i % 4), 0.075, Color("#6b7a35") if i % 2 else Color("#7f9c3f"))
		"coral":
			m.shadow(0.5, 0.3)
			for k in 3:
				var at: Vector3 = [Vector3(0, 0, -0.1), Vector3(0.40, 0, 0.22), Vector3(-0.38, 0, 0.24)][k]
				var tall: float = [1.0, 0.7, 0.62][k]
				for i in 5:
					var way := _way(i, 5, k * 0.3)
					m.limb(at, at + (way * 0.34 + Vector3(0, 0.62 + 0.10 * (i % 3), 0)) * tall, 0.085 * tall, Color("#d67a63") if k % 2 else Color("#e08c8a"), 6)
		_:
			# Bushes full of berries.
			m.shadow(0.55, 0.4)
			for k in 3:
				var at: Vector3 = [Vector3(0, 0.30, -0.16), Vector3(0.42, 0.20, 0.20), Vector3(-0.40, 0.22, 0.18)][k]
				var r: float = [0.42, 0.29, 0.31][k]
				m.blob(at, Vector3(r, r * 0.82, r), Color("#64862f") if k else Color("#6f9238"), 0.18, 8, 5)
				for i in 8:
					var a := i * 2.4 + k
					var up := 0.15 + 0.75 * WGHash.unit(97, k, i)
					var out := Vector3(cos(a) * sqrt(1.0 - up * up), up * 0.82, sin(a) * sqrt(1.0 - up * up))
					m.blob(at + out * r * 0.97, Vector3.ONE * 0.062, Color("#cf4433"), 0.0, 5, 3)
	return m.mesh()


## A stone that marks a border, and the rag tied to its pole. The rag is white, for the nation's color.
static func border_stone() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(0.16, 0.6)
	m.cone(Vector3(0, -0.4, 0), 0.25, 0.17, 0.74, STONE_MID, 6, 0.2)
	m.cone(Vector3(0.02, 0.33, 0), 0.18, 0.09, 0.17, STONE, 6, 0.2)
	m.limb(Vector3(0.12, 0, -0.10), Vector3(0.14, 1.0, -0.10), 0.032, WOOD_DARK, 5)
	return m.mesh()


static func rag() -> ArrayMesh:
	var m := WGPropMeshes.new()
	var a := Vector3(0.14, 0.98, -0.10)
	for side: float in [0.006, -0.006]:
		var off := Vector3(0, 0, side)
		m.quad(a + off, a + Vector3(0.40, -0.05, 0.05) + off, a + Vector3(0.36, -0.30, 0.05) + off, a + Vector3(0, -0.34, 0) + off, Color.WHITE if side > 0.0 else Color("#d8d8d8"), Vector3(0, 0.2, signf(side)).normalized())
		m.triangle(a + Vector3(0.40, -0.05, 0.05) + off, a + Vector3(0.58, -0.10, 0.02) + off, a + Vector3(0.38, -0.17, 0.05) + off, Vector3.BACK * signf(side), Vector3.BACK * signf(side), Vector3.BACK * signf(side), Color.WHITE)
	return m.mesh()


## A flat stone of a trodden path.
static func pebble() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.blob(Vector3.ZERO, Vector3(1.0, 0.45, 0.8), Color("#c9ab7a"), 0.3, 6, 3)
	return m.mesh()


# --- Villagers -----------------------------------------------------------------------------

## The numbers WGCreatureMesh sculpts a villager from.
static func goblin_spec() -> Dictionary:
	return {"shape": WGCreatureMesh.SHAPE.merged(GOBLIN, true), "paint": SKIN.duplicate(), "parts": []}


## A villager in a hide with a rope around it. Slow, so do it in a thread.
static func goblin(fine: int) -> Array:
	var body := WGCreatureMesh.arrays(goblin_spec(), fine)
	var wear := WGPropMeshes.new()
	# The hide: over the belly, longer at the back, with a torn hem and a strap over one shoulder.
	_drape(wear, 0.43, 0.15, 0.205, 0.265, HIDE_DARK)
	_drape(wear, 0.45, 0.25, 0.210, 0.258, HIDE)
	wear.limb(Vector3(0.17, 0.42, -0.10), Vector3(0.10, 0.58, -0.10), 0.055, HIDE, 6)
	wear.limb(Vector3(0.10, 0.58, -0.10), Vector3(-0.08, 0.44, 0.17), 0.055, HIDE_DARK, 6)
	for i in 12:
		var a := _way(i, 12) * 0.234
		var b := _way(i + 1, 12) * 0.234
		wear.limb(a + Vector3(0, 0.355, 0), b + Vector3(0, 0.355, 0), 0.021, STRAW, 4)
	wear.limb(Vector3(0.06, 0.35, -0.235), Vector3(0.08, 0.22, -0.27), 0.017, STRAW, 4)
	# A nose to be proud of, with a wart.
	var h := _head()
	var skin := Color(SKIN.main).lerp(Color("#b4783c"), 0.42)
	var root: Vector3 = h.at + h.face * h.r * 0.95 + h.up * h.r * 0.12
	var tip: Vector3 = root + h.face * 0.13 - Vector3(0, 0.075, 0)
	wear.limb(root - h.face * 0.05 + h.up * 0.02, tip, 0.052, skin.darkened(0.05), 8)
	wear.blob(tip, Vector3(0.066, 0.060, 0.068), skin, 0.0, 10, 7)
	for side: float in [-1.0, 1.0]:
		wear.blob(tip + h.side * side * 0.050 + Vector3(0, -0.004, 0.028), Vector3(0.034, 0.032, 0.038), skin.darkened(0.06), 0.0, 7, 5)
	wear.blob(tip + h.side * 0.034 + Vector3(0, 0.052, 0.012), Vector3.ONE * 0.017, skin.darkened(0.25), 0.0, 6, 4)
	return _join(body, wear)


## The rag around a villager's head, in white for the nation's color. A creature with more heads needs more rags.
static func headband(people := WGPeople.new()) -> Array:
	var m := WGPropMeshes.new()
	for i in maxi(people._heads.size(), 1):
		var from := m.points.size()
		_rag_around_head(m)
		people.fit(m, from, "head", i)
	people.belt(m)
	return people.arrays(m)


static func _rag_around_head(m: WGPropMeshes) -> void:
	var h := _head()
	for i in 14:
		var spot := func(k: int, up: float) -> Vector3:
			var a := TAU * k / 14.0
			return h.at + (h.side * cos(a) + h.face * sin(a)) * h.r * 1.13 + h.up * (up + 0.42) * h.r
		var out: Vector3 = (h.side * cos(TAU * (i + 0.5) / 14.0) + h.face * sin(TAU * (i + 0.5) / 14.0)).normalized()
		m.quad(spot.call(i, 0.26), spot.call(i + 1, 0.26), spot.call(i + 1, 0.0), spot.call(i, 0.0), Color.WHITE if i % 3 else Color("#e2e2e2"), out)
	# The knot at the back.
	var knot: Vector3 = h.at - h.face * h.r * 1.12 + h.up * h.r * 0.52
	m.blob(knot, Vector3.ONE * 0.045, Color.WHITE, 0.2, 6, 4)
	for side: float in [-1.0, 1.0]:
		m.limb(knot, knot - h.face * 0.07 + h.side * side * 0.05 - Vector3(0, 0.13, 0), 0.028, Color("#e2e2e2"), 4)


## What a villager carries on its back, by good. It bobs along with the body. On a sledge it
## lies behind instead and keeps still.
static func bundle(good: String, people := WGPeople.new(), hauled := false) -> Array:
	var m := WGPropMeshes.new()
	var at := Vector3(0, 0.47, 0.25)
	match good:
		"wood":
			for i in 5:
				var off := Vector3(0, 0.075 * (i % 3), 0.08 * (i / 3) + 0.035 * (i % 2))
				m.limb(at + off + Vector3(-0.40, -0.03, 0), at + off + Vector3(0.42, 0.04, 0), 0.052, WOOD if i % 2 else WOOD_DARK.lightened(0.08), 6)
			for x: float in [-0.14, 0.16]:
				m.limb(at + Vector3(x, -0.08, 0.0), at + Vector3(x, 0.24, 0.05), 0.10, STRAW.darkened(0.1), 6)
		"stone":
			m.blob(at + Vector3(0, 0.04, 0.05), Vector3(0.23, 0.21, 0.19), STONE, 0.3, 7, 5)
			m.blob(at + Vector3(0.12, 0.18, 0.03), Vector3(0.12, 0.11, 0.11), STONE_DARK, 0.3, 6, 4)
			m.limb(at + Vector3(-0.25, 0.02, 0.03), at + Vector3(0.25, 0.06, 0.03), 0.045, HIDE_DARK, 5)
		"flint", "hides", "bone":
			WGLandMeshes.pack(m, good, at)
		"bogarite":
			# Two jars of light in a crate.
			for x: float in [-0.12, 0.12]:
				m.cone(at + Vector3(x, -0.12, 0.05), 0.10, 0.12, 0.24, Color("#a45fe0"), 8, 0.03)
				m.cone(at + Vector3(x, 0.13, 0.05), 0.06, 0.06, 0.05, WOOD_DARK, 7)
			m.limb(at + Vector3(-0.27, -0.02, 0.05), at + Vector3(0.27, -0.02, 0.05), 0.035, STRAW.darkened(0.1), 5)
		_:
			m.cone(at + Vector3(0, -0.17, 0.05), 0.13, 0.20, 0.30, STRAW.darkened(0.1), 9, 0.04)
			m.cone(at + Vector3(0, 0.11, 0.05), 0.215, 0.215, 0.04, WOOD_DARK, 9)
			for i in 7:
				var way := _way(i, 6) * (0.12 if i < 6 else 0.0)
				m.blob(at + way + Vector3(0, 0.17 + (0.05 if i == 6 else 0.0), 0.05), Vector3.ONE * 0.072, Color("#c8402f") if i % 3 else Color("#a45f98"), 0.1, 6, 4)
	if hauled:
		for i in m.points.size():
			m.points[i] += Vector3(0, -0.17, 0.62)
	people.fit(m, 0, "behind" if hauled else "back")
	return _join([], m) if hauled else people.arrays(m)


## What makes a villager a fighter: a studded club over the shoulder and half a skull for a hat.
## A weapon that the nation made takes the place of the club. See WGMakes.
static func club(people := WGPeople.new(), arms := {}) -> Array:
	var m := WGPropMeshes.new()
	if arms.get("base", "") != "":
		WGMakeMeshes.hold(m, arms, people)
	else:
		var grip := Vector3(0.27, 0.30, -0.16)
		var top := Vector3(0.36, 0.98, 0.10)
		m.limb(grip, grip.lerp(top, 0.5), 0.034, WOOD_DARK, 6)
		m.limb(grip.lerp(top, 0.42), top, 0.085, WOOD, 8)
		m.blob(top, Vector3(0.105, 0.10, 0.105), WOOD.lightened(0.08), 0.1, 8, 5)
		for i in 7:
			var way := _way(i, 7) * 0.10
			m.cone(grip.lerp(top, 0.62 + 0.13 * (i % 3)) + way * 0.75, 0.030, 0.0, 0.075, BONE, 5)
		people.fit(m, 0, "hand")
	var from := m.points.size()
	var h := _head()
	m.blob(h.at + h.up * h.r * 0.80 - h.face * h.r * 0.10, Vector3(1.02, 0.62, 1.02) * h.r, BONE, 0.05, 9, 6)
	for side: float in [-1.0, 1.0]:
		var root: Vector3 = h.at + h.up * h.r * 1.0 + h.side * side * h.r * 0.75
		var bend: Vector3 = root + h.side * side * 0.13 + Vector3(0, 0.05, 0)
		m.limb(root, bend, 0.036, BONE.darkened(0.08), 6)
		m.limb(bend, bend + h.side * side * 0.03 + Vector3(0, 0.12, 0), 0.024, BONE, 5)
		m.blob(h.at + h.up * h.r * 0.98 + h.face * h.r * 0.80 + h.side * side * h.r * 0.36, Vector3.ONE * h.r * 0.20, HOLE, 0.0, 6, 4)
	people.fit(m, from, "head")
	return people.arrays(m)


## The sledge behind a hauler, in the villager's own measure.
static func sledge(people := WGPeople.new()) -> Array:
	var m := WGPropMeshes.new()
	for side: float in [-1.0, 1.0]:
		m.limb(Vector3(side * 0.16, 0.34, 0.06), Vector3(side * 0.30, 0.09, 0.62), 0.030, WOOD_DARK, 5)
		m.limb(Vector3(side * 0.30, 0.07, 0.55), Vector3(side * 0.32, 0.05, 1.62), 0.045, WOOD, 5)
	for i in 5:
		m.limb(Vector3(-0.36, 0.12, 0.66 + i * 0.21), Vector3(0.36, 0.12, 0.66 + i * 0.21), 0.050, WOOD if i % 2 else WOOD_DARK, 5)
	people.fit(m, 0, "behind")
	return _join([], m)


## The head of a villager: { at, face, side, up, r }.
static func _head() -> Dictionary:
	var s := WGCreatureMesh.new()
	s.spec = goblin_spec()
	s.shape = s.spec.shape
	s._trunk()
	s._neck_and_heads()
	return s._heads[0]


static func _drape(m: WGPropMeshes, high: float, low: float, r_high: float, r_low: float, color: Color) -> void:
	for i in 14:
		var a := _way(i, 14)
		var b := _way(i + 1, 14)
		var torn := 0.05 * WGHash.unit(98, i)
		var middle := _way(i, 14, 0.5)
		m.quad(a * r_high + Vector3(0, high, 0), b * r_high + Vector3(0, high, 0), b * r_low + Vector3(0, low + 0.045, 0), a * r_low + Vector3(0, low + 0.045, 0), color.darkened(0.06 * (i % 2)), (middle + Vector3(0, 0.15, 0)).normalized())
		m.triangle(a * r_low + Vector3(0, low + 0.045, 0), b * r_low + Vector3(0, low + 0.045, 0), middle * r_low * 1.02 + Vector3(0, low - torn, 0), middle, middle, middle, color.darkened(0.08))


## Adds still parts to a sculpted body, so both can go through creature.gdshader.
static func _join(body: Array, parts: WGPropMeshes) -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var still := PackedVector2Array()
	still.resize(parts.points.size())
	if body.is_empty():
		out[Mesh.ARRAY_VERTEX] = parts.points
		out[Mesh.ARRAY_NORMAL] = parts.normals
		out[Mesh.ARRAY_COLOR] = parts.colors
		out[Mesh.ARRAY_TEX_UV] = still
		return out
	out[Mesh.ARRAY_VERTEX] = body[Mesh.ARRAY_VERTEX] + parts.points
	out[Mesh.ARRAY_NORMAL] = body[Mesh.ARRAY_NORMAL] + parts.normals
	out[Mesh.ARRAY_COLOR] = body[Mesh.ARRAY_COLOR] + parts.colors
	out[Mesh.ARRAY_TEX_UV] = body[Mesh.ARRAY_TEX_UV] + still
	return out


static func _way(i: int, of: int, turn := 0.0) -> Vector3:
	var a := TAU * (i + turn) / of
	return Vector3(cos(a), 0, sin(a))
