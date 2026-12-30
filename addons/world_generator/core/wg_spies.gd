@tool
class_name WGSpies
extends RefCounted
## The one spy of every nation. It has its own slot beside the armies, and nobody else can see it. It walks into
## a town, takes one thing and carries it home, or it stands somewhere and watches.
##
## Being unseen is not the same as being unnoticed. Whatever could notice a spy is in marks(): true sight, noses,
## webs, snow and so on. A spy that somebody has noticed can't take anything. It runs home from an army that comes
## after it, and an army that gets hold of it catches it. There is no fight.
##
## WGArmies makes it and moves its time. What it knows lives in the "spy" entry of a nation's "war", so it is
## saved with the towns. Nothing is rolled by chance: noses depend on the wind and sharp eyes on when they blink,
## and all of it only depends on the time.

## Something about spies, for player. what is "trained", "taking" (the spy of player begins to look for something
## in the town of them), "stole" (it has item), "home" (item is safely home), "watching", "noticed" (them have
## noticed the spy of player, item says how), "caught" (them caught the spy of player), "empty" (it came home with
## nothing). For the other side: "spotted" (player noticed a spy of them, item says how), "gone" (item was stolen
## from player), "got" (player caught a spy of them). at is the place in cells.
signal told(player: int, what: String, them: int, item: String, at: Vector2)

## What can give a spy away.
const MARKS := {"eyes": "true sight", "nose": "its scent", "web": "the webs", "steps": "its footsteps", "snow": "tracks in the snow", "beasts": "the beasts", "spy": "another spy"}
const THINK := 4.0

var rules := {}
## Rare items with an owner. The same list as in WGCampaign, or empty.
var owned: Array[Dictionary] = []
var towns: WGTowns
var armies: WGArmies:
	get: return _armies.get_ref()

# Weak, because the armies hold on to this.
var _armies: WeakRef
var _world: WGWorld
var _snow := {}


func _init(of: WGArmies, tables: WGTables) -> void:
	_armies = weakref(of)
	towns = of.towns
	rules = tables.spy
	use(towns._world)
	for t in towns.towns:
		if not t.war.has("spy"):
			settle_in(t)


func settle_in(t: Dictionary) -> void:
	t.war.spy = {}
	t.war.spy_rest = 0.0


func use(world: WGWorld) -> void:
	_world = world
	_snow.clear()
	for i in world.biomes.size():
		if world.biomes[i].id in rules.get("snow", []):
			_snow[i] = true


## False when the tables have no spy.
func exists() -> bool:
	return not rules.is_empty()


## The spy of a nation, or {}: { done (0 to 1, training), at, was, yaw, gone, path, job, phase ("home", "go", "take",
## "watch" or "back"), wait, item (what it carries), of (whose that was), seen (seconds left, by who noticed it),
## how }.
func spy(player: int) -> Dictionary:
	return towns.towns[player].war.get("spy", {})


func fit(player: int) -> bool:
	return spy(player).get("done", 0.0) >= 1.0


func place_of(s: Dictionary) -> Vector2:
	return s.was.lerp(s.at, clampf(towns._left / WGTowns.STEP, 0.0, 1.0))


## Whether a nation can see the spy of another one now.
func seen_by(who: int, player: int) -> bool:
	return who == player or spy(player).get("seen", {}).has(who)


## Whether the spy of a nation is watching another one, so the player knows what they have and where they go.
func watches(player: int, them: int) -> bool:
	var s := spy(player)
	return s.get("phase", "") in ["watch", "take"] and s.job.get("player", -1) == them


# --- Orders --------------------------------------------------------------------------------

## Why a nation can't train a spy, or "".
func train_refusal(player: int) -> String:
	if not exists():
		return "Unavailable."
	if armies._house(player, "train").is_empty():
		return "Requires a Training Ground."
	if not spy(player).is_empty():
		return "You can have only one spy."
	var short := armies.lacks(player, rules.cost)
	if short != "":
		return short
	if towns.towns[player].folk.size() <= int(armies.rules.keep_folk) or armies._volunteer(player).is_empty():
		return "Not enough goblins in your town."
	return ""


