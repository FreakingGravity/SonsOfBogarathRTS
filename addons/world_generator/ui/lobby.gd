class_name WGLobby
extends WGDeckHud
## The table before a match. Everybody chooses a body, which also says where their nation starts, is dealt
## cards, may draw once more for the ones they don't keep, and drops the best into the pot. The player gives the
## creature a name, and it is stamped into the album at the back of the handbook with its picture. At the end the
## creatures of all players stand side by side, except those that somebody keeps under a cloth.
##
## A seat is { human, temper, shows, phase }. Only the first one is a person so far. The others are run by
## _others_play(), which only uses what any seat can do, so people from elsewhere can take their place later.

## Everybody is ready: { homes, tempers, creatures } for WGGameShell.start_game().
signal started(brought: Dictionary)

enum Step { BODY, CARDS, NAME, REVEAL }

## Everything is laid out on a picture of this size and scaled to the window.
const ROOM := Vector2(1600, 900)
## One pixel of the painted room.
const ART := 2.5
const USUAL: Array[Color] = preload("res://addons/world_generator/ui/world_preview.gd").PLAYER_COLORS
const MOST_SEATS := 12
const CELLS := 6
const BAR := Rect2(0, 0, 1600, 176)
const CELL := Rect2(92, 10, 230, 156)
const CRATE := Rect2(322, 640, 295, 260)
const POT := Rect2(482, 480, 475, 410)
const MOUTH := Vector2(720, 540)
const BELL := Rect2(1335, 640, 210, 260)
const PANEL := Rect2(1312, 190, 276, 440)
const STAGE := Rect2(500, 196, 440, 330)
const GUY := Vector2(865, 240)
const TABLE := 590.0
const SPAWN_COLORS := {"land": Color("#9cc04f"), "sea": Color("#5fb8d8"), "deep": Color("#b98ae8")}
const SPAWN_WORDS := {"land": "Starts on land.", "sea": "Starts on the seabed.",
	"deep": "Starts in the Deep Dark, the caves beneath the island."}
const STEPS: PackedStringArray = ["1  Body", "2  Cards", "3  Name", "4  Reveal"]
const DEALT := 0.45
## The name goes on a tag that hangs on the pot.
const TAG := Rect2(500, 604, 440, 128)
## How long the new page of the album is seen before the reveal.
const STAMPED := 2.8
const BETWEEN := 0.14

## Color and flag of the player.
var nation: WGNation: set = _set_nation
var colors: Array[Color] = USUAL
## Where the finished creature is kept, if anywhere.
var album: WGAlbum
var creatures: WGCreatures
var tables: WGTables
var seats: Array[Dictionary] = []
var step := Step.BODY
## The body on show in the pot. It only counts once the bell has rung.
var picked := ""
## Cards of the hand that stay when the rest is drawn again.
var keeps: Array = []

var _stands: Array[WGCreatureStand] = []
var _photos := WGCardPhotos.new()
var _tried := ""
var _hits: Array[Dictionary] = []
var _over := {}
var _flag: Texture2D
var _name := LineEdit.new()
## The new page of the album, and whether its picture is still being taken.
var _page := {}
var _photo: Texture2D
var _taking := false
var _mouse := Vector2(-1000, -1000)
var _held := ""
var _grab := Vector2.ZERO
var _moved := false
var _from := 0
var _slide := 0.0
var _dealt := -1.0
## When a card came out of the crate, by its place in the hand.
var _came: Array = []
var _message := ""
var _said := 0.0
var _rung := 10.0
var _step_time := 0.0
var _brew := Color("#6fae35")
var _brew_to := Color("#6fae35")
var _splash := 10.0
var _blink := 4.0
var _look := Vector2.ZERO
## What the others are up to: seconds until the next move of every seat.
var _waits: Array[float] = []


func _init(count := 6, roll_seed := 1, with: WGTables = null) -> void:
	super()
	tables = with if with else WGTables.load_default()
	creatures = WGCreatures.new(null, tables)
	creatures.gather(0, roll_seed)
	for i in clampi(count, 2, MOST_SEATS):
		add_seat()
	picked = creatures.bodies.keys()[0]
	visible = true
	_name.max_length = WGAlbum.LONGEST
	_name.visible = false
	_name.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.context_menu_enabled = false
	_name.add_theme_font_override("font", title_font())
	for look: String in ["normal", "focus", "read_only"]:
		_name.add_theme_stylebox_override(look, StyleBoxEmpty.new())
	_name.add_theme_color_override("font_color", INK)
	_name.add_theme_color_override("caret_color", INK)
	_name.add_theme_color_override("font_placeholder_color", Color(INK, 0.4))
	_name.add_theme_color_override("selection_color", Color(0.55, 0.35, 0.75, 0.4))
	_name.text_submitted.connect(func(_text: String): press("bell"))
	add_child(_name)
	WGCardPhotos.forget()
	_photos.before = func(): return _stands.any(func(s): return not s._wanted.is_empty() and not s.ready_to_see())
	add_child(_photos)
	# Whatever is clicked, the letters go on the tag.
	focus_entered.connect(func(): if step == Step.NAME: _name.grab_focus.call_deferred())


func _ready() -> void:
	set_process(true)
	grab_focus()
	_show_pick()


func _set_nation(to: WGNation) -> void:
	nation = to
	colors = nation.colors(USUAL)
	_flag = nation.texture() if nation.has_flag() else null
	queue_redraw()


# --- Seats ---------------------------------------------------------------------------------

func add_seat() -> void:
	if seats.size() >= MOST_SEATS or step != Step.BODY:
		return
	var i := seats.size()
	var ids := _temper_ids()
	seats.append({"human": i == 0, "temper": "" if i == 0 else ids[(i - 1) % ids.size()], "shows": i == 0 or WGHash.unit(creatures._seed, 5520, i) < 0.6, "phase": "body"})
	creatures.add_nation()
	_waits.append(1.0 + 0.9 * i + 1.5 * WGHash.unit(creatures._seed, 5521, i))
	var stand := WGCreatureStand.new(Vector2i(176, 132) if i == 0 else Vector2i(120, 90))
	stand.fine = 54 if i == 0 else 34
	stand.yaw += i * 0.7
	add_child(stand)
	_stands.append(stand)


func drop_seat() -> void:
	if seats.size() <= 2 or step != Step.BODY:
		return
	seats.pop_back()
	_waits.pop_back()
	creatures.drop_nation()
	_stands.pop_back().queue_free()


func _temper_ids() -> Array:
	return tables.army.get("tempers", [{"id": ""}]).map(func(t): return t.id)


func _temper(seat: int) -> Dictionary:
	for t: Dictionary in tables.army.get("tempers", []):
		if t.id == seats[seat].temper:
			return t
	return {"name": "", "text": ""}


## Whether the player may see what a seat has made.
func can_see(seat: int) -> bool:
	return seat == 0 or seats[seat].shows


func _others_play(delta: float) -> void:
	for i in range(1, seats.size()):
		if seats[i].human or seats[i].phase == "ready":
			continue
		_waits[i] -= delta
		if _waits[i] > 0.0 or (step == Step.BODY and seats[i].phase != "body"):
			continue
		_waits[i] = 1.2 + 1.6 * WGHash.unit(creatures._seed, 5522, i, seats[i].phase.hash())
		_move(i)


