@tool
class_name WGBattleHud
extends Control
## The battle screen: the field in 3D, the gangs, and the hand that commands them. Gangs fight by themselves.
## Picked up and dropped somewhere, they get an order. Cards are dropped on the place where they should work.
## Fills its parent. open() shows a war of WGArmies and settles it at the end.

signal closed

const PAPER := WGDeckHud.PAPER
const INK := WGDeckHud.INK
const RULE := WGDeckHud.RULE
const RED := Color("#b03018")
const TEXT := WGStone.TEXT
const AMBER := WGStone.AMBER
const BAD := WGStone.BAD
const SAY_SECONDS := 2.6
const CARD := Vector2(130, 190)

var view: WGView3D
var scene: WGBattle3D
var battle: WGBattle
var war := {}
## The side the player commands.
var side := 0
var art: WGUnitArt
var colors: Array[Color] = [Color.WHITE]
## What the gangs of the player say, or {} for what the tables have.
var lines := {}

var _armies: WGArmies
var _towns_view: WGTowns3D
var _task := -1
var _made := []
var _time := 0.0
var _report := {}
var _paused := false
var _mouse := Vector2.INF
var _over := {}
var _held := {}
var _target := {}
var _why := ""
var _pressed := false
var _spots: Array[Dictionary] = []
var _says: Array[Dictionary] = []
var _said := 0
var _note := ""
var _note_left := 0.0
var _blown := -1.0
var _steered := 0.0


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Shows a war. from is the view of the map, whose models are used again.
func open(this: Dictionary, armies: WGArmies, tables: WGTables, from: WGView3D, player: int) -> void:
	war = this
	_armies = armies
	_towns_view = from.towns
	side = 0 if war.sides[0].player == player else 1
	wear()
	battle = null
	_report = {}
	_says.clear()
	_paused = false
	_blown = -1.0
	_time = 0.0
	_note = ""
	_drop_all()
	visible = true
	if view == null:
		_build()
	view.visible = false
	if art == null:
		art = WGUnitArt.new()
		add_child(art)
	_made = []
	_task = WorkerThreadPool.add_task(_prepare.bind(war, tables))


## Takes over the colors, flags and words of the nations, which can change at any time.
func wear() -> void:
	if war.is_empty() or _towns_view == null:
		return
	colors.assign(war.sides.map(func(s): return _towns_view.colors[s.player % _towns_view.colors.size()]))
	if battle:
		battle.lines = lines if not lines.is_empty() else battle.lines
	if scene:
		scene.colors = colors
		for i in 2:
			scene.flags[i] = _towns_view._many.flag.mesh if _towns_view.flags.has(war.sides[i].player) else null


func _build() -> void:
	view = WGView3D.new()
	view.set_anchors_preset(PRESET_FULL_RECT)
	view.sketch = true
	add_child(view)
	scene = WGBattle3D.new()
	scene.terrain = view.terrain
	view.stage().add_child(scene)
	view.overlay.gui_input.connect(_on_input)
	view.overlay.mouse_exited.connect(func(): if not _pressed: _mouse = Vector2.INF)
	var top := Control.new()
	top.set_anchors_preset(PRESET_FULL_RECT)
	top.mouse_filter = MOUSE_FILTER_IGNORE
	top.texture_filter = WGView3D.canvas_filter()
	add_to_group(WGView3D.GROUP)
	top.clip_contents = true
	top.draw.connect(_paint)
	add_child(top)
	_top = top


var _top: Control


func refit() -> void:
	_top.texture_filter = WGView3D.canvas_filter()
	_top.queue_redraw()


## The slow part, in a thread.
func _prepare(this: Dictionary, tables: WGTables) -> void:
	var b := _armies.begin(this)
	_made = [b, WGRelief.build(b.field.world, -1), WGBattle3D.sculpt(b, tables)]


## What both sides look like.
func _peoples() -> Array[WGPeople]:
	return [_towns_view.people(war.sides[0].player), _towns_view.people(war.sides[1].player)]


func _begin() -> void:
	battle = _made[0]
	battle.happened.connect(_on_happened)
	var watched: bool = war.get("watched", false)
	# The player's side waits for the horn and gets no orders but theirs, unless they only came to watch.
	battle.sides[side].auto = watched
	battle.sides[side].ready = watched
	scene.side = side
	wear()
	scene.open(battle, _peoples(), _made[2])
	view.visible = true
	view.terrain.relief = null
	view.in_cave = battle.field.deep
	view.show_relief(_made[1])
	view.landmarks.color = _armies.bogarite.rules.color if _armies.bogarite and _armies.bogarite.rules.has("color") else Color("#a45fe0")
	view.landmarks.world = null
	if battle.type == "bogarite":
		var cell := Vector2i(view.terrain.to_cell(Vector3(battle.heart.x, 0, battle.heart.y)).floor())
		battle.field.world.crystals = [{"id": 0, "pos": cell, "layer": -1, "kind": "wild", "power": 100.0, "regrow": 0.0}] as Array[Dictionary]
		view.landmarks.world = battle.field.world
	view.landmarks.dirty = true
	_made = []
	art.paint(battle.kinds, scene.peoples[side], battle.groups.filter(func(g): return g.side == side).map(func(g): return g.k))
	var here := battle.field.starts[side]
	var there := battle.field.starts[1 - side]
	if battle.type == "town" and side == 1:
		here = battle.heart
	var way := there - here
	var middle := here.lerp(there, 0.2)
	var yaw := atan2(-way.x, -way.y)
	view.look_at_cell(view.terrain.to_cell(Vector3(middle.x, 0, middle.y)), clampf(way.length() * 0.8, 340.0, 620.0), true, yaw)
	# Look down steeper until no hill hides either side.
	for i in 7:
		view.set_angles(yaw, 0.6 + i * 0.06)
		if _in_sight(here) and _in_sight(there):
			break
	battle.stage = "muster"
	if watched:
		battle.ready(side)
		tell("Your chief is in command. Click the hammock to take over.")


