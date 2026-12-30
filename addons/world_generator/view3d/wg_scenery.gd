@tool
class_name WGScenery
extends Node3D
## Trees, rocks and cave growth for the 3D view, following the "props" of each biome.
## Every patch of terrain carries the same number of plants. Far patches are larger, so their
## plants are too, like the trees drawn on a paper map. Nothing here affects the world itself.

const KINDS: PackedStringArray = ["conifer", "broadleaf", "jungle", "acacia", "dead_tree", "cactus",
	"rock", "spire", "mushroom", "kelp", "coral", "tuft", "stump"]
## What leaves a stump when somebody clears the land.
const TREES: PackedStringArray = ["conifer", "broadleaf", "jungle", "acacia", "dead_tree"]
## Plants along one side of a patch.
const ACROSS := 10
## Small growth close to the camera: tile width and how far it reaches, in metres.
const NEAR_TILE := 64.0
const NEAR_REACH := 230.0
## Plants keep this far from crystals, shrines and workshops, in metres.
const CLEARING := 30.0
## Time per frame for filling new patches.
const BUDGET_USEC := 4000

## More cells that plants stay away from, such as around the dragon's lair.
var keep_clear: PackedVector2Array = []
## How bare the ground is at a place in metres, see WGTownGround.at. Nothing grows on paths.
var bare := Callable()
var terrain: WGTerrain3D
var world: WGWorld: set = _set_world
var material := ShaderMaterial.new()
var count := 0
## False in a frame that is busy enough without new patches.
var may_fill := true

var _meshes: Array[MultiMesh] = []
## Finished patches: a buffer of instances for each kind.
var _patches := {}
var _props: Array[Dictionary] = []
## Finished patches that are shown until they are filled again.
var _stale := {}
var _keep_patches := false
## During a cutscene: the world to come, the changed part of the map, and finished patches of it.
var _next: WGWorld
var _changing := Rect2()
var _after := {}
## Patches the camera is on its way to. They are filled before the ones it passes.
var _ahead: Array[Vector4i] = []
## A world whose plants are already in place.
var _planted: WGWorld


func _init() -> void:
	material.shader = preload("res://addons/world_generator/view3d/prop.gdshader")
	for kind in KINDS:
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_colors = true
		m.use_custom_data = true
		m.mesh = WGPropMeshes.scenery(kind)
		var node := MultiMeshInstance3D.new()
		node.multimesh = m
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
		add_child(node)
		_meshes.append(m)


func _set_world(w: WGWorld) -> void:
	world = w
	if _keep_patches:
		return
	clear()
	_props.clear()
	if w == null:
		return
	# Worlds saved before 0.5 have no props of their own, so look them up by id.
	var known := {}
	for b in WGTables.load_default().biomes:
		known[b.id] = b.get("props", {})
	for b in w.biomes:
		_props.append(b.get("props", known.get(b.id, {})))


func clear() -> void:
	_patches.clear()
	_stale.clear()
	_after.clear()


## Plants again wherever the world changed. The area is in cells.
func replant(w: WGWorld, area: Rect2i) -> void:
	if w == _planted:
		return
	_keep_patches = true
	world = w
	_keep_patches = false
	var changed := Rect2(area).grow(2.0)
	for key: Vector4i in _patches.keys():
		if changed.intersects(_cells_of(key)):
			_patches.erase(key)


## Plants an area again after keep_clear changed. The area is in cells.
func clear_area(area: Rect2) -> void:
	for key: Vector4i in _patches.keys():
		if area.intersects(_cells_of(key)):
			_stale[key] = true


func _cells_of(key: Vector4i) -> Rect2:
	var side := float(world.size) / (1 << (WGTerrain3D.LEVELS - 1 - key.x)) if key.w == 0 else NEAR_TILE / world.config.world_meters * world.size
	return Rect2(key.y * side, key.z * side, side, side)


## Draws the plants of this world and of the next one, for a cutscene that turns one into the other.
func begin_change(next: WGWorld, area: Rect2i) -> void:
	_next = next
	_changing = Rect2(area).grow(2.0)
	_after.clear()
	for key: Vector4i in _patches.keys():
		if _changing.intersects(_cells_of(key)):
			_patches.erase(key)


## Fills the patches that the terrain shows right now first, also when the camera moves away again.
func look_ahead() -> void:
	_ahead.clear()
	for p in terrain.patches:
		_ahead.push_front(Vector4i(p.x, p.y, p.z, 0))


## Leaves only the plants of the next world.
func finish_change() -> void:
	if _next == null:
		return
	_keep_patches = true
	world = _next
	_keep_patches = false
	_planted = _next
	_next = null
	_ahead.clear()
	for key in _after:
		_patches[key] = _after[key]
	_after.clear()


