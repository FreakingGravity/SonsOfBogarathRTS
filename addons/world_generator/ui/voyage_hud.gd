@tool
class_name WGVoyageHud
extends Control
## The sea chart of a campaign: the islands so far, who won them, who is how far on this one, and the rare items.
## Once an island is over, the player drags the boat to the next one. Fills its parent.

## The boat leaves for the next island, or for another sea and a new campaign.
signal sail(fresh: bool)
signal closed

const INK := WGDeckHud.INK
const PAPER := WGDeckHud.PAPER
const RULE := WGDeckHud.RULE
const WOOD := WGTownHud.WOOD
const TEXT := WGStone.TEXT
const AMBER := WGStone.AMBER
const SEA := Color("#a9c4bb")
## Everything is laid out on a sheet of this size and scaled to the window.
const SHEET := Vector2(1280, 760)
const CHART := Rect2(66, 118, 1148, 262)
const SAIL_LINES: PackedStringArray = ["The wind is with you. A new shore lies ahead.", "The old island sinks below the horizon.", "Your people row through the night.", "Land on the horizon!"]

var campaign: WGCampaign
var player := 0
var colors: Array = [Color.WHITE]
## Pictures of flags by player, for those who have one.
var flags := {}
## Whether the player knows a nation. While an island is played, the chart says nothing about the others.
var met := func(_who: int) -> bool: return true
## How far the voyage is, from 0 to 1.
var sailed := 0.0
## "look", "over", "sail", "landed" or "final".
var mode := "look"

var _mouse := Vector2.INF
var _held := false
var _time := 0.0
var _along := 0.0
var _fresh := false
var _items: Array[Dictionary] = []


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	focus_mode = FOCUS_ALL
	clip_contents = true
	visible = false


## Another world is on show. If the boat was on its way, it has arrived.
func arrive(with: WGCampaign, nation_colors: Array) -> void:
	campaign = with
	colors = nation_colors
	_held = false
	if visible and mode == "sail":
		mode = "landed"
		_time = 0.0
	else:
		visible = false


func open(who := 0) -> void:
	if campaign == null or not campaign.exists() or mode == "sail" and visible:
		return
	player = who
	mode = "final" if campaign.final else ("over" if campaign.over else "look")
	_held = false
	_time = 0.0
	visible = true
	grab_focus()


func close() -> void:
	if mode == "sail":
		return
	visible = false
	_held = false
	mouse_default_cursor_shape = CURSOR_ARROW
	closed.emit()


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if mode == "sail":
		_along = move_toward(_along, sailed, delta * 0.6)
	queue_redraw()


# --- Places on the sheet -------------------------------------------------------------------

func _scale() -> float:
	return minf(size.x / SHEET.x, size.y / SHEET.y)


func _corner() -> Vector2:
	return ((size - SHEET * _scale()) * 0.5).floor()


func _count() -> int:
	return int(campaign.rules.islands)


func island_at(i: int) -> Vector2:
	var apart := (CHART.size.x - 210.0) / maxi(_count() - 1, 1)
	return Vector2(CHART.position.x + 95.0 + i * apart, CHART.position.y + (92.0 if i % 2 == 0 else 142.0))


## The island the boat lies at, counted from 0.
func _here() -> int:
	return campaign.island - 1


func berth(i: int) -> Vector2:
	return island_at(i) + Vector2(88, 8)


## Where the boat is meant to go.
func goal() -> Vector2:
	return CHART.end - Vector2(58, 60) if mode == "final" or _fresh and mode == "sail" else berth(mini(_here() + 1, _count() - 1))


func boat() -> Vector2:
	if _held:
		return _mouse
	var from := berth(_here())
	if mode == "sail":
		var at := from.lerp(goal(), _along)
		return at + Vector2(0, -sin(_along * PI) * 26.0 + sin(_time * 3.0) * 3.0)
	return from + Vector2(0, sin(_time * 1.7) * 2.0)


func _can_sail() -> bool:
	return mode in ["over", "final"] and _time > 0.6


