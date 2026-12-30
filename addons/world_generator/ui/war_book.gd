@tool
class_name WGWarBook
extends RefCounted
## The card book at the side of the screen: the armies with their card slots, the units to choose from, and the
## ideas for the Thinking Rock. WGTownHud owns the hand. This only draws and says what lies where.

const PAGES: PackedStringArray = ["Units", "Research", "Relics", "Crafting"]
const NAMES: PackedStringArray = ["First army", "Second army", "Third army", "Fourth army", "Fifth army", "Sixth army"]
const COLORS := {"line": "#a27044", "skirmish": "#7f97a8", "wall": "#7d6b3c", "sneak": "#5f8a35", "rage": "#c23a26", "drum": "#d99a2b", "trample": "#7c6a62", "chief": "#8a5fb0", "mob": "#b5603c", "haul": "#b98a5a", "spy": "#5d5872", "ship": "#a45fe0", "siege": "#6d4b7e"}
const WIDE := 262.0
## The height of an army in the book, with the line of its commander.
const ROW := 98.0
## The height of the line under them that makes one more.
const MORE := 34.0

var armies: WGArmies
var campaign: WGCampaign
var player := 0
var page := 0
## Whether the page of the makes shows the war machines instead of the town.
var yard := false
var art: WGUnitArt
var make_art: WGMakeArt
## What was drawn where: { box, what }. what holds "page", "unit", "idea", "army", "item", "novice" (the card of a
## spy), "spy" (its slot), "army" and "card", or
## "army" and "chief" (the line of its commander), or "raise" (the line for one more army). On the page of the makes "base", "piece" (cards) and "make" (the
## row of a kind), and "yard" (whether it shows the war machines).
var spots: Array[Dictionary] = []
var _box := Rect2()


## What lies at a place: a part of the book, { "book": true } for its paper, or {} beside it.
func find(at: Vector2) -> Dictionary:
	for i in range(spots.size() - 1, -1, -1):
		if spots[i].box.has_point(at):
			return spots[i].what
	return {"book": true} if _box.has_point(at) else {}


## How a card for a unit looks, for WGPaper.
static func face(kind: Dictionary) -> Dictionary:
	var n := int(kind.get("slots", 0))
	return {"name": kind.name, "text": kind.text, "rule": kind.rule, "color": COLORS.get(kind.act, "#8f978a"),
		"label": "Warship" if kind.has("ship") else "One goblin" if kind.folk == 1 else "%d %s" % [int(kind.folk), "beasts" if kind.has("animal") else "goblins"], "corner": "Own slot" if kind.id == "spy" else "" if n == 0 else ("1 slot" if n == 1 else "%d slots" % n)}


## What an army is called, such as "First army". It keeps that name when another one is gone.
static func army_name(a: Dictionary) -> String:
	return NAMES[clampi(a.get("n", 0), 0, NAMES.size() - 1)]


static func state(armies_of: WGArmies, who: int, a: Dictionary) -> String:
	if a.busy >= 0:
		return "In a battle"
	if a.runs:
		return "Retreating"
	if a.cards.is_empty():
		return "No gangs"
	if not a.path.is_empty():
		return {"home": "Returning home", "shell": "Hauling artillery", "stand": "On the march", "hold": "Marching to a crystal", "storm": "Marching on nation %d" % (a.job.get("player", 0) + 1),
			"rob": "Raiding nation %d" % (a.job.get("player", 0) + 1), "hunt": "Hunting nation %d" % (a.job.get("player", 0) + 1), "catch": "Hunting a spy",
			"raze": "Marching on nation %d" % (a.job.get("player", 0) + 1)}[a.job.do]
	if a.job.do == "shell":
		return "Shelling nation %d" % (a.job.player + 1)
	if a.job.do == "home":
		return "At home" if armies_of.strength(a) > 0.98 or armies_of.fit(a).is_empty() else "At home, recovering"
	if a.job.do == "raze":
		return "Tearing it down"
	return "Holds a crystal" if a.job.do == "hold" else "On guard"


func has_spies() -> bool:
	return armies != null and armies.spies.exists()


## The card of the spy, drawn like that of a unit.
func spy_kind() -> Dictionary:
	return {"id": "spy", "act": "spy", "slots": 1, "folk": 1}.merged(armies.spies.rules)


