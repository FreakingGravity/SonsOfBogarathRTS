@tool
class_name WGCampaign
extends RefCounted
## A whole game: several islands, one after the other. Every island is one round and one age. It ends when a
## nation wins it, or when the world ends first. Then everybody sails on, and the next island remembers.
##
## Call pass_time() here instead of on WGArmies. A nation wins an island when it
## - controls more than half of all bogarite nodes until the great reset is through ("nodes"), see WGNodes, or
## - has beaten the others ("domination"). A nation is beaten once every ember of its hearth is gone and it has no other city.
## Either way the great reset follows, and the next island skips ahead to the age marked "reset".
##
## Who can win at all depends on the kind of match, see "modes" in the rules. In "pve" one player has the world to
## themselves: the other nations can't win, all of them have to be beaten, and the world doesn't end. In "pvp" there are two
## players, and only the other one has to be beaten. With "ends" the island has a clock as well: omens come first, then the
## world ends ("doom"), and whoever is clearly ahead wins. If nobody is, the island is drawn.
##
## Rare items go to gangs that do insanely well, and to anybody with insane luck. There is one of each. A gang
## takes its item along to the next island, and whoever wipes it out takes the item.
##
## Nothing is rolled by chance: the same orders at the same time give the same campaign on every computer.
## All numbers come from 90_campaign.json.

## The clock ran down to an omen. card is the world card to play.
signal omen(card: String, number: int)
## So much was learned that the world answers with a card. number counts them, from 1.
signal stirred(number: int)
## Time for the two players to play a world card each. number counts the rounds on this island, from 1.
signal cards_due(number: int)
## A rare item found an owner, or a new one. how is "glory", "luck" or "taken".
signal awarded(item: Dictionary, how: String)
## Something everybody should know: "ember" (player took one from them), "cold" (them has none left), "beaten" (them is out of
## the war, because of player or -1), "age" (player has reached the next age), "ahead" (player is close to winning), "node"
## (player took a node from them, -1 for nobody), "reset" (player controls most of the nodes and the great reset begins) or
## "safe" (player lost that again).
signal news(player: int, them: int, what: String)
## The island is over. See over.
signal ended(outcome: Dictionary)

const HOW: PackedStringArray = ["nodes", "domination", "doom"]
## What can be worth points on the leaderboard, see score().
const SCORES: PackedStringArray = ["nodes", "goblins", "embers", "beat"]
## Endings of islands that were won in ways that are gone. Only the memory of them is left.
const PAST := "past"
## What a boon can change for a gang (rules of a unit) and for a nation.
const GANG: PackedStringArray = ["health", "pace", "hit", "hurt", "every", "steady", "range", "throw", "throw_every", "stones"]
const TOWN: PackedStringArray = ["gather", "grow", "build", "march", "heal", "train", "study", "slots", "picks"]

var rules := {}
## The kind of match, one of "modes" in the rules.
var mode := "pve"
var ages: Array[Dictionary] = []
var endings := {}
var items := {}

## The number of this island, from 1.
var island := 1
## The number of the age of this island in ages, from 0.
var stage := 0
var seed_value := 0
## Islands won, by player.
var wins: Array = []
## Islands behind us: { island, seed, age, winner (-1 for a draw), how, ending, seconds }.
var past: Array[Dictionary] = []
## Rare items with an owner, or -1 while a spy has one: { id, player, card (of a gang, or -1), island, story }.
var owned: Array[Dictionary] = []
## Gangs on the boat: { player, card }.
var aboard: Array[Dictionary] = []
## Commanders, and goblins that a player gave a name, on the same boat: { player, who, leads }.
var crew: Array[Dictionary] = []
## Who starts the next island an age ahead, by player. Only when ages don't change during a match, see WGResearch.
var ahead: Array = []
## The settings of the first island.
var first := {}

