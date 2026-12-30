@tool
class_name WGLandmarks
extends Node3D
## Bogarite crystals, the towers on them, and the shrines and workshops of the nations, for the 3D view. They grow with
## distance, so they can still be found from high above the map. In a match only what a nation has built is there, where
## it was built. Maps without towns have one of each for every nation, to try things out in the World tab.

## Height of a shrine and size of a crystal, in metres. The largest spire is five times as tall as this.
const SHRINE := 46.0
const TOWN_SHRINE := 34.0
const CRYSTAL := 9.0
## How high the dragon lies on its hoard, in metres.
const HOARD_TOP := 13.0
## Up to this distance they have their real size.
const NEAR := 1300.0
## They never grow larger than this many times.
const MOST := 2.6
## The magic moves only while a crystal is closer than this, so the view can rest.
const ALIVE := 700.0
## Seconds for one round of a tower's work.
const ROUND := 7.0
## Spires of a crystal, see WGCrystalMeshes.CLUSTER.
const SPIRES := {"home": 3, "wild": 5, "deep": 7}
## Where the spheres lie on a shrine, against its height.
const SOCKETS: Array[Vector3] = [Vector3(-0.25, 0.375, 0.17), Vector3(0, 0.375, 0.17), Vector3(0.25, 0.375, 0.17)]
const SOCKET_BALL := 0.085

var terrain: WGTerrain3D
## Shows its lair when set.
var dragon: WGDragon:
	set(d):
		dragon = d
		dirty = true
var visitors: WGVisitors
## Hides what the player has never seen. Null shows everything.
var fog: WGFog
## Who controls the crystals, for the banners in the colors of the nations. Null without a campaign.
var nodes: WGNodes:
	set(value):
		nodes = value
		if nodes:
			nodes.changed.connect(func(): dirty = true)
var colors: Array[Color] = [Color.WHITE]
## The towns of a match, or null.
var towns: WGTowns:
	set(t):
		towns = t
		dirty = true
var world: WGWorld:
	set(w):
		world = w
		_spots.clear()
		dirty = true
## Fills the balls and the shrines when set.
var bogarite: WGBogarite:
	set(b):
		bogarite = b
		dirty = true
var color := Color("#a45fe0")
var dirty := false
var moving := false
## True while a building close by is at work. Then refresh() has to run every frame, by this clock.
var working := false
var clock := 0.0

var _stone := ShaderMaterial.new()
var _glass := ShaderMaterial.new()
var _light := ShaderMaterial.new()
var _facets := ShaderMaterial.new()
var _rays := ShaderMaterial.new()
var _shrines: MultiMesh
var _beds: MultiMesh
var _spires: MultiMesh
var _sunlight: MultiMesh
var _balls: MultiMesh
var _glows: MultiMesh
var _towers: Array[MultiMesh] = []
var _refineries: MultiMesh
var _assemblies: MultiMesh
var _storages: MultiMesh
var _hoards: MultiMesh
var _claws: MultiMesh
var _hoops: MultiMesh
var _tanks: MultiMesh
var _flags: MultiMesh
var _liquid := ShaderMaterial.new()
## Where each nation's workshop stands, worked out once for a world.
var _spots := {}


