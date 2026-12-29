@tool
class_name WGDeck
extends RefCounted
## The world's own deck. trigger() shuffles it, draws cards and works out where each one lands.
## Everything follows from the seed, so every player in a match sees the same cards and places.
##
## The deck does not decide when to draw. Call trigger() from whatever should set it off, such as a
## timer, an age or a battle. Time for the cards passes with each trigger: "lasts" and "grow" count them.

const CARDS_PER_DRAW := 3
## Room left between a card's edge and any start, in metres.
const START_ROOM := 350.0

## What refusal() says for each place a card can ask for.
const PLACES := {"land": "Needs open land", "sea": "Needs the shallow sea", "deep": "Needs the deep sea", "river": "Needs a river or lake",
	"coast": "Needs a low coast", "mountain": "Needs mountains", "forest": "Needs a forest", "dry": "Needs dry or ruined land",
	"cave": "Needs a dry cave floor", "flooded_cave": "Needs a flooded cave"}

var cards := {}
var draw_pile: PackedStringArray = []
var discards: PackedStringArray = []
## Cards at work: { card, name, kind, color, layer, at (0 to 1 across the map), radius, seed, age, grow, lasts, effects }.
## The rules are copied from the card, so a saved world never changes when the tables do.
var plays: Array[Dictionary] = []
var draws := 0
## Cards keep this rule wherever they land, by chance or by hand. Switch it off to let them hit home bases.
var spare_starts := true
var deck_seed := 0
## Hearths that no flood may reach: { x, y (0 to 1), metres }. A card keeps those of the moment it is played.
var hearths: Array = []


func _init(tables: WGTables = null, world_seed := 0) -> void:
	deck_seed = world_seed
	if tables:
		_learn(tables)
		for id: String in cards:
			for i in int(cards[id].get("copies", 1)):
				draw_pile.append(id)


func _learn(tables: WGTables) -> void:
	for c in tables.cards:
		if int(c.get("copies", 1)) > 0:
			cards[c.id] = c


## One draw: time passes for the cards at work, the deck is shuffled, and new cards land on the world.
## Returns { drawn: card definitions in order, plays: where each landed, areas: changed cells by layer,
## passed: the part of areas where older cards grew or ended }.
func trigger(world: WGWorld, count := CARDS_PER_DRAW) -> Dictionary:
	draws += 1
	var areas := pass_time(world.config.world_meters, world.size)
	var passed := areas.duplicate()
	if draw_pile.size() < count:
		draw_pile.append_array(discards)
		discards.clear()
	_shuffle()
	var drawn: Array[Dictionary] = []
	var landed: Array[Dictionary] = []
	var skipped: PackedStringArray = []
	while drawn.size() < count and not draw_pile.is_empty():
		var id := draw_pile[-1]
		draw_pile.remove_at(draw_pile.size() - 1)
		var play := place(cards[id], world)
		if play.is_empty() or drawn.any(func(c): return c.id == id):
			skipped.append(id)
			continue
		plays.append(play)
		drawn.append(cards[id])
		landed.append(play)
		_add_area(areas, play, world.config.world_meters, world.size)
		if not cards[id].get("once", false):
			discards.append(id)
	# Cards with nowhere to land wait for another day.
	discards.append_array(skipped)
	return {"drawn": drawn, "plays": landed, "areas": areas, "passed": passed}


## Plays one card by hand, at a cell or wherever it finds room. Returns { play, areas }, with an
## empty play if there is no room.
func play_card(id: String, world: WGWorld, layer := -2, cell := Vector2.INF) -> Dictionary:
	draws += 1
	var play := place(cards[id], world, layer, cell)
	var areas := {}
	if not play.is_empty():
		plays.append(play)
		_add_area(areas, play, world.config.world_meters, world.size)
	return {"play": play, "areas": areas}


