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
## What WGCreatures says about them, for their saddles.
var _specs := {}
## Where the engine of a siege crew is drawn: { at, yaw, gone }.
var _engines := {}
## Whether each side fights with a weapon of its own instead of clubs. See WGMakes.
var _armed: Array[bool] = [false, false]
var _tables: WGTables
## Where the ballistas look, by the number of the work.
var _aims := {}
## Large battles leave many behind. Those who lie still are only written down once: how many of battle.fallen are done, those
## among them that still smoke, and the rows of all others by model.
var _laid := 0
var _wrecks: Array[Dictionary] = []
var _lying := {}
## The edges of what the camera sees.
var _edges: Array[Plane] = []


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
	for kind in WGEngineMeshes.SHOTS:
		_add("shot_" + kind, WGCreatureMesh.mesh_of(WGEngineMeshes.shot(kind)), _skin)
	_add("pole", WGBattleMeshes.banner_pole(), _look)
	_add("cloth", WGBattleMeshes.banner_cloth(), _look)
	for i in 2:
		_add("flag_%d" % i, null, _look)
	for key: String in ["turret_base", "net_cage", "mine"]:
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
		var animal: Dictionary = g.k.get("animal", {})
		var id: String = animal[from.field.home] if animal else str(g.k.get("mount", {}).get("id", ""))
		if id != "" and not out.has(id):
			var spec := WGCreatures.new(null, tables).make(id, [], from.field.home)
			out[id] = {"made": WGCreatureMesh.arrays(spec, 32), "size": spec.size, "spec": spec}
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
			_specs[id] = beasts[id].spec
	_laid = 0
	_wrecks.clear()
	for i in 2:
		for part in ["far", "band"]:
			var key := "lying_%s@%d" % [part, i]
			if not _many.has(key):
				_add(key, null, _skin)
			_many[key].mesh = peoples[i].meshes.get(part)
			_many[key].visible_instance_count = 0
			_lying[key] = PackedFloat32Array()
	_engines.clear()
	for g in battle.groups:
		if g.k.has("body"):
			_ready_machine(g)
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
			_add(key, (WGMakeMeshes.home(b.base) if b.get("base", "") in ["hide_tent", "mud_den"] else WGCityMeshes.hut(b.habit, b.age)) if b.kind == "hut" else (WGCropMeshes.garden(b.crop, b.age) if b.kind == "garden" else WGTownMeshes.building(b.kind, b.age)), _look)
	for key: String in _many:
		if key.begins_with("house_"):
			rows[key] = PackedFloat32Array()
	for b in battle.field.buildings:
		_put(rows[_house_key(b)], b.at, 0.0, 1.0, b.turn)
	for key: String in rows:
		_fill(key, rows[key])


func _house_key(b: Dictionary) -> String:
	return "house_%s_%d_%s" % [b.kind, b.age, b.habit + b.get("base", "") if b.kind == "hut" else b.crop if b.kind == "garden" else ""]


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
		if not key.begins_with("plant_") and not key.begins_with("house_") and not key.begins_with("lying_"):
			rows[key] = PackedFloat32Array()
	var eye := terrain.camera.position
	_edges = terrain.camera.get_frustum()
	_lay_down()
	for f in _wrecks:
		_put_fallen(rows, f, eye)
	for i in range(_laid, battle.fallen.size()):
		_put_fallen(rows, battle.fallen[i], eye)
	for g in battle.groups:
		if g.out == "" and shows(g) and _in_view(g):
			_put_gang(rows, g, eye)
	_put_works(rows)
	for s in battle.stones:
		var t: float = s.at + battle._left / s.long
		var at: Vector2 = s.from.lerp(s.to, minf(t, 1.0))
		if s.get("blast", 0.0) > 0.0:
			# What a warship throws is larger, and out of the air it only falls.
			var drops: bool = battle.groups[s.by].flies
			var high: float = AIR * (1.0 - t * t) if drops else 14.0 + sin(clampf(t, 0.0, 1.0) * PI) * 30.0 * s.long
			_put(rows.stone, at, high, 4.6, clock * 7.0, Color(0.95, 0.55, 1.3))
			continue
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
	for b in battle.bursts:
		_put_burst(rows.puff, b)
	for g in battle.groups:
		# An engine stays where its crew left it.
		if g.k.act == "siege" and (shows(g) or g.out != ""):
			_put_engine(rows, g, delta)
	for s in battle.shots:
		_put_shot(rows, s)
	for b in battle.blasts:
		_put_blast(rows, b)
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
				_put(rows["work_turret_base" if w.kind == "turret" else "work_net_cage"], w.at + Vector2(sin(clock * 70.0), 0) * 0.5 * hurt, 0.0, 1.0, w.turn, tone)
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
	var k: Dictionary = g.k
	if k.has("ship"):
		return GOBLIN * float(k.larger) * 0.5 + (AIR * 0.6 if g.flies else 0.0)
	if k.has("animal"):
		return _beasts.get(k.animal[battle.field.home], 3.6) * float(k.larger) * 0.8
	var up := 0.0
	if k.get("rides", "") == "ride":
		var seat := _seats(k)
		up = seat[-1].y * _measure(k)
	return GOBLIN * (1.3 if g.kind == "chief" else 1.0) * peoples[g.side].tall + up


