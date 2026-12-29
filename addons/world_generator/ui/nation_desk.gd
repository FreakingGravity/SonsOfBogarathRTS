class_name WGNationDesk
extends Control
## Where the player dresses their nation: flag and color on one page, and what the goblins say on the other.
## Fills its parent. Every change goes into nation at once and is told with changed.

signal changed
signal closed

const WIDEST := Vector2(1120, 800)
const PAGES: Array[String] = ["Flag and color", "What they say"]

var nation: WGNation
var page := 0

var _tables: WGTables
var _slab: PanelContainer
var _flag: Control
var _body: ScrollContainer
var _tabs: Array[Button] = []
## Which moment the field of words is about, an index into WGNation.MOMENTS.
var _moment := 0
var _field: TextEdit
var _source: Label
var _clock := 0.0
var _saying := 0


func _init(of: WGNation, tables: WGTables = null) -> void:
	nation = of
	_tables = tables if tables else WGTables.load_default()
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_build()
	resized.connect(_lay_out)
	turn_to(0)


func _ready() -> void:
	_lay_out()
	_tabs[page].grab_focus(true)


func _process(delta: float) -> void:
	_clock += delta
	_flag.queue_redraw()


func _lay_out() -> void:
	# The preview gives way on small screens.
	_flag.custom_minimum_size = Vector2(clampf(size.x * 0.26, 170.0, 300.0), clampf(size.y * 0.42, 130.0, 330.0))
	var room := (size - Vector2(24, 24)).min(WIDEST)
	_slab.position = ((size - room) * 0.5).floor()
	_slab.size = room.floor()


func _build() -> void:
	_slab = PanelContainer.new()
	_slab.add_theme_stylebox_override("panel", WGStone._box("panel", 1.0, Vector2(26, 20)))
	add_child(_slab)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	_slab.add_child(row)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	row.add_child(left)
	left.add_child(WGStone.title("Your nation", 38))
	_flag = Control.new()
	_flag.clip_contents = true
	_flag.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_flag.draw.connect(_paint_flag)
	left.add_child(_flag)
	var gap := Control.new()
	gap.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(gap)
	_plate(left, "Surprise me", surprise)
	_plate(left, "Done", closed.emit)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 12)
	row.add_child(right)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 10)
	right.add_child(tabs)
	var group := ButtonGroup.new()
	for i in PAGES.size():
		var b := _plate(tabs, PAGES[i], turn_to.bind(i))
		b.toggle_mode = true
		b.button_group = group
		_tabs.append(b)
	_body = ScrollContainer.new()
	_body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.size_flags_vertical = SIZE_EXPAND_FILL
	right.add_child(_body)


func turn_to(to: int) -> void:
	page = to
	_tabs[to].button_pressed = true
	_show_page()


func _show_page(keep := false) -> void:
	var was := _body.scroll_vertical
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_field = null
	var beside := MarginContainer.new()
	beside.size_flags_horizontal = SIZE_EXPAND_FILL
	beside.size_flags_vertical = SIZE_EXPAND_FILL
	beside.add_theme_constant_override("margin_right", 10)
	_body.add_child(beside)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	beside.add_child(box)
	if page == 0:
		_flag_page(box)
	else:
		_words_page(box)
	if keep:
		_body.set_deferred("scroll_vertical", was)


func _tell() -> void:
	_picture = null
	changed.emit()


## Another pattern, sign and set of colors. The words stay.
func surprise() -> void:
	nation.pattern = WGNation.PATTERNS.pick_random()[0]
	nation.sign_id = WGNation.SIGNS.keys().filter(func(s): return s != "none").pick_random()
	nation.color = WGNation.DYES.pick_random()
	var other := WGNation.DYES.filter(func(c): return not WGNation._alike(c, nation.color))
	nation.second = other.pick_random()
	# The sign has to stand out from what is behind it.
	nation.sign_color = other.filter(func(c): return c != nation.second).reduce(func(a, b): return a if _stands_out(a) >= _stands_out(b) else b)
	_tell()
	turn_to(0)


func _stands_out(c: Color) -> float:
	return minf(absf(c.get_luminance() - nation.color.get_luminance()), absf(c.get_luminance() - nation.second.get_luminance()))


# --- Flag and color --------------------------------------------------------------------------

