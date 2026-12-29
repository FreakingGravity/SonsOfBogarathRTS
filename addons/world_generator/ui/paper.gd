@tool
class_name WGPaper
extends RefCounted
## Cards on paper, drawn on any canvas. They look like the ones of WGDeckHud.

const CARD := Vector2(130, 190)
const PICTURE := Rect2(7, 41, 116, 72)
const STAMP := Vector2(196, 200)


## card is { name, text, rule, color, label, corner }. art draws the picture: art.call(box: Rect2) in the pixels of
## the canvas. where is the box the card fills.
static func card(canvas: CanvasItem, c: Dictionary, where: Rect2, art := Callable(), tint := Color.WHITE) -> void:
	var s := where.size.x / CARD.x
	var color := Color(str(c.get("color", "#8f978a")))
	var box := func(x: float, y: float, w: float, h: float) -> Rect2:
		return Rect2(where.position + Vector2(x, y) * s, Vector2(w, h) * s)
	canvas.draw_rect(box.call(2, 0, CARD.x - 4, CARD.y), WGDeckHud.INK)
	canvas.draw_rect(box.call(0, 2, CARD.x, CARD.y - 4), WGDeckHud.INK)
	canvas.draw_rect(box.call(2, 2, CARD.x - 4, CARD.y - 4), WGDeckHud.PAPER_SHADE * tint)
	canvas.draw_rect(box.call(4, 4, CARD.x - 8, CARD.y - 8), WGDeckHud.PAPER * tint)
	canvas.draw_rect(box.call(7, 7, 116, 31), color.lerp(WGDeckHud.PAPER, 0.62) * tint)
	canvas.draw_rect(box.call(7, 37, 116, 1), WGDeckHud.INK)
	canvas.draw_rect(box.call(6, 40, 118, 74), WGDeckHud.INK)
	if art.is_valid():
		art.call(box.call(7, 41, 116, 72))
	_text(canvas, str(c.name), WGDeckHud.title_font(), 12 * s, box.call(9, 8, 112, 29), 2, true)
	_text(canvas, str(c.get("text", "")), WGDeckHud.text_font(), 9 * s, box.call(9, 116, 112, 26), 3)
	canvas.draw_rect(box.call(10, 142, 110, 1), WGDeckHud.PAPER_SHADE)
	_text(canvas, str(c.get("rule", "")), WGDeckHud.text_font(), 8.6 * s, box.call(9, 143, 112, 34), 4, false, WGDeckHud.RULE)
	_text(canvas, str(c.get("label", "")), WGDeckHud.text_font(), 7.5 * s, box.call(9, 177, 70, 10), 1)
	_text(canvas, str(c.get("corner", "")), WGDeckHud.text_font(), 7.5 * s, box.call(61, 177, 60, 10), 1, false, WGDeckHud.INK, HORIZONTAL_ALIGNMENT_RIGHT)


## A page of WGAlbum as a stamp with a postmark. where is the box it fills, in the shape of STAMP. tilt turns it.
static func stamp(canvas: CanvasItem, page: Dictionary, art: Texture2D, where: Rect2, tilt := 0.0, alpha := 1.0) -> void:
	var s := where.size.x / STAMP.x
	var fade := Color(1, 1, 1, alpha)
	canvas.draw_set_transform(where.get_center(), tilt)
	var from := -where.size * 0.5
	var box := func(x: float, y: float, w: float, h: float) -> Rect2:
		return Rect2(from + Vector2(x, y) * s, Vector2(w, h) * s)
	canvas.draw_rect(box.call(6, 7, STAMP.x - 6, STAMP.y - 5), Color(0, 0, 0, 0.35 * alpha))
	# The teeth around the edge.
	for i in 19:
		for y: float in [4.0, STAMP.y - 4.0]:
			canvas.draw_circle(from + Vector2(5.0 + i * (STAMP.x - 10.0) / 18.0, y) * s, 3.4 * s, WGDeckHud.PAPER * fade)
	for i in 20:
		for x: float in [4.0, STAMP.x - 4.0]:
			canvas.draw_circle(from + Vector2(x, 5.0 + i * (STAMP.y - 10.0) / 19.0) * s, 3.4 * s, WGDeckHud.PAPER * fade)
	canvas.draw_rect(box.call(4, 4, STAMP.x - 8, STAMP.y - 8), WGDeckHud.PAPER * fade)
	canvas.draw_rect(box.call(9, 9, 178, 134), WGDeckHud.INK * fade)
	if art:
		var size := art.get_size()
		# Pictures of another shape lose their sides.
		var part := Vector2(minf(size.x, size.y * 4.0 / 3.0), minf(size.y, size.x * 0.75))
		canvas.draw_texture_rect_region(art, box.call(10, 10, 176, 132), Rect2((size - part) * 0.5, part), fade)
	var ink := WGDeckHud.INK * fade
	var plain: bool = str(page.get("kind", "")) == page.name
	var letters := 13.0 if plain else 17.0
	while not plain and letters > 9.0 and WGDeckHud.title_font().get_string_size(page.name, HORIZONTAL_ALIGNMENT_LEFT, -1, int(letters * s)).x > 176.0 * s:
		letters -= 1.0
	_text(canvas, page.name, WGDeckHud.title_font(), letters * s, box.call(8, 146, 180, 44 if plain else 22), 2 if plain else 1, true, ink)
	if not plain:
		_text(canvas, str(page.get("kind", "")), WGDeckHud.text_font(), 9.5 * s, box.call(8, 168, 180, 24), 2, true, WGDeckHud.RULE * fade)
	# The postmark, a little worn.
	var middle := from + Vector2(157, 33) * s
	var violet := Color(0.36, 0.12, 0.55, 0.85 * alpha)
	canvas.draw_circle(middle, 27.0 * s, Color(WGDeckHud.PAPER, 0.62 * alpha))
	for r: float in [27.0, 23.5]:
		for k in 7:
			canvas.draw_arc(middle, r * s, k * TAU / 7.0 + 0.05, (k + 1) * TAU / 7.0 - 0.03 * (k % 3), 8, violet, 1.4 * s)
	_text(canvas, str(WGCreatures.SPAWNS.get(page.get("home", ""), "")), WGDeckHud.text_font(), 10.5 * s, box.call(133, 18, 48, 15), 1, true, violet)
	_text(canvas, str(page.get("day", "")), WGDeckHud.text_font(), 8.5 * s, box.call(133, 33, 48, 13), 1, true, violet)
	canvas.draw_set_transform(Vector2.ZERO)


static func _text(canvas: CanvasItem, text: String, font: Font, letters: float, box: Rect2, lines: int, centred := false, color := WGDeckHud.INK, side := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	if text == "":
		return
	var p := TextParagraph.new()
	p.width = box.size.x
	p.max_lines_visible = lines
	p.alignment = HORIZONTAL_ALIGNMENT_CENTER if centred else side
	p.add_string(text, font, maxi(int(letters), 6))
	p.draw(canvas.get_canvas_item(), box.position + Vector2(0, (box.size.y - p.get_size().y) * 0.5 if centred else 0.0), color)


## The signs on battle cards: one bold drawing for each, in a box of the card's color.
static func sign(canvas: CanvasItem, id: String, color: Color, box: Rect2) -> void:
	var picture := WGDeckHud.picture(id)
	if picture:
		canvas.draw_texture_rect(picture, box, false)
		return
	canvas.draw_rect(box, color.darkened(0.3))
	for i in 5:
		canvas.draw_arc(box.get_center(), box.size.y * (0.10 + i * 0.09), 0, TAU, 28, color.lightened(0.1 + i * 0.1), 1.5)
