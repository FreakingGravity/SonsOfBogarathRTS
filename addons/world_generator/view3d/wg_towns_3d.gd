@tool
class_name WGTowns3D
extends Node3D
## Draws the towns in the 3D view: buildings, places to gather at, border stones, the paths of supply
## lines, and every villager with what it carries. Set towns and world to show them, and call changed()
## after something was built.

## A villager is drawn this many metres tall and wide, much larger than life, like the animals.
const VILLAGER := 13.0
const NODE := 27.0
const STONE := 17.0
## Up to this distance buildings have their real size, and they never grow larger than this many times.
const NEAR := 1300.0
const MOST := 1.9
## Within this distance villagers have the finer model. Beyond GONE they aren't drawn.
const CLOSE := 520.0
const GONE := 4200.0
const FINE := 40
const COARSE := 20
const FIRE := Color("#ff9a3c")
const GEAR: PackedStringArray = ["clubs", "slings", "shields", "sneaks", "ragers", "drums", "chief"]
## Height of an army's banner up close, in metres.
const BANNER := 34.0

## The fine models are ready.
signal built

var terrain: WGTerrain3D
var world: WGWorld:
	set(w):
		world = w
		_edges.clear()
var towns: WGTowns: set = _set_towns
## One for each nation.
var colors: Array[Color] = [Color.WHITE]
var clock := 0.0
var dirty := true
## True while time passes and there are villagers close enough to see them move.
var moving := false
var running := false
## A building in the player's hand: { kind, cell, fits }, or {}.
var ghost := {}
## A villager in the player's hand: { player, id, cell }, or {}.
var held := {}
## The villagers on show, for picking: { player, id, at (Vector3), tall }.
var seen: Array[Dictionary] = []
## The armies of the nations, or null.
var armies: WGArmies:
	set(a):
		armies = a
		dirty = true
## The armies on show, for picking: { player, id, at, tall }.
var seen_armies: Array[Dictionary] = []

var _look := ShaderMaterial.new()
var _skin := ShaderMaterial.new()
var _light := ShaderMaterial.new()
var _many := {}
var _still := {}
var _sorted_at := Vector3.INF
var _task := -1
var _made: Array = []
## Borders and supply lines by nation, and how many buildings stood when they were drawn up.
var _edges := {}
var _lines := {}
var _stood := -1


func _init() -> void:
	_look.shader = preload("res://addons/world_generator/view3d/prop.gdshader")
	_skin.shader = preload("res://addons/world_generator/view3d/creature.gdshader")
	_light.shader = preload("res://addons/world_generator/view3d/glow.gdshader")
	for id in ["food", "wood", "stone", "kelp", "coral"]:
		_add("node_" + id, WGTownMeshes.source(id), _look)
	for good in WGTowns.GOODS:
		_add("heap_" + good, WGTownMeshes.heap(good), _look)
		_add("load_" + good, WGCreatureMesh.mesh_of(WGTownMeshes.bundle(good)), _skin)
	_add("site", WGTownMeshes.site(), _look)
	_add("stone", WGTownMeshes.border_stone(), _look)
	_add("rag", WGTownMeshes.rag(), _look)
	_add("pebble", WGTownMeshes.pebble(), _look)
	_add("band", WGCreatureMesh.mesh_of(WGTownMeshes.headband()), _skin)
	_add("sledge", WGCreatureMesh.mesh_of(WGTownMeshes.sledge()), _skin)
	_add("club", WGCreatureMesh.mesh_of(WGTownMeshes.club()), _skin)
	for kind in GEAR:
		_add("gear_" + kind, null, _skin)
	_add("pole", WGBattleMeshes.banner_pole(), _look)
	_add("cloth", WGBattleMeshes.banner_cloth(), _look)
	_add("far", null, _skin)
	_add("near", null, _skin)
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2, 2)
	_add("glow", sheet, _light)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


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


