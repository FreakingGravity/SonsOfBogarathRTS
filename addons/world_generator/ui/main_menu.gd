class_name WGMainMenu
extends Control
## The painted main menu: the three brothers over six stone plates, and a low one for the handbook.

signal new_game
signal settings
signal resume_save
signal quit_game
signal dev_stuff
signal handbook

const PICTURE := Vector2(1600, 900)
const PLATE := Vector2(340, 48)
## Plates on the picture: name, place, letters.
const PLATES: Array[Array] = [["new", Vector2(264, 734), "New Game"], ["multi", Vector2(616, 737), "Multiplayer"], ["set", Vector2(962, 734), "Settings"],
	["cont", Vector2(264, 805), "Continue"], ["quit", Vector2(613, 806), "Quit"], ["dev", Vector2(962, 805), ""]]
## The handbook has no place in the painting. Its plate lies in the dark under the others.
const BOOK := Rect2(613, 860, 340, 34)
const SPATULA := Vector2(950, 695)
## How much of the picture's sides is nothing but wall.
const WALL := 170.0

var buttons := {}
var _spatula: TextureRect


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	texture_filter = TEXTURE_FILTER_LINEAR
	theme = WGStone.theme()
	for p in PLATES:
		var b := Button.new()
		b.text = p[2]
		b.add_theme_color_override("font_color", Color("#f4f0dc"))
		buttons[p[0]] = b
		add_child(b)
	var carved: Button = buttons.dev
	carved.tooltip_text = "The world generator and its tools (F1)"
	for state: Array in [["normal", 1.0], ["hover", 1.3], ["pressed", 0.8]]:
		carved.add_theme_stylebox_override(state[0], WGStone._box("plate_dev", state[1]))
	buttons.multi.disabled = true
	buttons.multi.tooltip_text = "Not in the game yet"
	buttons.new.pressed.connect(new_game.emit)
	buttons.set.pressed.connect(settings.emit)
	buttons.cont.pressed.connect(resume_save.emit)
	buttons.quit.pressed.connect(quit_game.emit)
	buttons.dev.pressed.connect(dev_stuff.emit)
	buttons.book = Button.new()
	buttons.book.text = "Handbook"
	buttons.book.tooltip_text = "How to play (H)"
	buttons.book.pressed.connect(handbook.emit)
	# Hardly any room around the letters, so that it stays low in a small window.
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var box: StyleBox = theme.get_stylebox(state, "Button").duplicate()
		box.content_margin_top = 0
		box.content_margin_bottom = 0
		buttons.book.add_theme_stylebox_override(state, box)
	add_child(buttons.book)
	# Lies over the plates, as painted.
	_spatula = TextureRect.new()
	_spatula.texture = WGStone.texture("spatula")
	_spatula.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_spatula.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_spatula)
	resized.connect(_lay_out)


func _ready() -> void:
	_lay_out()


## has_save says whether there is something to continue.
func open(has_save: bool) -> void:
	buttons.cont.disabled = not has_save
	buttons.cont.tooltip_text = "" if has_save else "No saved campaign yet"
	visible = true
	(buttons.cont if has_save else buttons.new).grab_focus(true)


func _scale_of() -> float:
	return minf(size.x / PICTURE.x, size.y / PICTURE.y)


## The picture stands on the lower edge of the window.
func _corner() -> Vector2:
	var s := _scale_of()
	return Vector2((size.x - PICTURE.x * s) * 0.5, size.y - PICTURE.y * s)


func _lay_out() -> void:
	var s := _scale_of()
	var at := _corner()
	for p in PLATES:
		var b: Button = buttons[p[0]]
		b.position = at + p[1] * s
		b.size = PLATE * s
		b.add_theme_font_size_override("font_size", maxi(int(18 * s), 9))
	buttons.book.position = at + BOOK.position * s
	buttons.book.size = BOOK.size * s
	buttons.book.add_theme_font_size_override("font_size", maxi(int(15 * s), 8))
	_spatula.position = at + SPATULA * s
	_spatula.size = _spatula.texture.get_size() * s
	queue_redraw()


func _draw() -> void:
	var picture := WGStone.texture("menu_picture")
	var s := _scale_of()
	var at := _corner()
	draw_rect(Rect2(Vector2.ZERO, size), Color("#23261f"))
	# Wall beside and above the picture, mirrored strip by strip so that no seam shows.
	var x := 0.0
	var i := 0
	while x < at.x:
		var turned := i % 2 == 0
		var wide := WALL * s
		draw_texture_rect_region(picture, Rect2(at.x - x - wide, at.y, wide if not turned else -wide, PICTURE.y * s), Rect2(0, 0, WALL, PICTURE.y))
		draw_texture_rect_region(picture, Rect2(at.x + PICTURE.x * s + x, at.y, wide if not turned else -wide, PICTURE.y * s), Rect2(PICTURE.x - WALL, 0, WALL, PICTURE.y))
		x += wide
		i += 1
	if at.y > 0.0:
		var y := 0.0
		i = 0
		while y < at.y:
			var high := 40.0 * s
			draw_texture_rect_region(picture, Rect2(at.x, at.y - y - high, PICTURE.x * s, high if i % 2 else -high), Rect2(0, 0, PICTURE.x, 40.0))
			y += high
			i += 1
	draw_texture_rect(picture, Rect2(at, PICTURE * s), false)