# This island only.
var clock := 0.0
## How this island ends if nobody wins it, an id from endings.
var doom := ""
var omens := 0
## How many rounds of world cards there have been.
var ballots := 0
## The world cards the player has not placed yet. They wait until the next round.
var waiting: Array = []
## By player: { home (embers of its own), taken, beaten (once it is out of the war) }.
var stands: Array[Dictionary] = []
var feats := {"glory": 0, "luck": 0}
var tries := 0
## { winner, how, ending, story } once the island is over, or {}.
var over := {}
## The great reset once it has begun: { player, left (seconds) }, or {}.
var reset := {}
## Who controls which node, see WGNodes.
var nodes: WGNodes
## Once the whole campaign is over: { winner } (-1 for nobody), or {}.
var final := {}

var towns: WGTowns
var armies: WGArmies
var _told := {}
# Saved nodes, and whether this comes from before there was an age in the middle.
var _held := {}
var _old := false


func _init(tables: WGTables = null) -> void:
	if tables == null:
		return
	rules = tables.campaign
	ages = tables.ages
	for e in tables.endings:
		endings[e.id] = e
	for i in tables.items:
		items[i.id] = i


## False when the tables have no campaign.
func exists() -> bool:
	return not rules.is_empty() and armies != null and armies.exists()


## Begins to look after the towns of an island. A new campaign starts here, a saved one goes on.
func open(with: WGArmies, config: WGConfig) -> void:
	armies = with
	towns = with.towns
	if not exists():
		return
	if first.is_empty():
		first = config.to_dict()
		seed_value = config.world_seed
	while wins.size() < towns.towns.filter(func(t): return not t.has("rebel")).size():
		wins.append(0)
	if _old:
		_old = false
		for t in towns.towns:
			if t.has("era"):
				t.era = _newer(int(t.era))
	nodes = WGNodes.new(with, rules)
	var me: WeakRef = weakref(self)
	nodes.beaten = func(player: int) -> bool: return me.get_ref() != null and me.get_ref().is_beaten(player)
	nodes.owners = _held.get("owners", {}).duplicate()
	nodes.claims = _held.get("claims", {}).duplicate(true)
	_held = {}
	armies.nodes = nodes
	var held: WeakRef = weakref(nodes)
	towns.node_owner = func(id: int) -> int: return held.get_ref().owner_of(id) if held.get_ref() else -1
	if stands.size() != towns.towns.size():
		_land()
	for id: String in items:
		if items[id].for == "gang":
			armies.perks[id] = items[id].gives
	armies.age = age().get("battle", {})
	armies.spies.owned = owned
	armies.ages = ages.map(func(a): return a.get("battle", {}))
	towns.age = clampi(stage, 0, maxi(ages.size() - 1, 0))
	_refresh()
	towns.happened.connect(_on_town)
	armies.battle_over.connect(_on_battle)
	armies.spies.told.connect(_on_spy)
	armies.guild.split.connect(_on_split)
	armies.research.aged.connect(_on_aged)
	armies.research.stirred.connect(func(number: int): stirred.emit(number))


## Everybody gets off the boat.
func _land() -> void:
	clock = 0.0
	omens = 0
	ballots = 0
	waiting = []
	over = {}
	reset = {}
	nodes.owners.clear()
	nodes.claims.clear()
	_told = {}
	feats = {"glory": 0, "luck": 0}
	doom = _pick_doom()
	stands.clear()
	var gift := age()
	for t in towns.towns:
		if t.player in ahead:
			t.era = WGResearch.age_after(ages, stage)
		stands.append({"home": int(rules.embers), "taken": 0})
		if past.is_empty():
			continue
		for good: String in gift.get("goods", {}):
			t.goods[good] += float(gift.goods[good])
		for i in int(gift.get("folk", 0)):
			towns._add_villager(t, t.folk.size())
	_refresh()
	for t in towns.towns:
		var mine := crew.filter(func(o): return o.player == t.player)
		var free: Array = t.folk.duplicate()
		for one: Dictionary in mine:
			if one.leads:
				t.war.bench.append(one.who.merged({"id": WGTowns.take_id(t)}, true))
			elif not free.is_empty():
				# One of those who get off the boat anyway.
				var v: Dictionary = free.pop_front()
				v.who = one.who.merged({"id": v.id}, true)
	crew.clear()
	for one in aboard:
		if one.player >= towns.towns.size():
			_put_down(one.card.item)
			continue
		var t := towns.towns[one.player]
		var card: Dictionary = one.card.duplicate()
		if card.has("who"):
			card.who = card.who.merged({"id": WGTowns.take_id(t)}, true)
		card.to = -1
		card.bond = 0.0
		var a: Array = t.war.armies.filter(func(o): return armies.slots_used(o) + int(armies.kind_of(card).slots) <= armies.slots(one.player))
		var mine := _record(card.item)
		card.id = t.war.next
		t.war.next += 1
		card.left = 1.0
		if a.is_empty() and t.war.armies.size() < armies.most_armies(one.player):
			# They come as an army, with one of the commanders if there is any.
			a = [armies._add_army(t, t.war.bench.pop_front() if not t.war.bench.is_empty() else {})]
		if a.is_empty():
			mine.card = -1
			continue
		a[0].cards.append(card)
		mine.card = card.id
	aboard.clear()


