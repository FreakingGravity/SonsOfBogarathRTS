@tool
class_name WGCropMeshes
extends RefCounted
## Gardens and fields for every crop of WGCrops, built in code. The crop decides the plants, and the region the
## beds, the fence and the ground around them. Gardens are in metres and stand on the origin with their open side
## towards +Z. A field is a strip about ten metres long along X and seven deep.

## By region: the ground, the soil of the beds, their rims, and how tall and wide plants grow.
const LAND := {
	"green": {"ground": Color("#845634"), "soil": Color("#6f4629"), "tall": 1.0, "wide": 1.0},
	"dry": {"ground": Color("#cfa566"), "soil": Color("#a8693c"), "tall": 0.88, "wide": 1.1},
	"cold": {"ground": Color("#8d9189"), "soil": Color("#5c5048"), "tall": 0.8, "wide": 0.95},
	"wet": {"ground": Color("#5c5030"), "soil": Color("#4c3a26"), "tall": 1.2, "wide": 1.0},
	"ash": {"ground": Color("#574c50"), "soil": Color("#352c32"), "tall": 0.9, "wide": 0.95},
	"cave": {"ground": Color("#625a70"), "soil": Color("#40394f"), "tall": 1.1, "wide": 1.0},
	"sea": {"ground": Color("#d9c391"), "soil": Color("#b99a68"), "tall": 1.15, "wide": 1.05}}
const SNOW := Color("#eef2f0")
const WATER := Color("#5d9aa0")
const EMBER := Color("#ff8a2b")
const CORAL := Color("#d67a63")
## What grows on fields that rest, and at the ends of all fields.
const REST := {
	"dry": [Color("#b9a04c"), Color("#d6bd6a")],
	"cold": [Color("#6f8a78"), Color("#dfe8e2")],
	"wet": [Color("#4f7a34"), Color("#86a83e")],
	"ash": [Color("#4a3d42"), Color("#8a5a40")],
	"cave": [Color("#4d5078"), Color("#6fc8b4")],
	"sea": [Color("#c9b07c"), Color("#3f9478")]}
## The plants in each of the three beds. Large ones need more room.
const EACH := {"caps": 5, "grain": 6, "seeds": 5, "berries": 4, "gourds": 4, "kelp": 6, "clams": 4, "pods": 4, "roots": 6}

## How much bolder plants are than real ones, so they can be told apart from as far as people play.
const BOLD := {"caps": 1.15, "grain": 1.8, "seeds": 1.4, "berries": 1.25, "gourds": 1.15, "kelp": 1.7, "clams": 1.3, "pods": 1.6, "roots": 1.4}
## The crops that stand in a row of their own leaves.
const LEAFY: PackedStringArray = ["grain", "seeds", "berries", "kelp", "pods", "roots"]
## Plants in one of the two rows of a field, where it isn't 4.
const FEW := {"clams": 3, "kelp": 7, "roots": 4, "pods": 3, "berries": 3}


## A garden for a crop such as "grain-dry", as people of an age keep it.
static func garden(crop: String, age := 0) -> ArrayMesh:
	var form := crop.get_slice("-", 0)
	var region := crop.get_slice("-", 1)
	var land: Dictionary = LAND[region]
	var m := WGPropMeshes.new()
	m.shadow(9.0, 7.0)
	m.cone(Vector3(0, -10, 0), 17.4, 16.6, 10.7, land.ground, 12, 0.07)
	_fence(m, region)
	_guard(m, region)
	# Ages change what goblins build, never what grows. So the plants come in afterwards.
	var plants := WGPropMeshes.new()
	var paint := colors(crop)
	for bed in 3:
		var z := -8.6 + bed * 8.2
		var half := 10.6 if bed == 1 else 8.4
		_bed(plants, region, z, half, bed)
		if form in LEAFY:
			for i in 6:
				plants.blob(Vector3(lerpf(-half + 1.2, half - 0.8, i / 5.0), 2.6, z), Vector3(2.4, 1.2 + 0.3 * (i % 2), 2.1), paint.leaf.darkened(0.12 if (i + bed) % 2 else 0.04), 0.25, 6, 3)
		var n: int = EACH[form]
		for i in n:
			var at := Vector3(lerpf(-half + 1.2, half - 0.8, i / float(n - 1)), 2.7, z + 0.7 * sin(i * 2.0 + bed))
			_plant(plants, form, at, land, paint, bed * 16 + i, true)
	var built := WGTownMeshes._aged(m.mesh(), age).surface_get_arrays(0)
	plants.points.append_array(built[Mesh.ARRAY_VERTEX])
	plants.normals.append_array(built[Mesh.ARRAY_NORMAL])
	plants.colors.append_array(built[Mesh.ARRAY_COLOR])
	return WGPropMeshes.worn(plants.mesh())


