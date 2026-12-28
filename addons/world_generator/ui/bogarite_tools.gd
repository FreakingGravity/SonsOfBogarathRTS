@tool
class_name WGBogariteTools
extends HFlowContainer
## Tries out bogarite and shrines in the World tab. In the game, units do this work.

signal look_at(layer: int, cell: Vector2, distance: float)
## The fill of a crystal or shrine changed.
signal changed

## How much faster than the game "Let nations work" runs.
const HURRY := 60.0

var bogarite: WGBogarite
var world: WGWorld

var _deck: WGDeckTools
var _edits: WGEditTools
var _hud: WGDeckHud
var _nation: OptionButton
var _gather: Button
var _distill: Button
var _carry: Button
var _work: CheckButton
var _state: Label
var _drawing := false


func setup(deck: WGDeckTools, edits: WGEditTools, hud: WGDeckHud) -> void:
	_deck = deck
	_edits = edits
	_hud = hud
	add_theme_constant_override("h_separation", 6)
	_nation = OptionButton.new()
	_nation.tooltip_text = "The nation to work for"
	_nation.item_selected.connect(func(_i): _see_shrine(); _tell())
	add_child(_nation)
	_gather = _button("Gather power", "Empty the fullest crystal near this nation", _on_gather)
	_distill = _button("Distill sphere", "Turn power into a magic sphere. Time moves on until it is done.", _on_distill)
	_carry = _button("Take to shrine", "Lay the finished spheres in the shrine. A full shrine draws 3 cards.", _on_carry)
	_work = CheckButton.new()
	_work.text = "Let nations work"
	_work.tooltip_text = "Every nation gathers, distils and fills its shrine by itself, %d times faster than in the game" % HURRY
	_work.toggled.connect(func(_on): _tell())
	add_child(_work)
	_state = Label.new()
	_state.size_flags_vertical = SIZE_SHRINK_CENTER
	add_child(_state)
	visible = false


func _button(title: String, tip: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.tooltip_text = tip
	b.pressed.connect(action)
	add_child(b)
	return b


func open(with: WGBogarite, of: WGWorld) -> void:
	bogarite = with
	world = of
	bogarite.draw_due.connect(_on_draw_due)
	_work.set_pressed_no_signal(false)
	var chosen := maxi(_nation.selected, 0)
	_nation.clear()
	for i in bogarite.nations.size():
		_nation.add_item("Nation %d" % (i + 1))
	if _nation.item_count > 0:
		_nation.select(mini(chosen, _nation.item_count - 1))
	_tell()


func _on_gather() -> void:
	var p := _nation.selected
	var id := bogarite.best_crystal(p)
	if id < 0:
		return
	bogarite.gather(p, id, INF)
	for c in world.crystals:
		if c.id == id:
			look_at.emit(c.layer, Vector2(c.pos) + Vector2(0.5, 0.5), 170.0)
	_tell()


func _on_distill() -> void:
	bogarite.distill(_nation.selected)
	bogarite.pass_time(bogarite.nations[_nation.selected].distilling)
	_tell()


func _on_carry() -> void:
	var p := _nation.selected
	var room := int(bogarite.rules.spheres_per_draw) - int(bogarite.nations[p].shrine)
	bogarite.offer(p, bogarite.pick_up(p, room))
	_see_shrine()
	# No waiting while trying it out.
	bogarite.rest = 0.0
	bogarite.pass_time(0.0)
	_tell()


func _see_shrine() -> void:
	if _nation.selected < world.shrines.size():
		look_at.emit(-1, Vector2(world.shrines[_nation.selected].pos) + Vector2(0.5, 0.5), 230.0)


func _on_draw_due(player: int) -> void:
	_drawing = true
	await _deck.trigger("Nation %d filled its shrine" % (player + 1))
	_drawing = false
	_tell()


func _process(delta: float) -> void:
	if not _work.button_pressed or not is_visible_in_tree() or _drawing or _hud.visible or _edits.busy():
		return
	var seconds := minf(delta, 0.1) * HURRY
	for i in bogarite.nations.size():
		bogarite.work(i, seconds)
	bogarite.pass_time(seconds)
	_tell()


func _tell() -> void:
	changed.emit()
	var none := bogarite.nations.is_empty()
	var busy := none or _work.button_pressed or _drawing
	_nation.disabled = none
	_work.disabled = none
	_gather.disabled = busy
	_distill.disabled = busy
	_carry.disabled = busy
	if none:
		_state.text = "No nations on this map"
		return
	var n := bogarite.nations[_nation.selected]
	_distill.disabled = busy or n.distilling > 0.0 or n.power < bogarite.rules.sphere_power
	_carry.disabled = busy or n.spheres == 0
	_state.text = "Power %d of %d    Spheres %d    Shrine %d of %d" % [n.power, bogarite.rules.sphere_power, n.spheres, n.shrine, bogarite.rules.spheres_per_draw]
	if n.distilling > 0.0:
		_state.text += "    Distilling, %d s" % ceili(n.distilling)
	if bogarite.rest > 0.0 and not bogarite.waiting.is_empty():
		_state.text += "    The deck rests for %d s" % ceili(bogarite.rest)
