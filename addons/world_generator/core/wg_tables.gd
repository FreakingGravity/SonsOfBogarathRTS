@tool
class_name WGTables
extends RefCounted
## Loads the biome and resource roll tables and the cards of the world deck from every .json file in the table folders.
## Later files win, so an update can add an entry, replace one by id, or retire it with weight 0.

const BUILT_IN := "res://addons/world_generator/tables"
const GAME := "res://world_tables"
const ZONES: PackedStringArray = ["land", "coast", "mountain", "ocean", "deep_ocean", "underground", "flooded_cave"]

var biomes: Array[Dictionary] = []
var resources: Array[Dictionary] = []
var cards: Array[Dictionary] = []
## Bodies, base animals and the cards that change them. See WGCreatures and 40_creatures.json.
var bodies: Array[Dictionary] = []
var animals: Array[Dictionary] = []
var creature_cards: Array[Dictionary] = []
## What creatures say in the creator, by situation.
var creature_lines := {}
## Giants that visit the map, and when. See WGGiants and 50_giants.json.
var giants: Array[Dictionary] = []
var giant_rules := {}
## The dragon and how it deals with nations. See WGDragon and 60_dragon.json.
var dragon := {}
## Numbers for crystals, spheres and shrines. See 30_bogarite.json.
var bogarite := {}
## The towns and what can be built in them. See WGTowns and 70_towns.json.
var town := {}
var town_buildings: Array[Dictionary] = []
## Walls, towers and traps. See WGDefense.
var defense := {}
var town_lines := {}
## Markets, and what goods are worth. See WGTrade and 72_trade.json.
var trade := {}
## What every kind of creature grows and eats in every region. See WGCrops and 73_crops.json.
var crops: Array[Dictionary] = []
var crop_rules := {}
## How towns grow into cities. See WGCity and 95_cities.json.
var city := {}
var habits: Array[Dictionary] = []
## Unit cards, battles and their deck. See WGBattle and 80_battles.json.
var battle := {}
var gangs: Array[Dictionary] = []
var battle_plans: Array[Dictionary] = []
var battle_cards: Array[Dictionary] = []
var battle_lines := {}
## Armies on the map and what the Thinking Rock finds out. See WGArmies.
var army := {}
var spy := {}
var ideas: Array[Dictionary] = []
## The branches of the research tree and what its end needs. See WGResearch.
var research := {}
## Commanders, the loyalty of armies and the names of goblins. See WGGuild and 85_commanders.json.
var commander := {}
var names := {}
## Rounds, ages, how islands end, and rare items. See WGCampaign and 90_campaign.json.
var campaign := {}
## Pools of lines a nation can speak with instead of town_lines and battle_lines. See WGNation and 96_voices.json.
var voices: Array[Dictionary] = []
var ages: Array[Dictionary] = []
var endings: Array[Dictionary] = []
var items: Array[Dictionary] = []
## Homes, tools and weapons, and the pieces that change them. See WGMakes and 75_makes.json.
var makes := {}
var make_bases: Array[Dictionary] = []
var make_parts: Array[Dictionary] = []
## What a player could do next, and the ways to win. See WGGoals and 98_goals.json.
var goals: Array[Dictionary] = []
var ways: Array[Dictionary] = []
var errors: PackedStringArray = []


static func load_default() -> WGTables:
	return load_from([BUILT_IN, GAME])


static func load_from(folders: Array) -> WGTables:
	var t := WGTables.new()
	for folder: String in folders:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		var files := DirAccess.get_files_at(folder)
		files.sort()
		for f in files:
			if f.get_extension().to_lower() == "json":
				t._add_file(folder.path_join(f))
	t.validate()
	return t


func _add_file(path: String) -> void:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		errors.append("%s line %d: %s" % [path, json.get_error_line() + 1, json.get_error_message()])
		return
	if not json.data is Dictionary:
		errors.append("%s: the top level must be an object" % path)
		return
	add_data(json.data, path)


func add_data(data: Dictionary, source := "data") -> void:
	for pair in [["biomes", biomes], ["resources", resources], ["cards", cards], ["bodies", bodies], ["animals", animals], ["creature_cards", creature_cards], ["giants", giants], ["town_buildings", town_buildings], ["habits", habits], ["crops", crops], ["gangs", gangs], ["battle_plans", battle_plans], ["battle_cards", battle_cards], ["ideas", ideas], ["ages", ages], ["endings", endings], ["items", items], ["voices", voices], ["make_bases", make_bases], ["make_parts", make_parts], ["goals", goals], ["ways", ways]]:
		var list: Variant = data.get(pair[0], [])
		if not list is Array:
			errors.append("%s: \"%s\" must be a list" % [source, pair[0]])
			continue
		for e in list:
			if not e is Dictionary or not e.get("id") is String or e.id == "":
				errors.append("%s: every entry in \"%s\" needs an id" % [source, pair[0]])
				continue
			_put(pair[1], e)
	for pair in [["bogarite", bogarite], ["giant_rules", giant_rules], ["dragon", dragon], ["creature_lines", creature_lines], ["town", town], ["town_lines", town_lines], ["trade", trade], ["city", city], ["crop_rules", crop_rules], ["battle", battle], ["battle_lines", battle_lines], ["army", army], ["spy", spy], ["commander", commander], ["names", names], ["campaign", campaign], ["makes", makes], ["research", research], ["defense", defense]]:
		var numbers: Variant = data.get(pair[0], {})
		if not numbers is Dictionary:
			errors.append("%s: \"%s\" must be an object" % [source, pair[0]])
			continue
		for key: String in numbers:
			if pair[1].get(key) is Dictionary and numbers[key] is Dictionary:
				pair[1][key] = pair[1][key].merged(numbers[key], true)
			else:
				pair[1][key] = numbers[key]


func _put(target: Array[Dictionary], entry: Dictionary) -> void:
	for i in target.size():
		if target[i].id == entry.id:
			# Only the listed fields change, so an update can tweak a single number.
			target[i] = target[i].merged(entry, true)
			return
	target.append(entry.duplicate(true))


