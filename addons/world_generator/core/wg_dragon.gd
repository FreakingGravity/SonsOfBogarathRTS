@tool
class_name WGDragon
extends RefCounted
## The dragon: a nation of one. It has a lair, a hoard and an opinion of every other nation.
##
## It flies out to demand tribute, takes gifts, signs pacts, picks one ally, and raids those it can't stand.
## Others deal with it through act(). It thinks for itself in pass_time(). A raid takes power and spheres
## from the nation's bogarite. What else a raid or an alliance does in battle is for the game to decide:
## listen to raided and treaty_changed.
##
## The same seed and the same acts at the same times give the same dragon for every player.

signal spoke(player: int, text: String)
signal demanded(player: int)
signal offered(player: int, treaty: String)
signal treaty_changed(player: int, treaty: String)
signal raided(player: int, loot: Dictionary)

const MOODS: PackedStringArray = ["furious", "sour", "bored", "warm", "fond"]
const MOOD_NAMES := {"furious": "Furious", "sour": "Displeased", "bored": "Indifferent", "warm": "Friendly", "fond": "Loyal"}
const TREATY_NAMES := {"": "No treaty", "pact": "Peace pact", "alliance": "Alliance"}
## How high it flies, and how long it takes to get up there, in metres and seconds.
const HIGH := 170.0
const CLIMB := 5.0

var data := {}
var rules := {}
var bogarite: WGBogarite
## By player: { attitude (-100 to 100), treaty, demand ({} or { spheres, power, ends }), offer (a treaty it
## would like, or ""), greeted, favour (when it can be asked for something again) }
var nations: Array[Dictionary] = []
## Where it lives, in cells.
var lair := Vector2.ZERO
var clock := 0.0
## What it took and was given.
var hoard := {"spheres": 3, "power": 0.0}
## A flight to somebody, or {} at home: { player, why ("demand", "raid"), to, begun, fly (seconds), told, for }
var journey := {}
## Players that answer for themselves. All others do it through answer_for(). Empty means the dragon waits
## for everybody.
var people: Array[int] = []

var _seed := 0
var _turn := 0
var _next := 0.0
var _world: WGWorld
var _homes: Array[Vector2] = []


func _init(world: WGWorld, tables: WGTables, power: WGBogarite) -> void:
	data = tables.dragon
	rules = data.get("rules", {})
	bogarite = power
	_seed = world.final_seed
	_world = world
	var start: Array = rules.get("start_mood", [0, 0])
	for s in world.starts:
		_homes.append(Vector2(s.pos) + Vector2(0.5, 0.5))
		nations.append({"attitude": lerpf(start[0], start[1], WGHash.unit(_seed, 9501, nations.size())), "treaty": "", "demand": {}, "offer": "", "greeted": -INF, "favour": 0.0})
	lair = _find_lair(world)
	_next = _rest()


## True if the tables have a dragon.
func exists() -> bool:
	return not data.is_empty()


# --- What it thinks ------------------------------------------------------------------------

func mood(player: int) -> String:
	var a: float = nations[player].attitude
	return "furious" if a <= -45.0 else ("sour" if a < -12.0 else ("bored" if a < 20.0 else ("warm" if a < 60.0 else "fond")))


func ally() -> int:
	for i in nations.size():
		if nations[i].treaty == "alliance":
			return i
	return -1


## What it says when a nation comes to talk.
func welcome(player: int) -> String:
	var n := nations[player]
	if not n.demand.is_empty():
		return _line("demand", player) + " " + _bill(n.demand)
	if n.offer != "":
		return _line("offer_" + n.offer, player)
	return _line(mood(player), player)


## What a nation can do now: { id, text, can, why }. "why" says what is missing.
func options(player: int) -> Array[Dictionary]:
	var n := nations[player]
	var stock := _stock(player)
	var step: float = rules.power_step
	var out: Array[Dictionary] = []
	if not n.demand.is_empty():
		var can: bool = stock.spheres >= n.demand.spheres and stock.power >= n.demand.power
		out.append(_option("pay", "Pay: " + _bill(n.demand), can, "You can't afford this"))
		out.append(_option("refuse", "Refuse to pay"))
	else:
		out.append(_option("greet", "Greet the dragon"))
	if n.offer != "":
		out.append(_option("accept", "Sign the " + TREATY_NAMES[n.offer].to_lower()))
	out.append(_option("gift_sphere", "Give a magic sphere", stock.spheres >= 1, "No finished spheres in store"))
	out.append(_option("gift_power", "Give %d power" % step, stock.power >= step, "Not enough power"))
	if n.treaty == "":
		out.append(_option("ask_pact", "Ask for a peace pact"))
	elif n.treaty == "pact":
		out.append(_option("ask_alliance", "Ask for an alliance"))
	else:
		out.append(_option("ask_favour", "Ask for power from its hoard"))
		for i in nations.size():
			if i != player:
				out.append(_option("raid_%d" % i, "Send it to attack nation %d" % (i + 1)))
	out.append(_option("insult", "Insult the dragon"))
	if n.treaty != "":
		out.append(_option("break", "Break the " + TREATY_NAMES[n.treaty].to_lower()))
	return out