func paint(hud: WGTownHud, over: Dictionary, held: Dictionary) -> void:
	spots.clear()
	_box = Rect2()
	if armies == null or not armies.exists() or player >= armies.towns.towns.size():
		return
	var mine := armies.armies(player)
	var room := hud.size.y - 176.0
	var units: Array = armies.kinds.values().filter(func(k): return armies.offers(player, k.id) and (not k.has("ship") or armies.has_docks(player))).map(func(k): return armies.unit(player, k.id))
	if has_spies():
		units.append(spy_kind())
	var rows := ceili(units.size() / 4.0)
	var many: bool = page == 3 and not yard and _makes().of(player).offers.any(func(o): return o.parts.size() > 3)
	var more: bool = armies.guild.exists() and mine.size() < armies.most_armies(player)
	var high := mine.size() * ROW + (MORE if more else 0.0) + (62.0 if has_spies() else 0.0) + 34.0 + maxf(rows * 88.0, 364.0 if many else 332.0 if page == 3 else 306.0) + 8.0
	var k := clampf(room / high, 0.55, 1.0)
	_box = Rect2(hud.size.x - WIDE * k - 14.0, 14.0, WIDE * k, high * k)
	hud._sheet(_box)
	var y := _box.position.y + 4.0 * k
	for a: Dictionary in mine:
		_paint_army(hud, a, army_name(a), Vector2(_box.position.x + 8.0 * k, y), k, over, held)
		y += ROW * k
	if more:
		_paint_raise(hud, Rect2(_box.position.x + 8.0 * k, y, (WIDE - 16.0) * k, (MORE - 5.0) * k), k, over, held)
		y += MORE * k
	if has_spies():
		_paint_spy(hud, Rect2(_box.position.x + 8.0 * k, y, (WIDE - 16.0) * k, 58.0 * k), k, over, held)
		y += 62.0 * k
	for i in PAGES.size():
		var tab := Rect2(_box.position.x + (8.0 + i * 62.0) * k, y + 4.0 * k, 58.0 * k, 26.0 * k)
		WGStone.plate(hud, tab, over.get("page", -1) == i, page == i)
		hud._line(tab.position + Vector2(0, 19.0 * k), PAGES[i], int(18 * k), WGStone.AMBER if page == i else WGStone.TEXT, tab.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		if i == 3 and page != 3 and not _makes().of(player).offers.is_empty():
			# Something new to choose from.
			_star(hud, Vector2(tab.end.x - 3.0 * k, tab.position.y + 3.0 * k), 7.0 * k)
		spots.append({"box": tab, "what": {"page": i}})
	y += 34.0 * k
	hud.draw_rect(Rect2(_box.position.x + 6.0 * k, y - 3.0 * k, _box.size.x - 12.0 * k, 1), WGStone.RIM)
	if page == 0:
		for i in units.size():
			_paint_unit(hud, units[i], Rect2(_box.position.x + (8.0 + (i % 4) * 62.0) * k, y + (2.0 + (i / 4) * 88.0) * k, 58.0 * k, 64.0 * k), k, over)
	elif page == 3:
		for i in 2:
			var tab := Rect2(_box.position.x + (8.0 + i * 124.0) * k, y + 1.0 * k, 120.0 * k, 22.0 * k)
			WGStone.plate(hud, tab, over.get("yard", yard) != yard and over.yard == (i == 1), yard == (i == 1))
			hud._line(tab.position + Vector2(0, 17.0 * k), ["Town", "War machines"][i], int(16 * k), WGStone.AMBER if yard == (i == 1) else WGStone.TEXT, tab.size.x, HORIZONTAL_ALIGNMENT_CENTER)
			spots.append({"box": tab, "what": {"yard": i == 1}})
		y += 26.0 * k
		if yard:
			_paint_machines(hud, Vector2(_box.position.x + 8.0 * k, y + 2.0 * k), k, over, held)
		else:
			_paint_makes(hud, Vector2(_box.position.x + 8.0 * k, y + 2.0 * k), k, over, held)
	elif page == 2:
		_paint_finds(hud, Rect2(_box.position.x + 8.0 * k, y + 2.0 * k, (WIDE - 16.0) * k, _box.end.y - y - 6.0 * k), k, over, held)
	else:
		_paint_studies(hud, Rect2(_box.position.x + 8.0 * k, y + 4.0 * k, (WIDE - 16.0) * k, _box.end.y - y - 8.0 * k), k, over)
	_paint_large(hud, over, held)


func _paint_army(hud: WGTownHud, a: Dictionary, title: String, at: Vector2, k: float, over: Dictionary, held: Dictionary) -> void:
	var color: Color = hud.view.towns.colors[player % hud.view.towns.colors.size()]
	var row := Rect2(at, Vector2((WIDE - 16.0) * k, (ROW - 4.0) * k))
	var here: bool = over.get("army", -1) == a.id and not over.has("card")
	if here and (held.has("unit") or held.has("card") or (held.has("goblin") and a.chief.is_empty())):
		hud.draw_rect(row.grow(2.0 * k), Color(WGStone.AMBER, 0.28))
	spots.append({"box": row, "what": {"army": a.id}})
	# The flag to pick the army up by.
	var lift := 3.0 * k if here and held.is_empty() else 0.0
	if held.get("army", -1) != a.id or held.has("card"):
		_flag(hud, at + Vector2(6.0 * k, 20.0 * k - lift), k, color, hud.view.towns.flags.get(player))
	hud._line(at + Vector2(32.0 * k, 16.0 * k), title, int(18 * k))
	hud._line(at + Vector2(0, 16.0 * k), state(armies, player, a), int(16 * k), WGStone.MUTED, row.size.x - 4.0 * k, HORIZONTAL_ALIGNMENT_RIGHT)
	_paint_chief(hud, a, at + Vector2(32.0, 18.0) * k, k, over)
	var most := armies.slots(player)
	var each := minf(48.0, (WIDE - 18.0) / most)
	var x := 0.0
	for c: Dictionary in a.cards:
		var kind := armies.kind_of(c)
		var n := int(kind.slots)
		var box := Rect2(at + Vector2(x, 38.0) * k, Vector2(each * n - 4.0, 54.0) * k)
		x += each * n
		if held.get("card", -1) == c.id:
			_empty(hud, box, k)
			continue
		if over.get("card", -1) == c.id and held.is_empty():
			box.position.y -= 3.0 * k
		small(hud, kind, box, c)
		if c.get("item", "") != "":
			_star(hud, box.position + Vector2(box.size.x - 8, 7), 8.0)
		spots.append({"box": box, "what": {"army": a.id, "card": c.id}})
	while x < most * each - 1.0:
		_empty(hud, Rect2(at + Vector2(x, 38.0) * k, Vector2(each - 4.0, 54.0) * k), k)
		x += each


## The line for one more army. It takes a goblin to command it.
func _paint_raise(hud: WGTownHud, row: Rect2, k: float, over: Dictionary, held: Dictionary) -> void:
	var lit: bool = over.has("raise") and (held.is_empty() or held.has("goblin"))
	var ready := not armies.guild.hall(player).is_empty()
	WGStone.plate(hud, row, lit, not ready)
	if held.has("goblin") and ready:
		hud.draw_rect(row.grow(1.0), Color(WGStone.AMBER, 0.4 if lit else 0.16))
	hud._line(row.position + Vector2(8.0, 20.0) * k, "New army: appoint a commander" if ready else "New army: requires a Guild Hall", int(16 * k), WGStone.TEXT if ready else WGStone.OFF)
	hud._line(row.position + Vector2(0, 20.0 * k), "%d of %d" % [armies.armies(player).size(), armies.most_armies(player)], int(16 * k), WGStone.MUTED, row.size.x - 8.0 * k, HORIZONTAL_ALIGNMENT_RIGHT)
	spots.append({"box": row, "what": {"raise": true}})


## Who leads an army, and how loyal it is.
func _paint_chief(hud: WGTownHud, a: Dictionary, at: Vector2, k: float, over: Dictionary) -> void:
	if not armies.guild.exists():
		return
	var line := Rect2(at, Vector2((WIDE - 48.0) * k, 17.0 * k))
	var lit: bool = over.has("chief") and over.army == a.id
	spots.append({"box": line, "what": {"army": a.id, "chief": true}})
	if a.chief.is_empty():
		hud._line(at + Vector2(0, 13.0 * k), "No commander", int(16 * k), WGStone.AMBER if lit else WGStone.BAD)
		return
	hud._line(at + Vector2(0, 13.0 * k), a.chief.name, int(16 * k), Color.WHITE if lit else WGStone.AMBER, line.size.x - 66.0 * k)
	if not a.cards.is_empty():
		loyalty_bar(hud, Rect2(line.end.x - 58.0 * k, at.y + 5.0 * k, 56.0 * k, 7.0 * k), armies.guild.loyalty(a))


## A bar that fills up as an army grows loyal.
static func loyalty_bar(canvas: CanvasItem, box: Rect2, much: float) -> void:
	WGStone.hole(canvas, box.grow(1))
	canvas.draw_rect(Rect2(box.position, Vector2(box.size.x * much, box.size.y)), Color("#d9607a"))


## What a spy is up to.
static func spy_state(s: Dictionary) -> String:
	if s.is_empty():
		return "Empty"
	if s.done < 1.0:
		return "In training"
	var them: int = s.job.get("player", -1) + 1
	match s.phase:
		"go": return "Infiltrating nation %d" % them if s.job.do == "steal" else "On the way"
		"take": return "Searching nation %d" % them
		"watch": return "Watching nation %d" % them if them > 0 else "Watching"
		"back": return "Bringing loot home" if WGSpies.carries(s) else "Returning home"
	return "At home"


## The slot of the spy, beside the armies.
func _paint_spy(hud: WGTownHud, row: Rect2, k: float, over: Dictionary, held: Dictionary) -> void:
	var s := armies.spies.spy(player)
	if over.has("spy") and held.has("novice"):
		hud.draw_rect(row.grow(2.0 * k), Color(WGStone.AMBER, 0.28))
	hud.draw_rect(Rect2(row.position, Vector2(row.size.x, 1.0)), WGStone.RIM)
	var box := Rect2(row.position + Vector2(0, 5.0) * k, Vector2(48.0, 50.0) * k)
	if s.is_empty() or held.has("spy"):
		_empty(hud, box, k)
	else:
		if over.has("spy") and held.is_empty():
			box.position.y -= 3.0 * k
		small(hud, spy_kind(), box, {"done": s.done, "left": 1.0})
		if WGSpies.carries(s):
			_star(hud, box.position + Vector2(box.size.x - 8, 7), 8.0)
	hud._line(row.position + Vector2(58.0, 22.0) * k, "Spy", int(18 * k))
	var seen: bool = not s.get("seen", {}).is_empty()
	hud._line(row.position + Vector2(58.0, 42.0) * k, "Discovered by nation %d!" % (s.seen.keys()[0] + 1) if seen else spy_state(s), int(16 * k), WGStone.BAD if seen else WGStone.MUTED)
	spots.append({"box": row, "what": {"spy": true}})


## What the spy sees where it stands, as lines, or nothing.
func report() -> PackedStringArray:
	var out: PackedStringArray = []
	var s := armies.spies.spy(player)
	var them: int = s.job.get("player", -1) if s else -1
	if them < 0 or not armies.spies.watches(player, them):
		return out
	var t := armies.towns.towns[them]
	out.append("%d goblins, %d food, %d wood, %d stone" % [armies.towns.people(them), int(t.goods.food), int(t.goods.wood), int(t.goods.stone)])
	for a: Dictionary in t.war.armies:
		if a.cards.is_empty():
			continue
		out.append("%s: %s. %s" % [army_name(a), ", ".join(a.cards.map(func(c): return armies.kind_of(c).name)), state(armies, them, a).replace("nation %d" % (player + 1), "you")])
	if not t.war.studies.is_empty():
		out.append("Researching: %s" % ", ".join(t.war.studies.map(func(id): return armies.idea(id).name)))
	var some: Array = campaign.items_of(them) if campaign else []
	out.append("Relics: %s" % ", ".join(some.map(func(o): return campaign.items[o.id].name)) if some else "No relics, only goods to steal")
	var other := armies.spies.spy(them)
	if not other.is_empty():
		out.append("Their spy is %s" % ("at home" if other.phase == "home" else "out"))
	return out


## A gang with a rare item wears a star.
static func _star(canvas: CanvasItem, at: Vector2, r: float) -> void:
	for ring: Array in [[r + 2.5, WGDeckHud.INK], [r, Color("#ffd23f")]]:
		var points := PackedVector2Array()
		for i in 8:
			points.append(at + Vector2.from_angle(i * PI / 4.0 - PI / 2.0) * ring[0] * (1.0 if i % 2 == 0 else 0.42))
		canvas.draw_colored_polygon(points, ring[1])


## The picture of a rare item in its frame.
func trinket(canvas: CanvasItem, item: Dictionary, box: Rect2, tint := Color.WHITE) -> void:
	canvas.draw_rect(box.grow(2), WGDeckHud.INK)
	WGPaper.sign(canvas, item.id, Color(str(item.color)) * tint, box)


## The rare items of the nation. Those for gangs can be picked up and handed out.
func _paint_finds(hud: WGTownHud, box: Rect2, k: float, over: Dictionary, held: Dictionary) -> void:
	var mine: Array = campaign.items_of(player) if campaign else []
	if mine.is_empty():
		for i in 3:
			hud._line(box.position + Vector2(6.0, 24.0 + i * 20.0) * k, ["No relics yet. They are earned by great", "feats in battle, and sometimes found", "by luck."][i], int(17 * k), WGStone.MUTED, box.size.x - 8.0 * k)
		return
	for i in mine.size():
		var one: Dictionary = mine[i]
		var at := Rect2(box.position + Vector2((i % 3) * 82.0, (i / 3) * 74.0) * k, Vector2(78.0, 48.0) * k)
		if held.get("item", "") == one.id:
			_empty(hud, at, k)
			continue
		if over.get("item", "") == one.id:
			at.position.y -= 3.0 * k
		trinket(hud, campaign.items[one.id], at)
		var who: String = "Town" if campaign.items[one.id].for == "town" else "Unassigned"
		for a: Dictionary in armies.armies(player):
			var c := armies._card(a, one.card)
			if c:
				who = armies.kind_of(c).name
		hud._line(Vector2(at.position.x, at.end.y + 15.0 * k), who, int(15 * k), WGStone.TEXT if who != "Unassigned" else WGStone.BAD, at.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		spots.append({"box": Rect2(at.position, at.size + Vector2(0, 18.0 * k)), "what": {"item": one.id}})


# --- Makes ---------------------------------------------------------------------------------

func _makes() -> WGMakes:
	return armies.towns.makes


## A row for each kind: what the nation has, its slots, and the bases it could have instead. Below lie the pieces
## that the world has brought, and those put away.
func _paint_makes(hud: WGTownHud, at: Vector2, k: float, over: Dictionary, held: Dictionary) -> void:
	var makes := _makes()
	var mine := makes.of(player)
	var on: Dictionary = makes.bases.get(held.get("base", ""), makes.parts.get(held.get("piece", ""), {}))
	var full := (WIDE - 16.0) * k
	for i in WGMakes.KINDS.size():
		var kind := WGMakes.KINDS[i]
		var row := Rect2(at + Vector2(0, i * 63.0 * k), Vector2(full, 60.0 * k))
		if on.get("for", "") == kind:
			hud.draw_rect(row.grow(1.0), Color(WGStone.AMBER, 0.32 if over.get("make", "") == kind else 0.13))
		spots.append({"box": row, "what": {"make": kind}})
		var b := makes.base(player, kind)
		var x := row.position.x + 2.0 * k
		if not b.is_empty():
			var box := Rect2(x, row.position.y + 3.0 * k, 72.0 * k, 42.0 * k)
			_make(hud, kind, box, b)
			hud._line(Vector2(x, row.end.y - 2.0 * k), b.name, int(15 * k), WGStone.AMBER, 74.0 * k, HORIZONTAL_ALIGNMENT_CENTER)
			x += 78.0 * k
			for slot: String in b.slots:
				var hole := Rect2(x, row.position.y + 3.0 * k, 38.0 * k, 42.0 * k)
				var id: String = mine[kind].parts.get(slot, "")
				if id == "":
					_empty(hud, hole, k)
				else:
					_make(hud, id, hole, makes.parts[id])
					spots.append({"box": hole, "what": {"piece": id, "make": kind}})
				if on.get("slot", "") == slot and on.get("for", "") == kind:
					hud.draw_rect(hole.grow(2.0), WGStone.AMBER, false, 2.0)
				hud._line(Vector2(x, row.end.y - 2.0 * k), slot.capitalize(), int(15 * k), WGStone.MUTED, hole.size.x, HORIZONTAL_ALIGNMENT_CENTER)
				x += 43.0 * k
		var rest := makes.pool(kind, player).filter(func(o): return o.id != b.get("id", ""))
		var each := minf((row.end.x - x) / maxf(rest.size(), 1.0), 80.0 * k)
		for o in rest:
			var box := Rect2(x, row.position.y + 3.0 * k, each - 5.0 * k, 42.0 * k)
			x += each
			_loose(hud, o, box, k, over, held)
	var y := at.y + 191.0 * k
	hud.draw_rect(Rect2(at.x, y - 1.0, full, 1), WGStone.RIM)
	# What the world taught them and has no place right now, in small.
	var away: Array = mine.own.filter(func(id): return makes.parts[id].for in WGMakes.KINDS and mine[makes.parts[id].for].parts.get(makes.parts[id].slot, "") != id)
	if mine.offers.is_empty():
		var words := ["New pieces arrive when a world card", "changes your land. Choose one."]
		for i in 2 if away.is_empty() else 0:
			hud._line(Vector2(at.x + 4.0 * k, y + (22.0 + i * 18.0) * k), words[i], int(17 * k), WGStone.MUTED, full)
	else:
		# The newest first.
		var o: Dictionary = mine.offers[-1]
		var card: Dictionary = _cards_by(o.card)
		var more: int = mine.offers.size() - 1
		hud._line(Vector2(at.x + 2.0 * k, y + 15.0 * k), "%s: choose one%s" % ["The world changed" if o.parts.size() > 3 else card.get("name", "The world"), ", then %d more" % more if more else ""], int(16 * k), WGStone.TEXT, full)
		for i in o.parts.size():
			# Two cards in one round bring two rows.
			var tall := 31.0 if o.parts.size() > 3 else 44.0
			_loose(hud, makes.parts[o.parts[i]], Rect2(at.x + (2.0 + (i % 3) * 82.0) * k, y + (20.0 + (i / 3) * 48.0) * k, 77.0 * k, tall * k), k, over, held)
		y += (116.0 if o.parts.size() > 3 else 82.0) * k
	for i in away.size():
		var each := minf(41.0, 246.0 / away.size())
		var p: Dictionary = makes.parts[away[i]]
		var box := Rect2(at.x + (2.0 + i * each) * k, y + 4.0 * k, (each - 5.0) * k, 24.0 * k)
		if held.get("piece", "") != p.id:
			_make(hud, p.id, box, p, Color.WHITE if over.get("piece", "") == p.id else Color(0.82, 0.80, 0.76))
			spots.append({"box": box, "what": {"piece": p.id}})


## Mounts, vehicles and siege engines: what the nation has now with its slots, the bodies to choose from, and the pieces.
func _paint_machines(hud: WGTownHud, at: Vector2, k: float, over: Dictionary, held: Dictionary) -> void:
	var makes := _makes()
	var mine := makes.of(player)
	var on: Dictionary = makes.bases.get(held.get("base", ""), makes.parts.get(held.get("piece", ""), {}))
	var full := (WIDE - 16.0) * k
	var y := at.y
	for kind in WGMakes.MACHINES:
		var b := makes.base(player, kind)
		var rest := makes.pool(kind, player).filter(func(o): return o.id != b.get("id", ""))
		var rows := ceili(rest.size() / 4.0) if kind == "ride" else 0
		var row := Rect2(at.x, y, full, (60.0 + rows * 37.0 - (60.0 if b.is_empty() and rows else 0.0)) * k)
		if on.get("for", "") == kind:
			hud.draw_rect(row.grow(1.0), Color(WGStone.AMBER, 0.32 if over.get("make", "") == kind else 0.13))
		spots.append({"box": row, "what": {"make": kind}})
		var x := at.x + 2.0 * k
		if not b.is_empty():
			var box := Rect2(x, y + 3.0 * k, 72.0 * k, 42.0 * k)
			canvas_frame(hud, box, b)
			if art:
				art.draw(hud, machine(kind), box.grow(-1.5))
			hud._line(Vector2(x, y + 58.0 * k), b.name, int(15 * k), WGStone.AMBER, 74.0 * k, HORIZONTAL_ALIGNMENT_CENTER)
			x += 78.0 * k
			for slot: String in b.slots:
				var hole := Rect2(x, y + 3.0 * k, 38.0 * k, 42.0 * k)
				var id: String = mine[kind].parts.get(slot, "")
				if id == "":
					_empty(hud, hole, k)
				else:
					_make(hud, id, hole, makes.parts[id])
					spots.append({"box": hole, "what": {"piece": id, "make": kind}})
				if on.get("slot", "") == slot and on.get("for", "") == kind:
					hud.draw_rect(hole.grow(2.0), WGStone.AMBER, false, 2.0)
				hud._line(Vector2(x, y + 58.0 * k), slot.capitalize(), int(15 * k), WGStone.MUTED, hole.size.x, HORIZONTAL_ALIGNMENT_CENTER)
				x += 43.0 * k
		if kind == "ride":
			if not b.is_empty():
				y += 60.0 * k
			for i in rest.size():
				_body_card(hud, rest[i], Rect2(at.x + (2.0 + (i % 4) * 61.5) * k, y + (3.0 + (i / 4) * 37.0) * k, 57.0 * k, 31.0 * k), k, over, held)
			y += rows * 37.0 * k
		else:
			var each := minf((row.end.x - x) / maxf(rest.size(), 1.0), 80.0 * k)
			for o in rest:
				_body_card(hud, o, Rect2(x, y + 3.0 * k, each - 5.0 * k, 42.0 * k), k, over, held)
				x += each
			if b.is_empty() and rest.is_empty():
				hud._line(Vector2(x, y + 28.0 * k), "Research Siege Craft for engines.", int(16 * k), WGStone.MUTED, full)
			elif b.is_empty():
				hud._line(Vector2(x - each * rest.size(), y + 58.0 * k), "Choose an engine", int(15 * k), WGStone.MUTED, full)
			y += 62.0 * k
		hud.draw_rect(Rect2(at.x, y, full, 1), WGStone.RIM)
		y += 3.0 * k
	# The pieces that are not in place, for the bodies in use first.
	var some: Array = []
	for kind in WGMakes.MACHINES:
		if not makes.base(player, kind).is_empty():
			some.append_array(makes.shelf(player, kind).filter(func(p): return p.slot in makes.base(player, kind).slots and mine[kind].parts.get(p.slot, "") != p.id))
	if some.is_empty():
		hud._line(Vector2(at.x + 4.0 * k, y + 18.0 * k), "Choose what your riders sit on.", int(16 * k), WGStone.MUTED, full)
	for i in some.size():
		_body_card(hud, some[i], Rect2(at.x + (2.0 + (i % 6) * 41.0) * k, y + (4.0 + (i / 6) * 32.0) * k, 36.5 * k, 26.0 * k), k, over, held)


## The unit of the player with the machine it has now and all its pieces.
func machine(kind: String) -> Dictionary:
	var id := "riders" if kind == "ride" else kind
	var k := armies.unit(player, id)
	return k.merged({"parts": _makes().rig(player, k.body).parts}, true) if k.has("body") else k


## Every unit of the player that needs a picture of its own.
func machines() -> Array:
	var out: Array = []
	for kind in WGMakes.MACHINES:
		out.append(machine(kind))
	for a: Dictionary in armies.armies(player):
		for c: Dictionary in a.cards:
			out.append(armies.kind_of(c))
	for id: String in armies.kinds:
		out.append(armies.unit(player, id))
	return out.filter(func(u): return u.has("body"))


## A body or a piece for a machine. Its price is on its large card.
func _body_card(hud: WGTownHud, b: Dictionary, box: Rect2, k: float, over: Dictionary, held: Dictionary) -> void:
	var key := "base" if b.has("slots") else "piece"
	if held.get(key, "") == b.id:
		_empty(hud, box, k)
		return
	if over.get(key, "") == b.id and held.is_empty():
		box.position.y -= 2.0 * k
	spots.append({"box": box, "what": {key: b.id}.merged({"make": b.for} if b.has("slots") else {})})
	var price := _makes().price(player, b.id)
	_make(hud, b.id, box, b, Color(0.66, 0.63, 0.60) if _makes()._short(player, price) != "" else Color.WHITE)
	if price.is_empty():
		# Paid for already.
		hud.draw_circle(box.position + Vector2(box.size.x - 5.0 * k, 5.0 * k), 4.5 * k, WGDeckHud.INK)
		hud.draw_circle(box.position + Vector2(box.size.x - 5.0 * k, 5.0 * k), 3.0 * k, WGStone.GOOD)


static func canvas_frame(canvas: CanvasItem, box: Rect2, b: Dictionary) -> void:
	canvas.draw_rect(box.grow(2), WGDeckHud.INK)
	canvas.draw_rect(box, Color(str(b.get("color", "#8f978a"))).lerp(WGDeckHud.PAPER, 0.35))


func _cards_by(id: String) -> Dictionary:
	return hud_cards.get(id, {})


## The world cards by id, for their names.
var hud_cards := {}


## The picture of a base or a piece in its frame.
func _make(canvas: CanvasItem, id: String, box: Rect2, b: Dictionary, tint := Color.WHITE) -> void:
	canvas_frame(canvas, box, b)
	_make_picture(canvas, id, box.grow(-1.5), tint)


func _make_picture(canvas: CanvasItem, id: String, box: Rect2, tint := Color.WHITE) -> void:
	var b: Dictionary = _makes().bases.get(id, {})
	if b.has("animal"):
		if art:
			art.draw(canvas, {"animal": {"land": b.animal}}, box, tint)
	elif make_art:
		make_art.draw(canvas, id, box, tint)


## A card that can be picked up, with its price.
func _loose(hud: WGTownHud, b: Dictionary, box: Rect2, k: float, over: Dictionary, held: Dictionary) -> void:
	var key := "base" if b.has("slots") else "piece"
	if held.get(key, "") == b.id:
		_empty(hud, box, k)
		return
	var up: bool = over.get(key, "") == b.id and held.is_empty()
	spots.append({"box": Rect2(box.position, box.size + Vector2(0, 16.0 * k)), "what": {key: b.id}.merged({"make": b.for} if b.has("slots") else {})})
	var short := _makes()._short(player, b.cost) != ""
	_make(hud, b.id, Rect2(box.position - Vector2(0, 3.0 * k if up else 0.0), box.size), b, Color(0.66, 0.63, 0.60) if short else Color.WHITE)
	_paint_rare(hud, b.cost, box, k)
	var goods: Array = Array(WGTowns.GOODS).filter(func(g): return b.cost.get(g, 0) > 0)
	var small := 15.0 if box.size.x / maxf(goods.size(), 1.0) > 33.0 * k else 13.0
	var x := box.position.x
	for good: String in goods:
		var enough: bool = armies.towns.towns[player].goods.get(good, 0.0) >= float(b.cost[good])
		hud._draw_model(good, Rect2(x - 2.0 * k, box.end.y + 1.0, small * k, small * k), Color(1.0, 0.96, 0.9))
		hud._line(Vector2(x + (small - 3.0) * k, box.end.y + 13.0 * k), str(int(b.cost[good])), int(small * k), WGStone.TEXT if enough else WGStone.BAD)
		x += box.size.x / goods.size()


## The large card of a base or a piece.
func make_face(id: String) -> Dictionary:
	var makes := _makes()
	var b: Dictionary = makes.bases.get(id, makes.parts.get(id, {}))
	var mine := makes.of(player)
	var corner := ""
	if b.has("slots"):
		corner = "In use" if mine[b.for].base == id else "%d slots" % b.slots.size()
	else:
		corner = "In use" if mine[b.for].parts.get(b.slot, "") == id else "Stored" if id in mine.own else "Goes on the %s" % b.slot
	if b.for in WGMakes.MACHINES:
		var price := makes.price(player, id)
		var words: PackedStringArray = []
		for good: String in price:
			words.append("%d %s" % [int(price[good]), good])
		if corner != "In use":
			corner = ", ".join(words) if words else "Yours"
		var label: String = ("Mount" if b.has("animal") else "Vehicle" if b.for == "ride" else "Siege engine") if b.has("slots") else b.slot.capitalize()
		return {"name": b.name, "text": b.text, "rule": b.rule, "color": b.color, "label": label, "corner": corner}
	return {"name": b.name, "text": b.text, "rule": b.rule, "color": b.color, "label": b.for.capitalize() + ("" if b.has("slots") else " piece"), "corner": corner}


func _empty(hud: WGTownHud, box: Rect2, k: float) -> void:
	WGStone.hole(hud, box)
	hud._line(box.position + Vector2(0, box.size.y * 0.5 + 8.0 * k), "+", int(24 * k), Color(WGStone.MUTED, 0.6), box.size.x, HORIZONTAL_ALIGNMENT_CENTER)


static func _flag(canvas: CanvasItem, foot: Vector2, k: float, color: Color, flag: Texture2D = null) -> void:
	canvas.draw_line(foot + Vector2(0, 2) * k, foot + Vector2(0, -18) * k, WGDeckHud.INK, 5.0 * k)
	canvas.draw_rect(Rect2(foot + Vector2(-1, -19) * k, Vector2(21, 14) * k), WGDeckHud.INK)
	var cloth := Rect2(foot + Vector2(1.5, -17) * k, Vector2(16, 10) * k)
	if flag:
		canvas.draw_texture_rect(flag, cloth, false)
	else:
		canvas.draw_rect(cloth, color)
	canvas.draw_line(foot + Vector2(0, 1) * k, foot + Vector2(0, -17) * k, WGTownHud.WOOD, 2.0 * k)


## A unit card so small that only its picture is left. c is the card in an army, or {}.
func small(canvas: CanvasItem, kind: Dictionary, box: Rect2, c := {}, tint := Color.WHITE) -> void:
	canvas.draw_rect(box.grow(2), WGDeckHud.INK)
	canvas.draw_rect(box, Color(COLORS.get(kind.act, "#8f978a")).lerp(WGDeckHud.PAPER, 0.35) * tint)
	var inner := box.grow(-2.0)
	inner.size.y -= 6.0 if c else 0.0
	if art:
		art.draw(canvas, kind, inner, tint)
	if c.is_empty():
		return
	var bar := Rect2(box.position + Vector2(2, box.size.y - 6), Vector2(box.size.x - 4, 4))
	canvas.draw_rect(bar, WGDeckHud.INK)
	if c.done < 1.0:
		# Still in training: the picture shows up from below.
		canvas.draw_rect(Rect2(inner.position, Vector2(inner.size.x, inner.size.y * (1.0 - c.done))), Color(0.16, 0.11, 0.08, 0.72))
		canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * c.done, 4)), Color("#d99a2b"))
	else:
		canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * c.left, 4)), Color("#86a838") if c.left > 0.5 else Color("#c23a26"))
	if c.get("won", 0) > 0:
		for i in mini(c.won, 4):
			canvas.draw_circle(box.position + Vector2(6 + i * 8, 6), 3.6, WGDeckHud.INK)
			canvas.draw_circle(box.position + Vector2(6 + i * 8, 6), 2.3, Color("#ffd23f"))


