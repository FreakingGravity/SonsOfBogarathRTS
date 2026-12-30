@tool
class_name WGTowns3D
extends Node3D
## Draws the towns in the 3D view: buildings, places to gather at, border stones, the paths of supply
## lines, and every villager with what it carries. Set towns and world to show them, and call changed()
## after something was built.

## A villager is drawn this many metres tall and wide, much larger than life, like the animals.
## How high people fly, in metres.
const FLIGHT := 26.0
const VILLAGER := 13.0
const NODE := 27.0
const STONE := 17.0
## Up to this distance buildings have their real size, and they never grow larger than this many times.
const NEAR := 1300.0
const MOST := 1.9
## Within this distance villagers have the finer model. Beyond GONE they aren't drawn.
const CLOSE := 520.0
const GONE := 4200.0
## Buildings further from a nation's own than this, in metres, change nothing about its border and its city.
const NEIGHBOR := 1100.0
const SHIPS: PackedStringArray = ["air", "dig", "sail", "dive"]
const FIRE := Color("#ff9a3c")
## What flies out of the defenses of a town. Drawn with the villagers, because it moves.
const FLYING: PackedStringArray = ["bolt", "net", "burst"]
## Height of an army's banner up close, in metres.
const BANNER := 34.0

## The people of one more kind can be drawn, see people().
signal built
## A city covers more ground than before. at is its middle in cells, meters how far it reaches.
signal spread(at: Vector2, meters: float)
## The ground was dug level or worn bare in a part of the map, in cells.
signal ground_changed(area: Rect2)

var terrain: WGTerrain3D
var world: WGWorld:
	set(w):
		var same := world != null and w != null and w.final_seed == world.final_seed and w.size == world.size
		world = w
		_edges.clear()
		if same:
			# The island changed. The cities stay on show until it is their turn to be planned again.
			for city: Dictionary in _cities.values():
				city.key = 0
				city.drawn = 0
		else:
			_cities.clear()
var towns: WGTowns: set = _set_towns
## One for each nation.
var colors: Array[Color] = [Color.WHITE]
## Pictures of the flags that are more than one color, by player. Set them with fly().
var flags := {}
var clock := 0.0
var dirty := true
## False while the view has no time to set everything up again. It has to say yes soon, or set dirty.
var may_sort := true
## True while time passes and there are villagers close enough to see them move.
var moving := false
var running := false
## A building in the player's hand: { kind, cell, fits }, or {}.
var _layer := -1
var ghost := {}
## The template on the ground while a building is in the hand: { places, others (see WGTowns.places), streets, kind }, or {}.
var guide := {}
## A villager in the player's hand: { player, id, cell }, or {}.
var held := {}
## The villagers on show, for picking: { player, id, at (Vector3), tall }.
var seen: Array[Dictionary] = []
## The armies of the nations, or null.
var armies: WGArmies:
	set(a):
		armies = a
		_aims.clear()
		if a and a.exists() and not a.defense.told.is_connected(_on_shot):
			a.defense.told.connect(_on_shot)
		dirty = true
## The armies on show, for picking: { player, id, at, tall }.
var seen_armies: Array[Dictionary] = []
## The nation that is looking. Spies of others are only drawn while it has noticed them.
var eyes := 0
## What the player knows. Others only show where they were seen, and whoever moves only while they are. Null shows all.
var fog: WGFog
## The spies on show, for picking: { player, at, tall }.
var seen_spies: Array[Dictionary] = []

## The creatures that the nations made. Whoever has not finished one has goblins. Call dress_up() after a change.
var creatures: WGCreatures

## Leveled places and trodden paths.
var ground := WGTownGround.new()

var _look := ShaderMaterial.new()
var _skin := ShaderMaterial.new()
var _light := ShaderMaterial.new()
var _many := {}
var _nodes := {}
var _still := {}
var _sorted_at := Vector3.INF
var _task := -1
## All kinds of people by the key of their creature, "" for goblins, and the kind of each nation. Nations with the
## same creature share their models.
var _peoples := {}
var _kinds: Array[WGPeople] = []
var _at_work: WGPeople
## Borders and supply lines by nation, and which buildings stood when they were drawn up.
var _edges := {}
var _lines := {}
var _stood := {}
## The animals that armies ride, by id: { spec, mesh }, and the tasks that sculpt them. What a nation has built onto its
## machines, by "player body". Where stars fell: { to, due }.
var _mounts := {}
var _sculpting := {}
var _rigs := {}
var _bursts := {}
## What is drawn of every city: { key, plan, shown (houses, which grows by itself), rows, drawn }.
var _cities := {}
## Whether a city was planned in this frame, and whether another one waits for its turn.
var _planned := false
var _waits := false
var _aims := {}


func _init() -> void:
	_look.shader = preload("res://addons/world_generator/view3d/prop.gdshader")
	_skin.shader = preload("res://addons/world_generator/view3d/creature.gdshader")
	_light.shader = preload("res://addons/world_generator/view3d/glow.gdshader")
	for id in ["food", "wood", "stone", "kelp", "coral"]:
		_add("node_" + id, WGTownMeshes.source(id), _look)
	for good in WGTowns.ALL:
		_add("heap_" + good, WGTownMeshes.heap(good), _look)
	for good in WGTowns.RARE:
		_add("ground_" + good, WGLandMeshes.ground(good), _look)
	for kind in ["new_hearth", "watch_fire", "war_camp"]:
		_add("cloth_" + kind, WGLandMeshes.cloth(kind), _look)
	_add("cave_mouth", WGLandMeshes.cave_mouth(), _look)
	_add("site", WGTownMeshes.site(), _look)
	_add("scaffold", WGTownMeshes.scaffold(), _look)
	_add("stone", WGTownMeshes.border_stone(), _look)
	_add("rag", WGTownMeshes.rag(), _look)
	_add("pebble", WGTownMeshes.pebble(), _look)
	_add("make_ruin", WGMakeMeshes.ruin(), _look)
	_add("make_raft", WGMakeMeshes.raft(), _look)
	_add("make_bell", WGShipMeshes.bell(), _look)
	for ship: String in SHIPS:
		_add("ship_" + ship, WGShipMeshes.hull(ship), _look)
		_add("shipcloth_" + ship, WGShipMeshes.cloth(ship), _look)
	_add("pole", WGBattleMeshes.banner_pole(), _look)
	_add("cloth", WGBattleMeshes.banner_cloth(), _look)
	_add("flag", null, _look)
	_add("trench_part", WGDefenseMeshes.trench_part(), _look)
	_add("ballista", WGDefenseMeshes.ballista(), _look)
	for key: String in FLYING:
		_add(key, {"bolt": WGDefenseMeshes.bolt, "net": WGDefenseMeshes.net, "burst": WGBattleMeshes.puff}[key].call(), _look)
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2, 2)
	_add("glow", sheet, _light)
	ground.leveled.connect(func() -> void:
		_cities.values().map(func(c): c.drawn = 0)
		dirty = true)
	ground.trodden.connect(func(area: Rect2): ground_changed.emit(area))


## Dresses the nation of player. usual are the colors of all nations by themselves.
func fly(nation: WGNation, usual: Array[Color], player := 0) -> void:
	colors = nation.colors(usual, player)
	flags.clear()
	if nation.has_flag():
		flags[player] = nation.texture()
		_many.flag.mesh = WGBattleMeshes.flag_cloth(nation.image())
	dirty = true


func _exit_tree() -> void:
	ground.close()
	for id: String in _sculpting:
		WorkerThreadPool.wait_for_task_completion(_sculpting[id])
	_sculpting.clear()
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
	_nodes[key] = node


func _set_towns(t: WGTowns) -> void:
	towns = t
	ground.clear()
	_edges.clear()
	_cities.clear()
	_rigs.clear()
	_bursts.clear()
	ghost = {}
	guide = {}
	held = {}
	if t:
		if t.makes:
			t.makes.happened.connect(func(_p, _w, _i):
				_rigs.clear()
				dirty = true)
		for kind: String in t.kinds:
			if not _many.has("house_" + kind):
				_add("house_" + kind, _house_mesh(kind), _look)
	dress_up()
	dirty = true


# --- People --------------------------------------------------------------------------------

## Finds out what the people of every nation look like, and makes the models that are missing. Rebels look like
## the nation they left.
func dress_up() -> void:
	_kinds.clear()
	if towns == null or not towns.exists():
		return
	var used := {}
	for t in towns.towns:
		var from: int = t.player
		while towns.towns[from].has("rebel"):
			from = towns.towns[from].rebel
		var made := {}
		if creatures and from < creatures.nations.size() and creatures.nations[from].done:
			made = creatures.creature(from)
		var key: String = made.get("key", "")
		if not _peoples.has(key):
			_peoples[key] = WGPeople.new(made)
		used[_peoples[key]] = key
		_kinds.append(_peoples[key])
	# Nobody looks like this any more.
	for key: String in _peoples.keys():
		if not used.has(_peoples[key]) and _peoples[key] != _at_work:
			_peoples.erase(key)
			for row: String in _many.keys():
				if row.ends_with("@" + key):
					_nodes[row].queue_free()
					_nodes.erase(row)
					_many.erase(row)
	_sculpt_next()
	dirty = true


