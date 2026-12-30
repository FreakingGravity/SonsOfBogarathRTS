@tool
class_name WGArmies
extends RefCounted
## The armies of the nations on the map: unit cards in the slots of armies, where armies march, what the
## Thinking Rock finds out, and which battles come of it.
##
## It drives the towns: call pass_time() here instead of on WGTowns. What it knows lives in the "war" entry of
## every town, so it is saved with them. Everything a player does goes through recruit(), move_card(),
## dismiss(), order() and study(). The same orders at the same time give the same wars on every computer.
##
## Battles of nations that run themselves are worked out here. If a player takes part, battle_due is sent and
## the game shows the battle (see WGBattle), then calls settle(). Time should stand still until then.
##
## A nation begins without any army. Each commander picked with WGGuild.raise() makes one, up to most_armies(). The commander
## is no card and takes no slot. An army is gone once it has neither a commander nor a gang. With tables that have no
## commanders, every nation has all its armies from the start.

## what is "trained" (id is the army), "learned", "home", "stuck", "lost" (a gang is gone), "left" (an army
## has set out against somebody), "barrage" (an army begins to shell a town) or "shells" (stars fall on this nation, id is
## who sends them).
signal happened(player: int, what: String, id: int)
## A battle a player takes part in. war is { id, type, seed, at (cell), come (towards the attacker), prize
## (what it is about: { building }, { crystal } or { city } for a city that was founded later), sides: [{ player, army,
## allies (more armies that fight along) }, ...] }. army is -1 for none.
signal battle_due(war: Dictionary)
## What came of any battle: { war, winner, loot, lost (kinds of gangs by side), fallen (their
## cards), fates (of every gang, see WGBattle.result()), best }.
signal battle_over(report: Dictionary)

## How close armies have to be to fight, in metres.
const MEET := 120.0
## Those who come out to meet an attacker this close to their defenses still fight beside them, in metres.
const SORTIE := 250.0
## An army this close to its hearth defends the town.
const AT_HOME := 420.0
const THINK := 4.0
## Seconds between a battle among others and its outcome.
const FAR_BATTLE := 25.0

var rules := {}
var kinds := {}
var plans: Array[Dictionary] = []
var ideas: Array[Dictionary] = []
var towns: WGTowns
var bogarite: WGBogarite
## What rare items do for the gang that carries them, by id, and what the age does for everybody in a battle. Both
## are factors for the rules of a unit. See WGCampaign.
var perks := {}
var age := {}
## Whom a nation that runs itself should go for first, as a target of order(), by player.
var grudges := {}
## Who controls the bogarite nodes, once there is a campaign. See WGNodes.
var nodes: WGNodes
## The spy of every nation, who is no part of any army.
var spies: WGSpies
## Who leads the armies.
var guild: WGGuild
## What the nations study, see WGResearch.
var research: WGResearch
## The bogarite buildings of the towns.
var works: WGWorks
## Warships, and how they travel.
var ships: WGShips
## What every age does for the gangs of whoever lives in it, by its number. Without it "age" counts for all.
var ages: Array = []
## Walls, towers and traps.
var defense: WGDefense
## Battles that nobody has settled yet.
var wars: Array[Dictionary] = []
## Stars on their way from a Star Mortar to a town: { player, from, to (cells), them, id (of the building), born, due }.
var shells: Array[Dictionary] = []

static var _turn := Mutex.new()

var _world: WGWorld
var _tables: WGTables
## Watch fires, thorn fences and ancestor mounds: { player, at, home, and the numbers of the kind }. Looked up again every second.
var _posts: Array[Dictionary] = []


func _init(with: WGTowns = null, tables: WGTables = null, crystals: WGBogarite = null) -> void:
	if tables:
		_tables = tables
		rules = tables.army
		plans = tables.battle_plans
		ideas = tables.ideas
		for g in tables.gangs:
			kinds[g.id] = g
	towns = with
	bogarite = crystals
	if with:
		with.bogarite = crystals
	if with == null:
		return
	_world = with._world
	for t in with.towns:
		if not t.has("war"):
			_equip(t, int(rules.get("armies", 0)) if tables == null or tables.commander.is_empty() else 0)
		for a: Dictionary in t.war.armies:
			a.busy = -1
	spies = WGSpies.new(self, tables)
	guild = WGGuild.new(self, tables)
	ships = WGShips.new(self)
	research = WGResearch.new(self, tables)
	works = WGWorks.new(self)
	defense = WGDefense.new(self, tables)


func _equip(t: Dictionary, many: int) -> void:
	t.war = {"armies": [], "bench": [], "ideas": {}, "studies": [], "next": 1, "rest": 0.0}
	for i in many:
		_add_army(t)


## Gives a nation that has just come into being so many armies, empty.
func settle_in(t: Dictionary, many: int) -> void:
	_equip(t, many)
	spies.settle_in(t)
	guild.settle_in(t)
	research.settle_in(t)
	works.settle_in(t)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for w in wars:
			if w.get("task", -1) >= 0:
				WorkerThreadPool.wait_for_task_completion(w.task)


## False when the tables have no armies.
func exists() -> bool:
	return not rules.is_empty() and towns != null and towns.exists()


## Call this after the world changed. Armies look for a new way.
func use(world: WGWorld) -> void:
	_world = world
	spies.use(world)
	for t in towns.towns:
		for a: Dictionary in t.war.armies:
			if not a.path.is_empty():
				_set_out(t, a)
		if not t.war.spy.is_empty() and not t.war.spy.path.is_empty():
			spies._set_out(t, t.war.spy)


## Every army keeps its number n, from 0, for as long as it is there. It gives the army its name and its side of the hearth.
func _add_army(t: Dictionary, chief := {}) -> Dictionary:
	var n := 0
	while t.war.armies.any(func(o): return o.get("n", -1) == n):
		n += 1
	var a := {"id": t.war.next, "n": n, "chief": chief, "cards": [], "at": Vector2.ZERO, "was": Vector2.ZERO, "path": PackedVector2Array(), "yaw": 0.0, "gone": 0.0,
		"job": {"do": "home"}, "busy": -1, "runs": false, "wait": 0.0, "known": false}
	t.war.next += 1
	t.war.armies.append(a)
	a.at = _rally(t, a)
	a.was = a.at
	return a


# --- Looking things up ---------------------------------------------------------------------

func armies(player: int) -> Array:
	return towns.towns[player].war.armies


func army(player: int, id: int) -> Dictionary:
	for a: Dictionary in armies(player):
		if a.id == id:
			return a
	return {}


## The sum of what everything a nation has found out gives of one kind, such as "slots". See WGResearch.
func gained(player: int, what: String) -> int:
	return towns.gained(player, what)


func knows(player: int, idea: String) -> bool:
	return towns.knows(player, idea)


## How many armies a nation can have at once. Every city it founds or takes feeds one more.
func most_armies(player: int) -> int:
	return (1 if towns.is_rebel(player) else int(rules.armies)) + gained(player, "armies") + towns.hearths(player).size() - 1


func slots(player: int) -> int:
	return int(rules.slots) + gained(player, "slots") + int(towns.boon(player, "slots", 0.0))


## How well a nation communicates, as a place in the "talk" list of the battle rules.
func talk(player: int) -> int:
	return gained(player, "talk")


func slots_used(a: Dictionary) -> int:
	var out := 0
	for c: Dictionary in a.cards:
		out += int(kind_of(c).slots)
	return out


## The rules of the gang behind a card. Riders and siege crews are what the body they were trained with makes of them.
func kind_of(c: Dictionary) -> Dictionary:
	return _with_body(kinds[c.kind], c.get("body", ""))


## A kind of unit as a nation would train it now.
func unit(player: int, kind: String) -> Dictionary:
	return _with_body(kinds[kind], _body(player, kind))


func _body(player: int, kind: String) -> String:
	var on: String = kinds[kind].get("rides", "")
	return towns.makes.of(player)[on].base if on != "" and towns.makes and towns.makes.exists() else ""


func _with_body(k: Dictionary, body: String) -> Dictionary:
	if body == "" or not towns.makes or not towns.makes.bases.has(body):
		return k
	var b: Dictionary = towns.makes.bases[body]
	return k.merged(b.rig, true).merged({"text": b.text, "rule": b.rule, "body": body, "parts": []}, true)


## The gangs of an army that can fight.
func fit(a: Dictionary) -> Array:
	return a.cards.filter(func(c): return c.done >= 1.0)


## How much is left of an army, from 0 to 1.
func strength(a: Dictionary) -> float:
	var some := fit(a)
	var out := 0.0
	for c: Dictionary in some:
		out += c.left
	return out / some.size() if not some.is_empty() else 0.0


func is_home(player: int, a: Dictionary) -> bool:
	return a.job.do == "home" and a.path.is_empty() and a.busy < 0


func place_of(a: Dictionary) -> Vector2:
	return a.was.lerp(a.at, clampf(towns._left / WGTowns.STEP, 0.0, 1.0))


## The building of a nation where units are trained or ideas are found, or {}.
func _house(player: int, key: String) -> Dictionary:
	for b: Dictionary in towns.towns[player].buildings:
		if b.done >= 1.0 and towns.kinds[b.kind].get(key, false):
			return b
	return {}


# --- Cards ---------------------------------------------------------------------------------