func validate() -> void:
	var known := {}
	for r in resources:
		known[r.id] = true
		if not Color.html_is_valid(str(r.get("color", ""))):
			errors.append("Resource \"%s\" needs a color such as \"#aabbcc\"" % r.id)
		if not str(r.get("home", "both")) in ["land", "sea", "both"]:
			errors.append("Resource \"%s\": home must be land, sea or both" % r.id)
		if not _is_range(r.get("amount", [1, 1])):
			errors.append("Resource \"%s\": amount must be [low, high]" % r.id)
	for b in biomes:
		if not str(b.get("zone", "")) in ZONES:
			errors.append("Biome \"%s\": zone must be one of %s" % [b.id, ", ".join(ZONES)])
		if not Color.html_is_valid(str(b.get("color", ""))):
			errors.append("Biome \"%s\" needs a color such as \"#aabbcc\"" % b.id)
		for key in ["temperature", "moisture", "layers"]:
			if b.has(key) and not _is_range(b[key]):
				errors.append("Biome \"%s\": %s must be [low, high]" % [b.id, key])
		if not b.get("resources", {}) is Dictionary:
			errors.append("Biome \"%s\": resources must be an object of id and weight" % b.id)
			continue
		for r in b.get("resources", {}):
			if r != "none" and not known.has(r):
				errors.append("Biome \"%s\" lists unknown resource \"%s\"" % [b.id, r])
	for zone in ZONES:
		if not biomes.any(func(b): return b.get("zone") == zone and float(b.get("weight", 1.0)) > 0.0):
			errors.append("No biome can be rolled for zone \"%s\"" % zone)
	_check_cards()
	_check_bogarite()
	_check_creatures(known)
	_check_giants()
	_check_towns(known)
	_check_battles()
	_check_campaign()
	_check_makes()
	_check_goals()
	if biomes.size() > 255:
		errors.append("At most 255 biomes are supported")


func _check_cards() -> void:
	var known := ZONES.duplicate()
	for b in biomes:
		known.append(b.id)
	for c in cards:
		var title := "Card \"%s\"" % c.id
		if str(c.get("name", "")) == "":
			errors.append(title + " needs a name")
		if c.has("scene") and not WGCutscene.SCENES.has(str(c.scene)):
			errors.append("%s: scene must be one of %s" % [title, ", ".join(WGCutscene.SCENES.keys())])
		if not c.get("effects") is Array or c.effects.is_empty():
			errors.append(title + " needs a list of effects")
			continue
		for key in ["radius", "size", "copies", "lasts", "grow"]:
			if c.has(key) and not (c[key] is float or c[key] is int):
				errors.append("%s: %s must be a number" % [title, key])
		for e in c.effects:
			if not e is Dictionary or not str(e.get("do", "")) in WGEffects.KINDS:
				errors.append("%s: \"do\" must be one of %s" % [title, ", ".join(WGEffects.KINDS)])
			elif e.do == "biome" and not known.has(str(e.get("biome", ""))):
				errors.append("%s: unknown biome \"%s\"" % [title, e.get("biome", "")])
			elif e.do == "ground" and not str(e.get("shape", "hill")) in WGEffects.SHAPES:
				errors.append("%s: shape must be one of %s" % [title, ", ".join(WGEffects.SHAPES)])
			elif e.do == "turn":
				if not e.get("biomes") is Dictionary:
					errors.append(title + ": turn needs \"biomes\", an object of old and new id")
					continue
				for id in e.biomes:
					for one in [id, e.biomes[id]]:
						if not known.has(str(one)):
							errors.append("%s: unknown biome \"%s\"" % [title, one])


func _check_bogarite() -> void:
	if bogarite.is_empty():
		return
	if not Color.html_is_valid(str(bogarite.get("color", ""))):
		errors.append("Bogarite needs a color such as \"#aabbcc\"")
	for key in ["gather", "sphere_power", "distill_seconds", "spheres_per_draw", "rest_seconds"]:
		_check_number(bogarite, key, "Bogarite", 1.0 if key in ["sphere_power", "spheres_per_draw"] else 0.0)
	for kind in ["home", "wild", "deep"]:
		if not bogarite.get(kind) is Dictionary:
			errors.append("Bogarite: %s must be an object" % kind)
			continue
		for key in ["count", "power", "regrow"]:
			_check_number(bogarite[kind], key, "Bogarite, " + kind, 0.0)
	if not bogarite.get("towers") is Array or bogarite.towers.is_empty():
		errors.append("Bogarite: towers must be a list")
	else:
		for t in bogarite.towers:
			if not t is Dictionary:
				errors.append("Bogarite: every tower must be an object")
				continue
			if not t.get("name") is String:
				errors.append("Bogarite: every tower needs a name")
			for key in ["gather", "regrow"]:
				_check_number(t, key, "Bogarite, tower " + str(t.get("name", "")), 0.0)
	var home: Variant = bogarite.get("home")
	if home is Dictionary and not (home.get("distances") is Array and not home.distances.is_empty()
			and home.distances.all(func(d): return (d is float or d is int) and d > 0)):
		errors.append("Bogarite, home: distances must be a list of metres")