## What the people of a nation look like. Check ready before using its models.
func people(player: int) -> WGPeople:
	if _kinds.size() != towns.towns.size():
		dress_up()
	return _kinds[player]


func everybody_ready() -> bool:
	return not _kinds.is_empty() and _kinds.all(func(p): return p.ready)


## One kind after the other in a thread, the player's own first.
func _sculpt_next() -> void:
	if _task >= 0:
		return
	var order := _kinds.duplicate()
	if eyes < _kinds.size():
		order.push_front(_kinds[eyes])
	for p: WGPeople in order:
		if not p.ready:
			_at_work = p
			_task = WorkerThreadPool.add_task(_sculpt.bind(p))
			return


func _sculpt(p: WGPeople) -> void:
	p.sculpt()
	_on_sculpted.call_deferred()


func _on_sculpted() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_at_work.finish()
	_at_work = null
	dirty = true
	_sculpt_next()
	built.emit()


## Adds a row for one of the models of some people. They only get a place in the scene once somebody needs it.
func _wear(rows: Dictionary, p: WGPeople, what: String, row: PackedFloat32Array) -> void:
	var key: String = p.rows.get(what, "")
	if key == "":
		key = what + "@" + p.spec.get("key", "")
		p.rows[what] = key
	if not rows.has(key):
		rows[key] = PackedFloat32Array()
		if not _many.has(key):
			_add(key, p.meshes[what], _skin)
	rows[key].append_array(row)


static func _tinted(row: PackedFloat32Array, color: Color) -> PackedFloat32Array:
	var out := row.duplicate()
	out[12] = color.r
	out[13] = color.g
	out[14] = color.b
	return out


func materials() -> Array[ShaderMaterial]:
	return [_look, _skin, _light]


## Where plants should not grow: buildings, and the places to gather at around the towns.
func clearings() -> PackedVector2Array:
	var out := PackedVector2Array()
	if towns == null or world == null:
		return out
	var reach := 900.0 / world.cell_meters()
	var here := _here()
	for t in here:
		for b: Dictionary in t.buildings:
			out.append(b.at)
	for cell: Vector2i in towns.nodes():
		var spot := Vector2(cell) + Vector2(0.5, 0.5)
		if here.any(func(t): return spot.distance_to(t.buildings[0].at) < reach):
			out.append(spot)
	# The cities. One point for everything that stands close together is enough.
	var some := {}
	var m := world.cell_meters()
	for player: int in _cities:
		if not here.any(func(t): return t.player == player):
			continue
		var plan: Dictionary = _cities[player].plan
		for h in plan.houses + plan.yards + plan.gates:
			some[Vector2i((h.at * m / 22.0).floor())] = h.at
		for w in plan.wall:
			some[Vector2i((w[0] * m / 22.0).floor())] = w[0]
		for f in plan.fields:
			for x: float in [-0.35, 0.35]:
				var at: Vector2 = f.at + Vector2.from_angle(f.turn).orthogonal() * x * f.wide / m
				some[Vector2i((at * m / 22.0).floor())] = at
	out.append_array(PackedVector2Array(some.values()))
	return out


## The nations that live on the layer on show.
func _here() -> Array:
	var layer := terrain.relief.layer if terrain.relief else -1
	return towns.towns.filter(func(t): return WGWorld.layer_of(t.home) == layer)


func _met(player: int) -> bool:
	return fog == null or fog.met(player)


## Whether the player can see what goes on at a place of the layer on show.
func _sees(cell: Vector2) -> bool:
	return fog == null or fog.sees(cell, terrain.relief.layer)


## Whether an army is on the layer on show, such as one that came by ship.
func _visited() -> bool:
	return armies != null and armies.exists() and towns.towns.any(func(t): return t.war.armies.any(func(a): return WGWorld.layer_of(armies.ships.ground(t, a)) == terrain.relief.layer))


func refresh(sketch: bool) -> void:
	moving = false
	if towns == null or world == null or terrain.relief == null or not towns.exists():
		return
	visible = not _here().is_empty() or _visited()
	if not visible:
		return
	if _layer != terrain.relief.layer:
		_layer = terrain.relief.layer
		dirty = true
	for key in ["shape_map", "light_map", "world_size", "cells", "eye", "height_scale", "haze", "show_water", "submerged", "murk"]:
		for m in materials():
			m.set_shader_parameter(key, terrain.shared(key))
	_skin.set_shader_parameter("sketch", sketch)
	_skin.set_shader_parameter("clock", clock)
	var eye := terrain.camera.position
	if dirty or may_sort and eye.distance_to(_sorted_at) > 15.0 + absf(terrain.eye().y) * 0.05:
		_sorted_at = eye
		_planned = false
		_waits = false
		_put_places(eye)
		ground.follow(towns, _here(), world, terrain, _cities)
	dirty = _waits
	_put_villagers(eye)