## Whether nothing but air is between the eye and somebody standing here.
func _in_sight(at: Vector2) -> bool:
	var to := scene.ground(at) + Vector3(0, 10, 0)
	var from := view.camera.position
	for i in range(1, 40):
		var p := from.lerp(to, i / 40.0)
		if p.y < view.terrain.surface_height(Vector2(p.x, p.z), true):
			return false
	return true


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	_note_left = maxf(_note_left - delta, 0.0)
	if _task >= 0:
		if WorkerThreadPool.is_task_completed(_task) and _time > 0.6 and _peoples().all(func(p): return p.ready):
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
			_begin()
		_top.queue_redraw()
		return
	if battle == null:
		return
	delta = minf(delta, 0.1)
	if _blown >= 0.0:
		_blown += delta
		if _blown > 0.7 and battle.stage == "muster":
			battle.ready(side)
	if battle.stage == "fight" and not _paused:
		battle.pass_time(delta * float(battle.rules.get("speed", 1.0)))
		if _held.has("gang"):
			_steer(delta)
	for s in _says.duplicate():
		s.left -= delta
		if s.left <= 0.0:
			_says.erase(s)
	if _pressed:
		_carry()
		var push := Vector2(float(_mouse.x > size.x - 14.0) - float(_mouse.x < 14.0), float(_mouse.y > size.y - 8.0) - float(_mouse.y < 14.0))
		if push != Vector2.ZERO:
			view.push(push, delta)
	if battle.stage == "over" and _report.is_empty():
		_drop_all()
		_time = 0.0
		_report = _armies.settle(war, battle.result())
	view.wake()
	scene.refresh(true, 0.0 if _paused else delta)
	_top.queue_redraw()


func close() -> void:
	visible = false
	battle = null
	scene.battle = null
	view.terrain.relief = null
	view.landmarks.world = null
	closed.emit()


func _on_happened(who: int, what: String, id: int) -> void:
	match what:
		"breach":
			var gate: bool = battle.works[id].kind == "gate"
			var some: Array = battle.lines.get("breach" if who != side else "broken", [])
			_said += 1
			tell(("The gate is down!" if gate else "The wall is down!") if some.is_empty() or gate else str(some[_said % some.size()]))
			return
		"down":
			var name: String = {"turret": "ballista tower", "net_cage": "net cage"}.get(battle.works[id].kind, "tower")
			tell("The enemy %s is destroyed." % name if who != side else "Your %s has been destroyed." % name)
			return
		"blast":
			tell("A mine has gone off under your gangs!" if who != side else "The enemy has walked into a mine.")
			return
		"netted":
			tell("A net has pulled your %s to the ground." % battle.name_of(battle.groups[id]) if who == side else "A net has pulled down enemy %s." % battle.name_of(battle.groups[id]))
			return
	if who != side:
		if what == "pounce" or what == "chief":
			tell("Ambush! Enemy Sneaks!" if what == "pounce" else "The enemy chief is down!")
		return
	match what:
		"misheard", "deaf", "flee", "rally", "pounce", "gasp", "stones":
			say(id, what)
		"wild": tell("The beasts have run wild!")
		"chief":
			_said += 1
			tell(_line_for("chief", "Your chief is down!"))


func _line_for(what: String, other := "") -> String:
	var some: Array = battle.lines.get(what, [])
	return other if some.is_empty() else str(some[_said % some.size()])


func say(id: int, what: String) -> void:
	var some: Array = battle.lines.get(what, [])
	if some.is_empty():
		return
	_said += 1
	for s in _says.duplicate():
		if s.id == id:
			_says.erase(s)
	_says.append({"id": id, "text": str(some[_said % some.size()]), "left": SAY_SECONDS})
	if _says.size() > 4:
		_says.pop_front()


func tell(text: String) -> void:
	_note = text
	_note_left = 4.0


# --- The hand ------------------------------------------------------------------------------

func _on_input(event: InputEvent) -> void:
	if battle == null:
		return
	if event is InputEventMouseMotion:
		_mouse = event.position
		if not _pressed:
			_over = _find(_mouse)
			view.aiming = _over.has("card") or _over.has("prop") or _over.has("list")
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse = event.position
		if event.pressed:
			_grab(_find(_mouse))
		elif _pressed:
			_drop()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_drop_all()
		elif event.keycode == KEY_SPACE and battle.stage == "fight":
			_paused = not _paused


func _gui_input(_event: InputEvent) -> void:
	accept_event()


## What the hand is over: { card }, { prop }, { gang } (with "list" if it is its card at the side), or {}.
func _find(at: Vector2) -> Dictionary:
	if battle.stage == "over":
		return {}
	for i in range(_spots.size() - 1, -1, -1):
		if _spots[i].box.has_point(at):
			return _spots[i].what
	var best := {}
	var least := 1.0
	for g in battle.groups:
		if g.out != "" or not scene.shows(g):
			continue
		var up := Vector3(0, scene.lift(g), 0)
		var foot := on_screen(scene.ground(g.at) + up)
		var top := on_screen(scene.ground(g.at) + up + Vector3(0, scene.tall(g) * 1.2, 0))
		if foot == Vector2.INF or top == Vector2.INF:
			continue
		var r := maxf(foot.distance_to(top) * 1.15, 22.0)
		var off := minf(at.distance_to((foot + top) * 0.5) / r, at.distance_to(_pennant(g)) / 20.0)
		if off < least:
			least = off
			best = {"gang": g.id}
	return best


func on_screen(p: Vector3) -> Vector2:
	if view.camera.is_position_behind(p):
		return Vector2.INF
	return view.camera.unproject_position(p) * view._holder.stretch_shrink


## The field under a point of the screen, or INF.
func field_under(at: Vector2) -> Vector2:
	var cell := view.cell_under(at) if at != Vector2.INF else Vector2.INF
	return (cell / view.terrain.relief.size - Vector2(0.5, 0.5)) * view.terrain.relief.world_meters if cell != Vector2.INF else Vector2.INF


