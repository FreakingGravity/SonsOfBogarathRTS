class_name WGHandbook
extends Control
## The handbook: how to play, chapter by chapter, on a slab of stone. Fills its parent.
##
## The words are in handbook/handbook.json. A text block is a line of words, where "## " begins a heading, "- " a
## point, "1. " a step and "> " a tip, and ** stands around strong words. {town.eat} becomes that number from the
## roll tables, so the book is right after they change. Behind a | the number is turned into something else:
## |min minutes, |pct percent, |more and |less how far a factor is above or below 1. The other blocks are "picture"
## (with numbered "marks"), "table" (what, words), "list" and "cards", which show what is in the tables, and "album",
## the creatures the player has made.

## The player has read enough.
signal closed

const FOLDER := "res://addons/world_generator/handbook/"
const FILE := FOLDER + "handbook.json"
## The sheets of small pictures: size of one, and what is on it in this order.
const SHEETS := {
	"units": [Vector2(116, 72), ["clubs", "slings", "shields", "sneaks", "ragers", "drums", "mob", "sledges", "chief", "spy", "riders", "siege", "airship", "burrower", "longboat", "submarine"]],
	"models": [Vector2(56, 56), ["hut", "camp", "garden", "bench", "totem", "yard", "rock", "food", "wood", "stone", "hearth", "guild", "market"]],
	# More of the same. Pictures that are missing in "models" are looked for here.
	"defenses": [Vector2(56, 56), ["mason", "turret", "net_cage", "trench", "mine"]],
	"land": [Vector2(56, 56), ["new_hearth", "flint_pit", "hunting_lodge", "bone_dig", "watch_fire", "thorn_fence", "war_camp", "ancestor_mound", "flint", "hides", "bone"]],
	"bogarite": [Vector2(56, 56), ["pool", "refinery", "tower", "assembly", "storage", "shrine", "shipyard"]]}
const LETTERS := 16
const WIDEST := Vector2(1240, 1000)
const SENSES := {"eyes": "True sight", "nose": "Scents spies", "web": "Feels spies in its webs", "steps": "Hears spies on its floors"}
const HOW := {"nodes": "Bogarite nodes", "domination": "Domination", "doom": "World's end"}

var chapter := ""
var chapters: Array = []

static var _pictures := {}

var _tables: WGTables
var _album: WGAlbum
## The pictures of bases and pieces, made when their page is opened.
var _makes: WGMakeArt
var _words := {}
var _slab: PanelContainer
var _names: ScrollContainer
var _page: ScrollContainer
var _text: VBoxContainer
var _plates := {}
## How large the paper cards are. Smaller on small screens.
var _card := 1.42


func _init(tables: WGTables = null, open_at := "", album: WGAlbum = null) -> void:
	_album = album
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_tables = tables if tables else WGTables.load_default()
	_words = _all_words()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	chapters = data.chapters if data is Dictionary else []
	_build()
	resized.connect(_lay_out)
	if not chapters.is_empty():
		turn_to(open_at if _plates.has(open_at) else str(chapters[0].id))


func _ready() -> void:
	_lay_out()
	if _plates.has(chapter):
		_plates[chapter].grab_focus(true)
		_names.ensure_control_visible.call_deferred(_plates[chapter])


## The arrows and the page keys work wherever the focus is.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and is_visible_in_tree()):
		return
	var step := size.y * 0.6
	match event.keycode:
		KEY_LEFT: _turn(-1)
		KEY_RIGHT: _turn(1)
		KEY_UP: _page.scroll_vertical -= 60
		KEY_DOWN: _page.scroll_vertical += 60
		KEY_PAGEUP: _page.scroll_vertical -= int(step)
		KEY_PAGEDOWN, KEY_SPACE: _page.scroll_vertical += int(step)
		KEY_HOME: _page.scroll_vertical = 0
		KEY_END: _page.scroll_vertical = int(_page.get_v_scroll_bar().max_value)
		_: return
	get_viewport().set_input_as_handled()


# --- The book ------------------------------------------------------------------------------