## Everything that stands still.
func _put_places(eye: Vector3) -> void:
	for t in _here():
		_know_houses(t)
	var cities: Array[Dictionary] = []
	for t in _here():
		if _met(t.player) and eye.distance_to(_ground(t.buildings[0].at)) < GONE * 2.5:
			cities.append(_city_rows(t))
	var rows := {}
	for key: String in _many:
		if not key in ["glow", "pole", "cloth", "flag", "make_raft", "make_bell"] and not key.begins_with("ship") and not key in FLYING and not "@" in key:
			rows[key] = PackedFloat32Array()
	for cell: Vector2i in towns.nodes():
		if towns.layer_at(cell) != terrain.relief.layer:
			continue
		var at := _ground(Vector2(cell) + Vector2(0.5, 0.5))
		var far := eye.distance_to(at)
		if far > GONE:
			continue
		var n := towns.node(cell)
		if n.left <= 0:
			continue
		var s: float = NODE * clampf(far / NEAR, 1.0, 1.5) * (0.6 + 0.4 * n.left / maxf(n.amount, 1.0))
		_put(rows["node_" + (n.id if rows.has("node_" + n.id) else "food")], at, Vector3.ZERO, s, WGHash.unit(93, cell.x, cell.y) * 1.2 - 0.6)
	for g in towns.grounds:
		var at := _ground(g.at)
		var far := eye.distance_to(at)
		# They are what everybody marches for, so they can be seen from far away.
		if far < GONE * 2.0 and towns.layer_at(g.at) == terrain.relief.layer and _here().any(func(t): return t.home == g.home) and towns.works_on(g).is_empty():
			_put(rows["ground_" + g.good], at, Vector3.ZERO, clampf(far / NEAR, 1.4, MOST * 1.5), WGHash.unit(99, int(g.at.x), int(g.at.y)) * TAU)
	if terrain.relief.layer <= 0:
		for e in towns._world.entrances:
			var at := _ground(Vector2(e.pos) + Vector2(0.5, 0.5))
			var far := eye.distance_to(at)
			if far < GONE * 1.5:
				_put(rows.cave_mouth, at, Vector3.ZERO, clampf(far / NEAR, 1.0, MOST) * {"small": 1.25, "medium": 1.5, "huge": 1.9}[e.size], 0.0)
	_draw_up_borders()
	for t in _here():
		var color: Color = colors[t.player % colors.size()]
		var home := _ground(t.buildings[0].at)
		for b: Dictionary in t.buildings:
			if ghost.get("moves", false) and ghost.player == t.player and b == t.buildings[0]:
				continue
			if fog and not fog.knows(t.player, b):
				continue
			var at := _ground(b.at)
			var s := clampf(eye.distance_to(at) / NEAR, 1.0, MOST)
			var r := float(towns.kinds[b.kind].radius)
			var house := _house_key(b.kind, t.player, b.at)
			if t.player != eyes and towns.kinds[b.kind].get("works", "") == "mine":
				# Nobody knows where the mines of others are.
				continue
			if _put_work(rows, b, at, s, t.player):
				continue
			if b.get("ruin", false):
				_put(rows.make_ruin, at, Vector3.ZERO, r / 12.0 * s, b.turn)
				continue
			var up := _raised(rows, b, at, r, s, t.player) if b.done > 0.0 else Vector3.ZERO
			if b.done < 1.0:
				_put(rows.site, at, Vector3.ZERO, r * s, b.turn)
				if b.done > 0.0:
					# It goes up from the ground, inside a scaffold and out of heaps that get smaller.
					var high := _high(house)
					_put(rows[house], at, up, s, b.turn)
					rows[house][-1] = -maxf(high * b.done * s, 1.5)
					_put(rows.scaffold, at, up, r * 0.95 * s, b.turn, Color.WHITE, high * 1.04 / (r * 0.95))
				var cost := towns.cost_of(t.player, b.kind)
				for i in 2:
					if b.get("army", false):
						break
					if cost.get(WGTowns.GOODS[i + 1], 0) > 0:
						var beside := Vector3(r * 1.12, 0.3, (i * 1.5 - 0.6) * 11.0).rotated(Vector3.UP, -b.turn)
						_put(rows["heap_" + WGTowns.GOODS[i + 1]], at, beside * s, lerpf(6.2, 1.8, b.done) * s, 0.8 + i)
				continue
			if b.has("fall"):
				# It leans and sinks while they pull at it.
				up.y -= _high(house) * 0.55 * clampf(b.fall, 0.0, 1.0) * s
			if not towns.kinds[b.kind].has("liquid"):
				# The rest has liquid, claws and hoops that move, see WGLandmarks.
				_put(rows[house], at, up, s, b.turn)
			if rows.has("cloth_" + b.kind):
				_put(rows["cloth_" + b.kind], at, up, s, b.turn, color)
			if b.kind == "hut":
				for p in towns.makes.fitted(t.player, "home"):
					if p.id != "stilt_feet" and rows.has("make_" + p.id):
						_put(rows["make_" + p.id], at, up, s, b.turn)
			if b.kind == "totem" or towns.is_heart(b):
				var side := Vector3(-r * 0.86, 0, r * 0.3) * s
				_put(rows.stone, at + side, Vector3.ZERO, 24.0 * s, 0.0)
				_put(rows.rag, at + side, Vector3.ZERO, 24.0 * s, 0.0, color)
			_put_heaps(rows, at, s, b, t)
		if eye.distance_to(home) > GONE * 1.6 or not _met(t.player):
			continue
		for spot: Vector2 in _edges[t.player]:
			var at := _ground(spot)
			var s := STONE * clampf(eye.distance_to(at) / 900.0, 1.0, 2.2)
			var turn := WGHash.unit(94, int(spot.x * 7.0), int(spot.y * 7.0)) * 0.9 - 0.45
			_put(rows.stone, at, Vector3.ZERO, s, turn)
			_put(rows.rag, at, Vector3.ZERO, s, turn, color)
		if eye.distance_to(home) < GONE:
			for line in _lines[t.player]:
				var from := towns.building(t.player, line.id)
				if from:
					_put_path(rows.pebble, line.path, eye, t.home, {"liquid": line.liquid, "road": from.get("road", 0), "cut": towns.is_cut(from)})
	if guide:
		_put_guide(rows, eye)
	if ghost.has("line"):
		var dashes := PackedFloat32Array()
		for p: Dictionary in ghost.line:
			var tint := Color(1.05, 1.7, 0.85) if p.why == "" else Color(1.5, 0.5, 0.42)
			var at := _ground(p.at)
			_put(rows[_house_key(ghost.kind, ghost.player, p.at)], at, Vector3(0, 2.0, 0), clampf(eye.distance_to(at) / NEAR, 1.0, MOST), p.turn, tint)
			_put_dash(dashes, p, ghost.kind, 0.46, 5.0 * clampf(eye.distance_to(at) / 450.0, 1.0, 3.0), Color(0.75, 1.9, 0.5) if p.why == "" else Color(1.9, 0.4, 0.3))
		_put_streets(rows, dashes)
	elif ghost:
		var tint := Color(1.05, 1.7, 0.85) if ghost.fits else Color(1.5, 0.5, 0.42)
		# A hearth on its way is seen from further off than other things in the hand.
		var large := clampf(eye.distance_to(_ground(ghost.cell)) / 420.0, 1.0, 2.4) if ghost.get("moves", false) else 1.0
		_put(rows[_house_key(ghost.kind, ghost.get("player", 0), ghost.cell)], _ground(ghost.cell), Vector3(0, 3.0, 0), large, ghost.get("turn", 0.0), tint)
		_put(rows.site, _ground(ghost.cell), Vector3.ZERO, float(towns.kinds[ghost.kind].radius) * large, ghost.get("turn", 0.0), tint)
	for city in cities:
		for key: String in city:
			rows[key].append_array(city[key])
	for key: String in rows:
		_fill(key, rows[key])


## The template: trodden plots where buildings of this kind belong, only their outline where the others do, and
## the streets to come in dashes.
func _put_guide(rows: Dictionary, eye: Vector3) -> void:
	var out := PackedFloat32Array()
	# Thin lines would get lost from far away.
	var thick := clampf(eye.distance_to(_ground(towns.hearth(guide.player).at)) / 450.0, 1.0, 3.0)
	for line: PackedVector2Array in guide.streets:
		for i in range(0, line.size() - 1):
			out.append_array(_stretch(line[i], line[i].lerp(line[i + 1], 0.55), 2.6 * thick, 1.0, 1.0, Color(1.35, 1.25, 1.0)))
	var r := float(towns.kinds[guide.kind].radius) * 0.9
	for p: Dictionary in guide.others:
		_put_plot(out, p, 15.0, 1.3 * thick, Color(0.75, 0.8, 0.95), false)
	for p: Dictionary in guide.places:
		if not ghost or ghost.cell != p.at:
			if towns.kinds[guide.kind].has("row"):
				_put_dash(out, p, guide.kind, 0.32, 4.0 * thick, Color(1.4, 1.14, 0.55))
				continue
			_put_plot(out, p, r, 1.8 * thick, Color(1.4, 1.14, 0.55), true)
	_put_streets(rows, out)


func _put_streets(rows: Dictionary, out: PackedFloat32Array) -> void:
	if not _many.has("city_street"):
		_add("city_street", _city_mesh("city_street"), _look)
	if not rows.has("city_street"):
		rows.city_street = PackedFloat32Array()
	rows.city_street.append_array(out)


## One stretch of a line that is still only an idea.
func _put_dash(out: PackedFloat32Array, p: Dictionary, kind: String, share: float, wide: float, tint: Color) -> void:
	var half := Vector2.from_angle(p.turn) * float(towns.kinds[kind].row) * share / world.cell_meters()
	out.append_array(_stretch(p.at - half, p.at + half, wide, 1.0, 1.8, tint))


func _put_plot(out: PackedFloat32Array, p: Dictionary, r: float, wide: float, tint: Color, filled: bool) -> void:
	var m := world.cell_meters()
	var corners: Array[Vector2] = []
	for i in 4:
		corners.append(p.at + Vector2(r, 0).rotated(-p.turn + PI * 0.25 + i * PI * 0.5) * 1.3 / m)
	if filled:
		out.append_array(_stretch((corners[0] + corners[1]) * 0.5, (corners[2] + corners[3]) * 0.5, r * 1.84, 1.0, 1.2, Color(tint * 0.55, 1.0)))
	for i in 4:
		out.append_array(_stretch(corners[i], corners[(i + 1) % 4], wide, 1.0, 1.8, tint))


# --- Cities --------------------------------------------------------------------------------

## How tall one of the meshes is.
func _high(key: String) -> float:
	var mesh: Mesh = _many[key].mesh
	return mesh.get_aabb().end.y if mesh else 1.0


## Every nation builds the way its own age builds, so the key of a mesh ends with that age after the first.
func _of_age(key: String, player: int) -> String:
	var age := towns.age_of(player)
	return "%s~%d" % [key, age] if age > 0 else key


static func _age_in(key: String) -> int:
	return int(key.get_slice("~", 1)) if "~" in key else 0


func _house_key(kind: String, player: int, at := Vector2.INF) -> String:
	if kind == "garden":
		# It looks like what the nation eats, in the strain that grows in this region.
		return _of_age("house_garden_" + towns.crop(player, at), player)
	if kind != "hut":
		return _of_age("house_" + kind, player)
	var base: String = towns.makes.base(player, "home").get("id", "") if towns.makes else ""
	var key: String = "make_" + base if base in ["hide_tent", "mud_den"] else _of_age("hut_" + towns.style(player), player)
	return "up_" + key if towns.makes and towns.makes.does(player, "floats") else key


## The ballista of a tower turns by itself, so it is drawn on its own.
func _house_mesh(kind: String, age := 0, key := "") -> ArrayMesh:
	if kind == "garden":
		return WGCropMeshes.garden(key.get_slice("~", 0).trim_prefix("house_garden_") if key else WGCrops.USUAL, age)
	return WGTownMeshes.building("turret_base" if towns.kinds.get(kind, {}).get("works", "") == "turret" else kind, age)