## How far above the ground a gang flies, in metres.
func lift(g: Dictionary) -> float:
	return 22.0 if g.flies else 0.0


func _put_gang(rows: Dictionary, g: Dictionary, eye: Vector3) -> void:
	if g.netted > 0.0:
		_put(rows.net, g.at, 7.0 + sin(clock * 11.0) * 0.6, 22.0, g.id)
	var k: Dictionary = g.k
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
		var rides: bool = k.get("rides", "") == "ride" and k.has("body")
		if rides:
			size = _measure(k)
		if animal:
			size = _beasts.get(animal[battle.field.home], 3.6) * float(k.larger)
		var walks: bool = f.was.distance_squared_to(f.at) > 0.04 and battle.stage == "fight"
		var yaw: float = f.yaw
		var pace := 0.9 if walks else 0.0
		var stride: float = f.gone / (size * (0.75 if animal or rides else 0.62)) if walks else 0.0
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
		if rides:
			var bounce := absf(sin(f.gone * 0.22 + chance * 9.0)) * 0.5 if walks and not k.has("mount") else 0.0
			var hop := sin(clock * 9.0 + i) * 0.5 if g.mode == "gasp" else bounce
			_put_ride(rows, g, Transform3D(Basis(Vector3.UP, yaw), spot + Vector3(0, hop, 0)), f.gone, stride + chance, pace, chance, dim, far < CLOSE, i == 0)
			continue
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


# --- Mounts, vehicles and siege engines ----------------------------------------------------

## The models of a machine as its owner has built it. Needs open() to have added the animals.
func _ready_machine(g: Dictionary) -> void:
	var k: Dictionary = g.k
	var spec: Dictionary = _specs.get(k.get("mount", {}).get("id", ""), {})
	var key := _machine(k)
	if not _many.has("hull_" + key):
		_add("hull_" + key, WGCreatureMesh.mesh_of(WGEngineMeshes.hull(k.body, k.parts, spec)), _skin)
	if not _many.has("trim_" + k.body):
		_add("trim_" + k.body, WGCreatureMesh.mesh_of(WGEngineMeshes.trim(k.body, spec)), _skin)
	var logs: bool = "log_wheels" in k.parts
	if not k.has("mount") and not _many.has("wheel_%s" % logs):
		_add("wheel_%s" % logs, WGCreatureMesh.mesh_of(WGEngineMeshes.wheel(logs)), _skin)
	for loaded: float in [0.5, 1.0]:
		for one in WGEngineMeshes.moving(k.body, k.parts, loaded):
			if not _many.has(one.key):
				_add(one.key, WGCreatureMesh.mesh_of(one.made.call()), _skin)


static func _machine(k: Dictionary) -> String:
	return "%s_%s" % [k.body, "_".join(k.parts)]


## How large a machine or a mount is drawn against its model.
func _measure(k: Dictionary) -> float:
	if k.has("mount"):
		return _beasts.get(k.mount.id, 3.6) * float(k.mount.larger)
	return GOBLIN * 0.92