## Turns a goblin of the town into the spy. Returns why not, or "".
func train(player: int) -> String:
	var why := train_refusal(player)
	if why != "":
		return why
	var t := towns.towns[player]
	armies._pay(player, rules.cost)
	var v := armies._volunteer(player)
	t.folk.erase(v)
	var at := _den(t)
	t.war.spy = {"done": 0.0, "at": at, "was": at, "yaw": 0.0, "gone": 0.0, "path": PackedVector2Array(), "job": {"do": "home"}, "phase": "home", "wait": 0.0,
		"item": "", "load": {}, "of": -1, "seen": {}, "how": "", "who": v.who}
	return ""


## Lets the spy be a villager again. Returns why not, or "".
func dismiss(player: int) -> String:
	var s := spy(player)
	if s.is_empty():
		return "No spy there."
	if s.phase != "home":
		return "The spy is not at home."
	var t := towns.towns[player]
	t.war.spy = {}
	towns._add_villager(t, t.folk.size(), s.get("who", {}))
	return ""


## Why a spy can't be sent somewhere, or "".
func order_refusal(player: int, target: Dictionary) -> String:
	var s := spy(player)
	if s.is_empty():
		return "No spy there."
	if s.done < 1.0:
		return "Still in training."
	if target.get("home", false):
		return ""
	if carries(s):
		return "The spy must bring its loot home first."
	var t := towns.towns[player]
	if target.has("steal"):
		if target.steal == player:
			return "The spy is already home."
		if towns.towns[target.steal].home != t.home:
			return "This spy can't reach that nation."
	elif not towns._stands(t.home, target.cell):
		return "The spy can't stand there."
	return "No path to that place." if towns.march(player, s.at, _goal(t, _job(target, t.home))).is_empty() else ""


## Sends the spy somewhere. target is { home: true }, { steal: player } to take one thing from their town, or
## { cell } to stand there and watch. Returns why not, or "".
func order(player: int, target: Dictionary) -> String:
	var why := order_refusal(player, target)
	if why == "":
		var s := spy(player)
		s.job = _job(target, towns.towns[player].home)
		_set_out(towns.towns[player], s)
	return why


static func carries(s: Dictionary) -> bool:
	return s.get("item", "") != "" or not s.get("load", {}).is_empty()


func _job(target: Dictionary, home: String) -> Dictionary:
	if target.has("steal"):
		return {"do": "steal", "player": target.steal}
	if target.has("cell"):
		return {"do": "watch", "cell": target.cell, "player": towns.owner_at(target.cell, home)}
	return {"do": "home"}


func _den(t: Dictionary) -> Vector2:
	return towns._beside(t, {"at": towns.hearth(t.player).at, "radius": 44.0}, 5)


func _goal(t: Dictionary, job: Dictionary) -> Vector2:
	match job.do:
		"steal":
			# On the side of the hearth where no army sits.
			var home: Vector2 = towns.hearth(job.player).at
			var best := home
			var most := -1.0
			for i in 8:
				var spot := home + Vector2.from_angle(i * TAU / 8.0 + t.player) * 38.0 / _world.cell_meters()
				if not towns._stands(t.home, spot):
					continue
				var least := 1000.0
				for a: Dictionary in armies.armies(job.player):
					if not armies.fit(a).is_empty():
						least = minf(least, a.at.distance_to(spot))
				if least > most:
					most = least
					best = spot
			return best
		"watch": return job.cell
	return _den(t)


func _set_out(t: Dictionary, s: Dictionary) -> void:
	var goal := _goal(t, s.job)
	var found := towns.set_out(s, towns.march_trip(t.player, s.at, goal))
	s.phase = "back" if s.job.do == "home" else "go"
	s.wait = 0.0
	if not found:
		if s.job.do != "home":
			s.job = {"do": "home"}
			_set_out(t, s)
			return
		# Cut off, such as by a flood. Spies find a way.
		s.at = goal
		s.was = goal
	if s.path.is_empty():
		_arrive(t, s)


