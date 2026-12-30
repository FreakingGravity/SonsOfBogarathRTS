@tool
class_name WGBattle3D
extends Node3D
## Draws a battle in a WGView3D whose land is the field of that battle: every fighter and beast, stones in the
## air, those who fell, the trees and buildings around, and what cards do. Call refresh() every frame.

const GOBLIN := 13.0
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
## Where the ballistas look, by the number of the work.
var _aims := {}


func _init() -> void:
	_look.shader = preload("res://addons/world_generator/view3d/prop.gdshader")
	_skin.shader = preload("res://addons/world_generator/view3d/creature.gdshader")
	for kind in WGScenery.KINDS:
		_add("plant_" + kind, WGPropMeshes.scenery(kind), _look)
	_add("stone", WGTownMeshes.pebble(), _look)
	_add("puff", WGBattleMeshes.puff(), _look)
	_add("pole", WGBattleMeshes.banner_pole(), _look)
	_add("cloth", WGBattleMeshes.banner_cloth(), _look)
	for i in 2:
		_add("flag_%d" % i, null, _look)
	for key: String in ["tower", "net_cage", "mine"]:
		_add("work_" + key, WGTownMeshes.building(key), _look)
	_add("trench", WGDefenseMeshes.trench_part(), _look)
	_add("ballista", WGDefenseMeshes.ballista(), _look)
	_add("bolt", WGDefenseMeshes.bolt(), _look)
	_add("net", WGDefenseMeshes.net(), _look)
	_add("door", WGDefenseMeshes.door(), _look)
	for key: String in ["wall", "gate", "rubble"]:
		_add(key, null, _look)
	_add("ruin", WGMakeMeshes.ruin(), _look)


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
	_aims.clear()
	if not battle.field.walls.is_empty():
		var kind: String = battle.field.ring.kind
		var age := int(battle.field.ring.get("age", 0))
		_many.wall.mesh = WGCityMeshes.wall(kind, age)
		_many.gate.mesh = WGCityMeshes.gate(kind, age)
		_many.rubble.mesh = WGDefenseMeshes.rubble(kind)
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
	_put_works(rows)
	for s in battle.stones:
		var t: float = s.at + battle._left / s.long
		var at: Vector2 = s.from.lerp(s.to, minf(t, 1.0))
		if s.get("bolt", false):
			t = minf(t, 1.0)
			var from := ground(s.from).y + WGDefenseMeshes.DECK + 6.0
			var to := ground(s.to).y + 6.0
			var up := lerpf(from, to, t) + sin(t * PI) * 10.0
			var way := Vector3(s.to.x - s.from.x, to - from + cos(t * PI) * 10.0 * PI, s.to.y - s.from.y)
			rows.bolt.append_array(WGDefenseMeshes.aimed(at, up - ground(at).y, way, 1.3))
			_aims[s.work] = (s.to - s.from).angle()
			continue
		_put(rows.stone, at, 8.0 + sin(clampf(t, 0.0, 1.0) * PI) * 26.0 * s.long - 3.0 * t, 2.1, clock * 9.0, Color(0.72, 0.76, 0.74))
	for e in battle.effects:
		_put_effect(rows.puff, e)
	var turn := WGBattleMeshes.facing(terrain.camera)
	for i in 2:
		_put(rows.pole, battle.field.starts[i], 0.0, 40.0, turn)
		_many["flag_%d" % i].mesh = flags[i]
		_put(rows["flag_%d" % i] if flags[i] else rows.cloth, battle.field.starts[i], 0.0, 40.0, turn + 0.15 * sin(clock * 2.0 + i), Color.WHITE if flags[i] else colors[i])
	for key: String in rows:
		_fill(key, rows[key])


