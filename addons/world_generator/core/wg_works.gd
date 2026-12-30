@tool
class_name WGWorks
extends RefCounted
## What the bogarite buildings of the towns do in a match. An Extraction Tower draws from the crystal it stands on into its
## vat. Nothing of that counts before goblins have hauled it to a hearth: that is the supply line of the tower, see
## WGTowns.supply_lines(). An army that holds a crystal draws from it into its sacks, even from under somebody else's tower, and
## brings them home. What has arrived charges the research, see WGResearch. The Orb Assembly makes magic spheres
## out of bogarite, the Orb Storage has room for more, and spheres are carried to the World Shrine. Three of them let its
## nation play a world card.
##
## The score itself is kept by WGBogarite. This only tells it who works where. The numbers are "match" in the "bogarite" rules.

## Seconds between two rounds of looking after the works.
const EVERY := 1.0

var towns: WGTowns
var bogarite: WGBogarite
var rules := {}
var armies: WGArmies:
	get: return _armies.get_ref()

# Weak, because the armies hold on to this.
var _armies: WeakRef


func _init(of: WGArmies) -> void:
	_armies = weakref(of)
	towns = of.towns
	bogarite = of.bogarite
	if bogarite:
		rules = bogarite.rules.get("match", {})
		for t in towns.towns:
			settle_in(t)
		_look_after(0.0)


func exists() -> bool:
	return bogarite != null and not rules.is_empty()


## Gives a nation its place in the books, such as rebels.
func settle_in(t: Dictionary) -> void:
	if bogarite:
		bogarite.enlist(t.player)


func stock(player: int) -> float:
	return bogarite.nations[player].power if bogarite and player < bogarite.nations.size() else 0.0


## The most bogarite a nation can keep.
func room(player: int) -> float:
	return float(rules.get("cap", INF)) + _sum(player, "cap")


## The most spheres a nation can keep.
func racks(player: int) -> int:
	return int(rules.get("spheres", 3)) + int(_sum(player, "spheres"))


func _sum(player: int, key: String) -> float:
	var out := 0.0
	for b: Dictionary in towns.towns[player].buildings:
		if b.done >= 1.0:
			out += float(towns.kinds[b.kind].get(key, 0.0))
	return out


## The finished building of a nation that does something, such as "shrine", or {}.
func house(player: int, what: String) -> Dictionary:
	for b: Dictionary in towns.towns[player].buildings:
		if b.done >= 1.0 and towns.kinds[b.kind].get("liquid", "") == what:
			return b
	return {}


## What the supply lines of a nation bring home in a minute, going by the last trip of every hauler.
func income(player: int) -> float:
	if not exists() or stock(player) >= room(player):
		return 0.0
	var out := 0.0
	for v: Dictionary in towns.towns[player].folk:
		out += towns.brings(v).get(WGTowns.LIQUID, 0.0)
	return out


## Who keeps a tower of a nation from drawing, because they control its node, or -1. See WGNodes.
func taken_by(player: int, b: Dictionary) -> int:
	var who: int = towns.node_owner.call(b.get("crystal", -1))
	return who if who != player else -1


## What a tower draws from its crystal in a minute while there is room in its vat.
func yield_of(b: Dictionary) -> float:
	if not exists() or not bogarite.towers.has(b.get("crystal", -1)) or taken_by(bogarite.towers[b.crystal].player, b) >= 0:
		return 0.0
	return bogarite.flow_of(b.crystal, float(bogarite.tower_rules(b.crystal).gather) * bogarite.times("gather"))


## How much fits into the vat of a tower.
func vat() -> float:
	return float(rules.get("vat", 40))


## How much bogarite an army can carry.
func sacks() -> float:
	return float(rules.get("sack", 60))


## An army takes bogarite along. Returns how much fitted.
func stow(a: Dictionary, amount: float) -> float:
	var fits := clampf(amount, 0.0, maxf(sacks() - float(a.get("sack", 0.0)), 0.0))
	if fits > 0.0:
		a.sack = a.get("sack", 0.0) + fits
	return fits