# --- Time ----------------------------------------------------------------------------------

func step() -> void:
	if not exists():
		return
	for t in towns.towns:
		var s: Dictionary = t.war.spy
		t.war.spy_rest = maxf(t.war.spy_rest - WGTowns.STEP, 0.0)
		if t.auto and fposmod(towns.clock + t.player * 0.4 + 1.0, THINK) < WGTowns.STEP:
			_think(t)
		if s.is_empty():
			continue
		s.was = s.at
		if s.done < 1.0:
			if not armies._house(t.player, "train").is_empty():
				s.done = minf(s.done + WGTowns.STEP * towns.boon(t.player, "train") / float(rules.seconds), 1.0)
				if s.done >= 1.0:
					_tell(t.player, "trained", -1, "", s.at)
			continue
		if s.phase == "home":
			continue
		_live(t, s)
		_look_out(t, s)


func _live(t: Dictionary, s: Dictionary) -> void:
	var m := _world.cell_meters()
	towns._rise(s)
	var drag := armies.defense.drag(t, s) if armies.defense else 1.0
	if drag <= 0.0:
		s.goes = ""
		if not s.has("held") and not s.path.is_empty():
			_set_out(t, s)
		return
	if not s.path.is_empty():
		var reach := drag * float(towns.rules.walk) * float(rules.pace) * towns.speed(t, s) * WGTowns.STEP / m
		while reach > 0.0 and not s.path.is_empty():
			var way: Vector2 = s.path[0] - s.at
			var far := way.length()
			if far > 0.0001:
				s.yaw = atan2(-way.x, -way.y)
			if far <= reach:
				s.at = s.path[0]
				s.path.remove_at(0)
				reach -= far
			else:
				s.at += way / far * reach
				reach = 0.0
		s.gone += s.was.distance_to(s.at) * m
		if s.path.is_empty():
			_arrive(t, s)
	elif s.phase == "take":
		s.patience -= WGTowns.STEP
		# Nobody takes anything while somebody looks.
		if not s.seen.has(s.job.player):
			s.wait -= WGTowns.STEP
			if s.wait <= 0.0:
				_grab(t, s)
				return
		if s.patience <= 0.0:
			s.job = {"do": "home"}
			_set_out(t, s)


func _arrive(t: Dictionary, s: Dictionary) -> void:
	if s.job.do == "steal":
		s.phase = "take"
		s.wait = float(rules.take_seconds)
		s.patience = float(rules.patience)
		_tell(t.player, "taking", s.job.player, "", s.at)
	elif s.job.do == "watch":
		s.phase = "watch"
		_tell(t.player, "watching", s.job.player, "", s.at)
	else:
		s.phase = "home"
		s.seen = {}
		t.war.spy_rest = float(rules.rest_seconds)
		var what: String = s.item
		if what == "" and s.load.is_empty():
			_tell(t.player, "empty", -1, "", s.at)
			return
		if what != "":
			_hand(what, t.player)
		for good: String in s.load:
			t.goods[good] += s.load[good]
			what = "%d %s" % [s.load[good], good]
		var of: int = s.of
		_drop(s)
		_tell(t.player, "home", of, what, s.at)


# --- Taking --------------------------------------------------------------------------------

## The rare items a spy could take from a nation: what lies in the town, and what gangs at home carry.
func in_reach(player: int) -> Array:
	return owned.filter(func(o):
		if o.player != player:
			return false
		if o.card < 0:
			return true
		return armies.armies(player).any(func(a): return armies.is_home(player, a) and not armies._card(a, o.card).is_empty()))


