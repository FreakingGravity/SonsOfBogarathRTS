@tool
class_name WGPaper
extends RefCounted
## Cards on paper, drawn on any canvas. They look like the ones of WGDeckHud.

const CARD := Vector2(130, 190)
const PICTURE := Rect2(7, 41, 116, 72)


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
