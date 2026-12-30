@tool
class_name WGCardPhotos
extends Node
## Takes the pictures for the cards with the player's own creature on them, so nobody has to draw them.
##
## Creature cards show the creature as it would be with that card. All others show it in front of the drawn picture
## of the card, or on paper in the color of the card if there is none. So a new card needs nothing at all. How the
## creature stands can be set on any card in the tables: "photo": {"look": "front" or "away", "at": "left", "middle" or
## "right", "size": 0.3 to 1.0}, or "photo": false to keep the drawn picture as it is.
##
## WGDeckHud.picture() asks here first. Only world_cards/<id>.png comes before that.

## A picture is new.
signal taken(id: String)

const SIZE := Vector2i(232, 144)
const FINE := 32
## How it turns to the camera. "away" looks into the land.
const TURNS := {"front": 0.6 + PI, "away": -0.55}
const USUAL := {"look": "front", "at": "left", "size": 0.66}

## The one that takes the pictures now, and all it has taken, by the id of the card.
static var now: WGCardPhotos
static var _shots := {}

var _stand: WGCreatureStand
## What is still to be taken: { id, key, made, card, turn, size }. key says when a picture is still good.
var _queue: Array[Dictionary] = []
var _keys := {}
var _busy := false
var _pixels := true
## The creature in the game and the rules for making it, for creature cards that somebody looks up.
var _own := {}
var _creatures: WGCreatures
## Takes everything again, after the look of the game has changed.
var again := Callable()
## Whoever has to come first, because the player is looking at it.
var before: Callable


func _init() -> void:
	process_mode = PROCESS_MODE_ALWAYS


func _enter_tree() -> void:
	now = self


func _exit_tree() -> void:
	if now == self:
		now = null


## The picture of a card, or null if there is none with the creature.
static func picture(id: String) -> Texture2D:
	if is_instance_valid(now) and not _shots.has(id):
		now._look_up(id)
	return _shots.get(id)


## Throws all pictures away, for a new creature.
static func forget() -> void:
	_shots.clear()


## What the creature would be with each of these cards. Only takes those that changed.
func try_on(creatures: WGCreatures, player: int, ids: Array) -> void:
	var n := creatures.nation(player)
	var home: String = creatures.creature(player).home
	_queue.clear()
	for id: String in ids:
		if creatures.cards[id].slot == "none":
			continue
		var played: Array = n.cards.duplicate()
		if not played.has(id):
			played.append(id)
		_ask(id, creatures.make(n.body, played, home, n.get("pulled", {})), creatures.cards[id])


## Puts the finished creature on all cards of the tables.
func pose(creatures: WGCreatures, player: int, tables: WGTables) -> void:
	var made := creatures.creature(player) if player < creatures.nations.size() and creatures.nations[player].done else {}
	again = pose.bind(creatures, player, tables)
	if made.get("key", "") == _own.get("key", "-") and _pixels == WGView3D.pixelated:
		return
	_pixels = WGView3D.pixelated
	_own = made
	_creatures = creatures
	_queue.clear()
	_keys.clear()
	forget()
	if made.is_empty():
		# Goblins are on the drawn pictures already.
		return
	for list: Array in [tables.items, tables.ideas, tables.battle_cards]:
		for card: Dictionary in list:
			_put_in(card.id, card, USUAL)
	for card: Dictionary in tables.cards:
		_put_in(card.id, card, {"look": "away", "at": "left", "size": 0.56})
	for card: Dictionary in tables.creature_cards:
		if card.slot == "none":
			_put_in(card.id, card, {"look": "front", "at": "left", "size": 0.5})
	for age: Dictionary in tables.ages:
		_put_in("age_" + str(age.id), age, USUAL)


func _put_in(id: String, card: Dictionary, usual: Dictionary) -> void:
	if card.get("photo") is bool and not card.photo:
		return
	var how: Dictionary = usual.merged(card.photo if card.get("photo") is Dictionary else {}, true)
	_queue.append({"id": id, "key": "%s %s" % [_own.key, how], "made": _own, "card": card, "how": how})


## A creature card that wasn't on the table in the lobby. Taken when somebody opens the page with it.
func _look_up(id: String) -> void:
	if _creatures == null or _own.is_empty() or not _creatures.cards.has(id) or _creatures.cards[id].slot == "none" or _queue.any(func(q): return q.id == id):
		return
	var played: Array = _own.cards.duplicate()
	if not played.has(id):
		played.append(id)
	_ask(id, _creatures.make(_own.base, played, _own.home), _creatures.cards[id])


func _ask(id: String, made: Dictionary, card: Dictionary) -> void:
	var key: String = made.key
	if _keys.get(id, "") != key:
		_queue.append({"id": id, "key": key, "made": made, "card": card, "how": {"look": "front", "at": "middle", "size": 1.0}, "alone": true})


func is_done() -> bool:
	return _queue.is_empty() and not _busy