## Ends a card at work. Returns the changed cells by layer.
func end(play: Dictionary, world: WGWorld) -> Dictionary:
	var areas := {}
	_add_area(areas, play, world.config.world_meters, world.size)
	plays.erase(play)
	return areas


## Ages every card at work by one draw, and ends those whose time is up.
func pass_time(world_meters: float, size: int) -> Dictionary:
	var areas := {}
	var left: Array[Dictionary] = []
	for p in plays:
		# Never changed in place, because a background job may be reading it.
		var older := p.duplicate()
		older.age += 1
		if p.lasts > 0 and older.age >= p.lasts:
			_add_area(areas, p, world_meters, size)
			continue
		if older.age <= p.grow:
			_add_area(areas, older, world_meters, size)
		left.append(older)
	plays = left
	return areas


func _shuffle() -> void:
	for i in range(draw_pile.size() - 1, 0, -1):
		var j := int(WGHash.unit(deck_seed, 900, draws, i) * (i + 1))
		var kept := draw_pile[i]
		draw_pile[i] = draw_pile[j]
		draw_pile[j] = kept


static func _add_area(areas: Dictionary, play: Dictionary, world_meters: float, size: int) -> void:
	var area := WGEffects.area_of(play, world_meters, size)
	areas[play.layer] = areas[play.layer].merge(area) if areas.has(play.layer) else area


## Finds room for a card, or returns nothing.
func place(card: Dictionary, world: WGWorld, layer := -2, cell := Vector2.INF) -> Dictionary:
	var n := world.size
	var side := world.config.world_meters
	var where := str(card.get("where", "land"))
	var roll := WGHash.combine(deck_seed, 901, draws, String(card.id).hash())
	if layer < -1:
		layer = -1
		if where in ["cave", "flooded_cave"]:
			if world.underground.is_empty():
				return {}
			layer = int(WGHash.unit(roll, 0) * world.underground.size())
	var radius := float(card.get("radius", 1000.0))
	var play := {"card": card.id, "name": card.name, "kind": card.get("kind", "weather"), "color": card.get("color", "#d8dcd0"),
		"layer": layer, "at": cell / n, "radius": radius, "seed": roll, "age": 0,
		"grow": int(card.get("grow", 0)), "lasts": int(card.get("lasts", 0)), "effects": card.effects}
	if not hearths.is_empty():
		play.spare = hearths.duplicate()
	if cell != Vector2.INF:
		return play
	const TRIES := 6000
	for t in TRIES:
		# Settle for a tighter spot after a while.
		var ease := 1.0 if t < TRIES / 2 else 0.55
		var margin := minf(radius / side, 0.2) * ease
		var at := Vector2(lerpf(margin, 1.0 - margin, WGHash.unit(roll, 1, t)), lerpf(margin, 1.0 - margin, WGHash.unit(roll, 2, t)))
		var i := world.index(Vector2i(at * n))
		if not _suits(where, world, layer, i):
			continue
		var clear := true
		if layer < 0 and spare_starts:
			for s in world.starts:
				if at.distance_to((Vector2(s.pos) + Vector2(0.5, 0.5)) / n) * side < radius * ease + START_ROOM:
					clear = false
		for p in plays:
			if p.layer == layer and at.distance_to(p.at) * side < (radius + p.radius) * ease * 0.8:
				clear = false
		if clear:
			play.at = at
			return play
	return {}


## Why a card may not go to a cell, or "" if it may. For players who pick the place themselves.
func refusal(play: Dictionary, world: WGWorld, cell: Vector2) -> String:
	var at := Vector2i(cell.floor())
	if not Rect2i(0, 0, world.size, world.size).has_point(at):
		return "Off the map"
	var where := str(cards[play.card].get("where", "land"))
	if not _suits(where, world, play.layer, world.index(at)):
		return PLACES.get(where, "Needs " + where.replace("_", " "))
	if play.layer < 0 and spare_starts:
		var room := _start_room(play, world)
		for s in world.starts:
			if cell.distance_to(Vector2(s.pos) + Vector2(0.5, 0.5)) * world.cell_meters() < room:
				return "Too close to the home of nation %d" % (s.player + 1)
	return ""