func _seats(k: Dictionary) -> PackedVector3Array:
	return WGEngineMeshes.seats(k.body, _specs.get(k.get("mount", {}).get("id", ""), {})) if k.has("body") else PackedVector3Array([Vector3.ZERO])


static func _row(rows: PackedFloat32Array, t: Transform3D, tint: Color, a := 0.0, b := 0.0, c := 0.0, d := 0.5) -> void:
	var x := t.basis.x
	var y := t.basis.y
	var z := t.basis.z
	rows.append_array([x.x, y.x, z.x, t.origin.x, x.y, y.y, z.y, t.origin.y, x.z, y.z, z.z, t.origin.z, tint.r, tint.g, tint.b, 1.0, a, b, c, d])


## Somebody on a mount or a vehicle.
func _put_ride(rows: Dictionary, g: Dictionary, at: Transform3D, gone: float, stride: float, pace: float, chance: float, dim: float, close: bool, first: bool) -> void:
	var k: Dictionary = g.k
	var tint := Color(dim, dim, dim)
	var size := _measure(k)
	if k.has("mount"):
		at.origin.y += lift(g) + (sin(clock * 2.6 + chance * 6.0) * 1.2 if g.flies else 0.0)
	var big := at * Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3.ZERO)
	var bob := absf(sin(stride * TAU)) * 0.03 * pace
	if k.has("mount"):
		_row(rows["beast_" + k.mount.id], big, tint, stride, pace, 0.9 if k.get("flies", false) else 0.06, chance)
	var still := big.translated_local(Vector3(0, bob if k.has("mount") else 0.0, 0))
	_row(rows["hull_" + _machine(k)], still, tint)
	_row(rows["trim_" + k.body], still, colors[g.side] * dim)
	for w in WGEngineMeshes.wheels(k.body, k.parts):
		_row(rows["wheel_%s" % ("log_wheels" in k.parts)], big * Transform3D(Basis(Vector3.RIGHT, -fmod(gone / (w.r * size), TAU)).scaled_local(Vector3.ONE * w.r), w.at), tint)
	var body := GOBLIN * 0.82
	var seat := _seats(k)
	for i in seat.size():
		var turn := Basis(Vector3.UP, sin(clock * 1.3 + chance * 9.0) * 0.5 if i == 1 else 0.0)
		# Sits, so its feet are lower than the seat.
		var t := at * Transform3D(turn.scaled_local(Vector3.ONE * body), seat[i] * size + Vector3(0, bob * size - 0.10 * body, 0))
		_row(rows["%s@%d" % ["near" if close else "far", g.side]], t, tint, chance, 0.0, -1.0, chance + 0.3 * i)
		if i == seat.size() - 1:
			_row(rows["arms@%d" % g.side if _armed[g.side] else "gear_clubs@%d" % g.side], t, tint, chance, 0.0, -1.0, chance)
		if first or i == 1:
			_row(rows["band@%d" % g.side], t, colors[g.side] * dim, chance, 0.0, -1.0, chance)


## A siege engine follows its crew without jumping.
func _put_engine(rows: Dictionary, g: Dictionary, delta: float) -> void:
	var k: Dictionary = g.k
	if not k.has("body"):
		return
	var yaw := atan2(-g.facing.x, -g.facing.y)
	if not _engines.has(g.id) or battle.stage != "fight":
		_engines[g.id] = {"at": g.at, "yaw": yaw, "gone": 0.0}
	var e: Dictionary = _engines[g.id]
	if g.out == "":
		var before: Vector2 = e.at
		e.at = e.at.lerp(g.at, 1.0 - exp(-delta * 4.0))
		e.yaw = lerp_angle(e.yaw, yaw, 1.0 - exp(-delta * 3.0))
		e.gone += before.distance_to(e.at)
	var size := _measure(k)
	var dim := 0.5 if g.hidden and g.out == "" else 1.0
	if g.out != "":
		dim = 0.72
	var tint := Color(dim, dim, dim)
	var spot := ground(e.at)
	var lean := Basis(Vector3.BACK, 0.16 if g.out != "" else 0.0)
	var big := Transform3D((Basis(Vector3.UP, e.yaw) * lean).scaled_local(Vector3.ONE * size), spot)
	_row(rows["hull_" + _machine(k)], big, tint)
	_row(rows["trim_" + k.body], big, colors[g.side] * dim)
	for w in WGEngineMeshes.wheels(k.body, k.parts):
		_row(rows["wheel_%s" % ("log_wheels" in k.parts)], big * Transform3D(Basis(Vector3.RIGHT, -fmod(e.gone / (w.r * size), TAU)).scaled_local(Vector3.ONE * w.r), w.at), tint)
	for one in WGEngineMeshes.moving(k.body, k.parts, float(g.loaded) if g.out == "" else 0.0):
		_row(rows[one.key], big * one.put, one.tint * dim)


