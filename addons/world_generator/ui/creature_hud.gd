@tool
class_name WGCreatureHud
extends WGDeckHud
## Where a player makes the creature their nation starts with: choose a body, draw a hand, play some of
## it on the body and let the creature go. Put one on each player's HUD and call choose().
##
## Cards are played by clicking them or by dropping them on the creature. A played card can be taken
## back until the creature is let go.

signal closed

const STONE := Color("#2b2e2b")
const STONE_LIGHT := Color("#4a4f4a")
const DEALT := 0.4
const BETWEEN := 0.13
const FINE := 58

var creatures: WGCreatures
var player := 0

var _made := {}
var _hits: Array[Dictionary] = []
var _over := {}
var _held := ""
var _grab := Vector2.ZERO
var _mouse := Vector2.ZERO
var _moved := false
var _wait := 0.0
var _message := ""
var _bodies_from := 0
var _viewport: SubViewport
var _model: MeshInstance3D
var _multi: MultiMesh
var _camera: Camera3D
var _look := ShaderMaterial.new()
var _task := -1
var _arrays: Array = []
var _model_key := ""
var _task_key := ""
var _bounce := 0.0
var _yaw := 0.6
var _box := AABB(Vector3(-1, 0, -1), Vector3(2, 1.4, 2))
var _aim_box := _box


func _init() -> void:
	super()
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.size = Vector2i(300, 200)
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_look.shader = preload("res://addons/world_generator/view3d/creature.gdshader")
	_look.set_shader_parameter("on_show", true)
	_multi = MultiMesh.new()
	_multi.transform_format = MultiMesh.TRANSFORM_3D
	_multi.use_colors = true
	_multi.use_custom_data = true
	var node := MultiMeshInstance3D.new()
	node.multimesh = _multi
	node.material_override = _look
	node.custom_aabb = AABB(Vector3.ONE * -100.0, Vector3.ONE * 200.0)
	_viewport.add_child(node)
	_camera = Camera3D.new()
	_camera.fov = 26.0
	_camera.near = 0.05
	_viewport.add_child(_camera)
	var sheet := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	sheet.mesh = quad
	sheet.extra_cull_margin = 16384.0
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://addons/world_generator/view3d/ink.gdshader")
	ink.render_priority = 100
	sheet.material_override = ink
	sheet.position = Vector3(0, 0, -2)
	_camera.add_child(sheet)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_COLOR
	air.environment.background_color = Color("#cbb98c")
	_viewport.add_child(air)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Lets a player make their creature. Returns when it is let go, or when the player leaves early.
func choose(with: WGCreatures, who: int) -> void:
	creatures = with
	player = who
	_message = ""
	_held = ""
	_over = {}
	# Practice has more pages to choose from than a nation.
	_bodies_from = 0
	_wait = 0.0
	_multi.instance_count = 0
	_model_key = ""
	_time = 100.0
	_aiming = false
	visible = true
	set_process(true)
	move_to_front()
	if is_inside_tree():
		grab_focus()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_refresh()
	await closed


func _leave() -> void:
	visible = false
	set_process(false)
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	closed.emit()


func _n() -> Dictionary:
	return creatures.nation(player)


## Works out the creature again and sends its new shape to the sculptor.
func _refresh() -> void:
	_made = creatures.creature(player)
	queue_redraw()