func _flag_page(box: VBoxContainer) -> void:
	_dyes(box, "Color of your nation", "color", "Your goblins' headbands, borders and maps have it too.")
	_head(box, "Pattern")
	_choices(box, WGNation.PATTERNS.map(func(p): return [p[0], p[1]]), "pattern")
	_dyes(box, "Second color", "second")
	_head(box, "Sign")
	_choices(box, WGNation.SIGNS.keys().map(func(s): return [s, WGNation.SIGNS[s][0]]), "sign_id")
	_dyes(box, "Color of the sign", "sign_color")


## A row of plates, each with the flag as it would be.
func _choices(box: Container, some: Array, what: String) -> void:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	box.add_child(flow)
	var group := ButtonGroup.new()
	for one: Array in some:
		var would := WGNation.from_dict(nation.to_dict())
		would.set(what, one[0])
		var b := Button.new()
		b.icon = would.texture()
		b.expand_icon = true
		b.custom_minimum_size = Vector2(84, 60)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		b.tooltip_text = one[1]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = nation.get(what) == one[0]
		b.set_meta("choice", [what, one[0]])
		_mark(b)
		b.pressed.connect(func(): nation.set(what, one[0]); _tell(); _show_page.call_deferred(true))
		flow.add_child(b)


func _dyes(box: Container, title: String, what: String, hint := "") -> void:
	_head(box, title)
	if hint != "":
		_words(box, hint)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 5)
	flow.add_theme_constant_override("v_separation", 5)
	box.add_child(flow)
	for dye in WGNation.DYES:
		var b := Button.new()
		b.custom_minimum_size = Vector2(28, 32)
		b.set_meta("choice", [what, dye])
		var on: bool = nation.get(what).is_equal_approx(dye)
		for state: String in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(state, WGStone._flat(dye, WGStone.AMBER if on else (WGStone.TEXT if state in ["hover", "focus"] else WGStone.DARK), 4 if on else 2, Vector2.ZERO))
		b.pressed.connect(func(): nation.set(what, dye); _tell(); _show_page.call_deferred(true))
		flow.add_child(b)
	var any := ColorPickerButton.new()
	any.color = nation.get(what)
	any.edit_alpha = false
	any.custom_minimum_size = Vector2(64, 32)
	any.tooltip_text = "Mix any color"
	any.color_changed.connect(func(c: Color): nation.set(what, Color(c, 1.0)); _tell())
	any.popup_closed.connect(_show_page.call_deferred.bind(true))
	var mix := Label.new()
	mix.text = "Mix"
	mix.custom_minimum_size = Vector2(36, 32)
	mix.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mix.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	flow.add_child(mix)
	flow.add_child(any)


# --- Words -----------------------------------------------------------------------------------

func _words_page(box: VBoxContainer) -> void:
	_head(box, "Way of speaking")
	var group := ButtonGroup.new()
	for v in WGNation.voices(_tables):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		box.add_child(row)
		var b := Button.new()
		b.text = v.name
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = nation.voice == v.id
		b.custom_minimum_size = Vector2(150, 34)
		b.set_meta("choice", ["voice", v.id])
		_mark(b)
		b.pressed.connect(func(): nation.voice = v.id; _saying += 1; _tell(); _fill_field())
		row.add_child(b)
		var l := _words(row, v.text)
		l.size_flags_horizontal = SIZE_EXPAND_FILL
	_head(box, "Your own lines")
	_words(box, "One line on each row. Your people pick from them. Leave it empty to go back to the way of speaking above.")
	var pick := OptionButton.new()
	for m in WGNation.MOMENTS:
		pick.add_item(m[2])
	pick.select(_moment)
	pick.item_selected.connect(func(i: int): _moment = i; _saying += 1; _fill_field())
	box.add_child(pick)
	_field = TextEdit.new()
	_field.custom_minimum_size.y = 130
	_field.size_flags_vertical = SIZE_EXPAND_FILL
	_field.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_field.add_theme_stylebox_override("normal", WGStone._flat(Color("#151812"), Color("#4c5743"), 1, Vector2(10, 8)))
	_field.add_theme_stylebox_override("focus", WGStone._flat(Color.TRANSPARENT, Color(WGStone.AMBER, 0.75), 1, Vector2(10, 8)))
	_field.add_theme_color_override("font_color", WGStone.TEXT)
	_field.add_theme_font_size_override("font_size", 16)
	_field.text_changed.connect(_on_written)
	box.add_child(_field)
	_source = _words(box, "")
	_fill_field()


