@tool
extends Control
## The World tab in the editor. Also runs on its own as the project's main scene.

const PLAYER_COLORS: Array[Color] = [Color("#e0483b"), Color("#3f7fe0"), Color("#f0c02f"),
	Color("#9a55d8"), Color("#f08a2f"), Color("#32c7c0"), Color("#e873b5"), Color("#ffffff"),
	Color("#8a5a2b"), Color("#9be04a"), Color("#2f3f8f"), Color("#7a7a7a"),
	# For nations that split off.
	Color("#1f6b3a"), Color("#c3b4e6"), Color("#5a1440")]
const SEA_RING := Color("#5fe0ff")
const INK := Color("#151715")
const TEXT := Color("#d8dcd0")
const MUTED := Color("#8f978a")
const HELP_FLY := "Drag: move    Right-drag: turn    Wheel: zoom    WASD, Q, E: fly"
const HELP_EDIT := "Drag: brush    Right-drag: turn    Middle-drag: move    Wheel: zoom    [ ]: brush size    Ctrl+Z, Ctrl+Y"
const HELP_DRIVE := "WASD: drive    Shift: boost    Space: brake, and steer to drift    Gas and brake together: burnout    Drag: look around    Esc: leave the car"

## A new or opened world is on show. made is false when nothing came of it.
signal shown(made: bool)

var world: WGWorld
## Whether to make a world right away. WGGameShell asks for one itself.
var autostart := true
## The panel, the toolbar and its rows. The game hides them until F1.
var dev := true: set = _set_dev
## Whether the player chooses where the town starts on every new island. Time stands still until then.
var settles := false:
	set(v):
		settles = v
		if _town_hud:
			_town_hud.settles = v

## Whether land that the player has never seen is hidden. See WGFog.
var fogged := false:
	set(on):
		fogged = on
		if _fog:
			_fog.enabled = on
			_space.towns.dirty = true
			_space.landmarks.dirty = true
			_space.visitors.dirty = true
			_space.wake()
		if _show_fog:
			_show_fog.set_pressed_no_signal(on)

## How the nation of the player looks and speaks. Change it with wear().
var nation := WGNation.new()
## The tables that have the lines to choose from.
var _words: WGTables

var _panel: Control
var _toolbar: Control
var _config := WGConfig.new()
var _generator: WGGenerator
var _thread: Thread
var _images := {}
var _fields := {}
var _fields_size: OptionButton
var _map: Control
var _space: WGView3D
var _in_3d: CheckButton
var _tools_3d: HFlowContainer
var _legend: Label
var _help: Label
var _pixels_row: HBoxContainer
var _drive: Button
var _edit: Button
var _edit_tools: WGEditTools
var _editor: WGEditor
## Hand edits by seed, put back when that seed is generated again. Lasts until Godot closes.
var _kept := {}
## Creatures from the lobby, as WGCreatures.to_dict(), for the next fresh world.
var brought := {}
var _warnings: PackedStringArray = []
var _pictures := {}
var _deck: WGDeck
var _deck_tools: WGDeckTools
var _vote_hud: WGVoteHud
var _hud: WGDeckHud
var _show_deck: Button
var _bogarite: WGBogarite
var _bogarite_tools: WGBogariteTools
var _creatures: WGCreatures
var _creature_tools: WGCreatureTools
var _creature_hud: WGCreatureHud
var _show_creatures: Button
var _giants: WGGiants
var _dragon: WGDragon
var _visitor_tools: WGVisitorTools
var _dragon_hud: WGDragonHud
var _towns: WGTowns
var _town_tools: WGTownTools
var _town_hud: WGTownHud
var _photos: WGCardPhotos
var _armies: WGArmies
var _battle_hud: WGBattleHud
var _battles: Array[Dictionary] = []
var _show_town: Button
## The campaign of WGCampaign, its chart, and the world cards it still has to show: [card, caption].
var _campaign: WGCampaign
var _fog: WGFog
var _show_fog: CheckBox
var _voyage_hud: WGVoyageHud
var _guild_hud: WGGuildHud
var _market_hud: WGMarketHud
var _research_tree: WGResearchTree
var _shows: Array[Array] = []
var _showing := false
## A world card is landing while the game goes on.
var _landing := false
## The round of the card that the player is placing, or 0.
var _round := 0
var _sails := false
## Whether the player's nation goes on running itself on the next island.
var _runs_on := false
## Whether the player chooses their world cards also while their nation runs itself. Off when nobody sits there, as in
## tests/pc_check.gd.
var asks := true
## 3D data by layer, made the first time a layer is shown.
var _reliefs := {}
var _relief_thread: Thread
var _view: OptionButton
var _status: Label
var _bar: ProgressBar
var _info: Label
var _hover: Label
var _build: Button
var _save: Button
var _open: Button
var _show_resources: CheckBox
var _dialog: FileDialog
var _zoom := 1.0
var _center := Vector2(0.5, 0.5)
var _dot_colors := {}


func _ready() -> void:
	# The editor instantiates this scene to edit it too. Only build the interface when it is used.
	if Engine.is_editor_hint() and get_tree().edited_scene_root == self:
		return
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_contents = true
	_build_ui()
	if autostart and not Engine.is_editor_hint():
		generate()


func _exit_tree() -> void:
	if _generator:
		_generator.cancelled = true
	for t: Thread in [_thread, _relief_thread]:
		if t and t.is_started():
			t.wait_to_finish()


func _set_dev(on: bool) -> void:
	dev = on
	if _panel == null:
		return
	_panel.visible = on
	_toolbar.visible = on
	_hover.visible = on
	if not on:
		# Nothing may stay switched on that only the toolbar can switch off.
		_edit.set_pressed_no_signal(false)
		_show_resources.set_pressed_no_signal(false)
		_in_3d.set_pressed_no_signal(true)
	_refresh_view()


## fresh forgets what was done on this seed before.
func generate(fresh := false) -> void:
	if _thread and _thread.is_started():
		return
	var tables := WGTables.load_default()
	if not tables.errors.is_empty():
		_status.text = "Fix the roll tables first:\n" + "\n".join(tables.errors)
		shown.emit.call_deferred(false)
		return
	for key in _fields:
		_config.set(key, _fields[key].value)
	_config.size = _fields_size.get_selected_id()
	_generator = WGGenerator.new(tables)
	_generator.progress.connect(_on_progress, CONNECT_DEFERRED)
	_keep_edits()
	if fresh:
		_kept.erase(_config.world_seed)
		if not brought.is_empty():
			_kept[_config.world_seed] = [null, {}, {}, brought, {}, {}, {}, {}]
			brought = {}
	_set_busy(true)
	_thread = Thread.new()
	_thread.start(_work.bind(_config.duplicate(), _generator, _kept.get(_config.world_seed, [null, {}, {}, {}, {}, {}, {}, {}])))


func _keep_edits() -> void:
	if _editor == null:
		return
	if _editor.edits.is_empty() and _deck.draws == 0 and _bogarite.untouched() and _creatures.untouched() and _giants.untouched() and _dragon.untouched() and _towns.untouched() and _campaign.untouched():
		_kept.erase(_editor.base.config.world_seed)
	else:
		_kept[_editor.base.config.world_seed] = [_editor.edits, _deck.to_dict(), _bogarite.to_dict(), _creatures.to_dict(), _giants.to_dict(), _dragon.to_dict(), _towns.to_dict(), _campaign_notes()]


## The campaign, with what the player has seen of this island.
func _campaign_notes() -> Dictionary:
	var out := _campaign.to_dict()
	if _fog and _fog.exists():
		out.fog = _fog.to_dict()
	return out


## Starts to look at a new island with the eyes of the player. known is what they saw of it before.
func _open_fog(known: Dictionary) -> void:
	_fog = WGFog.new(_towns, _armies, _armies.nodes)
	_fog.enabled = fogged
	_fog.player = _town_hud.player
	if _fog.exists():
		_fog.keen = clampf(_creatures.creature(_fog.player).get("traits", {}).get("sight", 1.0), 0.7, 1.6)
	_fog.recall(known)
	_fog.look()
	_fog.found.connect(func(them: int): _town_hud.announce("You have found the town of nation %d." % (them + 1)))
	_space.fog = _fog
	_voyage_hud.met = _fog.met


