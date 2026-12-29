@tool
class_name WGWorld
extends RefCounted
## A finished world. Grids are row-major: index = y * size + x. Heights are metres, sea level is 0.
## Grids are plain arrays, so later tools can edit them at any time.

const FORMAT := 6
const MAGIC := "BOGWORLD"
## How far the rock between caves rises over their floor in ground(), in metres.
const ROCK := 26.0
enum Water { NONE, OCEAN, LAKE, RIVER, FORD }

var config: WGConfig
## Seed of the attempt that passed. Differs from config.world_seed after a reroll.
var final_seed: int
var attempts: int
var size: int
var height: PackedFloat32Array
var water: PackedByteArray
## Water surface height. Only meaningful where water is not NONE.
var water_level: PackedFloat32Array
var cliff: PackedByteArray
var passable: PackedByteArray
## Seafloor that is flat enough to build on and move along.
var sea_passable: PackedByteArray
var biome: PackedByteArray
## 1 where water is frozen hard enough to walk on. Empty while nothing is.
var ice: PackedByteArray
## Biome and resource definitions as they were when the world was made.
var biomes: Array = []
var resource_types: Array = []
## One per layer: { open, floor, ceiling, biome, flooded, water_level }. Open cells are dry unless
## flooded is 1, and the dry part of each layer is always one connected space.
var underground: Array[Dictionary] = []
## { pos: Vector2i, player: int, home: "land", "sea" or "deep" (the first cave layer), scores... }
var starts: Array[Dictionary] = []
## { pos: Vector2i, size: String, home: "land" or "sea" }, always opening into layer 0.
var entrances: Array[Dictionary] = []
## { pos: Vector2i, from: int, to: int }, linking two underground layers.
var shafts: Array[Dictionary] = []
## { id: String, pos: Vector2i, layer: int, amount: int }. Layer -1 is the surface.
var resources: Array[Dictionary] = []
## Bogarite: { id: int, pos: Vector2i, layer: int, kind: "home", "wild" or "deep", power: float,
## regrow: float (a minute), near: int }. near is the player it was laid out for, -1 in the caves.
var crystals: Array[Dictionary] = []
## One in every home base: { player: int, pos: Vector2i }, and layer: 0 if it is in the caves.
var shrines: Array[Dictionary] = []
## { land, resources, rivals, entrances, total, bogarite }, each 0 to 1. 1 means every player is equal.
## total leaves bogarite out, which is placed after the starts are chosen.
var fairness: Dictionary = {}
var timings: Dictionary = {}
## Only for worlds changed by hand: the world as generated, and the changes. A game that will not
## edit further can set both to null to free memory.
var base: WGWorld
var edits: WGEdits
## The world deck, as WGDeck.to_dict() made it. Its plays are the cards at work.
var deck := {}
## Power, spheres and shrines, as WGBogarite.to_dict() made it.
var bogarite := {}
## What WGCreatures keeps: the bodies, cards and finished creatures of the nations.
var creatures := {}
## What WGGiants and WGDragon keep: who is on the way, and what the dragon thinks of everybody.
var giants := {}
var dragon := {}
## The towns, as WGTowns.to_dict() made them.
var towns := {}
## Islands won, rare items and the state of this round, as WGCampaign.to_dict() made it.
var campaign := {}

var _deep: WGWorld

const _SAVED: PackedStringArray = ["final_seed", "attempts", "size", "height", "water",
	"water_level", "cliff", "passable", "sea_passable", "biome", "ice", "biomes", "resource_types", "underground",
	"starts", "entrances", "shafts", "resources", "crystals", "shrines", "fairness"]


## The layer the nations of a home live on.
static func layer_of(home: String) -> int:
	return 0 if home == "deep" else -1


## The ground the nations of a home live on. For "deep" that is the first cave layer, shown as if it were
## land under the sky: rock is a cliff, dry floor can be walked on. Everything that works on land works on it.
func ground(home: String) -> WGWorld:
	if home != "deep" or underground.is_empty():
		return self
	if _deep == null:
		_deep = _as_land(underground[0])
	return _deep


## Call this after a cave was changed.
func forget_ground() -> void:
	_deep = null