func _check_creatures(resource_ids: Dictionary) -> void:
	var known := {}
	for b in bodies:
		known[b.id] = true
		var title := "Body \"%s\"" % b.id
		if str(b.get("name", "")) == "":
			errors.append(title + " needs a name")
		_check_number(b, "draw", title, 0.0)
		_check_number(b, "play", title, 0.0)
		for key in ["shape", "at_sea", "on_land"]:
			_check_shape(b.get(key, {}), title)
		for m in b.get("moves", ["land"]):
			if not m in WGCreatures.MOVES:
				errors.append("%s: moves must be among %s" % [title, ", ".join(WGCreatures.MOVES)])
		if not str(b.get("spawn", "land")) in WGCreatures.SPAWNS:
			errors.append("%s: spawn must be one of %s" % [title, ", ".join(WGCreatures.SPAWNS.keys())])
		for key: String in b.get("skills", {}):
			if not key in WGNature.SKILLS:
				errors.append("%s: skills must be among %s" % [title, ", ".join(WGNature.SKILLS)])
			else:
				_check_number(b.skills, key, title, 0.1)
		_check_paint(b.get("paint", {}), title)
		_check_traits(b.get("traits", {}), title)
	for a in animals:
		var title := "Animal \"%s\"" % a.id
		if str(a.get("name", "")) == "":
			errors.append(title + " needs a name")
		if not known.has(a.get("body")):
			errors.append("%s: unknown body \"%s\"" % [title, a.get("body", "")])
		for r in a.get("near", []):
			if not resource_ids.has(r):
				errors.append("%s: unknown resource \"%s\"" % [title, r])
		for h in a.get("home", []):
			if not h in WGCreatures.HOMES:
				errors.append("%s: home must be among %s" % [title, ", ".join(WGCreatures.HOMES)])
		if not _is_range(a.get("herd", [3, 5])):
			errors.append(title + ": herd must be [low, high]")
		for m in a.get("moves", []):
			if not m in WGCreatures.MOVES:
				errors.append("%s: moves must be among %s" % [title, ", ".join(WGCreatures.MOVES)])
		if not str(a.get("mind", "graze")) in WGCreatures.MINDS:
			errors.append("%s: mind must be one of %s" % [title, ", ".join(WGCreatures.MINDS)])
		_check_shape(a.get("shape", {}), title)
		_check_paint(a.get("paint", {}), title)
		_check_traits(a.get("traits", {}), title)
		for p in a.get("parts", []):
			_check_part(p, title)
	if not creature_lines.values().all(func(l): return l is Array):
		errors.append("creature_lines must be lists of sentences")
	for c in creature_cards:
		var title := "Creature card \"%s\"" % c.id
		if str(c.get("name", "")) == "":
			errors.append(title + " needs a name")
		if not str(c.get("slot", "")) in WGCreatures.SLOTS and str(c.get("slot", "")) != WGCreatures.FREE:
			errors.append("%s: slot must be one of %s" % [title, ", ".join(WGCreatures.SLOTS)])
		if not c.get("effects") is Array or c.effects.is_empty():
			errors.append(title + " needs a list of effects")
			continue
		for e in c.effects:
			if not e is Dictionary or not str(e.get("do", "")) in WGCreatures.EFFECTS:
				errors.append("%s: \"do\" must be one of %s" % [title, ", ".join(WGCreatures.EFFECTS)])
				continue
			match e.do:
				"part":
					_check_part(e, title)
				"shape":
					for key in ["set", "add", "times"]:
						_check_shape(e.get(key, {}), title, key != "set")
				"most":
					var values: Dictionary = e.duplicate()
					values.erase("do")
					_check_shape(values, title, true)
				"paint":
					_check_paint(e, title)
				"trait":
					_check_traits(e, title)
				"slot":
					_check_number(e, "add", title, 1.0)
				"moves":
					if not str(e.get("add", "")) in WGCreatures.MOVES:
						errors.append("%s: moves must add one of %s" % [title, ", ".join(WGCreatures.MOVES)])
				"mind":
					if not str(e.get("mind", "")) in WGCreatures.MINDS:
						errors.append("%s: mind must be one of %s" % [title, ", ".join(WGCreatures.MINDS)])
				"size", "herd":
					_check_number(e, "times", title, 0.0)
				"element":
					if not e.get("element") is String:
						errors.append(title + ": element needs a name")


func _check_giants() -> void:
	var all: Array = giants.duplicate()
	if not dragon.is_empty():
		all.append(dragon.merged({"id": "dragon", "via": ["sky"], "home": "air", "speed": 1}))
		for key in ["think_seconds", "start_mood"]:
			if not _is_range(dragon.get("rules", {}).get(key)):
				errors.append("Dragon: %s must be [low, high]" % key)
		for key in ["demand_seconds", "drift_per_minute", "fly_speed", "hover_seconds", "gift_sphere", "gift_power", "power_step", "greet", "greet_rest",
				"insult", "pay", "refuse", "ignore", "broken", "jealous", "raid_below", "pact_from", "alliance_from", "raid_calms", "raid_spheres",
				"raid_power", "demand_spheres", "demand_power", "ally_power", "favour_rest"]:
			_check_number(dragon.get("rules", {}).merged({key: "missing"}), key, "Dragon", 1.0 if key in ["fly_speed", "hover_seconds"] else -1000.0)
		if not dragon.get("lines") is Dictionary or not dragon.lines.values().all(func(l): return l is Array):
			errors.append("Dragon: lines must be lists of sentences")
	for g in all:
		var title := "Giant \"%s\"" % g.id
		if str(g.get("name", "")) == "":
			errors.append(title + " needs a name")
		if not bodies.any(func(b): return b.id == g.get("body")):
			errors.append("%s: unknown body \"%s\"" % [title, g.get("body", "")])
		if not g.get("via") is Array or g.via.is_empty() or not g.via.all(func(v): return v in WGGiants.VIAS):
			errors.append("%s: via must list some of %s" % [title, ", ".join(WGGiants.VIAS)])
		if not str(g.get("home", "")) in WGGiants.GIANT_HOMES:
			errors.append("%s: home must be one of %s" % [title, ", ".join(WGGiants.GIANT_HOMES)])
		for key in ["size", "speed"]:
			_check_number(g.merged({key: "missing"}), key, title, 1.0)
		_check_shape(g.get("shape", {}), title)
		_check_paint(g.get("paint", {}), title)
		for p in g.get("parts", []):
			_check_part(p, title)
	if not giants.is_empty():
		for key in ["rest_seconds", "stay_stops", "stop_seconds"]:
			if giant_rules.has(key) and not _is_range(giant_rules[key]):
				errors.append("Giants: %s must be [low, high]" % key)