## The next move of a seat with nobody on it.
func _move(i: int) -> void:
	var n := creatures.nations[i]
	match seats[i].phase:
		"body":
			# The last one waits to see where the player goes, because a match needs somebody to fight.
			if i == seats.size() - 1 and step == Step.BODY:
				return
			_choose(i, ["land", "sea", "deep"])
		"cards":
			creatures.redraw(i, creatures.worth_keeping(i))
			seats[i].phase = "again"
		"again":
			creatures.choose_for(i)
			seats[i].phase = "ready"
	if n.body != "":
		_stands[i].show_creature(creatures.creature(i))


func _choose(i: int, spawns: Array) -> void:
	# Halls and seabeds are smaller than the land.
	var crowd := {}
	for n in creatures.nations:
		if n.body != "":
			crowd[creatures.spawn_of(n.body)] = crowd.get(creatures.spawn_of(n.body), 0) + 1
	var free := spawns.filter(func(s): return s == "land" or crowd.get(s, 0) < 4)
	creatures.choose_body(i, creatures.body_for(i, free if not free.is_empty() else spawns))
	seats[i].phase = "cards"


# --- The player's moves --------------------------------------------------------------------

## Does what a click on something does. Tests press here as well.
func press(what: String, id := "") -> void:
	match what:
		"body":
			if step == Step.BODY and picked != id:
				picked = id
				_brew_to = Color(str(creatures.bodies[id].paint.main)).lightened(0.25)
				_splash = 0.0
				_show_pick()
		"scroll":
			scroll(int(id))
		"temper":
			var i := int(id)
			var ids := _temper_ids()
			if step == Step.BODY:
				seats[i].temper = ids[(ids.find(seats[i].temper) + 1) % ids.size()]
			_say("%s. %s" % [_temper(i).name, _temper(i).text])
		"add":
			add_seat()
		"drop":
			drop_seat()
		"share":
			seats[0].shows = not seats[0].shows
			_say("Your creature is visible to all players." if seats[0].shows else "Your creature is hidden from the other players.")
		"crate":
			_use_crate()
		"card":
			if creatures.nations[0].get("redrawn", false):
				play(id)
			elif keeps.has(id):
				keeps.erase(id)
			else:
				keeps.append(id)
		"played":
			if step == Step.CARDS:
				if creatures.take_back(0, id):
					_show_pick()
					# It was good enough to play, so it is good enough to keep.
					keeps.append(id)
					_came.append(_step_time - 10.0)
				else:
					_say("Take back the card that uses the extra room first.")
		"back":
			if step == Step.NAME:
				_go(Step.CARDS)
				_dealt = 0.0
				_came = creatures.nations[0].hand.map(func(_id): return -10.0)
				grab_focus()
		"bell":
			_ring()
	queue_redraw()


## Drops a card into the pot. False if it can't go in.
func play(id: String) -> bool:
	var at: int = creatures.nations[0].hand.find(id)
	var why := creatures.refusal(0, id)
	if why != "":
		_say(why)
		return false
	creatures.play(0, id)
	keeps.erase(id)
	_came.remove_at(at)
	_brew_to = Color(str(creatures.cards[id].color)).lightened(0.15)
	_splash = 0.0
	_from = clampi(_from, 0, maxi(_items().size() - CELLS, 0))
	_show_pick()
	return true


func _use_crate() -> void:
	var n := creatures.nations[0]
	if step == Step.BODY:
		_say("Choose a body before you draw cards.")
	elif step == Step.CARDS and _dealt < 0.0:
		_dealt = _step_time
		_came = range(n.hand.size()).map(func(i): return _step_time + i * BETWEEN)
	elif step == Step.CARDS and not n.get("redrawn", false):
		var held: int = n.hand.filter(func(id): return keeps.has(id)).size()
		if creatures.redraw(0, keeps):
			_came = range(n.hand.size()).map(func(i): return _step_time + (i - held) * BETWEEN if i >= held else _step_time - 10.0)
			keeps.clear()
			_from = clampi(held - 2, 0, maxi(n.hand.size() - CELLS, 0))
			_say("You have already used your redraw.")
		else:
			_say("You are keeping every card. Unmark the ones you want to redraw.")
	elif step == Step.CARDS:
		_say("You have no redraws left.")


## The bell ends a step.
func _ring() -> void:
	_rung = 0.0
	match step:
		Step.BODY:
			creatures.choose_body(0, picked)
			seats[0].phase = "cards"
			var home := creatures.spawn_of(picked)
			var last := seats.size() - 1
			var met := false
			for i in range(1, last):
				if creatures.nations[i].body == "":
					_choose(i, ["land", "sea", "deep"])
					_stands[i].show_creature(creatures.creature(i))
				met = met or creatures.spawn_of(creatures.nations[i].body) == home
			met = met or creatures.nations[last].body != "" and creatures.spawn_of(creatures.nations[last].body) == home
			if creatures.nations[last].body == "" or not met:
				# Whoever sits last goes where the player goes if nobody else does.
				_choose(last, ["land", "sea", "deep"] if met else [home])
				_stands[last].show_creature(creatures.creature(last))
			_go(Step.CARDS)
			_say("Click the crate to draw your cards.")
		Step.CARDS:
			if _dealt < 0.0:
				_say("Draw your cards from the crate first.")
			elif not creatures.is_full(0):
				_say("You can play %d more. Drop a card into the cauldron." % creatures.plays_left(0))
			else:
				_name.placeholder_text = creatures.creature(0).kind
				_go(Step.NAME)
				_name.grab_focus()
		Step.NAME:
			creatures.call_it(0, _name.text)
			if creatures.finish(0):
				seats[0].phase = "ready"
				for i in range(1, seats.size()):
					while seats[i].phase != "ready":
						_move(i)
				_go(Step.REVEAL)
				grab_focus()
				_take_picture()
		Step.REVEAL:
			if _step_time < STAMPED:
				# Seen enough of the stamp.
				if _step_time > 0.4 and not _taking:
					_step_time = STAMPED
			elif _step_time > STAMPED + 0.8:
				started.emit(result())


func _go(to: Step) -> void:
	step = to
	_step_time = 0.0
	_from = 0
	_slide = 0.0
	_held = ""
	_name.visible = step == Step.NAME
	for stand in _stands:
		stand.alive = true


## What the match needs to know.
func result() -> Dictionary:
	return {"homes": creatures.nations.map(func(n): return creatures.spawn_of(n.body)), "tempers": seats.map(func(s): return s.temper), "creatures": creatures.to_dict()}


## Stamps the finished creature into the album.
func _take_picture() -> void:
	_taking = true
	var stand := _stands[0]
	var made := creatures.creature(0)
	var home := creatures.spawn_of(made.body)
	_page = {"name": made.name, "kind": made.kind, "body": made.body, "home": home, "day": Time.get_date_string_from_system()}
	_photo = null
	stand.show_creature(made)
	while not stand.ready_to_see():
		await get_tree().process_frame
	# It holds still and looks at the camera.
	stand.yaw = 0.6 + PI
	stand.bounce = 0.0
	stand._place()
	stand.alive = false
	for i in 3:
		await get_tree().process_frame
	var seen := stand.get_texture().get_image() if DisplayServer.get_name() != "headless" else null
	stand.alive = true
	var image := _develop(seen) if seen else null
	_photo = ImageTexture.create_from_image(image) if image else picture("body_" + made.body)
	_step_time = 0.0
	if album:
		var err := album.add(made, home, image)
		if err != OK:
			_say("The picture could not be kept: %s" % error_string(err))
	_taking = false