## Stones go in a high arc, bolts nearly straight, and stars leave the world for a moment.
func _put_shot(rows: Dictionary, s: Dictionary) -> void:
	var t := clampf(s.at + battle._left / s.long, 0.0, 1.0)
	var far: float = s.from.distance_to(s.to)
	var high: float = {"bolt": 0.05, "star": 0.55}.get(s.shot, 0.30) * far
	var way := func(x: float) -> Vector3:
		var at: Vector2 = s.from.lerp(s.to, x)
		return Vector3(at.x, lerpf(ground(s.from).y + GOBLIN, ground(s.to).y + 2.0, x) + sin(x * PI) * high, at.y)
	var at: Vector3 = way.call(t)
	var tint := WGEngineMeshes.tint_of(s.k.get("parts", []))
	if s.shot == "bolt":
		var on: Vector3 = way.call(minf(t + 0.02, 1.02)) - at
		_row(rows.shot_bolt, Transform3D(Basis.looking_at(on if on.length() > 0.01 else Vector3.FORWARD, Vector3.UP).scaled_local(Vector3.ONE * GOBLIN), at), tint)
		return
	var size := GOBLIN * (0.30 if s.shot == "star" else 0.21)
	_row(rows["shot_" + s.shot], Transform3D(Basis(Vector3(1, 0.4, 0.2).normalized(), clock * 7.0).scaled_local(Vector3.ONE * size), at), tint)
	var trail := 7 if s.shot == "star" else (4 if tint != Color.WHITE else 0)
	for i in trail:
		var back := t - (i + 1) * 0.022
		if back > 0.0:
			_row(rows["shot_" + s.shot], Transform3D(Basis(Vector3.UP, clock * 5.0 + i).scaled_local(Vector3.ONE * size * (0.62 - 0.07 * i)), way.call(back)), tint)


func _put_blast(rows: Dictionary, b: Dictionary) -> void:
	var age := maxf(battle.clock + battle._left - b.time, 0.0)
	var part := clampf(age / 1.5, 0.0, 1.0)
	var r := float(b.r)
	var spot := ground(b.at)
	var star: bool = b.shot == "star"
	var tint: Color = b.get("tint", Color.WHITE)
	if star and age < 0.45:
		_row(rows.shot_star, Transform3D(Basis(Vector3.UP, clock * 8.0).scaled_local(Vector3.ONE * r * 0.55 * sin(age / 0.45 * PI)), spot + Vector3(0, 4, 0)), tint)
	var dust := Color("#b48ad0") if star else Color("#b7a184")
	var count := 4 if b.shot == "bolt" else 16
	var out := 1.0 - pow(1.0 - part, 3.0)
	for i in count:
		var turn := TAU * i / count + WGHash.unit(75, i)
		var at: Vector2 = b.at + Vector2.from_angle(turn) * maxf(r, 6.0) * out * (0.65 + 0.4 * WGHash.unit(76, i))
		_put(rows.puff, at, 1.0 + 9.0 * part * WGHash.unit(77, i), (7.0 if count > 4 else 3.0) * (1.0 - part) * (0.7 + 0.6 * WGHash.unit(78, i)), turn, dust * (0.85 + 0.3 * WGHash.unit(79, i)))
	if b.shot != "bolt":
		# What it threw up comes down again.
		for i in 7:
			var turn := i * 2.4
			var at: Vector2 = b.at + Vector2.from_angle(turn) * r * 0.9 * part
			_put(rows.stone, at, maxf(sin(minf(part * 1.4, 1.0) * PI) * (14.0 + 10.0 * WGHash.unit(80, i)), 0.3), 1.6 * (1.0 - part * part), clock * 7.0 + i)