## Pauses the Orb Assembly, or lets it go on.
func switch_assembly(player: int) -> bool:
	var b := house(player, "assembly")
	if b.is_empty():
		return false
	b.off = not b.get("off", false)
	return not b.off


# --- Time ----------------------------------------------------------------------------------

func step() -> void:
	if not exists():
		return
	if fposmod(towns.clock, EVERY) < WGTowns.STEP:
		_look_after(EVERY)
	bogarite.pass_time(WGTowns.STEP)


func _look_after(seconds: float) -> void:
	var works := {}
	var sitting := {}
	bogarite.holders.clear()
	bogarite.matched = true
	for t in towns.towns:
		var p: int = t.player
		bogarite.nations[p].cap = room(p)
		var tier := mini(int(t.war.gains.get("towers", 0)) + int(t.get("era", 0)), bogarite.rules.towers.size() - 1)
		for b: Dictionary in t.buildings:
			if b.done >= 1.0 and towns.kinds[b.kind].get("liquid", "") == "tower" and b.has("crystal"):
				works[b.crystal] = true
				bogarite.towers[b.crystal] = {"player": p, "tier": tier, "town": true}
		for a: Dictionary in t.war.armies:
			if a.job.do == "hold" and a.path.is_empty() and a.busy < 0 and not armies.fit(a).is_empty():
				bogarite.holders[a.job.crystal] = p
				sitting[a.job.crystal] = a
			elif a.get("sack", 0.0) > 0.0 and armies.is_home(p, a):
				bogarite.deliver(p, a.sack)
				a.erase("sack")
		_make_spheres(t, seconds)
	for id: int in bogarite.towers.keys():
		if bogarite.towers[id].get("town", false) and not works.has(id):
			bogarite.towers.erase(id)
	if seconds > 0.0:
		_draw(seconds, sitting)


## Bogarite flows out of the crystals, into the vats of the towers or the sacks of whoever sits on them.
func _draw(seconds: float, sitting: Dictionary) -> void:
	for id: int in sitting:
		var a: Dictionary = sitting[id]
		var pace := float(rules.siphon)
		if bogarite.towers.has(id):
			pace += float(bogarite.tower_rules(id).gather) * bogarite.times("gather")
		stow(a, bogarite.draw(id, minf(pace * seconds / 60.0, sacks() - float(a.get("sack", 0.0)))))
	for t in towns.towns:
		for b: Dictionary in t.buildings:
			var id: int = b.get("crystal", -1)
			if b.done < 1.0 or not bogarite.towers.has(id) or bogarite.holders.get(id, t.player) != t.player or sitting.has(id) or taken_by(t.player, b) >= 0:
				continue
			var held := float(b.store.get(WGTowns.LIQUID, 0.0))
			b.store[WGTowns.LIQUID] = held + bogarite.draw(id, clampf(float(bogarite.tower_rules(id).gather) * bogarite.times("gather") * seconds / 60.0, 0.0, maxf(vat() - held, 0.0)))


func _make_spheres(t: Dictionary, seconds: float) -> void:
	var n := bogarite.nations[t.player]
	var maker := house(t.player, "assembly")
	var altar := house(t.player, "shrine")
	var least := float(rules.sphere_power) + (float(rules.auto_reserve) if t.auto else 0.0)
	if maker and not maker.get("off", false) and n.distilling <= 0.0 and n.spheres < racks(t.player) and n.power >= least and (altar or not t.auto):
		bogarite.distill(t.player)
	if altar and n.spheres > 0 and n.shrine < int(bogarite.rules.spheres_per_draw):
		n.carry = n.get("carry", 0.0) + seconds
		if n.carry >= float(rules.carry_seconds):
			n.carry = 0.0
			bogarite.offer(t.player, bogarite.pick_up(t.player))
