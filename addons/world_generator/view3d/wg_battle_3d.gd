@tool
class_name WGBattle3D
extends Node3D
## Draws a battle in a WGView3D whose land is the field of that battle: every fighter and beast, stones in the
## air, those who fell, the trees and buildings around, and what cards do. Call refresh() every frame.

const GOBLIN := 13.0
## How high an airship is over a battle, in metres.
const AIR := 46.0
const CLOSE := 330.0
## Colors of the puffs, by what a card does.
const PUFFS := {"hide": "#b9b2a4", "slow": "#6f4a2c", "hurt": "#e7dcc0", "haste": "#e6a532", "nerve": "#d98a3a", "forget": "#a45fe0", "blind": "#d9b56a", "heal": "#b9d060", "refill": "#969d92"}

var terrain: WGTerrain3D
var battle: WGBattle
## One for each side.
var colors: Array[Color] = [Color.WHITE, Color.GRAY]
## The flag of each side as cloth, or null for a plain banner.
var flags: Array[Mesh] = [null, null]
## Whose eyes these are: hidden gangs of the other side are not drawn. -1 sees everything.
var side := 0
var clock := 0.0
## What both sides look like.
var peoples: Array[WGPeople] = []

var _look := ShaderMaterial.new()
var _skin := ShaderMaterial.new()
var _many := {}
var _beasts := {}
## Whether each side fights with a weapon of its own instead of clubs. See WGMakes.
var _armed: Array[bool] = [false, false]
var _tables: WGTables


func _init() -> void:
	_look.shader = preload("res://addons/world_generator/view3d/prop.gdshader")
	_skin.shader = preload("res://addons/world_generator/view3d/creature.gdshader")
	for kind in WGScenery.KINDS:
		_add("plant_" + kind, WGPropMeshes.scenery(kind), _look)
	_add("stone", WGTownMeshes.pebble(), _look)
	_add("puff", WGBattleMeshes.puff(), _look)
	for ship: String in WGTowns3D.SHIPS:
		_add("ship_" + ship, WGShipMeshes.hull(ship), _look)
		_add("shipcloth_" + ship, WGShipMeshes.cloth(ship), _look)
	_add("pole", WGBattleMeshes.banner_pole(), _look)
	_add("cloth", WGBattleMeshes.banner_cloth(), _look)
	for i in 2:
		_add("flag_%d" % i, null, _look)


func _add(key: String, mesh: Mesh, material: Material) -> void:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.use_custom_data = true
	m.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	add_child(node)
	_many[key] = m


## The slow part of what open() needs: the bodies of beasts. Safe in a thread.
static func sculpt(from: WGBattle, tables: WGTables) -> Dictionary:
	var out := {}
	for g in from.groups:
		var animal: Dictionary = from.kinds[g.kind].get("animal", {})
		if animal.is_empty():
			continue
		var id: String = animal[from.field.home]
		if not out.has(id):
			var spec := WGCreatures.new(null, tables).make(id, [], from.field.home)
			out[id] = {"made": WGCreatureMesh.arrays(spec, 32), "size": spec.size}
	return out


## Shows a battle. between are the people of both sides, see WGTowns3D.people().
func open(with: WGBattle, between: Array[WGPeople], beasts: Dictionary) -> void:
	battle = with
	peoples = between
	for i in 2:
		for key: String in peoples[i].meshes:
			if not _many.has("%s@%d" % [key, i]):
				_add("%s@%d" % [key, i], null, _skin)
			_many["%s@%d" % [key, i]].mesh = peoples[i].meshes[key]
		var arms: Dictionary = battle.sides[i].get("arms", {})
		_armed[i] = arms.get("base", "") != ""
		if _armed[i]:
			if not _many.has("arms@%d" % i):
				_add("arms@%d" % i, null, _skin)
			_many["arms@%d" % i].mesh = WGCreatureMesh.mesh_of(WGTownMeshes.club(peoples[i], arms))
	for id: String in beasts:
		if not _beasts.has(id):
			_add("beast_" + id, WGCreatureMesh.mesh_of(beasts[id].made), _skin)
			_beasts[id] = beasts[id].size
	var rows := {}
	for kind in WGScenery.KINDS:
		rows["plant_" + kind] = PackedFloat32Array()
	for p in battle.field.plants:
		var s: float = p.tall
		rows["plant_" + p.kind].append_array([s, 0.0, 0.0, p.at.x, 0.0, s, 0.0, 0.0, 0.0, 0.0, s, p.at.y, p.tint.r, p.tint.g, p.tint.b, 1.0,
			-700.0 if p.kind == "tuft" else 1.0, 1.0, p.turn, 0.0])
	for b in battle.field.buildings:
		var key := _house_key(b)
		if not _many.has(key):
			_add(key, (WGMakeMeshes.home(b.base) if b.get("base", "") in ["hide_tent", "mud_den"] else WGCityMeshes.hut(b.habit, b.age)) if b.kind == "hut" else WGTownMeshes.building(b.kind, b.age), _look)
	for key: String in _many:
		if key.begins_with("house_"):
			rows[key] = PackedFloat32Array()
	for b in battle.field.buildings:
		_put(rows[_house_key(b)], b.at, 0.0, 1.0, b.turn)
	for key: String in rows:
		_fill(key, rows[key])