## Whether any of a gang can be seen from here.
func _in_view(g: Dictionary) -> bool:
	var spot := ground(g.at)
	return _edges.all(func(p): return p.distance_to(spot) < g.r * 3.0 + 80.0)


## Takes down those who have come to rest since the last time.
func _lay_down() -> void:
	var before := _laid
	var rows := {}
	while _laid < battle.fallen.size() and battle.clock - battle.fallen[_laid].time > 0.5:
		var f := battle.fallen[_laid]
		_laid += 1
		var k: Dictionary = battle.groups[f.gang].k
		if k.has("ship") or k.has("animal") or k.get("rides", "") == "ride":
			_wrecks.append(f)
			continue
		if rows.is_empty():
			for i in 2:
				for key: String in ["near@%d" % i, "far@%d" % i, "band@%d" % i]:
					rows[key] = PackedFloat32Array()
		# From far away, so it is the simple model.
		_put_fallen(rows, f, Vector3.ONE * 1e6)
	if _laid == before or rows.is_empty():
		return
	for i in 2:
		for part in ["far", "band"]:
			var key := "lying_%s@%d" % [part, i]
			_lying[key].append_array(rows["%s@%d" % [part, i]])
			_fill(key, _lying[key].duplicate())


## Lies on its back and thinks about it.
func _put_fallen(rows: Dictionary, f: Dictionary, eye: Vector3) -> void:
	var k: Dictionary = battle.groups[f.gang].k
	if k.has("ship"):
		# A wreck that has sunk into the ground, and smokes for a while.
		var s := GOBLIN * float(k.larger) / WGShipMeshes.LONG
		var gone: float = battle.clock + battle._left - f.time
		var high := lerpf(AIR if k.ship == "air" else 0.0, (-19.0 if k.ship == "air" else -6.0) * s, clampf(gone / 0.8, 0.0, 1.0))
		_put(rows["ship_" + k.ship], f.at, high, s, -f.yaw + 0.3 * clampf(gone, 0.0, 1.0), Color(0.42, 0.40, 0.40))
		for i in 5 if gone < 14.0 else 0:
			var t := fposmod(gone * 0.35 + i / 5.0, 1.0)
			_put(rows.puff, f.at + Vector2(sin(i * 2.0 + gone) * 5.0, 6.0 * t), 6.0 + 34.0 * t, (3.0 + 8.0 * t) * (1.0 - t), i, Color("#4a4048"))
		return
	var animal: Dictionary = k.get("animal", {})
	var size: float = _beasts.get(animal.get(battle.field.home, ""), 3.6) * float(k.get("larger", 1.0)) if animal else GOBLIN
	var spot := ground(f.at)
	var down := clampf((battle.clock + battle._left - f.time) / 0.4, 0.0, 1.0)
	if k.get("rides", "") == "ride" and k.has("body"):
		# The mount or the vehicle lies on its side, and whoever sat on it beside it.
		var large := _measure(k)
		var tipped := Transform3D((Basis(Vector3.UP, f.yaw) * Basis(Vector3.BACK, down * (PI * 0.5 if k.has("mount") else 1.25))).scaled_local(Vector3.ONE * large), spot + Vector3(0, large * (0.2 if k.has("mount") else 0.42) * down, 0))
		var pale := Color(0.66, 0.66, 0.62)
		if k.has("mount"):
			_row(rows["beast_" + k.mount.id], tipped, pale)
		_row(rows["hull_" + _machine(k)], tipped, pale)
		for w in WGEngineMeshes.wheels(k.body, k.parts):
			_row(rows["wheel_%s" % ("log_wheels" in k.parts)], tipped * Transform3D(Basis.from_scale(Vector3.ONE * w.r), w.at), pale)
		spot = ground(f.at + Vector2.from_angle(f.yaw * 3.0) * large * 0.75 * down)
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
