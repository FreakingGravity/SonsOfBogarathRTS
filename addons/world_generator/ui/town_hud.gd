@tool
class_name WGTownHud
extends Control
## The player's hand over a town. Villagers are picked up and dropped on their work, and buildings are
## taken from the shelf and set down on the map. Lies over a WGView3D and only draws: the mouse is read from
## the view's own overlay, so the map can still be dragged and turned.

## Where a base or a piece for a war machine is dropped, in words.
## Everything a price can ask for, in this order.
const PRICED: PackedStringArray = ["food", "wood", "stone", "flint", "hides", "bone", "bogarite"]
const PLACES := {"ride": "the row of your riders", "siege": "the row of your siege engine"}
const PAPER := WGDeckHud.PAPER
const PAPER_SHADE := WGDeckHud.PAPER_SHADE
const INK := WGDeckHud.INK
const RULE := WGDeckHud.RULE
## A building jumps to a marked place within so many metres.
const SNAP := 22.0
const WOOD := Color("#8a5c37")
## Lies behind the small models until they are cut out.
const TILE := Color("#6b705c")
const TEXT := WGStone.TEXT
const AMBER := WGStone.AMBER
const BAD := WGStone.BAD
const SKIN := Color("#86a838")
const SKIN_DARK := Color("#5c7f2a")
## Art pixels along one side of a model on the shelf.
const ART := 56
const SAY_SECONDS := 3.4

var towns: WGTowns
var player := 0
var view: WGView3D
## The road a click has asked about: { id (of the building), at (time), road (its step then) }.
var _paving := {}
## The player opens the chart of the campaign.
signal chart_wanted
## The player picks up the world card that waits for them.
signal card_wanted
## The player wants to see a battle that goes on without them.
signal watch_wanted(war: Dictionary)
## The player wants to see the commanders and everybody else. id is a goblin to show, or -1.
signal guild_wanted(id: int)
## The player opens the research tree. at is a branch or an idea to look at first, or "".
signal research_wanted(at: String)
## The player wants to look at the surface (-1) or into the caves (0), at a cell or wherever the view is (INF).
signal layer_wanted(layer: int, cell: Vector2)
## The player wants to see their market.
signal market_wanted

## Returns true while the world stands still, such as under a card.
var busy := func() -> bool: return false

## Whether the player may choose where their town starts, see WGTowns.settle().
var settles := false

var _on := false
## The hearth is in the hand, and what is said about the place under it: { at, why, text }.
var _settling := false
var _place := {}
var _mouse := Vector2.INF
var _held_kind := ""
## Trenches and mines are drawn. Whether the hand is ready to do that, the line so far (in cells) while the button is down, what
## it would do (see WGDefense.plan), and what is known about the places along it.
var _draws := false
var _line_cells := PackedVector2Array()
var _plan := {}
var _known := {}
## What towers cover, as long as it is on show, see WGDefense.cover().
var _covered: Array = []
var _cover_shown := hash([])
var _held_id := -1
## Where the button went down, on something that a click opens: { at, id (a goblin or -1) }, or {}.
var _click := {}
var _pressed := false
var _target := {}
var _why := ""
var _over := {}
var _says: Array[Dictionary] = []
var _said := 0
var _shelf: Array[Dictionary] = []
## The part of the shelf on show, one of shelves(), and where the tabs are: { box, tab }.
var tab := "town"
var _tabs: Array[Dictionary] = []
## The marks over deposits: { box, i (in WGTowns.grounds) }.
var _chips: Array[Dictionary] = []
var _models: SubViewport
var _art := ART
## The models of the shelf without their background, once they are drawn.
var _cut: ImageTexture
var _order: Array[String] = []
var _note := ""
var _note_left := 0.0
## What still has to be told, one after the other.
var _news: PackedStringArray = []
## Places where something happens to the player's people: { at, left, bad }.
var _alarms: Array[Dictionary] = []
var armies: WGArmies
var campaign: WGCampaign
var _chart := Rect2()
var _stock := Rect2()
## The switch that lets the nation run itself.
var _switch := Rect2()
## The ladder to the other layer, and how long an army has been held over it.
var _ladder := Rect2()
var _climbing := 0.0
## The world card that waits to be placed.
var _card := Rect2()
## Battles that can be watched: { box, war }.
var _watch: Array[Dictionary] = []
## The card book at the side of the screen.
var book := WGWarBook.new()
## Something from the book or an army in the hand: { unit }, { army, card }, { army },
## { novice } (the card of a spy) or { spy }.
var _held := {}
## What to do next and how far every way to win is.
var board := WGGoalBoard.new()
## Who is ahead on this island.
var ranks := WGRankBoard.new()
## A building on the shelf that a goal points at: { kind, left }.
var _nudge := {}
var _checked := Vector2.INF


## What _click holds as id when it is the Mason's Yard.
const YARD := -2
## When the towers of either side were heard of last, so the news doesn't repeat itself.
var _shot_at := -INF
var _hit_at := -INF


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	add_to_group(WGView3D.GROUP)
	texture_filter = WGView3D.canvas_filter()
	clip_contents = true
	# With fog of war, only nations that were seen have a name on the leaderboard.
	ranks.met = func(who: int) -> bool: return view == null or view.get("fog") == null or view.get("fog").met(who)
	visible = false


func setup(over: WGView3D) -> void:
	view = over
	view.overlay.gui_input.connect(_on_input)
	view.overlay.mouse_exited.connect(func(): if not _pressed: _mouse = Vector2.INF; queue_redraw())


func open(with: WGTowns, and_armies: WGArmies = null, in_campaign: WGCampaign = null) -> void:
	_let_go()
	towns = with
	armies = and_armies if and_armies and and_armies.exists() else null
	campaign = in_campaign if in_campaign and in_campaign.exists() else null
	book.armies = armies
	book.campaign = campaign
	ranks.open(campaign, player)
	board.goals = null
	board.shown.clear()
	board.ticks.clear()
	board.player = player
	_nudge = {}
	if campaign:
		campaign.news.connect(_on_news)
		campaign.awarded.connect(_on_awarded)
	if armies:
		armies.happened.connect(_on_war)
		armies.battle_over.connect(_on_far_battle)
		armies.spies.told.connect(_on_spy)
		armies.guild.told.connect(_on_guild)
		armies.defense.told.connect(_on_defense)
	_says.clear()
	_shot_at = -INF
	_hit_at = -INF
	_over = {}
	_alarms.clear()
	_news.clear()
	if towns.exists():
		board.goals = WGGoals.new(WGTables.load_default(), towns, armies, campaign)
	towns.happened.connect(_on_happened)
	towns.clash.connect(_on_clash)
	if towns.makes:
		towns.makes.happened.connect(_on_make)
	if towns.trade:
		towns.trade.happened.connect(_on_trade)
	show_models()


func refit() -> void:
	texture_filter = WGView3D.canvas_filter()
	if towns:
		show_models()
	queue_redraw()


## Draws the shelf again, because the way this nation builds has changed.
func show_models() -> void:
	if _models:
		_models.queue_free()
		_models = null
	_draw_models()


## Turns the hand on or off.
func show_hand(on: bool) -> void:
	on = on and towns != null and towns.exists() and player < towns.towns.size()
	if on == _on:
		return
	_on = on
	visible = on
	if not on:
		_covered = []
		_cover_shown = hash([])
		view.terrain.show_cover([])
	view.war_map.player = player if on else -1
	view.wake()
	_let_go()
	book.player = player
	board.player = player
	ranks.player = player
	view.towns.eyes = player
	if on and armies and book.art == null:
		book.art = WGUnitArt.new()
		add_child(book.art)
	_paint_units()
	if on:
		paint_makes()
	view.overlay.mouse_default_cursor_shape = CURSOR_ARROW
	queue_redraw()


## Draws the pictures of the bases and pieces, if they have changed.
func paint_makes() -> void:
	if armies == null or towns.makes == null or not towns.makes.exists() or player >= towns.towns.size():
		return
	if book.make_art == null:
		book.make_art = WGMakeArt.new()
		add_child(book.make_art)
	book.make_art.paint(towns.makes, player, towns.habit(player), towns.age_of(player))


## Draws the pictures for the unit cards once the people are sculpted.
func _paint_units() -> void:
	if not view.towns.built.is_connected(_paint_units):
		view.towns.built.connect(_paint_units)
	if book.art == null or armies == null or player >= towns.towns.size():
		return
	var people := view.towns.people(player)
	if people.ready:
		book.art.paint(armies.kinds, people, book.machines())


func _process(delta: float) -> void:
	if not _on:
		return
	for s in _says.duplicate():
		s.left -= delta
		if s.left <= 0.0:
			_says.erase(s)
	for a in _alarms.duplicate():
		a.left -= delta
		if a.left <= 0.0:
			_alarms.erase(a)
	board.pass_time(delta)
	ranks.pass_time(delta)
	if _nudge:
		_nudge.left -= delta
		if _nudge.left <= 0.0:
			_nudge = {}
	# News waits while a battle or a card hides it.
	if not busy.call():
		_note_left = maxf(_note_left - delta, 0.0)
		if _note_left <= 0.0 and not _news.is_empty():
			tell(_news[0])
			_news.remove_at(0)
	if settling() and not busy.call() and view.terrain.relief:
		_carry_hearth()
	elif _settling:
		_stop_settling()
	if _held_id >= 0 or _held_kind != "" or _held:
		_carry()
		# Held against the edge of the view, the hand pulls the land along.
		if _held.has("army") and not _held.has("card") and _ladder.has_point(_mouse):
			_climbing += delta
			if _climbing > 0.45 and _climbing - delta <= 0.45:
				layer_wanted.emit(-1 if shown_layer() >= 0 else 0, Vector2.INF)
		else:
			_climbing = 0.0
		var push := Vector2(float(_mouse.x > size.x - 26.0) - float(_mouse.x < 26.0), float(_mouse.y > size.y - 14.0) - float(_mouse.y < 26.0))
		if push != Vector2.ZERO and not (_draws and _line_cells.is_empty()) and not _shelf.any(func(s): return s.box.has_point(_mouse)) and book.find(_mouse).is_empty():
			view.push(push, delta)
	_show_cover()
	queue_redraw()


func _on_clash(who: int, them: int, what: String, at: Vector2) -> void:
	view.towns.dirty = true
	if them == player:
		match what:
			"toppled": tell("Your army has torn it down and taken what was useful.")
			"claimed": announce("Your totem now stands where theirs stood.")
			"captured":
				announce("You captured a city of nation %d! Your army stays to guard it." % (who + 1))
				_alarm(at, false)
		return
	if who != player or what == "claimed":
		return
	match what:
		"sighted": tell("Your watch fire has sighted an army of nation %d." % (them + 1))
		"raze": announce("Nation %d is tearing down one of your buildings!" % (them + 1))
		"toppled": announce("Nation %d has torn down one of your buildings." % (them + 1))
		"captured": announce("Nation %d has captured one of your cities!" % (them + 1))
		_: tell("An army of nation %d is on your land!" % (them + 1))
	_alarm(at, true)


## Marks a place where something happens. One mark for one place.
func _alarm(at: Vector2, bad: bool, layer := -9) -> void:
	# An army of the player that is there knows better which layer it is.
	if layer == -9:
		layer = towns.layer_of(player)
		for a: Dictionary in armies.armies(player) if armies and armies.exists() else []:
			if a.has("on") and a.at.distance_to(at) * towns._world.cell_meters() < 300.0:
				layer = WGWorld.layer_of(a.on)
	for a in _alarms.duplicate():
		if a.at.distance_to(at) * towns._world.cell_meters() < 300.0:
			_alarms.erase(a)
	_alarms.append({"at": at, "left": 12.0, "bad": bad, "layer": layer})


func _on_happened(who: int, what: String, id: int) -> void:
	if who != player:
		return
	match what:
		"born", "hungry", "empty":
			say(id, what)
		"built":
			view.towns.dirty = true
			if towns.kinds[towns.building(player, id).kind].get("found", false):
				announce("A new city! It has room for one more army.")
			for v: Dictionary in towns.towns[player].folk:
				if v.job.get("id", -1) == id or v.at.distance_to(towns.building(player, id).at) * towns._world.cell_meters() < 50.0:
					say(v.id, what)
					break
		"rank":
			tell("Your settlement has grown into a %s." % towns.rank(player).to_lower())


func _on_make(who: int, what: String, id: Variant) -> void:
	if who != player:
		return
	_checked = Vector2.INF
	paint_makes()
	_paint_units()
	match what:
		"shelled":
			var b := towns.building(player, id)
			_alarms.append({"at": b.at, "left": 12.0, "bad": true})
			tell("A falling star destroyed a %s. It can be rebuilt." % describe_building(player, id).trim_prefix("Ruins of a ").get_slice(".", 0))
		"base":
			if towns.makes.bases[id].for == "home":
				show_models()
		"offer": tell("%s: new pieces are available. Open Crafting in the book." % book.hud_cards.get(id, {}).get("name", "The world"))
		"ruin":
			var b := towns.building(player, id)
			_alarms.append({"at": b.at, "left": 12.0, "bad": true})
			tell("Flooding destroyed a %s. It can be rebuilt once the ground is dry." % describe_building(player, id).trim_prefix("Ruins of a ").get_slice(".", 0))


func _on_trade(who: int, what: String, them: int) -> void:
	if who != player:
		return
	match what:
		"first": tell("First trade with nation %d. Click your Market to see your trades." % (them + 1))
		"quarrel": announce("Trade with nation %d has stopped because of the fighting." % (them + 1))


func _on_war(who: int, what: String, id: int) -> void:
	if who != player:
		return
	match what:
		"trained":
			if armies.army(who, id).cards.all(func(c): return c.done >= 1.0):
				tell("%s is ready." % _army_name(id))
		"learned":
			tell("Research complete: %s." % armies.ideas[id].name)
			if armies.ideas[id].gives.has("ways"):
				view.towns.dirty = true
		"home": tell("%s has returned home." % _army_name(id))
		"barrage": tell("%s is in position. The barrage begins." % _army_name(id))
		"shells":
			announce("Falling stars! Nation %d is shelling your town. Send an army to stop its artillery." % (id + 1))
			_alarm(towns.towns[player].buildings[0].at, true)


## Tells how a battle went that was fought without the player, because their nation runs itself.
func _on_far_battle(report: Dictionary) -> void:
	var war: Dictionary = report.war
	if not war.has("due"):
		return
	for i in 2:
		if war.sides[i].player != player:
			continue
		var how := "Your battle with nation %d ended in a draw." if report.winner < 0 else ("Victory in battle with nation %d." if report.winner == i else "Defeat in battle with nation %d.")
		var gone: int = report.lost[i].size()
		announce(how % (war.sides[1 - i].player + 1) + (" %d gang%s wiped out." % [gone, " was" if gone == 1 else "s were"] if gone else ""))


