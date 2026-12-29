@tool
class_name WGDragonHud
extends WGCreatureHud
## Where a nation talks to the dragon. Put one on each player's HUD and call talk().

const HEAD_FINE := 84
const CREAM_EDGE := Color("#dcc79c")

var dragon: WGDragon

var _says := ""
var _shake := 0.0
var _nod := 0.0
var _shown_letters := 0.0
var _head := Vector3(0, 1.1, -1.1)


func _init() -> void:
	super()
	_hands_on = false


## Lets a player talk to the dragon. Returns when they leave.
func talk(with: WGDragon, looks: WGCreatures, who: int) -> void:
	dragon = with
	_say(dragon.welcome(who))
	await choose(looks, who)


func _refresh() -> void:
	if _made.is_empty() or _made.get("base", "") != "dragon":
		_made = creatures.make("dragon", [])
	queue_redraw()


func _say(text: String) -> void:
	_says = text
	_shown_letters = 0.0


func settled() -> bool:
	return _task < 0 and _model_key != ""


func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	_time += delta
	_shake = maxf(_shake - delta * 1.4, 0.0)
	_nod = maxf(_nod - delta * 1.2, 0.0)
	_shown_letters += delta * 48.0
	_look.set_shader_parameter("clock", _time * 0.6)
	if _made and _model_key == "" and _task < 0:
		_task_key = "dragon"
		_task = WorkerThreadPool.add_task(_sculpt.bind(_made, HEAD_FINE))
	if _multi.instance_count > 0:
		# It looks at whoever moves the mouse, without much interest.
		var toward := (_mouse / size.max(Vector2.ONE) - Vector2(0.5, 0.5)).limit_length(0.7)
		var turn := PI - 0.42 + toward.x * 0.25 + sin(_time * 0.4) * 0.03
		var lean := Basis(Vector3.RIGHT, toward.y * 0.08 + sin(_nod * TAU * 2.0) * 0.06 * _nod)
		var at := Vector3(sin(_time * 47.0), cos(_time * 53.0), 0) * 0.012 * _shake
		_multi.set_instance_transform(0, Transform3D(lean * Basis(Vector3.UP, turn), at))
		_multi.set_instance_custom_data(0, Color(0.0, 0.0, -0.8, 0.3))
		var spot := Basis(Vector3.UP, PI - 0.42) * _head
		var shape := float(_viewport.size.x) / _viewport.size.y
		var away := 1.75 * maxf(1.0, 1.15 / shape)
		_camera.position = spot + Vector3(0, 0.06, away)
		_camera.look_at(spot + Vector3(0, 0.02, 0))
	queue_redraw()


func _sculpt(spec: Dictionary, _fine: int) -> void:
	_arrays = WGCreatureMesh.arrays(spec, HEAD_FINE)
	_on_sculpted.call_deferred()


## Does what a click on a sign does: one of WGDragon.options(), or "leave".
func press(what: String, id := "") -> void:
	if what == "leave":
		_leave()
		return
	if what != "say":
		return
	var before: float = dragon.nations[player].attitude
	var answer := dragon.act(player, id)
	if answer != "":
		_say(answer)
	var change: float = dragon.nations[player].attitude - before
	_shake = 1.0 if change < -2.5 else 0.0
	_nod = 1.0 if change > 2.5 else 0.0
	queue_redraw()


# --- Drawing -------------------------------------------------------------------------------

func _table() -> Rect2:
	return Rect2(20, 54, size.x * 0.5 - 20.0, size.y - 74.0)


func _draw() -> void:
	_hits.clear()
	if dragon == null or creatures == null:
		return
	_draw_room()
	_title(dragon.data.name)
	_draw_table()
	var x := size.x * 0.5 + 34.0
	var wide := size.x - x - 22.0
	var letters := clampi(int(size.y / 30.0), 15, 26)
	var y := _draw_bubble(Rect2(x, 58, wide, 0), letters) + 16.0
	y = _draw_standing(Rect2(x, y, wide, 0), letters) + 14.0
	_draw_answers(Rect2(x, y, wide, size.y - y - 12.0))
	_sign("leave", "", "Leave", Vector2(size.x - 16.0, 10.0), true)