## The wall, its gates, and everything else that was built to keep somebody out.
func _put_works(rows: Dictionary) -> void:
	var walls := battle.field.walls.size()
	for i in battle.works.size():
		var w := battle.works[i]
		var left: float = w.left / w.whole
		# Shakes when it is hit.
		var hurt := clampf(1.0 - (battle.clock - w.hit) / 0.3, 0.0, 1.0)
		var tone := Color.WHITE.darkened(0.45 * (1.0 - left) if left > 0.0 else 0.0)
		if i < walls:
			for p: Array in battle.field.walls[i].pieces:
				var a: Vector2 = p[0]
				var b: Vector2 = p[1]
				if w.kind == "gate":
					var turn := (b - a).angle()
					if left > 0.0:
						_put(rows.gate, w.at, 0.0, 1.0, turn, tone)
						_put(rows.door, w.at + Vector2(sin(clock * 70.0), cos(clock * 61.0)) * 0.5 * hurt, 0.0, 1.0, turn, tone)
					else:
						_reach(rows.rubble, a, b, 1.0, Color.WHITE, 0.0)
				elif left > 0.0:
					_reach(rows.wall, a, b, 0.72 + 0.28 * left, tone, sin(clock * 70.0) * 0.5 * hurt)
				else:
					_reach(rows.rubble, a, b, 1.0, Color.WHITE, 0.0)
			continue
		match w.kind:
			"trench":
				for x in WGDefenseMeshes.parts(float(battle.defense.trench.long)):
					_put(rows.trench, w.at + Vector2.from_angle(w.turn) * x, 0.0, 1.0, w.turn)
			"mine":
				if left > 0.0 and (side < 0 or w.side == side):
					_put(rows.work_mine, w.at, 0.0, 1.0, w.turn)
			_:
				if left <= 0.0:
					_put(rows.ruin, w.at, 0.0, 0.9, w.turn)
					continue
				_put(rows["work_tower" if w.kind == "turret" else "work_net_cage"], w.at + Vector2(sin(clock * 70.0), 0) * 0.5 * hurt, 0.0, 1.0, w.turn, tone)
				if w.kind == "turret":
					_put(rows.ballista, w.at, WGDefenseMeshes.DECK, 1.0, _aims.get(i, w.turn - PI * 0.5), tone)
					for k: int in mini(w.crew, 2):
						_put_crew(rows, w, k)
	for x in battle.flashes:
		var age: float = battle.clock + battle._left - x.time
		if x.what == "net":
			var t := clampf(age / 0.5, 0.0, 1.0)
			var at: Vector2 = x.from.lerp(x.at, t)
			_put(rows.net, at, lerpf(18.0, 9.0, t) + sin(t * PI) * 22.0, lerpf(5.0, 24.0, t), age * 2.0)
			continue
		var grown := 1.0 - pow(1.0 - minf(age / 0.8, 1.0), 3.0)
		for i in 26:
			var a := WGHash.unit(83, i) * TAU
			var out := float(battle.defense.mine.blast) * WGHash.unit(84, i) * grown
			var fade := 1.0 - smoothstep(0.7, 1.6, age)
			_put(rows.puff, x.at + Vector2.from_angle(a) * out, 2.0 + age * 16.0 * WGHash.unit(86, i), (6.0 + 10.0 * WGHash.unit(87, i)) * fade, a, Color("#a45f98").lerp(Color("#6f4a2c"), WGHash.unit(85, i)))


## One of the crew on the deck of a tower.
func _put_crew(rows: Dictionary, w: Dictionary, k: int) -> void:
	var at: Vector2 = w.at + Vector2(-6.4 + 12.8 * k, 5.6).rotated(w.turn)
	var yaw: float = -w.turn + sin(clock * 0.6 + k * 2.0) * 0.5
	var c := cos(yaw) * GOBLIN
	var n := sin(yaw) * GOBLIN
	var row := PackedFloat32Array([c, 0.0, n, at.x, 0.0, GOBLIN, 0.0, ground(w.at).y + WGDefenseMeshes.DECK, -n, 0.0, c, at.y, 1.0, 1.0, 1.0, 1.0, 0.0, 0.0, -1.0, 0.3 + 0.4 * k])
	rows["near@%d" % w.side].append_array(row)
	_band(rows["band@%d" % w.side], row, colors[w.side])


