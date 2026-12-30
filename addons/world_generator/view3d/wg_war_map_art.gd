@tool
class_name WGWarMapArt
extends RefCounted
## The pen drawings of the war map. Every one stands with its foot at a place of the canvas, and s is its width
## in the pixels of that canvas. Light comes from the upper left, so the hatching is on the right.

const INK := Color("#342114")
const PAPER := Color("#ecdab2")
const PALE := Color("#f4e8cc")
const RED := Color("#8a3b1e")
const VIOLET := Color("#8a55b8")


## A stroke that starts and ends thin, like one from a quill.
static func stroke(c: CanvasItem, points: PackedVector2Array, wide: float, color := INK, thin := 0.35) -> void:
	var n := points.size()
	for i in n - 1:
		var t := (i + 0.5) / (n - 1)
		c.draw_line(points[i], points[i + 1], color, wide * lerpf(thin, 1.0, sin(t * PI)))


static func curve(from: Vector2, by: Vector2, to: Vector2, steps := 8) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in steps + 1:
		var t := i / float(steps)
		out.append(from.lerp(by, t).lerp(by.lerp(to, t), t))
	return out


static func _shape(c: CanvasItem, points: PackedVector2Array, fill: Color, wide: float, line := INK) -> void:
	c.draw_colored_polygon(points, fill)
	var round := points.duplicate()
	round.append(points[0])
	c.draw_polyline(round, line, wide)


static func _bump(roll: float, k: int) -> float:
	return fposmod(roll * 91.7 + k * 0.618, 1.0) - 0.5


# --- Land ----------------------------------------------------------------------------------

static func sign_of(c: CanvasItem, what: String, at: Vector2, s: float, roll := 0.5, white := false, fire := false) -> void:
	match what:
		"peak": peak(c, at, s, roll, white, fire)
		"hill": hill(c, at, s, roll)
		"conifer": conifer(c, at, s, roll)
		"broadleaf": broadleaf(c, at, s, roll)
		"jungle": palm(c, at, s * 1.1, roll)
		"acacia": acacia(c, at, s * 1.1, roll)
		"dead_tree": dead_tree(c, at, s, roll)
		"cactus": cactus(c, at, s, roll)
		"reeds": reeds(c, at, s, roll)
		"sand": sand(c, at, s, roll)
		"grass": grass(c, at, s)
		"cave": cave(c, at, s)
		"whirl": whirl(c, at, s)


static func peak(c: CanvasItem, at: Vector2, s: float, roll: float, white := false, fire := false) -> void:
	var tall := s * (0.80 + 0.25 * roll)
	var lean := (roll - 0.5) * 0.22
	# The ridge from the left foot over the top to the right foot. A crooked hump, not a triangle.
	var ridge := PackedVector2Array()
	var shape := [Vector2(-0.52, 0), Vector2(-0.43, 0.17), Vector2(-0.33, 0.33), Vector2(-0.24, 0.56), Vector2(-0.15, 0.80),
		Vector2(-0.05, 0.96), Vector2(0.03, 1.0), Vector2(0.11, 0.90), Vector2(0.18, 0.70), Vector2(0.28, 0.51), Vector2(0.36, 0.28), Vector2(0.46, 0.12), Vector2(0.54, 0)]
	for i in shape.size():
		var v: Vector2 = shape[i]
		var shift := Vector2(_bump(roll, i) * 0.045, _bump(roll, i + 20) * 0.10) if i > 0 and i < shape.size() - 1 else Vector2.ZERO
		ridge.append(at + Vector2((v.x + shift.x + lean * v.y) * s, -(v.y + shift.y) * tall))
	c.draw_colored_polygon(ridge, PALE if white else PAPER)
	var w := maxf(s * 0.030, 1.6)
	# Shade: strokes from the ridge down the dark side, long at the top.
	var top := 6
	for i in 13:
		var t := i / 12.0
		var k := lerpf(top, ridge.size() - 1.2, t)
		var from := ridge[int(k)].lerp(ridge[mini(int(k) + 1, ridge.size() - 1)], fposmod(k, 1.0))
		var long := (at.y - from.y) * lerpf(0.74, 0.55, t)
		var to := from + Vector2(-long * 0.36 - s * 0.02, long)
		stroke(c, curve(from, from.lerp(to, 0.5) + Vector2(s * 0.035, 0), to, 5), w * lerpf(1.25, 0.8, t), INK, 0.25)
		if not white and t < 0.75:
			var next := from + Vector2(-s * 0.012, long * 0.14)
			stroke(c, curve(next, next.lerp(to, 0.4) + Vector2(s * 0.03, 0), next.lerp(to, 0.62), 4), w * 0.9, INK, 0.3)
	# A crease on the light side.
	var mark := ridge[4].lerp(ridge[3], 0.3)
	stroke(c, curve(mark + Vector2(s * 0.05, tall * 0.13), mark + Vector2(s * 0.03, tall * 0.3), mark + Vector2(-s * 0.06, tall * 0.42), 5), w * 0.6)
	stroke(c, curve(mark + Vector2(-s * 0.08, tall * 0.32), mark + Vector2(-s * 0.12, tall * 0.42), mark + Vector2(-s * 0.18, tall * 0.50), 4), w * 0.5)
	c.draw_polyline(ridge.slice(0, 7), INK, w * 0.85)
	c.draw_polyline(ridge.slice(6), INK, w * 1.35)
	if fire:
		var mouth := ridge[6]
		for k in 3:
			var puff := mouth + Vector2(s * (0.04 + k * 0.10), -s * (0.10 + k * 0.13))
			c.draw_circle(puff, s * (0.055 + k * 0.022), PAPER)
			c.draw_arc(puff, s * (0.055 + k * 0.022), -2.9, 1.6, 12, INK, w * 0.7)
		c.draw_circle(mouth, s * 0.035, RED)