## The defenses of a town, which look a little different from other buildings. Returns false for everything else.
func _put_work(rows: Dictionary, b: Dictionary, at: Vector3, s: float, player: int) -> bool:
	var what: String = towns.kinds[b.kind].get("works", "")
	match what:
		"trench":
			# In pieces, so it follows the ground.
			for x in WGDefenseMeshes.parts(float(armies.defense.rules.trench.long) if armies else 39.0):
				var spot := at + Vector3(x, 0, 0).rotated(Vector3.UP, -b.turn) * s
				_put(rows.trench_part, spot, Vector3.ZERO, s, b.turn)
				if b.done < 1.0:
					rows.trench_part[-1] = -maxf(6.0 * b.done * s, 0.5)
			return true
		"turret":
			if b.done >= 1.0 and not b.get("ruin", false):
				_put(rows.ballista, at, Vector3(0, WGDefenseMeshes.DECK * s, 0), s, _aims.get(b.at, b.turn - PI * 0.5))
	return false


## Makes the meshes for the buildings of a nation that are missing.
func _know_houses(t: Dictionary) -> void:
	var player: int = t.player
	var some := {_house_key("hut", player): "hut"}
	for b: Dictionary in t.buildings:
		some[_house_key(b.kind, player, b.at)] = b.kind
	if ghost and ghost.get("player", 0) == player:
		for at: Vector2 in ghost.line.map(func(p): return p.at) if ghost.has("line") else [ghost.cell]:
			some[_house_key(ghost.kind, player, at)] = ghost.kind
	for key: String in some:
		if not _many.has(key):
			_add(key, _home_mesh(key) if some[key] == "hut" else _house_mesh(some[key], _age_in(key), key), _look)
	if towns.makes:
		for p in towns.makes.fitted(player, "home"):
			if not _many.has("make_" + p.id):
				_add("make_" + p.id, WGMakeMeshes.added(p.id), _look)


func _home_mesh(key: String) -> ArrayMesh:
	if key.begins_with("up_"):
		return WGMakeMeshes.off_ground(_home_mesh(key.trim_prefix("up_")))
	if key.begins_with("make_"):
		return WGMakeMeshes.home(key.trim_prefix("make_"))
	return WGCityMeshes.hut(key.get_slice("~", 0).trim_prefix("hut_"), _age_in(key))


## Puts the stilts of a nation under a building, and says how far up it stands. Huts always stand on them, and the
## rest only where there is water.
func _raised(rows: Dictionary, b: Dictionary, at: Vector3, r: float, s: float, player: int) -> Vector3:
	if towns.makes == null or not rows.has("make_stilt_feet") or not towns.makes.does(player, "floats"):
		return Vector3.ZERO
	var spot := Vector2(at.x, at.z)
	var deep := maxf(terrain.surface_height(spot) - terrain.surface_height(spot, true), 0.0)
	if b.kind != "hut" and deep < 0.5:
		return Vector3.ZERO
	var grow := s if b.kind == "hut" else s * r / 13.0
	var more := maxf(deep - (WGMakeMeshes.LIFT - 2.5) * grow, 0.0)
	_put(rows.make_stilt_feet, at, Vector3(0, more, 0), grow, b.turn)
	return Vector3(0, more + WGMakeMeshes.LIFT * grow, 0)


## Meshes of cities are only made once somebody lives in one. The key says what it is.
func _city_mesh(key: String) -> ArrayMesh:
	var words := key.get_slice("~", 0).split("_")
	var age := _age_in(key)
	match words[1]:
		"home": return WGCityMeshes.house(words[2], age, int(words[3]))
		"street": return WGCityMeshes.street()
		"canal": return WGCityMeshes.canal()
		"wall": return WGCityMeshes.wall(words[2], age)
		"corner": return WGCityMeshes.corner(words[2], age)
		"gate": return WGCityMeshes.gate(words[2], age)
		"field": return WGCityMeshes.field(int(words[2]), words[3] if words.size() > 3 else "")
		"yard": return WGCityMeshes.yard(age)
		"bridge": return WGCityMeshes.bridge()
	return WGCropMeshes.hedge(words[2] if words.size() > 2 else "green")


## The rows of everything in the city of a nation, by mesh. They only change when a house is added or
## something else is built.
## A number that changes with the buildings that matter to a nation: its own, and those of others within reach of its land.
func _around(t: Dictionary, finished: bool) -> int:
	var out := 0
	var land := Rect2(t.buildings[0].at, Vector2.ZERO)
	for b: Dictionary in t.buildings:
		land = land.expand(b.at)
	land = land.grow(NEIGHBOR / world.cell_meters())
	for other in towns.towns:
		for b: Dictionary in other.buildings:
			# Buildings can change hands, so counting them is not enough.
			if (b.done >= 1.0 or not finished) and land.has_point(b.at):
				out = hash([out, other.player, b.id, b.at, b.done >= 1.0])
	return out


func _city_rows(t: Dictionary) -> Dictionary:
	# Room is laid out for some more houses than there are, so the wall doesn't move all the time.
	var size := WGCity.size_of(towns, t.player)
	var count: int = size.count
	var age := towns.age_of(t.player)
	var level := WGDefense.level_of(towns, t.player)
	if count <= 0 and level <= 0 and not t.buildings.any(func(b): return b.get("plot", false)):
		return {}
	var wall: String = size.wall
	var most: int = size.most
	var fields: int = size.fields
	var key := hash([_around(t, false), most, wall, level, fields / 3, towns.habit(t.player), age])
	if not _cities.has(t.player):
		_cities[t.player] = {"key": 0, "plan": {}, "shown": float(count), "rows": {}, "drawn": 0, "at": clock, "far": 0.0}
	var city: Dictionary = _cities[t.player]
	if city.key != key and running and _planned and not city.plan.is_empty():
		# One city in each frame, or the game stops when several change at once.
		_waits = true
	elif city.key != key:
		_planned = true
		var before: Dictionary = city.plan
		city.key = key
		city.plan = WGCity.plan(towns, t.player, most, wall, fields)
		if before.is_empty() or before.houses.size() != city.plan.houses.size() or before.reach != city.plan.reach or before.fields.size() != city.plan.fields.size():
			spread.emit.call_deferred(t.buildings[0].at, city.plan.reach + 200.0)
	# New houses go up one after the other.
	if running:
		city.shown = move_toward(city.shown, count, (clock - city.at) * 0.8)
	city.at = clock
	city.shown = minf(city.shown, count)
	# The land can change under the fields, and with it what grows there.
	var drawn := hash([city.key, snappedf(city.shown, 0.1), terrain.height_scale, city.plan.fields.map(func(f): return towns.crop(t.player, f.at))])
	if city.drawn != drawn:
		city.drawn = drawn
		city.rows = _draw_city(t, city.plan, city.shown)
	return city.rows