## Something one unit long that reaches from one place to another and follows the slope between them.
func _reach(rows: PackedFloat32Array, from: Vector2, to: Vector2, high: float, tint: Color, shift: float) -> void:
	var a := ground(from)
	var b := ground(to)
	var way := b - a
	var middle := ground((from + to) * 0.5)
	# The outside of a wall is its +X side.
	var out := Vector2(way.z, -way.x).normalized()
	if out.dot(Vector2(middle.x, middle.z) - battle.field.middle) < 0.0:
		out = -out
		way = -way
	rows.append_array([out.x, 0.0, way.x, middle.x + out.x * shift, 0.0, high, way.y, (a.y + b.y) * 0.5 - middle.y, out.y, 0.0, way.z, middle.z + out.y * shift, tint.r, tint.g, tint.b, 1.0, 1.0, 1.0, 0.0, 0.0])


## Whether the player can see a gang.
func shows(g: Dictionary) -> bool:
	return side < 0 or g.side == side or not g.hidden or battle.sees(side, g)


func ground(at: Vector2) -> Vector3:
	return Vector3(at.x, terrain.surface_height(at, true), at.y)


## The height of somebody in a gang.
func tall(g: Dictionary) -> float:
	var k: Dictionary = battle.kinds[g.kind]
	if k.has("animal"):
		return _beasts.get(k.animal[battle.field.home], 3.6) * float(k.larger) * 0.8
	return GOBLIN * (1.3 if g.kind == "chief" else 1.0) * peoples[g.side].tall


## How far above the ground a gang flies, in metres.
func lift(g: Dictionary) -> float:
	return 22.0 if g.flies else 0.0


func _put_gang(rows: Dictionary, g: Dictionary, eye: Vector3) -> void:
	if g.netted > 0.0:
		_put(rows.net, g.at, 7.0 + sin(clock * 11.0) * 0.6, 22.0, g.id)
	var k: Dictionary = battle.kinds[g.kind]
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
		var wings := -1.0
		if g.flies:
			spot.y += lift(g) + sin(clock * 1.7 + i * 2.1) * 2.0
			wings = 1.0
			pace = 0.0
		elif g.over and battle.field.shut(at) >= 0:
			# Across the top of the wall, or through below it.
			spot.y += -size if g.under else 11.0
		var c := cos(yaw) * size
		var n := sin(yaw) * size
		var high := size * (0.86 + 0.05 * sin(clock * 9.0 + i) if g.mode == "gasp" else 1.0)
		var row := PackedFloat32Array([c, 0.0, n, spot.x, 0.0, high, 0.0, spot.y, -n, 0.0, c, spot.z, dim, dim, dim, 1.0,
			fposmod(stride + chance, 64.0), pace, 0.06 if animal else (0.8 if lunge > 0.0 else wings), chance])
		if animal:
			rows["beast_" + animal[battle.field.home]].append_array(row)
			continue
		rows["%s@%d" % ["near" if far < CLOSE else "far", g.side]].append_array(row)
		if WGPeople.GEAR.has(g.kind) and (g.kind != "sledges" or i % 2 == 0):
			rows["arms@%d" % g.side if g.kind == "clubs" and _armed[g.side] else "gear_%s@%d" % [g.kind, g.side]].append_array(row)
		if not g.kind in ["shields", "sneaks", "chief", "mob"] or i == 0 and g.kind != "chief":
			_band(rows["band@%d" % g.side], row, colors[g.side])


func _band(rows: PackedFloat32Array, row: PackedFloat32Array, color: Color) -> void:
	var band := row.duplicate()
	band[12] *= color.r
	band[13] *= color.g
	band[14] *= color.b
	rows.append_array(band)


## Lies on its back and thinks about it.
func _put_fallen(rows: Dictionary, f: Dictionary, eye: Vector3) -> void:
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