func _set_towns(t: WGTowns) -> void:
	towns = t
	_edges.clear()
	ghost = {}
	held = {}
	if t:
		for kind: String in t.kinds:
			if not _many.has("house_" + kind):
				_add("house_" + kind, WGTownMeshes.building(kind), _look)
		if _task < 0 and _many.far.mesh == null and t.exists():
			_task = WorkerThreadPool.add_task(_sculpt)
	dirty = true


func _sculpt() -> void:
	var made := [WGTownMeshes.goblin(COARSE), WGTownMeshes.goblin(FINE)]
	for kind in GEAR:
		made.append(WGBattleMeshes.gear(kind))
	_made = made
	_on_sculpted.call_deferred()


func _on_sculpted() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_many.far.mesh = WGCreatureMesh.mesh_of(_made[0])
	_many.near.mesh = WGCreatureMesh.mesh_of(_made[1])
	for i in GEAR.size():
		_many["gear_" + GEAR[i]].mesh = WGCreatureMesh.mesh_of(_made[2 + i])
	_made = []
	dirty = true
	built.emit()


func materials() -> Array[ShaderMaterial]:
	return [_look, _skin, _light]


## Where plants should not grow: buildings, and the places to gather at around the towns.
func clearings() -> PackedVector2Array:
	var out := PackedVector2Array()
	if towns == null or world == null:
		return out
	var reach := 900.0 / world.cell_meters()
	for t in towns.towns:
		for b: Dictionary in t.buildings:
			out.append(b.at)
	for cell: Vector2i in towns.nodes():
		var spot := Vector2(cell) + Vector2(0.5, 0.5)
		if towns.towns.any(func(t): return spot.distance_to(t.buildings[0].at) < reach):
			out.append(spot)
	return out


func refresh(sketch: bool) -> void:
	moving = false
	if towns == null or world == null or terrain.relief == null or not towns.exists():
		return
	visible = terrain.relief.layer < 0
	if not visible:
		return
	for key in ["shape_map", "light_map", "world_size", "cells", "eye", "height_scale", "haze", "show_water", "submerged", "murk"]:
		for m in materials():
			m.set_shader_parameter(key, terrain.shared(key))
	_skin.set_shader_parameter("sketch", sketch)
	_skin.set_shader_parameter("clock", clock)
	var eye := terrain.camera.position
	if dirty or eye.distance_to(_sorted_at) > 15.0 + absf(terrain.eye().y) * 0.05:
		_sorted_at = eye
		_put_places(eye)
	dirty = false
	_put_villagers(eye)


## Everything that stands still.
func _put_places(eye: Vector3) -> void:
	var rows := {}
	for key: String in _many:
		if not key in ["near", "far", "band", "sledge", "club", "glow", "pole", "cloth"] and not key.begins_with("load_") and not key.begins_with("gear_"):
			rows[key] = PackedFloat32Array()
	for cell: Vector2i in towns.nodes():
		var at := _ground(Vector2(cell) + Vector2(0.5, 0.5))
		var far := eye.distance_to(at)
		if far > GONE:
			continue
		var n := towns.node(cell)
		if n.left <= 0:
			continue
		var s: float = NODE * clampf(far / NEAR, 1.0, 1.5) * (0.6 + 0.4 * n.left / maxf(n.amount, 1.0))
		_put(rows["node_" + (n.id if rows.has("node_" + n.id) else "food")], at, Vector3.ZERO, s, WGHash.unit(93, cell.x, cell.y) * 1.2 - 0.6)
	_draw_up_borders()
	for t in towns.towns:
		var color: Color = colors[t.player % colors.size()]
		var home := _ground(t.buildings[0].at)
		for b: Dictionary in t.buildings:
			var at := _ground(b.at)
			var s := clampf(eye.distance_to(at) / NEAR, 1.0, MOST)
			var r := float(towns.kinds[b.kind].radius)
			if b.done < 1.0:
				_put(rows.site, at, Vector3.ZERO, r * s, b.turn)
				if b.done > 0.0:
					# It grows out of the ground while they work on it.
					_put(rows["house_" + b.kind], at, Vector3.ZERO, s, b.turn, Color(0.9, 0.86, 0.8), 0.12 + 0.88 * b.done)
				continue
			_put(rows["house_" + b.kind], at, Vector3.ZERO, s, b.turn)
			if b.kind == "totem" or b == t.buildings[0]:
				var side := Vector3(-r * 0.86, 0, r * 0.3) * s
				_put(rows.stone, at + side, Vector3.ZERO, 24.0 * s, 0.0)
				_put(rows.rag, at + side, Vector3.ZERO, 24.0 * s, 0.0, color)
			_put_heaps(rows, at, s, b, t)
		if eye.distance_to(home) > GONE * 1.6:
			continue
		for spot: Vector2 in _edges[t.player]:
			var at := _ground(spot)
			var s := STONE * clampf(eye.distance_to(at) / 900.0, 1.0, 2.2)
			var turn := WGHash.unit(94, int(spot.x * 7.0), int(spot.y * 7.0)) * 0.9 - 0.45
			_put(rows.stone, at, Vector3.ZERO, s, turn)
			_put(rows.rag, at, Vector3.ZERO, s, turn, color)
		if eye.distance_to(home) < GONE:
			for line in _lines[t.player]:
				_put_path(rows.pebble, line.path, eye)
	if ghost:
		var tint := Color(1.05, 1.7, 0.85) if ghost.fits else Color(1.5, 0.5, 0.42)
		_put(rows["house_" + ghost.kind], _ground(ghost.cell), Vector3(0, 3.0, 0), 1.0, 0.0, tint)
		_put(rows.site, _ground(ghost.cell), Vector3.ZERO, float(towns.kinds[ghost.kind].radius), 0.0, tint)
	for key: String in rows:
		_fill(key, rows[key])


