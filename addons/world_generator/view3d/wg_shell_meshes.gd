@tool
class_name WGShellMeshes
extends RefCounted
## The hard parts of a crab or lobster: plates over the back, claws, jointed legs, eyes on stalks, feelers and
## a tail fan. WGCreatureMesh calls these for shapes with "carapace", "claws", "stalk" or "feelers".
##
## Shell has flat planes and sharp edges, and every plane has one tone. The flesh in the joints stays soft.

## The claw at the right crushes, the one at the left cuts: size, length of the fingers, how stout they are.
const CRUSHER := [1.16, 0.88, 1.16]
const CUTTER := [0.90, 1.35, 0.78]


## A long piece of shell through some places. sizes are half the width (across up) and half the height (along up).
static func hull(m: WGCreatureMesh, path: Array, sizes: Array, up: Vector3, color: Color, sides := 6, owner := 0) -> void:
	if m.coarse:
		sides = clampi(sides - 2, 4, 5)
	var rows: Array[PackedVector3Array] = []
	for i in path.size():
		var along: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := along.cross(up).normalized()
		var over := side.cross(along)
		var row := PackedVector3Array()
		for s in sides:
			var a := TAU * (s + 0.5) / sides
			row.append(path[i] + side * cos(a) * sizes[i].x + over * sin(a) * sizes[i].y)
		rows.append(row)
	for i in path.size() - 1:
		for s in sides:
			var next := (s + 1) % sides
			_plane(m, [rows[i][s], rows[i + 1][s], rows[i + 1][next], rows[i][next]], (path[i] + path[i + 1]) * 0.5, color, i * 7 + s)
	# The near end sits inside something else.
	for end: int in [path.size() - 1]:
		if maxf(sizes[end].x, sizes[end].y) > 0.008:
			var inside: Vector3 = path[1] if end == 0 else path[end - 1]
			for s in sides:
				_plane(m, [rows[end][s], rows[end][(s + 1) % sides], path[end]], inside, color, end)
	m._moved(owner)


## One flat plane that looks away from inside. No two have quite the same tone.
static func _plane(m: WGCreatureMesh, corners: Array, inside: Vector3, color: Color, number: int) -> void:
	var middle := Vector3.ZERO
	for c: Vector3 in corners:
		middle += c / corners.size()
	var n: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[corners.size() - 1])
	if n.length_squared() < 1e-14:
		return
	n = n.normalized()
	if n.dot(middle - inside) < 0.0:
		n = -n
	var tone := color.lightened(maxf(n.y, 0.0) * 0.10) if n.y > -0.3 else color.lerp(m._belly, 0.35).darkened(0.15)
	tone = tone.darkened(WGHash.unit(311, number, corners.size()) * 0.10)
	m.solid.triangle(corners[0], corners[1], corners[2], n, n, n, tone)
	if corners.size() == 4:
		m.solid.triangle(corners[0], corners[2], corners[3], n, n, n, tone)


## A sheet of shell: rows of places from front to back, each from one side to the other. It lies around middles, one
## for each row, and gets a dark edge that shows how thick it is.
static func plate(m: WGCreatureMesh, rows: Array, middles: Array, thick: float, color: Color, owner := 0) -> void:
	for i in rows.size() - 1:
		for s in rows[i].size() - 1:
			# Dark along the middle, paler towards the sides.
			var side := absf((s + 0.5) / (rows[i].size() - 1.0) * 2.0 - 1.0)
			var tone := color.lerp(m._mark, 0.62 * (1.0 - side)).lerp(m._belly, 0.36 * smoothstep(0.55, 1.0, side))
			_plane(m, [rows[i][s], rows[i + 1][s], rows[i + 1][s + 1], rows[i][s + 1]], (middles[i] + middles[i + 1]) * 0.5, tone, i * 11 + s)
	var rim: Array = []
	for s in rows[0].size():
		rim.append([rows[0][s], middles[0]])
	for i in range(1, rows.size()):
		rim.append([rows[i][-1], middles[i]])
	for s in range(rows[0].size() - 2, -1, -1):
		rim.append([rows[-1][s], middles[-1]])
	for i in range(rows.size() - 2, -1, -1):
		rim.append([rows[i][0], middles[i]])
	var edge := color.lerp(m._mark, 0.65)
	for i in rim.size() - 1:
		var a: Vector3 = rim[i][0]
		var b: Vector3 = rim[i + 1][0]
		var a2: Vector3 = a + (rim[i][1] - a).normalized() * thick
		var b2: Vector3 = b + (rim[i + 1][1] - b).normalized() * thick
		m.solid.quad(a, b, b2, a2, edge)
	m._moved(owner)


