@tool
class_name WGCreatures
extends RefCounted
## Bodies, base animals and creature cards, and the rules that turn them into creatures.
##
## At the start of a match every nation chooses a body, draws a hand of creature cards and plays some of
## them on it. How many it draws and plays is up to the body ("draw" and "play"), so a strong body can get
## a smaller hand. The result is the nation's own creature. Base animals live in herds near the resource
## they belong with. Everything comes from "bodies", "animals" and "creature_cards" in the roll tables.
##
## This knows nothing of fighting. Traits are plain numbers against 1. What they do in towns and battles is worked
## out by WGNature.

const SLOTS: PackedStringArray = ["size", "skin", "head", "back", "limbs", "tail", "element", "mind"]
## The "slot" of cards that change nothing about the creature and take up no room.
const FREE := "none"
const SLOT_NAMES := {"size": "Size", "skin": "Skin", "head": "Head", "back": "Back", "limbs": "Limbs", "tail": "Tail", "element": "Element", "mind": "Behavior", "none": "No slot"}
const EFFECTS: PackedStringArray = ["part", "shape", "most", "legs", "paint", "trait", "moves", "size", "herd", "element", "mind", "slot"]
const PARTS: PackedStringArray = ["antlers", "ram_horns", "horn", "tusks", "whiskers", "lantern", "pot_helm", "mushroom_cap", "spikes", "plates",
	"sail", "shell", "mushrooms", "growths", "shag", "plumage", "crystals", "flames", "rods", "warts", "armour", "hump", "swept_horns"]
## What hands can pull and squeeze on a finished creature, and how far. It only changes the looks.
const PULLS: PackedStringArray = ["head", "neck", "belly", "legs", "tail", "wings"]
const PULL_LIMITS := Vector2(0.6, 1.6)
const MINDS: PackedStringArray = ["graze", "shy", "guard", "roam", "hunt", "hide"]
const HOMES: PackedStringArray = ["land", "sea", "cave", "flooded"]
## "deep" is for bodies that only exist in the caves. "climb" gets over cliffs and "dig" through rock.
const MOVES: PackedStringArray = ["land", "sea", "air", "deep", "climb", "dig"]
## How that is said of a creature.
const MOVES_SAID := {"land": "walks", "sea": "swims", "air": "flies", "deep": "walks", "climb": "climbs", "dig": "digs"}
## Where a nation starts, by the "spawn" of the body it chose.
const SPAWNS := {"land": "Land", "sea": "Sea", "deep": "Deep Dark"}
## From this much "sight" on, a creature sees what nobody else can.
const TRUE_SIGHT := 1.4
const TRAITS: PackedStringArray = ["speed", "strength", "toughness", "sight", "stealth", "healing"]
const PATTERNS: PackedStringArray = ["plain", "stripes", "bands", "spots", "patches", "saddle", "scales", "cracks"]
## Three in four resource markers have animals.
const SHARE := 0.75
const HERD_METERS := Vector2(50.0, 130.0)

var bodies := {}
var animals := {}
var cards := {}
## Giants and the dragon (as "dragon"). They are made like animals, but don't live in herds.
var large := {}
## One for every nation: { body, cards (ids in the order played), hand (ids still held), drawn, done, redrawn }.
var nations: Array[Dictionary] = []
## Wild herds: { id, animal, layer, cell (Vector2), count, home, near (index of the resource marker) }.
var herds: Array[Dictionary] = []

## A creature to play around with, that belongs to nobody. It is player -1, and may start from an animal.
var practice := {"body": "", "cards": [], "hand": [], "drawn": 0, "done": false, "pulled": {}}
## Copies of practice creatures set loose on the map: { id, base, cards, pulled, layer, cell, count, home }.
var spawned: Array[Dictionary] = []
## What a creature says when it is poked or changed, by "poke_head", "card_tail" and so on.
var lines := {}

var _homes: PackedStringArray = []
var _seed := 0
## Whether the nations sit in the lobby and have no world yet.
var _lobby := false
var _size := 1


