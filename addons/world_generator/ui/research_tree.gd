@tool
class_name WGResearchTree
extends Control
## The research of a nation as one tree on a stone wall. Its three limbs are the branches: carved stones for Tech, eggs for
## Evolution and glass spheres for Bogarite. The crown is the next age. The land can be pulled along and seen from closer
## or further away, and the hand takes a scholar from the ledge below and drops it on an idea.
##
## Where everything lies follows from "branch" and "needs" in the roll tables, so new ideas find their own place. Fills
## its parent, and the world stands still while it is open. The rules are in WGResearch.

## Something was started that the map should show.
signal changed
signal closed

const R := 46.0
const ROW := 176.0
const COLUMN := 186.0
## Room between two limbs.
const GAP := 90.0
const LEDGE := 116.0
const NEAREST := 1.5
const FURTHEST := 0.32
const INK := WGDeckHud.INK
const BARK := Color("#6e472a")

var armies: WGArmies
var research: WGResearch
var player := 0
## Draws the model of a building or a good, see WGTownHud.model_on().
var paint_model := Callable()
## The people of the player, see WGTowns3D.people().
var people: WGPeople
## Where every idea lies in the tree: id to Vector2. Worked out by lay().
var spots := {}
## The middle of every limb by branch: { x, wide, top }.
var limbs := {}
var stand := WGEvolvedStand.new()

var _mouse := Vector2(-1, -1)
var _over := ""
var _middle := Vector2.ZERO
var _zoom := 1.0
var _to := Vector2.ZERO
var _to_zoom := 1.0
## The scholar in the hand: { branch }, or {}.
var _held := {}
var _drags := false
var _moved := 0.0
var _tokens: Array[Dictionary] = []
var _clock := 0.0
var _note := ""
var _note_left := 0.0
## Scholars on their way to an idea: { from, id, branch, gone }.
var _walks: Array[Dictionary] = []
var _box := Rect2()
var _way_out := Rect2()


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	clip_contents = true
	visible = false
	process_mode = PROCESS_MODE_ALWAYS
	texture_filter = WGView3D.canvas_filter()
	add_to_group(WGView3D.GROUP)
	add_child(stand)


func refit() -> void:
	texture_filter = WGView3D.canvas_filter()


## at is an idea or a branch to look at first.
func open(with: WGArmies, who: int, folk: WGPeople, at := "") -> void:
	if with == null or not with.exists() or with.ideas.is_empty() or who >= with.towns.towns.size():
		return
	armies = with
	research = with.research
	player = who
	people = folk
	_held = {}
	_walks.clear()
	_note_left = 0.0
	lay()
	visible = true
	_show_all()
	_middle = _to
	_zoom = _to_zoom * 0.8
	if spots.has(at):
		_look(spots[at], 1.0)
	elif limbs.has(at):
		_look(Vector2(limbs[at].x, -limbs[at].top * 0.5 * ROW), clampf((size.y - LEDGE - 120.0) / (limbs[at].top * ROW + 120.0), 0.6, 1.1))
	mouse_default_cursor_shape = CURSOR_ARROW
	_dress()
	queue_redraw()


func close() -> void:
	if not visible:
		return
	visible = false
	stand.show_it(false)
	_held = {}
	closed.emit()


# --- Where everything lies -----------------------------------------------------------------

## How many ideas of the same branch come before one of them.
func _depth(id: String, seen := {}) -> int:
	if seen.has(id):
		return 0
	var i := research.idea(id)
	var from: Variant = i.get("needs", "")
	var out := 0
	for n: String in from if from is Array else ([from] if from != "" else []):
		var next: Dictionary = research.idea(n)
		if next.is_empty():
			continue
		out = maxi(out, _depth(n, seen.merged({id: true})) + int(WGResearch.branch_of(next) == WGResearch.branch_of(i)))
	return out


## Gives every idea its place: one column of rows for each branch, those that need something above it, the last ones of the
## age over everything, and the next age at the crown.
func lay() -> void:
	spots.clear()
	limbs.clear()
	var all := research.open_ideas(player)
	var tallest := 0
	var x := 0.0
	for b: Dictionary in research.branches():
		var rows: Array[Array] = []
		for i: Dictionary in all:
			if WGResearch.branch_of(i) != b.id or i.get("last", false) or i.gives.has("age"):
				continue
			var d := _depth(i.id)
			while rows.size() <= d:
				rows.append([])
			rows[d].append(i.id)
		# Never more than three beside each other: the rest moves up a row, and what stands on it as well.
		var r := 0
		while r < rows.size():
			if rows[r].size() > 3:
				rows.insert(r + 1, rows[r].slice(3))
				rows[r] = rows[r].slice(0, 3)
			r += 1
		var most := 1
		for row in rows:
			most = maxi(most, row.size())
		var wide := maxf(most, 2.0) * COLUMN
		var middle := x + wide * 0.5
		for y in rows.size():
			# Each stands over what it needs, as far as there is room.
			var row: Array = rows[y]
			var lean := func(id: String) -> float:
				var under: Array = _roots(id).filter(func(n): return spots.has(n))
				return under.reduce(func(sum, n): return sum + spots[n].x, 0.0) / under.size() if under else middle
			if y > 0:
				row.sort_custom(func(m, n): return lean.call(m) < lean.call(n))
			for k in row.size():
				var shift := (k - (row.size() - 1) * 0.5) * COLUMN
				if row.size() == 1 and y > 0:
					shift = clampf(lean.call(row[0]) - middle, -wide * 0.5 + COLUMN * 0.5, wide * 0.5 - COLUMN * 0.5)
				spots[row[k]] = Vector2(middle + shift, -(y + 1) * ROW - (18.0 if k % 2 else 0.0))
		limbs[b.id] = {"x": middle, "wide": wide, "top": rows.size()}
		tallest = maxi(tallest, rows.size())
		x += wide + GAP
	var full := x - GAP
	for id: String in spots:
		spots[id].x -= full * 0.5
	for id: String in limbs:
		limbs[id].x -= full * 0.5
	var top := tallest + 1
	for b: Dictionary in research.branches():
		var ends: Array = all.filter(func(i): return WGResearch.branch_of(i) == b.id and i.get("last", false) and not i.gives.has("age"))
		for k in ends.size():
			spots[ends[k].id] = Vector2(limbs[b.id].x + (k - (ends.size() - 1) * 0.5) * COLUMN, -top * ROW)
	if all.any(func(i): return i.get("last", false)):
		top += 1
	var crowns: Array = all.filter(func(i): return i.gives.has("age") or not limbs.has(WGResearch.branch_of(i)))
	for k in crowns.size():
		spots[crowns[k].id] = Vector2((k - (crowns.size() - 1) * 0.5) * COLUMN, -(top + 0.15) * ROW)
	_box = Rect2(-full * 0.5, -(top + 1.0) * ROW, full, (top + 1.6) * ROW)