## A strip of a large field. There are many of them, so its plants are simple.
static func field(crop: String) -> ArrayMesh:
	var form := crop.get_slice("-", 0)
	var region := crop.get_slice("-", 1)
	var land: Dictionary = LAND[region]
	var m := WGPropMeshes.new()
	WGCityMeshes._box(m, Vector3(0, 0.05, 0), Vector3(5.15, 0.3, 3.45), land.ground)
	if region == "wet":
		WGCityMeshes._box(m, Vector3(0, 0.2, 0), Vector3(5.15, 0.2, 3.1), WATER)
	var paint := colors(crop)
	for row in 2:
		var z := -1.7 + row * 3.4
		WGCityMeshes._box(m, Vector3(0, 0.3, z), Vector3(5.1, 0.3, 0.85), land.soil)
		if form == "grain":
			# A standing crop: a wall of stalks with the ears on top.
			WGCityMeshes._box(m, Vector3(0, 0.95 * land.tall, z), Vector3(5.1, 0.6 * land.tall, 0.6), paint.leaf)
			WGCityMeshes._box(m, Vector3(0, 1.8 * land.tall, z), Vector3(5.1, 0.35, 0.75), paint.main)
			continue
		var n: int = FEW.get(form, 4)
		if form in LEAFY:
			WGCityMeshes._box(m, Vector3(0, 0.75, z), Vector3(5.1, 0.35, 0.95), paint.leaf.darkened(0.08))
		for i in n:
			_plant(m, form, Vector3((i - (n - 1) * 0.5) * 10.2 / n + 0.4 * (row - 0.5), 0.6, z), land, paint, row * 4 + i, false)
	return m.mesh()


## A field that rests, as long and as deep as the others. Every region lets something else grow on it.
static func meadow(region: String) -> ArrayMesh:
	if region == "green":
		return WGCityMeshes.field(3)
	var m := WGPropMeshes.new()
	var c: Array = REST[region]
	WGCityMeshes._box(m, Vector3(0, 0.02, 0), Vector3(5.15, 0.25, 3.5), LAND[region].ground.lerp(c[0], 0.3))
	for i in 5:
		var at := Vector3(-4.0 + i * 2.0, 0.3, 1.9 * sin(i * 2.2))
		m.blob(at, Vector3(0.9, 0.45, 0.8), c[i % 2], 0.25, 6, 3)
		for k in 3:
			m.leaf(at, WGTownMeshes._way(k, 3, i * 0.3) * 0.5 + Vector3(0, 1.0, 0), 1.9 if region in ["sea", "wet"] else 1.2, 0.22, c[1])
	return m.mesh()


## What marks the ends of a field, one unit tall: a bush, or coral under water.
static func hedge(region: String) -> ArrayMesh:
	if region == "green":
		return WGCityMeshes.hedge()
	var m := WGPropMeshes.new()
	m.shadow(0.5, 0.6)
	if region == "sea":
		m.limb(Vector3.ZERO, Vector3(0, 0.55, 0), 0.13, CORAL, 5)
		for i in 5:
			var way := WGTownMeshes._way(i, 5)
			m.limb(Vector3(0, 0.25 + 0.05 * i, 0), way * 0.45 + Vector3(0, 0.7 + 0.1 * (i % 3), 0), 0.09, CORAL if i % 2 else CORAL.lightened(0.14), 4)
		return m.mesh()
	m.blob(Vector3(0, 0.45, 0), Vector3(0.55, 0.55, 0.55), REST[region][0], 0.2, 7, 4)
	m.blob(Vector3(0.2, 0.75, 0.1), Vector3(0.32, 0.3, 0.32), REST[region][1], 0.2, 6, 4)
	return m.mesh()