func _grab(on: Dictionary) -> void:
	if battle.stage == "over":
		if _time > 1.0:
			close()
		return
	if on.has("prop"):
		_use(on.prop)
		return
	if on.has("card"):
		_held = {"card": on.card}
	elif on.has("gang"):
		var g := battle.groups[on.gang]
		if g.side != side or g.kind in ["mob", "sledges"]:
			if g.side == side:
				tell("These units can't be given orders.")
			return
		_held = {"gang": g.id, "list": on.has("list")}
		if Input.is_key_pressed(KEY_SHIFT):
			_held.rest = _army_of(g)
	if _held:
		_pressed = true
		view.aiming = true
		_steered = 0.0
		view.overlay.grab_focus()
		_carry()


## The other gangs of the same army that can take orders.
func _army_of(g: Dictionary) -> Array:
	return battle.groups.filter(func(o): return o != g and o.side == g.side and o.army == g.army and o.out == "" and not o.kind in ["chief", "mob", "sledges"]).map(func(o): return o.id)


func _use(prop: String) -> void:
	match prop:
		"horn":
			if _blown < 0.0:
				_blown = 0.0
		"hammock":
			# The chief sees to it. The battle goes on in front of the player.
			battle.let_run(side, not battle.sides[side].auto)
			tell("Your chief has taken command. You can still give orders." if battle.sides[side].auto else "You have taken command.")
		"glass": _paused = not _paused
		"rag": _held = {"rag": true}; _pressed = true; view.aiming = true


## Shows what would happen if the hand opened now.
func _carry() -> void:
	_target = {}
	_why = ""
	var at := field_under(_mouse)
	if _held.has("rag"):
		if at != Vector2.INF and not _spots.any(func(s): return s.box.has_point(_mouse)):
			_target = {"at": at}
		return
	if _held.has("card"):
		if at != Vector2.INF and _mouse.y < size.y - 70.0:
			_target = {"at": at}
			_why = battle.play_refusal(side, _held.card, at)
		return
	var on := _find(_mouse)
	if on.get("gang", -1) == _held.gang:
		_target = {"do": "free"} if battle.stage == "fight" and not battle.groups[_held.gang].order.is_empty() else {}
	elif on.has("gang") and battle.stage == "fight":
		var o := battle.groups[on.gang]
		_target = {"do": "guard" if o.side == side else "hit", "to": on.gang}
	elif at != Vector2.INF and (on.is_empty() or battle.stage == "muster" and on.has("gang") and not on.has("list")):
		_target = {"do": "go", "to": at}
		if battle.stage == "fight" and at.distance_to(battle.field.starts[side]) < 34.0:
			_target = {"do": "back", "to": null}
	if battle.stage == "fight" and _target:
		_why = battle.refusal(side, _held.gang, _target.do, _target.get("to"))


## A hive mind follows the hand itself.
func _steer(delta: float) -> void:
	_steered += delta
	if _steered > 0.35 and "steer" in battle.sides[side].talk.orders and _target.get("do", "") == "go" and _why == "":
		_steered = 0.15
		battle.order(side, _held.gang, "steer", _target.to)


func _drop() -> void:
	_carry()
	if _held.has("rag"):
		if _target:
			battle.give_up(side)
	elif _target.is_empty():
		pass
	elif _held.has("card"):
		var why := battle.play(side, _held.card, _target.at)
		if why != "":
			tell(why)
	elif battle.stage == "muster":
		var from: Vector2 = battle.groups[_held.gang].at
		var why := battle.place(side, _held.gang, _target.to)
		if why != "":
			tell(why)
		else:
			for id: int in _held.get("rest", []):
				# They keep to their places beside it, as far as there is room.
				battle.place(side, id, battle.field.near(_target.to + battle.groups[id].at - from))
	else:
		var why := battle.order(side, _held.gang, _target.do, _target.get("to"))
		if why != "":
			tell(why)
		else:
			for id: int in _held.get("rest", []):
				if _target.get("to") is int and _target.to == id:
					continue
				var to: Variant = _target.get("to")
				if to is Vector2:
					# Side by side, not all on one spot.
					to = battle.field.near(to + (battle.groups[id].at - battle.groups[_held.gang].at).limit_length(130.0))
				battle.order(side, id, _target.do, to)
		if why == "" and not _says.any(func(s): return s.id == _held.gang and s.left > SAY_SECONDS - 0.05):
			say(_held.gang, _target.do)
	_drop_all()


func _drop_all() -> void:
	_held = {}
	_target = {}
	_why = ""
	_pressed = false
	if view:
		view.aiming = false


# --- Drawing -------------------------------------------------------------------------------