func _build() -> void:
	_slab = PanelContainer.new()
	_slab.add_theme_stylebox_override("panel", WGStone._box("panel", 1.0, Vector2(26, 20)))
	add_child(_slab)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_slab.add_child(row)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	row.add_child(left)
	left.add_child(WGStone.title("Handbook", 38))
	_names = ScrollContainer.new()
	_names.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_names.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(_names)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = SIZE_EXPAND_FILL
	names.add_theme_constant_override("separation", 4)
	var beside := MarginContainer.new()
	beside.size_flags_horizontal = SIZE_EXPAND_FILL
	beside.add_theme_constant_override("margin_right", 6)
	beside.add_child(names)
	_names.add_child(beside)
	var group := ""
	for c: Dictionary in chapters:
		if c.group != group:
			group = c.group
			var head := _label(group, 13, WGStone.MUTED)
			head.custom_minimum_size.y = 26
			head.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			names.add_child(head)
		var b := Button.new()
		b.text = c.title
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.custom_minimum_size.y = 32
		b.add_theme_font_size_override("font_size", 15)
		b.pressed.connect(turn_to.bind(str(c.id)))
		names.add_child(b)
		_plates[c.id] = b
	var out := Button.new()
	out.text = "Close"
	out.custom_minimum_size.y = 40
	out.add_theme_font_size_override("font_size", 17)
	out.pressed.connect(closed.emit)
	left.add_child(out)
	_page = ScrollContainer.new()
	_page.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page.size_flags_horizontal = SIZE_EXPAND_FILL
	var hole := WGStone._flat(Color(WGStone.DARK, 0.62), Color(WGStone.RIM, 0.55), 1, Vector2(22, 14))
	hole.content_margin_right = 10
	_page.add_theme_stylebox_override("panel", hole)
	row.add_child(_page)
	var room := MarginContainer.new()
	room.size_flags_horizontal = SIZE_EXPAND_FILL
	room.add_theme_constant_override("margin_right", 14)
	_page.add_child(room)
	_text = VBoxContainer.new()
	_text.add_theme_constant_override("separation", 9)
	room.add_child(_text)


func _lay_out() -> void:
	var room := (size - Vector2(24, 24)).min(WIDEST).max(Vector2(320, 240))
	_names.custom_minimum_size.x = clampf(room.x * 0.235, 150.0, 236.0)
	_slab.size = room
	_slab.position = ((size - room) * 0.5).floor()
	var card := 1.42 if room.x > 900.0 else 1.0
	if card != _card:
		_card = card
		if chapter != "":
			var was := _page.scroll_vertical
			turn_to(chapter)
			_page.set_deferred("scroll_vertical", was)


func _find(id: String) -> int:
	for i in chapters.size():
		if chapters[i].id == id:
			return i
	return -1


func _turn(by: int) -> void:
	var i := _find(chapter) + by
	if i >= 0 and i < chapters.size():
		turn_to(chapters[i].id)
		_plates[chapter].grab_focus(true)


## Opens the book at a chapter.
func turn_to(id: String) -> void:
	var i := _find(id)
	if i < 0:
		return
	chapter = id
	for key: String in _plates:
		_plates[key].set_pressed_no_signal(key == id)
	for old in _text.get_children():
		_text.remove_child(old)
		old.queue_free()
	_page.scroll_vertical = 0
	var title := _label(chapters[i].title, 34, WGStone.AMBER)
	title.add_theme_font_override("font", WGStone.title_font())
	_text.add_child(title)
	for block: Variant in chapters[i].text:
		_add(block)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	_text.add_child(foot)
	for by: int in [-1, 1]:
		var there := i + by
		var b := Button.new()
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 38
		b.disabled = there < 0 or there >= chapters.size()
		b.self_modulate.a = 0.0 if b.disabled else 1.0
		b.text = "" if b.disabled else ("Back: %s" if by < 0 else "Next: %s") % chapters[there].title
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.pressed.connect(_turn.bind(by), CONNECT_DEFERRED)
		foot.add_child(b)


# --- Words ---------------------------------------------------------------------------------