static func hill(c: CanvasItem, at: Vector2, s: float, roll: float) -> void:
	var line := curve(at + Vector2(-0.6 * s, 0), at + Vector2((-0.1 + roll * 0.2) * s, -s * 0.95), at + Vector2(0.6 * s, 0), 9)
	c.draw_colored_polygon(line, PAPER)
	c.draw_polyline(line, INK, maxf(s * 0.05, 1.3))
	for i in 5:
		var from := line[5].lerp(line[8], i / 4.0)
		stroke(c, PackedVector2Array([from, from + Vector2(-0.05, 0.13) * s, from + Vector2(-0.12, 0.26 - i * 0.03) * s]), maxf(s * 0.05, 1.3), INK, 0.3)


static func conifer(c: CanvasItem, at: Vector2, s: float, roll: float) -> void:
	var tall := s * (1.15 + 0.4 * roll)
	var w := maxf(s * 0.075, 1.2)
	c.draw_line(at, at + Vector2(0, -tall * 0.25), INK, w * 1.4)
	_shape(c, PackedVector2Array([at + Vector2(-0.36 * s, -tall * 0.18), at + Vector2(0, -tall), at + Vector2(0.36 * s, -tall * 0.18)]), PAPER, w)
	c.draw_colored_polygon(PackedVector2Array([at + Vector2(0.05 * s, -tall * 0.2), at + Vector2(0, -tall), at + Vector2(0.36 * s, -tall * 0.2)]), INK)


static func broadleaf(c: CanvasItem, at: Vector2, s: float, roll: float) -> void:
	var w := maxf(s * 0.075, 1.2)
	var r := s * (0.40 + 0.08 * roll)
	var middle := at + Vector2(0, -s * 0.78)
	c.draw_line(at, middle, INK, w * 1.7)
	var crown := PackedVector2Array()
	for k in 14:
		var a := TAU * k / 14.0
		crown.append(middle + Vector2(cos(a) * 1.12, sin(a)) * r * (1.0 if k % 2 else 0.86))
	_shape(c, crown, PAPER, w)
	c.draw_arc(middle, r * 0.72, -0.8, 1.7, 9, INK, r * 0.50)


static func palm(c: CanvasItem, at: Vector2, s: float, roll: float) -> void:
	var w := maxf(s * 0.085, 1.2)
	var top := at + Vector2((roll - 0.5) * 0.4, -1.05) * s
	c.draw_polyline(curve(at, at + Vector2((0.5 - roll) * 0.3, -0.5) * s, top, 5), INK, w * 1.3)
	for k in 5:
		var way := Vector2.from_angle(-PI + PI * k / 4.0)
		stroke(c, curve(top, top + way * s * 0.32 + Vector2(0, -s * 0.12), top + way * s * 0.48 + Vector2(0, s * 0.20), 4), w * 1.5, INK, 0.5)


