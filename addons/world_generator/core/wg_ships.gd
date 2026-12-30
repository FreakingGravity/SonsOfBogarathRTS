@tool
class_name WGShips
extends RefCounted
## How armies get from one ground to another: from the land into the caves, and into the sea.
##
## On foot they go through the cave entrances from the start, slowly and where everybody can see and fight them. Between the
## land and the sea they need Diving Bells, an idea that gives "crossing". A warship is the fast way to anywhere. It is a
## unit card in an army, one for each army at most, and every nation may build any of the four kinds.
##
## Such a trip is a list of legs, { on, path }. on is the ground it leads over: "land", "sea" or "deep". A leg on foot also has
## how it is travelled in "how". An army that is not on the ground of its own people has that ground in "on", and one that
## crosses on foot has "afoot".

## How fast an army on foot is on ground that is not its own, under water with Diving Bells, and in the mouth of a cave.
const STRANGE := 0.65
const DIVING := 0.45
const MOUTH := 0.16
## How far the mouth of a cave reaches, in metres.
const MOUTH_REACH := 45.0

var towns: WGTowns
var kinds := {}
var rules := {}

var _known: WGWorld
var _doors: Array[Vector2] = []


func _init(of: WGArmies) -> void:
	towns = of.towns
	kinds = of.kinds


## Which kind of warship suits a nation, and what it builds when it runs itself: the id of a gang, or "" if the tables have none.
func kind_of(player: int) -> String:
	var n := towns.nature(player)
	# What they were born with, not what research gave them. Nobody trades a hull for another halfway.
	var ways: Array = n.get("born", n.get("ways", []))
	var home: String = towns.towns[player].home
	var how := "sail"
	if ways.has("air"):
		how = "air"
	elif home == "deep":
		# Whatever else they can do, a hull is of little use down there.
		how = "dig"
	elif home == "sea":
		how = "dive"
	elif ways.has("dig"):
		how = "dig"
	elif ways.has("sea"):
		how = "dive"
	elif not towns.towns.any(func(o): return o.home == "sea"):
		# Nobody to visit by water.
		how = "dig" if towns.towns.any(func(o): return o.home == "deep") else "air"
	for id: String in kinds:
		if kinds[id].get("ship", "") == how:
			return id
	return ""


## The warship of an army that is ready to sail, or {}.
func of(a: Dictionary) -> Dictionary:
	for c: Dictionary in a.cards:
		if c.done >= 1.0 and kinds[c.kind].has("ship"):
			return kinds[c.kind]
	return {}


func has(a: Dictionary) -> bool:
	return a.cards.any(func(c): return kinds[c.kind].has("ship"))


## The ground an army is on.
func ground(t: Dictionary, a: Dictionary) -> String:
	return a.get("on", t.home)


## What ground there is at a place of the surface: "land", "sea" or "" for neither.
func surface(cell: Vector2) -> String:
	return "land" if towns._stands("land", cell) else ("sea" if towns._stands("sea", cell) else "")


## How fast an army with a ship travels right now, against its pace on foot.
func pace(a: Dictionary, ship: Dictionary) -> float:
	var out := float(ship.travel)
	if ship.ship in ["sail", "dive"]:
		var c := Vector2i(a.at.floor())
		var on: String = "deep" if a.get("sails_on", "") == "deep" else "land"
		if not towns._wet(on, a.at):
			out *= 0.55
	return out


## How fast an army goes on foot right now, against a plain goblin on its own ground.
func stride(t: Dictionary, a: Dictionary) -> float:
	var on := ground(t, a)
	var out := towns.speed(t, a) if on == t.home else STRANGE
	if on != t.home and (on == "sea" or t.home == "sea" and on == "land"):
		out = DIVING
	if a.has("afoot"):
		var m := towns._world.cell_meters()
		for gate in _gates():
			if gate.distance_to(a.at) * m < MOUTH_REACH:
				# One behind the other, with the packs on their heads.
				return minf(out, MOUTH)
	return out


## Whether a nation can cross between the land and the sea without a warship.
func dives(player: int) -> bool:
	return towns.gained(player, "crossing") > 0


## Whether an army could get from one ground to another at all, without looking for the way.
func reaches(player: int, from: String, to: String) -> bool:
	if from == to or dives(player):
		return true
	return "deep" in [from, to] and _gates().any(func(g): return surface(g) == (to if from == "deep" else from))


## Why an army can't walk somewhere, or "". It doesn't look for the way itself, so a hand can ask all the time.
func walk_refusal(player: int, from: Vector2, from_on: String, to: Vector2, to_on: String) -> String:
	if _links(player, from, from_on, to, to_on):
		return ""
	return "No path to that place." if dives(player) or from_on == to_on else "Requires Diving Bells or a warship."


func _links(player: int, from: Vector2, from_on: String, to: Vector2, to_on: String) -> bool:
	if from_on == to_on and (towns.linked(to_on, from, to) or to_on == towns.towns[player].home and not towns.march(player, from, to).is_empty()):
		return true
	if from_on == "deep" and to_on == "deep":
		return false
	if from_on == "deep":
		return _links(player, to, to_on, from, from_on)
	if to_on != "deep":
		return dives(player) and towns.linked("land+sea", from, to)
	return _gates().any(func(g): return towns.linked("deep", g, to) and _to_gate(player, from, from_on, g))


## Whether an army on the surface can walk to the entrance of a cave.
func _to_gate(player: int, from: Vector2, from_on: String, gate: Vector2) -> bool:
	var on := surface(gate)
	if on == "":
		return false
	return on == from_on and towns.linked(on, from, gate) or dives(player) and towns.linked("land+sea", from, gate)