func _line(at: Vector2, text: String, letters: int, color := TEXT, wide := -1.0, across := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	WGStone.line(_top, at, text, letters, color, wide, across)


## Letters on the paper of a speech bubble.
func _ink(at: Vector2, text: String, letters: int) -> void:
	_top.draw_string(WGDeckHud.text_font(), at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, INK)


func _wide(text: String, letters: int) -> float:
	return WGStone.width(text, letters)


func _sheet(box: Rect2) -> void:
	if box.size.y > 50.0:
		WGStone.slab(_top, box.grow(4))
	else:
		WGStone.strip(_top, box)


func _draw() -> void:
	WGStone.wall(self, Rect2(Vector2.ZERO, size), 0.7)


func _paint() -> void:
	_spots.clear()
	if battle == null:
		_paint_curtain()
		return
	_paint_marks()
	_paint_goal()
	_paint_list()
	if battle.stage != "over":
		_paint_props()
		_paint_cards()
	for s in _says:
		_paint_saying(s)
	_paint_note()
	if battle.stage == "over":
		_paint_report()
	if _mouse != Vector2.INF:
		if battle.stage != "over":
			_paint_tag()
		if _held.has("gang"):
			_paint_token(_mouse + Vector2(0, -22), battle.groups[_held.gang], 1.35)
		elif _held.has("card"):
			var c: Dictionary = battle.cards[_held.card]
			WGPaper.sign(_top, _held.card, _card_color(c), Rect2(_mouse + Vector2(-42, -58), Vector2(84, 52)))
			_top.draw_rect(Rect2(_mouse + Vector2(-42, -58), Vector2(84, 52)), INK, false, 3.0)
		elif _held.has("rag"):
			_paint_rag(_mouse + Vector2(-4, 6), 1.0)
		WGTownHud.paint_hand(_top, _mouse, _pressed, not _pressed and (battle.stage == "over" or not _over.is_empty()))


func _title() -> String:
	return str(_armies._tables.battle.types[war.type].name)


func _paint_curtain() -> void:
	var middle := size.y * 0.5
	WGStone.heading(_top, Vector2(0, middle - 30), _title(), 64, AMBER, size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var them: Dictionary = war.sides[1 - side]
	var text := "You against nation %d" % (them.player + 1)
	if side == 1:
		text = "Nation %d attacks you" % (them.player + 1)
	_line(Vector2(0, middle + 14), text, 28, TEXT, size.x, HORIZONTAL_ALIGNMENT_CENTER)
	for i in 3:
		_top.draw_circle(Vector2(size.x * 0.5 + (i - 1) * 26.0, middle + 60.0), 5.0 + 3.0 * maxf(sin(_time * 5.0 - i), 0.0), Color("#a45fe0"))


## Rings and pennants on the field.
func _paint_marks() -> void:
	var rule := battle.type_rules()
	if rule.has("heart"):
		_ring(battle.heart, float(rule.heart), Color("#a45fe0") if battle.type == "bogarite" else Color("#e6a532"), 3.0)
	for e in battle.effects:
		if e.left > 0.0:
			_ring(e.at, float(battle.cards[e.card].radius), _card_color(battle.cards[e.card]), 2.0)
	if battle.stage == "muster":
		var place := battle.field.starts[side] if battle.type != "town" or side == 0 else battle.heart
		if battle.type != "ambush" or side == 1:
			_ring(place, float(battle.rules.muster_room), PAPER, 2.0)
	if _held.has("card") and _target:
		_ring(_target.at, float(battle.cards[_held.card].radius), RED if _why != "" else Color("#a9c24e"), 4.0)
	if _held.has("gang") and battle.stage == "fight":
		# How far the voice of the chief and the drums carries.
		for v in battle.voices(side):
			if v.reach < 900.0:
				_ring(v.at, v.reach, Color(PAPER, 0.5), 2.0, true)
		if _target.get("do", "") in ["go", "hit", "guard"]:
			var g := battle.groups[_held.gang]
			var to: Vector2 = _target.to if _target.do == "go" else battle.groups[_target.to].at
			_path(g.at, to, RED if _why != "" else {"go": PAPER, "hit": Color("#e0662b"), "guard": Color("#a9c24e")}[_target.do])
	for i in battle.works.size():
		# What is under attack shows how much of it is left.
		var w := battle.works[i]
		if w.left <= 0.0 or battle.clock - w.hit > 4.0:
			continue
		var p := on_screen(scene.ground(w.at) + Vector3(0, 32.0 if i >= battle.field.walls.size() else 18.0, 0))
		if p != Vector2.INF:
			var bar := Rect2(p - Vector2(24, 4), Vector2(48, 7))
			_top.draw_rect(bar.grow(2), INK)
			_top.draw_rect(Rect2(bar.position, Vector2(bar.size.x * w.left / w.whole, bar.size.y)), colors[w.side])
	for g in battle.groups:
		if g.out != "" or not scene.shows(g):
			continue
		if g.side == side and not g.order.is_empty() and not _pressed and g.order.do in ["go", "hit", "guard"]:
			var to: Vector2 = g.order.to if g.order.do == "go" else battle.groups[g.order.to].at
			_path(g.at, to, Color(PAPER, 0.55) if g.order.do != "hit" else Color("#e0662b", 0.6))
		var p := _pennant(g)
		if p != Vector2.INF:
			_paint_token(p, g, 1.0 if _over.get("gang", -1) != g.id else 1.25)


func _ring(at: Vector2, r: float, color: Color, thick: float, dashed := false) -> void:
	var n := 120 if dashed else 48
	var before := Vector2.INF
	for i in n + 1:
		var p := on_screen(scene.ground(at + Vector2.from_angle(TAU * i / n) * r) + Vector3(0, 1.5, 0))
		if before != Vector2.INF and p != Vector2.INF and (not dashed or i % 2 == 0):
			_top.draw_line(before, p, Color(INK, 0.8 * color.a), thick + 3.0)
			_top.draw_line(before, p, color, thick)
		before = p


func _path(from: Vector2, to: Vector2, color: Color) -> void:
	var long := from.distance_to(to)
	var n := clampi(int(long / 14.0), 2, 40)
	for i in range(1, n + 1):
		var p := on_screen(scene.ground(from.lerp(to, float(i) / n)) + Vector3(0, 1.5, 0))
		if p != Vector2.INF:
			var r := 3.0 if i < n else 7.0
			_top.draw_circle(p, r + 2.0, Color(INK, color.a))
			_top.draw_circle(p, r, color)


## Where the small sign over a gang is.
func _pennant(g: Dictionary) -> Vector2:
	var p := on_screen(scene.ground(g.at) + Vector3(0, scene.lift(g) + scene.tall(g) * 1.9, 0))
	return p if p == Vector2.INF or Rect2(Vector2(-30, -30), size + Vector2(60, 60)).has_point(p) else Vector2.INF


## The sign of a gang: its color, what it is, how many are left and how brave they feel.
func _paint_token(at: Vector2, g: Dictionary, s: float) -> void:
	var color := colors[g.side]
	var r := 13.0 * s
	var box := Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0)
	_top.draw_rect(box.grow(3.0), INK)
	_top.draw_rect(box, color)
	glyph(_top, g.k.act, at, r * 0.78, INK if color.get_luminance() > 0.35 else PAPER)
	var bar := Rect2(box.position + Vector2(-2, r * 2.0 + 3), Vector2(r * 2.0 + 4, 9))
	_top.draw_rect(bar.grow(1), INK)
	_top.draw_rect(Rect2(bar.position, Vector2(bar.size.x * battle.strength(g), 5)), Color("#86a838"))
	if float(g.k.steady) < 50.0:
		_top.draw_rect(Rect2(bar.position + Vector2(0, 6), Vector2(bar.size.x * g.nerve, 3)), Color("#e6a532"))
	if g.mode == "flee":
		_line(at + Vector2(r + 4, 6), "!", int(24 * s), RED)
	elif g.mode in ["gasp", "pick_up"] or battle.sides[g.side].stunned > 0.0:
		_line(at + Vector2(r + 4, 4), "...", int(22 * s), PAPER)


## A sign for each way of fighting, made of a few strokes.
static func glyph(canvas: CanvasItem, act: String, at: Vector2, r: float, color: Color) -> void:
	var t := maxf(r * 0.22, 1.5)
	match act:
		"line":
			canvas.draw_line(at + Vector2(-0.6, 0.7) * r, at + Vector2(0.2, -0.3) * r, color, t)
			canvas.draw_circle(at + Vector2(0.42, -0.48) * r, r * 0.4, color)
		"skirmish":
			canvas.draw_arc(at + Vector2(-0.1, 0.1) * r, r * 0.62, 0.4, 4.4, 12, color, t)
			canvas.draw_circle(at + Vector2(0.55, -0.45) * r, r * 0.3, color)
		"wall":
			canvas.draw_circle(at, r * 0.78, color)
			canvas.draw_circle(at, r * 0.42, Color(1.0 - color.r, 1.0 - color.g, 1.0 - color.b, 0.55))
		"sneak":
			canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.8, 0.0) * r, at + Vector2(0, -0.5) * r, at + Vector2(0.8, 0.0) * r, at + Vector2(0, 0.5) * r]), color)
			canvas.draw_circle(at, r * 0.22, Color(1.0 - color.r, 1.0 - color.g, 1.0 - color.b, 0.8))
		"rage":
			for i in 3:
				canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.8 + i * 0.55, 0.7) * r, at + Vector2(-0.55 + i * 0.55, -0.8 + 0.25 * absf(i - 1)) * r, at + Vector2(-0.25 + i * 0.55, 0.7) * r]), color)
		"drum":
			canvas.draw_rect(Rect2(at + Vector2(-0.6, -0.1) * r, Vector2(1.2, 0.8) * r), color)
			canvas.draw_line(at + Vector2(-0.7, -0.8) * r, at + Vector2(-0.1, -0.25) * r, color, t)
			canvas.draw_line(at + Vector2(0.7, -0.8) * r, at + Vector2(0.1, -0.25) * r, color, t)
		"trample":
			canvas.draw_circle(at + Vector2(0, 0.15) * r, r * 0.55, color)
			canvas.draw_line(at + Vector2(-0.4, -0.1) * r, at + Vector2(-0.85, -0.7) * r, color, t * 1.3)
			canvas.draw_line(at + Vector2(0.4, -0.1) * r, at + Vector2(0.85, -0.7) * r, color, t * 1.3)
		"siege":
			canvas.draw_line(at + Vector2(-0.75, 0.55) * r, at + Vector2(0.75, 0.55) * r, color, t * 1.4)
			canvas.draw_line(at + Vector2(0.3, 0.5) * r, at + Vector2(-0.45, -0.45) * r, color, t * 1.2)
			canvas.draw_circle(at + Vector2(-0.52, -0.55) * r, r * 0.32, color)
			canvas.draw_circle(at + Vector2(-0.5, 0.72) * r, r * 0.2, color)
			canvas.draw_circle(at + Vector2(0.5, 0.72) * r, r * 0.2, color)
		"chief":
			canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.8, 0.6) * r, at + Vector2(-0.8, -0.5) * r, at + Vector2(-0.35, 0.0) * r, at + Vector2(0, -0.8) * r, at + Vector2(0.35, 0.0) * r, at + Vector2(0.8, -0.5) * r, at + Vector2(0.8, 0.6) * r]), color)
		"ship":
			canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.85, 0.15) * r, at + Vector2(0.85, 0.15) * r, at + Vector2(0.5, 0.7) * r, at + Vector2(-0.5, 0.7) * r]), color)
			canvas.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.05, -0.85) * r, at + Vector2(-0.05, 0.0) * r, at + Vector2(0.65, 0.0) * r]), color)
		"haul":
			canvas.draw_rect(Rect2(at + Vector2(-0.6, -0.4) * r, Vector2(1.2, 0.6) * r), color)
			canvas.draw_line(at + Vector2(-0.85, 0.5) * r, at + Vector2(0.85, 0.5) * r, color, t)
		_:
			canvas.draw_circle(at + Vector2(0, -0.35) * r, r * 0.34, color)
			canvas.draw_rect(Rect2(at + Vector2(-0.4, 0.05) * r, Vector2(0.8, 0.65) * r), color)