## Why a unit card can't go into an army, or "".
func recruit_refusal(player: int, id: int, kind: String) -> String:
	var a := army(player, id)
	if a.is_empty() or not kinds.has(kind) or not kinds[kind].get("taught", true):
		return "Unavailable."
	if kinds[kind].has("rides") and _body(player, kind) == "":
		return need_of(player, kind)
	if guild.exists() and a.chief.is_empty():
		return "Requires a Guild Hall and a commander." if guild.hall(player).is_empty() else "This army needs a commander. Click the Guild Hall."
	var waits := house_refusal(player, kind)
	if waits != "":
		return waits
	if kinds[kind].has("ship") and ships.has(a):
		return "One warship for each army."
	if not is_home(player, a):
		return "That army is not at home."
	var k := unit(player, kind)
	if slots_used(a) + int(k.slots) > slots(player):
		return "Requires %d free slots." % int(k.slots) if int(k.slots) > 1 else "No free slots in this army."
	var short := lacks(player, k.cost)
	if short != "":
		return short
	if towns.towns[player].folk.size() <= int(rules.keep_folk) or _volunteer(player).is_empty():
		return "Not enough goblins in your town."
	return ""


## Whether a nation is ever offered a unit card. Everybody may pick any of the warships.
func offers(_player: int, kind: String) -> bool:
	return kinds[kind].get("taught", true)


## Whether a nation can build a Shipyard by now, or has one. Before that, warships are nothing to think about.
func has_docks(player: int) -> bool:
	return not _house(player, "ships").is_empty() or towns.kinds.values().any(func(b): return b.get("ships", false) and towns.missing(player, b) == "")


## Which building, idea or age a nation still needs before it can train a unit, or "".
func house_refusal(player: int, kind: String) -> String:
	var k: Dictionary = kinds[kind]
	if not offers(player, kind):
		return "Unavailable."
	var wait := towns.missing(player, k)
	if wait != "":
		return wait
	if k.has("ship"):
		if _house(player, "ships").is_empty():
			var yard := towns.kinds.values().filter(func(b): return b.get("ships", false))
			return (towns.missing(player, yard[0]) if yard else "") + (" " if yard and towns.missing(player, yard[0]) != "" else "") + "Requires a Shipyard."
		return ""
	return "Requires a Training Ground." if _house(player, "train").is_empty() else ""


## What riders and siege crews wait for, as long as the nation has nothing for them.
func need_of(player: int, kind: String) -> String:
	if kinds[kind].rides == "siege" and towns.makes.pool("siege", player).is_empty():
		return "Requires a siege engine. Research Siege Craft first."
	return "Choose %s for them in Crafting first." % ("an animal or a vehicle" if kinds[kind].rides == "ride" else "a siege engine")


## What a nation is short of, or "".
func lacks(player: int, cost: Dictionary) -> String:
	return towns.short_of(player, cost)


func _pay(player: int, cost: Dictionary) -> void:
	towns.pay(player, cost)


## The goblin that leads the new gang: one with nothing to do, or else one who gathers. Those the player gave a name
## come last.
func _volunteer(player: int) -> Dictionary:
	var best := {}
	var least := 4
	for v: Dictionary in towns.towns[player].folk:
		if v.phase == "held" or not v.load.is_empty() or not v.job.get("do", "gather") == "gather":
			continue
		var worth := int(not v.job.is_empty()) + 2 * int(v.who.own)
		if worth < least:
			least = worth
			best = v
	return best


## Puts a unit card into an army. It costs its goods and one goblin of the town, and the gang takes a while to
## train. Returns why not, or "".
func recruit(player: int, id: int, kind: String) -> String:
	var why := recruit_refusal(player, id, kind)
	if why != "":
		return why
	_pay(player, unit(player, kind).cost)
	var v := _volunteer(player)
	towns.towns[player].folk.erase(v)
	army(player, id).cards.append({"id": towns.towns[player].war.next, "kind": kind, "done": 0.0, "left": 1.0, "kills": 0, "won": 0, "who": v.who, "to": -1, "bond": 0.0})
	if _body(player, kind) != "":
		army(player, id).cards[-1].body = _body(player, kind)
	towns.towns[player].war.next += 1
	return ""


## Moves a card to another army at home. Returns why not, or "".
func move_card(player: int, id: int, card: int, to: int) -> String:
	var a := army(player, id)
	var b := army(player, to)
	if a.is_empty() or b.is_empty() or a == b:
		return ""
	if not is_home(player, a) or not is_home(player, b):
		return "Both armies must be at home."
	var c := _card(a, card)
	if c.is_empty():
		return ""
	if slots_used(b) + int(kind_of(c).slots) > slots(player):
		return "No free slots in that army."
	a.cards.erase(c)
	b.cards.append(c)
	guild.tidy(towns.towns[player])
	return ""


## Sends a gang home for good. Its goblin goes back to work. Returns why not, or "".
func dismiss(player: int, id: int, card: int) -> String:
	var a := army(player, id)
	var c := _card(a, card) if a else {}
	if c.is_empty():
		return "No unit there."
	if not is_home(player, a):
		return "That army is not at home."
	a.cards.erase(c)
	var t := towns.towns[player]
	towns._add_villager(t, t.folk.size(), c.get("who", {}))
	guild.tidy(t)
	return ""


func _card(a: Dictionary, card: int) -> Dictionary:
	for c: Dictionary in a.cards:
		if c.id == card:
			return c
	return {}


# --- Ideas ---------------------------------------------------------------------------------

func idea(id: String) -> Dictionary:
	return research.idea(id)


## Why a nation can't think about something now, or "".
func study_refusal(player: int, id: String) -> String:
	return research.refusal(player, id)


## Begins to think about something. Returns why not, or "".
func study(player: int, id: String) -> String:
	return research.study(player, id)


# --- Marching ------------------------------------------------------------------------------

## The building an army calls home: a hearth, or a war camp in the field. The first hearth if it has no other, or lost it.
func base_of(player: int, a: Dictionary) -> Dictionary:
	if a.has("base"):
		var b := towns.building(player, a.base)
		if b and is_base(b):
			return b
	return towns.hearth(player)


## Whether armies can live at a building, and rest and train there.
func is_base(b: Dictionary) -> bool:
	return towns.is_heart(b) or b.done >= 1.0 and towns.kinds[b.kind].get("base", false)


## Where an army stands at home: around its hearth or war camp, each on its own side.
func _rally(t: Dictionary, a: Dictionary) -> Vector2:
	var home: Vector2 = base_of(t.player, a).at
	var i: int = a.get("n", 0)
	for k in 12:
		var spot := home + Vector2.from_angle(0.9 + i * 1.5 + k * 0.5) * (74.0 + k * 3.0) / _world.cell_meters()
		# Beside a cliff there are places nobody gets out of.
		if towns._stands(t.home, spot) and not towns.route(t.player, home, spot).is_empty():
			return spot
	return home


## Why an army can't be told something, or "".
func order_refusal(player: int, id: int, target: Dictionary) -> String:
	var a := army(player, id)
	var t := towns.towns[player]
	if a.is_empty():
		return "No unit there."
	if a.busy >= 0:
		return "This army is in battle."
	if a.runs:
		return "This army is retreating."
	if target.get("home", false):
		return "" if not target.has("base") or is_base(towns.building(player, target.base)) else "Armies can't stay there."
	if fit(a).is_empty():
		return "This army has no gangs."
	if guild.exists() and a.chief.is_empty():
		return "This army has no commander."
	if strength(a) < 0.2:
		return "This army is too badly wounded to march."
	var them: int = target.get("player", -1)
	if them == player:
		return "This army is already home."
	if target.has("shell") and them >= 0 and towns.towns[them].home != t.home:
		return "This army can't reach that nation."
	if target.has("shell") and mortars(a).is_empty():
		return "Only an army with a Star Mortar can shell a town."
	if target.has("spy") and not spies.spy(target.spy).get("seen", {}).has(player):
		return "No visible target there."
	if target.has("raze") and not can_topple(them, target.raze):
		return "This can't be pulled down."
	var job := _job(target)
	var on := _ground_of(t, a, job)
	var from := ships.ground(t, a)
	var goal := _goal(t, a, job)
	if goal == Vector2.INF or not towns._stands(on, goal):
		return "The army can't stand there."
	if from != on and ships.of(a).is_empty():
		return ships.walk_refusal(player, a.at, from, goal, on)
	return "No path to that place." if _way(t, a, goal, on).is_empty() else ""


## Sends an army somewhere. target is { home: true }, also with { base: building } to live somewhere else from now on, { cell }, { player,
## raze: building } to pull something down, { player, town: true, city: building } for a city other than the first, { crystal: id }, { player, town: true }, { player,
## shell: true } to shell a town from afar with a Star Mortar, { player,
## camp: building } to rob the sledges on their way, { player, army }, or { spy: player } to catch a spy that this
## nation has noticed. Returns why not, or "".
func order(player: int, id: int, target: Dictionary) -> String:
	var why := order_refusal(player, id, target)
	if why != "":
		return why
	var a := army(player, id)
	a.job = _job(target)
	a.known = false
	a.erase("spotted")
	if target.has("base"):
		a.base = target.base
	_set_out(towns.towns[player], a)
	return ""


func towns_first(player: int) -> int:
	return towns.hearth(player).id


