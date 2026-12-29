@tool
class_name WGBattleMeshes
extends RefCounted
## What the gangs of a battle wear and carry, in the measure of a villager from WGTownMeshes, and the banner of
## an army. A goblin looks along -Z and its right hand is on the side of +X.

const LEAF := Color("#5f8a35")
const LEAF_DARK := Color("#3f6428")
const SHELL := Color("#7d6b3c")
const SHELL_DARK := Color("#57492a")
const RED := Color("#c23a26")
const HAND := Vector3(0.27, 0.30, -0.16)


## Without people it is made for goblins.
static func gear(kind: String, people := WGPeople.new()) -> Array:
	var m := WGPropMeshes.new()
	var h := WGTownMeshes._head()
	match kind:
		"clubs", "": return WGTownMeshes.club(people)
		"slings": _sling(m, h, people)
		"shields": _shell(m, h, people)
		"sneaks": _leaves(m, h, people)
		"ragers": _rage(m, h, people)
		"drums": _drum(m, h, people)
		"mob": _kitchen(m, h, people)
		"sledges": return _loaded_sledge(people)
		"chief": _hat(m, h, people)
		"spy": _blanket(m, h, people)
		_: return WGTownMeshes.club(people)
	return people.arrays(m)


static func _on(h: Dictionary, side: float, up: float, face: float) -> Vector3:
	return h.at + (h.side * side + h.up * up + h.face * face) * h.r


## A strap with a stone in it, a full bag and a feather that is meant to help.
static func _sling(m: WGPropMeshes, h: Dictionary, people: WGPeople) -> void:
	var top := HAND + Vector3(0.05, 0.42, 0.10)
	m.limb(HAND, top, 0.022, WGTownMeshes.HIDE, 5)
	m.limb(HAND + Vector3(0.03, 0.02, 0.02), top + Vector3(0.08, -0.05, 0.02), 0.020, WGTownMeshes.HIDE_DARK, 5)
	m.blob(top + Vector3(0.05, 0.02, 0.01), Vector3(0.075, 0.068, 0.07), WGTownMeshes.STONE, 0.3, 7, 4)
	people.fit(m, 0, "hand")
	var mark := m.points.size()
	m.blob(Vector3(-0.27, 0.24, 0.02), Vector3(0.10, 0.13, 0.12), WGTownMeshes.HIDE, 0.12, 8, 5)
	for i in 3:
		m.blob(Vector3(-0.27 + 0.05 * (i - 1), 0.37, 0.02 + 0.04 * (i % 2)), Vector3.ONE * 0.048, WGTownMeshes.STONE_DARK, 0.3, 6, 4)
	people.fit(m, mark, "flank")
	mark = m.points.size()
	var root := _on(h, 0.75, 0.75, -0.4)
	m.leaf(root, Vector3(0.35, 1.0, 0.35), 0.38, 0.05, WGTownMeshes.BONE)
	m.leaf(root, Vector3(0.7, 0.9, 0.2), 0.28, 0.045, RED)
	people.fit(m, mark, "head")


