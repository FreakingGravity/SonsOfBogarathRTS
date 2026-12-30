@tool
class_name WGGoals
extends RefCounted
## What a player could do next, and how far a nation is on every way to win. It only looks at a nation and changes
## nothing in the rules.
##
## Everything comes from the tables: "goals" are the steps and "ways" the ways to win. Any .json file in the table
## folders can add to them, see 98_goals.json.
##
## A condition is an object of facts that must all hold. A fact with a number has to reach it, and one with
## [low, high] has to lie between them. Instead of a number there can be the name of another fact.
##
## Facts that need no code: built:<building>, goods:<good>, idea:<research>, gang:<unit>, base:<home, tool or weapon>,
## rule:<number of the campaign>, way:<way to win> (1 for the one a nation is furthest on) and those in facts. A new
## feature adds its own:
##     goals.facts["markets"] = func(player: int) -> float: return ...

const FROM: PackedStringArray = ["built", "goods", "idea", "gang", "base", "rule", "way"]
## What a goal can point at. Behind the colon stands a building, or a page of the book.
const SHOWS: PackedStringArray = ["shelf", "page", "hall"]
## No crystal, rival or anything else to look at.
const NOWHERE := Vector2.INF

## The steps, the most pressing first.
var goals: Array[Dictionary] = []
var ways: Array[Dictionary] = []
## By name: a function that takes a player and returns a number.
var facts := {}
## Places to look at for "show", by name: a function that takes a player and returns a cell, or NOWHERE.
var places := {}

var towns: WGTowns
var armies: WGArmies
var campaign: WGCampaign


func _init(tables: WGTables, of_towns: WGTowns, of_armies: WGArmies = null, of_campaign: WGCampaign = null) -> void:
	goals.assign(tables.goals)
	goals.sort_custom(func(a, b): return a.order < b.order if a.order != b.order else a.id < b.id)
	ways.assign(tables.ways)
	towns = of_towns
	armies = of_armies if of_armies and of_armies.exists() else null
	campaign = of_campaign if of_campaign and of_campaign.exists() else null
	facts["minutes"] = func(_p): return towns.clock / 60.0
	facts["folk"] = func(p): return towns.people(p)
	facts["free_beds"] = func(p): return towns.beds(p) - towns.people(p)
	facts["working"] = func(p): return towns.towns[p].folk.size() - towns.idle(p).size()
	facts["idle"] = func(p): return towns.idle(p).size()
	facts["farmers"] = func(p): return towns.towns[p].folk.filter(func(v): return v.job.get("do", "") == "farm").size()
	facts["offers"] = func(p): return towns.makes.of(p).offers.size() if towns.makes and towns.makes.exists() else 0
	facts["armies"] = func(p): return armies.armies(p).size() if armies else 0
	facts["most_armies"] = func(p): return armies.most_armies(p) if armies else 0
	facts["gangs"] = func(p): return _gangs(p).size()
	facts["ideas"] = func(p): return armies.ideas.filter(func(i): return armies.knows(p, i.id)).size() if armies else 0
	facts["studying"] = func(p): return armies.towns.towns[p].war.studies.size() if armies else 0
	facts["tapped"] = func(p): return int(armies.knows(p, "tapping")) if armies else 0
	facts["power_lines"] = func(p): return towns.towns[p].buildings.filter(func(b): return b.done >= 1.0 and towns.carries_liquid(b) and towns.workers(p, b.id) > 0).size()
	facts["roads"] = func(p): return towns.towns[p].buildings.filter(func(b): return b.get("road", 0) > 0).size()
	facts["starved"] = func(p): return int(armies.towns.towns[p].war.studies.any(func(id): return armies.research.starves(p, id))) if armies else 0
	facts["spies"] = func(p): return int(not armies.spies.spy(p).is_empty()) if armies and armies.spies.exists() else 0
	facts["rivals"] = func(p): return _rivals(p).size()
	facts["crystals"] = func(p): return _crystals(p).size()
	facts["power"] = func(p): return armies.bogarite.nations[p].power if armies and armies.bogarite and p < armies.bogarite.nations.size() else 0.0
	facts["traders"] = func(p): return towns.towns[p].folk.filter(func(v): return v.job.get("do", "") == "trade").size()
	facts["trades"] = func(p): return towns.trade.count(p) if towns.trade else 0
	facts["cities"] = func(p): return towns.hearths(p).size()
	facts["deposits"] = func(p): return _worked(p)
	facts["free_deposits"] = func(p): return _deposits(p, true).size()
	facts["far_deposits"] = func(p): return _deposits(p, false).size()
	facts["claims"] = func(p): return towns.towns[p].buildings.filter(func(b): return b.kind == "totem" and b.done >= 1.0).size()
	if campaign:
		facts["embers"] = func(p): return campaign.stands[p].taken
		facts["embers_home"] = func(p): return campaign.stands[p].home
		facts["nodes"] = func(p): return campaign.nodes.of(p).size()
		facts["far_nodes"] = func(p): return campaign.nodes.of(p).filter(func(c): return c.kind != "home").size()
		facts["nodes_needed"] = func(_p): return campaign.nodes.needed()
		facts["nodes_all"] = func(_p): return campaign.nodes.all().size()
		facts["beaten"] = func(p): return campaign.rivals(p).filter(campaign.is_beaten).size() if campaign.can_win(p) else 0
		facts["to_beat"] = func(p): return campaign.rivals(p).size() if campaign.can_win(p) else 0
		facts["minutes_left"] = func(_p): return minf(campaign.time_left() / 60.0, 999.0)
		facts["age"] = func(p): return towns.age_of(p) + 1
		facts["danger"] = func(p): return danger(p).far
		facts["ahead"] = func(p): return int(campaign._leader() == p)
	places["crystal"] = _nearest_crystal
	places["rival"] = _nearest_rival
	places["danger"] = func(p): return towns.hearth(danger(p).player).at if danger(p).player >= 0 else NOWHERE
	places["market"] = func(p): return towns.trade.market(p).get("at", NOWHERE) if towns.trade and towns.trade.exists() else NOWHERE
	places["home"] = func(p): return towns.hearth(p).at
	places["deposit"] = func(p): return _nearest(p, _deposits(p, true).map(func(g): return g.at))
	places["far_deposit"] = func(p): return _nearest(p, _deposits(p, false).map(func(g): return g.at))