func _init(world: WGWorld = null, tables: WGTables = null) -> void:
	if tables:
		for pair in [[tables.bodies, bodies], [tables.animals, animals], [tables.creature_cards, cards]]:
			for e in pair[0]:
				if float(e.get("weight", e.get("copies", 1.0))) > 0.0:
					pair[1][e.id] = e
		for g in tables.giants:
			large[g.id] = g
		lines = tables.creature_lines
		if not tables.dragon.is_empty():
			large.dragon = tables.dragon
	if world:
		_seed = world.final_seed
		_size = world.size
		for s in world.starts:
			_homes.append(s.home)
			nations.append({"body": "", "cards": [], "hand": [], "drawn": 0, "done": false, "pulled": {}})
		use(world)


# --- Choosing a body, drawing and playing --------------------------------------------------

func nation(player: int) -> Dictionary:
	return practice if player < 0 else nations[player]


## Nations without a world, for the lobby: everybody chooses before there is an island. The body says where
## its nation starts, see spawn_of().
func gather(count: int, roll_seed: int) -> void:
	_seed = roll_seed
	_lobby = true
	nations.clear()
	_homes.clear()
	for i in count:
		add_nation()


## One more nation sits down in the lobby.
func add_nation() -> void:
	_homes.append("")
	nations.append({"body": "", "cards": [], "hand": [], "drawn": 0, "done": false, "pulled": {}, "redrawn": false})


## The last one gets up again.
func drop_nation() -> void:
	_homes.remove_at(_homes.size() - 1)
	nations.pop_back()


## A body for a nation that has nobody to choose, always the same for a seed. spawns says where it may start.
func body_for(player: int, spawns: Array) -> String:
	var ids := bodies.keys().filter(func(id): return spawn_of(id) in spawns)
	ids = ids if not ids.is_empty() else bodies.keys()
	return ids[int(WGHash.unit(_seed, 5510, player) * ids.size())]


## The cards such a nation keeps when it draws again: those that make room, and one for each part of the body
## until the room is full.
func worth_keeping(player: int) -> Array:
	var out: Array = []
	var slots := {}
	var left := room(player)
	for id: String in nation(player).hand:
		if is_free(id):
			out.append(id)
			left += makes_room(id)
	for id: String in nation(player).hand:
		if not is_free(id) and not slots.has(cards[id].slot) and slots.size() < left - 1:
			slots[cards[id].slot] = true
			out.append(id)
	return out


## Where nations with this body start: one of SPAWNS.
func spawn_of(body: String) -> String:
	return str(bodies.get(body, {}).get("spawn", "land"))


## Chooses a nation's body and draws its hand. The same nation on the same world always draws the same
## hand for a body, so looking at another body first gains nothing. False once the creature is finished.
func choose_body(player: int, body: String) -> bool:
	var n := nation(player)
	if n.done or not (bodies.has(body) or player < 0 and animals.has(body)):
		return false
	n.body = body
	n.cards = []
	n.pulled = {}
	n.hand = draw(draws_of(body), WGHash.combine(_seed, 5501, player, body.hash()) if player >= 0 else randi())
	n.drawn = n.hand.size()
	n.redrawn = false
	if _lobby and player >= 0:
		_homes[player] = spawn_of(body)
	return true


## Once for every nation: the cards of the hand that are not in keep go away for good, and as many new ones
## come out of the deck. False if there is nothing to do or it was done before.
func redraw(player: int, keep: Array) -> bool:
	var n := nation(player)
	if n.done or n.body == "" or n.get("redrawn", false):
		return false
	var held: Array = []
	var left := keep.duplicate()
	for id: String in n.hand:
		if left.has(id):
			left.erase(id)
			held.append(id)
	var away: int = n.hand.size() - held.size()
	if away == 0:
		return false
	var fresh := draw(away, WGHash.combine(_seed, 5503, player, n.body.hash()) if player >= 0 else randi(), n.hand + n.cards)
	n.hand = held + fresh
	n.redrawn = true
	return true


## How many cards a body draws at the start, and how many of them it may play.
func draws_of(body: String) -> int:
	return int(bodies.get(body, {}).get("draw", 7))


func plays_of(body: String) -> int:
	return int(bodies.get(body, {}).get("play", 3))


## How many cards a nation may play: what its body allows, and one more for every card that makes room.
func room(player: int) -> int:
	var n := nation(player)
	var out := plays_of(n.body)
	for id: String in n.cards:
		out += makes_room(id)
	return out


## How many more cards may be played because of this one.
func makes_room(card: String) -> int:
	var out := 0
	for e: Dictionary in cards.get(card, {}).get("effects", []):
		if e.do == "slot":
			out += int(e.get("add", 1))
	return out