## What an idea names itself as needed, without what every last idea needs.
func _roots(id: String) -> Array:
	var from: Variant = research.idea(id).get("needs", "")
	return from if from is Array else ([from] if from != "" else [])


func _show_all() -> void:
	var room := Vector2(size.x - 40.0, size.y - LEDGE - 84.0).max(Vector2(200, 200))
	_look(_box.get_center(), clampf(minf(room.x / _box.size.x, room.y / _box.size.y), FURTHEST, 1.1))


func _look(at: Vector2, zoom: float) -> void:
	_to = at
	_to_zoom = zoom


func _screen(p: Vector2) -> Vector2:
	return Vector2(size.x * 0.5, (size.y - LEDGE) * 0.5 + 30.0) + (p - _middle) * _zoom


func _tree(at: Vector2) -> Vector2:
	return (at - Vector2(size.x * 0.5, (size.y - LEDGE) * 0.5 + 30.0)) / _zoom + _middle


# --- The hand ------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if visible and is_visible_in_tree() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	accept_event()
	if event is InputEventMouseMotion:
		if _drags:
			_moved += event.relative.length()
			_middle -= event.relative / _zoom
			_middle = _middle.clamp(_box.position, _box.end)
			_to = _middle
			_to_zoom = _zoom
		_mouse = event.position
		_over = _find(_mouse)
	elif event is InputEventMouseButton:
		_mouse = event.position
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			# What is under the hand stays there.
			var there := _tree(_mouse)
			_to_zoom = clampf(_to_zoom * (1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15), FURTHEST, NEAREST)
			var fixed := (_mouse - Vector2(size.x * 0.5, (size.y - LEDGE) * 0.5 + 30.0)) / _to_zoom
			_to = (there - fixed).clamp(_box.position, _box.end)
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if event.pressed:
				_press(event.button_index == MOUSE_BUTTON_LEFT)
			else:
				_release()


func _press(takes: bool) -> void:
	_moved = 0.0
	if takes and _way_out.has_point(_mouse):
		close()
		return
	for t in _tokens:
		if takes and t.box.has_point(_mouse):
			if t.kind == "none":
				tell(t.why)
			elif t.idea != "":
				_look(spots.get(t.idea, _middle), maxf(_zoom, 0.9))
			else:
				_held = {"branch": t.branch}
			return
	_drags = true


func _release() -> void:
	if _held:
		_over = _find(_mouse)
		if _over != "":
			send(_over, _held.branch, _mouse)
		_held = {}
	elif _drags and _moved < 6.0 and _over != "":
		# A click sends whoever is free.
		send(_over, WGResearch.branch_of(research.idea(_over)))
	_drags = false


## Why a scholar of a branch can't take up an idea, or "".
func send_refusal(id: String, branch: String) -> String:
	var of := WGResearch.branch_of(research.idea(id))
	if of != "" and of != branch:
		return "%s belongs to the %s branch. Send the %s." % [research.idea(id).name, research.branch(of).name, research.branch(of).scholar]
	return research.refusal(player, id)


## Sends a scholar to an idea. from is where it leaves from on the screen.
func send(id: String, branch: String, from := Vector2.INF) -> void:
	if research.knows(player, id) or id in armies.towns.towns[player].war.studies:
		return
	var why := send_refusal(id, branch)
	if why == "":
		why = research.study(player, id)
	if why != "":
		tell(why)
		return
	if from == Vector2.INF:
		from = Vector2(size.x * 0.5, size.y - LEDGE * 0.5)
		for t in _tokens:
			if t.kind != "none" and t.idea == "" and (t.branch == branch or branch == ""):
				from = t.box.get_center()
				break
	_walks.append({"from": _tree(from), "id": id, "gone": 0.0})
	tell("Research has begun: %s." % research.idea(id).name)
	changed.emit()


func tell(text: String) -> void:
	_note = text
	_note_left = 4.0


func _find(at: Vector2) -> String:
	if at.y > size.y - LEDGE or at.y < 52.0:
		return ""
	var best := ""
	var least := maxf(R * 1.15 * _zoom, 16.0)
	for id: String in spots:
		var far := _screen(spots[id]).distance_to(at)
		if far < least:
			least = far
			best = id
	return best