func _on_spy(who: int, what: String, them: int, item: String, at: Vector2) -> void:
	if who != player:
		return
	var nation := "nation %d" % (them + 1)
	var thing: String = campaign.items[item].name if campaign and campaign.items.has(item) else item
	var how: String = WGSpies.MARKS.get(item, "")
	match what:
		"trained": tell("Your spy is ready. Drop it on another nation's town.")
		"taking": tell("Your spy is searching the town of %s." % nation)
		"stole": tell("Your spy has taken %s and is returning home." % thing)
		"home":
			if campaign == null or not campaign.items.has(item):
				tell("Your spy has returned with %s." % thing)
		"empty": tell("Your spy has returned empty-handed.")
		"watching": tell("Your spy is in position. Point at its slot to read the report." if them >= 0 else "Your spy is in position.")
		"noticed":
			tell("%s has discovered your spy, betrayed by %s." % [nation.capitalize(), how])
			_alarm(at, true)
		"caught": announce("%s has captured your spy." % nation.capitalize())
		"spotted":
			tell("Enemy spy! A spy of %s was betrayed by %s." % [nation, how])
			_alarm(at, true)
		"gone":
			announce("%s has been stolen!" % thing)
			_alarm(at, true)
		"got": announce("Your army captured the spy of %s.%s" % [nation, " %s has been recovered." % thing if item != "" else ""])


func _on_guild(who: int, what: String, them: int, gangs: int, at: Vector2) -> void:
	if who != player:
		return
	view.towns.dirty = true
	match what:
		"rebels":
			announce("Rebellion! %d gang%s left with %s and founded nation %d." % [gangs, "" if gangs == 1 else "s", armies.armies(them)[0].chief.name, them + 1])
			_alarm(at, true)
		"left": announce("%d gang%s deserted." % [gangs, "" if gangs == 1 else "s"])


## What the wall, the towers and the traps have done, to others or to the player.
func _on_defense(who: int, what: String, them: int, at: Vector2, _from: Vector2) -> void:
	if who != player:
		return
	match what:
		"wall":
			view.towns.dirty = true
			tell("Your %s is finished." % str(armies.defense.standing(player).get("name", "wall")).to_lower())
		"shot":
			# Once for every army that comes, not for every bolt.
			if towns.clock - _shot_at > 40.0:
				tell("Your ballistas are shooting at an army of nation %d." % (them + 1))
				_alarm(at, false)
			_shot_at = towns.clock
		"hit":
			if towns.clock - _hit_at > 40.0:
				tell("The defenses of nation %d are wearing down your army." % (them + 1))
				_alarm(at, true)
			_hit_at = towns.clock
		"netted":
			tell("Your net has pulled down somebody of nation %d." % (them + 1))
			_alarm(at, false)
		"caught":
			tell("A net of nation %d has pulled your flyers to the ground." % (them + 1))
			_alarm(at, true)
		"blast":
			view.towns.dirty = true
			tell("An army of nation %d has walked into a mine." % (them + 1))
			_alarm(at, false)
		"down":
			view.towns.dirty = true
			tell("A defense was destroyed in the battle. Drop a goblin on it to rebuild it.")
			_alarm(at, true)


func _on_news(who: int, them: int, what: String) -> void:
	var nation := "Nation %d" % (who + 1)
	match what:
		"ember":
			if who == player:
				var left: int = campaign.stands[them].home + campaign.stands[them].taken
				announce("You captured an ember from nation %d. %s" % [them + 1, "Its hearth has %d left." % left if left > 0 else "It was the last one."])
			elif them == player:
				announce("%s has stolen an ember from your hearth!" % nation)
			else:
				announce("%s has stolen an ember from nation %d." % [nation, them + 1])
		"cold":
			if them == player:
				announce("Your hearth has gone cold. Storm a town and bring back an ember.")
			elif who == player and armies.towns.hearths(them).size() > 1:
				announce("The hearth of nation %d is cold. Take its other cities to beat it." % (them + 1))
		"beaten":
			announce("You have beaten nation %d. Its bogarite nodes are yours." % (them + 1) if who == player else "Nation %d has been beaten." % (them + 1))
		"node":
			view.landmarks.dirty = true
			var mine: int = campaign.nodes.of(player).size()
			if who == player:
				announce("You control another bogarite node. %d of %d." % [mine, campaign.nodes.needed()])
			elif them == player:
				announce("%s has taken a bogarite node from you. %d of %d." % [nation, mine, campaign.nodes.needed()])
		"reset":
			announce(("You control most of the bogarite. Keep it for %d seconds, and the great reset wins the island." if who == player else nation + " controls most of the bogarite. Take a node back within %d seconds!") % int(campaign.rules.reset_seconds))
		"safe":
			announce("You lost a node, and the great reset has stopped." if who == player else "%s lost a node, and the great reset has stopped." % nation)
		"age":
			announce(("Your nation has entered the %s. Your people can build a Shipyard now." if who == player else nation + " has entered the %s.") % campaign.age_of(who).name)
			if who == player:
				show_models()
				paint_makes()
			view.towns.dirty = true
		"ahead": announce("You are close to winning the island. The other nations can see it too." if who == player else "%s is close to winning the island!" % nation)


func _on_awarded(one: Dictionary, how: String) -> void:
	var title: String = campaign.items[one.id].name
	if one.player == player:
		announce("%s is yours! %s" % [title, one.story])
	elif not how in ["taken", "stolen"]:
		announce("Nation %d has found %s." % [one.player + 1, title])


func _army_name(id: int) -> String:
	return WGWarBook.army_name(armies.army(player, id))


## Lets a villager say something out loud.
func say(id: int, kind: String) -> void:
	var some: Array = towns.lines.get(kind, [])
	if some.is_empty():
		return
	_said += 1
	for s in _says.duplicate():
		if s.id == id:
			_says.erase(s)
	_says.append({"id": id, "text": _spoken(id, kind, str(some[_said % some.size()])), "left": SAY_SECONDS})
	if _says.size() > 4:
		_says.pop_front()


## Goblins call what they tend by its name.
func _spoken(id: int, kind: String, line: String) -> String:
	if kind != "farm":
		return line
	var b := towns.building(player, towns.villager(player, id).get("job", {}).get("id", -1))
	return towns.crops.said(line, towns.crop(player, b.get("at", Vector2.INF)))


## Tells something that must not get lost behind something else.
func announce(text: String) -> void:
	_news.append(text)


func tell(text: String) -> void:
	_note = text
	_note_left = 5.0


# --- Where the town starts -----------------------------------------------------------------

## The layer on show: -1 for the surface, 0 for the caves.
func shown_layer() -> int:
	return view.terrain.relief.layer if view.terrain.relief else -1


## Whether the layer on show is the one the player's town lies on. The hand reaches the other one too, but only for armies.
func at_home() -> bool:
	return towns.layer_of(player) == shown_layer()


## Whether there are caves to look into, or a surface to look at.
func _has_ladder() -> bool:
	return towns._world != null and not towns._world.underground.is_empty() and not towns._world.entrances.is_empty()


func _climb() -> void:
	_climbing = 0.0
	layer_wanted.emit(-1 if shown_layer() >= 0 else 0, Vector2.INF)


## Looks at a place on the layer of the player's town.
func _go(cell: Vector2, distance: float) -> void:
	_visit(towns.layer_of(player), cell, distance)


func _visit(layer: int, cell: Vector2, distance: float) -> void:
	if layer == shown_layer():
		view.look_at_cell(cell, distance)
	else:
		layer_wanted.emit(layer, cell)


## Whether the hearth is in the hand.
func settling() -> bool:
	return _on and unsettled() and at_home()


## Whether the hearth still has to be set down. The world waits for it, also while another layer is on show.
func unsettled() -> bool:
	return settles and towns != null and player < towns.towns.size() and float(towns.rules.get("settle", 0.0)) > 0.0 and towns.unsettled(player)


## The hearth follows the hand until it is set down.
func _carry_hearth() -> void:
	var home := towns.hearth(player)
	var m: float = towns._world.cell_meters()
	if not _settling:
		_settling = true
		_place = {}
		view.look_at_cell(home.at, 900.0)
	view.terrain.show_ring(home.at, float(towns.rules.settle) / m)
	var cell := view.cell_under(_mouse) if _mouse != Vector2.INF and _over.is_empty() else Vector2.INF
	if cell == Vector2.INF:
		if view.towns.ghost:
			view.towns.ghost = {}
			view.towns.dirty = true
			view.wake()
		_place = {}
		return
	if _place and _place.at.distance_to(cell) * m < 3.0:
		return
	var why := towns.settle_refusal(player, cell)
	_place = {"at": cell, "why": why, "text": why if why != "" else _place_words(cell)}
	view.towns.ghost = {"player": player, "kind": home.kind, "cell": cell, "fits": why == "", "turn": home.turn, "moves": true}
	view.towns.dirty = true
	view.wake()


## What there is to like about a place, in a few words.
func _place_words(cell: Vector2) -> String:
	var some := towns.around(player, cell)
	var m: float = towns._world.cell_meters()
	var flat := 0
	for i in 40:
		var spot := cell + Vector2.from_angle(i * 2.4) * sqrt(i + 1.0) * 40.0 / m
		flat += int(towns._stands(towns.towns[player].home, spot) and WGCity.grade(towns._world, towns.towns[player].home, spot) <= WGCity.STEEP)
	var ground := "Plenty of level ground" if flat >= 32 else ("Some level ground" if flat >= 20 else "Little level ground")
	return "%s. In reach: %d food, %d wood, %d stone" % [ground, some.food, some.wood, some.stone]


func _set_hearth() -> void:
	_place = {}
	_carry_hearth()
	if _place.is_empty():
		return
	var why := towns.settle(player, _place.at)
	if why != "":
		tell(why)
		return
	_stop_settling()
	tell("Your hearth is lit. Give your goblins work.")
	view.look_at_cell(towns.hearth(player).at, 430.0)


func _stop_settling() -> void:
	_settling = false
	_place = {}
	view.terrain.show_ring(Vector2.ZERO, 0.0)
	view.towns.ghost = {}
	view.towns.dirty = true
	view.wake()


# --- The hand ------------------------------------------------------------------------------

func _on_input(event: InputEvent) -> void:
	if not _on or busy.call() or view.driving or view.editing or view.terrain.relief == null:
		return
	if event is InputEventMouseMotion:
		_mouse = event.position
		if not _pressed:
			_over = _find(_mouse)
			if settling() and not (_over.has("book") or _over.has("switch") or _over.has("ladder") or _over.has("chart") or _over.has("stock") or _over.has("kind") or _over.has("board") or _over.has("tab")):
				_over = {}
			# The land stays put under the book, the switch and the battles to watch.
			view.aiming = _over.has("book") or _over.has("switch") or _over.has("card") or _over.has("war") or _over.has("board") or _over.has("ranks") or _over.has("ladder")
			view.overlay.mouse_default_cursor_shape = CURSOR_ARROW
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse = event.position
		if event.pressed:
			_click = {}
			if _draws:
				var on := _find(_mouse)
				if not ["kind", "tab", "book", "switch", "card", "war", "board", "ranks", "stock", "chart", "alarm"].any(func(key): return on.has(key)):
					var from := view.cell_under(_mouse)
					if from != Vector2.INF:
						_line_cells = PackedVector2Array([from])
						_carry()
					return
				# The shelf or the book takes the shovel out of the hand.
				var kept := _held_kind
				_let_go()
				if on.get("kind", "") == kept:
					return
			if settling() and _over.is_empty():
				# The land can still be pulled along. Only a click sets the hearth down.
				_click = {"at": _mouse, "settle": true}
			elif settling() and _over.has("kind"):
				tell("Place your hearth first.")
			else:
				_grab(_mouse)
		elif not _click.is_empty() and _click.at.distance_to(_mouse) < 6.0:
			if _click.has("settle"):
				_click = {}
				_set_hearth()
				return
			if _click.has("market"):
				_click = {}
				_let_go()
				market_wanted.emit()
				return
			if _click.has("study"):
				var at: String = _click.study
				_click = {}
				_let_go()
				research_wanted.emit(at)
				return
			var id: int = _click.id
			_click = {}
			_let_go()
			if id == YARD:
				_raise_wall()
				return
			guild_wanted.emit(id)
		elif _draws:
			if not _line_cells.is_empty():
				_drop_line()
		elif _pressed and _is_drawn(_held_kind):
			# From now on, holding the button draws.
			_draws = true
			_carry()
		elif _pressed:
			_drop()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_let_go()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_L and _has_ladder() and not settling():
		_climb()


## What the hand is over: { kind (on the shelf) }, { villager }, { id (building) }, { node } or
## { switch } or { war } (to watch).
func _find(at: Vector2) -> Dictionary:
	for a in _alarms:
		if at.distance_to(_alarm_spot(a)) < 20.0:
			return {"alarm": a.at, "layer": a.layer}
	if _chart.has_point(at):
		return {"chart": true}
	if _card.has_point(at):
		return {"card": true}
	if _switch.has_point(at):
		return {"switch": true}
	if _ladder.has_point(at):
		return {"ladder": true}
	var step := board.find(at)
	if step:
		return {"board": step}
	var rank := ranks.find(at)
	if rank:
		return {"ranks": rank}
	for w in _watch:
		if w.box.has_point(at):
			return {"war": w.war}
	if _stock.has_point(at):
		return {"stock": true}
	for s in _shelf:
		if s.box.has_point(at):
			return {"kind": s.kind}
	for s in _tabs:
		if s.box.has_point(at):
			return {"tab": s.tab}
	var part := book.find(at)
	if part:
		return {"book": part}
	for s in view.towns.seen_spies:
		var foot := _on_screen(s.at)
		var top := _on_screen(s.at + Vector3(0, s.tall, 0))
		if foot != Vector2.INF and top != Vector2.INF and at.distance_to((foot + top) * 0.5) < maxf(foot.distance_to(top) * 0.62, 14.0):
			return {"spy": s.player}
	var block := view.war_map.army_at(at)
	if block:
		return block
	for a in view.towns.seen_armies:
		var pole := _on_screen(a.at)
		var tip := _on_screen(a.at + Vector3(0, a.tall, 0))
		if pole != Vector2.INF and tip != Vector2.INF and Geometry2D.get_closest_point_to_segment(at, pole.lerp(tip, 0.3), tip).distance_to(at) < maxf(pole.distance_to(tip) * 0.26, 12.0):
			return {"army": a.id, "player": a.player}
	var best := {}
	var reach := 1.0
	for v in view.towns.seen:
		var foot := _on_screen(v.at)
		var top := _on_screen(v.at + Vector3(0, v.tall, 0))
		if foot == Vector2.INF or top == Vector2.INF:
			continue
		var r := maxf(foot.distance_to(top) * 0.62, 13.0)
		var off := at.distance_to((foot + top) * 0.5) / r
		if off < reach:
			reach = off
			best = {"villager": v.id, "player": v.player}
	if best.is_empty():
		var i := _ground_at(at)
		if i >= 0:
			return {"ground": i}
	return best if best else _place_at(at)


## The deposit whose mark is under a point of the screen, as its place in WGTowns.grounds, or -1.
func _ground_at(at: Vector2) -> int:
	for c in _chips:
		if c.box.has_point(at):
			return c.i
	return -1


