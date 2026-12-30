@tool
class_name WGBattle
extends RefCounted
## A battle between two armies on a field of its own.
##
## An army is a chief and some gangs, one for each unit card. Gangs fight by themselves, and every kind does
## it in its own way ("act" in the roll tables). Players step in with order() and play(). Which orders there
## are, how far they are heard and how long they are kept follows from how well a nation communicates.
##
## Time moves in fixed steps and luck comes from the seed, so the same orders at the same time give the same
## battle on every computer. Places are in metres from the middle of the field. All numbers come from
## "battle", "gangs" and "battle_cards" in the roll tables.

## Something to show: "misheard", "deaf", "flee", "rally", "pounce", "gasp", "stones", "wild", "chief", "gone",
## "card" and "over". group is -1 if it is not about one gang. About works, group is the number of the work: "breach" (a
## stretch of wall of side has fallen), "down" (a tower or cage of side), "blast" (a mine of side went off) and, about a
## gang, "netted".
signal happened(side: int, what: String, group: int)

const STEP := 0.2
const TYPES: PackedStringArray = ["kingdom", "town", "bogarite", "ambush"]
const ACTS: PackedStringArray = ["line", "skirmish", "wall", "sneak", "rage", "drum", "mob", "haul", "chief", "trample", "ship", "siege"]
const ORDERS: PackedStringArray = ["go", "hit", "guard", "back", "steer"]
const EFFECTS: PackedStringArray = ["nerve", "heal", "hurt", "slow", "haste", "hide", "blind", "forget", "refill"]
## Metres that a thrown stone flies in a second.
const STONE_SPEED := 150.0
## So many gangs find a long way in one step, so that large battles don't stop the game for a moment.
const SEARCHES := 2
## How close hidden gangs are found out.
const FOUND := 42.0
## A warship under water shows itself for so many seconds after a shot.
const SEEN := 5.0

var rules := {}
var kinds := {}
var cards := {}
var lines := {}
var type := "kingdom"
var field: WGBattleField
## { player, auto, talk (what the table says about it), hand, deck, next_card, rest, ready, points, stunned }.
## Side 0 attacks, side 1 defends.
var sides: Array[Dictionary] = []
## { id, side, kind, card (whatever the game wants back), at (the middle of its people), path, folk, mode, foe,
## order, heard, nerve, hidden, stones, clock (time in this mode), out ("", "ran", "dead" or "across"), kills }
## The people of a gang are { at, was, yaw, gone, health, wait, aim }.
var groups: Array[Dictionary] = []
## Cards at work: { card, side, at, left }.
var effects: Array[Dictionary] = []
## Stones in the air: { from, to, at (0 to 1), long, foe, folk, hurt, side }.
var stones: Array[Dictionary] = []
## Where something went off: { at, r, time }.
var bursts: Array[Dictionary] = []
## Walls, towers and traps: { id (of the building, or -1), kind ("wall", "gate", "turret", "net_cage", "trench" or "mine"), side,
## at, turn, whole, left (0 when it is broken or used up), wait, crew, hit (when it was last struck) }. The first ones are the
## stretches of field.walls, in the same order.
var works: Array[Dictionary] = []
## Something to see for a moment: { what ("blast" or "net"), at, from, time }.
var flashes: Array[Dictionary] = []
## The numbers for all of that. See WGDefense.
var defense := {}
## What siege engines have in the air: { from, to, at (0 to 1), long, shot ("stone", "bolt" or "star"), side, by, k }.
var shots: Array[Dictionary] = []
## Where they came down, to show it: { at, shot, r, time }.
var blasts: Array[Dictionary] = []
## Those who fell: { at, yaw, kind, side, time }.
var fallen: Array[Dictionary] = []
## "muster" until both sides are ready, then "fight", then "over".
var stage := "muster"
## Everything the players did, in order: [step (how many had passed), side, what ("place", "ready", "order", "play", "auto" or
## "give_up"), and what goes with it]. Only plain values. Played on the same battle on another computer with follow(), it goes
## the same way there.
var deeds: Array[Array] = []
## 0, 1, or -1 for a draw. Only counts when it is over.
var winner := -1
var clock := 0.0
## What is fought over: a hearth, a crystal, or the middle of the field.
var heart := Vector2.ZERO

## What the age gives to everybody here. See WGCampaign.
var _age := {}
var _seed := 0
var _rolls := 0
## While a chief gives orders instead of a player.
var _by_chief := false
## See _look_ahead().
var _together := 0.0
var _left := 0.0
var _slow: Array[float] = []


## war is { type, seed, sides: [{ player, auto, talk (0 to 2), lead (see WGGuild.lead()), gangs: [{ kind, card, left (0 to 1), rig }],
## allies (more armies of that side: [{ army, lead, gangs }]), mobs (how many groups of townspeople help the defender) }, ...] }.
## rig is what a gang rides or shoots with, see WGMakes.rig(). Its numbers take the place of those of the unit.
func _init(war := {}, on: WGBattleField = null, tables: WGTables = null) -> void:
	if tables:
		rules = tables.battle
		lines = tables.battle_lines
		defense = tables.defense
		for g in tables.gangs:
			kinds[g.id] = g
		for c in tables.battle_cards:
			cards[c.id] = c
	if on == null or war.is_empty():
		return
	field = on
	type = war.type
	_seed = int(war.get("seed", 1))
	_age = war.get("age", {})
	heart = field.near(field.middle)
	for i in 2:
		var from: Dictionary = war.sides[i]
		var talk: Dictionary = rules.talk[clampi(from.get("talk", 0), 0, rules.talk.size() - 1)]
		var lead: Dictionary = from.get("lead", {})
		var voice := float(talk.reach)
		if float(lead.get("reach", 1.0)) != 1.0:
			talk = talk.merged({"reach": float(talk.reach) * float(lead.reach)}, true)
		sides.append({"player": from.player, "arms": from.get("arms", {}), "auto": from.get("auto", true), "talk": talk, "voice": voice, "hand": [], "deck": _shuffled(i), "next_card": 3.0, "rest": 0.0,
			"ready": false, "points": 0.0, "stunned": 0.0, "think": 2.0 + i})
		_age = from.get("age", war.get("age", {}))
		_add_army(i, from.get("army", -1), from.gangs, lead)
		for more: Dictionary in from.get("allies", []):
			_add_army(i, more.army, more.gangs, more.get("lead", {}))
		var ways: Array = from.get("ways", [])
		for g in groups:
			if g.side == i:
				# Beasts, mounts and engines stay on the ground, whoever leads them.
				var beast: bool = g.k.has("animal") or g.k.has("rides")
				g.wings = g.k.get("flies", false) or g.k.get("ship", "") == "air" or (ways.has("air") and not beast)
				g.flies = g.wings
				g.over = not beast and (ways.has("climb") or ways.has("dig"))
				g.under = g.over and not ways.has("climb")
	for i in int(war.sides[1].get("mobs", type_rules().get("mobs", 0))):
		_add_group(1, "mob", null)
	for i in int(type_rules().get("sledges", 0)):
		_add_group(1, "sledges", null)
	_put_up_works(war.sides)
	for i in 2:
		_line_up(i)
		while sides[i].hand.size() < int(rules.hand) and not sides[i].deck.is_empty():
			sides[i].hand.append(sides[i].deck.pop_back())
		if sides[i].auto:
			sides[i].ready = true


## The gangs of one army, and the chief who leads them.
func _add_army(side: int, id: int, gangs: Array, lead: Dictionary) -> void:
	var from := groups.size()
	var firm := float(lead.get("steady", 1.0))
	for card: Dictionary in gangs:
		_add_group(side, card.kind, card.get("card"), float(card.get("left", 1.0)), _firmer(card.get("boon", {}), firm), card.get("rig", {}))
	_add_group(side, "chief", null, 1.0, lead.get("boon", {}))
	if lead.get("name", "") != "":
		groups[-1].name = lead.name
	groups[-1].voice = float(sides[side].voice) * float(lead.get("reach", 1.0))
	for i in range(from, groups.size()):
		groups[i].army = id


## A boon that also makes a gang steadier.
static func _firmer(boon: Dictionary, by: float) -> Dictionary:
	return boon if by == 1.0 else boon.merged({"steady": float(boon.get("steady", 1.0)) * by}, true)


## What a gang is called. A commander has a name.
func name_of(g: Dictionary) -> String:
	return g.get("name", kinds[g.kind].name)


## The rules of a unit times a boon, such as { health: 1.2 }, from a rare item or an age. Whatever a unit doesn't have
## stays out.
static func better(k: Dictionary, boon: Dictionary) -> Dictionary:
	var out := k.duplicate()
	for key: String in boon:
		if k.has(key):
			out[key] = float(k[key]) * float(boon[key])
	return out


func type_rules() -> Dictionary:
	return rules.types[type]


## The cards of a side in the order they are drawn: everything that fits this place and this kind of battle.
func deck_here() -> Array:
	return cards.keys().filter(func(id):
		var c: Dictionary = cards[id]
		return (not c.has("place") or c.place.any(func(p): return p in field.tags)) and (not c.has("types") or type in c.types))


func _shuffled(side: int) -> Array:
	var out: Array = []
	for copy in 2:
		out.append_array(deck_here())
	for i in range(out.size() - 1, 0, -1):
		var j := int(WGHash.unit(_seed, 9501 + side, i) * (i + 1))
		var kept: Variant = out[i]
		out[i] = out[j]
		out[j] = kept
	return out


func _add_group(side: int, kind: String, card: Variant, left := 1.0, boon := {}, rig := {}) -> void:
	var k: Dictionary = kinds[kind] if rig.is_empty() else kinds[kind].merged(rig, true)
	for one: Dictionary in [_age, boon]:
		if not one.is_empty():
			k = better(k, one)
	var count := maxi(roundi(int(k.folk) * left), 1)
	var g := {"id": groups.size(), "side": side, "kind": kind, "k": k, "card": card, "at": Vector2.ZERO, "path": PackedVector2Array(), "folk": [], "mode": "walk", "foe": -1,
		"order": {}, "heard": {}, "beat": false, "nerve": 1.0, "hidden": false, "lurks": type == "ambush" and side == 0, "stones": int(k.get("stones", 0)), "clock": 0.0,
		"think": groups.size() * 0.1, "out": "", "kills": 0, "facing": Vector2.UP, "size": count, "whole": int(k.folk), "run": Vector2.ZERO, "dizzy": 0.0,
		"shot": -99.0, "wings": false, "flies": false, "over": false, "under": false, "netted": 0.0, "breach": -1, "army": -1, "late": 0, "thrown": 0.0, "r": 0.0}
	if rig.has("name"):
		g.name = rig.name
	if k.act == "siege":
		# Half loaded, so nobody is hit before the first word is said.
		g.loaded = 0.5
	for i in count:
		g.folk.append({"at": Vector2.ZERO, "was": Vector2.ZERO, "yaw": 0.0, "gone": 0.0, "health": float(k.health), "wait": WGHash.unit(_seed, 9511, g.id, i), "aim": -1, "stuck": 0.0})
	_measure(g)
	groups.append(g)