# --- Flesh under the shell -----------------------------------------------------------------

## The swollen back that the plates lie on. Comes before the flesh is sculpted.
static func flesh(m: WGCreatureMesh) -> void:
	var s := m.shape
	var c: float = s.carapace
	m._limb(m._along(0.0) + Vector3(0, s.chest * 0.30, 0), m._along(0.7) + Vector3(0, s.waist * 0.25, 0), s.chest * 0.98 * c, s.waist * 0.95 * c, soft(m), 0, 0.10, 1.25 * s.wide)


## The color of what is not covered by shell.
static func soft(m: WGCreatureMesh) -> Color:
	return m._main.lerp(m._belly, 0.55)


# --- Shell ---------------------------------------------------------------------------------

## The way out of the back, and a place on the straight line through it. Goes on past both ends.
static func _line(m: WGCreatureMesh, t: float) -> Vector3:
	return m._spine[0].lerp(m._spine[-1], t)


static func dress(m: WGCreatureMesh) -> void:
	var s := m.shape
	if s.carapace > 0.0:
		_back(m)
		_tail(m)
	if s.feelers > 0.0:
		for h in m._heads:
			_feelers(m, h)


## Rows of places that lie close to the flesh, however it was changed by cards. Each of steps is
## [where along the back, the least distance against the girth, how far the sides stand out].
static func _rows(m: WGCreatureMesh, steps: Array, columns: int, open: float, lift: float) -> Array:
	var along := (m._spine[-1] - m._spine[0]).normalized()
	var up := along.cross(Vector3.RIGHT).normalized()
	var rows: Array = []
	var middles: Array = []
	for step: Array in steps:
		var bone := _line(m, step[0])
		var girth := m._thick(step[0]) * float(m.shape.carapace)
		var row := PackedVector3Array()
		for i in columns:
			var a := lerpf(-open, open, i / (columns - 1.0))
			var side := absf(a) / open
			var way := (Vector3.RIGHT * sin(a) + up * cos(a)).normalized()
			var least := girth * float(step[1]) * lerpf(1.0, 1.3 * m.shape.wide, absf(sin(a)))
			var skin := (m._touch(bone + way * girth * 3.6, bone) - bone).length()
			row.append(bone + way * (minf(maxf(least, skin), least * 1.7) + lift) + Vector3(signf(a) * girth * float(step[2]) * pow(side, 3.0), 0, 0))
		rows.append(row)
		middles.append(bone)
	return [rows, middles]


