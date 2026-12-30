@tool
class_name WGDeckHud
extends Control
## The draw as every player sees it: the world pauses, the deck shuffles, and cards turn over.
## Put one on each player's HUD and call present() with the same cards.

signal finished
## A press during a cutscene. all is true for Esc, which skips the rest as well.
signal skipped(all: bool)

const FOLDER := "res://addons/world_generator/"
## Size of a card in art pixels.
const CARD := Vector2(130, 190)
const PICTURE := Rect2(7, 41, 116, 72)
const PAPER := Color("#f1e3c4")
const PAPER_SHADE := Color("#dcc79c")
const INK := Color("#2a1d14")
const RULE := Color("#8a3b1e")
const GLOW := Color("#a45fe0")
const KINDS := {"biome": "Biome", "weather": "Weather", "disaster": "Disaster"}

const DEAL_IN := 0.45
const SHUFFLE := 2.1
const DEAL := 0.8
const TURN := 0.45
const TURN_GAP := 0.75
const LEAVE := 0.45

## Stops the whole game while the cards are out. Never stops the editor.
@export var pause_game := true
## Cards leave by themselves after this long. 0 waits for a click.
@export var reading_seconds := 14.0

static var _title_font: Font
static var _text_font: Font
static var _pictures := {}
## The pictures that come from world_cards/.
static var _replaced := {}

var _cards: Array = []
var _shuffles := true
var _time := 0.0
var _leaving := -1.0
var _was_paused := false
var _note := ""
var _caption := ""
## Stay open after the cards have left, for the cutscenes.
var _stays := false
## The card whose cutscene is on, and the part of the screen it plays in.
var _scene := {}
var _stage := Rect2()
## While a place is picked: what is wrong with the spot under the cursor, and who picks.
var _aiming := false
var _refusal := ""
var _chooser := ""
var _card_space := Transform2D()


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	refit()
	add_to_group(WGView3D.GROUP)
	focus_mode = FOCUS_ALL
	process_mode = PROCESS_MODE_ALWAYS
	visible = false
	set_process(false)


func refit() -> void:
	texture_filter = WGView3D.canvas_filter()
	queue_redraw()


## Shows the draw and returns once the cards have been read. The caption says who set it off.
## Without cards, and with stay, only the frame for narrate() opens.
func present(cards: Array, shuffle := true, caption := "", stay := false) -> void:
	_caption = caption
	_stays = stay
	_cards = cards
	_shuffles = shuffle
	_begin()
	if cards.is_empty() and stay:
		_stage = Rect2(Vector2.ZERO, size)
		return
	await finished


## Frames the cutscene of one card. Call it after present() with stay, and close() after the last one.
## stage is where the 3D view lies on the screen. An empty card leaves the frame open.
func narrate(card: Dictionary, stage: Rect2) -> void:
	_aiming = false
	_scene = card
	_stage = Rect2(stage.position - global_position, stage.size)
	_time = 0.0
	queue_redraw()


## Asks for the place of a card. The 3D view below gets the mouse until narrate() or close().
func ask_place(card: Dictionary, stage: Rect2, chooser := "") -> void:
	narrate(card, stage)
	_aiming = true
	_refusal = ""
	_chooser = chooser


## Says why the spot under the cursor will not do, or "" if it will.
func judge(refusal: String) -> void:
	if refusal != _refusal:
		_refusal = refusal
		queue_redraw()