## The hearth that an army is about to storm.
func _stormed(job: Dictionary) -> Dictionary:
	var b := towns.building(job.player, job.get("id", -1))
	return b if b and towns.is_heart(b) else towns.hearth(job.player)


## Whether an army can pull a building down: what stands out in the land, but not homes and workshops.
func can_topple(player: int, id: int) -> bool:
	var b := towns.building(player, id)
	return not b.is_empty() and float(towns.kinds[b.kind].get("topple", 0.0)) > 0.0


func _job(target: Dictionary) -> Dictionary:
	if target.get("home", false):
		return {"do": "home"}
	if target.has("crystal"):
		return {"do": "hold", "crystal": target.crystal}
	if target.has("camp"):
		return {"do": "rob", "player": target.player, "id": target.camp}
	if target.has("spy"):
		return {"do": "catch", "spy": target.spy}
	if target.has("army"):
		return {"do": "hunt", "player": target.player, "id": target.army}
	if target.has("shell"):
		return {"do": "shell", "player": target.player}
	if target.has("town"):
		return {"do": "storm", "player": target.player, "id": target.get("city", towns_first(target.player))}
	if target.has("raze"):
		return {"do": "raze", "player": target.player, "id": target.raze}
	var out := {"do": "stand", "cell": target.get("cell", Vector2.INF)}
	if target.has("on"):
		out.on = target.on
	return out


## The ground a job is done on: "land", "sea" or "deep". Usually that of the nation itself.
func _ground_of(t: Dictionary, a: Dictionary, job: Dictionary) -> String:
	match job.do:
		"stand":
			if job.has("on"):
				return job.on
			if ships.ground(t, a) == "deep" or towns._stands(ships.ground(t, a), job.cell):
				return ships.ground(t, a)
			var there := ships.surface(job.cell)
			return there if there != "" else t.home
		"hold":
			for c in _world.crystals:
				if c.id == job.crystal:
					if c.layer >= 0:
						return "deep"
					# Where the shore is close, the ground of the nation itself comes first.
					var at := Vector2(c.pos) + Vector2(0.5, 0.5)
					for on: String in [t.home, "land", "sea"]:
						if on != "deep" and towns._stands(on, _open_spot(t, at, 34.0, on)):
							return on
		"storm", "rob", "raze":
			return towns.towns[job.player].home
		"hunt":
			var o := army(job.player, job.id)
			return ships.ground(towns.towns[job.player], o) if o else t.home
		"catch":
			return towns.towns[job.spy].home if job.spy < towns.towns.size() else t.home
	return t.home


## The legs of the way an army takes to a place, see WGShips. On foot there is only one, with how it is travelled in "how".
func _way(t: Dictionary, a: Dictionary, goal: Vector2, on: String) -> Array:
	var ship := ships.of(a)
	var from := ships.ground(t, a)
	if from == on and (from == t.home or ship.is_empty()):
		var foot := towns.march_trip(t.player, a.at, goal) if on == t.home else {"path": towns._on_foot(t.player, a.at, goal, on), "how": ""}
		# Nobody boards a ship to cross the yard.
		if ship.is_empty() or (not foot.path.is_empty() and a.at.distance_to(goal) * _world.cell_meters() < 220.0):
			if not foot.path.is_empty():
				return [{"on": on, "path": foot.path, "how": foot.how}]
	return ships.trip(t.player, ship, a.at, from, goal, on) if ship else ships.walk(t.player, a.at, from, goal, on)


## Where a job leads, in cells. INF if it is gone.
func _goal(t: Dictionary, a: Dictionary, job: Dictionary) -> Vector2:
	match job.do:
		"home":
			return _rally(t, a)
		"stand":
			return job.cell
		"hold":
			for c in _world.crystals:
				if c.id == job.crystal:
					return _open_spot(t, Vector2(c.pos) + Vector2(0.5, 0.5), 34.0, _ground_of(t, a, job))
		"storm":
			return _open_spot(t, _stormed(job).at, 46.0, towns.towns[job.player].home)
		"raze":
			var b := towns.building(job.player, job.id)
			if not b:
				return Vector2.INF
			var far := float(towns.kinds[b.kind].radius) + 14.0
			return _spot_beside(t, a, b.at, far) if towns.towns[job.player].home == ships.ground(t, a) else _open_spot(t, b.at, far, towns.towns[job.player].home)
		"shell":
			return _battery(t, a, job.player)
		"hunt":
			var o := army(job.player, job.id)
			return o.at if o and not fit(o).is_empty() else Vector2.INF
		"catch":
			# Once nobody sees the spy any more, there is nobody to chase.
			var s := spies.spy(job.spy)
			return s.at if s.get("seen", {}).has(t.player) else Vector2.INF
		"rob":
			var b := towns.building(job.player, job.id)
			if b.is_empty():
				return Vector2.INF
			var spot := _half_way(job.player, b)
			# Those who fly or swim home pass over places where nobody can lie in wait.
			var on: String = towns.towns[job.player].home
			return spot if towns._stands(on, spot) else _open_spot(t, spot, 0.0, on)
	return Vector2.INF


## An open spot this army can walk to. Next to a cliff the first one may lie on the wrong side of it.
func _spot_beside(t: Dictionary, a: Dictionary, at: Vector2, meters: float) -> Vector2:
	for i in 8:
		var spot := _open_spot(t, at + Vector2.from_angle(i * 0.8) * meters / _world.cell_meters() if i else at, 0.0 if i else meters)
		if at.distance_to(spot) * _world.cell_meters() < WGTowns.HANDS * 0.8 and not towns.march(t.player, a.at, spot).is_empty():
			return spot
	return _open_spot(t, at, meters)


func _open_spot(t: Dictionary, at: Vector2, meters: float, on := "") -> Vector2:
	for i in 40:
		var spot := at + Vector2.from_angle(i * 2.4) * (meters + i * 1.5) / _world.cell_meters()
		if towns._stands(on if on != "" else t.home, spot):
			return spot
	return at


## The middle of the supply line from a camp.
func _half_way(player: int, camp: Dictionary) -> Vector2:
	var way := towns.march(player, camp.at, towns.nearest_hearth(player, camp.at).at)
	var left := 0.0
	for i in way.size() - 1:
		left += way[i].distance_to(way[i + 1]) * 0.5
	for i in way.size() - 1:
		var part := way[i].distance_to(way[i + 1])
		if left <= part and part > 0.0:
			return way[i].lerp(way[i + 1], left / part)
		left -= part
	return camp.at


func _set_out(t: Dictionary, a: Dictionary) -> void:
	a.wait = 2.0
	var goal := _goal(t, a, a.job)
	var on := _ground_of(t, a, a.job)
	var way := _way(t, a, goal, on) if goal != Vector2.INF else []
	a.erase("legs")
	a.erase("afoot")
	if way.size() == 1 and way[0].has("how"):
		towns.set_out(a, way[0])
	elif not way.is_empty():
		_sail(t, a, way)
	else:
		a.path = PackedVector2Array()
		a.goes = ""
		if a.job.do == "home":
			a.erase("on")
			# Cut off, such as by a flood. They find some way back in the end.
			a.at = goal
			a.was = goal
			a.runs = false
		else:
			a.job = {"do": "home"}
			_set_out(t, a)


## Starts on a trip of some legs, by ship or on foot, or goes on to the next of them.
func _sail(t: Dictionary, a: Dictionary, legs: Array) -> void:
	var leg: Dictionary = legs[0]
	if leg.has("how"):
		a.goes = leg.how
		a.afoot = true
	else:
		a.goes = {"air": "fly", "dig": "dig", "sail": "sail", "dive": "dive"}[ships.of(a).ship]
	a.path = leg.path.slice(1)
	a.sails_on = leg.on
	a.legs = legs.slice(1)
	if leg.on == t.home:
		a.erase("on")
	else:
		a.on = leg.on


# --- Time ----------------------------------------------------------------------------------

func pass_time(seconds: float) -> void:
	if not exists():
		towns.pass_time(seconds)
		return
	# One step at a time, so armies and towns always take turns the same way.
	while seconds > 0.000001:
		var part := minf(seconds, WGTowns.STEP - towns._left)
		var before := towns.clock
		towns.pass_time(maxf(part, 0.000001))
		seconds -= part
		if towns.clock > before:
			_step()


func _step() -> void:
	if _posts.is_empty() or fposmod(towns.clock, 1.0) < WGTowns.STEP:
		_look_out()
	for t in towns.towns:
		_raise(t)
		_train(t)
		guild.step(t)
		for a: Dictionary in t.war.armies:
			_march(t, a)
			_bombard(t, a)
		t.war.rest = maxf(t.war.rest - WGTowns.STEP, 0.0)
		if t.auto and fposmod(towns.clock + t.player * 0.4 + 2.0, THINK) < WGTowns.STEP:
			_think(t)
	works.step()
	_fall()
	spies.step()
	defense.step()
	_meet()
	_topple()
	for w in wars.duplicate():
		if w.has("due") and towns.clock >= w.due:
			WorkerThreadPool.wait_for_task_completion(w.task)
			w.task = -1
			settle(w, w.out[0])