## How far a gang reaches around its middle, more or less, in metres. The more people, the more room they take.
func _measure(g: Dictionary) -> void:
	g.r = maxf(6.6 * sqrt(g.folk.size()), 22.0)


## Puts a side where it starts. Slow and sturdy ones stand in front.
func _line_up(side: int) -> void:
	var here := field.starts[side]
	var way := (field.starts[1 - side] - here).normalized()
	var mine := groups.filter(func(g): return g.side == side)
	var place := {"wall": 0, "line": 1, "trample": 1, "rage": 1, "haul": 1, "mob": 2, "sneak": 2, "skirmish": 3, "drum": 3, "ship": 3, "siege": 4, "chief": 5}
	mine.sort_custom(func(a, b): return place[a.k.act] < place[b.k.act])
	# Shoulder to shoulder, as many in a row as an army of this size needs.
	var wide := clampi(ceili(sqrt(mine.size() * 1.4)), 3, 6)
	var room := 62.0
	for g: Dictionary in mine:
		room = maxf(room, minf(g.r * 2.5, 100.0))
	for i in mine.size():
		var g: Dictionary = mine[i]
		var row := i / wide
		var across := ((i % wide) - (mini(wide, mine.size() - row * wide) - 1) * 0.5) * room
		var at := here + way * (30.0 - row * 52.0) + way.orthogonal() * across
		if type == "ambush" and side == 0:
			# Along the road, in the bushes if there are any.
			var along := field.starts[1].lerp(field.starts[0], 0.42 + 0.13 * (i % 5))
			at = along + way.orthogonal() * (105.0 + 60.0 * (i / 5)) * (1.0 if i % 2 else -1.0)
			var bushes := field.woods_near(field.near(at), 110.0)
			at = bushes if bushes != Vector2.INF else at
		elif type == "town" and side == 1:
			at = heart - way * -80.0 + way * (-row * 48.0) + way.orthogonal() * across
			for turn in 12:
				# Behind the wall, if there is one.
				if field.walls.is_empty() or field.behind(at, 16.0):
					break
				at = at.lerp(heart, 0.15)
		_set_down(g, field.near(at), way)


func _set_down(g: Dictionary, at: Vector2, facing: Vector2) -> void:
	g.at = at
	g.facing = facing if facing.length() > 0.1 else Vector2.UP
	g.path = PackedVector2Array()
	for i in g.folk.size():
		var f: Dictionary = g.folk[i]
		f.at = field.near(at + _slot(g, i))
		f.was = f.at
		f.yaw = atan2(-g.facing.x, -g.facing.y)


## Where one of a gang stands, from its middle.
func _slot(g: Dictionary, i: int) -> Vector2:
	var n: int = g.folk.size()
	if n <= 1:
		return Vector2.ZERO
	var side: Vector2 = g.facing.orthogonal()
	if g.k.has("animal"):
		return side * (i - (n - 1) * 0.5) * 34.0
	if g.k.has("gap"):
		# Beasts and wheels need room. The outer ones hang back a little.
		var off: float = i - (n - 1) * 0.5
		return side * off * float(g.k.gap) - g.facing * absf(off) * 7.0
	# How many stand in one rank.
	var wide := 3
	match g.k.act:
		"haul":
			return side * ((i % 2) - 0.5) * 13.0 + g.facing * (0.5 - i / 2) * 15.0
		"siege":
			# On both sides of the engine.
			return side * ((i % 2) - 0.5) * 21.0 + g.facing * (5.0 - (i / 2) * 11.0)
		"wall":
			# Two long ranks, shell to shell.
			wide = maxi(ceili(g.size / 2.0), 1)
			return side * ((i % wide) - (wide - 1) * 0.5) * 9.0 - g.facing * (i / wide) * 10.0
		"skirmish", "sneak":
			wide = maxi(ceili(sqrt(g.size * 1.6)), 4)
			return side * ((i % wide) - (wide - 1) * 0.5) * 14.0 - g.facing * ((i / wide) * 14.0 - (i % 2) * 6.0 - 7.0)
	wide = maxi(ceili(sqrt(g.size * 2.0)), 3)
	return side * ((i % wide) - (wide - 1) * 0.5) * 11.0 - g.facing * (i / wide - 1.0) * 11.0


# --- Looking things up ---------------------------------------------------------------------

func alive(g: Dictionary) -> bool:
	return g.out == ""


func on_field(side: int) -> Array:
	return groups.filter(func(g): return g.side == side and g.out == "")


func chief_of(side: int) -> Dictionary:
	for g in groups:
		if g.side == side and g.kind == "chief" and g.out == "":
			return g
	return {}


## Where one of a gang is between two steps.
func place_of(f: Dictionary) -> Vector2:
	return f.was.lerp(f.at, clampf(_left / STEP, 0.0, 1.0)) if stage == "fight" else f.at


## Places a side can be heard from: { at, reach }.
func voices(side: int) -> Array:
	var talk: Dictionary = sides[side].talk
	var out := []
	for g in groups:
		if g.side == side and g.out == "" and (g.kind == "chief" or (g.k.act == "drum" and talk.shared)):
			out.append({"at": g.at, "reach": g.get("voice", float(talk.reach)) if g.kind == "chief" else 200.0})
	return out


func heard_at(side: int, at: Vector2) -> bool:
	return voices(side).any(func(v): return at.distance_to(v.at) <= v.reach)


## True if a side knows where a gang of the other side is.
func sees(side: int, g: Dictionary) -> bool:
	for o in groups:
		if o.side == side and o.out == "":
			var far: float = o.at.distance_to(g.at)
			if far < (FOUND if g.hidden else float(rules.sight)):
				return true
	return false


## How strong a gang is, from 0 to 1.
func strength(g: Dictionary) -> float:
	var out := 0.0
	for f: Dictionary in g.folk:
		out += maxf(f.health, 0.0)
	return out / (g.size * float(g.k.health))


# --- Orders --------------------------------------------------------------------------------

## Moves a gang before the fight. Returns why not, or "".
func place(side: int, id: int, at: Vector2) -> String:
	var g := groups[id]
	if stage != "muster" or g.side != side or g.kind in ["mob", "sledges"]:
		return "Not now."
	var room := float(rules.muster_room)
	var close: bool = at.distance_to(field.starts[side] if type != "town" or side == 0 else heart) < room
	if type == "ambush" and side == 0:
		close = at.distance_to(field.starts[1]) > 150.0
	if not close:
		return "Outside the deployment area."
	if not field.stands(at):
		return "Units can't stand there."
	_set_down(g, at, (field.starts[1 - side] - at).normalized())
	_note(side, "place", [id, at])
	return ""


func ready(side: int) -> void:
	if stage == "muster" and not sides[side].ready:
		_note(side, "ready", [])
	sides[side].ready = true
	if stage == "muster" and sides.all(func(s): return s.ready):
		stage = "fight"


## Lets the chief of a side give the orders, or takes the command back.
func let_run(side: int, on: bool) -> void:
	if sides[side].auto != on:
		sides[side].auto = on
		_note(side, "auto", [on])


func _note(side: int, what: String, with: Array) -> void:
	# A chief who gives the orders comes to the same ones everywhere.
	if not _by_chief:
		deeds.append([roundi(clock / STEP), side, what, with])


## Does what somebody did, one of the entries of deeds. Returns why it can't be done, or "".
func do_deed(deed: Array) -> String:
	var side: int = deed[1]
	var with: Array = deed[3]
	match deed[2]:
		"place": return place(side, with[0], with[1])
		"ready": ready(side)
		"order": return order(side, with[0], with[1], with[2])
		"play": return play(side, with[0], with[1])
		"auto": let_run(side, with[0])
		"give_up": give_up(side)
	return ""


## Plays a battle from the start as others have played it. more are their deeds.
func follow(more: Array) -> void:
	for deed: Array in more:
		while stage == "fight" and roundi(clock / STEP) < deed[0]:
			_step()
		do_deed(deed)
	while stage == "fight":
		_step()


## Tells a gang what to do. what is one of ORDERS, or "free" to let it do as it likes. target is a place for
## "go" and "steer", and the number of a gang for "hit" and "guard". Returns why not, or "".
func order(side: int, id: int, what: String, target: Variant = null) -> String:
	var why := refusal(side, id, what, target)
	if why != "":
		return why
	_note(side, "order", [id, what, target])
	var g := groups[id]
	var talk: Dictionary = sides[side].talk
	if what == "free":
		g.order = {}
		g.heard = {}
		return ""
	if not sides[side].talk.get("id", "") == "hive" and _roll() < float(g.k.get("deaf", 0.0)) and what != "hit":
		happened.emit(side, "deaf", id)
		return ""
	var told := {"do": what, "to": target, "wait": float(talk.wait) if g.kind != "chief" else 0.0, "keep": float(talk.keep)}
	if what in ["go", "steer"]:
		if g.kind != "chief" and _roll() < float(talk.misheard):
			target += Vector2.from_angle(_roll() * TAU) * (60.0 + 60.0 * _roll())
			happened.emit(side, "misheard", id)
		told.to = field.near(target)
	g.heard = told
	return ""


## Why a gang can't be told something now, or "".
func refusal(side: int, id: int, what: String, target: Variant = null) -> String:
	if stage != "fight":
		return "Not now."
	if id < 0 or id >= groups.size() or groups[id].side != side or groups[id].out != "":
		return "No unit there."
	var g := groups[id]
	if what != "free" and not what in sides[side].talk.orders:
		return {"guard": "Requires Talking Drums.", "back": "Requires Talking Drums."}.get(what, "Requires a Hive Mind.")
	if sides[side].stunned > 0.0:
		return "Your gangs are stunned."
	if g.mode == "flee":
		return "This gang is fleeing."
	if g.mode == "wild":
		return "These beasts are out of control."
	if g.kind in ["sledges", "mob"] and what != "free":
		return "These units can't be given orders."
	if g.kind != "chief" and not heard_at(side, g.at):
		return "Out of earshot of the chief."
	if what in ["hit", "guard"]:
		if not target is int or target < 0 or target >= groups.size() or groups[target].out != "" or target == id:
			return "No unit there."
		if (what == "hit") == (groups[target].side == side):
			return "Invalid target."
		if what == "hit" and _aloft(groups[target]) and not g.k.has("range"):
			return "Only stones and shots reach it up there."
	elif what in ["go", "steer"] and not target is Vector2:
		return "Choose a place."
	return ""


# --- Cards ---------------------------------------------------------------------------------

func play_refusal(side: int, card: String, at: Vector2) -> String:
	if stage != "fight":
		return "Not now."
	if not card in sides[side].hand:
		return "That card is not in your hand."
	if sides[side].rest > 0.0:
		return "The next card is ready in %d seconds." % ceili(sides[side].rest)
	if at.distance_to(field.middle) > field.arena:
		return "Out of range."
	return ""