func _gangs(player: int) -> Array:
	var out := []
	for a: Dictionary in armies.armies(player) if armies else []:
		out.append_array(armies.fit(a))
	return out


## The nations that armies of this one can reach.
func _rivals(player: int) -> Array:
	var home: String = towns.towns[player].home
	return towns.towns.filter(func(t): return t.player != player and t.home == home and not t.has("rebel"))


## The wild crystals that armies of this nation can still take.
func _crystals(player: int) -> Array:
	return towns._world.crystals.filter(func(c): return c.kind == "wild" and c.layer == towns.layer_of(player) and (campaign == null or campaign.nodes.owner_of(c.id) != player))


## How many deposits of rare goods a nation works on.
func _worked(player: int) -> int:
	return towns.towns[player].buildings.filter(func(b): return towns.kinds[b.kind].has("on") and b.done >= 1.0).size()


## The deposits nobody works on, on the land of a nation or beyond every border.
func _deposits(player: int, mine: bool) -> Array:
	return towns.grounds.filter(func(g): return g.home == towns.towns[player].home and towns.works_on(g).is_empty() and towns.owner_at(g.at, g.home) == (player if mine else -1))


func _nearest_crystal(player: int) -> Vector2:
	return _nearest(player, _crystals(player).map(func(c): return Vector2(c.pos) + Vector2(0.5, 0.5)))


func _nearest_rival(player: int) -> Vector2:
	return _nearest(player, _rivals(player).map(func(t): return towns.hearth(t.player).at))


func _nearest(player: int, some: Array) -> Vector2:
	var home: Vector2 = towns.hearth(player).at
	var best := NOWHERE
	for at: Vector2 in some:
		if best == NOWHERE or home.distance_squared_to(at) < home.distance_squared_to(best):
			best = at
	return best


# --- Facts ---------------------------------------------------------------------------------

## Whether there is a fact with this name.
func knows(fact_name: String) -> bool:
	return facts.has(fact_name) or (fact_name.contains(":") and fact_name.get_slice(":", 0) in FROM)


func fact(fact_name: String, player: int) -> float:
	if facts.has(fact_name):
		return float(facts[fact_name].call(player))
	var id := fact_name.get_slice(":", 1)
	var t := towns.towns[player]
	match fact_name.get_slice(":", 0):
		"built": return t.buildings.filter(func(b): return b.kind == id and b.done >= 1.0 and not b.get("ruin", false)).size()
		"goods": return t.goods.get(id, 0.0)
		"idea": return int(armies.knows(player, id)) if armies else 0
		"gang": return _gangs(player).filter(func(c): return c.kind == id).size()
		"base": return int(not towns.makes.base(player, id).is_empty()) if towns.makes and towns.makes.exists() else 0
		"rule": return float(campaign.rules.get(id, 0.0)) if campaign else 0.0
		"way": return int(best_way(player).get("id", "") == id)
	return 0.0


## The number in a condition, which can be the name of another fact.
func _number(much: Variant, player: int) -> float:
	return fact(much, player) if much is String else float(much)


func _fits(name_of: String, much: Variant, player: int) -> bool:
	var now := fact(name_of, player)
	if much is Array:
		return now >= _number(much[0], player) and now <= _number(much[1], player)
	return now >= _number(much, player) - 0.0001


func holds(some: Dictionary, player: int) -> bool:
	return some.keys().all(func(key): return _fits(key, some[key], player))


# --- What to do next -----------------------------------------------------------------------

