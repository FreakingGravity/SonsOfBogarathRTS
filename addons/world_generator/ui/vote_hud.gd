@tool
class_name WGVoteHud
extends Control
## The nations vote on how the world changes next. Three world cards lie on the table. The player drops a pebble on
## one of them, or two or three with the right rare items, and then the pebbles of the others fall. See WGMakes.

signal finished

const DEAL := 0.5
## Seconds between two pebbles of the others, and until the table is cleared.
const DROP := 0.42
const READ := 2.6

var _cards: Array = []
var _lessons := {}
var _others: Array = []
var _cast: Array = []
var _count := Callable()
var _result := {}
var _colors: Array[Color] = []
var _player := 0
var _left := 0
var _auto := false
var _time := 0.0
var _since := 0.0
## "choose", "drop" (the others vote), "read" and "leave".
var _stage := ""
var _mouse := Vector2.INF
var _held := false
var _art: WGMakeArt
var _own: PackedStringArray = []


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


## Asks the player, shows how everybody voted, and returns the result of count, a Callable that gets all votes.
## lessons are the pieces every card would bring, and own those the player has already. others are the votes of the
## other nations. With auto, votes come in others for the player as well.
func ask(cards: Array, lessons: Dictionary, own: Array, votes: int, others: Array, count: Callable, player: int, colors: Array[Color], art: WGMakeArt, auto := false) -> Dictionary:
	_cards = cards
	_lessons = lessons
	_own = PackedStringArray(own)
	_others = others
	_cast = []
	_count = count
	_player = player
	_colors = colors
	_left = 0 if auto else votes
	_auto = auto
	_art = art
	_result = {}
	_time = 0.0
	_since = 0.0
	_held = false
	_stage = "drop" if _left == 0 else "choose"
	visible = true
	grab_focus()
	set_process(true)
	await finished
	visible = false
	set_process(false)
	return _result


## Puts one pebble of the player on a card. Returns whether there was one left.
func vote(card: String) -> bool:
	if _stage != "choose" or _left <= 0 or not _cards.any(func(c): return c.id == card):
		return false
	_left -= 1
	_cast.append({"player": _player, "card": card, "votes": 1})
	if _left == 0:
		_stage = "drop"
		_since = 0.0
	queue_redraw()
	return true


func _process(delta: float) -> void:
	_time += delta
	if _stage == "drop" and _time > DEAL:
		_since += delta
		if _since > DROP:
			_since = 0.0
			if _others.is_empty():
				_result = _count.call(_together())
				_stage = "read"
			else:
				var v: Dictionary = _others.pop_front()
				for i in int(v.votes):
					_cast.append({"player": v.player, "card": v.card, "votes": 1})
	elif _stage == "read":
		_since += delta
		if _since > READ:
			_stage = "leave"
			_since = 0.0
	elif _stage == "leave":
		_since += delta
		if _since > 0.35:
			_stage = ""
			finished.emit()
			return
	queue_redraw()


## The votes of each nation for each card, added up.
func _together() -> Array:
	var sums := {}
	for v: Dictionary in _cast:
		var key := [v.player, v.card]
		sums[key] = sums.get(key, 0) + int(v.votes)
	return sums.keys().map(func(k): return {"player": k[0], "card": k[1], "votes": sums[k]})


func _gui_input(event: InputEvent) -> void:
	accept_event()
	if event is InputEventMouseMotion:
		_mouse = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse = event.position
		if _stage == "read" and event.pressed:
			_since = READ
		elif event.pressed:
			_held = _stage == "choose" and _left > 0 and _bowl().grow(16.0).has_point(_mouse)
		elif _held:
			_held = false
			for i in _cards.size():
				if _place(i).grow(10.0).has_point(_mouse):
					vote(_cards[i].id)
	elif event is InputEventKey and event.pressed and not event.echo and _stage == "choose" and event.keycode in [KEY_1, KEY_2, KEY_3]:
		var i: int = event.keycode - KEY_1
		if i < _cards.size():
			vote(_cards[i].id)


# --- Drawing -------------------------------------------------------------------------------

func _scale() -> float:
	return minf((size.x - 60.0) / (_cards.size() * 146.0), (size.y - 210.0) / 236.0)


func _place(i: int) -> Rect2:
	var s := _scale()
	var card := WGPaper.CARD * s
	var x := size.x * 0.5 + (i - (_cards.size() - 1) * 0.5) * 146.0 * s
	var into := 1.0 - pow(1.0 - clampf((_time - i * 0.1) / DEAL, 0.0, 1.0), 3.0)
	var y := 62.0 - (1.0 - into) * size.y
	if _stage == "leave":
		y -= _since * _since * size.y * 8.0
	return Rect2(Vector2(x - card.x * 0.5, y).floor(), card)


