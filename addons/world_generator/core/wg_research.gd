@tool
class_name WGResearch
extends RefCounted
## The research tree of the nations. It has three branches, and every branch is studied in a building of its own (the one
## with that "branch" in the roll tables). One building studies one idea at a time, so more buildings study more at once.
## How many of each a nation may have is most_halls(): one, one more for every further city, and one more for an idea.
##
## Ideas come from "ideas" in the roll tables, from any file. "needs" is an idea or a list of them. An idea marked "last"
## needs everything in "ends" of the "research" rules, and one that gives an "age" needs those marked "last" as well.
## Buildings and gangs with "idea" or "age" wait for them, see missing().
##
## "charge" is how much bogarite an idea uses up while it is studied, a bit at a time. It comes from the stock at the hearth, so it
## has to be hauled there first, see WGWorks. Without any, a study only creeps along at "uncharged" of its usual pace.
##
## What an idea "gives":
## - "slots", "armies", "talk", "eyes", "halls", "broods", "ways", "towers", "soil", "paving": numbers that add up, see WGArmies.gained()
## - "town" and "gang": factors for the town and its gangs, with the names of WGCampaign.TOWN and GANG
## - "age": the nation goes on to the next age, right in the match. With "age_in_match" false it does so on the next island.
##
## What a nation knows lives in its "war" entry: "ideas" (id and how far it is, 1 for known), "studies" (under way, the
## oldest first) and "gains" (worked out from the ideas).

## So much was learned by all nations together that the world answers. number counts from 1.
signal stirred(number: int)
## A nation went on to the next age.
signal aged(player: int, era: int)

const NUMBERS: PackedStringArray = ["slots", "armies", "talk", "eyes", "halls", "broods", "ways", "towers", "soil", "crossing", "paving", "age"]

var rules := {}
var ideas: Array[Dictionary] = []
var towns: WGTowns
var ages: Array[Dictionary] = []
var armies: WGArmies:
	get: return _armies.get_ref()

# Weak, because the armies hold on to this.
var _armies: WeakRef
var _by_id := {}


func _init(of: WGArmies, tables: WGTables) -> void:
	_armies = weakref(of)
	towns = of.towns
	rules = tables.research
	ideas = tables.ideas
	ages = tables.ages
	for i in ideas:
		_by_id[i.id] = i
	for t in towns.towns:
		settle_in(t)


## Gives a nation what older saves lack.
func settle_in(t: Dictionary) -> void:
	if not t.war.has("studies"):
		t.war.studies = [t.war.study] if t.war.get("study", "") != "" else []
		t.war.erase("study")
	if t.has("rebel") and not t.has("era"):
		t.era = towns.towns[t.rebel].get("era", 0)
	refresh(t)


# --- Looking things up ---------------------------------------------------------------------

func idea(id: String) -> Dictionary:
	return _by_id.get(id, {})


func knows(player: int, id: String) -> bool:
	return towns.towns[player].war.ideas.get(id, 0.0) >= 1.0


func branches() -> Array:
	return rules.get("branches", [{"id": "tech", "name": "Research", "text": "", "study": "rock", "scholar": "Elder", "color": "#c98a4b"}])


func branch(id: String) -> Dictionary:
	for b: Dictionary in branches():
		if b.id == id:
			return b
	return {}


static func branch_of(i: Dictionary) -> String:
	return i.get("branch", "tech")


## The ideas that have to be known before one of them, by id.
func needs(id: String) -> Array:
	var i := idea(id)
	var from: Variant = i.get("needs", "")
	var out: Array = []
	if from is Array:
		out.append_array(from)
	elif from != "":
		out.append(from)
	if i.get("last", false) or i.get("gives", {}).has("age"):
		for end: String in rules.get("ends", []):
			if _by_id.has(end) and end != id and not end in out:
				out.append(end)
	if i.get("gives", {}).has("age"):
		for o in ideas:
			if o.get("last", false) and not o.id in out:
				out.append(o.id)
	return out


## The finished buildings where a nation studies a branch. An idea without a branch can be studied in any of them.
func halls(player: int, of: String) -> Array:
	return towns.towns[player].buildings.filter(func(b): return b.done >= 1.0 and towns.kinds[b.kind].get("study", false) and (of == "" or towns.kinds[b.kind].get("branch", "tech") == of))


## What is studied in a branch right now, by id, the oldest first.
func studies(player: int, of: String) -> Array:
	return towns.towns[player].war.studies.filter(func(id): return branch_of(idea(id)) == of)


## How many more ideas a nation can take up in a branch.
func free_halls(player: int, of: String) -> int:
	if of == "":
		return halls(player, "").size() - towns.towns[player].war.studies.size()
	# What needs no branch of its own takes a place wherever there is one.
	var spare := 0
	for b: Dictionary in branches():
		if b.id != of:
			spare += maxi(halls(player, b.id).size() - studies(player, b.id).size(), 0)
	return halls(player, of).size() - studies(player, of).size() - maxi(studies(player, "").size() - spare, 0)


## How many of each research building a nation may have.
func most_halls(player: int) -> int:
	return towns.most_of(player, branches()[0].study)


## The age a nation would go on to, or -1 after the last one.
func next_age(player: int) -> int:
	var now := towns.age_of(player)
	var next := age_after(ages, now)
	return next if next > now else -1


## The number of the age after another one, or the same if it is the last. Ages marked "reset" are left out, because only the
## great reset leads to them, see WGCampaign.
static func age_after(some: Array, now: int) -> int:
	for i in range(now + 1, some.size()):
		if not some[i].get("reset", false):
			return i
	return maxi(now, 0)


## Every idea a nation can see: there is nothing after the last age.
func open_ideas(player: int) -> Array:
	return ideas.filter(func(i): return not i.gives.has("age") or next_age(player) >= 0 or knows(player, i.id))