func _paint_unit(hud: WGTownHud, kind: Dictionary, box: Rect2, k: float, over: Dictionary) -> void:
	var up: bool = over.get("unit", "") == kind.id or (over.has("novice") and kind.id == "spy")
	if up:
		box.position.y -= 3.0 * k
	var short: bool = armies.lacks(player, kind.cost) != "" or (kind.id != "spy" and armies.house_refusal(player, kind.id) != "") or (kind.has("rides") and not kind.has("body"))
	small(hud, kind, box, {}, Color(0.66, 0.63, 0.60) if short else Color.WHITE)
	spots.append({"box": Rect2(box.position, box.size + Vector2(0, 20.0 * k)), "what": {"novice": true} if kind.id == "spy" else {"unit": kind.id}})
	# The price, one small number for each good.
	var x := box.position.x
	_paint_rare(hud, kind.cost, box, k)
	var goods: Array = Array(WGTowns.GOODS).filter(func(g): return kind.cost.get(g, 0) > 0)
	for good: String in goods:
		var enough: bool = armies.towns.towns[player].goods.get(good, 0.0) >= float(kind.cost[good])
		hud._draw_model(good, Rect2(x - 2.0 * k, box.end.y + 1.0, 17.0 * k, 17.0 * k), Color(1.0, 0.96, 0.9))
		hud._line(Vector2(x + 13.0 * k, box.end.y + 15.0 * k), str(int(kind.cost[good])), int(15 * k), WGStone.TEXT if enough else WGStone.BAD)
		x += box.size.x / goods.size()