## { main, leaf, mark } of a crop.
static func colors(crop: String) -> Dictionary:
	if _strains == null:
		_strains = WGCrops.new(WGTables.load_default())
	var s := _strains.strain(crop)
	return {"main": Color(str(s.get("main", "#b5533c"))), "leaf": Color(str(s.get("leaf", "#e3d3ac"))), "mark": Color(str(s.get("mark", "#a45f98")))}


static var _strains: WGCrops


# --- The land ------------------------------------------------------------------------------

static func _bed(m: WGPropMeshes, region: String, z: float, half: float, bed: int) -> void:
	var land: Dictionary = LAND[region]
	m.limb(Vector3(-half, 0.8, z), Vector3(half * 1.3, 0.8, z), 2.5, land.soil, 7)
	match region:
		"dry":
			# Stones along the bed keep the little water there is.
			for i in 3:
				for side: float in [-1.0, 1.0]:
					m.chunk(Vector3(lerpf(-half, half, i / 2.0), 1.2, z + side * 2.7), Vector3(2.6, 0.8, 0.6), Color("#c08a58") if (i + bed) % 2 else Color("#d9b07a"), i + bed * 7, side * 0.2)
		"cold":
			for i in 3:
				m.blob(Vector3(lerpf(-half, half, (i + 0.5) / 3.0), 0.9, z + 3.3), Vector3(2.4, 0.7, 1.0), SNOW, 0.2, 7, 3)
		"wet":
			# Water stands between the beds.
			if bed < 2:
				m.quad(Vector3(-9.8, 1.05, z + 2.3), Vector3(9.8, 1.05, z + 2.3), Vector3(9.8, 1.05, z + 5.9), Vector3(-9.8, 1.05, z + 5.9), WATER, Vector3.UP)
				for i in 3:
					m.cone(Vector3(-6.0 + i * 5.6 + bed, 1.1, z + 4.1), 0.9, 0.8, 0.12, Color("#7aa046"), 6, 0.1)
		"ash":
			# The ground still glows in the cracks.
			for i in 4:
				var x := lerpf(-half, half * 0.8, i / 3.0)
				m.quad(Vector3(x, 1.0, z + 3.0), Vector3(x + 1.6, 1.0, z + 3.7), Vector3(x + 3.2, 1.0, z + 3.3), Vector3(x + 1.6, 1.0, z + 3.3), EMBER, Vector3.UP)
		"cave":
			for i in 3:
				m.blob(Vector3(lerpf(-half, half, i / 2.0), 0.9, z + 3.3), Vector3(0.8, 0.35, 0.6), Color("#7fe0c8"), 0.2, 6, 4)
		"sea":
			for i in 6:
				var at := Vector3(lerpf(-half, half, i / 5.0), 0.9, z + 3.0)
				m.blob(at, Vector3(0.75, 0.6, 0.6), [Color("#f1dcc0"), CORAL, Color("#e8c8b0")][(i + bed) % 3], 0.25, 6, 4)


