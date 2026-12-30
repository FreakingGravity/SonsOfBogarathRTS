@tool
class_name WGNation
extends RefCounted
## What the player's nation looks and sounds like: its color, its flag and what its people say. Belongs to the
## player and not to a campaign, so it goes along into every game. Only looks and words, no rules.
##
## A flag is SIZE pixels: a pattern of the nation's color and a second one, with a sign on it in a third.

const SIZE := Vector2i(24, 16)
const PATTERNS: Array[Array] = [["plain", "Plain"], ["halves", "Two halves"], ["bars", "Bars"], ["stripes", "Stripes"],
	["cross", "Cross"], ["slash", "Slash"], ["corner", "Corner"], ["wedge", "Wedge"], ["border", "Border"], ["checks", "Checks"]]
## Signs as they are drawn on the flag. "#" is the color of the sign and "o" a hole in dark ink.
const SIGNS := {
	"none": ["Nothing", []],
	"goblin": ["Goblin", ["#..........#", "##.######.##", ".##########.", "..#oo##oo#..", "..########..", "...##oo##...", "...##oo##...", "....#oo#....", "....####...."]],
	"skull": ["Skull", ["..######..", ".########.", ".#oo##oo#.", ".#oo##oo#.", ".########.", "..##oo##..", "..######..", "..#o#o##..", "..#o#o##.."]],
	"mushroom": ["Mushroom", ["...#####...", "..##o####..", ".#####oo##.", "###o##oo###", "###########", "...o###o...", "....###....", "....###....", "...#####..."]],
	"orb": ["Bogarite", ["...####...", ".##....##.", ".#......#.", "#........#", "#.####...#", "##########", ".########.", ".########.", "...####..."]],
	"eye": ["Eye", ["....####....", "..########..", ".###oooo###.", "###oo##oo###", "###oo##oo###", ".###oooo###.", "..########..", "....####...."]],
	"bone": ["Bone", [".........##.", ".........###", "........####", ".......###..", "......###...", ".....###....", "..#####.....", "####........", ".###........", "..##........"]],
	"clubs": ["Two clubs", ["##.......##", "###.....###", "####...####", ".###...###.", "..###.###..", "....###....", "....###....", "...##.##...", "..##...##..", ".##.....##."]],
	"pot": ["Soup pot", ["...#..#...", "..#..#....", "...#..#...", "##########", ".########.", ".########.", ".########.", "..######..", "..#....#.."]],
	"hen": ["Hen", ["..##......", ".####.....", "##o##...##", ".####..###", "..########", "..########", "...######.", "....####..", "....#..#..", "...##.##.."]],
	"tower": ["Tower", ["#.##..##.#", "##########", ".########.", "..##oo##..", "..##oo##..", "..######..", "..######..", "..##oo##..", ".###oo###.", ".###oo###."]],
	"sun": ["Sun", [".....#.....", ".#...#...#.", "..#.###.#..", "...#####...", "..#######..", "###########", "..#######..", "...#####...", "..#.###.#..", ".#...#...#.", ".....#....."]]}
const INK := Color("#241a1c")
## Colors to pick from. The first twelve are those the nations have by themselves.
const DYES: Array[Color] = [Color("#e0483b"), Color("#3f7fe0"), Color("#f0c02f"), Color("#9a55d8"), Color("#f08a2f"), Color("#32c7c0"),
	Color("#e873b5"), Color("#ffffff"), Color("#8a5a2b"), Color("#9be04a"), Color("#2f3f8f"), Color("#7a7a7a"),
	Color("#8c1f2f"), Color("#2f7a3a"), Color("#f1e3c4"), Color("#4b2a5e"), Color("#b98a5a"), Color("#241a1c")]
## Closer than this, two nations cannot be told apart.
const ALIKE := 0.24
## When somebody says something: which table, which list, and in words.
const MOMENTS: Array[Array] = [
	["town", "lift", "Picked up"], ["town", "gather", "Sent to gather"], ["town", "build", "Sent to build"], ["town", "haul", "Sent to haul"],
	["town", "farm", "Sent to the mushrooms"], ["town", "trade", "Sent to trade"], ["town", "rest", "Told to rest"], ["town", "no", "Given an impossible order"],
	["town", "born", "New in town"], ["town", "built", "A building is finished"], ["town", "empty", "Nothing left to gather"], ["town", "hungry", "Hungry"],
	["battle", "go", "Battle: sent to a place"], ["battle", "hit", "Battle: sent to attack"], ["battle", "guard", "Battle: ordered to guard"],
	["battle", "back", "Battle: ordered to fall back"], ["battle", "free", "Battle: released from orders"], ["battle", "misheard", "Battle: misheard an order"],
	["battle", "deaf", "Battle: refuses an order"], ["battle", "flee", "Battle: flees"], ["battle", "rally", "Battle: rallies"],
	["battle", "pounce", "Battle: springs an ambush"], ["battle", "gasp", "Battle: out of breath"], ["battle", "stones", "Battle: out of stones"],
	["battle", "breach", "Battle: breaks through a wall"], ["battle", "broken", "Battle: your wall is broken"],
	["battle", "chief", "Battle: your chief is down"], ["battle", "win", "After a won battle"], ["battle", "lose", "After a lost battle"]]
## So that a line fits into a speech bubble, and a file by hand cannot be endless.
const LONGEST := 70
const MOST_LINES := 20

var color := DYES[0]
var pattern := "plain"
var second := Color("#f1e3c4")
var sign_id := "none"
var sign_color := Color("#241a1c")
## The pool of lines, an id from the voices of the tables. "" is what goblins say by themselves.
var voice := ""
## Lines of the player's own, by "town/lift" and so on. They take the place of the pool there.
var own := {}


