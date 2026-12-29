@tool
class_name WGCreatureHud
extends WGDeckHud
## Where a player makes the creature their nation starts with: choose a body, draw a hand, play some of
## it on the body and let the creature go. Put one on each player's HUD and call choose().
##
## Cards are played by clicking them or by dropping them on the creature. A played card can be taken
## back until the creature is let go. The creature itself can be turned, poked, and pulled into shape by
## its handles. In practice every card is there to pick, in a book with a page for each part of the body.

signal closed

const STONE := Color("#2b2e2b")
const STONE_LIGHT := Color("#4a4f4a")
const DEALT := 0.4
const BETWEEN := 0.13
const FINE := 58
## Detail while a hand pulls at the creature, so it keeps up.
const ROUGH := 26
const TABS := 34.0
## Where on the body a card of each slot goes, best place first.
const PLACES := {"size": ["middle"], "skin": ["middle"], "head": ["head"], "back": ["back"], "limbs": ["legs", "wings", "belly"], "tail": ["tail", "middle"],
	"element": ["middle"], "mind": ["face", "head"]}

var creatures: WGCreatures
var player := 0
## The nation that may get the practice creature, or -1.
var heir := -1
## How the last choice ended: "" (left), "done", "spawn" or "give".
var outcome := ""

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
var _hands_on := true
var _book := true
var _page := 0
var _spots := {}
var _pulling := ""
var _pull_from := 1.0
var _turning := false
var _pitch := 0.0
var _zoom := 1.0
var _idle := 10.0
var _lively := 0.0
var _stride := 0.0
var _saying := ""
var _say_left := 0.0
var _said := 0
## Cards on their way into the creature: { id, from, age }, and puffs of dust where they land: { spot, age }.
var _flying: Array[Dictionary] = []
var _puffs: Array[Dictionary] = []
var _base: MultiMesh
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
	_base = MultiMesh.new()
	_base.transform_format = MultiMesh.TRANSFORM_3D
	_base.use_colors = true
	_base.use_custom_data = true
	_base.mesh = _turntable()
	_base.instance_count = 1
	_base.visible_instance_count = 0
	_base.set_instance_color(0, Color.WHITE)
	var under := MultiMeshInstance3D.new()
	under.multimesh = _base
	under.material_override = _look
	under.custom_aabb = node.custom_aabb
	_viewport.add_child(under)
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


## A round of old planks that the creature stands on.
static func _turntable() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.cone(Vector3(0, -0.13, 0), 1.0, 0.98, 0.12, Color("#6e472a"), 22)
	for i in 7:
		var x := -0.84 + i * 0.28
		var half := sqrt(maxf(0.97 - pow(absf(x) + 0.12, 2.0), 0.01))
		var tone := Color("#a27044").darkened(0.16 * WGHash.unit(61, i))
		m.quad(Vector3(x - 0.132, -0.006, -half), Vector3(x + 0.132, -0.006, -half), Vector3(x + 0.132, -0.006, half), Vector3(x - 0.132, -0.006, half), tone, Vector3.UP)
	return m.mesh()


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Lets a player make their creature. Returns when it is let go, or when the player leaves early.
func choose(with: WGCreatures, who: int) -> void:
	creatures = with
	player = who
	outcome = ""
	_message = ""
	_held = ""
	_over = {}
	_pulling = ""
	_turning = false
	_pitch = 0.0
	_zoom = 1.0
	_say_left = 0.0
	_flying.clear()
	_puffs.clear()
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
	_spots = WGCreatureMesh.spots(_made) if _made else {}
	queue_redraw()


## Practice leafs through the book instead of holding a hand.
func _reads() -> bool:
	return player < 0 and _book


## The cards on show at the bottom.
func _shown() -> Array:
	return creatures.book(WGCreatures.SLOTS[_page]) if _reads() else _n().hand


## Lets the creature say something out loud.
func _speak(kind: String) -> void:
	var some: Array = creatures.lines.get(kind, [])
	if some.is_empty():
		return
	_said += 1
	_saying = str(some[_said % some.size()])
	_say_left = 3.6


