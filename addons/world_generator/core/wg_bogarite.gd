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
## The same in a match, where only the nation that owns the shrine plays a card.
signal world_due(player: int)

## Distances from a shrine to the workshop around it, best first, and the number of directions to choose from.
const WORKSHOP_METERS: Array[float] = [84.0, 68.0, 110.0]
const WAYS := 10

var rules := {}
## One per nation: { power, distilling (seconds left, 0 when idle), spheres, shrine, made (spheres so far) }.
var nations: Array[Dictionary] = []
## Extraction towers by the id of their crystal: { player, tier }. Tiers count from 0. See "towers" in the
## roll tables.
var towers := {}
## Who draws from a crystal with an army on it, by its id. A tower there fills their sacks as well. See WGWorks.
var holders := {}
## True once the towns of a match do the work. Then the numbers under "match" count.
var matched := false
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
			enlist(i)


## Makes sure a nation has its entry.
func enlist(player: int) -> void:
	while nations.size() <= player:
		nations.append({"power": 0.0, "distilling": 0.0, "spheres": 0, "shrine": 0, "made": 0})


## A number that is another one in a match, such as "sphere_power".
func rule(key: String) -> float:
	return float(rules.get("match", {}).get(key, rules[key]) if matched else rules[key])


## How much faster something goes in a match: "gather" for towers, "regrow" for crystals.
func times(key: String) -> float:
	return float(rules.get("match", {}).get(key, 1.0)) if matched else 1.0


## What a crystal can give in a minute at some pace: that much while there is something left in it, and what regrows after that.
func flow_of(id: int, pace: float) -> float:
	if not _crystals.has(id):
		return 0.0
	return pace if power_of(id) > 1.0 else minf(pace, float(_crystals[id].regrow) * times("regrow") * (tower_rules(id).regrow if towers.has(id) else 1.0))


## Call this after the world changed. A crystal that lost its ground gives nothing until it is back.
func use(world: WGWorld) -> void:
	_crystals.clear()
	for c in world.crystals:
		_crystals[c.id] = c


## Power a crystal holds now.
func power_of(id: int) -> float:
	return float(_crystals[id].power) - _taken.get(id, 0.0) if _crystals.has(id) else 0.0


## Takes power out of a crystal that somebody has to carry home first, see WGWorks. Returns how much there was.
func draw(id: int, amount: float) -> float:
	var got := clampf(amount, 0.0, power_of(id))
	if got > 0.0:
		_taken[id] = _taken.get(id, 0.0) + got
	return got


## Power arrives at the hearth of a nation. Returns how much of it there was room for.
func deliver(player: int, amount: float) -> float:
	var n := nations[player]
	var fits := clampf(amount, 0.0, maxf(float(n.get("cap", INF)) - n.power, 0.0))
	n.power += fits
	return fits


## Moves power from a crystal to a nation. Returns how much there was to take.
func gather(player: int, id: int, amount: float) -> float:
	var got := clampf(minf(amount, float(nations[player].get("cap", INF)) - nations[player].power if matched else INF), 0.0, power_of(id))
	if got > 0.0:
		_taken[id] = _taken.get(id, 0.0) + got
		nations[player].power += got
	return got


## Sets an extraction tower on a crystal. It gathers by itself as time passes. What it costs is up to
## the game. False if the crystal is gone or already has one.
func build_tower(player: int, id: int) -> bool:
	if not _crystals.has(id) or towers.has(id):
		return false
	towers[id] = {"player": player, "tier": 0}
	return true


## Makes a tower one tier better. False if there is none or it is the best already.
func upgrade_tower(id: int) -> bool:
	if not towers.has(id) or towers[id].tier >= rules.towers.size() - 1:
		return false
	towers[id].tier += 1
	return true


func remove_tower(id: int) -> void:
	towers.erase(id)


## The numbers of a tower: { name, gather, regrow }.
func tower_rules(id: int) -> Dictionary:
	return rules.towers[mini(towers[id].tier, rules.towers.size() - 1)]


## The crystal where a nation would build next, or -1 if all of its crystals have towers.
func next_site(player: int) -> int:
	return _best(player, func(id): return not towers.has(id))


## The crystal of a nation's lowest tower that can still get better, or -1.
func next_upgrade(player: int) -> int:
	var best := -1
	for id: int in towers:
		var t: Dictionary = towers[id]
		if t.player == player and _crystals.has(id) and t.tier < rules.towers.size() - 1 and (best < 0 or t.tier < towers[best].tier):
			best = id
	return best