## Plays a card on a place. Returns why not, or "".
func play(side: int, card: String, at: Vector2) -> String:
	var why := play_refusal(side, card, at)
	if why != "":
		return why
	_note(side, "play", [card, at])
	sides[side].hand.erase(card)
	sides[side].rest = float(rules.card_rest)
	var c: Dictionary = cards[card]
	var lasts := 0.0
	for e: Dictionary in c.effects:
		if e.has("seconds"):
			lasts = maxf(lasts, float(e.seconds))
		else:
			for g in groups:
				if _touches(c, side, at, g):
					_work(e, g, 1.0)
	effects.append({"card": card, "side": side, "at": at, "left": lasts, "long": maxf(lasts, 1.5), "age": 0.0})
	happened.emit(side, "card", -1)
	return ""


func _touches(c: Dictionary, side: int, at: Vector2, g: Dictionary) -> bool:
	if g.out != "" or at.distance_to(g.at) > float(c.radius) + 10.0:
		return false
	return c.on == "all" or (c.on == "own") == (g.side == side)


## What an effect does to one gang, once or for one second.
func _work(e: Dictionary, g: Dictionary, share: float) -> void:
	match e.do:
		"nerve":
			g.nerve = clampf(g.nerve + float(e.by) * share / (1.0 if e.by > 0.0 else clampf(float(g.k.steady), 0.5, 4.0)), 0.0, 1.0)
		"heal":
			for f: Dictionary in g.folk:
				f.health = minf(f.health + float(e.by) * share, float(g.k.health))
		"hurt":
			for i in range(g.folk.size() - 1, -1, -1):
				_hurt(g, i, float(e.by) * share, {})
		"refill":
			g.stones = int(g.k.get("stones", 0))
			if g.mode in ["gasp", "pick_up"]:
				_set_mode(g, "walk")
		"forget":
			g.order = {}
			g.heard = {}
			g.dizzy = maxf(g.dizzy, 0.4)


## The product of all effects of one kind on a gang, such as how fast it is.
func _under(g: Dictionary, what: String) -> float:
	var out := 1.0
	for e in effects:
		var c: Dictionary = cards[e.card]
		if e.left <= 0.0 or not _touches(c, e.side, e.at, g):
			continue
		for one: Dictionary in c.effects:
			if one.do == what and e.age <= float(one.get("seconds", 0.0)):
				out *= float(one.get("by", 0.0))
	return out


# --- Time ----------------------------------------------------------------------------------

func pass_time(seconds: float) -> void:
	if stage != "fight":
		return
	_left += seconds
	var steps := floori(_left / STEP + 0.0001)
	_left = maxf(_left - steps * STEP, 0.0)
	for i in steps:
		if stage == "fight":
			_step()


func _roll() -> float:
	_rolls += 1
	return WGHash.unit(_seed, 9521, _rolls)


func _step() -> void:
	clock += STEP
	field.searches = 0
	for i in 2:
		var s := sides[i]
		s.rest = maxf(s.rest - STEP, 0.0)
		s.stunned = maxf(s.stunned - STEP, 0.0)
		s.next_card -= STEP
		if s.next_card <= 0.0:
			s.next_card = float(rules.card_seconds)
			if s.hand.size() < int(rules.most_cards):
				if s.deck.is_empty():
					s.deck = _shuffled(i)
				s.hand.append(s.deck.pop_back())
		if s.auto:
			s.think -= STEP
			if s.think <= 0.0:
				s.think = 3.0
				_by_chief = true
				_command(i)
				_by_chief = false
	for e in effects.duplicate():
		e.age += STEP
		var c: Dictionary = cards[e.card]
		if e.left > 0.0:
			for one: Dictionary in c.effects:
				if one.has("seconds") and e.age <= float(one.seconds) and one.do in ["hurt", "nerve", "forget"]:
					for g in groups:
						if _touches(c, e.side, e.at, g):
							_work(one, g, STEP)
		e.left -= STEP
		if e.age > e.long:
			effects.erase(e)
	_fly()
	_work_works()
	_come_down()
	if clock < STEP * 1.5 or _together > 0.0:
		_look_ahead()
	for g in groups:
		if g.out == "":
			_live(g)
	_judge()


func _live(g: Dictionary) -> void:
	var k: Dictionary = g.k
	g.clock += STEP
	for f: Dictionary in g.folk:
		f.was = f.at
		f.wait = maxf(f.wait - STEP, 0.0)
	if g.mode == "pick_up" and k.has("pick_up"):
		# One stone at a time, so whoever is chased away keeps what is in the bag.
		var each := float(k.pick_up) / float(k.stones)
		if int(g.clock / each) > int((g.clock - STEP) / each):
			g.stones = mini(g.stones + ceili(STEP / each), int(k.stones))
	_listen(g)
	# Courage comes back slowly, faster beside a chief or a drum.
	var brave := 0.008
	g.beat = false
	for o in groups:
		if o.side == g.side and o.out == "" and o != g and o.kind in ["chief", "drums"] and o.at.distance_to(g.at) < float(o.k.get("lift", 95.0)):
			brave += 0.02
			g.beat = g.beat or o.kind == "drums"
	g.nerve = minf(g.nerve + brave * STEP, 1.0)
	g.hidden = _hides(g)
	g.dizzy = maxf(g.dizzy - STEP, 0.0)
	if g.nerve <= 0.0 and not g.mode in ["flee", "wild"]:
		_set_mode(g, "flee")
		g.order = {}
		g.heard = {}
		happened.emit(g.side, "flee", g.id)
	g.think -= STEP
	if g.think <= 0.0:
		g.think = 0.8
		if g.foe >= 0 and groups[g.foe].out != "":
			g.foe = -1
		g.breach = -1
		if sides[g.side].stunned <= 0.0 and g.dizzy <= 0.0:
			_think(g, k)
			_look_for_works(g, k)
	if sides[g.side].stunned > 0.0 or g.dizzy > 0.0:
		g.path = PackedVector2Array()
	elif k.act == "siege":
		_load(g, k)
	if k.get("roars", false) and g.mode == "charge" or k.get("roars", false) and not g.path.is_empty():
		_roar(g)
	_move(g, k)


func _hides(g: Dictionary) -> bool:
	if _under(g, "hide") == 0.0:
		return true
	if g.mode in ["fight", "flee", "wild"]:
		g.lurks = false
		return false
	if g.lurks or g.mode == "dive":
		return true
	if g.k.get("ship", "") == "dive":
		return clock - g.shot > SEEN
	return g.k.get("hides", false) and field.woods(g.at)


func _set_mode(g: Dictionary, mode: String) -> void:
	if g.mode != mode:
		g.mode = mode
		g.clock = 0.0


func _listen(g: Dictionary) -> void:
	if not g.heard.is_empty():
		g.heard.wait -= STEP
		if g.heard.wait <= 0.0:
			g.order = g.heard
			g.heard = {}
			g.lurks = g.lurks and g.order.do != "hit"
			g.think = 0.0
			if g.mode in ["hide", "fight"]:
				_set_mode(g, "walk")
	elif not g.order.is_empty():
		var o: Dictionary = g.order
		# An order for a place counts from the moment they get there.
		if o.do in ["hit", "guard"] or g.path.is_empty():
			o.keep -= STEP
		if o.keep <= 0.0 or (o.do in ["hit", "guard"] and groups[o.to].out != ""):
			g.order = {}


# --- How gangs think -----------------------------------------------------------------------

## Looks for the best foe. By default the nearest one that can be seen.
func _pick(g: Dictionary, within: float, worth := func(_o, far): return far) -> int:
	var shared: bool = sides[g.side].talk.shared
	var best := -1
	var least := INF
	for o in groups:
		if o.side == g.side or o.out != "":
			continue
		# Large gangs reach further than their middle.
		var far: float = g.at.distance_to(o.at) - maxf((g.r + o.r) * 0.5 - 22.0, 0.0)
		if far > within or (o.mode == "flee" and far > 70.0) or o.mode == "dive" or (_aloft(o) and not g.k.has("range")):
			continue
		if o.hidden and far > FOUND:
			continue
		if _keeps_in(g, o):
			continue
		if far > float(rules.sight) and not (shared and sees(g.side, o)):
			continue
		var value: float = worth.call(o, far)
		if value < least:
			least = value
			best = o.id
	return best


func _go(g: Dictionary, to: Vector2) -> void:
	if g.at.distance_to(to) < 9.0:
		g.path = PackedVector2Array()
		return
	if not g.path.is_empty() and g.path[-1].distance_to(to) < 12.0:
		return
	if _aloft(g) or g.mode == "dive":
		g.path = PackedVector2Array([to])
		return
	if field.searches >= SEARCHES and g.late < 8 and not field._straight(g.at, field.near(to), _way_of(g)):
		# Too many are looking for a way at once. It asks again in a moment.
		g.late += 1
		g.think = 0.0
		return
	g.late = 0
	g.path = field.way(g.at, to, _way_of(g))


func _think(g: Dictionary, k: Dictionary) -> void:
	if g.mode == "flee":
		_go(g, field.starts[g.side])
		if g.nerve > 0.42 and not chief_of(g.side).is_empty() and chief_of(g.side).at.distance_to(g.at) < 110.0:
			_set_mode(g, "walk")
			happened.emit(g.side, "rally", g.id)
		return
	if not g.order.is_empty() and g.mode not in ["wild", "gasp", "charge", "dive"]:
		_obey(g, k)
		return
	match k.act:
		"line": _think_line(g)
		"skirmish": _think_skirmish(g, k)
		"wall": _think_wall(g)
		"sneak": _think_sneak(g, k)
		"rage": _think_rage(g, k)
		"drum", "chief": _think_behind(g, k)
		"mob": _think_mob(g)
		"haul": _go(g, field.starts[0])
		"trample": _think_trample(g, k)
		"ship": _think_ship(g, k)
		"siege": _think_siege(g, k)


func _attack(g: Dictionary, foe: int) -> void:
	g.foe = foe
	var o := groups[foe]
	if _gap(g, o) < 34.0 and not _walled(g, o.at):
		_set_mode(g, "fight")
		g.path = PackedVector2Array()
	else:
		_set_mode(g, "walk")
		_go(g, o.at)


## The space between the closest people of two gangs, roughly.
func _gap(g: Dictionary, o: Dictionary) -> float:
	var least := INF
	for f: Dictionary in g.folk:
		least = minf(least, f.at.distance_to(o.at))
	var most := least
	for f: Dictionary in o.folk:
		most = minf(most, f.at.distance_to(g.at))
	return minf(minf(least, most), g.at.distance_to(o.at) - (g.r + o.r) * 0.5)