## A turtle shell for a shield, and a small one for the head.
static func _shell(m: WGPropMeshes, h: Dictionary, people: WGPeople) -> void:
	var middle := Vector3(-0.17, 0.33, -0.36)
	m.blob(middle, Vector3(0.29, 0.31, 0.10), SHELL, 0.03, 12, 7)
	m.blob(middle + Vector3(0, 0, 0.02), Vector3(0.325, 0.345, 0.05), SHELL_DARK, 0.03, 12, 5)
	m.blob(middle + Vector3(0, 0, -0.075), Vector3(0.10, 0.11, 0.055), SHELL.lightened(0.16), 0.05, 6, 4)
	for i in 6:
		var way := WGTownMeshes._way(i, 6, 0.5)
		m.blob(middle + Vector3(way.x * 0.18, way.z * 0.19, -0.055), Vector3(0.068, 0.072, 0.05), SHELL.lightened(0.07 + 0.05 * (i % 2)), 0.08, 6, 4)
	people.fit(m, 0, "front")
	var mark := m.points.size()
	m.blob(_on(h, 0, 0.72, -0.12), Vector3(1.12, 0.62, 1.12) * h.r, SHELL, 0.03, 10, 6)
	m.blob(_on(h, 0, 0.58, -0.12), Vector3(1.24, 0.22, 1.24) * h.r, SHELL_DARK, 0.03, 10, 4)
	for i in 5:
		var way := WGTownMeshes._way(i, 5)
		m.blob(_on(h, way.x * 0.6, 1.16, way.z * 0.6 - 0.12), Vector3.ONE * h.r * 0.24, SHELL.lightened(0.14), 0.1, 6, 4)
	people.fit(m, mark, "head")
	mark = m.points.size()
	m.limb(HAND, HAND + Vector3(0.05, 0.34, 0.05), 0.045, WGTownMeshes.WOOD, 6)
	m.blob(HAND + Vector3(0.06, 0.37, 0.05), Vector3.ONE * 0.075, WGTownMeshes.WOOD_DARK, 0.15, 7, 5)
	people.fit(m, mark, "hand")


## A coat and hood made of leaves. A sharp bone.
static func _leaves(m: WGPropMeshes, h: Dictionary, people: WGPeople) -> void:
	m.blob(_on(h, 0, 0.50, -0.30), Vector3(1.22, 0.95, 1.16) * h.r, LEAF_DARK, 0.12, 9, 6)
	for i in 11:
		var way := WGTownMeshes._way(i, 11)
		var from := _on(h, way.x * 0.95, 0.75, way.z * 0.95 - 0.25)
		m.leaf(from, (h.side * way.x + h.face * way.z * 0.8 + Vector3(0, -0.25, 0)), 0.22, 0.055, LEAF if i % 2 else LEAF.lightened(0.12))
	m.leaf(_on(h, 0.1, 1.3, -0.3), Vector3(0.1, 1.0, 0.25), 0.24, 0.05, LEAF.lightened(0.15))
	people.fit(m, 0, "head")
	var mark := m.points.size()
	for i in 12:
		var way := WGTownMeshes._way(i, 12, 0.3)
		m.leaf(way * 0.15 + Vector3(0, 0.50, 0.02), way + Vector3(0, -0.75, 0), 0.30, 0.07, LEAF if i % 2 else LEAF_DARK.lightened(0.06))
	people.fit(m, mark, "trunk")
	mark = m.points.size()
	m.limb(HAND, HAND + Vector3(0.0, 0.10, -0.05), 0.035, WGTownMeshes.HIDE_DARK, 5)
	m.cone(HAND + Vector3(0.0, 0.09, -0.05), 0.045, 0.0, 0.30, WGTownMeshes.BONE, 5)
	people.fit(m, mark, "hand")


