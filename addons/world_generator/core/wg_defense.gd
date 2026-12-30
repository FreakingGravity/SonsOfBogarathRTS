@tool
class_name WGDefense
extends RefCounted
## What protects a town: the wall around it, ballista towers with a crew, net cages, trenches and mines. WGArmies holds it.
##
## A Mason's Yard raises a wall and builds it higher step by step, see raise(). Towers, cages, trenches and mines are town
## buildings with "works" in the tables. On the map they wear down, pull down or slow enemy armies that come close, but
## never finish one off. In a battle nearby they stand on the field, see on_field() and WGBattle.works, and after() brings
## back what became of them.
##
## The wall is kept in the town as "wall": { level (from 0), left (0 to 1), next (0 to 1 while the next step is built, or
## -1) }. Towns of later ages have a wall of their own once they are large, and it counts just the same. Nothing is rolled
## by chance, and all numbers come from "defense" in 78_defenses.json.

## what is "wall" (a step is finished), "shot" (a tower of player shoots them), "netted" (a cage of player caught
## somebody of them), "blast" (a mine of player went off under them), "hit" and "caught" (the same for the other side)
## or "down" (id is a building that fell in a battle). at is the place in cells, from where it came from.
signal told(player: int, what: String, them: int, at: Vector2, from: Vector2)

const WORKS: PackedStringArray = ["turret", "net_cage", "trench", "mine"]
## What a tower can cover: shots, nets, or land that somebody watches.
const COVERS: PackedStringArray = ["turret", "net_cage", "sight"]
const THINK := 4.0
## Seconds a picture of a shot or a blast is kept for the view.
const SHOWN := 2.5
## Works this far to the side of the way an attacker comes from, in radians, still face them.
const FRONT := 0.9

var rules := {}
var towns: WGTowns
var armies: WGArmies:
	get: return _armies.get_ref()
## What the view can show right now: { what ("shot", "net" or "blast"), from, to (cells), at (the clock) }.
var sights: Array[Dictionary] = []

# Weak, because the armies hold on to this.
var _armies: WeakRef


func _init(of: WGArmies, tables: WGTables) -> void:
	_armies = weakref(of)
	towns = of.towns
	rules = tables.defense if tables else {}


## False when the tables have no defenses.
func exists() -> bool:
	return not rules.is_empty()


# --- The wall ------------------------------------------------------------------------------

## How many steps of the wall a nation has paid for and finished.
static func level_of(t: WGTowns, player: int) -> int:
	return int(t.towns[player].get("wall", {}).get("level", 0))


## What the wall around a town looks like, one of WGCity.WALLS.
static func kind_around(t: WGTowns, player: int) -> String:
	var looks := WGCity.wall_of(t.city, t.most_people(player), t.age_of(player))
	var level := level_of(t, player)
	if level <= 0 or t.wall_kinds.is_empty():
		return looks
	var own: String = t.wall_kinds[mini(level, t.wall_kinds.size()) - 1]
	# A large town of a later age may have something better already.
	return looks if _worth(looks) > level else own


static func _worth(kind: String) -> int:
	return {"palisade": 1, "stone": 2, "star": 3, "great": 3}.get(kind, 0)


func wall(player: int) -> Dictionary:
	return towns.towns[player].get_or_add("wall", {"level": 0, "left": 1.0, "next": -1.0})


## The rules of the wall that stands around a town, or {} if nothing there would stop anybody.
func standing(player: int) -> Dictionary:
	if not exists():
		return {}
	var worth := _worth(kind_around(towns, player))
	return rules.walls[mini(worth, rules.walls.size()) - 1] if worth > 0 else {}


## The next step of the wall, or {} if it can't get any higher.
func next_step(player: int) -> Dictionary:
	var level := level_of(towns, player)
	return rules.walls[level] if exists() and level < rules.walls.size() else {}


## The finished yard of a nation, or {}.
func yard(player: int) -> Dictionary:
	return armies._house(player, "walls")


