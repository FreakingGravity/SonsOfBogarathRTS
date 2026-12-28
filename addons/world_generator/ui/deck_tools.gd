@tool
class_name WGDeckTools
extends HFlowContainer
## The world deck's bar in the World tab, for trying out draws and single cards.

signal go_to(play: Dictionary)

var deck: WGDeck

var _editor: WGEditor
var _edits: WGEditTools
var _hud: WGDeckHud
var _draw: Button
var _pick: OptionButton
var _play: Button
var _active: OptionButton
var _go: Button
var _end: Button


func setup(edits: WGEditTools, hud: WGDeckHud) -> void:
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
	await _show([deck.cards[id]], result.areas, false)
	go_to.emit(result.play)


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