## The entrance to a cave closest to a place, up to so many metres from it. INF if there is none.
func gate_near(cell: Vector2, meters: float) -> Vector2:
	var best := Vector2.INF
	var least := meters / towns._world.cell_meters()
	for gate in _gates():
		if gate.distance_to(cell) < least:
			least = gate.distance_to(cell)
			best = gate
	return best


func _gates() -> Array[Vector2]:
	if _known != towns._world:
		_known = towns._world
		_doors.assign(_known.entrances.map(func(e): return Vector2(e.pos) + Vector2(0.5, 0.5)))
	return _doors


## The legs of a trip on foot. Empty if there is no way.
func walk(player: int, from: Vector2, from_on: String, to: Vector2, to_on: String) -> Array:
	if from_on == to_on:
		var way := _afoot(player, from, to, to_on)
		if way or to_on == "deep":
			return way
	if from_on != "deep" and to_on != "deep":
		return _ashore(towns._on_foot(player, from, to, "land", ["sea"]), from_on, to_on) if dives(player) else []
	if from_on == "deep":
		var back := walk(player, to, to_on, from, from_on)
		# Ways on foot are as good in the other direction.
		var out := []
		for i in range(back.size() - 1, -1, -1):
			var path: PackedVector2Array = back[i].path.duplicate()
			path.reverse()
			out.append(back[i].merged({"path": path}, true))
		return out
	var gates := _gates().duplicate()
	gates.sort_custom(func(a, b): return from.distance_to(a) + to.distance_to(a) < from.distance_to(b) + to.distance_to(b))
	var best := []
	var least := INF
	var tried := 0
	for gate: Vector2 in gates:
		var on := surface(gate)
		if not towns.linked("deep", gate, to) or not _to_gate(player, from, from_on, gate):
			continue
		tried += 1
		if tried > 3 or best and from.distance_to(gate) + to.distance_to(gate) >= least:
			break
		var inner := _afoot(player, gate, to, "deep")
		var outer := walk(player, from, from_on, gate, on) if inner else []
		if outer:
			var far := _length(outer + inner)
			if far < least:
				least = far
				best = outer + inner
	return best


## A way over one kind of ground, as a single leg.
func _afoot(player: int, from: Vector2, to: Vector2, on: String) -> Array:
	var way := {"path": towns._on_foot(player, from, to, on), "how": ""}
	if on == towns.towns[player].home:
		way = towns.march_trip(player, from, to)
	return [{"on": on, "path": way.path, "how": way.how}] if not way.path.is_empty() else []


## Cuts a way over land and sea where it goes into the water and out of it.
func _ashore(way: PackedVector2Array, from_on: String, to_on: String) -> Array:
	if way.is_empty():
		return []
	var out := [{"on": from_on, "path": PackedVector2Array([way[0]]), "how": ""}]
	for i in way.size() - 1:
		var n := ceili(way[i].distance_to(way[i + 1]))
		for k in range(1, n + 1):
			var at := way[i].lerp(way[i + 1], float(k) / n)
			var on := surface(at)
			var leg: Dictionary = out[-1]
			if on != "" and on != leg.on:
				leg.path.append(at)
				out.append({"on": on, "path": PackedVector2Array([at]), "how": ""})
			elif k == n:
				leg.path.append(at)
	if out[-1].on != to_on:
		out.append({"on": to_on, "path": PackedVector2Array([way[-1], way[-1]]), "how": ""})
	return out.filter(func(leg): return leg.path.size() > 1)


static func _length(legs: Array) -> float:
	var out := 0.0
	for leg: Dictionary in legs:
		for i in leg.path.size() - 1:
			out += leg.path[i].distance_to(leg.path[i + 1])
	return out


## The legs of a trip by ship from one place and ground to another. Empty if there is no way.
func trip(player: int, ship: Dictionary, from: Vector2, from_on: String, to: Vector2, to_on: String) -> Array:
	if ship.ship == "dig":
		return [{"on": to_on, "path": PackedVector2Array([from, to])}]
	if from_on == "deep" and to_on == "deep":
		var way := _inside(player, ship, from, to)
		return [{"on": "deep", "path": way}] if not way.is_empty() else []
	if from_on != "deep" and to_on != "deep":
		return [{"on": to_on, "path": _outside(player, ship, from, to)}]
	# Through the entrance that makes the shortest way.
	var gates := _gates().duplicate()
	gates.sort_custom(func(a, b): return from.distance_to(a) + to.distance_to(a) < from.distance_to(b) + to.distance_to(b))
	for gate: Vector2 in gates.slice(0, 8):
		if to_on == "deep":
			var last := _inside(player, ship, gate, to)
			if not last.is_empty():
				return [{"on": surface(gate) if surface(gate) != "" else "land", "path": _outside(player, ship, from, gate)}, {"on": "deep", "path": last}]
		else:
			var first := _inside(player, ship, from, gate)
			if not first.is_empty():
				return [{"on": "deep", "path": first}, {"on": to_on, "path": _outside(player, ship, gate, to)}]
	return []


## Over the surface. Ships that float go around rock where they can.
func _outside(player: int, ship: Dictionary, from: Vector2, to: Vector2) -> PackedVector2Array:
	if ship.ship != "air":
		var way := towns._on_foot(player, from, to, "land", ["sea"])
		if not way.is_empty():
			return way
	return PackedVector2Array([from, to])


func _inside(player: int, ship: Dictionary, from: Vector2, to: Vector2) -> PackedVector2Array:
	return towns._on_foot(player, from, to, "deep", ["air"] if ship.ship == "air" else ["sea"])
