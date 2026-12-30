@tool
class_name WGCrops
extends RefCounted
## What the nations grow: every kind of body eats one crop, and every region of the world grows its own strain of
## it. Only looks and names follow from this. All of it comes from 73_crops.json. A crop is known by its key, such
## as "grain-dry".

const REGIONS: PackedStringArray = ["green", "dry", "cold", "wet", "ash", "cave", "sea"]
const FORMS: PackedStringArray = ["caps", "grain", "seeds", "berries", "gourds", "kelp", "clams", "pods", "roots"]
const USUAL := "caps-green"

## Which crop every nation eats, such as "grain". Those that are missing eat what plain goblins eat.
var eaten: PackedStringArray = []

var _crops := {}
var _zones := {}
var _regions := {}


func _init(tables: WGTables) -> void:
	for c in tables.crops:
		_crops[c.id] = c
	_zones = tables.crop_rules.get("zones", {})
	for region: String in tables.crop_rules.get("regions", {}):
		for biome: String in tables.crop_rules.regions[region]:
			_regions[biome] = region


func exists() -> bool:
	return not _crops.is_empty()


## The crop a body eats, or that of the body an animal is made from.
static func eaten_by(body: String, under: String, list: Array) -> String:
	for id: String in [body, under]:
		for c: Dictionary in list:
			if id != "" and id in c.get("bodies", []):
				return c.id
	return "caps"


func region(biome: Dictionary) -> String:
	return _regions.get(biome.get("id", ""), _zones.get(biome.get("zone", ""), "green"))


func key(player: int, biome: Dictionary) -> String:
	if not exists():
		return USUAL
	var crop := eaten[player] if player < eaten.size() else "caps"
	return "%s-%s" % [crop if _crops.has(crop) else _crops.keys()[0], region(biome)]


## The words and colors of a crop: { name, many, say, main, leaf, mark, patch, text }. {} without tables.
func strain(crop: String) -> Dictionary:
	var c: Dictionary = _crops.get(crop.get_slice("-", 0), {})
	if c.is_empty():
		return {}
	var out: Dictionary = c.strains[crop.get_slice("-", 1)].duplicate()
	out.patch = str(c.patch) % out.name
	out.text = c.text
	out.say = out.get("say", out.many)
	return out


## Lines speak of caps, whatever it is that grows.
func said(line: String, crop: String) -> String:
	var s := strain(crop)
	if s.is_empty() or s.say == "caps":
		return line
	return line.replace("caps are", "crops are").replace("caps", s.say)