func _fill_new(key: Vector4i) -> Dictionary:
	return _fill_both(key) if _next and _changing.intersects(_cells_of(key)) else _fill(key)


## The plants of both worlds in one patch. Old ones that go are marked 2, new ones that come 4.
func _fill_both(key: Vector4i) -> Dictionary:
	var old := _fill(key)
	var kept := world
	# Setting the world would otherwise clear every finished patch.
	_keep_patches = true
	world = _next
	var new := _fill(key)
	world = kept
	_keep_patches = false
	_after[key] = new
	var out := {}
	for kind: int in KINDS.size():
		var a: PackedFloat32Array = old.get(kind, PackedFloat32Array())
		var b: PackedFloat32Array = new.get(kind, PackedFloat32Array())
		if a.is_empty() and b.is_empty():
			continue
		var spots := {}
		for i in range(0, b.size(), 20):
			spots[Vector2(b[i + 3], b[i + 11])] = true
		var rows := PackedFloat32Array()
		for i in range(0, a.size(), 20):
			var row := a.slice(i, i + 20)
			if not spots.erase(Vector2(a[i + 3], a[i + 11])):
				row[19] += 2.0
			rows.append_array(row)
		for i in range(0, b.size(), 20):
			if spots.has(Vector2(b[i + 3], b[i + 11])):
				var row := b.slice(i, i + 20)
				row[19] += 4.0
				rows.append_array(row)
		out[kind] = rows
	return out


## Shows the plants of the patches in view. Returns true while some are still to come.
func refresh() -> bool:
	if world == null or terrain == null or terrain.relief == null or not visible:
		return false
	var wanted: Array[Vector4i] = []
	for p in terrain.patches:
		wanted.append(Vector4i(p.x, p.y, p.z, 0))
	var side := terrain.relief.world_meters
	var tiles := int(side / NEAR_TILE)
	if terrain.eye().y < NEAR_REACH:
		var reach := ceili(NEAR_REACH / NEAR_TILE)
		var here := Vector2i(((Vector2(terrain.eye().x, terrain.eye().z) + Vector2.ONE * side * 0.5) / NEAR_TILE).floor())
		for y in range(maxi(here.y - reach, 0), mini(here.y + reach + 1, tiles)):
			for x in range(maxi(here.x - reach, 0), mini(here.x + reach + 1, tiles)):
				wanted.append(Vector4i(0, x, y, 1))
	if _patches.size() > 2500:
		clear()
	var until := Time.get_ticks_usec() + (BUDGET_USEC if may_fill else 0)
	while not _ahead.is_empty() and Time.get_ticks_usec() < until:
		var key: Vector4i = _ahead.pop_back()
		if not _patches.has(key):
			_patches[key] = _fill_new(key)
	var missing := false
	var rows: Array[PackedFloat32Array] = []
	for k in KINDS.size():
		rows.append(PackedFloat32Array())
	for key in wanted:
		if not _patches.has(key):
			if Time.get_ticks_usec() > until:
				missing = true
				continue
			_patches[key] = _fill_new(key)
			_stale.erase(key)
		elif _stale.has(key):
			if Time.get_ticks_usec() > until:
				missing = true
			else:
				_patches[key] = _fill_new(key)
				_stale.erase(key)
		var patch: Dictionary = _patches[key]
		for k: int in patch:
			rows[k].append_array(patch[k])
	count = 0
	for k in KINDS.size():
		var n := rows[k].size() / 20
		count += n
		if _meshes[k].instance_count < n:
			_meshes[k].instance_count = n + 256
		_meshes[k].visible_instance_count = n
		if n > 0:
			rows[k].resize(_meshes[k].instance_count * 20)
			_meshes[k].buffer = rows[k]
	return missing


## Copies what the terrain knows into the shared material.
func follow_terrain(m := material) -> void:
	for key in ["shape_map", "light_map", "world_size", "cells", "eye", "height_scale", "haze", "show_water", "submerged", "murk"]:
		m.set_shader_parameter(key, terrain.shared(key))


