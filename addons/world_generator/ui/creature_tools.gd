@tool
class_name WGCreatureTools
extends HFlowContainer
## The row of controls for creatures in the World tab. The choosing itself happens on WGCreatureHud.

signal look_at(layer: int, cell: Vector2, distance: float, yaw: float)
## A nation finished its creature or started over.
signal changed

var creatures: WGCreatures
var world: WGWorld

var _hud: WGCreatureHud
var _nation: OptionButton
var _make: Button
var _visit: Button
var _again: Button
var _others: Button
var _practice: Button
var _again_here: Button
var _clear: Button
var _state: Label
## Set while practice creatures are being set down.
var _placing := false
var _view: WGView3D
var _down := Vector2.INF


func setup(hud: WGCreatureHud, view: WGView3D) -> void:
	_hud = hud
	_view = view
	view.overlay.gui_input.connect(_on_view_input)
	visibility_changed.connect(func(): if not visible: _set_placing(false))
	add_theme_constant_override("h_separation", 6)
	_nation = OptionButton.new()
	_nation.tooltip_text = "The nation to choose for"
	_nation.item_selected.connect(func(_i): _tell())
	add_child(_nation)
	_make = _button("Make creature", "Choose a body, draw its cards and play some of them on it", func(): _choose(_nation.selected))
	_visit = _button("Visit", "Go to this nation's creatures beside its home base", _on_visit)
	_again = _button("Start over", "Take this nation's creature back, to choose again", _on_again)
	_others = _button("Let the rest choose", "Every nation without a creature picks one by itself", _on_others)
	_practice = _button("Practice", "Pick any body or animal and any card from the card book, and set the creature loose on the map", func(): _choose(-1))
	_again_here = _button("Set loose", "Click the map to set the practice creature down, as often as you like", func(): _set_placing(_again_here.button_pressed))
	_again_here.toggle_mode = true
	_clear = _button("Clear practice", "Takes all practice creatures off the map", _on_clear)
	_state = Label.new()
	_state.size_flags_vertical = SIZE_SHRINK_CENTER
	_state.size_flags_horizontal = SIZE_EXPAND_FILL
	_state.custom_minimum_size.x = 220
	_state.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_state)
	visible = false


func _button(title: String, tip: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.tooltip_text = tip
	b.pressed.connect(action)
	add_child(b)
	return b


func open(with: WGCreatures, of: WGWorld) -> void:
	creatures = with
	world = of
	_set_placing(false)
	var chosen := maxi(_nation.selected, 0)
	_nation.clear()
	for i in creatures.nations.size():
		_nation.add_item("Nation %d" % (i + 1))
	if _nation.item_count > 0:
		_nation.select(mini(chosen, _nation.item_count - 1))
	_tell()


## The nation picked in this row, or -1 if there is none.
func nation() -> int:
	return _nation.selected


func _choose(player: int) -> void:
	_set_placing(false)
	_hud.heir = _nation.selected
	await _hud.choose(creatures, player)
	_tell()
	if _hud.outcome == "spawn":
		_set_placing(true)
	elif _hud.outcome == "give" and creatures.give(_nation.selected):
		changed.emit()
		_tell()
		_on_visit()
	if player >= 0 and creatures.nations[player].done:
		changed.emit()
		_on_visit()


# --- Setting practice creatures loose ------------------------------------------------------

func _set_placing(on: bool) -> void:
	on = on and creatures != null and creatures.practice.body != ""
	if _placing == on:
		_again_here.set_pressed_no_signal(on)
		return
	_placing = on
	_again_here.set_pressed_no_signal(on)
	if on:
		_view.stop_driving()
		_view.overlay.grab_focus()
	_view.aiming = on
	_view.overlay.mouse_default_cursor_shape = CURSOR_POINTING_HAND if on else CURSOR_ARROW
	_tell()


func _on_view_input(event: InputEvent) -> void:
	if not _placing:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var cell := _view.cell_under(event.position)
		if cell == Vector2.INF:
			return
		var herd := creatures.spawn(world, _view.terrain.relief.layer, cell, 1 if event.shift_pressed else 0)
		_tell()
		if herd.is_empty():
			_state.text = "Nothing can stand there. Try open ground or the sea."
			return
		changed.emit()
		if _view.distance() > 900.0:
			look_at.emit(herd.layer, herd.cell, 220.0, INF)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_set_placing(false)


func _on_clear() -> void:
	creatures.spawned.clear()
	changed.emit()
	_tell()


func _on_visit() -> void:
	for h in creatures.own_herds(world):
		if h.player == _nation.selected:
			look_at.emit(h.layer, h.cell, 130.0, INF)


func _on_again() -> void:
	creatures.reset(_nation.selected)
	changed.emit()
	_tell()


func _on_others() -> void:
	for i in creatures.nations.size():
		creatures.choose_for(i)
	changed.emit()
	_tell()


func _tell() -> void:
	var none := creatures.nations.is_empty()
	var n: Dictionary = {} if none else creatures.nations[_nation.selected]
	var done: bool = not none and n.done
	_nation.disabled = none
	_make.disabled = none or done
	_visit.disabled = not done
	_again.disabled = none or n.body == ""
	_others.disabled = none or creatures.nations.all(func(m): return m.done)
	_again_here.visible = creatures.practice.body != ""
	_clear.visible = not creatures.spawned.is_empty()
	if _placing:
		_state.text = "Click the map to set it down. Shift: just one. Esc: stop"
	elif none:
		_state.text = "No nations on this map"
	elif done:
		_state.text = "%s. %s" % [creatures.creature(_nation.selected).name, WGCreatures.describe(creatures.creature(_nation.selected))]
	elif n.body != "":
		_state.text = "%s, %d cards to play" % [creatures.make(n.body, []).name, creatures.plays_left(_nation.selected)]
	else:
		_state.text = "No creature yet"
