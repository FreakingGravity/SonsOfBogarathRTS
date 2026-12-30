@tool
class_name WGRankBoard
extends RefCounted
## The leaderboard beside the card book: every nation by its points on this island. It only says what the sea chart shows
## as well, so nobody needs a spy for it. WGTownHud owns the hand. This only draws and says what lies where. How points are
## counted stands in WGCampaign.score().

const WIDE := 210.0
const ROW := 23.0
## The arrows compare with the places this many seconds of the game ago.
const LOOK_BACK := 120.0

var campaign: WGCampaign
var player := 0
## Folded up, only the heading and the place of the player are left.
static var folded := false
## What was drawn where: { box, what }. what holds "nation" or "fold".
var spots: Array[Dictionary] = []
var box := Rect2()
## The nations, the first one first. See WGCampaign.ranking().
var rows: Array[Dictionary] = []
## Whether the player knows a nation. The others keep their place on the list, but without a name, a color or points.
var met := func(_who: int) -> bool: return true
# The places from a while ago until now, the oldest first: { clock, places }.
var _marks: Array[Dictionary] = []
var _wait := 0.0


func open(of: WGCampaign, who: int) -> void:
	campaign = of
	player = who
	rows.clear()
	_marks.clear()
	_wait = 0.0
	spots.clear()
	box = Rect2()


func find(at: Vector2) -> Dictionary:
	for s in spots:
		if s.box.has_point(at):
			return s.what
	return {"slab": true} if box.has_point(at) else {}


## Counts again, twice a second.
func pass_time(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or campaign == null:
		return
	_wait = 0.5
	refresh()


func refresh() -> void:
	rows = campaign.ranking()
	var now := campaign.clock
	if _marks.is_empty() or now - _marks[-1].clock >= 10.0:
		var places := {}
		for r in rows:
			places[r.player] = r.place
		_marks.append({"clock": now, "places": places})
	while _marks.size() > 1 and _marks[1].clock <= now - LOOK_BACK:
		_marks.pop_front()


## How many places a nation went up lately, or down if it is less than 0.
func climbed(row: Dictionary) -> int:
	return int(_marks[0].places.get(row.player, row.place)) - int(row.place) if _marks else 0


func row_of(who: int) -> Dictionary:
	for r in rows:
		if r.player == who:
			return r
	return {}


## The rows that fit. The player is always among them.
func _shown(most: int) -> Array[Dictionary]:
	var out := rows.slice(0, maxi(most, 1))
	var mine := row_of(player)
	if mine and not mine in out:
		out[-1] = mine
	return out


## Draws the slab with its upper right corner at a place. Nothing is drawn below low.
func paint(hud: WGTownHud, corner: Vector2, low: float, over: Dictionary) -> void:
	spots.clear()
	box = Rect2()
	if campaign == null or rows.is_empty():
		return
	var some: Array[Dictionary] = []
	if not folded:
		some = _shown(int((low - corner.y - 44.0) / ROW))
	box = Rect2(corner.x - WIDE, corner.y, WIDE, 36.0 if folded else 42.0 + some.size() * ROW)
	hud._sheet(box)
	var left := box.position.x + 12.0
	var wide := WIDE - 24.0
	var fold := Rect2(box.end.x - 34.0, box.position.y + 5.0, 26.0, 26.0)
	spots.append({"box": Rect2(box.position, Vector2(WIDE, 36.0)) if folded else fold, "what": {"fold": true}})
	WGStone.heading(hud, Vector2(left, box.position.y + 25.0), "Leaderboard", 21)
	WGStone.plate(hud, fold.grow(-3.0), over.has("fold"))
	hud.draw_rect(Rect2(fold.get_center() - Vector2(5, 1), Vector2(10, 2)), WGStone.TEXT)
	if folded:
		hud.draw_rect(Rect2(fold.get_center() - Vector2(1, 5), Vector2(2, 10)), WGStone.TEXT)
		var mine := row_of(player)
		if mine:
			hud._line(Vector2(left, box.position.y + 24.0), nth(mine.place), 19, WGStone.AMBER, wide - 28.0, HORIZONTAL_ALIGNMENT_RIGHT)
		return
	var colors: Array = hud.view.towns.colors
	var y := box.position.y + 36.0
	for r in some:
		var row := Rect2(box.position.x + 6.0, y, WIDE - 12.0, ROW)
		var lit: bool = over.get("nation", -1) == r.player
		var me: bool = r.player == player
		if me or lit:
			hud.draw_rect(row, Color(WGStone.AMBER, 0.22 if me and lit else 0.14))
		var known := knows(r.player)
		var color := WGStone.MUTED if r.beaten or not known else (WGStone.AMBER if me else WGStone.TEXT)
		var foot := y + 17.0
		hud._line(Vector2(left, foot), "-" if r.beaten else str(r.place), 18, color, 18.0, HORIZONTAL_ALIGNMENT_CENTER)
		hud.draw_rect(Rect2(left + 24.0, y + 5.0, 16, 13), WGStone.DARK)
		hud.draw_rect(Rect2(left + 26.0, y + 7.0, 12, 9), Color(colors[r.player % colors.size()], 0.45 if r.beaten else 1.0) if known else WGStone.SLAB)
		hud._line(Vector2(left + 47.0, foot), name_of(r.player), 18, color, 78.0)
		var up := 0 if r.beaten else climbed(r)
		if up != 0:
			var tip := Vector2(left + 134.0, y + ROW * 0.5)
			var way := -signf(up)
			hud.draw_colored_polygon(PackedVector2Array([tip + Vector2(0, 5) * way, tip + Vector2(5, -3 * way), tip + Vector2(-5, -3 * way)]), WGStone.GOOD if up > 0 else WGStone.BAD)
		hud._line(Vector2(left, foot), "beaten" if r.beaten else (str(r.points) if known else "?"), 18, color, wide, HORIZONTAL_ALIGNMENT_RIGHT)
		spots.append({"box": row, "what": {"nation": r.player}})
		y += ROW


func knows(who: int) -> bool:
	return who == player or met.call(who)


func name_of(who: int) -> String:
	return "You" if who == player else ("Nation %d" % (who + 1) if knows(who) else "Unknown")


static func nth(place: int) -> String:
	if place % 100 in [11, 12, 13]:
		return "%dth" % place
	return "%d%s" % [place, {1: "st", 2: "nd", 3: "rd"}.get(place % 10, "th")]


static func _many(much: int, one: String, more: String) -> String:
	return "%d %s" % [much, one if much == 1 else more]


## What to say about the part of the slab the hand is over: where the points of a nation come from.
func tell(over: Dictionary) -> String:
	if over.has("fold"):
		return "Show the leaderboard" if folded else "Hide the leaderboard"
	var r := row_of(over.get("nation", -1))
	if r.is_empty():
		return ""
	if not knows(r.player):
		return "You have not met this nation yet"
	var parts: PackedStringArray = [_many(r.nodes, "bogarite node", "bogarite nodes"), _many(r.goblins, "goblin", "goblins")]
	if r.embers > 0:
		parts.append(_many(r.embers, "stolen ember", "stolen embers"))
	if r.beat > 0:
		parts.append(_many(r.beat, "nation beaten", "nations beaten"))
	if r.wins > 0:
		parts.append(_many(r.wins, "island won", "islands won"))
	return "%s: %s. Click for the sea chart" % [name_of(r.player), ", ".join(parts)]
