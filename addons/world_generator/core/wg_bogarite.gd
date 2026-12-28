@tool
class_name WGBogarite
extends RefCounted
## What sets off the world deck. Nations gather power from bogarite crystals, distil it into magic
## spheres and take the spheres to the shrine in their home base. A full shrine makes the world draw.
##
## This keeps the score only. The game decides who gathers and carries, calls the functions below, and
## draws when draw_due is emitted. Every number comes from the "bogarite" entry of the roll tables.

## A nation filled its shrine and the deck is ready.
signal draw_due(player: int)

var rules := {}
## One per nation: { power, distilling (seconds left, 0 when idle), spheres, shrine }.
var nations: Array[Dictionary] = []
## Nations with a full shrine, in the order they filled it.
var waiting: Array[int] = []
## Seconds until the deck can draw again.
var rest := 0.0

## Power missing from each crystal, by id. Full crystals are not listed.
var _taken := {}
var _crystals := {}


func _init(world: WGWorld = null, tables: WGTables = null) -> void:
	if tables:
		rules = tables.bogarite
	if world:
		use(world)
		for i in world.starts.size():
			nations.append({"power": 0.0, "distilling": 0.0, "spheres": 0, "shrine": 0})


## Call this after the world changed. A crystal that lost its ground gives nothing until it is back.
func use(world: WGWorld) -> void:
	_crystals.clear()
	for c in world.crystals:
		_crystals[c.id] = c


## Power a crystal holds now.
func power_of(id: int) -> float:
	return float(_crystals[id].power) - _taken.get(id, 0.0) if _crystals.has(id) else 0.0


## Moves power from a crystal to a nation. Returns how much there was to take.
func gather(player: int, id: int, amount: float) -> float:
	var got := clampf(amount, 0.0, power_of(id))
	if got > 0.0:
		_taken[id] = _taken.get(id, 0.0) + got
		nations[player].power += got
	return got


## Starts distilling one sphere. False if a sphere is under way already or the power is short.
func distill(player: int) -> bool:
	var n := nations[player]
	if n.distilling > 0.0 or n.power < rules.sphere_power:
		return false
	n.power -= rules.sphere_power
	n.distilling = maxf(rules.distill_seconds, 0.001)
	return true


## Hands spheres to a carrier. Returns how many there were. Only offer() counts for the shrine.
func pick_up(player: int, count := 1) -> int:
	var got := mini(count, nations[player].spheres)
	nations[player].spheres -= got
	return got


## Lays spheres in a nation's shrine. Returns how many fitted.
func offer(player: int, count := 1) -> int:
	var n := nations[player]
	var fits := mini(count, int(rules.spheres_per_draw) - n.shrine)
	n.shrine += fits
	if n.shrine >= int(rules.spheres_per_draw) and not player in waiting:
		waiting.append(player)
	return fits


## Lets time pass: crystals regrow, spheres are finished, and a waiting shrine sets off a draw.
func pass_time(seconds: float) -> void:
	for id: int in _taken.keys():
		if _crystals.has(id):
			_taken[id] -= _crystals[id].regrow * seconds / 60.0
			if _taken[id] <= 0.0:
				_taken.erase(id)
	for n in nations:
		if n.distilling > 0.0:
			n.distilling = maxf(n.distilling - seconds, 0.0)
			if n.distilling == 0.0:
				n.spheres += 1
	rest = maxf(rest - seconds, 0.0)
	if rest == 0.0 and not waiting.is_empty():
		var player: int = waiting.pop_front()
		nations[player].shrine = 0
		rest = rules.rest_seconds
		draw_due.emit(player)


## The fullest crystal of those that lie nearest to a nation, or -1.
func best_crystal(player: int) -> int:
	var best := -1
	for id: int in _crystals:
		if _crystals[id].near == player and (best < 0 or power_of(id) > power_of(best)):
			best = id
	return best


## A stand-in for the workers of one nation, until the game has them: gathers, distils and carries.
func work(player: int, seconds: float) -> void:
	var id := best_crystal(player)
	# A few spheres in stock are enough.
	if id >= 0 and nations[player].power < rules.sphere_power * 2.0:
		gather(player, id, rules.gather * seconds / 60.0)
	distill(player)
	var n := nations[player]
	if n.spheres > 0 and n.shrine < int(rules.spheres_per_draw):
		offer(player, pick_up(player, int(rules.spheres_per_draw) - n.shrine))


func untouched() -> bool:
	return _taken.is_empty() and rest == 0.0 and nations.all(func(n): return n.power == 0.0 and n.distilling == 0.0 and n.spheres == 0 and n.shrine == 0)


func to_dict() -> Dictionary:
	return {"nations": nations.duplicate(true), "waiting": waiting.duplicate(), "rest": rest, "taken": _taken.duplicate()}


static func from_dict(d: Dictionary, world: WGWorld, tables: WGTables) -> WGBogarite:
	var out := WGBogarite.new(world, tables)
	# Another number of nations on the same seed starts over.
	if d.get("nations", []).size() == out.nations.size():
		out.nations.assign(d.nations.duplicate(true))
		out.waiting.assign(d.waiting)
		out.rest = d.rest
		out._taken = d.taken.duplicate()
	return out