## A blanket over the head, somebody else's moustache and a sack that is still empty.
static func _blanket(m: WGPropMeshes, h: Dictionary, people: WGPeople) -> void:
	var dusk := Color("#5d5872")
	m.blob(_on(h, 0, 0.42, -0.34), Vector3(1.30, 1.06, 1.18) * h.r, dusk, 0.07, 11, 7)
	people.fit(m, 0, "head")
	var mark := m.points.size()
	m.cone(Vector3(0, 0.10, 0.05), 0.31, 0.17, 0.42, dusk.darkened(0.12), 11, 0.05)
	for i in 9:
		var way := WGTownMeshes._way(i, 9, 0.2)
		m.blob(Vector3(way.x * 0.30, 0.11, 0.05 + way.z * 0.30), Vector3(0.075, 0.05, 0.075), dusk.darkened(0.2 if i % 2 else 0.05), 0.15, 6, 4)
	people.fit(m, mark, "cloak")
	mark = m.points.size()
	# The tip of the hood gave up a while ago.
	m.limb(_on(h, 0.1, 1.25, -0.5), _on(h, 0.55, 1.35, -1.15), 0.055, dusk, 7)
	m.blob(_on(h, 0.62, 1.22, -1.3), Vector3.ONE * 0.05, dusk.lightened(0.12), 0.1, 6, 4)
	m.quad(_on(h, -0.75, 0.95, 0.42), _on(h, -0.35, 1.12, 0.40), _on(h, -0.30, 0.82, 0.62), _on(h, -0.72, 0.66, 0.60), Color("#a27044"), h.face)
	for side: float in [-1.0, 1.0]:
		var from := _on(h, side * 0.10, -0.42, 1.02)
		m.limb(from, _on(h, side * 0.62, -0.46, 0.92), 0.030, WGTownMeshes.HOLE, 6)
		m.limb(_on(h, side * 0.62, -0.46, 0.92), _on(h, side * 0.86, -0.18, 0.78), 0.020, WGTownMeshes.HOLE, 5)
	people.fit(m, mark, "head")
	mark = m.points.size()
	m.blob(Vector3(-0.25, 0.26, 0.10), Vector3(0.13, 0.17, 0.14), WGTownMeshes.HIDE, 0.12, 9, 6)
	m.limb(Vector3(-0.25, 0.40, 0.10), Vector3(-0.20, 0.50, 0.03), 0.035, WGTownMeshes.HIDE_DARK, 6)
	people.fit(m, mark, "flank")


## Two bones, war paint and hair that has given up.
static func _rage(m: WGPropMeshes, h: Dictionary, people: WGPeople) -> void:
	for side: float in [-1.0, 1.0]:
		var mark := m.points.size()
		var from := Vector3(HAND.x * side, HAND.y, HAND.z)
		var to := from + Vector3(0.10 * side, 0.46, 0.02)
		m.limb(from - Vector3(0, 0.08, 0), to, 0.042, WGTownMeshes.BONE, 6)
		for x: float in [-0.045, 0.045]:
			m.blob(to + Vector3(x, 0.02, 0), Vector3.ONE * 0.062, WGTownMeshes.BONE.lightened(0.04), 0.05, 7, 5)
		people.fit(m, mark, "hand" if side > 0.0 else "left_hand")
		mark = m.points.size()
		m.limb(_on(h, side * 0.92, 0.12, 0.45), _on(h, side * 0.60, -0.30, 0.86), 0.022, RED, 4)
		people.fit(m, mark, "head")
	var hair := m.points.size()
	for i in 6:
		var a := lerpf(0.75, -0.95, i / 5.0)
		var root := _on(h, 0, 0.85 - absf(a) * 0.25, a)
		m.cone(root, 0.055, 0.0, 0.24 + 0.05 * (i % 2), RED if i % 2 else RED.lightened(0.14), 5, 0.2)
	people.fit(m, hair, "head")
	if people.spec.is_empty():
		m.limb(Vector3(-0.12, 0.47, -0.17), Vector3(0.10, 0.27, -0.24), 0.025, RED, 4)


## A drum as large as the drummer.
static func _drum(m: WGPropMeshes, h: Dictionary, people: WGPeople) -> void:
	var foot := Vector3(0, 0.16, -0.41)
	m.cone(foot, 0.17, 0.215, 0.27, WGTownMeshes.WOOD, 11, 0.02)
	m.cone(foot + Vector3(0, 0.255, 0), 0.232, 0.225, 0.035, WGTownMeshes.HIDE_DARK, 11)
	m.cone(foot + Vector3(0, 0.285, 0), 0.205, 0.195, 0.012, WGTownMeshes.BONE, 11)
	for i in 9:
		var a := WGTownMeshes._way(i, 9)
		var b := WGTownMeshes._way(i, 9, 0.5)
		m.limb(foot + a * 0.225 + Vector3(0, 0.25, 0), foot + b * 0.19 + Vector3(0, 0.04, 0), 0.013, WGTownMeshes.STRAW, 4)
	m.limb(foot + Vector3(-0.17, 0.24, 0.10), Vector3(-0.13, 0.52, 0.02), 0.028, WGTownMeshes.HIDE, 5)
	m.limb(foot + Vector3(0.17, 0.24, 0.10), Vector3(0.13, 0.52, 0.02), 0.028, WGTownMeshes.HIDE, 5)
	people.fit(m, 0, "drum")
	for side: float in [-1.0, 1.0]:
		var mark := m.points.size()
		var from := Vector3(HAND.x * side, 0.42, -0.22)
		var to := Vector3(0.10 * side, 0.56 + 0.05 * side, -0.42)
		m.limb(from, to, 0.020, WGTownMeshes.WOOD_DARK, 5)
		m.blob(to, Vector3.ONE * 0.045, WGTownMeshes.BONE, 0.0, 6, 4)
		people.fit(m, mark, "drum")
		mark = m.points.size()
		m.blob(_on(h, side * 1.12, 0.25, 0), Vector3(0.05, 0.09, 0.09), WGTownMeshes.HIDE_DARK, 0.05, 7, 5)
		people.fit(m, mark, "head")


