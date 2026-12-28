@tool
class_name WGDeckTools
extends HFlowContainer
## The world deck's bar in the World tab, for trying out draws and single cards.

signal go_to(play: Dictionary)

var deck: WGDeck
## Shows a layer in the 3D view and returns when it is there. The World tab sets it.
var show_layer: Callable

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
	_scenes.button_pressed = true
	_scenes.tooltip_text = "Fly to every card and watch it happen"
	add_child(_scenes)
	visible = false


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
	_pick.clear()
	for id: String in deck.cards:
		_pick.add_item(deck.cards[id].name)
		_pick.set_item_metadata(_pick.item_count - 1, id)
	_list()


## What a game would call on its own trigger: draw, show the cards, then let them work.
func trigger(caption := "") -> void:
	if _hud.visible or deck == null:
		return
	var result := deck.trigger(_editor.world)
	if _scenes.button_pressed and _space.is_visible_in_tree():
		await _show_scenes(result.drawn, result.plays, result.passed, true, caption)
		return
	await _show(result.drawn, result.areas, true, caption)
	if not result.plays.is_empty():
		go_to.emit(result.plays[-1])


func play(id: String) -> void:
	if _hud.visible or deck == null:
		return
	var result := deck.play_card(id, _editor.world)
	if result.play.is_empty():
		_hud.say("%s finds no room on this map." % deck.cards[id].name)
		return
	if _scenes.button_pressed and _space.is_visible_in_tree():
		await _show_scenes([deck.cards[id]], [result.play], {}, false)
		return
	await _show([deck.cards[id]], result.areas, false)
	go_to.emit(result.play)


## The same, with a cutscene for every card. The first step settles the older cards, and each card
## then adds its own change to the one before.
func _show_scenes(cards: Array, plays: Array, passed: Dictionary, shuffle: bool, caption := "") -> void:
	_draw.disabled = true
	_play.disabled = true
	_skip_all = false
	var so_far: Array[Dictionary] = deck.plays.filter(func(p): return not plays.has(p))
	var steps: Array[Dictionary] = [{"areas": passed, "plays": so_far.duplicate()}]
	for p in plays:
		so_far.append(p)
		steps.append({"areas": {p.layer: WGEffects.area_of(p, _editor.world.config.world_meters, _editor.world.size)},
				"plays": so_far.duplicate(), "layer": p.layer})
	_start_steps(steps)
	await _hud.present(cards, shuffle, caption, true)
	_hud.narrate({}, _space.get_global_rect())
	for i in steps.size():
		var step: Dictionary = await _edits.next_step()
		if i == 0:
			_edits.take_step(step)
			continue
		var play: Dictionary = plays[i - 1]
		if not _skip_all:
			if not _edits.reliefs.has(play.layer):
				_edits.reliefs[play.layer] = step.before
			await show_layer.call(play.layer)
			# A card that found no room has no play, so go by the play.
			var card: Dictionary = deck.cards[play.card]
			_hud.narrate(card, _space.get_global_rect())
			await _cutscene.show_card(card, play, step.bridge, step.fresh[play.layer], step.made.world, step.made.areas.get(play.layer, Rect2i()))
		_edits.take_step(step)
	_hud.close()
	_editor.plays = deck.plays
	_list()
	_draw.disabled = false
	_play.disabled = false
	if _skip_all and not plays.is_empty():
		go_to.emit(plays[-1])


func _start_steps(steps: Array[Dictionary]) -> void:
	while _edits.busy():
		await get_tree().process_frame
	_edits.begin_steps(steps)


## The map is worked out while the cards are on show, and changes when they leave.
func _show(cards: Array, areas: Dictionary, shuffle: bool, caption := "") -> void:
	_edits.hold = true
	_finish(areas)
	_draw.disabled = true
	_play.disabled = true
	await _hud.present(cards, shuffle, caption)
	_edits.hold = false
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