## What a card costs in rare goods, in its lower corner. The row under it only has room for the usual ones.
func _paint_rare(hud: WGTownHud, cost: Dictionary, box: Rect2, k: float) -> void:
	var x := box.end.x - 2.0
	for good: String in Array(WGTowns.RARE) + ["bogarite"]:
		if cost.get(good, 0) <= 0:
			continue
		var text := str(int(cost[good]))
		var wide := hud._wide(text, int(15 * k)) + 19.0 * k
		x -= wide
		var spot := Rect2(x, box.end.y - 20.0 * k, wide, 18.0 * k)
		hud.draw_rect(spot, Color(0.08, 0.09, 0.07, 0.86))
		if good == "bogarite":
			WGResearchTree.paint_ball(hud, Vector2(x + 8.0 * k, spot.position.y + 9.0 * k), 6.0 * k, 0.6)
		else:
			hud._draw_model(good, Rect2(x, spot.position.y + 1.0, 16.0 * k, 16.0 * k), Color(1.0, 0.96, 0.9))
		hud._line(Vector2(x + 16.0 * k, spot.position.y + 14.0 * k), text, int(15 * k), WGStone.TEXT if armies.towns.has(player, good) >= float(cost[good]) else WGStone.BAD)


## What is studied right now, and the way to the whole tree, see WGResearchTree.
func _paint_studies(hud: WGTownHud, box: Rect2, k: float, over: Dictionary) -> void:
	var tree := armies.research
	var war: Dictionary = armies.towns.towns[player].war
	var y := box.position.y
	var all := tree.open_ideas(player)
	for b: Dictionary in tree.branches():
		var row := Rect2(box.position.x, y, box.size.x, 26.0 * k)
		var mine := all.filter(func(i): return WGResearch.branch_of(i) == b.id)
		WGStone.hole(hud, row)
		var share := mine.filter(func(i): return tree.knows(player, i.id)).size() / maxf(mine.size(), 1.0)
		hud.draw_rect(Rect2(row.position + Vector2(2, 2), Vector2((row.size.x - 4.0) * share, row.size.y - 4.0)), Color(Color(str(b.color)), 0.75))
		hud._line(row.position + Vector2(8.0, 18.0) * k, b.name, int(17 * k))
		hud._line(row.position + Vector2(0, 18.0 * k), "%d of %d" % [roundi(share * mine.size()), mine.size()], int(16 * k), WGStone.TEXT, row.size.x - 8.0 * k, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 31.0 * k
	y += 4.0 * k
	for id: String in war.studies:
		var i := armies.idea(id)
		var row := Rect2(box.position.x, y, box.size.x, 27.0 * k)
		WGStone.plate(hud, row, over.get("idea", "") == id)
		hud.draw_rect(Rect2(row.position, Vector2(row.size.x * war.ideas[id], row.size.y)), Color(Color(str(tree.branch(WGResearch.branch_of(i)).get("color", "#e9a436"))), 0.5))
		hud._line(row.position + Vector2(8.0, 19.0) * k, i.name, int(17 * k), WGStone.TEXT, row.size.x - 60.0 * k)
		hud._line(row.position + Vector2(0, 19.0 * k), "%d%%" % int(war.ideas[id] * 100.0), int(16 * k), WGStone.AMBER, row.size.x - 8.0 * k, HORIZONTAL_ALIGNMENT_RIGHT)
		spots.append({"box": row, "what": {"idea": id}})
		y += 32.0 * k
	var idle := 0
	for b: Dictionary in tree.branches():
		idle += maxi(tree.free_halls(player, b.id), 0)
	var gate := Rect2(box.position.x, y + 2.0 * k, box.size.x, 34.0 * k)
	WGStone.plate(hud, gate, over.has("tree") or idle > 0)
	hud._line(gate.position + Vector2(0, 23.0 * k), "Open the research tree" if idle == 0 else "%d scholar%s ready. Open the tree" % [idle, " is" if idle == 1 else "s are"], int(18 * k), WGStone.AMBER, gate.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	spots.append({"box": gate, "what": {"idea": "", "tree": true}})


func _paint_report(hud: WGTownHud, lines: PackedStringArray) -> void:
	var text := "\n".join(lines)
	var high := WGStone.lines_high(text, 18, 300.0)
	var box := Rect2(Vector2(_box.position.x - 354.0, clampf(hud._mouse.y - 60.0, 12.0, hud.size.y - high - 68.0)).floor(), Vector2(328.0, high + 52.0))
	hud._sheet(box)
	WGStone.heading(hud, box.position + Vector2(14, 28), "Spy report: nation %d" % (armies.spies.spy(player).job.player + 1), 20)
	WGStone.lines(hud, box.position + Vector2(14, 38), text, 18, 300.0)


## The whole card of what the hand is over, beside the book.
func _paint_large(hud: WGTownHud, over: Dictionary, held: Dictionary) -> void:
	if not held.is_empty():
		return
	var c := {}
	var kind := {}
	if over.has("unit"):
		kind = armies.unit(player, over.unit)
	elif over.has("spy"):
		var lines := report()
		if not lines.is_empty():
			_paint_report(hud, lines)
			return
	if over.has("novice") or (over.has("spy") and not armies.spies.spy(player).is_empty()):
		kind = spy_kind()
	elif over.has("card"):
		var one := armies._card(armies.army(player, over.army), over.card)
		if one:
			kind = armies.kind_of(one)
			c = face(kind)
			c.label = "In training" if one.done < 1.0 else "%d of %d ready" % [maxi(roundi(one.left * kind.folk), 1), int(kind.folk)]
			c.corner = "%d won, %d defeated" % [one.won, one.kills]
			if one.has("who"):
				c.text = "Led by %s." % one.who.name
			if one.get("item", "") != "" and campaign:
				c.text = "Carries %s." % campaign.items[one.item].name
				c.rule = campaign.items[one.item].rule
	elif over.has("base") or over.has("piece") or (over.has("make") and not _makes().base(player, over.make).is_empty()):
		var id: String = over.get("piece", over.get("base", _makes().of(player)[over.get("make", "home")].base))
		c = make_face(id)
		var s := 1.75
		var wide := WGPaper.CARD * s
		WGPaper.card(hud, c, Rect2(Vector2(_box.position.x - wide.x - 26.0, clampf(hud._mouse.y - wide.y * 0.4, 12.0, hud.size.y - wide.y - 60.0)).floor(), wide),
			func(box: Rect2): _make_picture(hud, id, box))
		return
	elif over.has("item"):
		var i: Dictionary = campaign.items[over.item]
		c = {"name": i.name, "text": i.text, "rule": i.rule + " " + campaign._record(i.id).story, "color": i.color, "label": "Relic", "corner": "For a gang" if i.for == "gang" else "For the town"}
	elif over.get("idea", "") != "":
		var i := armies.idea(over.idea)
		c = {"name": i.name, "text": i.text, "rule": i.rule, "color": "#8a5fb0", "label": "Research", "corner": "Complete" if armies.knows(player, i.id) else "%d seconds" % int(i.seconds)}
	if c.is_empty() and kind.is_empty():
		return
	if c.is_empty():
		c = face(kind)
	var s := 1.75
	var wide := WGPaper.CARD * s
	var where := Rect2(Vector2(_box.position.x - wide.x - 26.0, clampf(hud._mouse.y - wide.y * 0.4, 12.0, hud.size.y - wide.y - 60.0)).floor(), wide)
	WGPaper.card(hud, c, where, func(box: Rect2): if kind and art: art.draw(hud, kind, box) else: WGPaper.sign(hud, over.get("idea", over.get("item", "")), Color(str(c.color)), box))
