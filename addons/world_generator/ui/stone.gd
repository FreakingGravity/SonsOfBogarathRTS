@tool
class_name WGStone
extends RefCounted
## The look of the main menu for everything else: slabs of worn stone in a mossy rim, plates to press, holes cut
## into the slab, and letters that can be read on them. theme() is for controls. The rest is for screens that
## draw themselves.

const FOLDER := "res://addons/world_generator/"
const TEXT := Color("#ece9d6")
const MUTED := Color("#a3a596")
## Letters on something that cannot be used, as on the dim plates of the menu.
const OFF := Color("#8b8794")
const AMBER := Color("#e9a436")
const GOOD := Color("#a3c948")
const BAD := Color("#f0714c")
const DARK := Color("#0e120f")
const RIM := Color("#5c7050")
const SLAB := Color("#2b2e26")
## Noto Sans looks larger than the narrow letters on the cards, which most screens were measured with.
const LETTERS := 0.8

static var _textures := {}
static var _boxes := {}
static var _fonts := {}
static var _theme: Theme


## A picture of the menu folder. In the editor the raw file always works, even before Godot has imported it.
static func texture(id: String) -> Texture2D:
	if not _textures.has(id):
		var path := FOLDER + "menu/" + id + ".png"
		if OS.has_feature("editor"):
			var image := Image.new()
			image.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
			_textures[id] = ImageTexture.create_from_image(image)
		else:
			_textures[id] = load(path)
	return _textures[id]


static func font() -> Font:
	return _font("NotoSans-SemiBold.ttf")


static func title_font() -> Font:
	return _font("Tinos-BoldItalic.ttf")


static func _font(file: String) -> Font:
	if not _fonts.has(file):
		_fonts[file] = WGDeckHud._font(file)
	return _fonts[file]


# --- For screens that draw themselves --------------------------------------------------------

## A slab of stone in its rim.
static func slab(canvas: CanvasItem, box: Rect2) -> void:
	canvas.draw_rect(box.grow(3), Color(DARK, 0.45))
	canvas.draw_style_box(_box("panel", 1.0), box)


## A small strip of the same stone, for a line or two of words.
static func strip(canvas: CanvasItem, box: Rect2) -> void:
	canvas.draw_rect(box.grow(4), Color(DARK, 0.9))
	canvas.draw_rect(box.grow(2.5), RIM)
	canvas.draw_rect(Rect2(box.position + Vector2(-2.5, box.size.y), Vector2(box.size.x + 5.0, 2.5)), RIM.darkened(0.35))
	canvas.draw_texture_rect(texture("wall"), box, true)
	canvas.draw_rect(Rect2(box.position, Vector2(box.size.x, 1)), Color(DARK, 0.7))


## The bare wall behind a whole screen.
static func wall(canvas: CanvasItem, box: Rect2, light := 1.0) -> void:
	canvas.draw_texture_rect(texture("wall"), box, true, Color(light, light, light))


## A plate to press or to pick something up from. Lit when the hand is over it, dim when it is no use.
static func plate(canvas: CanvasItem, box: Rect2, lit := false, dim := false) -> void:
	canvas.draw_rect(box.grow(2), DARK)
	canvas.draw_style_box(_box("plate_dim" if dim else "plate", 1.3 if lit else 1.0), box)


## A flat hole in the slab, for slots, bars and lists.
static func hole(canvas: CanvasItem, box: Rect2) -> void:
	canvas.draw_rect(box, Color(DARK, 0.62))
	canvas.draw_rect(Rect2(box.position, Vector2(box.size.x, 2)), Color(DARK, 0.8))
	canvas.draw_rect(Rect2(box.position, Vector2(2, box.size.y)), Color(DARK, 0.8))
	canvas.draw_rect(Rect2(box.position.x, box.end.y - 1, box.size.x, 1), Color(RIM, 0.55))
	canvas.draw_rect(Rect2(box.end.x - 1, box.position.y, 1, box.size.y), Color(RIM, 0.55))


## One line of letters. px is measured like the letters on the cards.
static func line(canvas: CanvasItem, at: Vector2, text: String, px: int, color := TEXT, wide := -1.0, side := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var small := maxi(roundi(px * LETTERS), 7)
	# Longer than its place: smaller letters instead of a cut.
	while wide > 0.0 and small > 9 and font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x > wide:
		small -= 1
	canvas.draw_string(font(), at + Vector2(1, 1), text, side, wide, small, Color(DARK, color.a * 0.8))
	canvas.draw_string(font(), at, text, side, wide, small, color)


static func width(text: String, px: int) -> float:
	return font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(roundi(px * LETTERS), 7)).x


