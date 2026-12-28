@tool
class_name WGWorld
extends RefCounted
## A finished world. Grids are row-major: index = y * size + x. Heights are metres, sea level is 0.
## Grids are plain arrays, so later tools can edit them at any time.

const FORMAT := 3
const MAGIC := "BOGWORLD"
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
## Biome and resource definitions as they were when the world was made.
var biomes: Array = []
var resource_types: Array = []
## One per layer: { open, floor, ceiling, biome, flooded, water_level }. Open cells are dry unless
## flooded is 1, and the dry part of each layer is always one connected space.
var underground: Array[Dictionary] = []
## { pos: Vector2i, player: int, home: "land" or "sea", scores... }
var starts: Array[Dictionary] = []
## { pos: Vector2i, size: String, home: "land" or "sea" }, always opening into layer 0.
var entrances: Array[Dictionary] = []
## { pos: Vector2i, from: int, to: int }, linking two underground layers.
var shafts: Array[Dictionary] = []
## { id: String, pos: Vector2i, layer: int, amount: int }. Layer -1 is the surface.
var resources: Array[Dictionary] = []
## { land, resources, rivals, entrances, total }, each 0 to 1. 1 means every player is equal.
var fairness: Dictionary = {}
var timings: Dictionary = {}

const _SAVED: PackedStringArray = ["final_seed", "attempts", "size", "height", "water",
	"water_level", "cliff", "passable", "sea_passable", "biome", "biomes", "resource_types", "underground",
	"starts", "entrances", "shafts", "resources", "fairness"]


func index(p: Vector2i) -> int:
	return p.y * size + p.x


func cell_meters() -> float:
	return config.world_meters / size


func save(path: String) -> Error:
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return FileAccess.get_open_error()
	var d := {"magic": MAGIC, "format": FORMAT, "config": config.to_dict()}
	for key in _SAVED:
		d[key] = get(key)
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
	var w := WGWorld.new()
	w.config = WGConfig.from_dict(d.config)
	for key in _SAVED:
		if not d.has(key):
			continue
		if w.get(key) is Array:
			w.get(key).assign(d[key])
		else:
			w.set(key, d[key])
	if int(d.format) < 2:
		# Worlds from 0.1 have no seafloor to use, and everyone starts on land.
		w.sea_passable.resize(w.size * w.size)
		w.config.sea_player_count = 0
		for place in w.starts + w.entrances:
			place.home = "land"
	if int(d.format) < 3:
		for cave in w.underground:
			cave.flooded = PackedByteArray()
			cave.flooded.resize(w.size * w.size)
			cave.water_level = PackedFloat32Array()
			cave.water_level.resize(w.size * w.size)
	return w