func _option(id: String, text: String, can := true, why := "") -> Dictionary:
	return {"id": id, "text": text, "can": can, "why": "" if can else why}


## A nation does something. Returns what the dragon answers, or "" if it wasn't possible.
func act(player: int, id: String) -> String:
	var able := options(player).filter(func(o): return o.id == id and o.can)
	if able.is_empty():
		return _line("no_gift", player) if id.begins_with("gift") or id == "pay" else ""
	_turn += 1
	var n := nations[player]
	var said := ""
	match id:
		"greet":
			said = "greet" if clock - n.greeted > rules.greet_rest else "greet_again"
			_feel(player, rules.greet if said == "greet" else -1.0)
			n.greeted = clock
		"gift_sphere":
			_take(player, 1, 0.0)
			_feel(player, rules.gift_sphere)
			said = "gift"
		"gift_power":
			_take(player, 0, rules.power_step)
			_feel(player, rules.gift_power)
			said = "gift"
		"pay":
			_take(player, n.demand.spheres, n.demand.power)
			n.demand = {}
			_feel(player, rules.pay)
			said = "pay"
		"refuse":
			n.demand = {}
			_feel(player, rules.refuse)
			said = "refuse"
		"accept":
			said = _sign(player, n.offer)
		"ask_pact":
			said = _sign(player, "pact") if n.attitude >= rules.pact_from else "not_yet"
		"ask_alliance":
			said = "taken" if ally() >= 0 else (_sign(player, "alliance") if n.attitude >= rules.alliance_from else "not_yet")
		"ask_favour":
			said = "tired"
			if clock >= n.favour:
				var gift: float = rules.ally_power
				bogarite.nations[player].power += gift
				hoard.power = maxf(hoard.power - gift, 0.0)
				n.favour = clock + rules.favour_rest
				_feel(player, -4.0)
				said = "favour"
		"insult":
			_feel(player, rules.insult)
			said = "insult"
		"break":
			n.treaty = ""
			_feel(player, rules.broken)
			treaty_changed.emit(player, "")
			said = "broken"
		_:
			# "raid_3": the ally names a target.
			said = "tired"
			if clock >= n.favour and journey.is_empty():
				n.favour = clock + rules.favour_rest
				_feel(player, -6.0)
				_fly(int(id.get_slice("_", 1)), "raid", player)
				said = "asked_raid"
	return _line(said, player)


func _sign(player: int, treaty: String) -> String:
	if treaty == "alliance" and ally() >= 0:
		nations[player].offer = ""
		return "taken"
	nations[player].treaty = treaty
	nations[player].offer = ""
	nations[player].demand = {}
	treaty_changed.emit(player, treaty)
	if treaty == "alliance":
		# The others hear about it.
		for i in nations.size():
			if i != player:
				_feel(i, rules.jealous)
	return treaty


func _feel(player: int, change: float) -> void:
	nations[player].attitude = clampf(nations[player].attitude + change, -100.0, 100.0)


func _stock(player: int) -> Dictionary:
	return bogarite.nations[player] if bogarite and player < bogarite.nations.size() else {"spheres": 0, "power": 0.0}


func _take(player: int, spheres: int, power: float) -> Dictionary:
	var stock := _stock(player)
	var loot := {"spheres": mini(spheres, stock.spheres), "power": minf(power, stock.power)}
	stock.spheres -= loot.spheres
	stock.power -= loot.power
	hoard.spheres += loot.spheres
	hoard.power += loot.power
	return loot


func _bill(demand: Dictionary) -> String:
	var parts: PackedStringArray = []
	if demand.spheres > 0:
		parts.append("%d magic sphere%s" % [demand.spheres, "" if demand.spheres == 1 else "s"])
	if demand.power > 0:
		parts.append("%d power" % demand.power)
	return " and ".join(parts) + "."


func _line(kind: String, player: int) -> String:
	var all: Array = data.lines.get(kind, [])
	return "" if all.is_empty() else str(all[int(WGHash.unit(_seed, 9502 + _turn, player, kind.hash()) * all.size())])


## Makes it think of something to do right away, if it is at home.
func stir() -> void:
	_next = clock


# --- What it does by itself ----------------------------------------------------------------