static func _fence(m: WGPropMeshes, region: String) -> void:
	for i in 12:
		var way := WGTownMeshes._way(i, 12, 0.5)
		if way.z > 0.9:
			continue
		var next := WGTownMeshes._way(i + 1, 12, 0.5)
		var p := way * 16.0
		var q := next * 16.0
		var on := next.z <= 0.9
		var up := (i % 3) * 0.7
		match region:
			"dry", "cold":
				# A low wall of loose stones.
				if on:
					for k in 2:
						var at := p.lerp(q, (k + 0.25) / 2.0)
						var stone: Color = [Color("#c99a66"), Color("#b5804e"), Color("#dcb880")][(i + k) % 3] if region == "dry" else [Color("#969d92"), Color("#737a72"), Color("#858c82")][(i + k) % 3]
						m.chunk(at + Vector3(0, 1.3, 0), Vector3(2.4, 1.5 + 0.3 * (k % 2), 1.4), stone, i * 3 + k, -TAU * (i + 1.0) / 12.0 + PI * 0.5)
						if region == "cold" and (i + k) % 2:
							m.blob(at + Vector3(0, 2.9 + 0.3 * (k % 2), 0), Vector3(1.9, 0.5, 1.4), SNOW, 0.15, 6, 3)
			"ash":
				m.limb(p + Vector3(0, -1, 0), p * 1.03 + Vector3(0.6, 4.6 + up, 0), 0.75, Color("#2c2428"), 5)
				m.limb(p + Vector3(0, 2.4, 0), p * 0.93 + Vector3(0, 4.4 + up, 0), 0.4, Color("#3c3236"), 4)
			"cave":
				m.cone(p + Vector3(0, -1, 0), 1.6, 0.0, 5.2 + up * 1.6, Color("#7d758c") if i % 2 else Color("#6a6278"), 6, 0.2)
				m.cone(p * 0.95 + Vector3(1.4, -1, 0), 1.0, 0.0, 3.4, Color("#8a819c"), 5, 0.2)
			"sea":
				m.limb(p + Vector3(0, -1, 0), p + Vector3(0.2, 3.6 + up, 0), 0.7, CORAL if i % 2 else Color("#e0a08c"), 5)
				for side: float in [-1.0, 1.0]:
					m.limb(p + Vector3(0, 1.4, 0), p + Vector3(side * 1.6, 3.4 + up, side * 0.8), 0.45, CORAL.lightened(0.1) if i % 2 else Color("#c9665a"), 4)
			_:
				var wood := WGTownMeshes.WOOD if region == "green" else Color("#8f9a4a")
				var dark := WGTownMeshes.WOOD_DARK if region == "green" else Color("#6a7434")
				m.limb(p + Vector3(0, -1, 0), p + Vector3(0.3, 5.2 + up, 0), 0.65, wood if i % 2 else dark, 5)
				if on:
					m.limb(p + Vector3(0, 3.6, 0), q + Vector3(0, 3.2, 0), 0.4, dark, 4)


## Somebody made of straw who watches over the beds. Caves have a lamp, and the sea has a skull on a pole.
static func _guard(m: WGPropMeshes, region: String) -> void:
	var pole := Vector3(11.0, 0, -3.6)
	m.limb(pole, pole + Vector3(0, 11, 0), 0.7, WGTownMeshes.WOOD_DARK, 5)
	if region == "cave":
		m.limb(pole + Vector3(0, 10.6, 0), pole + Vector3(-3.4, 11.4, 0), 0.5, WGTownMeshes.WOOD_DARK, 5)
		m.limb(pole + Vector3(-3.2, 11.2, 0), pole + Vector3(-3.2, 9.8, 0), 0.18, WGTownMeshes.HIDE_DARK, 4)
		m.cone(pole + Vector3(-3.2, 9.2, 0), 1.3, 0.5, 0.8, Color("#4d4a5c"), 7)
		m.blob(pole + Vector3(-3.2, 8.2, 0), Vector3(1.1, 1.3, 1.1), Color("#ffd98a"), 0.0, 8, 6)
		return
	m.limb(pole + Vector3(-4.4, 7.4, 0), pole + Vector3(4.4, 8.4, 0), 0.6, WGTownMeshes.WOOD, 5)
	if region == "sea":
		WGTownMeshes._skull(m, pole + Vector3(0, 10.8, 0.4), 2.0)
		for i in 5:
			m.leaf(pole + Vector3(-3.6 + i * 1.8, 7.6 + i * 0.2, 0.2), Vector3(0.1 * (i - 2), -1.0, 0.25), 4.0 + (i % 2), 0.5, Color("#6b7a35") if i % 2 else Color("#8a983f"))
		return
	m.cone(pole + Vector3(0, 3.6, 0), 3.0, 1.6, 5.0, WGTownMeshes.STRAW, 7, 0.2)
	m.blob(pole + Vector3(0, 10.4, 0), Vector3(1.8, 1.9, 1.7), WGTownMeshes.HIDE, 0.12, 7, 5)
	m.cone(pole + Vector3(0, 11.4, 0), 3.2, 0.4, 2.2, WGTownMeshes.STRAW.darkened(0.08) if region != "cold" else SNOW, 8, 0.1)


# --- Plants --------------------------------------------------------------------------------