## An item of a nation that did not make it goes back into the world.
func _put_down(id: String) -> void:
	owned.erase(_record(id))


# --- Looking things up ---------------------------------------------------------------------

func age() -> Dictionary:
	return ages[clampi(stage, 0, ages.size() - 1)] if not ages.is_empty() else {}


func ending(id: String) -> Dictionary:
	return endings.get(id, {})


## The age one nation lives in. It can be ahead of the island.
func age_of(player: int) -> Dictionary:
	return ages[clampi(towns.age_of(player), 0, ages.size() - 1)] if not ages.is_empty() else {}


## What earlier islands left behind: their endings, oldest first.
func marks() -> Array:
	return past.map(func(p): return endings.get(p.ending, {})).filter(func(e): return not e.is_empty())


func _record(id: String) -> Dictionary:
	for o in owned:
		if o.id == id:
			return o
	return {}


func items_of(player: int) -> Array:
	return owned.filter(func(o): return o.player == player)


## The rare item a gang carries, or {}.
func item_of(player: int, card: int) -> Dictionary:
	for o in owned:
		if o.player == player and o.card == card:
			return items.get(o.id, {})
	return {}


func mode_rules() -> Dictionary:
	return rules.modes[mode]


## Whether a nation can win the island. The others are only part of the world.
func can_win(player: int) -> bool:
	return player < towns.towns.size() and mode_rules().players.any(func(p): return int(p) == player)


## Whether the world comes to an end by itself.
func ends() -> bool:
	return mode_rules().get("ends", false)


## The nations a player has to beat: the other players, or everybody if there are none.
func rivals(player: int) -> Array:
	var some := towns.towns.filter(func(t): return t.player != player and not t.has("rebel"))
	var people := some.filter(func(t): return can_win(t.player))
	return (people if people else some).map(func(t): return t.player)


func is_beaten(player: int) -> bool:
	return stands[player].get("beaten", false)


## How far a nation is on each of the ways to win, from 0 to 1.
func progress(player: int) -> Dictionary:
	if not can_win(player):
		return {"nodes": 0.0, "domination": 0.0}
	var them := rivals(player)
	var gone := 0.0
	for p: int in them:
		gone += 1.0 if is_beaten(p) else 0.9 * (1.0 - clampf(float(stands[p].home + stands[p].taken) / rules.embers, 0.0, 1.0))
	var needed := nodes.needed()
	return {"nodes": clampf(float(nodes.of(player).size()) / needed, 0.0, 1.0) if needed > 0 else 0.0,
		"domination": gone / them.size() if them else 0.0}


## How well a nation stands when the world ends.
func standing(player: int) -> float:
	var p := progress(player)
	return maxf(p.nodes, p.domination) + 0.1 * (p.nodes + p.domination)


## The points of a nation on this island and where they come from: { player, points, nodes, goblins, embers (stolen ones it
## holds), beat (nations it has beaten), wins (islands before this one), beaten }. What each is worth stands in "scores" of
## the rules. Points only rank the nations, they don't win anything.
func score(player: int) -> Dictionary:
	var out := {"player": player, "points": 0, "nodes": nodes.of(player).size(), "goblins": towns.people(player), "embers": int(stands[player].taken),
		"beat": stands.filter(func(s): return s.get("beaten", false) and int(s.get("by", -1)) == player).size(),
		"wins": int(wins[player]) if player < wins.size() else 0, "beaten": is_beaten(player)}
	var sum := 0.0
	for what: String in rules.get("scores", {}):
		sum += out[what] * float(rules.scores[what])
	out.points = roundi(sum)
	return out