func _draw_city(t: Dictionary, plan: Dictionary, shown: float) -> Dictionary:
	var out := {}
	var age := towns.age_of(t.player)
	# What looks different in every age: see _of_age().
	var aged := "~%d" % age if age > 0 else ""
	var rows := func(key: String) -> PackedFloat32Array:
		if not out.has(key):
			out[key] = PackedFloat32Array()
			if not _many.has(key):
				_add(key, _city_mesh(key), _look)
		return out[key]
	var add := func(key: String, row: PackedFloat32Array) -> void:
		rows.call(key)
		out[key].append_array(row)
	var m := world.cell_meters()
	var home := "city_home_%s_" % towns.style(t.player)
	for i in mini(ceili(shown), plan.houses.size()):
		var h: Dictionary = plan.houses[i]
		var up := clampf(shown - i, 0.0, 1.0)
		# No two neighbours agree on a color.
		var tone := 0.88 + 0.26 * WGHash.unit(t.player, 91, i)
		var warm := lerpf(-0.09, 0.13, WGHash.unit(t.player, 92, i))
		add.call(home + str(h.kind) + aged, _row(_ground(h.at), 0.0, h.size, h.turn, Color(tone * (1.0 + warm), tone, tone * (1.0 - warm))))
		if up < 1.0:
			out[home + str(h.kind) + aged][-1] = -maxf(_high(home + str(h.kind) + aged) * h.size * up, 1.0)
			add.call("scaffold", _row(_ground(h.at), 0.0, 9.0 * h.size, h.turn, Color.WHITE, _high(home + str(h.kind) + aged) / 9.0))
	# Streets only as far as there are houses.
	var far := 60.0
	var middle: Vector2 = t.buildings[0].at
	for i in mini(ceili(shown), plan.houses.size()):
		far = maxf(far, plan.houses[i].at.distance_to(middle) * m + 14.0)
	for b: Dictionary in t.buildings:
		if b.get("plot", false) and b.done >= 1.0:
			far = maxf(far, b.at.distance_to(middle) * m + 14.0)
	if shown >= plan.houses.size() - WGCity.STEP * 0.5:
		far = INF
	_cities[t.player].far = minf(far, plan.reach + 30.0)
	var paving: Color = [Color("#b98f5c"), Color("#c49a62"), Color("#b7a283"), Color("#aba28e"), Color("#a9a493"), Color("#8f8b86")][clampi(age, 0, 5)]
	for s in plan.streets:
		var key := "city_canal" if s.kind == "canal" else "city_street"
		# The first ages only have trodden earth, see WGTownGround.
		if s.kind != "canal" and age < 2:
			continue
		for i in s.line.size() - 1:
			if s.line[i].distance_to(middle) * m <= far:
				add.call(key, _stretch(s.line[i], s.line[i + 1], s.wide, 1.0, 0.7, Color.WHITE if s.kind == "canal" else paving))
	if plan.habit == "roost":
		for i in range(1, mini(floori(shown), plan.houses.size())):
			var a: Dictionary = plan.houses[i]
			for j in range(maxi(i - 9, 0), i):
				var b: Dictionary = plan.houses[j]
				var long: float = a.at.distance_to(b.at) * m
				if long < 24.0 and (i + j) % 3 == 0:
					add.call("city_bridge", _stretch(a.at, b.at, 1.0, 1.0, [11.0, 13.0, 16.0, 17.0, 18.0, 21.0][clampi(age, 0, 5)] * minf(a.size, b.size), Color.WHITE))
	for y in plan.yards:
		if y.at.distance_to(middle) * m <= far:
			add.call("city_yard" + aged, _row(_ground(y.at), 0.0, 1.0, y.turn))
	var wall := WGDefense.kind_around(towns, t.player)
	var last := Vector2.INF
	for w in plan.wall:
		add.call("city_wall_" + wall + aged, _stretch(w[0], w[1], 1.0, 1.0, 0.0, Color.WHITE))
		if w[2] and (last == Vector2.INF or last.distance_to(w[0]) * m > 21.0):
			last = w[0]
			add.call("city_corner_" + wall + aged, _row(_ground(w[0]), 0.0, 1.0, (w[0] - middle).angle()))
	for g in plan.gates:
		add.call("city_gate_" + wall + aged, _row(_ground(g.at), 0.0, 1.0, g.turn))
	for f in plan.fields:
		# One field in four rests as a meadow. The others grow what the nation eats.
		var rests: bool = f.kind == (2 if plan.habit == "herd" else 3)
		var crop := towns.crop(t.player, f.at)
		var region := crop.get_slice("-", 1)
		var field := "city_field_3_" + region if rests else "city_field_0_" + crop
		var along: Vector2 = Vector2.from_angle(f.turn).orthogonal()
		var deep := Vector2.from_angle(f.turn)
		var across := int(f.wide / 10.0)
		for y in 6:
			for x in across:
				var at: Vector2 = f.at + (along * (x - (across - 1) * 0.5) * 10.0 + deep * (y - 2.5) * 7.0) / m
				var tone: float = 0.92 + 0.12 * ((f.kind + int(f.wide)) % 3)
				add.call(field, _tile(at, along, 10.0, 7.0, Color(tone, tone, tone)))
		for i in across * 2 + 1:
			for end: float in [-1.0, 1.0]:
				var at: Vector2 = f.at + (along * (i * 5.0 - across * 5.0) + deep * end * 23.5) / m
				if WGHash.unit(t.player, 95, i, int(at.x * 9.0)) < 0.8:
					add.call("city_hedge_" + region, _row(_ground(at), 0.0, 3.2 + 1.8 * WGHash.unit(t.player, 96, i, int(at.y * 9.0)), i))
	return out


func _row(at: Vector3, lift: float, s: float, turn: float, tint := Color.WHITE, tall := 1.0) -> PackedFloat32Array:
	return PackedFloat32Array([s, 0.0, 0.0, at.x, 0.0, s * tall, 0.0, lift, 0.0, 0.0, s, at.z, tint.r, tint.g, tint.b, 1.0, 1.0, 1.0, turn, 0.0])


## Something one unit long that reaches from one place to another and follows the slope between them.
func _stretch(from: Vector2, to: Vector2, wide: float, tall: float, lift: float, tint: Color) -> PackedFloat32Array:
	var a := _drawn_ground(from)
	var b := _drawn_ground(to)
	var way := b - a
	var middle := _drawn_ground((from + to) * 0.5)
	var side := Vector2(way.z, -way.x).normalized() * wide
	return PackedFloat32Array([side.x, 0.0, way.x, middle.x, 0.0, tall, way.y, lift + ((a.y + b.y) * 0.5 - middle.y) * 0.5, side.y, 0.0, way.z, middle.z,
		tint.r, tint.g, tint.b, 1.0, 1.0, 1.0, 0.0, 0.0])


## A piece of ground cover that lies on the slope. Along is the way its X axis points.
func _tile(at: Vector2, along: Vector2, wide: float, deep: float, tint: Color) -> PackedFloat32Array:
	var m := world.cell_meters()
	var out := -along.orthogonal() if along.orthogonal().dot(Vector2.ONE) < 0.0 else along.orthogonal()
	var middle := _drawn_ground(at)
	var x := (_drawn_ground(at + along * wide * 0.5 / m).y - _drawn_ground(at - along * wide * 0.5 / m).y) / wide
	var z := (_drawn_ground(at + out * deep * 0.5 / m).y - _drawn_ground(at - out * deep * 0.5 / m).y) / deep
	return PackedFloat32Array([along.x, 0.0, out.x, middle.x, x, 1.0, z, 0.5, along.y, 0.0, out.y, middle.z, tint.r, tint.g, tint.b, 1.0, 1.0, 1.0, 0.0, 0.0])


## The ground as it is drawn, which is smoother than the cells.
func _drawn_ground(cell: Vector2) -> Vector3:
	var at := terrain.to_world(cell, true)
	at.y = terrain.relief.smooth_top_at(cell.x, cell.y, false) * terrain.height_scale
	return at


## The supply lines of a nation as they were drawn last, see WGTowns.supply_lines().
func lines_of(player: int) -> Array:
	return _lines.get(player, [])


## Borders and supply lines only change when a building is finished, falls or changes hands.
func _draw_up_borders() -> void:
	for t in towns.towns:
		var stood := _around(t, true)
		if _stood.get(t.player, 0) == stood and _edges.has(t.player) and _lines.has(t.player):
			continue
		if _edges.has(t.player) and running:
			# One nation in each frame, and not in one in which a city was planned.
			if _planned:
				_waits = true
				continue
			_planned = true
		_stood[t.player] = stood
		_edges[t.player] = towns.border(t.player)
		_lines[t.player] = towns.supply_lines(t.player)


## What lies at a camp or at the hearth, in heaps that grow with it.
func _put_heaps(rows: Dictionary, at: Vector3, s: float, b: Dictionary, t: Dictionary) -> void:
	var first: bool = towns.is_heart(b)
	if not first and not towns.kinds[b.kind].get("drop", false):
		return
	for i in 3:
		var good := WGTowns.GOODS[i]
		var much: float = t.goods[good] if first else b.store.get(good, 0.0)
		if much < 1.0:
			continue
		var spot := Vector3(-19.0 + 9.5 * i, 1.8, 16.0 + 4.0 * float(i == 1)) if first else Vector3(-6.6 + 6.6 * i, 0.8, 1.0)
		_put(rows["heap_" + good], at, spot * s, lerpf(2.4, 6.4 if first else 4.6, clampf(sqrt(much / 300.0), 0.0, 1.0)) * s, 0.3 * i)
	for i in 3:
		var good := WGTowns.RARE[i]
		var much := float(t.goods.get(good, 0.0) if first else b.store.get(good, 0.0))
		if much >= 1.0:
			_put(rows["heap_" + good], at, (Vector3(10.0 + 6.0 * i, 1.8, 17.0 - 5.0 * i) if first else Vector3(-6.6 + 6.6 * i, 0.8, 7.0)) * s, lerpf(1.8, 4.4 if first else 3.2, clampf(sqrt(much / 90.0), 0.0, 1.0)) * s, 0.4 * i)


## Flat stones along both sides of a trodden path.
## Better roads have more and larger ones, and those of bogarite have taken on some of its color.
func _put_path(rows: PackedFloat32Array, path: PackedVector2Array, eye: Vector3, home: String, line := {}) -> void:
	var road := int(line.get("road", 0))
	var apart := 13.0 - 3.5 * mini(road, 2)
	var tint := Color(0.85, 0.55, 1.75) if line.get("liquid", false) else Color.WHITE
	if line.get("cut", false):
		tint = Color(1.7, 0.45, 0.4)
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
			var k := int(gone / apart)
			var spot := from + way * (gone / long)
			if not towns._stands(home, spot):
				# Nobody lays stones in the water.
				gone += apart
				continue
			for out: float in [-1.0, 1.0]:
				var wobble := WGHash.unit(95, k, i, int(out) + 1)
				var at := _ground(spot + side * out * (0.8 + 0.5 * wobble))
				_put(rows, at, Vector3(0, 0.3, 0), (1.5 + 1.0 * wobble + 0.5 * road) * clampf(eye.distance_to(at) / 700.0, 1.0, 2.0), wobble * TAU, tint)
			gone += apart
		gone -= long


