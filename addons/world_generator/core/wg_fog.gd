@tool
class_name WGFog
extends RefCounted
## What one player knows about the island. Land they never saw is hidden. Land they saw once stays visible, but what
## others do there only shows while somebody of theirs is close enough to see it.
##
## Call look() now and then. Buildings, goblins, armies, the spy and bogarite nodes of the player see around them, each as
## far as "fog" in the town rules of 70_towns.json says, in metres. A building with a "sight" of its own, such as a watch
## fire, sees that far. The surface (-1) and every cave layer are looked at on their own.
##
## Only what is shown depends on this. The other nations play as they always did, and nothing here changes a match.

## The player has seen a hearth of this nation for the first time.
signal found(nation: int)

## Metres along one side of a square of the fog.
const UNIT := 64.0
## Squares over which sight fades out at its edge, and how much of 255 still counts as seeing.
const SOFT := 2.0
const ENOUGH := 64
## Used when the tables have no numbers.
const USUAL := {"start": 1500.0, "hearth": 700.0, "building": 340.0, "folk": 220.0, "army": 700.0, "spy": 500.0, "node": 420.0}

## False shows everything.
var enabled := true
var player := 0
## How well the creature of the player sees, against a plain goblin.
var keen := 1.0
var towns: WGTowns
var armies: WGArmies
## Who controls the crystals, or null.
var nodes: WGNodes
var rules := {}
## Squares along one side of the map.
var side := 1
## Grows whenever the player has learned of new land or new buildings.
var learned := 0

## By layer, one byte for each square: what was seen at some time, what can be seen now, and the part of that which
## buildings see.
var _known := {}
var _sight := {}
var _still := {}
var _still_key := 0
var _key := 0
## Buildings of others that were seen, by place and layer. A place stays known when it changes hands.
var _places := {}
var _met := {}
var _empty := PackedByteArray()


func _init(with: WGTowns, and_armies: WGArmies = null, crystals: WGNodes = null) -> void:
	towns = with
	armies = and_armies if and_armies and and_armies.exists() else null
	nodes = crystals
	rules = USUAL.merged(towns.rules.get("fog", {}), true)
	if towns._world:
		side = maxi(ceili(towns._world.config.world_meters / UNIT), 1)
	_empty.resize(side * side)


## False when there is nobody who could look.
func exists() -> bool:
	return towns != null and towns.exists() and player < towns.towns.size()


func _on() -> bool:
	return enabled and exists()


# --- Asking --------------------------------------------------------------------------------

func _square(cell: Vector2) -> int:
	var p := Vector2i((cell * towns._world.cell_meters() / UNIT).floor()).clampi(0, side - 1)
	return p.y * side + p.x


## Whether the player has never seen this place.
func hides(cell: Vector2, layer: int) -> bool:
	return _on() and (not _known.has(layer) or _known[layer][_square(cell)] < ENOUGH)


## Whether somebody of the player sees this place right now.
func sees(cell: Vector2, layer: int) -> bool:
	return not _on() or _sight.has(layer) and _sight[layer][_square(cell)] >= ENOUGH


## Whether the player knows of a building of a nation.
func knows(who: int, b: Dictionary) -> bool:
	return who == player or not _on() or _places.has(_place(who, b))


## Whether the player has ever seen a hearth of this nation.
func met(who: int) -> bool:
	return who == player or not _on() or _met.has(who)


func _place(who: int, b: Dictionary) -> Vector3:
	return Vector3(b.at.x, b.at.y, towns.layer_of(who))


## How far one of the player's buildings sees, in metres.
func sight_of(b: Dictionary) -> float:
	if b.get("ruin", false):
		return 0.0
	if b.done < 1.0:
		return float(rules.folk)
	return float(towns.kinds[b.kind].get("sight", rules.hearth if towns.is_heart(b) else rules.building))


## The pictures of a layer for the view, side by side squares: [known, sight].
func maps(layer: int) -> Array[PackedByteArray]:
	return [_known.get(layer, _empty), _sight.get(layer, _empty)]


# --- Looking -------------------------------------------------------------------------------