func _train(t: Dictionary) -> void:
	var yard := not _house(t.player, "train").is_empty()
	var slip := not _house(t.player, "ships").is_empty()
	for a: Dictionary in t.war.armies:
		var home := is_home(t.player, a)
		for c: Dictionary in a.cards:
			if c.done < 1.0:
				var ship: bool = kinds[c.kind].has("ship")
				if slip if ship else yard:
					# One gang at a time, and one ship.
					if ship:
						slip = false
					else:
						yard = false
					c.done = minf(c.done + WGTowns.STEP * towns.boon(t.player, "train") * towns.tempo(t.player, "gangs") / float(kind_of(c).seconds), 1.0)
					if c.done >= 1.0:
						happened.emit(t.player, "trained", a.id)
			elif home and c.left < 1.0:
				c.left = minf(c.left + WGTowns.STEP * towns.boon(t.player, "heal") * towns.gift(t.player, "heal") / float(rules.heal_seconds), 1.0)
	research.step(t)
	if not guild.exists() and not t.war.studies.is_empty() and t.war.armies.size() < most_armies(t.player):
		_add_army(t)


func _march(t: Dictionary, a: Dictionary) -> void:
	a.was = a.at
	if a.has("held"):
		a.goes = ""
	towns._rise(a)
	if a.busy >= 0:
		return
	var drag := defense.drag(t, a)
	if drag <= 0.0:
		if not a.has("held") and not a.path.is_empty():
			# Back on its feet, or into the air again.
			_set_out(t, a)
		return
	if a.job.do in ["hunt", "storm", "rob", "catch"]:
		a.wait -= WGTowns.STEP
		if a.wait <= 0.0 and (a.job.do in ["hunt", "catch"] or a.path.is_empty()):
			_set_out(t, a)
	if a.path.is_empty():
		return
	var m := _world.cell_meters()
	var ship := ships.of(a) if a.has("legs") and not a.has("afoot") else {}
	var reach := drag * float(towns.rules.walk) * float(rules.pace) * (ships.pace(a, ship) if ship else ships.stride(t, a)) * towns.boon(t.player, "march") * towns.makes.gain(t.player, "tool", "march") * (1.35 if a.runs else 1.0) * (1.0 if ship else march_pace(a)) * WGTowns.STEP / m
	if not a.runs:
		for p in _posts:
			if p.slow > 0.0 and p.player != t.player and p.home == ships.ground(t, a) and not a.get("goes", "") in ["fly", "dig"] and p.at.distance_to(a.at) * m < p.slow_reach:
				reach *= p.slow
				break
	while reach > 0.0 and not a.path.is_empty():
		var way: Vector2 = a.path[0] - a.at
		var far := way.length()
		if far > 0.0001:
			a.yaw = atan2(-way.x, -way.y)
		if far <= reach:
			a.at = a.path[0]
			a.path.remove_at(0)
			reach -= far
			if a.path.is_empty() and a.get("legs", []):
				_sail(t, a, a.legs)
		else:
			a.at += way / far * reach
			reach = 0.0
	a.gone += a.was.distance_to(a.at) * m
	if a.path.is_empty():
		a.erase("legs")
		a.erase("afoot")
	if a.path.is_empty() and a.job.do == "home":
		a.runs = false
		if not a.cards.is_empty():
			happened.emit(t.player, "home", a.id)
	if not a.known and a.job.has("player") and towns.owner_at(a.at, ships.ground(t, a)) == a.job.player:
		a.known = true
		towns.clash.emit(a.job.player, t.player, "army", a.at)


## How fast an army marches because of what it rides or drags along. The slowest gang sets the pace.
func march_pace(a: Dictionary) -> float:
	var out := INF
	for c: Dictionary in fit(a):
		out = minf(out, float(kind_of(c).get("march", 1.0)))
	return out if out < INF else 1.0


# --- Barrages ------------------------------------------------------------------------------

## The gangs of an army that can shell a town from afar.
func mortars(a: Dictionary) -> Array:
	return fit(a).filter(func(c): return kind_of(c).get("shells", false))


## Where a barrage stands: on the way to the hearth, as far away as a star flies.
func _battery(t: Dictionary, a: Dictionary, them: int) -> Vector2:
	var home: Vector2 = towns.hearth(them).at
	var way: Vector2 = a.at - home
	var m := _world.cell_meters()
	var reach := float(rules.shell.reach) * 0.92
	for ring in 5:
		for k in 16:
			var spot := home + way.rotated((k / 2 + k % 2) * (1 if k % 2 else -1) * 0.2).normalized() * reach * (1.0 - ring * 0.1) / m
			if towns._stands(t.home, spot) and not towns.march(t.player, a.at, spot).is_empty():
				return spot
	return Vector2.INF


## An army in its place sends one star after the other, and goes home when it has none left.
func _bombard(t: Dictionary, a: Dictionary) -> void:
	if a.busy >= 0 or a.job.do != "shell" or not a.path.is_empty():
		return
	var them := towns.towns[a.job.player]
	var some := mortars(a)
	var far: float = a.at.distance_to(towns.hearth(them.player).at) * _world.cell_meters()
	if some.is_empty() or far > float(rules.shell.reach):
		order(t.player, a.id, {"home": true})
		return
	if not a.job.has("left"):
		a.job.left = int(rules.shell.shells) * some.size()
		a.job.wait = 4.0
		happened.emit(t.player, "barrage", a.id)
		happened.emit(them.player, "shells", t.player)
		_strike_back(them, t.player, a)
	a.job.wait -= WGTowns.STEP
	if a.job.wait > 0.0:
		return
	var targets: Array = them.buildings.slice(1).filter(func(b): return not b.get("ruin", false) and not towns.kinds[b.kind].get("works", "") in ["trench", "mine"] and not shells.any(func(s): return s.them == them.player and s.id == b.id))
	if a.job.left <= 0 or targets.is_empty():
		t.war.rest = maxf(t.war.rest, float(rules.rest_seconds))
		order(t.player, a.id, {"home": true})
		return
	a.job.left -= 1
	a.job.wait = float(rules.shell.every) / some.size()
	var one: Dictionary = targets[int(WGHash.unit(int(round(towns.clock / WGTowns.STEP)), 9401, t.player, a.id) * targets.size())]
	shells.append({"player": t.player, "from": a.at, "to": one.at, "them": them.player, "id": one.id, "born": towns.clock, "due": towns.clock + float(rules.shell.flight)})


func _fall() -> void:
	for s in shells.duplicate():
		if towns.clock < s.due:
			continue
		shells.erase(s)
		if s.them >= towns.towns.size():
			continue
		var b := towns.building(s.them, s.id)
		if not b.is_empty() and not b.get("ruin", false):
			towns.makes.wreck(s.them, b, "shelled")


## A nation that runs itself does not wait until the last roof is gone.
func _strike_back(them: Dictionary, player: int, a: Dictionary) -> void:
	if not them.auto:
		return
	for o: Dictionary in them.war.armies:
		if is_home(them.player, o) and strength(o) > 0.5 and order(them.player, o.id, {"player": player, "army": a.id}) == "":
			return


# --- Battles -------------------------------------------------------------------------------

## Looks for armies that run into each other, and for those who have reached what they came for.
func _meet() -> void:
	var out: Array[Array] = []
	for t in towns.towns:
		for a: Dictionary in t.war.armies:
			if a.busy < 0 and not a.runs and not (a.job.do == "home" and a.path.is_empty()) and not fit(a).is_empty() and not away(t, a):
				out.append([t, a])
	var m := _world.cell_meters()
	for i in out.size():
		for j in range(i + 1, out.size()):
			var a: Dictionary = out[i][1]
			var b: Dictionary = out[j][1]
			if out[i][0].player == out[j][0].player or ships.ground(out[i][0], a) != ships.ground(out[j][0], b) or a.busy >= 0 or b.busy >= 0 or a.at.distance_to(b.at) * m > MEET:
				continue
			# Whoever walks attacks whoever stands.
			var first := i if not a.path.is_empty() or b.path.is_empty() else j
			var attacker: Array = out[first]
			var defender: Array = out[j if first == i else i]
			var spot: Vector2 = (a.at + b.at) * 0.5
			# Whoever is stopped on the way to a town they want to storm fights for that town.
			var storm := 0
			for k in 2:
				var s: Array = attacker if k == 0 else defender
				var o: Array = defender if k == 0 else attacker
				if storm == 0 and s[1].job.do == "storm" and s[1].job.player == o[0].player and ships.ground(s[0], s[1]) == o[0].home and s[1].at.distance_to(_stormed(s[1].job).at) * m < defense.front(o[0].player, _stormed(s[1].job).at, s[1].at) + SORTIE:
					_storm(s, o)
					storm = 1
			if storm:
				continue
			var c := _crystal_near(spot, 260.0, ships.ground(out[i][0], a))
			if c:
				_declare("bogarite", attacker, defender, Vector2(c.pos) + Vector2(0.5, 0.5), {"crystal": c.id})
			else:
				_declare("kingdom", attacker, defender, spot, {})
	for one in out:
		var a: Dictionary = one[1]
		if a.busy >= 0 or not a.job.has("player") or a.job.do == "hunt":
			continue
		var them := towns.towns[a.job.player]
		if a.job.do == "storm" and ships.ground(one[0], a) == them.home and _at_the_gates(a):
			_storm(one, [them, _defender(them, _stormed(a.job).at)])
		elif a.job.do == "raze" and a.path.is_empty():
			# Whoever is close by comes to stop them.
			var b := towns.building(a.job.player, a.job.id)
			var d := _defender(them, a.at) if b and b.at.distance_to(a.at) * m < WGTowns.HANDS else {}
			if d:
				_declare("kingdom", one, [them, d], a.at, {})
		elif a.job.do == "rob" and a.path.is_empty() and a.at.distance_to(_goal(one[0], a, a.job)) * m < MEET:
			_declare("ambush", one, [them, _defender(them, a.at)], a.at, {"building": a.job.id})


