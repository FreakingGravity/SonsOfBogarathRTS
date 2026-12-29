@tool
class_name WGMakes
extends RefCounted
## What a nation lives in, works with and fights with. It works like the creatures: every nation has one base for its
## homes, one for its tools and one for its weapons, and pieces that change them. A base says which slots it has.
##
## The world opens the pieces. When a world card lands, every nation may take one of the pieces that answer it, so
## nations that were hit by different things grow apart. All ages up to the current one add their bases to the pool.
##
## A world card also brings woes to the land it covers: cold, blight and drought slow the work there, and a flood turns
## what stands in it into ruins. Ruins can be rebuilt for a share of the price once the water is gone, and the land right
## around a hearth stays dry, so nobody is ever out of the game.
##
## Nothing is rolled by chance. All numbers come from 75_makes.json. What a nation has is kept in its town, as
## "makes": { home, tool, weapon ({ base, parts (by slot) }), own (pieces it has learned), offers ({ card, parts }) }.

## "offer" (a world card brought pieces), "took" (learned a piece), "base" (changed one) or "ruin" (id is the building).
signal happened(player: int, what: String, id: Variant)

const KINDS: PackedStringArray = ["home", "tool", "weapon"]
const SLOTS := {"home": ["foot", "wall", "roof"], "tool": ["head", "handle", "bag"], "weapon": ["head", "grip", "charm"]}
const DOES: PackedStringArray = ["floats", "rafts"]
## What a base or a piece can change, by its kind.
const GIVES := {"home": ["raise"], "tool": ["food", "wood", "stone", "gather", "march"], "weapon": ["health", "pace", "hit", "hurt", "every", "steady", "range", "throw", "throw_every", "stones"]}
## Ground that counts as beside water for a weapon, in metres.
const WET := 150.0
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


func _init(towns: WGTowns, tables: WGTables) -> void:
	_towns = weakref(towns)
	rules = tables.makes
	for b in tables.make_bases:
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
	return t.makes


func base(player: int, kind: String) -> Dictionary:
	return bases.get(of(player)[kind].base, {}) if exists() else {}