static func _back(m: WGCreatureMesh) -> void:
	var s := m.shape
	var girth: float = m._thick(0.1) * s.carapace
	# The large shield. Its front edge hangs over the brow.
	var made := _rows(m, [[-0.62, 0.62, 0.0], [-0.36, 0.98, 0.16], [0.02, 1.10, 0.34], [0.36, 1.10, 0.22], [0.60, 1.02, 0.04]], 8, 1.62, 0.034)
	plate(m, made[0], made[1], 0.045, m._main)
	# Thorns along its sides, and two over the eyes.
	for side: int in [0, -1]:
		var out := Vector3(-1.0 if side == 0 else 1.0, 0, 0)
		for i in range(1, 4):
			var at: Vector3 = made[0][i][side]
			var long := girth * (0.42 - 0.07 * absi(i - 2)) * (1.0 if side == 0 or i != 3 else 0.55)
			hull(m, [at - out * girth * 0.12, at + out * long * 0.5 + Vector3(0, long * 0.08, -long * 0.18), at + out * long * 0.9 + Vector3(0, long * 0.30, -long * 0.55)],
					[Vector2(0.15, 0.10) * girth, Vector2(0.10, 0.07) * girth, Vector2.ONE * 0.003], Vector3.UP, m._main.lerp(m._horn, 0.45), 4)
	for i: int in [2, 5]:
		var at: Vector3 = made[0][0][i]
		hull(m, [at + Vector3(0, -0.01, 0.05), at + Vector3(0, 0.02, -girth * 0.16), at + Vector3(0, 0.05, -girth * 0.36)],
				[Vector2(0.11, 0.07) * girth, Vector2(0.075, 0.05) * girth, Vector2.ONE * 0.003], Vector3.UP, m._main.lerp(m._horn, 0.45), 4)
	# Barnacles, all on one shoulder.
	for spot: Array in [[0.02, 0.62, 0.21], [0.18, 0.92, 0.15], [0.24, 0.52, 0.12], [0.44, -0.75, 0.14]] if not m.coarse else []:
		var bone := _line(m, spot[0])
		var way := Vector3(sin(spot[1]) * 1.2, cos(spot[1]), 0).normalized()
		var foot := m._touch(bone + way * girth * 3.6, bone)
		var r: float = girth * spot[2]
		hull(m, [foot, foot + way * (0.034 + r * 0.75)], [Vector2(r, r) * 1.25, Vector2(r, r) * 0.62], Vector3.FORWARD, m._horn.lerp(m._mark, 0.12), 6)
		hull(m, [foot + way * (0.030 + r * 0.75), foot + way * (0.038 + r * 0.76)], [Vector2(r, r) * 0.36, Vector2(r, r) * 0.34], Vector3.FORWARD, m._mark.darkened(0.3), 5)
	# Two rings behind it, each tucked under the one before.
	for i in 2:
		var from := 0.50 + i * 0.24
		made = _rows(m, [[from, 0.98 - i * 0.08, 0.0], [from + 0.16, 1.03 - i * 0.08, 0.03], [from + 0.33, 1.02 - i * 0.08, 0.08]], 7, 1.45, 0.024 - i * 0.004)
		plate(m, made[0], made[1], 0.035, m._main.lerp(m._mark, 0.16 + 0.12 * i))


## Rings around the tail, and a fan of paddles at its end.
static func _tail(m: WGCreatureMesh) -> void:
	var s := m.shape
	if s.tail <= 0.05:
		return
	for i in 5:
		var a := m._tail[i]
		var b := m._tail[i + 1]
		var along := (b - a).normalized()
		var up := along.cross(Vector3.RIGHT).normalized()
		var rows: Array = []
		var middles: Array = []
		for k in 2:
			var at := a.lerp(b, k * 1.22 - 0.06)
			var r: float = s.tail_thick * (1.75 - (i + k * 0.4) * 0.17) + k * 0.012
			var row := PackedVector3Array()
			for n in 6:
				var turn := lerpf(-1.75, 1.75, n / 5.0)
				row.append(at + (Vector3.RIGHT * sin(turn) * 1.22 + up * cos(turn)) * r)
			rows.append(row)
			middles.append(at)
		plate(m, rows, middles, 0.022, m._main.lerp(m._mark, 0.12 + 0.10 * (i % 2)), m._tail_owner)
	if s.tail_tip != "paddles":
		return
	var end := m._tail[-1]
	var way := (m._tail[-1] - m._tail[-2]).normalized()
	way = (way + Vector3(0, 0.12, 0)).normalized()
	var size: float = s.tail_thick * 3.1
	for i: int in [-2, 2, -1, 1, 0]:
		var turn := i * 0.58
		var out := (way * cos(turn) + Vector3.RIGHT * sin(turn)).normalized()
		var from := end - way * size * 0.15 + Vector3(0, 0.012 * (2 - absi(i)), 0)
		hull(m, [from, from + out * size * 0.55, from + out * size * 1.05, from + out * size * 1.32],
				[Vector2(0.12, 0.06) * size, Vector2(0.31, 0.075) * size, Vector2(0.35, 0.05) * size, Vector2(0.20, 0.02) * size], Vector3.UP,
				m._main if i % 2 else m._main.lerp(m._mark, 0.25), 4, m._tail_owner)


