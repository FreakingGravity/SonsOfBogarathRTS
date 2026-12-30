@tool
class_name WGCreatureMesh
extends RefCounted
## Sculpts a creature from the numbers in its shape. Flesh is a soft mass of round limbs melted into each
## other, so it has shoulders, cheeks and a belly instead of looking put together from balls. Horns, eyes,
## claws, feathers and shells are set on top of it. See SHAPE for what a body can say about itself.
##
## A creature is about one unit long, stands on the origin and faces -Z. UV tells the shader how a point
## moves: UV.x is the kind of movement plus its phase, UV.y how much. Alpha 0 marks the shadow and alpha
## 0.5 whatever glows.

const SHAPE := {
	# Trunk: length, radii from front to back, width against height, how far the back sags, how much
	# higher the chest is than the hips, and bends from side to side.
	"length": 1.0, "chest": 0.24, "waist": 0.22, "hip": 0.23, "wide": 0.95, "sag": 0.03, "rise": 0.0, "coil": 0.0,
	# Legs: length, pairs, stance (stand, sprawl, bird), thickness and foot (paw, hoof, claw, web, none).
	"leg": 0.42, "pairs": 2, "stance": "stand", "leg_thick": 0.085, "foot": "paw", "arms": 0.0,
	# Heads, the neck and its angle in degrees, and the face.
	"heads": 1, "neck": 0.26, "neck_up": 35.0, "neck_thick": 0.13, "head": 0.17, "snout": 0.17, "snout_thick": 0.10,
	"snout_down": 18.0, "nose": "round", "ears": "point", "ear": 0.13, "eye": 0.042, "eyes": 2, "eye_high": 0.42, "beak": 0.0,
	"mood": 0.0,
	# Tail: length, thickness, angle in degrees and tip (none, tuft, fan, fluke, stinger, club, bushy).
	"tail": 0.4, "tail_thick": 0.05, "tail_up": -25.0, "tail_tip": "none",
	# Wings (none, feather, skin, insect) and their length, fins, and how much the whole body winds.
	"wings": "none", "span": 0.9, "fin": 0.0, "dorsal": 0.0, "wave": 0.0, "pincers": 0.0, "bristle": 0.0, "float": 0.0,
	# Shell: plates over the back and tail, claws in place of hands, eyes on stalks and long feelers, see WGShellMeshes.
	"carapace": 0.0, "claws": 0.0, "stalk": 0.0, "feelers": 0.0,
}
const PAINT := {"main": "#8a6a48", "belly": "#cdb48a", "mark": "#4f3a2c", "horn": "#d8c9a4", "eye": "#e6c84a", "pattern": "plain", "glow": "#ffb347"}
const FAR := 1.0
const DARK := Color("#241a1c")
enum Move { STILL, LEG, WING, WAVE }

var spec: Dictionary
var shape: Dictionary
var solid := WGPropMeshes.new()
var moves := PackedVector2Array()
## Whether this is the model for far away. Small pieces of shell are left out then.
var coarse := false

var _parts: Array = []
var _main: Color
var _belly: Color
var _mark: Color
var _horn: Color
var _glow: Color
# Round limbs: ends, radii, blend, width, color, owner.
var _limbs: Array[Dictionary] = []
# What moves together: { kind, phase, from (a height, a distance from the middle, or a place along Z), size }.
var _owners: Array[Dictionary] = [{"kind": Move.STILL, "phase": 0.0, "from": 0.0, "size": 0.0}]
var _spine: PackedVector3Array = []
var _girth: PackedFloat32Array = []
var _heads: Array[Dictionary] = []
var _tail: PackedVector3Array = []
var _tail_owner := 0
var _low := Vector3.ZERO
var _cell := 0.03
var _nx := 0
var _ny := 0
var _nz := 0
var _field := PackedFloat32Array()
var _near := PackedInt32Array()


## spec is what WGCreatures.make() returns. fine is the number of cells along the longest side.
static func build(from: Dictionary, fine := 44) -> ArrayMesh:
	return mesh_of(arrays(from, fine))


## Where hands and cards can take hold of a creature: { head, neck, belly, back, legs, tail, wings }. What
## it doesn't have is missing. Quick, because nothing is sculpted.
static func spots(from: Dictionary) -> Dictionary:
	var m := bones(from)
	var s := m.shape
	var middle: Vector3 = m._spine[m._spine.size() / 2]
	var out := {"belly": middle - Vector3(0, s.waist * 0.95, 0), "back": middle + Vector3(0, s.waist, 0), "middle": middle}
	if not m._heads.is_empty():
		var h: Dictionary = m._heads[0]
		out.head = h.at + h.up * h.r * 1.1
		out.face = h.tip
		if s.neck >= 0.08:
			out.neck = m._spine[0].lerp(h.at, 0.55) + Vector3(0, s.neck_thick, 0.03)
	if s.pairs > 0 and s.leg > 0.0:
		for l in m._limbs:
			if l.owner > 0 and (not out.has("legs") or minf(l.a.y, l.b.y) < out.legs.y - 0.001):
				out.legs = l.a if l.a.y < l.b.y else l.b
	if s.tail > 0.05:
		out.tail = m._tail[-1]
	if s.wings != "none":
		var bone := m._along(0.25)
		out.wings = bone + Vector3(s.span * 0.75, s.span * 0.2 + s.chest * 0.5, 0)
	return out


## A creature of which only the limbs are laid out. Quick, because nothing is sculpted.
static func bones(from: Dictionary) -> WGCreatureMesh:
	var m := WGCreatureMesh.new()
	m.spec = from
	m.shape = SHAPE.merged(from.shape, true)
	m._trunk()
	m._legs()
	m._neck_and_heads()
	m._tail_flesh()
	return m


## The slow half of build(). Safe to run in a thread.
static func arrays(from: Dictionary, fine := 44) -> Array:
	return WGCreatureMesh.new()._make(from, fine)


static func mesh_of(made: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, made)
	return out


func _make(from: Dictionary, fine: int) -> Array:
	spec = from
	coarse = fine < 30
	shape = SHAPE.merged(from.shape, true)
	var paint: Dictionary = PAINT.merged(from.paint, true)
	_main = Color(str(paint.main))
	_belly = Color(str(paint.belly))
	_mark = Color(str(paint.mark))
	_horn = Color(str(paint.horn))
	_glow = Color(str(paint.glow))
	_parts = from.parts
	_trunk()
	_legs()
	var bare := _limbs.size()
	_neck_and_heads()
	_tail_flesh()
	if shape.carapace > 0.0:
		WGShellMeshes.flesh(self)
		for i in bare:
			_limbs[i].color = WGShellMeshes.soft(self)
	_flesh_parts()
	_sculpt(fine)
	_skin(str(paint.pattern))
	_dress()
	var r: float = maxf(shape.chest, shape.hip) * 1.1
	solid.shadow(maxf(r, shape.length * 0.42) + (0.25 * shape.span if shape.wings != "none" else 0.0), _spine[0].y * 0.8)
	_moved(0, true)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = solid.points
	out[Mesh.ARRAY_NORMAL] = solid.normals
	out[Mesh.ARRAY_COLOR] = solid.colors
	out[Mesh.ARRAY_TEX_UV] = moves
	return out


# --- Flesh ---------------------------------------------------------------------------------

func _limb(a: Vector3, b: Vector3, ra: float, rb: float, color: Color, owner := 0, blend := 0.09, wide := 1.0) -> void:
	_limbs.append({"a": a, "b": b, "ra": ra, "rb": rb, "k": blend, "wide": wide, "color": color, "owner": owner})


func _own(kind: Move, phase: float, from: float, size := 1.0) -> int:
	_owners.append({"kind": kind, "phase": phase, "from": from, "size": size})
	return _owners.size() - 1


## Height of the middle of the back's bone above the ground.
func _stand() -> float:
	var low: float = maxf(shape.waist, maxf(shape.chest, shape.hip))
	if shape.pairs == 0 or shape.leg <= 0.0:
		return low * 0.98 + shape.float
	return shape.leg + low * (0.25 if shape.stance == "sprawl" else 0.55) + shape.float


func _trunk() -> void:
	var high := _stand()
	var n := 3 if shape.coil <= 0.0 else 9
	for i in n:
		var t := i / (n - 1.0)
		var z: float = (t - 0.5) * shape.length
		var y: float = high + shape.rise * (0.5 - t) - shape.sag * sin(t * PI)
		_spine.append(Vector3(sin(t * TAU * 1.35 + 0.4) * shape.coil * (0.55 + 0.45 * sin(t * PI)), y, z))
		_girth.append(lerpf(shape.chest, shape.waist, t * 2.0) if t < 0.5 else lerpf(shape.waist, shape.hip, t * 2.0 - 1.0))
	for i in n - 1:
		_limb(_spine[i], _spine[i + 1], _girth[i], _girth[i + 1], _main, 0, 0.12, shape.wide)
	if shape.pairs > 0 and shape.stance == "stand":
		# A heavier belly, and a ridge of muscle over the shoulders.
		_limb(_spine[1] + Vector3(0, -shape.waist * 0.35, 0.05), _spine[1] + Vector3(0, -shape.waist * 0.3, -0.2 * shape.length), shape.waist * 0.85, shape.chest * 0.8, _main, 0, 0.12, shape.wide)
		_limb(_spine[0] + Vector3(0, shape.chest * 0.45, 0.04), _spine[0] + Vector3(0, shape.chest * 0.2, 0.22 * shape.length), shape.chest * 0.62, shape.chest * 0.5, _main, 0, 0.12)


