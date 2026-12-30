@tool
class_name WGEngineMeshes
extends RefCounted
## What a nation rides and what it throws stones with, see the "ride" and "siege" bases of WGMakes. Everything is in
## the measure of a villager (about one unit tall), stands on the origin and faces -Z. What belongs on an animal is in
## the measure of that animal instead, which is about one unit long. All of it goes through creature.gdshader.
##
## Whatever moves is a model of its own: wheels(), arm(), string() and the shots. whole() puts it all together for maps
## and pictures.

const T := preload("res://addons/world_generator/view3d/wg_town_meshes.gd")
const FUR := Color("#8d6a4c")
const CORD := Color("#dcc79c")
const CLAY := Color("#b5603c")
const VIOLET := Color("#a45fe0")
## Alpha 0.5 glows in the shader for creatures.
const GLOW := Color(0.80, 0.50, 1.0, 0.5)
const FIRE := Color(1.0, 0.55, 0.18, 0.5)
## What flies through the air, by the "shot" of an engine. Pieces for the load change the color.
const SHOTS: PackedStringArray = ["stone", "bolt", "star"]
const TINTS := {"ice_shot": Color("#a9dcf2"), "spore_jars": Color("#b06cc8"), "fire_pots": Color("#ff9440")}
## Where the arm of a catapult turns, and its angles when it rests and when it is loaded.
const PIVOT := Vector3(0, 0.46, 0.10)
const REST := 1.45
const DOWN := 0.14
## The middle of the bow of a ballista, how far its tips reach, and how far the string is drawn.
const BOW := Vector3(0, 0.92, -0.42)
const REACH := 0.84
const DRAW := 0.92
## The mouth of a Star Mortar.
const MUZZLE := Vector3(0, 1.28, -0.62)


static func is_mount(body: String) -> bool:
	return body.begins_with("mount_")


## All that does not move. Animals need what WGCreatures.make() says about them.
static func hull(body: String, parts: Array = [], animal := {}) -> Array:
	var m := WGPropMeshes.new()
	var at := places(body, animal)
	match body:
		"buggy": _buggy(m)
		"bike": _bike(m)
		"catapult": _catapult(m)
		"ballista": _ballista(m)
		"star_mortar": _mortar(m)
		_:
			if animal:
				_saddle(m, at)
	for id: String in parts:
		_piece(m, id, at)
	return WGTownMeshes._join([], m)


## What takes the color of the nation: the blanket under a saddle, or a pennant.
static func trim(body: String, animal := {}) -> Array:
	var m := WGPropMeshes.new()
	var at := places(body, animal)
	if is_mount(body):
		_belt(m, at.trunk, at.girth, at.flank.x, -0.13, 0.13, 0.045, Color.WHITE, true)
	else:
		var foot: Vector3 = at.pole
		m.limb(foot, foot + Vector3(0, 0.95, 0.10), 0.022, Color(0.45, 0.32, 0.22), 5)
		var top := foot + Vector3(0, 0.93, 0.10)
		for i in 3:
			var from := top + Vector3(0, -0.02, 0.13 * i)
			var a := 0.13 - 0.04 * i
			var b := 0.13 - 0.04 * (i + 1)
			var sway := 0.03 * (1 if i % 2 else -1)
			m.quad(from + Vector3(-sway, 0, 0), from + Vector3(sway, 0, 0.13), from + Vector3(sway, -b * 2.0, 0.13), from + Vector3(-sway, -a * 2.0, 0), Color.WHITE.darkened(0.05 * i), Vector3(1, 0.4, 0).normalized())
	return WGTownMeshes._join([], m)


## Where the feet of those are who sit on it, the one who steers first.
static func seats(body: String, animal := {}) -> PackedVector3Array:
	match body:
		"buggy": return [Vector3(0, 0.36, -0.14), Vector3(0, 0.62, 0.50)]
		"bike": return [Vector3(0, 0.50, 0.14)]
	if animal:
		return [places(body, animal).seat]
	return []


