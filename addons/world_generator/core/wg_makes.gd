@tool
class_name WGMakes
extends RefCounted
## What a nation lives in, works with and fights with. It works like the creatures: every nation has one base for its
## homes, one for its tools and one for its weapons, and pieces that change them. A base says which slots it has.
##
## The world opens the pieces. When a world card changes the land of a nation, it may take one of the pieces that answer
## it, so nations that were hit by different things grow apart. Nobody learns from what happened to others, see touched(),
## or learns what is no use to them, see suits(): under the sea there are no stilts, and who can swim needs no raft. All ages up to the current one add their bases to the pool.
##
## A world card also brings woes to the land it covers: cold, blight and drought slow the work there, and a flood turns
## what stands in it into ruins. Ruins can be rebuilt for a share of the price once the water is gone, and the land right
## around a hearth stays dry, so nobody is ever out of the game.
##
## Nothing is rolled by chance. All numbers come from 75_makes.json. What a nation has is kept in its town, as
## "makes": { home, tool, weapon ({ base, parts (by slot) }), own (pieces it has learned), offers ({ card, parts }) }.
##
## The war machines work the same way: "ride" is an animal from around the hearth, a buggy or a bike, and "siege" an
## engine. A nation has to know the idea that a body "needs". A body is paid for once and kept ("known"), and every gang
## remembers the one it was trained with. Their pieces are for sale at any time, and those that answer a world card are
## there once such a card has changed their land ("seen"). What a gang gets from all this is rig(). See 82_engines.json.

## "offer" (a world card brought pieces), "took" (learned a piece), "base" (changed one), "ruin" or "shelled" (id is the building).
signal happened(player: int, what: String, id: Variant)

const KINDS: PackedStringArray = ["home", "tool", "weapon"]
const MACHINES: PackedStringArray = ["ride", "siege"]
const ALL: PackedStringArray = ["home", "tool", "weapon", "ride", "siege"]
const SLOTS := {"home": ["foot", "wall", "roof"], "tool": ["head", "handle", "bag"], "weapon": ["head", "grip", "charm"], "ride": ["harness", "engine", "front"], "siege": ["frame", "load"]}
const DOES: PackedStringArray = ["floats", "rafts", "wades", "roars", "dazes"]
## What a base or a piece can change, by its kind.
const GIVES := {"home": ["raise"], "tool": ["food", "wood", "stone", "gather", "march"], "weapon": ["health", "pace", "hit", "hurt", "every", "steady", "range", "throw", "throw_every", "stones"],
	"ride": ["health", "pace", "hit", "hurt", "every", "steady", "trample", "range"], "siege": ["health", "pace", "hurt", "steady", "far", "splash", "load"]}
## What a machine gets from the weapons of its nation: none of their edge, but what keeps the crew alive.
const CREW: PackedStringArray = ["health", "steady"]
## Ground that counts as beside water for a weapon, in metres.
const WET := 150.0
## Places looked at around every building, to see how much of the land of a nation has changed.
const SPOTS := 24
## This many cards can wait for an answer. After that the oldest is forgotten.
const OFFERS := 2

var rules := {}
var bases := {}
var parts := {}
## World cards at work that bring a woe: { woe, at (cell), reach (cells) }. The ground of a nation that always was cold
## is home to it, and slows nobody.
var storms: Array[Dictionary] = []

var _towns: WeakRef
var _ages: PackedStringArray = []
## By biome of the world: which of the woes its ground belongs to, or "".
var _grounds: PackedStringArray = []
var _tables: WGTables
## The animals that can be ridden, by player, for the world they were looked up in.
var _region := {}
var _region_of := 0


func _init(towns: WGTowns, tables: WGTables) -> void:
	_towns = weakref(towns)
	rules = tables.makes
	_tables = tables
	for b in tables.make_bases:
		bases[b.id] = b
	for b in _mounts(tables):
		bases[b.id] = b
	for p in tables.make_parts:
		parts[p.id] = p
	for a in tables.ages:
		_ages.append(a.id)


func exists() -> bool:
	return not rules.is_empty() and not bases.is_empty()


func _t(player: int) -> Dictionary:
	return _towns.get_ref().towns[player]


## What a nation has. Whoever has nothing yet starts here.
func of(player: int) -> Dictionary:
	var t := _t(player)
	if not t.has("makes"):
		var from := t.get("rebel", -1) as int
		if from >= 0:
			t.makes = of(from).duplicate(true)
			t.makes.offers = []
		else:
			t.makes = {"own": [], "offers": []}
			for kind in KINDS:
				t.makes[kind] = {"base": rules.get("start", {}).get(kind, ""), "parts": {}}
	if not t.makes.has("seen"):
		# Older saves don't have machines yet.
		t.makes.seen = []
		for kind in MACHINES:
			t.makes[kind] = {"base": "", "parts": {}, "known": []}
	return t.makes


