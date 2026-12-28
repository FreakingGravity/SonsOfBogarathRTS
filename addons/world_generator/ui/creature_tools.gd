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
var _state: Label


func setup(hud: WGCreatureHud) -> void:
	_hud = hud
	add_theme_constant_override("h_separation", 6)
	_nation = OptionButton.new()
	_nation.tooltip_text = "The nation to choose for"
	_nation.item_selected.connect(func(_i): _tell())
	add_child(_nation)
	_make = _button("Make creature", "Choose a body, draw its cards and play some of them on it", func(): _choose(_nation.selected))
	_visit = _button("Visit", "Go to this nation's creatures beside its home base", _on_visit)
	_again = _button("Start over", "Take this nation's creature back, to choose again", _on_again)
	_others = _button("Let the rest choose", "Every nation without a creature picks one by itself", _on_others)
	_practice = _button("Practice", "Try any body or animal with fresh cards every time. It belongs to nobody.", func(): _choose(-1))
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


func open(with: WGCreatures, of: WGWorld) -> void:
	creatures = with
	world = of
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
	if player < 0:
		creatures.reset(-1)
	await _hud.choose(creatures, player)
	_tell()
	if player >= 0 and creatures.nations[player].done:
		changed.emit()
		_on_visit()


func _on_visit() -> void:
	for h in creatures.own_herds(world):
		if h.player == _nation.selected:
			look_at.emit(-1, h.cell, 130.0, INF)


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
	if none:
		_state.text = "No nations on this map"
	elif done:
		_state.text = "%s. %s" % [creatures.creature(_nation.selected).name, WGCreatures.describe(creatures.creature(_nation.selected))]
	elif n.body != "":
		_state.text = "%s, %d cards to play" % [creatures.bodies[n.body].name, creatures.plays_left(_nation.selected)]
	else:
		_state.text = "No creature yet"