## A place on the bone of the back, from 0 at the chest to 1 at the hips.
func _along(t: float) -> Vector3:
	var at := clampf(t, 0.0, 1.0) * (_spine.size() - 1)
	var i := mini(int(at), _spine.size() - 2)
	return _spine[i].lerp(_spine[i + 1], at - i)


func _thick(t: float) -> float:
	var at := clampf(t, 0.0, 1.0) * (_girth.size() - 1)
	var i := mini(int(at), _girth.size() - 2)
	return lerpf(_girth[i], _girth[i + 1], at - i)


## How far the elbows are from the middle. Claws need more room between them than hands.
static func reach_of(from: Dictionary) -> float:
	return from.chest * (1.05 if from.claws <= 0.0 else 1.05 + 0.95 * minf(from.claws, 1.0))


func _legs() -> void:
	var pairs: int = shape.pairs if shape.leg > 0.0 else 0
	var thick: float = shape.leg_thick
	for i in pairs:
		var t := 0.06 + 0.88 * (i / (pairs - 1.0) if pairs > 1 else 0.62)
		if shape.stance == "sprawl":
			t = 0.05 + 0.8 * (i / maxf(pairs - 1.0, 1.0))
			if shape.claws > 0.0:
				# The arms need the room in front.
				t = 0.38 + 0.52 * (i / maxf(pairs - 1.0, 1.0))
		var root := _along(t)
		var r := _thick(t)
		var rear := pairs > 1 and i >= pairs / 2
		for side: float in [1.0, -1.0]:
			var phase := fposmod(i * 0.5 + (0.0 if side > 0.0 else 0.5), 1.0) * 0.96
			if pairs > 2:
				phase = fposmod(i * 0.29 + (0.0 if side > 0.0 else 0.5), 1.0) * 0.96
			var hip: Vector3
			var knee: Vector3
			var foot: Vector3
			var way := Vector3(0, 0, -1)
			if shape.stance == "sprawl":
				var turn := lerpf(-0.75, 0.75, i / maxf(pairs - 1.0, 1.0))
				way = Vector3(side * cos(turn), 0, sin(turn))
				hip = root + Vector3(side * r * 0.55, -r * 0.2, 0)
				knee = hip + way * (r * 0.5 + shape.leg * 0.55) + Vector3(0, shape.leg * 0.35, 0)
				foot = hip + way * (r * 0.5 + shape.leg * 1.05)
			else:
				var bend := 0.10 if rear or shape.stance == "bird" else -0.05
				hip = root + Vector3(side * r * 0.62 * shape.wide, -r * 0.25, 0)
				knee = Vector3(hip.x + side * 0.02, hip.y * 0.52, hip.z - bend * 0.9)
				foot = Vector3(hip.x + side * 0.02, 0, hip.z + bend * (0.4 if shape.stance == "bird" else 0.25))
				if rear and shape.stance == "stand":
					# The hock of a hind leg points backwards.
					knee.y = hip.y * 0.60
					var hock := Vector3(knee.x, hip.y * 0.30, hip.z + 0.09)
					foot = Vector3(knee.x, 0, hip.z + 0.04)
					var o := _own(Move.LEG, phase, hip.y)
					_limb(hip, knee, thick * 2.0, thick * 1.25, _main, o, 0.09)
					_leg_end(knee, hock, foot, thick, way, o)
					continue
			foot.y = 0.0
			var owner := _own(Move.LEG, phase, maxf(hip.y, knee.y if shape.stance == "sprawl" else 0.0))
			_limb(hip, knee, thick * (1.75 if shape.stance != "sprawl" else 1.2), thick * (1.1 if shape.stance != "bird" else 0.8), _main, owner, 0.08)
			if shape.carapace > 0.0 and shape.stance == "sprawl" and shape.foot == "none":
				_later.append(func(): WGShellMeshes.leg(self, hip, knee, foot, thick, owner))
				continue
			_leg_end(knee, knee.lerp(foot, 0.45) + way * 0.01, foot, thick, way, owner)
	if shape.arms > 0.0:
		var at := _along(0.08)
		for side: float in [1.0, -1.0]:
			var owner := _own(Move.LEG, 0.25 + (0.5 if side > 0.0 else 0.0), at.y, 0.5)
			var elbow := at + Vector3(side * reach_of(shape), -shape.arms * 0.5, 0.03)
			var hand := elbow + Vector3(-side * 0.04, -shape.arms * 0.22, -shape.arms * 0.55)
			_limb(at + Vector3(side * shape.chest * 0.75, 0.02, 0), elbow, thick * 1.05, thick * 0.75, _main, owner, 0.06)
			_limb(elbow, hand, thick * 0.75, thick * 0.65, _main, owner, 0.04)
			if shape.claws > 0.0:
				_later.append(func(): WGShellMeshes.arm(self, at + Vector3(side * shape.chest * 0.75, 0.02, 0), elbow, hand, side, owner))
			else:
				_later.append(_claws.bind(hand, Vector3(0, -0.5, -1), thick * 0.65, owner))


var _later: Array[Callable] = []


func _leg_end(knee: Vector3, middle: Vector3, foot: Vector3, thick: float, way: Vector3, owner: int) -> void:
	var low := maxf(thick * 0.62, 0.012)
	var fine: bool = low < 0.045
	if fine:
		# Too thin for flesh, so these are drawn as jointed tubes.
		var shin := _mark.lerp(_main, 0.35) if shape.stance == "sprawl" else _horn.darkened(0.1)
		_later.append(func(): _tube([knee, middle, foot + Vector3(0, low * 0.8, 0)], [thick * 0.85, low, low * 0.8], shin, 6, owner))
	else:
		_limb(knee, middle, thick * 1.05, low, _main, owner, 0.05)
		_limb(middle, foot + Vector3(0, low * 0.8, 0), low, low * 0.95, _main, owner, 0.04)
	match shape.foot:
		"hoof":
			_later.append(func(): _tube([foot + Vector3(0, low * 1.7, 0), foot + Vector3(0, 0.0, 0) + way * 0.015], [low * 1.0, low * 1.45], _mark.darkened(0.25), 7, owner))
		"paw":
			if fine:
				_later.append(_claws.bind(foot + Vector3(0, low, 0), way, low * 1.6, owner))
			else:
				_limb(foot + Vector3(0, low * 0.7, 0), foot + way * low * 1.3 + Vector3(0, low * 0.55, 0), low * 1.15, low * 0.9, _main.lerp(_mark, 0.35), owner, 0.03)
				_later.append(_claws.bind(foot + way * low * 1.9 + Vector3(0, low * 0.45, 0), way, low * 0.9, owner))
		"claw":
			_later.append(_claws.bind(foot + Vector3(0, low, 0), way, low * 2.6, owner))
		"web":
			_later.append(func():
				var across := Vector3(-way.z, 0, way.x)
				var tip := foot + way * low * 4.5 + Vector3(0, 0.012, 0)
				_fan(foot + Vector3(0, low * 1.4, 0), [tip - across * low * 3.0, foot + way * low * 3.9 - across * low * 1.3, tip, foot + way * low * 3.9 + across * low * 1.3, tip + across * low * 3.0], _main.lerp(_belly, 0.35).darkened(0.12), owner))
		_:
			_later.append(func(): _tube([foot + Vector3(0, low * 2.4, 0), foot], [low * 0.8, 0.002], _mark.darkened(0.2), 5, owner))


func _neck_and_heads() -> void:
	var n: int = maxi(shape.heads, 1)
	for i in n:
		var spread := (i - (n - 1) * 0.5) * (0.62 if n < 3 else 0.7)
		var up := deg_to_rad(shape.neck_up) + (0.12 if n == 3 and i == 1 else 0.0)
		var flat := Vector3(sin(spread), 0, -cos(spread))
		var way := flat * cos(up) + Vector3(0, sin(up), 0)
		var root: Vector3 = _spine[0] + Vector3(0, shape.chest * 0.18, 0) + flat * shape.chest * 0.25
		var reach: float = shape.neck + shape.chest * 0.55
		var top: Vector3 = root + way * reach
		var small := 1.0 if n == 1 else 0.86
		var bend: Vector3 = root.lerp(top, 0.55) + (Vector3(0, 0.035, 0) - flat * 0.03) * minf(shape.neck * 4.0, 1.5)
		_limb(root, bend, shape.neck_thick * 1.35, shape.neck_thick, _main, 0, 0.11)
		_limb(bend, top, shape.neck_thick, shape.neck_thick * 0.92, _main, 0, 0.07)
		var r: float = shape.head * small
		var down := deg_to_rad(shape.snout_down)
		var face := (flat * cos(down) - Vector3(0, sin(down), 0)).normalized()
		var side := Vector3(-flat.z, 0, flat.x)
		var over := side.cross(face).normalized()
		_limb(top - face * r * 0.18, top + face * r * 0.35, r, r * 0.86, _main, 0, 0.06)
		var tip: Vector3 = top + face * (r * 0.6 + shape.snout * small)
		if shape.snout > 0.0:
			_limb(top + face * r * 0.4 - over * r * 0.12, tip, r * 0.66, shape.snout_thick * small, _main, 0, 0.055)
			# The lower jaw, and cheeks.
			_limb(top + face * r * 0.2 - over * r * 0.55, tip - face * 0.03 * small - over * shape.snout_thick * small * 0.72, r * 0.5, shape.snout_thick * small * 0.66, _main.lerp(_belly, 0.55), 0, 0.03)
		for s: float in [1.0, -1.0]:
			_limb(top + side * s * r * 0.52 + face * r * 0.3 - over * r * 0.30, top + side * s * r * 0.5 + face * r * 0.45 - over * r * 0.34, r * 0.44, r * 0.36, _main, 0, 0.04)
			# Brows. They hang over the eyes.
			_limb(top + side * s * r * 0.24 + face * r * 0.72 + over * r * 0.62, top + side * s * r * 0.80 + face * r * 0.30 + over * r * 0.58, r * 0.23, r * 0.18, _main.lerp(_mark, 0.25), 0, 0.045)
		_heads.append({"at": top, "face": face, "side": side, "up": over, "r": r, "tip": tip, "small": small})