## Every nation by its points, the best first and beaten ones last. Each is what score() says, with its "place" from 1.
## Nations with the same points share a place.
func ranking() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if rules.get("scores", {}).is_empty():
		return out
	for i in stands.size():
		out.append(score(i))
	out.sort_custom(func(a, b):
		if a.beaten != b.beaten:
			return b.beaten
		return a.points > b.points if a.points != b.points else a.player < b.player)
	for i in out.size():
		var same: bool = i > 0 and out[i - 1].points == out[i].points and out[i - 1].beaten == out[i].beaten
		out[i].place = out[i - 1].place if same else i + 1
	return out


## Seconds until the world ends, or INF if it doesn't.
func time_left() -> float:
	return INF if not ends() else maxf(float(rules.doom_seconds) - clock, 0.0)


func is_cold(player: int) -> bool:
	return not towns.is_rebel(player) and stands[player].home + stands[player].taken <= 0


# --- Time ----------------------------------------------------------------------------------

func pass_time(seconds: float) -> void:
	if not exists():
		armies.pass_time(seconds)
		return
	while seconds > 0.000001 and over.is_empty():
		var part := minf(seconds, WGTowns.STEP - towns._left)
		var before := towns.clock
		armies.pass_time(maxf(part, 0.000001))
		seconds -= part
		if towns.clock > before:
			_step()


func _step() -> void:
	clock += WGTowns.STEP
	if fposmod(clock, WGNodes.EVERY) < WGTowns.STEP:
		_watch_nodes()
		for t in towns.towns:
			_look_for_defeat(t)
	if reset:
		reset.left = maxf(reset.left - WGTowns.STEP, 0.0)
		if reset.left <= 0.0:
			return _end(reset.player, "nodes")
	for t in towns.towns:
		if can_win(t.player):
			var them := rivals(t.player)
			if them and them.all(is_beaten):
				return _end(t.player, "domination")
	if fposmod(clock, 10.0) < WGTowns.STEP:
		_hold_grudges()
		for t in towns.towns:
			if t.auto:
				_hand_out(t)
	var some: Array = rules.get("omens", [])
	if ends() and omens < some.size() and clock >= float(some[omens]) * float(rules.doom_seconds):
		omens += 1
		omen.emit(ending(doom).omen, omens)
	_deal_cards(some)
	if ends() and clock >= float(rules.doom_seconds):
		_end(_leader(), "doom")


## Whoever controls more than half of the nodes sets off the great reset. The others have until it is through to take some back.
func _watch_nodes() -> void:
	for one: Array in nodes.look(WGNodes.EVERY):
		news.emit(one[1], one[2], "node")
	var needed := nodes.needed()
	if needed <= 0:
		return
	if reset and nodes.of(reset.player).size() < needed:
		var who: int = reset.player
		reset = {}
		news.emit(who, -1, "safe")
	if not reset.is_empty():
		return
	for t in towns.towns:
		if can_win(t.player) and nodes.of(t.player).size() >= needed:
			reset = {"player": t.player, "left": float(rules.reset_seconds)}
			news.emit(t.player, -1, "reset")
			_hold_grudges()
			return


## A nation without a fire and without another city is out of the war. It stays where it is and lives on, but it marches
## against nobody any more, and its nodes go to whoever took the last ember. In "pve" the player themselves is never beaten.
func _look_for_defeat(t: Dictionary) -> void:
	if is_beaten(t.player) or not is_cold(t.player) or towns.hearths(t.player).size() > 1 or (can_win(t.player) and mode_rules().players.size() < 2):
		return
	var s := stands[t.player]
	s.beaten = true
	var by := int(s.get("by", -1))
	nodes.pass_on(t.player, by)
	news.emit(by, t.player, "beaten")