## Everything that moves.
func _put_villagers(eye: Vector3) -> void:
	seen.clear()
	var rows := {}
	for key: String in _many:
		if key in ["glow", "pole", "cloth", "flag", "make_raft", "make_bell"] or key.begins_with("ship") or key in FLYING or "@" in key:
			rows[key] = PackedFloat32Array()
	var turn := WGBattleMeshes.facing(terrain.camera)
	_put_armies(rows, eye, turn)
	_put_shells(rows, eye)
	_put_spies(rows, eye)
	_put_shots(rows, eye)
	for t in _here():
		if not _met(t.player) and not t.folk.any(func(v): return fog.sees(v.at, terrain.relief.layer)):
			continue
		var home := _ground(ghost.cell if ghost.get("moves", false) and ghost.player == t.player else t.buildings[0].at)
		var away := eye.distance_to(home)
		var fire := (0.62 + 0.12 * sin(clock * 9.0 + t.player) * sin(clock * 5.3)) * (0.5 if t.hungry else 1.0)
		var s := clampf(away / NEAR, 1.0, MOST)
		if _met(t.player):
			rows.glow.append_array([26.0 * s, 0.0, 0.0, home.x, 0.0, 26.0 * s, 0.0, 7.0 * s, 0.0, 0.0, 26.0 * s, home.z, FIRE.r, FIRE.g, FIRE.b, 1.0, 0.0, 0.0, fire, 0.0])
		moving = moving or (running and away < GONE + 1500.0)
		var color: Color = colors[t.player % colors.size()]
		if flags.has(t.player) and away < GONE and _met(t.player):
			# A nation with a flag of its own flies it at the hearth.
			var beside := home + Vector3(float(towns.kinds[t.buildings[0].kind].radius) * 1.5, 0, -6.0) * s
			_put(rows.pole, beside, Vector3.ZERO, BANNER * 1.7 * s, turn)
			_put(rows.flag, beside, Vector3.ZERO, BANNER * 1.7 * s, turn + 0.12 * sin(clock * 1.7), Color.WHITE)
			moving = moving or running
		var kind := people(t.player)
		if not kind.ready:
			continue
		var tool := WGMakeMeshes.key_of(towns.makes.of(t.player).tool) if towns.makes and towns.makes.exists() else ""
		if tool != "" and not kind.meshes.has("tool_" + tool):
			kind.meshes["tool_" + tool] = WGMakeMeshes.held(towns.makes.of(t.player).tool, kind)
		for v: Dictionary in t.folk:
			var lifted: bool = held.get("id", -1) == v.id and held.player == t.player
			var cell: Vector2 = held.cell if lifted else towns.place_of(v)
			if eye.distance_to(terrain.to_world(cell)) > GONE + 400.0:
				continue
			if t.player != eyes and not _sees(cell):
				continue
			moving = moving or running
			var spot := _ground(cell)
			spot.y = terrain.surface_height(Vector2(spot.x, spot.z), true)
			var far := eye.distance_to(spot)
			if far > GONE:
				continue
			var size := VILLAGER * clampf(pow(far / 600.0, 0.9), 1.0, 1.8) * (0.93 + 0.14 * WGHash.unit(v.id, 96, t.player))
			var walks: bool = not v.path.is_empty() and v.was != v.at
			var works: bool = v.phase == "work"
			var pace := 0.75 if walks else (0.45 if works else 0.0)
			var stride: float = v.gone / (size * 0.62) if walks else (clock * 1.3 if works else 0.0)
			var yaw: float = v.yaw + (sin(clock * 0.7 + v.id) * 0.35 if not walks and not works else 0.0)
			var hauls: bool = v.job.get("do", "") == "haul" or v.job.get("do", "") == "trade" and not v.load.is_empty()
			# Wings are folded, unless somebody is lifted by the scruff of its neck.
			var wings := -1.0
			if kind.swims and t.home == "sea" and not hauls:
				spot.y += size * (0.28 + 0.06 * sin(clock * 1.1 + v.id))
			var up := 0.0 if lifted else _aloft(v, spot, yaw, size)
			if up > 0.0:
				spot.y += up
				wings = _beat(v)
				pace = 0.0
			elif not lifted:
				spot.y -= _under(t, cell, spot, size)
			if v.job.get("do", "") == "man" and works and not lifted:
				# Up on the deck of the tower, behind the ballista.
				var b := towns.building(t.player, v.job.id)
				if not b.is_empty() and b.done >= 1.0:
					var big := clampf(eye.distance_to(_ground(b.at)) / NEAR, 1.0, MOST)
					var on := Vector3(-6.4 if v.id % 2 else 6.4, 0, 5.6).rotated(Vector3.UP, -b.turn) * big
					spot = _ground(b.at) + on
					spot.y = _under_foot(_ground(b.at)) + WGDefenseMeshes.DECK * big
					yaw = -b.turn + sin(clock * 0.5 + v.id * 2.0) * 0.6
					pace = 0.0
					stride = 0.0
			if lifted:
				wings = 1.0
				spot.y += 9.0 + sin(clock * 5.0) * 0.8
				pace = 1.0
				stride = clock * 2.2
				yaw = sin(clock * 3.0) * 0.5 + PI
			elif v.phase == "dizzy":
				yaw += clock * 5.0
			var c := cos(yaw) * size
			var n := sin(yaw) * size
			var row := PackedFloat32Array([c, 0.0, n, spot.x, 0.0, size, 0.0, spot.y, -n, 0.0, c, spot.z, 1.0, 1.0, 1.0, 1.0,
				fposmod(stride, 64.0), pace, wings, WGHash.unit(v.id, 97)])
			_wear(rows, kind, "near" if far < CLOSE else "far", row)
			seen.append({"player": t.player, "id": v.id, "at": spot, "tall": size * kind.tall})
			_wear(rows, kind, "band", _tinted(row, color))
			if tool != "" and not hauls:
				_wear(rows, kind, "tool_" + tool, row)
			if hauls:
				_wear(rows, kind, "sledge", row)
			var i := 0
			for good: String in v.load:
				if hauls:
					# On the sledge, one behind the other and without the bob of the back.
					var on := row.duplicate()
					on[3] += n * 0.26 * i
					on[11] += c * 0.26 * i
					on[17] = 0.0
					_wear(rows, kind, "haul_" + good, on)
				else:
					_wear(rows, kind, "load_" + good, row)
				i += 1
	for key: String in rows:
		_fill(key, rows[key])