## One plant. fine is for gardens, where it is about five metres tall. In fields it is half of that, with fewer sides.
static func _plant(m: WGPropMeshes, form: String, at: Vector3, land: Dictionary, c: Dictionary, number: int, fine: bool) -> void:
	var s := 1.0 if fine else 0.55
	var luck := WGHash.unit(96, number, 3)
	var tall: float = s * land.tall * (0.88 + 0.3 * luck)
	var wide: float = s * land.wide * BOLD[form]
	var main: Color = c.main
	var leaf: Color = c.leaf
	var mark: Color = c.mark
	var turn := luck * TAU
	match form:
		"caps":
			var cap := main if number % 3 else mark
			var high := (2.2 + 2.4 * luck) * tall
			var foot := at - Vector3(0, 0.7 * s, 0)
			m.cone(foot, 0.9 * wide, 0.7 * wide, high, leaf, 6 if fine else 3)
			if fine:
				m.cone(foot + Vector3(0, high - 0.3, 0), 2.3 * wide, 1.7 * wide, 0.8 * tall, cap.darkened(0.08), 8, 0.06)
				m.cone(foot + Vector3(0, high + 0.4 * tall, 0), 1.9 * wide, 0.3, 1.4 * tall, cap, 8, 0.06)
				for i in 3:
					var dot := WGTownMeshes._way(i, 3, luck)
					m.blob(foot + Vector3(0, high + 1.05 * tall, 0) + dot * 1.2 * wide, Vector3(0.32, 0.22, 0.32), leaf, 0.0, 5, 3)
			else:
				m.cone(foot + Vector3(0, high - 0.2, 0), 2.1 * wide, 0.3 * wide, 1.7 * tall, cap, 6)
		"grain":
			for i in 5:
				var way := WGTownMeshes._way(i, 5, luck)
				var foot := at + way * 0.5 - Vector3(0, 0.6, 0)
				var top := at + way * (0.9 + 0.25 * (i % 2)) + Vector3(0, (4.0 + 0.5 * (i % 3)) * tall, 0)
				m.limb(foot, top, 0.15 * wide, leaf, 3)
				# The ear, fat in the middle, with whiskers.
				var ear := top + way * 0.35 + Vector3(0, 0.8, 0)
				m.blob(ear, Vector3(0.42 * wide, 1.15 * tall, 0.42 * wide), main if i % 3 else mark, 0.1, 5, 3)
				m.limb(ear + Vector3(0, 0.8, 0), ear + way * 0.5 + Vector3(0, 2.1, 0), 0.08 * wide, mark, 3)
			m.leaf(at, WGTownMeshes._way(0, 3, luck) + Vector3(0, 1.2, 0), 2.6 * tall, 0.3, leaf.darkened(0.08))
		"seeds":
			var high := (4.6 + 1.2 * luck) * tall
			var head := at + Vector3(0, high, 0.3)
			m.limb(at - Vector3(0, 0.6, 0), head - Vector3(0, 0, 0.3), 0.3 * s, leaf, 5 if fine else 3)
			for side: float in ([-1.0, 1.0] if fine else [1.0]):
				m.leaf(at + Vector3(0, high * 0.4, 0), Vector3(side, 0.45, 0.35), 2.3 * wide, 0.7 * s, leaf.lightened(0.04))
			_flower(m, head, Vector3(0.18 * sin(turn), 0.8, 1.0).normalized(), 2.1 * wide, main, mark, 11 if fine else 7)
		"berries":
			m.blob(at + Vector3(0, 1.2 * tall, 0), Vector3(2.2 * wide, 1.7 * tall, 1.9 * wide), leaf, 0.22, 8 if fine else 6, 5 if fine else 3)
			if fine:
				m.blob(at + Vector3(0.8, 2.3 * tall, 0.2), Vector3(1.3, 1.0, 1.2) * wide, leaf.lightened(0.09), 0.22, 7, 4)
			for i in (10 if fine else 3):
				var a := i * 2.4 + turn
				var up := 0.15 + 0.7 * WGHash.unit(97, number, i)
				var on := Vector3(cos(a) * sqrt(1.0 - up * up) * 2.2 * wide, 1.2 * tall + up * 1.7 * tall, sin(a) * sqrt(1.0 - up * up) * 1.9 * wide)
				m.blob(at + on, Vector3.ONE * (0.68 if fine else 0.5), main if i % 4 else mark, 0.0, 5 if fine else 4, 3 if fine else 2)
		"gourds":
			var r := (1.9 + 0.5 * luck) * wide
			var middle := at + Vector3(0, r * 0.55, 0)
			var ribs := 7 if fine else 0
			for i in ribs:
				var way := WGTownMeshes._way(i, ribs, luck)
				m.blob(middle + way * r * 0.42, Vector3(r * 0.62, r * 0.78, r * 0.62), main if i % 2 else main.lerp(mark, 0.45), 0.0, 6, 4)
			if not fine:
				m.blob(middle, Vector3(r, r * 0.8, r), main, 0.05, 7, 3)
			m.limb(middle + Vector3(0, r * 0.6, 0), middle + Vector3(0.5, r * 1.15, 0.2) , 0.32 * s, leaf.darkened(0.2), 5 if fine else 3)
			for i in (4 if fine else 1):
				var way := WGTownMeshes._way(i, 4, luck + 0.3)
				m.leaf(at + way * r * 0.7, way + Vector3(0, 0.5, 0), 2.2 * wide, 0.9 * s, leaf if i % 2 else leaf.lightened(0.07))
		"kelp":
			for i in (4 if fine else 2):
				var way := WGTownMeshes._way(i, 4, luck)
				_ribbon(m, at + way * 0.55 * s, way, (5.6 + 1.6 * (i % 3) * 0.6) * tall, 0.62 * wide, main if i % 2 else leaf, 5 if fine else 3, luck * 6.0 + i)
				if fine:
					# Little floats that hold it up.
					m.blob(at + way * 0.9 + Vector3(0, (2.6 + i * 0.5) * tall, 0.3), Vector3.ONE * 0.38, mark, 0.0, 6, 4)
		"clams":
			_clam(m, at + Vector3(0, 0.1, 0), (1.45 + 0.3 * luck) * wide * (1.0 if fine else 0.8), 0.45 * sin(turn), 0.55 + 0.45 * luck, main if number % 3 else leaf, mark, 7 if fine else 4)
		"pods":
			var top := at + Vector3(0, 6.2 * tall, 0)
			for i in 3:
				var way := WGTownMeshes._way(i, 3, 0.25)
				m.limb(at + way * 1.7 * wide - Vector3(0, 0.6, 0), top - way * 0.35, 0.2 * s, WGTownMeshes.WOOD_DARK if land.ground != LAND.sea.ground else WGTownMeshes.BONE, 4 if fine else 3)
			for i in (8 if fine else 3):
				# Leaves wind around the frame, and pods hang from them.
				var up := (i + 0.6) / (8.0 if fine else 3.0)
				var way := WGTownMeshes._way(i * 3, 8, luck)
				var on := at + way * lerpf(1.7, 0.3, up) * wide + Vector3(0, up * 5.8 * tall, 0)
				m.leaf(on, way + Vector3(0, 0.25, 0), 1.7 * wide, 0.65 * s, leaf if i % 2 else leaf.lightened(0.08))
				if i % 2 == 0:
					m.blob(on + way * 0.7 * s - Vector3(0, 0.9 * tall, 0), Vector3(0.38 * wide, 1.15 * tall, 0.38 * wide), main if i % 4 else main.lerp(mark, 0.5), 0.0, 6 if fine else 4, 5 if fine else 2)
		"roots":
			var r := (1.15 + 0.35 * luck) * wide
			# The shoulders look out of the soil, pale further down.
			if fine:
				m.blob(at + Vector3(0, 0.15 * s, 0), Vector3(r, r * 0.9, r) * 0.96, mark, 0.05, 8, 5)
			m.cone(at + Vector3(0, 0.42 * s, 0), r * 1.12, r * 0.45, r * 0.95, main, 8 if fine else 6)
			for i in (6 if fine else 3):
				var way := WGTownMeshes._way(i, 6 if fine else 3, luck)
				m.leaf(at + Vector3(0, 0.5 * s + r * 0.7, 0), way * 0.62 + Vector3(0, 1.0, 0), (2.7 + 0.5 * (i % 2)) * tall, 0.55 * s, leaf if i % 2 else leaf.lightened(0.08))