## Why a nation can't build its wall higher now, or "".
func raise_refusal(player: int) -> String:
	if yard(player).is_empty():
		return "Requires a Mason's Yard."
	var step := next_step(player)
	if step.is_empty():
		return "Your wall can't be built any higher."
	if wall(player).next >= 0.0:
		return "The masons are already at work."
	if step.get("idea", "") != "" and not armies.knows(player, step.idea):
		return "Requires research: %s." % armies.idea(step.idea).get("name", step.name)
	return armies.lacks(player, step.cost)


## Starts the next step of the wall. Returns why not, or "".
func raise(player: int) -> String:
	var why := raise_refusal(player)
	if why == "":
		armies._pay(player, next_step(player).cost)
		wall(player).next = 0.0
	return why


# --- Works on the map ----------------------------------------------------------------------

## Whether a building of a nation is a work of some kind that can do something.
func ready_for(b: Dictionary, what: String) -> bool:
	return b.done >= 1.0 and not b.get("ruin", false) and towns.kinds[b.kind].get("works", "") == what


## How many of a crew stand at a tower.
func crew(t: Dictionary, b: Dictionary) -> int:
	return t.folk.filter(func(v): return v.job.get("do", "") == "man" and v.job.id == b.id and v.phase == "work").size()


## What a kind of building covers: { what (one of COVERS), reach (metres) }, or {} if it covers nothing.
func covers(kind: String) -> Dictionary:
	var k: Dictionary = towns.kinds.get(kind, {})
	if k.get("works", "") in COVERS and exists():
		return {"what": k.works, "reach": float(rules[k.works].reach)}
	return {"what": "sight", "reach": float(k.sight)} if k.has("sight") else {}