## Every few minutes.## Every few minutes. Close to an omen it waits a little, and when the world is about to end there is none.
func _deal_cards(omens_at: Array) -> void:
	if not towns.makes.exists():
		return
	var every := float(towns.makes.rules.card_seconds)
	if clock < every * (ballots + 1):
		return
	var clear := float(towns.makes.rules.card_clear)
	var end := float(rules.doom_seconds)
	if ends() and (clock >= end - clear * 2.0 or omens_at.any(func(share): return absf(clock - float(share) * end) < clear)):
		return
	# A game saved before there were such rounds doesn't have to catch up.
	ballots = int(clock / every)
	cards_due.emit(ballots)


## The number of this round, counted over all islands, for the pieces it brings.
func round_number() -> int:
	return island * 1000 + ballots


func _tell_once(player: int, what: String, now: bool) -> void:
	if now and not _told.has([player, what]):
		_told[[player, what]] = true
		news.emit(player, -1, what)


## Whoever is clearly ahead, or -1.
func _leader() -> int:
	var best := -1
	var most := -1.0
	var second := 0.0
	for t in towns.towns:
		if not can_win(t.player):
			continue
		var s := standing(t.player)
		if s > most:
			second = maxf(most, 0.0)
			most = s
			best = t.player
		else:
			second = maxf(second, s)
	return best if most >= float(rules.least_lead) and most - second >= float(rules.clear_lead) else -1


## Nations that run themselves go for the player who is about to win, but only if there is another one to lose to. Rebels
## always remember where they came from.
func _hold_grudges() -> void:
	armies.grudges.clear()
	var many: bool = mode_rules().players.size() > 1
	for t in towns.towns:
		var worst := -1
		var most := float(rules.grudge_at)
		for o in towns.towns:
			if o.player == t.player or not can_win(o.player):
				continue
			var p := progress(o.player)
			var far := maxf(p.nodes, p.domination)
			if far > float(rules.grudge_at):
				_tell_once(o.player, "ahead", true)
			if many and far > most and armies.ships.reaches(t.player, t.home, o.home):
				most = far
				worst = o.player
		if worst >= 0:
			var p := progress(worst)
			var lost := nodes.wanted(t.player, worst) if p.nodes >= p.domination else -1
			armies.grudges[t.player] = {"crystal": lost} if lost >= 0 else {"player": worst, "town": true}
		elif t.has("rebel"):
			armies.grudges[t.player] = {"player": t.rebel, "town": true}


func _pick_doom() -> String:
	var some := endings.keys().filter(func(id): return endings[id].how == "doom" and not past.any(func(p): return p.ending == id))
	return some[int(WGHash.unit(seed_value, 9401, island) * some.size())] if some else ""


# --- What happens --------------------------------------------------------------------------

func _on_town(player: int, what: String, _id: int) -> void:
	if not over.is_empty():
		return
	if what == "load":
		_try_luck(player, float(rules.feats.dig), "Unearthed by a goblin at work.")
	elif what == "born":
		_try_luck(player, float(rules.feats.birth), "Came to the tribe with a newborn goblin.")


func _on_battle(report: Dictionary) -> void:
	if not over.is_empty():
		return
	var war: Dictionary = report.war
	# Only the first hearth of a nation has embers. Other cities change hands instead, see WGArmies.
	if war.type == "town" and report.winner == 0 and not war.prize.has("city"):
		_take_ember(war.sides[0].player, war.sides[1].player)
	# The winners pick up what the dead leave behind, and the dead of the winners leave it to the town.
	for i in 2:
		for c: Dictionary in report.fallen[i]:
			var mine := _record(c.get("item", ""))
			if mine.is_empty():
				continue
			var to: int = war.sides[report.winner if report.winner >= 0 else i].player
			var stolen: bool = to != mine.player
			mine.player = to
			mine.card = -1
			if stolen:
				mine.story = "Taken from nation %d on island %d." % [war.sides[i].player + 1, island]
				awarded.emit(mine, "taken")
	_look_for_heroes(report)
	_refresh()


## Some of the gangs of a nation are a nation of their own now. It has no embers, and what its gangs carry is theirs.
func _on_split(them: int, player: int, cards: Array) -> void:
	stands.append({"home": 0, "taken": 0})
	for one in owned:
		if one.player == player and one.card in cards:
			one.player = them
	_refresh()