func _init() -> void:
	_stone.shader = preload("res://addons/world_generator/view3d/prop.gdshader")
	_glass.shader = preload("res://addons/world_generator/view3d/bogarite.gdshader")
	_light.shader = preload("res://addons/world_generator/view3d/glow.gdshader")
	_shrines = _add(_shrine_mesh(), _stone)
	_beds = _add(_bed_mesh(), _stone)
	# After the ink, so no lines of the land behind run across the crystal.
	_facets.shader = preload("res://addons/world_generator/view3d/crystal.gdshader")
	_facets.set_shader_parameter("sides", WGCrystalMeshes.sides())
	_facets.render_priority = 101
	_spires = _add(WGCrystalMeshes.spire(), _facets)
	_rays.shader = preload("res://addons/world_generator/view3d/crystal_light.gdshader")
	_rays.render_priority = 102
	_sunlight = _add(WGCrystalMeshes.light(), _rays)
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 24
	ball.rings = 12
	_balls = _add(ball, _glass)
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2, 2)
	_glows = _add(sheet, _light)
	_liquid.shader = preload("res://addons/world_generator/view3d/tank.gdshader")
	for tier in WGBuildingMeshes.TOWERS.size():
		_towers.append(_add(WGBuildingMeshes.tower(tier), _stone))
	_refineries = _add(WGBuildingMeshes.refinery(), _stone)
	_assemblies = _add(WGBuildingMeshes.assembly(), _stone)
	_storages = _add(WGBuildingMeshes.storage(), _stone)
	_claws = _add(WGBuildingMeshes.claw(), _stone)
	_hoards = _add(WGBuildingMeshes.hoard(), _stone)
	_hoops = _add(WGBuildingMeshes.hoop(), _stone)
	_tanks = _add(WGBuildingMeshes.tube(), _liquid)
	_flags = _add(_flag_mesh(), _stone)


func _add(mesh: Mesh, material: Material) -> MultiMesh:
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
	return m


## Copies the view's settings and sets every landmark to its size for this distance.
func refresh(sketch: bool) -> void:
	dirty = false
	moving = false
	working = false
	if world == null or terrain.relief == null:
		return
	for key in ["shape_map", "light_map", "world_size", "cells", "eye", "height_scale", "haze", "show_water", "submerged", "murk"]:
		for m: ShaderMaterial in materials():
			m.set_shader_parameter(key, terrain.shared(key))
	_glass.set_shader_parameter("sketch", sketch)
	_liquid.set_shader_parameter("sketch", sketch)
	_facets.set_shader_parameter("sketch", sketch)
	var shrines := PackedFloat32Array()
	var beds := PackedFloat32Array()
	var spires := PackedFloat32Array()
	var sunlight := PackedFloat32Array()
	var balls := PackedFloat32Array()
	var glows := PackedFloat32Array()
	var tanks := PackedFloat32Array()
	var hoops := PackedFloat32Array()
	var claws := PackedFloat32Array()
	var flags := PackedFloat32Array()
	var towers: Array[PackedFloat32Array] = []
	for tier in _towers.size():
		towers.append(PackedFloat32Array())
	var refineries := PackedFloat32Array()
	var assemblies := PackedFloat32Array()
	var storages := PackedFloat32Array()
	var hoards := PackedFloat32Array()
	var layer := terrain.relief.layer
	for c in world.crystals:
		if c.layer != layer or fog and fog.hides(Vector2(c.pos), layer):
			continue
		var at := _ground(c.pos)
		var far := terrain.camera.position.distance_to(at)
		moving = moving or far < ALIVE
		var r := CRYSTAL * _growth(far) * (1.25 if c.kind == "deep" else 1.0)
		var full := clampf(bogarite.power_of(c.id) / maxf(c.power, 1.0), 0.0, 1.0) if bogarite else 1.0
		var mined: bool = bogarite != null and bogarite.towers.has(c.id)
		_put(beds, at, Vector3.ZERO, r, Vector4(1.0, 1.0, c.id * 2.4, 0.0), Color.WHITE)
		for i: int in SPIRES[c.kind]:
			_put_spire(spires, at, WGCrystalMeshes.placed(i, r, c.id * 1.7, mined), Vector2(full, i * 1.9 + c.id))
		var high := 1.2 if mined else 2.4
		_put(glows, at, Vector3(0, r * high, 0), r * (2.4 + high), Vector4(0, 0, (0.06 + 0.22 * full) * (1.0 if layer < 0 else 1.9), 0), color)
		if layer < 0 and not terrain.submerged:
			var tip := WGCrystalMeshes.placed(0, r, c.id * 1.7, mined) * WGCrystalMeshes.TIP
			_put(sunlight, at, Vector3.ZERO, r * (0.45 if mined else 1.0), Vector4(tip.x, tip.z, 0.45 + 0.55 * full, c.id), Color.WHITE)
		var who: int = nodes.owner_of(c.id) if nodes else -1
		if who >= 0:
			_put(flags, at, Vector3(r * 2.6, 0, 0), r / CRYSTAL, Vector4(1.0, 1.0, 0.0, 0.0), colors[who % colors.size()])
		if bogarite and bogarite.towers.has(c.id):
			var tier: int = mini(bogarite.towers[c.id].tier, _towers.size() - 1)
			working = working or far < ALIVE
			_put_tower(c.id, tier, at, r / CRYSTAL, full, [towers[tier], hoops, tanks, balls, glows])
	var parts := {"refinery": refineries, "assembly": assemblies, "storage": storages, "claws": claws, "tanks": tanks, "balls": balls, "glows": glows, "shrine": shrines}
	var match_on: bool = towns != null and towns.exists() and bogarite != null and bogarite.matched
	if match_on:
		for t: Dictionary in towns.towns:
			if WGWorld.layer_of(t.home) != layer or t.player >= bogarite.nations.size():
				continue
			for b: Dictionary in t.buildings:
				var what: String = towns.kinds[b.kind].get("liquid", "")
				if b.done < 1.0 or b.get("ruin", false) or what in ["", "tower"] or fog and not fog.knows(t.player, b):
					continue
				var at := terrain.to_world(b.at, true)
				var far := terrain.camera.position.distance_to(at)
				_put_works(what, t.player, at, b.turn, clampf(far / NEAR, 1.0, WGTowns3D.MOST), far, parts)
	if layer <= 0:
		for s in world.shrines if not match_on else []:
			if s.get("layer", -1) != layer:
				continue
			var at := _ground(s.pos)
			var far := terrain.camera.position.distance_to(at)
			_put_shrine(s.player, at, 0.0, SHRINE * _growth(far), far, parts)
			if bogarite and s.player < bogarite.nations.size():
				_put_workshop(s, parts)
		if layer < 0 and dragon and dragon.exists() and not dragon.nations.is_empty() and not (fog and fog.hides(dragon.lair, layer)):
			_put_lair([hoards, balls, glows])
	var pairs: Array[Array] = [[_shrines, shrines], [_beds, beds], [_spires, spires], [_sunlight, sunlight], [_balls, balls], [_glows, glows], [_tanks, tanks], [_hoops, hoops],
			[_hoards, hoards], [_flags, flags], [_claws, claws], [_refineries, refineries], [_assemblies, assemblies], [_storages, storages]]
	for tier in _towers.size():
		pairs.append([_towers[tier], towers[tier]])
	for pair in pairs:
		var m: MultiMesh = pair[0]
		var rows: PackedFloat32Array = pair[1]
		var n := rows.size() / 20
		if m.instance_count < n:
			m.instance_count = n + 32
		m.visible_instance_count = n
		if n > 0:
			rows.resize(m.instance_count * 20)
			m.buffer = rows


