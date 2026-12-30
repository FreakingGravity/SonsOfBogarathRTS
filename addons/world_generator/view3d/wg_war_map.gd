@tool
class_name WGWarMap
extends Control
## The world as an old inked war map. From far away it takes the place of the 3D view of the surface: the hills
## flatten, the view turns to look straight down, and ink soaks through. Towns, armies and crystals on it are live.
##
## WGView3D owns one. It stays away until show_world() has given it a world.

## The camera distance where the map begins to show and where it is all there is, in widths of the world.
const BEGINS := 0.74
const WHOLE := 0.98
## The part of the world's plane that the paper covers. 0 to 1 is the world, the rest open sea.
const SHEET := Rect2(-0.45, -0.08, 1.9, 1.16)
## Pixels of the drawn sheet for the width of the world.
const DOTS := 2048.0
## Where the scroll, the compass and the list of signs lie. Ships keep away from them.
const SCROLL := Rect2(-0.375, 0.42, 0.33, 0.205)
const COMPASS := Vector2(1.235, 0.80)
const LIST := Rect2(-0.395, -0.028, 0.262, 0.245)
const NATION := "Nation %d"

## False keeps the 3D view at any distance.
var enabled := true:
	set(on):
		enabled = on
		view.wake()
## How much of the map shows, from 0 to 1.
var amount := 0.0
## The nation whose armies stand out, or -1.
var player := -1

var view: WGView3D
var _world: WGWorld
var _campaign: WGCampaign
var _survey: WGSurvey
var _task := -1
var _made: WGSurvey
var _stale := false
var _allowed := 0.0
var _clock := 0.0
var _paper := ColorRect.new()
var _marks := Control.new()
var _sheet: SubViewport
var _base: ColorRect
var _pen: Control


func _init(over: WGView3D) -> void:
	view = over
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true
	visible = false
	var look := ShaderMaterial.new()
	look.shader = preload("res://addons/world_generator/view3d/war_map.gdshader")
	_paper.material = look
	for part: Control in [_paper, _marks]:
		part.set_anchors_preset(PRESET_FULL_RECT)
		part.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(part)
	_marks.draw.connect(_draw_marks)


func _exit_tree() -> void:
	_wait()


func _wait() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Draws a world, or the same one again after it changed. The old map stays until the new one is ready.
func show_world(w: WGWorld, campaign: WGCampaign = null) -> void:
	if _world == null or w.final_seed != _world.final_seed or w.size != _world.size:
		_survey = null
	_world = w
	if campaign:
		_campaign = campaign
	_stale = true
	set_process(true)
	view.wake()


## True while the mapmaker is still at it.
func working() -> bool:
	return _world != null and (_stale or _task >= 0)


## True if the map is what the player looks at.
func shown() -> bool:
	return amount > 0.5


## True if nothing of the 3D view can be seen behind it.
func covers() -> bool:
	return amount >= 1.0


## How flat the hills are, from 0 to 1. They are gone before the paper is.
func flat() -> float:
	return smoothstep(0.0, 0.75, amount)


# --- Following the camera ------------------------------------------------------------------

func _can_show() -> bool:
	return enabled and _survey != null and view.terrain.relief != null and view.terrain.relief.layer < 0 and view.terrain.show_water \
			and not view.terrain._overlaid and not view.driving and not view.editing \
			and (view.terrain.shared("aim_zone") == null or view.terrain.shared("aim_zone").w < 0.5)


## Works out how much of the map to show. Returns whether that is still changing.
func turn_page(distance: float, delta: float) -> bool:
	var may := _can_show() and not view.directed
	# Cutscenes start at once. Everything else may take a moment.
	_allowed = 0.0 if view.directed or view.driving or _survey == null else move_toward(_allowed, float(may), delta * 3.0)
	var wide := view.terrain.relief.world_meters if view.terrain.relief else 1.0
	amount = smoothstep(BEGINS, WHOLE, distance / wide) * smoothstep(0.0, 1.0, _allowed)
	visible = amount > 0.0
	return _allowed != float(may) and distance > wide * BEGINS


## Takes the map away in this very frame.
func put_away() -> void:
	_allowed = 0.0
	amount = 0.0
	visible = false