## What it is about, how it stands, and the time.
func _paint_goal() -> void:
	var rule := battle.type_rules()
	var goal: String = rule.goal
	var wide := clampf(_wide(goal, 18) + 28.0, 360.0, maxf(size.x - 380.0, 360.0))
	var holds: bool = rule.has("hold")
	var box := Rect2(floorf((size.x - wide) * 0.5), 12, wide, 74.0 if holds else 58.0)
	_sheet(box)
	WGStone.heading(_top, box.position + Vector2(14, 26), _title(), 25)
	var left := maxi(ceili(float(rule.seconds) - battle.clock), 0)
	_line(box.position + Vector2(0, 26), "%d:%02d" % [left / 60, left % 60], 24, BAD if left < 30 else TEXT, wide - 14.0, HORIZONTAL_ALIGNMENT_RIGHT)
	_line(box.position + Vector2(14, 47), goal, 18, WGStone.MUTED, wide - 28.0)
	if holds:
		var here := battle.at_heart()
		for i in 2:
			if battle.type == "town" and i == 1:
				continue
			var half := (wide - 34.0) * (0.5 if battle.type != "town" else 1.0)
			var bar := Rect2(box.position + Vector2(14 + (half + 6.0) * i, 55), Vector2(half, 11))
			WGStone.hole(_top, bar.grow(1))
			_top.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(battle.sides[i].points / float(rule.hold), 0.0, 1.0), bar.size.y)), colors[i])
			if here[i] > 0:
				_line(bar.position + Vector2(4, 10), str(here[i]), 14, Color.WHITE)