## Two long feelers that sweep back, one with a kink, two short ones, and a drooping moustache of mouth legs.
static func _feelers(m: WGCreatureMesh, h: Dictionary) -> void:
	var f: float = m.shape.feelers * h.small
	var r: float = h.r
	var tone := m._main.lerp(m._mark, 0.45)
	for side: float in [1.0, -1.0]:
		var out: Vector3 = h.side * side
		var root := m._touch(h.at + h.face * r * 2.5 + out * r * 0.45 + h.up * r * 0.15, h.at)
		var path: Array = [root - h.face * 0.02]
		var radii: Array = [0.022]
		var at := root
		for i in 7:
			var t := i / 6.0
			var bend: Vector3 = (h.face * lerpf(1.0, -1.0, t) + out * lerpf(0.45, 0.70, t) + Vector3.UP * lerpf(1.1, -0.30, t)).normalized()
			if side < 0.0 and i == 4:
				bend = (bend + Vector3(0, 0.9, 0)).normalized()
			at += bend * f / 7.0
			path.append(at)
			radii.append(lerpf(0.016, 0.004, t))
		m._tube(path, radii, tone, 4)
		if m.coarse:
			continue
		m._tube([root + out * -r * 0.18, root - out * r * 0.12 + h.face * f * 0.10 + h.up * f * 0.09, root + out * r * 0.05 + h.face * f * 0.20 + h.up * f * 0.10], [0.012, 0.010, 0.003], tone, 4)
		for i in 3:
			var from := m._touch(h.tip + h.face * 0.3 + out * r * (0.14 + 0.26 * i) - h.up * r * 0.18, h.tip - h.face * r * 0.6)
			var long := r * (0.95 - 0.16 * i)
			hull(m, [from - h.face * 0.01, from + (h.face * 0.25 - h.up * 0.55 + out * 0.22) * long, from + (h.face * 0.10 - h.up * 1.05 + out * 0.08) * long],
					[Vector2(0.17, 0.14) * r, Vector2(0.14, 0.11) * r, Vector2(0.03, 0.03) * r], h.face, m._main.lerp(m._belly, 0.30 + 0.15 * i), 5)


## A jointed leg from the knee down.
static func leg(m: WGCreatureMesh, hip: Vector3, knee: Vector3, foot: Vector3, thick: float, owner: int) -> void:
	var up := Vector3.UP
	hull(m, [hip.lerp(knee, 0.35), hip.lerp(knee, 0.72), knee + (knee - hip) * 0.06], [Vector2(1.15, 1.25) * thick, Vector2(1.40, 1.50) * thick, Vector2(0.95, 1.0) * thick], up, m._main, 6, owner)
	var way := (foot - knee) * Vector3(1, 0, 1)
	up = way.normalized() if way.length() > 0.01 else Vector3.FORWARD
	var middle := knee.lerp(foot, 0.45) + up * thick * 0.55
	hull(m, [knee + (knee - middle) * 0.12, knee.lerp(middle, 0.55), middle], [Vector2(0.80, 0.80) * thick, Vector2(1.05, 1.10) * thick, Vector2(0.72, 0.75) * thick], up, m._main.lerp(m._mark, 0.18), 6, owner)
	hull(m, [middle + (knee - middle) * 0.08, middle.lerp(foot, 0.4), foot], [Vector2(0.62, 0.66) * thick, Vector2(0.62, 0.62) * thick, Vector2(0.10, 0.10) * thick], up, m._mark.lerp(m._horn, 0.12), 5, owner)