func _dress() -> void:
	if people:
		stand.dress(people, research.ideas.filter(func(i): return WGResearch.branch_of(i) == "evolution" and research.knows(player, i.id)).map(func(i): return i.id))
		stand.show_it(visible)


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	_note_left = maxf(_note_left - delta, 0.0)
	var soft := 1.0 - exp(-delta * 9.0)
	_middle = _middle.lerp(_to, soft)
	_zoom = lerpf(_zoom, _to_zoom, soft)
	for w in _walks.duplicate():
		w.gone += delta * 1.6
		if w.gone >= 1.0:
			_walks.erase(w)
	if people:
		_dress()
	queue_redraw()


# --- Drawing -------------------------------------------------------------------------------

func _draw() -> void:
	if research == null:
		return
	WGStone.wall(self, Rect2(Vector2.ZERO, size), 0.62)
	_draw_trunk()
	for id: String in spots:
		_draw_twigs(id)
	for id: String in limbs:
		_draw_foot(id)
	for id: String in spots:
		_draw_idea(id)
	for w in _walks:
		var t := smoothstep(0.0, 1.0, w.gone)
		var p := _screen(w.from).lerp(_screen(spots[w.id]), t) - Vector2(0, sin(t * PI) * 60.0 + absf(sin(w.gone * 22.0)) * 6.0)
		_draw_scholar(p, 26.0, WGResearch.branch_of(research.idea(w.id)))
	_draw_top()
	_draw_ledge()
	if _over != "" and not _drags:
		_draw_card(_over)
	if _mouse.x >= 0.0:
		if _held:
			_draw_scholar(_mouse + Vector2(0, 26), 34.0, _held.branch)
		var points := _over != "" or _way_out.has_point(_mouse) or _tokens.any(func(t): return t.box.has_point(_mouse) and t.kind != "none")
		WGTownHud.paint_hand(self, _mouse, not _held.is_empty() or _drags, points)


func _color(branch: String) -> Color:
	return Color(str(research.branch(branch).get("color", "#e9a436")))


## A line with an ink edge that gets thinner on the way.
func _bough(from: Vector2, bend: Vector2, to: Vector2, thick: float, thin: float, color: Color) -> void:
	var points: Array[Vector2] = [from]
	for i in range(1, 15):
		var t := i / 14.0
		points.append(from.lerp(bend, t).lerp(bend.lerp(to, t), t))
	for pass_ in 2:
		for i in points.size():
			var w := lerpf(thick, thin, i / 14.0) * _zoom
			var c := INK if pass_ == 0 else color
			var r := w * 0.5 + (2.5 if pass_ == 0 else 0.0)
			draw_circle(points[i], r, c)
			if i > 0:
				draw_line(points[i - 1], points[i], c, r * 2.0)
	# Light from the upper left.
	for i in range(1, points.size()):
		var w := lerpf(thick, thin, i / 14.0) * _zoom
		draw_line(points[i - 1] - Vector2(w * 0.22, 0), points[i] - Vector2(w * 0.22, 0), color.lightened(0.16), maxf(w * 0.18, 1.0))


## The old wood that everything grows out of, up to the crown.
func _draw_trunk() -> void:
	var foot := Vector2(0, ROW * 0.55)
	for id: String in limbs:
		var x: float = limbs[id].x
		_bough(_screen(foot), _screen(Vector2(x * 0.35, 0)), _screen(Vector2(x, -10.0)), 64.0, 34.0, BARK)
		_bough(_screen(Vector2(x, -10.0)), _screen(Vector2(x, -ROW * 0.3)), _screen(Vector2(x, -ROW * 0.55)), 34.0, 20.0, BARK)
	for side: float in [-1.0, -0.4, 0.5, 1.0]:
		_bough(_screen(foot), _screen(foot + Vector2(side * 60.0, 20.0)), _screen(foot + Vector2(side * 190.0, 66.0)), 34.0, 5.0, BARK)