func materials() -> Array[ShaderMaterial]:
	return [_stone, _glass, _light, _liquid, _facets, _rays]


## The dragon's bed, with the spheres it was paid, and the fire it breathes while it collects.
func _put_lair(rows: Array) -> void:
	var at := terrain.to_world(dragon.lair, true)
	var far := terrain.camera.position.distance_to(at)
	var s := WGVisitors.growth(far)
	_put(rows[0], at, Vector3.ZERO, s, Vector4(1.0, 1.0, 0.6, 0.0), Color.WHITE)
	for i in mini(dragon.hoard.spheres, 12):
		var way := i * 2.4 + 0.5
		var off := Vector3(cos(way) * (56.0 + 6.0 * (i % 3)), 8.0 - 2.0 * (i % 3), sin(way) * (56.0 + 6.0 * (i % 3))) * s
		_put(rows[1], at, off, 5.0 * s, Vector4(off.x, off.z, 0.6, i * 1.7), color)
		_put(rows[2], at, off, 15.0 * s, Vector4(off.x, off.z, 0.35, 0), color)
	moving = moving or far < ALIVE
	var now := dragon.whereabouts()
	if now.breath <= 0.02 or visitors == null:
		return
	working = true
	var mouth := visitors.spot_of("dragon")
	if mouth == Vector3.INF:
		return
	var size := 0.0
	for v in visitors.shown:
		if v.key == "dragon":
			size = v.size
	var ahead := Vector3(-sin(now.yaw), 0, -cos(now.yaw))
	mouth += ahead * size * 1.5 + Vector3(0, size * 0.35, 0)
	var target := mouth + ahead * size * 2.6
	target.y = terrain.surface_height(Vector2(target.x, target.z)) + 4.0
	for i in 22:
		var t := fposmod(clock * 1.1 + i / 22.0, 1.0)
		var p := mouth.lerp(target, t) + Vector3(sin(i * 5.1 + clock * 7.0), cos(i * 3.7 + clock * 6.0), sin(i * 2.3)) * size * 0.16 * t
		var above := p.y - terrain.surface_height(Vector2(p.x, p.z), true)
		_put(rows[2], Vector3(p.x, 0, p.z), Vector3(0, above, 0), size * (0.16 + 0.62 * t), Vector4(0, 0, now.breath * (1.0 - 0.55 * t), 0), Color("#ffd27a").lerp(Color("#ff5a1e"), t))