## With a voyage, the world is the next island of that campaign, and the islands before have left their marks on it.
func _work(config: WGConfig, generator: WGGenerator, kept: Array, voyage: WGCampaign = null) -> void:
	var t := Time.get_ticks_msec()
	var made := generator.generate(config)
	if voyage:
		# Everybody who came along needs room.
		for i in 3:
			if made == null or made.starts.size() >= voyage.wins.size():
				break
			config.world_seed += 1
			made = generator.generate(config)
	var editor: WGEditor
	if made:
		if voyage:
			kept = [null, voyage.mark(made, WGTables.load_default()).to_dict(), {}, kept[3], {}, {}, {}, voyage.to_dict()]
		editor = WGEditor.new(made, kept[0])
		editor.plays.assign(kept[1].get("plays", []))
		made.deck = kept[1]
		made.bogarite = kept[2]
		made.creatures = kept[3]
		made.giants = kept[4]
		made.dragon = kept[5]
		made.towns = kept[6]
		made.campaign = kept[7]
		editor.apply_all()
	var images := _draw_images(editor.world) if editor else {}
	# The first army that walks into a cave or the sea would hold up the game for a moment without these.
	var charted := WGTowns.prepare(editor.world, ["rough land", "rough deep", "rough land+sea"] if editor.world.underground else []) if editor else {}
	_finish.call_deferred(editor, images, charted, (Time.get_ticks_msec() - t) / 1000.0)


## A new world waits while cards are drawn, placed or shown, because they belong to the old one.
func _cards_done() -> void:
	while _hud.visible or _creature_hud.visible or _dragon_hud.visible or _battle_hud.visible or _showing or _landing:
		_status.text = "World cards are being played."
		await get_tree().process_frame


func _draw_images(w: WGWorld) -> Dictionary:
	var images := {}
	for view in [WGRender.View.SURFACE, WGRender.View.HEIGHT, WGRender.View.ROUTES]:
		images[Vector2i(view, 0)] = WGRender.image(w, view)
	for layer in w.underground.size():
		images[Vector2i(WGRender.View.UNDERGROUND, layer)] = WGRender.image(w, WGRender.View.UNDERGROUND, layer)
	return images


func _finish(editor: WGEditor, images: Dictionary, charted: Dictionary, seconds: float) -> void:
	await _cards_done()
	_thread.wait_to_finish()
	_set_busy(false)
	if editor == null:
		_status.text = "Stopped."
		shown.emit(false)
		return
	var made := editor.world
	show_world(editor, images)
	_towns.adopt(charted)
	if _sails:
		_sails = false
		_show_settings(made.config)
		if _show_town.button_pressed:
			_go_to_town()
	_status.text = "Built in %.1f s" % seconds
	if not editor.edits.is_empty() or not editor.plays.is_empty():
		_status.text += ", with your edits and cards put back"
	if made.attempts > 1:
		_status.text += " after %d rerolls" % (made.attempts - 1)
	if made.starts.is_empty():
		_status.text += "\nNo room for %d nations. Use fewer, or change the amount of land." % made.config.nations()
	elif made.fairness.total < made.config.fairness_target:
		_status.text += "\nBelow the fairness target. This is the fairest map found."
	shown.emit(true)


func show_world(editor: WGEditor, images: Dictionary) -> void:
	_keep_edits()
	var w := editor.world
	world = w
	_editor = editor
	_images.clear()
	_reliefs.clear()
	_warnings.clear()
	_pictures = images
	_edit_tools.open(editor)
	var tables := WGTables.load_default()
	_deck = WGDeck.from_dict(editor.base.deck, tables) if editor.base.deck else WGDeck.new(tables, w.final_seed)
	editor.base.deck = {}
	_deck_tools.open(_deck, editor)
	_bogarite = WGBogarite.from_dict(editor.base.bogarite, w, tables)
	editor.base.bogarite = {}
	_bogarite_tools.open(_bogarite, w)
	_creatures = WGCreatures.from_dict(editor.base.creatures, w, tables)
	editor.base.creatures = {}
	_space.herds.creatures = _creatures
	_space.herds.show_world(w)
	_creature_tools.open(_creatures, w)
	_giants = WGGiants.from_dict(editor.base.giants, w, tables)
	editor.base.giants = {}
	_dragon = WGDragon.from_dict(editor.base.dragon, w, tables, _bogarite)
	editor.base.dragon = {}
	_space.following = ""
	_space.visitors.creatures = _creatures
	_space.visitors.giants = _giants
	_space.visitors.dragon = _dragon
	_space.landmarks.dragon = _dragon
	_towns = WGTowns.from_dict(editor.base.towns, w, tables)
	editor.base.towns = {}
	if _towns.makes and _towns.makes.exists():
		_towns.makes.look(w, editor.plays)
		_deck.hearths = _towns.makes.hearths()
	_town_hud.book.hud_cards = _deck.cards
	_photos.pose(_creatures, 0, tables)
	if _sails and _runs_on and not _towns.towns.is_empty():
		_towns.towns[0].auto = true
	_towns.habit_ids = _creatures.habits(tables.habits)
	_towns.crops.eaten = _creatures.eats(tables.crops)
	_towns.sharp = _creatures.sharp()
	_towns.natures = _creatures.natures(_towns.rules.get("nature", {}))
	_space.towns.world = w
	_space.towns.creatures = _creatures
	_space.towns.towns = _towns
	_clear_ground()
	_battles.clear()
	_armies = WGArmies.new(_towns, tables, _bogarite)
	_armies.battle_due.connect(func(war: Dictionary): _battles.append(war); _next_battle.call_deferred())
	_space.towns.armies = _armies
	_campaign = WGCampaign.from_dict(editor.base.campaign, tables)
	var known: Dictionary = editor.base.campaign.get("fog", {})
	editor.base.campaign = {}
	_campaign.open(_armies, w.config)
	_campaign.omen.connect(func(card: String, number: int): _shows.append([card, "Omen %d" % number]); _next_show.call_deferred())
	_campaign.cards_due.connect(func(number: int): _play_round.call_deferred(number))
	_campaign.stirred.connect(func(number: int): _stir.call_deferred(number))
	_bogarite.world_due.connect(func(who: int): _shrine_card.call_deferred(who))
	_campaign.ended.connect(_on_island_over)
	_shows.clear()
	_guild_hud.close()
	_market_hud.close()
	_research_tree.close()
	_town_hud.open(_towns, _armies, _campaign)
	_town_tools.open(_towns, _armies, _campaign)
	_open_fog(known)
	_voyage_hud.arrive(_campaign, _space.towns.colors)
	wear(nation)
	_visitor_tools.open(_giants, _dragon)
	_space.landmarks.bogarite = _bogarite
	_space.landmarks.towns = _towns
	_space.landmarks.nodes = _armies.nodes
	_space.landmarks.color = Color(str(tables.bogarite.color))
	_space.landmarks.world = w
	_space.war_map.show_world(w, _campaign)
	for key in images:
		_images[key] = ImageTexture.create_from_image(images[key])
	_dot_colors.clear()
	for r in w.resource_types:
		_dot_colors[r.id] = Color(str(r.color))
	var chosen := maxi(_view.selected, 0)
	_view.clear()
	for title in ["Surface", "Height", "Routes and cliffs"]:
		_view.add_item(title)
	for layer in w.underground.size():
		_view.add_item("Underground %d" % (layer + 1))
	_view.select(mini(chosen, _view.item_count - 1))
	_describe_world()
	_save.disabled = false
	_refresh_view()


## Goes to the player's hearth as soon as there is land to look at.
func _go_to_town() -> void:
	while _space.terrain.relief == null:
		await get_tree().process_frame
	_town_tools.go_home()


## Shows the next battle the player takes part in. The map waits.
func _next_battle() -> void:
	if _battles.is_empty() or _battle_hud.visible:
		return
	_town_hud._let_go()
	_battle_hud.open(_battles.pop_front(), _armies, WGTables.load_default(), _space, _town_hud.player)


## Plays the world cards that omens and the end of the world bring, one after the other. The towns wait.
func _next_show() -> void:
	if _showing:
		return
	_showing = true
	while not _shows.is_empty():
		while _hud.visible or _creature_hud.visible or _dragon_hud.visible or _battle_hud.visible or not _battles.is_empty() or _edit_tools.busy():
			await get_tree().process_frame
		var show: Array = _shows.pop_front()
		_deck.hearths = _towns.makes.hearths() if _towns.makes and _towns.makes.exists() else []
		_town_hud._let_go()
		# Time passes for the cards once in a round, however long that is.
		await _deck_tools.play_for_world(show[0], show[1], func(p: Dictionary): p.lasts = _towns.makes.rounds(p.lasts) if _towns.makes.exists() else p.lasts)
	_showing = false
	if not _campaign.over.is_empty():
		_voyage_hud.open(_town_hud.player)
	elif _show_town.button_pressed:
		_town_tools.go_home()