## Whether an army that storms a town has reached its defenses, or its hearth if there are none.
func _at_the_gates(a: Dictionary) -> bool:
	var heart: Vector2 = _stormed(a.job).at
	var far: float = a.at.distance_to(heart) * _world.cell_meters()
	return far < MEET or far < float(defense.rules.get("siege", 0.0)) + 100.0 and far < defense.front(a.job.player, heart, a.at)


func _storm(attacker: Array, defender: Array) -> void:
	var heart := _stormed(attacker[1].job)
	_declare("town", attacker, defender, heart.at, {} if heart == defender[0].buildings[0] else {"city": heart.id})


## Over water or rock, where nobody can fight: in the air, swimming, climbing, in a tunnel or on a raft.
func away(t: Dictionary, a: Dictionary) -> bool:
	if a.has("afoot"):
		return a.goes in ["fly", "dig"] or not towns._stands(ships.ground(t, a), a.at)
	if a.has("legs"):
		return a.goes in ["fly", "dig"] or not a.legs.is_empty() or not towns._stands(ships.ground(t, a), a.at)
	return afloat(t, a) or not a.path.is_empty() and not towns.nature(t.player).get("ways", []).is_empty() and not towns._stands(t.home, a.at)


## On a raft.
func afloat(t: Dictionary, a: Dictionary) -> bool:
	if a.get("goes", "") != "" or towns.nature(t.player).get("ways", []).has("sea"):
		return false
	return t.home == "land" and not a.path.is_empty() and towns._stands("raft", a.at) and not towns._stands("land", a.at)


func _crystal_near(at: Vector2, meters: float, home: String) -> Dictionary:
	for c in _world.crystals:
		if c.layer == WGWorld.layer_of(home) and at.distance_to(Vector2(c.pos) + Vector2(0.5, 0.5)) * _world.cell_meters() < meters:
			return c
	return {}


## The strongest army of a nation at home or close to a place, or {}.
func _defender(t: Dictionary, at: Vector2) -> Dictionary:
	var best := {}
	var most := 0.0
	for a: Dictionary in t.war.armies:
		var near: bool = a.at.distance_to(at) * _world.cell_meters() < AT_HOME and not a.has("on")
		if a.busy >= 0 or a.runs or not near:
			continue
		var much := strength(a) * fit(a).size()
		if much > most:
			most = much
			best = a
	return best


func _declare(type: String, attacker: Array, defender: Array, at: Vector2, prize: Dictionary) -> void:
	var t: Dictionary = attacker[0]
	var a: Dictionary = attacker[1]
	var b: Dictionary = defender[1]
	var id := int(t.war.next)
	t.war.next += 1
	var come: Vector2 = a.at - at
	if come.length() * _world.cell_meters() < 20.0:
		come = towns.hearth(t.player).at - at
	var ours := _allies(t, a, a.at, at, type)
	var theirs := _allies(defender[0], b, b.at if b and type != "town" else at, at, type) if type != "ambush" or b else []
	var war := {"id": id * 100 + t.player, "type": type, "seed": WGHash.combine(int(round(towns.clock / WGTowns.STEP)), t.player, id), "at": at, "come": come, "prize": prize, "home": ships.ground(t, a),
		"sides": [{"player": t.player, "army": a.id, "allies": ours.map(func(o): return o.id)}, {"player": defender[0].player, "army": b.get("id", -1), "allies": theirs.map(func(o): return o.id)}]}
	for one in [a, b] + ours + theirs:
		if one:
			one.busy = war.id
			one.path = PackedVector2Array()
			one.erase("legs")
			one.erase("afoot")
			one.was = one.at
	wars.append(war)
	towns.trade.quarrel(t.player, defender[0].player)
	if t.auto and defender[0].auto:
		war.due = towns.clock + FAR_BATTLE
		war.out = [null]
		# Kept, so that whoever watches it sees the same battle.
		war.setup = setup_of(war)
		war.land = _land_of(war)
		war.task = WorkerThreadPool.add_task(_fight_far.bind(war.out, war.setup, war.land, _world, _tables))
	else:
		battle_due.emit(war)


## The other armies of a nation that are close enough to fight along: those near a place, and those on their way to storm the
## same town.
func _allies(t: Dictionary, first: Dictionary, near: Vector2, at: Vector2, type: String) -> Array:
	var m := _world.cell_meters()
	var meters := float(rules.join) if type != "town" or first.get("job", {}).get("do", "") == "storm" else AT_HOME
	return t.war.armies.filter(func(o):
		if o == first or o.busy >= 0 or o.runs or fit(o).is_empty() or strength(o) < 0.2 or first and ships.ground(t, o) != ships.ground(t, first) or away(t, o):
			return false
		var same: bool = first and first.job.do == "storm" and o.job.do == "storm" and o.job == first.job
		return minf(o.at.distance_to(near), o.at.distance_to(at)) * m < (float(rules.join_storm) if same else meters))


## The battle of a war, ready to be shown and played. It has its field.
func begin(war: Dictionary) -> WGBattle:
	_turn.lock()
	var b := _make(war.setup if war.has("setup") else setup_of(war), war.land if war.has("land") else _land_of(war), _world, _tables)
	_turn.unlock()
	return b


## Battles of a nation that go on without the player right now, and can still be watched.
func far_battles(player: int) -> Array[Dictionary]:
	return wars.filter(func(w): return w.has("due") and w.sides.any(func(s): return s.player == player))


## Somebody wants to see a battle that was going on without them. It is not settled by itself any more: that is up to
## whoever shows it. Returns false if it is over already.
func watch(war: Dictionary) -> bool:
	if not war in wars or not war.has("due"):
		return false
	war.erase("due")
	war.watched = true
	return true


## What WGBattle needs to know of a war.
func setup_of(war: Dictionary) -> Dictionary:
	var sides := []
	for s: Dictionary in war.sides:
		var a := army(s.player, s.army) if s.army >= 0 else {}
		var arms := towns.makes.boon(s.player, war.get("at", Vector2(-1, -1))) if _home_of(war) == "land" else towns.makes.boon(s.player, Vector2(-1, -1))
		var own: Dictionary = towns.nature(s.player).get("fight", {})
		arms = _gifts(_gifts(arms, own), towns.towns[s.player].war.gains.get("gang", {}))
		var lead := guild.lead(a)
		if lead and own:
			lead.boon = _gifts(lead.boon, own)
		var one := {"player": s.player, "army": s.army, "age": ages[mini(towns.age_of(s.player), ages.size() - 1)] if ages else age, "auto": towns.towns[s.player].auto, "talk": talk(s.player), "lead": lead, "ways": towns.nature(s.player).get("ways", []),
			"arms": towns.makes.of(s.player).weapon.duplicate(true) if towns.makes.exists() else {},
			"gangs": fit(a).map(func(c): return _gang(s.player, c, arms, war.get("at", Vector2(-1, -1)))) if a else []}
		one.allies = []
		for id: int in s.get("allies", []):
			var more := army(s.player, id)
			var chief := guild.lead(more)
			if chief and own:
				chief.boon = _gifts(chief.boon, own)
			one.allies.append({"army": id, "lead": chief, "gangs": fit(more).map(func(c): return _gang(s.player, c, arms, war.get("at", Vector2(-1, -1))))})
		if war.type == "town" and s == war.sides[1]:
			# The larger the town, the more of its people pick up a club.
			one.mobs = clampi(towns.towns[s.player].folk.size() / int(rules.folk_mob), 1, int(rules.most_mobs))
		sides.append(one)
	return {"type": war.type, "seed": war.seed, "sides": sides, "age": {} if ages else age}


## The ground a war is fought on.
func _home_of(war: Dictionary) -> String:
	return war.get("home", towns.towns[war.sides[0].player].home)


## A card as WGBattle wants it.
func _gang(player: int, c: Dictionary, arms: Dictionary, at: Vector2) -> Dictionary:
	var out := {"kind": c.kind, "card": c.id, "left": c.left}
	if c.get("body", "") != "" and towns.makes:
		out.rig = towns.makes.rig(player, c.body, towns.makes.grounds_at(at) if towns.towns[player].home == "land" else PackedStringArray())
		if kinds[c.kind].rides == "siege":
			# A sharper club doesn't throw a stone any further.
			arms = arms.duplicate()
			for what: String in arms.keys():
				if not what in WGMakes.CREW:
					arms.erase(what)
	out.boon = _gifts(perks.get(c.get("item", ""), {}), arms)
	return out


## What a rare item and the weapons of a nation do for a gang together.
static func _gifts(item: Dictionary, arms: Dictionary) -> Dictionary:
	var out := item.duplicate()
	for what: String in arms:
		out[what] = float(out.get(what, 1.0)) * float(arms[what])
	return out