## The bases a nation can choose from: those of its own age and of all before.
func pool(kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var now: int = _towns.get_ref().age
	for id: String in bases:
		if bases[id].for == kind and _ages.find(bases[id].get("age", "")) <= now:
			out.append(bases[id])
	return out


## The pieces at work, of one kind or of all.
func fitted(player: int, kind := "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not exists():
		return out
	var m := of(player)
	for k in KINDS:
		if kind == "" or kind == k:
			for slot: String in m[k].parts:
				if parts.has(m[k].parts[slot]):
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


# --- Prices --------------------------------------------------------------------------------

func _short(player: int, cost: Dictionary) -> String:
	for good in WGTowns.GOODS:
		var missing: float = float(cost.get(good, 0)) - _t(player).goods[good]
		if missing > 0.0:
			return "%d %s short." % [ceili(missing), good]
	return ""


func _pay(player: int, cost: Dictionary) -> void:
	for good: String in cost:
		_t(player).goods[good] -= float(cost[good])


# --- Choosing ------------------------------------------------------------------------------

func base_refusal(player: int, id: String) -> String:
	if not bases.has(id) or not bases[id] in pool(bases[id].for):
		return "Nobody knows how to make that."
	if of(player)[bases[id].for].base == id:
		return "You have that already."
	return _short(player, bases[id].cost)


## Changes the base of a kind. Pieces that have no slot on the new one are put away, not lost.
func take_base(player: int, id: String) -> String:
	var why := base_refusal(player, id)
	if why != "":
		return why
	_pay(player, bases[id].cost)
	var mine: Dictionary = of(player)[bases[id].for]
	mine.base = id
	for slot: String in mine.parts.keys():
		if not slot in bases[id].slots:
			mine.parts.erase(slot)
	happened.emit(player, "base", id)
	return ""


## Whether a world card offers a piece to a nation right now.
func offered(player: int, id: String) -> bool:
	return of(player).offers.any(func(o): return id in o.parts)


## Why a piece can't go on, or "".
func fit_refusal(player: int, id: String) -> String:
	if not parts.has(id):
		return "Nobody knows how to make that."
	var p: Dictionary = parts[id]
	var m := of(player)
	if not id in m.own and not offered(player, id):
		return "The world has not taught you that yet."
	if m[p.for].parts.get(p.slot, "") == id:
		return "It is on already."
	var b := base(player, p.for)
	if b.is_empty():
		return "Choose a %s for it first." % p.for
	if not p.slot in b.slots:
		return "A %s has no place for a %s." % [b.name, p.slot]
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
				m.offers.erase(o)
				break
	m[p.for].parts[p.slot] = id
	happened.emit(player, "took", id)
	return ""


## A world card has landed: everybody may take one of the pieces that answer it. A new card of the same sort takes the
## place of an offer that nobody answered.
func offer(card: String) -> void:
	if not exists():
		return
	for t: Dictionary in _towns.get_ref().towns:
		var m := of(t.player)
		var some: Array = parts.keys().filter(func(id): return card in parts[id].from and not id in m.own)
		if some.is_empty() or m.offers.any(func(o): return some.any(func(id): return id in o.parts)):
			continue
		m.offers.append({"card": card, "parts": some, "at": _towns.get_ref().clock})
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
					b.ruin = true
					b.done = 0.0
					towns.leave(t, b.id)
					happened.emit(t.player, "ruin", b.id)
		for v: Dictionary in t.folk:
			if v.phase != "held" and not towns._stands(t.home, v.at) and towns.nature(t.player).get("ways", []).is_empty():
				v.at = towns._beside(t, t.buildings[0], v.id)
				v.was = v.at
				towns._begin(t, v)


## What it costs to put a ruin up again.
func ruin_price(player: int, b: Dictionary) -> Dictionary:
	var out := {}
	var cost: Dictionary = _towns.get_ref().cost_of(player, b.kind)
	for good: String in cost:
		out[good] = ceilf(float(cost[good]) * float(rules.ruin_share))
	return out


func ruin_refusal(player: int, b: Dictionary) -> String:
	if drowned(_t(player), b) and not does(player, "floats"):
		return "It is under water. Wait for the water to go, or build on stilts."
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
		return cost.keys().all(func(good): return _t(player).goods[good] >= float(cost[good]) * 1.5)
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
		var some := pool(kind)
		if some.is_empty():
			continue
		var one := some[_turn(player, kind.hash()) % some.size()]
		if rich.call(one.cost):
			take_base(player, one.id)
			return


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


# --- The vote ------------------------------------------------------------------------------

## How many votes a nation has.
func votes(player: int) -> int:
	return 1 + int(_towns.get_ref().boon(player, "votes", 0.0))


## Three world cards to choose from. number is which vote it is, from 1.
func ballot(deck: WGDeck, number: int, count := 3) -> PackedStringArray:
	var out: PackedStringArray = []
	var some: Array = rules.get("vote_cards", []).filter(func(id): return deck.cards.has(id))
	var salt := WGHash.combine(_towns.get_ref()._world.final_seed, 9710, number)
	# What came last time can wait, and so can what is still going on.
	some.sort_custom(func(a, b): return int(_busy(deck, a)) < int(_busy(deck, b)) if _busy(deck, a) != _busy(deck, b) else WGHash.unit(salt, a.hash()) < WGHash.unit(salt, b.hash()))
	# Never two that teach the same, such as snow and ice, or there would be nothing to choose.
	var taught := {}
	# What came last has had its turn.
	if not deck.plays.is_empty():
		taught[_lesson(deck.plays[-1].card)] = true
	for id: String in some:
		var lesson := _lesson(id)
		if out.size() < count and not taught.has(lesson):
			taught[lesson] = true
			out.append(id)
	return out


func _busy(deck: WGDeck, id: String) -> bool:
	return deck.plays.any(func(p): return _lesson(p.card) == _lesson(id))


## What a world card teaches, the same for cards that bring the same pieces.
func _lesson(card: String) -> String:
	for id: String in parts:
		if card in parts[id].from:
			return parts[id].from[0]
	return card


## What a nation that runs itself votes for: above all one that has not taught it anything yet.
func choice(player: int, cards: PackedStringArray, number: int) -> String:
	var m := of(player)
	var best := ""
	var most := -INF
	for id in cards:
		var worth := WGHash.unit(_salt(player), 9711, number, id.hash())
		for p in fitted(player):
			worth += 0.15 if id in p.from else 0.0
		worth += 0.6 if not parts.keys().any(func(k): return id in parts[k].from and k in m.own) else 0.0
		if worth > most:
			most = worth
			best = id
	return best


## Counts the votes: { card, count (by card), by (who picks the place, or -1), tied }. cast holds { player, card, votes }.
func count(cards: PackedStringArray, cast: Array, number: int) -> Dictionary:
	var sums := {}
	for id in cards:
		sums[id] = 0
	for v: Dictionary in cast:
		if sums.has(v.card):
			sums[v.card] += int(v.votes)
	var most: int = sums.values().max()
	var first: Array = Array(cards).filter(func(id): return sums[id] == most)
	var salt := WGHash.combine(_towns.get_ref()._world.final_seed, 9712, number)
	var card: String = first[int(WGHash.unit(salt, 1) * first.size())]
	# Whoever put the most votes on it picks the place, and the world decides between equals.
	var by := -1
	var top := 0.0
	for v: Dictionary in cast:
		if v.card == card and int(v.votes) > 0:
			var weight := int(v.votes) + WGHash.unit(salt, 2, v.player) * 0.9
			if weight > top:
				top = weight
				by = v.player
	return {"card": card, "count": sums, "by": by, "tied": first.size() > 1}


## Where a nation that runs itself wants a card: on the land of whoever does best besides itself. INF leaves it to the world.
func aim(player: int, deck: WGDeck, play: Dictionary) -> Vector2:
	var towns: WGTowns = _towns.get_ref()
	var them := -1
	for t in towns.towns:
		if t.player != player and t.home == "land" and (them < 0 or towns.people(t.player) > towns.people(them)):
			them = t.player
	if them < 0:
		return Vector2.INF
	var home: Vector2 = towns.hearth(them).at
	for i in 60:
		var cell: Vector2 = home + Vector2.from_angle(i * 2.4) * (300.0 + i * 25.0) / towns._world.cell_meters()
		if deck.refusal(play, towns._world, cell) == "":
			return cell
	return Vector2.INF


## The hearths that a flood leaves dry, for the "spare" of a card: { x, y (0 to 1), metres }.
func hearths() -> Array:
	var towns: WGTowns = _towns.get_ref()
	return towns.towns.filter(func(t): return t.home == "land").map(func(t):
		var at: Vector2 = t.buildings[0].at / towns._world.size
		return Vector3(at.x, at.y, float(rules.spare_metres)))