## Everything that can stand in { }, by the first part of its name.
func _all_words() -> Dictionary:
	var t := _tables
	var out := {"town": t.town, "city": t.city, "army": t.army, "commander": t.commander, "spy": t.spy, "campaign": t.campaign, "battle": t.battle, "bogarite": t.bogarite, "dragon": t.dragon, "makes": t.makes, "trade": t.trade, "defense": t.defense,
		"shell": {"save_every": WGGameShell.SAVE_EVERY}}
	for pair: Array in [["buildings", t.town_buildings], ["gangs", t.gangs], ["ideas", t.ideas], ["talk", t.battle.get("talk", [])]]:
		out[pair[0]] = {}
		for one: Dictionary in pair[1]:
			out[pair[0]][one.id] = one
	var some: Array = t.campaign.get("omens", []).map(func(share): return str(roundi(share * t.campaign.doom_seconds / 60.0)))
	out.calc = {"omens": some[0] if some.size() == 1 else ", ".join(some.slice(0, -1)) + " and " + some[-1] if some else "no"}
	return out


static func number(value: float) -> String:
	return str(snappedf(value, 0.1)).trim_suffix(".0")


## Puts the numbers of the tables into a text. What it can't find stays as it is.
func fill(text: String) -> String:
	var from := text.find("{")
	while from >= 0:
		var to := text.find("}", from)
		if to < 0:
			break
		var parts := text.substr(from + 1, to - from - 1).split("|")
		var value: Variant = _words
		for key in parts[0].split("."):
			value = value.get(key) if value is Dictionary else null
		if value != null:
			var said := str(value)
			if value is float or value is int:
				match parts[1] if parts.size() > 1 else "":
					"min": value = value / 60.0
					"pct": value = roundf(value * 100.0)
					"more": value = roundf((value - 1.0) * 100.0)
					"less": value = roundf((1.0 - value) * 100.0)
				said = number(value) + ("%" if parts.size() > 1 and parts[1] != "min" else "")
			text = text.substr(0, from) + said + text.substr(to + 1)
			to = from + said.length() - 1
		from = text.find("{", to + 1)
	return text