## A speech bubble with its tail toward the dragon. Returns where it ends.
func _draw_bubble(at: Rect2, letters: int) -> float:
	var font := text_font()
	var high := font.get_multiline_string_size(_says, HORIZONTAL_ALIGNMENT_LEFT, at.size.x - 28.0, letters + 3).y + 24.0
	var box := Rect2(at.position, Vector2(at.size.x, high))
	var tail := PackedVector2Array([Vector2(box.position.x + 2, box.position.y + high * 0.35), Vector2(box.position.x - 34, box.position.y + high * 0.5 + 10), Vector2(box.position.x + 2, box.position.y + high * 0.35 + 24)])
	draw_rect(box.grow(3), INK)
	draw_colored_polygon(tail, PAPER)
	draw_polyline(tail, INK, 3.0)
	draw_rect(box, PAPER)
	draw_rect(Rect2(box.position.x, box.end.y - 4, box.size.x, 4), CREAM_EDGE)
	_wrapped(_says.left(int(_shown_letters)), font, letters + 3, box.position + Vector2(14, 10), box.size.x - 28.0, INK)
	return box.end.y


## What it thinks of the nation, the treaty, the bill and what there is to give.
func _draw_standing(at: Rect2, letters: int) -> float:
	var n := dragon.nations[player]
	var y := at.position.y + letters
	var font := text_font()
	draw_string(font, Vector2(at.position.x, y), "Nation %d.  %s.  %s." % [player + 1, WGDragon.MOOD_NAMES[dragon.mood(player)], WGDragon.TREATY_NAMES[n.treaty]], HORIZONTAL_ALIGNMENT_LEFT, at.size.x, letters, PAPER)
	y += 8.0
	var bar := Rect2(at.position.x, y, at.size.x, 12)
	draw_rect(bar.grow(2), INK)
	for i in 5:
		var tone: Color = [Color("#a8321f"), Color("#b5603c"), Color("#7a8178"), Color("#6f9a45"), Color("#5fa33a")][i]
		var edges := [-100.0, -45.0, -12.0, 20.0, 60.0, 100.0]
		draw_rect(Rect2(bar.position.x + bar.size.x * (edges[i] + 100.0) / 200.0, y, bar.size.x * (edges[i + 1] - edges[i]) / 200.0, 12), tone)
	var mark: float = bar.position.x + bar.size.x * (n.attitude + 100.0) / 200.0
	draw_colored_polygon(PackedVector2Array([Vector2(mark - 8, y - 6), Vector2(mark + 8, y - 6), Vector2(mark, y + 9)]), INK)
	draw_colored_polygon(PackedVector2Array([Vector2(mark - 5, y - 4), Vector2(mark + 5, y - 4), Vector2(mark, y + 5)]), GLOW.lightened(0.4))
	y += 14.0 + letters + 6.0
	var stock: Dictionary = dragon._stock(player)
	var line := "You have %d power and %d sphere%s" % [stock.power, stock.spheres, "" if stock.spheres == 1 else "s"]
	if not n.demand.is_empty():
		line += ".  It waits %d s for its money" % ceili(n.demand.ends - dragon.clock)
	draw_string(font, Vector2(at.position.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, at.size.x, letters, MUTED_PAPER)
	return y + 4.0


## The answers as wooden signs. What can't be done now is dark and says why.
func _draw_answers(at: Rect2) -> void:
	var some := dragon.options(player)
	var across := 1 if some.size() * 38.0 <= at.size.y else 2
	var rows := ceili(some.size() / float(across))
	var high := minf(at.size.y / rows, 50.0)
	var wide := (at.size.x - 10.0 * (across - 1)) / across
	for i in some.size():
		var o := some[i]
		var box := Rect2(at.position + Vector2((i / rows) * (wide + 10.0), (i % rows) * high), Vector2(wide, high - 8.0))
		var over: bool = o.can and _over.get("what", "") == "say" and _over.id == o.id
		var wood := (Color("#a27044") if over else Color("#8a5c37")) if o.can else STONE_LIGHT.darkened(0.25)
		draw_rect(box.grow(2), INK)
		draw_rect(box, wood)
		draw_rect(Rect2(box.position, Vector2(box.size.x, 2)), wood.lightened(0.18))
		for k in 2:
			draw_rect(Rect2(box.position + Vector2(5, box.size.y * (0.4 + 0.3 * k)), Vector2(box.size.x * (0.85 - 0.25 * k), 1)), wood.darkened(0.2))
		var letters := clampi(int(high * 0.5), 12, 22)
		var text: String = o.text if o.can else "%s. %s." % [o.text.trim_suffix("."), o.why]
		while letters > 10 and text_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > box.size.x - 20.0:
			letters -= 1
		var foot := box.position + Vector2(12, box.size.y * 0.5 + letters * 0.36)
		draw_string_outline(text_font(), foot, text, HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 16.0, letters, 5, INK)
		draw_string(text_font(), foot, text, HORIZONTAL_ALIGNMENT_LEFT, box.size.x - 16.0, letters, PAPER if o.can else PAPER.darkened(0.3))
		if o.can:
			_hits.append({"box": box, "what": "say", "id": o.id})


const MUTED_PAPER := Color("#cbb98c")