func _check_towns(resource_ids: Dictionary) -> void:
	if town.is_empty():
		return
	for key in ["folk", "carry", "gather_seconds", "farm_seconds", "haul", "walk", "birth_seconds", "most_folk"]:
		_check_number(town, key, "Town", 1.0)
	for key in ["eat", "birth_food"]:
		_check_number(town, key, "Town", 0.0)
	if town.has("behind"):
		for key in ["pull", "slowest", "fastest", "alone_minutes"]:
			_check_number(town.behind, key, "Town behind", 0.0)
		if not _is_range(town.behind.get("share")):
			errors.append("Town behind: share must be [low, high]")
		if not town.behind.get("alone") is Dictionary:
			errors.append("Town behind: alone must have a number for each of %s" % ", ".join(WGTowns.SIZES.keys()))
		else:
			for key: String in WGTowns.SIZES:
				_check_number(town.behind.alone, key, "Town behind, alone", 0.0)
	_check_goods(town.get("goods"), "Town")
	if town.has("nature"):
		for key in ["power", "least", "most", "fly", "fly_from", "climb", "dig", "dig_stone", "swim_from", "heal", "herd"]:
			_check_number(town.nature, key, "Town nature", 0.0)
	if not town.get("fog", {}) is Dictionary:
		errors.append("Town: fog must be an object of how far everybody sees, in metres")
	else:
		for key: String in town.get("fog", {}):
			if not WGFog.USUAL.has(key):
				errors.append("Town: fog doesn't know \"%s\", only %s" % [key, ", ".join(WGFog.USUAL.keys())])
			_check_number(town.fog, key, "Town fog", 0.0)
	if not town.get("gives") is Dictionary:
		errors.append("Town: gives must be an object of resource and good")
	else:
		for id in town.gives:
			if not resource_ids.has(id):
				errors.append("Town: unknown resource \"%s\"" % id)
			if not town.gives[id] in WGTowns.GOODS:
				errors.append("Town: %s must give one of %s" % [id, ", ".join(WGTowns.GOODS)])
	if not town.get("ranks") is Array or not town.ranks.all(func(r): return r is Dictionary and r.get("name") is String and (r.get("folk") is float or r.get("folk") is int)):
		errors.append("Town: ranks must be a list of name and folk")
	if not town_lines.values().all(func(l): return l is Array):
		errors.append("town_lines must be lists of sentences")
	var known := {}
	for b in town_buildings:
		known[b.id] = true
		var title := "Building \"%s\"" % b.id
		if str(b.get("name", "")) == "":
			errors.append(title + " needs a name")
		_check_goods(b.get("cost"), title, true)
		for key in ["border", "radius"]:
			_check_number(b, key, title, 1.0)
		if not b.get("start", false):
			_check_number(b, "seconds", title, 1.0)
		if b.has("farm") and not b.farm in WGTowns.ALL:
			errors.append("%s: farm must be one of %s" % [title, ", ".join(WGTowns.ALL)])
		if b.has("on") and not b.on in WGTowns.RARE:
			errors.append("%s: on must be one of %s" % [title, ", ".join(WGTowns.RARE)])
		if b.has("works") and (not b.works in WGDefense.WORKS or defense.is_empty()):
			errors.append("%s: works must be one of %s, with their numbers in \"defense\"" % [title, ", ".join(WGDefense.WORKS)])
		for key in ["topple", "sight", "slow_reach", "guard_reach", "firm", "slow", "guard", "settlers", "much", "slim"]:
			if b.has(key):
				_check_number(b, key, title, 0.0)
	if not town.get("roads", []) is Array:
		errors.append("Town: roads must be a list")
	else:
		for r in town.get("roads", []):
			if not r is Dictionary or str(r.get("name", "")) == "":
				errors.append("Town: every road needs a name")
				continue
			_check_number(r, "pace", "Road " + r.name, 0.1)
			_check_goods(r.get("cost"), "Road " + r.name)
	if not town.get("stuff", {}) is Dictionary or not town.get("stuff", {}).keys().all(func(k): return k in WGTowns.ALL):
		errors.append("Town: stuff must be about some of %s" % ", ".join(WGTowns.ALL))
	if town.has("stuff"):
		for key in ["city_apart", "city_folk", "found_folk", "found_most", "found_far", "rare_plenty"]:
			_check_number(town, key, "Town", 1.0)
		for key in ["ground_near", "ground_out"]:
			if not _is_range(town.get(key)):
				errors.append("Town: %s must be [low, high]" % key)
	if town_buildings.filter(func(b): return b.get("start", false) and b.get("drop", false)).size() != 1:
		errors.append("Exactly one town building must have \"start\" and \"drop\"")
	if not town.get("plan") is Array or not town.plan.all(func(id): return known.has(id)):
		errors.append("Town: plan must list known buildings")
	if not trade.is_empty():
		_check_trade()
	if not city.is_empty():
		_check_city()
	if not crops.is_empty():
		_check_crops()
	if not defense.is_empty():
		_check_defense(known)


func _check_defense(known: Dictionary) -> void:
	for key in ["stretch", "mend_seconds"]:
		_check_number(defense, key, "Defense", 1.0)
	for key in ["longest", "out", "army", "hands", "choke"]:
		_check_number(defense.get("line", {}), key, "Defense line", 1.0)
	for b in town_buildings:
		if b.has("row"):
			_check_number(b, "row", "Building \"%s\"" % b.id, 10.0)
	for key in ["breaks", "cover", "gate_share", "least", "from_folk"]:
		_check_number(defense, key, "Defense", 0.0)
	for pair: Array in [["turret", ["health", "reach", "every", "hurt", "range", "fire_every", "luck", "damage", "through"]],
			["net_cage", ["health", "reach", "hold", "every", "range", "down", "stays_down", "fire_every"]],
			["trench", ["reach", "slow", "long", "wide"]], ["mine", ["reach", "hurt", "stun", "range", "blast", "damage"]]]:
		for key: String in pair[1]:
			_check_number(defense.get(pair[0], {}), key, "Defense, " + pair[0], 0.0)
	if not defense.get("walls") is Array:
		errors.append("Defense: walls must be a list, from the lowest to the highest")
	else:
		for w in defense.walls:
			var title := "Wall \"%s\"" % w.get("name", "")
			if not w.get("kind", "") in WGCity.WALLS:
				errors.append("%s: kind must be one of %s" % [title, ", ".join(WGCity.WALLS)])
			_check_goods(w.get("cost"), title)
			_check_number(w, "seconds", title, 1.0)
			_check_number(w, "health", title, 1.0)
	if not defense.get("plan") is Array or not defense.plan.all(func(id): return known.has(id)):
		errors.append("Defense: plan must list known buildings")


func _check_trade() -> void:
	if not town_buildings.any(func(b): return b.get("trade", false)):
		errors.append("Trade: a town building must have \"trade\"")
	for key in ["load", "pace", "least", "wait", "step", "apart", "rate_seconds"]:
		_check_number(trade, key, "Trade", 0.1)
	_check_number(trade, "quarrel_seconds", "Trade", 0.0)
	for key in ["worth", "aim"]:
		if not trade.get(key) is Dictionary:
			errors.append("Trade: %s must be an object of goods and numbers" % key)
			continue
		for good in trade[key]:
			if not good in WGTrade.goods() or not (trade[key][good] is float or trade[key][good] is int) or trade[key][good] <= 0:
				errors.append("Trade: %s must hold numbers above 0 for %s" % [key, ", ".join(WGTrade.goods())])
	if not trade.get("traders") is Array or not trade.traders.all(func(s): return s is Array and s.size() == 2):
		errors.append("Trade: traders must be a list of goblins and traders")


func _check_city() -> void:
	for key in ["from", "most", "field_folk"]:
		_check_number(city, key, "City", 1.0)
	for key in ["houses", "wall_folk"]:
		if not city.get(key) is Array or city[key].is_empty() or not city[key].all(func(n): return (n is float or n is int) and n >= 0):
			errors.append("City: %s must be a list of numbers, one for each age" % key)
	if not city.get("walls") is Array or city.walls.is_empty() or not city.walls.all(func(w): return w in WGCity.WALLS):
		errors.append("City: walls must be a list of %s" % ", ".join(WGCity.WALLS))
	for h in habits:
		var title := "Habit \"%s\"" % h.id
		if not h.id in WGCity.HABITS:
			errors.append("%s: id must be one of %s" % [title, ", ".join(WGCity.HABITS)])
		if str(h.get("name", "")) == "":
			errors.append(title + " needs a name")
		if h.has("sense") and not WGSpies.MARKS.has(h.sense):
			errors.append("%s: sense must be one of %s" % [title, ", ".join(WGSpies.MARKS.keys())])
		for pair in [["bodies", bodies + animals], ["cards", creature_cards]]:
			for id in h.get(pair[0], []):
				if not pair[1].any(func(e): return e.id == id):
					errors.append("%s: unknown %s \"%s\"" % [title, pair[0], id])