func _obey(g: Dictionary, k: Dictionary) -> void:
	var o: Dictionary = g.order
	if k.act == "siege" and (o.do == "hit" or o.do in ["go", "steer", "back"] and g.path.is_empty() and g.at.distance_to(field.near(field.starts[g.side] if o.do == "back" else o.to)) < 14.0):
		# It shoots at whom it is told to, or at anybody from the place it was sent to.
		_set_mode(g, "walk")
		g.foe = o.to if o.do == "hit" else _best_target(g, k)
		var close := _pick(g, 46.0)
		if close >= 0 and _gap(g, groups[close]) < 24.0:
			_attack(g, close)
		elif o.do == "hit":
			_come_in_range(g, k, groups[o.to].at)
		return
	match o.do:
		"go", "steer", "back":
			var to: Vector2 = field.starts[g.side] if o.do == "back" else o.to
			_set_mode(g, "walk")
			_go(g, to)
			g.foe = _pick(g, 44.0 if not k.has("range") else float(k.range))
			# Once there, they take on whoever comes close.
			if g.path.is_empty() and g.foe >= 0 and _gap(g, groups[g.foe]) < 40.0:
				_attack(g, g.foe)
			if not g.path.is_empty() and not k.has("range"):
				g.foe = -1
		"hit":
			if k.has("range") and g.stones > 0:
				g.foe = o.to
				if g.at.distance_to(groups[o.to].at) > float(k.range) * 0.9:
					_set_mode(g, "walk")
					_go(g, groups[o.to].at)
				else:
					g.path = PackedVector2Array()
			elif k.act == "trample":
				_charge(g, k, o.to)
			elif k.has("dive_seconds"):
				_dive(g, o.to)
			else:
				_attack(g, o.to)
		"guard":
			var friend := groups[o.to]
			var foe := _pick(friend, 130.0)
			if foe >= 0 and _gap(friend, groups[foe]) < 60.0 and k.act not in ["drum", "chief", "skirmish"]:
				_attack(g, foe)
			else:
				_set_mode(g, "walk")
				g.foe = _pick(g, float(k.get("range", 40.0)))
				var way: Vector2 = (groups[foe].at - friend.at).normalized() if foe >= 0 else friend.facing
				_go(g, field.near(friend.at + way * (-40.0 if k.act in ["drum", "chief", "skirmish"] else 40.0)))


## Where a gang goes that has nobody to fight.
func _aim_of(g: Dictionary) -> Vector2:
	if g.side == 1 and (type == "town" or clock < 8.0):
		var post := _post(g)
		if post != Vector2.INF:
			return post
	if type == "bogarite" or (type == "town"):
		return heart
	if type == "ambush":
		for o in groups:
			if o.kind == "sledges" and o.out == "":
				return o.at
	if g.side == 1 and clock < 8.0:
		# Holds the line, but not while a friend is being hit.
		for o in groups:
			if o.side == 1 and o != g and o.out == "" and o.mode == "fight":
				return o.at
		return g.at
	if clock <= 25.0:
		return field.middle
	# Everybody follows the noise in the end.
	var them := field.starts[1 - g.side]
	var least := INF
	for o in groups:
		if o.side != g.side and o.out == "" and o.mode != "flee" and o.at.distance_to(g.at) < least:
			least = o.at.distance_to(g.at)
			them = o.at
	return them


func _idle(g: Dictionary) -> void:
	_set_mode(g, "walk")
	if g.lurks:
		g.path = PackedVector2Array()
		return
	_go(g, field.near(_aim_of(g) + Vector2.from_angle(g.id * 2.1) * 26.0))


func _think_line(g: Dictionary) -> void:
	var within := 220.0 if not g.lurks else 95.0
	if type in ["bogarite", "town"] and g.at.distance_to(heart) < 90.0:
		within = 130.0
	var foe := _pick(g, within, func(o, far): return far * (0.75 if o.mode == "fight" else 1.0) * (0.6 if type == "ambush" and o.kind == "sledges" else 1.0))
	if foe >= 0:
		_attack(g, foe)
	else:
		_idle(g)


func _think_skirmish(g: Dictionary, k: Dictionary) -> void:
	var near := _pick(g, float(k.keep) + 20.0, func(o, far): return far if not o.k.has("range") and o.mode != "flee" and not _walled(g, o.at) else INF)
	if near >= 0 and _gap(g, groups[near]) < 30.0:
		_attack(g, near)
		if g.nerve > 0.25 and g.clock < 2.0:
			return
	if near >= 0:
		# Back away, but not into the wall of the field.
		var o := groups[near]
		var away: Vector2 = (g.at - o.at).normalized()
		var best := Vector2.INF
		for turn: float in [0.0, 0.7, -0.7, 1.4, -1.4]:
			var to: Vector2 = g.at + away.rotated(turn) * 75.0
			if field.stands(to) and to.distance_to(field.middle) < field.arena - 30.0 and not _walled(g, to):
				best = to
				break
		if best != Vector2.INF:
			_set_mode(g, "walk")
			g.path = field.way(g.at, best, _way_of(g))
			return
		_attack(g, near)
		return
	if g.stones <= 0 and g.mode != "pick_up":
		_set_mode(g, "pick_up")
		g.path = PackedVector2Array()
		happened.emit(g.side, "stones", g.id)
	if g.mode == "pick_up":
		if g.stones < int(k.stones):
			return
		_set_mode(g, "walk")
	var foe := _pick(g, float(k.range) + 90.0 if not g.lurks else float(k.range), func(o, far): return far * (0.7 if o.mode == "fight" else 1.0) * (1.6 if o.k.has("block") else 1.0))
	if foe < 0:
		_idle(g)
		return
	g.foe = foe
	_set_mode(g, "walk")
	if g.at.distance_to(groups[foe].at) > float(k.range) * 0.9:
		_go(g, groups[foe].at)
	else:
		g.path = PackedVector2Array()


func _think_wall(g: Dictionary) -> void:
	var foe := _pick(g, 60.0)
	if foe >= 0 and _gap(g, groups[foe]) < 42.0:
		_attack(g, foe)
		return
	_set_mode(g, "walk")
	g.foe = -1
	if type in ["bogarite", "town"] and (g.side == 0 or type == "bogarite"):
		_go(g, heart)
		return
	# In front of whoever needs it most.
	var friend := {}
	for o in groups:
		if o.side == g.side and o.out == "" and o != g and o.k.act in ["skirmish", "drum", "haul", "chief", "siege"]:
			if friend.is_empty() or (o.k.act in ["skirmish", "haul", "siege"] and not friend.k.act in ["skirmish", "haul", "siege"]) or (o.k.act == friend.k.act and o.at.distance_to(g.at) < friend.at.distance_to(g.at)):
				friend = o
	var them := _pick(g, 999.0)
	if friend and friend.kind != "chief":
		var way: Vector2 = (groups[them].at - friend.at).normalized() if them >= 0 else (field.starts[1 - g.side] - friend.at).normalized()
		_go(g, field.near(friend.at + way * 38.0))
		if g.path.is_empty() and them >= 0:
			g.facing = way
	elif them >= 0:
		_go(g, groups[them].at)
	else:
		_idle(g)


func _think_sneak(g: Dictionary, k: Dictionary) -> void:
	if g.mode == "fight" and g.clock > float(k.strike_seconds):
		_set_mode(g, "vanish")
		var far: Vector2 = g.at + (g.at - groups[g.foe].at).normalized() * 120.0 if g.foe >= 0 else field.starts[g.side]
		var bushes := field.woods_near(field.near(far), 190.0)
		g.path = field.way(g.at, bushes if bushes != Vector2.INF else field.near(far), _way_of(g))
		g.foe = -1
		return
	if g.mode == "vanish" and not g.path.is_empty() and g.clock < 9.0:
		return
	var worth := func(o, far):
		return far * {"skirmish": 0.45, "drum": 0.4, "chief": 0.7, "haul": 0.5, "wall": 2.0, "rage": 1.6, "trample": 2.5, "siege": 0.4}.get(o.k.act, 1.0) * (0.6 if o.mode in ["fight", "gasp", "pick_up"] else 1.0)
	if g.mode == "fight" and g.foe >= 0:
		_attack(g, g.foe)
		return
	var foe := _pick(g, 330.0, worth)
	if foe < 0:
		_idle(g)
		return
	var o := groups[foe]
	var far: float = g.at.distance_to(o.at)
	if far < 150.0 or o.mode in ["fight", "gasp", "pick_up"] or g.mode == "pounce":
		g.foe = foe
		if _gap(g, o) < 34.0:
			happened.emit(g.side, "pounce", g.id)
			for f: Dictionary in g.folk:
				f.aim = -1
				f.first = true
				f.wait = 0.0
		_attack(g, foe)
		if g.mode == "walk":
			_set_mode(g, "pounce")
		return
	# Around the side, through the woods if there are any.
	var side: Vector2 = (g.at - o.at).normalized().rotated(0.9 if g.id % 2 else -0.9)
	var spot := field.near(o.at + side * 125.0)
	var bushes := field.woods_near(spot, 80.0)
	_set_mode(g, "walk")
	_go(g, bushes if bushes != Vector2.INF else spot)


func _think_rage(g: Dictionary, k: Dictionary) -> void:
	if g.mode == "gasp":
		if g.clock >= float(k.gasp_seconds):
			_set_mode(g, "walk")
			g.run = Vector2.ZERO
		return
	if g.mode == "fight":
		# Counts how long they have been at it.
		g.run.x += 0.8
		if g.run.x > float(k.rage_seconds):
			_set_mode(g, "gasp")
			g.path = PackedVector2Array()
			happened.emit(g.side, "gasp", g.id)
			return
	var foe := _pick(g, 999.0 if not g.lurks else 120.0)
	if foe >= 0:
		_attack(g, foe)
	else:
		_idle(g)


## Drummers and the chief keep behind the others.
func _think_behind(g: Dictionary, k: Dictionary) -> void:
	var foe := _pick(g, 46.0)
	if foe >= 0 and _gap(g, groups[foe]) < 26.0:
		_attack(g, foe)
		return
	_set_mode(g, "walk")
	g.foe = -1
	if g.lurks:
		return
	var best := {}
	var middle := Vector2.ZERO
	var count := 0
	for o in groups:
		if o.side == g.side and o.out == "" and o.mode != "flee" and not o.kind in ["chief", "drums", "sledges"]:
			middle += o.at
			count += 1
			if best.is_empty() or (o.k.act in ["line", "wall", "skirmish"] and strength(o) * o.size > strength(best) * best.size):
				best = o
	if best.is_empty():
		if g.kind == "chief":
			var them := _pick(g, 999.0)
			if them >= 0:
				_attack(g, them)
			else:
				_idle(g)
		else:
			_go(g, field.starts[g.side])
		return
	var at: Vector2 = best.at if g.kind != "chief" else middle / count
	var them := _pick(best, 999.0)
	var back: Vector2 = (at - groups[them].at).normalized() if them >= 0 else -best.facing
	_go(g, field.near(at + back * (52.0 if g.kind != "chief" else 78.0)))


func _think_mob(g: Dictionary) -> void:
	var foe := _pick(g, 190.0)
	if foe >= 0 and groups[foe].at.distance_to(heart) < 150.0:
		_attack(g, foe)
	else:
		_set_mode(g, "walk")
		g.foe = -1
		_go(g, field.near(heart + Vector2.from_angle(g.id * 2.4) * 46.0))


