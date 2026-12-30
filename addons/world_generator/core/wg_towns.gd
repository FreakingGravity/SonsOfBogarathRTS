@tool
class_name WGTowns
extends RefCounted
## The towns of the nations: villagers who gather, carry and build, the goods in stock, the borders and the
## supply lines.
##
## Everything a player does goes through assign() and build(). Time moves in fixed steps and nothing is
## rolled by chance, so the same orders at the same time give the same town on every computer. Nations
## with "auto" set run themselves. All numbers come from "town" and "town_buildings" in the roll tables.
##
## Places are in cells of the map. Goods only count once they lie at the hearth. What is dropped at a
## camp has to be hauled there first. Nobody here fights: that is what armies are for, see WGArmies.

## Something a player may want to know: "born", "placed", "built", "load" (gathered something), "empty", "hungry" or "rank". id is the villager
## or building it is about.
signal happened(player: int, what: String, id: int)
## Something between two nations. what is "army" (an army of theirs is on the land of player), "sighted" (a watch fire
## sees one), "raze" (they are pulling something down), "toppled" (it is gone), "claimed" (their totem stands there now)
## or "captured" (they took a city). at is the place in cells.
signal clash(player: int, them: int, what: String, at: Vector2)

const GOODS: PackedStringArray = ["food", "wood", "stone"]
## Goods that only come from the few deposits on the map, see grounds. Everything else about them is in "stuff".
const RARE: PackedStringArray = ["flint", "hides", "bone"]
## Everything a nation can have in stock, and every key a price can have.
const ALL: PackedStringArray = ["food", "wood", "stone", "flint", "hides", "bone"]
## What the vats of the Extraction Towers hold. It is no good like the others: it counts for research, see WGBogarite.
const LIQUID := "bogarite"
## Seconds in one step.
const STEP := 0.2
## How far from the hearth a town can reach, in metres.
## From so many cells on, ways are looked for in blocks.
const LONG := 90.0
const REACH := 1500.0
## What every goblin is good or bad at, from 1 to 5. It counts for commanders, see WGGuild.
const SKILLS: PackedStringArray = ["brawn", "voice", "nerve", "charm"]
## The longest name a goblin can have.
const NAME_LONG := 24
## Seconds between two decisions of a nation that runs itself.
const THINK := 4.0
## What nations are compared by, see size_of(), each with a number that keeps the first few from counting too much.
const SIZES := {"folk": 1.0, "town": 100.0, "ideas": 1.0, "gangs": 2.0, "cities": 0.0}
## Seconds a villager needs to find its feet after it was carried.
const DIZZY := 1.2
## What villagers of older saves still carry from the time when single goblins fought.
const OLD: PackedStringArray = ["arm", "health", "foe", "known", "leg"]
## Room that buildings leave around other things, in metres.
const SHRINE_ROOM := 44.0
const NODE_ROOM := 16.0
## What counts as close to a town that is about to start, in metres.
const NEARBY := 500.0
## How close an army has to stand to put something up or pull it down, in metres.
const HANDS := 130.0
## Room around a deposit, in metres. Only the building that belongs on it can stand there.
const GROUND_ROOM := 34.0

var rules := {}
var kinds := {}
## What villagers say, by situation.
var lines := {}
## What goblins are called: "first" and "last".
var names := {}
## One per nation: { player, home ("land", "sea" or "deep"), auto, goods, grown (seconds towards the next villager), hungry, folk,
## buildings, next }. A building is { id, kind, at, turn, done (0 to 1), store }. One with a supply line also has road (how good
## it is, from 0) and cut (until when nobody can pass) once there is something to say about it. A villager is { id, at,
## was, yaw, gone, job, then, phase, wait, load, path, who, trips }. trips is how much it brings, see _note_trip(). A job is { do, node or id }. who is the goblin itself, see
## person(), and goes along when it joins an army. A nation that split off has "rebel", the nation it came from.
var towns: Array[Dictionary] = []
var clock := 0.0
## The deposits of rare goods: { good, at (cell), home }. They never run dry. Whoever owns the land can put the
## building on one that has its good as "on". One lies near every nation, the next one further out, and the third kind
## halfway to the neighbors.
var grounds: Array[Dictionary] = []
## Who controls a bogarite node, by its id, or -1. Set by the campaign, see WGNodes.
var node_owner := func(_id: int) -> int: return -1
## How cities grow, the kinds of layout, and which one every nation has by the creature it made. See WGCity.
var city := {}
var habits := {}
var habit_ids: PackedStringArray = []
## What every nation grows by the creature it made and the land it lives on. See WGCrops.
var crops: WGCrops
## Nations whose creature has true sight. See WGSpies.
var sharp: Array = []
## What the people of every nation can do because of their creature, see WGNature. Empty for plain goblins.
var natures: Array = []: set = _set_natures
## What a wall looks like, by its step. See WGDefense.
var wall_kinds: PackedStringArray = []
## The rules for lines of trenches and mines.
var line_rules := {}
## The number of the age, from 0. Only the looks of the towns follow from it.
var age := 0
## The power a nation has gathered counts as something it can pay with, under the name "bogarite". Set by WGArmies.
var bogarite: WGBogarite
## The names of ideas, by id.
var idea_names := {}
var _age_names: PackedStringArray = []
var _grown := {}

## What was gathered from each place, by cell.
var _taken := {}
var _nodes := {}
var _world: WGWorld
## The ground the nations of every home live on, by home. See WGWorld.ground().
var _lands := {}
var _left := 0.0
## What every nation lives in, works with and fights with. See WGMakes.
var makes: WGMakes
## Markets, and what nations trade with each other.
var trade: WGTrade
var _grids := {}
## Which piece of connected ground every cell belongs to, by home. 0 is closed.
var _pieces := {}
var _roads := {}
var _routes := {}
var _opens := {}
var _blocked: Array[Vector3] = []
## The template of every nation: { habit, plots }.
var _templates := {}
## The widest border of all kinds of buildings, in metres.
var _widest := 0.0
## How the land around every hearth bends the plan of its town. See WGCity.lay().
var _lays := {}


func _init(world: WGWorld = null, tables: WGTables = null) -> void:
	if tables:
		rules = tables.town
		lines = tables.town_lines
		names = tables.names
		city = tables.city
		for h in tables.habits:
			habits[h.id] = h
		crops = WGCrops.new(tables)
		for b in tables.town_buildings:
			kinds[b.id] = b
		line_rules = tables.defense.get("line", {})
		for w in tables.defense.get("walls", []):
			wall_kinds.append(w.kind)
		makes = WGMakes.new(self, tables)
		for i in tables.ideas:
			idea_names[i.id] = i.name
		for a in tables.ages:
			_age_names.append(a.name)
		trade = WGTrade.new(self, tables)
	if world and exists():
		use(world)
		for s in world.starts:
			_found(s)
		_find_grounds()


## False when the tables have no towns.
func exists() -> bool:
	return not rules.is_empty() and kinds.values().any(func(k): return k.get("start", false))


## Call this after the world changed. Villagers look for a new way.
## ready comes from prepare() for the same world, and saves the game from standing still for a moment.
func use(world: WGWorld, ready := {}) -> void:
	_world = world
	_nodes.clear()
	_grids.clear()
	_pieces.clear()
	_roads.clear()
	_routes.clear()
	_opens.clear()
	_blocked.clear()
	_lands.clear()
	if trade:
		trade.forget_ways()
	if ready.get("world") == world:
		_lands = ready.lands
		_grids = ready.grids
		_pieces = ready.pieces
		_opens = ready.opens
		_lays = ready.lays
	else:
		world.forget_ground()
		_lands = _lands_of(world)
		_lays = {}
	for r in world.resources:
		if r.layer == layer_at(r.pos) and rules.gives.has(r.id):
			_nodes[r.pos] = {"id": r.id, "good": rules.gives[r.id], "amount": r.amount}
	for c in world.crystals:
		if c.layer == layer_at(c.pos):
			_blocked.append(Vector3(c.pos.x + 0.5, c.pos.y + 0.5, SHRINE_ROOM))
	for e in world.entrances:
		_blocked.append(Vector3(e.pos.x + 0.5, e.pos.y + 0.5, SHRINE_ROOM))
	for t in towns:
		for v: Dictionary in t.folk:
			_begin(t, v)
	if clock == 0.0 and not towns.is_empty():
		_find_grounds()


## The grids that are in use now. Give them to prepare().
func maps() -> Array:
	return _grids.keys().filter(func(key): return key is String)


## Where the towns stand. Give them to prepare() too.
func stand() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in towns:
		out.append({"player": t.player, "home": t.home, "buildings": [{"at": hearth(t.player).at}]})
	return out


## Works out the slow part of use() for a world nobody else has yet. It touches no towns, so it can run on a thread.
static func prepare(world: WGWorld, wanted: Array, stand: Array[Dictionary] = []) -> Dictionary:
	var some := WGTowns.new()
	some._world = world
	some._lands = _lands_of(world)
	some.towns = stand
	for t in stand:
		some._lays[t.player] = WGCity.lay(some, t.player)
	for key: String in wanted:
		if key.begins_with("rough "):
			some._rough(key.trim_prefix("rough "))
		else:
			some._wide_grid(key)
	return {"world": world, "lands": some._lands, "grids": some._grids, "pieces": some._pieces, "opens": some._opens, "lays": some._lays}


static func _lands_of(world: WGWorld) -> Dictionary:
	var out := {}
	for home: String in ["land", "sea", "deep"]:
		out[home] = world.ground(home) if home != "deep" or not world.underground.is_empty() else world
	return out


## Takes over the maps that prepare() made for the same world, as far as there are none yet.
func adopt(ready: Dictionary) -> void:
	if ready.get("world") != _world:
		return
	for part: Array in [[_grids, ready.grids], [_pieces, ready.pieces], [_opens, ready.opens]]:
		part[0].merge(part[1])


## The layer that counts at a place of the map: that of the nation starting closest to it. Starts are far
## apart, so a nation in the caves and one under the sky never get in each other's way.
func layer_at(cell: Vector2) -> int:
	var least := INF
	var out := -1
	if _lands["deep"] == _world:
		return out
	for s in _world.starts:
		var far := cell.distance_squared_to(s.pos)
		if far < least:
			least = far
			out = WGWorld.layer_of(s.home)
	return out


## The layer a nation lives on.
func layer_of(player: int) -> int:
	return WGWorld.layer_of(towns[player].home)


# --- Founding ------------------------------------------------------------------------------

func _found(start: Dictionary) -> void:
	var t := {"player": start.player, "home": start.home, "auto": start.player > 0, "goods": {}, "grown": 0.0, "hungry": false,
		"folk": [], "buildings": [], "next": 1}
	for good in ALL:
		t.goods[good] = float(rules.goods.get(good, 0))
	towns.append(t)
	var kind: String = kinds.keys().filter(func(k): return kinds[k].get("start", false))[0]
	var at := Vector2(start.pos) + Vector2(0.5, 0.5)
	# The nearest spot with room for it.
	for i in 240:
		var spot := at + Vector2.from_angle(i * 2.4) * sqrt(i) * 12.0 / _world.cell_meters()
		if _ground_refusal(t, kind, spot) == "":
			at = spot
			break
	_add_building(t, kind, at, 1.0)
	for i in int(rules.folk):
		_add_villager(t, i)


## Whether a nation may still choose where its town starts. Nothing has happened yet, and its player has not set the
## hearth down so far.
func unsettled(player: int) -> bool:
	var t := towns[player]
	return clock == 0.0 and not t.auto and not t.has("rebel") and not t.get("settled", false) and t.buildings.size() == 1 and t.folk.all(func(v): return v.job.is_empty())


## Why a town can't start at a place, or "". The hearth may be carried around the land the nation starts on.
func settle_refusal(player: int, cell: Vector2) -> String:
	var t := towns[player]
	var m := _world.cell_meters()
	var from := hearth(player)
	if from.at.distance_to(cell) * m > float(rules.get("settle", 0.0)):
		return "Too far to carry the hearth."
	var why := _ground_refusal(t, from.kind, cell, from)
	if why != "":
		return why
	for o in towns:
		if o.player != player and WGWorld.layer_of(o.home) == WGWorld.layer_of(t.home) and hearth(o.player).at.distance_to(cell) * m < float(kinds[from.kind].border) * 2.0 + 100.0:
			return "Too close to nation %d." % (o.player + 1)
	var here := around(player, cell)
	var there := around(player, from.at)
	for good: String in ["food", "wood"]:
		if here[good] < mini(there[good], 2):
			return "Not enough %s nearby." % good
	return "No path to that place." if route(player, from.at, cell).is_empty() else ""


## How many places to gather each of the goods lie within a short walk.
func around(player: int, cell: Vector2) -> Dictionary:
	var out := {"food": 0, "wood": 0, "stone": 0}
	var reach := NEARBY / _world.cell_meters()
	for n: Vector2i in _nodes:
		if cell.distance_to(n) < reach and layer_at(n) == layer_of(player):
			out[_nodes[n].good] += 1
	return out


## The town of a nation starts here. Everybody comes along. Returns why not, or "".
func settle(player: int, cell: Vector2) -> String:
	if not unsettled(player):
		return "The hearth is already lit."
	var why := settle_refusal(player, cell)
	if why != "":
		return why
	var t := towns[player]
	t.settled = true
	hearth(player).at = cell
	# The maps of the land stay as they are. Only the one around this hearth is drawn again.
	_grids.erase(player)
	_roads.clear()
	_routes.clear()
	_lays.erase(player)
	for v: Dictionary in t.folk:
		v.at = _beside(t, hearth(player), v.id)
		v.was = v.at
		v.path = PackedVector2Array()
	for a: Dictionary in t.get("war", {}).get("armies", []):
		a.at = cell
		a.was = cell
	happened.emit(player, "settled", hearth(player).id)
	return ""