static func acacia(c: CanvasItem, at: Vector2, s: float, _roll: float) -> void:
	var w := maxf(s * 0.075, 1.2)
	var top := at + Vector2(0, -s * 0.62)
	c.draw_line(at, top, INK, w * 1.4)
	_shape(c, PackedVector2Array([top + Vector2(-0.55, 0.02) * s, top + Vector2(-0.3, -0.22) * s, top + Vector2(0.25, -0.24) * s, top + Vector2(0.55, 0.02) * s]), PAPER, w)
	c.draw_line(top + Vector2(0.05, -0.05) * s, top + Vector2(0.42, -0.05) * s, INK, s * 0.11)


static func dead_tree(c: CanvasItem, at: Vector2, s: float, roll: float) -> void:
	var w := maxf(s * 0.095, 1.3)
	var fork := at + Vector2((roll - 0.5) * 0.2, -0.5) * s
	c.draw_line(at, fork, INK, w * 1.4)
	c.draw_line(fork, fork + Vector2(-0.32, -0.42) * s, INK, w)
	c.draw_line(fork, fork + Vector2(0.16, -0.62) * s, INK, w)
	c.draw_line(fork + Vector2(0.07, -0.28) * s, fork + Vector2(0.36, -0.40) * s, INK, w * 0.8)


static func cactus(c: CanvasItem, at: Vector2, s: float, _roll: float) -> void:
	var w := maxf(s * 0.16, 1.6)
	c.draw_line(at, at + Vector2(0, -s), INK, w)
	c.draw_polyline(PackedVector2Array([at + Vector2(0, -0.35) * s, at + Vector2(-0.3, -0.40) * s, at + Vector2(-0.3, -0.70) * s]), INK, w * 0.7)
	c.draw_polyline(PackedVector2Array([at + Vector2(0, -0.5) * s, at + Vector2(0.28, -0.52) * s, at + Vector2(0.28, -0.85) * s]), INK, w * 0.7)


static func reeds(c: CanvasItem, at: Vector2, s: float, roll: float) -> void:
	var w := maxf(s * 0.07, 1.1)
	c.draw_line(at + Vector2(-0.55, 0) * s, at + Vector2(0.55, 0) * s, INK, w)
	c.draw_line(at + Vector2(-0.25, 0.18) * s, at + Vector2(0.35, 0.18) * s, INK, w)
	for k in 4:
		var foot := at + Vector2(-0.3 + k * 0.2, 0) * s
		c.draw_line(foot, foot + Vector2((k - 1.5) * 0.09, -0.45 - 0.25 * absf(_bump(roll, k))) * s, INK, w)


static func sand(c: CanvasItem, at: Vector2, s: float, roll: float) -> void:
	for k in 5:
		c.draw_circle(at + Vector2(_bump(roll, k) * 1.5, _bump(roll, k + 9) * 1.0) * s, maxf(s * 0.075, 1.2), INK)


static func grass(c: CanvasItem, at: Vector2, s: float) -> void:
	for k in 3:
		c.draw_line(at + Vector2((k - 1) * 0.10, 0) * s, at + Vector2((k - 1) * 0.28, -0.34 - 0.10 * float(k == 1)) * s, INK, maxf(s * 0.07, 1.1))


static func cave(c: CanvasItem, at: Vector2, s: float) -> void:
	var rock := PackedVector2Array()
	var mouth := PackedVector2Array()
	for k in 9:
		var way := Vector2.from_angle(-PI + PI * k / 8.0)
		rock.append(at + way * s * (0.88 + 0.10 * float(k % 2)))
		mouth.append(at + Vector2(way.x * 0.52, way.y * 0.62) * s)
	_shape(c, rock, PAPER, maxf(s * 0.12, 1.5))
	c.draw_colored_polygon(mouth, INK)


static func whirl(c: CanvasItem, at: Vector2, s: float) -> void:
	var line := PackedVector2Array()
	for k in 34:
		var t := k / 33.0
		line.append(at + Vector2.from_angle(t * TAU * 2.4) * Vector2(1.15, 0.72) * s * (0.10 + 0.95 * t))
	c.draw_circle(at, s * 0.9, PAPER.darkened(0.10))
	c.draw_polyline(line, INK, maxf(s * 0.13, 1.5))