func _process(_delta: float) -> void:
	if _pixels != WGView3D.pixelated and again.is_valid():
		again.call()
	if _busy or _queue.is_empty() or DisplayServer.get_name() == "headless" or (before.is_valid() and before.call()):
		return
	_take(_queue.pop_front())


## One picture after the other, each spread over some frames.
func _take(what: Dictionary) -> void:
	_busy = true
	var how: Dictionary = what.how
	var yaw := float(TURNS.get(how.look, TURNS.front))
	var group: Array = _group(what.card) if what.has("alone") and what.card.slot in ["size", "mind"] else []
	var seen := await _seen(what.made, yaw, clampf(float(how.size), 0.3, 1.0))
	if seen and group:
		var image := _paper(Color(str(what.card.get("color", "#8f978a"))))
		for one: Array in group:
			seen = await _seen(what.made, yaw, one[1])
			image.blend_rect(seen, Rect2i(Vector2i.ZERO, seen.get_size()), Vector2i(one[0]) - Vector2i(seen.get_width() / 2, seen.get_height()))
		_shots[what.id] = ImageTexture.create_from_image(image)
	elif seen:
		var image := _paper(Color(str(what.card.get("color", "#8f978a")))) if what.has("alone") else _drawn(what.id, what.card)
		var rest := SIZE - seen.get_size()
		var x: int = {"left": -rest.x / 4, "right": rest.x + rest.x / 4}.get(how.at, rest.x / 2)
		if what.has("alone") or how.at == "middle":
			x = rest.x / 2
		image.blend_rect(seen, Rect2i(Vector2i.ZERO, seen.get_size()), Vector2i(x, rest.y))
		_shots[what.id] = ImageTexture.create_from_image(image)
	if seen:
		_keys[what.id] = what.key
		taken.emit(what.id)
	_busy = false


## Where the feet are of everybody in the picture of a card about size or number, and how large each is.
static func _group(card: Dictionary) -> Array:
	for e: Dictionary in card.get("effects", []):
		var times := float(e.get("times", 1.0)) if e.get("do", "") in ["size", "herd"] else 1.0
		if e.get("do", "") == "size" and times > 1.0:
			return [[Vector2(196, 138), 0.3], [Vector2(96, 146), 1.0]]
		if times > 1.0 or (e.get("do", "") == "size" and times < 1.0):
			var s := 0.38 if e.do == "size" else 0.5
			return [[Vector2(66, 84), s], [Vector2(162, 80), s], [Vector2(112, 108), s], [Vector2(54, 136), s], [Vector2(176, 134), s]]
	return []


var _last := {}


## The creature alone, with nothing behind it.
func _seen(made: Dictionary, yaw: float, share: float) -> Image:
	var key := str([made.key, yaw, share, WGView3D.pixelated])
	if _last.has(key):
		return _last[key]
	# Even, because large pixels are two wide.
	var pixels := Vector2i((Vector2(SIZE) * share * 0.5).round())
	if _stand == null:
		_stand = WGCreatureStand.new(pixels)
		_stand.fine = FINE
		_stand.alive = false
		add_child(_stand)
	_stand._pixels = pixels
	_stand.refit()
	_stand.show_creature(made)
	while not _stand.ready_to_see():
		await get_tree().process_frame
	_stand.yaw = yaw
	_stand.bounce = 0.0
	_stand._place()
	_stand._refresh()
	for i in 2:
		await RenderingServer.frame_post_draw
	var image := _stand.get_texture().get_image()
	if image == null:
		return null
	image.convert(Image.FORMAT_RGBA8)
	if image.get_width() != pixels.x * 2:
		image.resize(pixels.x * 2, pixels.y * 2, Image.INTERPOLATE_NEAREST)
	# Only the poses of the same creature are wanted again.
	if not _last.is_empty() and not _last.keys()[0].begins_with(str([made.key]).trim_suffix("]")):
		_last.clear()
	_last[key] = image
	return image


static func _drawn(id: String, card: Dictionary) -> Image:
	var picture := WGDeckHud.drawn(id)
	if picture == null:
		return _paper(Color(str(card.get("color", "#8f978a"))))
	var out := picture.get_image()
	if out.is_compressed():
		out.decompress()
	out.convert(Image.FORMAT_RGBA8)
	if out.get_size() != SIZE:
		out.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_NEAREST)
	return out


## Paper in the color of the card, with strokes around a lighter middle.
static func _paper(color: Color) -> Image:
	var light := color.lerp(Color("#efe0b8"), 0.62)
	var dark := light.darkened(0.13)
	var out := Image.create(SIZE.x / 2, SIZE.y / 2, false, Image.FORMAT_RGBA8)
	var half := Vector2(out.get_size()) * 0.5
	for y in out.get_height():
		for x in out.get_width():
			var off := (Vector2(x, y) + Vector2(0.5, 0.5) - half) / half
			out.set_pixel(x, y, light.lightened(0.12) if off.length() < 0.82 else dark if (x + y) % 5 < 2 else light)
	out.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_NEAREST)
	return out