## A flat flower with pointed petals that looks towards a direction.
static func _flower(m: WGPropMeshes, at: Vector3, way: Vector3, r: float, petal: Color, heart: Color, petals: int) -> void:
	var side := way.cross(Vector3.UP).normalized()
	var up := side.cross(way)
	for i in petals:
		var a := TAU * i / petals
		var out := side * cos(a) + up * sin(a)
		var b := side * cos(a + PI / petals) + up * sin(a + PI / petals)
		var c := side * cos(a - PI / petals) + up * sin(a - PI / petals)
		m.quad(at + c * r * 0.42, at + c.lerp(out, 0.4) * r * 0.8 + way * 0.12, at + out * r - way * 0.15, at + b * r * 0.52, petal if i % 2 else petal.darkened(0.07), way)
		m.triangle(at + way * r * 0.2, at + c * r * 0.46 + way * 0.1, at + b * r * 0.46 + way * 0.1, way, (way + c * 0.5).normalized(), (way + b * 0.5).normalized(), heart)


## A blade that waves from side to side on its way up.
static func _ribbon(m: WGPropMeshes, foot: Vector3, way: Vector3, tall: float, wide: float, color: Color, steps: int, phase: float) -> void:
	var side := Vector3(-way.z, 0, way.x)
	var last := foot - Vector3(0, 0.5, 0)
	var last_wide := wide * 0.5
	for i in steps:
		var up := (i + 1.0) / steps
		var next := foot + Vector3(0, tall * up, 0) + way * (0.8 * up + 0.55 * sin(phase + up * 5.0)) * wide * 1.6
		var next_wide := wide * (1.0 - 0.25 * absf(up - 0.5) * 2.0) * (1.0 if i < steps - 1 else 0.05)
		m.quad(last - side * last_wide, next - side * next_wide, next + side * next_wide, last + side * last_wide, color.lightened(0.05 * (i % 2)) , (way + Vector3(0, 0.4, 0)).normalized())
		last = next
		last_wide = next_wide