## The goals a nation reached on this island, by id. They are saved with its town.
func reached(player: int) -> Array:
	var t := towns.towns[player]
	if not t.has("goals"):
		t.goals = []
	return t.goals


## Notes the goals that were reached since the last time and returns them. Goals with "again" come back whenever they
## are no longer met, so nobody notes those.
func look(player: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var mine := reached(player)
	for g in goals:
		if not g.get("again", false) and not mine.has(g.id) and holds(g.done, player):
			mine.append(g.id)
			out.append(g)
	return out


## What a nation could do now, the most pressing first.
func open(player: int, most := 99) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var mine := reached(player)
	for g in goals:
		if out.size() >= most:
			break
		if not mine.has(g.id) and holds(g.get("when", {}), player) and not holds(g.done, player):
			out.append(g)
	return out


## How far a goal is: { now, of, time } of the first number that is still missing. of is 0 if there is nothing to count.
func count(g: Dictionary, player: int) -> Dictionary:
	for key: String in g.done:
		if g.done[key] is Array or _fits(key, g.done[key], player):
			continue
		return {"now": fact(key, player), "of": _number(g.done[key], player), "time": key.ends_with("_seconds")}
	return {"now": 0.0, "of": 0.0, "time": false}


## The words of a goal or a way with the numbers in them. {folk} is a fact, {min:rule:reset_seconds} one in minutes,
## {name:camp} a building and {rival} the number of the nation that is closest to winning.
func words(text: String, player: int) -> String:
	var out := ""
	var rest := text
	while rest.contains("{") and rest.find("}") > rest.find("{"):
		var from := rest.find("{")
		var to := rest.find("}")
		out += rest.left(from) + _word(rest.substr(from + 1, to - from - 1), player)
		rest = rest.substr(to + 1)
	return out + rest


func _word(key: String, player: int) -> String:
	if key == "rival":
		return str(danger(player).player + 1)
	if key.begins_with("name:"):
		return towns.kinds.get(key.trim_prefix("name:"), {}).get("name", "")
	if key.begins_with("min:"):
		return str(roundi(fact(key.trim_prefix("min:"), player) / 60.0))
	return str(int(fact(key, player)))


# --- Ways to win ---------------------------------------------------------------------------

## The parts of a way that count for this nation: { fact, of, now, one }. Those that need nothing are left out.
func parts(way: Dictionary, player: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s: Dictionary in way.steps:
		var of := _number(s.of, player)
		if of > 0.0:
			out.append({"fact": s.fact, "of": of, "now": fact(s.fact, player), "one": s.get("one", "")})
	return out


## How far a nation is on a way to win, from 0 to 1. The later steps only count as much as the first one is done, so an
## ember alone does not make a camp half a city.
func far(way: Dictionary, player: int) -> float:
	var some := parts(way, player)
	if some.is_empty():
		return 0.0
	var first := clampf(some[0].now / some[0].of, 0.0, 1.0)
	var out := first
	for s in some.slice(1):
		out += clampf(s.now / s.of, 0.0, 1.0) * first
	return out / some.size()


## What a nation still needs on a way to win, such as "1 of 3" or "2:30 of 12:00".
func standing(way: Dictionary, player: int) -> String:
	for s in parts(way, player):
		if s.now < s.of:
			return amount(s.now, s.of, s.fact.ends_with("_seconds"), s.one)
	return "Complete"


static func amount(now: float, of: float, time: bool, one := "") -> String:
	if time:
		return "%d:%02d of %d:%02d" % [int(now) / 60, int(now) % 60, int(of) / 60, int(of) % 60]
	return "%d of %d%s" % [int(now), int(of), " " + one if one != "" else ""]


## The way a nation is furthest on, or {}.
func best_way(player: int) -> Dictionary:
	var best := {}
	var most := -1.0
	for w in ways:
		var much := far(w, player)
		if much > most and not parts(w, player).is_empty():
			most = much
			best = w
	return best


## The other nation that is furthest on a way, as far as everybody can see: { player, far }. player is -1 if there is
## nothing to see. Below "seen" only a spy would know. With "threat" only nations count that can win the island.
func rival(way: Dictionary, player: int, threat := false) -> Dictionary:
	var out := {"player": -1, "far": 0.0}
	for t in towns.towns:
		if t.player == player or t.has("rebel") or (threat and campaign and not campaign.can_win(t.player)):
			continue
		var much := far(way, t.player)
		if much > out.far and much >= float(way.get("seen", 0.0)):
			out = {"player": t.player, "far": much}
	return out


## The other nation that is closest to winning, on any way.
func danger(player: int) -> Dictionary:
	var out := {"player": -1, "far": 0.0}
	for w in ways:
		var one := rival(w, player, true)
		if one.far > out.far:
			out = one
	return out


## Where a goal happens on the map, or NOWHERE.
func place(g: Dictionary, player: int) -> Vector2:
	var name_of: String = g.get("show", "")
	return places[name_of].call(player) if places.has(name_of) else NOWHERE