# --- The hand ------------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse = (event.position - _corner()) / _scale()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _can_sail() and _mouse.distance_to(boat()) < 46.0:
				_held = true
			elif _time > 0.6 and (not Rect2(20, 14, SHEET.x - 40, SHEET.y - 28).has_point(_mouse) or _on_rod(_mouse) or mode == "landed"):
				close()
		elif _held:
			_held = false
			if _mouse.distance_to(goal()) < 84.0:
				_fresh = mode == "final"
				mode = "sail"
				sailed = 0.0
				_along = 0.0
				_time = 0.0
				sail.emit(_fresh)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and not _held:
		close()
	accept_event()


func _on_rod(at: Vector2) -> bool:
	return at.x < 60.0 or at.x > SHEET.x - 60.0


# --- Drawing -------------------------------------------------------------------------------

func _line(at: Vector2, text: String, letters: int, color := TEXT, wide := -1.0, side := HORIZONTAL_ALIGNMENT_LEFT, title := false) -> void:
	if title:
		WGStone.heading(self, at, text, roundi(letters * 1.12), color, wide, side)
	else:
		WGStone.line(self, at, text, letters, color, wide, side)


## Letters on the chart itself.
func _ink(at: Vector2, text: String, letters: int, color := INK, wide := -1.0, side := HORIZONTAL_ALIGNMENT_LEFT, title := false) -> void:
	draw_string(WGStone.title_font() if title else WGStone.font(), at, text, side, wide, letters if title else roundi(letters * WGStone.LETTERS), color)


func _lines(at: Vector2, text: String, letters: int, wide: float, color := TEXT) -> float:
	return WGStone.lines(self, at, text, letters, wide, color)


func _color(who: int) -> Color:
	return colors[who % colors.size()] if who >= 0 else Color("#8f978a")


func _name(who: int) -> String:
	return "You" if who == player else "Nation %d" % (who + 1)


func _draw() -> void:
	if campaign == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.04, 0.03, 0.72))
	draw_set_transform(_corner(), 0.0, Vector2.ONE * _scale())
	_draw_sheet()
	_draw_heading()
	_draw_sea()
	_draw_card()
	if mode == "landed":
		_draw_marks()
	else:
		_draw_nations()
	_draw_items()
	_draw_hint()
	if _mouse != Vector2.INF:
		WGTownHud.paint_hand(self, _mouse + Vector2(0, 14) if _held else _mouse, _held, not _held and (_can_sail() and _mouse.distance_to(boat()) < 46.0 or _on_rod(_mouse)))
	draw_set_transform(Vector2.ZERO)


func _draw_sheet() -> void:
	WGStone.slab(self, Rect2(30, 14, SHEET.x - 60, SHEET.y - 28))