## A clam with its mouth open towards +Z: two ribbed halves, soft flesh and a pearl.
static func _clam(m: WGPropMeshes, at: Vector3, r: float, turn: float, open: float, shell: Color, inside: Color, ribs: int) -> void:
	var basis := Basis(Vector3.UP, turn)
	for half in 2:
		# The lower half lies flat, the upper one stands open.
		var tilt := Basis(Vector3.RIGHT, -open) if half else Basis(Vector3.RIGHT, 0.12)
		var up := basis * tilt * (Vector3.UP if half else Vector3.DOWN)
		var hinge := at + basis * Vector3(0, r * 0.25, -r * 0.8)
		for i in ribs:
			var a := lerpf(-1.25, 1.25, float(i) / ribs)
			var b := lerpf(-1.25, 1.25, (i + 1.0) / ribs)
			var middle := (a + b) * 0.5
			var p := hinge + basis * tilt * Vector3(sin(a), 0, cos(a)) * r * 1.55
			var q := hinge + basis * tilt * Vector3(sin(b), 0, cos(b)) * r * 1.55
			var tip := hinge + basis * tilt * Vector3(sin(middle), 0, cos(middle)) * r * 1.8
			var bulge := hinge + basis * tilt * Vector3(sin(middle), 0, cos(middle)) * r * 0.95 + up * r * 0.5
			var tone := shell if i % 2 else shell.darkened(0.14)
			var out := (up + basis * Vector3(sin(middle), 0, 0) * 0.5).normalized()
			m.triangle(hinge, bulge, p, out, out, out, tone)
			m.triangle(hinge, bulge, q, out, out, out, tone)
			m.triangle(p, tip, bulge, out, out, out, tone.lightened(0.06))
			m.triangle(q, tip, bulge, out, out, out, tone.lightened(0.06))
			m.triangle(hinge - up * 0.08, hinge.lerp(p, 0.8) - up * 0.08, hinge.lerp(q, 0.8) - up * 0.08, -up, -up, -up, inside.darkened(0.1 * (i % 2)))
	m.blob(at + basis * Vector3(0, r * 0.42, r * 0.1), Vector3.ONE * r * 0.28, Color("#fff8ec"), 0.0, 7 if ribs > 4 else 5, 5 if ribs > 4 else 3)
