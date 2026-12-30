@tool
class_name WGDeckTools
extends HFlowContainer
## The world deck's bar in the World tab, for trying out draws and single cards.

signal go_to(play: Dictionary)
## A card has done its work on the map.
signal landed(play: Dictionary)
## Somebody used the check box in this bar.
signal cutscenes_changed(on: bool)

var deck: WGDeck
## Shows a layer in the 3D view and returns when it is there. The World tab sets it.
var show_layer: Callable
## Whether the camera flies to every card. Off, the cards still land, and the map changes at once.
var cutscenes := true:
	set(on):
		cutscenes = on
		if _scenes:
			_scenes.set_pressed_no_signal(on)

var _editor: WGEditor
var _edits: WGEditTools
var _hud: WGDeckHud
var _draw: Button
var _pick: OptionButton
var _play: Button
var _active: OptionButton
var _go: Button
var _end: Button
var _scenes: CheckBox
var _space: WGView3D
var _cutscene: WGCutscene
var _skip_all := false
var _choose: CheckBox
var _spare: CheckBox
## While a place is picked: the card, and the answer, INF for wherever the world would put it.
var _placing := {}
var _allowed: ImageTexture
var _world_picks := false

signal _placed(cell: Vector2)


func setup(edits: WGEditTools, hud: WGDeckHud, space: WGView3D) -> void:
	_space = space
	_cutscene = WGCutscene.new()
	_cutscene.view = space
	space.stage().add_child(_cutscene)
	hud.skipped.connect(func(all: bool): _skip_all = _skip_all or all; _cutscene.skip())
	_edits = edits
	_hud = hud
	add_theme_constant_override("h_separation", 6)
	_draw = _button("Draw 3 cards", "Pause the world, shuffle its deck and let three cards change the map", func(): trigger())
	_pick = OptionButton.new()
	add_child(_pick)
	_play = _button("Play this card", "Try one card. It finds its own place on the map.", func(): play(_pick.get_selected_metadata()))
	_active = OptionButton.new()
	_active.tooltip_text = "Cards at work"
	add_child(_active)
	_go = _button("Go there", "", func(): go_to.emit(_editor.plays[_active.selected]))
	_end = _button("End card", "Take this card off the world", func(): _finish(deck.end(_editor.plays[_active.selected], _editor.world)))
	_scenes = CheckBox.new()
	_scenes.text = "Cutscenes"
	_scenes.button_pressed = cutscenes
	_scenes.toggled.connect(func(on: bool): cutscenes = on; cutscenes_changed.emit(on))
	_scenes.tooltip_text = "Fly to every card and watch it happen"
	add_child(_scenes)
	_choose = CheckBox.new()
	_choose.text = "Choose places"
	_choose.button_pressed = true
	_choose.tooltip_text = "Pick where each card lands. Off lets the world decide."
	add_child(_choose)
	_spare = CheckBox.new()
	_spare.text = "Spare home bases"
	_spare.button_pressed = true
	_spare.tooltip_text = "Cards stay away from where nations start"
	_spare.toggled.connect(func(on): if deck: deck.spare_starts = on)
	add_child(_spare)
	space.overlay.gui_input.connect(_on_view_input)
	visible = false


## See WGCutscene.warm_up().
func warm_up() -> void:
	await _cutscene.warm_up()