## An arm in plates, with a claw where others have a hand.
static func arm(m: WGCreatureMesh, shoulder: Vector3, elbow: Vector3, hand: Vector3, side: float, owner: int) -> void:
	var s := m.shape
	var kind: Array = CRUSHER if side > 0.0 else CUTTER
	# Great pincers from a card make these claws larger, instead of adding a second pair.
	var c: float = s.claws * kind[0] * (1.0 + s.pincers * 0.6)
	var long: float = kind[1]
	var stout: float = kind[2]
	var out := Vector3(side, 0, 0)
	hull(m, [shoulder - out * c * 0.10, shoulder.lerp(elbow, 0.30), shoulder.lerp(elbow, 0.75), elbow], [Vector2(0.16, 0.17) * c, Vector2(0.25, 0.26) * c, Vector2(0.19, 0.20) * c, Vector2(0.12, 0.12) * c], Vector3.BACK, m._main, 6, owner)
	var wrist := elbow.lerp(hand, 0.72)
	hull(m, [elbow + (elbow - hand) * 0.10, elbow.lerp(wrist, 0.6), wrist], [Vector2(0.13, 0.13) * c, Vector2(0.22, 0.23) * c, Vector2(0.13, 0.13) * c], Vector3.UP, m._main.lerp(m._mark, 0.14), 6, owner)
	# The claw opens upwards and to the middle, so it reads from above and from the front.
	var face := Vector3(-side * 0.22, -0.02, -1).normalized()
	var open := Vector3(-side * 0.75, 0.80, 0)
	open = (open - face * open.dot(face)).normalized()
	var palm := hand + face * c * 0.30
	hull(m, [wrist - face * c * 0.02, hand + face * c * 0.02, palm, palm + face * c * 0.20],
			[Vector2(0.11, 0.12) * c, Vector2(0.24, 0.33) * c * Vector2(stout, 1), Vector2(0.23, 0.36) * c * Vector2(stout, 1), Vector2(0.15, 0.25) * c * Vector2(stout, 1)], open, m._main, 8, owner)
	var tip := m._horn
	var low := palm - open * c * 0.17 + face * c * 0.10
	hull(m, [low, low + (face * 0.34 * long - open * 0.07) * c, low + (face * 0.58 * long + open * 0.01) * c], [Vector2(0.16 * stout, 0.17) * c, Vector2(0.13 * stout, 0.12) * c, Vector2(0.075 * stout, 0.07) * c], open, m._main, 6, owner)
	hull(m, [low + (face * 0.56 * long + open * 0.005) * c, low + (face * 0.80 * long + open * 0.17) * c], [Vector2(0.078 * stout, 0.072) * c, Vector2.ONE * 0.004], open, tip, 6, owner)
	var high := palm + open * c * 0.20 + face * c * 0.06
	hull(m, [high - face * c * 0.05, high + (face * 0.26 * long + open * 0.24) * c, high + (face * 0.52 * long + open * 0.24) * c], [Vector2(0.13 * stout, 0.14) * c, Vector2(0.12 * stout, 0.12) * c, Vector2(0.07 * stout, 0.07) * c], open, m._main.lerp(m._mark, 0.12), 6, owner)
	hull(m, [high + (face * 0.50 * long + open * 0.245) * c, high + (face * 0.76 * long + open * 0.08) * c], [Vector2(0.073 * stout, 0.072) * c, Vector2.ONE * 0.004], open, tip, 6, owner)
	if m.coarse:
		return
	# Blunt teeth to crush with, or a row of small ones to cut.
	var teeth := 2 if side > 0.0 else 3
	for i in teeth:
		var t := (i + 1.0) / (teeth + 0.6)
		var at := low + (face * 0.50 * long * t + open * 0.05) * c
		var r := (0.075 if side > 0.0 else 0.045) * c
		hull(m, [at, at + open * r * 1.9], [Vector2(r, r), Vector2(r, r) * 0.35], face, tip.darkened(0.06), 5, owner)
	# A knob on the elbow.
	hull(m, [elbow - out * c * 0.02, elbow + (out * 0.22 + Vector3(0, 0.05, 0.10)) * c], [Vector2(0.09, 0.09) * c, Vector2.ONE * 0.004], Vector3.UP, m._main.lerp(m._horn, 0.45), 4, owner)