## A spy has taken a rare item, brought one home, or lost it again.
func _on_spy(player: int, what: String, them: int, item: String, _at: Vector2) -> void:
	var one := _record(item)
	if one.is_empty():
		return
	_refresh()
	if what == "home":
		one.story = "Stolen from nation %d on island %d." % [them + 1, island]
		awarded.emit(one, "stolen")


func _on_aged(player: int, _era: int) -> void:
	_refresh()
	news.emit(player, -1, "age")


func _take_ember(player: int, them: int) -> void:
	var s := stands[them]
	if s.home + s.taken <= 0:
		return
	if s.taken > 0:
		s.taken -= 1
	else:
		s.home -= 1
	stands[player].taken += 1
	news.emit(player, them, "ember")
	if is_cold(them):
		s.by = player
		news.emit(player, them, "cold")


## Looks for gangs in a battle that did something nobody will believe.
func _look_for_heroes(report: Dictionary) -> void:
	if report.winner < 0:
		return
	var f: Dictionary = rules.feats
	var side: int = report.winner
	var player: int = report.war.sides[side].player
	# All armies that fought on that side.
	var here: Array = ([report.war.sides[side].army] + report.war.sides[side].get("allies", [])).map(func(id): return armies.army(player, id)).filter(func(a): return not a.is_empty())
	if here.is_empty():
		return
	var card_of := func(id: int) -> Dictionary:
		for a: Dictionary in here:
			if armies._card(a, id):
				return armies._card(a, id)
		return {}
	var mine: Array = report.fates.filter(func(o): return o.side == side)
	var theirs: Array = report.fates.filter(func(o): return o.side != side)
	mine.sort_custom(func(x, y): return x.kills > y.kills)
	for one: Dictionary in mine:
		var c: Dictionary = card_of.call(one.card)
		if c.is_empty() or c.has("item"):
			continue
		var name_of: String = armies.kind_of(c).name
		var story := ""
		if one.kills >= int(f.hero_kills):
			story = "Earned by defeating %d foes in one battle. %s, island %d." % [one.kills, name_of, island]
		elif c.kills >= int(f.career_kills):
			story = "Earned by defeating %d foes over many battles. %s, island %d." % [c.kills, name_of, island]
		if story != "" and feats.glory < int(f.glory_most):
			feats.glory += 1
			_award(player, c, story, "glory")
			return
	# Luck: too few to win, and they won. Or there is hardly anybody left to say so.
	var c: Dictionary = card_of.call(mine[0].card) if mine else {}
	if c.is_empty() or c.has("item") or feats.luck >= int(f.luck_most) or theirs.size() < 2:
		return
	if mine.size() <= theirs.size() * float(f.odds):
		feats.luck += 1
		_award(player, c, "Won with %d gangs against %d. %s, island %d." % [mine.size(), theirs.size(), armies.kind_of(c).name, island], "luck")
	elif mine.all(func(o): return o.out == "dead" or o.left <= float(f.last_one)):
		feats.luck += 1
		_award(player, c, "Won by the last survivors. %s, island %d." % [armies.kind_of(c).name, island], "luck")


func _try_luck(player: int, chance: float, story: String) -> void:
	tries += 1
	if feats.luck < int(rules.feats.luck_most) and WGHash.unit(seed_value, 9411, island, tries * 16 + player) < chance:
		feats.luck += 1
		_award(player, {}, "%s Island %d." % [story, island], "luck")


## Gives a rare item that nobody has yet to a gang, or to a nation.
func _award(player: int, card: Dictionary, story: String, how: String) -> void:
	var some := items.keys().filter(func(id): return _record(id).is_empty() and (card.is_empty() or items[id].for == "gang") and _fits(id, card))
	if some.is_empty():
		return
	var id: String = some[int(WGHash.unit(seed_value, 9421, island, feats.glory * 8 + feats.luck) * some.size())]
	var one := {"id": id, "player": player, "card": card.get("id", -1), "island": island, "story": story}
	owned.append(one)
	if card:
		card.item = id
	_refresh()
	awarded.emit(one, how)


## Whether a gang has any use for an item.
func _fits(id: String, card: Dictionary) -> bool:
	return card.is_empty() or items[id].gives.keys().any(func(key): return armies.kind_of(card).has(key))