func _land_of(war: Dictionary) -> Dictionary:
	var some := []
	for t in towns.towns:
		if t.home != _home_of(war):
			continue
		for b: Dictionary in t.buildings:
			if b.done >= 1.0 and b.at.distance_to(war.at) * _world.cell_meters() < WGBattleField.LARGEST and not towns.kinds[b.kind].has("works"):
				some.append({"kind": b.kind, "at": b.at, "turn": b.turn, "radius": float(towns.kinds[b.kind].radius), "player": t.player,
					"habit": towns.style(t.player), "crop": towns.crop(t.player, b.at), "age": towns.age_of(t.player), "base": towns.makes.base(t.player, "home").get("id", "")})
	return {"at": war.at, "come": war.come, "home": _home_of(war), "buildings": some, "more": defense.on_field(war),
		"mound": float(_tables.battle.types[war.type].get("mound", 0.0))}


static func _make(setup: Dictionary, land: Dictionary, world: WGWorld, tables: WGTables) -> WGBattle:
	return WGBattle.new(setup, WGBattleField.cut(world, land.at, land.home, land.come, land.buildings, land.mound, land.get("more", {})), tables)


## Battles far away are fought one after the other. Godot 4.8 can crash when two threads run the same new code.
static func _fight_far(out: Array, setup: Dictionary, land: Dictionary, world: WGWorld, tables: WGTables) -> void:
	_turn.lock()
	var b := _make(setup, land, world, tables)
	b.play_out()
	out[0] = b.result()
	_turn.unlock()


## Settles a war with the result() of its battle: who is lost, who runs home, and who gets what.
func settle(war: Dictionary, result: Dictionary) -> Dictionary:
	wars.erase(war)
	if war.get("task", -1) >= 0:
		WorkerThreadPool.wait_for_task_completion(war.task)
		war.task = -1
	var report := {"war": war, "winner": result.winner, "loot": {}, "lost": [[], []], "best": {}, "fallen": [[], []], "fates": result.fates}
	for i in 2:
		var s: Dictionary = war.sides[i]
		var t := towns.towns[s.player]
		for id: int in [s.army] + s.get("allies", []):
			var a := army(s.player, id) if id >= 0 else {}
			if not a.is_empty():
				_come_back(war, result, i, t, a, report)
	if result.winner >= 0:
		# Whoever loses leaves the bogarite behind.
		for a in _side(war, 1 - result.winner):
			_pack(war, result.winner, float(a.get("sack", 0.0)))
			a.erase("sack")
	defense.after(result)
	if result.winner >= 0:
		_share_out(war, result.winner, report)
	battle_over.emit(report)
	for s: Dictionary in war.sides:
		guild.tidy(towns.towns[s.player])
	return report