func _has_point(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(point) and not (_aiming and _stage.has_point(point))


func close() -> void:
	_aiming = false
	_stage = Rect2()
	_scene = {}
	_stays = false
	_shut()


func _shut() -> void:
	visible = false
	set_process(false)
	_note = ""
	if pause_game and not Engine.is_editor_hint():
		get_tree().paused = _was_paused


## A short message in the same place.
func say(text: String) -> void:
	_cards = []
	_stays = false
	_note = text
	_begin()
	await finished


func _begin() -> void:
	_time = 0.0 if _shuffles and not _cards.is_empty() else DEAL_IN + SHUFFLE
	_leaving = -1.0
	_aiming = false
	_stage = Rect2()
	visible = true
	grab_focus()
	set_process(true)
	if pause_game and not Engine.is_editor_hint():
		_was_paused = get_tree().paused
		get_tree().paused = true


func _gui_input(event: InputEvent) -> void:
	var pressed: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	pressed = pressed or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_ESCAPE])
	if _stage.has_area():
		if pressed and not _aiming:
			skipped.emit(event is InputEventKey and event.keycode == KEY_ESCAPE)
		accept_event()
		return
	if pressed:
		# The first press turns every card, the next one puts them to work.
		if _time < _all_turned():
			_time = _all_turned()
		elif _leaving < 0.0:
			_leaving = 0.0
	accept_event()


func _all_turned() -> float:
	return DEAL_IN + SHUFFLE + (DEAL + TURN_GAP * _cards.size() + TURN if not _cards.is_empty() else 0.0)


func _process(delta: float) -> void:
	_time += delta
	if _stage.has_area():
		queue_redraw()
		return
	if _leaving >= 0.0:
		_leaving += delta
	elif reading_seconds > 0.0 and _time > _all_turned() + (reading_seconds if not _cards.is_empty() else 3.0):
		_leaving = 0.0
	if _leaving > LEAVE:
		if _stays:
			_stage = Rect2(Vector2.ZERO, size)
		else:
			_shut()
		finished.emit()
		return
	queue_redraw()