## The place on the body for a slot, as a key of _spots.
func _place_for(slot: String) -> String:
	for key: String in PLACES[slot]:
		if _spots.has(key):
			return key
	return "middle"


## Where a point of the creature is on the screen.
func _on_screen(spot: Vector3) -> Vector2:
	if _multi.instance_count == 0:
		return _table().get_center()
	var box := _table()
	return box.position + _camera.unproject_position(_multi.get_instance_transform(0) * spot) * box.size / Vector2(_viewport.size)


## The parts that can be pulled, with their places on the screen.
func _handles() -> Dictionary:
	var out := {}
	if _hands_on and _model_key != "" and _n().body != "" and not _n().done:
		for what in WGCreatures.PULLS:
			if _spots.has(what):
				out[what] = _on_screen(_spots[what])
	return out


func _handle_at(at: Vector2) -> String:
	var best := ""
	var reach := 17.0
	var all := _handles()
	for what: String in all:
		if at.distance_to(all[what]) < reach:
			reach = at.distance_to(all[what])
			best = what
	return best


## Which part of the creature is nearest to a place on the screen.
func _part_at(at: Vector2) -> String:
	var best := "belly"
	var reach := INF
	for what: String in _spots:
		if what != "middle":
			var far := at.distance_to(_on_screen(_spots[what]))
			if far < reach:
				reach = far
				best = what
	return "head" if best == "face" else best


func _poke(what: String) -> void:
	_speak("poke_" + what)
	_bounce = 0.8
	_lively = 1.0
	_puffs.append({"spot": what, "age": 0.0})


func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	_time += delta
	_wait = maxf(_wait - delta, 0.0)
	_idle += delta
	_say_left = maxf(_say_left - delta, 0.0)
	_lively = maxf(_lively - delta * 0.7, 0.0)
	_stride += delta * (0.35 + 0.9 * _lively)
	# It turns by itself until somebody takes hold of it, and again a while after.
	_yaw += delta * 0.45 * smoothstep(5.0, 8.0, _idle)
	_bounce = maxf(_bounce - delta * 2.2, 0.0)
	for list: Array in [_flying, _puffs]:
		for one: Dictionary in list.duplicate():
			one.age += delta
			if one.age > 0.55:
				list.erase(one)
				if one.has("id") and creatures.cards.has(one.id):
					_puffs.append({"spot": _place_for(creatures.cards[one.id].slot), "age": 0.0})
	_look.set_shader_parameter("clock", _time)
	var wanted: String = _made.key + ("~" if _pulling != "" else "") if _made else _model_key
	if wanted != _model_key and _task < 0:
		_task_key = wanted
		_task = WorkerThreadPool.add_task(_sculpt.bind(_made, ROUGH if _pulling != "" else FINE))
	if _multi.instance_count > 0:
		_aim_box = AABB(_aim_box.position.lerp(_box.position, 1.0 - exp(-delta * 6.0)), _aim_box.size.lerp(_box.size, 1.0 - exp(-delta * 6.0)))
		# It lands on the table with a squash.
		var squash := 1.0 + sin(_bounce * PI * 3.0) * 0.16 * _bounce
		_multi.set_instance_transform(0, Transform3D(Basis(Vector3.UP, _yaw).scaled(Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash)))))
		var flying: bool = _made and _made.shape.wings != "none"
		_multi.set_instance_custom_data(0, Color(fposmod(_stride, 64.0), 0.25 + 0.6 * _lively, 0.12 if flying else 0.0, 0.3))
		var round: float = maxf(_aim_box.size.x if not flying else 0.0, _aim_box.size.z) * 0.56
		_base.visible_instance_count = 1
		_base.set_instance_transform(0, Transform3D(Basis(Vector3.UP, _yaw).scaled(Vector3(round, 1.0, round)), Vector3.ZERO))
		var middle := _aim_box.get_center()
		var wide := Vector2(_aim_box.size.x, _aim_box.size.z).length() * 0.5
		var shape := float(_viewport.size.x) / _viewport.size.y
		var away := maxf(_aim_box.size.y * 0.5 + wide * 0.30, wide * 0.92 / shape) / tan(deg_to_rad(13.0)) * 0.98 + wide * 0.15
		# A giant fills the frame and a small one looks lost in it.
		away *= clampf(pow(2.4 / _made.size, 0.35), 0.8, 1.6) if _made else 1.0
		away *= _zoom
		_camera.position = Vector3(0, middle.y, 0) + Vector3(0, sin(0.24 + _pitch), cos(0.24 + _pitch)) * away
		_camera.look_at(Vector3(0, middle.y, 0))
	queue_redraw()


