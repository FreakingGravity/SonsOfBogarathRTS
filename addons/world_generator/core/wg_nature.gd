@tool
class_name WGNature
extends RefCounted
## What the people of a nation can do because of the creature they are: how fast they go, how much they carry, how
## they fight, and where they get to that others can't.
##
## of() works it out once from a finished creature. WGTowns keeps one for every nation in "natures" and asks it on
## every trip, WGArmies for battles and WGSpies for what gives a spy away. A nation without a finished creature has
## {} and is as good as plain goblins at everything. The numbers are "nature" in the "town" roll table.

## What helps to get over ground where nobody else can go, by the way a creature moves.
const WAYS: PackedStringArray = ["sea", "climb", "dig", "air"]
## What a body or a card may be good at besides its traits.
const SKILLS: PackedStringArray = ["carry", "gather", "build", "stone", "swim"]


## { ways (some of WAYS), pace, carry, gather, build, stone, swim, heal, grow, hide, fight ({ hit, health, pace } for
## the gangs) }, all as factors. home is where the nation lives: "land", "sea" or "deep".
static func of(made: Dictionary, home: String, rules: Dictionary, skills := {}) -> Dictionary:
	if made.is_empty() or rules.is_empty():
		return {}
	var t: Dictionary = made.traits
	var ways: Array = Array(WAYS).filter(func(w): return made.moves.has(w) and w != home)
	# Whoever lives in the water and has legs can walk up the shore.
	if home == "sea" and made.moves.has("land"):
		ways.push_front("land")
	var out := {"ways": ways, "pace": _part(t.speed, rules), "carry": _part(t.strength, rules), "gather": 1.0, "build": 1.0, "stone": 1.0, "swim": 1.0,
		"heal": 1.0 + float(rules.heal) * float(t.healing), "hide": _part(t.stealth, rules),
		"grow": pow(clampf((made.herd[0] + made.herd[1]) / 8.0, 0.4, 3.0), float(rules.herd)),
		"fight": {"hit": _part(t.strength, rules), "health": _part(t.toughness, rules), "pace": _part(t.speed, rules)}}
	for what: String in skills:
		out[what] *= float(skills[what])
	if ways.has("dig") or made.moves.has("dig"):
		out.stone *= float(rules.dig_stone)
	return out


## A nature that has learned one more way to get around. Nobody learns to fly: that takes
## wings. Those who fly already, or have nothing left to learn, get faster instead. "born" keeps the ways it had.
static func grown(n: Dictionary, home: String) -> Dictionary:
	var out := n.duplicate(true)
	if n.is_empty():
		out = {"ways": [], "pace": 1.0, "carry": 1.0, "gather": 1.0, "build": 1.0, "stone": 1.0, "swim": 1.0, "heal": 1.0, "hide": 1.0, "grow": 1.0,
			"fight": {"hit": 1.0, "health": 1.0, "pace": 1.0}}
	out.born = out.ways.duplicate()
	if out.ways.has("air"):
		out.pace *= 1.2
		return out
	for way: String in {"land": ["sea", "climb", "dig"], "sea": ["land"], "deep": ["dig", "sea"]}[home]:
		if not out.ways.has(way):
			out.ways.append(way)
			return out
	out.pace *= 1.2
	return out


## Traits count in part, so no creature runs away with the game.
static func _part(trait_value: float, rules: Dictionary) -> float:
	return clampf(pow(trait_value, float(rules.power)), float(rules.least), float(rules.most))


## What its nature does for a nation, in short sentences.
static func describe(n: Dictionary, rules: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	if n.is_empty():
		return out
	if n.ways.has("air"):
		out.append("Flies on long trips, %s faster, over water and rock." % _more(rules.fly))
	if n.ways.has("sea"):
		out.append("Swims across rivers, lakes and the sea.")
	if n.ways.has("land"):
		out.append("Leaves the water and crosses land.")
	if n.ways.has("climb"):
		out.append("Climbs cliffs.")
	if n.ways.has("dig"):
		out.append("Tunnels through rock. Gathers stone %s faster." % _more(n.stone))
	for one: Array in [["carry", "Carries %s"], ["gather", "Gathers %s faster"], ["build", "Builds %s faster"], ["swim", "Swims long trips %s faster"]]:
		if n[one[0]] >= 1.05:
			out.append(one[1] % (_more(n[one[0]]) + (" more" if one[0] == "carry" else "")) + ".")
	return out


static func _more(factor: float) -> String:
	return "%d%%" % roundi((factor - 1.0) * 100.0)