## The creature in front of the cellar, as it hung over the pot, with somebody at the edge who wasn't asked.
func _develop(seen: Image) -> Image:
	var corner := Vector2i((STAGE.position / ART).round())
	var out := _painted("room").get_region(Rect2i(corner, Vector2i((STAGE.size / ART).round())))
	var guy := _painted("guy")
	guy.resize(roundi(guy.get_width() * 0.75), roundi(guy.get_height() * 0.75), Image.INTERPOLATE_NEAREST)
	for y in guy.get_height():
		for x in mini(guy.get_width(), 40):
			guy.set_pixel(x, y, guy.get_pixel(x, y) * Color(0.33, 0.33, 0.43))
	out.blend_rect(guy, Rect2i(Vector2i.ZERO, guy.get_size()), Vector2i(GUY / ART) - corner)
	var pot := _painted("cauldron")
	out.blend_rect(pot, Rect2i(Vector2i.ZERO, pot.get_size()), Vector2i(POT.position / ART) - corner)
	if out.get_size() != seen.get_size():
		out.resize(seen.get_width(), seen.get_height(), Image.INTERPOLATE_NEAREST)
	seen.convert(Image.FORMAT_RGBA8)
	out.blend_rect(seen, Rect2i(Vector2i.ZERO, seen.get_size()), Vector2i.ZERO)
	return out


func _painted(id: String) -> Image:
	var out := WGStone.texture("lobby_" + id).get_image()
	if out.is_compressed():
		out.decompress()
	out.convert(Image.FORMAT_RGBA8)
	return out


func scroll(by: int) -> void:
	var to := clampi(_from + by, 0, maxi(_items().size() - CELLS, 0))
	_slide += to - _from
	_from = to


func _show_pick() -> void:
	_stands[0].show_creature(creatures.make(picked, []) if step == Step.BODY else creatures.creature(0))


func _say(text: String) -> void:
	_message = text
	_said = 4.5


## What lies in the bar at the top.
func _items() -> Array:
	match step:
		Step.BODY:
			return creatures.bodies.keys()
		Step.CARDS:
			return creatures.nations[0].hand if _dealt >= 0.0 else []
	return creatures.nations[0].cards


# --- Time and hands ------------------------------------------------------------------------

func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	_time += delta
	_step_time += delta
	_said = maxf(_said - delta, 0.0)
	_rung += delta
	_splash += delta
	_slide = lerpf(_slide, 0.0, 1.0 - exp(-delta * 12.0))
	_brew = _brew.lerp(_brew_to, 1.0 - exp(-delta * 3.0))
	_blink -= delta
	if _blink < -0.16:
		_blink = 3.0 + 5.0 * WGHash.unit(71, int(_time * 10.0))
	var there := ((_mouse - _v(GUY + Vector2(180, 160))) / maxf(size.x, 1.0)).limit_length(1.0) if _mouse.x > -500.0 else Vector2.ZERO
	_look = _look.lerp(there, 1.0 - exp(-delta * 1.6))
	_others_play(delta)
	if step == Step.CARDS:
		# The cards show what each of them would make of the creature as it is now.
		var n := creatures.nations[0]
		var now := str([n.cards, n.hand, WGView3D.pixelated])
		if now != _tried:
			_tried = now
			_photos.try_on(creatures, 0, n.hand + n.cards)
	queue_redraw()


