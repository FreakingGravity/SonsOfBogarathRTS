@tool
class_name WGGoalBoard
extends RefCounted
## The slab at the left that says what a player could do next and how far every way to win is. WGTownHud owns the
## hand. This only draws and says what lies where.

const WIDE := 270.0
## How many goals are on show at once.
const MOST := 3
## Seconds a goal that was just reached stays on show.
const STAY := 5.0

var goals: WGGoals
var player := 0
## Folded up, only the heading is left.
static var folded := false
## What was drawn where: { box, what }. what holds "goal" or "way" (an id), or "fold".
var spots: Array[Dictionary] = []
var box := Rect2()
## The goals on show, the most pressing first.
var shown: Array[Dictionary] = []
## Goals that were just reached: { text, left }.
var ticks: Array[Dictionary] = []
var _wait := 0.0


func find(at: Vector2) -> Dictionary:
	for s in spots:
		if s.box.has_point(at):
			return s.what
	return {"slab": true} if box.has_point(at) else {}


## Looks at the nation again, twice a second.
func pass_time(delta: float) -> void:
	for t in ticks.duplicate():
		t.left -= delta
		if t.left <= 0.0:
			ticks.erase(t)
	_wait -= delta
	if _wait > 0.0 or goals == null:
		return
	_wait = 0.5
	refresh()


func refresh() -> void:
	var before := shown.map(func(g): return g.id)
	for g in goals.look(player):
		# Only what the player was asked to do.
		if g.id in before:
			ticks.append({"text": goals.words(g.name, player), "left": STAY})
	while ticks.size() > 2:
		ticks.pop_front()
	shown = [] as Array[Dictionary] if goals.towns.towns[player].auto else goals.open(player, MOST)


## The goal at the top, or {}.
func first() -> Dictionary:
	return shown[0] if shown else {}


## The words of the goal at the top, for when the slab is folded up.
func advice() -> String:
	return goals.words(first().text, player) if folded and shown and goals else ""


## Draws the slab with its upper edge at y. waits is true while the hearth is still in the hand.
func paint(hud: WGTownHud, y: float, over: Dictionary, waits: bool) -> void:
	spots.clear()
	box = Rect2()
	if goals == null or (goals.goals.is_empty() and goals.ways.is_empty()):
		return
	var some := [] if waits or folded else shown
	var ends := goals.campaign != null and not folded
	var ways: Array = goals.ways.filter(func(w): return not goals.parts(w, player).is_empty()) if ends else []
	# A low window leaves out what was reached, then the lesser goals, then the ways to win.
	var room := hud.size.y - 160.0 - y
	var text := goals.words(some[0].text, player) if some else ""
	var text_high := WGStone.lines_high(text, 17, WIDE - 24.0) if some else 0.0
	var done: Array[Dictionary] = ticks
	if _high(some.size(), text_high, ways.size(), done.size()) > room:
		done = []
	while some.size() > 1 and _high(some.size(), text_high, ways.size(), done.size()) > room:
		some = some.slice(0, -1)
	if some and _high(some.size(), text_high, ways.size(), done.size()) > room:
		ways = []
	box = Rect2(14, y, WIDE, _high(some.size(), text_high, ways.size(), done.size()))
	hud._sheet(box)
	var left := box.position.x + 12.0
	var wide := WIDE - 24.0
	var line := y + 25.0
	var fold := Rect2(box.end.x - 34.0, y + 5.0, 26.0, 26.0)
	spots.append({"box": Rect2(box.position, Vector2(WIDE, 34.0)) if folded else fold, "what": {"fold": true}})
	WGStone.heading(hud, Vector2(left, line), "Goals" if folded or not some else "What to do next", 21)
	WGStone.plate(hud, fold.grow(-3.0), over.has("fold"))
	hud.draw_rect(Rect2(fold.get_center() - Vector2(5, 1), Vector2(10, 2)), WGStone.TEXT)
	if folded:
		hud.draw_rect(Rect2(fold.get_center() - Vector2(1, 5), Vector2(2, 10)), WGStone.TEXT)
		return
	line = y + 36.0
	for t in done:
		var pale := Color(WGStone.GOOD, clampf(t.left, 0.0, 1.0))
		_tick(hud, Vector2(left + 7.0, line + 9.0), pale)
		hud._line(Vector2(left + 22.0, line + 15.0), t.text, 18, pale, wide - 22.0)
		line += 22.0
	for i in some.size():
		var g: Dictionary = some[i]
		var lit: bool = over.get("goal", "") == g.id
		var tall := 27.0 + text_high if i == 0 else 23.0
		var row := Rect2(box.position.x + 6.0, line, WIDE - 12.0, tall)
		if lit:
			hud.draw_rect(row, Color(WGStone.AMBER, 0.14))
		var much := goals.count(g, player)
		var of := "" if much.of <= 1.0 else WGGoals.amount(much.now, much.of, much.time)
		var taken := WGStone.width(of, 17) + 8.0 if of != "" else 0.0
		hud._line(Vector2(left, line + 17.0), goals.words(g.name, player), 19 if i == 0 else 18, WGStone.AMBER if i == 0 or lit else WGStone.TEXT, wide - taken)
		if of != "":
			hud._line(Vector2(left, line + 17.0), of, 17, WGStone.MUTED, wide, HORIZONTAL_ALIGNMENT_RIGHT)
		if i == 0:
			WGStone.lines(hud, Vector2(left, line + 22.0), text, 17, wide)
		spots.append({"box": row, "what": {"goal": g.id}})
		line += tall + (3.0 if i == 0 else 2.0)
	if not ways:
		return
	hud.draw_rect(Rect2(left, line + 4.0, wide, 1), WGStone.RIM)
	WGStone.heading(hud, Vector2(left, line + 26.0), "Ways to win the island", 19)
	line += 34.0
	var best: String = goals.best_way(player).get("id", "")
	for w in ways:
		var row := Rect2(box.position.x + 6.0, line - 1.0, WIDE - 12.0, 34.0)
		var lit: bool = over.get("way", "") == w.id
		if lit:
			hud.draw_rect(row, Color(WGStone.AMBER, 0.14))
		hud._line(Vector2(left, line + 14.0), w.name, 18, WGStone.AMBER if lit or (w.id == best and goals.far(w, player) > 0.0) else WGStone.TEXT)
		hud._line(Vector2(left, line + 14.0), goals.standing(w, player), 17, WGStone.MUTED, wide, HORIZONTAL_ALIGNMENT_RIGHT)
		_bar(hud, w, Rect2(left, line + 20.0, wide, 8.0))
		spots.append({"box": row, "what": {"way": w.id}})
		line += 36.0
	if goals.campaign.reset:
		var by: int = goals.campaign.reset.player
		hud._line(Vector2(left, line + 14.0), "The great reset in %d seconds" % ceili(goals.campaign.reset.left), 17, WGStone.GOOD if by == player else WGStone.BAD, wide)
		return
	if not goals.campaign.ends():
		hud._line(Vector2(left, line + 14.0), "Sandbox: take all the time you want", 17, WGStone.MUTED, wide)
		return
	var minutes := ceili(goals.campaign.time_left() / 60.0)
	var who := goals.campaign._leader()
	hud._line(Vector2(left, line + 14.0), "World ends in %d min" % minutes, 17, WGStone.BAD if minutes <= 8 else WGStone.TEXT)
	hud._line(Vector2(left, line + 14.0), "You lead" if who == player else ("No clear lead" if who < 0 else "Nation %d leads" % (who + 1)), 17, WGStone.GOOD if who == player else (WGStone.MUTED if who < 0 else WGStone.BAD), wide, HORIZONTAL_ALIGNMENT_RIGHT)