## Siege crews look for a place to shoot from, stay there, and only defend themselves if somebody gets through.
func _think_siege(g: Dictionary, k: Dictionary) -> void:
	var near := _pick(g, 46.0)
	if near >= 0 and _gap(g, groups[near]) < 24.0:
		_attack(g, near)
		return
	_set_mode(g, "walk")
	g.foe = _best_target(g, k)
	if g.foe >= 0:
		g.path = PackedVector2Array()
		return
	if g.lurks:
		return
	var wall := _work_near(g, k)
	if not wall.is_empty():
		g.path = PackedVector2Array()
		return
	var them := _pick(g, 999.0, func(o, far): return far + (0.0 if far > float(k.near) else 400.0))
	if them >= 0 and g.at.distance_to(groups[them].at) < float(k.far) * 0.95:
		# Too close, or friends are in the way.
		g.path = PackedVector2Array()
		return
	_come_in_range(g, k, groups[them].at if them >= 0 else _aim_of(g))


func _come_in_range(g: Dictionary, k: Dictionary, at: Vector2) -> void:
	if g.at.distance_to(at) > float(k.far) * 0.85:
		_go(g, at)
	else:
		g.path = PackedVector2Array()


## The gang that a shot would hurt most: many people close together, and no friends beside them.
func _best_target(g: Dictionary, k: Dictionary) -> int:
	var best := -1
	var most := 0.0
	for o in groups:
		var far: float = g.at.distance_to(o.at)
		if o.side == g.side or o.out != "" or o.mode == "flee" or far < float(k.near) or far > float(k.far) or not (far < float(rules.sight) and not o.hidden or sees(g.side, o)):
			continue
		if _friends_at(g.side, o.at, float(k.splash) + 13.0):
			continue
		var worth: float = o.folk.size() * (1.3 if o.path.is_empty() else 0.8)
		if k.has("pierce"):
			# A bolt is wasted on somebody small.
			worth = 3.0 + float(o.k.health) * (1.4 if o.path.is_empty() else 0.9)
		worth *= 1.25 if o.id == g.foe else 1.0
		if worth > most:
			most = worth
			best = o.id
	return best


func _friends_at(side: int, at: Vector2, r: float) -> bool:
	for o in groups:
		if o.side == side and o.out == "" and o.at.distance_to(at) < r + 5.0 + o.r:
			for f: Dictionary in o.folk:
				if f.at.distance_to(at) < r:
					return true
	return false


## A wall, a gate or a tower of the other side that this engine could break, or {}.
func _work_near(g: Dictionary, k: Dictionary) -> Dictionary:
	return work_near(g.side, g.at, float(k.far))


## Loads the engine while it stands still. The fewer are left to do it, the longer it takes.
func _load(g: Dictionary, k: Dictionary) -> void:
	if not g.path.is_empty() or g.mode == "fight":
		return
	g.loaded = minf(g.loaded + STEP / float(k.load) * lerpf(0.4, 1.0, float(g.folk.size()) / g.size), 1.0)
	var at := Vector2.INF
	if g.foe >= 0 and groups[g.foe].out == "":
		var o := groups[g.foe]
		var far: float = g.at.distance_to(o.at)
		if far >= float(k.near) and far <= float(k.far) * 1.05 and not _friends_at(g.side, o.at, float(k.splash) + 6.0):
			at = o.at
			if not o.path.is_empty() and o.mode != "fight":
				# Where they will be by then, more or less.
				at += (o.path[0] - o.at).limit_length(_pace(o, o.k) * far / float(k.flight) * 0.7)
	else:
		var wall := _work_near(g, k)
		at = wall.get("at", at)
	if at == Vector2.INF:
		return
	g.facing = (at - g.at).normalized()
	if g.loaded < 1.0 or _under(g, "blind") == 0.0:
		return
	g.loaded = 0.0
	g.lurks = false
	var far: float = g.at.distance_to(at)
	at += Vector2.from_angle(_roll() * TAU) * _roll() * (3.0 + far * 0.035)
	shots.append({"from": g.at, "to": at, "at": 0.0, "long": maxf(far / float(k.flight), 0.3), "shot": k.shot, "side": g.side, "by": g.id, "k": k})


func _come_down() -> void:
	for s in shots.duplicate():
		s.at += STEP / s.long
		if s.at >= 1.0:
			shots.erase(s)
			_land(s)
	while not blasts.is_empty() and clock - blasts[0].time > 1.6:
		blasts.pop_front()


## Everybody around it is hurt, less so further out. A bolt goes on through the row instead.
func _land(s: Dictionary) -> void:
	var k: Dictionary = s.k
	var r := float(k.splash)
	var by := groups[s.by]
	blasts.append({"at": s.to, "shot": s.shot, "r": r, "time": clock, "side": s.side})
	var hit := {}
	if k.has("pierce"):
		var way: Vector2 = (s.to - s.from).normalized()
		var row := []
		for g in groups:
			if g.out == "" and g.side != s.side and g.at.distance_to(s.to) < 70.0 + g.r:
				for f: Dictionary in g.folk:
					var off: Vector2 = f.at - s.to
					var along := off.dot(way)
					if along > -34.0 and along < 46.0 and absf(off.dot(way.orthogonal())) < r + (4.0 if g.k.has("gap") or g.k.has("animal") else 0.0):
						row.append([along, g, f])
		row.sort_custom(func(a, b): return a[0] < b[0])
		var much := float(k.hurt)
		for one: Array in row.slice(0, int(k.pierce)):
			hit[one[1].id] = true
			_hurt(one[1], one[1].folk.find(one[2]), much, by)
			much *= 0.8
	else:
		for g in groups:
			if g.out != "" or g.at.distance_to(s.to) > r + 60.0 + g.r:
				continue
			for i in range(g.folk.size() - 1, -1, -1):
				if i >= g.folk.size():
					continue
				var far: float = g.folk[i].at.distance_to(s.to)
				if far < r:
					hit[g.id] = true
					_hurt(g, i, float(k.hurt) * lerpf(1.0, 0.35, far / r) * (0.7 if g.k.act == "wall" else 1.0), by if g.side != s.side else {})
	for id: int in hit:
		var g := groups[id]
		if g.out != "" or g.side == s.side:
			continue
		g.nerve = maxf(g.nerve - float(k.get("shock", 0.06)) / clampf(float(g.k.steady), 0.5, 4.0), 0.0)
		if k.get("dazes", false):
			g.dizzy = maxf(g.dizzy, 1.6)
	_breach(s.to, r, float(k.get("breaks", 0.0)), s.side)


## The noise of a gas drive.
func _roar(g: Dictionary) -> void:
	for o in groups:
		if o.side != g.side and o.out == "" and o.at.distance_to(g.at) < 60.0:
			o.nerve = maxf(o.nerve - 0.02 * STEP / clampf(float(o.k.steady), 0.5, 4.0), 0.0)


func _think_trample(g: Dictionary, k: Dictionary) -> void:
	if g.mode != "wild" and strength(g) < float(k.get("wild_below", 0.0)):
		_set_mode(g, "wild")
		g.order = {}
		happened.emit(g.side, "wild", g.id)
	if g.mode == "wild":
		if g.path.is_empty():
			g.path = PackedVector2Array([field.near(g.at + Vector2.from_angle(_roll() * TAU) * 170.0)])
		return
	if g.mode == "charge" and not g.path.is_empty() and g.clock < 9.0:
		return
	var foe := _pick(g, 999.0 if not g.lurks else 130.0, func(o, far): return far * (0.6 if o.k.act in ["skirmish", "line", "mob", "siege"] else 1.0))
	if foe >= 0:
		_charge(g, k, foe)
	else:
		_idle(g)


## An airship hangs over the foe it bombs, a boat and a submarine keep their distance, and a burrower goes for the
## thickest crowd from below.
func _think_ship(g: Dictionary, k: Dictionary) -> void:
	if k.has("dive_seconds"):
		if g.mode == "dive":
			if g.clock >= float(k.dive_seconds) or g.foe < 0 or g.at.distance_to(groups[g.foe].at) < 12.0:
				_surface(g, k)
			else:
				_go(g, groups[g.foe].at)
			return
		if g.mode == "up" and g.clock < float(k.up_seconds):
			var close := _pick(g, 60.0)
			g.foe = close
			return
		var prey := _pick(g, 999.0 if not g.lurks else 130.0, func(o, far): return far * (0.6 if o.folk.size() > 4 else 1.2))
		if prey >= 0:
			_dive(g, prey)
		else:
			_idle(g)
		return
	if not g.flies:
		var near := _pick(g, 52.0, func(o, far): return far if not o.k.has("range") else INF)
		if near >= 0 and _gap(g, groups[near]) < 30.0:
			_attack(g, near)
			return
	_set_mode(g, "walk")
	var foe := _pick(g, 999.0 if g.flies else float(k.range) + 90.0, func(o, far): return far * (0.7 if o.mode in ["fight", "pick_up"] else 1.0) * (0.8 if o.k.act == "ship" else 1.0))
	if foe < 0:
		_idle(g)
		return
	g.foe = foe
	if g.at.distance_to(groups[foe].at) > float(k.range) * (0.4 if g.flies else 0.9):
		_go(g, groups[foe].at)
	else:
		g.path = PackedVector2Array()


func _dive(g: Dictionary, foe: int) -> void:
	if g.mode == "dive" or (g.mode == "up" and g.clock < float(g.k.up_seconds)):
		return
	g.foe = foe
	_set_mode(g, "dive")
	g.path = PackedVector2Array()
	happened.emit(g.side, "dive", g.id)


## Out of the ground, right under whoever stands there.
func _surface(g: Dictionary, k: Dictionary) -> void:
	_set_mode(g, "up")
	g.path = PackedVector2Array()
	g.at = field.near(g.at)
	for f: Dictionary in g.folk:
		f.at = g.at
	_burst(g.at, float(k.blast), float(k.hurt), g)
	happened.emit(g.side, "surface", g.id)


## Hits everybody of the other side around a place, the closest hardest. Whoever is up in the air or under the ground is safe.
func _burst(at: Vector2, r: float, hurt: float, by: Dictionary) -> void:
	bursts.append({"at": at, "r": r, "time": clock})
	if bursts.size() > 24:
		bursts.pop_front()
	for o in groups:
		if o.side == by.side or o.out != "" or _aloft(o) or o.mode == "dive" or o.at.distance_to(at) > r + 40.0 + o.r:
			continue
		var struck := false
		for i in range(o.folk.size() - 1, -1, -1):
			var far: float = o.folk[i].at.distance_to(at) if o.out == "" else INF
			if far < r and _roll() < 0.85:
				struck = true
				_hurt(o, i, hurt * (1.0 - 0.5 * far / r), by)
		if struck:
			o.nerve = maxf(o.nerve - 0.08 / clampf(float(o.k.steady), 0.5, 4.0), 0.0)