## A tower over a crystal. While there is power left it works in rounds: the hoop spins up the column,
## the liquid follows, and the ball on top lights up.
func _put_tower(id: int, tier: int, at: Vector3, s: float, full: float, rows: Array) -> void:
	var t := WGBuildingMeshes.TOWERS[tier]
	var turn := id * 1.3
	var round := fposmod(clock + id * 2.3, ROUND) / ROUND
	var pull := smoothstep(0.18, 0.42, round) * (1.0 - smoothstep(0.66, 0.92, round)) if full > 0.02 else 0.0
	_put(rows[0], at, Vector3.ZERO, s, Vector4(1.0, 1.0, turn, 0.0), Color.WHITE)
	var foot := WGBuildingMeshes.tube_foot(tier) * s
	var level := (0.25 + 0.65 * pull) if full > 0.02 else 0.12
	_put_tank(rows[2], at, Vector3(0, foot, 0), t.tube * s, t.tall * s, level, id, pull)
	for i in 1 + tier / 2:
		var high: float = foot + t.tall * s * (0.10 + 0.78 * fposmod(pull * (1.0 - 0.35 * i) + 0.12 * i, 1.0))
		_put(rows[1], at, Vector3(0, high, 0), (t.tube + 3.4 - i * 0.9) * s, Vector4(1.0, 1.0, _spin(id) * (-1.0 if i else 1.0), 0.0), Color.WHITE)
	var top := Vector3(0, WGBuildingMeshes.tower_ball(tier) * s, 0)
	_put(rows[3], at, top, t.ball * s, Vector4(0, 0, 0.6 if full > 0.02 else 0.15, id), color)
	_put(rows[4], at, top, t.ball * s * (3.0 + 1.6 * pull), Vector4(0, 0, 0.22 + 0.7 * pull, 0), color)
	_put(rows[4], at, Vector3(0, foot + t.tall * s * 0.5, 0), t.tall * s * 0.8, Vector4(0, 0, 0.04 + 0.2 * pull, 0), color)
	# Drops of magic that climb from the crystals into the pipe.
	if pull > 0.0:
		for i in 3:
			var climb := fposmod(clock * 0.55 + i / 3.0, 1.0)
			_put(rows[3], at, Vector3(0, lerpf(9.0, 23.0, climb) * s, 0), (1.5 - 0.6 * climb) * s * pull, Vector4(0, 0, 1.0, i), color.lightened(0.2))
	if WGBuildingMeshes.POSTS.has(tier):
		var post: Vector3 = WGBuildingMeshes.POSTS[tier]
		for i in 4:
			# The shader turns the building the other way round than Vector3.rotated().
			var off := Vector3(cos(TAU * i / 4.0) * post.x, post.y, sin(TAU * i / 4.0) * post.x).rotated(Vector3.UP, -turn) * s
			_put(rows[3], at, off, post.z * s, Vector4(off.x, off.z, 0.6 if full > 0.02 else 0.15, i + id), color)
			_put(rows[4], at, off, post.z * s * 3.0, Vector4(off.x, off.z, 0.15 + 0.35 * pull, 0), color)