func _button(title: String, tip: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = title
	b.tooltip_text = tip
	b.pressed.connect(action)
	add_child(b)
	return b


func open(with: WGDeck, editor: WGEditor) -> void:
	deck = with
	_editor = editor
	_editor.plays = deck.plays
	_spare.set_pressed_no_signal(deck.spare_starts)
	_pick.clear()
	for id: String in deck.cards:
		_pick.add_item(deck.cards[id].name)
		_pick.set_item_metadata(_pick.item_count - 1, id)
	_list()


## What a game would call on its own trigger: draw, show the cards, then let them work.
## chooser says whose turn it is to pick the places. by_world leaves that to the world this once.
func trigger(caption := "", chooser := "", by_world := false) -> void:
	if _hud.visible or deck == null:
		return
	var result := deck.trigger(_editor.world)
	var choose := _choose.button_pressed and not by_world
	if (cutscenes or choose) and _space.is_visible_in_tree():
		await _show_scenes(result.drawn, result.plays, result.passed, true, choose, caption, chooser)
		return
	await _show(result.drawn, result.areas, true, caption, result.plays)
	if not result.plays.is_empty():
		go_to.emit(result.plays[-1])


func play(id: String) -> void:
	if _hud.visible or deck == null:
		return
	var result := deck.play_card(id, _editor.world)
	if result.play.is_empty():
		_hud.say("%s finds no room on this map." % deck.cards[id].name)
		return
	if (cutscenes or _choose.button_pressed) and _space.is_visible_in_tree():
		await _show_scenes([deck.cards[id]], [result.play], {}, false, _choose.button_pressed)
		return
	await _show([deck.cards[id]], result.areas, false, "", [result.play])
	go_to.emit(result.play)


## Plays one card that the world picked itself, as an omen does. It finds its own place.
func play_for_world(id: String, caption: String, prepare := Callable()) -> void:
	if deck == null or not deck.cards.has(id):
		return
	var result := deck.play_card(id, _editor.world)
	if result.play.is_empty():
		return
	if prepare.is_valid():
		prepare.call(result.play)
	if _space.is_visible_in_tree():
		await _show_scenes([deck.cards[id]], [result.play], {}, false, false, caption)
	else:
		await _show([deck.cards[id]], result.areas, false, caption, [result.play])


## Plays the world card that the player at the screen picked up: they choose its place and watch it land. prepare gets
## the play first and can change it, and suggest says which place to offer. This card may hit a town, but no water
## reaches a hearth.
func play_chosen(id: String, chooser: String, prepare := Callable(), suggest := Callable()) -> void:
	if deck == null or not deck.cards.has(id):
		return
	while _edits.busy():
		await get_tree().process_frame
	var spared := deck.spare_starts
	deck.spare_starts = false
	var play := _drawn(id, prepare, suggest)
	if play:
		if _space.is_visible_in_tree():
			# The player has read the card already.
			await _show_scenes([], [play], {}, false, true, "", chooser)
		else:
			await _land({}, play)
			landed.emit(play)
	deck.spare_starts = spared


## A card lands while the game goes on: no table, no cutscene. With ages, time passes first for the cards at work, once
## in each round. Returns the play once the map has changed, or {} if there was no room.
func play_quietly(id: String, prepare := Callable(), suggest := Callable(), ages := true) -> Dictionary:
	while _edits.busy() or _hud.visible:
		await get_tree().process_frame
	var world := _editor.world
	var passed := deck.pass_time(world.config.world_meters, world.size) if ages else {}
	var spared := deck.spare_starts
	deck.spare_starts = false
	var play := _drawn(id, prepare, suggest) if deck.cards.has(id) else {}
	deck.spare_starts = spared
	await _land(passed, play)
	return play


func _drawn(id: String, prepare: Callable, suggest: Callable) -> Dictionary:
	var play: Dictionary = deck.play_card(id, _editor.world).play
	if play and prepare.is_valid():
		prepare.call(play)
	if play and suggest.is_valid():
		var cell: Vector2 = suggest.call(play)
		if cell != Vector2.INF:
			deck.move(play, _editor.world, cell)
	return play


func _land(areas: Dictionary, play: Dictionary) -> void:
	if play:
		WGDeck._add_area(areas, play, _editor.world.config.world_meters, _editor.world.size)
	var on := _editor
	_finish(areas)
	while _edits.busy() and _editor == on:
		await get_tree().process_frame


## The same, but every card gets its own turn: a player picks its place, and a cutscene shows it. The
## first step settles the older cards, and each card then adds its own change to the one before.
func _show_scenes(cards: Array, plays: Array, passed: Dictionary, shuffle: bool, choose: bool, caption := "", chooser := "") -> void:
	if not cutscenes and not choose:
		# Nothing to fly to and nothing to ask, so the map just changes when the cards leave.
		for p in plays:
			WGDeck._add_area(passed, p, _editor.world.config.world_meters, _editor.world.size)
		await _show(cards, passed, shuffle, caption, plays)
		while not _edits.landed():
			await get_tree().process_frame
		return
	_draw.disabled = true
	_play.disabled = true
	_skip_all = not cutscenes
	_world_picks = not choose
	var so_far: Array[Dictionary] = deck.plays.filter(func(p): return not plays.has(p))
	var steps: Array[Dictionary] = [{"areas": passed, "plays": so_far.duplicate()}]
	if not choose:
		for p in plays:
			steps.append(_step_of(p, so_far))
	_start_steps(steps)
	await _hud.present(cards, shuffle, caption, true)
	_hud.narrate({}, _space.get_global_rect())
	# The map shows a card only once it has landed.
	_editor.plays = so_far.duplicate() if choose else deck.plays
	await _edits.take_step(await _edits.next_step(), not plays.is_empty())
	for i in plays.size():
		var play: Dictionary = plays[i]
		# A card that found no room has no play, so go by the play.
		var card: Dictionary = deck.cards[play.card]
		if choose:
			if not _world_picks:
				var cell: Vector2 = await _ask_place(card, play, chooser)
				if cell != Vector2.INF:
					deck.move(play, _editor.world, cell)
				_hud.narrate({}, _space.get_global_rect())
			_edits.begin_steps([_step_of(play, so_far)] as Array[Dictionary])
		var step: Dictionary = await _edits.next_step()
		if not _skip_all:
			if not _edits.reliefs.has(play.layer):
				_edits.reliefs[play.layer] = step.before
			await show_layer.call(play.layer)
			_hud.narrate(card, _space.get_global_rect())
			await _cutscene.show_card(card, play, step.bridge, step.fresh[play.layer], step.made.world, step.made.areas.get(play.layer, Rect2i()))
		_editor.plays = so_far.duplicate() if choose else deck.plays
		await _edits.take_step(step, i < plays.size() - 1)
	_hud.close()
	_editor.plays = deck.plays
	_list()
	for p in plays:
		landed.emit(p)
	_draw.disabled = false
	_play.disabled = false
	if _skip_all and not plays.is_empty():
		go_to.emit(plays[-1])


func _step_of(play: Dictionary, so_far: Array[Dictionary]) -> Dictionary:
	so_far.append(play)
	return {"areas": {play.layer: WGEffects.area_of(play, _editor.world.config.world_meters, _editor.world.size)},
			"plays": so_far.duplicate(), "layer": play.layer}


## Lets a player pick the place of a card in the 3D view. Returns a cell, or INF to leave it to the world.
func _ask_place(card: Dictionary, play: Dictionary, chooser: String) -> Vector2:
	_space.stop_driving()
	await show_layer.call(play.layer)
	_allowed = ImageTexture.create_from_image(deck.allowed_map(play, _editor.world))
	_placing = play
	_space.aiming = true
	# High enough to see where it could go, and tilted enough to see the land.
	_space.look_at_cell(play.at * _editor.world.size, maxf(_editor.world.config.world_meters * 0.62, play.radius * 4.0))
	_hud.ask_place(card, _space.get_global_rect(), chooser)
	_space.overlay.grab_focus()
	_show_zone(Vector2.INF)
	var cell: Vector2 = await _placed
	_placing = {}
	_space.aiming = false
	_space.terrain.show_zone({})
	_space.wake()
	_hud.grab_focus()
	return cell


## Draws the card's area under the cursor, in its own color or in red.
func _show_zone(cell: Vector2) -> void:
	var refusal := deck.refusal(_placing, _editor.world, cell) if cell != Vector2.INF else ""
	_hud.judge(refusal)
	var color := Color(str(_placing.color))
	# Dark cards would drown in the ground.
	color = color.lightened(clampf(0.75 - color.get_luminance() * 1.5, 0.08, 0.5)) if refusal == "" else Color("#d8412f")
	_space.terrain.show_zone(_placing, cell, color, _allowed)
	_space.wake()


func _on_view_input(event: InputEvent) -> void:
	if _placing.is_empty():
		return
	if event is InputEventMouseMotion:
		_show_zone(_space.cell_under(event.position))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var cell := _space.cell_under(event.position)
		_show_zone(cell)
		if cell != Vector2.INF and deck.refusal(_placing, _editor.world, cell) == "":
			_placed.emit(cell)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
		_world_picks = event.keycode == KEY_ESCAPE
		_space.overlay.accept_event()
		_placed.emit(Vector2.INF)


func _start_steps(steps: Array[Dictionary]) -> void:
	while _edits.busy():
		await get_tree().process_frame
	_edits.begin_steps(steps)


## The map is worked out while the cards are on show, and changes when they leave.
func _show(cards: Array, areas: Dictionary, shuffle: bool, caption := "", plays: Array = []) -> void:
	_edits.hold = true
	_finish(areas)
	_draw.disabled = true
	_play.disabled = true
	await _hud.present(cards, shuffle, caption)
	_edits.hold = false
	var on := _editor
	while not _edits.landed() and _editor == on:
		await get_tree().process_frame
	for p in plays if _editor == on else []:
		landed.emit(p)
	_draw.disabled = false
	_play.disabled = false


func _finish(areas: Dictionary) -> void:
	_editor.plays = deck.plays
	_edits.refresh(areas)
	_list()


func _list() -> void:
	_active.clear()
	for p in deck.plays:
		_active.add_item("%s (%s)" % [p.name, "stays" if p.lasts == 0 else "%d left" % (p.lasts - p.age)])
	if deck.plays.is_empty():
		_active.add_item("No cards at work")
	else:
		_active.select(_active.item_count - 1)
	_active.disabled = deck.plays.is_empty()
	_go.disabled = _active.disabled
	_end.disabled = _active.disabled