# --- Sea -----------------------------------------------------------------------------------

## A galley with one slanted sail. turn is 1 to sail right and -1 to sail left.
static func ship(c: CanvasItem, at: Vector2, s: float, turn: float, round := false) -> void:
	var p := func(x: float, y: float) -> Vector2: return at + Vector2(x * turn, y) * s
	var w := maxf(s * 0.016, 1.2)
	c.draw_colored_polygon(PackedVector2Array([p.call(-0.66, 0.10), p.call(0.62, 0.10), p.call(0.50, -0.20), p.call(-0.60, -0.24)]), Color("#d9cba4"))
	for k in 5:
		c.draw_polyline(curve(p.call(-0.70 + k * 0.05, 0.02 + k * 0.026), p.call(-0.1, 0.075 + k * 0.026), p.call(0.72 - k * 0.07, 0.0 + k * 0.03), 7), INK, w * 0.8)
	var deck: Array[Vector2] = [p.call(-0.55, -0.24), p.call(-0.40, -0.10), p.call(0.0, -0.06), p.call(0.36, -0.10), p.call(0.62, -0.19)]
	var hull := PackedVector2Array(deck)
	hull.append_array([p.call(0.46, 0.04), p.call(0.30, 0.09), p.call(-0.36, 0.09), p.call(-0.50, 0.0)])
	_shape(c, hull, PAPER.darkened(0.12), w * 1.5)
	for k in 3:
		c.draw_polyline(PackedVector2Array([p.call(-0.47 + k * 0.03, -0.045 + k * 0.035), p.call(0.0, -0.015 + k * 0.032), p.call(0.47 - k * 0.05, -0.055 + k * 0.038)]), INK, w * 1.1)
	c.draw_rect(Rect2(p.call(-0.60 if turn > 0 else -0.44, -0.36), Vector2(0.16, 0.13) * s), INK)
	c.draw_rect(Rect2(p.call(-0.60 if turn > 0 else -0.44, -0.36) + Vector2(0.03, 0.035) * s, Vector2(0.10, 0.06) * s), PAPER)
	for k in 8:
		var hole: Vector2 = p.call(-0.32 + k * 0.085, 0.02)
		c.draw_line(hole, hole + Vector2(-0.075 * turn, 0.115) * s, INK, w)
	c.draw_line(p.call(-0.02, -0.06), p.call(0.01, -0.86), INK, w * 2.2)
	var sail: PackedVector2Array
	if round:
		sail = curve(p.call(-0.28, -0.74), p.call(0.30, -0.62), p.call(-0.20, -0.20), 7)
		var other := curve(p.call(0.24, -0.20), p.call(0.72, -0.56), p.call(0.28, -0.76), 7)
		sail.append_array(other)
	else:
		sail = curve(p.call(-0.42, -0.24), p.call(-0.12, -0.52), p.call(0.30, -0.98), 6)
		sail.append_array(curve(p.call(0.30, -0.98), p.call(0.52, -0.42), p.call(0.20, -0.16), 7).slice(1))
	_shape(c, sail, PALE, w * 1.5)
	for k in 7:
		var t := 0.10 + k * 0.115
		var a := sail[0].lerp(sail[-1], t)
		var b: Vector2 = sail[6].lerp(sail[-1], t * 0.85 + 0.10)
		stroke(c, curve(b, a.lerp(b, 0.5) + Vector2(0.07 * turn, 0.02) * s, b.lerp(a, 0.55), 4), w * 1.1, INK, 0.4)
	if not round:
		c.draw_line(p.call(-0.45, -0.20), p.call(0.33, -1.02), INK, w * 1.7)
	c.draw_colored_polygon(PackedVector2Array([p.call(0.01, -1.0), p.call(-0.24, -0.95), p.call(-0.12, -0.91), p.call(-0.24, -0.87), p.call(0.01, -0.86)]), RED)
	c.draw_line(p.call(0.01, -0.84), p.call(0.01, -1.01), INK, w * 1.4)