## The building or the place to gather at under a point of the screen, or {}.
func _place_at(at: Vector2) -> Dictionary:
	var cell := view.cell_under(at)
	if cell == Vector2.INF:
		return {}
	var m: float = towns._world.cell_meters()
	var best := {}
	var reach := 1.0
	var layer := shown_layer()
	for t in towns.towns:
		if WGWorld.layer_of(t.home) != layer:
			continue
		for b: Dictionary in t.buildings:
			if t.player != player and towns.kinds[b.kind].get("works", "") == "mine":
				# Nobody can see the mines of others.
				continue
			if view.fog and not view.fog.knows(t.player, b):
				continue
			var r := float(towns.kinds[b.kind].radius)
			var off: float = minf(cell.distance_to(b.at) * m / (r + 5.0), _screen_far(b.at, r * 0.5, at) / 34.0)
			if off < reach:
				reach = off
				best = {"id": b.id, "player": t.player}
	var here := Vector2i(cell.floor())
	var wide := ceili(34.0 / m) + 1
	for y in range(-wide, wide + 1):
		for x in range(-wide, wide + 1):
			var c := here + Vector2i(x, y)
			if towns.node(c).get("left", 0) <= 0 or towns.layer_at(c) != layer or _hidden(c, layer):
				continue
			var middle := Vector2(c) + Vector2(0.5, 0.5)
			var off := minf(cell.distance_to(middle) * m / 24.0, _screen_far(middle, 10.0, at) / 26.0)
			if off < reach:
				reach = off
				best = {"node": c}
	if best.is_empty() and at_home():
		for i in towns.grounds.size():
			var g := towns.grounds[i]
			if g.home == towns.towns[player].home and not _hidden(g.at, layer) and cell.distance_to(g.at) * m < WGTowns.GROUND_ROOM and towns.works_on(g).is_empty():
				return {"ground": i}
	return best


func _screen_far(cell: Vector2, high: float, at: Vector2) -> float:
	var p := _on_screen(view.terrain.to_world(cell, true) + Vector3(0, high, 0))
	return at.distance_to(p) if p != Vector2.INF else INF


func _on_screen(p: Vector3) -> Vector2:
	if view.terrain.relief == null or view.camera.is_position_behind(p):
		return Vector2.INF
	return view.camera.unproject_position(p) * view._holder.stretch_shrink


func _grab(at: Vector2) -> void:
	var on := _find(at)
	if on.has("alarm"):
		_visit(on.layer, on.alarm, 430.0)
	elif on.has("ladder"):
		_climb()
	elif on.has("chart"):
		chart_wanted.emit()
	elif on.has("tab"):
		tab = on.tab
	elif on.has("card"):
		_over = {}
		card_wanted.emit()
	elif on.has("war"):
		_over = {}
		watch_wanted.emit(on.war)
	elif on.has("switch"):
		run_itself(not towns.towns[player].auto)
	elif _studies_at(on) != "":
		_click = {"at": at, "study": _studies_at(on)}
	elif _is_line(on):
		_pave(on.id)
	elif _is_works(on, "assembly"):
		tell("The Orb Assembly is at work again." if armies.works.switch_assembly(player) else "The Orb Assembly is paused.")
	elif _is_market(on):
		_click = {"at": at, "market": true}
	elif on.has("board"):
		_open_goal(on.board)
	elif on.has("ranks"):
		if on.ranks.has("fold"):
			WGRankBoard.folded = not WGRankBoard.folded
		elif on.ranks.has("nation"):
			chart_wanted.emit()
	elif on.has("stock") or _is_hall(on) or on.get("book", {}).has("chief") or on.get("book", {}).has("raise"):
		if armies and armies.guild.exists():
			_click = {"at": at, "id": -1}
	elif _is_docks(on):
		book.page = 0
		tell("Choose a warship from Units and drop it on an army.")
	elif _is_yard(on):
		_click = {"at": at, "id": YARD}
	elif on.has("book"):
		if on.book.has("page"):
			book.page = on.book.page
			if book.page == 1:
				_click = {"at": at, "study": ""}
		elif on.book.has("idea"):
			_click = {"at": at, "study": on.book.idea}
		elif on.book.has("yard"):
			book.yard = on.book.yard
		elif on.book.has("unit"):
			var kind := armies.unit(player, on.book.unit)
			var why := armies.lacks(player, kind.cost)
			if armies.house_refusal(player, on.book.unit) != "":
				why = armies.house_refusal(player, on.book.unit)
			elif kind.has("rides") and not kind.has("body"):
				why = armies.need_of(player, on.book.unit)
				book.page = 3
				book.yard = true
			if why != "":
				tell(why)
			else:
				_held = on.book.duplicate()
		elif on.book.has("piece") or on.book.has("base"):
			var id: String = on.book.get("piece", on.book.get("base", ""))
			var why := towns.makes.base_refusal(player, id) if on.book.has("base") else towns.makes.fit_refusal(player, id)
			if why != "":
				tell(why)
			else:
				_held = {"base": id} if on.book.has("base") else {"piece": id}
		elif on.book.has("novice"):
			var why := armies.lacks(player, armies.spies.rules.cost)
			if armies._house(player, "train").is_empty():
				why = "Requires a Training Ground."
			if why != "":
				tell(why)
			else:
				_held = {"novice": true}
		elif on.book.has("spy"):
			_grab_spy()
		elif on.book.has("army"):
			_grab_army(on.book)
		elif on.book.has("item"):
			if campaign.items[on.book.item].for == "gang":
				_held = {"item": on.book.item}
			else:
				tell("This relic already serves your whole town.")
	elif on.has("spy"):
		if on.spy != player:
			tell("A spy of nation %d. Send an army to catch it." % (on.spy + 1))
		else:
			_grab_spy()
	elif on.has("army"):
		if on.player != player:
			tell("That army belongs to nation %d." % (on.player + 1))
		else:
			_grab_army({"army": on.army})
	elif on.has("kind"):
		var short := towns.lacks(player, on.kind)
		if short != "":
			tell(short)
		else:
			_held_kind = on.kind
	elif on.has("villager"):
		if on.player != player:
			tell("That goblin belongs to nation %d." % (on.player + 1))
		else:
			_held_id = on.villager
			if armies and armies.guild.exists():
				_click = {"at": at, "id": _held_id}
			towns.lift(player, _held_id)
			say(_held_id, "lift")
	if _held_kind != "" or _held_id >= 0 or _held:
		_pressed = true
		# The map stays where it is until the hand is empty again.
		view.aiming = true
		view.overlay.grab_focus()
		_carry()


## Points at what a goal is about: a building on the shelf, a page of the book, the Guild Hall or a place on the map.
func _open_goal(on: Dictionary) -> void:
	if on.has("fold"):
		WGGoalBoard.folded = not WGGoalBoard.folded
		return
	for g in board.shown:
		if g.id != on.get("goal", ""):
			continue
		var show: String = g.get("show", "")
		if show.begins_with("shelf:"):
			_nudge = {"kind": show.trim_prefix("shelf:"), "left": 3.0}
			tab = towns.kinds.get(_nudge.kind, {}).get("shelf", "town")
		elif show.begins_with("page:"):
			book.page = maxi(WGWarBook.PAGES.find(show.trim_prefix("page:")), 0)
		elif show == "hall" and armies and not armies.guild.hall(player).is_empty():
			_go(armies.guild.hall(player).at, 430.0)
		var at := board.goals.place(g, player)
		if at != WGGoals.NOWHERE:
			_go(at, 600.0)


## Lets the nation decide for itself, like the others do, or takes it back.
func run_itself(on: bool) -> void:
	towns.towns[player].auto = on
	tell("Your nation now runs itself. You can still give orders." if on else "You have taken control. Current tasks continue.")
	queue_redraw()


## Whether this is the finished Guild Hall of the player.
func _is_hall(on: Dictionary) -> bool:
	if armies == null or not on.has("id") or on.get("player", -1) != player:
		return false
	var b := towns.building(player, on.id)
	return b.get("done", 0.0) >= 1.0 and towns.kinds[b.kind].get("muster", false)


## The branch that is studied in this building of the player, or "".
func _studies_at(on: Dictionary) -> String:
	if armies == null or not on.has("id") or on.get("player", -1) != player:
		return ""
	var b := towns.building(player, on.id)
	return towns.kinds[b.kind].get("branch", "tech") if b.get("done", 0.0) >= 1.0 and not b.get("ruin", false) and towns.kinds[b.kind].get("study", false) else ""


## Whether this is a finished building of the player that does some work with bogarite.
func _is_works(on: Dictionary, what: String) -> bool:
	if armies == null or not on.has("id") or on.get("player", -1) != player:
		return false
	var b := towns.building(player, on.id)
	return b.get("done", 0.0) >= 1.0 and towns.kinds[b.kind].get("liquid", "") == what


## Whether a supply line of the player begins at this building.
func _is_line(on: Dictionary) -> bool:
	if not on.has("id") or on.get("player", -1) != player:
		return false
	var b := towns.building(player, on.id)
	return b.get("done", 0.0) >= 1.0 and not b.get("ruin", false) and towns.kinds[b.kind].get("line", false)


## A click on a camp or a tower asks about its road, and a second one builds it.
func _pave(id: int) -> void:
	var b := towns.building(player, id)
	var cost := towns.road_cost(player, b)
	if cost.is_empty():
		tell("The road from here is as good as it gets.")
		return
	var name: String = towns.roads()[int(b.get("road", 0))].name
	var why := towns.pave_refusal(player, id)
	if why != "":
		tell("%s. %s" % [name, why])
	elif _paving.get("id", -1) == id and towns.clock - _paving.at < 20.0 and _paving.road == int(b.get("road", 0)):
		_paving = {}
		towns.pave(player, id)
		view.towns.dirty = true
		tell("%s finished. Sledges on it are %d%% faster than on a path." % [name, roundi(towns.road_pace(b) * 100.0 - 100.0)])
	else:
		_paving = {"id": id, "at": towns.clock, "road": int(b.get("road", 0))}
		tell("%s to your hearth for %s. Click again to build it." % [name, _price_text(cost)])


static func _price_text(cost: Dictionary) -> String:
	return " and ".join(cost.keys().map(func(good): return "%d %s" % [int(cost[good]), good]))


## Whether this is the finished market of the player.
func _is_market(on: Dictionary) -> bool:
	return on.has("id") and on.get("player", -1) == player and towns.trade != null and towns.trade.market(player).get("id", -1) == on.id


## Whether this is the finished Mason's Yard of the player.
func _is_yard(on: Dictionary) -> bool:
	if armies == null or not armies.defense.exists() or not on.has("id") or on.get("player", -1) != player:
		return false
	var b := towns.building(player, on.id)
	return b.get("done", 0.0) >= 1.0 and not b.get("ruin", false) and towns.kinds[b.kind].get("walls", false)


## Whether this is the finished Shipyard of the player.
func _is_docks(on: Dictionary) -> bool:
	if armies == null or not on.has("id") or on.get("player", -1) != player:
		return false
	var b := towns.building(player, on.id)
	return b.get("done", 0.0) >= 1.0 and not b.get("ruin", false) and towns.kinds[b.kind].get("ships", false)


func _raise_wall() -> void:
	var next: Dictionary = armies.defense.next_step(player)
	var why: String = armies.defense.raise(player)
	tell(why if why != "" else "The masons are building your %s." % str(next.name).to_lower())


## How the wall stands, and what the next step of it costs.
func _wall_text() -> String:
	var d := armies.defense
	var now := d.standing(player)
	var next := d.next_step(player)
	var w: Dictionary = d.wall(player)
	var text := "No wall yet" if now.is_empty() else str(now.name)
	if not now.is_empty() and w.left < 1.0:
		text += ", %d%% whole, under repair" % int(w.left * 100.0)
	if w.next >= 0.0 and not next.is_empty():
		return text + ". %s: %d%% built" % [next.name, int(w.next * 100.0)]
	if next.is_empty():
		return text + ". It can't be built any higher"
	return text + ". Click to build a %s for %s" % [str(next.name).to_lower(), " and ".join(next.cost.keys().map(func(g): return "%d %s" % [next.cost[g], g]))]


func _grab_spy() -> void:
	var s := armies.spies.spy(player)
	if s.is_empty():
		tell("No spy. Drop the spy card on this slot.")
	elif s.done < 1.0:
		tell("Still in training.")
	else:
		_held = {"spy": player}


func _grab_army(what: Dictionary) -> void:
	var a := armies.army(player, what.army)
	if what.has("card"):
		if armies.is_home(player, a):
			_held = what.duplicate()
		else:
			tell("That army is not at home.")
	elif armies.fit(a).is_empty():
		tell("This army has no gangs yet. Drop unit cards on its slots." if a.cards.is_empty() else "This army is still in training.")
	elif a.busy >= 0 or a.runs:
		tell("%s: %s." % [_army_name(a.id), WGWarBook.state(armies, player, a).to_lower()])
	else:
		_held = {"army": a.id}


## Where something from the book would go.
func _carry_held(cell: Vector2) -> void:
	var part := book.find(_mouse)
	if _held.has("unit"):
		if part.has("army"):
			_target = part
			_why = armies.recruit_refusal(player, part.army, _held.unit)
		elif part.has("raise"):
			_target = part
			_why = _no_army()
	elif _held.has("base") or _held.has("piece"):
		var id: String = _held.get("base", _held.get("piece", ""))
		if part.get("make", "") == towns.makes.bases.get(id, towns.makes.parts.get(id, {})).for:
			_target = part
			_why = towns.makes.base_refusal(player, id) if _held.has("base") else towns.makes.fit_refusal(player, id)
	elif _held.has("novice"):
		if part.has("spy"):
			_target = part
			_why = armies.spies.train_refusal(player)
	elif _held.has("spy"):
		if part.is_empty() and cell != Vector2.INF:
			view.towns.held = {"player": player, "spy": player, "cell": cell}
			_target = _spy_target(cell) if at_home() else {}
			if not _target.has("leave"):
				_why = armies.spies.order_refusal(player, _target)
	elif _held.has("item"):
		if part.has("card"):
			_target = part
			_why = campaign.give_refusal(player, _held.item, part.card)
	elif _held.has("card"):
		if part.has("army") and part.army != _held.army:
			_target = part
		elif part.has("raise"):
			_target = part
			_why = _no_army()
		elif part.is_empty() and cell != Vector2.INF:
			_target = {"leave": true}
	elif part.is_empty() and cell != Vector2.INF:
		view.towns.held = {"player": player, "army": _held.army, "cell": cell}
		_target = _army_target(cell)
		_why = armies.order_refusal(player, _held.army, _target)


## Why gangs can't go where there is no army yet.
func _no_army() -> String:
	return "Every army needs a commander. " + ("Build a Guild Hall first." if armies.guild.hall(player).is_empty() else "Appoint one first.")


## What the spy would do at a place.
func _spy_target(cell: Vector2) -> Dictionary:
	var on := _place_at(_mouse)
	if on.has("id"):
		if on.player != player:
			return {"steal": on.player}
		return {"leave": true} if armies.spies.spy(player).phase == "home" else {"home": true}
	return {"cell": cell}