func _label(text: String, letters: int, color := WGStone.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", letters)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(WGStone.DARK, 0.8))
	return l


## Words that break into lines, with strong ones between **.
func _prose(text: String, color := WGStone.TEXT, letters := LETTERS) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.mouse_filter = MOUSE_FILTER_IGNORE
	l.focus_mode = FOCUS_NONE
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.add_theme_font_override("normal_font", WGStone.font())
	l.add_theme_font_size_override("normal_font_size", letters)
	l.add_theme_color_override("default_color", color)
	l.add_theme_constant_override("line_separation", 3)
	var parts := fill(text).split("**")
	var out := ""
	for i in parts.size():
		out += "[color=#f0c060]%s[/color]" % parts[i] if i % 2 else parts[i]
	l.text = out
	return l


func _add(block: Variant, to: Control = _text) -> void:
	if block is String:
		_add_words(block, to)
	elif block.has("picture"):
		_add_picture(block)
	elif block.has("table"):
		for one: Array in block.table:
			_add_row(_plate(one[0]), [_prose(one[1])])
	elif block.has("list"):
		_add_list(block.list, block.get("notes", {}))
	elif block.has("cards"):
		_add_cards(block.cards)
	elif block.has("album"):
		_add_album()


func _add_words(text: String, to: Control) -> void:
	if text.begins_with("## "):
		var gap := Control.new()
		gap.custom_minimum_size.y = 6
		to.add_child(gap)
		var l := _label(fill(text.substr(3)), 23, WGStone.AMBER)
		l.add_theme_font_override("font", WGStone.title_font())
		to.add_child(l)
	elif text.begins_with("> "):
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", WGStone._flat(Color("#39422c"), WGStone.RIM, 2, Vector2(14, 9)))
		box.add_child(_prose(text.substr(2)))
		to.add_child(box)
	elif text.begins_with("- ") or text.get_slice(". ", 0).is_valid_int():
		var step := not text.begins_with("- ")
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var sign := Control.new()
		sign.custom_minimum_size = Vector2(26, 24)
		sign.draw.connect(func():
			if step:
				_disc(sign, Vector2(13, 12), text.get_slice(". ", 0))
			else:
				sign.draw_circle(Vector2(15, 13), 3.5, WGStone.AMBER))
		row.add_child(sign)
		row.add_child(_prose(text.substr(text.find(" ") + 1)))
		to.add_child(row)
	else:
		to.add_child(_prose(text))


static func _disc(on: CanvasItem, at: Vector2, text: String) -> void:
	on.draw_circle(at, 13.0, WGStone.DARK)
	on.draw_circle(at, 11.5, WGStone.AMBER)
	on.draw_string(WGStone.font(), at + Vector2(-13, 5.5), text, HORIZONTAL_ALIGNMENT_CENTER, 26.0, 15, WGStone.DARK)


## What a row of a table is about, on a small plate.
func _plate(text: String) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", WGStone._box("plate", 0.92, Vector2(12, 6)))
	box.size_flags_vertical = SIZE_SHRINK_BEGIN
	box.custom_minimum_size.x = 186
	var l := _label(text.replace("[lb]", "[").replace("[rb]", "]"), 15)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	return box


## Something at the left and words beside it.
func _add_row(first: Control, words: Array) -> VBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.add_child(first)
	var side := VBoxContainer.new()
	side.size_flags_horizontal = SIZE_EXPAND_FILL
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_theme_constant_override("separation", 4)
	row.add_child(side)
	for w: Control in words:
		side.add_child(w)
	_text.add_child(row)
	return side


func _name(text: String, side := "") -> Control:
	var row := HBoxContainer.new()
	var l := _label(text, 19)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(l)
	if side != "":
		row.add_child(_label(side, 14, WGStone.MUTED))
	return row


# --- Pictures ------------------------------------------------------------------------------

## A picture of the handbook. In the editor the raw file always works, even before Godot has imported it.
static func picture(file: String) -> Texture2D:
	if not _pictures.has(file):
		var path := FOLDER + file
		if OS.has_feature("editor"):
			var image := Image.new()
			var bytes := FileAccess.get_file_as_bytes(path)
			var err := image.load_webp_from_buffer(bytes) if file.ends_with("webp") else image.load_png_from_buffer(bytes)
			_pictures[file] = ImageTexture.create_from_image(image) if err == OK else null
		else:
			_pictures[file] = load(path)
	return _pictures[file]


## Draws a small picture from one of the sheets into a box. False if it isn't there.
static func small(on: CanvasItem, sheet: String, id: String, box: Rect2) -> bool:
	var i: int = SHEETS[sheet][1].find(id)
	var from := picture(sheet + ".png")
	if i < 0 or from == null:
		return false
	var cell: Vector2 = SHEETS[sheet][0]
	on.draw_texture_rect_region(from, box, Rect2(Vector2(cell.x * i, 0), cell))
	return true


## Draws a building or a heap of a good, from whichever sheet has it.
static func model(on: CanvasItem, id: String, box: Rect2) -> bool:
	for sheet: String in SHEETS:
		if SHEETS[sheet][0] == Vector2(56, 56) and id in SHEETS[sheet][1]:
			return small(on, sheet, id, box)
	return false


func _canvas(wide: Vector2, paint: Callable) -> Control:
	var c := Control.new()
	c.custom_minimum_size = wide
	c.size_flags_vertical = SIZE_SHRINK_BEGIN
	c.texture_filter = TEXTURE_FILTER_NEAREST
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.draw.connect(paint.bind(c))
	return c


func _add_picture(block: Dictionary) -> void:
	var from := picture(block.picture + ".webp")
	if from == null:
		return
	var frame := AspectRatioContainer.new()
	frame.ratio = from.get_size().aspect()
	frame.alignment_horizontal = AspectRatioContainer.ALIGNMENT_CENTER
	# As wide as the page, but never larger than it was taken.
	frame.resized.connect(func(): frame.custom_minimum_size.y = minf(frame.size.x, from.get_size().x) / frame.ratio)
	var c := _canvas(Vector2.ZERO, func(on: Control):
		var box := Rect2(Vector2.ZERO, on.size)
		on.draw_rect(box, WGStone.DARK)
		on.draw_texture_rect(from, box.grow(-3), false)
		on.draw_rect(box.grow(-1.5), WGStone.RIM, false, 2.0)
		var marks: Array = block.get("marks", [])
		for i in marks.size():
			_disc(on, (Vector2(marks[i][0], marks[i][1]) * on.size).clamp(Vector2(16, 16), on.size - Vector2(16, 16)), str(i + 1)))
	c.size_flags_vertical = SIZE_FILL
	c.texture_filter = TEXTURE_FILTER_LINEAR
	frame.add_child(c)
	_text.add_child(frame)


# --- What is in the tables -----------------------------------------------------------------

## A price as words and small heaps, like on the shelf.
func _price(cost: Dictionary, after := "") -> Control:
	var goods: Array = Array(WGTowns.ALL).filter(func(g): return cost.get(g, 0) > 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	for good: String in goods:
		row.add_child(_canvas(Vector2(24, 24), func(on: Control): model(on, good, Rect2(-1, -1, 26, 26))))
		row.add_child(_label(number(cost[good]) + "  ", 15))
	if after != "":
		var l := _label(after, 14, WGStone.MUTED)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(l)
	return row


func _add_list(id: String, notes: Dictionary) -> void:
	var t := _tables
	match id:
		"buildings":
			for b in t.town_buildings:
				var facts: PackedStringArray = []
				if b.has("seconds"):
					facts.append("%s seconds to build" % number(b.seconds))
				if b.has("beds"):
					facts.append("%s beds" % number(b.beds))
				if b.has("gather"):
					facts.append("gathering %d%% faster" % roundi((b.gather - 1.0) * 100.0))
				facts.append("land for %s m around it" % number(b.get("border", 0)))
				if b.has("most"):
					facts.append("one per nation" if b.most == 1 else "%s at most" % number(b.most))
				var face := _canvas(Vector2(84, 84), func(on: Control):
					WGStone.plate(on, Rect2(2, 2, 80, 80))
					model(on, b.id, Rect2(4, 4, 76, 76)))
				var rule := str(b.get("rule", "The heart of your town. You begin with it, and all goods are brought here."))
				_add_row(face, [_name(b.name), _prose(rule), _price(b.get("cost", {}), ", ".join(facts))])
		"mounts":
			for b in WGMakes._mounts(t):
				_add_row(_canvas(Vector2(124, 78), func(on: Control):
					on.draw_rect(Rect2(0, 0, 124, 78), WGStone.DARK)
					WGPaper.sign(on, "body_" + str(b.animal), Color(b.color), Rect2(3, 3, 118, 72))), [_name(b.name), _prose(str(b.rule).get_slice(":", 1).get_slice(".", 0).strip_edges() + ".")])
		"home", "tool", "weapon", "ride", "siege":
			if _makes == null:
				_makes = WGMakeArt.new()
				add_child(_makes)
				_makes.paint_book(t)
			for b in t.make_bases + t.make_parts:
				if b.for != id:
					continue
				var from: Array = b.get("from", []).map(func(c): return "\"%s\"" % _title_of(t.cards, c))
				_add_row(_canvas(Vector2(124, 78), func(on: Control):
					on.draw_rect(Rect2(0, 0, 124, 78), WGStone.DARK)
					_makes.draw(on, b.id, Rect2(3, 3, 118, 72))), [_name(b.name), _prose(b.rule), _price(b.cost, "a base" if b.has("slots") else b.slot if from.is_empty() else "%s, %s %s" % [b.slot, "for sale after" if b.for in WGMakes.MACHINES else "comes with", " or ".join(from)])])
		"ranks":
			for r: Dictionary in t.town.get("ranks", []):
				_add_row(_plate(r.name), [_prose("From the start" if r.folk == 0 else "Requires %s goblins" % number(r.folk))])
		"habits":
			for h in t.habits:
				var from: Array = h.get("bodies", []).map(func(b): return _title_of(t.bodies + t.animals, b)) + h.get("cards", []).map(func(c): return "\"%s\"" % _title_of(t.creature_cards, c))
				_add_row(_plate(h.name), [_prose(h.text), _prose(str(h.get("grows", ""))), _prose("Comes from: %s.%s" % [", ".join(from), " **%s.**" % SENSES[h.sense] if SENSES.has(h.get("sense", "")) else ""], WGStone.MUTED, 14)])
		"units", "others":
			for g in t.gangs:
				if g.get("taught", true) == (id == "units"):
					_add_unit(g, fill(str(notes.get(g.id, ""))))
		"ideas":
			for i in t.ideas:
				var words := [_name(i.name, "%s seconds" % number(i.seconds)), _prose(i.rule), _price(i.cost, "uses up %s bogarite" % number(i.charge) if i.get("charge", 0) > 0 else "")]
				var first: Array = i.needs if i.get("needs") is Array else ([i.needs] if i.get("needs", "") != "" else [])
				if not first.is_empty():
					words.append(_prose("Requires %s." % " and ".join(first.map(func(n): return "**%s**" % _title_of(t.ideas, n))), WGStone.MUTED, 14))
				_add_row(_canvas(Vector2(124, 78), func(on: Control):
					on.draw_rect(Rect2(0, 0, 124, 78), WGStone.DARK)
					WGPaper.sign(on, i.id, Color("#8a5fb0"), Rect2(3, 3, 118, 72))), words)
		"battle_types":
			for key: String in t.battle.types:
				var kind: Dictionary = t.battle.types[key]
				_add_row(_plate(kind.name), [_prose("**%s** Time limit %d:%02d." % [kind.goal, int(kind.seconds) / 60, int(kind.seconds) % 60]), _prose(str(notes.get(key, "")))])
		"talk":
			for k: Dictionary in t.battle.talk:
				var facts := "Orders reach every gang instantly." if k.reach > 5000 else "Orders reach %s m from the chief. Gangs respond after %s seconds and follow an order for about %s." % [number(k.reach), number(k.wait), number(k.keep)]
				if k.misheard > 0.0:
					facts += " About one order in %d is misheard, and the gang goes to the wrong place." % roundi(1.0 / k.misheard)
				_add_row(_plate(k.name), [_prose(k.text), _prose(facts, WGStone.MUTED, 14)])
		"towers":
			for k: Dictionary in t.bogarite.towers:
				_add_row(_plate(k.name), [_prose("Gathers %s power a minute.%s" % [number(k.gather), " Its crystal grows back %s times as fast." % number(k.regrow) if k.regrow > 1.0 else ""])])
		"giants":
			for g in t.giants:
				_add_row(_plate(g.name), [_prose(g.text)])


static func _title_of(list: Array, id: String) -> String:
	for one: Dictionary in list:
		if one.id == id:
			return one.name
	return id


func _add_unit(g: Dictionary, note: String) -> void:
	var face := WGWarBook.face(g)
	var s := _card
	var facts := "%s health each, %s m a second" % [number(g.health), number(g.pace)]
	if g.has("range"):
		facts += ", throws %s m" % number(g.range)
	if g.steady >= 50.0:
		facts += ", never flees"
	var words: Array = []
	if g.get("taught", true):
		# On a small screen there is no room for it beside the name.
		var time := "%s seconds to train" % number(g.seconds)
		words = [_name(g.name, time), _price(g.cost, facts)] if _card > 1.0 else [_name(g.name), _price(g.cost), _prose(time + ", " + facts, WGStone.MUTED, 14)]
	else:
		words = [_name(g.name), _prose(facts, WGStone.MUTED, 14)]
	if note != "":
		words.append(_prose(note))
	_add_row(_canvas(WGPaper.CARD * s, func(on: Control): WGPaper.card(on, face, Rect2(Vector2.ZERO, WGPaper.CARD * s), func(box: Rect2): _unit_picture(on, g, box))), words)


func _unit_picture(on: CanvasItem, g: Dictionary, box: Rect2) -> void:
	if g.has("animal"):
		WGPaper.sign(on, "body_" + str(g.animal.land), Color(WGWarBook.COLORS.get(g.act, "#8f978a")), box)
	elif not small(on, "units", g.id, box):
		WGPaper.sign(on, g.id, Color(WGWarBook.COLORS.get(g.act, "#8f978a")), box)


## Every card of one kind, as { face, picture }.
func _faces(id: String) -> Array:
	var t := _tables
	match id:
		"battle_cards":
			return t.battle_cards.map(func(c): return [{"label": {"own": "Your gangs", "foe": "Enemy gangs", "all": "All gangs"}[c.on],
				"corner": "Terrain card" if c.has("place") else ("Special battle" if c.has("types") else "")}.merged(c), c.id])
		"items":
			return t.items.map(func(i): return [{"label": "Relic", "corner": "For a gang" if i.for == "gang" else "For the town"}.merged(i), i.id])
		"ages":
			var out := []
			var number := 0
			for a: Dictionary in t.ages:
				number += int(not a.get("reset", false))
				out.append([{"label": "Great reset" if a.get("reset", false) else "Age %d" % number, "corner": ""}.merged(a), "age_" + str(a.id)])
			return out
		"endings":
			return t.endings.filter(func(e): return HOW.has(e.how)).map(func(e): return [{"name": e.name, "text": e.text, "rule": e.after, "color": e.color, "label": e.mark, "corner": HOW[e.how]}, e.picture])
		"bodies":
			return t.bodies.map(func(b): return [{"rule": "Moves on %s." % " and ".join(b.get("moves", ["land"]).map(func(m): return {"sea": "water", "deep": "cave floors"}.get(m, m))).replace(" and air", " and in the air"),
				"label": "Spawns: %s" % WGCreatures.SPAWNS[b.get("spawn", "land")], "corner": "Draws %s, plays %s" % [number(b.draw), number(b.play)], "color": "#8f978a"}.merged(b), "body_" + str(b.id)])
		"creature_cards":
			return t.creature_cards.map(func(c): return [{"label": WGCreatures.SLOT_NAMES[c.slot], "corner": ""}.merged(c), c.id])
		"world_cards":
			return t.cards.map(func(c): return [{"label": WGDeckHud.KINDS.get(c.kind, ""), "corner": "Stays" if c.get("lasts", 0) == 0 else "%s draws" % number(c.lasts)}.merged(c), c.id])
	return []


## Every creature the player has made, the newest first.
func _add_album() -> void:
	if _album == null or _album.pages.is_empty():
		_add_words("> No creatures yet. Start a new game and confirm one to add it here.", _text)
		return
	var sheet := PanelContainer.new()
	sheet.add_theme_stylebox_override("panel", WGStone._flat(Color("#a88f63"), Color("#5d4a2f"), 3, Vector2(18, 18)))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 18)
	flow.add_theme_constant_override("v_separation", 20)
	sheet.add_child(flow)
	_text.add_child(sheet)
	var wide := WGPaper.STAMP * _card * 0.95
	for i in range(_album.pages.size() - 1, -1, -1):
		var page := _album.pages[i]
		flow.add_child(_canvas(wide, func(on: Control): WGPaper.stamp(on, page, _album.picture(page), Rect2(Vector2.ZERO, wide), (WGHash.unit(i, 77) - 0.5) * 0.07)))


func _add_cards(id: String) -> void:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 12)
	flow.add_theme_constant_override("v_separation", 12)
	_text.add_child(flow)
	var wide := WGPaper.CARD * _card
	for one: Array in _faces(id):
		flow.add_child(_canvas(wide, func(on: Control): WGPaper.card(on, one[0], Rect2(Vector2.ZERO, wide), func(box: Rect2): WGPaper.sign(on, one[1], Color(str(one[0].color)), box))))
	# Pictures that are still being taken appear one by one.
	if is_instance_valid(WGCardPhotos.now):
		for c: Control in flow.get_children():
			WGCardPhotos.now.taken.connect(c.queue_redraw.unbind(1))