## A sea serpent that did not want to be on the map.
static func serpent(c: CanvasItem, at: Vector2, s: float, turn: float) -> void:
	var p := func(x: float, y: float) -> Vector2: return at + Vector2(x * turn, y) * s
	var w := maxf(s * 0.016, 1.3)
	for k in 3:
		var x := -0.56 + k * 0.33
		var r := 0.155 - k * 0.0 - (2 - k) * 0.026
		var arch := PackedVector2Array()
		for i in 11:
			arch.append(p.call(x - cos(PI * i / 10.0) * r, -sin(PI * i / 10.0) * r * 1.35))
		for i in 11:
			arch.append(p.call(x + cos(PI * i / 10.0) * r * 0.45, -sin(PI * i / 10.0) * r * 0.62))
		_shape(c, arch, PAPER, w * 1.3)
		for i in range(1, 9):
			var a := PI * i / 9.0
			c.draw_line(p.call(x - cos(a) * r, -sin(a) * r * 1.35), p.call(x - cos(a) * r * 0.74, -sin(a) * r * 1.0), INK, w)
			c.draw_colored_polygon(PackedVector2Array([p.call(x - cos(a - 0.12) * r, -sin(a - 0.12) * r * 1.35), p.call(x - cos(a) * r * 1.2, -sin(a) * r * 1.62), p.call(x - cos(a + 0.12) * r, -sin(a + 0.12) * r * 1.35)]), INK)
	var neck := curve(p.call(0.30, 0.0), p.call(0.28, -0.34), p.call(0.42, -0.50), 6)
	neck.append_array(PackedVector2Array([p.call(0.56, -0.55), p.call(0.70, -0.50), p.call(0.80, -0.43), p.call(0.80, -0.37), p.call(0.60, -0.36)]))
	neck.append_array(curve(p.call(0.53, -0.34), p.call(0.44, -0.24), p.call(0.47, 0.0), 5))
	_shape(c, neck, PAPER, w * 1.4)
	for k in 6:
		c.draw_line(p.call(0.47 + 0.004 * k, -0.03 - k * 0.045), p.call(0.38, -0.05 - k * 0.045), INK, w)
	# Tired eye, long mouth, ears.
	c.draw_circle(p.call(0.58, -0.47), s * 0.034, PALE)
	c.draw_arc(p.call(0.58, -0.47), s * 0.034, 0, TAU, 12, INK, w)
	c.draw_circle(p.call(0.59, -0.46), s * 0.013, INK)
	c.draw_line(p.call(0.53, -0.495), p.call(0.635, -0.475), INK, w * 2.4)
	c.draw_polyline(PackedVector2Array([p.call(0.80, -0.395), p.call(0.68, -0.405), p.call(0.60, -0.385)]), INK, w * 1.2)
	c.draw_circle(p.call(0.76, -0.44), s * 0.009, INK)
	_shape(c, PackedVector2Array([p.call(0.46, -0.52), p.call(0.36, -0.68), p.call(0.53, -0.56)]), PAPER, w)
	for k in 5:
		var x := -0.80 + k * 0.33
		c.draw_polyline(curve(p.call(x, 0.03), p.call(x + 0.10, -0.035), p.call(x + 0.24, 0.035), 6), INK, w * 1.2)


## The rose, with the words sailors around here use.
static func compass(c: CanvasItem, at: Vector2, s: float, font: Font) -> void:
	c.draw_circle(at, s * 0.70, Color(PAPER, 0.92))
	for r: float in [0.70, 0.665, 0.46]:
		c.draw_arc(at, s * r, 0, TAU, 72, INK, s * (0.018 if r == 0.70 else 0.009))
	for k in 32:
		var way := Vector2.from_angle(TAU * k / 32.0)
		c.draw_line(at + way * s * (0.60 if k % 2 else 0.56), at + way * s * 0.665, INK, s * 0.010)
	for turn: int in [1, 0]:
		for k in 4:
			var a := TAU * k / 4.0 - PI / 2.0 + turn * PI / 4.0
			var long := s * (0.92 if turn == 0 else 0.60)
			var tip := at + Vector2.from_angle(a) * long
			var left := at + Vector2.from_angle(a - PI / 4.0) * s * 0.17
			var right := at + Vector2.from_angle(a + PI / 4.0) * s * 0.17
			c.draw_colored_polygon(PackedVector2Array([at, left, tip]), PALE)
			c.draw_colored_polygon(PackedVector2Array([at, right, tip]), RED if k == 0 and turn == 0 else INK)
			c.draw_polyline(PackedVector2Array([at, left, tip, right, at]), INK, s * 0.012)
	c.draw_circle(at, s * 0.055, PALE)
	c.draw_arc(at, s * 0.055, 0, TAU, 20, INK, s * 0.012)
	var letters := int(s * 0.23)
	for one: Array in [["Cold", Vector2(0, -1.05)], ["Early", Vector2(1.28, 0.07)], ["Warm", Vector2(0, 1.17)], ["Late", Vector2(-1.24, 0.07)]]:
		words(c, font, at + one[1] * s, one[0], letters)