## Several lines. Returns how high they are.
static func lines(canvas: CanvasItem, at: Vector2, text: String, px: int, wide: float, color := TEXT) -> float:
	var p := TextParagraph.new()
	p.width = wide
	p.add_string(text, font(), maxi(roundi(px * LETTERS), 7))
	p.draw(canvas.get_canvas_item(), at + Vector2(1, 1), Color(DARK, color.a * 0.8))
	p.draw(canvas.get_canvas_item(), at, color)
	return p.get_size().y


static func lines_high(text: String, px: int, wide: float) -> float:
	return font().get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, wide, maxi(roundi(px * LETTERS), 7)).y


## A heading in the letters of the title.
static func heading(canvas: CanvasItem, at: Vector2, text: String, px: int, color := AMBER, wide := -1.0, side := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	canvas.draw_string(title_font(), at + Vector2(1, 2), text, side, wide, px, Color(DARK, color.a))
	canvas.draw_string(title_font(), at, text, side, wide, px, color)


# --- For controls ----------------------------------------------------------------------------

## Large letters in the colors of the painted title.
static func title(text: String, px: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", title_font())
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_shadow_color", Color(0.06, 0.03, 0.06, 0.9))
	l.add_theme_constant_override("shadow_offset_x", maxi(px / 26, 1))
	l.add_theme_constant_override("shadow_offset_y", maxi(px / 18, 2))
	var look := ShaderMaterial.new()
	look.shader = preload("res://addons/world_generator/menu/title.gdshader")
	look.set_shader_parameter("high", title_font().get_height(px))
	l.material = look
	return l


## A stretched picture that keeps its edges, brighter or darker than painted. pad is the room around letters.
static func _box(id: String, light: float, pad := Vector2(-1, -1)) -> StyleBoxTexture:
	var key := [id, light, pad]
	if not _boxes.has(key):
		var b := StyleBoxTexture.new()
		b.texture = texture(id)
		if id == "panel":
			b.set_texture_margin_all(16)
			b.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
			b.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		elif id != "plate_dev":
			b.texture_margin_left = 14
			b.texture_margin_right = 14
			b.texture_margin_top = 8
			b.texture_margin_bottom = 12
		b.modulate_color = Color(light, light, light)
		if pad.x >= 0.0:
			b.content_margin_left = pad.x
			b.content_margin_right = pad.x
			b.content_margin_top = pad.y
			b.content_margin_bottom = pad.y
		_boxes[key] = b
	return _boxes[key]


static func _flat(color: Color, edge: Color, wide: int, pad: Vector2) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.border_color = edge
	b.set_border_width_all(wide)
	b.content_margin_left = pad.x
	b.content_margin_right = pad.x
	b.content_margin_top = pad.y
	b.content_margin_bottom = pad.y
	return b


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 14
	var pad := Vector2(12, 5)
	var ring := _flat(Color.TRANSPARENT, Color(AMBER, 0.75), 1, pad)
	ring.draw_center = false
	for kind: String in ["Button", "OptionButton"]:
		t.set_stylebox("normal", kind, _box("plate", 0.92, pad))
		t.set_stylebox("hover", kind, _box("plate", 1.28, pad))
		t.set_stylebox("pressed", kind, _box("plate_dim", 1.0, pad))
		t.set_stylebox("hover_pressed", kind, _box("plate_dim", 1.35, pad))
		t.set_stylebox("disabled", kind, _box("plate_dim", 0.85, pad))
		t.set_stylebox("focus", kind, ring)
		t.set_color("font_pressed_color", kind, AMBER)
		t.set_color("font_hover_pressed_color", kind, AMBER)
	var bare := StyleBoxEmpty.new()
	bare.content_margin_left = 4
	bare.content_margin_right = 4
	for kind: String in ["CheckBox", "CheckButton"]:
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			t.set_stylebox(state, kind, bare)
		t.set_stylebox("focus", kind, ring)
		t.set_color("font_pressed_color", kind, TEXT)
		t.set_color("font_hover_pressed_color", kind, Color.WHITE)
	for kind: String in ["Button", "OptionButton", "CheckBox", "CheckButton"]:
		t.set_color("font_color", kind, TEXT)
		t.set_color("font_hover_color", kind, Color.WHITE)
		t.set_color("font_focus_color", kind, TEXT)
		t.set_color("font_disabled_color", kind, OFF)
	for state: String in ["", "_disabled"]:
		t.set_icon("checked" + state, "CheckBox", _tick(true, state != ""))
		t.set_icon("unchecked" + state, "CheckBox", _tick(false, state != ""))
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("panel", "PanelContainer", _box("panel", 1.0, Vector2(18, 16)))
	t.set_stylebox("panel", "Panel", _box("panel", 1.0))
	t.set_stylebox("panel", "PopupMenu", _flat(SLAB, RIM, 2, Vector2(8, 6)))
	t.set_stylebox("hover", "PopupMenu", _flat(Color("#4a5040"), RIM, 0, Vector2(4, 2)))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_stylebox("panel", "TooltipPanel", _flat(SLAB, RIM, 2, Vector2(8, 5)))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_stylebox("normal", "LineEdit", _flat(Color("#151812"), Color("#4c5743"), 1, Vector2(8, 4)))
	t.set_stylebox("read_only", "LineEdit", _flat(Color("#1d201a"), Color("#3b4234"), 1, Vector2(8, 4)))
	t.set_stylebox("focus", "LineEdit", ring)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_stylebox("background", "ProgressBar", _flat(Color("#12150f"), Color("#4c5743"), 1, Vector2(2, 2)))
	t.set_stylebox("fill", "ProgressBar", _flat(Color("#7a4c9c"), Color("#b98ae0"), 1, Vector2(0, 0)))
	t.set_color("font_color", "ProgressBar", TEXT)
	t.set_stylebox("slider", "HSlider", _flat(Color("#12150f"), Color("#4c5743"), 1, Vector2(2, 3)))
	t.set_stylebox("grabber_area", "HSlider", _flat(Color("#5c7050"), Color("#4c5743"), 1, Vector2(2, 3)))
	t.set_stylebox("grabber_area_highlight", "HSlider", _flat(Color("#7d9560"), Color("#4c5743"), 1, Vector2(2, 3)))
	t.set_icon("grabber", "HSlider", _orb(16, Color("#8a4fb4")))
	t.set_icon("grabber_highlight", "HSlider", _orb(16, Color("#b06fe0")))
	t.set_icon("grabber_disabled", "HSlider", _orb(16, Color("#55555a")))
	t.set_stylebox("scroll", "VScrollBar", _flat(Color("#12150f"), Color("#12150f"), 0, Vector2(4, 4)))
	t.set_stylebox("grabber", "VScrollBar", _flat(Color("#4a5442"), RIM, 1, Vector2(4, 4)))
	t.set_stylebox("grabber_highlight", "VScrollBar", _flat(Color("#66755a"), RIM, 1, Vector2(4, 4)))
	t.set_stylebox("grabber_pressed", "VScrollBar", _flat(Color("#7d9560"), RIM, 1, Vector2(4, 4)))
	_theme = t
	return t


static func _tick(on: bool, off_duty: bool) -> Texture2D:
	var i := Image.create_empty(18, 18, false, Image.FORMAT_RGBA8)
	i.fill_rect(Rect2i(1, 1, 16, 16), Color("#6b7a5a") if not off_duty else Color("#40453a"))
	i.fill_rect(Rect2i(2, 2, 14, 14), Color("#12150f"))
	if on:
		var c := AMBER if not off_duty else OFF
		for k in 4:
			i.fill_rect(Rect2i(4 + k, 8 + k, 2, 3), c)
		for k in 6:
			i.fill_rect(Rect2i(8 + k, 10 - k, 2, 3), c)
	return ImageTexture.create_from_image(i)


## A ball of bogarite as the handle of a slider.
static func _orb(wide: int, color: Color) -> Texture2D:
	var i := Image.create_empty(wide, wide, false, Image.FORMAT_RGBA8)
	var middle := Vector2.ONE * (wide - 1) * 0.5
	for y in wide:
		for x in wide:
			var p := Vector2(x, y) - middle
			var r := p.length() / (wide * 0.5)
			if r > 1.0:
				continue
			var c := color.lerp(color.darkened(0.6), smoothstep(-0.3, 0.9, (p.x * 0.4 + p.y) / (wide * 0.5)))
			c = c.lerp(Color.WHITE, clampf(1.0 - p.distance_to(Vector2(-0.2, -0.24) * wide) / (wide * 0.17), 0.0, 1.0))
			i.set_pixel(x, y, DARK if r > 0.84 else c)
	return ImageTexture.create_from_image(i)