## Lays the paper under the camera of this frame.
func follow() -> void:
	if not visible:
		return
	var look: ShaderMaterial = _paper.material
	var up := tan(deg_to_rad(view.camera.fov) * 0.5)
	look.set_shader_parameter("reach", Vector2(up * size.x / maxf(size.y, 1.0), up))
	look.set_shader_parameter("eye", view.camera.position)
	look.set_shader_parameter("eye_basis", view.camera.transform.basis)
	look.set_shader_parameter("world_size", view.terrain.relief.world_meters)
	look.set_shader_parameter("amount", amount)
	view.fog_sheet.share(look)
	_marks.modulate.a = smoothstep(0.35, 0.75, amount)
	_marks.queue_redraw()


func _process(delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_wait()
		_survey = _made
		_made = null
		_draw_sheet()
		view.wake()
	# A map that is out of date can wait until somebody is about to look at it.
	if _stale and _task < 0 and view.terrain.relief and (_survey == null or view.distance() > view.terrain.relief.world_meters * 0.5):
		_stale = false
		var w := _world
		var dragon := view.visitors.dragon
		var lair := dragon.lair / w.size if dragon and dragon.exists() else Vector2.INF
		_task = WorkerThreadPool.add_task(func(): _made = WGSurvey.make(w, lair), false, "War map")
	if visible and amount > 0.35 and view.towns.running:
		_clock += delta
		_marks.queue_redraw()
	elif not working() and not visible:
		set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible:
		set_process(true)


# --- The drawn sheet -----------------------------------------------------------------------

func _dot(at: Vector2) -> Vector2:
	return (at - SHEET.position) * DOTS


func _draw_sheet() -> void:
	if _sheet == null:
		_sheet = SubViewport.new()
		_sheet.size = Vector2i(SHEET.size * DOTS)
		_sheet.disable_3d = true
		_sheet.msaa_2d = Viewport.MSAA_4X
		_base = ColorRect.new()
		_base.size = _sheet.size
		var look := ShaderMaterial.new()
		look.shader = preload("res://addons/world_generator/view3d/war_map_sheet.gdshader")
		look.set_shader_parameter("sheet", _box())
		_base.material = look
		_sheet.add_child(_base)
		_pen = Control.new()
		_pen.size = _sheet.size
		_pen.draw.connect(_draw_signs)
		_sheet.add_child(_pen)
		add_child(_sheet)
		var paper: ShaderMaterial = _paper.material
		paper.set_shader_parameter("paper", _sheet.get_texture())
		paper.set_shader_parameter("sheet", _box())
	var base: ShaderMaterial = _base.material
	base.set_shader_parameter("land_map", ImageTexture.create_from_image(_survey.land))
	base.set_shader_parameter("wash_map", ImageTexture.create_from_image(_survey.wash))
	_pen.queue_redraw()
	_sheet.render_target_update_mode = SubViewport.UPDATE_ONCE


func _box() -> Vector4:
	return Vector4(SHEET.position.x, SHEET.position.y, SHEET.size.x, SHEET.size.y)


func _draw_signs() -> void:
	if _survey == null:
		# Another world came in between. Its own map is on the way.
		return
	var font := WGDeckHud.title_font()
	_draw_sea()
	for s in _survey.signs:
		WGWarMapArt.sign_of(_pen, s.what, _dot(s.at), s.size * DOTS, s.roll, s.get("white", false), s.get("fire", false))
	for one in _survey.names:
		WGWarMapArt.words(_pen, font, _dot(one.at), one.text, int(one.size * DOTS), WGWarMapArt.INK, WGWarMapArt.PAPER)
	_spread(font, _survey.sea_name, Vector2(0.5, 0.012), 0.62, 0.026)
	WGWarMapArt.compass(_pen, _dot(COMPASS), 0.098 * DOTS, font)
	_draw_list(font)
	_draw_title(font)


## Ships and a serpent, on open water and away from everything else.
func _draw_sea() -> void:
	var taken: Array[Rect2] = [SCROLL.grow(0.05), Rect2(COMPASS, Vector2.ZERO).grow(0.15), LIST.grow(0.04), Rect2(0.13, -0.04, 0.74, 0.075)]
	var doors: Array[Vector2] = []
	for s in _survey.signs:
		if s.what == "whirl":
			doors.append(s.at)
	for c in _world.crystals:
		if c.layer < 0:
			doors.append((Vector2(c.pos) + Vector2(0.5, 0.5)) / _world.size)
	for s in _world.starts:
		doors.append((Vector2(s.pos) + Vector2(0.5, 0.5)) / _world.size)
	var some := 0
	var roll := _world.final_seed
	for k in 700:
		var at := Vector2(lerpf(-0.36, 1.36, WGHash.unit(roll, 8831, k)), lerpf(0.05, 0.99, WGHash.unit(roll, 8832, k)))
		var s := lerpf(0.050, 0.082, WGHash.unit(roll, 8833, k))
		if some == 0:
			s = 0.155
		var space := Rect2(at - Vector2(s * 0.85, s * 1.1), Vector2(s * 1.7, s * 1.35))
		if taken.any(func(r: Rect2) -> bool: return r.intersects(space)) or doors.any(func(d: Vector2) -> bool: return space.grow(0.02).has_point(d)):
			continue
		var wet := true
		for i in 9:
			if _survey.coast_at(space.position + space.size * Vector2(i % 3, i / 3) * 0.5) > -0.012:
				wet = false
				break
		if not wet:
			continue
		var turn := 1.0 if WGHash.unit(roll, 8834, k) < 0.5 else -1.0
		if some == 0:
			WGWarMapArt.serpent(_pen, _dot(at), s * DOTS, turn)
		else:
			WGWarMapArt.ship(_pen, _dot(at), s * DOTS, turn, WGHash.unit(roll, 8835, k) < 0.4)
		taken.append(space.grow(0.030))
		some += 1
		if some > 13:
			break


## Letters far apart, the way seas are written.
func _spread(font: Font, text: String, middle: Vector2, wide: float, high: float) -> void:
	var letters := int(high * DOTS)
	var step := minf(wide / maxf(text.length() - 1, 1.0), high * 1.5)
	for i in text.length():
		var at := middle + Vector2((i - (text.length() - 1) * 0.5) * step, 0.0)
		WGWarMapArt.words(_pen, font, _dot(at), text[i].to_upper(), letters, WGWarMapArt.INK, Color("#d3c6a0"))


func _draw_title(font: Font) -> void:
	var box := Rect2(_dot(SCROLL.position), SCROLL.size * DOTS)
	var free := WGWarMapArt.scroll(_pen, box)
	var x := free.get_center().x
	var big := 0.040 * DOTS
	var wide := font.get_string_size(_survey.title[1], HORIZONTAL_ALIGNMENT_LEFT, -1, int(big)).x
	big *= minf(1.0, free.size.x / maxf(wide, 1.0))
	var line := func(share: float, text: String, letters: float, color: Color, by: Font) -> void:
		var fits := minf(1.0, free.size.x / maxf(by.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(letters)).x, 1.0))
		WGWarMapArt.words(_pen, by, Vector2(x, free.position.y + free.size.y * share), text, int(letters * fits), color, WGWarMapArt.PALE)
	line.call(0.20, _survey.title[0], 0.0215 * DOTS, WGWarMapArt.INK, font)
	line.call(0.52, _survey.title[1], big, WGWarMapArt.RED, font)
	if _campaign and _campaign.exists():
		line.call(0.74, "Island %d of %d, %s" % [_campaign.island, int(_campaign.rules.islands), _campaign.age().get("name", "")], 0.0165 * DOTS, WGWarMapArt.INK, font)
	line.call(0.94, _survey.note, 0.0165 * DOTS, WGWarMapArt.INK, WGDeckHud.text_font())