## The shrine with the spheres that were laid on it.
func _put_shrine(player: int, at: Vector3, turn: float, tall: float, far: float, rows: Dictionary) -> void:
	_put(rows.shrine, at, Vector3.ZERO, tall, Vector4(1.0, 1.0, turn, 0.0), Color.WHITE)
	var laid: int = bogarite.nations[player].shrine if bogarite and player < bogarite.nations.size() else 0
	moving = moving or (laid > 0 and far < ALIVE)
	for i in mini(laid, SOCKETS.size()):
		var off := (SOCKETS[i] * tall).rotated(Vector3.UP, -turn)
		_put(rows.balls, at, off, SOCKET_BALL * tall, Vector4(off.x, off.z, 0.6, i * 2.0), color)
		_put(rows.glows, at, off, SOCKET_BALL * tall * 3.6, Vector4(off.x, off.z, 0.55, 0), color)


## Refinery, orb assembly and orb storage of one nation around its shrine, on maps without towns.
func _put_workshop(shrine: Dictionary, rows: Dictionary) -> void:
	if not _spots.has(shrine.player):
		_spots[shrine.player] = WGBogarite.workshop_spots(world, shrine)
	var far := terrain.camera.position.distance_to(_ground(shrine.pos))
	var s := _growth(far)
	for i in 3:
		var flat: Vector2 = _spots[shrine.player][i]
		if s > 1.0:
			# From far away they grow like everything else, so they move apart as well.
			var middle := Vector2(shrine.pos) + Vector2(0.5, 0.5)
			flat = (middle + (flat - middle) * s).clamp(Vector2.ONE, Vector2.ONE * (world.size - 1))
		_put_works(["refinery", "assembly", "storage"][i], shrine.player, terrain.to_world(flat, true), 0.0, s, far, rows)