func _tail_flesh() -> void:
	var root := _spine[-1] + Vector3(0, shape.hip * 0.25, shape.hip * 0.6)
	_tail_owner = _own(Move.WAVE, 0.0, root.z, 0.0)
	if shape.tail <= 0.0:
		_tail = PackedVector3Array([root, root + Vector3(0, 0, 0.02)])
		return
	var up := deg_to_rad(shape.tail_up)
	var at := root
	_tail.append(at)
	for i in 5:
		# It leaves the hips at its angle, then hangs down or curls up at the end.
		var a := up + (0.22 if shape.tail_up > 20.0 else 0.07) * i
		at += Vector3(sin(i * 0.9) * 0.02, sin(a), cos(a)) * shape.tail / 5.0
		at.y = maxf(at.y, shape.tail_thick * 0.6)
		_tail.append(at)
	_owners[_tail_owner].size = shape.tail
	var fine: bool = shape.tail_thick < 0.045
	for i in 5:
		var ra: float = shape.tail_thick * (1.5 if i == 0 else 1.0) * (1.0 - i * 0.13)
		if fine and i > 0:
			continue
		_limb(_tail[i], _tail[i + 1], maxf(ra, 0.04), maxf(shape.tail_thick * (0.87 - i * 0.13), 0.03), _main, _tail_owner, 0.07)
	if fine:
		_later.append(func():
			var radii: Array = []
			for i in 6:
				radii.append(shape.tail_thick * (1.0 - i * 0.14))
			_tube(_tail, radii, _main, 6, _tail_owner))


## Parts of cards and animals that are made of flesh. The others follow in _dress().
func _flesh_parts() -> void:
	for p: Dictionary in _parts:
		var s := float(p.get("size", 1.0))
		match p.part:
			"hump":
				var at := _along(0.4)
				var r := _thick(0.4)
				_limb(at + Vector3(0, r * 0.75, -0.04), at + Vector3(0, r * 0.8, 0.08), r * 0.72 * s, r * 0.6 * s, _main.lerp(_mark, 0.2), 0, 0.12)
			"shell":
				var a := _along(0.12)
				var b := _along(0.92)
				var r := maxf(_thick(0.5), 0.12)
				var tone := _tint(p, _mark)
				_limb(a + Vector3(0, r * 0.42, 0), b + Vector3(0, r * 0.42, 0), r * 1.12 * s, r * 1.08 * s, tone, 0, 0.02, 1.22)
				_limb(_along(0.5) + Vector3(0, r * 0.62, -0.06), _along(0.5) + Vector3(0, r * 0.62, 0.08), r * 1.15 * s, r * 1.1 * s, tone, 0, 0.05, 1.12)
			"growths":
				# Swollen mounds that the glass balls push out of.
				for spot in _back_spots(int(p.get("count", 5)), 0.55, s):
					_limb(spot.at - spot.out * 0.02, spot.at + spot.out * spot.r * 0.35, spot.r * 1.6, spot.r * 1.22, _main.lerp(_tint(p, Color("#6b3f8c")), 0.55), 0, 0.05)