## What an army would do at a place.
func _army_target(cell: Vector2) -> Dictionary:
	for s in view.towns.seen_spies:
		var middle := _on_screen(s.at + Vector3(0, s.tall * 0.5, 0))
		if s.player != player and middle != Vector2.INF and middle.distance_to(_mouse) < 30.0:
			return {"spy": s.player}
	var block := view.war_map.army_at(_mouse)
	if block and block.player != player:
		return {"player": block.player, "army": block.army}
	for a in view.towns.seen_armies:
		var tip := _on_screen(a.at + Vector3(0, a.tall * 0.7, 0))
		if a.player != player and tip != Vector2.INF and tip.distance_to(_mouse) < 30.0:
			return {"player": a.player, "army": a.id}
	var on := _place_at(_mouse)
	if on.has("id"):
		var b := towns.building(on.player, on.id)
		if on.player == player:
			# Dropped on a hearth or a war camp, the army lives there from now on.
			return {"home": true, "base": b.id} if armies.is_base(b) else {"home": true}
		if b.done >= 1.0 and towns.kinds[b.kind].get("line", false):
			return {"player": on.player, "camp": on.id}
		if armies.can_topple(on.player, on.id):
			return {"player": on.player, "raze": on.id}
		var heart := towns.nearest_hearth(on.player, b.at)
		# Artillery fires from afar, unless it is sent to the hearth itself.
		if _held.has("army") and heart == towns.hearth(on.player) and on.id != heart.id and not armies.mortars(armies.army(player, _held.army)).is_empty():
			return {"player": on.player, "shell": true}
		return {"player": on.player, "town": true} if heart == towns.hearth(on.player) else {"player": on.player, "town": true, "city": heart.id}
	var chip := _ground_at(_mouse)
	if chip < 0:
		chip = on.get("ground", -1)
	if chip >= 0:
		var g := towns.grounds[chip]
		var owner := towns.owner_at(g.at, g.home)
		var post := armies._claim_of(owner, g.at) if owner >= 0 and owner != player else {}
		if post:
			return {"player": owner, "raze": post.id}
		return {"cell": armies._open_spot(towns.towns[player], g.at, 55.0), "ground": chip}
	for c in towns._world.crystals:
		var spot := Vector2(c.pos) + Vector2(0.5, 0.5)
		if c.layer == shown_layer() and not _hidden(spot, c.layer) and (cell.distance_to(spot) * towns._world.cell_meters() < 60.0 or _screen_far(spot, 12.0, _mouse) < 30.0):
			return {"crystal": c.id}
	var out := {"cell": cell, "on": "deep"}
	if shown_layer() < 0:
		var a := armies.army(player, _held.get("army", -1))
		var here: String = armies.ships.ground(towns.towns[player], a) if a else "land"
		out.on = here if here != "deep" and towns._stands(here, cell) else armies.ships.surface(cell)
		if out.on == "":
			out.on = "land" if here == "deep" else here
	# Whoever stands in the mouth of a cave stands in the way of everybody.
	var gate := armies.ships.gate_near(cell, 60.0)
	if gate != Vector2.INF and towns._stands(out.on, gate):
		out.cell = gate
		out.gate = true
	return out


func _drop_held() -> void:
	var why := _why
	if _target.is_empty():
		pass
	elif why != "":
		tell(why)
	elif _held.has("unit"):
		why = armies.recruit(player, _target.army, _held.unit)
	elif _held.has("base"):
		why = towns.makes.take_base(player, _held.base)
	elif _held.has("piece"):
		why = towns.makes.fit(player, _held.piece)
	elif _held.has("novice"):
		why = armies.spies.train(player)
	elif _held.has("spy"):
		why = armies.spies.dismiss(player) if _target.has("leave") else armies.spies.order(player, _target)
	elif _held.has("item"):
		why = campaign.give(player, _held.item, _target.card)
	elif _held.has("card"):
		why = armies.move_card(player, _held.army, _held.card, _target.army) if _target.has("army") else armies.dismiss(player, _held.army, _held.card)
	else:
		why = armies.order(player, _held.army, _target)
	if why != "":
		tell(why)


func _held_text() -> String:
	if _held.has("unit"):
		return "Train them for %s" % _army_name(_target.army).to_lower() if _target else "Drop it on a slot"
	if _held.has("base"):
		var b: Dictionary = towns.makes.bases[_held.base]
		return ("Use the %s for all homes" % b.name if b.for == "home" else "New riders use this: %s" % b.name if b.for == "ride" else "New siege crews use this: %s" % b.name if b.for == "siege" else "Equip the %s" % b.name) if _target else "Drop it on %s" % PLACES.get(b.for, "the " + b.for)
	if _held.has("piece"):
		var p: Dictionary = towns.makes.parts[_held.piece]
		var there: String = towns.makes.of(player)[p.for].parts.get(p.slot, "")
		return ("Equip" if there == "" else "Replace the %s" % towns.makes.parts[there].name) if _target else "Drop it on %s" % PLACES.get(p.for, "the " + p.for)
	if _held.has("novice"):
		return "Train a spy" if _target else "Drop it on the slot of the spy"
	if _held.has("spy"):
		if _target.is_empty():
			return ""
		if _target.has("leave"):
			return "Return to work in the town"
		if _target.has("home"):
			return "Return home"
		if _target.has("steal"):
			return "Steal from nation %d" % (_target.steal + 1)
		var land := towns.owner_at(_target.cell)
		return "Watch nation %d from here" % (land + 1) if land >= 0 and land != player else "Hide here"
	if _held.has("item"):
		return "Give it to them" if _target else "Drop it on a gang"
	if _held.has("card"):
		return "" if _target.is_empty() else ("Join %s" % _army_name(_target.army).to_lower() if _target.has("army") else "Return to work in the town")
	if _target.is_empty():
		return ""
	if _target.has("home"):
		var b := towns.building(player, _target.get("base", -1))
		return "Return home" if b.is_empty() or b == armies.base_of(player, armies.army(player, _held.army)) else "Live at this %s from now on" % towns.kinds[b.kind].name
	if _target.has("ground"):
		return "March to the %s" % _ground_name(_target.ground)
	if _target.has("raze"):
		return "Tear down the %s of nation %d" % [towns.kinds[towns.building(_target.player, _target.raze).kind].name, _target.player + 1]
	if _target.has("crystal"):
		var who := campaign.nodes.owner_of(_target.crystal) if campaign else -1
		return "Hold this node, it is yours" if who == player else ("Take this node from nation %d" % (who + 1) if who >= 0 else "Take this node")
	if _target.has("camp"):
		return "Raid the sledges of nation %d" % (_target.player + 1)
	if _target.has("spy"):
		return "Catch this spy of nation %d" % (_target.spy + 1)
	if _target.has("army"):
		return "Attack this army of nation %d" % (_target.player + 1)
	if _target.has("shell"):
		return "Shell the town of nation %d. The hearth storms it" % (_target.player + 1)
	if _target.has("town"):
		return ("Capture this city of nation %d" if _target.has("city") else "Storm the town of nation %d") % (_target.player + 1)
	if _target.has("gate"):
		return "Hold this cave entrance"
	return "March here" if _target.get("on", "") == armies.ships.ground(towns.towns[player], armies.army(player, _held.army)) else {"land": "March here, to the land", "sea": "March here, into the sea", "deep": "March here, into the caves"}[_target.on]


## Shows what would happen if the hand opened now.
func _carry() -> void:
	if not at_home() and _held.is_empty() and book.find(_mouse).is_empty():
		_target = {}
		_why = "Your town lies %s." % ("in the caves" if shown_layer() < 0 else "on the surface")
		view.towns.ghost = {}
		view.towns.held = {}
		return
	var cell := view.cell_under(_mouse) if _mouse != Vector2.INF else Vector2.INF
	var shelf := _shelf.any(func(s): return s.box.has_point(_mouse)) or _tabs.any(func(s): return s.box.has_point(_mouse)) or not book.find(_mouse).is_empty()
	if _held:
		if _mouse != _checked:
			_checked = _mouse
			_target = {}
			_why = ""
			_carry_held(cell)
		return
	_target = {}
	_why = ""
	if _held_kind != "":
		if cell == Vector2.INF or shelf:
			view.towns.ghost = {}
			_plan = {}
		elif _is_drawn(_held_kind):
			_carry_line(cell)
		else:
			var plot := _plot_near(cell)
			var chip := _ground_at(_mouse) if towns.kinds[_held_kind].has("on") else -1
			if chip >= 0:
				cell = towns.grounds[chip].at
			if plot:
				cell = plot.at
			_why = towns.refusal(player, _held_kind, cell)
			_target = {"cell": cell, "plot": plot}
			view.towns.ghost = {"player": player, "kind": _held_kind, "cell": cell, "fits": _why == "", "turn": towns.turn_at(player, _held_kind, cell) if towns.kinds[_held_kind].has("works") else plot.get("turn", 0.0)}
		view.towns.dirty = true
	elif armies and not book.find(_mouse).is_empty():
		# In the book, a goblin can only become a commander.
		var part := book.find(_mouse)
		view.towns.held = {}
		if armies.guild.exists() and part.has("raise"):
			_target = part
			_why = armies.guild.raise_refusal(player, _held_id)
		elif armies.guild.exists() and part.has("army"):
			_target = part
			_why = armies.guild.appoint_refusal(player, part.army, _held_id)
	elif cell != Vector2.INF:
		view.towns.held = {"player": player, "id": _held_id, "cell": cell}
		_target = _place_at(_mouse)
		if _target.is_empty():
			_target = {"cell": cell}
		if _target.get("player", player) != player:
			_why = "That belongs to nation %d." % (_target.player + 1)


## Which sorts of cover are on show: that of the tower in the hand or under it, or all of them while the defenses lie on the shelf.
func _covers_wanted() -> PackedStringArray:
	if armies == null or settling() or view.terrain.relief == null or view.terrain.relief.layer != towns.layer_of(player):
		return []
	var kind := _held_kind
	if kind == "" and _over.has("kind"):
		kind = _over.kind
	elif kind == "" and _over.has("id") and _over.get("player", -1) == player:
		kind = towns.building(player, _over.id).get("kind", "")
	var one := armies.defense.covers(kind)
	if one:
		return [one.what]
	return WGDefense.COVERS if tab == "defense" and _held.is_empty() and _held_id < 0 else PackedStringArray()


## Lays what the towers cover on the ground, together with what the one in the hand would.
func _show_cover() -> void:
	var wanted := _covers_wanted()
	_covered = []
	if not wanted.is_empty():
		_covered = armies.defense.cover(player).filter(func(c): return c.what in wanted)
		var one := armies.defense.covers(_held_kind)
		if one and view.towns.ghost.has("cell"):
			_covered.push_front(one.merged({"at": view.towns.ghost.cell, "id": -1, "ready": view.towns.ghost.fits}))
	var now := hash(_covered)
	if now != _cover_shown:
		_cover_shown = now
		view.terrain.show_cover(_covered)
		view.wake()


## What the colors on the ground mean.
func _draw_cover_key(y: float) -> void:
	var words := ["Ballista range", "Net range", "Watched land"]
	var sorts := range(words.size()).filter(func(i): return _covered.any(func(c): return c.what == WGDefense.COVERS[i]))
	if _covered.any(func(c): return not c.ready and c.id >= 0):
		words.append("Dotted: unfinished or no crew")
		sorts.append(words.size() - 1)
	var x := floorf((size.x - sorts.reduce(func(sum, i): return sum + _wide(words[i], 15) + 36.0, -4.0)) * 0.5)
	for i: int in sorts:
		var wide := _wide(words[i], 15) + 32.0
		WGStone.strip(self, Rect2(x, y, wide, 22))
		draw_rect(Rect2(x + 7, y + 6, 11, 11), WGTerrain3D.COVER_COLORS[i] if i < 3 else TEXT, i < 3, -1.0 if i < 3 else 2.0)
		_line(Vector2(x + 23, y + 16), words[i], 15)
		x += wide + 4.0


## Whether this is something that is drawn as a line.
func _is_drawn(kind: String) -> bool:
	return kind != "" and armies != null and armies.defense.exists() and towns.kinds[kind].has("row")


## The line follows the hand. With Shift it is straight.
func _carry_line(cell: Vector2) -> void:
	_show_guide()
	var m: float = towns._world.cell_meters()
	if not _line_cells.is_empty():
		if Input.is_key_pressed(KEY_SHIFT):
			_line_cells = PackedVector2Array([_line_cells[0], cell])
		elif _line_cells[-1].distance_to(cell) * m > 6.0:
			_line_cells.append(cell)
	var line := _line_cells if not _line_cells.is_empty() else PackedVector2Array([cell])
	var now := Time.get_ticks_msec()
	if _plan and _plan.end == line[-1] and _plan.count == line.size() and now < _plan.until:
		return
	if now > _known.get("until", 0):
		# Somebody may have built there in the meantime.
		_known = {"until": now + 1500}
	_plan = armies.defense.plan(player, _held_kind, line, _known)
	_plan.end = line[-1]
	_plan.count = line.size()
	_plan.until = now + 500
	view.towns.ghost = {"player": player, "kind": _held_kind, "cell": cell, "fits": _plan.fits > 0, "line": _plan.pieces}
	view.wake()


func _drop_line() -> void:
	_known = {}
	_plan = {}
	_carry()
	var line := _line_cells
	_line_cells = PackedVector2Array()
	if _plan.is_empty():
		return
	var why := armies.defense.draw(player, _held_kind, line)
	_plan = {}
	_known = {}
	if why != "":
		tell(why)
		return
	for v: Dictionary in towns.towns[player].folk:
		if v.job.get("do", "") == "build" and towns.building(player, v.job.id).get("row", -1) == towns.towns[player].buildings[-1].row:
			say(v.id, "build")
			break
	view.towns.guide = {}
	if towns.lacks(player, _held_kind) != "":
		_let_go()


## What the line in the hand would be and cost.
func _line_text() -> String:
	if _plan.is_empty():
		return "" if _draws else "Let go to start drawing"
	if _plan.fits == 0:
		return _plan.why
	if _line_cells.is_empty():
		return "Hold the button and draw a line. Shift: straight. Esc: stop" if _draws else "Let go to start drawing"
	var text := "%d %s for %s" % [_plan.fits, ("mines" if _plan.fits > 1 else "mine") if towns.kinds[_held_kind].works == "mine" else ("stretches" if _plan.fits > 1 else "stretch"), " and ".join(_plan.cost.keys().map(func(g): return "%d %s" % [_plan.cost[g], g]))]
	var out: Array = _plan.pieces.filter(func(p): return p.why != "")
	return text if out.is_empty() else "%s. Red parts are left out: %s" % [text, out[0].why.trim_suffix(".").to_lower()]


## Lays the template of the nation's own kind of town on the ground.
func _show_guide() -> void:
	var stand: int = towns.towns[player].buildings.size()
	var guide := view.towns.guide
	if guide.get("kind", "") == _held_kind and guide.stand == stand:
		return
	var role: String = towns.kinds[_held_kind].get("plot", "")
	guide = {"player": player, "kind": _held_kind, "stand": stand, "places": towns.places(player, _held_kind), "others": [], "streets": []}
	if role in ["home", "work"] and guide.places:
		guide.others = towns.places(player, "garden" if role == "home" else "hut", 8)
		var reach := 0.0
		for p: Dictionary in guide.places + guide.others:
			reach = maxf(reach, p.at.distance_to(towns.hearth(player).at) * towns._world.cell_meters())
		guide.streets = WGCity.sketch(towns, player, reach + 20.0)
	view.towns.guide = guide