## The player's gangs as cards along the left side.
func _paint_list() -> void:
	var y := 14.0
	var mine: Array = battle.groups.filter(func(g): return g.side == side)
	# More armies take a second column, and a third.
	var rows := maxi(int((size.y - 260.0) / 58.0), 4)
	var columns := ceili(mine.size() / float(rows))
	rows = ceili(mine.size() / float(maxi(columns, 1)))
	var step := minf(82.0, (size.y - 260.0) / maxf(rows, 1.0))
	var high := step - 10.0
	for n in mine.size():
		var g: Dictionary = mine[n]
		if n > 0 and n % rows == 0:
			y = 14.0
		var box := Rect2(17 + (n / rows) * 118, y + 3, 104, high)
		var kind: Dictionary = g.k
		var over: bool = _over.get("gang", -1) == g.id or _held.get("gang", -1) == g.id
		_top.draw_rect(box.grow(4), INK)
		_top.draw_rect(box.grow(2.5), AMBER if over else WGStone.RIM)
		var gone: bool = g.out != ""
		if kind.has("animal") or art._ready_to_show:
			art.draw(_top, kind, box, Color(0.38, 0.36, 0.35) if gone else Color.WHITE)
		else:
			WGStone.hole(_top, box)
		var strip := Rect2(box.position + Vector2(0, high - 21), Vector2(box.size.x, 21))
		_top.draw_rect(strip, Color(INK, 0.86))
		_line(strip.position + Vector2(5, 11), battle.name_of(g), 14, TEXT, box.size.x - 8.0)
		if gone:
			_line(box.position + Vector2(0, high * 0.45), {"dead": "Lost", "ran": "Fled", "across": "Escaped"}.get(g.out, ""), 19, AMBER, box.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			_top.draw_rect(Rect2(strip.position + Vector2(5, 14), Vector2((box.size.x - 10.0) * battle.strength(g), 3)), Color("#a9c24e"))
			if float(kind.steady) < 50.0:
				_top.draw_rect(Rect2(strip.position + Vector2(5, 18), Vector2((box.size.x - 10.0) * g.nerve, 2)), Color("#e6a532"))
			_spots.append({"box": box, "what": {"gang": g.id, "list": true}})
			var told: String = g.order.get("do", "") if not g.order.is_empty() else ("..." if not g.heard.is_empty() else "")
			if told != "":
				_line(box.position + Vector2(5, 15), {"go": "Going", "steer": "Steered", "hit": "Attacking", "guard": "Guarding", "back": "Falling back"}.get(told, "Listening"), 15, TEXT)
		y += step
	y = 14.0 + step * rows
	if y < size.y - 230.0:
		var talk: Dictionary = battle.sides[side].talk
		var wide := maxf(_wide(talk.name, 17) + 20.0, 104.0)
		_sheet(Rect2(17, y + 6, wide, 26))
		_line(Vector2(27, y + 24), talk.name, 17, AMBER)


## Things to use: the horn before the battle, then the hourglass, the hammock and the white rag.
func _paint_props() -> void:
	var at := Vector2(size.x - 92.0, size.y - 96.0)
	if battle.stage == "muster":
		_prop("horn", at + Vector2(-26, -34), 74.0, "Blow the horn")
		_prop("hammock", at + Vector2(-190, -10), 46.0, "")
		return
	_prop("rag", at, 42.0, "")
	_prop("hammock", at + Vector2(0, -98), 42.0, "")
	_prop("glass", at + Vector2(0, -196), 42.0, "")


func _prop(id: String, at: Vector2, r: float, title: String) -> void:
	var over: bool = _over.get("prop", "") == id and not _pressed
	_top.draw_circle(at, r + 4.0, INK)
	_top.draw_circle(at, r + 2.0, AMBER if over else WGStone.RIM)
	_top.draw_circle(at, r - 2.0, INK)
	_top.draw_circle(at, r - 3.0, Color("#5a604e") if over else Color("#43483a"))
	_top.draw_arc(at, r - 6.0, PI * 0.75, PI * 1.75 + PI * 0.25, 40, Color(WGStone.RIM.lightened(0.2), 0.5), 2.0)
	_spots.append({"box": Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), "what": {"prop": id}})
	match id:
		"horn":
			var shake := Vector2(sin(_time * 60.0), cos(_time * 47.0)) * 3.0 if _blown >= 0.0 else Vector2(0, sin(_time * 2.4) * 2.0)
			var rim := PackedVector2Array()
			var other := PackedVector2Array()
			for i in 13:
				var t := i / 12.0
				var spine := at + shake + Vector2(-r * 0.62 + t * r * 1.15, r * 0.42 - sin(t * 2.0) * r * 0.55 - t * r * 0.28)
				var wide := lerpf(2.0, r * 0.34, t * t)
				var way := Vector2(0.35 + t * 0.4, 1.0).normalized()
				rim.append(spine - way * wide)
				other.append(spine + way * wide)
			other.reverse()
			var shape := rim + other
			_top.draw_colored_polygon(shape, Color("#e2cfa0"))
			shape.append(shape[0])
			_top.draw_polyline(shape, INK, 4.0)
			for i in [4, 7]:
				_top.draw_line(rim[i], other[12 - i], Color("#8a5f3c"), 6.0)
			if _blown >= 0.0:
				for i in 3:
					_top.draw_arc(at + Vector2(r * 0.5, -r * 0.35), r * (0.3 + 0.5 * fposmod(_blown * 2.0 + i / 3.0, 1.0)), -1.2, 0.5, 12, RED, 4.0)
		"hammock":
			var auto: bool = battle.sides[side].auto
			for x: float in [-0.72, 0.72]:
				_top.draw_line(at + Vector2(x * r, r * 0.55), at + Vector2(x * r, -r * 0.55), INK, 8.0)
				_top.draw_line(at + Vector2(x * r, r * 0.52), at + Vector2(x * r, -r * 0.52), WGTownHud.WOOD, 4.0)
			var bow := PackedVector2Array()
			for i in 11:
				var t := i / 10.0 * 2.0 - 1.0
				bow.append(at + Vector2(t * r * 0.72, -r * 0.30 + (1.0 - t * t) * r * 0.62))
			_top.draw_polyline(bow, INK, 9.0)
			_top.draw_polyline(bow, Color("#b98a5a"), 5.0)
			if auto:
				var chin := at + Vector2(-r * 0.05, r * 0.08)
				_top.draw_circle(chin, r * 0.27, INK)
				_top.draw_circle(chin, r * 0.21, Color("#86a838"))
				_top.draw_circle(chin + Vector2(r * 0.18, -r * 0.05), r * 0.10, Color("#b4783c"))
				_line(at + Vector2(r * 0.2, -r * 0.35), "z z", int(r * 0.5))
		"glass":
			var turn := PI * 0.5 if _paused else 0.0
			var spin := func(x: float, y: float) -> Vector2: return at + (Vector2(x, y) * r).rotated(turn)
			for y: float in [-1.0, 1.0]:
				_top.draw_colored_polygon(PackedVector2Array([spin.call(-0.36, y * 0.55), spin.call(0.36, y * 0.55), spin.call(0.0, 0.0)]), Color("#dfe6dc"))
				_top.draw_polyline(PackedVector2Array([spin.call(-0.36, y * 0.55), spin.call(0.36, y * 0.55), spin.call(0.0, 0.0), spin.call(-0.36, y * 0.55)]), INK, 3.0)
				_top.draw_line(spin.call(-0.46, y * 0.58), spin.call(0.46, y * 0.58), WGTownHud.WOOD, 7.0)
			_top.draw_colored_polygon(PackedVector2Array([spin.call(-0.28, 0.52), spin.call(0.28, 0.52), spin.call(0.0, 0.24)]), Color("#d99a2b"))
		"rag":
			if not _held.has("rag"):
				_paint_rag(at + Vector2(-r * 0.3, r * 0.5), r / 46.0)
	if title != "":
		var wide := _wide(title, 20) + 22.0
		var box := Rect2(Vector2(minf(at.x - wide * 0.5, size.x - wide - 8.0), at.y + r + 6.0).floor(), Vector2(wide, 28))
		_sheet(box)
		_line(box.position + Vector2(11, 20), title, 20)