## Whatever hung in the kitchen.
static func _kitchen(m: WGPropMeshes, h: Dictionary, people: WGPeople) -> void:
	var pan := HAND + Vector3(0.08, 0.42, 0.0)
	m.limb(HAND, pan - Vector3(0.02, 0.12, 0), 0.028, WGTownMeshes.WOOD_DARK, 5)
	m.blob(pan, Vector3(0.15, 0.15, 0.028), Color("#4d5560"), 0.0, 11, 4)
	people.fit(m, 0, "hand")
	var mark := m.points.size()
	m.cone(_on(h, 0, 0.50, -0.1), h.r * 1.14, h.r * 0.98, h.r * 0.95, Color("#8a5a3a"), 10, 0.02)
	m.cone(_on(h, 0, 0.46, -0.1), h.r * 1.24, h.r * 1.22, 0.03, Color("#6e472a"), 10)
	for side: float in [-1.0, 1.0]:
		m.blob(_on(h, side * 1.2, 0.95, -0.1), Vector3(0.04, 0.03, 0.05), Color("#6e472a"), 0.0, 6, 4)
	people.fit(m, mark, "head")


static func _loaded_sledge(people: WGPeople) -> Array:
	var m := WGPropMeshes.new()
	for i in 5:
		var at := Vector3(0, 0.22 + 0.10 * (i / 3), 0.80 + 0.19 * (i % 3) + 0.09 * (i / 3))
		m.blob(at + Vector3(0.10 * (1 if i % 2 else -1), 0, 0), Vector3(0.17, 0.13, 0.12), WGTownMeshes.HIDE if i % 2 else WGTownMeshes.STRAW, 0.14, 8, 5)
	m.limb(Vector3(-0.34, 0.24, 0.92), Vector3(0.34, 0.30, 1.05), 0.022, WGTownMeshes.STRAW.darkened(0.2), 4)
	people.fit(m, 0, "behind")
	return WGTownMeshes._join(WGTownMeshes.sledge(people), m)


## The hat. A tall one, with a skull that used to have an opinion, and every feather there was.
static func _hat(m: WGPropMeshes, h: Dictionary, people: WGPeople) -> void:
	m.cone(_on(h, 0, 0.42, -0.08), h.r * 1.55, h.r * 1.45, 0.045, WGTownMeshes.HIDE_DARK, 12, 0.05)
	m.cone(_on(h, 0, 0.62, -0.08), h.r * 1.08, h.r * 0.74, 0.27, WGTownMeshes.HIDE, 10, 0.05)
	WGTownMeshes._skull(m, _on(h, 0, 1.25, 0.86), 0.085)
	for i in 7:
		var a := (i - 3) / 3.0
		var root := _on(h, a * 0.75, 1.55, -0.45)
		m.leaf(root, Vector3(a * 0.75, 1.0, 0.18), 0.50 - 0.07 * absf(a), 0.06, [RED, WGTownMeshes.BONE, Color("#d99a2b")][i % 3])
	people.fit(m, 0, "head")
	var mark := m.points.size()
	# A staff to point at things with.
	m.limb(HAND + Vector3(0.05, -0.28, 0), HAND + Vector3(0.09, 0.66, 0.02), 0.028, WGTownMeshes.WOOD_DARK, 6)
	WGTownMeshes._skull(m, HAND + Vector3(0.09, 0.72, 0.0), 0.075)
	for side: float in [-1.0, 1.0]:
		m.limb(HAND + Vector3(0.09, 0.64, 0.0), HAND + Vector3(0.09 + side * 0.10, 0.48, 0.02), 0.018, WGTownMeshes.STRAW, 4)
	people.fit(m, mark, "hand")