## The place on the template that the hand is over. With Shift, the hand ignores the template.
func _plot_near(cell: Vector2) -> Dictionary:
	_show_guide()
	if Input.is_key_pressed(KEY_SHIFT):
		return {}
	var least := SNAP / towns._world.cell_meters()
	var best := {}
	for p: Dictionary in view.towns.guide.places:
		if p.at.distance_to(cell) < least:
			least = p.at.distance_to(cell)
			best = p
	return best


func _drop() -> void:
	if _held:
		_carry()
		_drop_held()
	elif _held_kind != "":
		# The hand may have moved since the last picture.
		_carry()
		if _target:
			var why := towns.build(player, _held_kind, _target.cell, _target.plot)
			if why == "":
				for v: Dictionary in towns.towns[player].folk:
					if v.job.get("id", -1) == towns.towns[player].buildings[-1].id:
						say(v.id, "build")
			else:
				tell(why)
	elif _held_id >= 0:
		var why := _why
		if why == "" and (_target.has("raise") or _target.has("army")):
			var who: String = towns.villager(player, _held_id).who.name
			why = armies.guild.raise(player, _held_id) if _target.has("raise") else armies.guild.appoint(player, _target.army, _held_id)
			if why == "":
				tell("%s now commands the %s." % [who, _army_name(armies.armies(player)[-1].id if _target.has("raise") else _target.army).to_lower()])
				_let_go()
				return
		elif why == "" and _target:
			var order := _target.duplicate()
			var cell := view.cell_under(_mouse)
			if cell != Vector2.INF:
				order.from = cell
			why = towns.assign(player, _held_id, order)
		if why != "":
			tell(why)
			say(_held_id, "no")
		elif _target:
			var does: String = towns.villager(player, _held_id).job.get("do", "")
			say(_held_id, does if does != "" else "rest")
	_let_go()


func _let_go() -> void:
	if towns and _held_id >= 0:
		towns.let_go(player, _held_id)
	_held_kind = ""
	_held_id = -1
	_draws = false
	_line_cells = PackedVector2Array()
	_plan = {}
	_known = {}
	_held = {}
	_checked = Vector2.INF
	_pressed = false
	_target = {}
	_why = ""
	if view:
		view.aiming = false
		view.towns.ghost = {}
		view.towns.guide = {}
		view.towns.held = {}
		view.towns.dirty = true
		view.wake()


# --- Models on the shelf -------------------------------------------------------------------

## Draws every building and heap once, side by side, into a small picture.
func _draw_models() -> void:
	_order.clear()
	_art = ART if WGView3D.pixelated else ART * 2
	if not towns.exists():
		return
	var some: Array[Array] = []
	for kind: String in towns.kinds:
		if not towns.kinds[kind].get("start", false):
			_order.append(kind)
			some.append([_shelf_model(kind), {"totem": 0.024, "watch_fire": 0.029, "new_hearth": 0.026, "thorn_fence": 0.027, "war_camp": 0.028, "refinery": 0.026, "tower": 0.017, "assembly": 0.027, "storage": 0.026, "shrine": 0.029, "shipyard": 0.029, "hut": 0.024 if towns.habit(player) == "roost" else 0.036}.get(kind, {"mine": 0.085, "trench": 0.028, "turret": 0.026, "net_cage": 0.03}.get(towns.kinds[kind].get("works", ""), 0.033 if towns.kinds[kind].get("shelf", "town") == "land" else 0.036))])
	for good in WGTowns.ALL:
		_order.append(good)
		some.append([WGTownMeshes.heap(good), 0.56])
	_order.append("diving_bell")
	some.append([WGShipMeshes.bell(), 0.72])
	_models = SubViewport.new()
	_models.own_world_3d = true
	_models.size = Vector2i(_art * some.size(), _art)
	_models.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_models)
	var look := ShaderMaterial.new()
	look.shader = preload("res://addons/world_generator/view3d/creature.gdshader")
	look.set_shader_parameter("on_show", true)
	for i in some.size():
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_colors = true
		m.use_custom_data = true
		m.mesh = some[i][0]
		m.instance_count = 1
		m.set_instance_transform(0, Transform3D(Basis(Vector3.UP, 0.35).scaled(Vector3.ONE * some[i][1]), Vector3((i - (some.size() - 1) * 0.5) * 1.3, 0, 0)))
		m.set_instance_color(0, Color.WHITE)
		m.set_instance_custom_data(0, Color(0, 0, 0, 0))
		var node := MultiMeshInstance3D.new()
		node.multimesh = m
		node.material_override = look
		_models.add_child(node)
	# A sheet that hides what reaches into the ground.
	var floor_look := StandardMaterial3D.new()
	floor_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	floor_look.albedo_color = TILE
	var sheet := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	sheet.mesh = plane
	sheet.position.y = 0.02
	sheet.material_override = floor_look
	_models.add_child(sheet)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.3
	camera.near = 0.05
	_models.add_child(camera)
	camera.look_at_from_position(Vector3(0, 0.38, 0) + Vector3(0, 2.1, 3.6), Vector3(0, 0.38, 0))
	var ink_sheet := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	ink_sheet.mesh = quad
	ink_sheet.extra_cull_margin = 16384.0
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://addons/world_generator/view3d/ink.gdshader")
	ink.render_priority = 100
	ink_sheet.material_override = ink
	ink_sheet.position = Vector3(0, 0, -2)
	camera.add_child(ink_sheet)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_COLOR
	air.environment.background_color = TILE
	_models.add_child(air)
	WGView3D.smoothen(_models, 0.0 if WGView3D.pixelated else 1.5)
	_cut_out(_models)


func _shelf_model(kind: String) -> ArrayMesh:
	if kind == "garden":
		return WGCropMeshes.garden(towns.crop(player), towns.age_of(player))
	return WGTownMeshes.building(kind, towns.age_of(player)) if kind != "hut" else _hut_model()


func _hut_model() -> ArrayMesh:
	var own := WGMakeMeshes.home(towns.makes.base(player, "home").get("id", ""))
	return own if own else WGCityMeshes.hut(towns.habit(player), towns.age_of(player))


## Takes the background out of the drawn models, from the edges inward, so they can stand on stone.
func _cut_out(from: SubViewport) -> void:
	_cut = null
	if DisplayServer.get_name() == "headless":
		return
	for i in 2:
		await RenderingServer.frame_post_draw
	if from != _models or not is_instance_valid(from):
		return
	var image := from.get_texture().get_image()
	if image == null or image.is_empty():
		return
	image.convert(Image.FORMAT_RGBA8)
	var ground := image.get_pixel(0, 0)
	var wide := image.get_width()
	var todo: Array[Vector2i] = []
	for x in wide:
		todo.append(Vector2i(x, 0))
		todo.append(Vector2i(x, _art - 1))
	for y in _art:
		for x in range(0, wide, _art):
			todo.append(Vector2i(x, y))
	while not todo.is_empty():
		var p: Vector2i = todo.pop_back()
		if p.x < 0 or p.y < 0 or p.x >= wide or p.y >= _art:
			continue
		var c := image.get_pixelv(p)
		if c.a < 0.5 or absf(c.r - ground.r) + absf(c.g - ground.g) + absf(c.b - ground.b) > 0.05:
			continue
		image.set_pixelv(p, Color.TRANSPARENT)
		todo.append_array([p + Vector2i.LEFT, p + Vector2i.RIGHT, p + Vector2i.UP, p + Vector2i.DOWN])
	_cut = ImageTexture.create_from_image(image)
	queue_redraw()


func _draw_model(id: String, box: Rect2, tint := Color.WHITE) -> void:
	model_on(self, id, box, tint)


## Draws the model of a building or a good on any canvas.
func model_on(canvas: CanvasItem, id: String, box: Rect2, tint := Color.WHITE) -> void:
	var i := _order.find(id)
	if i >= 0 and _models:
		canvas.draw_texture_rect_region(_cut if _cut else _models.get_texture(), box, Rect2(i * _art, 0, _art, _art), tint)


# --- Drawing -------------------------------------------------------------------------------

func _draw() -> void:
	if not _on or towns == null:
		return
	_draw_grounds()
	_draw_idle()
	for s in _says:
		_draw_saying(s)
	for a in _alarms:
		_draw_alarm(a)
	_draw_spies()
	_draw_stock()
	_draw_chart()
	_draw_switch()
	_draw_ladder()
	board.paint(self, _switch.end.y + 12.0, _over.get("board", {}), _settling)
	_draw_ranks()
	_draw_waiting()
	_draw_shelf()
	book.paint(self, (_over if not _pressed else {"book": book.find(_mouse)}).get("book", {}), {"goblin": _held_id} if _held_id >= 0 else _held)
	_draw_note()
	_draw_watch()
	if _mouse != Vector2.INF:
		_draw_tag()
		_draw_hand()