func _paint_rag(foot: Vector2, s: float) -> void:
	_top.draw_line(foot, foot + Vector2(4, -46) * s, INK, 7.0 * s)
	_top.draw_line(foot, foot + Vector2(4, -45) * s, WGTownHud.WOOD, 3.5 * s)
	var cloth := PackedVector2Array([foot + Vector2(4, -46) * s, foot + Vector2(34, -42) * s, foot + Vector2(30, -34) * s, foot + Vector2(35, -24) * s, foot + Vector2(3, -22) * s])
	_top.draw_colored_polygon(cloth, Color("#f4eedd"))
	cloth.append(cloth[0])
	_top.draw_polyline(cloth, INK, 2.5 * s)


func _card_color(c: Dictionary) -> Color:
	return Color(str(c.get("color", WGBattle3D.PUFFS.get(c.effects[0].do, "#b9b2a4"))))


## The hand of cards along the bottom. They peek out and rise under the hand.
func _paint_cards() -> void:
	var hand: Array = battle.sides[side].hand
	var s := 1.3
	var each := minf(CARD.x * s + 8.0, (size.x - 480.0) / maxf(hand.size(), 1.0))
	var from := (size.x - each * hand.size()) * 0.5
	var rest: float = battle.sides[side].rest
	var late := {}
	for i in hand.size():
		var id: String = hand[i]
		var up: bool = _over.get("card", "") == id and _over.get("at", -1) == i and not _pressed
		if _held.get("card", "") == id and _held.get("at", i) == i:
			continue
		var where := Rect2(Vector2(from + i * each, size.y - (CARD.y * s + 6.0 if up else 112.0)).floor(), CARD * s)
		if up:
			late = {"id": id, "where": where, "at": i}
		else:
			_paint_card(id, where, i, rest)
	if late:
		_paint_card(late.id, late.where, late.at, rest)


func _paint_card(id: String, where: Rect2, i: int, rest: float) -> void:
	var c: Dictionary = battle.cards[id]
	var face := c.duplicate()
	var color := _card_color(c)
	face.color = color.to_html(false)
	face.label = {"own": "Your gangs", "foe": "Enemy gangs", "all": "All gangs"}[c.on]
	face.corner = "Only here" if c.has("place") else ""
	WGPaper.card(_top, face, where, func(box: Rect2): WGPaper.sign(_top, id, color, box), Color(0.62, 0.60, 0.58) if rest > 0.0 or battle.stage != "fight" else Color.WHITE)
	_spots.append({"box": where, "what": {"card": id, "at": i}})


