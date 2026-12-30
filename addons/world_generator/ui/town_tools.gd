@tool
class_name WGTownTools
extends HFlowContainer
## The row of controls for testing towns in the World tab, and the clock they live by. Playing itself needs
## none of these: that happens with the hand of WGTownHud.

signal look_at(layer: int, cell: Vector2, distance: float, yaw: float)
## A building was set down here, by any nation.
signal grew(cell: Vector2)
## Another nation is played from now on.
signal played

const SPEEDS: Array[float] = [1.0, 3.0, 8.0]

var towns: WGTowns
var armies: WGArmies
var campaign: WGCampaign
## Returns true while the world stands still, such as under a card.
var busy := func() -> bool: return false

## Time passes while the game is played, also when this row is hidden.
var running := false

var _view: WGView3D
var _hud: WGTownHud
var _nation: OptionButton
var _auto: CheckBox
var _speed: OptionButton
var _pause: CheckBox
var _state: Label
var _glance := 0.0


func setup(view: WGView3D, hud: WGTownHud) -> void:
	_view = view
	_hud = hud
	add_theme_constant_override("h_separation", 6)
	_nation = OptionButton.new()
	_nation.tooltip_text = "The nation you play"
	_nation.item_selected.connect(func(_i): _hud.show_hand(false); _choose(); go_home())
	add_child(_nation)
	var home := Button.new()
	home.text = "My town"
	home.tooltip_text = "Go to the hearth of this nation"
	home.pressed.connect(go_home)
	add_child(home)
	_auto = CheckBox.new()
	_auto.text = "Runs itself"
	_auto.tooltip_text = "This nation is controlled by the AI"
	_auto.toggled.connect(func(on: bool): towns.towns[_nation.selected].auto = on)
	add_child(_auto)
	_speed = OptionButton.new()
	_speed.tooltip_text = "How fast time passes for the towns"
	for s in SPEEDS:
		_speed.add_item("Speed %dx" % int(s))
	add_child(_speed)
	_pause = CheckBox.new()
	_pause.text = "Pause"
	add_child(_pause)
	_state = Label.new()
	_state.size_flags_vertical = SIZE_SHRINK_CENTER
	_state.size_flags_horizontal = SIZE_EXPAND_FILL
	_state.custom_minimum_size.x = 260
	_state.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(_state)
	visible = false


func open(with: WGTowns, and_armies: WGArmies = null, in_campaign: WGCampaign = null) -> void:
	towns = with
	armies = and_armies
	campaign = in_campaign
	towns.happened.connect(func(who: int, what: String, id: int):
		if what in ["placed", "settled"]:
			grew.emit(towns.building(who, id).at))
	var chosen := maxi(_nation.selected, 0)
	_nation.clear()
	for t in towns.towns:
		_nation.add_item("Nation %d%s" % [t.player + 1, {"sea": " (underwater)", "deep": " (deep dark)"}.get(t.home, "")])
	if _nation.item_count > 0:
		_nation.select(mini(chosen, _nation.item_count - 1))
	_choose()


func _choose() -> void:
	var none := towns.towns.is_empty()
	for c in [_nation, _auto, _speed, _pause]:
		c.disabled = none
	if none:
		_state.text = "No nations on this map"
		return
	_hud.player = _nation.selected
	played.emit()
	_auto.set_pressed_no_signal(towns.towns[_nation.selected].auto)
	_hud.show_hand(running)


## The layer the chosen nation lives on.
func layer() -> int:
	return towns.layer_of(_nation.selected) if towns and _nation.selected >= 0 and _nation.selected < towns.towns.size() else -1


func go_home() -> void:
	if towns and not towns.towns.is_empty():
		look_at.emit(towns.layer_of(_nation.selected), towns.hearth(_nation.selected).at, 430.0, INF)


func _process(delta: float) -> void:
	var on: bool = towns != null and running and get_parent().is_visible_in_tree() and not towns.towns.is_empty() and not _pause.button_pressed and not busy.call() and not _hud.unsettled()
	_view.towns.running = on
	if not on:
		return
	delta = minf(delta, 0.1) * SPEEDS[_speed.selected]
	if campaign:
		campaign.pass_time(delta)
	elif armies:
		armies.pass_time(delta)
	else:
		towns.pass_time(delta)
	_glance -= delta
	if _glance <= 0.0:
		_glance = 0.5
		# Heaps, new buildings and places that run empty.
		_view.towns.dirty = true
		_tell()
	_view.wake()


## The other nations in one line.
func _tell() -> void:
	# The player has a switch of their own for this.
	_auto.set_pressed_no_signal(towns.towns[_nation.selected].auto)
	var words: PackedStringArray = []
	for t in towns.towns:
		if t.player != _nation.selected:
			words.append("%d: %s, %d goblins, %d gangs" % [t.player + 1, towns.rank(t.player), t.folk.size(), towns.people(t.player) - t.folk.size()])
	_state.text = "   ".join(words)
	_state.tooltip_text = "\n".join(words)