## A world card with what it does to towns added to its rule.
func _ballot_card(id: String) -> Dictionary:
	var c: Dictionary = _deck.cards[id].duplicate()
	var rules := _towns.makes.rules
	if c.effects.any(func(e): return e.do == "water" and float(e.metres) > 0.0):
		c.rule += " " + str(rules.get("flood_text", ""))
	for woe: Dictionary in rules.woes.values():
		if id in woe.cards:
			c.rule += " " + str(woe.get("text", "")).get_slice(". ", 1)
	c.minutes = roundi(_towns.makes.rounds(int(c.get("lasts", 0))) * float(rules.card_seconds) / 60.0)
	return c


## A new round of world cards. That of the player waits beside the map until they take it, and the other one lands at
## once. The game goes on meanwhile. The other nations only live with it. While the nation of the player runs itself, the
## game stops for their card instead, see _ask_card().
func _play_round(number: int) -> void:
	var makes := _towns.makes
	var campaign := _campaign
	while _landing or _showing or not _shows.is_empty() or not _battles.is_empty() or _battle_hud.visible:
		await get_tree().process_frame
		if campaign != _campaign:
			return
	if not campaign.over.is_empty():
		return
	_landing = true
	var me: int = _town_hud.player
	var round := campaign.round_number()
	_deck.hearths = makes.hearths()
	campaign.waiting = []
	var ages := true
	for hand in makes.deal(_deck, number):
		var by: int = hand.player
		if by == me and (asks or not _towns.towns[me].auto):
			campaign.waiting = Array(hand.cards)
			continue
		var play: Dictionary = await _deck_tools.play_quietly(makes.choice(by, hand.cards, number), makes.tame,
			func(p: Dictionary) -> Vector2: return makes.aim(by, _deck, p), ages)
		ages = false
		if play:
			_town_hud.world_card(by, play)
			makes.offer(play.card, round, play, _editor.base)
	if ages:
		await _deck_tools.play_quietly("")
	_landing = false
	if campaign.waiting:
		if _towns.towns[me].auto:
			_ask_card()
		else:
			_town_hud.announce("A world card has reached you. Pick it up when you are ready.")


## Puts the card of the player on the table by itself, and the game waits for them. Whoever lets their nation run itself
## may not be looking for a card beside the map. Something in the hand, a ride or an open window comes first.
func _ask_card() -> void:
	var campaign := _campaign
	while _landing or _visitor_tools.busy.call() or _town_hud._pressed or _space.driving or _space.editing:
		await get_tree().process_frame
		if campaign != _campaign:
			return
	_take_card(true)


## The player picks up their world card. Only now the game waits, until it has landed or they put it back.
## With unasked, the table opened by itself.
func _take_card(unasked := false) -> void:
	var makes := _towns.makes
	var me: int = _town_hud.player
	if _showing or _landing or _campaign.waiting.is_empty() or not _campaign.over.is_empty():
		return
	_showing = true
	_town_hud._let_go()
	var ids := PackedStringArray(_campaign.waiting)
	var lessons := {}
	for id in ids:
		lessons[id] = makes.lessons(me, id)
	_town_hud.paint_makes()
	var taken := await _vote_hud.ask([{"player": me, "cards": Array(ids).map(func(id): return _ballot_card(id)), "own": true}], lessons, makes.of(me).own, me, _space.towns.colors, _town_hud.book.make_art, unasked)
	if taken != "":
		_campaign.waiting = []
		_deck.hearths = makes.hearths()
		_round = _campaign.round_number()
		await _deck_tools.play_chosen(taken, "Choose where your card lands.", makes.tame, func(p: Dictionary) -> Vector2: return makes.wild(_deck, p))
		_round = 0
	_showing = false
	if not _shows.is_empty():
		_next_show()
	elif taken != "" and _show_town.button_pressed:
		_town_tools.go_home()


## The nations have learned so much that the world answers: a card of its own lands somewhere in the wild.
func _stir(number: int) -> void:
	var makes := _towns.makes
	var campaign := _campaign
	while _landing or _showing or not _shows.is_empty() or not _battles.is_empty() or _battle_hud.visible:
		await get_tree().process_frame
		if campaign != _campaign:
			return
	if not campaign.over.is_empty() or makes == null or not makes.exists():
		return
	var hands := makes.deal(_deck, campaign.round_number() + 2000 + number)
	if hands.is_empty() or hands[0].cards.is_empty():
		return
	_landing = true
	_deck.hearths = makes.hearths()
	var play: Dictionary = await _deck_tools.play_quietly(hands[0].cards[0], makes.tame, func(p: Dictionary) -> Vector2: return makes.wild(_deck, p), false)
	if play:
		_town_hud.announce("The nations have learned so much that the world answers: %s." % _deck.cards[play.card].name)
	_landing = false


## Three spheres lie on a shrine: its nation plays a world card of its own. That of the player comes like any other, and
## waits beside the map until it is taken.
func _shrine_card(who: int) -> void:
	var makes := _towns.makes
	var campaign := _campaign
	while _landing or _showing or not _shows.is_empty() or not _battles.is_empty() or _battle_hud.visible or (who == _town_hud.player and not campaign.waiting.is_empty()):
		await get_tree().process_frame
		if campaign != _campaign:
			return
	if not campaign.over.is_empty():
		return
	var number: int = campaign.round_number() + 1000 + _bogarite.nations[who].get("called", 0)
	_bogarite.nations[who].called = _bogarite.nations[who].get("called", 0) + 1
	var hands := makes.deal(_deck, number)
	var cards: PackedStringArray = hands[0].cards if hands else PackedStringArray()
	if cards.is_empty():
		return
	if who == _town_hud.player and (asks or not _towns.towns[who].auto):
		campaign.waiting = Array(cards)
		if _towns.towns[who].auto:
			_ask_card()
			return
		_town_hud.announce("Your shrine has been heard. Pick up the world card and choose where it lands.")
		return
	_landing = true
	_deck.hearths = makes.hearths()
	var play: Dictionary = await _deck_tools.play_quietly(makes.choice(who, cards, number), makes.tame, func(p: Dictionary) -> Vector2: return makes.aim(who, _deck, p), false)
	if play:
		_town_hud.world_card(who, play)
	_landing = false


func _on_island_over(outcome: Dictionary) -> void:
	_town_hud._let_go()
	if outcome.how == "doom":
		_shows.append([_campaign.ending(outcome.ending).scene, "The end of the world"])
	_next_show.call_deferred()


## Everybody gets on the boat: the next island of this campaign, or a new campaign in another sea.
func _on_sail(fresh: bool) -> void:
	if _thread and _thread.is_started():
		return
	var tables := WGTables.load_default()
	var next: WGCampaign = null
	var config: WGConfig
	var crew := {}
	if fresh:
		config = WGConfig.from_dict(_campaign.first)
		config.world_seed = randi() & 0x7FFFFFFF
	else:
		# The island left behind stays as it was.
		_keep_edits()
		next = WGCampaign.from_dict(_campaign.to_dict(), tables)
		next.armies = _campaign.armies
		next.towns = _campaign.towns
		next.sail()
		# The creatures of the nations come along, and with them the way they build. Those set loose stay behind.
		crew = _creatures.to_dict()
		crew.spawned = []
		config = next.config()
	_generator = WGGenerator.new(tables)
	_generator.progress.connect(_on_progress, CONNECT_DEFERRED)
	_generator.progress.connect(func(_step: String, share: float): _voyage_hud.sailed = share, CONNECT_DEFERRED)
	_set_busy(true)
	_sails = true
	_runs_on = not fresh and _towns.towns[0].auto
	_thread = Thread.new()
	_thread.start(_work.bind(config, _generator, [null, {}, {}, crew, {}, {}, {}, {}], next))


func _on_battle_closed() -> void:
	_space.towns.dirty = true
	_space.landmarks.dirty = true
	_bogarite_tools.refresh()
	_space.wake()
	_next_battle()


## Keeps plants off the lair and the towns.
func _clear_ground() -> void:
	var cells := PackedVector2Array(_dragon.lair_cells())
	cells.append_array(_space.towns.clearings())
	_space.scenery.keep_clear = cells