## Borders and supply lines only change when a building is finished.
func _draw_up_borders() -> void:
	var stood := 0
	for t in towns.towns:
		stood += t.buildings.filter(func(b): return b.done >= 1.0).size()
	if stood == _stood and _edges.size() == towns.towns.size():
		return
	_stood = stood
	for t in towns.towns:
		_edges[t.player] = towns.border(t.player)
		_lines[t.player] = towns.supply_lines(t.player)


## What lies at a camp or at the hearth, in heaps that grow with it.
func _put_heaps(rows: Dictionary, at: Vector3, s: float, b: Dictionary, t: Dictionary) -> void:
	var first: bool = b == t.buildings[0]
	if not first and not towns.kinds[b.kind].get("drop", false):
		return
	for i in 3:
		var good := WGTowns.GOODS[i]
		var much: float = t.goods[good] if first else b.store.get(good, 0.0)
		if much < 1.0:
			continue
		var spot := Vector3(-19.0 + 9.5 * i, 1.8, 16.0 + 4.0 * float(i == 1)) if first else Vector3(-6.6 + 6.6 * i, 0.8, 1.0)
		_put(rows["heap_" + good], at, spot * s, lerpf(2.4, 6.4 if first else 4.6, clampf(sqrt(much / 300.0), 0.0, 1.0)) * s, 0.3 * i)


## Flat stones along both sides of a trodden path.
func _put_path(rows: PackedFloat32Array, path: PackedVector2Array, eye: Vector3) -> void:
	var m := world.cell_meters()
	var gone := 26.0
	for i in path.size() - 1:
		var from := path[i]
		var way := path[i + 1] - from
		var long := way.length() * m
		if long < 0.01:
			continue
		var side := Vector2(-way.y, way.x).normalized() * 5.0 / m
		while gone < long:
			var k := int(gone / 13.0)
			var spot := from + way * (gone / long)
			for out: float in [-1.0, 1.0]:
				var wobble := WGHash.unit(95, k, i, int(out) + 1)
				var at := _ground(spot + side * out * (0.8 + 0.5 * wobble))
				_put(rows, at, Vector3(0, 0.3, 0), (1.5 + 1.0 * wobble) * clampf(eye.distance_to(at) / 700.0, 1.0, 2.0), wobble * TAU)
			gone += 13.0
		gone -= long