func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	_time += delta
	_wait = maxf(_wait - delta, 0.0)
	_yaw += delta * 0.45
	_bounce = maxf(_bounce - delta * 2.2, 0.0)
	_look.set_shader_parameter("clock", _time)
	if _made and _made.key != _model_key and _task < 0:
		_task_key = _made.key
		_task = WorkerThreadPool.add_task(_sculpt.bind(_made))
	if _multi.instance_count > 0:
		_aim_box = AABB(_aim_box.position.lerp(_box.position, 1.0 - exp(-delta * 6.0)), _aim_box.size.lerp(_box.size, 1.0 - exp(-delta * 6.0)))
		# It lands on the table with a squash.
		var squash := 1.0 + sin(_bounce * PI * 3.0) * 0.16 * _bounce
		_multi.set_instance_transform(0, Transform3D(Basis(Vector3.UP, _yaw).scaled(Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash)))))
		var flying: bool = _made and _made.shape.wings != "none"
		_multi.set_instance_custom_data(0, Color(fposmod(_time * 0.55, 64.0), 0.55, 0.12 if flying else 0.0, 0.3))
		var middle := _aim_box.get_center()
		var wide := Vector2(_aim_box.size.x, _aim_box.size.z).length() * 0.5
		var shape := float(_viewport.size.x) / _viewport.size.y
		var away := maxf(_aim_box.size.y * 0.5 + wide * 0.30, wide * 0.92 / shape) / tan(deg_to_rad(13.0)) * 0.98 + wide * 0.15
		# A giant fills the frame and a small one looks lost in it.
		away *= clampf(pow(2.4 / _made.size, 0.35), 0.8, 1.6) if _made else 1.0
		_camera.position = Vector3(0, middle.y, 0) + Vector3(0, sin(0.24), cos(0.24)) * away
		_camera.look_at(Vector3(0, middle.y, 0))
	queue_redraw()


func _sculpt(spec: Dictionary) -> void:
	_arrays = WGCreatureMesh.arrays(spec, FINE)
	_on_sculpted.call_deferred()


func _on_sculpted() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_multi.mesh = WGCreatureMesh.mesh_of(_arrays)
	var first := _multi.instance_count == 0
	_multi.instance_count = 1
	_multi.set_instance_color(0, Color.WHITE)
	_box = _multi.mesh.get_aabb()
	if first:
		_aim_box = _box
	_model_key = _task_key
	_bounce = 1.0


## True once the creature on the table is the one that was chosen.
func settled() -> bool:
	return _task < 0 and (_made.is_empty() or _made.key == _model_key) and _time > (_n().hand.size() + 1) * BETWEEN + DEALT


# --- Mouse and keys ------------------------------------------------------------------------

func _has_point(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(point)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = event.position
		_moved = _moved or _mouse.distance_to(_grab) > 10.0
		_over = _hit(_mouse)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse = event.position
		if event.pressed:
			_grab = _mouse
			_moved = false
			var on := _hit(_mouse)
			_held = on.id if on.get("what", "") == "hand" else ""
			_over = on
		else:
			var on := _hit(_grab)
			var dropped := _held != "" and _moved
			_held = ""
			if dropped:
				if _table().has_point(_mouse):
					press("hand", on.id)
			elif on and _hit(_mouse) == on:
				press(on.what, on.id)
			_over = _hit(_mouse)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_leave()
	else:
		return
	accept_event()
	queue_redraw()


func _hit(at: Vector2) -> Dictionary:
	for i in range(_hits.size() - 1, -1, -1):
		if _hits[i].box.has_point(at):
			return {"what": _hits[i].what, "id": _hits[i].id}
	return {}


## Does what a click on something does: "body", "more", "hand", "played", "other", "go", "again" or "leave".
func press(what: String, id := "") -> void:
	_message = ""
	match what:
		"body":
			if creatures.choose_body(player, id):
				_time = 0.0
				_multi.instance_count = 0
		"more":
			_bodies_from = (_bodies_from + 6) % _choices().size()
		"hand":
			var refusal := creatures.refusal(player, id)
			if refusal == "":
				creatures.play(player, id)
			_message = refusal
		"played":
			creatures.take_back(player, id)
		"other":
			creatures.reset(player)
			_multi.instance_count = 0
			_model_key = ""
		"again":
			creatures.choose_body(player, _n().body)
			_time = 0.0
		"go":
			if player < 0 or creatures.finish(player):
				_leave()
				return
			_message = "Play %d more first." % creatures.plays_left(player)
		"leave":
			_leave()
			return
	_refresh()


## The bodies to choose from. Practice may start from an animal as well.
func _choices() -> Array:
	var out: Array = creatures.bodies.keys()
	if player < 0:
		out.append_array(creatures.animals.keys())
	return out


# --- Drawing -------------------------------------------------------------------------------

## Where the creature stands.
func _table() -> Rect2:
	var high := size.y - _hand_height() - 58.0
	var wide := minf(size.x * 0.52, high * 1.9)
	return Rect2(Vector2(size.x * 0.5 - wide * 0.5, 46.0), Vector2(wide, high)).abs()


func _hand_px() -> float:
	var n := maxi(_n().hand.size() + _n().cards.size(), 7)
	return clampf(minf(size.y * 0.36 / CARD.y, size.x / (CARD.x * 0.86 * n + 30.0)), 0.55, 3.0)


func _hand_height() -> float:
	return CARD.y * _hand_px() + 16.0


func _draw() -> void:
	_hits.clear()
	if creatures == null:
		return
	_draw_room()
	var who := "Practice" if player < 0 else "Nation %d" % (player + 1)
	if _n().body == "":
		_title("Practice: choose a body or an animal" if player < 0 else "%s chooses a body" % who)
		_draw_bodies()
	else:
		var left := creatures.plays_left(player)
		_title(("Play %d more" % left if player < 0 else "%s plays %d more" % [who, left]) if left > 0 else ("All cards played" if player < 0 else "%s is ready" % who))
		_draw_table()
		_draw_sheet()
		_draw_played()
		_draw_hand()
	_sign("leave", "", "Close" if _n().body == "" else "Leave for now", Vector2(size.x - 16.0, 10.0), true)
	if _message != "":
		draw_set_transform(Vector2.ZERO)
		_text_line(_message, Vector2(0, size.y - _hand_height() - 24.0), size.x, 22, Color("#ffd9a0"))


## A dark stone wall with rough blocks.
func _draw_room() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), STONE)
	var block := Vector2(118, 46)
	for y in ceili(size.y / block.y):
		for x in range(-1, ceili(size.x / block.x)):
			var at := Vector2(x + 0.5 * (y % 2), y) * block
			var tone := STONE.lerp(STONE_LIGHT, 0.10 + 0.28 * WGHash.unit(31, x, y))
			draw_rect(Rect2(at + Vector2(2, 2), block - Vector2(4, 4)), tone)
			draw_rect(Rect2(at + Vector2(2, 2), Vector2(block.x - 4, 2)), tone.lightened(0.08))