func _house_key(b: Dictionary) -> String:
	return "house_%s_%d_%s" % [b.kind, b.age, b.habit + b.get("base", "") if b.kind == "hut" else ""]


func refresh(sketch: bool, delta: float) -> void:
	if battle == null or terrain.relief == null:
		return
	clock += delta
	for m in [_look, _skin]:
		for key in ["shape_map", "light_map", "world_size", "cells", "eye", "height_scale", "haze", "show_water", "submerged", "murk"]:
			m.set_shader_parameter(key, terrain.shared(key))
	_skin.set_shader_parameter("sketch", sketch)
	_skin.set_shader_parameter("clock", clock)
	var rows := {}
	for key: String in _many:
		if not key.begins_with("plant_") and not key.begins_with("house_"):
			rows[key] = PackedFloat32Array()
	var eye := terrain.camera.position
	for f in battle.fallen:
		_put_fallen(rows, f, eye)
	for g in battle.groups:
		if g.out == "" and shows(g):
			_put_gang(rows, g, eye)
	for s in battle.stones:
		var t: float = s.at + battle._left / s.long
		var at: Vector2 = s.from.lerp(s.to, minf(t, 1.0))
		if s.get("blast", 0.0) > 0.0:
			# What a warship throws is larger, and out of the air it only falls.
			var drops: bool = battle.groups[s.by].flies
			var high: float = AIR * (1.0 - t * t) if drops else 14.0 + sin(clampf(t, 0.0, 1.0) * PI) * 30.0 * s.long
			_put(rows.stone, at, high, 4.6, clock * 7.0, Color(0.95, 0.55, 1.3))
			continue
		_put(rows.stone, at, 8.0 + sin(clampf(t, 0.0, 1.0) * PI) * 26.0 * s.long - 3.0 * t, 2.1, clock * 9.0, Color(0.72, 0.76, 0.74))
	for b in battle.bursts:
		_put_burst(rows.puff, b)
	for e in battle.effects:
		_put_effect(rows.puff, e)
	var turn := WGBattleMeshes.facing(terrain.camera)
	for i in 2:
		_put(rows.pole, battle.field.starts[i], 0.0, 40.0, turn)
		_many["flag_%d" % i].mesh = flags[i]
		_put(rows["flag_%d" % i] if flags[i] else rows.cloth, battle.field.starts[i], 0.0, 40.0, turn + 0.15 * sin(clock * 2.0 + i), Color.WHITE if flags[i] else colors[i])
	for key: String in rows:
		_fill(key, rows[key])


## Whether the player can see a gang.
func shows(g: Dictionary) -> bool:
	return side < 0 or g.side == side or not g.hidden or battle.sees(side, g)


func ground(at: Vector2) -> Vector3:
	return Vector3(at.x, terrain.surface_height(at, true), at.y)


## The height of somebody in a gang.
func tall(g: Dictionary) -> float:
	var k: Dictionary = battle.kinds[g.kind]
	if k.has("ship"):
		return GOBLIN * float(k.larger) * 0.5 + (AIR * 0.6 if g.flies else 0.0)
	if k.has("animal"):
		return _beasts.get(k.animal[battle.field.home], 3.6) * float(k.larger) * 0.8
	return GOBLIN * (1.3 if g.kind == "chief" else 1.0) * peoples[g.side].tall