func _add_building(t: Dictionary, kind: String, at: Vector2, done: float) -> Dictionary:
	var b := {"id": t.next, "kind": kind, "at": at, "turn": WGHash.unit(t.player, 9101, t.next) * 0.7 - 0.35, "done": done, "store": {}}
	t.next += 1
	t.buildings.append(b)
	return b


## A small nation that has just split off from another one. It runs itself, and settles at a place that is good for a
## hearth. from holds folk, most_folk, goods and plan. See WGGuild.
func add_rebels(of: int, at: Vector2, from: Dictionary) -> Dictionary:
	# Goblins keep their numbers, so those of the new nation start behind them.
	var t := {"player": towns.size(), "home": towns[of].home, "auto": true, "goods": {}, "grown": 0.0, "hungry": false, "folk": [], "buildings": [],
		"next": towns[of].next, "rebel": of, "most_folk": int(from.most_folk), "plan": from.plan}
	for good in ALL:
		t.goods[good] = float(from.goods.get(good, 0))
	towns.append(t)
	_add_building(t, hearth(of).kind, at, 1.0)
	for i in int(from.folk):
		_add_villager(t, i)
	return t


## Whether a nation split off from another one on this island. Such a nation can't win anything.
func is_rebel(player: int) -> bool:
	return towns[player].has("rebel")


## Where rebels of a nation would settle: good ground outside every border with a way to it, best with something to
## gather around. INF if there is none.
func rebel_spot(player: int, near: float, far: float) -> Vector2:
	var t := towns[player]
	var m := _world.cell_meters()
	var home: Vector2 = hearth(player).at
	var kind: String = hearth(player).kind
	var room := float(kinds[kind].get("border", 0.0))
	var best := Vector2.INF
	var most := 0
	for i in 120:
		var cell := home + Vector2.from_angle(i * 2.4 + clock * 0.01) * lerpf(near, far, i / 120.0) / m
		if not _stands(t.home, cell) or layer_at(cell) != layer_of(player) or owner_at(cell) >= 0 or towns.any(func(o): return o.buildings.any(func(b): return b.at.distance_to(cell) * m < room + 60.0)):
			continue
		var some := 1
		for n: Vector2i in _nodes:
			some += int(cell.distance_to(Vector2(n)) * m < 450.0)
		if some > most and _ground_refusal(t, kind, cell) == "" and not route(player, home, cell).is_empty():
			most = some
			best = cell
			if some > 5:
				break
	return best


# --- Deposits of rare goods ----------------------------------------------------------------

## Lays out the deposits, the same on every computer: every nation has one of its own close by, one of another kind a
## march away, and the third kind only halfway to its neighbors.
func _find_grounds() -> void:
	grounds.clear()
	if not rules.has("stuff") or towns.is_empty():
		return
	for home: String in ["land", "sea", "deep"]:
		var some := towns.filter(func(t): return t.home == home and not t.has("rebel"))
		if some.is_empty():
			continue
		# Neighbors should not both have the same.
		var own := {}
		for t: Dictionary in some:
			var best := ""
			var most := -INF
			for i in RARE.size():
				var good := RARE[(i + int(WGHash.unit(_world.final_seed, 9801, t.player) * RARE.size())) % RARE.size()]
				var least := 1e9
				for o: int in own:
					if own[o] == good:
						least = minf(least, hearth(o).at.distance_to(hearth(t.player).at))
				if least > most:
					most = least
					best = good
			own[t.player] = best
		for t: Dictionary in some:
			_lay_ground(t, own[t.player], hearth(t.player).at, float(rules.ground_near[0]), float(rules.ground_near[1]))
		for t: Dictionary in some:
			_lay_ground(t, _next_good(own[t.player]), hearth(t.player).at, float(rules.ground_out[0]), float(rules.ground_out[1]))
		var done := {}
		for t: Dictionary in some:
			var here: Vector2 = hearth(t.player).at
			var others := some.filter(func(o): return o.player != t.player)
			others.sort_custom(func(a, b): return here.distance_squared_to(hearth(a.player).at) < here.distance_squared_to(hearth(b.player).at))
			for o: Dictionary in others.slice(0, 2):
				var pair := Vector2i(mini(t.player, o.player), maxi(t.player, o.player))
				if done.has(pair):
					continue
				done[pair] = true
				# What the first of the two has no other way to get. For the second it is worth just as much, or a reason to come.
				_lay_ground(t, _next_good(_next_good(own[t.player])), (here + hearth(o.player).at) * 0.5, 0.0, 900.0)
			var third := _next_good(_next_good(own[t.player]))
			if not grounds.any(func(g): return g.home == home and g.good == third and g.at.distance_to(here) * _world.cell_meters() < 5500.0):
				_lay_ground(t, third, here, 2000.0, 3200.0)


static func _next_good(good: String) -> String:
	return RARE[(RARE.find(good) + 1) % RARE.size()]


## Finds room for a deposit between two distances from a place, where the nation can walk to.
func _lay_ground(t: Dictionary, good: String, from: Vector2, near: float, far: float) -> void:
	var m := _world.cell_meters()
	var kind: String = kinds.keys().filter(func(k): return kinds[k].get("start", false))[0]
	var turn := WGHash.unit(_world.final_seed, 9802, t.player, grounds.size()) * TAU
	for i in 160:
		var cell := (from + Vector2.from_angle(turn + i * 2.4) * lerpf(near, far, sqrt(i / 160.0)) / m).floor() + Vector2(0.5, 0.5)
		if not _stands(t.home, cell) or layer_at(cell) != layer_of(t.player) or grounds.any(func(g): return g.home == t.home and g.at.distance_to(cell) * m < 300.0):
			continue
		if _ground_refusal(t, kind, cell) != "" or route(t.player, hearth(t.player).at, cell).is_empty():
			continue
		grounds.append({"good": good, "at": cell, "home": t.home})
		return


# --- Goblins by name -----------------------------------------------------------------------

## A new goblin: { id, name, own (the player gave it that name), brawn, voice, nerve, charm (1 to 5), loads (carried home),
## fought, won, kills }.
func person(t: Dictionary, id: int) -> Dictionary:
	var salt := WGHash.combine(_world.final_seed, t.player, id)
	var who := {"id": id, "name": _name_for(salt), "own": false, "loads": 0, "fought": 0, "won": 0, "kills": 0}
	for i in SKILLS.size():
		# Most are nothing special.
		who[SKILLS[i]] = 1 + int((WGHash.unit(salt, 9601, i) + WGHash.unit(salt, 9602, i)) * 2.4999)
	return who


func _name_for(salt: int) -> String:
	var out: PackedStringArray = []
	for key in ["first", "last"]:
		var some: Array = names.get(key, [])
		if not some.is_empty():
			out.append(str(some[int(WGHash.unit(salt, 9603, out.size()) * some.size())]))
	return " ".join(out) if not out.is_empty() else "Goblin"


## A new number for a goblin or a building.
static func take_id(t: Dictionary) -> int:
	t.next += 1
	return t.next - 1


func _add_villager(t: Dictionary, i: int, who := {}) -> Dictionary:
	var id: int = who.id if who else take_id(t)
	if who.is_empty():
		who = person(t, id)
	# Every city gets its share of the newborn.
	var hearts := hearths(t.player)
	var at := _beside(t, hearts[id % hearts.size()], id)
	# goes is "fly", "swim", "dig" or "" for everything else, and high how far up in the air it is, from 0 to 1.
	var v := {"who": who, "id": id, "at": at, "was": at, "yaw": i * 1.3, "gone": 0.0, "job": {}, "then": {}, "phase": "", "wait": 0.0, "load": {}, "path": PackedVector2Array()}
	t.folk.append(v)
	return v


# --- Looking things up ---------------------------------------------------------------------

func hearth(player: int) -> Dictionary:
	return towns[player].buildings[0]


## All hearths of a nation that burn: the first one, and those of the cities it founded or took. They share one stock.
func hearths(player: int) -> Array:
	return towns[player].buildings.filter(func(b): return b == towns[player].buildings[0] or b.done >= 1.0 and kinds[b.kind].get("found", false))


## Whether goods count once they lie at this building.
func is_heart(b: Dictionary) -> bool:
	return b.done >= 1.0 and (kinds[b.kind].get("start", false) or kinds[b.kind].get("found", false))


## The hearth of a nation that is closest to a place.
func nearest_hearth(player: int, at: Vector2) -> Dictionary:
	var best: Dictionary = hearth(player)
	for b: Dictionary in hearths(player):
		if b.at.distance_squared_to(at) < best.at.distance_squared_to(at):
			best = b
	return best


## The deposit at a place, within so many metres, or {}.
func ground_near(cell: Vector2, home: String, meters: float) -> Dictionary:
	for g in grounds:
		if g.home == home and g.at.distance_to(cell) * _world.cell_meters() < meters:
			return g
	return {}


## The building that takes the goods out of a deposit, whoever it belongs to, or {}.
func works_on(g: Dictionary) -> Dictionary:
	for t in towns:
		if t.home == g.home:
			for b: Dictionary in t.buildings:
				if kinds[b.kind].get("on", "") == g.good and b.at.distance_to(g.at) * _world.cell_meters() < GROUND_ROOM:
					return b
	return {}


func building(player: int, id: int) -> Dictionary:
	for b: Dictionary in towns[player].buildings:
		if b.id == id:
			return b
	return {}


func villager(player: int, id: int) -> Dictionary:
	for v: Dictionary in towns[player].folk:
		if v.id == id:
			return v
	return {}


## What is left at a place: { id, good, left }, or {} if nothing can be gathered there.
func node(cell: Vector2i) -> Dictionary:
	if not _nodes.has(cell):
		return {}
	var n: Dictionary = _nodes[cell]
	return {"id": n.id, "good": n.good, "left": maxi(n.amount - _taken.get(cell, 0), 0), "amount": n.amount}


## Every place to gather at, as cells.
func nodes() -> Array:
	return _nodes.keys()


## What the tables say about one of the goods: { name, worth, color, and for rare ones ground and text }.
func stuff(good: String) -> Dictionary:
	return rules.get("stuff", {}).get(good, {})


## What an age and rare items give to a nation, such as "gather" for how fast it gathers. See WGCampaign.
func boon(player: int, what: String, otherwise := 1.0) -> float:
	var out: float = towns[player].get("boons", {}).get(what, otherwise)
	var more: Dictionary = towns[player].get("war", {}).get("gains", {}).get("town", {})
	if not more.has(what):
		return out
	return out + more[what] if what in ["slots", "picks"] else out * more[what]


## The age a nation lives in: that of the island, or a later one it has reached by itself.
func age_of(player: int) -> int:
	return maxi(age, towns[player].get("era", 0)) if player >= 0 and player < towns.size() else age


## Something all ideas of a nation give together, such as "halls". See WGResearch.
func gained(player: int, what: String) -> int:
	return int(towns[player].get("war", {}).get("gains", {}).get(what, 0))


func knows(player: int, idea: String) -> bool:
	return towns[player].get("war", {}).get("ideas", {}).get(idea, 0.0) >= 1.0


## What a nation has of something it can pay with.
func has(player: int, good: String) -> float:
	if good == "bogarite":
		return bogarite.nations[player].power if bogarite and player < bogarite.nations.size() else 0.0
	return towns[player].goods.get(good, 0.0)


## What a nation is short of to pay for something, or "".
func short_of(player: int, cost: Dictionary) -> String:
	for good: String in cost:
		var missing := float(cost[good]) - has(player, good)
		if missing > 0.0:
			return "Not enough resources: %d more %s needed." % [ceili(missing), good]
	return ""


func pay(player: int, cost: Dictionary) -> void:
	for good: String in cost:
		if good == "bogarite":
			if bogarite:
				bogarite.nations[player].power = maxf(bogarite.nations[player].power - float(cost[good]), 0.0)
		else:
			towns[player].goods[good] = towns[player].goods.get(good, 0.0) - float(cost[good])


## Whether a nation can pay and keep something back. Bogarite and scarce goods are there to be spent.
func can_spare(player: int, cost: Dictionary, times: float) -> bool:
	return cost.keys().all(func(good): return has(player, good) >= float(cost[good]) * (1.0 if good == "bogarite" or good in RARE else times))


## Whether a nation belongs to a person, also while it runs itself. All others are side characters: they stay smaller, see
## _keep_behind(), and leave those of people in peace most of the time, see WGArmies.leaves_alone().
func is_played(player: int) -> bool:
	var t := towns[player]
	return not t.has("rebel") and (player == 0 or not t.auto)


## How large a nation is in one of the things in SIZES: goblins, what its buildings cost, ideas, trained gangs, and cities.
func size_of(player: int, what: String) -> float:
	var t := towns[player]
	var out := 0.0
	match what:
		"folk":
			out = people(player)
		"town":
			for b: Dictionary in t.buildings:
				if b.done >= 1.0 and not b.get("ruin", false):
					for good: String in kinds[b.kind].get("cost", {}):
						out += float(kinds[b.kind].cost[good])
		"ideas":
			# Those that are being studied count too.
			out = t.get("war", {}).get("ideas", {}).size()
		"gangs":
			for a: Dictionary in t.get("war", {}).get("armies", []):
				for c: Dictionary in a.cards:
					out += float(c.done >= 1.0)
		"cities":
			out = hearths(player).size()
	return out


## How fast a nation that runs itself does something, against its usual speed: one of SIZES, or all of them together for
## gathering. See _keep_behind(). Always 1 for the nation of a player.
func tempo(player: int, what := "all") -> float:
	var t := towns[player]
	return float(t.get("paces", {}).get(what, 1.0)) if not is_played(player) else 1.0


## Whether a nation that runs itself is as far as it should be in one of SIZES, and starts nothing more of it for now.
func enough(player: int, what: String) -> bool:
	var t := towns[player]
	return not is_played(player) and t.get("enough", {}).get(what, false)