## A building was set down, by the player or by another nation.
func _on_town_grew(cell: Vector2) -> void:
	_clear_ground()
	var reach := 40.0 / world.cell_meters()
	_space.scenery.clear_area(Rect2(cell - Vector2.ONE * reach, Vector2.ONE * reach * 2.0))
	_space.towns.dirty = true
	_space.wake()


## A city reaches further out than before.
func _on_city_grew(cell: Vector2, meters: float) -> void:
	_clear_ground()
	var reach := meters / world.cell_meters()
	_space.scenery.clear_area(Rect2(cell - Vector2.ONE * reach, Vector2.ONE * reach * 2.0))
	_space.wake()


func _describe_world() -> void:
	var w := world
	var f := w.fairness
	var at_sea := w.starts.filter(func(s): return s.home == "sea").size()
	_info.text = "Fairness %d%%\n  Land %d%%   Resources %d%%\n  Rivals %d%%   Entrances %d%%\n  Bogarite %d%%\n%d land and %d underwater nations\n%d entrances, %d shafts\n%d resource nodes" % [
		f.total * 100, f.land * 100, f.resources * 100, f.rivals * 100, f.entrances * 100, f.get("bogarite", 0.0) * 100,
		w.starts.size() - at_sea, at_sea, w.entrances.size(), w.shafts.size(), w.resources.size()]
	if not _warnings.is_empty():
		_info.text += "\n\nCheck the map:\n" + "\n".join(_warnings)


## What the towns and creatures need to know about a changed world. This runs on a thread, before anybody sees it.
func _prepare(w: WGWorld, creatures: WGCreatures, maps: Array, stand: Array[Dictionary]) -> Dictionary:
	return {"herds": creatures.herds_of(w), "towns": WGTowns.prepare(w, maps, stand)}


## An edit was worked out. Redraws only what changed.
func _on_world_changed(w: WGWorld, areas: Dictionary, pictures: Dictionary) -> void:
	world = w
	for key: Vector2i in pictures:
		var area: Rect2i = areas[key.y if key.x == WGRender.View.UNDERGROUND else -1]
		_pictures[key].blit_rect(pictures[key], Rect2i(Vector2i.ZERO, area.size), area.position)
		_images[key].update(_pictures[key])
	if areas.has(_layer()):
		_space.scenery.replant(w, areas[_layer()])
	_bogarite.use(w)
	_bogarite_tools.world = w
	var ready := _edit_tools.prepared
	_creatures.use(w, ready.get("herds", [] as Array[Dictionary]))
	_creature_tools.world = w
	_giants.use(w)
	_towns.use(w, ready.get("towns", {}))
	if _towns.makes:
		_towns.makes.look(w, _editor.plays)
	_armies.use(w)
	_space.towns.world = w
	_space.towns.dirty = true
	_space.visitors.dirty = true
	_space.herds.show_world(w)
	_space.landmarks.world = w
	_space.war_map.show_world(w)
	_describe_world()
	_map.queue_redraw()
	_space.wake()


func _on_progress(step: String, fraction: float) -> void:
	_status.text = step
	_bar.value = fraction


func _set_busy(busy: bool) -> void:
	_build.disabled = busy
	_open.disabled = busy
	_bar.visible = busy
	if busy:
		_save.disabled = true
	else:
		_save.disabled = world == null


# --- Map -----------------------------------------------------------------------------------

func _view_key() -> Vector2i:
	var i := maxi(_view.selected, 0)
	return Vector2i(i, 0) if i < 3 else Vector2i(WGRender.View.UNDERGROUND, i - 3)


## The layer on show: -1 for the surface, 0 and up for caves.
func _layer() -> int:
	var key := _view_key()
	return key.y if key.x == WGRender.View.UNDERGROUND else -1


## Brings the flat map or the 3D view up to date with the chosen view.
func _refresh_view() -> void:
	_map.visible = not _in_3d.button_pressed
	_space.visible = _in_3d.button_pressed
	_tools_3d.visible = _in_3d.button_pressed
	_legend.visible = not _in_3d.button_pressed
	_edit_tools.show_layer(_layer(), _in_3d.button_pressed and _edit.button_pressed and not _space.driving)
	_deck_tools.visible = dev and _in_3d.button_pressed and _show_deck.button_pressed
	_bogarite_tools.visible = _deck_tools.visible
	_creature_tools.visible = dev and _in_3d.button_pressed and _show_creatures.button_pressed
	_visitor_tools.visible = _creature_tools.visible
	_town_tools.running = _in_3d.button_pressed and _show_town.button_pressed
	_town_tools.visible = dev and _town_tools.running
	_space.herds.settled = _town_tools.running
	_town_hud.show_hand(_town_tools.running and (_layer() == _town_tools.layer() or not _town_hud.unsettled()) and not _space.driving)
	_help.text = HELP_DRIVE if _space.driving else (HELP_EDIT if _edit.button_pressed else HELP_FLY)
	_map.queue_redraw()
	if world == null or not _in_3d.button_pressed:
		return
	var layer := _layer()
	if _reliefs.has(layer):
		_space.scenery.world = world
		_space.show_relief(_reliefs[layer])
		var key := _view_key()
		_space.terrain.set_overlay(_images[key] if key.x in [WGRender.View.HEIGHT, WGRender.View.ROUTES] else null)
		_space.wake()
	elif _relief_thread == null:
		_hover.text = "Preparing the 3D view..."
		_relief_thread = Thread.new()
		_relief_thread.start(_make_relief.bind(world, layer))


func _make_relief(w: WGWorld, layer: int) -> void:
	_on_relief.call_deferred(w, WGRelief.build(w, layer))


func _on_relief(w: WGWorld, relief: WGRelief) -> void:
	_relief_thread.wait_to_finish()
	_relief_thread = null
	_hover.text = ""
	# The world may have been replaced in the meantime.
	if w == world:
		_reliefs[relief.layer] = relief
	_refresh_view()


func _map_rect() -> Rect2:
	var side := minf(_map.size.x, _map.size.y) * _zoom
	return Rect2(_map.size * 0.5 - _center * side, Vector2(side, side))


func _draw_map() -> void:
	_map.draw_rect(Rect2(Vector2.ZERO, _map.size), INK)
	if world == null or not _images.has(_view_key()):
		return
	var rect := _map_rect()
	_map.draw_texture_rect(_images[_view_key()], rect, false)
	var scale_px := rect.size.x / world.size
	var bounds := Rect2(Vector2.ZERO, _map.size).grow(20.0)
	_draw_markers(_map, clampf(_zoom * 1.6, 2.0, 6.0), func(cell: Vector2) -> Vector2:
		var p := rect.position + cell * scale_px
		return p if bounds.has_point(p) else Vector2.INF)


func _draw_markers_3d(canvas: Control) -> void:
	if world == null or _space.terrain.relief == null or _space.directed:
		return
	# Far away the dots would hide the map, so they shrink with it.
	if _space.driving:
		# Only the way to the next places, not a screen full of dots.
		_draw_speed(canvas)
		return
	var near := _space.distance() / world.config.world_meters
	_draw_markers(canvas, clampf(2.0 / sqrt(maxf(near, 0.05)), 2.0, 6.0), _space.to_screen)
	if not dev or _space.war_map.covers():
		return
	var text := "%s terrain triangles" % String.num_int64(_space.triangles()).insert(maxi(str(_space.triangles()).length() - 3, 1), ",")
	canvas.draw_string(get_theme_default_font(), Vector2(10, canvas.size.y - 10), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(TEXT, 0.6))


func _draw_speed(canvas: Control) -> void:
	var car := _space.car
	var text := "%d km/h" % absf(car.speed * 1.6)
	if car.under:
		text += "    %d m deep" % maxf(-car.altitude() / _space.terrain.height_scale, 0.0)
	elif car.mode == WGCar.Mode.WINGS and car.airborne:
		text += "    %d m up" % (car.altitude() / _space.terrain.height_scale)
	_draw_outlined(canvas, Vector2(16, canvas.size.y - 18), text, 28, TEXT)
	var at := Vector2(16, canvas.size.y - 54)
	for i in WGCar.MODE_NAMES.size():
		var title := "%d %s" % [i + 1, WGCar.MODE_NAMES[i]]
		_draw_outlined(canvas, at, title, 16, SEA_RING if i == car.mode else TEXT)
		at.x += get_theme_default_font().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 18.0
	_draw_outlined(canvas, Vector2(16, canvas.size.y - 80), _car_tip(car), 14, TEXT)