## Why a nation can't study an idea now, or "".
func refusal(player: int, id: String) -> String:
	var i := idea(id)
	if i.is_empty():
		return "Unavailable."
	if knows(player, id):
		return "Already researched."
	if id in towns.towns[player].war.studies:
		return "Research is under way."
	if i.gives.has("age") and next_age(player) < 0:
		return "There is no later age."
	var short := needs(id).filter(func(n): return not knows(player, n))
	if not short.is_empty():
		var more := short.size() - 2
		return "Requires %s%s." % [" and ".join(short.slice(0, 2).map(func(n): return idea(n).name)) if more <= 0 else ", ".join(short.slice(0, 2).map(func(n): return idea(n).name)), " and %d more" % more if more > 0 else ""]
	var of := branch_of(i)
	if halls(player, of).is_empty():
		var kind: String = branch(of).get("study", "") if of != "" else ""
		var hall: String = towns.kinds[kind].name if towns.kinds.has(kind) else "research building"
		return "Requires a%s %s." % ["n" if hall.left(1) in "AEIOU" else "", hall]
	if free_halls(player, of) <= 0:
		return "Other research is in progress."
	return towns.short_of(player, i.cost)


## Takes up an idea. Returns why not, or "".
func study(player: int, id: String) -> String:
	var why := refusal(player, id)
	if why == "":
		towns.pay(player, idea(id).cost)
		towns.towns[player].war.studies.append(id)
		towns.towns[player].war.ideas[id] = 0.0
	return why


# --- Time ----------------------------------------------------------------------------------

func step(t: Dictionary) -> void:
	if not t.war.studies.is_empty():
		var used := {}
		var all := halls(t.player, "").size()
		for id: String in t.war.studies.duplicate():
			var i := idea(id)
			if i.is_empty():
				# From tables that had more ideas.
				t.war.studies.erase(id)
				continue
			var of := branch_of(i)
			used[of] = used.get(of, 0) + 1
			all -= 1
			if all < 0 or (of != "" and used[of] > halls(t.player, of).size()):
				continue
			var part := WGTowns.STEP * towns.boon(t.player, "study") * towns.tempo(t.player, "ideas") / float(i.seconds)
			t.war.ideas[id] = minf(t.war.ideas[id] + part * _charge(t.player, i, part), 1.0)
			if t.war.ideas[id] >= 1.0:
				t.war.studies.erase(id)
				_learn(t, i)
	var soil := int(t.war.gains.get("soil", 0))
	if soil > 0 and fposmod(towns.clock + t.player * 0.4, float(rules.get("soil_seconds", 60))) < WGTowns.STEP:
		towns.refill(t.player, soil)


## How much bogarite an idea uses up in all.
func charge_of(i: Dictionary) -> float:
	return float(i.get("charge", 0.0)) if towns.bogarite else 0.0


## Uses up the bogarite for a part of an idea. Returns how fast it goes on, 1 with all it needs.
func _charge(player: int, i: Dictionary, part: float) -> float:
	var need := charge_of(i) * part
	if need <= 0.0:
		return 1.0
	var n := towns.bogarite.nations[player]
	var got := minf(n.power, need)
	n.power -= got
	return lerpf(float(rules.get("uncharged", 0.2)), 1.0, got / need)


## Whether a study creeps along because there is no bogarite left for it.
func starves(player: int, id: String) -> bool:
	return id in towns.towns[player].war.studies and charge_of(idea(id)) > 0.0 and towns.has(player, "bogarite") < 0.05


## How much bogarite all studies of a nation use up in a minute at full pace.
func appetite(player: int) -> float:
	var out := 0.0
	for id: String in towns.towns[player].war.studies:
		var i := idea(id)
		if i:
			out += charge_of(i) * towns.boon(player, "study") * 60.0 / float(i.seconds)
	return out


func _learn(t: Dictionary, i: Dictionary) -> void:
	refresh(t)
	if i.gives.has("age"):
		if rules.get("age_in_match", true):
			t.era = age_after(ages, towns.age_of(t.player))
			aged.emit(t.player, t.era)
		else:
			t.head_start = 1
	armies.happened.emit(t.player, "learned", ideas.find(i))
	var every := int(rules.get("stir_every", 0))
	var many := 0
	for o in towns.towns:
		for id: String in o.war.ideas:
			many += int(o.war.ideas[id] >= 1.0)
	if every > 0 and many % every == 0:
		stirred.emit(many / every)


## Works out what everything a nation knows gives it.
func refresh(t: Dictionary) -> void:
	var out := {"town": {}, "gang": {}}
	for i in ideas:
		if not knows(t.player, i.id):
			continue
		for what: String in i.gives:
			if what in ["town", "gang"]:
				for key: String in i.gives[what]:
					out[what][key] = out[what].get(key, 1.0) * float(i.gives[what][key])
			else:
				out[what] = out.get(what, 0) + int(i.gives[what])
	t.war.gains = out
	towns.forget_nature(t.player)


## What a nation that runs itself takes up next. It keeps something back for the town.
func think(t: Dictionary) -> void:
	if towns.enough(t.player, "ideas"):
		return
	for b: Dictionary in branches() + [{"id": ""}]:
		if free_halls(t.player, b.id) <= 0:
			continue
		var some := ideas.filter(func(i): return i.id in rules.get("first", [])) + ideas.filter(func(i): return not i.id in rules.get("first", []))
		for i: Dictionary in some:
			if branch_of(i) == b.id and refusal(t.player, i.id) == "" and towns.can_spare(t.player, i.cost, 1.0 if i.gives.has("age") else 1.4):
				study(t.player, i.id)
				return