## Every army as its chief under a banner, with one villager for each gang around it.
func _put_armies(rows: Dictionary, eye: Vector3, turn: float) -> void:
	seen_armies.clear()
	if armies == null or not armies.exists():
		return
	for t in towns.towns:
		var color: Color = colors[t.player % colors.size()]
		for a: Dictionary in t.war.armies:
			var some := armies.fit(a)
			if some.is_empty() or WGWorld.layer_of(armies.ships.ground(t, a)) != terrain.relief.layer:
				continue
			if t.player != eyes and not _sees(armies.place_of(a)):
				continue
			var lifted: bool = held.get("army", -1) == a.id and held.player == t.player
			var at := _ground(armies.place_of(a))
			var far := eye.distance_to(at)
			# Banners can be seen from much further away than those who stand under them.
			if far > GONE * 2.2:
				continue
			var walks: bool = not a.path.is_empty() and a.was != a.at
			moving = moving or (running and (walks or far < GONE))
			var tall := BANNER * clampf(pow(far / 700.0, 0.9), 1.0, 5.0)
			# The banner goes up with whoever carries it.
			var up := 0.0 if lifted else _aloft(a, at, a.yaw, VILLAGER)
			var ship: Dictionary = armies.ships.of(a)
			var sails: bool = ship and not lifted and a.get("goes", "") in ["fly", "dig", "sail", "dive"]
			if ship and far < GONE:
				up = _put_ship(rows, t, a, ship.ship, at, sails, far, color)
			_put(rows.pole, at, Vector3(0, 3.0 if lifted else up, 0), tall, turn)
			var own: bool = flags.has(t.player)
			_put(rows.flag if own else rows.cloth, at, Vector3(0, 3.0 if lifted else up, 0), tall, turn + 0.12 * sin(clock * 2.1 + a.id), Color.WHITE if own else color)
			seen_armies.append({"player": t.player, "id": a.id, "at": at + Vector3(0, up, 0), "tall": tall})
			if sails:
				# Everybody is on board.
				continue
			var folk := people(t.player)
			if far > GONE or not folk.ready:
				continue
			var grow := clampf(pow(far / 600.0, 0.9), 1.0, 1.8)
			var arms := WGMakeMeshes.key_of(towns.makes.of(t.player).weapon) if towns.makes and towns.makes.exists() else ""
			if arms != "" and not folk.meshes.has("arms_" + arms):
				folk.meshes["arms_" + arms] = WGCreatureMesh.mesh_of(WGTownMeshes.club(folk, towns.makes.of(t.player).weapon))
			var afloat := armies.afloat(t, a)
			# People of the land under the sea, or the other way round.
			var ground: String = armies.ships.ground(t, a)
			var bells: bool = ground != t.home and (ground == "sea" or t.home == "sea")
			if afloat:
				at.y = terrain.surface_height(Vector2(at.x, at.z))
				_put(rows.make_raft, at, Vector3(0, at.y - terrain.surface_height(Vector2(at.x, at.z), true), 0), 50.0 * grow, a.yaw)
			for i in some.size() + 1:
				var on: String = some[i - 1].get("body", "") if i > 0 else ""
				var kind: String = "chief" if i == 0 else (some[i - 1].kind if some[i - 1].kind in WGPeople.GEAR else "clubs")
				var off := Vector2(0, -9.0) if i == 0 else Vector2(((i - 1) % 3 - 1) * 14.0, 9.0 + 13.0 * ((i - 1) / 3))
				off = off.rotated(-a.yaw) * grow
				var spot := Vector3(at.x + off.x, 0, at.z + off.y)
				spot.y = at.y + 5.0 * grow if afloat else terrain.surface_height(Vector2(spot.x, spot.z), true)
				var size := VILLAGER * grow * (1.12 if i == 0 else 1.0)
				if folk.swims and t.home == "sea" and up == 0.0:
					spot.y += size * (0.28 + 0.06 * sin(clock * 1.1 + i))
				if up > 0.0:
					# All at one height, whatever lies below.
					spot.y = at.y + up + sin(clock * 1.7 + i * 2.1) * 1.5
				elif not afloat:
					spot.y -= _under(t, _cell_at(spot), spot, size)
				var yaw: float = a.yaw + (0.0 if walks else sin(clock * 0.6 + i * 2.0) * 0.4)
				if on != "":
					var seat := _put_machine(rows, t.player, on, Transform3D(Basis(Vector3.UP, a.yaw), spot), size, a, walks, color)
					if seat == Vector3.INF:
						# The crew walks beside its engine.
						spot += Vector3(-cos(a.yaw), 0, sin(a.yaw)) * size * 1.0
					else:
						spot = seat
						yaw = a.yaw
						size *= 0.82
				if bells:
					_put(rows.make_bell, spot, Vector3(0, spot.y - _under_foot(spot) + size * 0.62, 0), size * 0.62, -yaw)
				var c := cos(yaw) * size
				var n := sin(yaw) * size
				var row := PackedFloat32Array([c, 0.0, n, spot.x, 0.0, size, 0.0, spot.y, -n, 0.0, c, spot.z, 1.0, 1.0, 1.0, 1.0,
					fposmod(a.gone / (size * 0.62) + i * 0.3, 64.0) if walks else 0.0, 0.75 if walks and up == 0.0 and (on == "" or kind == "siege") else 0.0, _beat(a), WGHash.unit(a.id, 98, i)])
				_wear(rows, folk, "near" if far < CLOSE else "far", row)
				_wear(rows, folk, "arms_" + arms if kind == "clubs" and arms != "" else "gear_" + kind, row)
				if i > 0 and kind != "shields" and kind != "sneaks":
					_wear(rows, folk, "band", _tinted(row, color))


## A warship: beside its army while that stands about, and with everybody on board while it is on the way. Returns how
## high up it is.
func _put_ship(rows: Dictionary, t: Dictionary, a: Dictionary, ship: String, at: Vector3, sails: bool, far: float, color: Color) -> float:
	var s := clampf(pow(far / 600.0, 0.9), 1.0, 1.9) * 1.25
	var spot := Vector2(at.x, at.z)
	if not sails:
		spot += Vector2(34.0, -8.0).rotated(-a.yaw) * s
	var ground := terrain.surface_height(spot, true)
	var water := maxf(terrain.surface_height(spot) - ground, 0.0)
	var up := 0.0
	var lean := 0.0
	match ship:
		"air":
			var way := Vector2(-sin(a.yaw), -cos(a.yaw))
			var even := 0.0
			for i in 7:
				even += terrain.surface_height(spot + way * (i - 3) * 26.0) / 7.0
			up = maxf(even + 38.0, terrain.surface_height(spot) + 20.0) - ground if sails else 5.0
			up += sin(clock * 1.1 + a.id) * 2.0
		"dig": up = (-7.0 + sin(clock * 9.0) * 0.8) * s if sails else 0.0
		"dive": up = maxf(water - 11.0 * s, 0.0) + (sin(clock * 0.9 + a.id) * 1.2 if water > 1.0 else 0.0)
		_: up = maxf(water - 3.4 * s, 0.0) + (sin(clock * 1.3 + a.id) * 1.2 if water > 1.0 else 0.0)
	var foot := Vector3(spot.x, 0, spot.y)
	_put(rows["ship_" + ship], foot, Vector3(0, up, 0), s, -a.yaw)
	_put(rows["shipcloth_" + ship], foot, Vector3(0, up, 0), s, -a.yaw, color)
	if ship == "air":
		rows.glow.append_array([15.0 * s, 0.0, 0.0, foot.x, 0.0, 15.0 * s, 0.0, up + 16.0 * s, 0.0, 0.0, 15.0 * s, foot.z, 0.64, 0.37, 0.88, 1.0, 0.0, 0.0, 0.5, 0.0])
	elif ship == "dig" and sails:
		# The ground it throws up.
		for i in 7:
			var t_ := fposmod(clock * 0.8 + i / 7.0, 1.0)
			var out := Vector2(sin(i * 2.4) * 9.0, 14.0 + 26.0 * t_).rotated(-a.yaw) * s
			_put(rows.pebble, foot, Vector3(out.x, 2.0 + sin(t_ * PI) * 9.0, out.y), (3.4 - 2.4 * t_) * s, i, Color(0.72, 0.52, 0.36))
	return maxf(up, 0.0) if sails else 0.0


## Bolts and nets on their way, and what a mine leaves in the air. See WGDefense.sights.
func _put_shots(rows: Dictionary, eye: Vector3) -> void:
	if armies == null or not armies.exists() or armies.defense.sights.is_empty():
		return
	var layer := terrain.relief.layer
	for x: Dictionary in armies.defense.sights:
		var age: float = towns.clock - x.at
		var from := _ground(x.from)
		var to := _ground(x.to)
		if towns.layer_at(Vector2i(x.from.floor())) != layer or eye.distance_to(to) > GONE:
			continue
		if not _sees(x.from) and not _sees(x.to):
			continue
		moving = moving or running
		var s := clampf(eye.distance_to(to) / NEAR, 1.0, MOST)
		match x.what:
			"shot":
				var t := age / 0.55
				if t < 1.0:
					var a := from + Vector3(0, (WGDefenseMeshes.DECK + 6.0) * s, 0)
					var b := to + Vector3(0, 6.0, 0)
					var p := a.lerp(b, t) + Vector3(0, sin(t * PI) * 14.0, 0)
					var way := b - a + Vector3(0, cos(t * PI) * 14.0 * PI, 0)
					rows.bolt.append_array(WGDefenseMeshes.aimed(Vector2(p.x, p.z), p.y - _under_foot(p), way, 1.5 * s))
			"net":
				var t := minf(age / 0.7, 1.0)
				var p := (from + Vector3(0, 18.0 * s, 0)).lerp(to + Vector3(0, 9.0 * s, 0), t) + Vector3(0, sin(t * PI) * 30.0, 0)
				_put(rows.net, p, Vector3(0, p.y - _under_foot(p), 0), lerpf(5.0, 21.0, t) * s, age * 2.0 * (1.0 - t * 0.9))
			"blast":
				for i in 14:
					var a := WGHash.unit(83, i) * TAU
					var out := (6.0 + 24.0 * WGHash.unit(84, i)) * (1.0 - pow(1.0 - minf(age / 1.2, 1.0), 3.0)) * s
					var fade := 1.0 - smoothstep(1.3, WGDefense.SHOWN, age)
					var tone := Color("#a45f98").lerp(Color("#6f4a2c"), WGHash.unit(85, i))
					_put(rows.burst, to + Vector3(cos(a) * out, 0, sin(a) * out), Vector3(0, (3.0 + age * 12.0 * WGHash.unit(86, i)) * s, 0), (6.0 + 9.0 * WGHash.unit(87, i)) * fade * s, a, tone)


func _under_foot(at: Vector3) -> float:
	return terrain.surface_height(Vector2(at.x, at.z), true)


## Where the ballistas look: at what they shot last. By the place of the tower.
func _on_shot(player: int, what: String, _them: int, at: Vector2, from: Vector2) -> void:
	if what != "shot":
		return
	for b: Dictionary in towns.towns[player].buildings:
		if b.at == from:
			_aims[b.at] = (at - from).angle()
			dirty = true