## All armies that fought on a side, the one the battle is about first.
func _side(war: Dictionary, i: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var s: Dictionary = war.sides[i]
	for id: int in [s.army] + s.get("allies", []):
		var a := army(s.player, id) if id >= 0 else {}
		if not a.is_empty():
			out.append(a)
	return out


## Shares bogarite out among the armies of a side that still have somebody to carry it. Returns how much fits.
func _pack(war: Dictionary, i: int, amount: float) -> float:
	var left := amount
	for a in _side(war, i):
		if left > 0.0 and not a.cards.is_empty():
			left -= works.stow(a, left)
	return amount - left


## What a battle did to one of the armies in it.
func _come_back(war: Dictionary, result: Dictionary, i: int, t: Dictionary, a: Dictionary, report: Dictionary) -> void:
	a.busy = -1
	for f: Dictionary in result.fates:
		var c := _card(a, f.card) if f.side == i else {}
		if c.is_empty():
			continue
		c.kills += int(f.kills)
		if f.out == "dead":
			a.cards.erase(c)
			report.lost[i].append(c.kind)
			report.fallen[i].append(c)
			happened.emit(t.player, "lost", a.id)
			continue
		c.left = clampf(f.left, 0.15, 1.0)
		c.won += int(result.winner == i)
		if result.best.get("card", -1) == c.id and result.best.side == i:
			report.best = {"side": i, "kind": c.kind, "kills": f.kills}
	guild.fought(a, result.winner == i, int(result.leads[i].get(a.id, 0)) if result.has("leads") else int(result.get("chiefs", [0, 0])[i]))
	# Winners of a hill or an open field keep it. Everybody else goes home.
	var stays: bool = result.winner == i and war.type in ["kingdom", "bogarite"] and strength(a) > 0.35 and not a.job.do == "home"
	if stays and war.type == "bogarite":
		a.job = {"do": "hold", "crystal": war.prize.crystal}
	if not stays and a.job != {"do": "home"}:
		a.job = {"do": "home"}
	a.runs = not stays and a.at.distance_to(_rally(t, a)) * _world.cell_meters() > 5.0
	_set_out(t, a)
	t.war.rest = maxf(t.war.rest, float(rules.rest_seconds))


func _share_out(war: Dictionary, winner: int, report: Dictionary) -> void:
	var mine := towns.towns[war.sides[winner].player]
	var them := towns.towns[war.sides[1 - winner].player]
	var loot := {}
	match war.type:
		"town":
			if winner == 0:
				if works.exists():
					loot.power = floorf(minf(works.stock(them.player), float(works.rules.town_loot)))
					bogarite.nations[them.player].power -= loot.power
					bogarite.nations[mine.player].power += loot.power
				for good in WGTowns.ALL:
					loot[good] = floorf(minf(them.goods.get(good, 0.0) * float(rules.town_share), float(rules.town_most)))
					them.goods[good] = them.goods.get(good, 0.0) - loot[good]
				if war.prize.has("city"):
					report.captured = capture(them.player, war.prize.city, mine.player)
					var a := army(mine.player, war.sides[0].army)
					if a and report.captured >= 0 and not fit(a).is_empty():
						# They stay to guard it.
						a.base = report.captured
						a.runs = false
						_set_out(mine, a)
		"ambush":
			if winner == 0:
				var b := towns.building(them.player, war.prize.building)
				var some: Dictionary = b.store if b else them.goods
				for good in WGTowns.ALL:
					loot[good] = floorf(minf(some.get(good, 0.0), float(rules.ambush_most)))
					if loot[good] > 0.0:
						some[good] -= loot[good]
				var fell := towns.cut(them.player, war.prize.building, float(rules.get("cut_seconds", 0.0)))
				for good in WGTowns.ALL:
					loot[good] += fell.get(good, 0.0)
				if b and towns.carries_liquid(b):
					var much := minf(float(b.store.get(WGTowns.LIQUID, 0.0)), float(rules.ambush_most))
					b.store[WGTowns.LIQUID] = b.store.get(WGTowns.LIQUID, 0.0) - much
					loot.power = floorf(_pack(war, 0, much + fell.get(WGTowns.LIQUID, 0.0)))
				else:
					# Sledges are never empty.
					loot.food = loot.get("food", 0.0) + float(rules.ambush_least)
		"bogarite":
			if bogarite and works.exists():
				var space := 0.0
				for a in _side(war, winner):
					space += works.sacks() - float(a.get("sack", 0.0)) if not a.cards.is_empty() else 0.0
				loot.power = floorf(_pack(war, winner, bogarite.draw(war.prize.crystal, minf(float(rules.hill_power), space))))
		"kingdom":
			loot.food = floorf(minf(them.goods.food * 0.2, float(rules.field_food)))
			them.goods.food -= loot.food
	for good: String in loot:
		if good in WGTowns.ALL:
			mine.goods[good] = mine.goods.get(good, 0.0) + loot[good]
	report.loot = loot


# --- Land ----------------------------------------------------------------------------------

## Takes note of everything that watches, slows or guards.
func _look_out() -> void:
	_posts.clear()
	var m := _world.cell_meters()
	for t in towns.towns:
		for b: Dictionary in t.buildings:
			var k: Dictionary = towns.kinds[b.kind]
			if b.done >= 1.0 and (k.has("sight") or k.has("slow") or k.has("guard")):
				_posts.append({"player": t.player, "home": t.home, "at": b.at, "sight": float(k.get("sight", 0.0)), "slow": float(k.get("slow", 0.0)),
					"slow_reach": float(k.get("slow_reach", 0.0)), "guard": float(k.get("guard", 0.0)), "guard_reach": float(k.get("guard_reach", 0.0))})
	for p in _posts:
		if p.sight <= 0.0:
			continue
		for t in towns.towns:
			if t.player == p.player:
				continue
			for a: Dictionary in t.war.armies:
				if ships.ground(t, a) == p.home and not is_home(t.player, a) and not a.runs and not fit(a).is_empty() and a.at.distance_to(p.at) * m < p.sight and not a.get("spotted", {}).has(p.player):
					a.get_or_add("spotted", {})[p.player] = true
					towns.clash.emit(p.player, t.player, "sighted", a.at)


## Armies put up what they were told to build where they stand.
func _raise(t: Dictionary) -> void:
	var rows := {}
	for b: Dictionary in t.buildings:
		if b.has("army") and b.done < 1.0 and not rows.has(b.get("row", -1)) and towns._army_at(t.player, b.at, towns.hands_of(b.kind)):
			if b.has("row"):
				# One stretch of a line after the other.
				rows[b.row] = true
			b.done = minf(b.done + WGTowns.STEP * towns.boon(t.player, "build") / float(towns.kinds[b.kind].seconds), 1.0)
			if b.done >= 1.0:
				towns.finish(t, b)


## How long an army needs to pull a building down, in seconds.
func topple_seconds(player: int, b: Dictionary) -> float:
	var out := float(towns.kinds[b.kind].topple)
	for p in _posts:
		if p.guard > 0.0 and p.player == player and p.at.distance_to(b.at) * _world.cell_meters() < p.guard_reach:
			return out * p.guard
	return out


## Armies that have reached what they came to pull down. "fall" of a building goes from 0 to 1.
func _topple() -> void:
	var m := _world.cell_meters()
	for t in towns.towns:
		for a: Dictionary in t.war.armies:
			if a.job.do != "raze" or a.busy >= 0 or a.runs or not a.path.is_empty():
				continue
			var b := towns.building(a.job.player, a.job.id)
			if b.is_empty() or b.at.distance_to(a.at) * m > WGTowns.HANDS:
				_send_home(t, a)
				continue
			if not b.has("fall"):
				towns.clash.emit(a.job.player, t.player, "raze", b.at)
			b.fall = b.get("fall", 0.0) + WGTowns.STEP / topple_seconds(a.job.player, b)
			b.fell = towns.clock
			if b.fall >= 1.0:
				_pull_down(t, a, b)
		for b: Dictionary in t.buildings:
			if b.has("fall") and towns.clock - b.fell > 5.0:
				b.erase("fall")
				b.erase("fell")


func _send_home(t: Dictionary, a: Dictionary) -> void:
	a.job = {"do": "home"}
	_set_out(t, a)


## A building is gone. Half of what it cost goes to whoever pulled it down, and where a totem fell, theirs goes up if the
## land is free now.
func _pull_down(t: Dictionary, a: Dictionary, b: Dictionary) -> void:
	var them := towns.towns[a.job.player]
	towns.leave(them, b.id)
	them.buildings.erase(b)
	_look_out()
	for good: String in towns.kinds[b.kind].cost:
		t.goods[good] = t.goods.get(good, 0.0) + floorf(float(towns.kinds[b.kind].cost[good]) * 0.5)
	towns.clash.emit(them.player, t.player, "toppled", b.at)
	if towns.kinds[b.kind].get("claims", false) and towns.owner_at(b.at, t.home) in [-1, t.player]:
		var mine := towns._add_building(t, b.kind, b.at, 0.3)
		mine.army = true
		a.job = {"do": "stand", "cell": a.at}
		towns.clash.emit(them.player, t.player, "claimed", b.at)
	elif t.auto:
		_send_home(t, a)
	else:
		a.job = {"do": "stand", "cell": a.at}


## A city changes hands, with everything around it. Whoever worked there goes back to their own nation. Returns the number of
## its hearth now, or -1.
func capture(from: int, city: int, by: int) -> int:
	var them := towns.towns[from]
	var t := towns.towns[by]
	var heart := towns.building(from, city)
	if heart.is_empty() or heart == them.buildings[0]:
		return -1
	var some: Array = them.buildings.filter(func(b): return b == heart or b != them.buildings[0] and towns.nearest_hearth(from, b.at) == heart and b.at.distance_to(heart.at) * _world.cell_meters() < 800.0)
	for b: Dictionary in some:
		them.buildings.erase(b)
	for b: Dictionary in some:
		towns.leave(them, b.id)
		b.id = WGTowns.take_id(t)
		for key in ["plot", "army", "fall", "fell", "row"]:
			b.erase(key)
		t.buildings.append(b)
	for v: Dictionary in them.folk:
		if v.phase != "held":
			towns._begin(them, v)
	_look_out()
	towns.clash.emit(from, by, "captured", heart.at)
	return heart.id


# --- Nations that run themselves -----------------------------------------------------------

## What a nation that runs itself is like: when it attacks first ("after"), how long it rests ("rest"), and how
## often it is after camps and crystals instead of the hearth ("robs"). Empty for the usual kind.
func temper(player: int) -> Dictionary:
	var ids: Array = _world.config.tempers
	for one: Dictionary in rules.get("tempers", []):
		if player < ids.size() and one.id == ids[player]:
			return one
	return {}


func _think(t: Dictionary) -> void:
	var p: int = t.player
	if t.buildings.any(func(b): return b.done < 1.0 and not b.get("ruin", false)):
		return
	research.think(t)
	for a: Dictionary in t.war.armies:
		# Nobody sits on a crystal forever.
		if a.job.do == "hold" and a.path.is_empty() and a.busy < 0:
			a.sat = a.get("sat", 0.0) + THINK
			if a.sat > float(rules.get("sit_seconds", 240)):
				a.sat = 0.0
				order(p, a.id, {"home": true})
	var soldiers := 0
	for a: Dictionary in t.war.armies:
		soldiers += a.cards.size()
	if _house(p, "train").is_empty():
		return
	var plan: Array = plans[p % plans.size()].gangs
	_make_room(t)
	# With as many gangs as it should have, it makes do with those.
	var enough := towns.enough(p, "gangs")
	var full := not enough
	for a: Dictionary in t.war.armies:
		if not is_home(p, a) or (enough and not a.chief.is_empty()):
			continue
		if guild.exists() and a.chief.is_empty() and not guild.pick(p, a.id):
			full = false
			break
		var next := _next_card(p, a, plan)
		if next != "":
			var cost: Dictionary = unit(p, next).cost
			if soldiers < t.folk.size() / 2 and towns.can_spare(p, cost, 1.7) and recruit(p, a.id, next) == "":
				return
			# The first army comes before the second.
			full = false
			break
	if full and guild.exists() and soldiers < t.folk.size() / 2 and guild.raise(p, guild.best(p)) == "":
		# Every city gets an army of its own before the first one gets two.
		var hearts := towns.hearths(p)
		for h: Dictionary in hearts:
			if not t.war.armies.slice(0, -1).any(func(a): return base_of(p, a) == h):
				t.war.armies[-1].base = h.id
				_set_out(t, t.war.armies[-1])
				break
	if _defend(t) or _claim(t):
		return
	if towns.clock < float(rules.attack_after) * float(temper(p).get("after", 1.0)) or t.war.rest > 0.0 or _out(t) >= towns.hearths(p).size():
		return
	for a: Dictionary in t.war.armies:
		if is_home(p, a) and fit(a).size() == a.cards.size() and not a.cards.is_empty() and (_next_card(p, a, plan) == "" or enough and a.cards.size() > 1) and strength(a) > 0.8:
			_go_to_war(t, a)
			if a.job.do == "storm":
				_follow(t, a)
			return


## Others go along to storm a town, except for one that stays to guard the hearth if there are three or more.
func _follow(t: Dictionary, first: Dictionary) -> void:
	var some: Array = t.war.armies.filter(func(o): return o != first and is_home(t.player, o) and fit(o).size() >= 2 and strength(o) > 0.7 and base_of(t.player, o) == base_of(t.player, first))
	if t.war.armies.size() > 2:
		some.pop_back()
	for o: Dictionary in some:
		order(t.player, o.id, {"player": first.job.player, "town": true, "city": first.job.id})


## An army that was full before there was a shipyard sends somebody home to make room for a warship.
func _make_room(t: Dictionary) -> void:
	var p: int = t.player
	var ship := ships.kind_of(p)
	if ship == "" or house_refusal(p, ship) != "" or not towns.can_spare(p, kinds[ship].cost, 1.2) or t.war.armies.any(func(a): return ships.has(a)):
		return
	for a: Dictionary in t.war.armies:
		if a.get("n", 0) == 0 or not is_home(p, a) or (guild.exists() and a.chief.is_empty()):
			continue
		while slots(p) - slots_used(a) < int(kinds[ship].slots) and not a.cards.is_empty():
			var last: Array = a.cards.filter(func(c): return not c.has("item"))
			if last.is_empty():
				return
			last.sort_custom(func(x, y): return x.kills < y.kills)
			dismiss(p, a.id, last[0].id)
		recruit(p, a.id, ship)
		return


## Whether computer nations march on somebody else for now. A person gets one visit at a time, and a while of peace after it.
## Whoever is attacked still strikes back.
func leaves_alone(player: int) -> bool:
	if not towns.is_played(player):
		return false
	return towns.clock < maxf(float(rules.get("visit_after", 0)), float(towns.towns[player].war.get("calm", 0.0)))


## A computer nation has set out for somebody. If that is a person, the others wait.
func _visits(player: int) -> void:
	if towns.is_played(player):
		towns.towns[player].war.calm = towns.clock + float(rules.get("calm_seconds", 0))


## How many armies are on their way or in a fight. A nation that runs itself sends out one for every city it has.
func _out(t: Dictionary) -> int:
	return t.war.armies.filter(func(a): return not is_home(t.player, a) and a.job.do != "hold").size()


## The next card of a plan that still fits into an army, or "" if it is full.
func _next_card(player: int, a: Dictionary, plan: Array) -> String:
	var left := slots(player) - slots_used(a)
	var have: Array = a.cards.map(func(c): return c.kind)
	# A warship leads every army but the first, once there is a yard for it.
	var ship := ships.kind_of(player)
	if ship != "" and a.get("n", 0) > 0 and int(kinds[ship].slots) <= left and not ships.has(a) and house_refusal(player, ship) == "":
		return ship
	for kind: String in plan:
		if kind in have:
			have.erase(kind)
		elif kinds[kind].has("rides") and _body(player, kind) == "":
			continue
		elif int(unit(player, kind).slots) <= left:
			# Without the rare goods for it, clubs have to do.
			var cost: Dictionary = unit(player, kind).cost
			return kind if cost.keys().all(func(good): return not good in WGTowns.RARE or towns.towns[player].goods.get(good, 0.0) >= float(cost[good])) else "clubs"
	return ""


## Sends an army after somebody who is pulling something down, or who has been seen on the way to a supply line.
func _defend(t: Dictionary) -> bool:
	for o in towns.towns:
		for foe: Dictionary in o.war.armies:
			var razes: bool = foe.job.do == "raze" and foe.path.is_empty()
			var robs: bool = foe.job.do == "rob" and foe.known
			if o.player == t.player or not (razes or robs) or foe.job.player != t.player or foe.busy >= 0:
				continue
			for a: Dictionary in t.war.armies:
				if is_home(t.player, a) and strength(a) * fit(a).size() >= strength(foe) * fit(foe).size() * 0.8 and order(t.player, a.id, {"player": o.player, "army": foe.id}) == "":
					happened.emit(t.player, "left", a.id)
					return true
	return false


## A nation that runs itself claims deposits: it marches to one, puts a totem there, and pulls down the totem of somebody else
## if there is one. Those it has none of come first. Returns whether an army is busy with that.
func _claim(t: Dictionary) -> bool:
	var p: int = t.player
	var totem := ""
	for kind: String in towns.kinds:
		if towns.kinds[kind].get("claims", false) and towns.kinds[kind].get("field", false):
			totem = kind
	if totem == "" or towns.grounds.is_empty() or towns.clock < float(rules.claim_after) * float(temper(p).get("after", 1.0)):
		return false
	for a: Dictionary in t.war.armies:
		if a.job.do == "stand" and a.path.is_empty() and a.busy < 0:
			var g := towns.ground_near(a.at, t.home, WGTowns.HANDS)
			if g and towns.owner_at(g.at, t.home) == -1:
				if t.buildings.any(func(b): return b.has("army") and b.at.distance_to(a.at) * _world.cell_meters() < WGTowns.HANDS):
					return true
				if towns.lacks(p, totem) == "":
					for i in 24:
						var cell: Vector2 = a.at + Vector2.from_angle(i * 2.4) * (8.0 + i * 3.0) / _world.cell_meters()
						if towns.build(p, totem, cell) == "":
							return true
				elif t.war.rest <= 0.0:
					# They wait for the wood and stone.
					t.war.rest = 30.0
					return true
			if not t.buildings.any(func(b): return b.has("army") and b.done < 1.0):
				_send_home(t, a)
	if t.war.rest > 0.0 or _out(t) >= towns.hearths(p).size():
		return false
	# Every other time it goes to war instead.
	if int(t.war.get("claims", 0)) % 2 == 1 and towns.clock > float(rules.attack_after) * float(temper(p).get("after", 1.0)):
		t.war.claims = t.war.get("claims", 0) + 1
		return false
	var a: Dictionary = {}
	for one: Dictionary in t.war.armies:
		if is_home(p, one) and fit(one).size() >= 2 and strength(one) > 0.7:
			a = one
			break
	if a.is_empty():
		return false
	var best := {}
	var least := INF
	for g in towns.grounds:
		var owner := towns.owner_at(g.at, t.home)
		if g.home != t.home or owner == p:
			continue
		var far: float = a.at.distance_to(g.at) * _world.cell_meters()
		if far > float(rules.claim_far):
			continue
		var target := {"cell": _open_spot(t, g.at, 60.0)}
		if owner >= 0:
			if leaves_alone(owner):
				continue
			var post := _claim_of(owner, g.at)
			if post.is_empty() or towns.clock < float(rules.attack_after) * float(temper(p).get("after", 1.0)):
				continue
			target = {"player": owner, "raze": post.id}
			far *= 1.5
		if towns.grounds.any(func(o): return o.good == g.good and o.home == t.home and towns.owner_at(o.at, t.home) == p):
			far += 3000.0
		if far < least:
			least = far
			best = target
	if best.is_empty() or best.has("cell") and towns.lacks(p, totem) != "":
		return false
	if order(p, a.id, best) != "":
		return false
	if best.has("player"):
		_visits(best.player)
	t.war.claims = t.war.get("claims", 0) + 1
	t.war.rest = float(rules.rest_seconds) * 0.35 * float(temper(p).get("rest", 1.0))
	happened.emit(p, "left", a.id)
	return true


## What an army has to pull down to break the claim of a nation on a place, or {} if a hearth or a home holds it.
func _claim_of(player: int, at: Vector2) -> Dictionary:
	var best := {}
	var least := 1.0
	for b: Dictionary in towns.towns[player].buildings:
		var k: Dictionary = towns.kinds[b.kind]
		var share: float = b.at.distance_to(at) * _world.cell_meters() / float(k.get("border", 1.0))
		if b.done >= 1.0 and share < least:
			least = share
			best = b
	return best if best and can_topple(player, best.id) else {}


## Whether the nations that run themselves leave the supply lines of a nation alone for now. Together they come only once in a
## while, however many there are.
func may_rob(player: int) -> bool:
	return towns.clock - float(towns.towns[player].war.get("robbed", -INF)) >= float(rules.get("rob_every", 0.0))


## The supply line that raiders go for: one with bogarite before others, and the longest of those.
func _best_line(player: int, some: Array) -> Dictionary:
	var best: Dictionary = some[0]
	var most := -1.0
	for b: Dictionary in some:
		var worth: float = b.at.distance_to(towns.nearest_hearth(player, b.at).at) + (100000.0 if towns.carries_liquid(b) else 0.0)
		if worth > most:
			most = worth
			best = b
	return best


## Whom an order is aimed at: the nation it names, or whoever controls the node. -1 for nobody.
func _whose(target: Dictionary) -> int:
	return target.get("player", nodes.owner_of(target.crystal) if nodes and target.has("crystal") else -1)


func _go_to_war(t: Dictionary, a: Dictionary) -> void:
	if nodes and nodes.beaten.call(t.player):
		return
	var home: Vector2 = towns.hearth(t.player).at
	var others := towns.towns.filter(func(o): return o.player != t.player and not leaves_alone(o.player) and (not ships.of(a).is_empty() or ships.reaches(t.player, t.home, o.home)))
	# Walls that this army can't get past in good time make a town look further away.
	var far := {}
	for o in others:
		far[o.player] = home.distance_to(o.buildings[0].at) * defense.dread(t.player, a, o.player) * (1.0 if o.home == t.home or not ships.of(a).is_empty() else 1.5)
	others.sort_custom(func(x, y): return far[x.player] < far[y.player])
	var roll := WGHash.unit(t.player, 9301, int(towns.clock))
	t.war.rest = float(rules.rest_seconds) * float(temper(t.player).get("rest", 1.0))
	var grudge := _whose(grudges.get(t.player, {}))
	if grudges.has(t.player) and roll < 0.75 and (grudge < 0 or not leaves_alone(grudge)) and order(t.player, a.id, grudges[t.player]) == "":
		if grudge >= 0:
			_visits(grudge)
		happened.emit(t.player, "left", a.id)
		return
	# From 0 to the first number it robs a camp, from the second one up it takes a crystal.
	var robs := float(temper(t.player).get("robs", 0.65))
	for o in others.slice(0, 2):
		var target := {"player": o.player, "town": true}
		if not mortars(a).is_empty() and WGHash.unit(t.player, 9302, int(towns.clock)) < 0.6 and order(t.player, a.id, {"player": o.player, "shell": true}) == "":
			_visits(o.player)
			happened.emit(t.player, "left", a.id)
			return
		var cities := towns.hearths(o.player)
		cities.sort_custom(func(x, y): return a.at.distance_squared_to(x.at) < a.at.distance_squared_to(y.at))
		if cities[0] != o.buildings[0]:
			target.city = cities[0].id
		var camps: Array = o.buildings.filter(func(b): return b.done >= 1.0 and towns.kinds[b.kind].get("line", false))
		if roll < robs - 0.3 and not camps.is_empty() and may_rob(o.player):
			target = {"player": o.player, "camp": _best_line(o.player, camps).id}
			if order(t.player, a.id, target) == "":
				towns.towns[o.player].war.robbed = towns.clock
				_visits(o.player)
				happened.emit(t.player, "left", a.id)
				return
			target = {"player": o.player, "town": true}
		elif roll > 1.35 - robs:
			var best := {}
			for c in _world.crystals:
				var spot := Vector2(c.pos)
				if c.layer == WGWorld.layer_of(t.home) and c.kind == "wild" and (best.is_empty() or home.distance_to(spot) < home.distance_to(Vector2(best.pos))):
					best = c
			var next := nodes.wanted(t.player) if nodes else -1
			if next >= 0:
				target = {"crystal": next}
			elif best and not nodes:
				target = {"crystal": best.id}
		var whose := _whose(target)
		if order(t.player, a.id, target) == "":
			if whose >= 0:
				_visits(whose)
			happened.emit(t.player, "left", a.id)
			return