## What Space and C do right now.
func _car_tip(car: WGCar) -> String:
	if car.under and car.mode != WGCar.Mode.SUBMARINE:
		return ""
	if car.under or (car.mode == WGCar.Mode.WINGS and car.airborne):
		return "Space: up    C: down"
	if car.mode == WGCar.Mode.WINGS:
		return "Gas and Space: take off" if car.speed > WGCar.LIFT_SPEED else "Go faster to take off"
	if car.mode == WGCar.Mode.SUBMARINE:
		return "Drive into deep water to dive"
	return ""


func _draw_outlined(canvas: Control, at: Vector2, text: String, size: int, color: Color) -> void:
	var font := get_theme_default_font()
	canvas.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 8 if size > 20 else 5, INK)
	canvas.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


## Draws every marker of the current layer. place turns a cell into a screen position, or INF.
func _draw_markers(canvas: Control, dot: float, place: Callable) -> void:
	var layer := _layer()
	var font := get_theme_default_font()
	var middle := Vector2(0.5, 0.5)
	# The war map has signs of its own for all but the resources and the cards.
	var inked := canvas != _map and _space.war_map.shown()
	# The flat map is only for making worlds, so it shows everything.
	var everywhere := place
	if canvas != _map and _fog and _fog.enabled:
		place = func(cell: Vector2) -> Vector2: return Vector2.INF if _fog.hides(cell, layer) else everywhere.call(cell)
	if _show_resources.button_pressed:
		for n in world.resources:
			if n.layer != layer:
				continue
			var p: Vector2 = place.call(Vector2(n.pos) + middle)
			if p != Vector2.INF:
				canvas.draw_circle(p, dot + 1.0, INK)
				canvas.draw_circle(p, dot, _dot_colors[n.id])
	# The 3D view shows the crystals themselves.
	if canvas == _map or _show_resources.button_pressed:
		for c in world.crystals:
			var p: Vector2 = place.call(Vector2(c.pos) + middle) if c.layer == layer else Vector2.INF
			if p != Vector2.INF:
				var r: float = {"home": 4.0, "wild": 5.0, "deep": 6.0}[c.kind]
				if _bogarite.towers.has(c.id):
					canvas.draw_circle(p, r + 5.5, INK)
					canvas.draw_circle(p, r + 4.0, _space.towns.colors[_bogarite.towers[c.id].player % _space.towns.colors.size()])
				canvas.draw_circle(p, r + 1.5, INK)
				canvas.draw_circle(p, r, _space.landmarks.color)
				canvas.draw_circle(p - Vector2(r, r) * 0.3, r * 0.3, Color.WHITE)
	for s in world.shafts:
		if s.from == layer or s.to == layer:
			var p: Vector2 = place.call(Vector2(s.pos) + middle)
			if p != Vector2.INF:
				canvas.draw_rect(Rect2(p - Vector2(6, 6), Vector2(12, 12)), INK)
				canvas.draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), Color("#ffd23f"))
	if layer <= 0 and not inked:
		for e in world.entrances:
			var p: Vector2 = place.call(Vector2(e.pos) + middle)
			var r: float = {"small": 5.0, "medium": 7.0, "huge": 10.0}[e.size]
			if p != Vector2.INF:
				canvas.draw_circle(p, r + 2.0, SEA_RING if e.home == "sea" else Color("#e0662b"))
				canvas.draw_circle(p, r, INK)
	for play in _editor.plays:
		if play.layer == layer:
			var p: Vector2 = place.call(play.at * world.size)
			if p != Vector2.INF:
				WGDeckHud.draw_tag(canvas, p, play)
	if layer < 0 and _dragon and not inked:
		_draw_visitors(canvas, place)
	if layer <= 0 and not inked:
		for s in world.starts:
			if WGWorld.layer_of(s.home) != layer:
				continue
			var p: Vector2 = place.call(Vector2(s.pos) + middle)
			if p == Vector2.INF or canvas != _map and _fog and not _fog.met(s.player) or (_show_town.button_pressed and canvas != _map and _space.distance() < 2500.0):
				continue
			if s.home == "sea":
				canvas.draw_circle(p, 17.0, SEA_RING)
			canvas.draw_circle(p, 13.0, INK)
			canvas.draw_circle(p, 11.0, _space.towns.colors[s.player % _space.towns.colors.size()])
			canvas.draw_string_outline(font, p + Vector2(-11, 6), str(s.player + 1), HORIZONTAL_ALIGNMENT_CENTER, 22, 16, 5, INK)
			canvas.draw_string(font, p + Vector2(-11, 6), str(s.player + 1), HORIZONTAL_ALIGNMENT_CENTER, 22, 16, Color.WHITE)
			if _show_deck.button_pressed and not _bogarite.matched:
				for i in int(_bogarite.rules.spheres_per_draw):
					var pip := p + Vector2((i - (_bogarite.rules.spheres_per_draw - 1) * 0.5) * 11.0, 21.0)
					canvas.draw_circle(pip, 5.0, INK)
					canvas.draw_circle(pip, 3.5, _space.landmarks.color.lightened(0.2) if i < _bogarite.nations[s.player].shrine else MUTED.darkened(0.5))


## Names over the giants and the dragon, so they can be found from far away.
func _draw_visitors(canvas: Control, place: Callable) -> void:
	var flat := canvas == _map
	if not flat and _space.distance() < 1500.0:
		return
	var some: Array[Dictionary] = []
	for v in _giants.visits:
		some.append({"name": _giants.kinds[v.giant].name, "color": _giants.kinds[v.giant].get("color", "#8f978a"), "at": _giants.whereabouts(v).at})
	if _dragon.exists() and not _dragon.nations.is_empty():
		some.append({"name": _dragon.data.name, "color": _dragon.data.color, "at": _dragon.whereabouts().at})
	for v in some:
		if not flat and _fog and not _fog.sees(v.at, -1):
			continue
		var p: Vector2 = place.call(v.at)
		if p == Vector2.INF:
			continue
		if flat:
			canvas.draw_circle(p, 8.0, INK)
			canvas.draw_circle(p, 6.0, Color(str(v.color)))
		_draw_outlined(canvas, p + Vector2(-get_theme_default_font().get_string_size(v.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x * 0.5, 24), v.name, 13, TEXT)


## Shows where a card is at work.
func _go_to(play: Dictionary) -> void:
	_look_at(play.layer, play.at * world.size, clampf(play.radius * 3.2, 1500.0, 9000.0))


func _look_at(layer: int, cell: Vector2, distance: float, yaw := INF) -> void:
	await _show_layer(layer)
	_space.look_at_cell(cell, distance, false, yaw)


func _show_layer(layer: int) -> void:
	var item := 0 if layer < 0 else 3 + layer
	if _view.selected != item:
		_view.select(item)
	# Showing the same relief again would plant every tree anew.
	if not (_space.visible and _space.terrain.relief and _space.terrain.relief == _reliefs.get(layer)):
		_refresh_view()
	while _relief_thread:
		await get_tree().process_frame


func _map_input(event: InputEvent) -> void:
	if world == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var before: Vector2 = (event.position - _map_rect().position) / _map_rect().size
		_zoom = clampf(_zoom * (1.2 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2), 1.0, 16.0)
		# Keep the point under the cursor still.
		var after: Vector2 = (event.position - _map_rect().position) / _map_rect().size
		_center = (_center + before - after).clamp(Vector2.ZERO, Vector2.ONE)
		_map.accept_event()
	elif event is InputEventMouseMotion:
		if event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_MIDDLE):
			_center = (_center - event.relative / _map_rect().size).clamp(Vector2.ZERO, Vector2.ONE)
		_describe(Vector2i(((event.position - _map_rect().position) / _map_rect().size * world.size).floor()))
	_map.queue_redraw()