func _as_land(cave: Dictionary) -> WGWorld:
	var w := WGWorld.new()
	w.config = config
	w.final_seed = final_seed
	w.size = size
	w.biomes = biomes
	w.resource_types = resource_types
	w.starts = starts
	w.biome = cave.biome
	var open: PackedByteArray = cave.open
	var flooded: PackedByteArray = cave.flooded
	var floors: PackedFloat32Array = cave.floor
	var level: PackedFloat32Array = cave.water_level
	# The caves lie far below the sea. Here they start a little above it.
	var low := INF
	for i in range(0, open.size(), 7):
		if open[i]:
			low = minf(low, floors[i])
	var up := 40.0 - low if low < INF else 0.0
	w.height.resize(open.size())
	w.water_level.resize(open.size())
	for grid: String in ["water", "cliff", "passable", "sea_passable"]:
		var bytes := PackedByteArray()
		bytes.resize(open.size())
		w.set(grid, bytes)
	for i in open.size():
		w.height[i] = floors[i] + up
		if open[i] == 0:
			w.cliff[i] = 1
			w.height[i] += ROCK
		elif flooded[i]:
			w.water[i] = Water.LAKE
			w.water_level[i] = level[i] + up
		else:
			w.passable[i] = 1
	return w


func index(p: Vector2i) -> int:
	return p.y * size + p.x


func cell_meters() -> float:
	return config.world_meters / size


## A copy that can be changed without affecting this one. Cheap, because grids are shared until then.
func copy() -> WGWorld:
	var w := WGWorld.new()
	w.config = config
	w.timings = timings
	for key in _SAVED:
		var v: Variant = get(key)
		if v is Array:
			w.get(key).assign(v)
		elif typeof(v) in [TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_FLOAT32_ARRAY]:
			w.set(key, v.duplicate())
		else:
			w.set(key, v)
	for l in w.underground.size():
		var cave := {}
		for key in underground[l]:
			cave[key] = underground[l][key].duplicate()
		w.underground[l] = cave
	return w


func _to_dict() -> Dictionary:
	var d := {}
	for key in _SAVED:
		d[key] = get(key)
	return d


func save(path: String) -> Error:
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return FileAccess.get_open_error()
	var d := {"magic": MAGIC, "format": FORMAT, "config": config.to_dict()}
	d.merge(_to_dict())
	if base and edits:
		d.base = base._to_dict()
		d.edits = edits.to_dict()
	if not deck.is_empty():
		d.deck = deck
	if not bogarite.is_empty():
		d.bogarite = bogarite
	if not creatures.is_empty():
		d.creatures = creatures
	if not giants.is_empty():
		d.giants = giants
	if not dragon.is_empty():
		d.dragon = dragon
	if not towns.is_empty():
		d.towns = towns
	if not campaign.is_empty():
		d.campaign = campaign
	f.store_var(d)
	var err := f.get_error()
	f.close()
	return err


## Returns null if the file is missing or is not a world made by this tool.
static func load_file(path: String) -> WGWorld:
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return null
	var d: Variant = f.get_var()
	if not d is Dictionary or d.get("magic") != MAGIC or int(d.get("format", 0)) > FORMAT:
		return null
	var w := _from_dict(d, int(d.format), WGConfig.from_dict(d.config))
	if d.has("edits"):
		w.base = _from_dict(d.base, int(d.format), w.config)
		w.edits = WGEdits.from_dict(d.edits)
	w.deck = d.get("deck", {})
	w.bogarite = d.get("bogarite", {})
	w.creatures = d.get("creatures", {})
	w.giants = d.get("giants", {})
	w.dragon = d.get("dragon", {})
	w.towns = d.get("towns", {})
	w.campaign = d.get("campaign", {})
	if int(d.format) < 6:
		# Worlds from before 0.9 have no bogarite yet. It is laid out as a new world would have it.
		var g := WGGenerator.for_world(w.base if w.base else w)
		g.tables.bogarite = WGTables.load_default().bogarite
		g.add_bogarite()
		if w.base:
			w.crystals = w.base.crystals.duplicate()
			w.shrines = w.base.shrines.duplicate()
			w.fairness.bogarite = w.base.fairness.bogarite
	return w


static func _from_dict(d: Dictionary, format: int, c: WGConfig) -> WGWorld:
	var w := WGWorld.new()
	w.config = c
	for key in _SAVED:
		if not d.has(key):
			continue
		if w.get(key) is Array:
			w.get(key).assign(d[key])
		else:
			w.set(key, d[key])
	if format < 2:
		# Worlds from 0.1 have no seafloor to use, and everyone starts on land.
		w.sea_passable.resize(w.size * w.size)
		w.config.sea_player_count = 0
		for place in w.starts + w.entrances:
			place.home = "land"
	if format < 3:
		for cave in w.underground:
			cave.flooded = PackedByteArray()
			cave.flooded.resize(w.size * w.size)
			cave.water_level = PackedFloat32Array()
			cave.water_level.resize(w.size * w.size)
	return w