## Places on the back, spread by a fixed pattern: { at, out, r }. They lie on the flesh to be, more or less.
func _back_spots(count: int, spread: float, s: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in count:
		var t := 0.08 + 0.84 * fposmod(i * 0.618 + 0.21, 1.0)
		var lean := sin(i * 2.7 + 0.6) * spread * PI * 0.5
		var way := Vector3(sin(lean), cos(lean), 0)
		var r := _thick(t)
		out.append({"at": _along(t) + way * r * Vector3(shape.wide, 1, 1), "out": way, "r": (0.075 - 0.012 * (i % 4)) * s})
	return out


func _tint(p: Dictionary, other: Color) -> Color:
	return Color(str(p.color)) if p.has("color") else other


# --- From flesh to skin --------------------------------------------------------------------

## Fills a grid with the distance to the flesh. Every limb only touches the cells around it.
func _sculpt(fine: int) -> void:
	var low := Vector3.INF
	var high := -Vector3.INF
	for l in _limbs:
		var r := maxf(l.ra, l.rb) * maxf(l.wide, 1.0)
		low = low.min(l.a - Vector3.ONE * r).min(l.b - Vector3.ONE * r)
		high = high.max(l.a + Vector3.ONE * r).max(l.b + Vector3.ONE * r)
	var span := high - low
	_cell = maxf(maxf(span.x, span.y), span.z) / fine
	_low = low - Vector3.ONE * _cell * 2.5
	_nx = ceili(span.x / _cell) + 6
	_ny = ceili(span.y / _cell) + 6
	_nz = ceili(span.z / _cell) + 6
	_field.resize(_nx * _ny * _nz)
	_field.fill(FAR)
	_near.resize(_field.size())
	for n in _limbs.size():
		var l := _limbs[n]
		var a: Vector3 = l.a
		var ab: Vector3 = l.b - a
		var long := maxf(ab.length_squared(), 0.000001)
		var ra: float = l.ra
		var grow: float = l.rb - ra
		var k: float = l.k
		var wide: float = l.wide
		var thin := minf(wide, 1.0)
		var r := maxf(l.ra, l.rb) + k + _cell * 1.8
		var from := ((a.min(l.b) - Vector3(r * maxf(wide, 1.0), r, r) - _low) / _cell).floor().max(Vector3.ZERO)
		var to := ((a.max(l.b) + Vector3(r * maxf(wide, 1.0), r, r) - _low) / _cell).ceil().min(Vector3(_nx - 1, _ny - 1, _nz - 1))
		for z in range(int(from.z), int(to.z) + 1):
			for y in range(int(from.y), int(to.y) + 1):
				var i := (z * _ny + y) * _nx + int(from.x)
				var p := Vector3(0, _low.y + y * _cell, _low.z + z * _cell) - a
				for x in range(int(from.x), int(to.x) + 1):
					p.x = _low.x + x * _cell - a.x
					var h := clampf(p.dot(ab) / long, 0.0, 1.0)
					var off := p - ab * h
					off.x /= wide
					var d := (off.length() - ra - grow * h) * thin
					var was := _field[i]
					if d < was:
						_near[i] = n
					var soft := maxf(k - absf(was - d), 0.0)
					_field[i] = minf(was, d) - soft * soft / (4.0 * k)
					i += 1


func _sample(p: Vector3) -> float:
	var g := (p - _low) / _cell
	if g.x < 0.0 or g.y < 0.0 or g.z < 0.0 or g.x >= _nx - 1 or g.y >= _ny - 1 or g.z >= _nz - 1:
		return FAR
	var x := int(g.x)
	var y := int(g.y)
	var z := int(g.z)
	var i := (z * _ny + y) * _nx + x
	var up := _nx
	var on := _nx * _ny
	var fx := g.x - x
	var fy := g.y - y
	return lerpf(lerpf(lerpf(_field[i], _field[i + 1], fx), lerpf(_field[i + up], _field[i + up + 1], fx), fy),
			lerpf(lerpf(_field[i + on], _field[i + on + 1], fx), lerpf(_field[i + on + up], _field[i + on + up + 1], fx), fy), g.z - z)


func _slope(p: Vector3) -> Vector3:
	var e := _cell
	return Vector3(_sample(p + Vector3(e, 0, 0)) - _sample(p - Vector3(e, 0, 0)), _sample(p + Vector3(0, e, 0)) - _sample(p - Vector3(0, e, 0)),
			_sample(p + Vector3(0, 0, e)) - _sample(p - Vector3(0, 0, e))).normalized()


## The first skin on the way from one place towards another.
func _touch(from: Vector3, to: Vector3) -> Vector3:
	var way := to - from
	var steps := ceili(way.length() / (_cell * 0.5))
	var was := FAR
	for i in steps + 1:
		var d := _sample(from + way * i / steps)
		if d <= 0.0:
			return from + way * clampf((i - (0.0 if was <= d else -d / (was - d))) / steps, 0.0, 1.0)
		was = d
	return to


func _skin(pattern: String) -> void:
	var at := {}
	var on := _nx * _ny
	var points := PackedVector3Array()
	var quads := PackedInt32Array()
	var reach := _cell * 1.8
	var step := [1, _nx, on]
	for i in _field.size() - on - _nx - 1:
		var f := _field[i]
		if absf(f) > reach:
			continue
		for axis in 3:
			if (f < 0.0) == (_field[i + step[axis]] < 0.0):
				continue
			# Four cells share this edge. Each has one point.
			var u: int = step[(axis + 1) % 3]
			var v: int = step[(axis + 2) % 3]
			var four := [i, i - u, i - u - v, i - v]
			if f >= 0.0:
				four.reverse()
			for c: int in four:
				if not at.has(c):
					at[c] = points.size()
					points.append(_crossing(c, on))
				quads.append(at[c])
	var normals := PackedVector3Array()
	var tones := PackedColorArray()
	var ways := PackedVector2Array()
	var cells: Array = at.keys()
	for n in points.size():
		var p := points[n]
		var normal := _slope(p)
		normals.append(normal)
		var c: int = cells[n]
		var tone := Color(0, 0, 0, 0)
		for o: int in [0, 1, _nx, _nx + 1, on, on + 1, on + _nx, on + _nx + 1]:
			tone += _limbs[_near[c + o]].color
		tone /= 8.0
		var owner: int = _limbs[_near[c]].owner
		tones.append(_painted(p, normal, tone, pattern))
		ways.append(_way(p, owner))
	for q in range(0, quads.size(), 4):
		for o: int in [0, 1, 2, 0, 2, 3]:
			var n := quads[q + o]
			solid.points.append(points[n])
			solid.normals.append(normals[n])
			solid.colors.append(tones[n])
			moves.append(ways[n])


func _crossing(i: int, on: int) -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	var z := i / on
	var y := (i % on) / _nx
	var base := Vector3(i % _nx, y, z)
	for e: Array in _EDGES:
		var a: int = e[0].x + e[0].y * _nx + e[0].z * on
		var b: int = e[1].x + e[1].y * _nx + e[1].z * on
		var fa := _field[i + a]
		var fb := _field[i + b]
		if (fa < 0.0) != (fb < 0.0):
			sum += Vector3(e[0]).lerp(Vector3(e[1]), fa / (fa - fb))
			n += 1
	return _low + (base + sum / maxi(n, 1)) * _cell


const _EDGES := [[Vector3i(0, 0, 0), Vector3i(1, 0, 0)], [Vector3i(0, 1, 0), Vector3i(1, 1, 0)], [Vector3i(0, 0, 1), Vector3i(1, 0, 1)], [Vector3i(0, 1, 1), Vector3i(1, 1, 1)],
	[Vector3i(0, 0, 0), Vector3i(0, 1, 0)], [Vector3i(1, 0, 0), Vector3i(1, 1, 0)], [Vector3i(0, 0, 1), Vector3i(0, 1, 1)], [Vector3i(1, 0, 1), Vector3i(1, 1, 1)],
	[Vector3i(0, 0, 0), Vector3i(0, 0, 1)], [Vector3i(1, 0, 0), Vector3i(1, 0, 1)], [Vector3i(0, 1, 0), Vector3i(0, 1, 1)], [Vector3i(1, 1, 0), Vector3i(1, 1, 1)]]


## Pale belly, markings, and darker creases.
func _painted(p: Vector3, normal: Vector3, tone: Color, pattern: String) -> Color:
	var out := tone
	var rough := _noise(p * 7.0) * 0.6 + _noise(p * 17.0) * 0.4
	out = out.lerp(_belly, smoothstep(0.15, 0.75, -normal.y + (rough - 0.5) * 0.35) * 0.9)
	var top := smoothstep(-0.35, 0.25, normal.y + (rough - 0.5) * 0.4)
	var amount := 0.0
	match pattern:
		"stripes":
			amount = smoothstep(0.45, 0.62, sin(p.z * 27.0 + absf(p.x) * 7.0 + (rough - 0.5) * 3.0) * 0.5 + 0.5) * top
		"bands":
			amount = smoothstep(0.42, 0.55, sin(p.z * 17.0 + (rough - 0.5)) * 0.5 + 0.5)
		"spots":
			amount = smoothstep(0.60, 0.66, _noise(p * 11.0 + Vector3(4, 9, 2))) * top
		"patches":
			amount = smoothstep(0.50, 0.56, _noise(p * 4.2 + Vector3(1, 5, 8)))
		"saddle":
			amount = smoothstep(0.25, 0.6, normal.y + (rough - 0.5) * 0.7)
		"scales":
			var q := Vector2(p.z * 17.0, (p.y + absf(p.x)) * 17.0)
			q.x += 0.5 * fposmod(floorf(q.y), 2.0)
			amount = smoothstep(0.30, 0.52, Vector2(fposmod(q.x, 1.0) - 0.5, fposmod(q.y, 1.0) - 0.35).length()) * 0.75
		"cracks":
			var edge := absf(_noise(p * 6.0) - 0.5)
			if edge < 0.035 and normal.y > -0.6:
				return Color(_glow, 0.5)
			amount = 1.0 - smoothstep(0.035, 0.12, edge)
	out = out.lerp(_mark, amount * 0.85)
	out = out.darkened((0.5 - rough) * 0.22) if rough < 0.5 else out.lightened((rough - 0.5) * 0.16)
	var open := clampf(_sample(p + normal * 0.09) / 0.09, 0.0, 1.0)
	var under := smoothstep(0.0, 0.14, p.y)
	out = out.lerp(out * Color(0.42, 0.33, 0.40), (1.0 - open) * 0.75 + (1.0 - under) * 0.25)
	out.a = 1.0
	return out


## Smooth noise from 0 to 1.
static func _noise(p: Vector3) -> float:
	var c := p.floor()
	var f := p - c
	f = f * f * (Vector3.ONE * 3.0 - f * 2.0)
	var x := int(c.x)
	var y := int(c.y)
	var z := int(c.z) * 131 + 7
	return lerpf(lerpf(lerpf(WGHash.unit(z, x, y), WGHash.unit(z, x + 1, y), f.x), lerpf(WGHash.unit(z, x, y + 1), WGHash.unit(z, x + 1, y + 1), f.x), f.y),
			lerpf(lerpf(WGHash.unit(z + 131, x, y), WGHash.unit(z + 131, x + 1, y), f.x), lerpf(WGHash.unit(z + 131, x, y + 1), WGHash.unit(z + 131, x + 1, y + 1), f.x), f.y), f.z)


func _way(p: Vector3, owner: int) -> Vector2:
	var o := _owners[owner]
	if shape.wave > 0.0 and o.kind != Move.WING:
		# The whole body winds, the head least.
		return Vector2(Move.WAVE, shape.wave * smoothstep(-shape.length * 0.75, shape.length * 0.9, p.z))
	match o.kind:
		Move.LEG:
			return Vector2(Move.LEG + o.phase, maxf(o.from - p.y, 0.0) * o.size)
		Move.WING:
			return Vector2(Move.WING, maxf(absf(p.x) - o.from, 0.0))
		Move.WAVE:
			var far := clampf((p.z - o.from) / maxf(o.size, 0.01), 0.0, 1.3)
			return Vector2(Move.WAVE, far * far * 0.09)
	return Vector2.ZERO


## Tells the points added since the last call how to move.
func _moved(owner: int, flat := false) -> void:
	for i in range(moves.size(), solid.points.size()):
		moves.append(Vector2.ZERO if flat else _way(solid.points[i], owner))


# --- Things set on the flesh ---------------------------------------------------------------

## A bent, tapering tube through some places.
func _tube(path: Array, radii: Array, color: Color, sides := 6, owner := 0) -> void:
	var rows: Array[PackedVector3Array] = []
	var outs: Array[PackedVector3Array] = []
	var side := Vector3.ZERO
	for i in path.size():
		var along: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		if side == Vector3.ZERO:
			side = along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.UP)
		side = (side - along * side.dot(along)).normalized()
		var other := along.cross(side)
		var row := PackedVector3Array()
		var out := PackedVector3Array()
		for s in sides + 1:
			var way := side * cos(TAU * s / sides) + other * sin(TAU * s / sides)
			out.append(way)
			row.append(path[i] + way * radii[i])
		rows.append(row)
		outs.append(out)
	for i in path.size() - 1:
		for s in sides:
			solid.triangle(rows[i][s], rows[i + 1][s], rows[i + 1][s + 1], outs[i][s], outs[i + 1][s], outs[i + 1][s + 1], color)
			solid.triangle(rows[i][s], rows[i + 1][s + 1], rows[i][s + 1], outs[i][s], outs[i + 1][s + 1], outs[i][s + 1], color)
	var last := path.size() - 1
	if radii[last] > 0.006:
		var way: Vector3 = (path[last] - path[last - 1]).normalized()
		for s in sides:
			solid.triangle(rows[last][s], path[last] + way * radii[last] * 0.5, rows[last][s + 1], way, way, way, color)
	_moved(owner)


## A horn that starts on the skin and bends from one direction into another.
func _spike(from: Vector3, way: Vector3, bend: Vector3, long: float, r: float, color: Color, owner := 0, bits := 4) -> Vector3:
	var path: Array = [from - way.normalized() * r * 0.6]
	var radii: Array = [r]
	var at := from
	for i in bits:
		var t := (i + 1.0) / bits
		at += way.lerp(bend, t).normalized() * long / bits
		path.append(at)
		radii.append(r * (1.0 - t * 0.98))
	_tube(path, radii, color, 6, owner)
	return at