func _describe(cell: Vector2i) -> void:
	if cell.x < 0 or cell.y < 0 or cell.x >= world.size or cell.y >= world.size:
		_hover.text = ""
		return
	var i := world.index(cell)
	var key := _view_key()
	for c in world.crystals:
		if c.layer == _layer() and Vector2(c.pos - cell).length() * world.cell_meters() < 45.0:
			_hover.text = "Bogarite crystal, %d of %d power, regrows %s a minute" % [_bogarite.power_of(c.id), c.power, c.regrow]
			if _bogarite.towers.has(c.id):
				var tower := _bogarite.tower_rules(c.id)
				_hover.text += ". %s of nation %d, gathers %s a minute" % [tower.name, _bogarite.towers[c.id].player + 1, tower.gather]
			return
	var big := _visitor_at(Vector2(cell))
	if big != "":
		_hover.text = big
		return
	var herd := _space.herds.herd_at(Vector2(cell), _layer(), 50.0) if _space.herds.visible and not _space.driving else {}
	if herd:
		_hover.text = _describe_herd(herd)
		return
	if key.x == WGRender.View.UNDERGROUND:
		var cave := world.underground[key.y]
		if cave.flooded[i]:
			_hover.text = "%s, water %d m deep" % [world.biomes[cave.biome[i]].name, cave.water_level[i] - cave.floor[i]]
			return
		_hover.text = "%s, floor %d m, ceiling %d m" % [world.biomes[cave.biome[i]].name, cave.floor[i], cave.ceiling[i]] \
				if cave.open[i] else "Solid rock"
		return
	var text := "%s, %d m" % [world.biomes[world.biome[i]].name, world.height[i]]
	match world.water[i]:
		WGWorld.Water.LAKE: text = "Lake, bed %d m" % world.height[i]
		WGWorld.Water.RIVER: text = "River, bed %d m" % world.height[i]
		WGWorld.Water.FORD: text = "River ford"
	if not world.ice.is_empty() and world.ice[i]:
		text = "Ice over " + (text[0].to_lower() + text.substr(1))
	if world.cliff[i]:
		text += ", cliff"
	_hover.text = text


## The giant or the dragon at a cell, or its empty lair.
func _visitor_at(cell: Vector2) -> String:
	if _layer() >= 0:
		return ""
	for v in _space.visitors.shown:
		if cell.distance_to(v.at) * world.cell_meters() < v.size * 0.8:
			if v.key == "dragon":
				return "%s, %s. %s" % [v.name, _dragon.data.nation, _dragon.data.text]
			return "%s. %s" % [v.name, _giants.kinds[v.key].text]
	if _dragon.exists() and cell.distance_to(_dragon.lair) * world.cell_meters() < 80.0:
		return "The lair of %s, who is out" % _dragon.data.name
	return ""


func _describe_herd(herd: Dictionary) -> String:
	var kind := _creatures.kind_of(herd)
	var words := WGCreatures.describe(kind)
	var text := "%s, %d in the herd" % [kind.name, herd.count]
	if herd.has("base"):
		text = "%s, set loose for practice, %d in the herd" % [kind.name, herd.count]
	elif herd.animal == "":
		text = "%s of nation %d, %d in the herd" % [kind.name, herd.player + 1, herd.count]
	else:
		for r in world.resource_types:
			if r.id == world.resources[herd.near].id:
				text += ", near %s" % str(r.get("name", r.id)).to_lower()
	return text + (". " + words if words else "")


# --- Files ---------------------------------------------------------------------------------

func _ask_file(mode: FileDialog.FileMode) -> void:
	_dialog.file_mode = mode
	if mode == FileDialog.FILE_MODE_SAVE_FILE:
		_dialog.current_file = "world_%d.bgw" % world.config.world_seed
	_dialog.popup_centered_ratio(0.6)


func _on_file(path: String) -> void:
	if _dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
		await save_to(path)
	else:
		open_from(path)


## Dresses the player's nation, also in the middle of a game.
func wear(new: WGNation) -> void:
	nation = new
	if _towns == null:
		return
	if _words == null:
		_words = WGTables.load_default()
	_space.towns.fly(nation, PLAYER_COLORS)
	_towns.lines = nation.lines(_words, "town")
	_voyage_hud.colors = _space.towns.colors
	_space.landmarks.colors = _space.towns.colors
	_space.landmarks.dirty = true
	_voyage_hud.flags = _space.towns.flags
	_guild_hud.flags = _space.towns.flags
	_market_hud.flags = _space.towns.flags
	_battle_hud.lines = nation.lines(_words, "battle")
	_battle_hud.wear()
	_space.wake()


## Whether everything that goes on can be written down. A battle, a card or a new world has to end first.
func can_save() -> bool:
	return world != null and not (_thread and _thread.is_started()) and _battles.is_empty() and _shows.is_empty() \
			and not (_battle_hud.visible or _hud.visible or _creature_hud.visible or _dragon_hud.visible or _showing or _landing)


func save_to(path: String) -> Error:
	while _edit_tools.busy():
		_status.text = "Finishing your edits..."
		await get_tree().process_frame
	if _deck.draws > 0:
		world.deck = _deck.to_dict()
	if not _bogarite.untouched():
		world.bogarite = _bogarite.to_dict()
	if not _creatures.untouched():
		world.creatures = _creatures.to_dict()
	if not _giants.untouched():
		world.giants = _giants.to_dict()
	if not _dragon.untouched():
		world.dragon = _dragon.to_dict()
	if not _towns.untouched():
		world.towns = _towns.to_dict()
	if not _campaign.untouched():
		world.campaign = _campaign_notes()
	if not _editor.edits.is_empty() or not _editor.plays.is_empty():
		world.base = _editor.base
		world.edits = _editor.edits
	var err := world.save(path)
	world.base = null
	world.edits = null
	world.deck = {}
	world.bogarite = {}
	world.creatures = {}
	world.giants = {}
	world.dragon = {}
	world.towns = {}
	world.campaign = {}
	_status.text = "Saved to %s" % path if err == OK else "Could not save: %s" % error_string(err)
	return err


func open_from(path: String) -> void:
	_keep_edits()
	_status.text = "Opening..."
	_set_busy(true)
	_thread = Thread.new()
	_thread.start(_read_file.bind(path))


func _read_file(path: String) -> void:
	var loaded := WGWorld.load_file(path)
	var editor: WGEditor
	if loaded:
		editor = WGEditor.new(loaded.base if loaded.edits else loaded, loaded.edits)
		editor.base.deck = loaded.deck
		editor.base.bogarite = loaded.bogarite
		editor.base.creatures = loaded.creatures
		editor.base.giants = loaded.giants
		editor.base.dragon = loaded.dragon
		editor.base.towns = loaded.towns
		editor.base.campaign = loaded.campaign
		WGTables.load_default().add_new_biomes(editor.base)
		editor.world = editor.base.copy()
		editor.plays.assign(loaded.deck.get("plays", []))
		editor.apply_all()
	_on_opened.call_deferred(editor, _draw_images(editor.world) if editor else {}, path)


func _on_opened(editor: WGEditor, images: Dictionary, path: String) -> void:
	await _cards_done()
	_thread.wait_to_finish()
	_set_busy(false)
	if editor == null:
		_status.text = "That file is not a saved world."
		shown.emit(false)
		return
	var loaded := editor.world
	show_world(editor, images)
	_show_settings(loaded.config)
	_status.text = "Opened %s" % path.get_file()
	shown.emit(true)


func _show_settings(config: WGConfig) -> void:
	for key in _fields:
		_fields[key].value = config.get(key)
	_fields_size.select(_fields_size.get_item_index(config.size))


# --- Interface -----------------------------------------------------------------------------