func pass_time(delta: float) -> void:
	if not exists() or nations.is_empty():
		return
	clock += delta
	for i in nations.size():
		var n := nations[i]
		# Feelings fade. A treaty keeps it a little friendlier.
		n.attitude = move_toward(n.attitude, {"": 0.0, "pact": 15.0, "alliance": 45.0}[n.treaty], rules.drift_per_minute * delta / 60.0)
		if not n.demand.is_empty() and clock >= n.demand.ends:
			n.demand = {}
			_turn += 1
			_feel(i, rules.ignore)
			spoke.emit(i, _line("ignore", i))
	if not journey.is_empty():
		if not journey.told and clock >= journey.begun + CLIMB + journey.fly:
			journey.told = true
			_arrive(journey.player, journey.why)
		if clock >= journey.begun + CLIMB * 2.0 + journey.fly * 2.0 + rules.hover_seconds:
			journey = {}
			_next = clock + _rest()
	elif clock >= _next:
		_think()


func _rest() -> float:
	var rest: Array = rules.get("think_seconds", [60, 90])
	return lerpf(rest[0], rest[1], WGHash.unit(_seed, 9503, _turn))


## Picks what to do next: collect from those it hates, offer a treaty to those it likes, or send a bill.
func _think() -> void:
	_turn += 1
	_next = clock + _rest()
	var worst := -1
	for i in nations.size():
		if nations[i].treaty == "" and nations[i].attitude <= rules.raid_below and (worst < 0 or nations[i].attitude < nations[worst].attitude):
			worst = i
	if worst >= 0:
		_fly(worst, "raid")
		return
	for i in nations.size():
		var n := nations[i]
		var next := "pact" if n.treaty == "" and n.attitude >= rules.pact_from + 10.0 else ("alliance" if n.treaty == "pact" and n.attitude >= rules.alliance_from + 5.0 and ally() < 0 else "")
		if next != "" and n.offer == "":
			n.offer = next
			spoke.emit(i, _line("offer_" + next, i))
			offered.emit(i, next)
			_maybe_answer(i)
			return
	# The richest is asked first, but not always. Allies are left alone.
	var who := -1
	var most := -INF
	for i in nations.size():
		if nations[i].treaty != "alliance" and nations[i].demand.is_empty():
			var worth: float = _stock(i).spheres * 100.0 + _stock(i).power + 220.0 * WGHash.unit(_seed, 9504, _turn, i) - (150.0 if nations[i].treaty == "pact" else 0.0)
			if worth > most:
				most = worth
				who = i
	if who >= 0:
		_fly(who, "demand")


func _fly(player: int, why: String, asked_by := -1) -> void:
	var far := lair.distance_to(_homes[player]) * _world.cell_meters()
	journey = {"player": player, "why": why, "to": _homes[player], "begun": clock, "fly": maxf(far / rules.fly_speed, 2.0), "told": false, "for": asked_by}


func _arrive(player: int, why: String) -> void:
	_turn += 1
	if why == "raid":
		var loot := _take(player, int(rules.raid_spheres), rules.raid_power)
		_feel(player, rules.raid_calms if journey.for < 0 else -4.0)
		spoke.emit(player, _line("raid", player))
		raided.emit(player, loot)
		return
	var n := nations[player]
	var rich: bool = _stock(player).spheres > 0
	n.demand = {"spheres": int(rules.demand_spheres) if rich else 0, "power": 0.0 if rich else float(rules.demand_power), "ends": clock + rules.demand_seconds}
	spoke.emit(player, _line("demand", player) + " " + _bill(n.demand))
	demanded.emit(player)
	_maybe_answer(player)


func _maybe_answer(player: int) -> void:
	if not people.is_empty() and not player in people:
		answer_for(player)


## Answers for a nation without a player: it pays if it can, mostly, and signs what is offered.
func answer_for(player: int) -> void:
	var n := nations[player]
	if n.offer != "":
		act(player, "accept")
	if not n.demand.is_empty():
		var proud := WGHash.unit(_seed, 9505, player)
		act(player, "pay" if options(player)[0].can and WGHash.unit(_seed, 9506, player, _turn) > proud * 0.5 else "refuse")


# --- Where it is ---------------------------------------------------------------------------