func _line(at: Vector2, text: String, letters: int, color := TEXT, wide := -1.0, side := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	WGStone.line(self, at, text, letters, color, wide, side)


## Letters on the paper of a speech bubble.
func _ink(at: Vector2, text: String, letters: int, color := INK, wide := -1.0, side := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(WGDeckHud.text_font(), at, text, side, wide, letters, color)


func _wide(text: String, letters: int) -> float:
	return WGStone.width(text, letters)


func _ink_wide(text: String, letters: int) -> float:
	return WGDeckHud.text_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x


func _sheet(box: Rect2) -> void:
	if box.size.y > 50.0:
		WGStone.slab(self, box.grow(4))
	else:
		WGStone.strip(self, box)


## What this nation calls itself, such as "Village", or "Tower Town" once there is a city to speak of.
func _title() -> String:
	var kind: Dictionary = towns.habits.get(towns.habit(player), {})
	var grown := WGCity.houses(towns.city, towns.most_people(player), towns.age_of(player)) >= WGCity.STEP
	return str(kind.name) if grown and not kind.is_empty() else towns.rank(player)


## The goods at the hearth and how they change in a minute, on a slab in the corner.
func _draw_stock() -> void:
	var t := towns.towns[player]
	var flow := towns.flow(player)
	# Bogarite only counts once somebody knows what to do with it.
	var liquid: bool = armies != null and armies.works != null and armies.works.exists() and (armies.knows(player, "tapping") or armies.works.stock(player) > 0.0)
	var box := Rect2(14, 14, 270, 172 if liquid else 142)
	_stock = box
	_sheet(box)
	WGStone.heading(self, box.position + Vector2(12, 27), "%s, %s" % [_title(), str(campaign.age_of(player).name if campaign else towns.rules.get("age", ""))], 22)
	for i in 3:
		var good := WGTowns.GOODS[i]
		var at := box.position + Vector2(10 + i * 74, 36)
		_draw_model(good, Rect2(at, Vector2(40, 40)))
		_line(at + Vector2(40, 19), str(int(t.goods[good])), 20, BAD if good == "food" and t.hungry else TEXT)
		_line(at + Vector2(40, 37), rate(flow[good].net), 17, _rate_color(flow[good].net), 34.0)
	for i in 3:
		var good := WGTowns.RARE[i]
		var at := box.position + Vector2(14 + i * 74, 78)
		var much := int(t.goods.get(good, 0.0))
		_draw_model(good, Rect2(at, Vector2(30, 30)))
		_line(at + Vector2(33, 21), str(much), 19, TEXT if much > 0 else WGStone.MUTED)
	if liquid:
		var works := armies.works
		var at := box.position + Vector2(29, 128)
		WGResearchTree.paint_ball(self, at, 12.0, clampf(works.stock(player) / maxf(works.room(player), 1.0), 0.08, 0.92))
		_line(at + Vector2(18, 7), "%d of %d" % [int(works.stock(player)), int(works.room(player))], 19, TEXT)
		_line(at + Vector2(100, 7), rate(works.income(player)), 17, _rate_color(works.income(player)), 40.0)
		var spheres: int = armies.bogarite.nations[player].spheres
		_line(Vector2(box.position.x, at.y + 7.0), "%d sphere%s" % [spheres, "" if spheres == 1 else "s"], 18, TEXT if spheres > 0 else WGStone.MUTED, box.size.x - 12.0, HORIZONTAL_ALIGNMENT_RIGHT)
	var idle := towns.idle(player).size()
	_line(box.position + Vector2(12, box.size.y - 14.0), "%d goblins, %d beds" % [towns.people(player), towns.beds(player)], 18, AMBER if _over.has("stock") else TEXT)
	if idle > 0:
		_line(box.position + Vector2(0, box.size.y - 14.0), "%d idle" % idle, 18, AMBER, box.size.x - 12.0, HORIZONTAL_ALIGNMENT_RIGHT)


## A change in a minute, such as "+24".
static func rate(much: float) -> String:
	var whole := roundi(much)
	return "+%d" % whole if whole > 0 else str(whole)


static func _rate_color(much: float) -> Color:
	var whole := roundi(much)
	return WGStone.GOOD if whole > 0 else (BAD if whole < 0 else WGStone.MUTED)


## The lines of the table beside the stock: { name, and a number for every good }. Lines that are all nothing are left out.
func flow_lines(flow: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for one: Array in [["Brought home", "income", 1.0], ["Eaten", "eaten", -1.0], ["New goblins", "born", -1.0], ["Traded", "trade", 1.0], ["Net per minute", "net", 1.0]]:
		var l := {"name": one[0]}
		for good in WGTowns.ALL:
			l[good] = flow[good][one[1]] * one[2]
		if one[1] in ["income", "net"] or Array(WGTowns.ALL).any(func(good): return roundi(l[good]) != 0):
			out.append(l)
	return out


## How long the food lasts, or "" while it doesn't get less.
func food_left(flow: Dictionary) -> String:
	var stock: float = towns.towns[player].goods.food
	var need: float = flow.food.eaten - flow.food.income
	# New goblins only take from what is there, so nobody starves because of them.
	if stock <= 0.0:
		return "Out of food"
	if need < 0.5:
		return ""
	var minutes := stock / need
	return "Food for less than a minute" if minutes < 1.0 else "Food for about %d minute%s" % [roundi(minutes), "" if roundi(minutes) == 1 else "s"]


## Where the goods come from and go to, beside the stock while the hand is over it.
func _draw_flow() -> void:
	var flow := towns.flow(player)
	var lines := flow_lines(flow)
	var camps: bool = Array(WGTowns.ALL).any(func(good): return flow[good].camps >= 1.0)
	var hunger := food_left(flow)
	var people := armies != null and armies.guild.exists()
	var goods := WGTowns.ALL
	var box := Rect2(_stock.end.x + 14.0, 14.0, 144.0 + 62.0 * goods.size(), 50.0 + 22.0 * (lines.size() + int(camps) + int(hunger != "") + int(people)))
	_sheet(box)
	for i in goods.size():
		_draw_model(goods[i], Rect2(box.position + Vector2(138 + i * 62, 6), Vector2(30, 30)))
	var y := box.position.y + 54.0
	for l in lines:
		var last: bool = l == lines[-1]
		if last:
			draw_rect(Rect2(box.position.x + 12, y - 17, box.size.x - 24, 1), WGStone.RIM)
		_line(Vector2(box.position.x + 12, y), l.name, 18, AMBER if last else TEXT)
		for i in goods.size():
			var much: float = l[goods[i]]
			_line(Vector2(box.position.x + 122 + i * 62, y), rate(much), 18, _rate_color(much), 58.0, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 22.0
	if camps:
		_line(Vector2(box.position.x + 12, y), "Waits at camps", 18, WGStone.MUTED)
		for i in goods.size():
			_line(Vector2(box.position.x + 122 + i * 62, y), str(int(flow[goods[i]].camps)), 18, WGStone.MUTED, 58.0, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 22.0
	if hunger != "":
		_line(Vector2(box.position.x + 12, y), hunger, 18, BAD)
		y += 22.0
	if people:
		_line(Vector2(box.position.x + 12, y), "Click to see all goblins", 18, WGStone.MUTED)


## The rolled up chart of the campaign, with a candle on it that burns down until the world ends.
func _draw_chart() -> void:
	_chart = Rect2()
	if campaign == null:
		return
	var up := 3.0 if _over.has("chart") else 0.0
	var box := Rect2(26, _stock.end.y + 16.0 - up, 212, 40)
	_chart = box.grow_individual(12, 6, 32, 8)
	draw_rect(box.grow(3), INK)
	draw_rect(box, PAPER)
	draw_rect(Rect2(box.position.x, box.end.y - 9, box.size.x, 9), PAPER_SHADE)
	draw_rect(Rect2(box.position.x, box.position.y + 5, box.size.x, 1), PAPER_SHADE)
	for x: float in [box.position.x - 9, box.end.x]:
		draw_rect(Rect2(x - 3, box.position.y + 3, 15, box.size.y - 6), INK)
		draw_rect(Rect2(x, box.position.y + 6, 9, box.size.y - 12), WOOD)
	# A ribbon in the color of the nation holds it together.
	draw_rect(Rect2(box.position.x + 14, box.position.y - 2, 12, box.size.y + 4), INK)
	draw_rect(Rect2(box.position.x + 16, box.position.y, 8, box.size.y), view.towns.colors[player % view.towns.colors.size()])
	_ink(box.position + Vector2(36, 26), "Island %d of %d" % [campaign.island, int(campaign.rules.islands)], 21)
	if not campaign.ends():
		# Nothing burns down where the world doesn't end.
		return
	var left := campaign.time_left() / float(campaign.rules.doom_seconds)
	var foot := box.position + Vector2(box.size.x + 32, box.size.y + 2)
	var high := 8.0 + 34.0 * left
	draw_rect(Rect2(foot + Vector2(-11, -5), Vector2(22, 8)), INK)
	draw_rect(Rect2(foot + Vector2(-8, -3), Vector2(16, 4)), WOOD)
	draw_rect(Rect2(foot + Vector2(-7, -5 - high), Vector2(14, high)), INK)
	draw_rect(Rect2(foot + Vector2(-5, -3 - high), Vector2(10, high - 2)), Color("#f1e3c4") if left > 0.3 else Color("#e2a08a"))
	draw_rect(Rect2(foot + Vector2(1, -1 - high), Vector2(4, high * 0.4)), PAPER_SHADE)
	var lick := sin(Time.get_ticks_msec() * 0.009) * 1.5
	var tip := foot + Vector2(lick, -20 - high)
	draw_colored_polygon(PackedVector2Array([foot + Vector2(-6, -7 - high), tip, foot + Vector2(6, -7 - high), foot + Vector2(0, -3 - high)]), INK)
	draw_colored_polygon(PackedVector2Array([foot + Vector2(-3.5, -7.5 - high), tip + Vector2(0, 4), foot + Vector2(3.5, -7.5 - high), foot + Vector2(0, -5 - high)]), Color("#ffb04a") if left > 0.15 else Color("#a45fe0"))


## The plate under the chart that lets the nation run itself. It glows while it does.
func _draw_switch() -> void:
	var on: bool = towns.towns[player].auto
	var box := Rect2(14, _stock.end.y + (72.0 if campaign else 12.0), 210.0 if _has_ladder() else 270.0, 40)
	_switch = box
	WGStone.plate(self, box, on or _over.has("switch"))
	if on:
		draw_rect(box.grow(2), AMBER, false, 3.0)
	_line(box.position + Vector2(14, 27), "Runs itself", 20, AMBER if on else TEXT)
	_line(box.position + Vector2(0, 27), "On" if on else "Off", 20, AMBER if on else WGStone.MUTED, box.size.x - 74.0, HORIZONTAL_ALIGNMENT_RIGHT)
	var track := Rect2(box.end.x - 62, box.position.y + 10, 48, 20)
	draw_rect(track.grow(2), INK)
	draw_rect(track, AMBER.darkened(0.35) if on else WGStone.SLAB)
	var knob := Rect2(track.position + Vector2(26 if on else 2, 2), Vector2(20, 16))
	draw_rect(knob.grow(1), INK)
	draw_rect(knob, AMBER if on else WGStone.MUTED)


## The plate beside the switch, with a ladder that leads to the other layer of the island.
func _draw_ladder() -> void:
	_ladder = Rect2()
	if not _has_ladder() or settling():
		return
	_ladder = Rect2(_switch.end.x + 8, _switch.position.y, 52, 40)
	var over: bool = _over.has("ladder") or _held.has("army") and _ladder.has_point(_mouse)
	WGStone.plate(self, _ladder, over, not at_home())
	var down := shown_layer() < 0
	var middle := _ladder.get_center() + Vector2(0, (2.0 if down else -2.0) if over else 0.0)
	# A hole in the ground, dark below and bright above.
	draw_rect(Rect2(middle + Vector2(-19, -14), Vector2(38, 28)), INK)
	draw_rect(Rect2(middle + Vector2(-17, -12), Vector2(34, 24)), Color("#2a2233") if down else Color("#cfe3b0"))
	draw_rect(Rect2(middle + Vector2(-17, -12 if down else 6), Vector2(34, 6)), Color("#8fae4a") if down else Color("#4a4f4a"))
	for x: float in [-7.0, 5.0]:
		draw_rect(Rect2(middle + Vector2(x - 1, -15), Vector2(5, 30)), INK)
		draw_rect(Rect2(middle + Vector2(x, -14), Vector2(3, 28)), WOOD)
	for y: float in [-8.0, -1.0, 6.0]:
		draw_rect(Rect2(middle + Vector2(-8, y - 1), Vector2(17, 4)), INK)
		draw_rect(Rect2(middle + Vector2(-7, y), Vector2(15, 2)), WOOD.lightened(0.25))


## The parts of the shelf, in the order in which the tables name them. Every building says with "shelf" where it lies.
func shelves() -> PackedStringArray:
	var out: PackedStringArray = ["town"]
	for kind: String in towns.kinds:
		var part: String = towns.kinds[kind].get("shelf", "town")
		if not part in out:
			out.append(part)
	return out


## A mark over every deposit: what it holds, and in the color of the nation that owns it.
func _draw_grounds() -> void:
	_chips.clear()
	if view.terrain.relief == null or _settling and view.distance() < 200.0:
		return
	var flat := view.war_map.shown()
	for i in towns.grounds.size():
		var g := towns.grounds[i]
		if g.home != towns.towns[player].home or towns.layer_of(player) != (view.terrain.relief.layer if view.terrain.relief else -1) or _hidden(g.at, shown_layer()):
			continue
		var p: Vector2 = view.war_map.spot(g.at) if flat else _on_screen(view.terrain.to_world(g.at, true) + Vector3(0, 46, 0))
		if p == Vector2.INF or not Rect2(Vector2.ZERO, size).has_point(p):
			continue
		var owner := _known_owner(g.at, g.home)
		var r := 15.0 if flat else 18.0
		draw_circle(p, r + 5.0, INK)
		draw_circle(p, r + 3.0, view.towns.colors[owner % view.towns.colors.size()] if owner >= 0 else PAPER_SHADE)
		draw_circle(p, r - 1.0, INK)
		draw_circle(p, r - 2.5, TILE)
		_draw_model(g.good, Rect2(p - Vector2.ONE * r * 0.92, Vector2.ONE * r * 1.84))
		_chips.append({"box": Rect2(p - Vector2.ONE * (r + 5.0), Vector2.ONE * (r + 5.0) * 2.0), "i": i})


## Whether the player has never seen a place. See WGFog.
func _hidden(cell: Vector2, layer: int) -> bool:
	return view.fog != null and view.fog.hides(cell, layer)


## Whose land a place is as far as the player can know, or -1.
func _known_owner(cell: Vector2, home: String) -> int:
	var owner := towns.owner_at(cell, home)
	return owner if owner < 0 or view.fog == null or view.fog.met(owner) or view.fog.sees(cell, WGWorld.layer_of(home)) else -1


func _ground_name(i: int) -> String:
	return str(towns.stuff(towns.grounds[i].good).get("ground", towns.grounds[i].good))


## What there is to know about a deposit.
func describe_ground(i: int) -> String:
	var g := towns.grounds[i]
	var owner := _known_owner(g.at, g.home)
	var works := towns.works_on(g)
	var kind := {}
	for id: String in towns.kinds:
		if towns.kinds[id].get("on", "") == g.good:
			kind = towns.kinds[id]
	var text := "%s, a source of %s. " % [_ground_name(i), g.good]
	if owner == player:
		return text + ("Yours. Build a %s here" % kind.get("name", "") if works.is_empty() else "Yours")
	if owner >= 0:
		return text + "Held by nation %d" % (owner + 1)
	return text + "Nobody owns it. March an army here and raise a totem"


## The leaderboard, beside the book and below the news. There is nothing to compare before the hearth is set down.
func _draw_ranks() -> void:
	if _settling:
		ranks.spots.clear()
		ranks.box = Rect2()
		return
	ranks.paint(self, Vector2(size.x - (WGWarBook.WIDE + 34.0 if armies else 14.0), 62.0), size.y - 190.0, _over.get("ranks", {}))


## The world card of the player lies under the switch until they take it, and rocks a little.
func _draw_waiting() -> void:
	_card = Rect2()
	if campaign == null or campaign.waiting.is_empty() or not campaign.over.is_empty() or book.hud_cards.is_empty():
		return
	var high := WGPaper.CARD * 0.62
	var over := _over.has("card")
	# In the corner beside the shelf. The slab with the goals always ends above it.
	var from := Vector2(26, size.y - high.y - 28.0 - (4.0 if over else 0.0))
	for i in range(campaign.waiting.size() - 1, -1, -1):
		var c: Dictionary = book.hud_cards.get(campaign.waiting[i], {})
		if c.is_empty():
			continue
		var box := Rect2(from + Vector2(i * 22.0, i * 5.0), high)
		var turn := sin(Time.get_ticks_msec() * 0.0022 + i) * 0.02
		draw_set_transform(box.get_center(), turn)
		var there := Rect2(-box.size * 0.5, box.size)
		if i == 0:
			var glow := 0.10 + 0.05 * sin(Time.get_ticks_msec() * 0.004)
			for ring in 4:
				draw_rect(there.grow(2.0 + ring * 3.0), Color(AMBER, glow + (0.08 if over else 0.0)))
		WGPaper.card(self, {"name": c.name, "color": c.get("color", "#8f978a")}, there, func(where: Rect2): WGPaper.sign(self, c.id, Color(str(c.get("color", "#8f978a"))), where))
		draw_set_transform(Vector2.ZERO)
		_card = box if _card.size == Vector2.ZERO else _card.merge(box)


## A world card of another nation, or of this one if nobody was asked, has landed somewhere.
func world_card(by: int, play: Dictionary) -> void:
	var name: String = book.hud_cards.get(play.card, {}).get("name", "A world card")
	var cell: Vector2 = play.at * towns._world.size
	var hits: bool = play.layer < 0 and towns.towns[player].home == "land" and towns.hearth(player).at.distance_to(cell) * towns._world.cell_meters() < play.radius
	if play.layer < 0:
		_alarm(cell, hits, -1)
	announce("%s played %s%s." % ["Your nation" if by == player else "Nation %d" % (by + 1), name, " on your land" if hits else ""])


## A ledge with a small model of everything that can be built, and its price on a tag.
func _draw_shelf() -> void:
	_shelf.clear()
	_tabs.clear()
	var parts := shelves()
	if not tab in parts:
		tab = parts[0]
	var some := _order.filter(func(id): return towns.kinds.has(id) and towns.kinds[id].get("shelf", "town") == tab)
	var side := clampf(size.x / (some.size() * 1.25 + 2.0), 64.0, 104.0)
	var gap := side * 0.16
	var wide := some.size() * (side + gap) + gap
	var plank := Rect2(floorf((size.x - wide) * 0.5), size.y - 34.0, wide, 26.0)
	WGStone.plate(self, plank)
	if parts.size() > 1:
		var titles: Array = Array(parts).map(func(part): return str(towns.rules.get("shelves", {}).get(part, part.capitalize())))
		var x := floorf((size.x - titles.reduce(func(sum, title): return sum + _wide(title, 18) + 32.0, -6.0)) * 0.5)
		for i in parts.size():
			var part: String = parts[i]
			var title: String = titles[i]
			var box := Rect2(x, plank.position.y - side - 40.0, _wide(title, 18) + 26.0, 28)
			WGStone.plate(self, box, part == tab or _over.get("tab", "") == part)
			_line(box.position + Vector2(0, 20), title, 18, AMBER if part == tab else TEXT, box.size.x, HORIZONTAL_ALIGNMENT_CENTER)
			_tabs.append({"box": box, "tab": part})
			x += box.size.x + 6.0
	if not _covered.is_empty():
		_draw_cover_key(plank.position.y - side - 68.0)
	for i in some.size():
		var kind: String = some[i]
		var over: bool = _over.get("kind", "") == kind and not _pressed
		var out := _held_kind == kind
		var box := Rect2(plank.position + Vector2(gap + i * (side + gap), -side - (6.0 if over else 0.0)), Vector2(side, side)).abs()
		box.position = box.position.floor()
		var short := towns.lacks(player, kind)
		_shelf.append({"kind": kind, "box": Rect2(box.position, Vector2(side, side + 34.0))})
		WGStone.plate(self, box, over, short != "" and not over)
		if not out:
			_draw_model(kind, box, Color.WHITE if short == "" else Color(0.55, 0.55, 0.53))
		_draw_price(Vector2(box.get_center().x, plank.position.y + 6.0), towns.cost_of(player, kind), side + gap)
		if _nudge.get("kind", "") == kind:
			draw_rect(box.grow(3.0 + 2.0 * sin(_nudge.left * 9.0)), AMBER, false, 3.0)
		if over:
			_draw_card(kind, box, short)


## room is how wide it may be: with many goods it is drawn smaller.
func _draw_price(middle: Vector2, cost: Dictionary, room := INF, letters := 17) -> void:
	var wide := 0.0
	var icon := 22.0 - (17 - letters) * 1.75
	var gap := maxf(letters - 12.0, 1.0)
	for good in PRICED:
		if cost.get(good, 0) > 0:
			wide += icon + _wide(str(int(cost[good])), letters) + gap
	if wide + 6.0 > room and letters > 11:
		_draw_price(middle, cost, room, letters - 1)
		return
	var box := Rect2((middle - Vector2(wide * 0.5 + 3, 0)).floor(), Vector2(wide + 6, 22))
	WGStone.strip(self, box)
	var x := box.position.x + 4
	for good in PRICED:
		if cost.get(good, 0) > 0:
			var enough: bool = towns.has(player, good) >= float(cost[good])
			if good == "bogarite":
				WGResearchTree.paint_ball(self, Vector2(x + icon * 0.5 - 1.0, box.position.y + 11.0), icon * 0.36, 0.6)
			else:
				_draw_model(good, Rect2(x, box.position.y + (22.0 - icon) * 0.5, icon - 1.0, icon - 1.0), Color(1.0, 0.96, 0.9))
			_line(Vector2(x + icon, box.position.y + 10.0 + letters * 0.36), str(int(cost[good])), letters, TEXT if enough else BAD)
			x += icon + _wide(str(int(cost[good])), letters) + gap


func _draw_card(kind: String, under: Rect2, short: String) -> void:
	var k: Dictionary = towns.kinds[kind]
	var wide := 250.0
	var home := towns.makes.base(player, "home") if kind == "hut" and towns.makes else {}
	var strain := towns.crops.strain(towns.crop(player)) if k.get("farm", "") == "food" else {}
	var texts := [str(strain.get("text", home.get("text", k.get("text", "")))), str(home.get("rule", k.get("rule", ""))), short]
	var high := 34.0
	for text: String in texts:
		if text != "":
			high += WGStone.lines_high(text, 17, wide - 20.0) + 5.0
	var box := Rect2(clampf(under.get_center().x - wide * 0.5, 8.0, size.x - wide - 8.0), under.position.y - high - 14.0, wide, high)
	_sheet(box)
	WGStone.heading(self, box.position + Vector2(10, 23), towns.name_of(player, kind) if home.is_empty() else home.name, 21)
	var y := box.position.y + 30.0
	for i in 3:
		if texts[i] != "":
			y += WGStone.lines(self, Vector2(box.position.x + 10.0, y), texts[i], 17, wide - 20.0, [WGStone.MUTED, TEXT, BAD][i]) + 5.0


## A small bubble over everybody who waits for something to do.
func _draw_idle() -> void:
	if view.distance() > 1600.0:
		return
	for v in view.towns.seen:
		if v.player != player or v.id == _held_id or not towns.villager(player, v.id).get("job", {"do": ""}).is_empty() or _says.any(func(s): return s.id == v.id):
			continue
		var p := _on_screen(v.at + Vector3(0, v.tall * 1.25, 0))
		if p != Vector2.INF:
			draw_circle(p, 10.0, INK)
			draw_circle(p, 8.0, WGStone.RIM)
			draw_circle(p, 6.5, WGStone.SLAB)
			_line(p + Vector2(-8, 6), "?", 18, AMBER, 16.0, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_saying(s: Dictionary) -> void:
	for v in view.towns.seen:
		if v.id != s.id or v.player != player:
			continue
		var p := _on_screen(v.at + Vector3(0, v.tall * 1.15, 0))
		if p == Vector2.INF or not Rect2(Vector2.ZERO, size).has_point(p):
			return
		var wide := _ink_wide(s.text, 18) + 20.0
		var box := Rect2(Vector2(clampf(p.x - wide * 0.4, 6.0, size.x - wide - 6.0), p.y - 46.0).floor(), Vector2(wide, 28))
		draw_rect(box.grow(3), INK)
		var foot := Vector2(clampf(p.x, box.position.x + 16.0, box.end.x - 16.0), box.end.y)
		draw_colored_polygon(PackedVector2Array([foot + Vector2(-10, 0), foot + Vector2(10, 0), p + Vector2(0, 2)]), INK)
		draw_rect(box, PAPER)
		draw_colored_polygon(PackedVector2Array([foot + Vector2(-6, -1), foot + Vector2(6, -1), p + Vector2(0, -4)]), PAPER)
		_ink(box.position + Vector2(10, 20), s.text, 18)
		return


## An eye over every spy on show: shut while nobody has noticed it, wide open once somebody has.
func _draw_spies() -> void:
	for s in view.towns.seen_spies:
		var one := armies.spies.spy(s.player)
		if one.is_empty() or one.phase == "home":
			continue
		var p := _on_screen(s.at + Vector3(0, s.tall * 1.6, 0))
		if p == Vector2.INF:
			continue
		var open: bool = not one.seen.is_empty()
		draw_circle(p, 13.0, INK)
		draw_circle(p, 11.0, Color("#b03018") if open else PAPER)
		if open:
			draw_circle(p, 6.0, PAPER)
			draw_circle(p, 3.0, INK)
		else:
			draw_arc(p - Vector2(0, 3), 6.0, 0.35, PI - 0.35, 9, INK, 2.0)
			for x: float in [-4.0, 0.0, 4.0]:
				draw_line(p + Vector2(x, 2.5 - absf(x) * 0.3), p + Vector2(x * 1.4, 6.0 - absf(x) * 0.4), INK, 1.5)


## Where the mark of an alarm is: over the place, or at the edge of the view on the way there.
func _alarm_spot(a: Dictionary) -> Vector2:
	var room := Rect2(Vector2(30, 160), size - Vector2(60, 330)).abs()
	var world := view.terrain.to_world(a.at, true) + Vector3(0, 24, 0)
	var p := _on_screen(world)
	if p == Vector2.INF:
		# Behind the eye. Point down and to its side.
		var off := view.camera.global_transform.basis.inverse() * (world - view.camera.global_position)
		p = Vector2(room.get_center().x + signf(off.x) * room.size.x, room.end.y)
	return p.clamp(room.position, room.end)


func _draw_alarm(a: Dictionary) -> void:
	var p := _alarm_spot(a)
	var beat := 1.0 + 0.12 * sin(a.left * 7.0)
	draw_circle(p, 18.0 * beat, INK)
	draw_circle(p, 15.0 * beat, Color("#b03018") if a.bad else Color("#5c7f2a"))
	draw_string(WGStone.title_font(), p + Vector2(-16, 9), "!", HORIZONTAL_ALIGNMENT_CENTER, 32.0, 26, PAPER)


## What can't wait. The steps of a town are goals, see WGGoalBoard, and only show up here while its slab is folded up.
func advice() -> String:
	var t := towns.towns[player]
	if t.auto:
		return ""
	if _settling:
		return "Choose where to found your town. Click to place your hearth."
	if _held_kind != "" and towns.kinds[_held_kind].get("plot", "") in ["home", "work"]:
		var kind: Dictionary = towns.habits.get(towns.habit(player), {})
		if kind.get("grows", "") != "":
			return "%s: %s" % [kind.name, kind.grows]
	if _held_kind != "" and towns.kinds[_held_kind].get("found", false):
		return "Found a city far from every hearth. A place near trees, food and a deposit is best."
	if _is_drawn(_held_kind):
		return "Hold the button and draw a line across a pass or along your border. Shift: straight. Esc: stop."
	if _held_kind != "" and towns.kinds[_held_kind].get("field", false):
		return "Place it inside your border, or beside one of your armies on free land."
	if t.hungry:
		return "Your goblins are starving. Send some to gather berries."
	for b: Dictionary in t.buildings:
		if b.get("ruin", false):
			var wet := towns.makes.drowned(t, b) and not towns.makes.does(player, "floats")
			if not wet:
				return "The flood has passed. Drop a goblin on a ruin to rebuild it."
			continue
		if b.done < 1.0 and towns.workers(player, b.id) == 0 and not (b.has("army") and towns._army_at(player, b.at)):
			return "A building is unfinished. Drop a goblin on it."
		if b.done >= 1.0 and towns.kinds[b.kind].get("line", false) and towns.workers(player, b.id) == 0:
			return "Your %s needs a hauler. Drop a goblin on it." % towns.kinds[b.kind].name
		if b.done >= 1.0 and towns.carries_liquid(b) and armies and armies.works.exists() and b.store.get(WGTowns.LIQUID, 0.0) >= armies.works.vat() - 0.5 and not towns.is_cut(b) and armies.works.stock(player) < armies.works.room(player):
			return "The vat of an Extraction Tower is full. Drop another goblin on it, or click it for a better road."
		if b.done >= 1.0 and towns.kinds[b.kind].get("trade", false) and towns.workers(player, b.id) == 0 and towns.trade.find(player):
			return "Another nation wants to trade. Drop a goblin on your Market."
		if b.done >= 1.0 and towns.kinds[b.kind].has("crew") and towns.workers(player, b.id) == 0:
			return "Your Ballista Tower has no crew. Drop a goblin on it."
	if armies and armies.works.exists():
		for a: Dictionary in armies.armies(player):
			if a.job.do == "hold" and a.path.is_empty() and a.get("sack", 0.0) >= armies.works.sacks() - 0.5:
				return "The sacks of your %s are full of bogarite. Send it home to unload." % _army_name(a.id).to_lower()
	return board.advice()


func _draw_note() -> void:
	var text := _note if _note_left > 0.0 else advice()
	if text == "":
		return
	var wide := _wide(text, 20) + 32.0
	var across := size.x - (WGWarBook.WIDE + 24.0 if armies else 0.0)
	var left := 296.0 if across - 296.0 > wide else 14.0
	var box := Rect2(Vector2(maxf((across - wide) * 0.5, left), 14.0 if left > 20.0 else 164.0).floor(), Vector2(wide, 32))
	_sheet(box)
	_line(box.position + Vector2(16, 23), text, 20, AMBER if _note_left > 0.0 else TEXT)


## A plate for every battle that goes on without the player. A click opens it, and otherwise the news tells how it went.
func _draw_watch() -> void:
	_watch.clear()
	if armies == null:
		return
	var y := -1.0
	for war in armies.far_battles(player):
		var text := _war_text(war)
		var wide := _wide(text, 19) + 132.0
		var across := size.x - WGWarBook.WIDE - 24.0
		# In the middle, but never under the leaderboard.
		var end := ranks.box.position.x - 12.0 if ranks.box.has_area() else across
		var beside := end - 296.0 > wide
		if y < 0.0:
			y = 56.0 if beside else (board.box.end.y if board.box.has_area() else _switch.end.y) + 10.0
		var box := Rect2(Vector2(clampf((across - wide) * 0.5, 296.0, end - wide) if beside else 14.0, y).floor(), Vector2(wide, 38))
		var over: bool = _over.get("war", {}).get("id", -1) == war.id
		WGStone.plate(self, box, over)
		_line(box.position + Vector2(14, 25), text, 19)
		var tab := Rect2(box.end.x - 98, box.position.y + 6, 90, 26)
		draw_rect(tab, INK)
		draw_rect(tab.grow(-2), AMBER if over else AMBER.darkened(0.25))
		draw_string(WGStone.font(), tab.position + Vector2(0, 19), "Watch", HORIZONTAL_ALIGNMENT_CENTER, tab.size.x, 18, INK)
		# How long it can still be watched.
		draw_rect(Rect2(box.position + Vector2(14, 31), Vector2((wide - 126.0) * clampf((war.due - towns.clock) / WGArmies.FAR_BATTLE, 0.0, 1.0), 2)), AMBER)
		_watch.append({"box": box, "war": war})
		y += 46.0


## What a battle of the player is about, in one line.
func _war_text(war: Dictionary) -> String:
	var mine: bool = war.sides[0].player == player
	var them: int = war.sides[1 if mine else 0].player + 1
	match war.type:
		"town": return "You storm the town of nation %d" % them if mine else "Nation %d storms your town!" % them
		"ambush": return "You raid the sledges of nation %d" % them if mine else "Nation %d raids your sledges!" % them
		"bogarite": return "You fight nation %d for a crystal" % them
	return "You fight nation %d" % them


func _place_text() -> String:
	if _target.plot.is_empty():
		return "Place building. Marked plots suit your town" if view.towns.guide.places else "Place building"
	match _target.plot.role:
		"home": return "Good plot for a home"
		"work": return "Good plot for a workshop"
		"guard": return "Good place for a defense"
		"store": return "Good plot for storage, close to resources"
		"ground": return "Build it here"
	return "Good plot beside the road"


## What the hand is over, or what would happen if it opened.
func _draw_tag() -> void:
	var text := ""
	var bad := false
	if _settling and _place:
		text = _place.text
		bad = _place.why != ""
	elif _held:
		text = _why if _why != "" else _held_text()
		bad = _why != ""
	elif _is_drawn(_held_kind):
		text = _line_text()
		bad = not _plan.is_empty() and _plan.fits == 0
	elif _held_kind != "":
		text = _why if _why != "" else (_place_text() if _target else "")
		bad = _why != ""
	elif _held_id >= 0:
		text = _why if _why != "" else _order_text(_target)
		bad = _why != ""
	elif _over.has("alarm"):
		text = "Go and look"
	elif _over.has("stock"):
		_draw_flow()
		return
	elif _over.get("book", {}).has("chief"):
		var chief: Dictionary = armies.army(player, _over.book.army).get("chief", {})
		text = "Appoint a commander" if chief.is_empty() else "Commander: %s. Click to open the Guild Hall" % chief.name
	elif _over.get("book", {}).has("raise"):
		text = "Appoint a commander to raise a new army. Click, or drop a goblin here" if armies.guild.hall(player) else "Requires a Guild Hall"
	elif _over.has("card"):
		text = "Your world card. Pick it up to choose where it lands"
	elif _over.has("war"):
		text = "Watch this battle. Your chief is in command"
	elif _over.has("ranks"):
		text = ranks.tell(_over.ranks)
	elif _over.has("ground"):
		text = describe_ground(_over.ground)
	elif _over.has("switch"):
		text = "Take control of your nation" if towns.towns[player].auto else "Let your nation gather, build and fight on its own"
	elif _over.has("ladder"):
		text = "Climb down and look into the caves" if shown_layer() < 0 else "Climb up and look at the surface"
		text += ". Hold an army here to take it along"
	elif _over.has("board"):
		_draw_goal(board.tell(_over.board))
		return
	elif _over.has("chart"):
		text = "Your boat is ready to sail" if not campaign.over.is_empty() else ("Sea chart. The world ends in %d minutes" % ceili(campaign.time_left() / 60.0) if campaign.ends() else "Sea chart")
	elif _over.has("spy"):
		var s := armies.spies.spy(_over.spy)
		text = "Your spy. %s%s" % [WGWarBook.spy_state(s), ". Discovered, betrayed by " + WGSpies.MARKS.get(s.how, "") if not s.seen.is_empty() else ""] if _over.spy == player else "Spy of nation %d, betrayed by %s" % [_over.spy + 1, WGSpies.MARKS.get(s.get("how", ""), "luck")]
	elif _over.has("army"):
		var a := armies.army(_over.player, _over.army)
		text = ("%s%s. %s" % [_army_name(a.id), " under " + a.chief.name if not a.chief.is_empty() else "", WGWarBook.state(armies, player, a)] if _over.player == player else "Army of nation %d" % (_over.player + 1)) + ", %d gangs" % armies.fit(a).size()
		if _over.player == player and a.get("sack", 0.0) >= 1.0:
			text += ", carries %d bogarite" % int(a.sack)
		if _over.player != player and armies.spies.exists() and armies.spies.watches(player, _over.player):
			text += ". " + WGWarBook.state(armies, _over.player, a).replace("nation %d" % (player + 1), "you")
	elif _over.has("villager"):
		text = describe(_over.player, _over.villager)
	elif _over.has("id"):
		text = describe_building(_over.player, _over.id)
	elif _over.has("node"):
		var n := towns.node(_over.node)
		if n:
			text = "%s, %d left" % [n.id.capitalize(), n.left]
	if text == "":
		return
	var wide := _wide(text, 17) + 16.0
	var at := _mouse + Vector2(30, 22)
	at.x = minf(at.x, size.x - wide - 8.0)
	at.y = minf(at.y, size.y - 34.0)
	if _over.has("ranks") and _held.is_empty():
		# Beside the leaderboard, not on top of it.
		at = Vector2(maxf(ranks.box.position.x - wide - 14.0, 8.0), _mouse.y - 12.0)
	var box := Rect2(at.floor(), Vector2(wide, 24))
	_sheet(box)
	_line(box.position + Vector2(8, 17), text, 17, BAD if bad else TEXT)


## What a line on the slab of goals means, beside it.
func _draw_goal(text: String) -> void:
	if text == "":
		return
	var wide := minf(_wide(text, 17), 300.0)
	var box := Rect2(Vector2(board.box.end.x + 14.0, _mouse.y - 14.0).floor(), Vector2(wide + 18.0, WGStone.lines_high(text, 17, wide + 2.0) + 12.0))
	_sheet(box)
	WGStone.lines(self, box.position + Vector2(9, 6), text, 17, wide + 2.0)


func _order_text(target: Dictionary) -> String:
	if target.has("raise"):
		return "Command a new army"
	if target.has("army"):
		return "Command the %s" % _army_name(target.army).to_lower()
	if target.has("node"):
		return "Gather " + towns.node(target.node).get("id", "")
	if target.has("id"):
		var b := towns.building(player, target.id)
		var k: Dictionary = towns.kinds[b.kind]
		if b.done < 1.0:
			return "Build it"
		if k.has("farm"):
			return "Work here" if k.has("on") else "Tend the " + _crop_word(player, b)
		if k.get("trade", false):
			return "Trade with other nations"
		if k.has("crew"):
			return "Man the ballista"
		return "Haul bogarite to the hearth" if towns.carries_liquid(b) else ("Haul to the hearth" if k.get("line", false) else "Rest here")
	return "Stand here" if target else ""


func _crop_word(who: int, b: Dictionary) -> String:
	return towns.crops.strain(towns.crop(who, b.at)).get("many", "crops")


## What a villager is doing, in a few words.
func describe(who: int, id: int) -> String:
	var v := towns.villager(who, id)
	if v.is_empty():
		return ""
	var text: String = {"gather": "Gathers", "build": "Builds", "haul": "Hauls to the hearth", "man": "Mans the ballista", "trade": "Waits at the market for a trade"}.get(v.job.get("do", ""), "Idle")
	if v.job.get("do", "") == "farm":
		var there := towns.building(who, v.job.id)
		text = "Works at the %s" % towns.kinds[there.kind].name if towns.kinds[there.kind].has("on") else "Tends the " + _crop_word(who, there)
	if v.has("deal"):
		text = "On the way to trade with nation %d" % (v.deal.them + 1)
	elif v.job.get("do", "") == "trade" and v.phase == "back":
		text = "Returns from trading"
	if v.job.get("do", "") == "gather":
		text += " " + str(towns.node(v.job.node).get("id", ""))
	var parts: PackedStringArray = []
	for good: String in v.load:
		parts.append("%d %s" % [v.load[good], good])
	if not parts.is_empty():
		text += ", carries " + " and ".join(parts)
	if who == player:
		text += _each_minute([v])
	return "%s. %s" % [v.who.name, text] if who == player else "Nation %d. %s" % [who + 1, text]


## What some villagers bring in a minute, such as ". 24 food a minute", or "" before their first trip is done.
func _each_minute(folk: Array) -> String:
	var sums := {}
	for v: Dictionary in folk:
		for home: bool in [true, false]:
			var some := towns.brings(v, home)
			for good: String in some:
				sums[good] = sums.get(good, 0.0) + some[good]
	var parts: PackedStringArray = []
	for good: String in Array(WGTowns.ALL) + [WGTowns.LIQUID]:
		if roundi(sums.get(good, 0.0)) > 0:
			parts.append("%d %s" % [roundi(sums[good]), good])
	return "" if parts.is_empty() else ". %s a minute" % " and ".join(parts)


func describe_building(who: int, id: int) -> String:
	var b := towns.building(who, id)
	if b.is_empty():
		return ""
	var k: Dictionary = towns.kinds[b.kind]
	var text: String = towns.name_of(who, b.kind, b.at) if b.kind != "hut" or towns.makes.base(who, "home").is_empty() else str(towns.makes.base(who, "home").name)
	if b.get("ruin", false):
		if who == player:
			var why := towns.makes.ruin_refusal(player, b)
			var price := towns.makes.ruin_price(player, b)
			text = "Ruins of a %s. %s" % [text, why if why != "" else "Drop a goblin here to rebuild it for %s" % " and ".join(price.keys().map(func(g): return "%d %s" % [price[g], g]))]
		else:
			text = "Ruins of a " + text
	elif b.done < 1.0:
		text += ", %d%% built" % int(b.done * 100.0)
	elif towns.carries_liquid(b):
		text += _tower_text(who, b)
	elif k.get("line", false):
		var parts: PackedStringArray = []
		for good in WGTowns.ALL:
			if b.store.get(good, 0.0) >= 1.0:
				parts.append("%d %s" % [b.store[good], good])
		text += ", empty" if parts.is_empty() else ", holds " + ", ".join(parts)
		var hands := towns.workers(who, id)
		text += ". %d hauler%s" % [hands, "" if hands == 1 else "s"] if hands else ". No haulers"
		if who == player:
			text += _each_minute(towns.towns[who].folk.filter(func(v): return v.job.get("id", -1) == id)) + _road_text(b)
	elif armies and armies.is_base(b) and who == player:
		var some: Array = armies.armies(player).filter(func(a): return armies.base_of(player, a) == b).map(func(a): return _army_name(a.id).to_lower())
		text += ". Home of the " + " and the ".join(PackedStringArray(some)) if some else ". Drop an army here to make this its home"
	elif k.get("trade", false):
		var hands := towns.workers(who, id)
		text += ", %s, %d of %d traders" % ["open" if towns.trade.of(who).open else "closed", hands, k.get("workers", 1)]
		if who == player:
			text += ". Click it to trade"
	elif k.has("liquid") or k.has("branch"):
		text += _works_text(who, b)
	elif k.get("walls", false) and who == player and armies and armies.defense.exists():
		text += ". " + _wall_text()
	elif k.has("crew"):
		text += ", crew of %d" % towns.workers(who, id) if towns.workers(who, id) else ". Without a crew it can't shoot"
		if who == player and towns.workers(who, id) < int(k.crew):
			text += ". Drop a goblin on it"
	elif k.get("ships", false) and who == player:
		text += ". Click it to choose a warship"
	elif k.get("muster", false) and who == player:
		text += ". Click it to see your commanders"
	elif k.has("farm"):
		text += ", %d of %d workers" % [towns.workers(who, id), k.get("workers", 1)]
		if who == player:
			text += _each_minute(towns.towns[who].folk.filter(func(v): return v.job.get("id", -1) == id))
	return text if who == player else "Nation %d. %s" % [who + 1, text]


## How an Extraction Tower and its supply line are doing.
func _tower_text(who: int, b: Dictionary) -> String:
	if armies == null or not armies.works.exists() or not armies.bogarite.towers.has(b.get("crystal", -1)):
		return ""
	var works := armies.works
	var hands := towns.workers(who, b.id)
	var text := ". Vat %d of %d" % [int(b.store.get(WGTowns.LIQUID, 0.0)), int(works.vat())]
	if who == player:
		var foe := works.taken_by(who, b)
		if foe >= 0:
			text = ". Stands still, nation %d controls this node. Take it back with an army%s" % [foe + 1, text]
		else:
			text = ". Draws %d a minute, vat %d of %d" % [roundi(works.yield_of(b)), int(b.store.get(WGTowns.LIQUID, 0.0)), int(works.vat())]
		text += ". %d hauler%s" % [hands, "" if hands == 1 else "s"] if hands else ". No haulers"
		text += _each_minute(towns.towns[who].folk.filter(func(v): return v.job.get("id", -1) == b.id))
		text += _road_text(b)
	return text


## What there is to know about the road of a camp or a tower of the player.
func _road_text(b: Dictionary) -> String:
	if towns.is_cut(b):
		return ". Blocked by raiders for %d seconds" % ceili(b.cut - towns.clock)
	var step := int(b.get("road", 0))
	var text: String = ". %s" % towns.roads()[step - 1].name if step > 0 else ""
	return text + (". Click it for a better road" if step < towns.roads().size() else "")


## What a building of the works or of research is busy with.
func _works_text(who: int, b: Dictionary) -> String:
	var k: Dictionary = towns.kinds[b.kind]
	if who != player or armies == null:
		return ""
	if k.has("branch"):
		var at := armies.research.studies(player, k.branch)
		return ". %s. Click it to open the research tree" % ("Studies " + ", ".join(at.map(func(id): return armies.idea(id).name)) if at else "Nothing is studied here")
	var n := armies.bogarite.nations[player]
	match k.get("liquid", ""):
		"assembly":
			if n.distilling > 0.0:
				return ". A sphere is ready in %d seconds" % ceili(n.distilling)
			return ". Paused. Click it to resume" if b.get("off", false) else ". Waits for %d bogarite" % int(armies.bogarite.rule("sphere_power"))
		"storage": return ". %d spheres" % n.spheres
		"shrine": return ". %d of %d spheres" % [n.shrine, int(armies.bogarite.rules.spheres_per_draw)]
	return ""


## The hand itself: open, pointing at something it could take, or closed around it.
func _draw_hand() -> void:
	var grips := _pressed or (_settling and not _place.is_empty())
	var points: bool = not grips and (not _over.get("book", {"book": true}).has("book") or _over.has("army") or _over.has("stock") or _is_hall(_over) or _is_market(_over) or _is_yard(_over) or _is_docks(_over) or _studies_at(_over) != "" or _is_works(_over, "assembly") or _is_line(_over) or _over.get("spy", -1) == player or _over.has("kind") or _over.has("tab") or _over.has("alarm") or _over.has("chart") or _over.has("switch") or _over.has("ladder") or _over.has("card") or _over.has("war") or _over.get("player", -1) == player and _over.has("villager"))
	if _held.has("unit") or _held.has("card"):
		var one := {} if _held.has("unit") else armies._card(armies.army(player, _held.army), _held.card)
		if _held.has("unit") or one:
			book.small(self, armies.unit(player, _held.unit) if _held.has("unit") else armies.kind_of(one), Rect2(_mouse + Vector2(-34, -52), Vector2(68, 76)))
	elif _held.has("base") or _held.has("piece"):
		var id: String = _held.get("base", _held.get("piece", ""))
		book._make(self, id, Rect2(_mouse + Vector2(-46, -34), Vector2(92, 58)), towns.makes.bases.get(id, towns.makes.parts.get(id, {})))
	elif _held.has("novice") or _held.has("spy"):
		book.small(self, book.spy_kind(), Rect2(_mouse + Vector2(-34, -52), Vector2(68, 76)))
	elif _held.has("item"):
		book.trinket(self, campaign.items[_held.item], Rect2(_mouse + Vector2(-40, -30), Vector2(80, 50)))
	elif _held.has("army"):
		WGWarBook._flag(self, _mouse + Vector2(-2, 10), 2.2, view.towns.colors[player % view.towns.colors.size()], view.towns.flags.get(player))
	paint_hand(self, _mouse, grips, points)


## The green hand that is the pointer everywhere in the game.
static func paint_hand(canvas: CanvasItem, at: Vector2, grips: bool, points: bool) -> void:
	var bones: Array[Array] = []
	# Fingers as lines from the palm: from, to, thickness. The tip of the first finger is the mouse.
	if grips:
		for i in 4:
			bones.append([at + Vector2(-9 + i * 7, 5), at + Vector2(-9 + i * 7, 15), 8.0])
		bones.append([at + Vector2(-14, 20), at + Vector2(-5, 13), 8.0])
	elif points:
		bones.append([at + Vector2(1, 3), at + Vector2(5, 24), 8.0])
		for i in 3:
			bones.append([at + Vector2(12 + i * 7, 18 + i * 2), at + Vector2(11 + i * 6, 27), 8.0])
		bones.append([at + Vector2(-7, 27), at + Vector2(3, 33), 8.0])
	else:
		for i in 4:
			bones.append([at + Vector2(1 + i * 8, 4 + absf(i - 1.2) * 3.0), at + Vector2(5 + i * 6, 25), 8.0])
		bones.append([at + Vector2(-9, 21), at + Vector2(3, 33), 8.0])
	var palm := at + (Vector2(2, 20) if grips else Vector2(14, 32))
	for b in bones:
		_bone(canvas, b[0], b[1], b[2] + 5.0, INK)
	canvas.draw_circle(palm, 15.5, INK)
	_bone(canvas, palm, palm + Vector2(8, 18), 19.0, INK)
	_bone(canvas, palm, palm + Vector2(8, 17), 14.0, SKIN_DARK)
	canvas.draw_circle(palm, 13.0, SKIN)
	for i in bones.size():
		_bone(canvas, bones[i][0], bones[i][1], bones[i][2], SKIN if i < 4 else SKIN.lerp(SKIN_DARK, 0.25))
		canvas.draw_circle(bones[i][0] + Vector2(-1, -1), 2.0, Color("#d8c9a4"))
		if i > 0 and i < 4:
			canvas.draw_line((bones[i][0] + bones[i - 1][0]) * 0.5 + Vector2(0, 6), (bones[i][1] + bones[i - 1][1]) * 0.5, SKIN_DARK, 2.0)
	# The cuff of a hide sleeve.
	_bone(canvas, palm + Vector2(3, 22), palm + Vector2(17, 17), 11.0, INK)
	_bone(canvas, palm + Vector2(3, 22), palm + Vector2(17, 17), 6.0, Color("#b98a5a"))


static func _bone(canvas: CanvasItem, a: Vector2, b: Vector2, thick: float, color: Color) -> void:
	canvas.draw_line(a, b, color, thick)
	canvas.draw_circle(a, thick * 0.5, color)
	canvas.draw_circle(b, thick * 0.5, color)