func _bowl() -> Rect2:
	return Rect2(size.x * 0.5 - 90.0, size.y - 92.0, 180.0, 62.0)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.035, 0.05, 0.80 * minf(_time / 0.3, 1.0)))
	var title := "The world wants to change. What will it be?"
	if _stage in ["read", "leave"] and not _result.is_empty():
		var by: int = _result.by
		title = "%s%s" % ["A tie, so the world decides. " if _result.tied else "", "You pick the place" if by == _player and not _auto else "Nation %d picks the place" % (by + 1) if by >= 0 else "The world picks the place"]
	WGStone.heading(self, Vector2(0, 42), title, 30, WGStone.AMBER, size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var s := _scale()
	for i in _cards.size():
		var c: Dictionary = _cards[i]
		var box := _place(i)
		var wins: bool = _result.get("card", "") == c.id
		var over := _held and box.grow(10.0).has_point(_mouse)
		if wins or over:
			for ring in 6:
				draw_rect(box.grow(3.0 + ring * 3.0), Color(WGDeckHud.GLOW if wins else WGStone.AMBER, 0.15))
		var tint := Color.WHITE if wins or _result.is_empty() else Color(0.6, 0.57, 0.55)
		var lasts := int(c.get("lasts", 0))
		WGPaper.card(self, {"name": c.name, "text": c.get("text", ""), "rule": c.get("rule", ""), "color": c.get("color", "#8f978a"), "label": WGDeckHud.KINDS.get(c.get("kind", ""), "Card"),
			"corner": "Stays" if lasts == 0 else "%d minutes" % (lasts * 4)}, box, func(where: Rect2): WGPaper.sign(self, c.id, Color(str(c.get("color", "#8f978a"))), where), tint)
		_draw_lessons(c.id, Rect2(box.position.x, box.end.y + 8.0, box.size.x, 40.0 * s), s)
		_draw_pebbles(c.id, box, s)
	if _stage == "choose" and _time > DEAL:
		_draw_bowl()
	WGTownHud.paint_hand(self, _mouse, _held, not _held and _stage == "choose" and _bowl().grow(16.0).has_point(_mouse)) if _mouse != Vector2.INF else null


## What this card would teach, so that a nation can vote for what it wants to become.
func _draw_lessons(card: String, box: Rect2, s: float) -> void:
	var some: Array = _lessons.get(card, [])
	var each := box.size.x / maxf(some.size(), 1.0)
	for i in some.size():
		var p: Dictionary = some[i]
		var at := Rect2(box.position + Vector2(i * each + 2.0, 0), Vector2(each - 4.0, 25.0 * s))
		draw_rect(at.grow(2), WGDeckHud.INK)
		var has: bool = p.id in _own
		if _art:
			_art.draw(self, p.id, at, Color(0.55, 0.53, 0.5) if has else Color.WHITE)
		WGStone.line(self, Vector2(at.position.x - 2.0, at.end.y + 17.0), p.name, 15, WGStone.MUTED if has else WGStone.TEXT, at.size.x + 4.0, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_pebbles(card: String, box: Rect2, s: float) -> void:
	var some := _cast.filter(func(v): return v.card == card)
	for i in some.size():
		var spot := box.position + Vector2(22.0 + (i % 5) * 21.5, 100.0 - (i / 5) * 20.0) * s
		_pebble(self, spot, 10.0 * s, _colors[some[i].player % _colors.size()], some[i].player == _player and not _auto)


static func _pebble(canvas: CanvasItem, at: Vector2, r: float, color: Color, own := false) -> void:
	canvas.draw_set_transform(at, -0.2, Vector2(1.0, 0.82))
	if own:
		canvas.draw_circle(Vector2.ZERO, r + 5.0, WGStone.AMBER)
	canvas.draw_circle(Vector2(0, r * 0.12), r + 2.5, WGDeckHud.INK)
	canvas.draw_circle(Vector2.ZERO, r, color)
	canvas.draw_circle(Vector2(r * 0.18, r * 0.22), r * 0.72, color.darkened(0.14))
	canvas.draw_circle(Vector2(-r * 0.12, -r * 0.10), r * 0.66, color.lightened(0.10))
	canvas.draw_circle(Vector2(-r * 0.34, -r * 0.36), r * 0.18, color.lightened(0.55))
	canvas.draw_set_transform(Vector2.ZERO)


func _draw_bowl() -> void:
	var box := _bowl()
	var middle := box.get_center()
	var color := _colors[_player % _colors.size()]
	WGStone.line(self, Vector2(0, box.position.y - 14.0), "Drop your pebble on a card" if _left == 1 else "Drop your %d pebbles on the cards" % _left, 20, WGStone.TEXT, size.x, HORIZONTAL_ALIGNMENT_CENTER)
	draw_set_transform(middle + Vector2(0, 12), 0.0, Vector2(1.0, 0.34))
	draw_circle(Vector2.ZERO, 88.0, WGDeckHud.INK)
	draw_circle(Vector2.ZERO, 84.0, WGTownHud.WOOD)
	draw_circle(Vector2(0, 6), 70.0, WGTownHud.WOOD.darkened(0.35))
	draw_set_transform(Vector2.ZERO)
	var there := _left - int(_held)
	for i in there:
		_pebble(self, middle + Vector2((i - (there - 1) * 0.5) * 42.0, 2.0), 17.0, color)
	if _held:
		_pebble(self, _mouse + Vector2(2, 2), 17.0, color)