## Everything that moves.
func _put_villagers(eye: Vector3) -> void:
	seen.clear()
	var rows := {}
	for key in ["near", "far", "band", "sledge", "club", "glow", "load_food", "load_wood", "load_stone", "pole", "cloth"]:
		rows[key] = PackedFloat32Array()
	for kind in GEAR:
		rows["gear_" + kind] = PackedFloat32Array()
	_put_armies(rows, eye)
	for t in towns.towns:
		var home := _ground(t.buildings[0].at)
		var away := eye.distance_to(home)
		var fire := (0.62 + 0.12 * sin(clock * 9.0 + t.player) * sin(clock * 5.3)) * (0.5 if t.hungry else 1.0)
		var s := clampf(away / NEAR, 1.0, MOST)
		rows.glow.append_array([26.0 * s, 0.0, 0.0, home.x, 0.0, 26.0 * s, 0.0, 7.0 * s, 0.0, 0.0, 26.0 * s, home.z, FIRE.r, FIRE.g, FIRE.b, 1.0, 0.0, 0.0, fire, 0.0])
		moving = moving or (running and away < GONE + 1500.0)
		var color: Color = colors[t.player % colors.size()]
		for v: Dictionary in t.folk:
			var lifted: bool = held.get("id", -1) == v.id and held.player == t.player
			var cell: Vector2 = held.cell if lifted else towns.place_of(v)
			# Raiders can be far from home, so everybody is measured alone.
			if eye.distance_to(terrain.to_world(cell)) > GONE + 400.0:
				continue
			moving = moving or running
			var spot := _ground(cell)
			spot.y = terrain.surface_height(Vector2(spot.x, spot.z), true)
			var far := eye.distance_to(spot)
			if far > GONE:
				continue
			var size := VILLAGER * clampf(pow(far / 600.0, 0.9), 1.0, 1.8) * (0.93 + 0.14 * WGHash.unit(v.id, 96, t.player))
			var walks: bool = not v.path.is_empty() and v.was != v.at
			var fights: bool = not walks and not v.foe.is_empty()
			var works: bool = v.phase == "work" and (v.arm == "" or v.job.do == "train")
			var pace := 0.75 if walks else (0.45 if works else 0.0)
			var stride: float = v.gone / (size * 0.62) if walks else (clock * 1.3 if works else 0.0)
			var yaw: float = v.yaw + (sin(clock * 0.7 + v.id) * 0.35 if not walks and not works else 0.0)
			if lifted:
				spot.y += 9.0 + sin(clock * 5.0) * 0.8
				pace = 1.0
				stride = clock * 2.2
				yaw = sin(clock * 3.0) * 0.5 + PI
			elif fights:
				# Swings with the whole body.
				pace = 1.0
				stride = clock * 3.0
				yaw += sin(clock * 11.0 + v.id) * 0.45
			elif v.phase == "limp":
				yaw += sin(clock * 6.0) * 0.4
			elif v.phase == "dizzy":
				yaw += clock * 5.0
			var c := cos(yaw) * size
			var n := sin(yaw) * size
			var row := PackedFloat32Array([c, 0.0, n, spot.x, 0.0, size, 0.0, spot.y, -n, 0.0, c, spot.z, 1.0, 1.0, 1.0, 1.0,
				fposmod(stride, 64.0), pace, 0.0, WGHash.unit(v.id, 97)])
			rows["near" if far < CLOSE else "far"].append_array(row)
			seen.append({"player": t.player, "id": v.id, "at": spot, "tall": size * 0.8})
			var band := row.duplicate()
			band[12] = color.r
			band[13] = color.g
			band[14] = color.b
			rows.band.append_array(band)
			if v.arm != "":
				rows.club.append_array(row)
			var hauls: bool = v.job.get("do", "") == "haul"
			if hauls:
				rows.sledge.append_array(row)
			var i := 0
			for good: String in v.load:
				if hauls:
					# On the sledge behind it: backwards, down and without the bob of the back.
					var back := Vector3(n, 0, c) * (0.62 + 0.26 * i)
					var on := row.duplicate()
					on[3] += back.x
					on[7] -= size * 0.17
					on[11] += back.z
					on[17] = 0.0
					rows["load_" + good].append_array(on)
				else:
					rows["load_" + good].append_array(row)
				i += 1
	for key: String in rows:
		_fill(key, rows[key])


