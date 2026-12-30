@tool
class_name WGEditTools
extends HFlowContainer
## The brush toolbar of the World tab. Shows strokes at once and works out water, cliffs, routes and
## fairness in the background, so drawing never waits.

## The world changed. areas has the changed cells of each layer, pictures the redrawn parts of the
## flat maps by view key. Both are empty when only resources and scores changed.
signal world_changed(world: WGWorld, areas: Dictionary, pictures: Dictionary)
signal warned(warnings: PackedStringArray)

const TOOLS := {
	WGEditor.Tool.RAISE: ["Raise", "Lift the ground"],
	WGEditor.Tool.LOWER: ["Lower", "Dig the ground down. Below sea level it floods."],
	WGEditor.Tool.SMOOTH: ["Smooth", "Even out bumps and cliffs"],
	WGEditor.Tool.FLATTEN: ["Flatten", "Bring the ground to the height where the stroke began"],
	WGEditor.Tool.PAINT: ["Paint", "Change the biome. Water biomes stick to water and land biomes to land."],
	WGEditor.Tool.DIG: ["Dig cave", "Open up solid rock"],
	WGEditor.Tool.FILL: ["Fill rock", "Close a cave with solid rock"],
	WGEditor.Tool.ERASE: ["Erase edits", "Bring back the generated world"],
}
const PRESSES_PER_SECOND := 20.0
## Wait this long after the last change before scoring the map again.
const REST_SECONDS := 0.7

var editor: WGEditor
## 3D data by layer, shared with the World tab.
var reliefs := {}

var _space: WGView3D
var _buttons := {}
var _tool := WGEditor.Tool.RAISE
var _size: HSlider
var _strength: HSlider
var _biomes: OptionButton
var _undo: Button
var _redo: Button
var _layer := -1
## The relief on show while strokes are not worked out yet.
var _shown: WGRelief
## Cells whose light is not baked yet.
var _live := Rect2i()
var _pressed := false
var _pointer := Vector2.INF
var _last := Vector2.INF
var _wait := 0.0
var _force := 1.0
## Changed cells by layer that no job has picked up yet.
var _pending := {}
var _thread: Thread
var _survey_thread: Thread
var _survey_due := -1.0
## While true, finished work waits instead of showing. The deck uses it until its cards are read.
var hold := false
## Set while begin_steps() has work that take_step() has not used yet.
var _steps: Array[Dictionary] = []
var _steps_left := 0
## Returns a function that gets a changed world on the thread and returns whatever listeners of world_changed need to
## work out for it. While world_changed is told, that is in prepared.
var preparing: Callable
var prepared := {}


func setup(space: WGView3D) -> void:
	_space = space
	# Goes on working while the game is paused for a draw.
	process_mode = PROCESS_MODE_ALWAYS
	_space.overlay.gui_input.connect(_on_input)
	_space.overlay.mouse_exited.connect(_hide_ring)
	add_theme_constant_override("h_separation", 6)
	var group := ButtonGroup.new()
	for t: int in TOOLS:
		var b := Button.new()
		b.text = TOOLS[t][0]
		b.tooltip_text = TOOLS[t][1]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = t == _tool
		b.pressed.connect(func(): _tool = t; _fit_controls())
		add_child(b)
		_buttons[t] = b
	_biomes = OptionButton.new()
	# Sizes grow by steps that feel even, from one cell to a small country.
	_size = _slider("Size", 0.0, 1.0, 0.45)
	_size.value_changed.connect(func(_v): _show_ring())
	_strength = _slider("Strength", 0.05, 1.0, 0.4)
	_undo = _button("Undo", "Ctrl+Z", _step.bind(false))
	_redo = _button("Redo", "Ctrl+Y", _step.bind(true))
	_button("Clear layer", "Remove every edit on this layer. Undo brings them back.", func(): _changed(editor.clear_layer(_layer)))
	# Last, so the other controls stay put when it shows.
	add_child(_biomes)
	visible = false
	set_process(false)


