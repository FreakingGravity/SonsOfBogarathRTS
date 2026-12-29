@tool
class_name WGGuild
extends RefCounted
## The Guild Hall: who leads which army, who is off duty, and what an army thinks of its commander. WGArmies holds it.
##
## Picking a commander makes an army: raise() takes a goblin of the town and gives it an army of its own, with all slots
## free. An army without a commander can't train gangs or march until somebody takes over with appoint(), and one that has
## no gangs either is gone. Gangs grow loyal to whoever leads them, in time and in battles. Whoever takes a commander away with
## relieve() may lose some of those gangs, or all of them together with the commander, who then founds a small nation.
##
## outlook() lists everything that can come of it with its chance, so nobody is taken by surprise. Nothing else can
## happen. A loyalty is the "bond" of a gang, from 0 to 1, to the goblin with the number "to".

## A nation split off: them is its number, from whom it came, cards the numbers of the gangs that went along.
signal split(them: int, player: int, cards: Array)
## what is "rebels" (they are nation them now), "left" (gangs walked out) or "stayed". at is the place in cells.
signal told(player: int, what: String, them: int, gangs: int, at: Vector2)

## The two ways to take a commander away.
const HOW: PackedStringArray = ["rest", "retire"]

var rules := {}
var towns: WGTowns
var armies: WGArmies:
	get: return _armies.get_ref()

# Weak, because the armies hold on to this.
var _armies: WeakRef


func _init(of: WGArmies, tables: WGTables) -> void:
	_armies = weakref(of)
	towns = of.towns
	rules = tables.commander
	for t in towns.towns:
		settle_in(t)


## Gives a nation everything this needs. What older saves lack is made up: armies with gangs in them get a commander,
## and everybody a name.
func settle_in(t: Dictionary) -> void:
	if not t.war.has("bench"):
		t.war.bench = []
	for a: Dictionary in t.war.armies:
		if not a.has("chief"):
			a.chief = {} if a.cards.is_empty() or not exists() else towns.person(t, WGTowns.take_id(t))
		for c: Dictionary in a.cards:
			if not c.has("who"):
				c.who = towns.person(t, WGTowns.take_id(t))
	if not t.war.armies.all(func(a): return a.has("n")):
		# Before armies came with their commanders, every nation had a few empty ones.
		for i in t.war.armies.size():
			t.war.armies[i].n = i
		tidy(t)
	var s: Dictionary = t.war.get("spy", {})
	if not s.is_empty() and not s.has("who"):
		s.who = towns.person(t, WGTowns.take_id(t))


## False when the tables have no commanders. Then every army leads itself.
func exists() -> bool:
	return not rules.is_empty()


# --- Looking things up ---------------------------------------------------------------------

## The finished Guild Hall of a nation, or {}.
func hall(player: int) -> Dictionary:
	return armies._house(player, "muster")


func bench(player: int) -> Array:
	return towns.towns[player].war.bench