func _put_gang(rows: Dictionary, g: Dictionary, eye: Vector3) -> void:
	var k: Dictionary = battle.kinds[g.kind]
	if k.has("ship"):
		_put_ship(rows, g, k)
		return
	var fights: bool = g.mode == "fight"
	var dim := 0.5 if g.hidden else 1.0
	var reels: bool = battle.sides[g.side].stunned > 0.0 or g.dizzy > 0.0
	for i in g.folk.size():
		var f: Dictionary = g.folk[i]
		var at := battle.place_of(f)
		var spot := ground(at)
		var far := eye.distance_to(spot)
		var chance := WGHash.unit(g.id, 71, i)
		var size := GOBLIN * (1.3 if g.kind == "chief" else 1.0) * (0.92 + 0.16 * chance)
		var animal: Dictionary = k.get("animal", {})
		if animal:
			size = _beasts.get(animal[battle.field.home], 3.6) * float(k.larger)
		var walks: bool = f.was.distance_squared_to(f.at) > 0.04 and battle.stage == "fight"
		var yaw: float = f.yaw
		var pace := 0.9 if walks else 0.0
		var stride: float = f.gone / (size * (0.75 if animal else 0.62)) if walks else 0.0
		var lunge := 0.0
		if fights and not walks:
			# Leans back, then swings when it strikes.
			var since: float = clampf(float(k.every) - f.wait + battle._left, 0.0, 1.0)
			lunge = sin(clampf(since / 0.35, 0.0, 1.0) * PI) * size * 0.35
			yaw += sin(clock * 9.0 + i) * 0.22
		elif g.mode == "gasp":
			yaw += sin(clock * 3.0 + i) * 0.15
		elif not walks:
			yaw += sin(clock * 0.8 + i * 1.7) * 0.25
		if reels:
			yaw += clock * 4.0 + i
		spot += Vector3(-sin(yaw), 0, -cos(yaw)) * lunge
		var c := cos(yaw) * size
		var n := sin(yaw) * size
		var high := size * (0.86 + 0.05 * sin(clock * 9.0 + i) if g.mode == "gasp" else 1.0)
		var row := PackedFloat32Array([c, 0.0, n, spot.x, 0.0, high, 0.0, spot.y, -n, 0.0, c, spot.z, dim, dim, dim, 1.0,
			fposmod(stride + chance, 64.0), pace, 0.06 if animal else (0.8 if lunge > 0.0 else -1.0), chance])
		if animal:
			rows["beast_" + animal[battle.field.home]].append_array(row)
			continue
		rows["%s@%d" % ["near" if far < CLOSE else "far", g.side]].append_array(row)
		if WGPeople.GEAR.has(g.kind) and (g.kind != "sledges" or i % 2 == 0):
			rows["arms@%d" % g.side if g.kind == "clubs" and _armed[g.side] else "gear_%s@%d" % [g.kind, g.side]].append_array(row)
		if not g.kind in ["shields", "sneaks", "chief", "mob"] or i == 0 and g.kind != "chief":
			_band(rows["band@%d" % g.side], row, colors[g.side])


func _put_ship(rows: Dictionary, g: Dictionary, k: Dictionary) -> void:
	var dim := 0.6 if g.hidden else 1.0
	for f: Dictionary in g.folk:
		var at := battle.place_of(f)
		var s := GOBLIN * float(k.larger) / WGShipMeshes.LONG
		var walks: bool = f.was.distance_squared_to(f.at) > 0.04 and battle.stage == "fight"
		var high := 0.0
		match k.ship:
			"air": high = AIR - 8.0 + sin(clock * 1.2 + g.id) * 1.8
			"dig":
				# Only the ground moves while it is below. It comes up in one jump.
				if g.mode == "dive":
					high = -14.0 * s
				elif g.mode == "up":
					high = lerpf(-14.0, 0.0, smoothstep(0.0, 0.35, g.clock)) * s + sin(clampf(g.clock / 0.5, 0.0, 1.0) * PI) * 10.0
			_: high = absf(sin(clock * 5.0)) * 0.7 if walks else 0.0
		var yaw: float = f.yaw
		_put(rows["ship_" + k.ship], at, high, s, -yaw, Color(dim, dim, dim))
		_put(rows["shipcloth_" + k.ship], at, high, s, -yaw, colors[g.side] * dim)
		if walks and k.ship != "air":
			for i in 6:
				var t := fposmod(clock * 0.9 + i / 6.0, 1.0)
				var out := Vector2(sin(i * 2.4) * 8.0, 16.0 + 16.0 * t).rotated(-yaw) * s
				_put(rows.puff, at + out, 1.0 + 5.0 * t, (3.0 + 5.0 * t) * (1.0 - t), i, Color("#a5825a") * (0.9 + 0.2 * (i % 2)))


## Something went off: smoke, a flash of violet, and earth that flies.
func _put_burst(rows: PackedFloat32Array, b: Dictionary) -> void:
	var t: float = (battle.clock + battle._left - b.time) / 1.1
	if t < 0.0 or t > 1.0:
		return
	for i in 16:
		var a := WGHash.unit(75, i)
		var out := Vector2.from_angle(i * 2.4) * float(b.r) * (0.25 + 0.75 * a) * sqrt(t)
		var color: Color = [Color("#f3c8ff"), Color("#a45fe0"), Color("#6f4a2c"), Color("#4a4048")][i % 4]
		_put(rows, b.at + out, 2.0 + sin(minf(t * 1.3, 1.0) * PI) * (10.0 + 18.0 * a), (6.0 + 6.0 * a) * (1.0 - t), a * 6.0, color * (1.5 if t < 0.2 else 1.0))