## Looks around. Returns whether anything is different from before.
func look() -> bool:
	if not exists():
		return false
	var t := towns.towns[player]
	var home := towns.layer_of(player)
	# { square, layer, metres } of everything that stands, and of everybody who walks about.
	var stand := {}
	for b: Dictionary in t.buildings:
		_add(stand, b.at, home, sight_of(b))
	if nodes:
		for c in towns._world.crystals:
			if nodes.owner_of(c.id) == player:
				_add(stand, Vector2(c.pos), c.layer, float(rules.node))
	var walk := {}
	for v: Dictionary in t.folk:
		_add(walk, v.at, home, float(rules.folk) * keen)
	if armies:
		var up := 1.25 if towns.nature(player).get("ways", []).has("air") else 1.0
		for a: Dictionary in t.war.armies:
			if not armies.fit(a).is_empty():
				_add(walk, a.at, WGWorld.layer_of(armies.ships.ground(t, a)), float(rules.army) * keen * up)
		var s := armies.spies.spy(player) if armies.spies.exists() else {}
		if s.get("done", 0.0) >= 1.0:
			_add(walk, s.at, home, float(rules.spy) * keen)
	var still_key := hash([stand, t.buildings[0].at])
	var key := hash([still_key, walk])
	var changed := key != _key
	if changed:
		_key = key
		if still_key != _still_key:
			_still_key = still_key
			_still = _seen_from(stand)
			# Everybody knows the land they were born on.
			_learn(t.buildings[0].at, home, float(rules.start))
		_sight = _seen_from(walk, _still)
	return _notice() or changed


func _add(to: Dictionary, cell: Vector2, layer: int, meters: float) -> void:
	if meters > 0.0:
		var at := Vector3i(_square(cell), layer, int(meters))
		to[at] = true


## The sight of some lookouts by layer, on top of what is seen anyway.
func _seen_from(some: Dictionary, on := {}) -> Dictionary:
	var out := {}
	for layer: int in on:
		out[layer] = on[layer].duplicate()
	for one: Vector3i in some:
		if not out.has(one.y):
			out[one.y] = _empty.duplicate()
		if not _known.has(one.y):
			_known[one.y] = _empty.duplicate()
		var more := _stamp(out[one.y], one.x, one.z)
		if more and _stamp(_known[one.y], one.x, one.z):
			learned += 1
	return out


func _learn(cell: Vector2, layer: int, meters: float) -> void:
	if not _known.has(layer):
		_known[layer] = _empty.duplicate()
	if _stamp(_known[layer], _square(cell), meters):
		learned += 1


## Lights up a round area. Returns whether it was not lit before.
func _stamp(into: PackedByteArray, square: int, meters: float) -> bool:
	var r := meters / UNIT + 0.5
	var mx := square % side
	var my := square / side
	var wide := ceili(r)
	var more := false
	for y in range(maxi(my - wide, 0), mini(my + wide, side - 1) + 1):
		var row := y * side
		var dy := (y - my) * (y - my)
		for x in range(maxi(mx - wide, 0), mini(mx + wide, side - 1) + 1):
			var light := int(255.0 * minf((r - sqrt((x - mx) * (x - mx) + dy)) / SOFT, 1.0))
			if light > into[row + x]:
				into[row + x] = light
				more = true
	return more


## Remembers the buildings of others that can be seen now.
func _notice() -> bool:
	var more := false
	for t in towns.towns:
		if t.player == player:
			continue
		var layer := towns.layer_of(t.player)
		if not _sight.has(layer):
			continue
		var bytes: PackedByteArray = _sight[layer]
		for b: Dictionary in t.buildings:
			if bytes[_square(b.at)] < ENOUGH:
				continue
			var place := _place(t.player, b)
			if not _places.has(place):
				_places[place] = true
				learned += 1
				more = true
			if not _met.has(t.player) and towns.is_heart(b):
				_met[t.player] = true
				if enabled:
					found.emit(t.player)
	return more


# --- Saving --------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"player": player, "side": side, "known": _known.duplicate(true), "places": _places.keys(), "met": _met.keys()}


## Takes up what was known when a match was saved. Anything that doesn't fit this island is left out.
func recall(d: Dictionary) -> void:
	if d.get("side", 0) != side or d.get("player", -1) != player:
		return
	for layer: int in d.known:
		if d.known[layer].size() == side * side:
			_known[layer] = d.known[layer].duplicate()
	for place: Vector3 in d.places:
		_places[place] = true
	for who: int in d.met:
		_met[who] = true
	learned += 1