## { at (cell), yaw, high (metres above the ground), flying, pace, breath (0 to 1, while it burns) }
func whereabouts() -> Dictionary:
	var rest := 0.7 + 0.25 * sin(clock * 0.05)
	if journey.is_empty():
		return {"at": lair, "yaw": rest, "high": 0.0, "flying": false, "breath": 0.0}
	var t: float = clock - journey.begun
	var there: float = CLIMB + journey.fly
	var gone: float = there + rules.hover_seconds
	var home: float = gone + journey.fly
	var out: Vector2 = lair - journey.to
	var ring := minf(95.0 / _world.cell_meters(), out.length() * 0.5)
	# It meets a circle round the home base along its side, goes round, and leaves it along its side as well, so it
	# never has to turn on the spot.
	var side := acos(ring / maxf(out.length(), 0.001))
	var foot := out.normalized() * ring
	var enter: Vector2 = journey.to + foot.rotated(side)
	var leave: Vector2 = journey.to + foot.rotated(-side)
	var at := lair
	var ahead := enter - lair
	var high := HIGH
	# On the hoard it turns to where it is going, and back again when it is home.
	var sets_out := 1.0
	if t < there:
		var u := smoothstep(0.0, 1.0, maxf(t - CLIMB * 0.5, 0.0) / (there - CLIMB * 0.5))
		at = lair.lerp(enter, u)
		high = HIGH * smoothstep(0.0, CLIMB, t)
		sets_out = smoothstep(0.0, CLIMB * 0.5, t)
	elif t < gone:
		var a: float = lerpf(side, TAU * 2.0 - side, (t - there) / rules.hover_seconds)
		at = journey.to + foot.rotated(a)
		ahead = foot.rotated(a + PI * 0.5)
		high = HIGH * (0.55 if journey.why == "raid" else 0.7) + HIGH * 0.4 * absf((t - there) / rules.hover_seconds * 2.0 - 1.0)
	else:
		at = leave.lerp(lair, smoothstep(0.0, 1.0, clampf((t - gone) / (journey.fly + CLIMB * 0.5), 0.0, 1.0)))
		ahead = lair - leave
		high = HIGH * (1.0 - smoothstep(home - 1.0, home + CLIMB, t))
		sets_out = 1.0 - smoothstep(home + CLIMB * 0.5, home + CLIMB, t)
	var burns: bool = journey.why == "raid" and t > there and t < gone
	return {"at": at, "yaw": lerp_angle(rest, atan2(-ahead.x, -ahead.y), sets_out), "high": high, "flying": high > 1.0, "breath": sin((t - there) / rules.hover_seconds * PI) if burns else 0.0}


## Cells around the hoard that should stay free of trees and rocks.
func lair_cells() -> PackedVector2Array:
	var out := PackedVector2Array()
	if exists() and not nations.is_empty():
		out.append(lair)
		for i in 8:
			out.append(lair + Vector2.from_angle(TAU * i / 8.0) * 65.0 / _world.cell_meters())
	return out


## High ground as far from everybody as possible, so no nation has it next door.
func _find_lair(world: WGWorld) -> Vector2:
	var best := Vector2(world.size, world.size) * 0.5
	var most := -INF
	var step := maxi(world.size / 96, 1)
	var reach := maxi(roundi(70.0 / world.cell_meters()), 1)
	for y in range(world.size / 12, world.size - world.size / 12, step):
		for x in range(world.size / 12, world.size - world.size / 12, step):
			var i := world.index(Vector2i(x, y))
			if world.water[i] != WGWorld.Water.NONE:
				continue
			var near := INF
			for h in _homes:
				near = minf(near, h.distance_to(Vector2(x, y)) / world.size)
			var score := minf(near, 0.35) * 3.0 + clampf(world.height[i] / 500.0, 0.0, 1.0) * 0.8 - (0.35 if world.cliff[i] else 0.0)
			# The hoard needs a flat place, or it rolls down the mountain.
			for way: Vector2i in [Vector2i(reach, 0), Vector2i(-reach, 0), Vector2i(0, reach), Vector2i(0, -reach)]:
				score -= absf(world.height[world.index(Vector2i(x, y) + way)] - world.height[i]) / 160.0
			if score > most:
				most = score
				best = Vector2(x + 0.5, y + 0.5)
	return best


# --- Files ---------------------------------------------------------------------------------

func untouched() -> bool:
	return _turn == 0


func to_dict() -> Dictionary:
	return {"nations": nations.duplicate(true), "lair": lair / _world.size, "clock": clock, "hoard": hoard.duplicate(), "turn": _turn, "next": _next}


## A flight under way is not kept. It has thought of something else by then.
static func from_dict(d: Dictionary, world: WGWorld, tables: WGTables, power: WGBogarite) -> WGDragon:
	var out := WGDragon.new(world, tables, power)
	if d.get("nations", []).size() == out.nations.size() and d.has("lair"):
		for i in out.nations.size():
			out.nations[i].merge(d.nations[i].duplicate(true), true)
		out.lair = d.lair * world.size
		out.clock = d.clock
		out.hoard = d.hoard.duplicate()
		out._turn = d.turn
		out._next = d.next
	return out