func _grab(t: Dictionary, s: Dictionary) -> void:
	var them: int = s.job.player
	var some := in_reach(them)
	s.of = them
	var what := ""
	if not some.is_empty():
		var one: Dictionary = some[int(WGHash.unit(t.player, 9501, int(towns.clock)) * some.size())]
		for a: Dictionary in armies.armies(them):
			for c: Dictionary in a.cards:
				if c.get("item", "") == one.id:
					c.erase("item")
		# Nobody has it until it is home.
		one.player = -1
		one.card = -1
		s.item = one.id
		what = one.id
	else:
		# Nothing rare here. One sack of whatever they have most of is better than nothing.
		var goods: Dictionary = towns.towns[them].goods
		var best := "food"
		for good in WGTowns.ALL:
			if goods.get(good, 0.0) > goods[best]:
				best = good
		var much := floorf(minf(goods[best], float(rules.sack)))
		if much > 0.0:
			goods[best] -= much
			s.load = {best: much}
			what = "%d %s" % [much, best]
	s.job = {"do": "home"}
	_set_out(t, s)
	if what != "":
		_tell(t.player, "stole", them, what, s.at)
		_tell(them, "gone", t.player, what, s.at)


func _hand(item: String, player: int) -> void:
	for o in owned:
		if o.id == item:
			o.player = player
			o.card = -1


static func _drop(s: Dictionary) -> void:
	s.item = ""
	s.load = {}
	s.of = -1


## What is still on its way when an island ends comes along on the boat of whoever carries it.
func bring_in() -> void:
	for t in towns.towns:
		var s: Dictionary = t.war.get("spy", {})
		if s.get("item", "") != "":
			_hand(s.item, t.player)
			_drop(s)


# --- Being noticed -------------------------------------------------------------------------

## Whether a nation pays attention now, to its true sight ("eye"), its webs and floors ("web") or its own spy
## ("spy"). Nobody can do that all the time.
func attends(who: int, to: String) -> bool:
	return fposmod(towns.clock + who * 7.0, float(rules[to + "_every"])) < float(rules[to + "_open"])


## Where the wind blows to now, for noses.
func wind() -> Vector2:
	return Vector2.from_angle(WGHash.unit(int(towns.clock / float(rules.wind_seconds)), 9511) * TAU)


## What a nation has that notices spies all the time: some of MARKS.
func senses(player: int) -> PackedStringArray:
	var out: PackedStringArray = []
	var own: String = towns.habits.get(towns.habit(player), {}).get("sense", "")
	if own != "":
		out.append(own)
	if not "eyes" in out and (player in towns.sharp or armies.gained(player, "eyes") > 0):
		out.append("eyes")
	return out


## What gives a spy at a place away to a nation, one of MARKS, or "". walks is whether it moves.
func noticed(who: int, player: int, at: Vector2, walks: bool) -> String:
	var m := _world.cell_meters()
	var t := towns.towns[who]
	if t.home != towns.towns[player].home:
		return ""
	for a: Dictionary in t.war.armies:
		if a.at.distance_to(at) * m < float(rules.beast_reach) and armies.fit(a).any(func(c): return armies.kinds[c.kind].has("animal") or armies.kind_of(c).has("mount")):
			return "beasts"
	var home: Vector2 = towns.hearth(who).at
	# Whoever is hard to see gets closer.
	var hide := towns.gift(player, "hide")
	var far := home.distance_to(at) * m * hide
	# Nobody hears or tracks what is in the air.
	walks = walks and spy(player).get("high", 0.0) < 0.5
	var ours := towns.owner_at(at, t.home) == who
	if not ours:
		return ""
	var own: Dictionary = t.war.spy
	if own.get("done", 0.0) >= 1.0 and own.at.distance_to(at) * m * hide < float(rules.spy_reach) and attends(who, "spy"):
		return "spy"
	for sense in senses(who):
		if sense == "eyes" and far < float(rules.eye_reach) and attends(who, "eye"):
			return sense
		if sense == "nose" and far < float(rules.nose_reach) and (home - at).normalized().dot(wind()) > 0.5:
			return sense
		# Threads and floors only shake under somebody who walks.
		if sense in ["web", "steps"] and walks and far < float(rules.web_reach) and attends(who, "web"):
			return sense
	if walks and _snow.has(_world.ground(t.home).biome[_world.index(Vector2i(at.floor()))]) and t.buildings.any(func(b): return b.at.distance_to(at) * m < float(rules.snow_reach)):
		return "snow"
	return ""


