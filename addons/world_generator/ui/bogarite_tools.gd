@tool
class_name WGBogariteTools
extends HFlowContainer
## Tries out bogarite and shrines in the World tab. In the game, units do this work.

## yaw INF keeps the camera's direction.
signal look_at(layer: int, cell: Vector2, distance: float, yaw: float)
## The fill of a crystal or shrine changed.
signal changed

## How much faster than the game "Let nations work" runs.
const HURRY := 60.0
## Seconds to watch one sphere being made, and a new tower at work.
const WATCH := 9.0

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
var _tower: Button
var _upgrade: Button
var _drawing := false
## Game seconds still to pass for a building that is being watched, and how many pass each second.
var _left := 0.0
var _pace := 1.0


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
	_tower = _button("Build tower", "Set an extraction tower on this nation's next crystal. It gathers by itself.", _on_tower)
	_upgrade = _button("Upgrade tower", "Make this nation's smallest tower one tier better", _on_upgrade)
	_distill = _button("Distill sphere", "Turn power into a magic sphere in the workshop beside the shrine", _on_distill)
	_carry = _button("Take to shrine", "Lay the finished spheres in the shrine. A full shrine draws 3 cards.", _on_carry)
	_work = CheckButton.new()
	_work.text = "Let nations work"
	_work.tooltip_text = "Every nation gathers, builds towers, distils and fills its shrine by itself, %d times faster than in the game" % HURRY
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
	_left = 0.0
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
	_see_crystal(id)
	_tell()


func _see_crystal(id: int) -> void:
	for c in world.crystals:
		if c.id == id:
			look_at.emit(c.layer, Vector2(c.pos) + Vector2(0.5, 0.5), 240.0 if bogarite.towers.has(id) else 170.0, INF)


func _on_tower() -> void:
	var id := bogarite.next_site(_nation.selected)
	if bogarite.build_tower(_nation.selected, id):
		_see_crystal(id)
		_watch(60.0)


func _on_upgrade() -> void:
	var id := bogarite.next_upgrade(_nation.selected)
	if bogarite.upgrade_tower(id):
		_see_crystal(id)
		_watch(60.0)


func _on_distill() -> void:
	var p := _nation.selected
	if not bogarite.distill(p):
		return
	if p < world.shrines.size():
		var shrine := Vector2(world.shrines[p].pos) + Vector2(0.5, 0.5)
		var spot := WGBogarite.workshop_spots(world, world.shrines[p])[1]
		# From the front, but past the shrine if that stands in the way.
		var way := angle_difference(0.0, atan2(shrine.x - spot.x, shrine.y - spot.y))
		var yaw := 0.0 if absf(way) > 0.75 else way - 0.75 * (1.0 if way >= 0.0 else -1.0)
		look_at.emit(world.shrines[p].get("layer", -1), spot, 130.0, yaw)
	_watch(bogarite.nations[p].distilling)


## Lets this much game time pass while the player looks on.
func _watch(seconds: float) -> void:
	_left = seconds
	_pace = seconds / WATCH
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
		look_at.emit(world.shrines[_nation.selected].get("layer", -1), Vector2(world.shrines[_nation.selected].pos) + Vector2(0.5, 0.5), 260.0, INF)


func _on_draw_due(player: int) -> void:
	_drawing = true
	# While the nations work by themselves, the world picks the places.
	await _deck.trigger("Nation %d filled its shrine" % (player + 1), "Nation %d picks the place" % (player + 1), _work.button_pressed)
	_drawing = false
	_tell()


func _process(delta: float) -> void:
	if not (_work.button_pressed or _left > 0.0) or not is_visible_in_tree() or _drawing or _hud.visible or _edits.busy():
		return
	if _left > 0.0:
		var step := minf(minf(delta, 0.1) * _pace, _left)
		_left -= step
		if _left < 0.001:
			step += _left
			_left = 0.0
		bogarite.pass_time(step)
		_tell()
		return
	var seconds := minf(delta, 0.1) * HURRY
	for i in bogarite.nations.size():
		bogarite.work(i, seconds)
	bogarite.pass_time(seconds)
	_tell()


## After something else changed the stock, such as the dragon.
func refresh() -> void:
	_tell()


func _tell() -> void:
	changed.emit()
	var none := bogarite.nations.is_empty()
	var busy := none or _work.button_pressed or _drawing or _left > 0.0
	_nation.disabled = none
	_work.disabled = none or _left > 0.0
	_tower.disabled = busy or bogarite.next_site(_nation.selected) < 0
	_upgrade.disabled = busy or bogarite.next_upgrade(_nation.selected) < 0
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
	var own := bogarite.towers.values().filter(func(t): return t.player == _nation.selected).size()
	if own > 0:
		_state.text += "    Towers %d" % own
	if n.distilling > 0.0:
		_state.text += "    Distilling, %d s" % ceili(n.distilling)
	if bogarite.rest > 0.0 and not bogarite.waiting.is_empty():
		_state.text += "    The deck rests for %d s" % ceili(bogarite.rest)