## A mount, a vehicle or an engine of an army. Returns where the feet of its rider are, or INF if nobody sits on it.
func _put_machine(rows: Dictionary, player: int, body: String, at: Transform3D, size: float, a: Dictionary, walks: bool, color: Color) -> Vector3:
	var key := "%d %s" % [player, body]
	if not _rigs.has(key):
		_rigs[key] = towns.makes.rig(player, body)
	var k: Dictionary = _rigs[key]
	if k.is_empty():
		return Vector3.INF
	var spec := {}
	var s := size * 0.95
	if k.has("mount"):
		var one := _mount(k.mount.id)
		if one.is_empty():
			# Still being sculpted.
			return at.origin
		spec = one.spec
		s = size * float(spec.size) * float(k.mount.larger) / VILLAGER
		if k.get("flies", false):
			at.origin.y += size * 0.6
	var big := at * Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3.ZERO)
	var stride := fposmod(a.gone / (s * 0.75), 64.0) if walks else 0.0
	if spec:
		_machine_row(rows, "mount@" + k.mount.id, func(): return _mounts[k.mount.id].mesh, big, Color.WHITE, stride, 0.8 if walks else 0.0, 0.9 if k.get("flies", false) else 0.06)
	_machine_row(rows, "machine@%s:%s" % [body, ",".join(k.parts)], func(): return WGCreatureMesh.mesh_of(WGEngineMeshes.hull(body, k.parts, spec) if spec else WGEngineMeshes.whole(body, k.parts)), big, Color.WHITE)
	_machine_row(rows, "trim@" + body, func(): return WGCreatureMesh.mesh_of(WGEngineMeshes.trim(body, spec)), big, color)
	var seats := WGEngineMeshes.seats(body, spec)
	return big * seats[0] - Vector3(0, size * 0.08, 0) if seats else Vector3.INF


func _machine_row(rows: Dictionary, key: String, make: Callable, at: Transform3D, tint: Color, stride := 0.0, pace := 0.0, beat := 0.0) -> void:
	if not rows.has(key):
		rows[key] = PackedFloat32Array()
		if not _many.has(key):
			_add(key, make.call(), _skin)
	WGBattle3D._row(rows[key], at, tint, stride, pace, beat)


## An animal to ride on, or {} while it is sculpted in a thread.
func _mount(id: String) -> Dictionary:
	if not _mounts.has(id):
		_mounts[id] = {}
		_sculpting[id] = WorkerThreadPool.add_task(_sculpt_mount.bind(id, WGCreatures.new(null, _tables())))
	return _mounts[id]


func _tables() -> WGTables:
	return towns.makes._tables


func _sculpt_mount(id: String, book: WGCreatures) -> void:
	var spec := book.make(id, [])
	_on_mount.call_deferred(id, spec, WGCreatureMesh.arrays(spec, 24))


func _on_mount(id: String, spec: Dictionary, made: Array) -> void:
	if not _sculpting.has(id):
		return
	WorkerThreadPool.wait_for_task_completion(_sculpting[id])
	_sculpting.erase(id)
	_mounts[id] = {"spec": spec, "mesh": WGCreatureMesh.mesh_of(made)}
	dirty = true


## Stars on their way from an artillery to a town, and what is left of those that came down.
func _put_shells(rows: Dictionary, eye: Vector3) -> void:
	if armies == null or not armies.exists():
		return
	var now := towns.clock + towns._left
	var star := func(at: Vector3, s: float, turn: float) -> void:
		_machine_row(rows, "star@", func(): return WGCreatureMesh.mesh_of(WGEngineMeshes.shot("star")), Transform3D(Basis(Vector3(0.3, 1, 0.1).normalized(), turn).scaled_local(Vector3.ONE * s), at), Color.WHITE)
	for s in armies.shells:
		moving = moving or running
		_bursts["%d %d %s" % [s.them, s.id, s.born]] = {"to": s.to, "due": s.due}
		var from := _ground(s.from) + Vector3(0, VILLAGER, 0)
		var to := _ground(s.to)
		var high := from.distance_to(to) * 0.28
		var t := clampf((now - s.born) / (s.due - s.born), 0.0, 1.0)
		var grow := clampf(eye.distance_to(from.lerp(to, t)) / 700.0, 1.0, 4.0)
		for i in 10:
			var back := t - i * 0.016
			if back > 0.0:
				star.call(from.lerp(to, back) + Vector3(0, sin(back * PI) * high, 0), 6.5 * grow * (1.0 - i * 0.085), clock * 6.0 + i)
	for key: String in _bursts.keys():
		var b: Dictionary = _bursts[key]
		var age: float = now - b.due
		if age < 0.0:
			continue
		if age > 2.2:
			_bursts.erase(key)
			continue
		moving = moving or running
		var part := age / 2.2
		var spot := _ground(b.to)
		star.call(spot + Vector3(0, 6, 0), maxf(sin(minf(part * 2.6, 1.0) * PI) * 26.0, 0.01), clock * 8.0)
		for i in 9:
			var way := Vector2.from_angle(i * 0.7) * 44.0 * (1.0 - pow(1.0 - part, 2.0))
			star.call(spot + Vector3(way.x, 3.0 + sin(part * PI) * (14.0 + 3.0 * (i % 3)), way.y), 4.0 * (1.0 - part), clock * 5.0 + i)


## The spies under their blankets, as far as anybody can see them.
func _put_spies(rows: Dictionary, eye: Vector3) -> void:
	seen_spies.clear()
	if armies == null or not armies.exists() or not armies.spies.exists():
		return
	for t in _here():
		var s := armies.spies.spy(t.player)
		var kind := people(t.player)
		if not kind.ready or s.get("done", 0.0) < 1.0 or not armies.spies.seen_by(eyes, t.player):
			continue
		var lifted: bool = held.get("spy", -1) == t.player
		var at := _ground(armies.spies.place_of(s))
		at.y = terrain.surface_height(Vector2(at.x, at.z), true)
		var far := eye.distance_to(at)
		if far > GONE:
			continue
		var walks: bool = s.was != s.at
		moving = moving or running
		var size := VILLAGER * clampf(pow(far / 600.0, 0.9), 1.0, 2.4) * 1.05
		if lifted:
			at.y += 9.0
		else:
			var up := _aloft(s, at, s.yaw, size)
			at.y += up if up > 0.0 else -_under(t, _cell_at(at), at, size)
		var yaw: float = s.yaw + (0.0 if walks else sin(clock * 0.9) * 0.7)
		var c := cos(yaw) * size
		var n := sin(yaw) * size
		var hidden: bool = s.seen.is_empty() and s.phase != "home"
		var tone := Color(0.72, 0.78, 1.0) if hidden else Color.WHITE
		var row := PackedFloat32Array([c, 0.0, n, at.x, 0.0, size, 0.0, at.y, -n, 0.0, c, at.z, tone.r, tone.g, tone.b, 1.0,
			fposmod(s.gone / (size * 0.62), 64.0) if walks else 0.0, 0.5 if walks and not s.has("high") else 0.0, _beat(s), WGHash.unit(t.player, 99)])
		_wear(rows, kind, "near" if far < CLOSE else "far", row)
		_wear(rows, kind, "gear_spy", row)
		seen_spies.append({"player": t.player, "at": at, "tall": size * kind.tall})


## How far above the ground somebody flies, in metres. Hills and cliffs on the way are passed at an even height.
func _aloft(who: Dictionary, at: Vector3, yaw: float, size: float) -> float:
	if not who.has("high"):
		return 0.0
	var high := smoothstep(0.0, 1.0, towns.height_of(who))
	var way := Vector2(-sin(yaw), -cos(yaw))
	var here := Vector2(at.x, at.z)
	var ground := terrain.surface_height(here)
	var even := 0.0
	for i in 7:
		even += terrain.surface_height(here + way * (i - 3) * 22.0) / 7.0
	var top := maxf(even + FLIGHT + size * 0.5 + 6.0 * WGHash.unit(int(who.get("id", 0)), 95), ground + FLIGHT * 0.5)
	return maxf(lerpf(maxf(ground, at.y), top, high) - at.y, 0.01)


## The wings: folded on the ground, and beating in the air. See creature.gdshader.
func _beat(who: Dictionary) -> float:
	return lerpf(-1.0, 1.0, clampf(towns.height_of(who) * 6.0, 0.0, 1.0)) if who.has("high") else -1.0


## How far somebody sinks into what it swims or digs through. Above 0 only for creatures that can do that.
func _under(t: Dictionary, cell: Vector2, at: Vector3, size: float) -> float:
	var ways: Array = towns.nature(t.player).get("ways", [])
	if ways.is_empty() or t.home == "sea" or towns._stands(t.home, cell):
		return 0.0
	if towns._wet(t.home, cell):
		# Up to the neck in the water, or on the bottom where it is shallow.
		return minf(at.y - terrain.surface_height(Vector2(at.x, at.z)) + size * 0.4, 0.0) if ways.has("sea") else 0.0
	return size * 1.6 if ways.has("dig") and not (ways.has("climb") and t.home == "land") else 0.0


func _cell_at(at: Vector3) -> Vector2:
	return terrain.to_cell(at)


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