func _fill_field() -> void:
	var m: Array = WGNation.MOMENTS[_moment]
	_field.text = "\n".join(nation.lines(_tables, m[0]).get(m[1], []))
	_say_source()


func _on_written() -> void:
	var m: Array = WGNation.MOMENTS[_moment]
	nation.write(_tables, m[0], m[1], _field.text)
	_say_source()
	_tell()


func _say_source() -> void:
	var m: Array = WGNation.MOMENTS[_moment]
	var text := "These are the lines of the way of speaking."
	if nation.own.has(m[0] + "/" + m[1]):
		text = "These are your own lines."
		if _field.text.split("\n").size() > WGNation.MOST_LINES or Array(_field.text.split("\n")).any(func(l): return l.strip_edges().length() > WGNation.LONGEST):
			text += " Only %d letters of a line and %d lines are used." % [WGNation.LONGEST, WGNation.MOST_LINES]
	elif _field.text.strip_edges() == "":
		text = "Empty, so they say what the way of speaking has."
	_source.text = text


# --- The preview -------------------------------------------------------------------------------

var _picture: ImageTexture


## The flag in the wind, and somebody under it with something to say.
func _paint_flag() -> void:
	if _picture == null:
		_picture = nation.texture()
	var c := _flag
	var room := c.size
	WGStone.hole(c, Rect2(Vector2.ZERO, room))
	var px := floorf(minf((room.x - 44.0) / WGNation.SIZE.x, (room.y - 74.0) / WGNation.SIZE.y))
	var at := Vector2(30, 56)
	c.draw_line(at + Vector2(-6, -8), Vector2(at.x - 6, room.y), WGStone.DARK, 11.0)
	c.draw_line(at + Vector2(-6, -6), Vector2(at.x - 6, room.y), WGTownHud.WOOD, 6.0)
	for pass_over in 2:
		for x in WGNation.SIZE.x:
			var wave := roundf(sin(_clock * 3.0 - x * 0.45) * x * 0.012 * px * 2.0)
			var box := Rect2(at + Vector2(x * px, wave), Vector2(px, WGNation.SIZE.y * px))
			if pass_over == 0:
				c.draw_rect(box.grow(4), WGStone.DARK)
			else:
				var light := 1.0 + 0.10 * cos(_clock * 3.0 - x * 0.45)
				c.draw_texture_rect_region(_picture, box, Rect2(x, 0, 1, WGNation.SIZE.y), Color(light, light, light))
	var m: Array = WGNation.MOMENTS[_moment if page == 1 else 0]
	var some: Array = nation.lines(_tables, m[0]).get(m[1], [])
	if some.is_empty():
		return
	# Another line every few seconds.
	var text := str(some[(int(_clock / 3.0) + _saying) % some.size()])
	var font := WGDeckHud.text_font()
	var letters := 17
	while letters > 10 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > room.x - 28.0:
		letters -= 1
	var bubble := Rect2(8, 8, minf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x + 18.0, room.x - 16.0), 26)
	c.draw_rect(bubble.grow(3), WGDeckHud.INK)
	c.draw_rect(bubble, WGDeckHud.PAPER)
	c.draw_string(font, bubble.position + Vector2(9, 19), text, HORIZONTAL_ALIGNMENT_LEFT, bubble.size.x - 14.0, letters, WGDeckHud.INK)


# --- Pieces ------------------------------------------------------------------------------------

## The chosen plate gets an amber ring, since the dim plate alone says "no use" beside a picture.
func _mark(b: Button) -> void:
	var ring := WGStone._flat(Color("#3a3f30"), WGStone.AMBER, 3, Vector2(8, 5))
	b.add_theme_stylebox_override("pressed", ring)
	b.add_theme_stylebox_override("hover_pressed", ring)


func _plate(box: Container, text: String, does: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 40
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 17)
	b.pressed.connect(does)
	box.add_child(b)
	return b


func _head(box: Container, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", WGStone.AMBER)
	box.add_child(l)


func _words(box: Container, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", WGStone.MUTED)
	box.add_child(l)
	return l