## In a straight line through a gang and out on the other side. The run-up has to be long enough.
func _charge(g: Dictionary, k: Dictionary, foe: int) -> void:
	if g.mode == "charge" and not g.path.is_empty() and g.clock < 9.0:
		return
	g.foe = foe
	var o := groups[foe]
	var far: float = g.at.distance_to(o.at)
	if far > float(k.run) * 1.3:
		_set_mode(g, "walk")
		_go(g, o.at)
		return
	var way: Vector2 = (o.at - g.at).normalized() if far > 1.0 else g.facing
	_set_mode(g, "charge")
	g.clock = 0.0
	g.path = PackedVector2Array()
	for part: float in [0.0, 45.0, 95.0]:
		var to: Vector2 = o.at + way * part
		if field.stands(to):
			g.path.append(to)
	if g.path.is_empty():
		_attack(g, foe)


# --- Moving and hitting --------------------------------------------------------------------

## How fast those who storm a town walk until they meet somebody: as fast as the slowest gang, so they arrive together.
## 0 once they have met.
func _look_ahead() -> void:
	_together = 0.0
	if type != "town" or not fallen.is_empty():
		return
	var slowest := INF
	for g in groups:
		if g.side == 0 and g.out == "":
			if g.mode != "walk" or _pick(g, 170.0) >= 0:
				return
			if g.k.act != "siege":
				slowest = minf(slowest, float(g.k.pace))
	_together = slowest if slowest < INF else 0.0


func _pace(g: Dictionary, k: Dictionary) -> float:
	var out := (float(k.pace) if _together == 0.0 or g.side == 1 else minf(float(k.pace), _together)) * _under(g, "slow") * _under(g, "haste")
	if field.ford(g.at) and not g.flies and not k.get("wades", false):
		out *= 0.6
	if not works.is_empty():
		if not g.flies and _in_trench(g.at, 1 - g.side):
			out *= float(defense.trench.slow)
		if g.over and field.shut(g.at) >= 0:
			out *= 0.4
	match g.mode:
		"gasp": out *= 0.4
		"flee": out *= 1.2
		"charge", "wild": out *= 1.45
		"pounce": out *= 1.2
		"dive": out *= 1.6
		"up": out = 0.0
	return out * (1.12 if g.beat else 1.0)


func _move(g: Dictionary, k: Dictionary) -> void:
	var pace := _pace(g, k)
	var fights: bool = g.mode in ["fight", "up"] and g.foe >= 0
	# The middle of a gang walks ahead, and its people keep to their places around it.
	if not fights and not g.path.is_empty() and g.breach < 0:
		var lag := 0.0
		for f: Dictionary in g.folk:
			lag = maxf(lag, f.at.distance_to(g.at))
		var reach := pace * STEP * (1.0 if lag < 26.0 + g.r * 1.3 else 0.35)
		while reach > 0.0 and not g.path.is_empty():
			var way: Vector2 = g.path[0] - g.at
			var far := way.length()
			if far > 0.01:
				g.facing = g.facing.lerp(way / far, 0.25).normalized() if g.facing.dot(way) > 0.0 else way / far
			var stop := _barred(g, g.at, g.at + way * minf(reach / maxf(far, 0.01), 1.0))
			if stop >= 0:
				# Nobody gets through here until it is down.
				if works[stop].side != g.side:
					g.breach = stop
				else:
					g.path = PackedVector2Array()
				break
			if far <= reach:
				g.at = g.path[0]
				g.path.remove_at(0)
				reach -= far
			else:
				g.at += way / far * reach
				reach = 0.0
	var foe: Dictionary = groups[g.foe] if g.foe >= 0 else {}
	var rate: float = pace * STEP * 1.25
	var middle := Vector2.ZERO
	var slack: float = 0.5 if g.mode == "gasp" else 1.0
	# How many already go for each of them, so nobody queues up while others stand free.
	var taken := PackedInt32Array()
	var tick := int(clock / STEP + 0.5)
	if fights and foe.out == "":
		taken.resize(foe.folk.size())
		for f: Dictionary in g.folk:
			if f.aim >= 0 and f.aim < taken.size():
				taken[f.aim] += 1
	for i in range(g.folk.size() - 1, -1, -1):
		var f: Dictionary = g.folk[i]
		if fights and foe.out == "":
			if f.aim < 0 or f.aim >= foe.folk.size() or f.wait <= 0.0 and (i + tick) % 3 == 0:
				f.aim = _free_of(foe, f.at, taken)
			var at: Vector2 = foe.folk[f.aim].at
			var far: float = f.at.distance_to(at)
			var arm := float(rules.arm) + (8.0 if k.has("animal") or foe.k.has("animal") else 0.0) + (14.0 if k.has("ship") or foe.k.has("ship") else 0.0) + (4.0 if k.has("gap") or foe.k.has("gap") else 0.0)
			if far > arm * 0.8:
				_walk(g, f, at, minf(rate, far - arm * 0.6))
			else:
				f.yaw = _yaw(at - f.at, f.yaw)
			if far <= arm and f.wait <= 0.0 and not _walled(g, at, f.at):
				f.wait = float(k.every) / slack
				_strike(g, k, f, foe, f.aim)
		elif g.breach >= 0 and g.mode != "flee":
			_batter(g, k, f, i, rate)
			if foe and foe.out == "" and k.has("range"):
				_throw(g, k, f, foe)
		else:
			_walk(g, f, g.at + _slot(g, i), rate)
			if foe and foe.out == "" and k.has("range"):
				_throw(g, k, f, foe)
			elif g.mode in ["charge", "wild"]:
				_trample(g, k, f)
		if i < g.folk.size():
			middle += f.at
	if fights and g.mode != "up" and not g.folk.is_empty():
		g.at = field.near(middle / g.folk.size())
		if foe:
			g.facing = (foe.at - g.at).normalized() if foe.at.distance_to(g.at) > 1.0 else g.facing
	if g.mode == "flee" and g.at.distance_to(field.starts[g.side]) < 30.0:
		_leave(g, "ran")
	elif g.kind == "sledges" and g.at.distance_to(field.starts[0]) < 45.0:
		_leave(g, "across")


func _closest_of(foe: Dictionary, at: Vector2) -> int:
	var best := 0
	var least := INF
	for j in foe.folk.size():
		var far: float = at.distance_squared_to(foe.folk[j].at)
		if far < least:
			least = far
			best = j
	return best


## Like _closest_of(), but those that others already go for count as further away.
func _free_of(foe: Dictionary, at: Vector2, taken: PackedInt32Array) -> int:
	var best := 0
	var least := INF
	for j: int in foe.folk.size():
		var far: float = at.distance_to(foe.folk[j].at) + (taken[j] * 7.0 if j < taken.size() else 0.0)
		if far < least:
			least = far
			best = j
	return best


static func _yaw(way: Vector2, before: float) -> float:
	return atan2(-way.x, -way.y) if way.length_squared() > 0.01 else before


func _walk(g: Dictionary, f: Dictionary, to: Vector2, reach: float) -> void:
	var way: Vector2 = to - f.at
	var far := way.length()
	if far < 1.5 or reach <= 0.0:
		f.yaw = lerp_angle(f.yaw, _yaw(g.facing, f.yaw), 0.2)
		return
	way /= far
	reach = minf(reach, far)
	if _aloft(g) or g.mode == "dive":
		f.yaw = lerp_angle(f.yaw, _yaw(way, f.yaw), 0.25)
		f.gone += reach
		f.at += way * reach
		return
	# Slides along whatever is in the way.
	for turn: float in [0.0, 0.8, -0.8, 1.5, -1.5]:
		var next: Vector2 = f.at + way.rotated(turn) * reach
		if field.stands(next) and _barred(g, f.at, next) < 0:
			f.yaw = lerp_angle(f.yaw, _yaw(next - f.at, f.yaw), 0.6)
			f.gone += f.at.distance_to(next)
			f.at = next
			f.stuck = maxf(f.stuck - STEP, 0.0) if turn == 0.0 else f.stuck + STEP
			break
	if f.stuck > 3.0:
		# Lost behind a rock. It climbs over.
		f.at = field.near(f.at.move_toward(g.at, 20.0))
		f.stuck = 0.0


func _strike(g: Dictionary, k: Dictionary, f: Dictionary, foe: Dictionary, i: int) -> void:
	var luck := float(k.hit)
	var high := field.height(f.at) - field.height(foe.folk[i].at)
	luck += clampf(high * 0.04, -0.12, 0.15)
	if g.mode == "gasp":
		luck *= 0.5
	if g.beat:
		luck *= 1.0 + float(kinds.drums.get("beat", 0.0))
	var first: bool = f.get("first", false)
	var fk: Dictionary = foe.k
	var other: Dictionary = foe.folk[i]
	var front := Vector2(-sin(other.yaw), -cos(other.yaw)).dot((f.at - other.at).normalized()) > 0.2
	if front and not first:
		luck *= 1.0 - float(fk.get("parry", 0.0))
	var hurt := float(k.hurt)
	if k.act == "rage":
		# The fewer they are, the angrier.
		hurt *= 1.0 + 0.6 * (1.0 - float(g.folk.size()) / g.size)
	if first:
		f.first = false
		luck = 0.95
		hurt *= float(k.get("first", 1.0))
	if _roll() < luck:
		_hurt(foe, i, hurt, g)
	# Nobody lets himself be hit for free.
	if foe.out == "" and foe.mode in ["walk", "pick_up", "hide"] and not fk.act in ["sneak", "trample", "haul", "ship"] and foe.order.get("do", "") != "steer" and not (fk.has("keep") and foe.clock > 2.0):
		foe.foe = g.id
		_set_mode(foe, "fight")


func _throw(g: Dictionary, k: Dictionary, f: Dictionary, foe: Dictionary) -> void:
	if f.wait > 0.0 or g.stones <= 0 or g.mode != "walk" or foe.folk.is_empty():
		return
	var high := field.height(g.at) - field.height(foe.at)
	if f.at.distance_to(foe.at) > float(k.range) * (1.0 + clampf(high * 0.015, -0.2, 0.3)) or foe.hidden or _under(g, "blind") == 0.0:
		return
	f.wait = float(k.throw_every) * (0.85 + 0.3 * _roll())
	g.lurks = false
	var i := int(_roll() * foe.folk.size())
	var to: Vector2 = foe.folk[i].at
	f.yaw = _yaw(to - f.at, f.yaw)
	# Over the shoulder and on the run it works about half as well.
	var luck := float(k.throw) * (0.55 if field.woods(foe.at) else 1.0) * (1.0 if g.path.is_empty() else 0.55) + clampf(high * 0.02, -0.1, 0.15)
	var fk: Dictionary = foe.k
	var other: Dictionary = foe.folk[i]
	if fk.has("animal") or fk.has("ship"):
		# Hard to miss.
		luck = maxf(luck * 1.6, 0.5)
	if not works.is_empty() and (_in_trench(foe.at, foe.side) or (_owner() == foe.side and field.parted(f.at, foe.at))):
		# Only their heads stick out.
		luck *= float(defense.cover)
	if Vector2(-sin(other.yaw), -cos(other.yaw)).dot((f.at - to).normalized()) > 0.0:
		luck *= 1.0 - float(fk.get("block", 0.0))
	var hits := _roll() < luck
	if not hits:
		to += Vector2.from_angle(_roll() * TAU) * 14.0
	stones.append({"from": f.at, "to": to, "at": 0.0, "long": maxf(f.at.distance_to(to) / STONE_SPEED, 0.2), "foe": foe.id if hits else -1, "folk": other, "hurt": float(k.hurt), "by": g.id, "blast": float(k.get("blast", 0.0))})
	if k.has("ship"):
		g.shot = clock
	# One bag for the whole gang.
	g.thrown += minf(2.75 / float(g.whole), 1.0)
	if g.thrown >= 1.0:
		g.thrown -= 1.0
		g.stones -= 1