## Why a rare item can't go to a gang, or "".
func give_refusal(player: int, id: String, card: int) -> String:
	var mine := _record(id)
	if mine.is_empty() or mine.player != player:
		return "That relic belongs to another nation."
	if items[id].for != "gang":
		return "This relic already serves your whole town."
	for a: Dictionary in armies.armies(player):
		var c := armies._card(a, card)
		if c.is_empty():
			continue
		if not armies.is_home(player, a):
			return "That army is not at home."
		if c.get("item", "") == id:
			return "This gang already carries it."
		if c.has("item"):
			return "This gang already carries a relic."
		return "" if _fits(id, c) else "This gang can't use that relic."
	return "Drop it on a gang."


## Hands a rare item to a gang at home. Returns why not, or "".
func give(player: int, id: String, card: int) -> String:
	var why := give_refusal(player, id, card)
	if why != "":
		return why
	var mine := _record(id)
	for a: Dictionary in armies.armies(player):
		for c: Dictionary in a.cards:
			if c.get("item", "") == id:
				if not armies.is_home(player, a):
					return "The gang that carries it is not at home."
	for a: Dictionary in armies.armies(player):
		for c: Dictionary in a.cards:
			if c.get("item", "") == id:
				c.erase("item")
			if c.id == card:
				c.item = id
	mine.card = card
	return ""


## Nations that run themselves give what lies around to their best gang.
func _hand_out(t: Dictionary) -> void:
	for one in owned:
		if one.player != t.player or one.card >= 0 or items[one.id].for != "gang":
			continue
		var best := {}
		for a: Dictionary in t.war.armies:
			for c: Dictionary in a.cards:
				if c.done >= 1.0 and (best.is_empty() or c.kills > best.kills) and give_refusal(t.player, one.id, c.id) == "":
					best = c
		if best:
			give(t.player, one.id, best.id)


## Works out what the age, the items and a cold hearth do for every nation.
func _refresh() -> void:
	# A gang that was sent home leaves its item in the town.
	for one in owned:
		if one.card >= 0 and one.player < towns.towns.size() and not armies.armies(one.player).any(func(a): return not armies._card(a, one.card).is_empty()):
			one.card = -1
	for t in towns.towns:
		var out: Dictionary = age_of(t.player).get("town", {}).duplicate()
		for one in items_of(t.player):
			if items[one.id].for != "town":
				continue
			for key: String in items[one.id].gives:
				out[key] = out.get(key, 0.0) + items[one.id].gives[key] if key in ["slots", "picks"] else out.get(key, 1.0) * items[one.id].gives[key]
		if stands.size() > t.player and is_cold(t.player):
			out.gather = out.get("gather", 1.0) * float(rules.cold_gather)
		t.boons = out


# --- From one island to the next -----------------------------------------------------------

func _end(winner: int, how: String) -> void:
	reset = {}
	var id := doom
	if how != "doom":
		id = endings.keys().filter(func(e): return endings[e].how == how)[0]
	over = {"winner": winner, "how": how, "ending": id}
	if winner >= 0:
		wins[winner] += 1
	past.append({"island": island, "seed": towns._world.config.world_seed, "age": age().get("name", ""), "winner": winner, "how": how, "ending": id, "seconds": clock})
	var most: int = wins.max()
	if most >= int(rules.needs) or island >= int(rules.islands):
		# After the last island whoever won most of them has it. If that is not clear, rare items decide.
		var best := range(wins.size()).filter(func(p): return wins[p] == most)
		best.sort_custom(func(a, b): return items_of(a).size() > items_of(b).size())
		var clear: bool = most > 0 and (best.size() == 1 or items_of(best[0]).size() > items_of(best[1]).size())
		final = {"winner": best[0] if clear else -1}
	ended.emit(over)