## Everybody in a nation: { who, post, army }. post is "folk", "gang", "spy", "chief" or "bench", and army the number
## of their army or -1. Gangs also have card.
func everybody(player: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t := towns.towns[player]
	for a: Dictionary in t.war.armies:
		if not a.chief.is_empty():
			out.append({"who": a.chief, "post": "chief", "army": a.id})
	for who: Dictionary in t.war.bench:
		out.append({"who": who, "post": "bench", "army": -1})
	for a: Dictionary in t.war.armies:
		for c: Dictionary in a.cards:
			if c.has("who"):
				out.append({"who": c.who, "post": "gang", "army": a.id, "card": c})
	if t.war.get("spy", {}).has("who"):
		out.append({"who": t.war.spy.who, "post": "spy", "army": -1})
	for v: Dictionary in t.folk:
		out.append({"who": v.who, "post": "folk", "army": -1})
	return out


## One of everybody() by number, or {}.
func find(player: int, id: int) -> Dictionary:
	for one in everybody(player):
		if one.who.id == id:
			return one
	return {}


## The gangs of a nation that would follow a goblin: [{ army, card }, ...].
func followers(player: int, id: int) -> Array:
	var out := []
	for a: Dictionary in armies.armies(player):
		for c: Dictionary in a.cards:
			if c.get("to", -1) == id and c.get("bond", 0.0) >= float(rules.follow):
				out.append({"army": a, "card": c})
	return out


## How loyal an army is to its commander, from 0 to 1: what its gangs feel on average.
func loyalty(a: Dictionary) -> float:
	var out := 0.0
	for c: Dictionary in a.cards:
		if not a.chief.is_empty() and c.get("to", -1) == a.chief.id:
			out += c.get("bond", 0.0)
	return out / a.cards.size() if not a.cards.is_empty() else 0.0


## A loyalty in words.
func level(much: float) -> String:
	var out := ""
	for l: Array in rules.levels:
		if much >= float(l[0]):
			out = l[1]
	return out


## By how much a goblin changes something as a commander. what is one of the numbers of a skill, such as "reach". Three
## is nothing special.
func factor(who: Dictionary, what: String) -> float:
	for skill in WGTowns.SKILLS:
		if rules.skills[skill].has(what):
			# An army that nobody leads makes do with the loudest one.
			return 1.0 + (int(who.get(skill, 1)) - 3) * float(rules.skills[skill][what])
	return 1.0


## What a commander brings into a battle, for WGBattle: { name, boon (for the chief), reach, steady }.
func lead(a: Dictionary) -> Dictionary:
	if not exists() or a.is_empty():
		return {}
	return {"name": a.chief.get("name", ""), "boon": {"health": factor(a.chief, "health"), "hurt": factor(a.chief, "hurt")}, "reach": factor(a.chief, "reach"),
		"steady": factor(a.chief, "steady")}


# --- Names ---------------------------------------------------------------------------------

## Gives a goblin a name. Without one it gets its old name back. Returns the name it has now.
func rename(player: int, id: int, name: String) -> String:
	var one := find(player, id)
	if one.is_empty():
		return ""
	var plain := ""
	for letter in name:
		plain += letter if letter.unicode_at(0) >= 32 else " "
	plain = plain.strip_edges().left(WGTowns.NAME_LONG).strip_edges()
	if plain == one.who.name:
		return plain
	one.who.own = plain != ""
	one.who.name = plain if plain != "" else towns.person(towns.towns[player], id).name
	return one.who.name


# --- Commanders ----------------------------------------------------------------------------

## Why a goblin can't take over an army, or "". An army that has a commander has to lose that one first, see replace().
func appoint_refusal(player: int, army: int, id: int, instead := false) -> String:
	var a := armies.army(player, army)
	if a.is_empty() or not exists():
		return "Unavailable."
	if hall(player).is_empty():
		return "Requires a Guild Hall."
	if not armies.is_home(player, a):
		return "That army is not at home."
	var why := _taken(player, id, army)
	if why == "" and not instead and not a.chief.is_empty():
		return "%s already commands this army." % a.chief.name
	return why


## Why a goblin has no time to command an army, or "".
func _taken(player: int, id: int, army := -1) -> String:
	var one := find(player, id)
	if one.is_empty():
		return "No goblin there."
	match one.post:
		"chief": return "Already commands this army." if one.army == army else "Already commands another army."
		"gang": return "Leads a gang. Disband the gang first."
		"spy": return "Spies can't command an army."
		"folk":
			if towns.towns[player].folk.size() <= int(armies.rules.keep_folk):
				return "Not enough goblins in your town."
	return ""


## Why a nation can't have one more army, or "". With id, also why that goblin can't command it.
func raise_refusal(player: int, id := -1) -> String:
	if not exists():
		return "Unavailable."
	if hall(player).is_empty():
		return "Requires a Guild Hall."
	if armies.armies(player).size() >= armies.most_armies(player):
		return "You can't have more than %d armies." % armies.most_armies(player) if armies.most_armies(player) > 1 else "You can't have more than one army."
	return _taken(player, id) if id >= 0 else ""


## Makes a goblin of the town, or a commander off duty, the commander of a new army. All of its slots are free. It is the
## last one in WGArmies.armies(). Returns why not, or "".
func raise(player: int, id: int) -> String:
	var why := raise_refusal(player, id) if id >= 0 else "No goblin there."
	if why == "":
		armies._add_army(towns.towns[player], _call(player, id))
	return why


## Makes a goblin of the town, or a commander off duty, the commander of an army that has none. Returns why not, or "".
func appoint(player: int, army: int, id: int) -> String:
	var why := appoint_refusal(player, army, id)
	if why == "":
		armies.army(player, army).chief = _call(player, id)
	return why


## Takes a goblin away from the town or the bench, to command an army.
func _call(player: int, id: int) -> Dictionary:
	var one := find(player, id)
	var t := towns.towns[player]
	if one.post == "bench":
		t.war.bench.erase(one.who)
	else:
		t.folk.erase(towns.villager(player, id))
	return one.who


## Why the commander of an army can't be taken away, or "". how is one of HOW. With next, that goblin takes over.
func relieve_refusal(player: int, army: int, how: String, next := -1) -> String:
	var a := armies.army(player, army)
	if a.is_empty() or a.chief.is_empty():
		return "This army has no commander."
	if hall(player).is_empty():
		return "Requires a Guild Hall."
	if not armies.is_home(player, a):
		return "That army is not at home."
	for f: Dictionary in followers(player, a.chief.id):
		if not armies.is_home(player, f.army):
			return "Some gangs loyal to %s are not at home." % a.chief.name
	if how == "rest" and bench(player).size() - int(find(player, next).get("post", "") == "bench") >= int(rules.bench):
		return "Only %d commanders can be off duty at once." % int(rules.bench)
	return appoint_refusal(player, army, next, true) if next >= 0 else ""


## Everything that can happen when the commander of an army is taken away, the worst first: { do, chance (0 to 1),
## gangs, at }. do is "defect" (the commander and all who follow leave and found a nation, at a place in cells), "shrink"
## (so many gangs leave for good) or "nothing". The chances add up to 1, and those of 0 are left out.
func outlook(player: int, army: int, how: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var a := armies.army(player, army)
	if a.is_empty() or a.chief.is_empty():
		return out
	var some := followers(player, a.chief.id)
	var defect := 0.0
	var shrink := 0.0
	var at := Vector2.INF
	if not some.is_empty():
		var much := 0.0
		for f: Dictionary in some:
			much += f.card.bond / some.size()
		var share := clampf(inverse_lerp(float(rules.follow), 1.0, much), 0.0, 1.0)
		defect = snappedf(share * float(rules[how].defect), 0.01)
		shrink = snappedf(share * float(rules[how].shrink), 0.01)
		if defect > 0.0:
			if towns.towns.filter(func(t): return t.has("rebel")).size() < int(rules.rebels.most):
				at = towns.rebel_spot(player, float(rules.rebels.near), float(rules.rebels.far))
			if at == Vector2.INF:
				# Nowhere to go. They would only walk out.
				shrink += defect
				defect = 0.0
	if defect > 0.0:
		out.append({"do": "defect", "chance": defect, "gangs": some.size(), "at": at})
	if shrink > 0.0:
		out.append({"do": "shrink", "chance": shrink, "gangs": maxi(roundi(some.size() * float(rules.shrink)), 1)})
	out.append({"do": "nothing", "chance": 1.0 - defect - shrink, "gangs": 0})
	return out


## Takes the commander of an army away: off duty ("rest"), where they wait in the Guild Hall, or for good ("retire"), back
## to work as a goblin like any other. With next, that goblin takes over. An army that is left with nobody is gone. Returns { why } if it can't be done, or
## else one of outlook(), with them (the number of the new nation) if there is one.
func relieve(player: int, army: int, how: String, next := -1) -> Dictionary:
	var why := relieve_refusal(player, army, how, next)
	if why != "":
		return {"why": why}
	var a := armies.army(player, army)
	var who: Dictionary = a.chief
	var t := towns.towns[player]
	var some := outlook(player, army, how)
	var roll := WGHash.unit(WGHash.combine(towns._world.final_seed, 9611, int(round(towns.clock / WGTowns.STEP))), player, who.id, t.war.next)
	var out := some[-1]
	for one in some:
		if roll < one.chance:
			out = one
			break
		roll -= one.chance
	out = out.duplicate()
	var follow := followers(player, who.id)
	a.chief = {}
	var spot: Vector2 = a.at
	match out.do:
		"defect":
			out.them = _split(t, a, who, follow, out.at)
			spot = out.at
		"shrink":
			# Those who liked the commander most.
			follow.sort_custom(func(x, y): return x.card.bond > y.card.bond if x.card.bond != y.card.bond else x.card.id < y.card.id)
			for f: Dictionary in follow.slice(0, out.gangs):
				f.army.cards.erase(f.card)
	for b: Dictionary in t.war.armies:
		for c: Dictionary in b.cards:
			if c.get("to", -1) == who.id:
				c.to = -1
				c.bond = 0.0
	if out.do != "defect":
		if how == "rest":
			t.war.bench.append(who)
		else:
			towns._add_villager(t, t.folk.size(), who)
	if next >= 0:
		appoint(player, army, next)
	tidy(t)
	told.emit(player, {"defect": "rebels", "shrink": "left", "nothing": "stayed"}[out.do], out.get("them", -1), out.gangs, spot)
	return out


## An army that has neither a commander nor a gang is no army any more.
func tidy(t: Dictionary) -> void:
	if exists():
		t.war.armies = t.war.armies.filter(func(a): return a.busy >= 0 or not a.chief.is_empty() or not a.cards.is_empty())


## Sends a commander who is off duty back to work. Nobody minds. Returns why not, or "".
func send_to_work(player: int, id: int) -> String:
	var one := find(player, id)
	if one.get("post", "") != "bench":
		return "No goblin there."
	var t := towns.towns[player]
	t.war.bench.erase(one.who)
	towns._add_villager(t, t.folk.size(), one.who)
	return ""


## Founds a nation with a commander and all who follow. Returns its number.
func _split(t: Dictionary, a: Dictionary, who: Dictionary, follow: Array, at: Vector2) -> int:
	var made := towns.add_rebels(t.player, at, rules.rebels)
	armies.settle_in(made, 1)
	made.war.next = t.war.next
	made.war.rest = float(rules.rebels.rest_seconds)
	made.war.spy_rest = INF
	var own: Dictionary = made.war.armies[0]
	own.chief = who
	for f: Dictionary in follow:
		f.army.cards.erase(f.card)
		own.cards.append(f.card)
	# They walk there with everything they have, and nobody stops them.
	own.at = a.at
	own.was = a.at
	own.runs = true
	armies._set_out(made, own)
	split.emit(made.player, t.player, own.cards.map(func(c): return c.id))
	towns.happened.emit(made.player, "placed", made.buildings[0].id)
	return made.player


# --- Time ----------------------------------------------------------------------------------

## Gangs get used to whoever leads them, and slowly forget the one before.
func step(t: Dictionary) -> void:
	if not exists():
		return
	for a: Dictionary in t.war.armies:
		if a.chief.is_empty():
			continue
		var more := WGTowns.STEP * factor(a.chief, "bond") / float(rules.bond_seconds)
		for c: Dictionary in a.cards:
			if c.done >= 1.0:
				_bind(c, a.chief, more)


## After a battle: what it did to the loyalty of an army and the record of its commander.
func fought(a: Dictionary, won: bool, kills: int) -> void:
	if not exists() or a.chief.is_empty():
		return
	a.chief.fought += 1
	a.chief.won += int(won)
	a.chief.kills += kills
	for c: Dictionary in a.cards:
		_bind(c, a.chief, float(rules.bond_win if won else rules.bond_fight))


func _bind(c: Dictionary, who: Dictionary, more: float) -> void:
	var bond: float = c.get("bond", 0.0)
	if c.get("to", -1) != who.id:
		bond -= more * 2.0
		if bond > 0.0:
			c.bond = bond
			return
		c.to = who.id
		bond = 0.0
	c.bond = minf(bond + more, 1.0)


# --- Nations that run themselves -----------------------------------------------------------

## Finds a commander for an army that has none.
func pick(player: int, army: int) -> bool:
	var id := best(player)
	return id >= 0 and appoint(player, army, id) == ""


## The number of the best commander among those off duty and the goblins in the town, or -1.
func best(player: int) -> int:
	var out := -1
	var most := -1
	for one in everybody(player):
		if not one.post in ["folk", "bench"]:
			continue
		var worth := 10 * int(one.post == "bench")
		for skill in WGTowns.SKILLS:
			worth += int(one.who[skill])
		if worth > most:
			most = worth
			out = one.who.id
	return out