func _button(title: String, tip: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.tooltip_text = tip
	b.pressed.connect(action)
	add_child(b)
	return b


func _slider(title: String, low: float, high: float, value: float) -> HSlider:
	var l := Label.new()
	l.text = title
	add_child(l)
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = 0.01
	s.value = value
	s.custom_minimum_size.x = 90
	s.size_flags_vertical = SIZE_SHRINK_CENTER
	add_child(s)
	return s


func _exit_tree() -> void:
	for t: Thread in [_thread, _survey_thread]:
		if t and t.is_started():
			t.wait_to_finish()


## Starts on another world.
func open(with: WGEditor) -> void:
	_drop_stroke()
	editor = with
	_pending.clear()
	_shown = null
	_survey_due = -1.0
	set_process(false)
	_fit_controls()


## Call when the view shows another layer, or editing is switched on or off.
func show_layer(layer: int, on: bool) -> void:
	if not on or layer != _layer:
		_lift()
		_hide_ring()
	if layer != _layer:
		_shown = null
	_layer = layer
	visible = on
	_space.editing = on
	_fit_controls()


func _fit_controls() -> void:
	if editor == null:
		return
	var cave := _layer >= 0
	for t in [WGEditor.Tool.DIG, WGEditor.Tool.FILL]:
		_buttons[t].visible = cave
	if not cave and _tool in [WGEditor.Tool.DIG, WGEditor.Tool.FILL]:
		_tool = WGEditor.Tool.RAISE
		_buttons[_tool].button_pressed = true
	_biomes.visible = _tool == WGEditor.Tool.PAINT
	var chosen: String = _biomes.get_selected_metadata() if _biomes.selected >= 0 else ""
	_biomes.clear()
	for b in editor.base.biomes:
		if (b.zone in ["underground", "flooded_cave"]) == cave:
			var swatch := Image.create_empty(14, 14, false, Image.FORMAT_RGB8)
			swatch.fill(Color(str(b.color)))
			_biomes.add_icon_item(ImageTexture.create_from_image(swatch), b.name)
			_biomes.set_item_metadata(_biomes.item_count - 1, b.id)
			if b.id == chosen:
				_biomes.select(_biomes.item_count - 1)
	_undo.disabled = not editor.can_undo()
	_redo.disabled = not editor.can_redo()


## True while a stroke or its background work is not finished.
func busy() -> bool:
	return _pressed or _thread != null or not _pending.is_empty() or _steps_left > 0 or _survey_thread != null or _survey_due >= 0.0


## True once every change that was asked for is on the map. Resources and scores may still follow.
func landed() -> bool:
	return _thread == null and _pending.is_empty() and _steps_left <= 0


func _preparation() -> Callable:
	return preparing.call() if preparing.is_valid() else func(_w: WGWorld) -> Dictionary: return {}


func radius_cells() -> float:
	var metres := 30.0 * pow(30.0, _size.value)
	return maxf(metres / editor.base.config.world_meters * editor.base.size, 0.75)


# --- Brush ---------------------------------------------------------------------------------

## Has areas worked out again after cards came or went. areas is { layer: cells }.
func refresh(areas: Dictionary) -> void:
	_lift()
	for l: int in areas:
		_changed(areas[l], l)


## Works out several changes one after another, each on top of the one before, so a cutscene can show
## every one by itself. Each step is { areas, plays } and may name a card's layer to get ready for a
## cutscene there. Fetch the results in order with take_step(). Call only while not busy().
func begin_steps(steps: Array[Dictionary]) -> void:
	_lift()
	_steps.clear()
	_steps_left = steps.size()
	# The step before may still be closing down.
	while _thread:
		await get_tree().process_frame
	_thread = Thread.new()
	_thread.start(_work_steps.bind(editor, editor.edits.copy(), steps, reliefs.duplicate(), _preparation()))


## Waits for the next step: { made, fresh, pictures, bridge, before }. A little later, prepared joins them.
func next_step() -> Dictionary:
	while _steps.is_empty():
		await get_tree().process_frame
	return _steps.pop_front()


## Puts a finished step on the map, once the towns and herds are worked out for it as well. more is true if another
## begin_steps() follows right away.
func take_step(step: Dictionary, more := false) -> void:
	while not step.has("prepared"):
		await get_tree().process_frame
	_steps_left -= 1
	if step.made.areas.is_empty():
		# The land is as it was, so nobody has to look at it again.
		step.made.world = editor.world
	editor.accept(step.made)
	for l: int in step.fresh:
		reliefs[l] = step.fresh[l]
	if not step.made.areas.is_empty():
		_tell(step.made.areas, step.pictures, step.prepared)
	if step.fresh.has(_layer) and _space.terrain.relief != step.fresh[_layer]:
		_space.terrain.replace_relief(step.fresh[_layer])
		_space.wake()
	if _steps_left == 0 and not more:
		_survey_due = REST_SECONDS
		set_process(true)


func _tell(areas: Dictionary, pictures: Dictionary, ready: Dictionary) -> void:
	prepared = ready
	world_changed.emit(editor.world, areas, pictures)
	prepared = {}


func _work_steps(e: WGEditor, edits: WGEdits, steps: Array[Dictionary], from: Dictionary, prepare: Callable) -> void:
	var state := {"world": e.world, "mix": e._mix}
	for s in steps:
		var ready := {}
		if s.has("layer") and not from.has(s.layer):
			from[s.layer] = WGRelief.build(state.world, s.layer)
		if s.has("layer"):
			ready.before = from[s.layer]
		ready.made = e.rebuild_all(edits, s.areas, s.plays, state)
		ready.merge(_draw_changes(ready.made, from))
		if s.has("layer"):
			var area: Rect2i = ready.made.areas.get(s.layer, Rect2i())
			if not ready.fresh.has(s.layer):
				ready.fresh[s.layer] = ready.before
			ready.bridge = WGRelief.bridge(ready.before, ready.fresh[s.layer], area)
		from.merge(ready.fresh, true)
		state = ready.made
		_on_step.call_deferred(ready)
		# The cutscene can begin. This is only needed when it is over.
		_on_prepared.call_deferred(ready, prepare.call(ready.made.world) if not ready.made.areas.is_empty() else {})
	_on_steps_done.call_deferred()


func _on_step(ready: Dictionary) -> void:
	_steps.append(ready)


func _on_prepared(ready: Dictionary, with: Dictionary) -> void:
	ready.prepared = with


func _on_steps_done() -> void:
	_thread.wait_to_finish()
	_thread = null


func _on_input(event: InputEvent) -> void:
	if not visible or _space.aiming or editor == null or _space.driving or _space.terrain.relief == null:
		return
	if event is InputEventMouseMotion:
		_pointer = _space.cell_under(event.position)
		_show_ring()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pointer = _space.cell_under(event.position)
			if _pointer != Vector2.INF and reliefs.has(_layer):
				editor.begin(_layer, _tool, _pointer)
				_pressed = true
				_last = Vector2.INF
				_wait = 0.0
				_force = 1.0
				set_process(true)
		else:
			_lift()
		_space.overlay.accept_event()
	elif event is InputEventKey and event.pressed:
		if event.keycode == KEY_BRACKETLEFT:
			_size.value -= 0.05
		elif event.keycode == KEY_BRACKETRIGHT:
			_size.value += 0.05
		elif event.is_command_or_control_pressed() and event.keycode in [KEY_Z, KEY_Y]:
			if not event.echo or not busy():
				_step(event.keycode == KEY_Y or event.shift_pressed)
		else:
			return
		_space.overlay.accept_event()


func _press() -> void:
	if _pointer == Vector2.INF:
		return
	var radius := radius_cells()
	var amount := _strength.value
	if _tool in [WGEditor.Tool.RAISE, WGEditor.Tool.LOWER]:
		amount *= 8.0 * _force
	else:
		amount = minf(lerpf(0.08, 0.7, amount) * _force, 1.0)
	var id: String = _biomes.get_selected_metadata() if _tool == WGEditor.Tool.PAINT and _biomes.selected >= 0 else ""
	# Fill the gap a fast stroke leaves between two presses.
	var from := _pointer if _last == Vector2.INF else _last
	var presses := clampi(ceili(from.distance_to(_pointer) / maxf(radius * 0.5, 1.0)), 1, 6)
	var area := Rect2i()
	for i in presses:
		var pressed := editor.stamp(from.lerp(_pointer, (i + 1.0) / presses), radius, amount / presses, id)
		area = pressed if not area.has_area() else area.merge(pressed)
	_last = _pointer
	if area.has_area():
		_preview(area)


func _preview(area: Rect2i) -> void:
	var exact: WGRelief = reliefs[_layer]
	if _shown == null:
		_shown = exact.copy()
	var colors := _tool >= WGEditor.Tool.PAINT
	var heights := _tool != WGEditor.Tool.PAINT
	_shown.preview(exact, editor, area, heights, colors)
	_space.terrain.replace_relief(_shown, heights, false, colors)
	if heights:
		_live = area if not _live.has_area() else _live.merge(area)
		_space.terrain.show_live_area(_live.grow(1))
	_space.wake()


func _lift() -> void:
	if not _pressed:
		return
	_pressed = false
	_changed(editor.finish())


func _drop_stroke() -> void:
	if _pressed:
		_pressed = false
		editor.finish()


func _step(forward: bool) -> void:
	if _pressed or editor == null:
		return
	var step := editor.redo() if forward else editor.undo()
	if not step.is_empty():
		_changed(step.area, step.layer)


func _changed(area: Rect2i, layer := _layer) -> void:
	if area.has_area():
		_pending[layer] = area.merge(_pending[layer]) if _pending.has(layer) else area
		_survey_due = REST_SECONDS
		set_process(true)
	_undo.disabled = not editor.can_undo()
	_redo.disabled = not editor.can_redo()


func _show_ring() -> void:
	if _pointer == Vector2.INF or not visible or editor == null:
		_hide_ring()
		return
	_space.terrain.show_ring(_pointer, radius_cells())
	_space.wake()


func _hide_ring() -> void:
	_pointer = Vector2.INF
	_space.terrain.show_ring(Vector2.ZERO, 0.0)
	_space.wake()


# --- Background work -----------------------------------------------------------------------

func _process(delta: float) -> void:
	if _pressed:
		_wait -= delta
		if _wait <= 0.0:
			var began := Time.get_ticks_usec()
			_press()
			# A huge brush on a detailed map presses less often but harder, so the view stays smooth.
			_wait = clampf((Time.get_ticks_usec() - began) / 1e6 * 2.0, 1.0 / PRESSES_PER_SECOND, 0.4)
			_force = _wait * PRESSES_PER_SECOND
		return
	if _thread == null and _survey_thread == null and not _pending.is_empty():
		_thread = Thread.new()
		_thread.start(_rebuild.bind(editor, editor.edits.copy(), _pending, editor.plays.duplicate(), reliefs.duplicate(), _preparation()))
		_pending = {}
	elif _thread == null and _survey_thread == null and _survey_due >= 0.0:
		_survey_due -= delta
		if _survey_due < 0.0:
			_survey_thread = Thread.new()
			_survey_thread.start(_survey.bind(editor, editor.world, _preparation()))
	if not busy():
		set_process(false)


func _rebuild(e: WGEditor, edits: WGEdits, areas: Dictionary, plays: Array[Dictionary], from: Dictionary, prepare: Callable) -> void:
	var made := e.rebuild_all(edits, areas, plays)
	var drawn := _draw_changes(made, from)
	_on_rebuilt.call_deferred(e, made, drawn.fresh, drawn.pictures, prepare.call(made.world))


## The 3D data and flat maps of what a rebuild changed: { fresh, pictures }.
func _draw_changes(made: Dictionary, from: Dictionary) -> Dictionary:
	var fresh := {}
	var pictures := {}
	for l: int in made.areas:
		if from.has(l):
			fresh[l] = from[l].updated(made.world, made.areas[l])
		if l < 0:
			for view in [WGRender.View.SURFACE, WGRender.View.HEIGHT, WGRender.View.ROUTES]:
				pictures[Vector2i(view, 0)] = WGRender.image(made.world, view, 0, made.areas[l])
		else:
			pictures[Vector2i(WGRender.View.UNDERGROUND, l)] = WGRender.image(made.world, WGRender.View.UNDERGROUND, l, made.areas[l])
	return {"fresh": fresh, "pictures": pictures}


func _on_rebuilt(e: WGEditor, made: Dictionary, fresh: Dictionary, pictures: Dictionary, ready: Dictionary) -> void:
	_thread.wait_to_finish()
	while hold and e == editor:
		await get_tree().process_frame
	_thread = null
	# Another world may have been opened in the meantime.
	if e != editor:
		return
	editor.accept(made)
	for l: int in fresh:
		reliefs[l] = fresh[l]
	_tell(made.areas, pictures, ready)
	if not fresh.has(_layer):
		return
	# Strokes drawn since the job began are still only a preview.
	_shown = null
	_live = Rect2i()
	var later: Rect2i = _pending.get(_layer, Rect2i())
	if _pressed and editor.stroke_area().has_area():
		later = editor.stroke_area() if not later.has_area() else later.merge(editor.stroke_area())
	if later.has_area():
		_shown = reliefs[_layer].copy()
		_shown.preview(reliefs[_layer], editor, later, true, true)
		_live = later
	_space.terrain.replace_relief(_shown if _shown else reliefs[_layer])
	_space.terrain.show_live_area(_live.grow(1) if _live.has_area() else Rect2i())
	_space.wake()


func _survey(e: WGEditor, w: WGWorld, prepare: Callable) -> void:
	var result := e.survey(w)
	_on_surveyed.call_deferred(e, w, result, prepare.call(result.world))


func _on_surveyed(e: WGEditor, from: WGWorld, result: Dictionary, ready: Dictionary) -> void:
	_survey_thread.wait_to_finish()
	_survey_thread = null
	if e != editor or from != editor.world:
		return
	editor.accept(result)
	_tell({}, {}, ready)
	warned.emit(result.warnings)