## Moves a card that was just drawn to a cell. Returns false and leaves it alone if it may not go there.
## Do this before its effects are worked out.
func move(play: Dictionary, world: WGWorld, cell: Vector2) -> bool:
	if refusal(play, world, cell) != "":
		return false
	play.at = cell / world.size
	return true


## How far a card stays from every start. Where the map was so full that the deck itself had to go
## closer, players may as well.
func _start_room(play: Dictionary, world: WGWorld) -> float:
	var room: float = play.radius + START_ROOM
	for s in world.starts:
		room = minf(room, play.at.distance_to((Vector2(s.pos) + Vector2(0.5, 0.5)) / world.size) * world.config.world_meters)
	return room


## A small picture of the map, white where refusal() lets a card go.
func allowed_map(play: Dictionary, world: WGWorld, across := 192) -> Image:
	var where := str(cards[play.card].get("where", "land"))
	var out := PackedByteArray()
	out.resize(across * across)
	var step := float(world.size) / across
	var room := _start_room(play, world) / world.cell_meters()
	var homes := PackedVector2Array()
	if play.layer < 0 and spare_starts:
		for s in world.starts:
			homes.append(Vector2(s.pos) + Vector2(0.5, 0.5))
	for y in across:
		for x in across:
			var cell := Vector2(x + 0.5, y + 0.5) * step
			if not _suits(where, world, play.layer, world.index(Vector2i(cell))):
				continue
			var clear := true
			for h in homes:
				if cell.distance_squared_to(h) < room * room:
					clear = false
					break
			if clear:
				out[y * across + x] = 255
	return Image.create_from_data(across, across, false, Image.FORMAT_R8, out)


func _suits(where: String, w: WGWorld, layer: int, i: int) -> bool:
	if layer >= 0:
		return w.underground[layer].open[i] == 1 and w.underground[layer].flooded[i] == int(where == "flooded_cave")
	var kind := w.water[i]
	var id: String = w.biomes[w.biome[i]].id
	var zone: String = w.biomes[w.biome[i]].zone
	match where:
		"any":
			return true
		"sea":
			return kind == WGWorld.Water.OCEAN and zone == "ocean"
		"deep":
			return kind == WGWorld.Water.OCEAN and zone == "deep_ocean"
		"river":
			return kind >= WGWorld.Water.LAKE
		"coast":
			return kind == WGWorld.Water.NONE and w.height[i] < 25.0 and zone == "coast"
		"mountain":
			return zone == "mountain"
		"forest":
			return id in ["oak_forest", "pine_forest", "jungle", "grinning_wood"]
		"dry":
			return id in ["desert", "badlands", "steppe", "savanna", "blighted_land", "burnt_land"]
		"land":
			return kind == WGWorld.Water.NONE and zone == "land"
	# Anything else is the id of a biome.
	return id == where


func to_dict() -> Dictionary:
	return {"draw_pile": draw_pile, "discards": discards, "plays": plays, "draws": draws, "seed": deck_seed, "spare_starts": spare_starts}


## Goes on with a saved deck. Cards added to the tables since then are shuffled in.
static func from_dict(d: Dictionary, tables: WGTables) -> WGDeck:
	var out := WGDeck.new()
	out._learn(tables)
	out.deck_seed = d.seed
	out.draws = d.draws
	out.spare_starts = d.get("spare_starts", true)
	out.plays.assign(d.plays)
	var seen := {}
	for p in out.plays:
		seen[p.card] = true
	for id: String in d.draw_pile:
		seen[id] = true
		if out.cards.has(id):
			out.draw_pile.append(id)
	for id: String in d.discards:
		seen[id] = true
		if out.cards.has(id):
			out.discards.append(id)
	for id: String in out.cards:
		if not seen.has(id):
			out.discards.append(id)
	return out