func _draw_list(font: Font) -> void:
	var box := Rect2(_dot(LIST.position), LIST.size * DOTS)
	_pen.draw_rect(box, WGWarMapArt.PALE)
	_pen.draw_rect(box, WGWarMapArt.INK, false, 0.0016 * DOTS)
	_pen.draw_rect(box.grow(-0.0055 * DOTS), WGWarMapArt.INK, false, 0.0007 * DOTS)
	var letters := int(0.0205 * DOTS)
	WGWarMapArt.words(_pen, font, box.position + Vector2(box.size.x * 0.5, 0.034 * DOTS), "Legend", int(0.024 * DOTS), WGWarMapArt.RED, WGWarMapArt.PALE)
	var rows := [["town", "Town"], ["army", "Army"], ["march", "Army route"], ["crystal", "Bogarite node"], ["line", "Bogarite road"], ["cave", "Cave entrance"], ["whirl", "Flooded cave"]]
	var gray := Color("#8f978a")
	for i in rows.size():
		var at := box.position + Vector2(0.034, 0.064 + i * 0.0262) * DOTS
		match rows[i][0]:
			"town": WGWarMapArt.town(_pen, at + Vector2(-0.002, 0.004) * DOTS, 0.0125 * DOTS, gray, 1)
			"army": WGWarMapArt.army(_pen, at, 0.0165 * DOTS, gray, 0, 1.0, false)
			"march": WGWarMapArt.march(_pen, PackedVector2Array([at - Vector2(0.021, 0) * DOTS, at + Vector2(0.016, 0) * DOTS]), 0.013 * DOTS, gray)
			"crystal": WGWarMapArt.crystal(_pen, at, 0.0085 * DOTS, 0.0)
			"line":
				_pen.draw_line(at - Vector2(0.018, 0) * DOTS, at + Vector2(0.018, 0) * DOTS, WGWarMapArt.INK, 0.0062 * DOTS)
				_pen.draw_line(at - Vector2(0.017, 0) * DOTS, at + Vector2(0.017, 0) * DOTS, Color("#a45fe0"), 0.0034 * DOTS)
			"cave": WGWarMapArt.cave(_pen, at + Vector2(0, 0.005) * DOTS, 0.0115 * DOTS)
			"whirl": WGWarMapArt.whirl(_pen, at, 0.0105 * DOTS)
		_pen.draw_string(WGDeckHud.text_font(), at + Vector2(0.031, 0.006) * DOTS, rows[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, letters, WGWarMapArt.INK)


# --- What moves on it ----------------------------------------------------------------------

## Where a cell of the world is on the screen. Vector2.INF behind the camera.
func spot(cell: Vector2) -> Vector2:
	var p := view.terrain.to_world(cell)
	p.y = 0.0
	if view.camera.is_position_behind(p):
		return Vector2.INF
	return view.camera.unproject_position(p) * view._holder.stretch_shrink


## Larger from close by, but never too small to grab.
func _size() -> float:
	return clampf(size.y / (view.distance() / view.terrain.relief.world_meters) * 0.0235, 13.0, 27.0)


func _color(who: int) -> Color:
	return view.towns.colors[who % view.towns.colors.size()]


func _draw_marks() -> void:
	if amount <= 0.35 or _world == null:
		return
	var s := _size()
	var middle := Vector2(0.5, 0.5)
	for c in _world.crystals:
		if c.layer < 0 and not (view.fog and view.fog.hides(Vector2(c.pos), -1)) and (c.kind == "wild" or _campaign and _campaign.exists()):
			var p := spot(Vector2(c.pos) + middle)
			var tower: Dictionary = view.landmarks.bogarite.towers.get(c.id, {}) if view.landmarks.bogarite else {}
			var who: int = _campaign.nodes.owner_of(c.id) if _campaign and _campaign.exists() else tower.get("player", -1)
			if p != Vector2.INF:
				WGWarMapArt.crystal(_marks, p, s * 0.52, _clock, _color(who) if who >= 0 else Color.TRANSPARENT)
	var towns := view.towns.towns
	var on := towns != null and towns.exists()
	var homes := _homes()
	for w in homes:
		var p := spot(Vector2(w.pos) + middle)
		if p == Vector2.INF or w.home == "deep":
			continue
		var huts := 1
		if on and w.player < towns.towns.size():
			huts = 1 + towns.towns[w.player].buildings.filter(func(b): return b.done >= 1.0).size() / 2
		WGWarMapArt.town(_marks, p, s, _color(w.player), huts, w.home == "sea", view.towns.flags.get(w.player))
	if on:
		# The cities a nation founded or took.
		for t in towns.towns:
			for b: Dictionary in towns.hearths(t.player).slice(1) if t.home != "deep" else []:
				if view.fog and not view.fog.knows(t.player, b):
					continue
				var p := spot(b.at)
				if p != Vector2.INF:
					WGWarMapArt.town(_marks, p, s * 0.72, _color(t.player), 2, t.home == "sea", view.towns.flags.get(t.player))
		_draw_lines(s)
	_draw_armies(s)
	for w in homes:
		var p := spot(Vector2(w.pos) + middle)
		if p != Vector2.INF and w.home != "deep":
			var who := "You" if w.player == player else NATION % (w.player + 1)
			WGWarMapArt.words(_marks, WGDeckHud.title_font(), p + Vector2(0, s * 1.95), who, int(s * 0.95), WGWarMapArt.RED if w.player == player else WGWarMapArt.INK)
	_draw_visitors(s)


## Where the nations live, as { player, pos, home }, with those that split off since.
func _homes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.assign(_world.starts)
	var towns := view.towns.towns
	if towns != null and towns.exists():
		for t in towns.towns:
			if t.has("rebel"):
				out.append({"player": t.player, "pos": Vector2i(t.buildings[0].at.floor()), "home": t.home})
	return out.filter(func(w): return _met(w.player))


func _met(who: int) -> bool:
	return view.fog == null or view.fog.met(who)


func _armies() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var armies := view.towns.armies
	if armies == null or not armies.exists():
		return out
	for t in armies.towns.towns:
		# What goes on below is on no map.
		var home := 0
		for a: Dictionary in t.war.armies:
			if armies.ships.ground(t, a) == "deep":
				continue
			var gangs := armies.fit(a).size()
			if gangs == 0 or t.player != player and view.fog and not view.fog.sees(armies.place_of(a), -1):
				continue
			var p := spot(armies.place_of(a))
			if p == Vector2.INF:
				continue
			if armies.is_home(t.player, a):
				# In a row beside the town instead of on top of it.
				p = spot(armies.base_of(t.player, a).at) + Vector2(1.9 + 1.6 * (home / 2), -0.35 + 1.25 * (home % 2)) * _size()
				home += 1
			out.append({"player": t.player, "army": a.id, "at": p, "of": a, "gangs": gangs})
	return out


## The ways on which bogarite is hauled home, red where raiders block them.
func _draw_lines(s: float) -> void:
	var towns := view.towns.towns
	for t in towns.towns:
		if t.home == "deep" or not _met(t.player):
			continue
		for line: Dictionary in view.towns.lines_of(t.player):
			var from := towns.building(t.player, line.id)
			if not line.liquid or from.is_empty():
				continue
			var way := PackedVector2Array()
			for cell: Vector2 in line.path:
				var p := spot(cell)
				if p != Vector2.INF:
					way.append(p)
			if way.size() < 2:
				continue
			var wide := s * (0.10 + 0.05 * int(from.get("road", 0)))
			_marks.draw_polyline(way, WGWarMapArt.INK, wide + s * 0.10)
			_marks.draw_polyline(way, WGWarMapArt.RED if towns.is_cut(from) else Color("#a45fe0"), wide)


func _draw_armies(s: float) -> void:
	var some := _armies()
	for one in some:
		if one.of.path.is_empty():
			continue
		var way := PackedVector2Array([one.at])
		for cell: Vector2 in one.of.path:
			var p := spot(cell)
			if p != Vector2.INF:
				way.append(p)
		WGWarMapArt.march(_marks, way, s * 0.85, _color(one.player))
	for one in some:
		WGWarMapArt.army(_marks, one.at, s * 0.92, _color(one.player), one.gangs, view.towns.armies.strength(one.of), one.player == player)


## The army under a point of the screen as { army, player }, or {}. The one of the player comes first.
func army_at(at: Vector2) -> Dictionary:
	if not shown():
		return {}
	var best := {}
	var reach := _size() * 0.95
	for one in _armies():
		var off: float = one.at.distance_to(at) * (0.7 if one.player == player else 1.0)
		if off < reach:
			reach = off
			best = {"army": one.army, "player": one.player}
	return best


## Giants and the dragon by name.
func _draw_visitors(s: float) -> void:
	var some: Array[Dictionary] = []
	var giants := view.visitors.giants
	if giants:
		for v in giants.visits:
			some.append({"name": giants.kinds[v.giant].name, "at": giants.whereabouts(v).at})
	var dragon := view.visitors.dragon
	if dragon and dragon.exists() and not dragon.nations.is_empty():
		var now := dragon.whereabouts()
		some.append({"name": dragon.data.name, "at": now.at, "wings": true, "ahead": Vector2(-sin(now.yaw), -cos(now.yaw)) if now.flying else Vector2.ZERO})
	if view.fog:
		some = some.filter(func(v): return view.fog.sees(v.at, -1))
	for v in some:
		var p := spot(v.at)
		if p == Vector2.INF:
			continue
		if v.has("wings"):
			# It looks to the side it flies to. The camera can be turned, so that is measured on the screen.
			WGWarMapArt.dragon(_marks, p, s * 1.5, v.ahead != Vector2.ZERO and spot(v.at + v.ahead).x < p.x)
		else:
			WGWarMapArt.giant(_marks, p, s * 1.3)
		WGWarMapArt.words(_marks, WGDeckHud.title_font(), p + Vector2(0, s * 0.95), v.name, int(s * 0.85), WGWarMapArt.RED)
