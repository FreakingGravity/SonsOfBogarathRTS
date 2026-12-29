@tool
class_name WGConfig
extends Resource
## Everything that shapes a world. The same config and tables always give the same world.

@export var world_seed: int = 1
## Grid cells along one side. Changes detail, not the general layout.
@export_enum("256:256", "512:512", "1024:1024", "2048:2048") var size: int = 1024
## Real-world length of one side, in metres.
@export var world_meters: float = 16384.0
@export var max_height_m: float = 600.0
@export var max_sea_depth_m: float = 240.0

@export_group("Surface")
@export_range(0.2, 0.85) var land_amount: float = 0.6
@export_range(0.0, 1.0) var mountain_amount: float = 0.5
@export_range(0.0, 1.0) var cliff_amount: float = 0.5
@export_range(0.0, 1.0) var river_amount: float = 0.5
## Negative is colder, positive is hotter.
@export_range(-0.5, 0.5) var temperature_shift: float = 0.0
@export_range(-0.5, 0.5) var moisture_shift: float = 0.0

@export_group("Underground")
@export_range(0, 3) var underground_layers: int = 2
## Share of the map that is open cavern on each layer.
@export_range(0.15, 0.75) var underground_amount: float = 0.45
## Share of the caverns that is under water. Seabed entrances always get a small pool as well.
@export_range(0.0, 0.4) var flooded_amount: float = 0.1
@export_range(0, 80) var entrance_count: int = 32

@export_group("Starts")
@export_range(2, 12) var player_count: int = 6
## How many of those nations start under water. The rest start on land.
@export_range(0, 12) var sea_player_count: int = 2
## Where every nation starts, by player: "land", "sea" or "deep" for the caves. Counts instead of the two
## numbers above. Empty leaves it to them, and nobody starts in the caves.
@export var homes: Array = []
## What the nations that run themselves are like, by player: an id from "tempers" in the army rules, or "".
@export var tempers: Array = []
## Worlds scoring below this are rerolled, up to max_attempts.
@export_range(0.0, 1.0) var fairness_target: float = 0.75
@export_range(1, 10) var max_attempts: int = 4


## How many nations there are.
func nations() -> int:
	return homes.size() if not homes.is_empty() else player_count


## How many of them start somewhere.
func living_in(home: String) -> int:
	if not homes.is_empty():
		return homes.count(home)
	var sea := mini(sea_player_count, player_count)
	return {"sea": sea, "land": player_count - sea}.get(home, 0)


func to_dict() -> Dictionary:
	var out := {}
	for p in get_script().get_script_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out[p.name] = get(p.name)
	return out


static func from_dict(d: Dictionary) -> WGConfig:
	var c := WGConfig.new()
	for key in d:
		if key in c:
			c.set(key, d[key])
	return c
