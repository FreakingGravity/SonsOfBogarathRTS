@tool
class_name WGNodes
extends RefCounted
## Who controls the bogarite nodes: the crystals on the land, in the sea and in the first cave layer. A nation that controls
## more than half of them sets off the great reset, see WGCampaign.
##
## A node that belongs to nobody goes to the nation whose border it lies in. After that only an army can take it: it has to
## stand on the node for "claim_seconds". The node then stays with that nation after the army has left, until somebody
## else takes it. The numbers are in 90_campaign.json.

## A node has a new owner.
signal changed

const GROUNDS: PackedStringArray = ["land", "sea", "deep"]
## Seconds between two looks at the nodes.
const EVERY := 1.0

## Who controls a node, by its id. Nodes that belong to nobody are not listed.
var owners := {}
## Armies that are about to take a node, by its id: { player, seconds }.
var claims := {}

## Whether a nation is out of the war. Set by the campaign.
var beaten := func(_player: int) -> bool: return false

var rules := {}
var towns: WGTowns
var armies: WGArmies:
	get: return _armies.get_ref()

# Weak, because the armies hold on to this.
var _armies: WeakRef
var _known: Array = []
## The nodes by ground. Only what armies can get to.
var _layers := {}


func _init(of: WGArmies, with: Dictionary) -> void:
	_armies = weakref(of)
	towns = of.towns
	rules = with


# --- Looking things up ---------------------------------------------------------------------

## The nodes on one kind of ground. The second cave layer has no way in, so it doesn't count.
func on(ground: String) -> Array:
	var now := towns._world.crystals
	if not is_same(_known, now):
		_known = now
		_layers = {"land": [], "sea": [], "deep": []}
		var homes := {}
		for s in towns._world.starts:
			homes[s.player] = s.home
		for c in now:
			if c.layer <= 0:
				_layers["deep" if c.layer == 0 else ("sea" if homes.get(c.near, "land") == "sea" else "land")].append(c)
	return _layers[ground]


func all() -> Array:
	return on("land") + on("sea") + on("deep")


func owner_of(id: int) -> int:
	return owners.get(id, -1)


## The nodes a nation controls.
func of(player: int) -> Array:
	return all().filter(func(c): return owners.get(c.id, -1) == player)


## How many nodes are more than half, or 0 if a world has too few of them to fight over.
func needed() -> int:
	var many := all().size()
	return many / 2 + 1 if many >= int(rules.least_nodes) else 0


## Hands everything a nation controls to another one, or to nobody with -1.
func pass_on(from: int, to: int) -> void:
	for id: int in owners.keys():
		if owners[id] == from:
			if to < 0:
				owners.erase(id)
			else:
				owners[id] = to
	changed.emit()


## The node an army of a nation should go for: one it lost, or else the nearest that isn't its own. Returns the
## id, or -1. With "from" only nodes of that nation count, wherever they are. Without it, those of a person who is left
## in peace for now don't count.
func wanted(player: int, from := -1) -> int:
	var home: Vector2 = towns.hearth(player).at
	var mine: String = towns.towns[player].home
	var best_id := -1
	var least := INF
	for ground in GROUNDS:
		if not armies.ships.reaches(player, mine, ground) or (from < 0 and ground != mine):
			continue
		for c in on(ground):
			var who: int = owners.get(c.id, -1)
			if who == player or (from >= 0 and who != from) or (from < 0 and who >= 0 and armies.leaves_alone(who)):
				continue
			# Around the hearth of somebody else it takes a siege.
			var far := home.distance_to(Vector2(c.pos)) * (0.4 if c.near == player else (1.6 if c.kind == "home" else 1.0))
			if far < least:
				least = far
				best_id = c.id
	return best_id


# --- Time ----------------------------------------------------------------------------------

## Looks who stands on which node. Returns [id, the new owner, the old one or -1] for everything that was taken by an army.
func look(seconds: float) -> Array:
	var out := []
	var there := {}
	for t in towns.towns:
		for a: Dictionary in t.war.armies:
			if a.job.do == "hold" and a.path.is_empty() and a.busy < 0 and not armies.fit(a).is_empty():
				if not there.has(a.job.crystal):
					there[a.job.crystal] = t.player
				elif there[a.job.crystal] != t.player:
					# Two nations at one node have to fight it out first.
					there[a.job.crystal] = -1
	for id: int in claims.keys():
		if there.get(id, -1) != claims[id].player:
			claims.erase(id)
	for ground in GROUNDS:
		for c in on(ground):
			var who: int = owners.get(c.id, -1)
			if there.has(c.id):
				var by: int = there[c.id]
				if by < 0 or by == who:
					continue
				if not claims.has(c.id):
					claims[c.id] = {"player": by, "seconds": 0.0}
				claims[c.id].seconds += seconds
				if claims[c.id].seconds >= float(rules.claim_seconds):
					claims.erase(c.id)
					owners[c.id] = by
					changed.emit()
					out.append([c.id, by, who])
			elif who < 0:
				var land := towns.owner_at(Vector2(c.pos) + Vector2(0.5, 0.5), ground)
				if land >= 0:
					owners[c.id] = land
					changed.emit()
	return out