func _fill(key: Vector4i) -> Dictionary:
	var out := {}
	var near := key.w == 1
	var side := terrain.relief.world_meters
	var spacing := (NEAR_TILE if near else side / (1 << (WGTerrain3D.LEVELS - 1 - key.x))) / ACROSS
	var layer := terrain.relief.layer
	var n := world.size
	var cave: Dictionary = world.underground[layer] if layer >= 0 else {}
	var room := Rect2(Vector2(key.y, key.z) * spacing * ACROSS, Vector2.ONE * spacing * ACROSS).grow(CLEARING)
	var clearings: Array[Vector2] = []
	var cleared: Array[Vector2] = []
	for c in world.crystals + (world.shrines if keep_clear.is_empty() else []):
		var spot := (Vector2(c.pos) + Vector2(0.5, 0.5)) / n * side
		if c.get("layer", -1) == layer and room.has_point(spot):
			clearings.append(spot)
	if layer <= 0:
		# In a match nothing stands there before a nation builds it, and what it builds is in keep_clear.
		for s in world.shrines if keep_clear.is_empty() else []:
			if s.get("layer", -1) != layer or not room.grow(WGBogarite.WORKSHOP_METERS.max()).has_point((Vector2(s.pos) + Vector2(0.5, 0.5)) / n * side):
				continue
			for cell in WGBogarite.workshop_spots(world, s):
				var spot := cell / n * side
				if room.has_point(spot):
					clearings.append(spot)
		for cell in keep_clear:
			var spot := cell / n * side
			if room.has_point(spot):
				cleared.append(spot)
	var walked := layer <= 0 and bare.is_valid()
	for i in ACROSS * ACROSS:
		var c := Vector2i(key.y * ACROSS + i % ACROSS, key.z * ACROSS + i / ACROSS)
		var id := c
		# A plant on a large patch is one of the four that stood there on the patches below it.
		for level in range(key.x, 0, -1):
			id = id * 2 + _heir(level, id)
		var fine := NEAR_TILE / ACROSS if near else side / (1 << (WGTerrain3D.LEVELS - 1)) / ACROSS
		var salt := 200 if near else 100
		var at := (Vector2(id) + Vector2(WGHash.unit(salt, 1, id.x, id.y), WGHash.unit(salt, 2, id.x, id.y))) * fine
		if not clearings.is_empty() and clearings.any(func(c): return at.distance_squared_to(c) < CLEARING * CLEARING):
			continue
		var least := INF
		for spot in cleared:
			least = minf(least, at.distance_squared_to(spot))
		var cut := least < CLEARING * CLEARING
		if cut and (near or least < 18.0 * 18.0 or key.x > 1):
			continue
		var trail: float = bare.call(at - Vector2.ONE * side * 0.5) if walked else 0.0
		if trail > (0.42 if near else 0.3):
			continue
		var cell := Vector2i(at / side * n).clampi(0, n - 1)
		var j := cell.y * n + cell.x
		if layer >= 0:
			if cave.open[j] == 0 or cave.flooded[j]:
				continue
			# Keep clear of the walls, whose slope reaches into the next cell.
			if j % n < 1 or j < n or cave.open[j - 1] + cave.open[j + 1] + cave.open[j - n] + cave.open[j + n] < 4:
				continue
		elif world.cliff[j] or world.water[j] > WGWorld.Water.OCEAN:
			continue
		var biome: int = world.biome[j] if layer < 0 else cave.biome[j]
		var kind := _roll(_props[biome], WGHash.unit(salt, 3, id.x, id.y), near)
		if kind < 0:
			continue
		if cut and (not KINDS[kind] in TREES or WGHash.unit(salt, 6, id.x, id.y) > 0.6):
			continue
		var chance := WGHash.unit(salt, 4, id.x, id.y)
		var tall := spacing * lerpf(0.62, 1.05, chance) * (0.42 if near else 1.0)
		if KINDS[kind] == "rock" and not near:
			tall *= 0.55
		if cut:
			kind = KINDS.find("stump")
			tall = 9.0 + 5.0 * chance
		# Leaves lean towards the colour of the ground they grow on.
		var tint := Color.WHITE.lerp(Color(str(world.biomes[biome].color)).lightened(0.35), 0.35) * lerpf(0.86, 1.08, WGHash.unit(salt, 5, id.x, id.y))
		var parent := Vector2i(c.x >> 1, c.y >> 1)
		var heir := 1.0 if key.x < WGTerrain3D.LEVELS - 1 and c - parent * 2 == _heir(key.x + 1, parent) else 0.0
		if not out.has(kind):
			out[kind] = PackedFloat32Array()
		out[kind].append_array([tall, 0.0, 0.0, at.x - side * 0.5, 0.0, tall, 0.0, 0.0, 0.0, 0.0, tall, at.y - side * 0.5,
			tint.r, tint.g, tint.b, 1.0,
			-NEAR_REACH if near else spacing * ACROSS, heir, chance * TAU * 7.0, 0.0 if key.x == WGTerrain3D.LEVELS - 1 else 1.0])
	return out


func _heir(level: int, id: Vector2i) -> Vector2i:
	var roll := int(WGHash.unit(101, level, id.x, id.y) * 4.0)
	return Vector2i(roll & 1, roll >> 1)


## Picks a kind by its share of the ground. Close up, only grass and stones.
func _roll(props: Dictionary, roll: float, near: bool) -> int:
	for id: String in props:
		if (id == "tuft") != near:
			continue
		roll -= float(props[id])
		if roll < 0.0:
			return KINDS.find(id)
	return KINDS.find("rock") if near and roll > 0.985 - float(props.get("tuft", 0.0)) and not props.is_empty() else -1