## One building of the works. They show the power of the nation, the sphere under way and the spheres in stock.
func _put_works(what: String, player: int, at: Vector3, turn: float, s: float, far: float, rows: Dictionary) -> void:
	if what == "shrine":
		_put_shrine(player, at, turn, TOWN_SHRINE * s, far, rows)
		return
	if not rows.has(what):
		return
	var n := bogarite.nations[player]
	var busy: bool = n.distilling > 0.0
	moving = moving or far < ALIVE
	working = working or far < ALIVE
	var done: float = 1.0 - n.distilling / maxf(bogarite.rule("distill_seconds"), 0.001) if busy else 0.0
	_put(rows[what], at, Vector3.ZERO, s, Vector4(1.0, 1.0, turn, 0.0), Color.WHITE)
	var out := func(off: Vector3) -> Vector3: return off.rotated(Vector3.UP, -turn) * s
	match what:
		"refinery":
			# It fills up with gathered power, and boils it down.
			var tank := WGBuildingMeshes.TANK
			var level := clampf(n.power / maxf(n.get("cap", 0.0) if bogarite.matched else bogarite.rule("sphere_power"), 1.0), 0.0, 1.0) * 0.9
			if busy and not bogarite.matched:
				level = maxf(level, 0.9 * (1.0 - done))
			var boils: bool = busy or bogarite.matched and n.power > 0.0
			_put_tank(rows.tanks, at, Vector3(0, tank.foot, 0) * s, tank.radius * s, tank.tall * s, level, player, 1.0 if boils else 0.0)
			var side := WGBuildingMeshes.SIDE_TANK
			_put_tank(rows.tanks, at, out.call(side.at), side.radius * s, side.tall * s, 0.25 + 0.6 * sin((done if busy else fposmod(clock * 0.05, 1.0) * float(boils)) * PI), player + 3.0, 0.5 if boils else 0.0)
			_put(rows.glows, at, Vector3(0, tank.foot + tank.tall * 0.5, 0) * s, tank.tall * s, Vector4(0, 0, (0.15 + 0.35 * float(boils)) * minf(level + 0.3, 1.0), 0), color)
			var fire: Vector3 = out.call(Vector3(0, 7.0, 13.0))
			var flicker := 0.8 + 0.2 * sin(clock * 11.0) * sin(clock * 7.3)
			_put(rows.glows, at, fire, 12.0 * s, Vector4(fire.x, fire.z, (0.75 if boils else 0.3) * flicker, 0), Color(1.0, 0.5, 0.15))
		"assembly":
			# The claw sets down an empty orb, it fills, and the claw takes it away.
			var cup := WGBuildingMeshes.CUP
			var lift := WGBuildingMeshes.LIFT
			var claw := lift
			if busy:
				claw = lift * maxf(maxf(1.0 - smoothstep(0.02, 0.12, done), smoothstep(0.16, 0.24, done) * (1.0 - smoothstep(0.82, 0.89, done))), smoothstep(0.92, 1.0, done))
				var orb := lift * maxf(1.0 - smoothstep(0.02, 0.12, done), smoothstep(0.92, 1.0, done))
				var filled := 0.62 * smoothstep(0.26, 0.80, done)
				_put(rows.balls, at, Vector3(0, cup + orb, 0) * s, WGBuildingMeshes.ORB * s, Vector4(0, 0, filled, player), color)
				_put(rows.glows, at, Vector3(0, cup + orb, 0) * s, WGBuildingMeshes.ORB * 3.2 * s, Vector4(0, 0, 0.08 + 0.8 * filled, 0), color)
				if done > 0.25 and done < 0.81:
					var foot := cup + WGBuildingMeshes.ORB * 0.9
					_put_tank(rows.tanks, at, Vector3(0, foot, 0) * s, 0.75 * s, (WGBuildingMeshes.SPOUT + 1.0 - foot) * s, 1.0, clock * 3.0, 1.0)
			_put(rows.claws, at, Vector3(0, cup + claw, 0) * s, s, Vector4(1.0, 1.0, turn, 0.0), Color.WHITE)
			for x: float in [-8.4, 8.4]:
				var lamp: Vector3 = out.call(Vector3(x, 22.4, 3.4))
				_put(rows.glows, at, lamp, 6.0 * s, Vector4(lamp.x, lamp.z, 0.45, 0), Color(1.0, 0.72, 0.35))
		"storage":
			for i in mini(n.spheres, WGBuildingMeshes.RACK.size()):
				var off: Vector3 = out.call(WGBuildingMeshes.RACK[i])
				_put(rows.balls, at, off, WGBuildingMeshes.RACK_BALL * s, Vector4(off.x, off.z, 0.6, i * 2.0), color)
				_put(rows.glows, at, off, WGBuildingMeshes.RACK_BALL * 3.0 * s, Vector4(off.x, off.z, 0.4, 0), color)
			var light: Vector3 = out.call(Vector3(-11.6, 24.4, 9.6))
			_put(rows.glows, at, light, 7.0 * s, Vector4(light.x, light.z, 0.45, 0), Color(1.0, 0.72, 0.35))


func _spin(id: int) -> float:
	return fposmod(clock * 1.4 + id, TAU)


func _put_tank(rows: PackedFloat32Array, at: Vector3, off: Vector3, r: float, tall: float, level: float, phase: float, boil: float) -> void:
	rows.append_array([r, 0.0, 0.0, at.x + off.x, 0.0, tall, 0.0, off.y, 0.0, 0.0, r, at.z + off.z,
		color.r, color.g, color.b, boil, off.x, off.z, level, phase])


func _ground(cell: Vector2i) -> Vector3:
	return terrain.to_world(Vector2(cell) + Vector2(0.5, 0.5), true)


func _growth(far: float) -> float:
	return clampf(far / NEAR, 1.0, MOST)