func _check_crops() -> void:
	for region: String in crop_rules.get("regions", {}):
		if not region in WGCrops.REGIONS:
			errors.append("Crops: a region must be one of %s" % ", ".join(WGCrops.REGIONS))
		for id in crop_rules.regions[region]:
			if not biomes.any(func(b): return b.id == id):
				errors.append("Crops: unknown biome \"%s\"" % id)
	for zone: String in crop_rules.get("zones", {}):
		if not crop_rules.zones[zone] in WGCrops.REGIONS:
			errors.append("Crops: zone \"%s\" must have one of %s" % [zone, ", ".join(WGCrops.REGIONS)])
	for c in crops:
		var title := "Crop \"%s\"" % c.id
		if not c.id in WGCrops.FORMS:
			errors.append("%s: id must be one of %s" % [title, ", ".join(WGCrops.FORMS)])
		if str(c.get("patch", "")).count("%s") != 1:
			errors.append(title + ": patch needs one %s for the name")
		if str(c.get("text", "")) == "":
			errors.append(title + " needs a text")
		for id in c.get("bodies", []):
			if not bodies.any(func(b): return b.id == id):
				errors.append("%s: unknown body \"%s\"" % [title, id])
		for region in WGCrops.REGIONS:
			var s: Variant = c.get("strains", {}).get(region)
			if not s is Dictionary or not ["name", "many"].all(func(k): return str(s.get(k, "")) != "") or not ["main", "leaf", "mark"].all(func(k): return Color.html_is_valid(str(s.get(k, "")))):
				errors.append("%s: the strain of %s needs name, many, main, leaf and mark" % [title, region])


func _check_battles() -> void:
	if battle.is_empty():
		return
	for key in ["sight", "arm", "muster_room", "card_seconds", "hand", "most_cards"]:
		_check_number(battle, key, "Battle", 1.0)
	_check_number(battle, "card_rest", "Battle", 0.0)
	if not battle.get("talk") is Array or battle.talk.is_empty():
		errors.append("Battle: talk must be a list, from the worst way to communicate to the best")
	else:
		for one in battle.talk:
			if not one is Dictionary or not one.get("orders") is Array or not one.orders.all(func(o): return o in WGBattle.ORDERS):
				errors.append("Battle: every talk needs orders, some of %s" % ", ".join(WGBattle.ORDERS))
				continue
			for key in ["reach", "wait", "keep", "misheard"]:
				_check_number(one, key, "Battle talk \"%s\"" % one.get("id", ""), 0.0)
	for type in WGBattle.TYPES:
		if not battle.get("types", {}).get(type) is Dictionary:
			errors.append("Battle: types needs \"%s\"" % type)
		else:
			_check_number(battle.types[type], "seconds", "Battle type " + type, 10.0)
	var known := {}
	for g in gangs:
		known[g.id] = true
		var title := "Unit \"%s\"" % g.id
		if str(g.get("name", "")) == "":
			errors.append(title + " needs a name")
		if not str(g.get("act", "")) in WGBattle.ACTS:
			errors.append("%s: act must be one of %s" % [title, ", ".join(WGBattle.ACTS)])
		for key in ["folk", "health", "pace"]:
			_check_number(g, key, title, 1.0)
		for key in ["hit", "hurt", "every", "steady"]:
			_check_number(g, key, title, 0.0)
		if g.get("taught", true):
			_check_goods(g.get("cost"), title, true)
			_check_number(g, "slots", title, 1.0)
			_check_number(g, "seconds", title, 1.0)
		if g.has("animal") and not (g.animal is Dictionary and ["land", "sea"].all(func(h): return animals.any(func(a): return a.id == g.animal.get(h)))):
			errors.append(title + ": animal must name a base animal for land and sea")
	for id in ["chief", "mob", "sledges"]:
		if not known.has(id):
			errors.append("Battle: there must be a unit \"%s\"" % id)
	for p in battle_plans:
		if not p.get("gangs") is Array or not p.gangs.all(func(id): return known.has(id)):
			errors.append("Battle plan \"%s\" must list known units" % p.id)
	for c in battle_cards:
		var title := "Battle card \"%s\"" % c.id
		if str(c.get("name", "")) == "":
			errors.append(title + " needs a name")
		_check_number(c, "radius", title, 1.0)
		if not str(c.get("on", "")) in ["own", "foe", "all"]:
			errors.append(title + ": on must be own, foe or all")
		if not c.get("effects") is Array or c.effects.is_empty() or not c.effects.all(func(e): return e is Dictionary and str(e.get("do", "")) in WGBattle.EFFECTS):
			errors.append("%s needs effects, each one of %s" % [title, ", ".join(WGBattle.EFFECTS)])
	_check_armies()
	if not battle_lines.values().all(func(l): return l is Array):
		errors.append("battle_lines must be lists of sentences")
	for v in voices:
		if str(v.get("name", "")) == "":
			errors.append("Voice \"%s\" needs a name" % v.id)
		for place: String in ["town", "battle"]:
			var some: Variant = v.get(place, {})
			if not some is Dictionary or not some.values().all(func(l): return l is Array):
				errors.append("Voice \"%s\": %s must hold lists of sentences" % [v.id, place])
			else:
				for moment: String in some:
					if not WGNation.is_moment(place + "/" + moment):
						errors.append("Voice \"%s\": nobody ever says \"%s\" in %s" % [v.id, moment, place])


func _check_spy() -> void:
	if spy.is_empty():
		return
	for key in ["seconds", "pace", "take_seconds", "patience", "seen_seconds", "catch", "eye_every", "web_every", "spy_every", "wind_seconds"]:
		_check_number(spy, key, "Spy", 0.1)
	for key in ["after", "rest_seconds", "sack", "bolt", "eye_open", "web_open", "spy_open", "eye_reach", "nose_reach", "web_reach", "snow_reach", "beast_reach", "spy_reach"]:
		_check_number(spy, key, "Spy", 0.0)
	_check_goods(spy.get("cost"), "Spy")


