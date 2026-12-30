@tool
class_name WGTrade
extends RefCounted
## Markets, and what nations trade with each other. WGTowns holds it.
##
## A nation with a finished market can open and close it. For every good it says whether it sells it, buys it or keeps
## it, and how much it never sells. It can also shut out single nations. There is no money: goods are swapped for goods
## of the same worth, and both sides have to want it.
##
## Villagers who work at the market are its traders. A trader looks for the best swap with find(), takes the goods out of
## the stock and walks to the other market. There strike() swaps whatever both still have and want, and the trader brings
## home what it got, or what it could not sell. So goods are never made or lost on the way. A nation that lives where
## the trader can't go, such as under water, is met at the nearest place the trader can reach.
##
## Nations that fight each other don't trade for a while. Nothing is rolled by chance. All numbers come from
## 72_trade.json. What a nation has set is kept in its town, as "market": { open, set (by good: one of WAYS), keep (by
## good), shut (players), quarrels (by player: until when), deals (the last ones: { at, them, gave, got }), known (players
## it has traded with) }.

## what is "first" (the first deal with them) or "quarrel" (they traded before, and a fight ended it).
signal happened(player: int, what: String, them: int)

const WAYS: PackedStringArray = ["sell", "keep", "buy"]
## Deals that are remembered.
const LOG := 24

var rules := {}

var _towns: WeakRef
## Where the traders of one nation meet another, by [player, them]: { key, at (cell, or INF), long (cells) }.
var _meets := {}


func _init(towns: WGTowns, tables: WGTables) -> void:
	_towns = weakref(towns)
	rules = tables.trade


func exists() -> bool:
	return not rules.is_empty() and not _kind().is_empty()


## Every good that can be traded.
static func goods() -> PackedStringArray:
	return WGTowns.GOODS


## Call this after the world changed.
func forget_ways() -> void:
	_meets.clear()


func _t(player: int) -> Dictionary:
	return _towns.get_ref().towns[player]


func _kind() -> String:
	var kinds: Dictionary = _towns.get_ref().kinds
	for id: String in kinds:
		if kinds[id].get("trade", false):
			return id
	return ""


# --- Looking things up ---------------------------------------------------------------------

## What a nation has set. A new market is open, and sells what there is most of.
func of(player: int) -> Dictionary:
	var t := _t(player)
	if not t.has("market"):
		t.market = {"open": true, "set": {}, "keep": {}, "shut": [], "quarrels": {}, "deals": [], "known": []}
	if t.market.set.is_empty() and not market(player).is_empty():
		_choose(player)
	return t.market


## The finished market of a nation, or {}.
func market(player: int) -> Dictionary:
	var towns: WGTowns = _towns.get_ref()
	for b: Dictionary in _t(player).buildings:
		if b.done >= 1.0 and not b.get("ruin", false) and towns.kinds[b.kind].get("trade", false):
			return b
	return {}


func worth(good: String) -> float:
	return maxf(float(rules.get("worth", {}).get(good, 1.0)), 0.01)


## "sell", "keep" or "buy".
func way(player: int, good: String) -> String:
	return of(player).set.get(good, "keep")


func kept(player: int, good: String) -> float:
	return float(of(player).keep.get(good, 0.0))


## How much of a good a nation would sell right now.
func spare(player: int, good: String) -> float:
	return maxf(floorf(_t(player).goods.get(good, 0.0) - kept(player, good)), 0.0) if way(player, good) == "sell" else 0.0


## Seconds until two nations trade again after a fight. 0 if nothing stands between them.
func anger(player: int, them: int) -> float:
	return maxf(float(_t(player).get("market", {}).get("quarrels", {}).get(them, 0.0)) - _towns.get_ref().clock, 0.0)


## Why two nations don't trade, or "", from the view of player.
func refusal(player: int, them: int) -> String:
	if player == them or not exists():
		return "Unavailable."
	if market(player).is_empty():
		return "You have no market."
	if market(them).is_empty():
		return "No market yet"
	if anger(player, them) > 0.0:
		return "No trade after the fighting, for %d more seconds" % ceili(anger(player, them))
	if of(player).shut.has(them):
		return "You don't trade with them"
	if not of(player).open:
		return "Your market is closed"
	if not of(them).open or of(them).shut.has(player):
		return "Their market is closed to you"
	return "No path to their market" if meet(player, them).at == Vector2.INF else ""