## The wheels as { at, r }.
static func wheels(body: String, parts: Array = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var logs := "log_wheels" in parts
	match body:
		"buggy":
			for side: float in [-1.0, 1.0]:
				out.append({"at": Vector3(side * 0.56, 0.28, -0.62), "r": 0.28})
				out.append({"at": Vector3(side * 0.60, 0.36, 0.58), "r": 0.36})
		"bike":
			out.append({"at": Vector3(0, 0.36, -0.66), "r": 0.36})
			out.append({"at": Vector3(0, 0.36, 0.66), "r": 0.36})
		"catapult", "star_mortar":
			for side: float in [-1.0, 1.0]:
				for z: float in [-0.66, 0.66]:
					var r := 0.34 if logs else 0.26
					out.append({"at": Vector3(side * 0.62, r, z), "r": r})
		"ballista":
			for side: float in [-1.0, 1.0]:
				var r := 0.42 if logs else 0.32
				out.append({"at": Vector3(side * 0.50, r, 0.02), "r": r})
	return out


## A wheel of the radius 1 that turns around X.
static func wheel(of_wood: bool) -> Array:
	var m := WGPropMeshes.new()
	var color := T.WOOD if of_wood else T.STONE
	var wide := 0.42 if of_wood else 0.24
	var sides := 12
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var ra := 1.0 + (WGHash.unit(93, i) - 0.5) * 0.07
		var rb := 1.0 + (WGHash.unit(93, (i + 1) % sides) - 0.5) * 0.07
		var p := Vector3(0, sin(a), cos(a))
		var q := Vector3(0, sin(b), cos(b))
		var x := Vector3(wide, 0, 0)
		m.quad(p * ra - x, q * rb - x, q * rb + x, p * ra + x, color.darkened(0.10 + 0.07 * (i % 2)), (p + q).normalized())
		for side: float in [-1.0, 1.0]:
			var n := Vector3(side, 0, 0)
			# Two rings, so that one sees it turn.
			m.quad(p * ra + x * side, q * rb + x * side, q * 0.66 + x * side, p * 0.66 + x * side, color.lightened(0.05 * (i % 3)), n)
			m.triangle(p * 0.66 + x * side, q * 0.66 + x * side, x * side, n, n, n, color.darkened(0.16 if i % 3 == 0 else 0.05))
	_rod(m, Vector3(-wide * 1.35, 0, 0), Vector3(wide * 1.35, 0, 0), 0.20, 0.20, T.BONE if not of_wood else T.WOOD_DARK, 7)
	return WGTownMeshes._join([], m)


## The arm of a catapult. It lies along +Z and turns around the origin.
static func arm() -> Array:
	var m := WGPropMeshes.new()
	_rod(m, Vector3(0, 0, -0.16), Vector3(0, 0, 1.02), 0.062, 0.045, T.WOOD, 7)
	for z: float in [0.18, 0.30, 0.42]:
		_rod(m, Vector3(0, 0, z), Vector3(0, 0, z + 0.05), 0.072, 0.072, CORD, 7)
	m.blob(Vector3(0, 0.02, 1.13), Vector3(0.19, 0.075, 0.19), T.WOOD_DARK, 0.05, 9, 5)
	m.blob(Vector3(0, 0.06, 1.13), Vector3(0.15, 0.055, 0.15), T.HOLE, 0.0, 9, 4)
	return WGTownMeshes._join([], m)


## The string of a ballista, drawn back by one unit.
static func string() -> Array:
	var m := WGPropMeshes.new()
	for side: float in [-1.0, 1.0]:
		m.limb(Vector3(side * REACH, 0, 0), Vector3(0, 0, 1), 0.018, CORD.lightened(0.2), 4)
	return WGTownMeshes._join([], m)


## What flies. A bolt points along -Z.
static func shot(kind: String) -> Array:
	var m := WGPropMeshes.new()
	match kind:
		"bolt":
			_rod(m, Vector3(0, 0, -0.62), Vector3(0, 0, 0.46), 0.032, 0.032, T.WOOD, 6)
			_spike(m, Vector3(0, 0, -0.58), Vector3(0, 0, -0.92), 0.075, T.STONE_DARK, 5)
			for i in 3:
				var way := Vector3(cos(TAU * i / 3.0), sin(TAU * i / 3.0), 0)
				m.quad(Vector3(0, 0, 0.18), way * 0.13 + Vector3(0, 0, 0.30), way * 0.13 + Vector3(0, 0, 0.50), Vector3(0, 0, 0.44), T.BONE)
		"star":
			var core := GLOW.lightened(0.3)
			core.a = 0.5
			m.blob(Vector3.ZERO, Vector3.ONE * 0.62, core, 0.1, 8, 6)
			for i in 9:
				var way := Vector3(sin(i * 2.4) * 0.9, cos(i * 1.7), cos(i * 2.4) * 0.9).normalized()
				_spike(m, way * 0.45, way * (1.0 + 0.25 * (i % 2)), 0.17, GLOW, 4)
		_:
			m.blob(Vector3.ZERO, Vector3(1.0, 0.92, 0.96), Color(0.86, 0.88, 0.85), 0.26, 8, 6)
	return WGTownMeshes._join([], m)


## The engine as it stands on a map or in a picture.
static func whole(body: String, parts: Array = [], loaded := 1.0) -> Array:
	var out := hull(body, parts)
	var turned := wheel("log_wheels" in parts)
	for w in wheels(body, parts):
		out = with(out, turned, Transform3D(Basis.from_scale(Vector3.ONE * float(w.r)), w.at))
	for one: Dictionary in moving(body, parts, loaded):
		out = with(out, one.made.call(), one.put, one.tint)
	return out


## The parts of an engine that move, by how far it is loaded: { key, made, put, tint }.
static func moving(body: String, parts: Array, loaded: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tint := tint_of(parts)
	match body:
		"catapult":
			var turn := Basis(Vector3.RIGHT, -lerpf(REST, DOWN, smoothstep(0.05, 0.75, loaded)))
			out.append({"key": "arm", "made": arm, "put": Transform3D(turn, PIVOT), "tint": Color.WHITE})
			if loaded > 0.75:
				out.append({"key": "shot_stone", "made": shot.bind("stone"), "put": Transform3D(turn.scaled_local(Vector3.ONE * 0.17), PIVOT + turn * Vector3(0, 0.19, 1.13)), "tint": tint})
		"ballista":
			var drawn := DRAW * smoothstep(0.0, 0.7, loaded) + 0.05
			var tilt := Basis(Vector3.RIGHT, 0.10)
			out.append({"key": "string", "made": string, "put": Transform3D(tilt * Basis.from_scale(Vector3(1, 1, drawn)), BOW + tilt * Vector3(0, 0.04, 0.22)), "tint": Color.WHITE})
			if loaded > 0.7:
				out.append({"key": "shot_bolt", "made": shot.bind("bolt"), "put": Transform3D(tilt, BOW + tilt * Vector3(0, 0.07, drawn - 0.24)), "tint": tint})
		"star_mortar":
			if loaded > 0.05:
				out.append({"key": "shot_star", "made": shot.bind("star"), "put": Transform3D(Basis.from_scale(Vector3.ONE * 0.36 * loaded), MUZZLE), "tint": tint})
	return out


## A body or a piece alone, for its card. Pieces are shown in the place they would have, without what is around them.
static func picture(b: Dictionary) -> ArrayMesh:
	if b.has("slots"):
		var parts: Array = ["bogarite_drive"] if "engine" in b.slots else []
		return WGCreatureMesh.mesh_of(whole(b.id, parts))
	if b.id == "log_wheels":
		return WGCreatureMesh.mesh_of(wheel(true))
	var m := WGPropMeshes.new()
	_piece(m, b.id, places("buggy" if b.for == "ride" else "ballista"))
	return WGCreatureMesh.mesh_of(WGTownMeshes._join([], m))


static func tint_of(parts: Array) -> Color:
	for id: String in parts:
		if TINTS.has(id):
			return TINTS[id]
	return Color.WHITE


## Adds one model to another. What is added can be used again, so its numbers are copied first.
static func with(to: Array, what: Array, put: Transform3D, tint := Color.WHITE) -> Array:
	var points: PackedVector3Array = what[Mesh.ARRAY_VERTEX].duplicate()
	var normals: PackedVector3Array = what[Mesh.ARRAY_NORMAL].duplicate()
	var colors: PackedColorArray = what[Mesh.ARRAY_COLOR].duplicate()
	var straight := put.basis.inverse().transposed()
	for i in points.size():
		points[i] = put * points[i]
		normals[i] = (straight * normals[i]).normalized()
		colors[i] *= tint
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = to[Mesh.ARRAY_VERTEX] + points
	out[Mesh.ARRAY_NORMAL] = to[Mesh.ARRAY_NORMAL] + normals
	out[Mesh.ARRAY_COLOR] = to[Mesh.ARRAY_COLOR] + colors
	out[Mesh.ARRAY_TEX_UV] = to[Mesh.ARRAY_TEX_UV] + what[Mesh.ARRAY_TEX_UV]
	return out


## A whole ballista that nobody rolls away, in the measure of a villager, for whatever it is mounted on.
static func ballista(loaded := 1.0) -> Array:
	var m := WGPropMeshes.new()
	m.limb(Vector3(0, 0, 0), Vector3(0, 0.86, 0), 0.10, T.WOOD_DARK, 7)
	_bow(m)
	var out := WGTownMeshes._join([], m)
	for one: Dictionary in moving("ballista", [], loaded):
		out = with(out, one.made.call(), one.put, one.tint)
	return out


# --- Where things go -----------------------------------------------------------------------

## Where pieces go on a body: its flank (half as wide as x, at that height and place), how long and high that is, the nose
## and what is at the front, the end, the place of the drive and the foot of the pennant.
static func places(body: String, animal := {}) -> Dictionary:
	match body:
		"buggy": return {"flank": Vector3(0.47, 0.50, 0.0), "long": 0.44, "high": 0.24, "nose": Vector3(0, 0.55, -0.98), "wide": 0.30, "end": Vector3(0, 0.4, 0.95), "drive": Vector3(0, 0.52, 0.98), "pole": Vector3(-0.36, 0.45, 0.80), "size": 1.0, "low": 0.02}
		"bike": return {"flank": Vector3(0.12, 0.45, 0.45), "long": 0.3, "high": 0.2, "nose": Vector3(0, 0.80, -0.80), "wide": 0.16, "end": Vector3(0, 0.4, 0.95), "drive": Vector3(0, 0.36, 0.0), "pole": Vector3(0.06, 0.55, 0.78), "size": 0.8, "low": 0.02}
		"catapult": return {"flank": Vector3(0.45, 0.42, 0.0), "long": 0.8, "high": 0.3, "nose": Vector3(0, 0.36, -1.02), "wide": 0.55, "end": Vector3(0, 0.30, 0.98), "pole": Vector3(0.42, 0.40, -0.86), "pile": Vector3(-0.62, 0.12, 0.05), "size": 1.0, "low": 0.0}
		"ballista": return {"flank": Vector3(0.30, 0.42, 0.0), "long": 0.7, "high": 0.3, "nose": Vector3(0, 0.36, -0.86), "wide": 0.52, "end": Vector3(0, 0.26, 0.98), "pole": Vector3(0.10, 0.34, 0.86), "pile": Vector3(-0.62, 0.12, 0.60), "size": 1.0, "low": 0.0}
		"star_mortar": return {"flank": Vector3(0.50, 0.42, 0.0), "long": 0.8, "high": 0.3, "nose": Vector3(0, 0.36, -1.02), "wide": 0.58, "end": Vector3(0, 0.30, 0.98), "pole": Vector3(0.46, 0.42, 0.86), "pile": Vector3(-0.70, 0.14, 0.02), "size": 1.0, "low": 0.0}
	if animal.is_empty():
		return {"flank": Vector3(0.2, 0.4, 0), "long": 0.3, "high": 0.2, "nose": Vector3(0, 0.6, -0.6), "wide": 0.2, "end": Vector3(0, 0.4, 0.5), "pole": Vector3.ZERO, "size": 0.7, "low": 0.0, "seat": Vector3(0, 0.5, 0), "trunk": Vector3(0, 0.4, 0), "girth": 0.2}
	var bones := WGCreatureMesh.bones(animal)
	var middle: Vector3 = bones._along(0.36)
	var girth: float = bones._thick(0.36)
	var wide: float = maxf(bones.shape.wide, 0.8) * girth
	var h: Dictionary = bones._heads[0]
	var nose: Vector3 = h.at + h.face * h.r * 0.7 + h.up * h.r * 0.75
	return {"trunk": middle, "girth": girth, "flank": Vector3(wide, middle.y, middle.z), "long": 0.24, "high": girth * 0.8, "nose": nose, "wide": h.r * 0.85, "end": bones._along(1.0),
		"pole": Vector3.ZERO, "size": clampf(h.r / 0.2, 0.5, 1.1), "low": maxf(middle.y - girth * 2.4, 0.02), "seat": middle + Vector3(0, girth * 0.72, 0.02)}


# --- Bodies --------------------------------------------------------------------------------

static func _saddle(m: WGPropMeshes, at: Dictionary) -> void:
	var back: Vector3 = at.trunk
	var r: float = at.girth
	_belt(m, back, r, at.flank.x, -0.035, 0.035, 0.06, FUR.darkened(0.25))
	m.blob(back + Vector3(0, r + 0.02, 0), Vector3(at.flank.x * 0.62, 0.055, 0.15), FUR, 0.06, 9, 5)
	m.blob(back + Vector3(0, r + 0.09, 0.14), Vector3(at.flank.x * 0.5, 0.085, 0.045), FUR.darkened(0.15), 0.06, 8, 5)
	_rod(m, back + Vector3(0, r + 0.03, -0.12), back + Vector3(0, r + 0.16, -0.16), 0.028, 0.02, T.BONE, 6)
	# Reins.
	for side: float in [-1.0, 1.0]:
		m.limb(back + Vector3(0.02 * side, r + 0.15, -0.16), at.nose + Vector3(side * at.wide, -0.06, 0.05), 0.011, CORD, 4)


## A ring around a trunk, as wide as it is.
static func _belt(m: WGPropMeshes, middle: Vector3, girth: float, wide: float, from: float, to: float, off: float, color: Color, blanket := false) -> void:
	var sides := 16
	var w := wide + off
	var h := girth + off
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		if blanket and sin((a + b) * 0.5) < -0.25:
			continue
		var p := Vector3(cos(a) * w, sin(a) * h, 0)
		var q := Vector3(cos(b) * w, sin(b) * h, 0)
		m.quad(middle + p + Vector3(0, 0, from), middle + q + Vector3(0, 0, from), middle + q + Vector3(0, 0, to), middle + p + Vector3(0, 0, to), color.darkened(0.04 * (i % 2)), (p + q).normalized())


static func _buggy(m: WGPropMeshes) -> void:
	m.shadow(0.85, 0.5)
	_box(m, Vector3(0, 0.36, 0.0), Vector3(0.36, 0.035, 0.86), T.WOOD)
	for side: float in [-1.0, 1.0]:
		_rod(m, Vector3(side * 0.36, 0.38, -0.92), Vector3(side * 0.40, 0.42, 0.92), 0.055, 0.055, T.WOOD_DARK, 6)
		# The hull is half of somebody's chest.
		for i in 5:
			var z := -0.42 + 0.26 * i
			var high := 0.70 + 0.05 * i
			var knee := Vector3(side * (0.52 + 0.015 * i), lerpf(0.4, high, 0.55), z + 0.02)
			_rod(m, Vector3(side * 0.36, 0.38, z), knee, 0.034, 0.030, T.BONE, 6)
			_rod(m, knee, Vector3(side * 0.46, high, z + 0.05), 0.030, 0.016, T.BONE.lightened(0.05), 6)
		_rod(m, Vector3(side * 0.53, 0.56, -0.44), Vector3(side * 0.58, 0.64, 0.66), 0.026, 0.026, CORD, 5)
	for w in wheels("buggy"):
		if w.at.x > 0.0:
			_rod(m, w.at * Vector3(-1, 1, 1), w.at, 0.045, 0.045, T.WOOD_DARK, 6)
	# A long skull for a nose.
	m.blob(Vector3(0, 0.50, -0.86), Vector3(0.24, 0.17, 0.26), T.BONE, 0.06, 9, 6)
	m.blob(Vector3(0, 0.43, -1.06), Vector3(0.14, 0.09, 0.18), T.BONE.darkened(0.05), 0.05, 8, 5)
	for side: float in [-1.0, 1.0]:
		m.blob(Vector3(side * 0.14, 0.55, -1.02), Vector3(0.06, 0.055, 0.05), T.HOLE, 0.0, 6, 4)
	# The seat, the stand behind it and the stick.
	_box(m, Vector3(0, 0.50, 0.10), Vector3(0.22, 0.10, 0.05), FUR)
	_box(m, Vector3(0, 0.52, 0.50), Vector3(0.30, 0.09, 0.20), T.WOOD_DARK)
	m.blob(Vector3(0, 0.61, 0.50), Vector3(0.27, 0.04, 0.18), FUR, 0.08, 9, 4)
	_rod(m, Vector3(0.10, 0.38, -0.50), Vector3(0.08, 0.72, -0.40), 0.022, 0.022, T.WOOD, 5)
	m.blob(Vector3(0.08, 0.75, -0.39), Vector3.ONE * 0.045, T.STONE_DARK, 0.1, 7, 5)


static func _bike(m: WGPropMeshes) -> void:
	m.shadow(0.5, 0.5)
	for side: float in [-1.0, 1.0]:
		_rod(m, Vector3(side * 0.13, 0.36, -0.66), Vector3(side * 0.10, 0.96, -0.46), 0.034, 0.030, T.BONE, 6)
		_rod(m, Vector3(side * 0.13, 0.36, 0.66), Vector3(side * 0.08, 0.62, 0.20), 0.034, 0.034, T.WOOD_DARK, 6)
		_rod(m, Vector3(side * 0.09, 0.94, -0.46), Vector3(side * 0.36, 1.02, -0.34), 0.026, 0.024, T.BONE, 6)
		m.blob(Vector3(side * 0.37, 1.02, -0.33), Vector3.ONE * 0.042, FUR, 0.1, 6, 4)
	_rod(m, Vector3(0, 0.80, -0.50), Vector3(0, 0.60, 0.24), 0.060, 0.052, T.WOOD, 7)
	_rod(m, Vector3(0, 0.74, -0.52), Vector3(0, 0.24, 0.0), 0.040, 0.040, T.WOOD_DARK, 6)
	_rod(m, Vector3(0, 0.24, 0.0), Vector3(0, 0.58, 0.30), 0.040, 0.040, T.WOOD_DARK, 6)
	m.blob(Vector3(0, 0.68, 0.20), Vector3(0.13, 0.065, 0.27), FUR, 0.08, 9, 5)
	m.blob(Vector3(0, 0.76, 0.44), Vector3(0.12, 0.10, 0.06), FUR.darkened(0.15), 0.08, 8, 5)
	for i in 3:
		m.leaf(Vector3(0.03 * (i - 1), 0.72, 0.48), Vector3(0.15 * (i - 1), 0.4, 1.0), 0.34, 0.035, T.STRAW)


## The bed of a siege engine: two beams, three planks and the axles.
static func _bed(m: WGPropMeshes, half: float, body: String) -> void:
	m.shadow(half + 0.45, 0.6)
	for side: float in [-1.0, 1.0]:
		_rod(m, Vector3(side * half, 0.34, -0.98), Vector3(side * half, 0.34, 0.98), 0.075, 0.075, T.WOOD, 7)
	for z: float in [-0.82, 0.0, 0.82]:
		_rod(m, Vector3(-half - 0.06, 0.36, z), Vector3(half + 0.06, 0.36, z), 0.055, 0.055, T.WOOD_DARK, 6)
	for w in wheels(body):
		if w.at.x > 0.0:
			_rod(m, Vector3(-w.at.x, 0.28, w.at.z), Vector3(w.at.x, 0.28, w.at.z), 0.05, 0.05, T.WOOD_DARK.darkened(0.15), 6)


static func _catapult(m: WGPropMeshes) -> void:
	_bed(m, 0.42, "catapult")
	for side: float in [-1.0, 1.0]:
		_rod(m, Vector3(side * 0.42, 0.32, -0.16), Vector3(side * 0.36, 1.26, -0.12), 0.070, 0.055, T.WOOD_DARK, 7)
		_rod(m, Vector3(side * 0.42, 0.34, -0.78), Vector3(side * 0.38, 1.02, -0.18), 0.042, 0.042, T.WOOD, 6)
		_rod(m, Vector3(side * 0.42, 0.34, 0.60), Vector3(side * 0.38, 0.92, -0.08), 0.042, 0.042, T.WOOD, 6)
		m.blob(Vector3(side * 0.47, 0.46, 0.10), Vector3(0.07, 0.14, 0.14), CORD, 0.1, 8, 5)
	# What the arm hits, with a hide around it.
	_rod(m, Vector3(-0.48, 1.18, -0.12), Vector3(0.48, 1.18, -0.12), 0.055, 0.055, T.WOOD, 7)
	m.blob(Vector3(0, 1.18, -0.10), Vector3(0.20, 0.10, 0.10), FUR, 0.1, 8, 5)
	# The twisted rope.
	_rod(m, Vector3(-0.44, 0.46, 0.10), Vector3(0.44, 0.46, 0.10), 0.095, 0.095, CORD.darkened(0.1), 7)
	for i in 6:
		_rod(m, Vector3(-0.38 + 0.13 * i, 0.46, 0.10), Vector3(-0.33 + 0.13 * i, 0.46, 0.10), 0.106, 0.106, CORD.darkened(0.25), 7)
	# A drum that pulls it down.
	_rod(m, Vector3(-0.54, 0.44, 0.72), Vector3(0.54, 0.44, 0.72), 0.07, 0.07, T.WOOD, 7)
	for side: float in [-1.0, 1.0]:
		_rod(m, Vector3(side * 0.54, 0.30, 0.60), Vector3(side * 0.54, 0.58, 0.84), 0.025, 0.025, T.WOOD_DARK, 5)


static func _bow(m: WGPropMeshes) -> void:
	var tilt := Basis(Vector3.RIGHT, 0.10)
	var spot := func(p: Vector3) -> Vector3: return BOW + tilt * p
	# The rail, and the bow in three bends on each side.
	_rod(m, spot.call(Vector3(0, -0.02, -0.18)), spot.call(Vector3(0, -0.02, 1.28)), 0.065, 0.055, T.WOOD, 6)
	_rod(m, spot.call(Vector3(0, -0.10, 0.10)), spot.call(Vector3(0, -0.12, 0.92)), 0.075, 0.06, T.WOOD_DARK, 6)
	for side: float in [-1.0, 1.0]:
		var bends := [Vector3(0, 0.04, -0.12), Vector3(side * 0.34, 0.05, -0.10), Vector3(side * 0.64, 0.05, 0.03), Vector3(side * REACH, 0.04, 0.22)]
		for i in 3:
			_rod(m, spot.call(bends[i]), spot.call(bends[i + 1]), 0.070 - 0.016 * i, 0.054 - 0.016 * i, T.BONE.darkened(0.04 * i), 6)
		m.blob(spot.call(Vector3(side * 0.17, 0.05, -0.11)), Vector3(0.06, 0.09, 0.09), CORD, 0.08, 7, 5)
		_rod(m, spot.call(Vector3(0, -0.04, 1.12)), spot.call(Vector3(side * 0.24, -0.02, 1.16)), 0.022, 0.022, T.WOOD_DARK, 5)


static func _ballista(m: WGPropMeshes) -> void:
	m.shadow(0.75, 0.6)
	for side: float in [-1.0, 1.0]:
		_rod(m, Vector3(side * 0.24, 0.32, -0.62), Vector3(side * 0.12, 0.20, 1.02), 0.060, 0.050, T.WOOD, 6)
		_rod(m, Vector3(side * 0.22, 0.32, -0.40), Vector3(0.02 * side, 0.84, -0.06), 0.045, 0.045, T.WOOD_DARK, 6)
		_rod(m, Vector3(side * 0.18, 0.28, 0.50), Vector3(0.02 * side, 0.84, 0.02), 0.045, 0.045, T.WOOD_DARK, 6)
	_rod(m, Vector3(-0.50, 0.32, 0.02), Vector3(0.50, 0.32, 0.02), 0.05, 0.05, T.WOOD_DARK.darkened(0.15), 6)
	for z: float in [-0.52, 0.86]:
		_rod(m, Vector3(-0.28, 0.30, z), Vector3(0.28, 0.30, z), 0.042, 0.042, T.WOOD_DARK, 6)
	_bow(m)


static func _mortar(m: WGPropMeshes) -> void:
	_bed(m, 0.46, "star_mortar")
	_box(m, Vector3(0, 0.41, 0.05), Vector3(0.44, 0.04, 0.78), T.WOOD_DARK)
	var way := Vector3(0, 0.80, -0.60)
	var foot := MUZZLE - way * 0.98
	# A barrel of stone, thicker at the foot, with rings of light in the joints.
	var rings := [[0.0, 0.34], [0.10, 0.42], [0.42, 0.40], [0.46, 0.35], [0.74, 0.33], [0.78, 0.40], [0.96, 0.43]]
	for i in rings.size() - 1:
		_rod(m, foot + way * rings[i][0], foot + way * rings[i + 1][0], rings[i][1], rings[i + 1][1], T.STONE_DARK if i % 2 else T.STONE, 11)
	for t: float in [0.44, 0.76]:
		_rod(m, foot + way * (t - 0.018), foot + way * (t + 0.018), 0.405, 0.405, GLOW, 11)
	_rod(m, foot + way * 0.955, foot + way * 0.97, 0.29, 0.29, T.HOLE, 11)
	for side: float in [-1.0, 1.0]:
		_rod(m, Vector3(side * 0.46, 0.38, -0.46), Vector3(side * 0.42, 0.98, -0.34), 0.070, 0.060, T.BONE, 7)
		_rod(m, Vector3(side * 0.46, 0.38, 0.36), Vector3(side * 0.42, 0.98, -0.34), 0.055, 0.050, T.BONE.darkened(0.08), 7)
		# Crystals that feed it.
		for i in 3:
			_crystal(m, Vector3(side * (0.26 + 0.05 * i), 0.44, 0.52 + 0.12 * i), Vector3(side * 0.25, 1.0, 0.25 * (i - 1)), 0.30 + 0.08 * (i % 2), 0.065)
		m.limb(Vector3(side * 0.28, 0.52, 0.55), Vector3(side * 0.24, 0.60, 0.20), 0.03, CORD, 5)


# --- Pieces --------------------------------------------------------------------------------

static func _piece(m: WGPropMeshes, id: String, at: Dictionary) -> void:
	var flank: Vector3 = at.flank
	var s: float = at.size
	var nose: Vector3 = at.nose
	match id:
		"hide_barding":
			for side: float in [-1.0, 1.0]:
				for i in 3:
					var z: float = flank.z + at.long * (i - 1) * 0.66
					m.blob(Vector3(side * (flank.x + 0.035 + 0.012 * (i % 2)), flank.y - at.high * 0.1, z), Vector3(0.045, at.high * 1.05, at.long * 0.42), FUR.darkened(0.10 * (i % 2)), 0.10, 9, 5)
				for i in 3:
					_spike(m, Vector3(side * (flank.x + 0.06), flank.y + at.high * 0.35, flank.z + at.long * (i - 1) * 0.6), Vector3(side * (flank.x + 0.19), flank.y + at.high * 0.55, flank.z + at.long * (i - 1) * 0.6), 0.035, T.BONE, 5)
		"float_skins":
			for side: float in [-1.0, 1.0]:
				for i in 3:
					var spot := Vector3(side * (flank.x + 0.09), flank.y - at.high * 0.35, flank.z + at.long * (i - 1) * 0.72)
					m.blob(spot, Vector3(0.10, at.high * 0.62, at.long * 0.36), Color("#7f97a8").lightened(0.10 * (i % 2)), 0.06, 9, 6)
					m.blob(spot + Vector3(0, at.high * 0.62, 0), Vector3.ONE * 0.030, CORD, 0.0, 6, 4)
		"snow_runners":
			for side: float in [-1.0, 1.0]:
				var x: float = side * (flank.x + 0.02)
				var low: float = at.low + 0.03
				_rod(m, Vector3(x, low, flank.z + at.long * 1.5), Vector3(x, low, flank.z - at.long * 1.3), 0.032, 0.032, T.BONE, 6)
				_rod(m, Vector3(x, low, flank.z - at.long * 1.3), Vector3(x, low + 0.22 * s, flank.z - at.long * 1.3 - 0.24 * s), 0.032, 0.020, T.BONE, 6)
				for z: float in [-0.7, 0.7]:
					_rod(m, Vector3(x, low, flank.z + at.long * z), Vector3(x * 0.92, flank.y, flank.z + at.long * z * 0.8), 0.022, 0.022, Color("#a9cfe0"), 5)
		"ram_horns":
			for side: float in [-1.0, 1.0]:
				# Curled outwards and then forward.
				var last: Vector3 = nose + Vector3(side * at.wide * 0.55, 0, 0.04)
				for i in 6:
					var a := 0.5 + i * 0.62
					var next: Vector3 = nose + Vector3(side * (at.wide * 0.55 + 0.10 * s + 0.028 * i * s), (0.17 * sin(a) - 0.03) * s, (0.16 * cos(a) - 0.06 - 0.035 * i) * s)
					_rod(m, last, next, (0.070 - 0.010 * i) * s, (0.060 - 0.010 * i) * s, Color("#cfc3a6").darkened(0.07 * (i % 2)), 6)
					last = next
		"spore_lamp":
			var top := nose + Vector3(0, 0.30, -0.12) * s
			_rod(m, nose, top, 0.022, 0.018, T.WOOD_DARK, 5)
			m.blob(top + Vector3(0, -0.10, -0.05) * s, Vector3(0.095, 0.11, 0.095) * s, Color(0.78, 0.42, 0.86, 0.5), 0.05, 9, 6)
			for i in 4:
				var way := WGTownMeshes._way(i, 4, 0.5) * 0.10 * s
				m.limb(top + Vector3(0, 0.01, -0.05) * s + way * 0.3, top + Vector3(0, -0.21, -0.05) * s + way, 0.014, T.BONE, 4)
		"dust_screen":
			var w: float = at.wide * 0.9 + 0.12 * s
			for side: float in [-1.0, 1.0]:
				_rod(m, nose + Vector3(side * w * 0.8, -0.05, 0.06), nose + Vector3(side * w, 0.36 * s, 0.14 * s), 0.022, 0.018, T.WOOD_DARK, 5)
			for i in 4:
				var a := lerpf(-1.0, 1.0, i / 4.0)
				var b := lerpf(-1.0, 1.0, (i + 1) / 4.0)
				var bow := func(x: float) -> float: return -0.07 * (1.0 - x * x) * s
				m.quad(nose + Vector3(a * w * 0.85, 0.02, 0.07 + bow.call(a)), nose + Vector3(b * w * 0.85, 0.02, 0.07 + bow.call(b)), nose + Vector3(b * w, 0.33 * s, 0.13 * s + bow.call(b)), nose + Vector3(a * w, 0.33 * s, 0.13 * s + bow.call(a)), Color("#d9b56a").darkened(0.08 * (i % 2)), Vector3(0, 0.3, -1).normalized())
		"bogarite_drive":
			if at.has("drive"):
				var d: Vector3 = at.drive
				for i in 5:
					var way := WGTownMeshes._way(i, 5)
					_crystal(m, d + way * 0.05 * s - Vector3(0, 0.12, 0) * s, way * 0.5 + Vector3.UP, (0.36 if i % 2 else 0.27) * s, 0.06 * s)
				# The cage of bone around it.
				for i in 4:
					var way := WGTownMeshes._way(i, 4, 0.5) * Vector3(1, 1, 1)
					_rod(m, d + way * 0.10 * s - Vector3(0, 0.16, 0) * s, d + way * 0.22 * s, 0.022, 0.020, T.BONE, 5)
					_rod(m, d + way * 0.22 * s, d + way * 0.08 * s + Vector3(0, 0.26, 0) * s, 0.020, 0.012, T.BONE, 5)
		"gas_drive":
			if at.has("drive"):
				var d: Vector3 = at.drive
				_rod(m, d - Vector3(0.20, 0, 0) * s, d + Vector3(0.20, 0, 0) * s, 0.17 * s, 0.17 * s, CLAY, 10)
				for x: float in [-0.14, 0.0, 0.14]:
					_rod(m, d + Vector3(x - 0.02, 0, 0) * s, d + Vector3(x + 0.02, 0, 0) * s, 0.182 * s, 0.182 * s, CORD.darkened(0.15), 10)
				for side: float in [-1.0, 1.0]:
					var bend := d + Vector3(side * 0.17, 0.02, 0.24) * s
					_rod(m, d + Vector3(side * 0.12, 0.04, 0.10) * s, bend, 0.05 * s, 0.05 * s, CLAY.darkened(0.2), 7)
					_rod(m, bend, bend + Vector3(side * 0.05, 0.26, 0.10) * s, 0.05 * s, 0.075 * s, CLAY.darkened(0.12), 7)
					m.blob(bend + Vector3(side * 0.05, 0.27, 0.10) * s, Vector3.ONE * 0.055 * s, FIRE, 0.1, 6, 4)
		"hide_screen":
			var w: float = at.wide + 0.14
			for side: float in [-1.0, 1.0]:
				_rod(m, nose + Vector3(side * w, -0.24, -0.02), nose + Vector3(side * w, 0.62, 0.06), 0.045, 0.040, T.WOOD_DARK, 6)
			for i in 4:
				var x := lerpf(-w, w, (i + 0.5) / 4.0)
				m.blob(nose + Vector3(x, 0.17, 0.02), Vector3(w * 0.30, 0.38 + 0.03 * (i % 2), 0.045), FUR.lightened(0.08 * (i % 2)), 0.10, 9, 6)
			_rod(m, nose + Vector3(-w, 0.50, 0.05), nose + Vector3(w, 0.50, 0.05), 0.035, 0.035, T.WOOD, 6)
		"anchor_spades":
			for side: float in [-1.0, 1.0]:
				var from: Vector3 = at.end + Vector3(side * at.wide * 0.6, 0.02, -0.06)
				var foot := Vector3(from.x + side * 0.10, 0.06, from.z + 0.34)
				_rod(m, from, foot, 0.040, 0.040, T.WOOD_DARK, 6)
				m.blob(foot, Vector3(0.12, 0.13, 0.04), Color("#7f97a8"), 0.1, 8, 5)
		"ice_shot":
			for i in 5:
				var foot: Vector3 = at.pile + Vector3(0.10 * (i % 2) - 0.05, -0.04, 0.13 * (i - 2))
				_crystal(m, foot, Vector3(0.3 * ((i % 3) - 1), 1.0, 0.1), 0.24 + 0.05 * (i % 2), 0.06, Color("#c4e8f6"))
		"spore_jars":
			for i in 4:
				var foot: Vector3 = at.pile + Vector3(0.10 * (i % 2) - 0.05, 0.0, 0.17 * (i - 1.5))
				m.blob(foot, Vector3(0.09, 0.11, 0.09), CLAY, 0.05, 8, 6)
				m.blob(foot + Vector3(0, 0.10, 0), Vector3(0.05, 0.035, 0.05), Color(0.78, 0.42, 0.86, 0.5), 0.1, 6, 4)
		"fire_pots":
			for i in 4:
				var foot: Vector3 = at.pile + Vector3(0.10 * (i % 2) - 0.05, 0.0, 0.17 * (i - 1.5))
				m.blob(foot, Vector3(0.09, 0.10, 0.09), T.HOLE.lightened(0.15), 0.05, 8, 6)
				_spike(m, foot + Vector3(0, 0.07, 0), foot + Vector3(0.02, 0.22, 0), 0.045, FIRE, 5)


# --- Simple bodies -------------------------------------------------------------------------

## A round beam with flat ends.
static func _rod(m: WGPropMeshes, from: Vector3, to: Vector3, low: float, high: float, color: Color, sides := 6) -> void:
	var along := (to - from).normalized()
	var side := along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.UP).normalized()
	var other := along.cross(side)
	var end := color.darkened(0.12)
	end.a = color.a
	for i in sides:
		var a := side * cos(TAU * i / sides) + other * sin(TAU * i / sides)
		var b := side * cos(TAU * (i + 1) / sides) + other * sin(TAU * (i + 1) / sides)
		m.triangle(from + a * low, to + a * high, to + b * high, a, a, b, color)
		m.triangle(from + a * low, to + b * high, from + b * low, a, b, b, color)
		m.triangle(to + a * high, to, to + b * high, along, along, along, end)
		m.triangle(from + a * low, from + b * low, from, -along, -along, -along, end)


static func _spike(m: WGPropMeshes, from: Vector3, to: Vector3, r: float, color: Color, sides := 5) -> void:
	_rod(m, from, to, r, r * 0.04, color, sides)


## Six sides and a point.
static func _crystal(m: WGPropMeshes, foot: Vector3, way: Vector3, long: float, r: float, color := GLOW) -> void:
	way = way.normalized()
	var glows := Color(color, 0.5)
	_rod(m, foot, foot + way * long * 0.68, r * 0.8, r, glows, 6)
	_spike(m, foot + way * long * 0.68, foot + way * long, r, Color(color.lightened(0.15), 0.5), 6)


static func _box(m: WGPropMeshes, middle: Vector3, half: Vector3, color: Color) -> void:
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = half[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = half[(axis + 2) % 3]
			var at := middle + n * half
			m.quad(at - u - v, at + u - v, at + u + v, at - u + v, color.darkened(0.06 * axis), n)