func _has_point(point: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(point)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = event.position
		_moved = _moved or _mouse.distance_to(_grab) > 8.0
		_feel()
	elif event is InputEventMouseButton:
		_mouse = event.position
		_feel()
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			scroll(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_grab = _mouse
			_moved = false
			if _over.get("what", "") in ["card", "body"]:
				_held = _over.id
			elif _over:
				press(_over.what, _over.id)
		elif event.button_index == MOUSE_BUTTON_LEFT and _held != "":
			var id := _held
			_held = ""
			var what := "body" if step == Step.BODY else "card"
			if not _moved:
				press(what, id)
			elif _r(POT.merge(STAGE)).has_point(_mouse):
				if what == "body":
					press(what, id)
				else:
					play(id)
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_LEFT:
				scroll(-1)
			KEY_RIGHT:
				scroll(1)
			KEY_ENTER, KEY_KP_ENTER:
				if not event.echo:
					press("bell")
			_:
				return
	accept_event()


## Finds what is under the hand.
func _feel() -> void:
	_over = {}
	for i in range(_hits.size() - 1, -1, -1):
		if _hits[i].box.has_point(_mouse):
			_over = _hits[i]
			break
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if _over else CURSOR_ARROW


func _is_over(what: String, id := "") -> bool:
	return _over.get("what", "") == what and _over.id == id


func _hit(box: Rect2, what: String, id := "") -> void:
	_hits.append({"box": _r(box), "what": what, "id": id})


# --- From the picture to the window ----------------------------------------------------------

func _s() -> float:
	return minf(size.x / ROOM.x, size.y / ROOM.y)


func _v(p: Vector2) -> Vector2:
	return (size - ROOM * _s()) * 0.5 + p * _s()


func _r(box: Rect2) -> Rect2:
	return Rect2(_v(box.position), box.size * _s())


func _line(at: Vector2, text: String, px: float, color := WGStone.TEXT, wide := -1.0, side := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	WGStone.line(self, _v(at), text, roundi(px * _s()), color, wide * _s() if wide > 0.0 else -1.0, side)


func _lines(at: Vector2, text: String, px: float, wide: float, color := WGStone.TEXT) -> float:
	return WGStone.lines(self, _v(at), text, roundi(px * _s()), wide * _s(), color) / _s()


func _head(at: Vector2, text: String, px: float, color := WGStone.AMBER, wide := -1.0, side := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	WGStone.heading(self, _v(at), text, maxi(roundi(px * _s()), 8), color, wide * _s() if wide > 0.0 else -1.0, side)


## A block of painted pixels.
func _dot(at: Vector2, wide: float, high: float, color: Color) -> void:
	draw_rect(_r(Rect2((at / ART).floor() * ART, Vector2(wide, high) * ART)), color)


func _art(id: String, at: Vector2, tint := Color.WHITE, scale_by := 1.0) -> void:
	var picture := WGStone.texture("lobby_" + id)
	draw_texture_rect(picture, _r(Rect2(at, picture.get_size() * ART * scale_by)), false, tint)


# --- Drawing -------------------------------------------------------------------------------

func _draw() -> void:
	_hits.clear()
	draw_set_transform(Vector2.ZERO)
	_draw_room()
	_draw_guy()
	_draw_pot()
	if step == Step.REVEAL:
		_draw_reveal()
	else:
		_draw_seats()
		_draw_stage()
		_draw_crate()
		_draw_played()
		_draw_panel()
	if step == Step.NAME:
		_draw_tag()
	_draw_steps()
	_draw_bell()
	_draw_bar()
	_draw_held()
	if step == Step.REVEAL and _step_time < STAMPED:
		_draw_album()
	if _said > 0.0:
		var wide := WGStone.width(_message, roundi(24 * _s())) / _s() + 50.0
		var box := Rect2(800.0 - wide * 0.5, 184, wide, 40)
		draw_set_transform(Vector2.ZERO)
		WGStone.slab(self, _r(box))
		_line(box.position + Vector2(0, 28), _message, 24, Color(1.0, 0.88, 0.66, minf(_said * 2.0, 1.0)), wide, HORIZONTAL_ALIGNMENT_CENTER)


## The painted cellar. In a window of another shape the walls and the table go on, mirrored.
func _draw_room() -> void:
	var room := WGStone.texture("lobby_room")
	var whole := room.get_size()
	var box := _r(Rect2(Vector2.ZERO, ROOM))
	draw_rect(Rect2(Vector2.ZERO, size), Color("#0b0d0c"))
	for x: int in [0, -1, 1]:
		for y: int in [0, -1, 1]:
			if (x and box.position.x < 1.0) or (y and box.position.y < 1.0):
				continue
			var part := Rect2(box.position + box.size * Vector2(x, y), box.size)
			# A negative width turns the picture around.
			draw_texture_rect_region(room, part, Rect2(0, 0, -whole.x if x else whole.x, -whole.y if y else whole.y), Color.WHITE if x == 0 and y == 0 else Color(0.6, 0.6, 0.6))


## He watches. Most of him is lost in the dark of his arch.
func _draw_guy() -> void:
	var breath := floorf(sin(_time * 1.1) * 1.2) * ART
	var lean := roundf(_look.x * 5.0) * ART
	var at := GUY + Vector2(lean, breath + 4.0)
	var fire := 0.02 * sin(_time * 7.0) + 0.02 * sin(_time * 11.3)
	_art("guy", at, Color(0.33 + fire, 0.33 + fire, 0.43), 0.75)
	var one := ART * 0.75
	# The growths glow by themselves.
	for g: Array in [[Vector2(116, 25), 21.0], [Vector2(79, 41), 10.0], [Vector2(147, 43), 11.0], [Vector2(45, 97), 11.0], [Vector2(30, 107), 8.0], [Vector2(134, 113), 5.0]]:
		var pulse := 0.055 + 0.02 * sin(_time * 1.7 + g[0].x)
		for k in 4:
			draw_circle(_v(at + g[0] * one), g[1] * one * (1.0 + k * 0.45) * _s(), Color(0.62, 0.32, 1.0, pulse))
	if _blink > 0.0:
		_draw_eye(at + Vector2(93, 91) * one + _look * 5.0)
	# The table stands in front of him.
	var room := WGStone.texture("lobby_room")
	draw_texture_rect_region(room, _r(Rect2(840, TABLE, 480, 60)), Rect2(840 / ART, TABLE / ART, 480 / ART, 60 / ART))


## One eye: a small white-hot star, with a long thin streak rising past the cap and a shorter one below that
## sway like smoke.
func _draw_eye(at: Vector2) -> void:
	var violet := Color.from_hsv(278.0 / 360.0, 0.72, 1.0)
	for k in 5:
		draw_circle(_v(at), (5.0 + k * 6.0) * _s(), Color(violet, 0.09))
	for way: Array in [[-1.0, 168.0], [1.0, 62.0]]:
		var steps := int(way[1] / ART)
		for i in range(1, steps):
			var t := float(i) / steps
			var sway := sin(_time * 1.3 + t * 4.2 * way[0]) * 9.0 * t * t + sin(_time * 2.1 + t * 9.0) * 2.5 * t
			var alpha := pow(1.0 - t, 1.5) * 0.72
			var spot := at + Vector2(sway, way[0] * i * ART)
			_dot(spot - Vector2(ART * 0.5, 0), 2.0 if t < 0.35 else 1.0, 1.0, Color(violet.lerp(Color.WHITE, 0.55 * (1.0 - t)), alpha))
	var s := _s()
	var twinkle := 1.0 + 0.08 * sin(_time * 5.0)
	for one: Array in [[1.0, violet], [0.6, Color("#f4e6ff")]]:
		var r: float = one[0] * twinkle
		var points := PackedVector2Array()
		for i in 8:
			var reach: float = [17.0, 3.6, 10.0, 3.6, 13.0, 3.6, 22.0, 3.6][i] * r
			points.append(_v(at) + Vector2.UP.rotated(TAU * i / 8.0) * reach * s)
		draw_colored_polygon(points, one[1])
	draw_circle(_v(at), 3.4 * s, Color.WHITE)


## The pot over its fire. The brew takes the color of whatever fell in last.
func _draw_pot() -> void:
	_draw_fire(0, 90, 420.0, 850.0, 330.0)
	_art("cauldron", Vector2(482, 480))
	_draw_fire(100, 60, 330.0, 868.0, 170.0)
	var dark := _brew.darkened(0.45)
	for y in range(-9, 10):
		var half := roundf(47.0 * sqrt(1.0 - pow(y / 10.0, 2.0)))
		var wave := roundf(sin(_time * 1.6 + y * 0.8) * 1.4)
		_dot(MOUTH + Vector2(-half * ART, y * ART), half * 2.0, 1.0, dark.lerp(_brew, 0.45 + 0.05 * y))
		_dot(MOUTH + Vector2((-half * 0.55 + wave * 3.0) * ART, y * ART), half * 0.7, 1.0, Color(_brew.lightened(0.25), 0.22))
	for i in 11:
		var life := fposmod(_time * (0.5 + 0.35 * WGHash.unit(85, i)) + WGHash.unit(86, i), 1.0)
		var round := int(_time * (0.5 + 0.35 * WGHash.unit(85, i)) + WGHash.unit(86, i))
		var at := MOUTH + Vector2((WGHash.unit(87, i, round) - 0.5) * 190.0, (WGHash.unit(88, i, round) - 0.5) * 28.0)
		var r := (4.0 + 9.0 * WGHash.unit(89, i)) * minf(life * 1.6, 1.0)
		if life < 0.8:
			draw_circle(_v(at), r * _s(), dark)
			draw_circle(_v(at), (r - 2.0) * _s(), _brew.lightened(0.12))
			draw_circle(_v(at + Vector2(-r, -r) * 0.35), r * 0.25 * _s(), Color(1, 1, 1, 0.8))
		else:
			draw_arc(_v(at), r * (1.0 + (life - 0.8) * 3.0) * _s(), PI, TAU, 9, Color(_brew.lightened(0.4), (1.0 - life) * 4.0), 2.0 * _s())
	# Steam that curls, and sparks when something fell in.
	for i in 16:
		var life := fposmod(_time * 0.16 + i / 16.0, 1.0)
		var x := MOUTH.x + (WGHash.unit(90, i) - 0.5) * 170.0 + sin(life * 5.0 + i * 1.7 + _time * 0.4) * 34.0 * life
		var wide := 6.0 + 15.0 * life
		_dot(Vector2(x - wide * ART * 0.5, MOUTH.y - 10.0 - life * 330.0), wide, 3.0 + 3.0 * life, Color(_brew.lerp(Color("#cfd6c4"), 0.6), 0.10 * sin(life * PI)))
	if _splash < 0.9:
		for i in 26:
			var way := Vector2.UP.rotated((WGHash.unit(91, i) - 0.5) * 2.0) * (260.0 + 240.0 * WGHash.unit(92, i))
			var at := MOUTH + way * _splash + Vector2(0, 620.0 * _splash * _splash)
			_dot(at, 2.0, 2.0, Color(_brew_to.lightened(0.35), 1.0 - _splash))


## Flames, as blocks that climb and cool down.
func _draw_fire(first: int, count: int, across: float, ground: float, tall: float) -> void:
	for i in range(first, first + count):
		var speed := 0.9 + 0.5 * WGHash.unit(81, i)
		var life := fposmod(_time * speed + WGHash.unit(82, i), 1.0)
		var x := (WGHash.unit(83, i) - 0.5) * across
		var high := tall * (0.55 + 0.45 * WGHash.unit(84, i)) * (1.0 - absf(x) / across * 0.5)
		var wide := roundf(lerpf(8.0, 1.0, life))
		var hot := Color("#ffe08a").lerp(Color("#ff7a1c"), minf(life * 2.0, 1.0)).lerp(Color("#8a1f10"), maxf(life * 2.0 - 1.0, 0.0))
		_dot(Vector2(720.0 + x - wide * ART * 0.5 + sin(_time * 6.0 + i) * 7.0 * life, ground - life * high), wide, roundf(lerpf(7.0, 2.0, life)), Color(hot, 0.92 * (1.0 - life * life)))


func _stand_box(i: int, box: Rect2, tint := Color.WHITE) -> void:
	if _stands[i].has_picture():
		draw_texture_rect(_stands[i].get_texture(), _r(box), false, tint)


## The creature in the steam over the pot, and what it is called.
func _draw_stage() -> void:
	var bob := sin(_time * 1.4) * 5.0
	_stand_box(0, Rect2(STAGE.position + Vector2(0, bob), STAGE.size))
	var made := creatures.make(picked, []) if step == Step.BODY else creatures.creature(0)
	var title: String = made.get("name", "")
	if step == Step.NAME and WGAlbum.tidy(_name.text) != "":
		title = WGAlbum.tidy(_name.text)
	_head(Vector2(STAGE.position.x - 60, 252), title, 30, WGStone.AMBER, STAGE.size.x + 120, HORIZONTAL_ALIGNMENT_CENTER)


## Everybody at the table, two by two down the left side.
func _draw_seats() -> void:
	_line(Vector2(20, 206), "Players", 21, WGStone.MUTED)
	for i in seats.size():
		var box := Rect2(16 + (i % 2) * 146, 216 + (i / 2) * 104, 140, 98)
		draw_set_transform(Vector2.ZERO)
		WGStone.slab(self, _r(box))
		var color := colors[i % colors.size()]
		draw_rect(_r(Rect2(box.position + Vector2(7, 7), Vector2(126, 5))), color)
		var view := Rect2(box.position + Vector2(25, 14), Vector2(90, 58))
		if i > 0 and not can_see(i) and creatures.nations[i].body != "":
			draw_texture_rect(WGStone.texture("lobby_cloth"), _r(view), false)
		elif i > 0 or seats[0].shows:
			_stand_box(i, view)
		else:
			draw_texture_rect(WGStone.texture("lobby_cloth"), _r(view), false)
		_line(box.position + Vector2(9, 28), "You" if i == 0 else str(i + 1), 18, color.lightened(0.45))
		var state: String = {"body": "Choosing", "cards": "Waiting" if step == Step.BODY else "Cards", "again": "Redraw", "ready": "Ready"}[seats[i].phase]
		if i == 0:
			var over := _is_over("share")
			_line(box.position + Vector2(0, 88), "Shown" if seats[0].shows else "Hidden", 18, Color.WHITE if over else (WGStone.GOOD if seats[0].shows else WGStone.MUTED), 140, HORIZONTAL_ALIGNMENT_CENTER)
			if _flag:
				draw_texture_rect(_flag, _r(Rect2(box.position + Vector2(103, 15), Vector2(30, 20))), false)
			_hit(box, "share")
		else:
			var over := _is_over("temper", str(i))
			_line(box.position + Vector2(9, 88), _temper(i).name, 18, Color.WHITE if over else WGStone.AMBER)
			_line(box.position + Vector2(9, 88), state, 15, WGStone.GOOD if state == "Ready" else WGStone.MUTED, 122, HORIZONTAL_ALIGNMENT_RIGHT)
			_hit(box, "temper", str(i))
	if step != Step.BODY:
		return
	var y := 216 + ((seats.size() + 1) / 2) * 104 + 4.0
	if seats.size() < MOST_SEATS:
		_plate(Rect2(16, y, 140, 34), "Add an AI", "add")
	if seats.size() > 2:
		_plate(Rect2(162, y, 140, 34), "Remove an AI", "drop")


func _plate(box: Rect2, text: String, what: String, id := "") -> void:
	draw_set_transform(Vector2.ZERO)
	WGStone.plate(self, _r(box), _is_over(what, id))
	_line(box.position + Vector2(0, box.size.y * 0.5 + 7), text, 20, WGStone.TEXT, box.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	_hit(box, what, id)


func _draw_crate() -> void:
	var n := creatures.nations[0]
	var open: bool = step == Step.CARDS and (_dealt < 0.0 or not n.get("redrawn", false))
	var over := _is_over("crate")
	var lift := -8.0 if over and open else 0.0
	_art("crate", CRATE.position + Vector2(0, lift + (sin(_time * 5.0) * 2.0 if open and _dealt < 0.0 else 0.0)), Color.WHITE if open else Color(0.55, 0.55, 0.58))
	_hit(Rect2(CRATE.position + Vector2(28, 30), Vector2(240, 220)), "crate")
	var text := "Cards"
	if step == Step.CARDS:
		var away: int = n.hand.filter(func(id): return not keeps.has(id)).size()
		text = "Draw your %d cards" % n.hand.size() if _dealt < 0.0 else ("Redraw %d, keep %d" % [away, n.hand.size() - away] if open and away > 0 else ("Keeping all" if open else "No redraw left"))
	var wide := WGStone.width(text, roundi(21 * _s())) / _s() + 26.0
	var tag := Rect2(CRATE.position.x + 146 - wide * 0.5, 858, wide, 32)
	draw_set_transform(Vector2.ZERO)
	WGStone.strip(self, _r(tag))
	_line(tag.position + Vector2(0, 23), text, 21, WGStone.AMBER if open else WGStone.MUTED, wide, HORIZONTAL_ALIGNMENT_CENTER)


## What already went into the pot hangs left of the creature, with an empty frame for each card that still fits.
func _draw_played() -> void:
	if step != Step.CARDS:
		return
	var n := creatures.nations[0]
	var count: int = maxi(creatures.room(0) + n.cards.size() - creatures.filled(0), n.cards.size())
	var px := 0.92
	# Free places take little room below the cards.
	var empty: int = count - n.cards.size()
	var free := 420.0 - CARD.y * px
	var apart := minf(CARD.y * px + 8.0, (free - maxi(empty - 1, 0) * 36.0) / maxf(n.cards.size() - (0 if empty else 1), 1))
	for i in count:
		var at := Vector2(396, 206 + CARD.y * px * 0.5 + mini(i, n.cards.size()) * apart + maxi(i - n.cards.size(), 0) * 36.0)
		if i < n.cards.size():
			var id: String = n.cards[i]
			if _is_over("played", id):
				at.x += 10.0
			_place(_v(at), 0.0, px * _s(), 1.0)
			_draw_face(_face(id))
			draw_set_transform(Vector2.ZERO)
			_hit(Rect2(at - CARD * px * 0.5, CARD * px), "played", id)
		else:
			var hole := _r(Rect2(at - CARD * px * 0.5, CARD * px))
			draw_rect(hole, Color("#141814"))
			draw_rect(hole, Color(WGStone.RIM, 0.9), false, 2.0)
			_line(at + Vector2(-CARD.x * px * 0.5, -CARD.y * px * 0.5 + 24), "Room", 18, WGStone.MUTED, CARD.x * px, HORIZONTAL_ALIGNMENT_CENTER)


func _face(id: String) -> Dictionary:
	var face: Dictionary = creatures.cards[id].duplicate()
	face.label = "Creature card"
	face.corner = WGCreatures.SLOT_NAMES[face.slot]
	return face


## The slab on the right: everything about the body, or the card under the hand.
func _draw_panel() -> void:
	draw_set_transform(Vector2.ZERO)
	WGStone.slab(self, _r(PANEL))
	var at := PANEL.position + Vector2(18, 0)
	var wide := PANEL.size.x - 36.0
	var card := ""
	if step == Step.CARDS:
		card = _held if _held != "" else (_over.id if _over.get("what", "") in ["card", "played"] else "")
	if card != "":
		_place(_v(PANEL.position + Vector2(PANEL.size.x * 0.5, 208)), 0.0, 1.9 * _s(), 1.0)
		_draw_face(_face(card))
		draw_set_transform(Vector2.ZERO)
		var why := creatures.refusal(0, card) if creatures.nations[0].hand.has(card) else ""
		_lines(at + Vector2(0, 396), why if why != "" else ("Uses no place." if creatures.is_free(card) else "Changes the %s." % WGCreatures.SLOT_NAMES[creatures.cards[card].slot].to_lower()), 19, wide, WGStone.BAD if why != "" else WGStone.MUTED)
		return
	var id: String = _over.id if step == Step.BODY and _over.get("what", "") == "body" else picked
	var body: Dictionary = creatures.bodies[id]
	var made := creatures.make(id, []) if step == Step.BODY else creatures.creature(0)
	_head(at + Vector2(0, 40), body.name, 30)
	var y := 54.0 + _lines(at + Vector2(0, 54), body.text, 18, wide, WGStone.MUTED) + 8.0
	var home := creatures.spawn_of(id)
	draw_rect(_r(Rect2(at + Vector2(0, y), Vector2(wide, 74))), Color(SPAWN_COLORS[home].darkened(0.72), 0.95))
	draw_rect(_r(Rect2(at + Vector2(0, y), Vector2(5, 74))), SPAWN_COLORS[home])
	_line(at + Vector2(14, y + 23), "Spawns: " + WGCreatures.SPAWNS[home], 23, SPAWN_COLORS[home].lightened(0.25))
	_lines(at + Vector2(14, y + 30), SPAWN_WORDS[home], 16, wide - 20.0)
	y += 88.0
	for t: Array in [["speed", "Speed"], ["strength", "Strength"], ["toughness", "Toughness"], ["sight", "Sight"], ["stealth", "Stealth"]]:
		var v: float = made.traits[t[0]]
		_line(at + Vector2(0, y + 15), t[1], 18)
		var bar := Rect2(at + Vector2(102, y + 2), Vector2(wide - 142, 14))
		WGStone.hole(self, _r(bar))
		var fill := clampf(v / 2.0, 0.03, 1.0)
		draw_rect(_r(Rect2(bar.position + Vector2(2, 2), Vector2((bar.size.x - 4) * fill, 10))), WGStone.GOOD if v > 1.05 else (WGStone.BAD if v < 0.95 else WGStone.AMBER))
		_line(at + Vector2(0, y + 15), "%.1f" % v, 17, WGStone.MUTED, wide, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 24.0
	y += 6.0
	_line(at + Vector2(0, y + 16), "Draws %d cards, plays %d" % [creatures.draws_of(id), creatures.plays_of(id)], 20, WGStone.AMBER)
	var words: PackedStringArray = []
	for m: String in made.moves:
		words.append(WGCreatures.MOVES_SAID[m])
	_line(at + Vector2(0, y + 38), "It %s." % " and ".join(words), 18, WGStone.MUTED)


## Three planks that say where this evening is going.
func _draw_steps() -> void:
	for i in STEPS.size():
		var box := Rect2(1010 + i * 6, 650 + i * 56, 232, 48)
		var now := i == int(step)
		draw_set_transform(Vector2.ZERO)
		var back := step == Step.NAME and i == Step.CARDS
		if back:
			_hit(box, "back")
		WGStone.plate(self, _r(box), now or _is_over("back") and back, i > int(step))
		_head(box.position + Vector2(20, 34), STEPS[i], 25, WGStone.AMBER if now else (WGStone.GOOD if i < int(step) else WGStone.MUTED))


func _draw_bell() -> void:
	var over := _is_over("bell")
	var swing := sin(_rung * 14.0) * 0.32 * exp(-_rung * 2.2) + (sin(_time * 3.0) * 0.03 if over else 0.0)
	var picture := WGStone.texture("lobby_bell")
	# Hangs from its rope and swings around the upper end.
	draw_set_transform(_v(Vector2(1440, 622)), swing, Vector2.ONE * _s())
	draw_texture_rect(picture, Rect2(-105, 0, 210, 260), false, Color(1.15, 1.15, 1.15) if over else Color.WHITE)
	draw_set_transform(Vector2.ZERO)
	_hit(BELL, "bell")
	var text: String = ["Take this body", "Creature is done", "Confirm", "Start the match"][step]
	var box := Rect2(1340, 862, 200, 32)
	WGStone.strip(self, _r(box))
	_line(box.position + Vector2(0, 23), text, 21, Color.WHITE if over else WGStone.AMBER, 200, HORIZONTAL_ALIGNMENT_CENTER)


## The long bar: bodies first, then the cards.
func _draw_bar() -> void:
	draw_set_transform(Vector2.ZERO)
	var wide := Rect2(Vector2(0, _r(BAR).position.y), Vector2(size.x, BAR.size.y * _s()))
	WGStone.slab(self, wide)
	if wide.position.y > 1.0:
		WGStone.wall(self, Rect2(0, 0, size.x, wide.position.y), 0.6)
	var items := _items()
	var most := maxi(items.size() - CELLS, 0)
	for side: int in [-1, 1]:
		var middle := Vector2(46 if side < 0 else 1554, 88)
		var use := (_from > 0) if side < 0 else (_from < most)
		var color := (WGStone.AMBER if _is_over("scroll", str(side)) else Color("#8d9a7c")) if use else Color("#3f443a")
		var points := PackedVector2Array([_v(middle + Vector2(26 * side, 0)), _v(middle + Vector2(-20 * side, -50)), _v(middle + Vector2(-20 * side, 50))])
		draw_colored_polygon(points, color)
		points.append(points[0])
		draw_polyline(points, WGStone.DARK, 3.0)
		if use:
			_hit(Rect2(middle - Vector2(42, 74), Vector2(84, 148)), "scroll", str(side))
	for k in CELLS:
		WGStone.hole(self, _r(Rect2(CELL.position + Vector2(k * 236.0, 0), CELL.size)))
	if items.is_empty():
		_line(Vector2(0, 98), "Click the crate to draw your cards" if step == Step.CARDS else "", 26, WGStone.MUTED, 1600, HORIZONTAL_ALIGNMENT_CENTER)
	for i in items.size():
		var k := i - _from + _slide
		if k < -0.35 or k > CELLS - 0.65 or (items[i] == _held and _moved):
			continue
		var box := Rect2(CELL.position + Vector2(k * 236.0, 0), CELL.size)
		if step == Step.BODY:
			_draw_body_cell(items[i], box)
		else:
			var came := _ease(clampf((_step_time - _came[i]) / DEALT, 0.0, 1.0)) if step == Step.CARDS and i < _came.size() else 1.0
			if came <= 0.0:
				continue
			if came < 1.0:
				# Out of the crate, turning over on the way.
				_place(_v((CRATE.get_center()).lerp(box.get_center(), came)), (1.0 - came) * -0.6, _s(), absf(cos((1.0 - came) * PI)))
				if came < 0.5:
					_draw_back()
				else:
					_draw_face(_face(items[i]))
				draw_set_transform(Vector2.ZERO)
				continue
			_draw_card_cell(items[i], box)


func _cell_picture(id: String, box: Rect2, color: Color, lit: bool) -> void:
	draw_rect(_r(box.grow(-2)), color.darkened(0.55) if not lit else color.darkened(0.3))
	var view := Rect2(box.position + Vector2(8, 8), Vector2(145, 90))
	draw_rect(_r(view.grow(2)), WGStone.DARK)
	var art := picture(id)
	if art:
		draw_texture_rect(art, _r(view), false)


func _draw_body_cell(id: String, box: Rect2) -> void:
	var body: Dictionary = creatures.bodies[id]
	var home := creatures.spawn_of(id)
	var over := _is_over("body", id)
	_cell_picture("body_" + id, box, SPAWN_COLORS[home].darkened(0.35), over or id == picked)
	if id == picked:
		draw_rect(_r(box.grow(-2)), WGStone.AMBER, false, 4.0 * _s())
	_draw_spawn(home, box.position + Vector2(191, 44))
	_line(box.position + Vector2(156, 92), WGCreatures.SPAWNS[home], 17, SPAWN_COLORS[home].lightened(0.3), 70, HORIZONTAL_ALIGNMENT_CENTER)
	_line(box.position + Vector2(9, 122), body.name, 25, WGStone.TEXT)
	var traits: Dictionary = creatures.make(id, []).traits
	_line(box.position + Vector2(9, 145), "Spd %.1f   Str %.1f   Tgh %.1f" % [traits.speed, traits.strength, traits.toughness], 18, WGStone.AMBER)
	_hit(box, "body", id)


## A paper tag on two strings. The field for the name lies on it.
func _draw_tag() -> void:
	draw_set_transform(Vector2.ZERO)
	for x: float in [TAG.position.x + 60, TAG.end.x - 60]:
		draw_line(_v(Vector2(lerpf(x, 720.0, 0.18), 566)), _v(Vector2(x, TAG.position.y + 14)), Color("#a5895a"), 3.0 * _s())
	draw_rect(_r(Rect2(TAG.position + Vector2(5, 7), TAG.size)), Color(0, 0, 0, 0.4))
	draw_rect(_r(TAG.grow(3)), INK)
	draw_rect(_r(TAG), PAPER)
	for x: float in [TAG.position.x + 60, TAG.end.x - 60]:
		draw_circle(_v(Vector2(x, TAG.position.y + 14)), 6.0 * _s(), INK)
	var letters := roundi(20 * _s())
	draw_string(text_font(), _v(TAG.position + Vector2(0, 30)), "Name your creature", HORIZONTAL_ALIGNMENT_CENTER, TAG.size.x * _s(), letters, INK)
	draw_rect(_r(Rect2(TAG.position + Vector2(24, 86), Vector2(TAG.size.x - 48, 2))), Color(INK, 0.6))
	draw_string(text_font(), _v(TAG.position + Vector2(0, 114)), "Optional", HORIZONTAL_ALIGNMENT_CENTER, TAG.size.x * _s(), roundi(17 * _s()), Color(INK, 0.7))
	var field := _r(Rect2(TAG.position + Vector2(20, 36), Vector2(TAG.size.x - 40, 50)))
	var size_now := roundi(28 * _s())
	if _name.get_theme_font_size("font_size") != size_now:
		_name.add_theme_font_size_override("font_size", size_now)
	if _name.position != field.position or _name.size != field.size:
		_name.position = field.position
		_name.size = field.size


## A flash, then the picture comes down on the last page of the handbook.
func _draw_album() -> void:
	draw_set_transform(Vector2.ZERO)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.03, 0.03, 0.72 * clampf((STAMPED - _step_time) * 3.0, 0.0, 1.0)))
	var gone := clampf((_step_time - STAMPED + 0.35) / 0.35, 0.0, 1.0)
	var drop := Vector2(0, 760.0 * gone * gone)
	draw_rect(_r(Rect2(Vector2(372, 206) + drop, Vector2(856, 640))), Color("#3a2a1c"))
	for side in 2:
		var leaf := Rect2(Vector2(388 + side * 414, 220) + drop, Vector2(410, 610))
		draw_rect(_r(leaf), Color("#cdb98a"))
		for k in 5:
			var by := 410.0 - (k + 1) * 9.0 if side == 0 else k * 9.0
			draw_rect(_r(Rect2(leaf.position + Vector2(by, 0), Vector2(9, 610))), Color(0.2, 0.12, 0.05, 0.05 * ((k + 1) if side == 0 else (5 - k))))
	_head(Vector2(398, 300) + drop, "Creatures you made", 34, Color("#5d3a1c"), 390, HORIZONTAL_ALIGNMENT_CENTER)
	for k in 9:
		draw_rect(_r(Rect2(Vector2(428, 350 + k * 48) + drop, Vector2(320, 2))), Color(0.3, 0.2, 0.1, 0.25))
	var t := clampf((_step_time - 0.35) / 0.3, 0.0, 1.0)
	if t > 0.0 and _photo:
		var hit := maxf(1.0 - absf(_step_time - 0.70) * 8.0, 0.0)
		var wide := WGPaper.STAMP * 1.75 * (1.0 + (1.0 - t * t) * 1.4)
		var middle := Vector2(1006, 520) + drop + Vector2(0, 6.0 * hit)
		WGPaper.stamp(self, _page, _photo, _r(Rect2(middle - wide * 0.5, wide)), 0.05 - (1.0 - t) * 0.3, t)
	if _step_time < 0.35:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.98, 0.9, 1.0 - _step_time / 0.35))


## A sign for where a body starts: a hill in the sun, waves, or a cave with something in it.
func _draw_spawn(home: String, at: Vector2) -> void:
	var c: Color = SPAWN_COLORS[home]
	draw_circle(_v(at), 27.0 * _s(), WGStone.DARK)
	draw_circle(_v(at), 24.0 * _s(), c.darkened(0.55))
	match home:
		"land":
			draw_circle(_v(at + Vector2(9, -9)), 6.0 * _s(), Color("#ffd97a"))
			draw_colored_polygon(PackedVector2Array([_v(at + Vector2(-20, 11)), _v(at + Vector2(-6, -8)), _v(at + Vector2(3, 3)), _v(at + Vector2(9, -2)), _v(at + Vector2(20, 11)), _v(at + Vector2(0, 20))]), c)
		"sea":
			for row in 3:
				var points := PackedVector2Array()
				for i in 9:
					points.append(_v(at + Vector2(-16 + i * 4, -9 + row * 9 + sin(i * 1.6 + _time * 2.0 + row) * 3.0)))
				draw_polyline(points, c.lightened(0.1 * row), 3.0 * _s())
		_:
			draw_colored_polygon(PackedVector2Array([_v(at + Vector2(-18, 14)), _v(at + Vector2(-13, -6)), _v(at + Vector2(0, -18)), _v(at + Vector2(13, -6)), _v(at + Vector2(18, 14))]), Color("#0b0810"))
			for x: float in [-6.0, 6.0]:
				draw_circle(_v(at + Vector2(x, 2)), 2.6 * _s(), c.lightened(0.4))


func _draw_card_cell(id: String, box: Rect2) -> void:
	var card: Dictionary = creatures.cards[id]
	var over := _is_over("card", id)
	var mine: bool = step == Step.CARDS
	var refused: bool = mine and creatures.refusal(0, id) != ""
	_cell_picture(id, box, Color(str(card.color)), over)
	var kept: bool = mine and keeps.has(id)
	var redrawn: bool = creatures.nations[0].get("redrawn", false)
	_line(box.position + Vector2(158, 26), WGCreatures.SLOT_NAMES[card.slot], 17, WGStone.TEXT, 66, HORIZONTAL_ALIGNMENT_CENTER)
	if mine and not redrawn:
		var mark := box.position + Vector2(191, 54)
		draw_circle(_v(mark), 15.0 * _s(), WGStone.DARK)
		draw_circle(_v(mark), 12.0 * _s(), WGStone.GOOD if kept else Color("#3a3f36"))
		_line(box.position + Vector2(158, 90), "Keep" if kept else "Swap", 18, WGStone.GOOD if kept else WGStone.MUTED, 66, HORIZONTAL_ALIGNMENT_CENTER)
	if kept:
		draw_rect(_r(box.grow(-2)), WGStone.GOOD, false, 4.0 * _s())
	var letters := 21.0
	while letters > 13.0 and WGStone.width(card.name, roundi(letters * _s())) > 214.0 * _s():
		letters -= 1.0
	_line(box.position + Vector2(9, 117), card.name, letters, WGStone.TEXT)
	_lines(box.position + Vector2(9, 120), card.rule, 14, 214, WGStone.AMBER)
	if refused:
		draw_rect(_r(box), Color(0.08, 0.09, 0.08, 0.55))
	if mine:
		_hit(box, "card", id)


## The card in the hand.
func _draw_held() -> void:
	if _held == "" or not _moved:
		return
	var face := _face(_held) if step == Step.CARDS else {"id": "body_" + _held, "name": creatures.bodies[_held].name, "text": creatures.bodies[_held].text, "color": creatures.bodies[_held].paint.main,
		"label": "Body", "corner": WGCreatures.SPAWNS[creatures.spawn_of(_held)], "rule": WGCreatures.describe(creatures.make(_held, []))}
	var over := _r(POT.merge(STAGE)).has_point(_mouse)
	if over:
		_glow(_mouse, _s(), 1.0, 0.8)
	_place(_mouse, 0.05 * sin(_time * 4.0), _s(), 1.0)
	_draw_face(face)
	draw_set_transform(Vector2.ZERO)


## All creatures side by side. Those under a cloth stay there until they meet somebody.
func _draw_reveal() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.04, 0.04, 0.45 * minf(_step_time * 2.0, 1.0)))
	var count := seats.size()
	var rows := 1 if count <= 4 else 2
	var across := ceili(float(count) / rows)
	var room := Rect2(16, 236, 1280, 424)
	var cell := Vector2(minf(room.size.x / across, 420.0), room.size.y / rows)
	for i in count:
		var row := i / across
		var here := mini(across, count - row * across)
		var middle := room.position + Vector2(room.size.x * 0.5 + (i % across - (here - 1) * 0.5) * cell.x, row * cell.y)
		var box := Rect2(middle - Vector2(cell.x * 0.5 - 5.0, 0), cell - Vector2(10, 8))
		var up := _ease(clampf((_step_time - STAMPED - 0.12 * i) / 0.5, 0.0, 1.0))
		draw_set_transform(Vector2.ZERO)
		WGStone.slab(self, _r(box))
		draw_rect(_r(Rect2(box.position + Vector2(8, 8), Vector2(box.size.x - 16, 5))), colors[i % colors.size()])
		var words := 74.0
		var high := box.size.y - words - 18.0
		var view := Rect2(box.position + Vector2(box.size.x * 0.5 - high * 0.667, 16), Vector2(high * 1.333, high))
		var home := creatures.spawn_of(creatures.nations[i].body)
		draw_rect(_r(Rect2(box.position + Vector2(8, 15), Vector2(box.size.x - 16, high))), SPAWN_COLORS[home].darkened(0.7) if can_see(i) else Color("#17131c"))
		if (seats[0].shows if i == 0 else can_see(i)):
			_stand_box(i, Rect2(view.position + Vector2(0, (1.0 - up) * 30.0), view.size), Color(1, 1, 1, up))
		else:
			draw_texture_rect(WGStone.texture("lobby_cloth"), _r(view), false, Color(1, 1, 1, up))
		var who := "You" if i == 0 else "Nation %d, %s" % [i + 1, _temper(i).name.to_lower()]
		if can_see(i):
			_draw_spawn(home, box.position + Vector2(box.size.x - 40, 47))
		_line(box.position + Vector2(12, box.size.y - 50), who, 18, colors[i % colors.size()].lightened(0.4))
		var title: String = creatures.creature(i).name if can_see(i) else "Hidden"
		var letters := 22.0
		# One line, or two small ones.
		while (letters > 17.0 and WGStone.width(title, roundi(letters * _s())) > (box.size.x - 24.0) * _s()) \
				or (letters > 11.0 and WGStone.width(title, roundi(letters * _s())) > (box.size.x - 24.0) * 1.6 * _s()):
			letters -= 1.0
		_lines(box.position + Vector2(12, box.size.y - 46), title, letters, box.size.x - 24.0)
		if i == 0:
			if _flag:
				draw_texture_rect(_flag, _r(Rect2(box.position + Vector2(12, 20), Vector2(48, 32))), false)
			_hit(box, "share")
	_plate(Rect2(1312, 200, 276, 40), "Hide my creature" if seats[0].shows else "Show my creature", "share")
