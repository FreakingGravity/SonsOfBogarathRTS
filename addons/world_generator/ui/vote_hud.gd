@tool
class_name WGVoteHud
extends Control
## A round of world cards. The card of each of the two players lies on the table, and the player picks up their own to
## put it somewhere on the land. With the right rare items there are two or three to choose from. See WGMakes.

signal finished

const DEAL := 0.5
## Seconds to look at the cards when there is nothing to pick up.
const READ := 3.4

## What lies on the table, from the left: { hand, card }, and the hands as { player, cards, own }.
var _cards: Array = []
var _hands: Array = []
var _lessons := {}
var _taken := ""
var _colors: Array[Color] = []
var _player := 0
var _time := 0.0
var _since := 0.0
## "choose", "read" and "leave".
var _stage := ""
var _mouse := Vector2.INF
var _art: WGMakeArt
var _own: PackedStringArray = []
## The table opened by itself, so a click that was meant for the map doesn't put the cards away.
var _unasked := false


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	texture_filter = WGView3D.canvas_filter()
	add_to_group(WGView3D.GROUP)
	focus_mode = FOCUS_ALL
	process_mode = PROCESS_MODE_ALWAYS
	mouse_default_cursor_shape = CURSOR_ARROW
	visible = false
	set_process(false)


func refit() -> void:
	texture_filter = WGView3D.canvas_filter()
	queue_redraw()


## Shows the cards of both players, and returns the id of the one the player picked up, or "" if none of the hands is
## "own". hands are in the order they are played. lessons are the pieces every card can teach the player, and own those the player has.
## With unasked, only Esc puts the cards back.
func ask(hands: Array, lessons: Dictionary, own: Array, player: int, colors: Array[Color], art: WGMakeArt, unasked := false) -> String:
	_unasked = unasked
	_hands = hands
	_cards = []
	for i in hands.size():
		for c in hands[i].cards:
			_cards.append({"hand": i, "card": c})
	_lessons = lessons
	_own = PackedStringArray(own)
	_player = player
	_colors = colors
	_art = art
	_taken = ""
	_time = 0.0
	_since = 0.0
	_stage = "choose" if hands.any(func(h): return h.own) else "read"
	visible = true
	grab_focus()
	set_process(true)
	await finished
	visible = false
	set_process(false)
	return _taken


## The player picks up one of their cards. Returns whether it is theirs.
func take(card: String) -> bool:
	if _stage != "choose" or not _cards.any(func(c): return c.card.id == card and _hands[c.hand].own):
		return false
	_taken = card
	_stage = "leave"
	_since = 0.0
	queue_redraw()
	return true


## The cards go back to wait beside the map.
func put_back() -> void:
	if _stage == "choose":
		_stage = "leave"
		_since = 0.0


func _process(delta: float) -> void:
	_time += delta
	if _stage in ["read", "leave"]:
		_since += delta
		if _stage == "read" and _since > READ:
			_stage = "leave"
			_since = 0.0
		elif _stage == "leave" and _since > 0.35:
			_stage = ""
			finished.emit()
			return
	queue_redraw()


## Which card of the player is under a point, or -1.
func _under(at: Vector2) -> int:
	for i in _cards.size():
		if _hands[_cards[i].hand].own and _place(i).has_point(at):
			return i
	return -1


func _gui_input(event: InputEvent) -> void:
	accept_event()
	if event is InputEventMouseMotion:
		_mouse = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_mouse = event.position
		if _stage == "read":
			_since = READ
		elif _stage == "choose" and _time > DEAL and _under(_mouse) >= 0:
			take(_cards[_under(_mouse)].card.id)
		elif _stage == "choose" and _time > DEAL and not _unasked:
			put_back()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		put_back()
	elif event is InputEventKey and event.pressed and not event.echo and _stage == "choose" and event.keycode in [KEY_1, KEY_2, KEY_3]:
		var mine := _cards.filter(func(c): return _hands[c.hand].own)
		var i: int = event.keycode - KEY_1
		if i < mine.size():
			take(mine[i].card.id)


# --- Drawing -------------------------------------------------------------------------------

## How wide everything on the table is at scale 1. The two hands lie apart.
func _wide() -> float:
	return _cards.size() * 146.0 + (_hands.size() - 1) * 40.0


func _scale() -> float:
	return minf((size.x - 60.0) / _wide(), (size.y - 210.0) / 236.0)