func _sculpt(spec: Dictionary, fine: int) -> void:
	_arrays = WGCreatureMesh.arrays(spec, fine)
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
		_bounce = 1.0
		_lively = 1.0
		if _hands_on and _n().body != "" and _say_left <= 0.0:
			_speak("born")
	_model_key = _task_key


## True once the creature on the table is the one that was chosen.
func settled() -> bool:
	return _task < 0 and (_made.is_empty() or _made.key == _model_key) and _time > (_shown().size() + 1) * BETWEEN + DEALT


# --- Mouse and keys ------------------------------------------------------------------------

func _has_point(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(point)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = event.position
		_moved = _moved or _mouse.distance_to(_grab) > 8.0
		if _pulling != "":
			_pull_to(_mouse)
		elif _turning:
			_idle = 0.0
			_yaw += event.relative.x * 0.011
			_pitch = clampf(_pitch + event.relative.y * 0.006, -0.2, 0.9)
		else:
			_over = _hit(_mouse)
			if _over.is_empty():
				var handle := _handle_at(_mouse)
				if handle != "":
					_over = {"what": "handle", "id": handle}
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if _hands_on and _n().body != "" and _table().has_point(event.position):
			_zoom = clampf(_zoom * (0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.9), 0.45, 1.6)
		elif _reads():
			_turn_page(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse = event.position
		if event.pressed:
			_grab = _mouse
			_moved = false
			var on := _hit(_mouse)
			_held = on.id if on.get("what", "") == "hand" else ""
			_over = on
			if on.is_empty() and _hands_on and _n().body != "" and _table().has_point(_mouse):
				_idle = 0.0
				_pulling = _handle_at(_mouse)
				_turning = _pulling == ""
				if _pulling != "":
					_pull_from = _n().get("pulled", {}).get(_pulling, 1.0)
		elif _pulling != "" or _turning:
			var what := _pulling if _pulling != "" else _part_at(_mouse)
			_pulling = ""
			_turning = false
			_idle = 0.0
			if not _moved:
				_poke(what)
			elif _n().get("pulled", {}).get(what, 1.0) != _pull_from:
				_speak("pull")
				_bounce = 0.6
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
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT, KEY_RIGHT] and _reads():
		_turn_page(-1 if event.keycode == KEY_LEFT else 1)
	else:
		return
	accept_event()
	queue_redraw()


func _turn_page(by: int) -> void:
	press("page", WGCreatures.SLOTS[posmod(_page + by, WGCreatures.SLOTS.size())])


## A handle pulled away from the middle of the body makes its part larger, pushed towards it smaller.
func _pull_to(at: Vector2) -> void:
	var out := (_on_screen(_spots[_pulling]) - _on_screen(_spots.middle)).normalized()
	if out == Vector2.ZERO:
		out = Vector2.DOWN
	creatures.pull(player, _pulling, _pull_from + (at - _grab).dot(out) / (_table().size.y * 0.32))
	_refresh()


func _hit(at: Vector2) -> Dictionary:
	for i in range(_hits.size() - 1, -1, -1):
		if _hits[i].box.has_point(at):
			return {"what": _hits[i].what, "id": _hits[i].id}
	return {}


## Does what a click on something does: "body", "more", "hand", "played",
## "other", "go", "again", "page", "book", "surprise", "straighten", "give" or "leave".
func press(what: String, id := "") -> void:
	_message = ""
	match what:
		"body":
			if creatures.choose_body(player, id):
				_time = 0.0
				_say_left = 0.0
				_multi.instance_count = 0
		"more":
			_bodies_from = (_bodies_from + 6) % _choices().size()
		"hand":
			if _reads() and _n().cards.has(id):
				# It is on the creature already.
				press("played", id)
				return
			var refusal := "" if _reads() else creatures.refusal(player, id)
			if refusal == "":
				if _reads():
					creatures.take(id)
				else:
					creatures.play(player, id)
				_speak("card_" + creatures.cards[id].slot)
				_flying.append({"id": id, "from": _mouse, "age": 0.0})
				_bounce = 1.0
				_lively = 1.0
			_message = refusal
		"played":
			creatures.take_back(player, id)
			if _reads():
				_n().hand.erase(id)
			_speak("take_back")
			_bounce = 0.7
		"page":
			_page = WGCreatures.SLOTS.find(id)
			_time = 0.0
		"book":
			_book = not _book
			if not _book:
				creatures.choose_body(player, _n().body)
			_time = 0.0
		"surprise":
			creatures.surprise()
			_bounce = 1.0
			_lively = 1.0
			_speak("born")
		"straighten":
			_n().pulled = {}
			_bounce = 0.6
		"give":
			outcome = "give"
			_leave()
			return
		"other":
			creatures.reset(player)
			_multi.instance_count = 0
			_model_key = ""
		"again":
			creatures.choose_body(player, _n().body)
			_time = 0.0
		"go":
			if player < 0 or creatures.finish(player):
				outcome = "spawn" if player < 0 else "done"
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
	var high := size.y - _hand_height() - 58.0 - (TABS if _reads() else 0.0)
	var wide := minf(size.x * 0.52, high * 1.9)
	return Rect2(Vector2(size.x * 0.5 - wide * 0.5, 46.0), Vector2(wide, high)).abs()


func _hand_px() -> float:
	var n := 7 if _reads() else maxi(_n().hand.size() + _n().cards.size(), 7)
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
		if _reads():
			_title("Practice")
		else:
			_title(("Play %d more" % left if player < 0 else "%s plays %d more" % [who, left]) if left > 0 else ("All cards played" if player < 0 else "%s is ready" % who))
		_draw_table()
		_draw_sheet()
		_draw_played()
		if _reads():
			_draw_book()
		_draw_hand()
		_draw_flying()
	_sign("leave", "", "Close" if _n().body == "" else "Leave for now", Vector2(size.x - 16.0, 10.0), true)
	if _message != "":
		draw_set_transform(Vector2.ZERO)
		_text_line(_message, Vector2(0, size.y - _hand_height() - 24.0 - (TABS if _reads() else 0.0)), size.x, 22, Color("#ffd9a0"))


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
func _sign(what: String, id: String, text: String, at: Vector2, from_right := false, big := false, lit := false) -> float:
	draw_set_transform(Vector2.ZERO)
	var letters := 24 if big else 17
	var wide := text_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x + 28.0
	var box := Rect2((at - Vector2(wide if from_right else 0.0, 0)).floor(), Vector2(ceilf(wide), letters + 14.0))
	var over: bool = _over.get("what", "") == what and _over.id == id
	var wood := Color("#c49a62") if lit else (Color("#a27044") if over else Color("#8a5c37"))
	draw_rect(box.grow(3), INK)
	draw_rect(box, wood)
	for i in 3:
		draw_rect(Rect2(box.position + Vector2(4, 5 + i * box.size.y * 0.32), Vector2(box.size.x * (0.9 - 0.2 * i), 1)), wood.darkened(0.2))
	draw_rect(Rect2(box.position, Vector2(box.size.x, 2)), wood.lightened(0.18))
	draw_string_outline(text_font(), box.position + Vector2(14, letters + 3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, 5, INK)
	draw_string(text_font(), box.position + Vector2(14, letters + 3), text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, PAPER)
	_hits.append({"box": box, "what": what, "id": id})
	return box.size.x + 10.0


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
		return
	if _held != "" and _moved:
		# Show where the card will go.
		draw_rect(box, Color(GLOW, 0.9), false, 4.0)
		var to := _on_screen(_spots[_place_for(creatures.cards[_held].slot)])
		for i in 3:
			draw_arc(to, 15.0 + i * 11.0 + sin(_time * 6.0 - i) * 3.0, 0, TAU, 26, Color(GLOW.lightened(0.3), 0.95 - 0.25 * i), 3.0)
	else:
		_draw_handles()
	for puff in _puffs:
		_draw_puff(_on_screen(_spots.get(puff.spot, _spots.middle)), puff.age / 0.55)
	if _say_left > 0.0:
		_draw_words(box)


## Brass pins on the parts that can be pulled. They keep out of sight until the mouse comes near.
func _draw_handles() -> void:
	var near := _table().has_point(_mouse)
	var all := _handles()
	for what: String in all:
		var on: bool = _pulling == what or (_over.get("what", "") == "handle" and _over.id == what)
		var show: float = 1.0 if on or _pulling != "" else (clampf(1.4 - all[what].distance_to(_mouse) / (size.y * 0.35), 0.35, 1.0) if near else 0.3)
		var at: Vector2 = all[what].floor()
		var r := 9.0 if on else 6.0
		draw_circle(at, r + 3.0, Color(INK, show))
		draw_circle(at, r, Color(Color("#f0c763") if on else Color("#cf9a3e"), show))
		draw_circle(at - Vector2(r, r) * 0.3, r * 0.3, Color(1, 1, 0.9, show))
		if on:
			var amount: float = _n().get("pulled", {}).get(what, 1.0)
			_text_line("%s %d%%" % [what.capitalize(), roundi(amount * 100.0)], at + Vector2(-80, -18), 160.0, 18, PAPER)


## Dust, as a hand would draw it.
func _draw_puff(at: Vector2, t: float) -> void:
	for i in 9:
		var way := Vector2.from_angle(i * TAU / 9.0 + 0.3)
		var p := (at + way * (14.0 + 46.0 * sqrt(t)) * (0.8 + 0.4 * WGHash.unit(62, i))).floor()
		var r := (9.0 - 3.0 * (i % 2)) * (1.0 - t)
		draw_circle(p, r + 2.0, INK)
		draw_circle(p, r, PAPER if i % 3 else PAPER_SHADE)


## What it says, in a bubble beside its head.
func _draw_words(box: Rect2) -> void:
	var letters := clampi(int(size.y / 40.0), 15, 26)
	var wide := minf(box.size.x * 0.36, letters * 13.0)
	var high := text_font().get_multiline_string_size(_saying, HORIZONTAL_ALIGNMENT_LEFT, wide, letters).y
	var mouth := _on_screen(_spots.get("face", _spots.middle))
	# On the side with more room.
	var right := mouth.x < box.get_center().x
	var at := Vector2(box.end.x - wide - 40.0 if right else box.position.x + 16.0, box.position.y + 14.0)
	var bubble := Rect2(at, Vector2(wide + 24.0, high + 18.0))
	var foot := Vector2(clampf(mouth.x, bubble.position.x + 20.0, bubble.end.x - 20.0), bubble.end.y)
	var tip := foot.lerp(mouth, 0.45)
	if tip.y < foot.y + 8.0:
		tip = foot + Vector2(0, 14)
	draw_rect(bubble.grow(3), INK)
	draw_colored_polygon(PackedVector2Array([foot + Vector2(-14, 0), foot + Vector2(14, 0), tip + Vector2(0, 6)]), INK)
	draw_rect(bubble, PAPER)
	draw_colored_polygon(PackedVector2Array([foot + Vector2(-9, -2), foot + Vector2(9, -2), tip]), PAPER)
	_wrapped(_saying, text_font(), letters, bubble.position + Vector2(12, 8), wide + 4.0, INK)


## Played cards shrink into the part they change.
func _draw_flying() -> void:
	for f in _flying:
		var t: float = f.age / 0.55
		var to := _on_screen(_spots[_place_for(creatures.cards[f.id].slot)])
		_draw_card(_card_face(f.id), f.from.lerp(to, _ease(t)), t * 0.8, _hand_px() * lerpf(1.0, 0.12, t * t), "", "")


## The open book behind the cards, with a tab for each part of the body.
func _draw_book() -> void:
	var top := size.y - _hand_height() - 4.0
	draw_rect(Rect2(14, top, size.x - 28, size.y - top), INK)
	draw_rect(Rect2(17, top + 3, size.x - 34, size.y - top), Color("#6e472a"))
	draw_rect(Rect2(26, top + 8, size.x - 52, size.y - top), Color("#dcc79c"))
	draw_rect(Rect2(size.x * 0.5 - 1, top + 8, 2, size.y - top), Color("#b59a6a"))
	for i in 3:
		draw_rect(Rect2(26, top + 8 + i * 3, size.x - 52, 1), Color("#c9b283"))
	var wide := 0.0
	for slot in WGCreatures.SLOTS:
		wide += text_font().get_string_size(WGCreatures.SLOT_NAMES[slot], HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 38.0
	var at := Vector2(maxf((size.x - wide) * 0.5, 20.0), top - 30.0)
	for i in WGCreatures.SLOTS.size():
		var slot := WGCreatures.SLOTS[i]
		at.x += _sign("page", slot, WGCreatures.SLOT_NAMES[slot], at, false, false, i == _page)
		if _n().cards.any(func(id): return creatures.cards[id].slot == slot):
			draw_circle(at - Vector2(16, -2), 6.0, INK)
			draw_circle(at - Vector2(16, -2), 4.0, GLOW.lightened(0.2))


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
	var plays: int = mini(n.cards.size() + 1, WGCreatures.SLOTS.size()) if _reads() else maxi(creatures.plays_of(n.body), n.cards.size())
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
	if player < 0 or creatures.plays_left(player) == 0 or n.hand.all(func(id): return creatures.refusal(player, id) != ""):
		_sign("go", "", "Set it loose!" if player < 0 else "Let it loose!", Vector2(box.end.x - 12.0, box.end.y - 50.0), true, true)
	var x := 16.0
	x += _sign("other", "", "Another body", Vector2(x, 10.0))
	if player < 0:
		x += _sign("book", "", "Draw a hand" if _book else "Card book", Vector2(x, 10.0))
		if not _book:
			_sign("again", "", "New cards", Vector2(x, 10.0))
		if heir >= 0 and not creatures.nations[heir].done:
			_sign("give", "", "Give to nation %d" % (heir + 1), Vector2(size.x - 160.0, 10.0), true)
	var low := Vector2(box.position.x + 12.0, box.end.y - 40.0)
	if _reads():
		low.x += _sign("surprise", "", "Surprise me", low)
	if not n.get("pulled", {}).is_empty():
		_sign("straighten", "", "Straighten out", low)


func _draw_hand() -> void:
	var hand := _shown()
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
		var refused := not _reads() and creatures.refusal(player, hand[i]) != ""
		var worn: bool = _reads() and _n().cards.has(hand[i])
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
		_draw_card(_card_face(hand[i]), at, turn, px * (1.12 if i == top else 1.0), "hand", hand[i], 0.9 if (i == top or worn) and not refused else 0.0)
		if refused:
			_place(at, turn, px * (1.12 if i == top else 1.0), 1.0)
			draw_rect(Rect2(Vector2.ZERO, CARD), Color(STONE, 0.5))
			draw_set_transform(Vector2.ZERO)