## How high the slab is with so many goals and ways on it.
func _high(many: int, text_high: float, ways: int, done: int) -> float:
	if folded:
		return 36.0
	return 36.0 + done * 22.0 + (30.0 + text_high if many > 0 else 0.0) + maxf(many - 1.0, 0.0) * 25.0 + (58.0 + ways * 36.0 if ways > 0 else 0.0)


## How far the nation is, with a mark in the color of the best of the others.
func _bar(hud: WGTownHud, w: Dictionary, at: Rect2) -> void:
	var colors: Array = hud.view.towns.colors
	WGStone.hole(hud, at)
	var some := goals.parts(w, player)
	var much := goals.far(w, player)
	hud.draw_rect(Rect2(at.position + Vector2(1, 1), Vector2((at.size.x - 2.0) * much, at.size.y - 2.0)), WGStone.GOOD if much < 0.6 else WGStone.AMBER)
	for i in range(1, some.size()):
		hud.draw_rect(Rect2(at.position.x + at.size.x * i / some.size(), at.position.y, 1, at.size.y), WGStone.RIM)
	var other := goals.rival(w, player)
	if other.player >= 0:
		var x: float = at.position.x + (at.size.x - 2.0) * other.far
		hud.draw_rect(Rect2(x - 4.0, at.position.y - 4.0, 8.0, at.size.y + 8.0), WGStone.DARK)
		hud.draw_rect(Rect2(x - 2.0, at.position.y - 2.0, 4.0, at.size.y + 4.0), colors[other.player % colors.size()])


static func _tick(canvas: CanvasItem, middle: Vector2, color: Color) -> void:
	canvas.draw_polyline(PackedVector2Array([middle + Vector2(-6, 0), middle + Vector2(-2, 5), middle + Vector2(7, -6)]), color, 3.0)


## What to say about the part of the slab the hand is over.
func tell(over: Dictionary) -> String:
	if over.has("fold"):
		return "Show your goals" if folded else "Hide your goals"
	for g in shown:
		if g.id == over.get("goal", "") and g.id != first().id:
			return goals.words(g.text, player)
	for w in goals.ways:
		if w.id == over.get("way", ""):
			var other := goals.rival(w, player)
			return goals.words(w.text, player) + (" Nation %d is at %d%%." % [other.player + 1, roundi(other.far * 100.0)] if other.player >= 0 else "")
	return ""