## The banner of an army, one unit tall. Its cloth is white, for the nation's color.
static func banner_pole() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(0.05, 0.5)
	m.limb(Vector3.ZERO, Vector3(0, 1.0, 0), 0.022, WGTownMeshes.WOOD_DARK, 6)
	m.limb(Vector3(-0.20, 0.93, 0), Vector3(0.20, 0.93, 0), 0.016, WGTownMeshes.WOOD, 5)
	WGTownMeshes._skull(m, Vector3(0, 1.03, 0), 0.055)
	return m.mesh()


static func banner_cloth() -> ArrayMesh:
	var m := WGPropMeshes.new()
	for side: float in [0.018, -0.018]:
		var out := Vector3(0, 0, signf(side))
		var a := Vector3(-0.18, 0.92, side)
		var b := Vector3(0.18, 0.92, side)
		m.quad(a, b, b - Vector3(0.01, 0.40, 0), a - Vector3(-0.01, 0.40, 0), Color.WHITE, out)
		m.triangle(a - Vector3(-0.01, 0.40, 0), Vector3(-0.02, 0.52, side), Vector3(-0.09, 0.40, side), out, out, out, Color("#dedede"))
		m.triangle(Vector3(0.02, 0.52, side), b - Vector3(0.01, 0.40, 0), Vector3(0.10, 0.38, side), out, out, out, Color("#dedede"))
		m.quad(Vector3(-0.16, 0.86, side * 1.3), Vector3(0.16, 0.86, side * 1.3), Vector3(0.16, 0.83, side * 1.3), Vector3(-0.16, 0.83, side * 1.3), Color("#b9b0a0"), out)
	return m.mesh()


## The turn that shows a banner to the viewer instead of its edge.
static func facing(camera: Camera3D) -> float:
	var back := camera.global_basis.z
	return atan2(-back.x, back.z)


## A flag as cloth, with its own colors and a wider bar to hang from. Same height as the banner.
static func flag_cloth(picture: Image) -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.limb(Vector3(-0.35, 0.93, 0), Vector3(0.35, 0.93, 0), 0.018, WGTownMeshes.WOOD, 5)
	var n := picture.get_size()
	var px := 0.66 / n.x
	# Lit from above on both sides, or its colors would drown in their own shadow.
	var out := Vector3.UP
	for side: float in [0.018, -0.018]:
		for y in n.y:
			var from := 0
			for x in range(1, n.x + 1):
				var c := picture.get_pixel(from, y)
				if x < n.x and picture.get_pixel(x, y) == c:
					continue
				var a := Vector3(-0.33 + from * px, 0.925 - y * px, side)
				var b := Vector3(-0.33 + x * px, a.y, side)
				var down := Vector3(0, px, 0)
				m.quad(a, b, b - down, a - down, c, out)
				from = x
	return m.mesh()


## A ball of smoke, mud or feathers for cards at work. White, for the color of the card.
static func puff() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.blob(Vector3(0, 0.5, 0), Vector3(0.62, 0.50, 0.62), Color.WHITE, 0.25, 8, 5)
	m.blob(Vector3(0.42, 0.36, 0.1), Vector3(0.40, 0.34, 0.38), Color("#e6e6e6"), 0.25, 7, 4)
	m.blob(Vector3(-0.38, 0.32, -0.16), Vector3(0.36, 0.30, 0.36), Color("#dcdcdc"), 0.25, 7, 4)
	return m.mesh()