## Starts distilling one sphere. False if a sphere is under way already or the power is short.
func distill(player: int) -> bool:
	var n := nations[player]
	if n.distilling > 0.0 or n.power < rule("sphere_power"):
		return false
	n.power -= rule("sphere_power")
	n.distilling = maxf(rule("distill_seconds"), 0.001)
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
			_taken[id] -= _crystals[id].regrow * times("regrow") * (tower_rules(id).regrow if towers.has(id) else 1.0) * seconds / 60.0
			if _taken[id] <= 0.0:
				_taken.erase(id)
	for id: int in towers:
		# What the towers of a town draw is hauled home, see WGWorks.
		if not towers[id].get("town", false):
			gather(towers[id].player, id, tower_rules(id).gather * times("gather") * seconds / 60.0)
	for n in nations:
		if n.distilling > 0.0:
			n.distilling = maxf(n.distilling - seconds, 0.0)
			if n.distilling == 0.0:
				n.spheres += 1
				n.made += 1
	rest = maxf(rest - seconds, 0.0)
	if rest == 0.0 and not waiting.is_empty():
		var player: int = waiting.pop_front()
		nations[player].shrine = 0
		rest = rules.rest_seconds
		if matched:
			world_due.emit(player)
		else:
			draw_due.emit(player)


## The fullest crystal of those that lie nearest to a nation, or -1.
func best_crystal(player: int) -> int:
	return _best(player, func(_id): return true)


func _best(player: int, fits: Callable) -> int:
	var best := -1
	for id: int in _crystals:
		if _crystals[id].near == player and fits.call(id) and (best < 0 or power_of(id) > power_of(best)):
			best = id
	return best


## A stand-in for the workers of one nation, until the game has them: gathers, builds, distils and carries.
func work(player: int, seconds: float) -> void:
	var id := best_crystal(player)
	# A few spheres in stock are enough.
	if id >= 0 and nations[player].power < rules.sphere_power * 2.0:
		gather(player, id, rules.gather * seconds / 60.0)
	distill(player)
	var n := nations[player]
	# One tower to begin with, and one more step for every sphere made.
	var built := 0
	for t: Dictionary in towers.values():
		built += t.tier + 1 if t.player == player else 0
	if built <= n.made and not build_tower(player, next_site(player)):
		upgrade_tower(next_upgrade(player))
	if n.spheres > 0 and n.shrine < int(rules.spheres_per_draw):
		offer(player, pick_up(player, int(rules.spheres_per_draw) - n.shrine))


func untouched() -> bool:
	return _taken.is_empty() and towers.is_empty() and rest == 0.0 and nations.all(func(n): return n.power == 0.0 and n.distilling == 0.0 and n.spheres == 0 and n.shrine == 0)


func to_dict() -> Dictionary:
	return {"nations": nations.duplicate(true), "waiting": waiting.duplicate(), "rest": rest, "taken": _taken.duplicate(), "towers": towers.duplicate(true)}


static func from_dict(d: Dictionary, world: WGWorld, tables: WGTables) -> WGBogarite:
	var out := WGBogarite.new(world, tables)
	# Another number of nations on the same seed starts over.
	# Rebels come on top.
	if d.get("nations", []).size() >= out.nations.size():
		out.enlist(d.nations.size() - 1)
		for i in out.nations.size():
			out.nations[i].merge(d.nations[i], true)
		out.waiting.assign(d.waiting)
		out.rest = d.rest
		out._taken = d.taken.duplicate()
		out.towers = d.get("towers", {}).duplicate(true)
	return out


## Where the refinery, the orb assembly and the orb storage of a nation stand, in cells: side by side
## around its shrine, on the most even ground of the same kind.
static func workshop_spots(world: WGWorld, shrine: Dictionary) -> Array[Vector2]:
	if shrine.has("layer"):
		world = world.ground("deep")
	var middle := Vector2(shrine.pos) + Vector2(0.5, 0.5)
	var here := world.index(shrine.pos)
	var out: Array[Vector2] = []
	var least := INF
	# Closer to the shrine only where the ground leaves no other choice.
	for away: float in WORKSHOP_METERS:
		var spots: Array[Vector2] = []
		var costs := PackedFloat32Array()
		for i in WAYS:
			var spot := middle + Vector2.UP.rotated(TAU * i / WAYS) * away / world.cell_meters()
			spots.append(spot)
			var cell := Vector2i(spot.floor())
			if not Rect2i(0, 0, world.size, world.size).has_point(cell):
				costs.append(1e6)
				continue
			var at := world.index(cell)
			var cost := absf(world.height[at] - world.height[here])
			if world.cliff[at] or (world.water[at] == WGWorld.Water.NONE) != (world.water[here] == WGWorld.Water.NONE):
				cost += 1000.0
			costs.append(cost)
		# Behind the shrine if nothing speaks against it.
		for turn in WAYS:
			var i := (turn + 1) / 2 * (1 if turn % 2 else -1)
			var three := [posmod(i - 1, WAYS), posmod(i, WAYS), posmod(i + 1, WAYS)]
			var cost := costs[three[0]] + costs[three[1]] + costs[three[2]] + turn * 1.5
			if cost < least:
				least = cost
				out.assign(three.map(func(k): return spots[k]))
		if least < 1000.0:
			break
	return out