func _check_commanders() -> void:
	for key in ["first", "last"]:
		if names.has(key) and (not names[key] is Array or names[key].is_empty() or not names[key].all(func(n): return n is String)):
			errors.append("Names: %s must be a list of names" % key)
	if commander.is_empty():
		return
	if not town_buildings.any(func(b): return b.get("muster", false)):
		errors.append("Commanders: a town building must have \"muster\"")
	_check_number(commander, "bond_seconds", "Commanders", 1.0)
	for key in ["bench", "bond_win", "bond_fight", "follow", "shrink"]:
		_check_number(commander, key, "Commanders", 0.0)
	for how in WGGuild.HOW:
		if not commander.get(how) is Dictionary:
			errors.append("Commanders: \"%s\" must hold the chances defect and shrink" % how)
			continue
		for key in ["defect", "shrink"]:
			_check_number(commander[how], key, "Commanders, " + how, 0.0)
		if float(commander[how].get("defect", 0)) + float(commander[how].get("shrink", 0)) > 1.0:
			errors.append("Commanders: the chances of \"%s\" add up to more than 1" % how)
	for skill in WGTowns.SKILLS:
		if not commander.get("skills", {}).get(skill) is Dictionary or str(commander.skills[skill].get("name", "")) == "":
			errors.append("Commanders: skills needs \"%s\" with a name" % skill)
	if not commander.get("levels") is Array or commander.levels.is_empty():
		errors.append("Commanders: levels must be a list of loyalty and name")
	if not commander.get("rebels") is Dictionary:
		errors.append("Commanders: rebels must be an object")
		return
	for key in ["folk", "most_folk", "near", "far"]:
		_check_number(commander.rebels, key, "Rebels", 1.0)
	for key in ["most", "rest_seconds"]:
		_check_number(commander.rebels, key, "Rebels", 0.0)
	_check_goods(commander.rebels.get("goods"), "Rebels")
	if not commander.rebels.get("plan") is Array or not commander.rebels.plan.all(func(id): return town_buildings.any(func(b): return b.id == id)):
		errors.append("Rebels: plan must list known buildings")


func _check_armies() -> void:
	_check_spy()
	_check_commanders()
	for key in ["armies", "slots", "keep_folk", "pace", "heal_seconds", "rest_seconds"]:
		_check_number(army, key, "Army", 0.1)
	for key in ["attack_after", "town_share", "town_most", "ambush_least", "ambush_most", "hill_power", "field_food"]:
		_check_number(army, key, "Army", 0.0)
	for key in ["visit_after", "calm_seconds"]:
		if army.has(key):
			_check_number(army, key, "Army", 0.0)
	if battle_plans.is_empty():
		errors.append("Battle: there must be at least one plan")
	if army.has("shell"):
		for key in ["reach", "every", "shells", "flight"]:
			_check_number(army.shell, key, "Army, shell", 1.0)
	var all := ideas.map(func(i): return i.id)
	for i in ideas:
		var title := "Idea \"%s\"" % i.id
		if str(i.get("name", "")) == "":
			errors.append(title + " needs a name")
		_check_goods(i.get("cost"), title, true)
		_check_number(i, "seconds", title, 1.0)
		if i.has("charge"):
			_check_number(i, "charge", title, 0.0)
		if not i.get("gives") is Dictionary or not i.gives.keys().all(func(k): return k in WGResearch.NUMBERS or k in ["town", "gang"]):
			errors.append("%s: gives must hold town, gang, %s" % [title, ", ".join(WGResearch.NUMBERS)])
		else:
			_check_factors(i.gives.get("town", {}), WGCampaign.TOWN, title)
			_check_factors(i.gives.get("gang", {}), WGCampaign.GANG, title)
		if _needs_itself(i.id, i.id, []):
			errors.append(title + ": needs must not lead back to itself")
		for n: String in _needs(i):
			if not n in all:
				errors.append("%s: needs \"%s\", which is no idea" % [title, n])
		if research.has("branches") and i.get("branch", "tech") != "" and not research.branches.any(func(b): return b.id == i.get("branch", "tech")):
			errors.append(title + ": branch must be one of the branches of the research tree")
	for end in research.get("ends", []):
		if not end in all:
			errors.append("Research: ends lists \"%s\", which is no idea" % end)
	for one in town_buildings + gangs:
		if one.has("idea") and not one.idea in all:
			errors.append("\"%s\" waits for \"%s\", which is no idea" % [one.id, one.idea])


static func _needs(i: Dictionary) -> Array:
	var from: Variant = i.get("needs", "")
	return from if from is Array else ([from] if from != "" else [])


func _needs_itself(id: String, from: String, seen: Array) -> bool:
	for i in ideas:
		if i.id != from:
			continue
		for n: String in _needs(i):
			if n == id:
				return true
			if not n in seen:
				seen.append(n)
				if _needs_itself(id, n, seen):
					return true
	return false


func _check_campaign() -> void:
	if campaign.is_empty():
		return
	for key in ["islands", "needs", "embers", "claim_seconds", "least_nodes", "reset_seconds", "doom_seconds"]:
		_check_number(campaign, key, "Campaign", 1.0)
	var modes: Variant = campaign.get("modes")
	if not modes is Dictionary or not modes.has("pve") or not modes.values().all(func(m): return m is Dictionary and m.get("players") is Array and not m.players.is_empty()):
		errors.append("Campaign: modes must have \"pve\", and each needs its players")
	if not campaign.get("feats") is Dictionary:
		errors.append("Campaign: feats must be an object")
	else:
		for key in ["hero_kills", "career_kills", "last_one", "odds", "dig", "birth", "glory_most", "luck_most"]:
			_check_number(campaign.feats, key, "Campaign feats", 0.0)
	if not campaign.get("scores", {}) is Dictionary or not campaign.get("scores", {}).keys().all(func(k): return k in WGCampaign.SCORES):
		errors.append("Campaign: scores must hold points for %s" % ", ".join(WGCampaign.SCORES))
	else:
		for key: String in campaign.get("scores", {}):
			_check_number(campaign.scores, key, "Campaign scores", 0.0)
	if ages.is_empty():
		errors.append("Campaign: there must be an age to start in")
	elif ages[0].get("reset", false):
		errors.append("Campaign: the first age can't be one that only the great reset leads to")
	var known := {}
	for c in cards:
		known[c.id] = true
	for a in ages:
		if str(a.get("name", "")) == "":
			errors.append("Age \"%s\" needs a name" % a.id)
		_check_factors(a.get("town", {}), WGCampaign.TOWN, "Age \"%s\"" % a.id)
		_check_factors(a.get("battle", {}), WGCampaign.GANG, "Age \"%s\"" % a.id)
		_check_goods(a.get("goods", {}), "Age \"%s\"" % a.id)
	for how in WGCampaign.HOW:
		if not endings.any(func(e): return e.get("how", "") == how):
			errors.append("Campaign: there must be an ending for \"%s\"" % how)
	for e in endings:
		var title := "Ending \"%s\"" % e.id
		if not str(e.get("how", "")) in WGCampaign.HOW and e.get("how", "") != WGCampaign.PAST:
			errors.append("%s: how must be one of %s" % [title, ", ".join(WGCampaign.HOW)])
		for id in e.get("cards", []) + ([e.get("omen", ""), e.get("scene", "")] if e.get("how", "") == "doom" else []):
			if not known.has(id):
				errors.append("%s names an unknown world card \"%s\"" % [title, id])
		var fresh := WGConfig.new()
		if not e.get("shift", {}) is Dictionary or not e.get("shift", {}).keys().all(func(k): return k in fresh):
			errors.append(title + ": shift must hold settings of a world")
	for i in items:
		var title := "Item \"%s\"" % i.id
		if not str(i.get("for", "")) in ["gang", "town"]:
			errors.append(title + ": for must be gang or town")
			continue
		_check_factors(i.get("gives"), WGCampaign.GANG if i.for == "gang" else WGCampaign.TOWN, title)