func base(player: int, kind: String) -> Dictionary:
	return bases.get(of(player)[kind].base, {}) if exists() else {}


## The bases a nation can choose from: those of its own age and of all before. Machines also need the idea behind them,
## and a mount has to live around the hearth, so ask for a player there.
func pool(kind: String, player := -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var now: int = _towns.get_ref().age_of(player) if player >= 0 else _towns.get_ref().age
	for id: String in bases:
		if bases[id].for == kind and _ages.find(bases[id].get("age", "")) <= now and (not kind in MACHINES or _open_to(player, bases[id])):
			out.append(bases[id])
	return out


func _open_to(player: int, b: Dictionary) -> bool:
	if player < 0:
		return true
	if b.get("needs", "") != "" and not knows(player, b.needs):
		return false
	# Whoever rides one already keeps it, wherever the boat goes.
	return not b.has("animal") or b.id in of(player).ride.known or b.animal in region(player)


func knows(player: int, idea: String) -> bool:
	return float(_t(player).get("war", {}).get("ideas", {}).get(idea, 0.0)) >= 1.0


## The pieces at work, of one kind or of all.
func fitted(player: int, kind := "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not exists():
		return out
	var m := of(player)
	for k in ALL:
		if kind == "" or kind == k:
			for slot: String in m[k].parts:
				if parts.has(m[k].parts[slot]) and _at_home(player, m[k].parts[slot]):
					out.append(parts[m[k].parts[slot]])
	return out


## Whether some piece at work does a thing, such as "floats".
func does(player: int, what: String) -> bool:
	return fitted(player).any(func(p): return what in p.get("does", []))


## How much the base and the pieces of a kind change something, on some ground. 1 is nothing.
func gain(player: int, kind: String, what: String, grounds: PackedStringArray = []) -> float:
	if not exists():
		return 1.0
	var out := float(base(player, kind).get("gives", {}).get(what, 1.0))
	for p in fitted(player, kind):
		var much := float(p.get("gives", {}).get(what, 1.0))
		for g in grounds:
			much = maxf(much, float(p.get("on", {}).get(g, {}).get(what, 1.0)))
		out *= much
	return out


## What the weapons of a nation do for its gangs in a battle at a place, like the boon of a rare item.
func boon(player: int, cell: Vector2) -> Dictionary:
	var out := {}
	if exists():
		var here := grounds_at(cell)
		for what: String in GIVES.weapon:
			var much := gain(player, "weapon", what, here)
			if much != 1.0:
				out[what] = much
	return out


# --- Machines ------------------------------------------------------------------------------

## One base for every wild animal, with a rig that comes from its speed, its toughness and its size.
static func _mounts(tables: WGTables) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var how: Dictionary = tables.makes.get("mount", {})
	if how.is_empty():
		return out
	var book := WGCreatures.new(null, tables)
	for a in tables.animals:
		var made := book.make(a.id, [])
		if made.is_empty():
			continue
		var t: Dictionary = made.traits
		var size := clampf(made.size, 2.0, 3.6)
		var rig: Dictionary = how.rig.duplicate(true)
		rig.name = "%s Riders" % a.name
		rig.pace = snappedf(float(how.pace[0]) + float(how.pace[1]) * float(t.speed), 0.1)
		rig.health = snappedf(float(how.health[0]) + float(how.health[1]) * size * float(t.toughness), 0.1)
		rig.hurt = snappedf(float(rig.hurt) * sqrt(float(t.strength)), 0.01)
		rig.march = snappedf(float(how.march[0]) + float(how.march[1]) * float(t.speed), 0.01)
		rig.mount = {"id": a.id, "larger": float(how.size) * size / float(made.size)}
		if size >= 3.0:
			# Fewer of the large ones, so that they stay in their lane.
			rig.folk = int(rig.folk) - 1
			rig.gap = 24
		if made.moves.has("air"):
			rig.flies = true
		out.append({"id": "mount_" + str(a.id), "for": "ride", "age": how.get("age", "stone"), "needs": how.get("needs", ""), "name": a.name, "text": a.text, "animal": a.id,
			"rule": "Your goblins ride it and gain its speed and toughness: %s. Takes a harness and a front." % _worth(tables, rig),
			"slots": how.slots, "cost": how.cost, "color": str(a.get("paint", {}).get("main", "#8a6a48")), "rig": rig})
	return out


## How much faster and tougher riders are than somebody on foot, in words.
static func _worth(tables: WGTables, rig: Dictionary) -> String:
	for g in tables.gangs:
		if g.id == "clubs":
			var out: PackedStringArray = []
			for one: Array in [["pace", "%d%% faster", "%d%% slower"], ["health", "%d%% tougher", "%d%% frailer"]]:
				var by := roundi((float(rig[one[0]]) / float(g[one[0]]) - 1.0) * 100.0)
				out.append(one[1 if by >= 0 else 2] % absi(by))
			return " and ".join(out) + (", and it flies" if rig.get("flies", false) else "")
	return "speed %s, health %s" % [rig.pace, rig.health]


## The animals that live in the region of a nation, the closest first. They are those of the herds on the map.
func region(player: int) -> PackedStringArray:
	var towns: WGTowns = _towns.get_ref()
	var world: WGWorld = towns._world
	if world == null or not rules.has("mount"):
		return []
	if _region_of != world.get_instance_id():
		_region_of = world.get_instance_id()
		_region.clear()
		var wild := WGCreatures.new(world, _tables)
		for t in towns.towns:
			var at: Vector2 = t.buildings[0].at
			var layer := WGWorld.layer_of(t.home)
			var some: Array = wild.herds.filter(func(h): return h.layer == layer and (h.home in ["sea", "flooded"]) == (t.home == "sea"))
			var far := {}
			for h: Dictionary in some:
				far[h.id] = h.cell.distance_to(at) * world.cell_meters()
			some.sort_custom(func(a, b): return far[a.id] < far[b.id])
			var out: PackedStringArray = []
			for h: Dictionary in some:
				# Nobody has to walk: the closest herd counts, wherever it is.
				if not h.animal in out and out.size() < int(rules.mount.most) and (out.is_empty() or far[h.id] < float(rules.mount.near)):
					out.append(h.animal)
			_region[t.player] = out
	if not _region.has(player):
		# A nation that split off knows the animals of the one it left.
		var from := _t(player).get("rebel", -1) as int
		_region[player] = region(from) if from >= 0 else PackedStringArray()
	return _region[player]


## What a gang on a machine is like, for WGBattle: the rules of its body times the pieces of the nation, on some ground.
func rig(player: int, body: String, grounds: PackedStringArray = []) -> Dictionary:
	if not bases.has(body) or not bases[body].has("rig"):
		return {}
	var b: Dictionary = bases[body]
	var out: Dictionary = b.rig.duplicate(true)
	out.body = body
	out.parts = []
	var mine: Dictionary = of(player)[b.for].parts
	for slot: String in b.slots:
		var id: String = mine.get(slot, _drive() if slot == "engine" else "")
		if not parts.has(id):
			continue
		var p: Dictionary = parts[id]
		out.parts.append(id)
		for what: String in GIVES[b.for]:
			var much := float(p.get("gives", {}).get(what, 1.0))
			for g in grounds:
				much = maxf(much, float(p.get("on", {}).get(g, {}).get(what, 1.0))) if what != "load" else minf(much, float(p.get("on", {}).get(g, {}).get(what, 1.0)))
			if out.has(what):
				out[what] = float(out[what]) * much
		for d: String in p.get("does", []):
			out[d] = true
	return out


## The piece that every vehicle begins with.
func _drive() -> String:
	for id: String in parts:
		if parts[id].get("start", false):
			return id
	return ""


## The pieces for a machine that a nation can have: those it owns, and those for sale.
func shelf(player: int, kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in parts:
		if parts[id].for == kind and (id in of(player).own or suits(player, id) and _for_sale(player, id)):
			out.append(parts[id])
	return out


func _for_sale(player: int, id: String) -> bool:
	var p: Dictionary = parts[id]
	return p.for in MACHINES and (p.from.is_empty() or p.from.any(func(card): return card in of(player).seen))


# --- Prices --------------------------------------------------------------------------------

func _short(player: int, cost: Dictionary) -> String:
	return _towns.get_ref().short_of(player, cost)


func _pay(player: int, cost: Dictionary) -> void:
	_towns.get_ref().pay(player, cost)


# --- Choosing ------------------------------------------------------------------------------

func base_refusal(player: int, id: String) -> String:
	if not bases.has(id) or not bases[id] in pool(bases[id].for, player):
		return "Unavailable."
	if of(player)[bases[id].for].base == id:
		return "Already in use."
	return _short(player, price(player, id))


## What a base or a piece costs a nation. Machines are paid for once.
func price(player: int, id: String) -> Dictionary:
	if bases.has(id):
		return {} if id in of(player)[bases[id].for].get("known", []) else bases[id].cost
	return {} if id in of(player).own else parts[id].cost


## Changes the base of a kind. Pieces that have no slot on the new one are put away, not lost.
func take_base(player: int, id: String) -> String:
	var why := base_refusal(player, id)
	if why != "":
		return why
	_pay(player, price(player, id))
	var mine: Dictionary = of(player)[bases[id].for]
	mine.base = id
	if mine.has("known") and not id in mine.known:
		mine.known.append(id)
	for slot: String in mine.parts.keys():
		if not slot in bases[id].slots:
			mine.parts.erase(slot)
	if "engine" in bases[id].slots and not mine.parts.has("engine") and _drive() != "":
		mine.parts.engine = _drive()
		if not _drive() in of(player).own:
			of(player).own.append(_drive())
	happened.emit(player, "base", id)
	return ""


## Whether a world card offers a piece to a nation right now.
func offered(player: int, id: String) -> bool:
	return of(player).offers.any(func(o): return id in o.parts)


## Why a piece can't go on, or "".
func fit_refusal(player: int, id: String) -> String:
	if not parts.has(id):
		return "Unavailable."
	var p: Dictionary = parts[id]
	var m := of(player)
	if not id in m.own and not suits(player, id):
		return "No use to your people."
	if not id in m.own and not offered(player, id) and not _for_sale(player, id):
		return "Not discovered yet."
	if m[p.for].parts.get(p.slot, "") == id:
		return "Already in use."
	var b := base(player, p.for)
	if b.is_empty():
		return "Choose a %s for it first." % {"ride": "mount or a vehicle", "siege": "siege engine"}.get(p.for, p.for)
	if not p.slot in b.slots:
		return "The %s has no %s slot." % [b.name, p.slot]
	return "" if id in m.own else _short(player, p.cost)


## Puts a piece on. The first time it is paid for, and the others that the same card brought are gone.
func fit(player: int, id: String) -> String:
	var why := fit_refusal(player, id)
	if why != "":
		return why
	var p: Dictionary = parts[id]
	var m := of(player)
	if not id in m.own:
		_pay(player, p.cost)
		m.own.append(id)
		for o: Dictionary in m.offers.duplicate():
			if id in o.parts:
				if o.get("round", 0) > 0:
					m.had = o.round
				m.offers.erase(o)
				break
	m[p.for].parts[p.slot] = id
	happened.emit(player, "took", id)
	return ""


# --- Learning ------------------------------------------------------------------------------

## Whether a piece makes sense where a nation lives.
func _at_home(player: int, id: String) -> bool:
	return _t(player).home in parts[id].get("homes", [_t(player).home])


## Whether a piece is of any use to a nation, for where it lives and for how its people get around.
func suits(player: int, id: String) -> bool:
	var ways: Array = _towns.get_ref().nature(player).get("ways", [])
	return _at_home(player, id) and not parts[id].get("unless", []).any(func(way): return way in ways)


## Whether a world card can ever change the place where a nation lives. Rain and snow mean nothing on the seabed, and
## the sea never runs dry, but it can freeze. Weather doesn't get into the caves.
func can_reach(player: int, card: String) -> bool:
	var c: Dictionary = {}
	for one in _tables.cards:
		if one.id == card:
			c = one
	var home: String = _t(player).home
	if (c.get("where", "land") in ["cave", "flooded_cave"]) != (home == "deep"):
		return false
	var wet := func(id: String) -> bool: return id in ["ocean", "deep_ocean"] or _tables.biomes.any(func(b): return b.id == id and b.zone in ["ocean", "deep_ocean"])
	return home != "sea" or c.get("effects", []).any(func(e): return e.do != "water" and (e.do != "turn" or e.biomes.keys().any(wet)))


## The pieces that a world card can teach a nation.
func lessons(player: int, card: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not can_reach(player, card):
		return out
	for id: String in parts:
		if card in parts[id].from and suits(player, id):
			out.append(parts[id])
	return out


## Whether a card has changed the land of a nation: one of its buildings, or more than a sliver of the rest. Call this
## once the card is on the map. base is the world without any cards.
func touched(player: int, play: Dictionary, base: WGWorld) -> bool:
	var towns: WGTowns = _towns.get_ref()
	var t := _t(player)
	if play.layer != WGWorld.layer_of(t.home):
		return false
	var before := base.ground(t.home)
	var now := towns._world.ground(t.home)
	var m := now.cell_meters()
	var at: Vector2 = play.at * now.size
	# The edge of a card is ragged.
	var reach := WGEffects.reach(play) * 1.18 / m
	for b: Dictionary in t.buildings:
		if b.at.distance_to(at) < reach and _changed(play, before, now, b.at, t.home):
			return true
	var need := maxf(t.buildings.size() * SPOTS * float(rules.get("touch_share", 0.05)), 1.0)
	var hit := 0
	for b: Dictionary in t.buildings:
		var wide := float(towns.kinds[b.kind].get("border", 1.0)) / m
		if b.done < 1.0 or b.at.distance_to(at) > reach + wide:
			continue
		for i in SPOTS:
			var cell: Vector2 = b.at + Vector2.from_angle(i * 2.4) * wide * sqrt((i + 0.5) / SPOTS)
			if cell.distance_to(at) < reach and _changed(play, before, now, cell, t.home) and towns.owner_at(cell, t.home) == player:
				hit += 1
				if hit >= need:
					return true
	return false


## Whether a card has changed a place where the people of a home live. For those in the sea that is only the sea.
func _changed(play: Dictionary, before: WGWorld, now: WGWorld, cell: Vector2, home: String) -> bool:
	var c := Vector2i(cell.floor())
	if not Rect2i(0, 0, now.size, now.size).has_point(c):
		return false
	var i := now.index(c)
	if (before.water[i] == WGWorld.Water.OCEAN) != (home == "sea"):
		return false
	var was_dry := before.water[i] in [WGWorld.Water.NONE, WGWorld.Water.FORD]
	var dry := now.water[i] in [WGWorld.Water.NONE, WGWorld.Water.FORD]
	for e: Dictionary in play.effects:
		match str(e.do):
			"water":
				if was_dry != dry and dry == (float(e.metres) < 0.0):
					return true
			"freeze":
				if not now.ice.is_empty() and now.ice[i]:
					return true
			"biome", "turn":
				var is_now: String = now.biomes[now.biome[i]].id
				if is_now != before.biomes[before.biome[i]].id and (is_now == e.get("biome", "") or is_now in e.get("biomes", {}).values()):
					return true
			_:
				if absf(now.height[i] - before.height[i]) > 0.5:
					return true
	return false


## Takes away what an older save has learned and makes no sense where its people live, and gives back what it cost.
func tidy() -> void:
	if not exists():
		return
	for t: Dictionary in _towns.get_ref().towns:
		if not t.has("makes"):
			continue
		var m := of(t.player)
		for id: String in m.own.duplicate():
			if not parts.has(id) or _at_home(t.player, id):
				continue
			m.own.erase(id)
			var mine: Dictionary = m[parts[id].for].parts
			if mine.get(parts[id].slot, "") == id:
				mine.erase(parts[id].slot)
			for good: String in parts[id].cost:
				t.goods[good] = t.goods.get(good, 0.0) + float(parts[id].cost[good])
		for o: Dictionary in m.offers.duplicate():
			o.parts = o.parts.filter(func(id): return parts.has(id) and _at_home(t.player, id))
			if o.parts.is_empty():
				m.offers.erase(o)


## A world card has landed: every nation whose land it changed may take one of the pieces that answer it. The cards of
## one round share one offer, even when they land minutes apart, so that nobody learns everything. round counts from 1
## over all islands, and is 0 for a card outside the rounds, such as an omen. Without a play and the world before it, the
## card counts as having reached everybody.
func offer(card: String, round := 0, play := {}, base: WGWorld = null) -> void:
	if not exists():
		return
	for t: Dictionary in _towns.get_ref().towns:
		if play and base and not touched(t.player, play, base):
			continue
		var m := of(t.player)
		if not card in m.seen:
			m.seen.append(card)
		if round > 0 and m.get("had", 0) == round:
			continue
		var some: Array = parts.keys().filter(func(id): return card in parts[id].from and not id in m.own and not parts[id].for in MACHINES and suits(t.player, id))
		if some.is_empty() or m.offers.any(func(o): return some.any(func(id): return id in o.parts)):
			continue
		var now: float = _towns.get_ref().clock
		var same: Array = m.offers.filter(func(o): return round > 0 and o.get("round", 0) == round)
		if same:
			same[0].parts = same[0].parts + some
			same[0].at = now
			happened.emit(t.player, "offer", card)
			continue
		m.offers.append({"card": card, "parts": some, "at": now, "round": round})
		# Nobody waits forever for an answer.
		if m.offers.size() > OFFERS:
			m.offers.pop_front()
		happened.emit(t.player, "offer", card)


# --- The land ------------------------------------------------------------------------------

## Call this after the world changed, with the cards at work.
func look(world: WGWorld, plays: Array) -> void:
	_grounds.clear()
	for b in world.biomes:
		var found := ""
		for woe: String in rules.get("woes", {}):
			if b.id in rules.woes[woe].biomes:
				found = woe
		_grounds.append(found)
	storms.clear()
	for p: Dictionary in plays:
		for woe: String in rules.get("woes", {}):
			if p.layer < 0 and p.card in rules.woes[woe].cards:
				storms.append({"woe": woe, "at": p.at * world.size, "reach": WGEffects.reach(p) / world.cell_meters()})
	_drown(world)


## What sort of ground a place is: some of the woes, and "wet" beside water.
func grounds_at(cell: Vector2) -> PackedStringArray:
	var out: PackedStringArray = []
	var world: WGWorld = _towns.get_ref()._world
	if world == null or _grounds.is_empty() or cell.x < 0.0:
		return out
	var here := ground(cell)
	if here != "":
		out.append(here)
	var r := WET / world.cell_meters()
	for i in 17:
		var spot := cell + (Vector2.from_angle(i * TAU / 8.0) * r * (0.5 if i < 8 else 1.0) if i < 16 else Vector2.ZERO)
		if world.water[world.index(Vector2i(spot.floor()).clamp(Vector2i.ZERO, Vector2i.ONE * (world.size - 1)))] != WGWorld.Water.NONE:
			out.append("wet")
			break
	return out


func ground(cell: Vector2) -> String:
	var world: WGWorld = _towns.get_ref()._world
	var at := Vector2i(cell.floor()).clamp(Vector2i.ZERO, Vector2i.ONE * (world.size - 1))
	var b := world.biome[world.index(at)]
	return _grounds[b] if b < _grounds.size() else ""


## The woe that a world card brought to a place, or "".
func woe_at(cell: Vector2) -> String:
	for s in storms:
		if cell.distance_to(s.at) < s.reach and ground(cell) == s.woe:
			return s.woe
	return ""


## The woe at the hearth of a nation, or "".
func woe(player: int) -> String:
	return woe_at(_towns.get_ref().hearth(player).at) if not storms.is_empty() and _t(player).home == "land" else ""


## Whether a piece of a kind keeps a woe away.
func proof(player: int, kind: String, against: String) -> bool:
	return fitted(player, kind).any(func(p): return against in p.get("proof", []))


## How fast somebody gathers a good at a place, or tends a patch there ("farm").
func pace(player: int, good: String, cell: Vector2, farm := false) -> float:
	if not exists():
		return 1.0
	var out := gain(player, "tool", good, PackedStringArray([ground(cell)]) if not _grounds.is_empty() else PackedStringArray()) * gain(player, "tool", "gather")
	if storms.is_empty() or _t(player).home != "land":
		return out
	var bad := woe_at(cell)
	if bad != "" and not proof(player, "home" if farm else "tool", bad):
		out *= float(rules.woes[bad]["farm" if farm else "gather"])
	return out


## How fast new goblins come.
func growth(player: int) -> float:
	var bad := woe(player) if exists() else ""
	return 1.0 if bad == "" or proof(player, "home", bad) else float(rules.woes[bad].grow)


# --- Floods and ruins ----------------------------------------------------------------------

## Whether a building stands in water that was not there when it was built.
func drowned(t: Dictionary, b: Dictionary) -> bool:
	if t.home != "land":
		return false
	var world: WGWorld = _towns.get_ref()._world
	return not world.water[world.index(Vector2i(b.at.floor()))] in [WGWorld.Water.NONE, WGWorld.Water.FORD]


## Turns what stands in the water into ruins, and brings everybody who stood there to dry land.
func _drown(world: WGWorld) -> void:
	var towns: WGTowns = _towns.get_ref()
	if not exists():
		return
	for t in towns.towns:
		if t.home != "land":
			continue
		if not does(t.player, "floats"):
			for b: Dictionary in t.buildings.slice(1):
				if not b.get("ruin", false) and drowned(t, b):
					wreck(t.player, b, "ruin")
		for v: Dictionary in t.folk:
			if v.phase != "held" and not towns._stands(t.home, v.at) and towns.nature(t.player).get("ways", []).is_empty():
				v.at = towns._beside(t, t.buildings[0], v.id)
				v.was = v.at
				towns._begin(t, v)


## Turns a building into a ruin. how is what happened tells: "ruin" for water, "shelled" for a star.
func wreck(player: int, b: Dictionary, how: String) -> void:
	b.ruin = true
	b.done = 0.0
	_towns.get_ref().leave(_t(player), b.id)
	happened.emit(player, how, b.id)


## What it costs to put a ruin up again.
func ruin_price(player: int, b: Dictionary) -> Dictionary:
	var out := {}
	var cost: Dictionary = _towns.get_ref().cost_of(player, b.kind)
	for good: String in cost:
		out[good] = ceilf(float(cost[good]) * float(rules.ruin_share))
	return out


func ruin_refusal(player: int, b: Dictionary) -> String:
	if drowned(_t(player), b) and not does(player, "floats"):
		return "Flooded. Wait for the water to fall, or build on stilts."
	return _short(player, ruin_price(player, b))


## Pays for a ruin, so that it can be built up again. Returns why not, or "".
func clear_ruin(player: int, b: Dictionary) -> String:
	if not b.get("ruin", false):
		return ""
	var why := ruin_refusal(player, b)
	if why == "":
		_pay(player, ruin_price(player, b))
		b.erase("ruin")
	return why


# --- Nations that run themselves -----------------------------------------------------------

## One decision: an answer to what the world did, or a base that fits.
func think(player: int) -> void:
	if not exists():
		return
	var m := of(player)
	var rich := func(cost: Dictionary) -> bool:
		return cost.keys().all(func(good): return _t(player).goods.get(good, 0.0) >= float(cost[good]) * (1.0 if good in WGTowns.RARE else 1.5))
	var bad := woe(player)
	for o: Dictionary in m.offers:
		var best := ""
		var most := -INF
		for id: String in o.parts:
			if fit_refusal(player, id) != "" or not rich.call(parts[id].cost):
				continue
			var worth := WGHash.unit(_salt(player), 9701, id.hash())
			worth += 0.6 if KINDS[_turn(player, o.card.hash()) % 3] == parts[id].for else 0.0
			worth += 2.0 if bad in parts[id].get("proof", []) and bad != "" else 0.0
			worth += 2.0 if "floats" in parts[id].get("does", []) and _t(player).buildings.any(func(b): return b.get("ruin", false)) else 0.0
			# It would rather fill an empty slot than put away what it has.
			worth -= 0.6 if m[parts[id].for].parts.has(parts[id].slot) else 0.0
			if worth > most:
				most = worth
				best = id
		if best != "":
			fit(player, best)
			return
		if _make_room(player, o, rich):
			return
	for kind: String in ["tool", "weapon"]:
		if m[kind].base != "" or (kind == "weapon" and not _t(player).buildings.any(func(b): return b.kind == "yard" and b.done >= 1.0)):
			continue
		var some := pool(kind, player)
		if some.is_empty():
			continue
		# The one it likes best among those it has the rare goods for.
		for i in some.size():
			var one := some[(_turn(player, kind.hash()) + i) % some.size()]
			if one.cost.keys().all(func(good): return not good in WGTowns.RARE or _t(player).goods.get(good, 0.0) >= float(one.cost[good])):
				if rich.call(one.cost):
					take_base(player, one.id)
					return
				break
	if _think_of_machines(player, rich):
		return
	# Not everybody lives in the same kind of home either.
	if m.home.parts.is_empty() and m.home.base == str(rules.start.get("home", "")) and not m.own.is_empty():
		var some := pool("home")
		var one := some[_turn(player, "home".hash()) % some.size()]
		if one.id != m.home.base and rich.call(one.cost):
			take_base(player, one.id)


## A mount or a vehicle, an engine, and now and then a piece for them. Whoever knows how to call a star does.
func _think_of_machines(player: int, rich: Callable) -> bool:
	if not _t(player).buildings.any(func(b): return b.kind == "yard" and b.done >= 1.0):
		return false
	var m := of(player)
	for kind in MACHINES:
		var some := pool(kind, player)
		if some.is_empty():
			continue
		var one := some[_turn(player, kind.hash()) % some.size()]
		if kind == "siege" and some[-1].rig.get("shells", false):
			one = some[-1]
		if (m[kind].base == "" or one.rig.get("shells", false) and m[kind].base != one.id) and rich.call(price(player, one.id)):
			return take_base(player, one.id) == ""
		if m[kind].base == "":
			continue
		for p in shelf(player, kind):
			if not p.id in m.own and p.slot in base(player, kind).slots and not m[kind].parts.has(p.slot) and rich.call(p.cost) and _turn(player, p.id.hash()) % 2 == 0:
				return fit(player, p.id) == ""
	return false


## Where nothing that a card brought has a place, a nation can change the base for one of the pieces.
func _make_room(player: int, o: Dictionary, rich: Callable) -> bool:
	if o.parts.any(func(id): return parts[id].slot in base(player, parts[id].for).get("slots", [])):
		return false
	var m := of(player)
	var turn := _turn(player, o.card.hash())
	for i: int in o.parts.size():
		var id: String = o.parts[(turn + i) % o.parts.size()]
		var p: Dictionary = parts[id]
		var some := pool(p.for)
		for n in some.size():
			var b := some[(turn + n) % some.size()]
			if b.id != m[p.for].base and p.slot in b.slots and rich.call(b.cost) and rich.call(p.cost):
				return take_base(player, b.id) == "" and fit(player, id) == ""
	return false


## Nations take turns with what they like, so that neighbours don't all become the same.
func _turn(player: int, about: int) -> int:
	return player + int(WGHash.unit(_towns.get_ref()._world.final_seed, 9703, about) * 60.0)


func _salt(player: int) -> int:
	return WGHash.combine(_towns.get_ref()._world.final_seed, player, 97)


# --- The world cards of the two players ----------------------------------------------------

## The two players of the match. Only they change the world.
func players() -> PackedInt32Array:
	var out: PackedInt32Array = []
	for t: Dictionary in _towns.get_ref().towns:
		if out.size() < 2:
			out.append(t.player)
	return out


## How many world cards a player can choose from. They always play one.
func picks(player: int) -> int:
	return 1 + int(_towns.get_ref().boon(player, "picks", 0.0))


## The world cards for the two players, as [{ player, cards }]. number counts the rounds, from 1.
func deal(deck: WGDeck, number: int) -> Array[Dictionary]:
	var some: Array = rules.get("world_cards", []).filter(func(id): return deck.cards.has(id))
	var salt := WGHash.combine(_towns.get_ref()._world.final_seed, 9710, number)
	# What came last time can wait, and so can what is still going on.
	var last := deck.plays.slice(-2).map(func(p): return _lesson(p.card))
	var rank := {}
	for id: String in some:
		rank[id] = WGHash.unit(salt, id.hash()) + 0.5 * int(_busy(deck, id)) + 0.4 * int(_lesson(id) in last)
	some.sort_custom(func(a, b): return rank[a] < rank[b])
	var out: Array[Dictionary] = []
	for player in players():
		out.append({"player": player, "cards": PackedStringArray()})
	var first := {}
	var most := 0
	for hand in out:
		most = maxi(most, picks(hand.player))
	for turn in most:
		for hand in out:
			if turn >= picks(hand.player):
				continue
			for id: String in some:
				# Nobody holds two that teach the same, such as snow and ice, and the first cards of both differ too.
				if Array(hand.cards).any(func(o): return _lesson(o) == _lesson(id)) or (turn == 0 and first.has(_lesson(id))):
					continue
				if turn == 0:
					first[_lesson(id)] = true
				hand.cards.append(id)
				some.erase(id)
				break
	return out.filter(func(hand): return not hand.cards.is_empty())


func _busy(deck: WGDeck, id: String) -> bool:
	return deck.plays.any(func(p): return _lesson(p.card) == _lesson(id))


## What a world card teaches, the same for cards that bring the same pieces.
func _lesson(card: String) -> String:
	for id: String in parts:
		if card in parts[id].from:
			return parts[id].from[0]
	return card


## Which of its world cards a nation that runs itself plays: above all one that has not taught it anything yet.
func choice(player: int, cards: PackedStringArray, number: int) -> String:
	var m := of(player)
	var best := ""
	var most := -INF
	for id in cards:
		var worth := WGHash.unit(_salt(player), 9711, number, id.hash())
		for p in fitted(player):
			worth += 0.15 if id in p.from else 0.0
		var some := lessons(player, id)
		worth += 0.6 if some and not some.any(func(p): return p.id in m.own) else 0.0
		if worth > most:
			most = worth
			best = id
	return best


## Makes a card that was just drawn fit for a round: smaller than an omen, and gone after about as many minutes as
## before, however rare the rounds are.
func tame(play: Dictionary) -> void:
	play.radius *= float(rules.card_size)
	play.lasts = rounds(play.lasts)


## How many rounds a card stays that says "lasts" in the tables. 0 stays for good.
func rounds(lasts: int) -> int:
	return maxi(roundi(lasts * float(rules.card_lasts) / float(rules.card_seconds)), 1) if lasts > 0 else 0


## Where a nation that runs itself wants a card. Mostly that is land where nobody lives, and once in a while the town
## of another nation. INF leaves it to the world.
func aim(player: int, deck: WGDeck, play: Dictionary) -> Vector2:
	var towns: WGTowns = _towns.get_ref()
	var others := towns.towns.filter(func(t): return t.player != player and t.home == "land")
	if others and WGHash.unit(play.seed, 9720) < float(rules.card_town_share):
		var home: Vector2 = towns.hearth(others[int(WGHash.unit(play.seed, 9721) * others.size())].player).at
		for i in 60:
			var cell: Vector2 = home + Vector2.from_angle(i * 2.4) * (300.0 + i * 25.0) / towns._world.cell_meters()
			if deck.refusal(play, towns._world, cell) == "":
				return cell
	return wild(deck, play)


## A place for a card where it reaches no town, best between two nations. On a crowded island it is the one that is
## furthest from everybody.
func wild(deck: WGDeck, play: Dictionary) -> Vector2:
	var towns: WGTowns = _towns.get_ref()
	var w := towns._world
	var m := w.cell_meters()
	var homes := towns.towns.filter(func(t): return t.home == "land").map(func(t): return towns.hearth(t.player).at)
	var best := Vector2.INF
	var most := -INF
	for i in 700:
		var cell := Vector2(WGHash.unit(play.seed, 9722, i), WGHash.unit(play.seed, 9723, i)) * w.size
		if deck.refusal(play, w, cell) != "":
			continue
		var far: Array = homes.map(func(h): return h.distance_to(cell) * m)
		far.sort()
		var free: float = far[0] - play.radius - float(rules.card_wild_metres) if far else 0.0
		var worth := WGHash.unit(play.seed, 9724, i)
		if free < 0.0:
			worth = free / 100.0
		elif far.size() > 1:
			worth += 0.8 * (1.0 - clampf((far[1] - far[0]) / 3000.0, 0.0, 1.0))
		# Not on top of what is still going on.
		if deck.plays.any(func(p): return p != play and p.layer == play.layer and p.at.distance_to(cell / w.size) * w.config.world_meters < (p.radius + play.radius) * 0.7):
			worth -= 1.0
		if worth > most:
			most = worth
			best = cell
	return best


## The hearths that a flood leaves dry, for the "spare" of a card: { x, y (0 to 1), metres }.
func hearths() -> Array:
	var towns: WGTowns = _towns.get_ref()
	return towns.towns.filter(func(t): return t.home == "land").map(func(t):
		var at: Vector2 = t.buildings[0].at / towns._world.size
		return Vector3(at.x, at.y, float(rules.spare_metres)))