func _title(text: String) -> void:
	draw_set_transform(Vector2.ZERO)
	draw_string_outline(title_font(), Vector2(0, 34), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, 8, INK)
	draw_string(title_font(), Vector2(0, 34), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, PAPER)


## A wooden sign that can be pressed.
func _sign(what: String, id: String, text: String, at: Vector2, from_right := false, big := false) -> void:
	draw_set_transform(Vector2.ZERO)
	var letters := 24 if big else 17
	var wide := text_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x + 28.0
	var box := Rect2((at - Vector2(wide if from_right else 0.0, 0)).floor(), Vector2(ceilf(wide), letters + 14.0))
	var over: bool = _over.get("what", "") == what and _over.id == id
	var wood := Color("#a27044") if over else Color("#8a5c37")
	draw_rect(box.grow(3), INK)
	draw_rect(box, wood)
	for i in 3:
		draw_rect(Rect2(box.position + Vector2(4, 5 + i * box.size.y * 0.32), Vector2(box.size.x * (0.9 - 0.2 * i), 1)), wood.darkened(0.2))
	draw_rect(Rect2(box.position, Vector2(box.size.x, 2)), wood.lightened(0.18))
	draw_string_outline(text_font(), box.position + Vector2(14, letters + 3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, 5, INK)
	draw_string(text_font(), box.position + Vector2(14, letters + 3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, PAPER)
	_hits.append({"box": box, "what": what, "id": id})


func _body_face(id: String) -> Dictionary:
	var b: Dictionary = creatures.bodies.get(id, creatures.animals.get(id, {}))
	var kind := creatures.make(id, [])
	return {"id": "body_" + id, "name": b.name, "text": str(b.get("text", "")), "color": kind.paint.main, "label": "Body" if creatures.bodies.has(id) else "Animal",
		"corner": "Draw %d, play %d" % [creatures.draws_of(id), creatures.plays_of(id)], "rule": WGCreatures.describe(kind)}


func _card_face(id: String) -> Dictionary:
	var face: Dictionary = creatures.cards[id].duplicate()
	face.label = "Creature card"
	face.corner = WGCreatures.SLOT_NAMES[face.slot]
	return face


func _draw_card(face: Dictionary, middle: Vector2, angle: float, px: float, what: String, id: String, glow := 0.0) -> void:
	if glow > 0.0:
		_glow(middle, px, 1.0, glow)
	_place(middle, angle, px, 1.0)
	_draw_face(face)
	draw_set_transform(Vector2.ZERO)
	if what != "":
		_hits.append({"box": Rect2(middle - CARD * px * 0.5, CARD * px), "what": what, "id": id})


func _draw_bodies() -> void:
	var all := _choices()
	var some := all.slice(_bodies_from, _bodies_from + 6)
	var across := 6 if size.x > size.y * 1.9 else 3
	var rows := ceili(some.size() / float(across))
	var room := Vector2(size.x - 40.0, size.y - 110.0)
	var px := minf(room.x / (across * (CARD.x + 12.0)), room.y / (rows * (CARD.y + 12.0)))
	for i in some.size():
		var row := i / across
		var count := mini(across, some.size() - row * across)
		var at := Vector2(size.x * 0.5 + (i % across - (count - 1) * 0.5) * (CARD.x + 12.0) * px, 52.0 + room.y * 0.5 + (row - (rows - 1) * 0.5) * (CARD.y + 12.0) * px)
		var over: bool = _over.get("what", "") == "body" and _over.id == some[i]
		_draw_card(_body_face(some[i]), at - Vector2(0, 5.0 if over else 0.0), 0.0, px, "body", some[i], 0.9 if over else 0.0)
	if all.size() > 6:
		_sign("more", "", "More to try", Vector2(size.x * 0.5 - 60.0, size.y - 42.0))


func _draw_table() -> void:
	var box := _table()
	var shrink := maxi(roundi(size.x / 480.0), 2)
	var fits := Vector2i(maxi(int(box.size.x) / shrink, 16), maxi(int(box.size.y) / shrink, 16))
	if _viewport.size != fits:
		_viewport.size = fits
	draw_rect(box.grow(5), INK)
	draw_rect(box.grow(3), Color("#7a8178"))
	draw_rect(box.grow(1), INK)
	draw_texture_rect(_viewport.get_texture(), box, false)
	if _multi.instance_count == 0 or _task >= 0 and _model_key == "":
		_text_line("Sculpting...", box.position + Vector2(0, box.size.y * 0.5), box.size.x, 24, PAPER)
	if _held != "" and _moved:
		draw_rect(box, Color(GLOW, 0.9), false, 4.0)


## Name and traits on a sheet of paper, right of the creature.
func _draw_sheet() -> void:
	var box := _table()
	var at := Rect2(box.end.x + 18.0, box.position.y, size.x - box.end.x - 34.0, box.size.y)
	if at.size.x < 90.0 or _made.is_empty():
		return
	draw_rect(at.grow(2), INK)
	draw_rect(at, PAPER)
	var letters := clampi(int(at.size.x / 13.0), 13, 22)
	var y := at.position.y + 8.0
	y += _wrapped(_made.name, title_font(), letters + 3, Vector2(at.position.x + 10.0, y), at.size.x - 20.0, INK) + 6.0
	y += _wrapped(WGCreatures.describe(_made), text_font(), letters, Vector2(at.position.x + 10.0, y), at.size.x - 20.0, RULE) + 8.0
	for t in [["Speed", "speed"], ["Strength", "strength"], ["Toughness", "toughness"], ["Sight", "sight"], ["Stealth", "stealth"]]:
		if y + letters + 4.0 > at.end.y - letters * 2.6:
			break
		draw_string(text_font(), Vector2(at.position.x + 10.0, y + letters), t[0], HORIZONTAL_ALIGNMENT_LEFT, -1, letters, INK)
		var bar := Rect2(at.position.x + 10.0 + letters * 4.8, y + letters * 0.35, at.size.x - 22.0 - letters * 4.8, letters * 0.6)
		draw_rect(bar, PAPER_SHADE)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(_made.traits[t[1]] / 3.0, 0.03, 1.0), bar.size.y)), Color("#5fa33a").lerp(RULE, clampf(1.2 - _made.traits[t[1]], 0.0, 1.0)))
		draw_rect(Rect2(bar.position + Vector2(bar.size.x / 3.0, -2), Vector2(1, bar.size.y + 4)), INK)
		y += letters + 5.0
	draw_string(text_font(), Vector2(at.position.x + 10.0, at.end.y - letters * 1.6), "Size %.1f m" % _made.size, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, INK)
	draw_string(text_font(), Vector2(at.position.x + 10.0, at.end.y - letters * 0.5), "Herds of %d to %d" % _made.herd, HORIZONTAL_ALIGNMENT_LEFT, at.size.x - 14.0, letters, INK)