func _band(rows: PackedFloat32Array, row: PackedFloat32Array, color: Color) -> void:
	var band := row.duplicate()
	band[12] *= color.r
	band[13] *= color.g
	band[14] *= color.b
	rows.append_array(band)


## Lies on its back and thinks about it.
func _put_fallen(rows: Dictionary, f: Dictionary, eye: Vector3) -> void:
	if battle.kinds[f.kind].has("ship"):
		# A wreck that has sunk into the ground, and smokes for a while.
		var k: Dictionary = battle.kinds[f.kind]
		var s := GOBLIN * float(k.larger) / WGShipMeshes.LONG
		var gone: float = battle.clock + battle._left - f.time
		var high := lerpf(AIR if k.ship == "air" else 0.0, (-19.0 if k.ship == "air" else -6.0) * s, clampf(gone / 0.8, 0.0, 1.0))
		_put(rows["ship_" + k.ship], f.at, high, s, -f.yaw + 0.3 * clampf(gone, 0.0, 1.0), Color(0.42, 0.40, 0.40))
		for i in 5 if gone < 14.0 else 0:
			var t := fposmod(gone * 0.35 + i / 5.0, 1.0)
			_put(rows.puff, f.at + Vector2(sin(i * 2.0 + gone) * 5.0, 6.0 * t), 6.0 + 34.0 * t, (3.0 + 8.0 * t) * (1.0 - t), i, Color("#4a4048"))
		return
	var animal: Dictionary = battle.kinds[f.kind].get("animal", {})
	var size: float = _beasts.get(animal.get(battle.field.home, ""), 3.6) * float(battle.kinds[f.kind].get("larger", 1.0)) if animal else GOBLIN
	var spot := ground(f.at)
	var down := clampf((battle.clock + battle._left - f.time) / 0.4, 0.0, 1.0)
	var turned := Basis(Vector3.UP, f.yaw) * Basis(Vector3.BACK if animal else Vector3.RIGHT, down * PI * 0.5) * Basis.from_scale(Vector3.ONE * size)
	var row := PackedFloat32Array([turned.x.x, turned.y.x, turned.z.x, spot.x, turned.x.y, turned.y.y, turned.z.y, spot.y + size * (0.22 if animal else 0.16) * down,
		turned.x.z, turned.y.z, turned.z.z, spot.z, 0.66, 0.66, 0.62, 1.0, 0.0, 0.0, 0.0 if animal else -1.0, 0.5])
	if animal:
		rows["beast_" + animal[battle.field.home]].append_array(row)
		return
	rows["%s@%d" % ["near" if eye.distance_to(spot) < CLOSE * 0.6 else "far", f.side]].append_array(row)
	_band(rows["band@%d" % f.side], row, colors[f.side])


func _put_effect(rows: PackedFloat32Array, e: Dictionary) -> void:
	var c: Dictionary = battle.cards[e.card]
	var color := Color(str(c.get("color", PUFFS.get(c.effects[0].do, "#b9b2a4"))))
	var thick: bool = c.effects.any(func(x): return x.do in ["hide", "slow"])
	var count := 34 if thick else 16
	var fade := smoothstep(0.0, 0.5, e.age) * (1.0 - smoothstep(e.long - 1.0, e.long, e.age))
	for i in count:
		var a := WGHash.unit(72, i)
		var out := sqrt(WGHash.unit(73, i)) * float(c.radius)
		var turn := a * TAU + clock * (0.12 if thick else 0.8)
		var at: Vector2 = e.at + Vector2.from_angle(turn) * out
		var high := fposmod(clock * 5.0 + a * 20.0, 18.0) if not thick else 1.0 + 2.0 * sin(clock + i)
		_put(rows, at, high, (15.0 if thick else 4.5) * (0.7 + 0.6 * WGHash.unit(74, i)) * fade, a * 6.0, color * (0.85 + 0.3 * a))


func _put(rows: PackedFloat32Array, at: Vector2, high: float, s: float, turn: float, tint := Color.WHITE) -> void:
	rows.append_array([s, 0.0, 0.0, at.x, 0.0, s, 0.0, high, 0.0, 0.0, s, at.y, tint.r, tint.g, tint.b, 1.0, 1.0, 1.0, turn, 0.0])


func _fill(key: String, rows: PackedFloat32Array) -> void:
	var m: MultiMesh = _many[key]
	var n := rows.size() / 20 if m.mesh else 0
	if m.instance_count < n:
		m.instance_count = n + 32
	m.visible_instance_count = n
	if n > 0:
		rows.resize(m.instance_count * 20)
		m.buffer = rows
