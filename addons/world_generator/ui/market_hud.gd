@tool
class_name WGMarketHud
extends Control
## The market of the player: open or closed, what to sell, keep and buy, how many traders walk, and which nations may
## trade. Fills its parent, and the world stands still while it is open. The rules are in WGTrade.

## Something was changed that the map should show.
signal changed

const WIDEST := Vector2(1120, 720)
const WAYS := {"sell": "Sell", "keep": "Off", "buy": "Buy"}

var towns: WGTowns
var player := 0
## The flags of nations that have more than a color, by player.
var flags := {}
## Draws the picture of a good: func(canvas, good, box).
var paint_good := Callable()

var _colors: Array = [Color.WHITE]
var _slab: PanelContainer
var _content: VBoxContainer
var _lists := {}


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
			close())
	add_child(dark)
	_slab = PanelContainer.new()
	_slab.add_theme_stylebox_override("panel", WGStone._box("panel", 1.0, Vector2(24, 18)))
	add_child(_slab)
	resized.connect(_lay_out)
	# Text that wraps asks for far too much room until it knows how wide it is.
	_slab.minimum_size_changed.connect(_lay_out, CONNECT_DEFERRED)


func open(with: WGTowns, who: int, colors: Array) -> void:
	if with == null or with.trade == null or not with.trade.exists() or who >= with.towns.size() or with.trade.market(who).is_empty():
		return
	towns = with
	player = who
	_colors = colors
	_lists.clear()
	visible = true
	_fill()


func close() -> void:
	if not visible:
		return
	visible = false
	for c in _slab.get_children():
		c.queue_free()
	_lists.clear()
	towns = null
	changed.emit()


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE) or not is_visible_in_tree():
		return
	close()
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


func _filling(l: Label) -> Label:
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	return l