func _ball(at: Vector3, r: Vector3, color: Color, owner := 0, sides := 9, rings := 6) -> void:
	solid.blob(at, r, color, 0.0, sides, rings)
	_moved(owner)


## A flat sheet from one corner over a row of others, for fins, ears and skin.
func _fan(corner: Vector3, rim: Array, color: Color, owner := 0, edge := Color(0, 0, 0, 0)) -> void:
	for i in rim.size() - 1:
		var n: Vector3 = (rim[i] - corner).cross(rim[i + 1] - corner).normalized()
		n = n if n.y >= 0.0 else -n
		var tone := edge if edge.a > 0.0 and i % 2 else color
		solid.triangle(corner, rim[i], rim[i + 1], n, n, n, tone)
	_moved(owner)


func _claws(at: Vector3, way: Vector3, r: float, owner: int) -> void:
	way = way.normalized()
	var across := Vector3(-way.z, 0, way.x).normalized()
	for i in 3:
		var turned := (way + across * (i - 1) * 0.55).normalized()
		_spike(at + across * (i - 1) * r * 0.55, turned + Vector3(0, 0.25, 0), turned - Vector3(0, 0.9, 0), r * 1.5, r * 0.34, _horn, owner, 3)


func _dress() -> void:
	for job in _later:
		job.call()
	for h in _heads:
		_face(h)
	_tail_end()
	WGShellMeshes.dress(self)
	_wing_pair()
	_fins()
	if shape.bristle > 0.0:
		_mane(shape.bristle)
	for p: Dictionary in _parts:
		_part(p, float(p.get("size", 1.0)))


func _face(h: Dictionary) -> void:
	var r: float = h.r
	var at: Vector3 = h.at
	var face: Vector3 = h.face
	var side: Vector3 = h.side
	var up: Vector3 = h.up
	var lid := _main.lerp(_mark, 0.35)
	var mood: float = shape.mood
	for i in int(shape.eyes):
		var s := 1.0 if i % 2 == 0 else -1.0
		var row := i / 2
		var way: Vector3 = side * s * (0.62 + row * 0.18) + face * (0.78 - row * 0.45) + up * (shape.eye_high + row * 0.38)
		var spot := _touch(at + way.normalized() * r * 2.6, at)
		var size: float = shape.eye * h.small * (1.0 if row == 0 else 0.72)
		var look := (way.normalized() * 0.6 + face * 0.6).normalized()
		if shape.stalk > 0.0:
			var foot := spot
			spot += (up * 0.9 + side * s * (0.30 + row * 0.35) + face * 0.45).normalized() * shape.stalk * h.small
			look = (face + side * s * 0.25).normalized()
			_tube([foot - look * 0.01, foot.lerp(spot, 0.5), spot], [size * 0.72, size * 0.55, size * 0.75], lid, 6)
		_ball(spot + look * size * 0.12, Vector3.ONE * size, Color(str(spec.paint.get("eye", PAINT.eye))), 0, 9, 6)
		_ball(spot + look * size * (0.62 if shape.stalk <= 0.0 else 0.70) - up * size * (0.10 if shape.stalk <= 0.0 else 0.26), Vector3.ONE * size * 0.55, DARK, 0, 7, 4)
		_ball(spot + look * size * 1.02 + up * size * 0.18 - side * 0.2 * size, Vector3.ONE * size * 0.17, Color("#fff8e4"), 0, 5, 3)
		# Heavy lids. A bad mood pulls them down towards the nose.
		var lean := up + side * s * mood * 0.55
		_ball(spot + lean.normalized() * size * (0.62 - absf(mood) * 0.12) + look * size * 0.10, Vector3(1.16, 0.80, 1.16) * size, lid, 0, 9, 5)
	var tip: Vector3 = h.tip
	var wide: float = shape.snout_thick * h.small
	if shape.beak > 0.0:
		var base := _touch(tip + face * 0.4, at)
		var long: float = shape.beak * h.small
		_tube([base - face * 0.05, base + face * long * 0.45 + up * 0.01, base + face * long - up * long * 0.32], [wide * 0.95, wide * 0.62, 0.004], _horn, 7)
		_tube([base - face * 0.05 - up * wide * 0.5, base + face * long * 0.55 - up * wide * 0.62], [wide * 0.6, 0.012], _horn.darkened(0.22), 6)
	elif shape.nose == "disc":
		var front := _touch(tip + face * 0.4, at)
		_tube([front - face * 0.03, front + face * 0.025], [wide * 0.92, wide * 0.98], _belly.lerp(Color("#c98a72"), 0.6), 10)
		for s: float in [1.0, -1.0]:
			_ball(front + face * 0.036 + side * s * wide * 0.36, Vector3.ONE * wide * 0.20, DARK, 0, 6, 4)
	elif shape.nose != "none":
		var front := _touch(tip + face * 0.35 + up * wide * 0.9, tip - face * wide * 0.5)
		_ball(front, Vector3(1.0, 0.72, 0.8) * wide * 0.46, DARK.lerp(_mark, 0.3), 0, 8, 5)
	if shape.beak <= 0.0 and shape.snout > 0.0:
		# A long, unimpressed mouth. Its corners hang.
		var path: Array = []
		var radii: Array = []
		for i in 9:
			var t := (i - 4) / 4.0
			var turn := t * 1.25
			var from: Vector3 = tip - up * wide * (0.34 + 0.38 * t * t * (1.0 + maxf(mood, 0.0))) + (face * cos(turn) + side * sin(turn)) * wide * 2.6 - face * absf(t) * shape.snout * 0.6
			var to: Vector3 = tip - up * wide * (0.34 + 0.38 * t * t) - face * (wide * 0.3 + absf(t) * shape.snout * 0.6)
			path.append(_touch(from, to))
			radii.append(0.011 * h.small * (1.0 - absf(t) * 0.35))
		_tube(path, radii, DARK, 5)
	var ear: float = shape.ear * h.small
	for s: float in [1.0, -1.0]:
		var way: Vector3 = side * s * 0.80 + up * 0.62 - face * 0.30
		var root := _touch(at + way.normalized() * r * 2.6, at) - way.normalized() * 0.015
		match shape.ears:
			"point":
				_ear(root, side * s * 0.75 + up * 0.75, face, ear, ear * 0.36)
			"long":
				_ear(root, side * s * 0.28 + up * 1.0 - face * 0.25, face, ear * 2.2, ear * 0.42)
			"flop":
				_ear(root, side * s * 1.0 - up * 0.45, face, ear * 1.25, ear * 0.5)
			"goblin":
				_ear(root - up * r * 0.2, side * s * 1.0 + up * 0.18 - face * 0.12, face, ear * 1.7, ear * 0.42)
			"round":
				_ball(root + way.normalized() * ear * 0.3, Vector3(0.75, 0.75, 0.35) * ear * 0.75, _main.lerp(_mark, 0.3), 0, 8, 5)
				_ball(root + way.normalized() * ear * 0.32 + face * ear * 0.16, Vector3(0.48, 0.48, 0.2) * ear * 0.75, _belly.darkened(0.25), 0, 7, 4)


## A hollow ear with a dark inside.
func _ear(root: Vector3, way: Vector3, face: Vector3, long: float, wide: float) -> void:
	way = way.normalized()
	var across := way.cross(face).normalized() * wide
	var out := face.normalized()
	var tip := root + way * long
	var middle := root + way * long * 0.45
	var tone := _main.lerp(_mark, 0.2)
	for a: Vector3 in [across, -across]:
		solid.triangle(root + a * 0.55, middle + a, middle - out * wide * 0.35, -out, a.normalized(), -out, tone)
		solid.triangle(root + a * 0.55, middle - out * wide * 0.35, root - out * wide * 0.3, -out, -out, -out, tone)
		solid.triangle(middle + a, tip, middle - out * wide * 0.35, a.normalized(), way, -out, tone)
		solid.triangle(root + a * 0.45, middle + a * 0.85, middle - out * wide * 0.15, out, out, out, _belly.lerp(DARK, 0.45))
		solid.triangle(middle + a * 0.85, tip - way * long * 0.08, middle - out * wide * 0.15, out, out, out, _belly.lerp(DARK, 0.45))
	_moved(0)