## Text in the middle over a place, with paper around it so lines do not run through it.
static func words(c: CanvasItem, font: Font, at: Vector2, text: String, letters: int, color := INK, halo := PAPER) -> void:
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
	var from := at - Vector2(wide * 0.5, 0)
	c.draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, maxi(int(letters * 0.34), 4), Color(halo, 0.88))
	c.draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letters, color)


## A scroll with rolled ends. Returns the free part in the middle.
static func scroll(c: CanvasItem, box: Rect2) -> Rect2:
	var s := box.size.y
	var w := s * 0.014
	var curl := s * 0.13
	# The ends hang behind.
	for side: float in [-1.0, 1.0]:
		var x := box.position.x if side < 0 else box.end.x
		var tail := PackedVector2Array([Vector2(x - side * curl * 0.2, box.position.y + s * 0.16), Vector2(x + side * curl * 1.5, box.position.y + s * 0.22),
			Vector2(x + side * curl * 1.05, box.position.y + s * 0.55), Vector2(x + side * curl * 1.6, box.end.y + s * 0.06), Vector2(x - side * curl * 0.2, box.end.y + s * 0.02)])
		_shape(c, tail, PAPER.darkened(0.16), w)
		for k in 9:
			var y := lerpf(box.position.y + s * 0.24, box.end.y - s * 0.03, k / 8.0)
			c.draw_line(Vector2(x, y), Vector2(x + side * curl * lerpf(0.75, 0.35, fposmod(k * 0.618, 1.0)), y + s * 0.012), INK, w * 0.7)
	var top := curve(box.position, box.position + Vector2(box.size.x * 0.5, s * 0.07), Vector2(box.end.x, box.position.y), 12)
	var bottom := curve(box.end, Vector2(box.get_center().x, box.end.y + s * 0.07), Vector2(box.position.x, box.end.y), 12)
	var sheet := top.duplicate()
	sheet.append_array(bottom)
	_shape(c, sheet, PALE, w * 1.7)
	var inner := PackedVector2Array()
	for p in top:
		inner.append(p + Vector2((box.get_center().x - p.x) * 0.05, s * 0.055))
	for p in bottom:
		inner.append(p + Vector2((box.get_center().x - p.x) * 0.05, -s * 0.055))
	inner.append(inner[0])
	c.draw_polyline(inner, INK, w * 0.7)
	return box.grow_individual(-s * 0.12, -s * 0.10, -s * 0.12, -s * 0.06)


# --- What moves ----------------------------------------------------------------------------