func _check_makes() -> void:
	if makes.is_empty():
		return
	for key in ["think", "spare_metres", "card_seconds", "card_lasts"]:
		_check_number(makes, key, "Makes", 1.0)
	_check_number(makes, "ruin_share", "Makes", 0.0)
	_check_number(makes, "card_clear", "Makes", 0.0)
	_check_number(makes, "card_town_share", "Makes", 0.0)
	_check_number(makes, "card_size", "Makes", 0.05)
	_check_number(makes, "card_wild_metres", "Makes", 0.0)
	var known := {}
	for c in cards:
		known[c.id] = true
	var lands := {}
	for b in biomes:
		lands[b.id] = true
	for id in makes.get("world_cards", []):
		if not known.has(id):
			errors.append("Makes: world_cards names an unknown world card \"%s\"" % id)
	var woes: Dictionary = makes.get("woes", {})
	for woe: String in woes:
		var title := "Woe \"%s\"" % woe
		for key in ["gather", "farm", "grow"]:
			_check_number(woes[woe], key, title, 0.05)
		for id in woes[woe].get("cards", []):
			if not known.has(id):
				errors.append("%s names an unknown world card \"%s\"" % [title, id])
		for id in woes[woe].get("biomes", []):
			if not lands.has(id):
				errors.append("%s names an unknown biome \"%s\"" % [title, id])
	for b in make_bases:
		var title := "Base \"%s\"" % b.id
		if not str(b.get("for", "")) in WGMakes.ALL:
			errors.append("%s: for must be one of %s" % [title, ", ".join(WGMakes.ALL)])
			continue
		if not ages.is_empty() and not ages.any(func(a): return a.id == b.get("age", "")):
			errors.append(title + ": age must be a known age")
		if not b.get("slots") is Array or not b.slots.all(func(s): return s in WGMakes.SLOTS[b.for]):
			errors.append("%s: slots must be some of %s" % [title, ", ".join(WGMakes.SLOTS[b.for])])
		_check_goods(b.get("cost"), title)
		_check_factors(b.get("gives", {}), WGMakes.GIVES[b.for], title)
		if b.for in WGMakes.MACHINES:
			_check_rig(b.get("rig"), title)
			if b.get("needs", "") != "" and not ideas.any(func(i): return i.id == b.needs):
				errors.append(title + ": needs a known idea")
		if b.for == "home":
			_check_number(b, "beds", title, 1.0)
			_check_goods(b.get("price"), title)
	for kind: String in makes.get("start", {}):
		if not make_bases.any(func(b): return b.id == makes.start[kind] and b.get("for", "") == kind):
			errors.append("Makes: start needs a known base for \"%s\"" % kind)
	for p in make_parts:
		var title := "Piece \"%s\"" % p.id
		if not str(p.get("for", "")) in WGMakes.ALL:
			errors.append("%s: for must be one of %s" % [title, ", ".join(WGMakes.ALL)])
			continue
		if not p.get("slot", "") in WGMakes.SLOTS[p.for]:
			errors.append("%s: slot must be one of %s" % [title, ", ".join(WGMakes.SLOTS[p.for])])
		if not p.get("from") is Array or p.from.is_empty() and not p.for in WGMakes.MACHINES or not p.from.all(func(id): return known.has(id)):
			errors.append(title + ": from must list known world cards")
		if not p.get("proof", []).all(func(w): return woes.has(w)):
			errors.append(title + ": proof must list known woes")
		if p.has("homes") and (not p.homes is Array or p.homes.is_empty() or not p.homes.all(func(h): return h in ["land", "sea", "deep"])):
			errors.append(title + ": homes must list land, sea or deep")
		if not p.get("unless", []) is Array or not p.get("unless", []).all(func(way): return way == "land" or way in WGNature.WAYS):
			errors.append(title + ": unless must list ways to get around")
		if not p.get("does", []).all(func(d): return d in WGMakes.DOES):
			errors.append("%s: does must be some of %s" % [title, ", ".join(WGMakes.DOES)])
		_check_goods(p.get("cost"), title)
		_check_factors(p.get("gives", {}), WGMakes.GIVES[p.for], title)
		for g: String in p.get("on", {}):
			if g != "wet" and not woes.has(g):
				errors.append("%s: on must hold known woes or \"wet\"" % title)
			_check_factors(p.on[g], WGMakes.GIVES[p.for], title)


## What a gang on a machine is like: all numbers of a unit that its way of fighting asks for.
func _check_rig(rig: Variant, title: String) -> void:
	if not rig is Dictionary or not str(rig.get("act", "")) in WGBattle.ACTS:
		errors.append("%s: rig needs an act, one of %s" % [title, ", ".join(WGBattle.ACTS)])
		return
	for key in ["folk", "slots", "seconds", "health", "pace"]:
		_check_number(rig, key, title, 1.0)
	for key in ["hit", "hurt", "every", "steady", "march"] + (["far", "near", "splash", "load", "flight", "breaks"] if rig.act == "siege" else []):
		_check_number(rig, key, title, 0.0)
	_check_goods(rig.get("cost"), title)