func _button(text: String, does: Callable, why := "", wide := 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = why != ""
	b.tooltip_text = why
	b.custom_minimum_size = Vector2(wide, 32)
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	b.pressed.connect(does)
	return b


func _box(separation := 8, across := false) -> BoxContainer:
	var b: BoxContainer = HBoxContainer.new() if across else VBoxContainer.new()
	b.add_theme_constant_override("separation", separation)
	b.mouse_filter = MOUSE_FILTER_IGNORE
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	return b


func _hole() -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", WGStone._flat(Color(WGStone.DARK, 0.62), Color(WGStone.RIM, 0.55), 1, Vector2(12, 8)))
	p.size_flags_horizontal = SIZE_EXPAND_FILL
	return p


func _list(id: String, into: Container) -> VBoxContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = SIZE_EXPAND_FILL
	s.size_flags_horizontal = SIZE_EXPAND_FILL
	into.add_child(s)
	var room := MarginContainer.new()
	room.size_flags_horizontal = SIZE_EXPAND_FILL
	room.add_theme_constant_override("margin_right", 12)
	s.add_child(room)
	var out: VBoxContainer = _box(6)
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


## A switch: a knob in a track, and what it stands for.
func _switch(text: String, on: bool, does: Callable, wide := 0.0) -> Button:
	var b := _button(text, does, "", wide)
	b.toggle_mode = true
	b.set_pressed_no_signal(on)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_color_override("font_color", WGStone.AMBER if on else WGStone.MUTED)
	b.add_theme_color_override("font_pressed_color", WGStone.AMBER)
	b.draw.connect(func():
		var track := Rect2(b.size.x - 54, (b.size.y - 18) * 0.5, 42, 18)
		b.draw_rect(track.grow(2), WGStone.DARK)
		b.draw_rect(track, WGStone.AMBER.darkened(0.35) if on else WGStone.SLAB)
		b.draw_rect(Rect2(track.position + Vector2(22 if on else 2, 2), Vector2(18, 14)), WGStone.AMBER if on else WGStone.MUTED))
	return b


# --- The screen ----------------------------------------------------------------------------

func _again() -> void:
	changed.emit()
	_fill()


func _fill() -> void:
	var kept := {}
	for id: String in _lists:
		if is_instance_valid(_lists[id]):
			kept[id] = _lists[id].scroll_vertical
	_lists.clear()
	for c in _slab.get_children():
		_slab.remove_child(c)
		c.queue_free()
	_content = _box(10)
	_slab.add_child(_content)
	var trade := towns.trade
	var m := trade.of(player)
	var head := _box(12, true)
	_content.add_child(head)
	var title := WGStone.title("Market", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(title)
	var gate := _switch("Open for trade" if m.open else "Closed", m.open, func(): trade.open(player, not m.open); _again(), 220)
	gate.custom_minimum_size.y = 40
	gate.name = "Gate"
	head.add_child(gate)
	var out := _button("Close window", close, "", 130)
	out.custom_minimum_size.y = 40
	head.add_child(out)
	_content.add_child(_label(_summary(), 15, WGStone.TEXT if m.open else WGStone.BAD, true))
	var row := _box(18, true)
	row.size_flags_vertical = SIZE_EXPAND_FILL
	_content.add_child(row)
	var left := _box(8)
	row.add_child(left)
	left.add_child(_label("Your goods", 16, WGStone.AMBER))
	var some := _list("goods", left)
	for good in WGTrade.goods():
		some.add_child(_good_row(good))
	left.add_child(_traders())
	var right := _box(8)
	row.add_child(right)
	right.add_child(_label("Other nations", 16, WGStone.AMBER))
	var others := _list("nations", right)
	for t in towns.towns:
		if t.player != player:
			others.add_child(_nation_row(t.player))
	right.add_child(_label("Latest trades", 16, WGStone.AMBER))
	var log: Array = m.deals.slice(-4)
	log.reverse()
	if log.is_empty():
		right.add_child(_label("None yet.", 14, WGStone.MUTED))
	for d: Dictionary in log:
		right.add_child(_label("%s ago, nation %d: gave %s for %s" % [_ago(towns.clock - d.at), d.them + 1, load_text(d.gave), load_text(d.got)], 14, WGStone.MUTED, true))
	_lay_out()
	for id: String in kept:
		if _lists.has(id):
			_lists[id].set_deferred("scroll_vertical", kept[id])


## What will happen next, or why nothing does.
func _summary() -> String:
	var trade := towns.trade
	if not trade.of(player).open:
		return "Your market is closed. No goods leave or arrive, and traders on the road return home."
	var ways: Array = Array(WGTrade.goods()).map(func(good): return trade.way(player, good))
	if not "sell" in ways or not "buy" in ways:
		return "Goods are swapped for goods. Set at least one to Sell and one to Buy."
	var d := trade.find(player)
	if d.is_empty():
		return "No nation has a matching offer right now. A trade needs a nation that buys what you sell and sells what you buy."
	return "Best offer: nation %d gives %d %s for %d %s." % [d.them + 1, d.back, d.get, d.much, d.give]


static func _ago(seconds: float) -> String:
	return "%d seconds" % int(seconds) if seconds < 90.0 else "%d minutes" % roundi(seconds / 60.0)


static func load_text(load: Dictionary) -> String:
	var parts: PackedStringArray = []
	for good: String in load:
		parts.append("%d %s" % [int(load[good]), good])
	return " and ".join(parts)


func _good_row(good: String) -> Control:
	var trade := towns.trade
	var p := _hole()
	var row := _box(8, true)
	p.add_child(row)
	row.add_child(_drawn(Vector2(36, 36), func(on: Control):
		if paint_good.is_valid():
			paint_good.call(on, good, Rect2(Vector2.ZERO, on.size))))
	var words := _box(0)
	row.add_child(words)
	words.add_child(_filling(_label("%s, %d" % [good.capitalize(), int(towns.towns[player].goods.get(good, 0.0))], 17)))
	var way := trade.way(player, good)
	var low := _box(4, true)
	words.add_child(low)
	if way == "sell":
		var step := float(trade.rules.step)
		var much := trade.kept(player, good)
		low.add_child(_label("Keep", 14, WGStone.MUTED))
		for by: float in [-step, step]:
			var b := _button("-" if by < 0.0 else "+", func(): trade.keep(player, good, much + by); _again(), "Never sells the last goods" if by < 0.0 and much <= 0.0 else "", 28)
			b.custom_minimum_size.y = 26
			if by > 0.0:
				var n := _label(str(int(much)), 15)
				n.custom_minimum_size.x = 34
				n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				low.add_child(n)
			low.add_child(b)
	low.add_child(_filling(_label("Worth %s" % _number(trade.worth(good)), 14, WGStone.MUTED)))
	for id: String in WGTrade.WAYS:
		var b := _button(WAYS[id], func(): trade.choose_way(player, good, id); _again(), "", 52)
		b.toggle_mode = true
		b.set_pressed_no_signal(id == way)
		if id == way:
			b.add_theme_color_override("font_pressed_color", WGStone.MUTED if id == "keep" else WGStone.AMBER)
		b.set_meta("way", good + "/" + id)
		row.add_child(b)
	return p


static func _number(much: float) -> String:
	return str(int(much)) if is_equal_approx(much, roundf(much)) else "%.1f" % much


func _traders() -> Control:
	var trade := towns.trade
	var b := trade.market(player)
	var here := towns.workers(player, b.id)
	var most := int(towns.kinds[b.kind].get("workers", 1))
	var p := _hole()
	var row := _box(8, true)
	p.add_child(row)
	var words := _box(0)
	row.add_child(words)
	words.add_child(_label("Traders: %d of %d" % [here, most], 17, WGStone.TEXT if here > 0 else WGStone.BAD))
	words.add_child(_label("They carry your goods to other markets and return with what you buy. Without them, only the traders of other nations come to you.", 13, WGStone.MUTED, true))
	row.add_child(_button("-", func(): trade.send_back(player); _again(), "No traders" if here == 0 else "", 36))
	row.add_child(_button("+", func(): trade.add_trader(player); _again(), "No room for more traders." if here >= most else "", 36))
	return p


func _nation_row(them: int) -> Control:
	var trade := towns.trade
	var p := _hole()
	var row := _box(8, true)
	p.add_child(row)
	var color: Color = _colors[them % _colors.size()]
	row.add_child(_drawn(Vector2(26, 24), func(on: Control): WGWarBook._flag(on, Vector2(3, 21), 1.0, color, flags.get(them))))
	var words := _box(0)
	row.add_child(words)
	var why := trade.refusal(player, them)
	var long: float = trade.meet(player, them).long
	var far := "" if long == INF else ", %.1f km away" % (long * towns._world.cell_meters() / 1000.0)
	words.add_child(_filling(_label("Nation %d%s" % [them + 1, far], 16)))
	words.add_child(_label(why + "." if why != "" else _offer(them), 14, WGStone.MUTED, true))
	var on: bool = not trade.of(player).shut.has(them)
	var b := _switch("Trade" if on else "Shut out", on, func(): trade.admit(player, them, not on); _again(), 140)
	b.set_meta("nation", them)
	row.add_child(b)
	return p


## What a nation sells and buys right now, in words.
func _offer(them: int) -> String:
	var trade := towns.trade
	var sells: PackedStringArray = []
	var buys: PackedStringArray = []
	for good in WGTrade.goods():
		if trade.spare(them, good) > 0.0:
			sells.append("%d %s" % [int(trade.spare(them, good)), good])
		if trade.way(them, good) == "buy":
			buys.append(good)
	return "Sells %s. Buys %s." % [", ".join(sells) if not sells.is_empty() else "nothing", ", ".join(buys) if not buys.is_empty() else "nothing"]