func _build_ui() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	# In the editor the tab looks like the editor, at the editor's own size.
	if not Engine.is_editor_hint():
		theme = WGStone.theme()
		var wall := TextureRect.new()
		wall.texture = WGStone.texture("wall")
		wall.stretch_mode = TextureRect.STRETCH_TILE
		wall.set_anchors_preset(PRESET_FULL_RECT)
		wall.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(wall)
	var row := HBoxContainer.new()
	row.set_anchors_preset(PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 0)
	add_child(row)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 320
	row.add_child(panel)
	_panel = panel
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(box)

	var seed_row := HBoxContainer.new()
	box.add_child(_label("Seed"))
	box.add_child(seed_row)
	var seed_box := SpinBox.new()
	seed_box.max_value = 2147483647
	seed_box.value = _config.world_seed
	seed_box.size_flags_horizontal = SIZE_EXPAND_FILL
	seed_row.add_child(seed_box)
	_fields["world_seed"] = seed_box
	var dice := Button.new()
	dice.text = "Random"
	dice.pressed.connect(func(): seed_box.value = randi() & 0x7FFFFFFF; generate())
	seed_row.add_child(dice)

	box.add_child(_label("Detail"))
	_fields_size = OptionButton.new()
	for s in [256, 512, 1024, 2048]:
		_fields_size.add_item("%d x %d cells" % [s, s], s)
	_fields_size.select(2)
	box.add_child(_fields_size)
	_slider(box, "Land", "land_amount", 0.2, 0.85)
	_slider(box, "Mountains", "mountain_amount", 0.0, 1.0)
	_slider(box, "Cliffs", "cliff_amount", 0.0, 1.0)
	_slider(box, "Rivers", "river_amount", 0.0, 1.0)
	_slider(box, "Temperature", "temperature_shift", -0.5, 0.5)
	_slider(box, "Rainfall", "moisture_shift", -0.5, 0.5)
	_slider(box, "Underground size", "underground_amount", 0.15, 0.75)
	_slider(box, "Underground layers", "underground_layers", 0, 3, 1)
	_slider(box, "Flooded caves", "flooded_amount", 0.0, 0.4)
	_slider(box, "Entrances", "entrance_count", 0, 80, 1)
	_slider(box, "Nations", "player_count", 2, 12, 1)
	_slider(box, "Of those, underwater", "sea_player_count", 0, 12, 1)
	_slider(box, "Fairness target", "fairness_target", 0.0, 1.0)

	_build = Button.new()
	_build.text = "Generate world"
	_build.pressed.connect(generate)
	box.add_child(_build)
	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	_bar.visible = false
	box.add_child(_bar)
	_status = _label("Choose settings, then generate.", TEXT)
	box.add_child(_status)
	_info = _label("", TEXT)
	box.add_child(_info)
	var files := HBoxContainer.new()
	box.add_child(files)
	_save = Button.new()
	_save.text = "Save world"
	_save.disabled = true
	_save.pressed.connect(_ask_file.bind(FileDialog.FILE_MODE_SAVE_FILE))
	files.add_child(_save)
	_open = Button.new()
	_open.text = "Open world"
	_open.pressed.connect(_ask_file.bind(FileDialog.FILE_MODE_OPEN_FILE))
	files.add_child(_open)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 0)
	row.add_child(right)
	# Wraps on narrow windows instead of pushing the map under the editor's side docks.
	var top := HFlowContainer.new()
	top.add_theme_constant_override("h_separation", 12)
	right.add_child(top)
	_toolbar = top
	_view = OptionButton.new()
	_view.add_item("Surface")
	_view.item_selected.connect(func(_i): _refresh_view())
	top.add_child(_view)
	_in_3d = CheckButton.new()
	_in_3d.text = "3D"
	_in_3d.button_pressed = true
	_in_3d.toggled.connect(func(_on): _refresh_view())
	top.add_child(_in_3d)
	_show_resources = CheckBox.new()
	_show_resources.text = "Resources"
	_show_resources.toggled.connect(func(_on): _refresh_view())
	top.add_child(_show_resources)
	_legend = _label("Numbers: starts    Orange rings: entrances    Blue rings: underwater    Yellow squares: shafts    Blue with a pale edge: flooded caves", MUTED, false)
	_legend.size_flags_horizontal = SIZE_EXPAND_FILL
	_legend.custom_minimum_size.x = 200
	_legend.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.add_child(_legend)
	_tools_3d = HFlowContainer.new()
	_tools_3d.size_flags_horizontal = SIZE_EXPAND_FILL
	_tools_3d.add_theme_constant_override("h_separation", 12)
	_tools_3d.custom_minimum_size.x = 300
	top.add_child(_tools_3d)
	var water := CheckBox.new()
	water.text = "Water"
	water.button_pressed = true
	water.toggled.connect(func(on: bool): _space.terrain.show_water = on; _space.wake())
	_tools_3d.add_child(water)
	var wild := CheckBox.new()
	wild.text = "Animals"
	wild.button_pressed = true
	wild.toggled.connect(func(on: bool): _space.herds.visible = on; _space.herds.dirty = true; _space.herds.moving = false; _space.wake())
	_tools_3d.add_child(wild)
	var old_map := CheckBox.new()
	old_map.text = "War map"
	old_map.button_pressed = true
	old_map.tooltip_text = "From far away, show the world as an old inked map"
	old_map.toggled.connect(func(on: bool): _space.war_map.enabled = on)
	_tools_3d.add_child(old_map)
	_show_fog = CheckBox.new()
	_show_fog.text = "Fog"
	_show_fog.button_pressed = fogged
	_show_fog.tooltip_text = "Hide the land that the nation you play has never seen"
	_show_fog.toggled.connect(func(on: bool): fogged = on)
	_tools_3d.add_child(_show_fog)
	_tools_3d.add_child(_label("Height", MUTED, false))
	var tall := HSlider.new()
	tall.min_value = 1.0
	tall.max_value = 4.0
	tall.step = 0.1
	tall.value = 2.0
	tall.custom_minimum_size.x = 90
	tall.size_flags_vertical = SIZE_SHRINK_CENTER
	tall.value_changed.connect(func(v: float): _space.tallness = v)
	_tools_3d.add_child(tall)
	var whole := Button.new()
	whole.text = "Whole map"
	whole.pressed.connect(func(): _space.show_all())
	_tools_3d.add_child(whole)
	var look := OptionButton.new()
	for title in ["Look: Sons of Bogarath", "Look: Plain"]:
		look.add_item(title)
	look.item_selected.connect(func(i: int): _space.sketch = i == 0; _pixels_row.visible = i == 0 and WGView3D.pixelated)
	_tools_3d.add_child(look)
	_pixels_row = HBoxContainer.new()
	_tools_3d.add_child(_pixels_row)
	_pixels_row.add_child(_label("Pixels", MUTED, false))
	var pixels := HSlider.new()
	pixels.min_value = 160
	pixels.max_value = 900
	pixels.step = 10
	pixels.value = WGView3D.ART_PIXELS
	pixels.custom_minimum_size.x = 90
	pixels.size_flags_vertical = SIZE_SHRINK_CENTER
	_pixels_row.add_child(pixels)
	var count := _label(str(WGView3D.ART_PIXELS), TEXT, false)
	count.custom_minimum_size.x = 32
	_pixels_row.add_child(count)
	pixels.value_changed.connect(func(v: float): _space.art_pixels = int(v); count.text = str(int(v)))
	_edit = Button.new()
	_edit.text = "Edit"
	_edit.toggle_mode = true
	_edit.tooltip_text = "Shape the ground and paint biomes by hand"
	_edit.toggled.connect(func(on: bool): _space.stop_driving(); _refresh_view(); _hover.text = HELP_EDIT if on else "")
	_tools_3d.add_child(_edit)
	_show_deck = Button.new()
	_show_deck.text = "World deck"
	_show_deck.toggle_mode = true
	_show_deck.tooltip_text = "Draw cards that change the world"
	_show_deck.toggled.connect(func(_on): _refresh_view())
	_tools_3d.add_child(_show_deck)
	_show_creatures = Button.new()
	_show_creatures.text = "Creatures"
	_show_creatures.toggle_mode = true
	_show_creatures.tooltip_text = "Choose a body, draw cards and make a creature for each nation"
	_show_creatures.toggled.connect(func(_on): _refresh_view())
	_tools_3d.add_child(_show_creatures)
	_show_town = Button.new()
	_show_town.text = "Town"
	_show_town.toggle_mode = true
	_show_town.tooltip_text = "Play a Stone Age town. Pick up goblins and buildings and place them"
	_show_town.toggled.connect(func(on: bool): _edit.set_pressed_no_signal(_edit.button_pressed and not on); _refresh_view(); if on: _go_to_town())
	_tools_3d.add_child(_show_town)
	_drive = Button.new()
	_drive.text = "Drive"
	_drive.toggle_mode = true
	_drive.toggled.connect(_on_drive)
	_tools_3d.add_child(_drive)
	var paint := OptionButton.new()
	for title: String in WGCar.COLORS:
		paint.add_icon_item(_swatch(WGCar.COLORS[title]), title)
	paint.item_selected.connect(func(i: int): _space.car.paint(WGCar.COLORS.values()[i]); _space.wake(); _space.overlay.grab_focus())
	_tools_3d.add_child(paint)
	var help := _label(HELP_FLY, MUTED, false)
	_help = help
	help.size_flags_horizontal = SIZE_EXPAND_FILL
	help.custom_minimum_size.x = 120
	help.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_tools_3d.add_child(help)
	_map = Control.new()
	_map.size_flags_vertical = SIZE_EXPAND_FILL
	_map.clip_contents = true
	_map.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_map.draw.connect(_draw_map)
	_map.gui_input.connect(_map_input)
	_edit_tools = WGEditTools.new()
	right.add_child(_edit_tools)
	_deck_tools = WGDeckTools.new()
	right.add_child(_deck_tools)
	_bogarite_tools = WGBogariteTools.new()
	right.add_child(_bogarite_tools)
	_creature_tools = WGCreatureTools.new()
	right.add_child(_creature_tools)
	_visitor_tools = WGVisitorTools.new()
	right.add_child(_visitor_tools)
	_town_tools = WGTownTools.new()
	right.add_child(_town_tools)
	right.add_child(_map)
	_space = WGView3D.new()
	_space.size_flags_vertical = SIZE_EXPAND_FILL
	_space.sketch = true
	# Keeps drawing behind the cards while the game is paused.
	_space.process_mode = PROCESS_MODE_ALWAYS
	_space.draw_markers.connect(_draw_markers_3d)
	_space.driving_changed.connect(_on_driving)
	_space.hovered.connect(func(cell: Vector2i): if world and _relief_thread == null: _describe(cell))
	right.add_child(_space)
	_edit_tools.setup(_space)
	_edit_tools.reliefs = _reliefs
	_town_hud = WGTownHud.new()
	_space.add_child(_town_hud)
	_town_hud.setup(_space)
	_town_tools.setup(_space, _town_hud)
	# Pictures for the cards wait until everybody on the map has been sculpted.
	_photos = WGCardPhotos.new()
	_photos.before = func(): return not _space.towns.everybody_ready()
	add_child(_photos)
	_space.towns.built.connect(func(): if _creatures and _photos.again.is_valid(): _photos.again.call())
	_town_tools.look_at.connect(_look_at)
	_town_tools.grew.connect(_on_town_grew)
	_town_tools.played.connect(func(): if _fog and _fog.towns == _towns and _fog.player != _town_hud.player: _open_fog({}))
	_space.towns.built.connect(_space.wake)
	_space.towns.spread.connect(_on_city_grew)
	_space.towns.ground_changed.connect(func(area: Rect2):
		_space.scenery.clear_area(area)
		_space.wake())
	_space.scenery.bare = _space.towns.ground.at
	_hud = WGDeckHud.new()
	add_child(_hud)
	_creature_hud = WGCreatureHud.new()
	add_child(_creature_hud)
	_creature_tools.setup(_creature_hud, _space)
	_creature_tools.look_at.connect(_look_at)
	_creature_tools.changed.connect(func():
		_space.herds.show_world(world)
		var before := [_towns.habit_ids, _towns.crops.eaten]
		var tables_now := WGTables.load_default()
		_towns.habit_ids = _creatures.habits(tables_now.habits)
		_towns.crops.eaten = _creatures.eats(tables_now.crops)
		_towns.sharp = _creatures.sharp()
		_towns.natures = _creatures.natures(_towns.rules.get("nature", {}))
		if [_towns.habit_ids, _towns.crops.eaten] != before:
			_town_hud.show_models()
		_space.towns.dress_up()
		_space.wake())
	_space.herds.built.connect(_space.wake)
	_space.visitors.built.connect(func(): _space.visitors.dirty = true; _space.wake())
	_dragon_hud = WGDragonHud.new()
	add_child(_dragon_hud)
	_battle_hud = WGBattleHud.new()
	add_child(_battle_hud)
	_battle_hud.closed.connect(_on_battle_closed)
	_voyage_hud = WGVoyageHud.new()
	add_child(_voyage_hud)
	_voyage_hud.sail.connect(_on_sail)
	_vote_hud = WGVoteHud.new()
	add_child(_vote_hud)
	_guild_hud = WGGuildHud.new()
	add_child(_guild_hud)
	_guild_hud.changed.connect(func():
		_space.towns.dirty = true
		_space.wake()
		if not _guild_hud.visible and _space.is_visible_in_tree():
			_space.overlay.grab_focus())
	_market_hud = WGMarketHud.new()
	add_child(_market_hud)
	_market_hud.paint_good = _town_hud.model_on
	_market_hud.changed.connect(func():
		_space.towns.dirty = true
		_space.wake()
		if not _market_hud.visible and _space.is_visible_in_tree():
			_space.overlay.grab_focus())
	_research_tree = WGResearchTree.new()
	add_child(_research_tree)
	_research_tree.paint_model = _town_hud.model_on
	_research_tree.closed.connect(func():
		_space.wake()
		if _space.is_visible_in_tree():
			_space.overlay.grab_focus())
	_town_hud.research_wanted.connect(func(at: String):
		_town_hud._let_go()
		_research_tree.open(_armies, _town_hud.player, _space.towns.people(_town_hud.player), at))
	_town_hud.layer_wanted.connect(func(layer: int, cell: Vector2):
		if cell == Vector2.INF:
			_show_layer(layer)
		else:
			_look_at(layer, cell, 430.0))
	_town_hud.market_wanted.connect(func(): _market_hud.open(_towns, _town_hud.player, _space.towns.colors))
	_guild_hud.look_at.connect(func(cell: Vector2): _space.look_at_cell(cell, 900.0))
	_town_hud.guild_wanted.connect(func(id: int): _town_hud._let_go(); _guild_hud.open(_armies, _town_hud.player, _space.towns.colors, id))
	_town_hud.watch_wanted.connect(func(war: Dictionary):
		if _armies.watch(war):
			_battles.append(war)
			_next_battle.call_deferred())
	_town_hud.card_wanted.connect(_take_card)
	_town_hud.chart_wanted.connect(func(): _voyage_hud.open(_town_hud.player))
	_visitor_tools.setup(_space, _dragon_hud, _creature_tools)
	_visitor_tools.look_at.connect(_look_at)
	_visitor_tools.show_layer = _show_layer
	_visitor_tools.paid.connect(func(): _bogarite_tools.refresh())
	_visitor_tools.busy = func() -> bool: return _hud.visible or _creature_hud.visible or _dragon_hud.visible or _battle_hud.visible or _voyage_hud.visible or _guild_hud.visible or _market_hud.visible or _research_tree.visible or _showing or not _shows.is_empty() or not _battles.is_empty() or _space.directed or get_tree().paused
	_town_tools.busy = _visitor_tools.busy
	_town_hud.settles = settles
	_town_hud.busy = _visitor_tools.busy
	_deck_tools.setup(_edit_tools, _hud, _space)
	_deck_tools.show_layer = _show_layer
	_deck_tools.landed.connect(func(play: Dictionary): if _towns.makes: _towns.makes.offer(play.card, _round, play, _editor.base))
	_deck_tools.go_to.connect(_go_to)
	_bogarite_tools.setup(_deck_tools, _edit_tools, _hud)
	_bogarite_tools.look_at.connect(_look_at)
	_bogarite_tools.changed.connect(func(): _space.landmarks.dirty = true; _space.wake())
	_edit_tools.world_changed.connect(_on_world_changed)
	_edit_tools.preparing = func() -> Callable: return _prepare.bind(_creatures, _towns.maps(), _towns.stand())
	_edit_tools.warned.connect(func(warnings: PackedStringArray): _warnings = warnings; _describe_world())
	_map.visible = false
	_hover = _label("", TEXT, false)
	_hover.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	right.add_child(_hover)

	_dialog = FileDialog.new()
	_dialog.access = FileDialog.ACCESS_RESOURCES if Engine.is_editor_hint() else FileDialog.ACCESS_USERDATA
	_dialog.add_filter("*.bgw", "Generated world")
	_dialog.file_selected.connect(_on_file)
	add_child(_dialog)


func _on_driving(on: bool) -> void:
	_drive.set_pressed_no_signal(on)
	if on:
		_edit.set_pressed_no_signal(false)
	_refresh_view()


func _on_drive(on: bool) -> void:
	if on and world and _relief_thread == null:
		_space.start_driving(world)
	else:
		_space.stop_driving()
	_drive.set_pressed_no_signal(_space.driving)


func _swatch(color: Color) -> ImageTexture:
	var picture := Image.create_empty(14, 14, false, Image.FORMAT_RGB8)
	picture.fill(color)
	return ImageTexture.create_from_image(picture)


func _label(text: String, color := MUTED, wrap := true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _slider(box: Control, title: String, key: String, low: float, high: float, step := 0.01) -> void:
	var head := HBoxContainer.new()
	var name_label := _label(title, MUTED, false)
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(name_label)
	var value := _label("", TEXT, false)
	head.add_child(value)
	box.add_child(head)
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = step
	s.value_changed.connect(func(v: float): value.text = str(int(v)) if step >= 1.0 else "%.2f" % v)
	s.value = _config.get(key)
	s.value_changed.emit(s.value)
	box.add_child(s)
	_fields[key] = s
