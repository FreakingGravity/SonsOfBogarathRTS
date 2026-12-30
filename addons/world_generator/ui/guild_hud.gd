@tool
class_name WGGuildHud
extends Control
## The book of the Guild Hall: the armies with their commanders on the left, everybody in the nation on the right, with
## names to change and skills to compare. Fills its parent, and the world stands still while it is open.
##
## Before a commander is taken away it shows everything that can come of it and how likely each of it is, and
## afterwards what came of it. The rules are in WGGuild. Without a Guild Hall it is only a list of everybody.

## Something was done that the map should show.
signal changed
signal look_at(cell: Vector2)

const WIDEST := Vector2(1180, 760)
const SORTS: PackedStringArray = ["Task", "Name", "Brawn", "Voice", "Nerve", "Charm"]
const LOVE := Color("#d9607a")
const DOES := {"gather": "Gathers", "build": "Builds", "farm": "Tends mushrooms", "haul": "Hauls goods", "trade": "Trades"}

var armies: WGArmies
var player := 0
## The goblin that is shown in full, or -1.
var chosen := -1
## What is being decided: { army, how, next }, or {}.
var asked := {}

## The flags of nations that have more than a color, by player.
var flags := {}

var _colors: Array = [Color.WHITE]
var _sort := 0
var _slab: PanelContainer
var _content: VBoxContainer
## The scrolled lists, so they stay where they were when something changes.
var _lists := {}
var _field: LineEdit


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false
	theme = WGStone.theme()
	var dark := ColorRect.new()
	dark.color = Color(0.03, 0.04, 0.03, 0.6)
	dark.set_anchors_preset(PRESET_FULL_RECT)
	dark.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			back())
	add_child(dark)
	_slab = PanelContainer.new()
	_slab.add_theme_stylebox_override("panel", WGStone._box("panel", 1.0, Vector2(24, 18)))
	add_child(_slab)
	resized.connect(_lay_out)
	# Text that wraps asks for far too much room until it knows how wide it is.
	_slab.minimum_size_changed.connect(_lay_out, CONNECT_DEFERRED)


func open(with: WGArmies, who: int, colors: Array, id := -1) -> void:
	if with == null or not with.exists() or not with.guild.exists() or who >= with.towns.towns.size():
		return
	armies = with
	player = who
	_colors = colors
	chosen = id
	asked = {}
	_lists.clear()
	visible = true
	_fill()
	if id >= 0 and _lists.has("folk"):
		_show_chosen.call_deferred()


func close() -> void:
	if not visible:
		return
	_keep_name()
	visible = false
	for c in _slab.get_children():
		c.queue_free()
	_field = null
	armies = null
	changed.emit()


## One step back: from a question to the lists, and from there to the map.
func back() -> void:
	if asked:
		asked = {}
		_fill()
	else:
		close()


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE) or not is_visible_in_tree():
		return
	back()
	get_viewport().set_input_as_handled()


func _lay_out() -> void:
	var wide := (size - Vector2(32, 32)).min(WIDEST)
	_slab.size = wide
	_slab.position = ((size - wide) * 0.5).floor()


# --- Building blocks -----------------------------------------------------------------------