func _paint_saying(s: Dictionary) -> void:
	var g := battle.groups[s.id]
	if g.out != "":
		return
	var p := _pennant(g)
	if p == Vector2.INF:
		return
	p.y -= 18.0
	var wide := WGDeckHud.text_font().get_string_size(s.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 20.0
	var box := Rect2(Vector2(clampf(p.x - wide * 0.4, 130.0, maxf(size.x - wide - 6.0, 130.0)), p.y - 42.0).floor(), Vector2(wide, 28))
	_top.draw_rect(box.grow(3), INK)
	var foot := Vector2(clampf(p.x, box.position.x + 16.0, box.end.x - 16.0), box.end.y)
	_top.draw_colored_polygon(PackedVector2Array([foot + Vector2(-10, 0), foot + Vector2(10, 0), foot + Vector2(0, 14)]), INK)
	_top.draw_rect(box, PAPER)
	_top.draw_colored_polygon(PackedVector2Array([foot + Vector2(-6, -1), foot + Vector2(6, -1), foot + Vector2(0, 8)]), PAPER)
	_ink(box.position + Vector2(10, 20), s.text, 18)


func _paint_note() -> void:
	var text := _note if _note_left > 0.0 else ""
	if text == "" and battle.stage == "muster":
		text = "Place your gangs, then blow the horn to begin. Hold Shift to move a whole army." if battle.type != "ambush" or side == 1 else "Hide your gangs along the road, then blow the horn to begin."
	elif text == "" and _paused:
		text = "Paused. You can still give orders."
	elif text == "" and battle.stage == "fight" and battle.clock < 9.0:
		text = "Your gangs fight on their own. Pick up a gang to give it an order, or hold Shift for its whole army."
	if text == "":
		return
	var wide := _wide(text, 19) + 30.0
	var box := Rect2(Vector2((size.x - wide) * 0.5, 98.0).floor(), Vector2(wide, 30))
	_sheet(box)
	_line(box.position + Vector2(15, 21), text, 19, AMBER if _note_left > 0.0 else TEXT)


func _paint_tag() -> void:
	var text := ""
	if _held.has("rag"):
		text = "Surrender" if _target else ""
	elif _held.has("card"):
		text = _why if _why != "" else (battle.cards[_held.card].name if _target else "")
	elif _held.has("gang"):
		text = _why
		if text == "" and _target:
			text = "Stand here" if battle.stage == "muster" else {"go": "Go here", "hit": "Attack them", "guard": "Guard them", "back": "Fall back", "free": "Clear orders"}[_target.do]
	elif _over.has("prop"):
		text = {"horn": "", "hammock": "Take command" if battle.sides[side].auto else "Let the chief command", "glass": "Resume" if _paused else "Pause", "rag": "Drop it on the field to surrender"}[_over.prop]
	elif _over.has("gang"):
		var g := battle.groups[_over.gang]
		if g.side != side or _over.has("list"):
			text = "%s. %s" % [battle.name_of(g), g.k.rule]
		else:
			text = "%s, %d of %d" % [battle.name_of(g), g.folk.size(), g.whole]
	if text == "":
		return
	var wide := minf(_wide(text, 17) + 16.0, size.x - 20.0)
	var at := _mouse + Vector2(30, 22)
	at.x = clampf(at.x, 8.0, size.x - wide - 8.0)
	at.y = minf(at.y, size.y - 34.0)
	var box := Rect2(at.floor(), Vector2(wide, 24))
	_sheet(box)
	_line(box.position + Vector2(8, 17), text, 17, BAD if _why != "" else TEXT, wide - 12.0)


## Such as "2 clubbers, slingers".
func _count(some: Array) -> String:
	var many := {}
	for k: String in some:
		many[k] = many.get(k, 0) + 1
	return ", ".join(many.keys().map(func(k): return ("%d " % many[k] if many[k] > 1 else "") + str(battle.kinds[k].name).to_lower()))


## What came of it.
func _paint_report() -> void:
	var fade := clampf(_time / 0.5, 0.0, 1.0)
	_top.draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.035, 0.05, 0.55 * fade))
	var won: bool = _report.winner == side
	var rows: Array[String] = []
	var lost: Array = _report.lost[side]
	rows.append("No gangs lost." if lost.is_empty() else "Gangs lost: %s." % _count(lost))
	var theirs: Array = _report.lost[1 - side]
	if not theirs.is_empty():
		rows.append("Enemy gangs lost: %s." % _count(theirs))
	var parts: PackedStringArray = []
	for good: String in _report.loot:
		if _report.loot[good] >= 1.0:
			parts.append("%d %s" % [_report.loot[good], good if good != "power" else "bogarite power"])
	if not parts.is_empty():
		rows.append(("Plunder: %s." if won else "Taken by the enemy: %s.") % " and ".join(parts))
	if _report.best:
		rows.append("%s %s defeated %d foes." % ["Your" if _report.best.side == side else "Their", str(battle.kinds[_report.best.kind].name).to_lower(), _report.best.kills])
	var wide := 420.0
	for row in rows:
		wide = maxf(wide, _wide(row, 21) + 60.0)
	var high := 130.0 + rows.size() * 28.0
	var box := Rect2(((size - Vector2(wide, high)) * 0.5 + Vector2(0, (1.0 - fade) * -80.0)).floor(), Vector2(wide, high))
	_sheet(box)
	WGStone.heading(_top, box.position + Vector2(0, 52), "Draw" if _report.winner < 0 else ("Victory" if won else "Defeat"), 50, AMBER if won else BAD, wide, HORIZONTAL_ALIGNMENT_CENTER)
	if _report.winner >= 0:
		_line(box.position + Vector2(0, 80), "\"%s\"" % _line_for("win" if won else "lose"), 19, WGStone.MUTED, wide, HORIZONTAL_ALIGNMENT_CENTER)
	for i in rows.size():
		_line(box.position + Vector2(0, 112 + i * 28), rows[i], 21, TEXT, wide, HORIZONTAL_ALIGNMENT_CENTER)
	_line(box.position + Vector2(0, high - 12), "Click to return to the map", 17, WGStone.MUTED, wide, HORIZONTAL_ALIGNMENT_CENTER)