## Leaves an island that is over. After this comes the world of config(), with cards() on it, and open() again.
func sail() -> void:
	if over.is_empty() or not final.is_empty():
		return
	armies.spies.bring_in()
	_refresh()
	aboard.clear()
	# Rebels stay behind, and what they had is lost again.
	owned.assign(owned.filter(func(o): return o.player < 0 or not towns.is_rebel(o.player)))
	crew.clear()
	ahead.clear()
	for t in towns.towns:
		if t.has("rebel"):
			continue
		if t.has("head_start"):
			ahead.append(t.player)
		for one in armies.guild.everybody(t.player):
			var leads: bool = one.post in ["chief", "bench"]
			# A gang with an item brings its goblin along itself.
			if leads or (one.who.own and _record(one.get("card", {}).get("item", "")).is_empty()):
				crew.append({"player": t.player, "who": one.who.duplicate(), "leads": leads})
	for one in owned:
		if one.card < 0:
			continue
		for a: Dictionary in armies.armies(one.player):
			var c := armies._card(a, one.card)
			if c:
				aboard.append({"player": one.player, "card": c.duplicate(true)})
	island += 1
	stage = next_stage()
	over = {}
	reset = {}
	stands.clear()


## The number of the age of the next island. The great reset after a victory skips ahead to the age marked "reset", unless
## everybody is past it already.
func next_stage() -> int:
	if over.get("winner", -1) >= 0 and over.how != "doom":
		for i in range(stage + 1, ages.size()):
			if ages[i].get("reset", false):
				return i
	return WGResearch.age_after(ages, stage)


## The settings of this island: those of the first one, changed by everything that happened since.
func config() -> WGConfig:
	var c := WGConfig.from_dict(first)
	if island > 1:
		c.world_seed = WGHash.combine(seed_value, 9431, island) & 0x7FFFFFFF
	var room := {}
	for p in c.get_property_list():
		if p.hint == PROPERTY_HINT_RANGE:
			var ends: PackedStringArray = p.hint_string.split(",")
			room[p.name] = [float(ends[0]), float(ends[1])]
	for e: Dictionary in marks():
		for key: String in e.get("shift", {}):
			var next := float(c.get(key)) + float(e.shift[key])
			if room.has(key):
				next = clampf(next, room[key][0], room[key][1])
			c.set(key, next)
	return c


## The world cards that lie on this island from the start.
func cards() -> PackedStringArray:
	var out: PackedStringArray = []
	for e: Dictionary in marks():
		for id: String in e.get("cards", []):
			# Twice the same is enough.
			if out.count(id) < 2:
				out.append(id)
	return out


## Puts the marks of earlier islands on a fresh world: a deck with their cards already at work, for good.
func mark(world: WGWorld, tables: WGTables) -> WGDeck:
	var deck := WGDeck.new(tables, world.final_seed)
	for id in cards():
		if not deck.cards.has(id):
			continue
		var made := deck.play_card(id, world)
		if made.play:
			made.play.lasts = 0
			made.play.age = made.play.grow
	return deck


# --- Saving --------------------------------------------------------------------------------

const _SAVED: PackedStringArray = ["mode", "island", "seed_value", "wins", "past", "owned", "aboard", "crew", "ahead", "first", "clock", "doom", "omens", "ballots", "waiting", "stands", "feats", "tries", "over", "final", "stage", "reset"]


## The number of an age from a save that knew no ages marked "reset".
func _newer(number: int) -> int:
	var plain := range(ages.size()).filter(func(i): return not ages[i].get("reset", false))
	return plain[clampi(number, 0, plain.size() - 1)] if plain else 0


func untouched() -> bool:
	return clock <= 0.0 and island == 1


func to_dict() -> Dictionary:
	var out := {"told": _told.keys(), "nodes": {"owners": nodes.owners.duplicate(), "claims": nodes.claims.duplicate(true)} if nodes else _held.duplicate(true)}
	for key in _SAVED:
		var v: Variant = get(key)
		out[key] = v.duplicate(true) if v is Array or v is Dictionary else v
	return out


static func from_dict(d: Dictionary, tables: WGTables) -> WGCampaign:
	var out := WGCampaign.new(tables)
	for key in _SAVED:
		if not d.has(key):
			continue
		if d[key] is Array:
			out.get(key).assign(d[key].duplicate(true))
		else:
			out.set(key, d[key].duplicate(true) if d[key] is Dictionary else d[key])
	out._held = d.get("nodes", {})
	if d.has("island") and not d.has("stage"):
		# Saved before there was an age that only the great reset leads to.
		out._old = true
		out.stage = out._newer(out.island - 1)
	for one in d.get("told", []):
		out._told[one] = true
	return out