## Whether a card takes up none of the room.
func is_free(card: String) -> bool:
	return cards.get(card, {}).get("slot", "") == FREE


## The cards of a nation that take up room.
func filled(player: int) -> int:
	return nation(player).cards.filter(func(id): return not is_free(id)).size()


## Draws cards from a full, shuffled deck. "copies" says how often a card is in it. The cards in without are
## taken out before.
func draw(count: int, roll_seed: int, without: Array = []) -> Array:
	var pile: Array = []
	for id: String in cards:
		for i in int(cards[id].get("copies", 1)):
			pile.append(id)
	for id: String in without:
		pile.erase(id)
	var out: Array = []
	while out.size() < count and not pile.is_empty():
		out.append(pile.pop_at(int(WGHash.unit(roll_seed, pile.size(), out.size()) * pile.size())))
	return out


## Cards a nation may still play.
func plays_left(player: int) -> int:
	var n := nation(player)
	return 0 if n.done or n.body == "" else maxi(room(player) - filled(player), 0)


## Why a card can't be played now, or "" if it can. Two cards can't change the same part of a body.
func refusal(player: int, card: String) -> String:
	var n := nation(player)
	if n.done:
		return "This creature is finished."
	if not n.hand.has(card):
		return "That card is not in the hand."
	if is_free(card):
		return ""
	if plays_left(player) == 0:
		return "All %d cards are played. Take one back first." % n.cards.size()
	for id: String in n.cards:
		if cards[id].slot == cards[card].slot:
			return "%s already changes the %s." % [cards[id].name, SLOT_NAMES[cards[card].slot].to_lower()]
	return ""


func play(player: int, card: String) -> bool:
	if refusal(player, card) != "":
		return false
	nation(player).hand.erase(card)
	nation(player).cards.append(card)
	return true


## Takes a card back into the hand while the creature is not finished.
func take_back(player: int, card: String) -> bool:
	var n := nation(player)
	if n.done or not n.cards.has(card):
		return false
	# What makes room can't go while something fills it.
	if room(player) - makes_room(card) < filled(player) - int(not is_free(card)):
		return false
	n.cards.erase(card)
	n.hand.append(card)
	return true


## Whether nothing more has to be played.
func is_full(player: int) -> bool:
	var n := nation(player)
	return not n.done and n.body != "" and (plays_left(player) == 0 or not n.hand.any(func(id): return refusal(player, id) == ""))


## Ends the choice. The hand goes back into the deck.
func finish(player: int) -> bool:
	var n := nation(player)
	if not is_full(player):
		return false
	n.done = true
	n.hand = []
	return true


## Lets a nation start over.
func reset(player: int) -> void:
	nation(player).merge({"body": "", "cards": [], "hand": [], "drawn": 0, "done": false, "pulled": {}, "redrawn": false, "called": ""}, true)


## A nation's creature as it stands, or {} before it has a body.
func creature(player: int) -> Dictionary:
	var n := nation(player)
	var out := make(n.body, n.cards, _homes[player] if player >= 0 else "land", n.get("pulled", {})) if n.body != "" else {}
	if out:
		# What it is, and what it is called if somebody gave it a name.
		out.kind = out.name
		if n.get("called", "") != "":
			out.name = n.called
	return out


## Gives a nation's creature a name. With "" it is called what it is.
func call_it(player: int, text: String) -> void:
	nation(player).called = WGAlbum.tidy(text)


## How the towns of all nations grow, by the creatures they made. Nations that run themselves already know what
## they will make. A player who has not made one yet has a town of plain goblins.
func habits(list: Array) -> PackedStringArray:
	var out: PackedStringArray = []
	for player in nations.size():
		var n := nations[player]
		var body: String = n.body
		if body == "" and player > 0:
			body = _own_choice(player)
		out.append(WGCity.habit_of(body, n.cards, list, animals.get(body, {}).get("body", "")))
	return out


## What every nation eats, by its creature. list comes from the roll tables, see WGCrops.
func eats(list: Array) -> PackedStringArray:
	var out: PackedStringArray = []
	for player in nations.size():
		var body: String = nations[player].body
		if body == "" and player > 0:
			body = _own_choice(player)
		out.append(WGCrops.eaten_by(body, animals.get(body, {}).get("body", ""), list))
	return out