func _fly() -> void:
	for s in stones.duplicate():
		s.at += STEP / s.long
		if s.at < 1.0:
			continue
		stones.erase(s)
		if s.get("blast", 0.0) > 0.0:
			_burst(s.to, float(s.blast), s.hurt, groups[s.by])
			if not (s.foe >= 0 and _aloft(groups[s.foe])):
				continue
		if s.foe >= 0 and groups[s.foe].out == "":
			var i: int = groups[s.foe].folk.find(s.folk)
			if i >= 0:
				_hurt(groups[s.foe], i, s.hurt, groups[s.by] if s.by >= 0 else {})
				for more in int(s.get("through", 1)) - 1:
					# A bolt goes on through whoever stands behind.
					var o: Dictionary = groups[s.foe]
					if o.out == "":
						var j := _closest_of(o, s.to)
						if o.folk[j].at.distance_to(s.to) < 20.0:
							_hurt(o, j, s.hurt, {})


## Beasts at a run hit whatever stands in the way. Wild ones don't care whose it is.
func _trample(g: Dictionary, k: Dictionary, f: Dictionary) -> void:
	for o in groups:
		if o == g or o.out != "" or (o.side == g.side and g.mode != "wild") or _aloft(o) or o.mode == "dive" or o.at.distance_to(f.at) > 45.0 + o.r:
			continue
		for i in range(o.folk.size() - 1, -1, -1):
			if o.out == "" and f.at.distance_to(o.folk[i].at) < 17.0 and _roll() < float(k.trample) * STEP * 2.6:
				_hurt(o, i, float(k.hurt) * (0.6 if o.k.act == "wall" else 1.4), g)
				o.nerve = maxf(o.nerve - 0.18 / maxi(o.size, 9) / clampf(float(o.k.steady), 0.5, 4.0), 0.0)


func _hurt(g: Dictionary, i: int, much: float, by: Dictionary) -> void:
	if g.out != "" or i >= g.folk.size() or g.mode == "dive":
		return
	var f: Dictionary = g.folk[i]
	f.health -= much
	g.lurks = false
	if f.health > 0.0:
		return
	g.folk.remove_at(i)
	_measure(g)
	fallen.append({"at": f.at, "yaw": f.yaw, "kind": g.kind, "gang": g.id, "side": g.side, "time": clock})
	if by:
		by.kills += 1
		by.nerve = minf(by.nerve + 0.27 / maxi(by.size, 9), 1.0)
	var steady := float(g.k.steady)
	g.nerve = maxf(g.nerve - 1.15 / g.size / steady, 0.0)
	for o in groups:
		if o.side == g.side and o != g and o.out == "" and o.at.distance_to(g.at) < 65.0 + o.r:
			o.nerve = maxf(o.nerve - 0.18 / maxi(g.size, 9) / float(o.k.steady), 0.0)
	if g.folk.is_empty():
		_leave(g, "dead")


func _leave(g: Dictionary, how: String) -> void:
	g.out = how
	happened.emit(g.side, "gone", g.id)
	if g.kind == "chief":
		happened.emit(g.side, "chief", g.id)
		var shock := float(sides[g.side].talk.get("shock", 0.0))
		sides[g.side].stunned = shock
		for o in on_field(g.side):
			o.nerve = maxf(o.nerve - (0.5 if shock > 0.0 else 0.25) / clampf(float(o.k.steady), 0.5, 4.0), 0.0)


# --- Walls, towers and traps ---------------------------------------------------------------

func _put_up_works(from: Array) -> void:
	if defense.is_empty():
		return
	for w in field.walls:
		var health := float(field.ring.health) * (float(defense.gate_share) if w.kind == "gate" else 1.0)
		works.append({"id": -1, "kind": w.kind, "side": 1, "at": w.at, "turn": 0.0, "whole": health, "left": maxf(health * float(field.ring.left), 0.1), "wait": 0.0, "crew": 0, "hit": -99.0})
		field.weigh(works.size() - 1, works[-1].left * 0.75)
	for w in field.works:
		for i in 2:
			if from[i].player == w.player:
				var health := float(defense[w.kind].get("health", 1.0))
				works.append({"id": w.id, "kind": w.kind, "side": i, "at": w.at, "turn": w.turn, "whole": health, "left": health, "wait": 1.0 + 0.7 * (works.size() % 4), "crew": w.crew, "hit": -99.0})


## Whose wall it is, or -1.
func _owner() -> int:
	return 1 if not field.walls.is_empty() else -1


## An airship high above everything, until a net brings it down. Goblins with wings stay low enough to be hit.
func _aloft(g: Dictionary) -> bool:
	return g.flies and g.k.get("ship", "") == "air"


## Which ways a gang can take, see WGBattleField.way().
func _way_of(g: Dictionary) -> String:
	if field.walls.is_empty() or g.flies or g.over:
		return ""
	return "in" if g.side == _owner() else "out"


## The number of the standing work that keeps a gang from a step, or -1. Whoever is on the wall already may step off it.
func _barred(g: Dictionary, from: Vector2, to: Vector2) -> int:
	if field.walls.is_empty() or g.flies or g.over:
		return -1
	var on := field.shut(to)
	if on < 0 or on == field.shut(from) or (g.side == works[on].side and works[on].kind == "gate"):
		return -1
	return on


## Whether a wall keeps a gang, or one of its people at from, from getting at a place.
func _walled(g: Dictionary, to: Vector2, from := Vector2.INF) -> bool:
	return not field.walls.is_empty() and not g.flies and not g.over and field.parted(from if from != Vector2.INF else g.at, to)


## Those behind a wall don't run out to foes in front of it, unless they are told to.
func _keeps_in(g: Dictionary, o: Dictionary) -> bool:
	return type == "town" and g.side == _owner() and not g.k.has("range") and field.behind(g.at) and not field.behind(o.at) and field.parted(g.at, o.at)


## Where a gang that defends waits for them: behind the stretch of wall that is being hit, or in a trench. INF if there is
## nothing like that.
func _post(g: Dictionary) -> Vector2:
	var best := Vector2.INF
	var least := INF
	for w in works:
		if w.side != g.side or w.left <= 0.0:
			continue
		if w.kind in ["wall", "gate"] and clock - w.hit < 6.0:
			var far: float = w.at.distance_to(g.at)
			if far < least:
				least = far
				best = w.at.move_toward(heart, 34.0 if not g.k.has("range") else 62.0)
	if best != Vector2.INF:
		return best
	if not field.walls.is_empty() or not g.k.act in ["skirmish", "line"]:
		return best
	for w in works:
		if w.side == g.side and w.kind == "trench":
			var far: float = w.at.distance_to(field.starts[1 - g.side]) + (w.at.distance_to(g.at) if w.at.distance_to(g.at) > 260.0 else 0.0)
			if far < least:
				least = far
				best = w.at
	return best


## The closest standing wall, gate, tower or cage of the other side, or {}.
func work_near(side: int, at: Vector2, meters: float) -> Dictionary:
	var best := {}
	var least := meters
	for i in works.size():
		var w := works[i]
		if w.side == side or w.left <= 0.0 or not w.kind in ["wall", "gate", "turret", "net_cage"]:
			continue
		var far: float = at.distance_to(field.edge(i, at) if i < field.walls.size() else w.at)
		if far < least:
			least = far
			best = w
	return best


## Whoever has nobody to fight tears down the tower or cage beside them.
func _look_for_works(g: Dictionary, k: Dictionary) -> void:
	if works.is_empty() or g.mode != "walk" or g.lurks or k.has("range") or k.act in ["drum", "chief", "haul", "mob"] or g.order.get("do", "") in ["back", "guard", "steer"]:
		return
	if g.foe >= 0 and groups[g.foe].out == "" and groups[g.foe].at.distance_to(g.at) < 70.0:
		return
	var w := work_near(g.side, g.at, 62.0)
	if w and w.kind in ["turret", "net_cage"] and not _walled(g, w.at):
		g.breach = works.find(w)


## One of a gang goes to the wall or tower in front of it and hits it.
func _batter(g: Dictionary, k: Dictionary, f: Dictionary, i: int, rate: float) -> void:
	var w := works[g.breach]
	if w.left <= 0.0:
		g.breach = -1
		return
	var wall: bool = g.breach < field.walls.size()
	var to: Vector2 = field.edge(g.breach, g.at + _slot(g, i)) if wall else w.at
	var far: float = f.at.distance_to(to)
	var arm := float(rules.arm) + (12.0 if k.has("animal") else 0.0) + (10.0 if wall else 14.0)
	if far > arm * 0.8:
		_walk(g, f, to, minf(rate, far - arm * 0.6))
	f.yaw = lerp_angle(f.yaw, _yaw(to - f.at, f.yaw), 0.5)
	if far <= arm and f.wait <= 0.0:
		f.wait = float(k.every)
		strike_work(g.breach, float(k.hurt) * float(k.get("breaks", defense.breaks)))


## Damages a work. Once it is down, the way is free.
func strike_work(i: int, much: float) -> void:
	var w := works[i]
	if w.left <= 0.0:
		return
	var before := ceili(w.left / w.whole * 5.0)
	w.left -= much
	w.hit = clock
	if w.left > 0.0:
		if i < field.walls.size() and ceili(w.left / w.whole * 5.0) != before:
			field.weigh(i, w.left * 0.75)
		return
	w.left = 0.0
	for g in groups:
		if g.breach == i:
			g.breach = -1
	if i < field.walls.size():
		field.open(i)
		for g in groups:
			# Everybody looks again for the best way.
			if g.out == "" and g.mode != "charge":
				g.path = PackedVector2Array()
				g.think = minf(g.think, 0.2 + STEP * (g.id % 5))
		happened.emit(w.side, "breach", i)
	else:
		happened.emit(w.side, "down", i)


## Something heavy lands here. side is who threw it.
func _breach(at: Vector2, radius: float, much: float, side: int) -> void:
	for i in works.size():
		var w := works[i]
		if w.side != side and w.left > 0.0 and w.kind in ["wall", "gate", "turret", "net_cage"]:
			if at.distance_to(field.edge(i, at) if i < field.walls.size() else w.at) < radius + (4.0 if i < field.walls.size() else 10.0):
				strike_work(i, much)