## A few huts around a flag. More of them as the town grows.
static func town(c: CanvasItem, at: Vector2, s: float, color: Color, huts: int, at_sea := false, flag: Texture2D = null) -> void:
	var spots: Array[Vector2] = [Vector2(0, 0), Vector2(-0.62, 0.10), Vector2(0.62, 0.12), Vector2(-0.30, 0.38), Vector2(0.36, 0.42), Vector2(-0.98, 0.36), Vector2(1.0, 0.40), Vector2(0.02, 0.68)]
	var w := maxf(s * 0.075, 1.3)
	c.draw_set_transform(at + Vector2(0, s * 0.18), 0.0, Vector2(1.0, 0.55))
	c.draw_circle(Vector2.ZERO, s * (0.95 + 0.06 * huts), Color(PAPER, 0.9))
	c.draw_set_transform(Vector2.ZERO)
	c.draw_line(at + Vector2(0, -0.3) * s, at + Vector2(0, -1.65) * s, INK, w * 1.3)
	if flag:
		# Drawn larger than the plain ones, so its sign can be read.
		var cloth := Rect2(at + Vector2(0, -1.95) * s, Vector2(1.5, 1.0) * s)
		c.draw_line(at + Vector2(0, -1.0) * s, at + Vector2(0, -2.0) * s, INK, w * 1.3)
		c.draw_texture_rect(flag, cloth, false)
		c.draw_rect(cloth, INK, false, w)
	else:
		_shape(c, PackedVector2Array([at + Vector2(0, -1.68) * s, at + Vector2(1.0, -1.52) * s, at + Vector2(0.78, -1.28) * s, at + Vector2(1.0, -1.02) * s, at + Vector2(0, -0.92) * s]), color, w)
	for k in clampi(huts, 1, spots.size()):
		var foot := at + spots[k] * s
		var r := s * (0.40 if k == 0 else 0.29)
		if at_sea:
			# Under water they live in shells.
			var dome := PackedVector2Array()
			for i in 9:
				dome.append(foot + Vector2(-cos(PI * i / 8.0), -sin(PI * i / 8.0) * 1.15) * r)
			_shape(c, dome, PALE, w)
			for i in 3:
				c.draw_line(foot, dome[2 + i * 2], INK, w * 0.7)
		else:
			_shape(c, PackedVector2Array([foot + Vector2(-0.72, 0) * r, foot + Vector2(-0.72, -0.62) * r, foot + Vector2(0.72, -0.62) * r, foot + Vector2(0.72, 0) * r]), PALE, w)
			_shape(c, PackedVector2Array([foot + Vector2(-1.1, -0.55) * r, foot + Vector2(0, -1.75) * r, foot + Vector2(1.1, -0.55) * r]), color.lerp(PAPER, 0.45), w)
			c.draw_rect(Rect2(foot + Vector2(-0.18, -0.42) * r, Vector2(0.36, 0.42) * r), INK)
	if at_sea:
		for k in 3:
			var from := at + Vector2(-1.2 + k * 0.8, 0.72) * s
			c.draw_polyline(curve(from, from + Vector2(0.35, -0.22) * s, from + Vector2(0.8, 0) * s, 5), INK, w)


## An army as mapmakers draw it: a block, one half inked in the color of the nation. full is its strength.
static func army(c: CanvasItem, at: Vector2, s: float, color: Color, gangs: int, full: float, yours: bool) -> void:
	var box := Rect2(at - Vector2(0.62, 0.42) * s, Vector2(1.24, 0.84) * s)
	var w := maxf(s * 0.10, 1.4)
	if yours:
		c.draw_rect(box.grow(s * 0.24), Color(PALE, 0.95))
		c.draw_rect(box.grow(s * 0.24), RED, false, w * 0.8)
	c.draw_rect(box, PALE)
	c.draw_colored_polygon(PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), Vector2(box.position.x, box.end.y)]), color)
	c.draw_line(Vector2(box.end.x, box.position.y), Vector2(box.position.x, box.end.y), INK, w * 0.7)
	c.draw_rect(box, INK, false, w)
	for k in gangs:
		c.draw_circle(Vector2(at.x + (k - (gangs - 1) * 0.5) * s * 0.34, box.position.y - s * 0.24), s * 0.13, INK)
	if full < 0.99:
		c.draw_line(box.end + Vector2(-box.size.x, s * 0.22), box.end + Vector2(-box.size.x * (1.0 - full), s * 0.22), RED, w)


## Dots along a way with a point at its end.
static func march(c: CanvasItem, way: PackedVector2Array, s: float, color: Color) -> void:
	var left := s * 0.9
	for i in way.size() - 1:
		var long := way[i].distance_to(way[i + 1])
		while left < long:
			var a := way[i].lerp(way[i + 1], left / long)
			var b := way[i].lerp(way[i + 1], minf((left + s * 0.42) / long, 1.0))
			c.draw_line(a, b, INK, s * 0.26)
			c.draw_line(a, b, color, s * 0.12)
			left += s * 0.75
		left -= long
	if way.size() > 1 and way[-1].distance_to(way[0]) > s:
		var to := (way[-1] - way[-2]).normalized() if way[-1] != way[-2] else Vector2.UP
		var side := to.orthogonal() * s * 0.36
		_shape(c, PackedVector2Array([way[-1] + to * s * 0.3, way[-1] - to * s * 0.42 + side, way[-1] - to * s * 0.42 - side]), color, maxf(s * 0.08, 1.2))