## Where a trader of a nation goes to trade with another one: { at (cell, INF if there is no way), long (cells) }.
func meet(player: int, them: int) -> Dictionary:
	var a := market(player)
	var b := market(them)
	if a.is_empty() or b.is_empty():
		return {"at": Vector2.INF, "long": INF}
	var key := [a.at, b.at]
	var known: Dictionary = _meets.get([player, them], {})
	if known.is_empty() or known.key != key:
		known = {"key": key, "at": Vector2.INF, "long": INF}
		var towns: WGTowns = _towns.get_ref()
		var trip := towns.trip(player, a.at, b.at)
		if not trip.path.is_empty():
			known.at = b.at
			known.long = trip.long
		else:
			var spot := towns.nearest_ground(player, b.at, float(rules.apart))
			if spot != Vector2.INF:
				trip = towns.trip(player, a.at, spot)
				if not trip.path.is_empty():
					known.at = spot
					known.long = trip.long
		_meets[[player, them]] = known
	return known


## What trading has brought or taken in a minute lately, by good.
func pace(player: int) -> Dictionary:
	var out := {}
	var clock: float = _towns.get_ref().clock
	var over := float(rules.get("rate_seconds", 240.0))
	for d: Dictionary in _t(player).get("market", {}).get("deals", []):
		if clock - d.at > over:
			continue
		for good: String in d.got:
			out[good] = out.get(good, 0.0) + d.got[good] * 60.0 / over
		for good: String in d.gave:
			out[good] = out.get(good, 0.0) - d.gave[good] * 60.0 / over
	return out


# --- Orders --------------------------------------------------------------------------------

## Opens or closes the market. Traders on their way still come home.
func open(player: int, on: bool) -> void:
	of(player).open = on


func choose_way(player: int, good: String, what: String) -> void:
	if what in WAYS and good in goods():
		of(player).set[good] = what


func keep(player: int, good: String, much: float) -> void:
	if good in goods():
		of(player).keep[good] = maxf(much, 0.0)


## Lets a nation trade here, or shuts it out.
func admit(player: int, them: int, on: bool) -> void:
	of(player).shut.erase(them)
	if not on:
		of(player).shut.append(them)


## A fight between two nations ends their trade for a while.
func quarrel(player: int, them: int) -> void:
	if not exists() or player == them:
		return
	for pair: Array in [[player, them], [them, player]]:
		var m := of(pair[0])
		var fresh := anger(pair[0], pair[1]) <= 0.0
		m.quarrels[pair[1]] = _towns.get_ref().clock + float(rules.quarrel_seconds)
		if fresh and m.known.has(pair[1]):
			happened.emit(pair[0], "quarrel", pair[1])


# --- Swapping ------------------------------------------------------------------------------

## The best swap a trader of a nation could set out for now: { them, give, much, get, back } (much of give for back of
## get), or {}. Those who are close, want much and are short of what they get come first.
func find(player: int, load := -1.0) -> Dictionary:
	if not exists() or market(player).is_empty() or not of(player).open:
		return {}
	var towns: WGTowns = _towns.get_ref()
	if load < 0.0:
		load = float(rules.load) * towns.gift(player, "carry")
	var mine: Dictionary = _t(player).goods
	var m := towns._world.cell_meters()
	var best := {}
	var most := 0.0
	for t in towns.towns:
		if refusal(player, t.player) != "":
			continue
		var seconds: float = meet(player, t.player).long * m / float(towns.rules.walk) / float(rules.pace)
		for give in goods():
			if spare(player, give) <= 0.0 or way(t.player, give) != "buy":
				continue
			for want in goods():
				if want == give or way(player, want) != "buy":
					continue
				var s := swap(give, spare(player, give), want, spare(t.player, want), load)
				if s.is_empty():
					continue
				var score: float = s.back * worth(want) / (60.0 + seconds) * (0.2 + 60.0 / (60.0 + mine.get(want, 0.0))) * (0.2 + spare(player, give) / (60.0 + spare(player, give)))
				if score > most:
					most = score
					best = {"them": t.player, "give": give, "much": s.much, "get": want, "back": s.back}
	return best


## How much of one good goes for how much of another: { much, back } in whole numbers, or {} if it is not worth a walk.
func swap(give: String, have: float, want: String, theirs: float, load: float) -> Dictionary:
	var value := minf(minf(have * worth(give), theirs * worth(want)), load)
	var back := floorf(value / worth(want) + 0.001)
	var much := ceilf(back * worth(want) / worth(give) - 0.001)
	if much > have:
		back = floorf(have * worth(give) / worth(want) + 0.001)
		much = ceilf(back * worth(want) / worth(give) - 0.001)
	return {"much": much, "back": back} if back >= 1.0 and back * worth(want) >= float(rules.least) else {}