## Whether a place is in a trench of a side.
func _in_trench(at: Vector2, side: int) -> bool:
	for w in works:
		if w.kind == "trench" and w.side == side:
			var off: Vector2 = (at - w.at).rotated(-w.turn)
			if absf(off.x) < float(defense.trench.long) * 0.5 + 6.0 and absf(off.y) < float(defense.trench.wide) * 0.5 + 4.0:
				return true
	return false


## Towers shoot, nets fly and mines wait.
func _work_works() -> void:
	if works.is_empty():
		return
	flashes = flashes.filter(func(x): return clock - x.time < 1.6)
	for g in groups:
		if g.netted > 0.0:
			g.netted -= STEP
			g.flies = g.wings and g.netted <= 0.0
	for i in range(field.walls.size(), works.size()):
		var w := works[i]
		if w.left <= 0.0:
			continue
		w.wait = maxf(w.wait - STEP, 0.0)
		if w.wait > 0.0:
			continue
		match w.kind:
			"turret":
				if w.crew > 0:
					_shoot(i, w)
			"net_cage":
				for g in groups:
					if g.side != w.side and g.out == "" and g.flies and g.at.distance_to(w.at) < float(defense.net_cage.range):
						g.flies = false
						g.netted = float(defense.net_cage.stays_down)
						g.dizzy = maxf(g.dizzy, float(defense.net_cage.down))
						g.nerve = maxf(g.nerve - 0.15, 0.0)
						w.wait = float(defense.net_cage.fire_every)
						flashes.append({"what": "net", "from": w.at, "at": g.at, "time": clock})
						happened.emit(g.side, "netted", g.id)
						break
			"mine":
				for g in groups:
					if g.side != w.side and g.out == "" and not g.flies and g.at.distance_to(w.at) < 45.0 + g.r * 1.5 and g.folk.any(func(f): return f.at.distance_to(w.at) < float(defense.mine.range)):
						_blow_up(i, w)
						break


func _shoot(i: int, w: Dictionary) -> void:
	var t: Dictionary = defense.turret
	var foe := {}
	var least := INF
	for g in groups:
		var far: float = g.at.distance_to(w.at)
		if g.side == w.side or g.out != "" or g.hidden or g.mode == "flee" or far > float(t.range):
			continue
		# Big and flying targets first.
		far *= 0.5 if g.flies or g.k.has("animal") else 1.0
		if far < least:
			least = far
			foe = g
	if foe.is_empty():
		return
	w.wait = float(t.fire_every) / (1.0 if w.crew > 1 else 0.65)
	var one: int = int(_roll() * foe.folk.size())
	var to: Vector2 = foe.folk[one].at
	var hits := _roll() < float(t.luck) * (0.6 if field.woods(foe.at) else 1.0)
	if not hits:
		to += Vector2.from_angle(_roll() * TAU) * 15.0
	stones.append({"from": w.at, "to": to, "at": 0.0, "long": maxf(w.at.distance_to(to) / (STONE_SPEED * 1.5), 0.2), "foe": foe.id if hits else -1, "folk": foe.folk[one], "hurt": float(t.damage), "by": -1, "bolt": true, "through": int(t.through), "work": i})


func _blow_up(i: int, w: Dictionary) -> void:
	w.left = 0.0
	flashes.append({"what": "blast", "from": w.at, "at": w.at, "time": clock})
	for g in groups:
		if g.side == w.side or g.out != "" or g.flies:
			continue
		var struck := false
		for j in range(g.folk.size() - 1, -1, -1):
			if g.out == "" and g.folk[j].at.distance_to(w.at) < float(defense.mine.blast):
				struck = true
				_hurt(g, j, float(defense.mine.damage), {})
		if struck and g.out == "":
			g.nerve = maxf(g.nerve - 0.2 / clampf(float(g.k.steady), 0.5, 4.0), 0.0)
	happened.emit(w.side, "blast", i)


## What is left of everything, for WGDefense.after(): { id, player, left (0 to 1) }. The wall counts as one, by
## how much of all its stretches still stands.
func _works_left() -> Array:
	var out := []
	var walls := field.walls.size() if field else 0
	if walls > 0 and not works.is_empty():
		var sum := 0.0
		for i in walls:
			sum += works[i].left / works[i].whole
		out.append({"id": -1, "player": sides[1].player, "left": sum / walls})
	for i in range(walls, works.size()):
		out.append({"id": works[i].id, "player": sides[works[i].side].player, "left": works[i].left / works[i].whole})
	return out


# --- Who wins ------------------------------------------------------------------------------

## Healthy people around the heart of the battle, by side.
func at_heart() -> Array[int]:
	var out: Array[int] = [0, 0]
	var r := float(type_rules().get("heart", 0.0))
	for g in groups:
		if g.out == "" and not g.mode in ["flee", "wild", "dive"] and not _aloft(g):
			for f: Dictionary in g.folk:
				if f.at.distance_to(heart) < r:
					out[g.side] += 1
	return out


## Gangs of a side that can still win something.
func _fighting(side: int) -> bool:
	return groups.any(func(g): return g.side == side and g.out == "" and g.kind != "sledges" and g.mode != "wild" and (g.kind != "chief" or strength(g) > 0.35))


func _judge() -> void:
	var t := type_rules()
	var up := clock >= float(t.seconds)
	var standing := [_fighting(0), _fighting(1)]
	match type:
		"town", "bogarite":
			var here := at_heart()
			for i in 2:
				if type == "town" and i == 1:
					continue
				if here[i] > 0 and here[1 - i] * 3 < here[i]:
					sides[i].points += STEP
				elif type == "town":
					sides[i].points = maxf(sides[i].points - STEP * 0.5, 0.0)
				if sides[i].points >= float(t.hold):
					_end(i)
					return
			if up:
				_end(1 if type == "town" else (-1 if absf(sides[0].points - sides[1].points) < 3.0 else int(sides[1].points > sides[0].points)))
				return
		"ambush":
			var sledges := groups.filter(func(g): return g.kind == "sledges")
			var across := sledges.filter(func(g): return g.out == "across").size()
			var lost := sledges.filter(func(g): return g.out in ["dead", "ran"]).size()
			if across + lost == sledges.size() or not standing[0]:
				_end(1 if not standing[0] or across * 2 > sledges.size() else (-1 if across * 2 == sledges.size() else 0))
				return
			if up:
				_end(-1)
				return
	if type != "ambush":
		if not standing[0] or not standing[1]:
			_end(-1 if standing[0] == standing[1] else int(standing[1]))
		elif up:
			_end(-1)


## Fights the rest without anybody watching.
func play_out() -> void:
	for i in 2:
		let_run(i, true)
		ready(i)
	while stage == "fight":
		pass_time(STEP)


## A side has had enough.
func give_up(side: int) -> void:
	if stage != "over":
		_note(side, "give_up", [])
		_end(1 - side)


func _end(who: int) -> void:
	stage = "over"
	winner = who
	happened.emit(who, "over", -1)


## What became of every card, for the map: { winner, seconds, fates: [{ side, card, kind, out, left (0 to 1), kills }], best }.
## chiefs is how many foes the chiefs of each side beat, and leads the same by army. best is the card that did better than all others by far, or null.
func result() -> Dictionary:
	var fates := []
	var best := {}
	var chiefs := [0, 0]
	var leads := [{}, {}]
	for g in groups:
		if g.kind == "chief":
			chiefs[g.side] += g.kills
			leads[g.side][g.army] = g.kills
		if g.card == null:
			continue
		var one := {"side": g.side, "card": g.card, "kind": g.kind, "out": g.out, "left": strength(g) * g.size / g.whole if g.out != "dead" else 0.0, "kills": g.kills}
		fates.append(one)
		if g.kills >= int(rules.get("hero", 35)) and g.out != "dead" and (best.is_empty() or g.kills > best.kills):
			best = one
	return {"winner": winner, "type": type, "seconds": clock, "fates": fates, "best": best, "chiefs": chiefs, "leads": leads, "works": _works_left()}


# --- Nations that run themselves -----------------------------------------------------------

## One round of decisions: a card if one is worth it, then an order or two.
func _command(side: int) -> void:
	var s := sides[side]
	if s.rest <= 0.0:
		for card: String in s.hand:
			var at := _card_spot(side, cards[card])
			if at != Vector2.INF:
				play(side, card, at)
				break
	if s.stunned > 0.0:
		return
	for g in on_field(side):
		if not g.order.is_empty() or not g.heard.is_empty() or g.kind in ["chief", "drums", "mob", "sledges"]:
			continue
		var act: String = g.k.act
		# Help for slingers and drummers who are being hit.
		if act in ["line", "wall"]:
			for o in on_field(side):
				if o.k.act in ["skirmish", "drum", "chief", "siege"] and o.mode == "fight" and o.foe >= 0 and groups[o.foe].out == "" and groups[o.foe].side != side and o.at.distance_to(g.at) < 170.0:
					order(side, g.id, "hit", o.foe)
					break
		if type in ["bogarite", "town"] and g.order.is_empty() and g.heard.is_empty() and act in ["line", "wall"] and g.at.distance_to(heart) > 130.0 and g.mode != "fight":
			if type == "bogarite" or side == 0:
				order(side, g.id, "go", heart)


## The best place for a card, or INF to keep it.
func _card_spot(side: int, c: Dictionary) -> Vector2:
	var best := Vector2.INF
	var most := 0.0
	for g in groups:
		if g.out != "" or (g.side != side and not sees(side, g)):
			continue
		var worth := 0.0
		for o in groups:
			if o.out != "" or o.at.distance_to(g.at) > float(c.radius):
				continue
			var mine: bool = o.side == side
			var busy: bool = o.mode == "fight"
			match c.on:
				"own":
					if mine and c.effects[0].do == "hide":
						worth += 0.6 if groups.any(func(e): return e.side != side and e.out == "" and e.k.has("range") and e.foe == o.id) else 0.0
					elif mine:
						worth += (1.0 - minf(o.nerve, strength(o))) * (1.2 if busy else 0.5) if c.effects[0].do == "nerve" else (0.6 if busy or o.mode in ["gasp", "pick_up"] else 0.0)
				"foe":
					worth += (0.6 if busy else 0.35) if not mine else 0.0
				"all":
					worth += (0.55 if not mine else -0.9) if c.effects[0].do != "hide" else (0.0 if not mine else (0.6 if groups.any(func(e): return e.side != side and e.out == "" and e.k.has("range") and e.foe == o.id) else 0.0))
		if worth > most:
			most = worth
			best = g.at
	return best if most >= 0.55 else Vector2.INF


# --- Saving --------------------------------------------------------------------------------

## A picture of the whole battle as one number, to check that two computers agree.
func digest() -> int:
	var all := [clock, stage, winner, _rolls]
	for s in shots:
		all.append_array([s.to, s.at])
	for g in groups:
		all.append_array([g.at, g.mode, g.out, g.nerve, g.folk.size()])
		for f: Dictionary in g.folk:
			all.append_array([f.at, f.health])
	for w in works:
		all.append(w.left)
	return all.hash()