func _tail_end() -> void:
	var end := _tail[-1]
	var way := (_tail[-1] - _tail[-2]).normalized()
	var s: float = maxf(shape.tail, 0.25)
	match shape.tail_tip:
		"tuft":
			for i in 7:
				var turn := TAU * i / 7.0
				var out := Vector3(cos(turn), sin(turn), 0) * (0.25 if i else 0.0)
				_spike(end, way + out, way + out * 0.3 - Vector3(0, 0.35, 0), 0.17 * s + 0.05, 0.030, _mark, _tail_owner, 3)
		"bushy":
			for k in 4:
				var t := 1.0 - k * 0.2
				var at := _tail[int(t * 5.0)]
				for i in 8:
					var turn := TAU * i / 8.0 + k
					var out := Vector3(cos(turn), sin(turn), 0) * 0.75
					_spike(at, way + out, way * 1.2 + out * 0.2, 0.22, 0.045, _main.lerp(_mark, 0.2 + 0.25 * (i % 2)), _tail_owner, 3)
		"fan":
			for i in 7:
				var turn := (i - 3) * 0.32
				var out := (Vector3(sin(turn), cos(turn) * 0.75, 0.55)).normalized()
				_feather(end - way * 0.03, out, 0.34 * s + 0.12, 0.055, _main if i % 2 else _mark, _tail_owner)
		"fluke":
			for side: float in [1.0, -1.0]:
				_fan(end - way * 0.05, [end + way * 0.05, end + way * 0.16 + Vector3(side * 0.12, 0, 0), end + way * 0.24 + Vector3(side * 0.30, 0.01, 0), end + way * 0.05 + Vector3(side * 0.19, 0, 0), end - way * 0.05], _mark.lerp(_main, 0.45), _tail_owner, _mark)
		"fin":
			_fan(end - way * 0.08, [end + way * 0.18 + Vector3(0, 0.22, 0), end + way * 0.10 + Vector3(0, 0.06, 0), end + way * 0.09, end + way * 0.10 - Vector3(0, 0.05, 0), end + way * 0.16 - Vector3(0, 0.17, 0)], _mark.lerp(_main, 0.4), _tail_owner, _mark)
		"club":
			_ball(end + way * 0.04, Vector3(0.11, 0.10, 0.12), _horn.lerp(_mark, 0.4), _tail_owner)
			for i in 7:
				var out := Vector3(cos(i * 0.9), sin(i * 0.9), 0.4 * cos(i * 2.1)).normalized()
				_spike(end + way * 0.04 + out * 0.08, out, out, 0.085, 0.032, _horn, _tail_owner, 2)
		"stinger":
			_ball(end, Vector3(0.075, 0.07, 0.09), _mark, _tail_owner)
			_spike(end + way * 0.04, way, Vector3(0, -1.0, -0.9), 0.20, 0.036, DARK.lerp(_horn, 0.25), _tail_owner, 5)
		"snake":
			_ball(end + way * 0.03, Vector3(0.065, 0.055, 0.09), _main, _tail_owner)
			for side: float in [1.0, -1.0]:
				_ball(end + way * 0.05 + Vector3(side * 0.045, 0.03, 0), Vector3.ONE * 0.020, Color("#ffd84a"), _tail_owner, 6, 4)
			_spike(end + way * 0.11, way, way + Vector3(0, -0.6, 0), 0.10, 0.009, Color("#cf4433"), _tail_owner, 3)


func _feather(from: Vector3, way: Vector3, long: float, wide: float, color: Color, owner: int, flat := Vector3.ZERO) -> void:
	way = way.normalized()
	var across := way.cross(flat if flat != Vector3.ZERO else Vector3(0, 0, 1))
	across = (across if across.length() > 0.1 else Vector3.RIGHT).normalized() * wide
	var n := across.cross(way).normalized()
	n = n if n.y > 0.0 else -n
	var middle := from + way * long * 0.7
	solid.quad(from - across * 0.4, middle - across, middle + across, from + across * 0.4, color, n)
	solid.triangle(middle - across, from + way * long, middle + across, n, n, n, color.darkened(0.18))
	_moved(owner)


func _wing_pair() -> void:
	if shape.wings == "none":
		return
	var span: float = shape.span
	var t := 0.16 if shape.pairs > 0 else 0.25
	var r := _thick(t)
	var bone := _along(t) + Vector3(0, r * 0.55, 0)
	var owner := _own(Move.WING, 0.0, r * shape.wide * 0.7)
	for side: float in [1.0, -1.0]:
		var root := _touch(bone + Vector3(side * 0.9, 0.35, 0), bone)
		var elbow := root + Vector3(side * span * 0.36, span * 0.20, -span * 0.10)
		var wrist := root + Vector3(side * span * 0.64, span * 0.24, -span * 0.17)
		match shape.wings:
			"feather":
				_tube([root - Vector3(side * 0.05, 0, 0), elbow, wrist], [0.07, 0.05, 0.03], _main, 6, owner)
				# Three layers, the long ones at the back.
				for layer in 3:
					var count := 11 - layer
					for i in count:
						var u := i / (count - 1.0)
						var from: Vector3 = root.lerp(elbow, u * 2.0) if u < 0.5 else elbow.lerp(wrist, u * 2.0 - 1.0)
						var way := Vector3(side * lerpf(0.10, 1.35, u * u), -0.10, lerpf(1.0, 0.45, u * u))
						var tone := _main if layer == 1 else (_mark if layer == 0 else _main.lerp(_belly, 0.35))
						_feather(from + Vector3(0, layer * 0.012, 0), way, span * lerpf(0.42, 0.62, u) * (1.0 - layer * 0.28), span * 0.062, tone.darkened(0.10 * (i % 2)), owner, Vector3.UP)
			"skin":
				var tips: Array[Vector3] = []
				for i in 4:
					var a := lerpf(0.05, 1.75, i / 3.0)
					tips.append(wrist + Vector3(side * cos(a) * span * 0.55, -0.05 * i, sin(a) * span * 0.62))
				_tube([root - Vector3(side * 0.05, 0, 0), elbow, wrist], [0.055, 0.036, 0.028], _main, 6, owner)
				var heel := root + Vector3(-side * 0.02, -0.04, span * 0.42)
				for i in 4:
					_tube([wrist, wrist.lerp(tips[i], 0.5) + Vector3(0, 0.03, 0), tips[i]], [0.022, 0.015, 0.005], _main.lerp(_mark, 0.3), 5, owner)
					var next: Vector3 = tips[i + 1] if i < 3 else heel
					var hang := tips[i].lerp(next, 0.5).lerp(wrist, 0.22)
					_fan(wrist, [tips[i], hang, next], _mark.lerp(_main, 0.35 + 0.12 * (i % 2)), owner)
				_fan(elbow, [wrist, tips[3].lerp(heel, 0.0), heel, root], _mark.lerp(_main, 0.4), owner)
				_spike(wrist, Vector3(0, 0.6, -1), Vector3(0, -0.4, -1), 0.09, 0.018, _horn, owner, 3)
			"insect":
				for k in 2:
					var out := Vector3(side, 0.32 - k * 0.12, 0.12 + k * 0.62).normalized()
					var back := Vector3(0, 0, 1)
					var long := span * (0.95 - k * 0.28)
					var rim: Array = []
					for i in 8:
						var u := i / 7.0
						rim.append(root + out * long * sin(u * PI * 0.62 + 0.35) * (1.0 - 0.10 * u) + back * long * (u - 0.18) * 0.42)
					_fan(root, rim, _belly.lerp(Color("#cfe6dc"), 0.7), owner, _belly.lerp(Color("#a9cfc4"), 0.7))
					for i in [1, 4, 6]:
						_tube([root, rim[i]], [0.012, 0.004], _mark, 4, owner)


func _fins() -> void:
	var f: float = shape.fin
	if f > 0.0:
		var bone := _along(0.22)
		var owner := _own(Move.WING, 0.0, _thick(0.22) * shape.wide * 0.8)
		for side: float in [1.0, -1.0]:
			var root := _touch(bone + Vector3(side * 0.9, -0.2, 0), bone)
			_fan(root - Vector3(0, 0, 0.05), [root + Vector3(side * f * 0.55, -f * 0.18, 0.02), root + Vector3(side * f, -f * 0.34, f * 0.35), root + Vector3(side * f * 0.75, -f * 0.28, f * 0.42), root + Vector3(side * f * 0.42, -f * 0.18, f * 0.48), root + Vector3(0, 0, 0.12)], _main.lerp(_mark, 0.35), owner, _mark)
	if shape.dorsal > 0.0:
		var top := _touch(_along(0.4) + Vector3(0, 1.0, 0), _along(0.4))
		var d: float = shape.dorsal
		for side: float in [0.012, -0.012]:
			_fan(top + Vector3(side, -0.03, -d * 0.7), [top + Vector3(0, d * 0.75, 0.0), top + Vector3(0, d, d * 0.35), top + Vector3(0, d * 0.45, d * 0.40), top + Vector3(side, -0.03, d * 0.75)], _main.lerp(_mark, 0.4), 0, _mark)
	if shape.pincers > 0.0 and shape.claws <= 0.0:
		var c: float = shape.pincers
		var bone := _along(0.02)
		for side: float in [1.0, -1.0]:
			var owner := _own(Move.LEG, 0.25 if side > 0.0 else 0.75, bone.y, 0.3)
			var elbow := bone + Vector3(side * (shape.chest + c * 0.65), -c * 0.05, -c * 0.45)
			var hand := elbow + Vector3(-side * c * 0.22, c * 0.12, -c * 0.62)
			_tube([bone + Vector3(side * shape.chest * 0.6, 0, -0.03), elbow, hand], [c * 0.16, c * 0.15, c * 0.18], _main, 7, owner)
			_ball(hand + Vector3(0, 0, -c * 0.10), Vector3(0.23, 0.25, 0.30) * c, _main, owner)
			_spike(hand + Vector3(side * c * 0.09, c * 0.04, -c * 0.30), Vector3(side * 0.5, 0.1, -1), Vector3(-side * 0.8, 0, -1), c * 0.55, c * 0.13, _horn.lerp(_main, 0.25), owner, 5)
			_spike(hand + Vector3(-side * c * 0.12, 0, -c * 0.28), Vector3(-side * 0.35, 0, -1), Vector3(side * 0.55, 0, -1), c * 0.42, c * 0.10, _horn, owner, 5)