## Bars above and below the picture, with the card's name and what it does.
func _draw_scene() -> void:
	var dark := Color(0.05, 0.035, 0.05, 0.66)
	var s := _stage
	draw_rect(Rect2(0, 0, size.x, s.position.y), dark)
	draw_rect(Rect2(0, s.end.y, size.x, maxf(size.y - s.end.y, 0.0)), dark)
	draw_rect(Rect2(0, s.position.y, s.position.x, s.size.y), dark)
	draw_rect(Rect2(s.end.x, s.position.y, maxf(size.x - s.end.x, 0.0), s.size.y), dark)
	var slide := _ease(minf(_time / 0.6, 1.0))
	var top := s.size.y * 0.07 * slide
	var full := maxf(s.size.y * 0.15, 54.0)
	var low := full * slide
	WGStone.wall(self, Rect2(s.position, Vector2(s.size.x, top)), 0.75)
	draw_rect(Rect2(s.position.x, s.position.y + top - 3.0, s.size.x, 3), WGStone.RIM)
	WGStone.wall(self, Rect2(s.position.x, s.end.y - low, s.size.x, low), 0.75)
	draw_rect(Rect2(s.position.x, s.end.y - low, s.size.x, 3), WGStone.RIM)
	if _scene.is_empty() or slide < 1.0:
		return
	var shown := smoothstep(0.4, 1.0, _time)
	var tall := full / 54.0
	var color := Color(str(_scene.get("color", "#dcc79c"))).lightened(0.35)
	var font := WGStone.title_font()
	var big := int(26.0 * tall)
	while big > 10 and font.get_string_size(_scene.name, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > s.size.x - 24.0:
		big -= 1
	WGStone.heading(self, Vector2(s.position.x, s.end.y - low + 25.0 * tall), _scene.name, big, Color(color, shown), s.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var line := str(_scene.get("rule", ""))
	var line_color := WGStone.TEXT
	if _aiming and _refusal != "":
		line = _refusal
		line_color = Color("#ff8a6a")
	WGStone.line(self, Vector2(s.position.x, s.end.y - low + 44.0 * tall), line, int(16.0 * tall), Color(line_color, 0.9 * shown), s.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	if _chooser != "" and _aiming:
		WGStone.line(self, Vector2(s.position.x + 12.0, s.position.y + top * 0.5 + 5.0), _chooser, 16, Color(WGStone.TEXT, 0.8 * shown), s.size.x * 0.4)
	var keys := "Click: place it    Enter: the world picks    Esc: the world picks all    Right mouse, WASD, wheel: look around" if _aiming else "Click: next    Esc: skip all"
	WGStone.line(self, Vector2(s.position.x, s.position.y + top * 0.5 + 5.0), keys, 16, Color(WGStone.TEXT, 0.6 * shown), s.size.x - 12.0, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw() -> void:
	if _stage.has_area():
		_draw_scene()
		return
	var out := clampf(_leaving / LEAVE, 0.0, 1.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.035, 0.05, 0.66 * minf(_time / 0.3, 1.0) * (1.0 - out)))
	var middle := size * 0.5
	var px := _pixel_size()
	if _cards.is_empty():
		_text_line(_note, Vector2(0, middle.y), size.x, 15 * px * 0.5, Color(PAPER, 1.0 - out))
		return
	var t := _time - DEAL_IN - SHUFFLE
	if _caption != "":
		var above := maxf(middle.y - (CARD.y * 0.5 + 9.0) * px, 24.0)
		WGStone.heading(self, Vector2(0, above), _caption, int(12 * px), Color(WGStone.AMBER, 1.0 - out), size.x, HORIZONTAL_ALIGNMENT_CENTER)
	if t < 0.0:
		_draw_shuffle(middle, px)
		return
	var gap := (CARD.x + 14.0) * px
	var deck_at := middle + Vector2(0, size.y)
	for i in _cards.size():
		var slot := middle + Vector2((i - (_cards.size() - 1) * 0.5) * gap, 0)
		var dealt := _ease(clampf((t - i * 0.12) / (DEAL - 0.24), 0.0, 1.0))
		var at := (middle if _shuffles else deck_at).lerp(slot, dealt)
		var turned := clampf((t - DEAL - i * TURN_GAP) / TURN, 0.0, 1.0)
		if turned > 0.0 and turned < 1.0:
			at.y -= sin(turned * PI) * 12.0 * px
		at.y -= out * out * size.y * (0.9 + i * 0.1)
		var wide := absf(cos(turned * PI))
		if turned >= 0.5:
			var glow := (1.0 - smoothstep(0.0, 1.0, t - DEAL - i * TURN_GAP - TURN * 0.5)) * (1.0 - out)
			_glow(at, px, wide, glow + 0.22)
			_place(at, 0.0, px, wide)
			_draw_face(_cards[i])
		else:
			_glow(at, px, wide, 0.25)
			_place(at, sin(dealt * PI) * 0.12 * signf(slot.x - middle.x), px, wide)
			_draw_back()
	draw_set_transform(Vector2.ZERO)
	if _time > _all_turned() and _leaving < 0.0:
		_text_line("Click to play the cards", Vector2(0, minf(middle.y + (CARD.y * 0.5 + 14.0) * px, size.y - 8.0)), size.x, 7.5 * px, Color(PAPER, 0.65 + 0.25 * sin(_time * 3.0)))


## The deck splits, bows and falls back together, three times.
func _draw_shuffle(middle: Vector2, px: float) -> void:
	var into := _ease(clampf(_time / DEAL_IN, 0.0, 1.0))
	var at := middle + Vector2(0, (1.0 - into) * -size.y)
	var t := clampf((_time - DEAL_IN) / SHUFFLE, 0.0, 1.0) * 3.0
	var pass_part := fmod(t, 1.0) if t < 3.0 else 1.0
	const SHEETS := 14
	_glow(at, px, 1.0, 0.25 + 0.3 * t / 3.0)
	for i in SHEETS:
		var side := -1.0 if i % 2 == 0 else 1.0
		var spread := smoothstep(0.0, 0.28, pass_part)
		# Sheets drop back one after another, left and right in turn.
		var fall := smoothstep(0.0, 1.0, clampf((pass_part - 0.38 - i * 0.03) / 0.18, 0.0, 1.0))
		var apart := spread * (1.0 - fall)
		var lift := sin(clampf((pass_part - 0.38 - i * 0.03) / 0.18, 0.0, 1.0) * PI) * 9.0
		var p := at + Vector2(side * apart * CARD.x * 0.56, -i * 0.9 - lift - apart * 4.0) * px
		_place(p, side * apart * 0.13, px, 1.0)
		_draw_back()
	draw_set_transform(Vector2.ZERO)


## Largest whole or half pixel size that fits three cards.
func _pixel_size() -> float:
	var fits := minf(size.x / (CARD.x * maxf(_cards.size(), 3) + 14.0 * 5.0), size.y / (CARD.y + 38.0))
	return maxf(floorf(fits * 2.0) * 0.5, 0.5)


func _place(middle: Vector2, angle: float, px: float, wide: float) -> void:
	_card_space = Transform2D(angle, Vector2(px * maxf(wide, 0.02), px), 0.0, middle).translated_local(-CARD * 0.5)
	draw_set_transform_matrix(_card_space)


func _glow(at: Vector2, px: float, wide: float, strength: float) -> void:
	draw_set_transform(Vector2.ZERO)
	for i in 7:
		var grow := (i + 1) * 2.0
		var box := Vector2(CARD.x * wide, CARD.y) * px + Vector2.ONE * grow * 2.0 * px
		draw_rect(Rect2(at - box * 0.5, box), Color(GLOW, strength * 0.13))


func _ease(t: float) -> float:
	return 1.0 - pow(1.0 - t, 3.0)


func _draw_back() -> void:
	var back := picture("card_back")
	if back:
		draw_texture_rect(back, Rect2(Vector2.ZERO, CARD), false)
	else:
		draw_rect(Rect2(Vector2.ZERO, CARD), INK)


func _draw_face(card: Dictionary) -> void:
	var color := Color(str(card.get("color", "#8f978a")))
	# Paper with a dark ink border and a coloured band behind the name.
	draw_rect(Rect2(Vector2(2, 0), CARD - Vector2(4, 0)), INK)
	draw_rect(Rect2(Vector2(0, 2), CARD - Vector2(0, 4)), INK)
	draw_rect(Rect2(Vector2(2, 2), CARD - Vector2(4, 4)), PAPER_SHADE)
	draw_rect(Rect2(Vector2(4, 4), CARD - Vector2(8, 8)), PAPER)
	for i in 26:
		# Flecks in the paper.
		var fleck := Vector2(5 + WGHash.unit(9, i) * (CARD.x - 12), 5 + WGHash.unit(10, i) * (CARD.y - 12)).floor()
		draw_rect(Rect2(fleck, Vector2(1 + i % 3, 1)), PAPER_SHADE)
	draw_rect(Rect2(7, 7, 116, 31), color.lerp(PAPER, 0.62))
	draw_rect(Rect2(7, 37, 116, 1), INK)
	draw_rect(Rect2(PICTURE.position - Vector2.ONE, PICTURE.size + Vector2.ONE * 2.0), INK)
	var art := picture(card.id)
	if art:
		draw_texture_rect(art, PICTURE, false)
	else:
		# Cards without a picture get rings in their colour.
		draw_rect(PICTURE, color.darkened(0.35))
		for i in 5:
			draw_arc(PICTURE.get_center(), 6.0 + i * 6.5, 0, TAU, 28, color.lightened(0.1 + i * 0.1), 1.5)
	_paragraph(card.name, title_font(), 12, Rect2(9, 8, 112, 29), 2, true)
	_paragraph(str(card.get("text", "")), text_font(), 8, Rect2(10, 117, 110, 38), 4, false)
	draw_rect(Rect2(10, 153, 110, 1), PAPER_SHADE)
	_paragraph(str(card.get("rule", "")), text_font(), 8, Rect2(10, 155, 110, 18), 2, false, HORIZONTAL_ALIGNMENT_LEFT, RULE)
	draw_rect(Rect2(10, 174, 110, 1), PAPER_SHADE)
	_small(card.get("label", KINDS.get(card.get("kind", ""), "Card")), HORIZONTAL_ALIGNMENT_LEFT)
	var lasts := int(card.get("lasts", 0))
	_small(card.corner if card.has("corner") else "Stays" if lasts == 0 else ("Lasts 1 draw" if lasts == 1 else "Lasts %d draws" % lasts), HORIZONTAL_ALIGNMENT_RIGHT)


## Text is laid out at four times the size, so letters stay sharp when a card is large.
func _paragraph(text: String, font: Font, font_size: int, box: Rect2, lines: int, centred: bool, side := HORIZONTAL_ALIGNMENT_LEFT, color := INK) -> void:
	const FINE := 4.0
	var p := TextParagraph.new()
	p.width = box.size.x * FINE
	p.max_lines_visible = lines
	p.alignment = HORIZONTAL_ALIGNMENT_CENTER if centred else side
	p.add_string(text, font, int(font_size * FINE))
	var y := (box.size.y - p.get_size().y / FINE) * 0.5 if centred else 0.0
	draw_set_transform_matrix(_card_space * Transform2D(0.0, Vector2.ONE / FINE, 0.0, box.position + Vector2(0, y)))
	p.draw(get_canvas_item(), Vector2.ZERO, color)
	draw_set_transform_matrix(_card_space)


func _small(text: String, side: HorizontalAlignment) -> void:
	_paragraph(text, text_font(), 7, Rect2(10, 176, 110, 9), 1, false, side)


static func draw_tag(canvas: Control, at: Vector2, play: Dictionary) -> void:
	var wide := WGStone.width(play.name, 16)
	var box := Rect2((at + Vector2(-wide * 0.5 - 14, -34)).floor(), Vector2(wide + 26, 20).floor())
	canvas.draw_line(at, Vector2(at.x, box.end.y), WGStone.DARK, 3.0)
	WGStone.strip(canvas, box)
	canvas.draw_rect(Rect2(box.position + Vector2(5, 5), Vector2(10, 10)), INK)
	canvas.draw_rect(Rect2(box.position + Vector2(6, 6), Vector2(8, 8)), Color(str(play.color)))
	WGStone.line(canvas, box.position + Vector2(20, 15), play.name, 16)


func _text_line(text: String, at: Vector2, width: float, font_size: float, color: Color) -> void:
	var small := int(font_size * WGStone.LETTERS)
	draw_string_outline(WGStone.font(), at, text, HORIZONTAL_ALIGNMENT_CENTER, width, small, 6, Color(INK, color.a))
	draw_string(WGStone.font(), at, text, HORIZONTAL_ALIGNMENT_CENTER, width, small, color)


# --- Files ---------------------------------------------------------------------------------

static func title_font() -> Font:
	if _title_font == null:
		_title_font = _font("NewRocker-Regular.ttf")
	return _title_font


static func text_font() -> Font:
	if _text_font == null:
		_text_font = _font("Jersey15-Regular.ttf")
	return _text_font


static func _font(file: String) -> Font:
	# In the editor the raw file always works, even before Godot has imported it.
	if not OS.has_feature("editor"):
		return load(FOLDER + "fonts/" + file)
	var f := FontFile.new()
	f.data = FileAccess.get_file_as_bytes(FOLDER + "fonts/" + file)
	return f


## The picture of a card: world_cards/<id>.png in the game, or one with the player's creature, see WGCardPhotos,
## or the built-in one. Null if there is none.
static func picture(id: String) -> Texture2D:
	var own := drawn(id)
	if _replaced.has(id):
		return own
	var photo := WGCardPhotos.picture(id)
	return photo if photo else own


## The same without the player's creature.
static func drawn(id: String) -> Texture2D:
	if not _pictures.has(id):
		_pictures[id] = null
		for folder: String in ["res://world_cards/", FOLDER + "cards/"]:
			var path := folder + id + ".png"
			if OS.has_feature("editor") and FileAccess.file_exists(path):
				var image := Image.new()
				if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
					_pictures[id] = ImageTexture.create_from_image(image)
			elif not OS.has_feature("editor") and ResourceLoader.exists(path):
				_pictures[id] = load(path)
			if _pictures[id]:
				if folder == "res://world_cards/":
					_replaced[id] = true
				break
	return _pictures[id]