func _put(rows: PackedFloat32Array, at: Vector3, off: Vector3, s: float, custom: Vector4, tint: Color) -> void:
	# The shaders add the height of the ground.
	rows.append_array([s, 0.0, 0.0, at.x + off.x, 0.0, s, 0.0, off.y, 0.0, 0.0, s, at.z + off.z,
		tint.r, tint.g, tint.b, 1.0, custom.x, custom.y, custom.z, custom.w])


## The banner beside a node that somebody controls, in their color.
static func _flag_mesh() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.limb(Vector3(0, -4, 0), Vector3(0, 46, 0), 0.9, Color("#8a8078"), 6)
	for side: float in [-1.0, 1.0]:
		var face := Vector3.BACK * side
		var z := 0.2 * side
		m.quad(Vector3(0, 45, z), Vector3(18, 45, z), Vector3(18, 25, z), Vector3(0, 25, z), Color.WHITE, face)
		m.triangle(Vector3(0, 25, z), Vector3(18, 25, z), Vector3(9, 19, z), face, face, face, Color.WHITE)
	return m.mesh()


func _put_spire(rows: PackedFloat32Array, at: Vector3, put: Transform3D, state: Vector2) -> void:
	var b := put.basis
	var o := put.origin
	rows.append_array([b.x.x, b.y.x, b.z.x, at.x + o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, at.z + o.z,
		color.r, color.g, color.b, 1.0, o.x, o.z, state.x, state.y])


## The rough stone that crystals grow out of.
static func _bed_mesh() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.shadow(2.0, 1.4)
	m.blob(Vector3(0, -0.05, 0), Vector3(1.9, 0.42, 1.7), Color("#5c5560"), 0.3, 9)
	for i in 6:
		var way := Vector3(cos(i * 1.05), 0, sin(i * 1.05))
		m.blob(way * 1.75 + Vector3(0, 0.12, 0), Vector3(0.42, 0.34 + 0.12 * (i % 3), 0.36), Color("#6d6670") if i % 2 else Color("#4f4954"), 0.35)
	return m.mesh()


## Steps, an altar with three hollows, and a pointed arch of rough stone behind it.
static func _shrine_mesh() -> ArrayMesh:
	var m := WGPropMeshes.new()
	var stone := Color("#7a8178")
	var dark := Color("#5b615b")
	m.shadow(0.5, 0.8)
	m.cone(Vector3(0, -0.25, 0), 0.62, 0.60, 0.31, dark, 10, 0.05)
	m.cone(Vector3(0, 0.06, 0), 0.50, 0.48, 0.08, stone, 10, 0.05)
	_block(m, Vector3(0, 0.22, 0.17), Vector3(0.36, 0.09, 0.10), dark)
	_block(m, Vector3(0, 0.30, 0.17), Vector3(0.40, 0.02, 0.13), stone)
	# The arch: four blocks up each side, then two leaning halves that meet in a point.
	for side: float in [-1.0, 1.0]:
		for i in 4:
			_block(m, Vector3(side * 0.33, 0.20 + i * 0.125, -0.14), Vector3(0.075 + 0.008 * (i % 2), 0.060, 0.085 - 0.006 * (i % 2)), stone if (i + int(side)) % 2 else Color("#6a716a"))
		m.limb(Vector3(side * 0.33, 0.66, -0.14), Vector3(side * 0.20, 0.86, -0.14), 0.085, stone, 4)
		m.limb(Vector3(side * 0.21, 0.85, -0.14), Vector3(0, 0.99, -0.14), 0.082, Color("#6a716a"), 4)
	for i in 3:
		m.cone(Vector3(SOCKETS[i].x, 0.315, SOCKETS[i].z), 0.075, 0.06, 0.02, Color("#4a3a55"), 8)
	return m.mesh()


static func _block(m: WGPropMeshes, middle: Vector3, half: Vector3, tint: Color) -> void:
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var out := Vector3.ZERO
			out[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = half[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = half[(axis + 2) % 3]
			var c := middle + out * half[axis]
			m.quad(c - u - v, c + u - v, c + u + v, c - u + v, tint, out)