func _place(i: int) -> Rect2:
	var s := _scale()
	var card := WGPaper.CARD * s
	var x: float = size.x * 0.5 + ((i + 0.5) * 146.0 + _cards[i].hand * 40.0 - _wide() * 0.5) * s
	var into := 1.0 - pow(1.0 - clampf((_time - i * 0.1) / DEAL, 0.0, 1.0), 3.0)
	var y := 104.0 - (1.0 - into) * size.y
	if _stage == "leave" and _cards[i].card.id != _taken:
		y -= _since * _since * size.y * 8.0
	var box := Rect2(Vector2(x - card.x * 0.5, y).floor(), card)
	# The one that was picked up comes along with the hand, and shrinks on its way to the land.
	if _stage == "leave" and _cards[i].card.id == _taken:
		var part := clampf(_since / 0.35, 0.0, 1.0)
		var to := _mouse if _mouse != Vector2.INF else box.get_center()
		var small := card * (1.0 - 0.7 * part)
		return Rect2(box.get_center().lerp(to, part) - small * 0.5, small)
	return box


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.035, 0.05, 0.80 * minf(_time / 0.3, 1.0)))
	WGStone.heading(self, Vector2(0, 42), "World cards" if _cards.size() > 1 else "Your world card", 30, WGStone.AMBER, size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var s := _scale()
	var over := _under(_mouse) if _stage == "choose" and _time > DEAL and _mouse != Vector2.INF else -1
	for i in _cards.size():
		var c: Dictionary = _cards[i].card
		var box := _place(i)
		var held: bool = _stage == "leave" and c.id == _taken
		if i == over:
			box.position.y -= 8.0
			for ring in 6:
				draw_rect(box.grow(3.0 + ring * 3.0), Color(WGStone.AMBER, 0.15))
		var lasts := int(c.get("lasts", 0))
		WGPaper.card(self, {"name": c.name, "text": c.get("text", ""), "rule": c.get("rule", ""), "color": c.get("color", "#8f978a"), "label": WGDeckHud.KINDS.get(c.get("kind", ""), "Card"),
			"corner": "Stays" if lasts == 0 else "%d minutes" % int(c.get("minutes", lasts))}, box, func(where: Rect2): WGPaper.sign(self, c.id, Color(str(c.get("color", "#8f978a"))), where))
		if not held:
			_draw_lessons(c.id, Rect2(box.position.x, box.end.y + 8.0, box.size.x, 40.0 * s), s)
	for i in _hands.size():
		_draw_owner(i, s)
	if _stage == "choose" and _time > DEAL:
		var many: bool = _hands.any(func(h): return h.own and h.cards.size() > 1)
		WGStone.line(self, Vector2(0, size.y - 34.0), ("The game waits for you. " if _unasked else "") + ("Choose one of your cards" if many else "Take your card") + ", then choose where it lands. It teaches you only if it changes your land. "
			+ ("Esc to decide later" if _unasked else "Click beside %s to decide later" % ("them" if many else "it")), 20, WGStone.TEXT, size.x, HORIZONTAL_ALIGNMENT_CENTER)
	if _mouse != Vector2.INF:
		WGTownHud.paint_hand(self, _mouse, _stage == "leave" and _taken != "", over >= 0)


## Whose cards these are, over them, with who goes first.
func _draw_owner(hand: int, s: float) -> void:
	var some := range(_cards.size()).filter(func(i): return _cards[i].hand == hand)
	if some.is_empty() or _hands.size() < 2 or _stage == "leave" or _time < DEAL:
		return
	var from := _place(some[0]).position.x
	var to := _place(some[-1]).end.x
	var who: int = _hands[hand].player
	var name := "You" if who == _player else "Nation %d" % (who + 1)
	draw_rect(Rect2(from, 92.0, to - from, 4.0), _colors[who % _colors.size()])
	WGStone.line(self, Vector2(from, 82.0), name, 20, WGStone.TEXT, to - from, HORIZONTAL_ALIGNMENT_CENTER)


## What this card teaches, so that nobody is surprised by what they become.
func _draw_lessons(card: String, box: Rect2, s: float) -> void:
	var some: Array = _lessons.get(card, [])
	if some.is_empty():
		WGStone.line(self, Vector2(box.position.x, box.position.y + 17.0), "Your people learn nothing from it", 15, WGStone.MUTED, box.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var each := box.size.x / some.size()
	for i in some.size():
		var p: Dictionary = some[i]
		var at := Rect2(box.position + Vector2(i * each + 2.0, 0), Vector2(each - 4.0, 25.0 * s))
		draw_rect(at.grow(2), WGDeckHud.INK)
		var has: bool = p.id in _own
		if _art:
			_art.draw(self, p.id, at, Color(0.55, 0.53, 0.5) if has else Color.WHITE)
		WGStone.line(self, Vector2(at.position.x - 2.0, at.end.y + 17.0), p.name, 15, WGStone.MUTED if has else WGStone.TEXT, at.size.x + 4.0, HORIZONTAL_ALIGNMENT_CENTER)