func _check_goals() -> void:
	for g in goals:
		var title := "Goal \"%s\"" % g.id
		for key in ["name", "text"]:
			if str(g.get(key, "")) == "":
				errors.append("%s needs a %s" % [title, key])
		_check_number(g, "order", title, 0.0)
		if not g.get("done") is Dictionary or g.done.is_empty():
			errors.append(title + ": done must be an object of facts and numbers")
		for key in ["when", "done"]:
			_check_facts(g.get(key, {}), title)
		var show: String = str(g.get("show", ""))
		if show.begins_with("shelf:") and not town_buildings.any(func(b): return b.id == show.trim_prefix("shelf:")):
			errors.append("%s: show names an unknown building" % title)
		if show.begins_with("page:") and not show.trim_prefix("page:") in WGWarBook.PAGES:
			errors.append("%s: show names an unknown page of the book" % title)
	for w in ways:
		var title := "Way to win \"%s\"" % w.id
		for key in ["name", "text"]:
			if str(w.get(key, "")) == "":
				errors.append("%s needs a %s" % [title, key])
		if not w.get("steps") is Array or w.steps.is_empty() or not w.steps.all(func(s): return s is Dictionary and s.get("fact") is String and s.has("of")):
			errors.append(title + ": steps must be a list of objects with fact and of")
			continue
		for s in w.steps:
			_check_facts({s.fact: s.of}, title)


## Facts are checked as far as the tables know them. The others belong to WGGoals.
func _check_facts(some: Variant, title: String) -> void:
	if not some is Dictionary:
		errors.append(title + ": conditions must be objects of facts and numbers")
		return
	var known := {"built": town_buildings, "idea": ideas, "gang": gangs, "way": ways}
	for key: String in some:
		var much: Variant = some[key]
		if not (much is float or much is int or much is String or (much is Array and much.size() == 2)):
			errors.append("%s: %s needs a number, [low, high] or the name of a fact" % [title, key])
		var from := key.get_slice(":", 0)
		if key.contains(":") and known.has(from) and not known[from].any(func(o): return o.id == key.get_slice(":", 1)):
			errors.append("%s: unknown fact \"%s\"" % [title, key])


func _check_factors(some: Variant, known: PackedStringArray, title: String) -> void:
	if not some is Dictionary or not some.keys().all(func(k): return k in known and (some[k] is float or some[k] is int) and some[k] > 0.0):
		errors.append("%s: numbers must be for %s" % [title, ", ".join(known)])


## With power, it may cost bogarite as well.
func _check_goods(goods: Variant, title: String, power := false) -> void:
	if not goods is Dictionary:
		errors.append(title + ": goods and costs must be objects")
		return
	for good in goods:
		if not (good in WGTowns.ALL or power and good == "bogarite") or not (goods[good] is float or goods[good] is int):
			errors.append("%s: goods must be numbers for %s" % [title, ", ".join(WGTowns.ALL)])


func _check_part(p: Variant, title: String) -> void:
	if not p is Dictionary or not str(p.get("part", "")) in WGCreatures.PARTS:
		errors.append("%s: part must be one of %s" % [title, ", ".join(WGCreatures.PARTS)])
	elif p.has("color") and not Color.html_is_valid(str(p.color)):
		errors.append(title + ": a part's color must look like \"#aabbcc\"")


func _check_shape(shape: Variant, title: String, numbers := false) -> void:
	if not shape is Dictionary:
		errors.append(title + ": a shape must be an object")
		return
	for key in shape:
		if not WGCreatureMesh.SHAPE.has(key):
			errors.append("%s: a shape has no \"%s\"" % [title, key])
		elif (WGCreatureMesh.SHAPE[key] is String) != (shape[key] is String) or (numbers and shape[key] is String):
			errors.append("%s: wrong kind of value for \"%s\"" % [title, key])


func _check_paint(paint: Variant, title: String) -> void:
	if not paint is Dictionary:
		errors.append(title + ": paint must be an object")
		return
	for key in paint:
		if key in ["do", "mix"]:
			continue
		if not WGCreatureMesh.PAINT.has(key):
			errors.append("%s: paint has no \"%s\"" % [title, key])
		elif key == "pattern":
			if not str(paint[key]) in WGCreatures.PATTERNS:
				errors.append("%s: pattern must be one of %s" % [title, ", ".join(WGCreatures.PATTERNS)])
		elif not Color.html_is_valid(str(paint[key])):
			errors.append("%s: %s must be a color such as \"#aabbcc\"" % [title, key])


func _check_traits(traits: Variant, title: String) -> void:
	if not traits is Dictionary:
		errors.append(title + ": traits must be an object")
		return
	for key in traits:
		if key != "do" and (not key in WGCreatures.TRAITS or not (traits[key] is float or traits[key] is int)):
			errors.append("%s: traits must be numbers for %s" % [title, ", ".join(WGCreatures.TRAITS)])


func _check_number(from: Dictionary, key: String, title: String, least: float) -> void:
	if not (from.get(key) is float or from.get(key) is int) or from[key] < least:
		errors.append("%s: %s must be a number, %d or more" % [title, key, least])


## Teaches a saved world the biomes that were added to the tables later, so cards can use them.
func add_new_biomes(w: WGWorld) -> void:
	var known := {}
	for b in w.biomes:
		known[b.id] = true
	for b in biomes:
		if not known.has(b.id) and w.biomes.size() < 255:
			w.biomes.append(b.duplicate(true))


func _is_range(v: Variant) -> bool:
	return v is Array and v.size() == 2 and (v[0] is float or v[0] is int) \
			and (v[1] is float or v[1] is int) and v[0] <= v[1]


## Rolls one biome. Every candidate draws its own number, so adding an entry only changes
## the regions the new entry wins. The rest of an existing seed keeps its biomes.
func roll_biome(zone: String, temp: float, moist: float, layer: int, roll_seed: int) -> int:
	var best := -1
	var best_score := INF
	# If no entry fits the climate, take the closest one.
	var nearest := -1
	var nearest_gap := INF
	for i in biomes.size():
		var b := biomes[i]
		var w := float(b.get("weight", 1.0))
		if b.zone != zone or w <= 0.0:
			continue
		var gap := _gap(b.get("temperature"), temp) + _gap(b.get("moisture"), moist) \
				+ _gap(b.get("layers"), layer)
		if gap > 0.0:
			if gap < nearest_gap:
				nearest_gap = gap
				nearest = i
			continue
		var score := -log(maxf(WGHash.unit(roll_seed, String(b.id).hash()), 1e-12)) / w
		if score < best_score:
			best_score = score
			best = i
	return best if best >= 0 else nearest


func _gap(limits: Variant, v: float) -> float:
	if limits == null:
		return 0.0
	return maxf(maxf(float(limits[0]) - v, v - float(limits[1])), 0.0)


## Rolls a resource id for a biome, or "" for nothing.
func roll_resource(biome: Dictionary, roll_seed: int) -> String:
	var best := ""
	var best_score := INF
	var table: Dictionary = biome.get("resources", {})
	for id: String in table:
		var w := float(table[id])
		if w <= 0.0:
			continue
		var score := -log(maxf(WGHash.unit(roll_seed, id.hash()), 1e-12)) / w
		if score < best_score:
			best_score = score
			best = id
	return "" if best == "none" else best