## A trader sets out: the goods leave the stock and lie on its sledge.
func load_up(player: int, v: Dictionary, deal: Dictionary) -> void:
	_t(player).goods[deal.give] -= deal.much
	v.load = {deal.give: deal.much}
	v.deal = deal


## A trader has arrived. Whatever both still have and want is swapped, and the rest stays on the sledge. Returns
## whether anything was.
func strike(player: int, v: Dictionary) -> bool:
	var d: Dictionary = v.deal
	v.erase("deal")
	if refusal(player, d.them) != "" or way(d.them, d.give) != "buy":
		return false
	var s := swap(d.give, v.load.get(d.give, 0.0), d.get, spare(d.them, d.get), INF)
	if s.is_empty():
		return false
	var them := _t(d.them)
	them.goods[d.give] = them.goods.get(d.give, 0.0) + s.much
	them.goods[d.get] -= s.back
	v.load[d.give] -= s.much
	if v.load[d.give] <= 0.0:
		v.load.erase(d.give)
	v.load[d.get] = v.load.get(d.get, 0.0) + s.back
	_note(player, d.them, {d.give: s.much}, {d.get: s.back})
	_note(d.them, player, {d.get: s.back}, {d.give: s.much})
	return true


func _note(player: int, them: int, gave: Dictionary, got: Dictionary) -> void:
	var m := of(player)
	m.deals.append({"at": _towns.get_ref().clock, "them": them, "gave": gave, "got": got})
	if m.deals.size() > LOG:
		m.deals.pop_front()
	m.count = m.get("count", 0) + 1
	if not m.known.has(them):
		m.known.append(them)
		happened.emit(player, "first", them)


## How many deals a nation has made.
func count(player: int) -> int:
	return int(_t(player).get("market", {}).get("count", 0))


# --- Nations that run themselves -----------------------------------------------------------

## Sells what a nation has plenty of and buys what it is short of, next to what it would like to have.
func _choose(player: int) -> void:
	var m: Dictionary = _t(player).market
	var mine: Dictionary = _t(player).goods
	var share := {}
	var middle := 0.0
	for good in goods():
		share[good] = float(mine.get(good, 0.0)) / _aim(good)
		middle += share[good] / goods().size()
	for good in goods():
		m.keep[good] = snappedf(_aim(good) * 0.4, 10.0)
		m.set[good] = "sell" if share[good] > middle and share[good] > 0.4 else "buy"


func _aim(good: String) -> float:
	return maxf(float(rules.get("aim", {}).get(good, 60.0)), 1.0)


## One round of decisions: what to sell, and who walks.
func think(player: int) -> void:
	if not exists() or market(player).is_empty():
		return
	of(player)
	_choose(player)
	var towns: WGTowns = _towns.get_ref()
	var t := _t(player)
	var id: int = market(player).id
	var here := towns.workers(player, id)
	if find(player).is_empty():
		# Nobody waits around where there is nothing to trade.
		for v: Dictionary in t.folk:
			if v.job.get("do", "") == "trade" and v.phase == "work":
				v.job = {}
				v.phase = ""
		return
	var want := 0
	for step: Array in rules.traders:
		if towns.people(player) >= int(step[0]):
			want = int(step[1])
	if here < want:
		add_trader(player)


## Sends the villager who is missed least to work at the market. Returns why not, or "".
func add_trader(player: int) -> String:
	var towns: WGTowns = _towns.get_ref()
	var b := market(player)
	if b.is_empty():
		return "You have no market."
	var best := {}
	var least := INF
	for v: Dictionary in _t(player).folk:
		if not v.job.get("do", "gather") == "gather" or v.phase == "held" or not v.load.is_empty():
			continue
		var far: float = v.at.distance_to(b.at) + (0.0 if v.job.is_empty() else 40000.0 / towns._world.cell_meters())
		if far < least:
			least = far
			best = v
	return towns.assign(player, best.id, {"id": b.id}) if best else "Nobody is free to trade."


## Sends one trader back to other work, first one who waits at the market.
func send_back(player: int) -> void:
	var b := market(player)
	var some: Array = _t(player).folk.filter(func(v): return b and v.job.get("id", -1) == b.id)
	if some.is_empty():
		return
	var waits := some.filter(func(v): return not v.has("deal") and v.load.is_empty())
	var v: Dictionary = waits[0] if not waits.is_empty() else some[0]
	_towns.get_ref().assign(player, v.id, {"id": _towns.get_ref().hearth(player).id})