func _draw_heading() -> void:
	var age: Dictionary = campaign.age()
	var title := "Island %d of %d, %s" % [campaign.island, _count(), age.name]
	var text := "The world ends in %d minutes." % ceili(campaign.time_left() / 60.0) if campaign.ends() else "Sandbox. The world waits for you."
	if mode in ["over", "final"]:
		var e := campaign.ending(campaign.over.ending)
		var who: int = campaign.over.winner
		title = "%s %s this island" % [_name(who), "win" if who == player else "wins"] if who >= 0 else "No nation wins this island"
		if mode == "final":
			var best: int = campaign.final.winner
			title = "Campaign over. %s won the most islands" % _name(best) if best >= 0 else "Campaign over. No nation prevailed"
		text = "%s. %s" % [e.name, e.text]
		if who >= 0 and campaign.over.how != "doom" and mode != "final":
			text += " The great reset leads to the %s." % campaign.ages[campaign.next_stage()].name
	elif mode == "sail":
		title = "At sea"
		text = SAIL_LINES[int(_time / 4.0) % SAIL_LINES.size()]
	elif mode == "landed":
		text = age.text
	_line(Vector2(66, 74), title, 36, AMBER, SHEET.x - 132, HORIZONTAL_ALIGNMENT_CENTER, true)
	_line(Vector2(66, 104), text, 22, WGStone.MUTED, SHEET.x - 132, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_sea() -> void:
	draw_rect(CHART.grow(5), WGStone.RIM)
	draw_rect(CHART.grow(3), INK)
	draw_rect(CHART, SEA)
	for i in 90:
		var at := CHART.position + Vector2(WGHash.unit(71, i), WGHash.unit(72, i)) * (CHART.size - Vector2(40, 16)) + Vector2(4, 8)
		var long := 10.0 + 14.0 * WGHash.unit(73, i)
		draw_polyline(PackedVector2Array([at, at + Vector2(long * 0.33, -3), at + Vector2(long * 0.66, 0), at + Vector2(long, -3)]), Color("#7fa39c"), 1.5)
	var here := _here()
	for i in _count() - 1:
		_draw_way(berth(i), berth(i + 1) if i + 1 < _count() else goal(), i < here or i == here and mode == "sail" and not _fresh)
	for i in _count():
		_draw_island(i)
	if mode == "final" or mode == "sail" and _fresh:
		_draw_way(berth(here), goal(), false)
		draw_circle(goal(), 40.0, INK)
		draw_circle(goal(), 37.0, PAPER)
		draw_circle(goal(), 31.0, SEA.lightened(0.15))
		_ink(goal() + Vector2(-31, 12), "?", 38, INK, 62.0, HORIZONTAL_ALIGNMENT_CENTER, true)
		_ink(goal() + Vector2(-70, 56), "New campaign", 18, INK, 140.0, HORIZONTAL_ALIGNMENT_CENTER)
	elif _can_sail():
		draw_arc(goal(), 34.0 + sin(_time * 4.0) * 4.0, 0, TAU, 32, INK, 5.0)
		draw_arc(goal(), 34.0 + sin(_time * 4.0) * 4.0, 0, TAU, 32, Color("#ffd23f"), 2.5)
	_draw_boat(boat(), _color(player))


func _draw_way(from: Vector2, to: Vector2, done: bool) -> void:
	var n := int(from.distance_to(to) / 15.0)
	for i in range(3, n - 2):
		var t := i / float(n)
		var at := from.lerp(to, t) + Vector2(0, -sin(t * PI) * 26.0)
		draw_rect(Rect2(at - Vector2(3, 1.5), Vector2(7, 3.5)), Color(INK, 1.0 if done else 0.35))


func _outline(i: int, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in 26:
		var a := TAU * k / 26.0
		var bump := 0.0
		for f in 3:
			bump += sin(a * (f + 2) + WGHash.unit(campaign.seed_value, 9441, i, f) * TAU) * 0.13 / (f * 0.5 + 1.0)
		out.append(island_at(i) + Vector2(cos(a) * 1.28, sin(a) * 0.78) * r * (1.0 + bump))
	return out


func _draw_island(i: int) -> void:
	var at := island_at(i)
	var here := _here()
	if i > here:
		var line := _outline(i, 44.0)
		for k in range(0, line.size(), 2):
			draw_line(line[k], line[(k + 1) % line.size()], Color(INK, 0.6), 2.5)
		_ink(at + Vector2(-40, 12), "?", 36, Color(INK, 0.6), 80.0, HORIZONTAL_ALIGNMENT_CENTER, true)
		return
	var past: Dictionary = campaign.past[i] if i < campaign.past.size() else {}
	var e: Dictionary = campaign.ending(past.get("ending", ""))
	draw_colored_polygon(_outline(i, 60.0), Color("#8fb3aa"))
	draw_colored_polygon(_outline(i, 53.0), INK)
	draw_colored_polygon(_outline(i, 49.5), Color("#dfc08a"))
	var ground := Color(str(e.color)).lerp(Color("#8fae4a"), 0.35) if e else Color("#8fae4a")
	draw_colored_polygon(_outline(i, 43.0), ground)
	for k in 9:
		var p := at + Vector2(WGHash.unit(81, i, k) - 0.5, WGHash.unit(82, i, k) - 0.5) * Vector2(66, 34)
		draw_line(p, p + Vector2(7, -5), ground.darkened(0.25), 2.0)
	# Two hills and a tree, so it looks like one.
	for k in 2:
		var foot := at + Vector2(-26 + k * 20, 10 - k * 7)
		draw_colored_polygon(PackedVector2Array([foot + Vector2(-15, 2), foot + Vector2(0, -21), foot + Vector2(15, 2)]), INK)
		draw_colored_polygon(PackedVector2Array([foot + Vector2(-11, 0), foot + Vector2(0, -16), foot + Vector2(11, 0)]), ground.darkened(0.12) if k else ground.lightened(0.2))
	var pole := at + Vector2(24, 8)
	if past:
		draw_line(pole + Vector2(0, 2), pole + Vector2(0, -44), INK, 6.0)
		draw_line(pole, pole + Vector2(0, -42), WOOD, 2.5)
		draw_rect(Rect2(pole + Vector2(-1, -47), Vector2(33, 23)), INK)
		if flags.has(past.winner):
			draw_texture_rect(flags[past.winner], Rect2(pole + Vector2(2, -44), Vector2(27, 17)), false)
		else:
			draw_rect(Rect2(pole + Vector2(2, -44), Vector2(27, 17)), _color(past.winner))
		if past.winner < 0:
			_ink(pole + Vector2(2, -29), "?", 18, INK, 27.0, HORIZONTAL_ALIGNMENT_CENTER, true)
	_ink(at + Vector2(-110, 62), past.age if past else str(campaign.age().name), 20, INK, 220.0, HORIZONTAL_ALIGNMENT_CENTER, true)
	if past:
		_ink(at + Vector2(-110, 80), e.get("name", ""), 17, INK, 220.0, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_boat(at: Vector2, color: Color) -> void:
	var lean := sin(_time * 2.1) * (0.09 if mode == "sail" else 0.035)
	var p := func(x: float, y: float) -> Vector2: return at + Vector2(x, y).rotated(lean)
	draw_colored_polygon(PackedVector2Array([p.call(-33, 2), p.call(35, 2), p.call(24, 21), p.call(-21, 21)]), INK)
	draw_line(p.call(0, 6), p.call(0, -45), INK, 8.0)
	draw_line(p.call(0, 6), p.call(0, -43), WOOD, 3.5)
	draw_colored_polygon(PackedVector2Array([p.call(2, -47), p.call(33, -9), p.call(2, -5)]), INK)
	draw_colored_polygon(PackedVector2Array([p.call(5, -39), p.call(27, -11), p.call(5, -8)]), color)
	draw_line(p.call(7, -20), p.call(19, -19), color.darkened(0.3), 2.0)
	for x: float in [-20.0, -9.0]:
		draw_circle(p.call(x, -2), 7.5, INK)
		for side: float in [-1.0, 1.0]:
			draw_line(p.call(x, -3), p.call(x + side * 10.0, -6), INK, 5.0)
			draw_line(p.call(x, -3), p.call(x + side * 8.5, -5.5), WGTownHud.SKIN_DARK, 2.0)
		draw_circle(p.call(x, -2), 5.2, WGTownHud.SKIN)
		draw_rect(Rect2(p.call(x - 3, -4), Vector2(2, 2)), INK)
		draw_rect(Rect2(p.call(x + 1, -4), Vector2(2, 2)), INK)
	draw_colored_polygon(PackedVector2Array([p.call(-27, 5), p.call(29, 5), p.call(21, 17.5), p.call(-19, 17.5)]), WOOD)
	draw_line(p.call(-23, 11), p.call(25, 11), WOOD.darkened(0.3), 2.0)


## The card at the left: how this island ended, or the age.
func _draw_card() -> void:
	var c := {}
	var picture := ""
	if mode in ["over", "final"]:
		var e := campaign.ending(campaign.over.ending)
		c = {"name": e.name, "text": e.text, "rule": e.after, "color": e.color, "label": e.mark, "corner": WGHandbook.HOW.get(campaign.over.how, "")}
		picture = e.picture
	else:
		var a := campaign.age()
		c = {"name": a.name, "text": a.text, "rule": a.rule, "color": a.color, "label": "Great reset" if a.get("reset", false) else "Island %d" % campaign.island, "corner": ""}
		picture = "age_" + str(a.id)
	WGPaper.card(self, c, Rect2(74, 400, 205, 300), func(box: Rect2): WGPaper.sign(self, picture, Color(str(c.color)), box))


func _draw_nations() -> void:
	var box := Rect2(304, 398, 552, 302)
	WGStone.hole(self, box)
	var heads := {"Islands": 104.0, "Hearth": 210.0, "Goblins": 330.0, "Bogarite nodes": 426.0}
	for title: String in heads:
		_line(box.position + Vector2(heads[title], 21), title, 19, WGStone.MUTED)
	var n := campaign.stands.size()
	var high := minf(34.0, (box.size.y - 86.0) / maxi(n, 1))
	for i in n:
		var s := campaign.stands[i]
		# Rebels have never been on another island.
		var won: int = campaign.wins[i] if i < campaign.wins.size() else 0
		var y := box.position.y + 28.0 + i * high
		var middle := y + high * 0.5
		var letters := int(clampf(high * 0.72, 12, 20))
		if i == player:
			draw_rect(Rect2(box.position.x, y, box.size.x, high), Color(AMBER, 0.22))
		var known: bool = i == player or mode != "look" or met.call(i)
		draw_rect(Rect2(box.position.x + 8, middle - 7, 16, 14), INK)
		draw_rect(Rect2(box.position.x + 10, middle - 5, 12, 10), _color(i) if known else WGStone.SLAB)
		_line(Vector2(box.position.x + 30, middle + letters * 0.32), _name(i) if known else "Unknown", letters, WGStone.TEXT if known else WGStone.MUTED)
		if not known:
			for title: String in heads:
				_line(Vector2(box.position.x + heads[title] + 8, middle + letters * 0.32), "?", letters, WGStone.MUTED)
			continue
		for k in int(campaign.rules.needs):
			var at := Vector2(box.position.x + heads.Islands + 8 + k * 24, middle)
			draw_colored_polygon(PackedVector2Array([at + Vector2(-6, 9), at + Vector2(-6, -9), at + Vector2(12, -3), at + Vector2(-3, 3), at + Vector2(-3, 9)]), INK if k < won else Color(WGStone.MUTED, 0.3))
			if k < won:
				draw_colored_polygon(PackedVector2Array([at + Vector2(-3, -5), at + Vector2(7, -2.5), at + Vector2(-3, 1)]), _color(i))
		# What is left of its fire. More than it began with is stolen from others.
		var fire: int = s.home + s.taken
		if campaign.is_beaten(i) or fire <= 0:
			_line(Vector2(box.position.x + heads.Hearth, middle + letters * 0.32), "beaten" if campaign.is_beaten(i) else "cold", letters, Color("#8fc4dc"))
		else:
			for k in mini(fire, 4):
				_draw_ember(Vector2(box.position.x + heads.Hearth + 10 + k * 24, middle), true)
		_line(Vector2(box.position.x + heads.Goblins, middle + letters * 0.32), str(campaign.towns.people(i)), letters)
		var many: int = campaign.nodes.of(i).size()
		_draw_bar(Rect2(box.position.x + heads["Bogarite nodes"], middle - 7, 104, 14), clampf(float(many) / maxi(campaign.nodes.needed(), 1), 0.0, 1.0), Color("#a45fe0"), str(many))
	var words := "To win: control %d of the %d bogarite nodes for %d seconds, or beat %s." % [campaign.nodes.needed(), campaign.nodes.all().size(), int(campaign.rules.reset_seconds),
		"the other player" if campaign.mode_rules().players.size() > 1 else "every other nation"]
	words += " If the world ends first, the player clearly ahead wins." if campaign.ends() else " There is no time limit."
	_lines(Vector2(box.position.x + 10, box.end.y - 55), words, 16, box.size.x - 20.0, WGStone.MUTED)


func _draw_ember(at: Vector2, lit: bool) -> void:
	var flame := PackedVector2Array([Vector2(-7, 6), Vector2(-7, -1), Vector2(-3, -5), Vector2(0, -12), Vector2(5, -4), Vector2(7, 1), Vector2(6, 7), Vector2(0, 9)])
	var move := Transform2D(0.0, at)
	draw_colored_polygon(move * flame, INK if lit else Color(WGStone.MUTED, 0.3))
	if lit:
		draw_colored_polygon(Transform2D(0.0, Vector2.ONE * 0.66, 0.0, at + Vector2(0, 1)) * flame, Color("#e0662b"))
		draw_colored_polygon(Transform2D(0.0, Vector2.ONE * 0.32, 0.0, at + Vector2(0, 4)) * flame, Color("#ffd23f"))


func _draw_bar(box: Rect2, share: float, color: Color, text: String) -> void:
	WGStone.hole(self, box.grow(1))
	draw_rect(Rect2(box.position, Vector2(box.size.x * share, box.size.y)), color)
	_line(box.position + Vector2(0, 12), text, 16, Color.WHITE, box.size.x - 5.0, HORIZONTAL_ALIGNMENT_RIGHT)


## What earlier islands left on this one.
func _draw_marks() -> void:
	var box := Rect2(304, 398, 552, 302)
	WGStone.hole(self, box)
	_line(box.position + Vector2(12, 26), "Marks of past islands", 24, AMBER, -1, HORIZONTAL_ALIGNMENT_LEFT, true)
	var y := box.position.y + 40.0
	if campaign.marks().is_empty():
		_line(Vector2(box.position.x + 12, y + 18), "None. This is the first island.", 19, WGStone.MUTED)
	for e: Dictionary in campaign.marks():
		draw_circle(Vector2(box.position.x + 22, y + 13), 8.0, INK)
		draw_circle(Vector2(box.position.x + 22, y + 13), 5.5, Color(str(e.color)))
		_line(Vector2(box.position.x + 38, y + 18), e.mark, 20)
		y += 22.0 + _lines(Vector2(box.position.x + 38, y + 23), e.after, 17, box.size.x - 56.0, WGStone.MUTED) + 6.0


func _draw_items() -> void:
	var box := Rect2(876, 398, 332, 302)
	WGStone.hole(self, box)
	_line(box.position + Vector2(10, 21), "Relics", 19, WGStone.MUTED)
	_items.clear()
	if campaign.owned.is_empty():
		_lines(box.position + Vector2(10, 32), "None found yet. Relics are earned through great feats in battle and rare strokes of luck. They stay with their owner on the next island.", 18, box.size.x - 20.0)
	for i in campaign.owned.size():
		var one := campaign.owned[i]
		var at := Rect2(box.position + Vector2(11 + (i % 4) * 80, 34 + (i / 4) * 67), Vector2(71, 44))
		draw_rect(at.grow(2), INK)
		var item: Dictionary = campaign.items[one.id]
		WGPaper.sign(self, one.id, Color(str(item.color)), at)
		draw_rect(Rect2(at.position + Vector2(-2, 46), Vector2(75, 12)), INK)
		draw_rect(Rect2(at.position + Vector2(0, 46), Vector2(71, 10)), _color(one.player) if one.player >= 0 else WGDeckHud.PAPER)
		_items.append({"box": at.grow_individual(3, 3, 3, 14), "item": one})
	for s in _items:
		if s.box.has_point(_mouse) and not _held:
			var item: Dictionary = campaign.items[s.item.id]
			WGPaper.card(self, {"name": item.name, "text": item.text, "rule": item.rule + " " + s.item.story, "color": item.color, "label": _name(s.item.player) if s.item.player >= 0 else "Stolen, in transit", "corner": "For a gang" if item.for == "gang" else "For the town"},
				Rect2(clampf(s.box.position.x - 250.0, 60.0, 900.0), 350, 234, 342), func(b: Rect2): WGPaper.sign(self, item.id, Color(str(item.color)), b))
			break


func _draw_hint() -> void:
	var text := "Click outside the chart to close it"
	match mode:
		"over": text = "Drag the boat to the next island"
		"final": text = "Drag the boat to begin a new campaign, or close the chart to look around"
		"sail": text = ""
		"landed": text = "Click to go ashore"
	if text == "":
		return
	var wide := WGStone.width(text, 20) + 32.0
	var box := Rect2((SHEET.x - wide) * 0.5, 713, wide, 28)
	WGStone.strip(self, box)
	_line(box.position + Vector2(0, 20), text, 20, AMBER, wide, HORIZONTAL_ALIGNMENT_CENTER)