func _wrapped(text: String, font: Font, letters: int, at: Vector2, wide: float, color: Color) -> float:
	var p := TextParagraph.new()
	p.width = wide
	p.add_string(text, font, letters)
	p.draw(get_canvas_item(), at, color)
	return p.get_size().y


## The cards on the creature, with an empty frame for each that may still be played, left of it.
func _draw_played() -> void:
	var box := _table()
	var n := _n()
	var plays := maxi(creatures.plays_of(n.body), n.cards.size())
	var room := Vector2(box.position.x - 36.0, box.size.y)
	var px := minf(room.x / CARD.x, room.y / (CARD.y * (1.0 + 0.42 * (plays - 1))) if plays > 1 else room.y / CARD.y)
	for i in plays:
		var at := Vector2(room.x * 0.5 + 16.0, box.position.y + CARD.y * px * (0.5 + 0.42 * i))
		if i < n.cards.size():
			_draw_card(_card_face(n.cards[i]), at, 0.0, px, "played", n.cards[i])
		else:
			var hole := Rect2(at - CARD * px * 0.5, CARD * px)
			draw_rect(hole, STONE.darkened(0.35))
			draw_rect(hole, STONE_LIGHT, false, 2.0)
	if creatures.plays_left(player) == 0 or n.hand.all(func(id): return creatures.refusal(player, id) != ""):
		_sign("go", "", "Done" if player < 0 else "Let it loose!", Vector2(box.end.x - 12.0, box.end.y - 50.0), true, true)
	_sign("other", "", "Another body", Vector2(16.0, 10.0))
	if player < 0:
		_sign("again", "", "New cards", Vector2(142.0, 10.0))