## Computer nations stay clearly behind the person who is furthest: whoever comes too close takes its time or
## waits, and whoever falls far behind hurries somewhat. They always grow as much as "alone" says for every minute, so the
## island comes alive even when the player does nothing.
func _keep_behind(t: Dictionary) -> void:
	var how: Dictionary = rules.get("behind", {})
	var first := towns.filter(func(o): return is_played(o.player))
	if how.is_empty() or first.is_empty() or is_played(t.player) or t.has("rebel"):
		t.erase("paces")
		t.erase("enough")
		return
	# Each nation has a distance of its own, so they don't march in step.
	var share := lerpf(float(how.share[0]), float(how.share[1]), WGHash.unit(t.player, 9211))
	var paces := {}
	var full := {}
	var all := 0.0
	for what: String in SIZES:
		var most := 0.0
		for o: Dictionary in first:
			most = maxf(most, size_of(o.player, what))
		var mine := size_of(t.player, what)
		var start := float({"folk": rules.folk, "cities": 1}.get(what, 0))
		var goal := maxf(most * (share if what != "cities" else 1.0), start + float(how.alone[what]) * minf(clock / 60.0, float(how.alone_minutes)))
		full[what] = mine >= goal
		var ratio: float = (mine + SIZES[what]) / maxf(goal + SIZES[what], 1.0)
		paces[what] = clampf(1.0 - (ratio - 1.0) * float(how.pull), float(how.slowest), float(how.fastest))
		all += paces[what] / SIZES.size()
	paces.all = all
	t.paces = paces
	t.enough = full


## What a nation still needs before it can have a building or a gang, or "": an idea, or an age.
func missing(player: int, what: Dictionary) -> String:
	if what.get("idea", "") != "" and idea_names.has(what.idea) and not knows(player, what.idea):
		return "Requires %s." % idea_names[what.idea]
	var from := int(what.get("age", 0))
	if from > age_of(player):
		return "Requires the %s." % (_age_names[from] if from < _age_names.size() else "next age")
	return ""


## How many of a building a nation may have, -1 for any number. Research buildings get more with every further city and with an idea.
func most_of(player: int, kind: String) -> int:
	var k: Dictionary = kinds.get(kind, {})
	if not k.has("most"):
		return -1
	if not k.get("study", false):
		return int(k.most)
	return int(k.most) + gained(player, "halls") + hearths(player).size() - 1


## Lets places to gather inside the border of a nation grow back a little.
func refill(player: int, much: int) -> void:
	for cell: Vector2i in _taken.keys():
		if _nodes.has(cell) and layer_at(cell) == layer_of(player) and owner_at(Vector2(cell) + Vector2(0.5, 0.5), towns[player].home) == player:
			_taken[cell] = maxi(_taken[cell] - much, 0)
			if _taken[cell] == 0:
				_taken.erase(cell)


func beds(player: int) -> int:
	var home := makes.base(player, "home") if makes else {}
	if home.is_empty():
		return _sum(player, "beds")
	var out := 0
	for b: Dictionary in towns[player].buildings:
		if b.done >= 1.0:
			out += int(home.beds if b.kind == "hut" else kinds[b.kind].get("beds", 0))
	return out


## What a building costs a nation. Homes depend on what they are made of.
func cost_of(player: int, kind: String) -> Dictionary:
	var home := makes.base(player, "home") if makes and kind == "hut" else {}
	return kinds[kind].cost if home.is_empty() else home.price


## Everybody who eats and sleeps here: villagers, one goblin for every gang in the armies, the commanders, and the
## spy. See WGArmies.
func people(player: int) -> int:
	var out: int = towns[player].folk.size()
	for a: Dictionary in towns[player].get("war", {}).get("armies", []):
		out += a.cards.size() + int(not a.get("chief", {}).is_empty())
	out += towns[player].get("war", {}).get("bench", []).size()
	return out + int(not towns[player].get("war", {}).get("spy", {}).is_empty())


func _sum(player: int, key: String) -> int:
	var out := 0
	for b: Dictionary in towns[player].buildings:
		if b.done >= 1.0:
			out += int(kinds[b.kind].get(key, 0))
	return out


## What the town may call itself by the number of its villagers.
func rank(player: int) -> String:
	var out := ""
	for r in rules.ranks:
		if people(player) >= int(r.folk):
			out = r.name
	return out


## The layout a nation's city follows.
func habit(player: int) -> String:
	if player < towns.size() and is_rebel(player):
		# They only know one way to build.
		return habit(towns[player].rebel)
	return habit_ids[player] if player < habit_ids.size() else "crowd"


## How the houses of a nation look. Who builds for water stands on the ground once there is water all around.
func style(player: int) -> String:
	var way := habit(player)
	return "seabed" if way == "canal" and towns[player].home == "sea" else way


## What a nation grows at a place, such as "grain-dry", or around its hearth without one.
func crop(player: int, cell := Vector2.INF) -> String:
	if crops == null or player >= towns.size():
		return WGCrops.USUAL
	var at := Vector2i((cell if cell != Vector2.INF else hearth(player).at as Vector2).floor()).clamp(Vector2i.ZERO, Vector2i.ONE * (_world.size - 1))
	var land: WGWorld = _lands[towns[player].home]
	var from := player
	while is_rebel(from):
		from = towns[from].rebel
	return crops.key(from, land.biomes[land.biome[land.index(at)]])


## The name of a kind of building in the words of a nation: its garden is called after what grows there.
func name_of(player: int, kind: String, cell := Vector2.INF) -> String:
	if kinds.get(kind, {}).get("farm", "") == "food" and crops and crops.exists():
		return crops.strain(crop(player, cell)).patch
	return kinds.get(kind, {}).get("name", "")


## The most goblins that ever lived in a town. A city doesn't shrink when some of them are lost.
func most_people(player: int) -> int:
	return maxi(int(towns[player].get("most", 0)), people(player))


func idle(player: int) -> Array:
	return towns[player].folk.filter(func(v): return v.job.is_empty())


## Villagers at work on a building.
func workers(player: int, id: int) -> int:
	return towns[player].folk.filter(func(v): return v.job.get("id", -1) == id).size()


## Whose land a place is, or -1. Every finished building claims a circle. Where the circles of two nations
## meet, the land goes to the one that is deeper inside its own. With a home, only nations on the same layer
## count: nobody trespasses by walking over somebody's roof.
func owner_at(cell: Vector2, home := "") -> int:
	var best := -1
	var least := 1.0
	var m := _world.cell_meters()
	if _widest == 0.0:
		for kind: Dictionary in kinds.values():
			_widest = maxf(_widest, float(kind.get("border", 1.0)))
	var reach := (_widest + 1.0) / m
	reach *= reach
	for t in towns:
		if home != "" and WGWorld.layer_of(home) != WGWorld.layer_of(t.home):
			continue
		for b: Dictionary in t.buildings:
			# Most are far away, and this is asked very often.
			if cell.distance_squared_to(b.at) > reach or b.done < 1.0:
				continue
			var share: float = cell.distance_to(b.at) * m / float(kinds[b.kind].get("border", 1.0))
			if share >= 1.0:
				continue
			# Some claims are harder to dispute.
			share *= float(kinds[b.kind].get("firm", 1.0))
			if share < least:
				least = share
				best = t.player
	return best