## Stiff hair along the neck and back.
func _mane(s: float) -> void:
	for i in 26:
		var t := i / 25.0
		var bone: Vector3 = _along(t * 0.8 - 0.05) if t > 0.3 else _heads[0].at.lerp(_spine[0], t / 0.3)
		var top := _touch(bone + Vector3(sin(i * 2.3) * 0.03, 0.8, 0), bone)
		_spike(top, Vector3(sin(i * 2.3) * 0.35, 1.0, 0.25), Vector3(sin(i * 2.3) * 0.3, 0.45, 0.9), (0.10 + 0.05 * sin(t * PI)) * s, 0.020, _mark.darkened(0.15 * (i % 2)), 0, 2)


func _part(p: Dictionary, s: float) -> void:
	var tone := _tint(p, _horn)
	match p.part:
		"antlers":
			for h in _heads:
				for side: float in [1.0, -1.0]:
					var root := _crown(h, side, 0.42, 0.85)
					var way: Vector3 = h.side * side * 0.62 + h.up * 0.9 - h.face * 0.2
					var path: Array = [root]
					var at := root
					for i in 5:
						at += (way + h.side * side * (0.35 - i * 0.22) - h.face * 0.10 * i).normalized() * 0.115 * s
						path.append(at)
					_tube(path, [0.036 * s, 0.032 * s, 0.028 * s, 0.022 * s, 0.015 * s, 0.003], tone, 6)
					for i in range(1, 5):
						_spike(path[i], h.face * 0.8 + h.up * 0.5 + h.side * side * 0.25, h.up, (0.17 - i * 0.02) * s, 0.018 * s, tone, 0, 3)
		"swept_horns":
			# Long horns that sweep back over the neck, with a crest of smaller ones along the jaw.
			for h in _heads:
				for side: float in [1.0, -1.0]:
					var root := _crown(h, side, 0.55, 0.75)
					_spike(root, h.up * 0.7 - h.face * 0.8 + h.side * side * 0.45, h.up * 0.55 - h.face * 1.1 - h.side * side * 0.1, 0.46 * s * h.small, 0.055 * s * h.small, _tint(p, _horn), 0, 7)
					var hole := _touch(h.tip + h.face * 0.25 + h.up * 0.18 + h.side * side * 0.12, h.tip - h.face * shape.snout * 0.2)
					_ball(hole, Vector3(0.022, 0.016, 0.022) * s, DARK, 0, 7, 5)
					for i in 3:
						var low := _crown(h, side, 1.0, 0.25 - i * 0.38)
						_spike(low, h.side * side * 0.9 - h.face * 0.9, h.side * side * 0.35 - h.face * 1.1, (0.20 - 0.035 * i) * s * h.small, 0.028 * s * h.small, _tint(p, _horn).darkened(0.08 * i), 0, 4)
		"ram_horns":
			for h in _heads:
				for side: float in [1.0, -1.0]:
					var root := _crown(h, side, 0.62, 0.62)
					var path: Array = []
					var radii: Array = []
					for i in 13:
						var a := i * 0.42
						var reach := (0.135 - i * 0.0055) * s
						path.append(root + h.side * side * (0.02 + i * 0.012) * s + (h.up * (cos(a) - 0.3) - h.face * (sin(a) + 0.05)) * reach)
						radii.append((0.052 - i * 0.0037) * s)
					_tube(path, radii, tone, 7)
		"horn":
			for h in _heads:
				var from: Vector3 = _touch(h.tip + h.up * 0.6 - h.face * shape.snout * 0.3, h.tip - h.face * shape.snout * 0.35)
				_spike(from, h.face * 0.55 + h.up, h.up - h.face * 0.35, 0.30 * s, 0.060 * s, tone, 0, 5)
		"tusks":
			for h in _heads:
				for side: float in [1.0, -1.0]:
					var mouth: Vector3 = h.tip - h.face * shape.snout * 0.3 - h.up * shape.snout_thick * 0.5
					var root := _touch(mouth + h.side * side * 0.5, mouth)
					_spike(root, h.side * side * 0.8 + h.face * 0.7 - h.up * 0.1, h.up * 1.2 + h.face * 0.3, 0.21 * s, 0.032 * s, tone, 0, 5)
		"whiskers":
			for h in _heads:
				for side: float in [1.0, -1.0]:
					for i in 2:
						var root := _touch(h.tip + h.side * side * 0.4, h.tip)
						_spike(root, h.side * side + h.face * (0.5 - i * 0.6), h.side * side * 0.5 - h.up * 1.0, 0.26 * s, 0.012, _mark, 0, 5)
		"lantern":
			for h in _heads:
				var root := _crown(h, 0.0, 0.0, 1.0)
				var path: Array = [root - h.up * 0.02]
				for i in 6:
					var a := i * 0.36
					path.append(root + (h.up * sin(a) * 0.30 + h.face * (1.0 - cos(a)) * 0.34) * s)
				_tube(path, [0.02, 0.018, 0.016, 0.014, 0.012, 0.010, 0.010], _main, 5)
				_ball(path[-1] - h.up * 0.05 * s, Vector3.ONE * 0.062 * s, Color(_tint(p, _glow), 0.5), 0, 10, 7)
				_ball(path[-1] - h.up * 0.005 * s, Vector3(0.038, 0.018, 0.038) * s, _mark, 0, 8, 4)
		"pot_helm":
			for h in _heads:
				_helm(h, s, _tint(p, Color("#5f6748")))
		"mushroom_cap":
			for h in _heads:
				_cap(_crown(h, 0.0, 0.0, 1.0) - h.up * 0.03, h.up + h.face * 0.12, h.r * 1.75 * s, _tint(p, Color("#8e4f86")), 0)
		"spikes":
			var n := 9
			for i in n:
				var t := i / (n - 1.0)
				var top := _touch(_along(t) + Vector3(0, 1.0, 0), _along(t))
				_spike(top, Vector3(0, 1, 0.15), Vector3(0, 0.8, 0.7), (0.12 + 0.13 * sin(t * PI)) * s, 0.042 * s, tone)
			for i in 3:
				var at := _tail[mini(i + 1, _tail.size() - 1)]
				_spike(at, Vector3(0, 1, 0.3), Vector3(0, 0.6, 0.8), (0.11 - i * 0.02) * s, 0.028 * s, tone, _tail_owner)
		"plates":
			for i in 7:
				var t := i / 6.0
				var top := _touch(_along(t) + Vector3(0, 1.0, 0), _along(t))
				var tall := (0.14 + 0.16 * sin(t * PI)) * s
				var off := Vector3(0.035 if i % 2 else -0.035, 0, 0)
				for side: float in [0.010, -0.010]:
					_fan(top + off + Vector3(side, -0.03, -tall * 0.45), [top + off + Vector3(side, tall * 0.55, -tall * 0.5), top + off + Vector3(0, tall, 0.03), top + off + Vector3(side, tall * 0.55, tall * 0.5), top + off + Vector3(side, -0.03, tall * 0.45)], tone, 0, tone.darkened(0.18))
		"sail":
			var rim: Array = []
			var feet: Array = []
			for i in 11:
				var t := i / 10.0
				var foot := _touch(_along(t) + Vector3(0, 1.0, 0), _along(t))
				feet.append(foot - Vector3(0, 0.02, 0))
				rim.append(foot + Vector3(0, (0.08 + 0.36 * sin(t * PI * 0.92 + 0.15)) * s, 0.05))
				_tube([feet[i], rim[i] + Vector3(0, 0.02, 0.01)], [0.014, 0.005], tone, 4)
			for i in 10:
				var skin := _tint(p, _mark).lerp(_belly, 0.25 + 0.2 * (i % 2))
				solid.quad(feet[i], rim[i], rim[i + 1], feet[i + 1], skin, Vector3(-0.8, 0.6, 0).normalized())
			_moved(0)
		"shell":
			# Raised plates on the dome.
			for i in 13:
				var a := i * 2.4
				var out := Vector3(cos(a) * sqrt(i / 13.0) * 0.95, 1.0, sin(a) * sqrt(i / 13.0) * 0.95).normalized()
				var from := _along(0.5) + Vector3(0, 0.05, 0)
				var spot := _touch(from + out * 1.4, from)
				_ball(spot - out * 0.02, Vector3(0.10, 0.055, 0.10) * s, _tint(p, _mark).lerp(_horn, 0.22 + 0.12 * (i % 3)), 0, 6, 4)
		"mushrooms":
			var spots := _back_spots(int(p.get("count", 7)), 0.6, 1.0)
			for i in spots.size():
				var spot: Dictionary = spots[i]
				var foot := _touch(spot.at + spot.out * 0.5, spot.at - spot.out * 0.2)
				var tall: float = (0.13 + 0.05 * (i % 3)) * s
				var way: Vector3 = (spot.out + Vector3(0, 0.5, 0)).normalized()
				_tube([foot - way * 0.03, foot + way * tall], [0.026 * s, 0.018 * s], Color("#d9c9a4"), 6)
				_cap(foot + way * tall, way, (0.085 + 0.02 * (i % 2)) * s, _tint(p, Color("#a45f98")).lightened(0.08 * (i % 3)), 0)
		"growths":
			# Glass balls of bogarite, gripped by a lip of skin.
			var ball := _tint(p, Color("#a45fe0"))
			for spot in _back_spots(int(p.get("count", 5)), 0.55, s):
				var at: Vector3 = _touch(spot.at + spot.out * 0.4, spot.at - spot.out * 0.2) + spot.out * spot.r * 0.18
				_ball(at, Vector3.ONE * spot.r * 1.05, Color(ball, 0.5), 0, 12, 8)
				_ball(at + (spot.out + Vector3(-0.5, 0.4, -0.5)).normalized() * spot.r * 0.92, Vector3.ONE * spot.r * 0.22, Color(1.0, 0.95, 1.0, 0.5), 0, 5, 3)
		"shag":
			_shag(s, _tint(p, _main.lerp(_mark, 0.3)), false)
		"plumage":
			_shag(s, _tint(p, _main), true)
		"crystals":
			# Splinters of ice. Bogarite never looks like this.
			for i in 9:
				var spots := _back_spots(9, 0.5, 1.0)
				var spot := spots[i]
				var foot := _touch(spot.at + spot.out * 0.5, spot.at - spot.out * 0.2)
				_spike(foot, spot.out + Vector3(0, 0.2, 0.2), spot.out + Vector3(0, 0.2, 0.2), (0.13 + 0.06 * (i % 3)) * s, 0.034 * s, _tint(p, Color("#cfe9ec")).darkened(0.08 * (i % 2)), 0, 2)
		"flames":
			for i in 15:
				var t := i / 14.0
				var bone := _along(t) if i < 11 else _tail[mini(i - 9, _tail.size() - 1)]
				var top := _touch(bone + Vector3(0, 0.9, 0), bone)
				var tall := (0.15 + 0.10 * sin(i * 2.1)) * s
				_spike(top, Vector3(sin(i * 1.7) * 0.3, 1, 0.2), Vector3(-sin(i * 1.7) * 0.3, 1, 0.9), tall, 0.05 * s, Color(_tint(p, Color("#e8622a")), 0.5), 0 if i < 11 else _tail_owner, 4)
				_spike(top, Vector3(0, 1, 0.1), Vector3(0, 1, 0.7), tall * 0.55, 0.034 * s, Color(1.0, 0.80, 0.30, 0.5), 0 if i < 11 else _tail_owner, 3)
		"rods":
			# Copper rods with sparks on their tips.
			for i in 6:
				var t := 0.1 + i / 7.0
				var top := _touch(_along(t) + Vector3(0.12 if i % 2 else -0.12, 1.0, 0), _along(t))
				var way := Vector3(0.35 if i % 2 else -0.35, 1, 0.1)
				var end := _spike(top, way, way, 0.24 * s, 0.020, Color("#b8693a"), 0, 2)
				_ball(end, Vector3.ONE * 0.036 * s, Color(_tint(p, Color("#ffe98a")), 0.5), 0, 8, 5)
		"warts":
			for i in 26:
				var a := i * 2.4
				var out := Vector3(cos(a), 0.35 + 0.6 * sin(i * 1.3), sin(a) * 0.4).normalized()
				var bone := _along(fposmod(i * 0.381, 1.0))
				var spot := _touch(bone + out * 1.0, bone)
				_ball(spot, Vector3.ONE * (0.016 + 0.012 * (i % 3)) * s, _tint(p, _main).lightened(0.12), 0, 6, 4)
		"armour":
			# Bolted plates over the back.
			for i in 5:
				var t := 0.04 + i * 0.23
				var row: Array = []
				for k in 7:
					var a := (k - 3) * 0.42
					var bone := _along(t)
					row.append([_touch(bone + Vector3(sin(a), cos(a), -0.10) * 1.0, bone + Vector3(0, 0, -0.10 + 0.0)) , _touch(bone + Vector3(sin(a), cos(a), 0.09) * 1.0, bone + Vector3(0, 0, 0.09)), Vector3(sin(a), cos(a), 0)])
				for k in 6:
					var lift: Vector3 = 0.018 * row[k][2]
					var lift2: Vector3 = 0.018 * row[k + 1][2]
					solid.quad(row[k][0] + lift, row[k + 1][0] + lift2, row[k + 1][1] + lift2 * 2.0, row[k][1] + lift * 2.0, _tint(p, Color("#77736a")).darkened(0.10 * (i % 2)), (row[k][2] + row[k + 1][2]).normalized())
				_moved(0)
				for k: int in [0, 3, 6]:
					_ball(row[k][1] + row[k][2] * 0.045 - Vector3(0, 0, 0.03), Vector3.ONE * 0.016, Color("#c9a24a"), 0, 5, 3)