func _draw_hand() -> void:
	var hand: Array = _n().hand
	var px := _hand_px()
	var step := minf(CARD.x * px + 8.0, (size.x - 40.0 - CARD.x * px) / maxf(hand.size() - 1.0, 1.0))
	var line := size.y - CARD.y * px * 0.5 - 8.0
	var top := -1
	for i in hand.size():
		if hand[i] == _held or (_held == "" and _over.get("what", "") == "hand" and _over.id == hand[i]):
			top = i
	for k in hand.size() + (1 if top >= 0 else 0):
		if k == top:
			continue
		var i := top if k == hand.size() else k
		var off := i - (hand.size() - 1) * 0.5
		var at := Vector2(size.x * 0.5 + off * step, line + absf(off) * absf(off) * 1.2)
		var turn := off * 0.012
		var came := clampf((_time - i * BETWEEN) / DEALT, 0.0, 1.0)
		if came <= 0.0:
			continue
		var refused := creatures.refusal(player, hand[i]) != ""
		if i == top and _held != "" and _moved:
			at = _mouse
			turn = 0.0
		elif i == top:
			at.y -= CARD.y * px * 0.10
			turn = 0.0
		if came < 1.0:
			# From the deck on the right, turning over on the way.
			at = Vector2(size.x + CARD.x * px, line).lerp(at, _ease(came))
			_place(at, turn, px, absf(cos((1.0 - came) * PI)))
			if came < 0.5:
				_draw_back()
			else:
				_draw_face(_card_face(hand[i]))
			draw_set_transform(Vector2.ZERO)
			continue
		_draw_card(_card_face(hand[i]), at, turn, px * (1.12 if i == top else 1.0), "hand", hand[i], 0.9 if i == top and not refused else 0.0)
		if refused:
			_place(at, turn, px * (1.12 if i == top else 1.0), 1.0)
			draw_rect(Rect2(Vector2.ZERO, CARD), Color(STONE, 0.5))
			draw_set_transform(Vector2.ZERO)
