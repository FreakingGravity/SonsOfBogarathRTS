@tool
class_name WGVisitorTools
extends HFlowContainer
## The row of controls for the giants and the dragon in the World tab. It also lets their time pass.

signal look_at(layer: int, cell: Vector2, distance: float, yaw: float)
## The dragon took something from a nation, or gave it something.
signal paid

## Seconds between two looks at the map while nothing close by moves.
const GLANCE := 0.5

var giants: WGGiants
var dragon: WGDragon
## Returns true while the world stands still, such as under a card.
var busy := func() -> bool: return false
var show_layer := func(_layer: int) -> void: pass

var _view: WGView3D
var _hud: WGDragonHud
var _nations: WGCreatureTools
var _lives: CheckBox
var _which: OptionButton
var _call: Button
var _follow: Button
var _talk: Button
var _lair: Button
var _stir: Button
var _state: Label
var _glance := 0.0


func setup(view: WGView3D, hud: WGDragonHud, nations: WGCreatureTools) -> void:
	_view = view
	_hud = hud
	_nations = nations
	add_theme_constant_override("h_separation", 6)
	_lives = CheckBox.new()
	_lives.text = "Giants roam"
	_lives.tooltip_text = "Giants visit the map and the dragon acts on its own"
	_lives.button_pressed = true
	add_child(_lives)
	_which = OptionButton.new()
	_which.tooltip_text = "The giant to call"
	add_child(_which)
	_call = _button("Call", "Brings this giant to the map now and goes along with it", _on_call)
	_follow = _button("Follow", "Goes along with the nearest giant. Drag the map to let go.", _on_follow)
	_follow.toggle_mode = true
	_talk = _button("Talk to the dragon", "For the nation picked in the row above", _on_talk)
	_lair = _button("Lair", "Go to where the dragon lives", func(): look_at.emit(-1, dragon.lair, 420.0, INF))
	_stir = _button("Wake the dragon", "The dragon thinks of something to do right away, and you go along", _on_stir)
	_state = Label.new()
	_state.size_flags_vertical = SIZE_SHRINK_CENTER
	_state.size_flags_horizontal = SIZE_EXPAND_FILL
	_state.custom_minimum_size.x = 260
	_state.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_state.mouse_filter = MOUSE_FILTER_PASS
	add_child(_state)
	view.following_changed.connect(func(key: String): _follow.set_pressed_no_signal(key != ""))
	visible = false


func _button(title: String, tip: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.tooltip_text = tip
	b.pressed.connect(action)
	add_child(b)
	return b


func open(roaming: WGGiants, with: WGDragon) -> void:
	giants = roaming
	dragon = with
	giants.arrived.connect(func(v): _say(giants.kinds[v.giant].arrives))
	giants.left.connect(func(v): _say(giants.kinds[v.giant].leaves))
	dragon.spoke.connect(func(player, text): _say("%s to nation %d: \"%s\"" % [dragon.data.name, player + 1, text]))
	dragon.raided.connect(func(_player, _loot): paid.emit())
	_which.clear()
	_which.add_item("Any giant")
	for id in giants.kinds:
		_which.add_item(giants.kinds[id].name)
		_which.set_item_metadata(-1, id)
	_call.disabled = giants.kinds.is_empty()
	_which.disabled = _call.disabled
	var none := not dragon.exists() or dragon.nations.is_empty()
	for b: Button in [_talk, _lair, _stir]:
		b.disabled = none
	_say("No giants on the map")


func _say(text: String) -> void:
	_state.text = text
	_state.tooltip_text = text


func _process(delta: float) -> void:
	if giants == null or not _lives.button_pressed or not get_parent().is_visible_in_tree() or busy.call():
		return
	delta = minf(delta, 0.1)
	giants.pass_time(delta)
	dragon.pass_time(delta)
	_glance -= delta
	if _glance <= 0.0:
		_glance = GLANCE
		if not giants.visits.is_empty() or not dragon.journey.is_empty():
			_view.visitors.dirty = true
			_view.wake()


func _on_call() -> void:
	var id: Variant = _which.get_selected_metadata()
	var v := giants.call_one(id if id != null else "")
	if v.is_empty():
		_say("No path onto this map for this giant")
	else:
		_go_along(v.giant)


func _on_follow() -> void:
	if not _follow.button_pressed:
		_view.following = ""
		return
	# The nearest one to the middle of the view. At home the dragon isn't worth following.
	var best := ""
	var least := INF
	var middle := _view.looking_at()
	for v in giants.visits:
		var far: float = giants.whereabouts(v).at.distance_to(middle)
		if far < least:
			least = far
			best = v.giant
	if not dragon.journey.is_empty() and dragon.whereabouts().at.distance_to(middle) < least:
		best = "dragon"
	if best == "":
		_follow.set_pressed_no_signal(false)
		_say("No giant to follow. Call one first.")
	else:
		_go_along(best)


func _go_along(key: String) -> void:
	_lives.button_pressed = true
	await show_layer.call(-1)
	var at := Vector2.INF
	if key == "dragon":
		at = dragon.whereabouts().at
	for v in giants.visits:
		if v.giant == key:
			at = giants.whereabouts(v).at
	if at == Vector2.INF:
		return
	_view.visitors.dirty = true
	_view.look_at_cell(at, 520.0)
	_view.following = key


func _on_stir() -> void:
	dragon.stir()
	dragon.pass_time(0.0)
	if dragon.journey.is_empty():
		look_at.emit(-1, dragon.lair, 420.0, INF)
	else:
		_say("%s is on its way to nation %d" % [dragon.data.name, dragon.journey.player + 1])
		_go_along("dragon")


func _on_talk() -> void:
	await _hud.talk(dragon, _nations.creatures, _nations.nation())
	paid.emit()
	_view.visitors.dirty = true
	_view.wake()