## A place on top of a head: sideways and upwards from its middle.
func _crown(h: Dictionary, side: float, out: float, up: float) -> Vector3:
	var way: Vector3 = (h.side * side * out + h.up * up - h.face * 0.05).normalized()
	return _touch(h.at + way * h.r * 2.8, h.at)


func _cap(at: Vector3, up: Vector3, r: float, color: Color, owner: int) -> void:
	up = up.normalized()
	var side := up.cross(Vector3(0, 0, 1)).normalized()
	var other := up.cross(side)
	var rings := [[1.0, 0.0], [0.93, 0.24], [0.68, 0.48], [0.34, 0.62], [0.0, 0.66]]
	for k in rings.size() - 1:
		for i in 11:
			var spot := func(ring: int, n: int) -> Vector3:
				return at + (side * cos(TAU * n / 11.0) + other * sin(TAU * n / 11.0)) * rings[ring][0] * r + up * rings[ring][1] * r
			var n := func(ring: int, m: int) -> Vector3:
				return ((side * cos(TAU * m / 11.0) + other * sin(TAU * m / 11.0)) * rings[ring][0] + up * (0.35 + rings[ring][1])).normalized()
			solid.triangle(spot.call(k, i), spot.call(k + 1, i), spot.call(k + 1, i + 1), n.call(k, i), n.call(k + 1, i), n.call(k + 1, i + 1), color)
			solid.triangle(spot.call(k, i), spot.call(k + 1, i + 1), spot.call(k, i + 1), n.call(k, i), n.call(k + 1, i + 1), n.call(k, i + 1), color)
			if k == 0:
				solid.triangle(spot.call(0, i), at + up * r * 0.12, spot.call(0, i + 1), -up, -up, -up, Color("#cdb594"))
	_moved(owner)
	for i in 6:
		var a := i * 2.4
		var out: Vector3 = side * cos(a) + other * sin(a)
		_ball(at + out * r * (0.35 + 0.09 * i) + up * r * (0.62 - 0.072 * i), Vector3.ONE * r * (0.10 + 0.03 * (i % 2)), color.lightened(0.45), owner, 6, 4)


## A soldier's steel pot, pulled low.
func _helm(h: Dictionary, s: float, color: Color) -> void:
	var r: float = h.r * 1.22 * s
	var up: Vector3 = (h.up - h.face * 0.10).normalized()
	var at: Vector3 = h.at + h.up * h.r * 0.30
	var front: Vector3 = h.face
	var rings := [[1.24, -0.02], [1.02, 0.06], [0.99, 0.30], [0.84, 0.62], [0.50, 0.86], [0.0, 0.95]]
	for k in rings.size() - 1:
		for i in 14:
			var spot := func(ring: int, n: int) -> Vector3:
				return at + (h.side * cos(TAU * n / 14.0) + front * sin(TAU * n / 14.0) * 1.08) * rings[ring][0] * r + up * rings[ring][1] * r
			var n := func(ring: int, m: int) -> Vector3:
				return ((h.side * cos(TAU * m / 14.0) + front * sin(TAU * m / 14.0)) * rings[ring][0] + up * (0.1 + rings[ring][1])).normalized()
			var tone := color if k != 1 else color.darkened(0.25)
			solid.triangle(spot.call(k, i), spot.call(k + 1, i), spot.call(k + 1, i + 1), n.call(k, i), n.call(k + 1, i), n.call(k + 1, i + 1), tone)
			solid.triangle(spot.call(k, i), spot.call(k + 1, i + 1), spot.call(k, i + 1), n.call(k, i), n.call(k + 1, i + 1), n.call(k, i + 1), tone)
	_moved(0)


## Locks of long hair, or rows of feathers, all over the trunk.
func _shag(s: float, color: Color, feathers: bool) -> void:
	for row in 9:
		var t := 1.0 - row / 8.0
		var bone := _along(t)
		for i in 11:
			var a := (i - 5) * 0.40 + (0.2 if row % 2 else 0.0)
			var out := Vector3(sin(a), cos(a), 0)
			var spot := _touch(bone + out * 1.0, bone)
			var tone := color.darkened(0.22 * WGHash.unit(77, row, i)).lightened(0.10 * WGHash.unit(78, row, i))
			if feathers:
				_feather(spot + out * 0.006, Vector3(out.x * 0.25, -0.25 * absf(out.x) + 0.08, 1.0), 0.20 * s, 0.045 * s, tone, 0, out)
			else:
				var way := out * 0.7 + Vector3(0, -0.5 * absf(sin(a)), 0.6)
				_spike(spot - out * 0.01, way, Vector3(out.x * 0.25, -1.0, 0.45), (0.13 + 0.11 * absf(sin(a))) * s, 0.034 * s, tone, 0, 3)