func _look_out(t: Dictionary, s: Dictionary) -> void:
	for who: int in s.seen.keys():
		s.seen[who] -= WGTowns.STEP
		if s.seen[who] <= 0.0:
			s.seen.erase(who)
	var m := _world.cell_meters()
	for o in towns.towns:
		if o.player == t.player or o.home != t.home:
			continue
		var how := noticed(o.player, t.player, s.at, s.was != s.at)
		if how != "":
			var new: bool = not s.seen.has(o.player)
			s.seen[o.player] = float(rules.seen_seconds)
			s.how = how
			if new:
				_tell(t.player, "noticed", o.player, how, s.at)
				_tell(o.player, "spotted", t.player, how, s.at)
		if not s.seen.has(o.player):
			continue
		for a: Dictionary in o.war.armies:
			if a.busy >= 0 or a.runs or armies.fit(a).is_empty():
				continue
			var far: float = a.at.distance_to(s.at) * m
			if far < float(rules.catch):
				_catch(t, s, o)
				return
			if a.job.do == "catch" and a.job.spy == t.player and far < float(rules.bolt) and s.job.do != "home":
				s.job = {"do": "home"}
				_set_out(t, s)


func _catch(t: Dictionary, s: Dictionary, by: Dictionary) -> void:
	# Stolen things go back to where they came from.
	var back: int = s.of
	if s.item != "":
		_hand(s.item, back)
	for good: String in s.load:
		towns.towns[back].goods[good] += s.load[good]
	var what: String = s.item
	t.war.spy = {}
	t.war.spy_rest = float(rules.rest_seconds)
	_tell(t.player, "caught", by.player, what, s.at)
	_tell(by.player, "got", t.player, what, s.at)


func _tell(player: int, what: String, them: int, item: String, at: Vector2) -> void:
	told.emit(player, what, them, item, at)


# --- Nations that run themselves -----------------------------------------------------------

func _think(t: Dictionary) -> void:
	var p: int = t.player
	var s: Dictionary = t.war.spy
	if s.is_empty():
		if towns.clock > float(rules.after) and t.war.spy_rest <= 0.0 and t.folk.size() > int(armies.rules.keep_folk) + 4 and t.buildings.all(func(b): return b.done >= 1.0) \
				and rules.cost.keys().all(func(good): return t.goods[good] >= float(rules.cost[good]) * 1.7):
			train(p)
	elif s.done >= 1.0 and s.phase == "home" and t.war.spy_rest <= 0.0:
		t.war.spy_rest = float(rules.rest_seconds) * 0.5
		# Whoever has something worth stealing sometimes keeps the spy at home, to watch for others.
		if not in_reach(p).is_empty() and WGHash.unit(p, 9521, int(towns.clock)) < 0.4:
			return
		var home: Vector2 = towns.hearth(p).at
		var best := -1
		var most := -INF
		for o in towns.towns:
			if o.player == p or o.home != t.home:
				continue
			var worth: float = 3.0 * in_reach(o.player).size() - home.distance_to(o.buildings[0].at) * _world.cell_meters() / 4000.0 + 2.0 * WGHash.unit(p, 9531, o.player, int(towns.clock))
			if worth > most:
				most = worth
				best = o.player
		if best >= 0:
			order(p, {"steal": best})
	# An army at home goes after any spy somebody has noticed.
	for o in towns.towns:
		if o.player != p and spy(o.player).get("seen", {}).has(p):
			for a: Dictionary in t.war.armies:
				if armies.is_home(p, a) and armies.strength(a) > 0.4 and armies.order(p, a.id, {"spy": o.player}) == "":
					return