func _label(text: String, letters := 15, color := WGStone.TEXT, breaks := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", letters)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	if breaks:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = SIZE_EXPAND_FILL
	return l


## A line that takes the room there is, and is cut off where that ends.
func _filling(l: Label) -> Label:
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	return l


## A button. why says why it can't be used, or "".
func _button(text: String, does: Callable, why := "") -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = why != ""
	b.tooltip_text = why
	b.custom_minimum_size.y = 32
	b.pressed.connect(does)
	return b


func _box(separation := 8, across := false) -> BoxContainer:
	var b: BoxContainer = HBoxContainer.new() if across else VBoxContainer.new()
	b.add_theme_constant_override("separation", separation)
	b.mouse_filter = MOUSE_FILTER_IGNORE
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	return b


func _hole(pad := Vector2(12, 10)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", WGStone._flat(Color(WGStone.DARK, 0.62), Color(WGStone.RIM, 0.55), 1, pad))
	p.size_flags_horizontal = SIZE_EXPAND_FILL
	return p


func _list(id: String) -> VBoxContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = SIZE_EXPAND_FILL
	s.size_flags_horizontal = SIZE_EXPAND_FILL
	var room := MarginContainer.new()
	room.size_flags_horizontal = SIZE_EXPAND_FILL
	room.add_theme_constant_override("margin_right", 12)
	s.add_child(room)
	var out: VBoxContainer = _box(8)
	room.add_child(out)
	_lists[id] = s
	return out


func _drawn(wide: Vector2, paint: Callable) -> Control:
	var c := Control.new()
	c.custom_minimum_size = wide
	c.size_flags_vertical = SIZE_SHRINK_CENTER
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.draw.connect(paint.bind(c))
	return c


## A skill as five dots.
func _pips(much: int, s := 1.0) -> Control:
	return _drawn(Vector2(58, 14) * s, func(on: Control):
		for i in 5:
			on.draw_circle(Vector2(6 + i * 11.5, 7) * s, 4.6 * s, WGStone.DARK)
			on.draw_circle(Vector2(6 + i * 11.5, 7) * s, 3.4 * s, WGStone.AMBER if i < much else Color(WGStone.RIM, 0.45)))


func _army_name(id: int) -> String:
	return WGWarBook.army_name(armies.army(player, id))


static func _gangs(n: int) -> String:
	return "1 gang" if n == 1 else "%d gangs" % n


## What somebody does, in a few words.
func does(one: Dictionary) -> String:
	match one.post:
		"chief": return "Commands the %s" % _army_name(one.army).to_lower()
		"bench": return "Commander, off duty"
		"gang": return "Leads %s, %s" % [str(armies.kinds[one.card.kind].name), _army_name(one.army).to_lower()]
		"spy": return "Spy, away on duty"
	var v := armies.towns.villager(player, one.who.id)
	var text: String = DOES.get(v.get("job", {}).get("do", ""), "Idle")
	if v.get("job", {}).get("do", "") == "gather":
		text += " " + str(armies.towns.node(v.job.node).get("id", ""))
	return text


# --- The lists -----------------------------------------------------------------------------

func _fill() -> void:
	var kept := {}
	for id: String in _lists:
		if is_instance_valid(_lists[id]):
			kept[id] = _lists[id].scroll_vertical
	_lists.clear()
	_field = null
	for c in _slab.get_children():
		_slab.remove_child(c)
		c.queue_free()
	_content = _box(10)
	_slab.add_child(_content)
	if asked.has("came"):
		_fill_result()
	elif asked:
		_fill_question()
	else:
		_fill_lists()
	_lay_out()
	for id: String in kept:
		if _lists.has(id):
			_lists[id].set_deferred("scroll_vertical", kept[id])


func _fill_lists() -> void:
	var g := armies.guild
	var head := _box(12, true)
	_content.add_child(head)
	var title := WGStone.title("Your goblins" if g.hall(player).is_empty() else "Guild Hall", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(title)
	var out := _button("Close", close)
	out.custom_minimum_size = Vector2(110, 36)
	out.size_flags_vertical = SIZE_SHRINK_CENTER
	head.add_child(out)
	var row := _box(18, true)
	row.size_flags_vertical = SIZE_EXPAND_FILL
	_content.add_child(row)
	var left := _box(8)
	left.size_flags_stretch_ratio = 0.8
	row.add_child(left)
	if g.hall(player).is_empty():
		left.add_child(_label("Build a Guild Hall to appoint commanders. Each commander raises an army.", 15, WGStone.AMBER, true))
	else:
		left.add_child(_label("Select a goblin on the right to appoint a commander. Each commander raises an army and uses none of its slots.", 14, WGStone.MUTED, true))
	var some := _list("armies")
	left.add_child(_lists.armies)
	var most := armies.most_armies(player)
	some.add_child(_label("Armies, %d of %d" % [armies.armies(player).size(), most], 16, WGStone.AMBER))
	for a: Dictionary in armies.armies(player):
		some.add_child(_army_card(a))
	if armies.armies(player).is_empty():
		some.add_child(_label("No armies yet. Appoint a commander to raise one.", 14, WGStone.MUTED, true))
	some.add_child(_label("Off duty, %d of %d" % [g.bench(player).size(), int(g.rules.bench)], 16, WGStone.AMBER))
	if g.bench(player).is_empty():
		some.add_child(_label("None. Commanders off duty wait here and can take over an army at any time. They eat, but do no work.", 14, WGStone.MUTED, true))
	for who: Dictionary in g.bench(player):
		some.add_child(_folk_row({"who": who, "post": "bench", "army": -1}))
	var right := _box(8)
	row.add_child(right)
	var all := g.everybody(player)
	var bar := _box(8, true)
	right.add_child(bar)
	var count := _label("All goblins, %d" % all.size(), 16, WGStone.AMBER)
	_filling(count)
	bar.add_child(count)
	bar.add_child(_label("Sort by", 14, WGStone.MUTED))
	var sorts := OptionButton.new()
	for s in SORTS:
		sorts.add_item(s)
	sorts.select(_sort)
	sorts.item_selected.connect(func(i: int): _sort = i; _fill())
	bar.add_child(sorts)
	var folk := _list("folk")
	folk.add_theme_constant_override("separation", 3)
	right.add_child(_lists.folk)
	for one in sorted(all):
		folk.add_child(_folk_row(one))
	var one := g.find(player, chosen)
	if one.is_empty():
		right.add_child(_label("Select a goblin to see its details or rename it.", 14, WGStone.MUTED, true))
	else:
		right.add_child(_full(one))


## Everybody in the order that was picked.
func sorted(all: Array[Dictionary]) -> Array[Dictionary]:
	var out := all.duplicate()
	if _sort == 1:
		out.sort_custom(func(a, b): return a.who.name.naturalnocasecmp_to(b.who.name) < 0)
	elif _sort > 1:
		var skill := WGTowns.SKILLS[_sort - 2]
		out.sort_custom(func(a, b): return a.who[skill] > b.who[skill] if a.who[skill] != b.who[skill] else a.who.id < b.who.id)
	return out


func _army_card(a: Dictionary) -> Control:
	var g := armies.guild
	var p := _hole()
	var box := _box(6)
	p.add_child(box)
	var top := _box(8, true)
	box.add_child(top)
	var color: Color = _colors[player % _colors.size()]
	top.add_child(_drawn(Vector2(26, 24), func(on: Control): WGWarBook._flag(on, Vector2(3, 21), 1.0, color, flags.get(player))))
	var title := _label(_army_name(a.id), 17)
	top.add_child(_filling(title))
	top.add_child(_label("%s. %s" % [_gangs(a.cards.size()), WGWarBook.state(armies, player, a)] if not a.cards.is_empty() else "No gangs", 14, WGStone.MUTED))
	if a.chief.is_empty():
		box.add_child(_label("No commander", 15, WGStone.BAD))
		return p
	var name_row := _box(8, true)
	box.add_child(name_row)
	var b := _button(a.chief.name, choose.bind(a.chief.id))
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_row.add_child(b)
	for how in WGGuild.HOW:
		name_row.add_child(_button({"rest": "Off duty", "retire": "Retire"}[how], ask.bind(a.id, how), g.relieve_refusal(player, a.id, how)))
	if not a.cards.is_empty():
		var much := g.loyalty(a)
		var love := _box(8, true)
		box.add_child(love)
		love.add_child(_label("Loyalty", 14, WGStone.MUTED))
		var bar := _drawn(Vector2(60, 10), func(on: Control): WGWarBook.loyalty_bar(on, Rect2(Vector2.ZERO, on.size), much))
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		love.add_child(bar)
		love.add_child(_label("%d%%, %s" % [roundi(much * 100.0), g.level(much).to_lower()], 14))
	return p


func _folk_row(one: Dictionary) -> Control:
	var b := Button.new()
	b.toggle_mode = true
	b.set_pressed_no_signal(one.who.id == chosen)
	b.custom_minimum_size.y = 34
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.pressed.connect(choose.bind(one.who.id))
	b.set_meta("id", one.who.id)
	var row := _box(8, true)
	row.set_anchors_preset(PRESET_FULL_RECT)
	row.offset_left = 12
	row.offset_right = -10
	b.add_child(row)
	var called := _label(one.who.name, 15, WGStone.AMBER if one.who.own else WGStone.TEXT)
	_filling(called)
	called.size_flags_vertical = SIZE_EXPAND_FILL
	called.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(called)
	var what := _label(does(one), 13, WGStone.MUTED)
	_filling(what)
	what.size_flags_vertical = SIZE_EXPAND_FILL
	what.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(what)
	if one.post == "bench":
		return b
	if _sort > 1:
		row.add_child(_pips(one.who[WGTowns.SKILLS[_sort - 2]]))
	return b


## Everything about one goblin.
func _full(one: Dictionary) -> Control:
	var g := armies.guild
	var who: Dictionary = one.who
	var p := _hole()
	var box := _box(6)
	p.add_child(box)
	var top := _box(8, true)
	box.add_child(top)
	_field = LineEdit.new()
	_field.text = who.name
	_field.max_length = WGTowns.NAME_LONG
	_field.placeholder_text = "Original name"
	_field.tooltip_text = "Type a name and press Enter. Leave it empty to restore the original name"
	_field.size_flags_horizontal = SIZE_EXPAND_FILL
	_field.add_theme_font_size_override("font_size", 17)
	_field.text_submitted.connect(func(_text: String): _keep_name(); _fill())
	top.add_child(_field)
	top.add_child(_button("Rename", func(): _keep_name(); _fill()))
	box.add_child(_label("%s. %s" % [does(one), record(who)], 14, WGStone.MUTED, true))
	for skill in WGTowns.SKILLS:
		var row := _box(8, true)
		box.add_child(row)
		var called := _label(g.rules.skills[skill].name, 14)
		called.custom_minimum_size.x = 50
		row.add_child(called)
		row.add_child(_pips(who[skill]))
		row.add_child(_label(g.rules.skills[skill].rule, 13, WGStone.MUTED, true))
	var lead := HFlowContainer.new()
	lead.add_theme_constant_override("h_separation", 6)
	lead.add_theme_constant_override("v_separation", 6)
	box.add_child(lead)
	match one.post:
		"chief":
			for how in WGGuild.HOW:
				lead.add_child(_button({"rest": "Put off duty", "retire": "Retire"}[how], ask.bind(one.army, how), g.relieve_refusal(player, one.army, how)))
		"folk", "bench":
			lead.add_child(_button("Command a new army", raise_army.bind(who.id), g.raise_refusal(player, who.id)))
			for a: Dictionary in armies.armies(player):
				var taken: bool = not a.chief.is_empty()
				var why := g.relieve_refusal(player, a.id, "rest", who.id) if taken else g.appoint_refusal(player, a.id, who.id)
				lead.add_child(_button(("Take over the %s" if taken else "Lead the %s") % _army_name(a.id).to_lower(), lead_army.bind(a.id, who.id), why))
			if one.post == "bench":
				lead.add_child(_button("Return to work", func(): g.send_to_work(player, who.id); changed.emit(); _fill()))
	return p


## What somebody has done so far.
static func record(who: Dictionary) -> String:
	var out: PackedStringArray = []
	if who.loads > 0:
		out.append("Carried home %d load%s." % [who.loads, "" if who.loads == 1 else "s"])
	if who.fought > 0:
		out.append("Commanded in %d battle%s and won %d." % [who.fought, "" if who.fought == 1 else "s", who.won])
	if who.kills > 0:
		out.append("Defeated %d foe%s." % [who.kills, "" if who.kills == 1 else "s"])
	return " ".join(out) if not out.is_empty() else "No deeds yet."


func _focus(b: Button) -> void:
	if is_instance_valid(b) and b.is_inside_tree():
		b.grab_focus()


func choose(id: int) -> void:
	_keep_name()
	chosen = id
	_fill()


func _show_chosen() -> void:
	await get_tree().process_frame
	if not visible or not _lists.has("folk"):
		return
	for b in _lists.folk.find_children("*", "Button", true, false):
		if b.get_meta("id", -1) == chosen:
			_lists.folk.ensure_control_visible(b)


func _keep_name() -> void:
	if _field and is_instance_valid(_field) and armies and chosen >= 0:
		var one := armies.guild.find(player, chosen)
		if not one.is_empty() and _field.text != one.who.name:
			armies.guild.rename(player, chosen, _field.text)


# --- Taking somebody away ------------------------------------------------------------------

## A goblin becomes the commander of a new army.
func raise_army(id: int) -> void:
	_keep_name()
	armies.guild.raise(player, id)
	changed.emit()
	_fill()


## A goblin should lead an army. If somebody does already, that has a price, which is shown first.
func lead_army(army: int, id: int) -> void:
	_keep_name()
	if armies.army(player, army).chief.is_empty():
		armies.guild.appoint(player, army, id)
		changed.emit()
		_fill()
	else:
		ask(army, "rest", id)


## Asks before a commander is taken away.
func ask(army: int, how: String, next := -1) -> void:
	_keep_name()
	asked = {"army": army, "how": how, "next": next}
	_fill()


func _fill_question() -> void:
	var g := armies.guild
	var a := armies.army(player, asked.army)
	var who: Dictionary = a.chief
	_content.add_child(WGStone.title(("Put %s off duty?" if asked.how == "rest" else "Retire %s?") % who.name, 34))
	var some := _list("question")
	_content.add_child(_lists.question)
	var follow := g.followers(player, who.id)
	var text := "%s commands the %s, with %s. " % [who.name, _army_name(a.id).to_lower(), _gangs(a.cards.size())]
	if follow.is_empty():
		text += "No gang is loyal enough to cause trouble."
	else:
		text += "Loyal to this commander: %s. Loyalty: %d%%." % [_gangs(follow.size()), roundi(g.loyalty(a) * 100.0)]
	some.add_child(_label(text, 16, WGStone.TEXT, true))
	some.add_child(_label("Possible outcomes:", 16, WGStone.AMBER))
	var outlook := g.outlook(player, a.id, asked.how)
	for what: String in ["defect", "shrink", "nothing"]:
		var one := {"do": what, "chance": 0.0, "gangs": 0}
		for o in outlook:
			if o.do == what:
				one = o
		some.add_child(_outcome(one, who, a, follow))
	some.add_child(_label("This will always happen:", 16, WGStone.AMBER))
	var sure: PackedStringArray = []
	sure.append("If %s stays, they %s." % [who.name, "wait in the Guild Hall, ready to take over any army, and do no other work" if asked.how == "rest" else "return to work in the town"])
	if asked.next >= 0:
		sure.append("%s takes over the %s." % [g.find(player, asked.next).who.name, _army_name(a.id).to_lower()])
	elif a.cards.is_empty():
		sure.append("Without a commander or gangs, the %s is disbanded." % _army_name(a.id).to_lower())
	else:
		sure.append("The %s can't march or train new gangs until it has a new commander. If no gang stays, it is disbanded." % _army_name(a.id).to_lower())
	sure.append("Gangs that stay lose all loyalty and start over with their next commander.")
	if asked.how == "rest":
		sure.append("Retiring a commander carries a higher risk than this.")
	for line in sure:
		some.add_child(_label("-  " + line, 15, WGStone.TEXT, true))
	var foot := _box(12, true)
	_content.add_child(foot)
	var stay := _button("Cancel", back)
	var go := _button("Confirm", decide)
	for b: Button in [stay, go]:
		b.custom_minimum_size.y = 44
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		foot.add_child(b)
	_focus.call_deferred(stay)


## One of the things that can happen, with its chance.
func _outcome(one: Dictionary, who: Dictionary, a: Dictionary, follow: Array) -> Control:
	var g := armies.guild
	var never: bool = one.chance <= 0.0
	var title := ""
	var text := ""
	match one.do:
		"defect":
			title = "Rebellion"
			text = "Not possible right now. No gang would follow, or there is no land to settle." if never else "%s leaves with %s and founds nation %d, about %d m from your hearth, joined by %d more goblins. The rebels are few and can't win the island, but they will attack you first." % [
				who.name, "the gang" if one.gangs == 1 else "all %d gangs" % one.gangs, armies.towns.towns.size() + 1, roundi(one.at.distance_to(armies.towns.hearth(player).at) * armies.towns._world.cell_meters() / 50.0) * 50, int(g.rules.rebels.folk)]
		"shrink":
			title = "Desertion"
			if never:
				text = "Not possible right now. No gang is loyal enough."
			elif follow.size() == 1:
				text = "The gang deserts for good."
			else:
				text = "%d of the %d loyal gangs %s for good." % [one.gangs, follow.size(), "deserts" if one.gangs == 1 else "desert"]
		_:
			title = "No consequences"
			text = "The gangs accept the change and stay."
	var p := _hole(Vector2(14, 8))
	p.modulate.a = 0.5 if never else 1.0
	var row := _box(14, true)
	p.add_child(row)
	var share := _label("%d%%" % roundi(one.chance * 100.0), 26, WGStone.MUTED if never else {"defect": WGStone.BAD, "shrink": WGStone.AMBER}.get(one.do, WGStone.GOOD))
	share.custom_minimum_size.x = 76
	share.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(share)
	var words := _box(2)
	row.add_child(words)
	words.add_child(_label(title, 17))
	words.add_child(_label(text, 14, WGStone.MUTED, true))
	return p


func decide() -> void:
	var a := armies.army(player, asked.army)
	asked.who = a.chief.name
	asked.name = _army_name(a.id).to_lower()
	asked.came = armies.guild.relieve(player, asked.army, asked.how, asked.next)
	changed.emit()
	_fill()


func _fill_result() -> void:
	var came: Dictionary = asked.came
	var title := "The army stays loyal"
	var text := "The gangs accept the change and stay."
	if came.has("why"):
		title = "Not possible"
		text = came.why
	elif came.do == "defect":
		title = "Rebellion!"
		text = "%s has left with %s and founded nation %d. The rebels are marching to their new home. Expect an attack within minutes." % [asked.who, _gangs(came.gangs), came.them + 1]
	elif came.do == "shrink":
		title = "Desertion!"
		text = "%s deserted the %s. The others stay." % [_gangs(came.gangs), asked.name]
	_content.add_child(WGStone.title(title, 34))
	var middle := _box(8)
	middle.size_flags_vertical = SIZE_EXPAND_FILL
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.add_child(middle)
	var l := _label(text, 18, WGStone.TEXT, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(l)
	var foot := _box(12, true)
	_content.add_child(foot)
	if came.has("them"):
		var show := _button("Show on map", func(): var at: Vector2 = came.at; asked = {}; close(); look_at.emit(at))
		show.custom_minimum_size.y = 44
		show.size_flags_horizontal = SIZE_EXPAND_FILL
		foot.add_child(show)
	var on := _button("Continue", back)
	on.custom_minimum_size.y = 44
	on.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.add_child(on)
	_focus.call_deferred(on)