## Points along the border of a nation, about so many metres apart, in cells. Places where nobody could
## stand are left out.
func border(player: int, apart := 48.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var m := _world.cell_meters()
	for b: Dictionary in towns[player].buildings:
		if b.done < 1.0:
			continue
		var r := float(kinds[b.kind].get("border", 0.0)) * 0.985
		if r < 10.0:
			continue
		var n := maxi(int(TAU * r / apart), 6)
		# Only these can cover a part of the circle.
		var close: Array = towns[player].buildings.filter(func(o): return o != b and o.done >= 1.0 and o.at.distance_to(b.at) * m < r + float(kinds[o.kind].get("border", 0.0)) + 1.0)
		for i in n:
			var spot: Vector2 = b.at + Vector2.from_angle(TAU * i / n) * r / m
			if _stands(towns[player].home, spot) and _on_edge(player, close, spot):
				out.append(spot)
	return out


func _on_edge(player: int, close: Array, spot: Vector2) -> bool:
	var m := _world.cell_meters()
	for b: Dictionary in close:
		if spot.distance_to(b.at) * m < float(kinds[b.kind].get("border", 0.0)) * 0.98:
			return false
	return owner_at(spot, towns[player].home) == player


## The supply lines of a nation, from its camps and Extraction Towers: { id (of the building), path (cells from there to the
## nearest hearth), haulers, liquid (whether it brings bogarite), road (0 for a trodden path), cut (whether raiders block it) }.
func supply_lines(player: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for b: Dictionary in towns[player].buildings:
		if b.done >= 1.0 and kinds[b.kind].get("line", false):
			# Paths are for feet. Only where none leads home, the line goes through the air.
			var to: Vector2 = nearest_hearth(player, b.at).at
			var way := _on_foot(player, b.at, to, towns[player].home)
			out.append({"id": b.id, "path": way if not way.is_empty() else route(player, b.at, to), "haulers": workers(player, b.id),
				"liquid": carries_liquid(b), "road": int(b.get("road", 0)), "cut": is_cut(b)})
	return out


## Whether this is where a supply line of bogarite begins.
func carries_liquid(b: Dictionary) -> bool:
	return kinds[b.kind].get("line", false) and kinds[b.kind].get("liquid", "") != ""


## Whether raiders have closed the supply line of a building for now.
func is_cut(b: Dictionary) -> bool:
	return float(b.get("cut", 0.0)) > clock


## Raiders have taken a supply line. Nobody sets out on it for a while, and whatever was on its way is lost. Returns that load.
func cut(player: int, id: int, seconds: float) -> Dictionary:
	var out := {}
	var b := building(player, id)
	if b.is_empty():
		return out
	b.cut = clock + seconds
	for v: Dictionary in towns[player].folk:
		if v.job.get("do", "") == "haul" and v.job.id == id and v.phase == "back":
			for good: String in v.load:
				out[good] = out.get(good, 0.0) + v.load[good]
			v.load = {}
			_new_trip(v)
			_begin(towns[player], v)
	return out


## The steps a road can take, from the roll tables: { name, pace, cost (for 100 metres) }.
func roads() -> Array:
	return rules.get("roads", [])


## Whether a nation knows how to pave its streets and Stone Roads. Until then all of them are worn paths. Only looks.
func paves(player: int) -> bool:
	return gained(player, "paving") > 0


## How much faster sledges are on the road of a building.
func road_pace(b: Dictionary) -> float:
	var step := mini(int(b.get("road", 0)), roads().size())
	return float(roads()[step - 1].pace) if step > 0 else 1.0


## What the next step of the road from a building to its hearth costs, or {} if there is none.
func road_cost(player: int, b: Dictionary) -> Dictionary:
	var step := int(b.get("road", 0))
	if step >= roads().size():
		return {}
	var out := {}
	# By the straight way, so that it is the same whoever asks and whenever.
	var parts := maxf(b.at.distance_to(nearest_hearth(player, b.at).at) * _world.cell_meters() / 100.0, 1.0)
	for good: String in roads()[step].cost:
		out[good] = ceilf(float(roads()[step].cost[good]) * parts)
	return out


## Why a nation can't improve the road from a building, or "".
func pave_refusal(player: int, id: int) -> String:
	var b := building(player, id)
	if b.is_empty() or b.done < 1.0 or not kinds[b.kind].get("line", false):
		return "No supply line begins here."
	if int(b.get("road", 0)) >= roads().size():
		return "This road can't get any better."
	if is_cut(b):
		return "Raiders block this supply line."
	return short_of(player, road_cost(player, b))


## Improves the road from a camp or an Extraction Tower to the hearth, so that its sledges are faster. Returns why not, or "".
func pave(player: int, id: int) -> String:
	var why := pave_refusal(player, id)
	if why != "":
		return why
	var b := building(player, id)
	pay(player, road_cost(player, b))
	b.road = int(b.get("road", 0)) + 1
	happened.emit(player, "paved", id)
	return ""


## Whether there is room at the hearth for more bogarite.
func _wants_liquid(player: int) -> bool:
	return bogarite != null and player < bogarite.nations.size() and bogarite.nations[player].power < float(bogarite.nations[player].get("cap", INF))


# --- Orders --------------------------------------------------------------------------------

## Sends a villager to work. target is { node: Vector2i }, { id: building } or { cell: Vector2 } to stand
## somewhere. With "from" it was carried by hand and set down there first, which only works inside the border
## and leaves it dizzy for a moment. Returns why not, or "".
func assign(player: int, id: int, target: Dictionary) -> String:
	var t := towns[player]
	var v := villager(player, id)
	if v.is_empty():
		return "No goblin there."
	var carried: bool = target.has("from") and owner_at(target.from, t.home) == player and _stands(t.home, target.from)
	if carried:
		v.at = target.from
		v.was = v.at
		v.path = PackedVector2Array()
	var job := {}
	var goal: Vector2
	if target.has("node"):
		var n := node(target.node)
		if n.is_empty() or n.left <= 0:
			return "Nothing left to gather there."
		job = {"do": "gather", "node": target.node}
		goal = Vector2(target.node) + Vector2(0.5, 0.5)
	elif target.has("id"):
		var b := building(player, target.id)
		if b.is_empty():
			return "No work to do there."
		var kind: Dictionary = kinds[b.kind]
		goal = b.at
		if b.done < 1.0:
			var why := makes.clear_ruin(player, b)
			if why != "":
				return why
			job = {"do": "build", "id": b.id}
		elif kind.has("farm"):
			if workers(player, b.id) >= int(kind.get("workers", 1)) and v.job.get("id", -1) != b.id:
				return "No room for more workers."
			job = {"do": "farm", "id": b.id}
		elif kind.get("trade", false):
			if workers(player, b.id) >= int(kind.get("workers", 1)) and v.job.get("id", -1) != b.id:
				return "No room for more traders."
			job = {"do": "trade", "id": b.id}
		elif kind.get("line", false):
			job = {"do": "haul", "id": b.id}
		elif kind.has("crew"):
			if workers(player, b.id) >= int(kind.crew) and v.job.get("id", -1) != b.id:
				return "The crew is complete."
			job = {"do": "man", "id": b.id}
	else:
		goal = target.cell
		if not _stands(t.home, goal):
			return "Goblins can't stand there."
	if route(player, v.at, goal).is_empty():
		return "No path to that place."
	v.then = {}
	_new_trip(v)
	# A trader who is called away brings home what it has on its sledge.
	var sledge: bool = v.job.get("do", "") == "trade" and not v.load.is_empty()
	v.erase("deal")
	if carried:
		v.job = job
		v.phase = "dizzy"
		v.wait = DIZZY
	elif job.is_empty() and sledge:
		v.job = {}
		_begin(t, v)
	elif job.is_empty():
		_send(t, v, _beside(t, {"at": goal, "id": 0}, v.id) if target.has("id") else goal)
		v.job = {}
		v.phase = "rest"
	else:
		v.job = job
		_begin(t, v)
	return ""


## Takes a villager off the ground. It does nothing until assign() or let_go().
func lift(player: int, id: int) -> void:
	var v := villager(player, id)
	if v:
		v.phase = "held"
		v.was = v.at
		v.path = PackedVector2Array()


## Puts a lifted villager back. It goes on with what it did.
func let_go(player: int, id: int) -> void:
	var v := villager(player, id)
	if v and v.phase == "held":
		_begin(towns[player], v)


## Puts up a building. It costs its goods right away, and the nearest villager with nothing better to do
## comes to build it. plot is the place from places() it is set on, if any. Returns why not, or "".
func build(player: int, kind: String, cell: Vector2, plot := {}) -> String:
	var why := refusal(player, kind, cell)
	if why != "":
		return why
	var t := towns[player]
	pay(player, cost_of(player, kind))
	if kinds[kind].has("on"):
		cell = ground_near(cell, t.home, GROUND_ROOM).at
	var b := _add_building(t, kind, cell, 0.0)
	if kinds[kind].get("plot", "") == "crystal":
		var c := _crystal_at(t, cell)
		b.crystal = c.id
		b.at = Vector2(c.pos) + Vector2(0.5, 0.5)
	if plot:
		b.turn = plot.turn if not kinds[kind].has("liquid") else 0.0
	if kinds[kind].has("works"):
		b.turn = plot.turn if plot.get("role", "") == "guard" else turn_at(player, kind, cell)
	elif plot:
		b.plot = plot.role in ["home", "work"]
	if kinds[kind].get("field", false) and _army_at(player, cell, hands_of(kind)):
		# The army puts it up itself, see WGArmies.
		b.army = true
	else:
		for i in int(kinds[kind].get("settlers", 1)):
			_call_builder(t, b)
	happened.emit(player, "placed", b.id)
	return ""


## Why a building can't go up at a place, or "".
func refusal(player: int, kind: String, cell: Vector2) -> String:
	if not kinds.has(kind) or kinds[kind].get("start", false):
		return "Unavailable."
	var short := lacks(player, kind)
	return short if short != "" else place_refusal(player, kind, cell)


## Why a building can't stand at a place, whatever it costs, or "".
func place_refusal(player: int, kind: String, cell: Vector2) -> String:
	var t := towns[player]
	var why := _ground_refusal(t, kind, cell)
	if why != "":
		return why
	var owner := owner_at(cell, t.home)
	var army: bool = kinds[kind].get("field", false) and not _army_at(player, cell, hands_of(kind)).is_empty()
	if owner >= 0 and owner != player:
		return "This land belongs to nation %d." % (owner + 1)
	if kinds[kind].get("plot", "") == "crystal":
		# A node outside the border will do too, once an army has taken it. Inside it, somebody else can hold it.
		var who: int = node_owner.call(_crystal_at(t, cell).id)
		if who >= 0 and who != player:
			return "Nation %d controls this node. March an army there to take it." % (who + 1)
		if owner != player and who != player:
			return "Outside your border. March an army there to take the node."
	elif kinds[kind].get("found", false):
		if t.buildings.any(func(b): return b.done < 1.0 and kinds[b.kind].get("found", false)):
			return "Finish the city you are founding first."
		if t.folk.size() < int(kinds[kind].get("settlers", 1)) + 4:
			return "Not enough goblins to found a city. You need %d." % (int(kinds[kind].get("settlers", 1)) + 4)
		for o in towns:
			for b: Dictionary in o.buildings:
				if o.home == t.home and (b == o.buildings[0] or kinds[b.kind].get("found", false)) and b.at.distance_to(cell) * _world.cell_meters() < float(rules.city_apart):
					return "Too close to another hearth."
	elif owner != player and not army and not (kinds[kind].has("row") and _reaches(player, cell)):
		if kinds[kind].has("row"):
			return "Too far from your border. March an army there first."
		return "Outside your border. March an army there to claim it." if kinds[kind].get("field", false) else "Outside your border."
	return "No path to that place." if not army and route(player, hearth(player).at, cell).is_empty() else ""


## An army of a nation that stands at a place and has its hands free, or {}.
func _army_at(player: int, cell: Vector2, meters := HANDS) -> Dictionary:
	for a: Dictionary in towns[player].get("war", {}).get("armies", []):
		if a.busy < 0 and not a.runs and a.path.is_empty() and a.at.distance_to(cell) * _world.cell_meters() < meters and a.cards.any(func(c): return c.done >= 1.0):
			return a
	return {}


## How far from an army its gangs build such a thing, in metres. Lines are long.
func hands_of(kind: String) -> float:
	return float(line_rules.get("army", HANDS)) if kinds[kind].has("row") else HANDS


## Whether a place is so close to the border of a nation that its goblins go there to dig.
func _reaches(player: int, cell: Vector2) -> bool:
	var m := _world.cell_meters()
	return towns[player].buildings.any(func(b):
		var r := float(kinds[b.kind].get("border", 0.0))
		return b.done >= 1.0 and r > 1.0 and b.at.distance_to(cell) * m < r + float(line_rules.get("out", 0.0)))


## Which way a building faces that somebody sets down here. Trenches lie across the way to the hearth.
func turn_at(player: int, kind: String, cell: Vector2) -> float:
	if not kinds[kind].has("works"):
		return 0.0
	var out: Vector2 = cell - hearth(player).at
	return atan2(out.x, -out.y) if out.length() > 0.01 else 0.0


## The places a building of this kind belongs to by the way the nation's towns grow, the nearest first: { at (cell),
## turn, role }. Only those that are free now. It can still be built anywhere else.
func places(player: int, kind: String, most := 12) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var role: String = kinds[kind].get("plot", "")
	var t := towns[player]
	if role == "":
		return out
	if role == "guard":
		return WGDefense.spots(self, player, kind, most if kinds[kind].has("row") else mini(most, 5))
	if role == "store":
		return _store_places(t, kind, mini(most, 4))
	if role == "crystal":
		for c in _world.crystals:
			var at := Vector2(c.pos) + Vector2(0.5, 0.5)
			var land := owner_at(at, t.home)
			var who: int = node_owner.call(c.id)
			if c.layer == WGWorld.layer_of(t.home) and (land == player and who in [-1, player] or land == -1 and who == player) and _ground_refusal(t, kind, at) == "":
				out.append({"at": at, "turn": 0.0, "role": role})
		out.sort_custom(func(a, b): return a.at.distance_squared_to(hearth(player).at) < b.at.distance_squared_to(hearth(player).at))
		return out.slice(0, most)
	if role == "ground":
		for g in grounds:
			if g.good == kinds[kind].on and g.home == t.home and owner_at(g.at, t.home) == player and works_on(g).is_empty():
				out.append({"at": g.at, "turn": 0.0, "role": role})
		return out
	var plots := _plots(player)
	var home: Vector2 = hearth(player).at
	var m := _world.cell_meters()
	# Gentle ground first. Where the land leaves too few places, slopes will do, and then the plan as it was
	# drawn, so nobody is worse off for living in the hills.
	for turn in 3:
		for p: Dictionary in plots:
			if out.size() >= most:
				break
			if p.role != role:
				continue
			var to := WGCity.bend(lay(player) if turn < 2 else {}, p.at)
			if to.x == INF:
				continue
			var cell := _room_near(t, kind, home + Vector2(to.x, to.y) / m, 2)
			if cell == Vector2.INF or (turn == 0 and WGCity.grade(_world, t.home, cell) > WGCity.STEEP):
				continue
			if out.all(func(o): return o.at.distance_to(cell) * m > 43.0):
				out.append({"at": cell, "turn": p.turn + to.z, "role": role})
	if out.size() > 1:
		out.sort_custom(func(a, b): return a.at.distance_squared_to(home) < b.at.distance_squared_to(home))
	return out


## The places of the template of a nation. They hang on nothing but its habit and the island.
func _plots(player: int) -> Array[Dictionary]:
	var salt := WGCity.salt_of(self, player)
	var known: Dictionary = _templates.get(player, {})
	if known.get("habit", "") != habit(player) or known.salt != salt:
		_templates[player] = {"habit": habit(player), "salt": salt, "plots": WGCity.plots(habit(player), salt)}
	return _templates[player].plots


## Works out beforehand what every nation needs in its first minutes, so that the game doesn't stop for it later.
func warm_up() -> void:
	if towns.is_empty():
		return
	# Armies march on land and across the sea, whatever their home is.
	for home: String in ["land", "sea"]:
		_wide_grid(home)
	for t in towns:
		_wide_grid(t.home)
		_grid_of(t.player)
		lay(t.player)
		_plots(t.player)
		WGCity.slots(habit(t.player), WGCity.salt_of(self, t.player))


func lay(player: int) -> Dictionary:
	if not _lays.has(player) or _lays[player].home != hearth(player).at:
		_lays[player] = WGCity.lay(self, player)
	return _lays[player]


## The place itself, or one a few steps beside it, that has room for a building. INF if there is none.
func _room_near(t: Dictionary, kind: String, cell: Vector2, rings: int) -> Vector2:
	for i in 1 + rings * 8:
		var spot := cell
		if i > 0:
			spot += Vector2.from_angle(i * TAU / 8.0) * 6.0 * ((i - 1) / 8 + 1) / _world.cell_meters()
		if owner_at(spot, t.home) == t.player and _ground_refusal(t, kind, spot) == "":
			return spot
	return Vector2.INF


## Camps belong next to the places to gather, not to any street: where there are many of them, far from home.
func _store_places(t: Dictionary, kind: String, most: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var m := _world.cell_meters()
	var drops: Array = t.buildings.filter(func(b): return kinds[b.kind].get("drop", false)).map(func(b): return b.at)
	var near: Array[Vector2] = []
	for n: Vector2i in _nodes:
		var spot := Vector2(n) + Vector2(0.5, 0.5)
		if node(n).left > 0 and hearth(t.player).at.distance_to(spot) * m < 1100.0 and drops.all(func(d): return d.distance_to(spot) * m > 150.0):
			near.append(spot)
	var some: Array[Vector3] = []
	for a in near:
		var count := near.filter(func(b): return a.distance_to(b) * m < 130.0).size()
		some.append(Vector3(-count, a.x, a.y))
	some.sort()
	for s in some:
		if out.size() >= most:
			break
		var at := Vector2(s.y, s.z)
		if out.any(func(p): return p.at.distance_to(at) * m < 220.0):
			continue
		for i in 24:
			var cell := at + Vector2.from_angle(i * 2.4) * (40.0 + 2.5 * i) / m
			if owner_at(cell, t.home) == t.player and _ground_refusal(t, kind, cell) == "" and drops.all(func(d): return d.distance_to(cell) * m > 120.0):
				out.append({"at": cell, "turn": 0.0, "role": "store"})
				break
	return out


## What a nation is short of for a building, or "".
func lacks(player: int, kind: String) -> String:
	var k: Dictionary = kinds[kind]
	var wait := missing(player, k)
	if wait != "":
		return wait
	var most := most_of(player, kind)
	if most >= 0 and towns[player].buildings.filter(func(b): return b.kind == kind).size() >= most:
		return "You can build only one." if most == 1 else "You can have only %d of these." % most
	return short_of(player, cost_of(player, kind))


## The crystal at a place, or {}.
func _crystal_at(t: Dictionary, cell: Vector2) -> Dictionary:
	for c in _world.crystals:
		if c.layer == WGWorld.layer_of(t.home) and cell.distance_to(Vector2(c.pos) + Vector2(0.5, 0.5)) * _world.cell_meters() < 14.0:
			return c
	return {}


## A building that is about to move away is not in the way.
func _ground_refusal(t: Dictionary, kind: String, cell: Vector2, moves := {}) -> String:
	var m := _world.cell_meters()
	# Trenches and mines fit between trees.
	var slim: bool = kinds[kind].has("slim")
	var r := float(kinds[kind].get("slim", kinds[kind].radius))
	if kinds[kind].get("plot", "") == "crystal":
		if _crystal_at(t, cell).is_empty():
			return "It can only stand on a bogarite crystal."
		for other in towns:
			if other.buildings.any(func(b): return cell.distance_to(b.at) * m < 14.0):
				return "This crystal already has a tower."
		return ""
	for i in 9:
		var spot := cell + (Vector2.from_angle(i * TAU / 8.0) * r * 0.8 / m if i < 8 else Vector2.ZERO)
		if not _stands(t.home, spot):
			return "The ground is not suitable for building."
	var on: String = kinds[kind].get("on", "")
	if on != "" and ground_near(cell, t.home, GROUND_ROOM).get("good", "") != on:
		return "This can only stand on %s." % str(stuff(on).get("ground", on)).to_lower()
	if on == "" and not ground_near(cell, t.home, GROUND_ROOM + r).is_empty():
		return "This would block the %s." % str(stuff(ground_near(cell, t.home, GROUND_ROOM + r).good).get("ground", "")).to_lower()
	for p in _blocked:
		if cell.distance_to(Vector2(p.x, p.y)) * m < p.z + r:
			return "Something is in the way."
	for other in towns:
		for b: Dictionary in other.buildings:
			if cell.distance_to(b.at) * m < float(kinds[b.kind].radius) + r + 4.0 and not is_same(b, moves):
				return "Something is in the way."
	var room := 6.0 if slim else NODE_ROOM
	var reach := ceili((room + r) / m)
	var here := Vector2i(cell.floor())
	for y in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			var c := here + Vector2i(x, y)
			if _nodes.has(c) and node(c).left > 0 and cell.distance_to(Vector2(c) + Vector2(0.5, 0.5)) * m < room + r:
				return "This would block the %s." % _nodes[c].id
	return ""


func _call_builder(t: Dictionary, b: Dictionary) -> void:
	var best := {}
	var least := INF
	for v: Dictionary in t.folk:
		if v.job.get("do", "") in ["build", "haul", "trade"] or v.phase == "held":
			continue
		var far: float = v.at.distance_to(b.at) + (0.0 if v.job.is_empty() else 40000.0 / _world.cell_meters())
		if far < least:
			least = far
			best = v
	if best:
		best.then = best.job
		best.job = {"do": "build", "id": b.id}
		_begin(t, best)


# --- Rates ---------------------------------------------------------------------------------

## What a villager works at, so that a trip for one kind of work never counts for another. "" if it brings nothing.
func _trade(v: Dictionary) -> String:
	match v.job.get("do", ""):
		"gather": return "gather " + str(_nodes.get(v.job.node, {}).get("good", ""))
		"farm", "haul": return "%s %d" % [v.job.do, v.job.id]
	return ""


## The time for a trip starts now. A load from before would make the first trip look too short, so then the next one counts.
func _new_trip(v: Dictionary) -> void:
	if v.has("trips"):
		v.trips.since = clock if v.load.is_empty() else -1.0
	else:
		v.trips = {"trade": "", "since": clock if v.load.is_empty() else -1.0, "goods": {}}


## Remembers what a villager just brought and how long that took, for every good: { at, much, every, home (at the hearth,
## not at a camp) }.
func _note_trip(t: Dictionary, v: Dictionary, home: bool) -> void:
	var trips: Dictionary = v.get_or_add("trips", {"trade": "", "since": -1.0, "goods": {}})
	var trade := _trade(v)
	if trips.trade != trade:
		trips.trade = trade
		trips.goods = {}
	if trips.since < 0.0:
		trips.since = clock
		return
	for good: String in v.load:
		var from: float = maxf(trips.since, trips.goods.get(good, {"at": 0.0}).at)
		if clock > from:
			trips.goods[good] = {"at": clock, "much": v.load[good], "every": clock - from, "home": home}


## What a villager brings in a minute, by good, going by its last trip. home is for the hearth, otherwise for a camp.
## When the next load is late, the rate sinks.
func brings(v: Dictionary, home := true) -> Dictionary:
	var out := {}
	var trips: Dictionary = v.get("trips", {})
	if trips.is_empty() or trips.trade == "" or trips.trade != _trade(v):
		return out
	for good: String in trips.goods:
		var g: Dictionary = trips.goods[good]
		if g.home == home:
			out[good] = g.much * 60.0 / maxf(g.every, clock - maxf(g.at, trips.since))
	return out


## How the goods at the hearth change in a minute, by good: { income, eaten, born (food for new goblins), net, camps (what lies
## at camps), trade (what trading brought or took lately) }. What is paid for buildings and gangs, or won and lost in war, is not in it.
func flow(player: int) -> Dictionary:
	var t := towns[player]
	var out := {}
	for good in ALL:
		out[good] = {"income": 0.0, "eaten": 0.0, "born": 0.0, "trade": 0.0, "net": 0.0, "camps": 0.0}
	for v: Dictionary in t.folk:
		var some := brings(v)
		for good: String in some:
			if out.has(good):
				out[good].income += some[good]
	for b: Dictionary in t.buildings:
		for good: String in b.store:
			if out.has(good):
				out[good].camps += b.store[good]
	out.food.eaten = people(player) * float(rules.eat)
	if _growing(t):
		out.food.born = float(rules.birth_food) * 60.0 * boon(player, "grow") * gift(player, "grow") * makes.growth(player) / float(rules.birth_seconds)
	var swapped := trade.pace(player)
	for good in ALL:
		out[good].trade = swapped.get(good, 0.0)
		out[good].net = out[good].income - out[good].eaten - out[good].born + out[good].trade
	return out


# --- Time ----------------------------------------------------------------------------------

func pass_time(seconds: float) -> void:
	if towns.is_empty():
		return
	_left += seconds
	# Counted first, so rounding never adds or drops a step.
	var steps := floori(_left / STEP + 0.0001)
	_left = maxf(_left - steps * STEP, 0.0)
	for i in steps:
		clock += STEP
		for t in towns:
			_step(t)


## Where a villager is between two steps, in cells.
func place_of(v: Dictionary) -> Vector2:
	return v.was.lerp(v.at, clampf(_left / STEP, 0.0, 1.0))


func _step(t: Dictionary) -> void:
	t.goods.food = maxf(t.goods.food - people(t.player) * float(rules.eat) * STEP / 60.0, 0.0)
	var hungry: bool = t.goods.food <= 0.0
	if hungry and not t.hungry:
		happened.emit(t.player, "hungry", t.folk[0].id)
	t.hungry = hungry
	t.most = most_people(t.player)
	if _growing(t):
		t.grown += STEP * boon(t.player, "grow") * gift(t.player, "grow") * makes.growth(t.player) * tempo(t.player, "folk")
		if t.grown >= float(rules.birth_seconds):
			t.grown = 0.0
			t.goods.food -= float(rules.birth_food)
			var before := rank(t.player)
			var v := _add_villager(t, t.folk.size())
			for i in gained(t.player, "broods"):
				if people(t.player) < mini(beds(t.player), _most(t)):
					_add_villager(t, t.folk.size())
			t.most = most_people(t.player)
			happened.emit(t.player, "born", v.id)
			if rank(t.player) != before:
				happened.emit(t.player, "rank", v.id)
	if t.auto and fposmod(clock + t.player * 0.4, THINK) < STEP:
		_keep_behind(t)
		_think(t)
	for v: Dictionary in t.folk:
		_live(t, v)


func _live(t: Dictionary, v: Dictionary) -> void:
	v.was = v.at
	_rise(v)
	var pace := 0.5 if t.hungry else 1.0
	if not v.path.is_empty():
		var reach := float(rules.walk) * STEP * pace * speed(t, v) * (float(trade.rules.pace) if v.has("deal") or v.phase == "back" and v.job.get("do", "") == "trade" else 1.0) * (road_pace(building(t.player, v.job.id)) if v.job.get("do", "") == "haul" else 1.0) / _world.cell_meters()
		while reach > 0.0 and not v.path.is_empty():
			var way: Vector2 = v.path[0] - v.at
			var far := way.length()
			if far > 0.0001:
				v.yaw = atan2(-way.x, -way.y)
			if far <= reach:
				v.at = v.path[0]
				v.path.remove_at(0)
				reach -= far
			else:
				v.at += way / far * reach
				reach = 0.0
		v.gone += v.was.distance_to(v.at) * _world.cell_meters()
		if v.path.is_empty():
			_arrive(t, v)
		return
	if v.phase == "dizzy":
		v.wait -= STEP
		if v.wait <= 0.0:
			_begin(t, v)
		return
	if v.phase != "work":
		return
	match v.job.get("do", ""):
		"build":
			var b := building(t.player, v.job.id)
			if b.done >= 1.0:
				_free(t, v)
				return
			b.done = minf(b.done + STEP * pace * tempo(t.player, "town") * boon(t.player, "build") * gift(t.player, "build") * (makes.gain(t.player, "home", "raise") if b.kind == "hut" else 1.0) / float(kinds[b.kind].get("seconds", 20.0)), 1.0)
			if b.done >= 1.0:
				finish(t, b)
		"gather", "farm":
			v.wait -= STEP * pace * _haste(t) * _works(t, v)
			if v.wait <= 0.0:
				_fill(t, v)
		"haul":
			# Waits beside the camp until there is something worth the walk.
			var b := building(t.player, v.job.id)
			v.wait -= STEP * pace
			if v.wait > 0.0 or is_cut(b):
				pass
			elif carries_liquid(b):
				var much := float(b.store.get(LIQUID, 0.0))
				# Glass jars are heavy, so there are fewer on a sledge than there would be sacks.
				var fits := float(rules.get("haul_liquid", rules.carry)) * gift(t.player, "carry")
				if much >= fits * 0.6 and _wants_liquid(t.player):
					v.load = {LIQUID: minf(much, fits)}
					b.store[LIQUID] = much - v.load[LIQUID]
					_begin(t, v)
			elif _total(b.store) >= float(rules.carry):
				var room := float(rules.haul) * gift(t.player, "carry")
				# What the town has least of goes first.
				var order: Array = Array(ALL)
				order.sort_custom(func(a, c): return t.goods.get(a, 0.0) < t.goods.get(c, 0.0))
				for good in order:
					var some := minf(b.store.get(good, 0.0), room)
					if some > 0.0:
						b.store[good] -= some
						v.load[good] = some
						room -= some
				_begin(t, v)
		"trade":
			v.wait -= STEP * pace
			if v.wait <= 0.0:
				v.wait = float(trade.rules.wait)
				var deal := trade.find(t.player)
				if deal:
					trade.load_up(t.player, v, deal)
					_begin(t, v)


## A building stands. Whoever worked on it goes back to what they did, and settlers stay and look for work around it.
func finish(t: Dictionary, b: Dictionary) -> void:
	b.done = 1.0
	b.erase("army")
	happened.emit(t.player, "built", b.id)
	for v: Dictionary in t.folk:
		if v.job.get("id", -1) != b.id:
			continue
		if kinds[b.kind].get("found", false):
			v.then = {}
			for good: String in [GOODS[v.id % 2], GOODS[(v.id + 1) % 2]]:
				var cell := _find_node(t, good, b.at, 700.0)
				if cell.x >= 0:
					v.then = {"do": "gather", "node": cell}
					break
		if kinds[b.kind].has("crew") and t.folk.all(func(o): return o.job.get("do", "") != "man" or o.job.id != b.id):
			# Whoever built it stays and mans it.
			v.job = {"do": "man", "id": b.id}
			v.then = {}
			continue
		if carries_liquid(b) and workers(t.player, b.id) == 1:
			# The same goes for the first hauler of a tower.
			v.job = {"do": "haul", "id": b.id}
			v.then = {}
			v.phase = "work"
			v.wait = 2.0
			_new_trip(v)
			continue
		if b.has("row") and WGDefense.go_on(self, t, v, b):
			continue
		_free(t, v)


## Whether a new goblin is on its way.
func _growing(t: Dictionary) -> bool:
	return people(t.player) < mini(beds(t.player), _most(t)) and t.goods.food >= float(rules.birth_food) and not enough(t.player, "folk")


## The most goblins a nation can have.
func _most(t: Dictionary) -> int:
	return int(t.get("most_folk", rules.most_folk)) + (hearths(t.player).size() - 1) * int(rules.get("city_folk", 0))


## How much faster a nation gathers.
func _haste(t: Dictionary) -> float:
	var out := boon(t.player, "gather") * gift(t.player, "gather")
	for b: Dictionary in t.buildings:
		if b.done >= 1.0:
			out *= float(kinds[b.kind].get("gather", 1.0))
	return out


## How well a villager works where it is, with its tools and in this weather.
func _works(t: Dictionary, v: Dictionary) -> float:
	if v.job.do == "farm":
		var b := building(t.player, v.job.id)
		return makes.pace(t.player, str(kinds[b.kind].farm), b.at, not kinds[b.kind].has("on")) * (tempo(t.player) if kinds[b.kind].farm != "food" else 1.0) if b else 1.0
	var good := str(_nodes.get(v.job.node, {}).get("good", ""))
	# Food is left alone, so nobody starves for the sake of it.
	return (tempo(t.player) if good != "food" else 1.0) * (gift(t.player, "stone") if good == "stone" else 1.0) * makes.pace(t.player, good, Vector2(v.job.node) + Vector2(0.5, 0.5))


static func _total(load: Dictionary) -> float:
	var out := 0.0
	for good in load:
		out += load[good]
	return out


## How much one of them carries.
func _armful(t: Dictionary) -> int:
	return roundi(float(rules.carry) * gift(t.player, "carry"))


func _fill(t: Dictionary, v: Dictionary) -> void:
	if v.job.do == "farm":
		var kind: Dictionary = kinds[building(t.player, v.job.id).kind]
		v.load = {kind.farm: float(kind.get("much", _armful(t)))}
	else:
		var n := node(v.job.node)
		var some := mini(_armful(t), n.get("left", 0))
		if some > 0:
			_taken[v.job.node] = _taken.get(v.job.node, 0) + some
			v.load = {n.good: float(some)}
			happened.emit(t.player, "load", v.id)
	_begin(t, v)


## Sets a villager on the way for the job it has. A load goes home first, unless there is something to build.
func _begin(t: Dictionary, v: Dictionary) -> void:
	v.wait = 0.0
	var goal := {}
	if v.has("deal"):
		# A trader goes on to the other nation, unless it has been given something else to do.
		var there: Dictionary = trade.meet(t.player, v.deal.them) if v.job.get("do", "") == "trade" and v.deal.them < towns.size() else {}
		if there and there.at != Vector2.INF:
			v.phase = "sell"
			if _send(t, v, _beside(t, {"at": there.at, "id": 0, "radius": 24.0}, v.id)):
				return
		v.erase("deal")
	if not v.load.is_empty() and v.job.get("do", "") != "build":
		v.phase = "back"
		goal = _drop_for(t, v)
	elif v.job.is_empty():
		if v.phase != "rest":
			v.phase = ""
			v.path = PackedVector2Array()
		return
	elif v.job.do == "gather":
		if node(v.job.node).get("left", 0) <= 0 and not _look_further(t, v):
			happened.emit(t.player, "empty", v.id)
			_free(t, v)
			return
		v.phase = "go"
		goal = {"at": Vector2(v.job.node) + Vector2(0.5, 0.5), "id": 0, "radius": 13.0}
	else:
		v.phase = "go"
		goal = building(t.player, v.job.id)
		if goal.is_empty():
			_free(t, v)
			return
	if not _send(t, v, _beside(t, goal, v.id)):
		# Cut off, such as by a flood. It waits for the next order.
		v.job = {}
		v.then = {}
		v.phase = ""


## Everybody who worked at a building looks for something else, such as when it is a ruin.
func leave(t: Dictionary, id: int) -> void:
	for v: Dictionary in t.folk:
		if v.then.get("id", -1) == id:
			v.then = {}
		if v.job.get("id", -1) == id:
			_free(t, v)


## Back to what it did before, or nothing.
func _free(t: Dictionary, v: Dictionary) -> void:
	v.job = v.then
	v.then = {}
	v.phase = ""
	_new_trip(v)
	if v.job.get("do", "") == "gather" and node(v.job.node).get("left", 0) <= 0 and not _look_further(t, v):
		v.job = {}
	_begin(t, v)


## When a place is empty, the nearest one with the same good takes over.
func _look_further(t: Dictionary, v: Dictionary) -> bool:
	var good: String = _nodes[v.job.node].good if _nodes.has(v.job.node) else ""
	var next := _find_node(t, good, Vector2(v.job.node), 420.0)
	if next.x < 0:
		return false
	v.job = {"do": "gather", "node": next}
	return true


func _arrive(t: Dictionary, v: Dictionary) -> void:
	if v.phase == "sell":
		if v.has("deal"):
			trade.strike(t.player, v)
		_begin(t, v)
	elif v.phase == "back":
		var b := _drop_for(t, v)
		var into: Dictionary = t.goods if is_heart(b) else b.store
		for good: String in v.load:
			if good == LIQUID:
				if bogarite:
					bogarite.deliver(t.player, v.load[good])
				continue
			into[good] = into.get(good, 0.0) + v.load[good]
		_note_trip(t, v, is_heart(b))
		v.load = {}
		v.who.loads += 1
		_begin(t, v)
	elif v.phase == "go":
		v.phase = "work"
		match v.job.do:
			"gather": v.wait = float(rules.gather_seconds)
			"farm": v.wait = float(rules.farm_seconds)
			"haul": v.wait = 2.0
			"trade": v.wait = 1.0
	else:
		v.phase = ""


## Where a villager brings its load. Haulers and traders go all the way to a hearth.
func _drop_for(t: Dictionary, v: Dictionary) -> Dictionary:
	return nearest_hearth(t.player, v.at) if v.job.get("do", "") in ["haul", "trade"] or v.load.has(LIQUID) else _nearest_drop(t, v.at)


## The drop with the shortest way to it. The hearth if there is no way to any.
func _nearest_drop(t: Dictionary, at: Vector2) -> Dictionary:
	var some: Array = t.buildings.filter(func(b): return b.done >= 1.0 and kinds[b.kind].get("drop", false))
	some.sort_custom(func(a, b): return at.distance_squared_to(a.at) < at.distance_squared_to(b.at))
	var best: Dictionary = t.buildings[0]
	var least := INF
	for b: Dictionary in some:
		if at.distance_to(b.at) >= least:
			break
		var far := _way_long(t.player, at, b.at)
		if far < least:
			least = far
			best = b
	return best


## How long the way between two places is, in cells. INF if there is none.
func _way_long(player: int, from: Vector2, to: Vector2) -> float:
	return trip(player, from, to).long


## The place for a good with the shortest way to it that has something left. (-1, -1) if there is none.
func _find_node(t: Dictionary, good: String, near: Vector2, meters: float) -> Vector2i:
	var m := _world.cell_meters()
	var hearts := hearths(t.player).map(func(b): return b.at)
	var some: Array[Vector3] = []
	for cell: Vector2i in _nodes:
		if _nodes[cell].good != good or _nodes[cell].amount <= _taken.get(cell, 0):
			continue
		var spot := Vector2(cell) + Vector2(0.5, 0.5)
		if near.distance_to(spot) * m < meters and hearts.any(func(home): return home.distance_to(spot) * m < REACH * 0.9):
			some.append(Vector3(near.distance_to(spot), cell.x, cell.y))
	some.sort()
	var best := Vector2i(-1, -1)
	var least := meters * 1.5 / m
	for s in some:
		if s.x >= least:
			break
		var far := _way_long(t.player, near, Vector2(s.y + 0.5, s.z + 0.5))
		if far < least:
			least = far
			best = Vector2i(int(s.y), int(s.z))
	return best


# --- Nations that run themselves -----------------------------------------------------------

## One round of decisions: something to build, then work for everybody.
func _think(t: Dictionary) -> void:
	for b: Dictionary in t.buildings:
		if b.done < 1.0:
			if workers(t.player, b.id) == 0 and makes.clear_ruin(t.player, b) == "" and not (b.has("army") and _army_at(t.player, b.at)):
				_call_builder(t, b)
		elif kinds[b.kind].has("on"):
			_staff(t, b)
		elif carries_liquid(b):
			_strengthen(t, b)
		elif kinds[b.kind].get("line", false) and workers(t.player, b.id) < mini(ceili(_total(b.store) / 120.0), 3) and _total(b.store) >= float(rules.carry):
			for v: Dictionary in t.folk:
				if v.job.get("do", "") == "gather":
					assign(t.player, v.id, {"id": b.id})
					break
	_call_back(t)
	if fposmod(clock + t.player * 0.4, THINK * 2.0) < STEP:
		makes.think(t.player)
		trade.think(t.player)
	if t.buildings.all(func(b): return b.done >= 1.0 or b.get("ruin", false) or b.has("army")) and not enough(t.player, "town") and not _expand(t):
		var next := _next_in_plan(t)
		if next == "" and people(t.player) >= beds(t.player) and people(t.player) < _most(t):
			next = "hut"
		if next != "" and lacks(t.player, next) == "":
			var plot := _choose_plot(t, next)
			var spot: Vector2 = plot.at if plot else _choose_spot(t, next)
			if spot == Vector2.INF or build(t.player, next, spot, plot) != "":
				# Nowhere to put it. The rest of the plan doesn't wait.
				t.get_or_add("skip", {})[next] = clock + 90.0
	for v in idle(t.player):
		var home: Vector2 = nearest_hearth(t.player, v.at).at
		var farm := {}
		for b: Dictionary in t.buildings:
			if b.done >= 1.0 and kinds[b.kind].get("farm", "") == "food" and workers(t.player, b.id) < int(kinds[b.kind].get("workers", 1)):
				farm = b
		var good := _most_wanted(t)
		if good == "food" and farm and assign(t.player, v.id, {"id": farm.id}) == "":
			continue
		var cell := _find_node(t, good, home, REACH)
		if cell.x < 0:
			# Nothing of that here. Anything else is better than standing around.
			for other in GOODS:
				if cell.x < 0 and other != good:
					cell = _find_node(t, other, home, REACH)
		if cell.x >= 0:
			assign(t.player, v.id, {"node": cell})


## Sends somebody to a deposit while there is little of its good, and takes them away once there is plenty.
func _staff(t: Dictionary, b: Dictionary) -> void:
	var stock := float(t.goods.get(kinds[b.kind].farm, 0.0))
	var hands := workers(t.player, b.id)
	if stock > float(rules.rare_plenty):
		leave(t, b.id)
	elif stock < float(rules.rare_plenty) * 0.6 and hands < 2 and t.folk.size() >= 9 and _gatherers(t) > 2:
		var best := {}
		for v: Dictionary in t.folk:
			if v.job.get("do", "") == "gather" and v.load.is_empty() and (best.is_empty() or v.at.distance_squared_to(b.at) < best.at.distance_squared_to(b.at)):
				best = v
		if best:
			assign(t.player, best.id, {"id": b.id})


## Sends another hauler to a tower whose vat fills up faster than it is emptied. Once there are enough, the road gets better.
func _strengthen(t: Dictionary, b: Dictionary) -> void:
	var hands := workers(t.player, b.id)
	if not _wants_liquid(t.player) or _gatherers(t) < 3:
		return
	if hands > 0 and (is_cut(b) or float(b.store.get(LIQUID, 0.0)) < float(bogarite.rules.match.get("vat", 40)) * 0.8):
		return
	if hands >= 2 and pave_refusal(t.player, b.id) == "" and can_spare(t.player, road_cost(t.player, b), 2.0):
		pave(t.player, b.id)
	elif hands < mini(1 + t.folk.size() / 10, 3):
		for v: Dictionary in t.folk:
			if v.job.get("do", "") == "gather" and v.load.is_empty():
				assign(t.player, v.id, {"id": b.id})
				break


## Takes a hauler off a line that has nothing to haul when too few goblins gather, so that a nation doesn't end up with
## everybody waiting beside empty camps or in front of a full hearth. A tower keeps its last hauler while anybody gathers.
func _call_back(t: Dictionary) -> void:
	var gather := _gatherers(t)
	if gather >= maxi(2, ceili(t.folk.size() * 0.35)):
		return
	for v: Dictionary in t.folk:
		if v.job.get("do", "") != "haul" or v.phase != "work" or not v.load.is_empty():
			continue
		var b := building(t.player, v.job.id)
		if (gather < 2 or workers(t.player, b.id) > 1 and not _wants_liquid(t.player)) if carries_liquid(b) else _total(b.store) < float(rules.carry):
			v.then = {}
			_free(t, v)
			return
	if gather > 1:
		return
	for v: Dictionary in t.folk:
		# Wood and stone come before scarce goods.
		if v.job.get("do", "") == "farm" and v.load.is_empty() and kinds[building(t.player, v.job.id).kind].has("on"):
			v.then = {}
			_free(t, v)
			return


func _gatherers(t: Dictionary) -> int:
	return t.folk.filter(func(v): return v.job.get("do", "") == "gather").size()


## Something a nation that runs itself builds beyond its plan: on a deposit it owns, a city where it needs one, and what
## keeps its land safe. Returns whether it saves up for that now.
func _expand(t: Dictionary) -> bool:
	for kind: String in kinds:
		if kinds[kind].has("on") and lacks(t.player, kind) == "":
			for p in places(t.player, kind):
				if build(t.player, kind, p.at) == "":
					return true
	var hearts := hearths(t.player).size()
	if t.has("rebel") or enough(t.player, "cities") or t.folk.size() < int(rules.found_folk) * hearts or hearts > int(rules.found_most):
		return false
	for kind: String in kinds:
		if not kinds[kind].get("found", false):
			continue
		var spot := city_spot(t.player, kind)
		if spot == Vector2.INF:
			return false
		if lacks(t.player, kind) == "":
			build(t.player, kind, spot)
		return true
	return false


## Where a nation that runs itself would found a city: close to a deposit of something it can't get yet, not too far from
## home. INF if there is no such place.
func city_spot(player: int, kind: String) -> Vector2:
	var t := towns[player]
	var m := _world.cell_meters()
	var some := grounds.filter(func(g): return g.home == t.home and owner_at(g.at, t.home) in [-1, player] and works_on(g).is_empty())
	var near := func(g: Dictionary) -> float: return nearest_hearth(player, g.at).at.distance_to(g.at) * m
	some = some.filter(func(g): return near.call(g) > float(rules.city_apart) * 0.8 and near.call(g) < float(rules.found_far))
	some.sort_custom(func(a, b): return near.call(a) < near.call(b))
	for g: Dictionary in some:
		for i in 60:
			var cell: Vector2 = g.at + Vector2.from_angle(i * 2.4 + player) * (110.0 + i * 3.0) / m
			if _ground_refusal(t, kind, cell) == "" and _far_from_hearths(t, cell) and owner_at(cell, t.home) in [-1, player] and not route(player, hearth(player).at, cell).is_empty():
				return cell
	return Vector2.INF


func _far_from_hearths(t: Dictionary, cell: Vector2) -> bool:
	return towns.all(func(o): return o.home != t.home or o.buildings.all(func(b): return not (b == o.buildings[0] or kinds[b.kind].get("found", false)) or b.at.distance_to(cell) * _world.cell_meters() >= float(rules.city_apart)))


## The first building of its plan that a nation doesn't have yet, or "".
func _next_in_plan(t: Dictionary) -> String:
	var have: Array = t.buildings.map(func(b): return b.kind)
	for kind: String in t.get("plan", rules.plan):
		if kind in have:
			have.erase(kind)
		elif missing(t.player, kinds[kind]) == "" and t.get("skip", {}).get(kind, 0.0) <= clock:
			return kind
	return ""


func _most_wanted(t: Dictionary) -> String:
	var best := "food"
	var least := INF
	for good in GOODS:
		var hands := 0
		for v: Dictionary in t.folk:
			var does: String = v.job.get("do", "")
			hands += int((does == "gather" and _nodes.get(v.job.node, {}).get("good", "") == good) or (does == "farm" and good == "food" and not kinds[building(t.player, v.job.id).kind].has("on")))
		var share: float = (hands + t.goods[good] / 80.0) / {"food": 1.2, "wood": 1.2, "stone": 0.7}[good]
		if share < least:
			least = share
			best = good
	return best


## The nearest place on the template that can be walked to, or {}. Camps and totems are chosen by what is around them.
func _choose_plot(t: Dictionary, kind: String) -> Dictionary:
	if not kinds[kind].get("plot", "") in ["home", "work", "crystal"]:
		return {}
	if kinds[kind].plot == "crystal":
		var some := places(t.player, kind, 1)
		return some[0] if some else {}
	var home: Vector2 = hearth(t.player).at
	for p in places(t.player, kind, 6):
		if _way_long(t.player, home, p.at) < p.at.distance_to(home) * 1.6 + 60.0 / _world.cell_meters():
			return p
	return {}


## Tries places all over the nation's land and keeps the best for this kind of building.
func _choose_spot(t: Dictionary, kind: String) -> Vector2:
	if kinds[kind].get("plot", "") == "crystal":
		return Vector2.INF
	var some: Array[Dictionary] = []
	var m := _world.cell_meters()
	var home: Vector2 = hearth(t.player).at
	var salt := WGHash.combine(t.player, 9201, t.next)
	for i in 48:
		var from: Dictionary = t.buildings[int(WGHash.unit(salt, 1, i) * t.buildings.size())]
		if from.done < 1.0:
			continue
		# The far ends of the land are for armies and cities.
		if hearth(t.player).at.distance_to(from.at) * m > REACH * 0.8:
			continue
		var out := float(kinds[from.kind].border)
		var cell: Vector2 = from.at + Vector2.from_angle(WGHash.unit(salt, 2, i) * TAU) * lerpf(40.0, out, sqrt(WGHash.unit(salt, 3, i))) / m
		if owner_at(cell, t.home) != t.player or _ground_refusal(t, kind, cell) != "":
			continue
		var far := cell.distance_to(home) * m
		var score := -far
		if kind == "totem":
			score = far
		elif kinds[kind].get("line", false):
			# Close to many places to gather, and away from where goods are dropped already.
			score = minf(_nearest_drop(t, cell).at.distance_to(cell) * m, 320.0) * 0.5
			for n: Vector2i in _nodes:
				if cell.distance_to(Vector2(n)) * m < 170.0:
					score += 90.0
		else:
			score += WGCity.likes(habit(t.player), _lands[t.home], home, cell)
		some.append({"at": cell, "score": score, "number": i})
	# Looking for the way takes longest, so only until the best place that has one.
	some.sort_custom(func(a, b): return a.score > b.score or (a.score == b.score and a.number < b.number))
	for s in some:
		if _way_long(t.player, home, s.at) < s.at.distance_to(home) * 1.6 + 60.0 / m:
			return s.at
	return Vector2.INF


# --- Ways ----------------------------------------------------------------------------------

func _stands(home: String, cell: Vector2) -> bool:
	if "+" in home:
		return _open_to(home)[_world.index(Vector2i(cell.floor()))] == 1 if Rect2(1, 1, _world.size - 2, _world.size - 2).has_point(cell) else false
	var c := Vector2i(cell.floor())
	if c.x < 1 or c.y < 1 or c.x >= _world.size - 1 or c.y >= _world.size - 1:
		return false
	var i := _world.index(c)
	if home == "sea":
		return _world.sea_passable[i] == 1
	var land: WGWorld = _lands["land" if home == "raft" else home]
	if home == "raft" and land.water[i] in [WGWorld.Water.LAKE, WGWorld.Water.RIVER]:
		return true
	return land.passable[i] == 1 and land.water[i] in [WGWorld.Water.NONE, WGWorld.Water.FORD]


## Whether those who live somewhere and go some more ways, such as ["sea", "climb"], get over a cell.
func _crosses(home: String, ways: Array, cell: Vector2) -> bool:
	if _stands(home, cell):
		return true
	var c := Vector2i(cell.floor())
	if ways.is_empty() or c.x < 1 or c.y < 1 or c.x >= _world.size - 1 or c.y >= _world.size - 1:
		return false
	var land: WGWorld = _lands["land" if home == "raft" else home]
	var i := _world.index(c)
	if home == "sea":
		return ways.has("air") or (land.water[i] == WGWorld.Water.OCEAN and ways.has("land")) or (ways.has("land") and _stands("raft", cell))
	if ways.has("air"):
		# Not even wings go through the rock between caves.
		return home != "deep" or land.cliff[i] == 0
	if land.water[i] in [WGWorld.Water.NONE, WGWorld.Water.FORD]:
		return ways.has("climb") and home != "deep" or ways.has("dig")
	return ways.has("sea")


## The place closest to another one, up to so many metres from it, that a nation can walk to from its hearth. INF if there is none.
func nearest_ground(player: int, cell: Vector2, meters: float) -> Vector2:
	var home: String = towns[player].home
	var wide := _wide_grid(home)
	var from := _free_cell(wide, Vector2i(hearth(player).at.floor()))
	if from.x < 0:
		return Vector2.INF
	var piece: PackedInt32Array = _pieces[home]
	var mine := piece[_world.index(from)]
	var m := _world.cell_meters()
	var n := int(pow(meters / m, 2.0) / 1.5)
	for i in n:
		var c := cell + Vector2.from_angle(i * 2.4) * sqrt(i * 1.5)
		if _stands(home, c) and piece[_world.index(Vector2i(c.floor()))] == mine:
			return c
	return Vector2.INF


func _wet(home: String, cell: Vector2) -> bool:
	return _lands[home].water[_world.index(Vector2i(cell.floor()))] != WGWorld.Water.NONE


## A place around something for one of many who stand there, so they don't stand in each other.
func _beside(t: Dictionary, what: Dictionary, id: int) -> Vector2:
	var r: float = what.get("radius", float(kinds[what.kind].radius) + 2.0 if what.has("kind") else 12.0)
	for i in 6:
		var spot: Vector2 = what.at + Vector2.from_angle((id * 0.618 + i * 0.17) * TAU) * r / _world.cell_meters()
		if _stands(t.home, spot):
			return spot
	if what.has("crystal"):
		# Crystals lie wherever they like. Whoever works there stands as close as the ground allows.
		for i in 40:
			var spot: Vector2 = what.at + Vector2.from_angle((id * 0.618 + i * 0.382) * TAU) * (r + i * 1.5) / _world.cell_meters()
			if _stands(t.home, spot):
				return spot
	return what.at


func _send(t: Dictionary, v: Dictionary, to: Vector2) -> bool:
	return set_out(v, trip(t.player, v.at, to))


## Puts a villager, an army or a spy on the way that trip() found. False if there is none.
func set_out(who: Dictionary, way: Dictionary) -> bool:
	who.path = way.path.slice(1)
	who.goes = way.how
	return not way.path.is_empty()


## The way of an army or a spy, who take rafts over lakes and rivers once their nation has them.
func march(player: int, from: Vector2, to: Vector2) -> PackedVector2Array:
	return march_trip(player, from, to).path


func march_trip(player: int, from: Vector2, to: Vector2) -> Dictionary:
	return trip(player, from, to, makes != null and towns[player].home == "land" and makes.does(player, "rafts"))


# --- What creatures can do by nature -------------------------------------------------------

func _set_natures(list: Array) -> void:
	natures = list
	_grown.clear()
	_routes.clear()
	# The maps these creatures find their ways on are made now, so the first trip doesn't hold up the game.
	for t in towns:
		var ways: Array = nature(t.player).get("ways", [])
		for some: Array in [ways.filter(func(w): return w not in ["air", "dig"]), ways.filter(func(w): return w != "air") if ways.has("dig") else []]:
			if not some.is_empty():
				_wide_grid(t.home + "+" + "+".join(PackedStringArray(some)))


## What the creature of a nation can do, or {}. Rebels are still the same creatures.
func nature(player: int) -> Dictionary:
	var of: int = towns[player].get("rebel", player)
	var born: Dictionary = natures[of] if of < natures.size() else {}
	if gained(player, "ways") <= 0:
		return born
	if not _grown.has(player):
		_grown[player] = WGNature.grown(born, towns[player].home)
	return _grown[player]


## Call this when a nation learned something that changes its nature.
func forget_nature(player: int) -> void:
	_grown.erase(player)
	_routes.clear()


## One of the factors of a nature, 1 for plain goblins.
func gift(player: int, what: String) -> float:
	return nature(player).get(what, 1.0)


## How fast somebody goes right now, against a plain goblin on foot: the pace of its kind, and what it is crossing.
func speed(t: Dictionary, who: Dictionary) -> float:
	var n := nature(t.player)
	if n.is_empty():
		return 1.0
	var by: Dictionary = rules.nature
	if who.get("goes", "") == "fly":
		return n.pace * float(by.fly)
	if who.get("goes", "") == "swim":
		return n.pace * n.swim
	if n.ways.is_empty() or t.home == "sea" or _stands(t.home, who.at) or _wet(t.home, who.at):
		return n.pace
	return n.pace * float(by.dig if n.ways.has("dig") and not (n.ways.has("climb") and t.home == "land") else by.climb)


## Those who fly go up at the start of a trip and come down before the end of it.
func _rise(who: Dictionary) -> void:
	var up := 0.0
	if who.get("goes", "") == "fly" and not who.path.is_empty():
		up = clampf(who.at.distance_to(who.path[-1]) * _world.cell_meters() / 70.0, 0.0, 1.0)
	elif not who.has("high"):
		return
	who.high_was = who.get("high", 0.0)
	who.high = move_toward(who.high_was, up, STEP * 0.8)
	if who.high == 0.0 and who.high_was == 0.0:
		who.erase("high")
		who.erase("high_was")


## How far up somebody is between two steps, from 0 on the ground to 1.
func height_of(who: Dictionary) -> float:
	return lerpf(who.get("high_was", 0.0), who.get("high", 0.0), clampf(_left / STEP, 0.0, 1.0))


# --- Trips ---------------------------------------------------------------------------------

## The way between two places for the people of a nation, in cells, with both ends. Empty if there is none.
func route(player: int, from: Vector2, to: Vector2, raft := false) -> PackedVector2Array:
	return trip(player, from, to, raft).path


## How the people of a nation get from one place to another: { path (see route()), how ("fly", "dig", "swim" for a long
## trip in the water, or ""), long (in cells, more where it is slow going) }.
func trip(player: int, from: Vector2, to: Vector2, raft := false) -> Dictionary:
	var n := nature(player)
	var home: String = towns[player].home
	var ways: Array = n.get("ways", [])
	# Whoever swims needs no raft.
	var feet := _on_foot(player, from, to, "raft" if raft and not ways.has("sea") else home)
	var out := {"path": feet, "how": "", "long": _length_of(feet)}
	if n.is_empty():
		return out
	var by: Dictionary = rules.nature
	var m := _world.cell_meters()
	if home == "sea" and n.swim > 1.0 and out.long * m > float(by.swim_from) and out.long < INF:
		out.how = "swim"
	if ways.is_empty():
		return out
	if ways.has("air"):
		# Short trips are not worth the flapping, unless it is a long way round.
		var straight := from.distance_to(to)
		if straight * m < float(by.fly_from) and out.long < straight * 1.5 + 20.0 / m:
			return out
		var air := _way_over(player, from, to, home, ["air"])
		if not air.is_empty() and _length_of(air) < out.long * float(by.fly):
			return {"path": air, "how": "fly", "long": _length_of(air)}
	var over: Array = ways.filter(func(w): return w not in ["air", "dig"])
	var tries: Array = [["", over]] if not over.is_empty() else []
	if ways.has("dig"):
		tries.append(["dig", over + ["dig"]])
	for one: Array in tries:
		if out.long <= from.distance_to(to) * 1.05:
			break
		var way := _way_over(player, from, to, home, one[1])
		var long := _length_of(way, home, float(by.dig if one[0] == "dig" else by.climb))
		if long < out.long:
			out = {"path": way, "how": one[0], "long": long}
	return out


## The length of a way in cells. INF if there is none. With slow, rock and cliffs count for more.
func _length_of(way: PackedVector2Array, home := "", slow := 1.0) -> float:
	if way.is_empty():
		return INF
	var out := 0.0
	for i in way.size() - 1:
		var long := way[i].distance_to(way[i + 1])
		if home == "" or slow == 1.0 or home == "sea":
			out += long
			continue
		var n := maxi(ceili(long), 1)
		for k in n:
			var cell := way[i].lerp(way[i + 1], (k + 0.5) / n)
			out += long / n / (1.0 if _stands(home, cell) or _wet(home, cell) else slow)
	return out


## A way over ground that only some creatures get over. It is straight where it can be.
func _way_over(player: int, from: Vector2, to: Vector2, home: String, ways: Array) -> PackedVector2Array:
	if ways == ["air"] and home != "deep":
		return PackedVector2Array([from, to])
	return _on_foot(player, from, to, home, ways)


## The way on foot, or over whatever else the ways are for.
func _on_foot(player: int, from: Vector2, to: Vector2, home: String, ways := []) -> PackedVector2Array:
	if not ways.is_empty():
		home += "+" + "+".join(PackedStringArray(ways))
	if _stands(home, to) and _stands(home, from) and _straight(home, from, to):
		return PackedVector2Array([from, to])
	var key := [home if home != towns[player].home else str(player), Vector2i(from.floor()), Vector2i(to.floor())]
	if not _routes.has(key):
		if _routes.size() > 4000:
			_routes.clear()
		_routes[key] = _search(player, key[1], key[2], home)
	var middle: PackedVector2Array = _routes[key]
	if middle.is_empty():
		return middle
	var out := PackedVector2Array([from])
	out.append_array(middle.slice(1, -1))
	out.append(to)
	return out


## Whether a way leads over the ground that feet wear paths into, and not through water, rock or the air.
func on_ground(home: String, way: PackedVector2Array) -> bool:
	if natures.is_empty():
		return true
	for i in way.size() - 1:
		if not _straight(home, way[i], way[i + 1]):
			return false
	return true


func _straight(home: String, from: Vector2, to: Vector2) -> bool:
	var n := ceili(from.distance_to(to) * 2.0)
	if n > 1 and home in ["land", "deep", "sea"]:
		# The same as below, without asking _stands() for every step.
		var sea := home == "sea"
		var land: WGWorld = _world if sea else _lands[home]
		var walk := land.sea_passable if sea else land.passable
		var water := land.water
		var size := _world.size
		for i in range(1, n):
			var c := Vector2i(from.lerp(to, float(i) / n).floor())
			if c.x < 1 or c.y < 1 or c.x >= size - 1 or c.y >= size - 1:
				return false
			var k := c.y * size + c.x
			if walk[k] != 1 or not sea and water[k] != WGWorld.Water.NONE and water[k] != WGWorld.Water.FORD:
				return false
		return true
	for i in range(1, n):
		if not _stands(home, from.lerp(to, float(i) / n)):
			return false
	return true


func _search(player: int, from: Vector2i, to: Vector2i, home: String) -> PackedVector2Array:
	var wide := _wide_grid(home)
	from = _free_cell(wide, from)
	to = _free_cell(wide, to)
	if from.x < 0 or to.x < 0:
		return PackedVector2Array()
	# Searching for a way that doesn't exist would look at every cell.
	var piece: PackedInt32Array = _pieces[home]
	if piece[_world.index(from)] != piece[_world.index(to)]:
		return PackedVector2Array()
	var cells: Array[Vector2i] = []
	var special: bool = home != towns[player].home
	var here := _nation_around(player, from, to) if not special else -1
	if special:
		pass
	elif here >= 0:
		cells = _grid_of(here).get_id_path(from, to)
	else:
		cells = _far_cells(player, from, to)
	if cells.is_empty() and Vector2(from).distance_to(to) > LONG:
		cells = _long_cells(home, from, to)
	if cells.is_empty():
		cells = wide.get_id_path(from, to)
	var out := PackedVector2Array()
	if cells.is_empty():
		return out
	# Pull the way straight where nothing is in between.
	var half := Vector2(0.5, 0.5)
	out.append(Vector2(cells[0]) + half)
	for i in range(1, cells.size() - 1):
		if not _straight(home, out[-1], Vector2(cells[i + 1]) + half):
			out.append(Vector2(cells[i]) + half)
	out.append(Vector2(cells[-1]) + half)
	return out


## A long way, looked for in blocks of some cells. Only its ends are looked for cell by cell. Empty on small maps, and
## where only a narrow way leads through.
func _long_cells(home: String, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var f := maxi(_world.size / 256, 1)
	var out: Array[Vector2i] = []
	if f < 2:
		return out
	var g := _rough(home)
	var ends: Array[Vector2i] = []
	for at: Vector2i in [from, to]:
		var end := _block_near(home, at, f)
		if end.x < 0:
			return out
		ends.append(end)
	var blocks := g.get_id_path(ends[0], ends[1])
	if blocks.is_empty():
		return out
	var middle: Array[Vector2i] = []
	for c in blocks:
		middle.append(c * f + Vector2i.ONE * (f / 2))
	var first := _grids[home].get_id_path(from, middle[0]) as Array[Vector2i]
	var last := _grids[home].get_id_path(middle[-1], to) as Array[Vector2i]
	if first.is_empty() or last.is_empty():
		return out
	return first + middle.slice(1) + last.slice(1)


## The open block closest to a cell that can be reached from it, or -1, -1.
func _block_near(home: String, at: Vector2i, f: int) -> Vector2i:
	var g := _rough(home)
	var piece: int = _pieces[home][_world.index(at)]
	for i in 400:
		var c := at / f + Vector2i(Vector2.from_angle(i * 2.4) * sqrt(i) * 0.7)
		if g.is_in_boundsv(c) and not g.is_point_solid(c) and _pieces[home][_world.index(c * f)] == piece:
			return c
	return Vector2i(-1, -1)


## Whether a way leads from one place to another over some kind of ground, without looking for it.
func linked(home: String, from: Vector2, to: Vector2) -> bool:
	var wide := _wide_grid(home)
	var a := _free_cell(wide, Vector2i(from.floor()))
	var b := _free_cell(wide, Vector2i(to.floor()))
	return a.x >= 0 and b.x >= 0 and _pieces[home][_world.index(a)] == _pieces[home][_world.index(b)]


## The land around the hearth of a nation, as a grid to find ways on.
func _grid_of(player: int) -> AStarGrid2D:
	if _grids.has(player):
		return _grids[player]
	var reach := ceili(REACH / _world.cell_meters())
	var middle := Vector2i(hearth(player).at.floor())
	var g := AStarGrid2D.new()
	g.region = Rect2i(middle - Vector2i.ONE * reach, Vector2i.ONE * (reach * 2 + 1)).intersection(Rect2i(0, 0, _world.size, _world.size))
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.update()
	var piece: PackedInt32Array = _pieces[towns[player].home]
	for y in range(g.region.position.y, g.region.end.y):
		for x in range(g.region.position.x, g.region.end.x):
			if piece[y * _world.size + x] == 0:
				g.set_point_solid(Vector2i(x, y))
	_grids[player] = g
	return g


## The nation around whose hearth both cells lie, this one first. -1 if there is none.
func _nation_around(player: int, a: Vector2i, b: Vector2i) -> int:
	for i in towns.size():
		var p := (player + i) % towns.size()
		if towns[p].home == towns[player].home and _grid_of(p).is_in_boundsv(a) and _grid_of(p).is_in_boundsv(b):
			return p
	return -1


## The way from the land of one nation to another's. The long part in the middle is the same for everybody, so
## it is looked for once.
func _far_cells(player: int, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var a := _nation_around(player, from, from)
	var b := _nation_around(player, to, to)
	if a < 0 or b < 0:
		return []
	var road: Array[Vector2i] = _road(mini(a, b), maxi(a, b)).duplicate()
	if a > b:
		road.reverse()
	var leaves := -1
	var enters := -1
	for i in road.size():
		if _grid_of(a).is_in_boundsv(road[i]):
			leaves = i
	for i in range(road.size() - 1, -1, -1):
		if _grid_of(b).is_in_boundsv(road[i]):
			enters = i
	if leaves < 0 or enters <= leaves:
		return []
	var first := _grid_of(a).get_id_path(from, road[leaves])
	var last := _grid_of(b).get_id_path(road[enters], to)
	if first.is_empty() or last.is_empty():
		return []
	return first + road.slice(leaves + 1, enters) + last


## The way between two hearths, over ground that is open for some cells around.
func _road(a: int, b: int) -> Array[Vector2i]:
	var key := [a, b]
	if _roads.has(key):
		return _roads[key]
	var home: String = towns[a].home
	var f := maxi(_world.size / 256, 1)
	var g := _rough(home)
	var ends: Array[Vector2i] = []
	for p in [a, b]:
		ends.append(_block_near(home, _free_cell(_grids[home], Vector2i(hearth(p).at.floor())), f))
	var out: Array[Vector2i] = []
	if ends[0].x >= 0 and ends[1].x >= 0:
		for c in g.get_id_path(ends[0], ends[1]):
			out.append(c * f + Vector2i.ONE * (f / 2))
	if out.is_empty():
		out = _grids[home].get_id_path(_free_cell(_grids[home], Vector2i(hearth(a).at.floor())), _free_cell(_grids[home], Vector2i(hearth(b).at.floor())))
	_roads[key] = out
	return out


func _rough(home: String) -> AStarGrid2D:
	if not _grids.has("rough " + home):
		_wide_grid(home)
		_grids["rough " + home] = _rough_grid(home, maxi(_world.size / 256, 1))
	return _grids["rough " + home]


## The map in blocks of some cells. A block is open when all of it is.
func _rough_grid(home: String, f: int) -> AStarGrid2D:
	var n := _world.size / f
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, n, n)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.update()
	var piece: PackedInt32Array = _pieces[home]
	for y in n:
		for x in n:
			var row := y * f * _world.size + x * f
			for k in f:
				if piece.slice(row, row + f).has(0):
					g.set_point_solid(Vector2i(x, y))
					break
				row += _world.size
	return g


## Every cell that is open to a home and some ways, such as "land+sea": 1 or 0.
func _open_to(key: String) -> PackedByteArray:
	if _opens.has(key):
		return _opens[key]
	var ways := Array(key.split("+"))
	var home: String = ways.pop_front()
	var out := PackedByteArray()
	out.resize(_world.size * _world.size)
	var land: WGWorld = _lands["land" if home == "raft" else home]
	var n := _world.size
	# What is open for each kind of water, on ground that is good to walk on and on rock and cliffs.
	var wet := land.water
	var walk := land.passable
	var deep := land.sea_passable
	var sea := home == "sea"
	var legs := ways.has("land")
	var rock := ways.has("dig") or (ways.has("climb") and home != "deep")
	var cliff := land.cliff
	var over := ways.has("air")
	for y in range(1, n - 1):
		for i in range(y * n + 1, y * n + n - 1):
			var w := wet[i]
			if w == WGWorld.Water.NONE or w == WGWorld.Water.FORD:
				if walk[i] == 1:
					out[i] = int(not sea or legs or over)
				elif sea:
					out[i] = int(over)
				else:
					out[i] = int(rock or over and (home != "deep" or cliff[i] == 0))
			else:
				out[i] = int(deep[i] == 1 or legs or over) if sea else int(ways.has("sea") or over and (home != "deep" or cliff[i] == 0) or home == "raft" and w != WGWorld.Water.OCEAN)
	_opens[key] = out
	return out


## The whole map, for ways that lead far from home. Made when the first one is needed.
func _wide_grid(home: String) -> AStarGrid2D:
	if _grids.has(home):
		return _grids[home]
	var n := _world.size
	var g := AStarGrid2D.new()
	g.region = Rect2i(0, 0, n, n)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.update()
	var sea := home == "sea"
	var land: WGWorld = _lands["land" if home == "raft" else home.get_slice("+", 0)]
	var walk := land.sea_passable if sea else land.passable
	var water := land.water
	if home == "raft":
		walk = walk.duplicate()
		for i in water.size():
			if water[i] == WGWorld.Water.LAKE or water[i] == WGWorld.Water.RIVER:
				walk[i] = 1
			elif water[i] == WGWorld.Water.OCEAN:
				walk[i] = 0
		sea = true
	if "+" in home:
		walk = _open_to(home)
		sea = true
	var ford := WGWorld.Water.FORD
	var none := WGWorld.Water.NONE
	var piece := PackedInt32Array()
	piece.resize(n * n)
	# Numbers that turned out to be the same piece point to a lower one.
	var same := PackedInt32Array([0])
	# Closed cells next to each other in a row are filled in one go.
	for y in n:
		var row := y * n
		var from := -1
		for x in n:
			var free := walk[row + x] == 1 and (sea or water[row + x] == none or water[row + x] == ford)
			if not free and from < 0:
				from = x
			elif free and from >= 0:
				g.fill_solid_region(Rect2i(from, y, x - from, 1))
				from = -1
			if free:
				var left := piece[row + x - 1] if x > 0 else 0
				var up := piece[row + x - n] if y > 0 else 0
				if left == 0 and up == 0:
					piece[row + x] = same.size()
					same.append(same.size())
				elif left == 0 or up == 0 or left == up:
					piece[row + x] = maxi(left, up)
				else:
					piece[row + x] = left
					while same[left] != left:
						left = same[left]
					while same[up] != up:
						up = same[up]
					same[maxi(left, up)] = mini(left, up)
		if from >= 0:
			g.fill_solid_region(Rect2i(from, y, n - from, 1))
	for i in same.size():
		same[i] = same[same[i]]
	for i in piece.size():
		piece[i] = same[piece[i]]
	_pieces[home] = piece
	_grids[home] = g
	return g


## The cell itself, or a free one next to it.
func _free_cell(grid: AStarGrid2D, cell: Vector2i) -> Vector2i:
	for r in 3:
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				var c := cell + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == r and grid.is_in_boundsv(c) and not grid.is_point_solid(c):
					return c
	return Vector2i(-1, -1)


# --- Saving --------------------------------------------------------------------------------

func untouched() -> bool:
	return clock == 0.0 and _left == 0.0 and towns.all(func(t): return t.buildings.size() == 1 and idle(t.player).size() == t.folk.size())


func to_dict() -> Dictionary:
	return {"towns": towns.duplicate(true), "taken": _taken.duplicate(), "clock": clock, "size": _world.size if _world else 0, "grounds": grounds.duplicate(true)}


## Puts towns back. With another number of nations, or more or less detail, they start over.
static func from_dict(d: Dictionary, world: WGWorld, tables: WGTables) -> WGTowns:
	var out := WGTowns.new(world, tables)
	if d.get("towns", []).filter(func(t): return not t.has("rebel")).size() != out.towns.size() or d.get("size", 0) != world.size or out.towns.is_empty():
		return out
	for t: Dictionary in d.towns:
		if not t.buildings.all(func(b): return out.kinds.has(b.kind)):
			return out
	out.towns.assign(d.towns.duplicate(true))
	out._taken = d.taken.duplicate()
	out.clock = d.clock
	if d.has("grounds"):
		out.grounds.assign(d.grounds.duplicate(true))
	for t in out.towns:
		for good in ALL:
			# From before there were rare goods.
			if not t.goods.has(good):
				t.goods[good] = 0.0
		for v: Dictionary in t.folk:
			if not v.has("who"):
				# From before goblins had names.
				v.who = out.person(t, v.id)
			if v.has("arm"):
				# From when single goblins fought. Whoever had a club puts it down and looks for work.
				if v.arm != "" or v.job.get("do", "") == "train":
					v.job = {}
					v.then = {}
					v.phase = "held"
				for key in OLD:
					v.erase(key)
			if v.phase == "held":
				out._begin(t, v)
	if out.makes:
		out.makes.tidy()
	return out