## Every army as its chief under a banner, with one goblin for each gang around it.
func _put_armies(rows: Dictionary, eye: Vector3) -> void:
	seen_armies.clear()
	if armies == null or not armies.exists():
		return
	for t in towns.towns:
		var color: Color = colors[t.player % colors.size()]
		for a: Dictionary in t.war.armies:
			var some := armies.fit(a)
			if some.is_empty():
				continue
			var lifted: bool = held.get("army", -1) == a.id and held.player == t.player
			var at := _ground(armies.place_of(a))
			var far := eye.distance_to(at)
			# Banners can be seen from much further away than the goblins under them.
			if far > GONE * 2.2:
				continue
			var walks: bool = not a.path.is_empty() and a.was != a.at
			moving = moving or (running and (walks or far < GONE))
			var tall := BANNER * clampf(pow(far / 700.0, 0.9), 1.0, 5.0)
			_put(rows.pole, at, Vector3(0, 3.0 if lifted else 0.0, 0), tall, 0.0)
			_put(rows.cloth, at, Vector3(0, 3.0 if lifted else 0.0, 0), tall, 0.12 * sin(clock * 2.1 + a.id), color)
			seen_armies.append({"player": t.player, "id": a.id, "at": at, "tall": tall})
			if far > GONE:
				continue
			var grow := clampf(pow(far / 600.0, 0.9), 1.0, 1.8)
			for i in some.size() + 1:
				var kind: String = "chief" if i == 0 else (some[i - 1].kind if some[i - 1].kind in GEAR else "clubs")
				var off := Vector2(0, -9.0) if i == 0 else Vector2(((i - 1) % 3 - 1) * 14.0, 9.0 + 13.0 * ((i - 1) / 3))
				off = off.rotated(-a.yaw) * grow
				var spot := Vector3(at.x + off.x, 0, at.z + off.y)
				spot.y = terrain.surface_height(Vector2(spot.x, spot.z), true)
				var size := VILLAGER * grow * (1.12 if i == 0 else 1.0)
				var yaw: float = a.yaw + (0.0 if walks else sin(clock * 0.6 + i * 2.0) * 0.4)
				var c := cos(yaw) * size
				var n := sin(yaw) * size
				var row := PackedFloat32Array([c, 0.0, n, spot.x, 0.0, size, 0.0, spot.y, -n, 0.0, c, spot.z, 1.0, 1.0, 1.0, 1.0,
					fposmod(a.gone / (size * 0.62) + i * 0.3, 64.0) if walks else 0.0, 0.75 if walks else 0.0, 0.0, WGHash.unit(a.id, 98, i)])
				rows["near" if far < CLOSE else "far"].append_array(row)
				rows["gear_" + kind].append_array(row)
				if i > 0 and kind != "shields" and kind != "sneaks":
					var band := row.duplicate()
					band[12] = color.r
					band[13] = color.g
					band[14] = color.b
					rows.band.append_array(band)


func _ground(cell: Vector2) -> Vector3:
	return terrain.to_world(cell, true)


func _put(rows: PackedFloat32Array, at: Vector3, off: Vector3, s: float, turn: float, tint := Color.WHITE, tall := 1.0) -> void:
	# The shader adds the height of the ground.
	rows.append_array([s, 0.0, 0.0, at.x + off.x, 0.0, s * tall, 0.0, off.y, 0.0, 0.0, s, at.z + off.z,
		tint.r, tint.g, tint.b, 1.0, 1.0, 1.0, turn, 0.0])


func _fill(key: String, rows: PackedFloat32Array) -> void:
	var m: MultiMesh = _many[key]
	var n := rows.size() / 20 if m.mesh else 0
	if m.instance_count < n:
		m.instance_count = n + 32
	m.visible_instance_count = n
	if n > 0:
		rows.resize(m.instance_count * 20)
		m.buffer = rows