## Bogarite is always a ball of glass with something moving in it.
static func crystal(c: CanvasItem, at: Vector2, s: float, clock: float, owner := Color.TRANSPARENT) -> void:
	if owner.a > 0.0:
		c.draw_circle(at, s * 1.42, INK)
		c.draw_circle(at, s * 1.26, owner)
	c.draw_circle(at, s, INK)
	c.draw_circle(at, s * 0.84, PALE.lerp(VIOLET, 0.22))
	var full := PackedVector2Array()
	var tilt := sin(clock * 1.3 + at.x) * 0.16
	for k in 13:
		full.append(at + Vector2.from_angle(0.15 + tilt + (PI - 0.3) * k / 12.0) * s * 0.84)
	c.draw_colored_polygon(full, VIOLET)
	c.draw_circle(at + Vector2(-0.30, -0.34) * s, s * 0.17, Color.WHITE)


## A small dragon with its wings up. It looks bored, to the right or to the left.
static func dragon(c: CanvasItem, at: Vector2, s: float, left := false) -> void:
	var p := func(x: float, y: float) -> Vector2: return at + Vector2(-x if left else x, y) * s
	var w := maxf(s * 0.045, 1.3)
	for side: float in [-1.0, 1.0]:
		_shape(c, PackedVector2Array([p.call(side * 0.08, -0.38), p.call(side * 0.42, -0.98), p.call(side * 0.86, -0.72), p.call(side * 0.66, -0.58), p.call(side * 0.60, -0.36), p.call(side * 0.40, -0.44), p.call(side * 0.24, -0.20)]), RED.lerp(PAPER, 0.35), w)
		c.draw_line(p.call(side * 0.42, -0.98), p.call(side * 0.60, -0.36), INK, w * 0.7)
		c.draw_line(p.call(side * 0.42, -0.98), p.call(side * 0.24, -0.22), INK, w * 0.7)
	_shape(c, PackedVector2Array([p.call(-0.16, 0.0), p.call(-0.18, -0.30), p.call(-0.06, -0.60), p.call(-0.12, -0.84), p.call(0.04, -0.94), p.call(0.30, -0.80), p.call(0.28, -0.70), p.call(0.10, -0.66), p.call(0.16, -0.32), p.call(0.18, 0.0)]), PAPER, w)
	stroke(c, curve(p.call(0.14, -0.02), p.call(0.62, 0.10), p.call(0.56, -0.20), 6), w * 1.8, INK, 0.5)
	c.draw_line(p.call(0.0, -0.80), p.call(0.12, -0.78), INK, w * 1.5)


## Somebody very large, seen from very far away.
static func giant(c: CanvasItem, at: Vector2, s: float) -> void:
	var p := func(x: float, y: float) -> Vector2: return at + Vector2(x, y) * s
	var w := maxf(s * 0.05, 1.3)
	_shape(c, PackedVector2Array([p.call(-0.30, 0.0), p.call(-0.48, -0.42), p.call(-0.34, -0.72), p.call(0.34, -0.72), p.call(0.48, -0.42), p.call(0.30, 0.0), p.call(0.08, 0.0), p.call(0.0, -0.18), p.call(-0.08, 0.0)]), PAPER, w)
	_shape(c, PackedVector2Array([p.call(-0.20, -0.66), p.call(-0.22, -0.98), p.call(0.0, -1.10), p.call(0.22, -0.98), p.call(0.20, -0.66)]), PAPER, w)
	c.draw_line(p.call(-0.15, -0.90), p.call(-0.04, -0.87), INK, w * 1.5)
	c.draw_line(p.call(0.15, -0.90), p.call(0.04, -0.87), INK, w * 1.5)
	c.draw_line(p.call(-0.08, -0.74), p.call(0.08, -0.74), INK, w)
	for k in 4:
		c.draw_line(p.call(0.40 - k * 0.07, -0.55), p.call(0.28 - k * 0.07, -0.20), INK, w * 0.7)