func _curve(from: Vector2, to: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var a := from - Vector2(0, (from.y - to.y) * 0.5)
	var b := to + Vector2(0, (from.y - to.y) * 0.5)
	for i in 17:
		var t := i / 16.0
		out.append(from.bezier_interpolate(a, b, to, t))
	return out


## What leads to an idea: from what it needs, or out of the limb.
func _draw_twigs(id: String) -> void:
	var i := research.idea(id)
	var of := WGResearch.branch_of(i)
	var to: Vector2 = spots[id]
	var roots := _roots(id).filter(func(n): return spots.has(n))
	if i.get("last", false) or i.gives.has("age"):
		# From the top of everything that is needed, but only when somebody asks. Otherwise the highest of every branch will do.
		var highest := {}
		for n: String in research.needs(id):
			if not spots.has(n) or n in roots:
				continue
			var on := WGResearch.branch_of(research.idea(n))
			if _over == id:
				roots.append(n)
			elif i.gives.has("age") and (not highest.has(on) or spots[n].y < spots[highest[on]].y):
				highest[on] = n
		roots.append_array(highest.values())
	elif roots.all(func(n): return WGResearch.branch_of(research.idea(n)) != of) and limbs.has(of):
		_twig(Vector2(limbs[of].x, -ROW * 0.55), to + Vector2(0, R * 0.8), of, research.knows(player, id) or id in armies.towns.towns[player].war.studies, true)
	for n: String in roots:
		var same: bool = WGResearch.branch_of(research.idea(n)) == of and not i.get("last", false)
		_twig(spots[n] - Vector2(0, R * 0.8), to + Vector2(0, R * 0.8), WGResearch.branch_of(research.idea(n)), research.knows(player, n), same)


func _twig(from: Vector2, to: Vector2, branch: String, lives: bool, strong: bool) -> void:
	var line := PackedVector2Array(_curve(_screen(from), _screen(to)))
	var color := _color(branch)
	var w := (13.0 if strong else 5.0) * _zoom
	draw_polyline(line, INK, w + 5.0 if strong else w + 3.0)
	var plain: Color = {"tech": Color("#7b7f74"), "evolution": Color("#55632f"), "bogarite": Color("#55505f")}.get(branch, BARK)
	draw_polyline(line, plain if not lives else plain.lerp(color, 0.55), w)
	if not strong:
		if lives:
			draw_polyline(line, color, w * 0.5)
		return
	draw_polyline(line, (color if lives else plain).lightened(0.18), w * 0.25)
	match branch:
		"evolution":
			for k in range(2, 16, 3):
				var side := 1.0 if k % 2 else -1.0
				var way := (line[k] - line[k - 1]).normalized().orthogonal() * side
				var tip := line[k] + way * 17.0 * _zoom - Vector2(0, 6.0 * _zoom)
				var half := (line[k] - line[k - 1]).normalized() * 5.0 * _zoom
				draw_colored_polygon(PackedVector2Array([line[k] - half * 1.4, tip + way * 3.0 * _zoom, line[k] + half * 1.4]), INK)
				draw_colored_polygon(PackedVector2Array([line[k] - half, tip, line[k] + half]), Color("#8fae4a") if lives else Color("#59643c"))
		"bogarite":
			# The liquid climbs in drops.
			if lives:
				for k in 3:
					var t := fposmod(_clock * 0.22 + k / 3.0, 1.0) * 16.0
					var p := line[int(t)].lerp(line[mini(int(t) + 1, 16)], t - int(t))
					draw_circle(p, 5.5 * _zoom, color.lightened(0.45))
		_:
			for k in range(3, 16, 4):
				var across := (line[k] - line[k - 1]).normalized().orthogonal() * (w * 0.5 + 2.0)
				draw_line(line[k] - across, line[k] + across, INK, 2.0)


## Name, creature or building at the foot of a branch, and how far it is.
func _draw_foot(id: String) -> void:
	var b := research.branch(id)
	var at := _screen(Vector2(limbs[id].x, -8.0))
	var s := _zoom
	if id == "evolution" and people and people.ready:
		# A nest for whoever lives through all of this.
		var nest := Rect2(at - Vector2(96, 150) * s, Vector2(192, 192) * s)
		for k in 9:
			draw_arc(at + Vector2(0, 14.0 * s), (70.0 - k * 2.0) * s, 0.15 + 0.05 * (k % 3), PI - 0.15 - 0.04 * (k % 4), 18, [INK, WGTownMeshes.STRAW.darkened(0.3), WGTownMeshes.STRAW][k % 3], 7.0 * s)
		draw_texture_rect(stand.get_texture(), nest, false)
	elif paint_model.is_valid():
		paint_model.call(self, b.study, Rect2(at - Vector2(70, 104) * s, Vector2(140, 140) * s))
	var done := 0
	var all := 0
	for i in research.open_ideas(player):
		if WGResearch.branch_of(i) == id:
			all += 1
			done += int(research.knows(player, i.id))
	var plate := Rect2(at + Vector2(-92, 44) * s, Vector2(184, 46) * s)
	WGStone.plate(self, plate)
	WGStone.heading(self, plate.position + Vector2(0, 22) * s, b.name, int(22 * s), _color(id).lightened(0.35), plate.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	WGStone.line(self, plate.position + Vector2(0, 39) * s, "%d of %d" % [done, all], int(17 * s), WGStone.TEXT, plate.size.x, HORIZONTAL_ALIGNMENT_CENTER)


## The outline of an idea, by its branch: a hewn stone, an egg or a ball.
static func outline(branch: String, at: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	match branch:
		"tech":
			for i in 8:
				out.append(at + Vector2.from_angle((i + 0.5) * TAU / 8.0) * r * (1.06 if i % 2 else 1.0))
		"evolution":
			for i in 28:
				var way := Vector2.from_angle(i * TAU / 28.0)
				out.append(at + Vector2(way.x * r * 0.92, way.y * r * (1.18 if way.y < 0.0 else 0.98)))
		"bogarite":
			for i in 32:
				out.append(at + Vector2.from_angle(i * TAU / 32.0) * r)
		_:
			for i in 20:
				out.append(at + Vector2.from_angle(i * TAU / 20.0 - PI * 0.5) * r * (1.22 if i % 2 == 0 else 1.0))
	return out


func _draw_idea(id: String) -> void:
	var i := research.idea(id)
	var of := WGResearch.branch_of(i)
	var at := _screen(spots[id])
	var r := R * _zoom * (1.35 if of == "" else (1.18 if i.get("last", false) else 1.0))
	if not Rect2(Vector2.ZERO, size).grow(r * 2.0).has_point(at):
		return
	var knows := research.knows(player, id)
	var studies: bool = id in armies.towns.towns[player].war.studies
	var why := "" if knows or studies else research.refusal(player, id)
	var ready := why == "" and not knows and not studies
	var near := why.begins_with("Not enough") or why.begins_with("Other research")
	var over := _over == id
	var aimed: bool = not _held.is_empty() and (of == _held.branch or of == "") and ready
	if over:
		r *= 1.08
	var color := _color(of) if of != "" else WGStone.AMBER
	if knows or aimed or over:
		for k in 4:
			draw_circle(at, r * (1.14 + 0.10 * k), Color(color, (0.13 if knows else 0.10 + 0.07 * sin(_clock * 5.0)) + (0.05 if over else 0.0)))
	draw_colored_polygon(outline(of, at, r + 4.0), INK)
	var rim := outline(of, at, r)
	draw_colored_polygon(rim, color if knows else (color.lerp(Color("#5b5f58"), 0.35) if ready or studies else Color("#4a4e49")))
	# The picture inside the rim.
	var inner := outline(of, at, r * 0.84)
	var picture := WGDeckHud.picture(id)
	var light := Color.WHITE if knows else (Color(0.86, 0.86, 0.84) if ready else (Color(0.62, 0.62, 0.62) if near or studies else Color(0.30, 0.31, 0.33)))
	draw_colored_polygon(outline(of, at, r * 0.84 + 2.0), INK)
	if picture:
		var uv := PackedVector2Array()
		var paint := PackedColorArray()
		for p in inner:
			var off := (p - at) / r
			uv.append(Vector2(0.5 + off.x * 0.5 * 144.0 / 232.0, 0.5 + off.y * 0.42))
			paint.append(light)
		draw_polygon(inner, paint, uv, picture)
	else:
		draw_colored_polygon(inner, color.darkened(0.45) * light)
		# Without a picture it shows what the idea is about.
		if i.has("icon") and paint_model.is_valid():
			paint_model.call(self, i.icon, Rect2(at - Vector2.ONE * r * 0.72, Vector2.ONE * r * 1.44), light)
	if studies:
		_fill_up(of, at, r * 0.84, armies.towns.towns[player].war.ideas.get(id, 0.0), color)
	# Glass shines, and shells have spots.
	if of == "bogarite":
		draw_arc(at, r * 0.70, PI * 1.08, PI * 1.42, 10, Color(1, 1, 1, 0.55 if knows else 0.25), 4.0 * _zoom)
		draw_circle(at + Vector2(0.52, -0.46) * r, 3.0 * _zoom, Color(1, 1, 1, 0.5 if knows else 0.2))
	if not knows and not studies and not ready and not near:
		_lock(at + Vector2(0, r * 0.1), r * 0.26)
	if knows:
		var tick := at + Vector2(r * 0.70, r * 0.70)
		draw_circle(tick, 13.0 * _zoom, INK)
		draw_circle(tick, 10.5 * _zoom, WGStone.GOOD)
		draw_polyline(PackedVector2Array([tick + Vector2(-5, 0) * _zoom, tick + Vector2(-1.5, 4.5) * _zoom, tick + Vector2(5.5, -4.5) * _zoom]), INK, 3.0 * _zoom)
	if studies and not _walks.any(func(w): return w.id == id):
		_draw_scholar(at + Vector2(-r * 1.05, r * 0.82 - absf(sin(_clock * 3.0 + at.x)) * 3.0), 19.0 * _zoom, of)
	if ready:
		draw_polyline(outline(of, at, r + 7.0 + 2.0 * sin(_clock * 3.0)) + PackedVector2Array([outline(of, at, r + 7.0 + 2.0 * sin(_clock * 3.0))[0]]), Color(WGStone.AMBER, 0.85), 2.5)
	if _zoom < 0.42 and not over:
		return
	# Name and price below.
	var letters := int(clampf(21.0 * _zoom, 13.0, 22.0))
	var wide := (COLUMN - 14.0) * maxf(_zoom, 0.62)
	var y := at.y + r * (1.0 if of != "" else 1.16) + letters + 3.0
	var tone := color.lightened(0.45) if knows else (WGStone.TEXT if ready or near or studies else WGStone.OFF.lightened(0.2))
	WGStone.line(self, Vector2(at.x - wide * 0.5, y), i.name, letters, tone, wide, HORIZONTAL_ALIGNMENT_CENTER)
	if studies:
		WGStone.line(self, Vector2(at.x - wide * 0.5, y + letters), _time_left(id), letters - 1, WGStone.AMBER, wide, HORIZONTAL_ALIGNMENT_CENTER)
	elif not knows and _zoom > 0.55 and (ready or near):
		_price(Vector2(at.x, y + 4.0), _needed(i), clampf(_zoom, 0.7, 1.1))


## Liquid that rises behind the glass while an idea is studied.
func _fill_up(of: String, at: Vector2, r: float, share: float, color: Color) -> void:
	var shape := outline(of, at, r)
	var level := at.y + r * 1.0 - r * 2.05 * clampf(share, 0.03, 1.0)
	var wave := PackedVector2Array([Vector2(at.x + r * 1.4, at.y + r * 1.5), Vector2(at.x - r * 1.4, at.y + r * 1.5)])
	for i in 13:
		var x := at.x - r * 1.4 + r * 2.8 * i / 12.0
		wave.append(Vector2(x, level + sin(_clock * 2.6 + i * 0.9) * r * 0.05))
	for part in Geometry2D.intersect_polygons(shape, wave):
		if part.size() >= 3:
			draw_colored_polygon(part, Color(color, 0.66))
	for i in 4:
		var t := fposmod(_clock * (0.28 + 0.05 * i) + i * 0.31, 1.0)
		var p := Vector2(at.x + sin(i * 2.1 + _clock) * r * 0.45, lerpf(at.y + r * 0.8, level, t))
		if p.y > level:
			draw_circle(p, (1.5 + i % 3) * maxf(_zoom, 0.6), Color(color.lightened(0.5), 0.8))


func _lock(at: Vector2, s: float) -> void:
	draw_arc(at - Vector2(0, s * 0.5), s * 0.55, PI, TAU, 10, INK, s * 0.62)
	draw_rect(Rect2(at - Vector2(s * 0.85, s * 0.45), Vector2(s * 1.7, s * 1.35)).grow(2.0), INK)
	draw_arc(at - Vector2(0, s * 0.5), s * 0.55, PI, TAU, 10, WGStone.MUTED, s * 0.3)
	draw_rect(Rect2(at - Vector2(s * 0.85, s * 0.45), Vector2(s * 1.7, s * 1.35)), WGStone.MUTED)
	draw_circle(at + Vector2(0, s * 0.15), s * 0.22, INK)


func _time_left(id: String) -> String:
	var i := research.idea(id)
	var left := float(i.seconds) * (1.0 - float(armies.towns.towns[player].war.ideas.get(id, 0.0))) / maxf(armies.towns.boon(player, "study"), 0.01)
	if research.starves(player, id):
		left /= maxf(float(research.rules.get("uncharged", 0.2)), 0.01)
	return "%d:%02d" % [int(left) / 60, int(left) % 60]


## What is paid for an idea at once, and the bogarite it uses up on the way.
func _needed(i: Dictionary) -> Dictionary:
	return i.cost.merged({"bogarite": research.charge_of(i)}) if research.charge_of(i) > 0.0 else i.cost


func _price(middle: Vector2, cost: Dictionary, s: float) -> void:
	var goods: Array = cost.keys().filter(func(g): return float(cost[g]) > 0.0)
	var wide := 0.0
	for good: String in goods:
		wide += 18.0 * s + WGStone.width(str(int(cost[good])), int(16 * s)) + 6.0 * s
	var x := middle.x - wide * 0.5
	for good: String in goods:
		paint_good(self, good, Rect2(x, middle.y, 18.0 * s, 18.0 * s))
		x += 18.0 * s
		var text := str(int(cost[good]))
		WGStone.line(self, Vector2(x, middle.y + 14.0 * s), text, int(16 * s), WGStone.TEXT if good == "bogarite" or armies.towns.has(player, good) >= float(cost[good]) else WGStone.BAD)
		x += WGStone.width(text, int(16 * s)) + 6.0 * s


## The picture of a good. Bogarite is a ball of glass, a bit over half full.
func paint_good(canvas: CanvasItem, good: String, box: Rect2) -> void:
	if good == "bogarite":
		paint_ball(canvas, box.get_center(), box.size.x * 0.40, 0.58)
	elif paint_model.is_valid():
		paint_model.call(canvas, good, box, Color(1.0, 0.96, 0.9))


static func paint_ball(canvas: CanvasItem, at: Vector2, r: float, level: float) -> void:
	canvas.draw_circle(at, r + 1.5, INK)
	canvas.draw_circle(at, r, Color("#5a4a78"))
	var tilt := sin(Time.get_ticks_msec() * 0.0021 + at.x) * 0.12
	var top := asin(clampf(1.0 - level * 2.0, -1.0, 1.0))
	var points := PackedVector2Array()
	for i in 15:
		points.append(at + Vector2.from_angle(lerpf(top + tilt, PI - top + tilt, i / 14.0)) * r * 0.9)
	canvas.draw_colored_polygon(points, Color("#a45fe0"))
	canvas.draw_line(points[0], points[-1], Color("#d9b2ff"), maxf(r * 0.14, 1.0))
	canvas.draw_circle(at + Vector2(-0.35, -0.42) * r, maxf(r * 0.18, 1.0), Color(1, 1, 1, 0.85))


## A scholar: a goblin's head in what its trade wears.
func _draw_scholar(at: Vector2, r: float, branch: String) -> void:
	var skin := Color("#86a838")
	var dark := Color("#5c7f2a")
	var robe := _color(branch) if branch != "" else WGStone.AMBER
	# Shoulders, ears, head.
	var body := PackedVector2Array()
	for i in 13:
		body.append(at + Vector2(-cos(i * PI / 12.0) * r * 1.0, r * 1.05 - sin(i * PI / 12.0) * r * 0.75))
	draw_colored_polygon(PackedVector2Array(Array(body).map(func(p): return at + Vector2(0, r * 0.4) + (p - at - Vector2(0, r * 0.4)) * (1.0 + 3.0 / r))), INK)
	draw_colored_polygon(body, robe.darkened(0.12))
	for side: float in [-1.0, 1.0]:
		var ear := PackedVector2Array([at + Vector2(side * 0.5, -0.42) * r, at + Vector2(side * 1.42, -0.52) * r, at + Vector2(side * 0.55, 0.12) * r])
		draw_colored_polygon(PackedVector2Array([ear[0] + Vector2(0, -3), ear[1] + Vector2(side * 5, 0), ear[2] + Vector2(0, 3)]), INK)
		draw_colored_polygon(ear, dark)
	draw_circle(at + Vector2(0, -0.12) * r, r * 0.68 + 2.0, INK)
	draw_circle(at + Vector2(0, -0.12) * r, r * 0.68, skin)
	# Tired eyes and a nose that goes first.
	for side: float in [-1.0, 1.0]:
		var eye := at + Vector2(side * 0.27, -0.22) * r
		draw_circle(eye, r * 0.17, INK)
		draw_circle(eye + Vector2(0, r * 0.03), r * 0.12, Color("#f0d66a"))
		draw_circle(eye + Vector2(0, r * 0.05), r * 0.05, INK)
		draw_rect(Rect2(eye - Vector2(0.19, 0.19) * r, Vector2(0.38, 0.17) * r), dark)
	draw_line(at + Vector2(-0.24, 0.36) * r, at + Vector2(0.26, 0.33) * r, INK, maxf(r * 0.06, 1.0))
	draw_circle(at + Vector2(0.02, 0.08) * r, r * 0.23, INK)
	draw_circle(at + Vector2(0.02, 0.07) * r, r * 0.18, Color("#a9b04a"))
	match branch:
		"evolution":
			# A kerchief, and an egg that has to be kept warm.
			var cloth := PackedVector2Array()
			for i in 11:
				cloth.append(at + Vector2(-cos(i * PI / 10.0) * 0.74, -0.32 - sin(i * PI / 10.0) * 0.56) * r)
			draw_colored_polygon(cloth, INK)
			draw_colored_polygon(PackedVector2Array(Array(cloth).map(func(p): return at + Vector2(0, -0.4) * r + (p - at - Vector2(0, -0.4) * r) * 0.9)), robe.lightened(0.25))
			draw_colored_polygon(outline("evolution", at + Vector2(0, 0.86) * r, r * 0.32), INK)
			draw_colored_polygon(outline("evolution", at + Vector2(0, 0.86) * r, r * 0.26), Color("#f1e3c4"))
		"bogarite":
			# Goggles pushed up, and a full flask.
			for side: float in [-1.0, 1.0]:
				draw_circle(at + Vector2(side * 0.26, -0.62) * r, r * 0.25, INK)
				draw_circle(at + Vector2(side * 0.26, -0.62) * r, r * 0.18, WGBuildingMeshes.BRASS)
				draw_circle(at + Vector2(side * 0.26, -0.62) * r, r * 0.11, Color("#d9b2ff"))
			paint_ball(self, at + Vector2(0, 0.86) * r, r * 0.30, 0.6)
		_:
			# Feathers, because somebody has to be in charge.
			for i in 5:
				var way := Vector2.from_angle(-PI * 0.5 + (i - 2) * 0.32)
				var root := at + Vector2(0, -0.5) * r + way * r * 0.2
				draw_line(root, root + way * r * 0.74, INK, r * 0.24)
				draw_line(root, root + way * r * 0.70, [Color("#c23a26"), Color("#f1e3c4"), Color("#e6a532")][i % 3], r * 0.14)
			draw_rect(Rect2(at + Vector2(-0.62, -0.62) * r, Vector2(1.24, 0.22) * r), INK)
			draw_rect(Rect2(at + Vector2(-0.58, -0.58) * r, Vector2(1.16, 0.14) * r), WGTownMeshes.HIDE)


## The lintel: what this is, how far the age is, and the way back to the map.
func _draw_top() -> void:
	WGStone.wall(self, Rect2(0, 0, size.x, 48), 1.0)
	draw_rect(Rect2(0, 48, size.x, 3), WGStone.DARK)
	WGStone.heading(self, Vector2(20, 33), "Research", 26)
	var all := research.open_ideas(player).filter(func(i): return not i.gives.has("age"))
	var done := all.filter(func(i): return research.knows(player, i.id)).size()
	var bar := Rect2(size.x * 0.5 - 190.0, 14.0, 380.0, 22.0)
	WGStone.hole(self, bar)
	draw_rect(Rect2(bar.position + Vector2(2, 2), Vector2((bar.size.x - 4.0) * done / maxf(all.size(), 1.0), bar.size.y - 4.0)), Color("#a45fe0"))
	WGStone.line(self, bar.position + Vector2(0, 16), "%d of %d ideas until the next age" % [done, all.size()] if research.next_age(player) >= 0 else "%d of %d ideas" % [done, all.size()], 17, WGStone.TEXT, bar.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	_way_out = Rect2(size.x - 172.0, 8.0, 158.0, 32.0)
	WGStone.plate(self, _way_out, _way_out.has_point(_mouse))
	WGStone.line(self, _way_out.position + Vector2(0, 22), "Back to the map", 18, WGStone.TEXT, _way_out.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	if _note_left > 0.0:
		var wide := WGStone.width(_note, 20) + 32.0
		var box := Rect2(Vector2((size.x - wide) * 0.5, 62.0).floor(), Vector2(wide, 32))
		WGStone.strip(self, box)
		WGStone.line(self, box.position + Vector2(16, 23), _note, 20, WGStone.AMBER)


## The ledge with everybody who can study. One lives in each research building.
func _draw_ledge() -> void:
	_tokens.clear()
	var ledge := Rect2(0, size.y - LEDGE, size.x, LEDGE)
	WGStone.wall(self, ledge, 1.0)
	draw_rect(Rect2(ledge.position - Vector2(0, 3), Vector2(ledge.size.x, 3)), WGStone.DARK)
	draw_rect(Rect2(ledge.position, Vector2(ledge.size.x, 2)), WGStone.RIM)
	var some: Array[Dictionary] = []
	for b: Dictionary in research.branches():
		var busy := research.studies(player, b.id)
		var own := research.halls(player, b.id).size()
		for i in own:
			some.append({"kind": "scholar", "branch": b.id, "idea": busy[i] if i < busy.size() else ""})
		if own < research.most_halls(player):
			var kind: Dictionary = armies.towns.kinds.get(b.study, {})
			some.append({"kind": "none", "branch": b.id, "idea": "", "name": kind.get("name", ""),
				"why": ("Build a %s to study the %s branch." if own == 0 else "You can build one more %s. It studies the %s branch.") % [kind.get("name", ""), b.name]})
	# Work on the next age takes any of them.
	for id in research.studies(player, ""):
		for one in some:
			if one.kind == "scholar" and one.idea == "":
				one.idea = id
				break
	var each := minf(224.0, (size.x - 24.0) / maxf(some.size(), 1.0))
	var x := (size.x - each * some.size()) * 0.5
	for one in some:
		var box := Rect2(Vector2(x + 5.0, ledge.position.y + 10.0), Vector2(each - 10.0, 70.0))
		one.box = box
		x += each
		var over := box.has_point(_mouse) and _held.is_empty()
		var name: String = research.branch(one.branch).scholar
		if one.kind == "none":
			WGStone.hole(self, box)
			if paint_model.is_valid():
				paint_model.call(self, research.branch(one.branch).study, Rect2(box.position + Vector2(4, 4), Vector2(60, 60)), Color(0.42, 0.42, 0.42))
			WGStone.line(self, box.position + Vector2(70, 30), name, 19, WGStone.OFF, box.size.x - 74.0)
			WGStone.line(self, box.position + Vector2(70, 50), "Needs %s %s" % ["an" if one.name[0] in "AEIOU" else "a", one.name], 15, WGStone.OFF, box.size.x - 74.0)
		else:
			WGStone.plate(self, box, over, one.idea != "" and not over)
			if not (_held.get("branch", "") == one.branch and one.idea == ""):
				_draw_scholar(box.position + Vector2(36, 38 - (3 if over and one.idea == "" else 0)), 24.0, one.branch)
			WGStone.line(self, box.position + Vector2(72, 30), name, 19, _color(one.branch).lightened(0.35), box.size.x - 76.0)
			WGStone.line(self, box.position + Vector2(72, 50), "Ready to study" if one.idea == "" else ("Waits for bogarite" if research.starves(player, one.idea) else "%s, %s" % [research.idea(one.idea).name, _time_left(one.idea)]), 15, WGStone.AMBER if one.idea == "" else (WGStone.BAD if research.starves(player, one.idea) else WGStone.TEXT), box.size.x - 76.0)
		_tokens.append(one)
	WGStone.line(self, Vector2(0, size.y - 14.0), "Drop a scholar on an idea to begin. Pull the tree to move it, and scroll to see it from closer.", 16, WGStone.MUTED, size.x, HORIZONTAL_ALIGNMENT_CENTER)


## Everything about an idea, as a card beside it.
func _draw_card(id: String) -> void:
	var i := research.idea(id)
	var of := WGResearch.branch_of(i)
	var at := _screen(spots[id])
	var wide := 300.0
	var knows := research.knows(player, id)
	var studies: bool = id in armies.towns.towns[player].war.studies
	var why := "" if knows or studies else (send_refusal(id, _held.branch) if _held else research.refusal(player, id))
	var short: Array = [] if knows or studies else research.needs(id).filter(func(n): return not research.knows(player, n))
	if short.size() > 0 and why.begins_with("Requires"):
		why = "Requires " + ", ".join(short.map(func(n): return research.idea(n).name)) + "."
	var state := "Learned" if knows else ("Under way, %s left" % _time_left(id) if studies else "")
	var opens := unlocks(id)
	var light := ""
	if studies and research.starves(player, id):
		light = "No bogarite has arrived. Without it, this study only creeps along."
	elif not knows and research.charge_of(i) > 0.0:
		light = "Uses up %d bogarite from your hearth while it is studied." % int(research.charge_of(i))
	var texts: Array[Array] = [[i.text, WGStone.MUTED], [i.rule, WGStone.TEXT], [light, WGStone.BAD if studies and research.starves(player, id) else Color("#c79bf0")], ["Leads to " + ", ".join(opens) + "." if opens else "", WGStone.AMBER], [why, WGStone.BAD], [state, WGStone.GOOD]]
	var high := 52.0
	for t in texts:
		if t[0] != "":
			high += WGStone.lines_high(t[0], 18, wide - 28.0) + 6.0
	if not knows and not studies:
		high += 28.0
	var x := at.x + R * _zoom + 26.0
	if x + wide > size.x - 10.0:
		x = at.x - R * _zoom - 26.0 - wide
	var box := Rect2(Vector2(x, clampf(at.y - high * 0.45, 60.0, maxf(size.y - LEDGE - high - 12.0, 60.0))).floor(), Vector2(wide, high))
	WGStone.slab(self, box.grow(4))
	WGStone.heading(self, box.position + Vector2(14, 28), i.name, 21, (_color(of) if of != "" else WGStone.AMBER).lightened(0.3), wide - 28.0)
	var y := box.position.y + 38.0
	for t in texts:
		if t[0] != "":
			y += WGStone.lines(self, Vector2(box.position.x + 14.0, y), t[0], 18, wide - 28.0, t[1]) + 6.0
	if not knows and not studies:
		_price(Vector2(box.position.x + 100.0, y + 2.0), _needed(i), 1.1)
		var seconds := int(float(i.seconds) / maxf(armies.towns.boon(player, "study"), 0.01))
		WGStone.line(self, Vector2(box.position.x, y + 18.0), "%d:%02d" % [seconds / 60, seconds % 60], 18, WGStone.MUTED, wide - 14.0, HORIZONTAL_ALIGNMENT_RIGHT)


## The names of the buildings, units and ideas that wait for an idea.
func unlocks(id: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for k: Dictionary in armies.towns.kinds.values():
		if k.get("idea", "") == id:
			out.append(k.name)
	for k: Dictionary in armies.kinds.values():
		if k.get("idea", "") == id:
			out.append(k.name)
	for i in research.ideas:
		if id in _roots(i.id):
			out.append(i.name)
	return out