## The land that the towers of a nation cover on the map: { at (cell), what, reach (metres), ready, id }. A tower that is not
## finished or has no crew is not ready.
func cover(player: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t := towns.towns[player]
	for b: Dictionary in t.buildings:
		var c := covers(b.kind)
		if c and not b.get("ruin", false):
			out.append(c.merged({"at": b.at, "id": b.id, "ready": b.done >= 1.0 and (c.what != "turret" or crew(t, b) > 0)}))
	return out


func step() -> void:
	if not exists():
		return
	sights = sights.filter(func(s): return towns.clock - s.at < SHOWN)
	for t in towns.towns:
		_build_wall(t)
		if t.auto and fposmod(towns.clock + t.player * 0.4 + 3.0, THINK) < WGTowns.STEP:
			_think(t)
		for b: Dictionary in t.buildings.duplicate():
			match towns.kinds[b.kind].get("works", ""):
				"turret": _shoot(t, b)
				"net_cage": _cast(t, b)
				"mine": _wait_for_a_foot(t, b)


func _build_wall(t: Dictionary) -> void:
	var level := level_of(towns, t.player)
	if level <= 0 and yard(t.player).is_empty():
		return
	var w := wall(t.player)
	if w.left < 1.0:
		w.left = minf(w.left + WGTowns.STEP / float(rules.mend_seconds), 1.0)
	if yard(t.player).is_empty():
		return
	if level == 0 and w.next < 0.0:
		# The first step comes with the yard.
		w.next = 0.0
	if w.next >= 0.0:
		w.next += WGTowns.STEP * towns.boon(t.player, "build") * towns.gift(t.player, "build") / float(next_step(t.player).seconds)
		if w.next >= 1.0:
			w.next = -1.0
			w.level = level + 1
			w.left = 1.0
			told.emit(t.player, "wall", t.player, towns.hearth(t.player).at, Vector2.INF)


## Armies of others within so many metres of a place who have no business there: { t, a }.
func _foes(t: Dictionary, at: Vector2, meters: float, anywhere := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var reach := meters / towns._world.cell_meters()
	for o in towns.towns:
		if o.player == t.player:
			continue
		for a: Dictionary in o.war.armies:
			if armies.ships.ground(o, a) == t.home and a.busy < 0 and not a.runs and a.at.distance_to(at) < reach and (anywhere or a.job.get("player", -1) == t.player or towns.owner_at(a.at, t.home) == t.player) and not armies.fit(a).is_empty():
				out.append({"t": o, "a": a})
	return out


## Wears an army down, the gang that is best off first, but never to nothing.
func _wear(a: Dictionary, much: float, all := false) -> void:
	var some := armies.fit(a)
	some.sort_custom(func(x, y): return x.left > y.left)
	for c: Dictionary in some if all else some.slice(0, 1):
		c.left = maxf(c.left - much, minf(float(rules.least), c.left))


func _shoot(t: Dictionary, b: Dictionary) -> void:
	b.rest = maxf(b.get("rest", 0.0) - WGTowns.STEP, 0.0)
	if b.rest > 0.0 or not ready_for(b, "turret"):
		return
	var some := _foes(t, b.at, float(rules.turret.reach))
	if some.is_empty():
		return
	var hands := crew(t, b)
	if hands == 0:
		return
	some.sort_custom(func(x, y): return x.a.at.distance_squared_to(b.at) < y.a.at.distance_squared_to(b.at))
	b.rest = float(rules.turret.every) / (1.0 if hands > 1 else 0.65)
	_wear(some[0].a, float(rules.turret.hurt))
	_show("shot", b.at, some[0].a.at)
	told.emit(t.player, "shot", some[0].t.player, some[0].a.at, b.at)
	told.emit(some[0].t.player, "hit", t.player, some[0].a.at, b.at)


## Pulls down armies and spies that fly past.
func _cast(t: Dictionary, b: Dictionary) -> void:
	b.rest = maxf(b.get("rest", 0.0) - WGTowns.STEP, 0.0)
	if b.rest > 0.0 or not ready_for(b, "net_cage"):
		return
	var reach := float(rules.net_cage.reach) / towns._world.cell_meters()
	for o in towns.towns:
		if o.player == t.player:
			continue
		var some: Array = o.war.armies.filter(func(a): return a.busy < 0)
		if not o.war.get("spy", {}).is_empty():
			some.append(o.war.spy)
		for who: Dictionary in some:
			# Nobody is dropped into water or onto a cliff.
			if who.get("goes", "") != "fly" or who.path.is_empty() or who.at.distance_to(b.at) > reach or not towns._stands(o.home, who.at):
				continue
			b.rest = float(rules.net_cage.every)
			who.held = float(rules.net_cage.hold)
			who.goes = ""
			if who.has("seen"):
				who.seen[t.player] = maxf(who.seen.get(t.player, 0.0), who.held)
			_show("net", b.at, who.at)
			told.emit(t.player, "netted", o.player, who.at, b.at)
			told.emit(o.player, "caught", t.player, who.at, b.at)
			return


func _wait_for_a_foot(t: Dictionary, b: Dictionary) -> void:
	if not ready_for(b, "mine"):
		return
	var some := _foes(t, b.at, float(rules.mine.reach), true).filter(func(f): return f.a.get("goes", "") != "fly")
	if some.is_empty():
		return
	for f: Dictionary in some:
		_wear(f.a, float(rules.mine.hurt), true)
		f.a.held = maxf(f.a.get("held", 0.0), float(rules.mine.stun))
		told.emit(f.t.player, "hit", t.player, b.at, b.at)
	_show("blast", b.at, b.at)
	told.emit(t.player, "blast", some[0].t.player, b.at, b.at)
	t.buildings.erase(b)
	towns.leave(t, b.id)


func _show(what: String, from: Vector2, to: Vector2) -> void:
	sights.append({"what": what, "from": from, "to": to, "at": towns.clock})


## How fast an army or a spy gets along here: 0 while it hangs in a net or lies on its back, less than 1 in a trench.
func drag(t: Dictionary, who: Dictionary) -> float:
	if who.get("held", 0.0) > 0.0:
		who.held -= WGTowns.STEP
		if who.held <= 0.0:
			who.erase("held")
		return 0.0
	if not exists() or who.path.is_empty() or who.get("goes", "") == "fly":
		return 1.0
	var reach := float(rules.trench.reach) / towns._world.cell_meters()
	for o in towns.towns:
		if o.player != t.player and o.home == who.get("on", t.home):
			for b: Dictionary in o.buildings:
				if b.at.distance_to(who.at) < reach and ready_for(b, "trench"):
					return float(rules.trench.slow)
	return 1.0


# --- Battles -------------------------------------------------------------------------------

## How far from a hearth the fight for it begins, in metres, for somebody who comes from a place: outside the wall and every
## tower, trench and mine on that side. 0 if nothing protects it there.
func front(player: int, heart: Vector2, from: Vector2) -> float:
	if not exists():
		return 0.0
	var m := towns._world.cell_meters()
	var out := 0.0
	for b: Dictionary in towns.towns[player].buildings:
		var what: String = towns.kinds[b.kind].get("works", "")
		if what == "" or not ready_for(b, what):
			continue
		var off: Vector2 = b.at - heart
		if off.length() * m < float(rules.siege) and absf(off.angle_to(from - heart)) < FRONT:
			out = maxf(out, off.length() * m + 60.0)
	if not standing(player).is_empty() and heart == towns.towns[player].buildings[0].at:
		out = maxf(out, WGCity.wall_reach(towns, player) + 60.0)
	return out


## What stands on the field of a battle: { works, ring }, see WGBattleField. Places are in cells.
func on_field(war: Dictionary) -> Dictionary:
	var m := towns._world.cell_meters()
	var out := {"works": [], "ring": {}, "town": war.type == "town"}
	if out.town:
		# Room for the attackers to line up behind the last of the defenses.
		out.arena = front(war.sides[1].player, war.at, war.at + war.come) + 200.0
	if not exists():
		return out
	for s: Dictionary in war.sides:
		var t := towns.towns[s.player]
		for b: Dictionary in t.buildings:
			var what: String = towns.kinds[b.kind].get("works", "")
			if what != "" and ready_for(b, what) and b.at.distance_to(war.at) * m < WGBattleField.LARGEST:
				out.works.append({"id": b.id, "kind": what, "at": b.at, "turn": b.turn, "player": t.player, "radius": float(towns.kinds[b.kind].radius), "crew": crew(t, b)})
	var home: int = war.sides[1].player
	if war.type == "town" and standing(home):
		var size := WGCity.size_of(towns, home)
		var plan := WGCity.plan(towns, home, size.most, size.wall, 0)
		if not plan.line.is_empty():
			out.ring = {"player": home, "kind": size.wall, "age": towns.age_of(home), "health": float(standing(home).health), "left": wall(home).left, "line": plan.line, "pieces": plan.ring, "stretch": float(rules.stretch)}
	return out


## Brings back what became of the works of both sides. A mine that went off is gone, and what was broken down has to be
## built up again, by its crew if it had one.
func after(result: Dictionary) -> void:
	for w: Dictionary in result.get("works", []):
		var t := towns.towns[w.player]
		if w.id < 0:
			wall(w.player).left = minf(wall(w.player).left, w.left)
			continue
		var b := towns.building(w.player, w.id)
		if b.is_empty() or w.left > 0.0:
			continue
		if towns.kinds[b.kind].works == "mine":
			t.buildings.erase(b)
			towns.leave(t, b.id)
			continue
		b.done = 0.4
		for v: Dictionary in t.folk:
			if v.job.get("do", "") == "man" and v.job.id == b.id:
				v.job = {"do": "build", "id": b.id}
				towns._begin(t, v)
		told.emit(w.player, "down", w.player, b.at, b.at)


# --- Where they belong ---------------------------------------------------------------------

## Good places for a work of a nation, the best first, like WGTowns.places(): towers just inside the wall, cages next to
## the hearth, and lines of trenches and mines where the ways that others come by are narrowest.
static func spots(of: WGTowns, player: int, kind: String, most: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t := of.towns[player]
	var m := of._world.cell_meters()
	var home: Vector2 = of.hearth(player).at
	var what: String = of.kinds[kind].get("works", "")
	var others := of.towns.filter(func(o): return o.player != player and o.home == t.home)
	others.sort_custom(func(a, b): return home.distance_squared_to(a.buildings[0].at) < home.distance_squared_to(b.buildings[0].at))
	var ways: Array[PackedVector2Array] = []
	for o in others.slice(0, 3):
		var way := of._on_foot(player, home, o.buildings[0].at, t.home)
		if not way.is_empty():
			ways.append(way)
	if ways.is_empty():
		ways.append(PackedVector2Array([home, home + Vector2(300.0 / m, 0)]))
	if of.kinds[kind].has("row"):
		for way in ways:
			var some := _across(of, player, kind, way).filter(func(p): return out.all(func(o): return o.at.distance_to(p.at) * m > 30.0))
			if out.is_empty() or out.size() + some.size() <= most:
				out.append_array(some.slice(0, most))
		return out
	var tries: Array = {"turret": [[118.0, 26.0], [118.0, -26.0], [165.0, 30.0], [165.0, -34.0], [80.0, 40.0]], "net_cage": [[62.0, 45.0], [62.0, -45.0], [110.0, 60.0]]}.get(what, [])
	for one: Array in tries:
		for way in ways:
			if out.size() >= most:
				return out
			var p := _along(way, one[0] / m)
			if p.is_empty():
				continue
			var cell := of._room_near(t, kind, p.at + p.way.orthogonal() * one[1] / m, 3)
			if cell != Vector2.INF and out.all(func(o): return o.at.distance_to(cell) * m > 40.0):
				out.append({"at": cell, "turn": of.turn_at(player, kind, cell), "role": "guard"})
	return out


## The place so many cells down a way, and which way it leads there.
static func _along(way: PackedVector2Array, far: float) -> Dictionary:
	for i in way.size() - 1:
		var long := way[i].distance_to(way[i + 1])
		if far <= long and long > 0.0:
			return {"at": way[i].lerp(way[i + 1], far / long), "way": (way[i + 1] - way[i]) / long}
		far -= long
	return {}


## A line across a way, where the land beside it leaves the least room.
static func _across(of: WGTowns, player: int, kind: String, way: PackedVector2Array) -> Array[Dictionary]:
	var m := of._world.cell_meters()
	var home: String = of.towns[player].home
	var best := PackedVector2Array()
	var least := INF
	# Mines lie a little further out than trenches.
	var from := 190.0 if of.kinds[kind].works == "trench" else 235.0
	for i in 8:
		var p := _along(way, (from + i * 30.0) / m)
		if p.is_empty():
			break
		if of.towns[player].buildings.any(func(b): return b.kind == kind and b.at.distance_to(p.at) * m < 60.0):
			# There is a line already.
			continue
		var ends := PackedVector2Array()
		for side: float in [-1.0, 1.0]:
			var far := 0.0
			while far < float(of.line_rules.choke) * 0.5 and of._stands(home, p.at + p.way.orthogonal() * side * (far + 8.0) / m):
				far += 8.0
			ends.append(p.at + p.way.orthogonal() * side * far / m)
		# Closer to home is better if it makes no difference.
		var long := ends[0].distance_to(ends[1]) * m + i * 6.0
		if long < least and of._stands(home, p.at):
			least = long
			best = ends
	var out: Array[Dictionary] = []
	if best:
		for p in pieces(of, player, kind, best):
			if p.why == "":
				out.append({"at": p.at, "turn": p.turn, "role": "guard"})
	return out


# --- Lines ---------------------------------------------------------------------------------

## The stretches of a trench or a minefield along a line that somebody drew, in cells: { at, turn, why ("" if it fits) }. Where
## something is in the way they move a little to the side. known keeps what was found out while the line is still growing.
static func pieces(of: WGTowns, player: int, kind: String, line: PackedVector2Array, known := {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if line.is_empty():
		return out
	var m := of._world.cell_meters()
	var every := float(of.kinds[kind].row) / m
	var long := 0.0
	for i in line.size() - 1:
		long += line[i].distance_to(line[i + 1])
	var home: Vector2 = of.hearth(player).at
	for i in clampi(roundi(long / every), 1, int(of.line_rules.longest)):
		var at := line[0]
		var turn := of.turn_at(player, kind, at)
		if long > every * 0.5:
			var a := _on_line(line, i * every)
			var b := _on_line(line, minf((i + 1) * every, long))
			at = (a + b) * 0.5
			turn = (b - a).angle()
			# The stakes point away from home.
			if Vector2(sin(turn), -cos(turn)).dot(at - home) < 0.0:
				turn += PI
		var key := Vector2i((at * 8.0).round())
		if not known.has(key):
			var found := {"at": at, "why": of.place_refusal(player, kind, at)}
			for off: float in [8.0, -8.0, 15.0, -15.0]:
				if found.why == "" or long <= every * 0.5:
					break
				var spot := at + Vector2(-sin(turn), cos(turn)) * off / m
				if of.place_refusal(player, kind, spot) == "":
					found = {"at": spot, "why": ""}
			known[key] = found
		var one: Dictionary = known[key]
		var why: String = one.why
		if why == "" and out.any(func(o): return o.why == "" and o.at.distance_to(one.at) < every * 0.6):
			why = "The line crosses itself."
		out.append({"at": one.at, "turn": turn, "why": why})
	return out


static func _on_line(line: PackedVector2Array, far: float) -> Vector2:
	var p := _along(line, far)
	return p.at if p else line[-1]


## What drawing a line would do now: { pieces, fits (how many would be built), cost, why (nothing can be built, or "") }.
func plan(player: int, kind: String, line: PackedVector2Array, known := {}) -> Dictionary:
	var some := pieces(towns, player, kind, line, known)
	var price := towns.cost_of(player, kind)
	var short := towns.lacks(player, kind)
	var most := towns.most_of(player, kind)
	var left := 0
	if short == "":
		left = most - towns.towns[player].buildings.filter(func(b): return b.kind == kind).size() if most >= 0 else some.size()
		for good: String in price:
			if float(price[good]) > 0.0:
				left = mini(left, int(towns.has(player, good) / float(price[good])))
	var out := {"pieces": some, "fits": 0, "cost": {}, "why": short}
	for p in some:
		if p.why != "":
			if out.why == "":
				out.why = p.why
			continue
		if out.fits >= left:
			p.why = short if short != "" else "Not enough resources for the whole line."
			continue
		out.fits += 1
	for good: String in price:
		out.cost[good] = int(price[good]) * out.fits
	if out.fits > 0:
		out.why = ""
	return out


## Builds a trench or a minefield along a line. Returns why not, or "".
func draw(player: int, kind: String, line: PackedVector2Array) -> String:
	if not towns.kinds.get(kind, {}).has("row"):
		return "Unavailable."
	var p := plan(player, kind, line)
	if p.fits == 0:
		return p.why if p.why != "" else "Draw the line on the ground."
	return _lay(player, kind, p.pieces.filter(func(one): return one.why == ""))


## Puts up what plan() or spots() found. A few goblins or an army nearby build one stretch after the other.
func _lay(player: int, kind: String, some: Array) -> String:
	var t := towns.towns[player]
	var row := -1
	var calls: Array[Dictionary] = []
	for p: Dictionary in some:
		if towns.lacks(player, kind) != "":
			break
		towns.pay(player, towns.cost_of(player, kind))
		var b := towns._add_building(t, kind, p.at, 0.0)
		b.turn = p.turn
		row = b.id if row < 0 else row
		b.row = row
		towns.happened.emit(player, "placed", b.id)
		if towns.kinds[kind].get("field", false) and towns._army_at(player, p.at, towns.hands_of(kind)):
			b.army = true
		else:
			calls.append(b)
	if row < 0:
		return towns.lacks(player, kind)
	var hands := mini(ceili(calls.size() / 3.0), int(rules.line.hands))
	for i in hands:
		towns._call_builder(t, calls[i * calls.size() / hands])
	return ""


## Whoever finished a stretch of a line goes on with the next one that nobody builds. Returns false if there is none.
static func go_on(of: WGTowns, t: Dictionary, v: Dictionary, last: Dictionary) -> bool:
	var best := {}
	for b: Dictionary in t.buildings:
		if b.done < 1.0 and b.get("row", -1) == last.row and not b.has("army") and not b.get("ruin", false):
			if (best.is_empty() or b.at.distance_squared_to(last.at) < best.at.distance_squared_to(last.at)) and t.folk.all(func(o): return o.job.get("id", -1) != b.id):
				best = b
	if best:
		v.job = {"do": "build", "id": best.id}
		of._begin(t, v)
	return not best.is_empty()


# --- Nations that run themselves -----------------------------------------------------------

## One round of decisions: crews first, then a higher wall, then something new from the plan.
func _think(t: Dictionary) -> void:
	for b: Dictionary in t.buildings:
		if ready_for(b, "turret") and towns.workers(t.player, b.id) == 0 and t.folk.size() > int(rules.from_folk) / 2:
			var some: Array = t.folk.filter(func(v): return v.load.is_empty() and v.phase != "held" and v.job.get("do", "gather") == "gather")
			if not some.is_empty():
				some.sort_custom(func(x, y): return x.at.distance_squared_to(b.at) < y.at.distance_squared_to(b.at))
				towns.assign(t.player, some[0].id, {"id": b.id})
				return
	if t.has("rebel") or towns.people(t.player) < int(rules.from_folk) or t.buildings.any(func(b): return b.done < 1.0 and not b.get("ruin", false)):
		return
	if towns.enough(t.player, "town"):
		return
	# Somebody who can't raise an army yet does that first.
	if armies._house(t.player, "train").is_empty():
		return
	if raise_refusal(t.player) == "" and _can_spare(t, next_step(t.player).cost):
		raise(t.player)
		return
	var next := wants(t.player)
	if next == "" or towns.lacks(t.player, next) != "" or not _can_spare(t, towns.cost_of(t.player, next)):
		return
	if towns.kinds[next].has("row"):
		# A line across the way that is still open, if there is enough for all of it.
		var line := towns.places(t.player, next, 12)
		var price := {}
		for good: String in towns.cost_of(t.player, next):
			price[good] = towns.cost_of(t.player, next)[good] * line.size()
		if not line.is_empty() and _can_spare(t, price):
			_lay(t.player, next, line)
		return
	var plots := towns.places(t.player, next, 3)
	for p in plots:
		if towns.build(t.player, next, p.at, p) == "":
			return


func _can_spare(t: Dictionary, cost: Dictionary) -> bool:
	return cost.keys().all(func(good): return t.goods[good] >= float(cost[good]) * 1.5)


## The next defense that a nation that runs itself would build, or "". Nets are only for those with winged neighbors.
func wants(player: int) -> String:
	var t := towns.towns[player]
	# A line counts once, however long it is.
	var rows := {}
	for b: Dictionary in t.buildings:
		rows[int(b.get("row", b.id))] = b.kind
	var have: Array = rows.values()
	for kind: String in rules.plan:
		if kind in have:
			have.erase(kind)
			continue
		if towns.kinds[kind].get("works", "") == "net_cage" and not towns.towns.any(func(o): return o.player != player and o.home == t.home and towns.nature(o.player).get("ways", []).has("air")):
			continue
		return kind
	return ""


## Whether an army has anything that gets it past a wall in good time: beasts, siege weapons, or people who climb, dig or fly.
func breaks_walls(player: int, a: Dictionary) -> bool:
	if ["air", "climb", "dig"].any(func(w): return towns.nature(player).get("ways", []).has(w)):
		return true
	return armies.fit(a).any(func(c): return float(armies.kinds[c.kind].get("breaks", 0.0)) > float(rules.breaks))


## How much a nation that runs itself shies away from storming a town with this army, as a factor on the distance.
func dread(player: int, a: Dictionary, them: int) -> float:
	var stands := standing(them)
	if stands.is_empty() or breaks_walls(player, a):
		return 1.0
	return 1.0 + float(stands.health) * wall(them).left / 120.0