static func is_moment(key: String) -> bool:
	return MOMENTS.any(func(m): return m[0] + "/" + m[1] == key)


# --- Colors and flag -----------------------------------------------------------------------

## The colors of all nations when player wears this one. Whoever would look the same takes another.
func colors(usual: Array[Color], player := 0) -> Array[Color]:
	var out := usual.duplicate()
	if player < 0 or player >= out.size():
		return out
	out[player] = color
	var spare: Array[Color] = [usual[player]]
	spare.append_array(DYES)
	for i in out.size():
		if i == player or not _alike(out[i], color):
			continue
		for c in spare:
			if not out.any(func(o): return _alike(o, c)):
				out[i] = c
				break
	return out


static func _alike(a: Color, b: Color) -> bool:
	return Vector3(a.r, a.g, a.b).distance_to(Vector3(b.r, b.g, b.b)) < ALIKE


## Whether there is anything on the flag but its color.
func has_flag() -> bool:
	return pattern != "plain" or sign_id != "none"


func image() -> Image:
	var out := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	for y in SIZE.y:
		for x in SIZE.x:
			out.set_pixel(x, y, second if _is_second(x, y) else color)
	var rows: Array = SIGNS[sign_id][1]
	if rows.is_empty():
		return out
	var corner := Vector2i((SIZE.x - rows[0].length()) / 2, (SIZE.y - rows.size()) / 2)
	for y in rows.size():
		for x in rows[y].length():
			var c: String = rows[y][x]
			if c != ".":
				# Holes in a dark sign are light, or nobody would see its eyes.
				out.set_pixelv(corner + Vector2i(x, y), sign_color if c == "#" else (INK if sign_color.get_luminance() > 0.2 else Color("#f1e3c4")))
	return out


func texture() -> ImageTexture:
	return ImageTexture.create_from_image(image())


func _is_second(x: int, y: int) -> bool:
	match pattern:
		"halves": return y >= 8
		"bars": return x >= 8 and x < 16
		"stripes": return (y / 4) % 2 == 1
		"cross": return (x >= 10 and x < 14) or (y >= 6 and y < 10)
		"slash": return absi(x * 2 - (SIZE.y - 1 - y) * 3) < 7
		"corner": return x < 12 and y < 8
		"wedge": return x < 11 - absi(y * 2 - 15) * 11 / 16
		"border": return x < 2 or y < 2 or x >= SIZE.x - 2 or y >= SIZE.y - 2
		"checks": return (x / 4 + y / 4) % 2 == 1
	return false


# --- Words ---------------------------------------------------------------------------------

## The pools to choose from: { id, name, text }. The first is the one goblins have by themselves.
static func voices(tables: WGTables) -> Array[Dictionary]:
	var out: Array[Dictionary] = [{"id": "", "name": "Goblins", "text": "Plain-spoken workers and fighters."}]
	out.append_array(tables.voices)
	return out


## What the pool has for a moment, without the player's own lines.
func pool(tables: WGTables, place: String, moment: String) -> Array:
	for v in tables.voices:
		if v.id == voice:
			var some: Array = v.get(place, {}).get(moment, [])
			if not some.is_empty():
				return some
	return (tables.town_lines if place == "town" else tables.battle_lines).get(moment, [])


## Everything said in a place ("town" or "battle"), by moment.
func lines(tables: WGTables, place: String) -> Dictionary:
	var out: Dictionary = (tables.town_lines if place == "town" else tables.battle_lines).duplicate()
	for m in MOMENTS:
		if m[0] == place:
			out[m[1]] = own.get(place + "/" + m[1], pool(tables, place, m[1]))
	return out


## Takes lines from a field of text, one on each row. An empty field, or the pool unchanged, goes back to the pool.
func write(tables: WGTables, place: String, moment: String, text: String) -> void:
	var some := tidy(text.split("\n"))
	if some.is_empty() or some == pool(tables, place, moment):
		own.erase(place + "/" + moment)
	else:
		own[place + "/" + moment] = some


static func tidy(some: Array) -> Array:
	var out := []
	for one in some:
		var line := str(one).strip_edges().left(LONGEST)
		if line != "" and out.size() < MOST_LINES:
			out.append(line)
	return out


# --- Keeping it ----------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"color": color.to_html(false), "pattern": pattern, "second": second.to_html(false), "sign": sign_id,
		"sign_color": sign_color.to_html(false), "voice": voice, "own": own.duplicate(true)}


## Whatever cannot be read stays as it is by default.
static func from_dict(d: Dictionary) -> WGNation:
	var n := WGNation.new()
	n.color = Color.from_string(str(d.get("color", "")), n.color)
	n.second = Color.from_string(str(d.get("second", "")), n.second)
	n.sign_color = Color.from_string(str(d.get("sign_color", "")), n.sign_color)
	for c: String in ["color", "second", "sign_color"]:
		n.set(c, Color(n.get(c), 1.0))
	if PATTERNS.any(func(p): return p[0] == d.get("pattern")):
		n.pattern = d.pattern
	if SIGNS.has(d.get("sign")):
		n.sign_id = d.sign
	n.voice = str(d.get("voice", ""))
	var some: Variant = d.get("own")
	if some is Dictionary:
		for key in some:
			if key is String and is_moment(key) and some[key] is Array:
				var good := tidy(some[key])
				if not good.is_empty():
					n.own[key] = good
	return n


static func load_file(path: String) -> WGNation:
	var json := JSON.new()
	if FileAccess.file_exists(path) and json.parse(FileAccess.get_file_as_string(path)) == OK and json.data is Dictionary:
		return from_dict(json.data)
	return WGNation.new()


func save(path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(to_dict(), "\t"))
	return OK
