@tool
class_name WGShips
extends RefCounted
## Warships. Every kind of creature builds one of its own: those who fly an airship, those who dig a burrower, those at home in the
## water a submarine, and everybody else a boat. A warship is a unit card in an army, one for each army at most, and
## carries that army to nations that live where nobody else gets: from the land into the sea and down into the caves.
##
## A trip by ship is a list of legs, { on, path }. on is the ground it leads over: "land", "sea" or "deep". An army
## that is not on the ground of its own people has that ground in "on". Without its ship it finds its way home on foot.

var towns: WGTowns
var kinds := {}
var rules := {}


func _init(of: WGArmies) -> void:
	towns = of.towns
	kinds = of.kinds


## Which kind of warship a nation builds: the id of a gang, or "" if the tables have none.
func kind_of(player: int) -> String:
	var n := towns.nature(player)
	# What they were born with, not what research gave them. Nobody trades a hull for another halfway.
	var ways: Array = n.get("born", n.get("ways", []))
	var home: String = towns.towns[player].home
	var how := "sail"
	if ways.has("air"):
		how = "air"
	elif home == "sea" or ways.has("sea"):
		how = "dive"
	elif ways.has("dig") or home == "deep":
		how = "dig"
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


## The legs of a trip from one place and ground to another. Empty if there is no way.
func trip(player: int, ship: Dictionary, from: Vector2, from_on: String, to: Vector2, to_on: String) -> Array:
	if ship.ship == "dig":
		return [{"on": to_on, "path": PackedVector2Array([from, to])}]
	if from_on == "deep" and to_on == "deep":
		var way := _inside(player, ship, from, to)
		return [{"on": "deep", "path": way}] if not way.is_empty() else []
	if from_on != "deep" and to_on != "deep":
		return [{"on": to_on, "path": _outside(player, ship, from, to)}]
	# Through the entrance that makes the shortest way.
	var gates: Array = towns._world.entrances.map(func(e): return Vector2(e.pos) + Vector2(0.5, 0.5))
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


## Makes the maps ships find their way on, so the first trip doesn't hold up the game.
func chart(player: int) -> void:
	var kind := kind_of(player)
	if kind == "" or kinds[kind].ship in ["dig"]:
		return
	if kinds[kind].ship != "air":
		towns._wide_grid("land+sea")