## The nations whose creature sees so well that nothing stays hidden from it.
func sharp() -> Array:
	return range(nations.size()).filter(func(p): return creature(p).get("traits", {}).get("sight", 1.0) >= TRUE_SIGHT)


## What the creatures of all nations can do, see WGNature. {} for those who have not finished one.
func natures(rules: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for player in nations.size():
		var made := creature(player) if nations[player].done else {}
		out.append(WGNature.of(made, _homes[player] if _homes[player] != "" else "land", rules, bodies.get(made.get("body", ""), {}).get("skills", {})))
	return out


## Pulls a part of a creature to a size against 1, such as "neck" to 1.4. It looks different, no more.
func pull(player: int, what: String, size: float) -> void:
	var n := nation(player)
	if n.done or n.body == "" or not what in PULLS:
		return
	if not n.has("pulled"):
		n.pulled = {}
	size = snappedf(clampf(size, PULL_LIMITS.x, PULL_LIMITS.y), 0.05)
	if is_equal_approx(size, 1.0):
		n.pulled.erase(what)
	else:
		n.pulled[what] = size


# --- The card book -------------------------------------------------------------------------

## All cards that change one part of a body, by slot.
func book(slot: String) -> Array:
	return cards.keys().filter(func(id): return cards[id].slot == slot)


## Practice may take any card from the book. It takes the place of the card that changes the same part.
func take(card: String) -> void:
	if practice.body == "" or not cards.has(card):
		return
	practice.cards = practice.cards.filter(func(id): return cards[id].slot != cards[card].slot)
	practice.cards.append(card)
	practice.hand.erase(card)


## Puts a card into some of the eight slots by chance, for a practice creature nobody would have thought of.
func surprise(roll_seed := randi()) -> void:
	practice.cards = []
	for i in SLOTS.size():
		var some := book(SLOTS[i])
		if not some.is_empty() and WGHash.unit(roll_seed, 5601, i) < 0.6:
			practice.cards.append(some[int(WGHash.unit(roll_seed, 5602, i) * some.size())])


## Sets a copy of the practice creature loose. Without a count it is a whole herd. Returns the herd, or {}
## if nothing can live there.
func spawn(world: WGWorld, layer: int, cell: Vector2, count := 0) -> Dictionary:
	var home := home_at(world, layer, Vector2i(cell))
	if practice.body == "" or home == "":
		return {}
	var made := make(practice.body, practice.cards, "sea" if home in ["sea", "flooded"] else "land", practice.pulled)
	var id := -1000
	for s in spawned:
		id = mini(id, s.id - 1)
	spawned.append({"id": id, "base": practice.body, "cards": practice.cards.duplicate(), "pulled": practice.pulled.duplicate(),
		"layer": layer, "cell": cell, "count": count if count > 0 else roundi((made.herd[0] + made.herd[1]) * 0.5), "home": home})
	return spawned[-1]


## The spawned ones as herds, for showing them.
func spawned_herds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in spawned:
		out.append(s.merged({"animal": "", "player": -1, "near": -1}))
	return out


## Gives a nation the practice creature as its own, finished.
func give(player: int) -> bool:
	if practice.body == "":
		return false
	nations[player].merge({"body": practice.body, "cards": practice.cards.duplicate(), "hand": [], "drawn": 0, "done": true, "pulled": practice.pulled.duplicate()}, true)
	return true


## Chooses for a nation that has nobody to do it, always in the same way.
func choose_for(player: int) -> void:
	if nations[player].done:
		return
	if nations[player].body == "":
		choose_body(player, _own_choice(player))
	# What makes room comes first.
	for free: bool in [true, false]:
		for id: String in nations[player].hand.duplicate():
			if is_free(id) == free:
				play(player, id)
	finish(player)


func _own_choice(player: int) -> String:
	var ids := bodies.keys()
	# A swimmer would be lost on land, and the other way round.
	var home := _homes[player]
	var fit := ids.filter(func(id): return bodies[id].get("moves", ["land"]).has(home) if home != "deep" else spawn_of(id) == "deep")
	ids = fit if not fit.is_empty() else ids
	return ids[int(WGHash.unit(_seed, 5502, player) * ids.size())] if not ids.is_empty() else ""


# --- Making a creature ---------------------------------------------------------------------

## Works out a creature from a body or a base animal and some cards. Returns { name, base, body, cards,
## shape, paint, parts, size (metres), herd ([least, most]), traits, moves, mind, element, home, key }.
## home is "land" or "sea" and only matters for bodies, which come in a form for each.
func make(base: String, played: Array, home := "land", pulled := {}) -> Dictionary:
	# Down in the deep dark there is floor to walk on, as on land.
	home = "land" if home in ["deep", ""] else home
	var animal: Dictionary = animals.get(base, large.get(base, {}))
	var body: Dictionary = bodies.get(animal.get("body", base), {})
	if body.is_empty():
		return {}
	var out := {"base": base, "body": body.id, "cards": played.duplicate(), "home": home, "element": "",
		"size": float(animal.get("size", body.get("size", 2.0))), "herd": animal.get("herd", [3, 5]).duplicate(),
		"mind": str(animal.get("mind", "graze")), "moves": animal.get("moves", body.get("moves", ["land"])).duplicate()}
	var shape: Dictionary = WGCreatureMesh.SHAPE.duplicate()
	shape.merge(body.get("shape", {}), true)
	var paint: Dictionary = WGCreatureMesh.PAINT.duplicate()
	paint.merge(body.get("paint", {}), true)
	var traits := {}
	for t in TRAITS:
		traits[t] = 1.0 if t != "healing" else 0.0
	var parts: Array = []
	for from in [body, animal]:
		for t: String in from.get("traits", {}):
			traits[t] = float(from.traits[t])
	if animal.is_empty():
		shape.merge(body.get("at_sea" if home == "sea" else "on_land", {}), true)
		if not out.moves.has(home):
			out.moves = [home] + out.moves.filter(func(m): return m in ["air", "climb", "dig"])
	else:
		shape.merge(animal.get("shape", {}), true)
		paint.merge(animal.get("paint", {}), true)
		parts.append_array(animal.get("parts", []))
	var words: PackedStringArray = []
	var last := ""
	for slot in SLOTS:
		for id: String in played:
			var card: Dictionary = cards.get(id, {})
			if card.get("slot", "") != slot:
				continue
			for e: Dictionary in card.effects:
				_apply(e, out, shape, paint, traits, parts)
			if str(card.get("word", "")).begins_with("of "):
				last = " " + card.word
			elif card.has("word"):
				words.append(card.word)
	for what: String in pulled:
		_pull(shape, what, float(pulled[what]))
	# A creature of the sea drifts, and one with wings holds them ready.
	out.shape = shape
	out.paint = paint
	out.parts = parts
	out.traits = traits
	# Long names are for kings. The first two words will do.
	words = words.slice(0, 2)
	out.name = " ".join(words + PackedStringArray([str(animal.get("name", body.name))])) + last
	var sorted := played.duplicate()
	sorted.sort()
	out.key = "%s/%s/%s" % [base, home if animal.is_empty() else "", ",".join(PackedStringArray(sorted))]
	for what in PULLS:
		if pulled.has(what):
			out.key += "/%s%.2f" % [what, pulled[what]]
	return out


func _pull(shape: Dictionary, what: String, size: float) -> void:
	match what:
		"head":
			for key in ["head", "snout", "snout_thick", "beak", "ear"]:
				shape[key] *= size
			shape.eye *= sqrt(size)
		"neck":
			shape.neck *= size * size
		"belly":
			for key in ["chest", "waist", "hip"]:
				shape[key] *= size if key == "waist" else sqrt(size)
		"legs":
			shape.leg *= size
		"tail":
			shape.tail *= size
			shape.tail_thick *= sqrt(size)
		"wings":
			shape.span *= size


func _apply(e: Dictionary, out: Dictionary, shape: Dictionary, paint: Dictionary, traits: Dictionary, parts: Array) -> void:
	match e.do:
		"part":
			# A larger one takes the place of the same part.
			for i in range(parts.size() - 1, -1, -1):
				if parts[i].part == e.part:
					parts.remove_at(i)
			parts.append(e)
		"shape":
			shape.merge(e.get("set", {}), true)
			for key: String in e.get("add", {}):
				shape[key] = shape[key] + e.add[key]
			for key: String in e.get("times", {}):
				shape[key] = shape[key] * float(e.times[key])
		"most":
			for key: String in e:
				if key != "do":
					shape[key] = maxf(shape[key], float(e[key]))
		"legs":
			# Bodies without legs grow short ones first.
			if shape.pairs == 0 or shape.leg <= 0.0:
				shape.merge({"pairs": 1 if e.get("add", 0) == 0 else 2, "leg": 0.24, "stance": "sprawl", "leg_thick": 0.06, "foot": "claw"}, true)
				if not out.moves.has("land"):
					out.moves.append("land")
			else:
				shape.pairs = mini(int(shape.pairs) + int(e.get("add", 0)), 6)
				if shape.stance == "bird" and shape.pairs > 1:
					shape.stance = "stand"
			shape.leg = shape.leg * float(e.get("times", 1.0))
		"paint":
			for key: String in e:
				if key in ["do", "mix"]:
					continue
				if key == "pattern" or key in ["eye", "glow"]:
					paint[key] = e[key]
				else:
					paint[key] = "#" + Color(str(paint[key])).lerp(Color(str(e[key])), float(e.get("mix", 1.0))).to_html(false)
		"trait":
			for key: String in e:
				if key != "do":
					traits[key] = float(e[key]) if key == "healing" else traits[key] * float(e[key])
		"moves":
			if not out.moves.has(e.add):
				out.moves.append(e.add)
		"size":
			out.size *= float(e.times)
		"herd":
			out.herd = [maxi(roundi(out.herd[0] * float(e.times)), 1), clampi(roundi(out.herd[1] * float(e.times)), 1, 24)]
		"element":
			out.element = str(e.element)
		"mind":
			out.mind = str(e.mind)


## What a creature is good at, in a few words, such as "Strong, slow, can fly".
static func describe(made: Dictionary) -> String:
	var words: PackedStringArray = []
	var both := {"speed": ["Fast", "Slow"], "strength": ["Strong", "Weak"], "toughness": ["Tough", "Frail"], "sight": ["Sharp-eyed", ""], "stealth": ["Hard to see", ""]}
	for t: String in both:
		var v: float = made.traits[t]
		if v >= 1.15:
			words.append(("Very " + both[t][0].to_lower()) if v >= 1.9 else both[t][0])
		elif v <= 0.85:
			words.append(both[t][1])
	if made.traits.healing > 0.0:
		words.append("Heals")
	for m in [["air", "Flies"], ["sea", "Swims"], ["climb", "Climbs"], ["dig", "Digs"]]:
		if made.moves.has(m[0]):
			words.append(m[1])
	return ", ".join(words)


# --- Life in the wild ----------------------------------------------------------------------

## Lays out the herds, or moves them after the world changed. A herd belongs to its resource marker, so
## it stays the same as long as the marker does.
## ready is what herds_of() found for the same world.
func use(world: WGWorld, ready: Array[Dictionary] = []) -> void:
	herds = herds_of(world) if ready.is_empty() else ready


## Where the wild herds of a world live. Changes nothing, so it can run on a thread.
func herds_of(world: WGWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in world.resources.size():
		var r := world.resources[i]
		if WGHash.unit(_seed, 7001, r.pos.x * 4099 + r.pos.y, r.layer) > SHARE:
			continue
		var home := home_at(world, r.layer, r.pos)
		if home == "":
			continue
		var animal := _roll_animal(r.id, home, WGHash.combine(_seed, 7002, r.pos.x * 4099 + r.pos.y, r.layer))
		if animal == "":
			continue
		var spot := _spot_near(world, r, home)
		if spot == Vector2.INF:
			continue
		var limits: Array = animals[animal].get("herd", [3, 5])
		var count := int(limits[0]) + int(WGHash.unit(_seed, 7003, r.pos.x * 4099 + r.pos.y, r.layer) * (int(limits[1]) - int(limits[0]) + 1))
		out.append({"id": out.size(), "animal": animal, "layer": r.layer, "cell": spot, "count": count, "home": home, "near": i})
	return out


## Where the finished creatures of the nations live: beside their home base.
func own_herds(world: WGWorld) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in mini(nations.size(), world.starts.size()):
		if not nations[i].done:
			continue
		var made := creature(i)
		var pos: Vector2i = world.starts[i].pos
		var layer := WGWorld.layer_of(world.starts[i].home)
		var spot := _spot_near(world, {"pos": pos, "layer": layer}, "cave" if layer >= 0 else _homes[i])
		out.append({"id": -1 - i, "animal": "", "player": i, "layer": layer, "cell": spot if spot != Vector2.INF else Vector2(pos) + Vector2(2.5, 2.5),
			"count": roundi((made.herd[0] + made.herd[1]) * 0.5), "home": "cave" if layer >= 0 else _homes[i], "near": -1})
	return out


## The creature a herd is made of.
func kind_of(herd: Dictionary) -> Dictionary:
	if herd.has("base"):
		return make(herd.base, herd.cards, "sea" if herd.home in ["sea", "flooded"] else "land", herd.pulled)
	return make(herd.animal, []) if herd.animal != "" else creature(herd.player)


## What a cell offers animals: land, sea, cave or flooded. "" for rock, rivers and lakes.
static func home_at(world: WGWorld, layer: int, cell: Vector2i) -> String:
	if cell.x < 1 or cell.y < 1 or cell.x >= world.size - 1 or cell.y >= world.size - 1:
		return ""
	var i := world.index(cell)
	if layer >= 0:
		var cave := world.underground[layer]
		return "" if cave.open[i] == 0 else ("flooded" if cave.flooded[i] else "cave")
	if world.water[i] == WGWorld.Water.OCEAN:
		return "sea" if world.water_level[i] - world.height[i] > 4.0 else ""
	return "land" if world.water[i] == WGWorld.Water.NONE else ""


func _roll_animal(resource: String, home: String, roll_seed: int) -> String:
	var best := ""
	var best_score := INF
	for id: String in animals:
		var a: Dictionary = animals[id]
		if not a.get("near", []).has(resource) or not a.get("home", []).has(home):
			continue
		var score := -log(maxf(WGHash.unit(roll_seed, id.hash()), 1e-12)) / maxf(float(a.get("weight", 1.0)), 0.0001)
		if score < best_score:
			best_score = score
			best = id
	return best


## A place beside a marker with room for the whole herd.
func _spot_near(world: WGWorld, r: Dictionary, home: String) -> Vector2:
	var cell := world.cell_meters()
	var best := Vector2.INF
	var most := 0
	for i in 14:
		var way := Vector2.from_angle(WGHash.unit(_seed, 7004 + i, r.pos.x * 4099 + r.pos.y, r.layer) * TAU)
		var spot := Vector2(r.pos) + Vector2(0.5, 0.5) + way * lerpf(HERD_METERS.x, HERD_METERS.y, i / 13.0) / cell
		var room := 0
		for k in 9:
			var at := spot + (Vector2.from_angle(k * TAU / 8.0) * 32.0 / cell if k < 8 else Vector2.ZERO)
			var c := Vector2i(at)
			if home_at(world, r.layer, c) == home and (r.layer >= 0 or world.cliff[world.index(c)] == 0):
				room += 1
			elif k == 8:
				room = 0
		if room > most:
			most = room
			best = spot
		if most == 9:
			break
	return best if most >= 5 else Vector2.INF


func untouched() -> bool:
	return spawned.is_empty() and nations.all(func(n): return n.body == "")


func to_dict() -> Dictionary:
	return {"nations": nations.duplicate(true), "spawned": spawned.duplicate(true), "size": _size}


static func from_dict(d: Dictionary, world: WGWorld, tables: WGTables) -> WGCreatures:
	var out := WGCreatures.new(world, tables)
	# Another number of nations on the same seed starts over.
	if d.get("nations", []).size() == out.nations.size():
		for i in out.nations.size():
			var n: Dictionary = d.nations[i]
			# A body or card may have left the tables since.
			if n.body == "" or ((out.bodies.has(n.body) or out.animals.has(n.body)) and (n.cards + n.hand).all(func(id): return out.cards.has(id))):
				out.nations[i].merge(n.duplicate(true), true)
	for s: Dictionary in d.get("spawned", []):
		# The world may have been made again with more or less detail.
		var cell: Vector2 = s.cell * world.size / float(d.get("size", world.size))
		if s.layer < world.underground.size() and (out.bodies.has(s.base) or out.animals.has(s.base)) and s.cards.all(func(id): return out.cards.has(id)):
			out.spawned.append(s.merged({"cell": cell}, true))
	return out
