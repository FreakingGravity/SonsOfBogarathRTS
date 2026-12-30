@tool
class_name WGPeople
extends RefCounted
## What the people of a nation look like: the creature it made, or plain goblins if it made none. Holds the
## models of a villager and of everything it wears and carries, which are cut to fit its body.
##
## Clothes and gear are built for a goblin, piece by piece. fit() then moves each piece to where this body has
## the same thing: its heads, its hands (or its shoulder, if it has none), its back, its flank. All creatures come
## out about as bulky as a goblin, however long they are, so towns and battles work the same for everybody.

const COARSE := 20
const FINE := 40
const GOODS: PackedStringArray = ["food", "wood", "stone", "flint", "hides", "bone", "bogarite"]
const GEAR: PackedStringArray = ["clubs", "slings", "shields", "sneaks", "ragers", "drums", "chief", "spy", "mob", "sledges"]
## No creature is longer, wider or taller than this, in the measure of a villager.
const LONGEST := 1.65
## How long wings are against those of the creature on its own.
const WINGS := 0.62

## The creature as WGCreatures.make() returns it, or {} for goblins.
var spec := {}
## Its size in the measure of a villager.
var scale := 1.0
## How high it stands, and how far it reaches to each side.
var tall := 0.8
## Whether it has no legs, and swims where there is water.
var swims := false
## True once all models are there.
var ready := false
var near: ArrayMesh
var far: ArrayMesh
## All other models, by name: "band", "sledge", "load_food" on the back, "haul_food" on the sledge, "gear_clubs".
var meshes := {}
## Where WGTowns3D draws each of them, by the same names.
var rows := {}

var _body: WGCreatureMesh
var _goblin: Dictionary
var _heads: Array[Dictionary] = []
var _hand := Vector3.ZERO
var _armed := true
## Where a load rests, and the way out of the back there.
var _back := Vector3.ZERO
var _made := {}
## Points of the trunk, the neck and the heads.
var _solid: Array = []


func _init(creature := {}) -> void:
	spec = creature
	if spec.is_empty():
		return
	# Shorter wings, or a crowd would be nothing but wings.
	spec = creature.duplicate()
	spec.shape = creature.shape.merged({"span": creature.shape.get("span", 0.9) * WINGS}, true)
	_goblin = WGTownMeshes._head()
	_body = WGCreatureMesh.bones(spec)
	var low := Vector3.INF
	var high := -Vector3.INF
	for l in _body._limbs:
		for end: Array in [[l.a, l.ra], [l.b, l.rb]]:
			var r := Vector3(end[1] * l.wide, end[1], end[1])
			low = low.min(end[0] - r)
			high = high.max(end[0] + r)
	var box := high - low
	# As much room as a goblin takes. Creatures that are large for their kind stay a little larger.
	scale = 0.62 / pow(box.x * box.y * box.z, 1.0 / 3.0)
	scale *= clampf(pow(float(spec.get("size", 2.3)) / 2.3, 0.4), 0.86, 1.22)
	scale = minf(scale, LONGEST / maxf(maxf(box.x, box.y), box.z))
	tall = clampf(high.y * scale, 0.35, 1.5)
	for h in _body._heads:
		_heads.append(h.merged({"at": h.at * scale, "r": h.r * scale}, true))
	var shape := _body.shape
	swims = shape.pairs == 0 or shape.leg <= 0.0
	_armed = shape.arms > 0.0
	var shoulder: Vector3 = _body._along(0.08)
	if _armed:
		var side: float = WGCreatureMesh.reach_of(shape) - 0.04
		_hand = (shoulder + Vector3(side, -shape.arms * 0.72, 0.03 - shape.arms * 0.55)) * scale
	else:
		# Whoever has no hands wears things at the shoulder.
		_hand = (shoulder + Vector3(_body._thick(0.08) * maxf(shape.wide, 1.0), 0, 0)) * scale + Vector3(0.05, -0.06, 0)
	_find_back([])


## The middle of the load. It lies on the back, or hangs behind whoever walks upright.
func _find_back(points: Array) -> void:
	var t := 0.42
	var bone: Vector3 = _body._along(t) * scale
	var along: Vector3 = _body._along(1.0) - _body._along(0.0)
	along.x = 0.0
	along = along.normalized()
	var out := Vector3(0, along.z, -along.y)
	var thick := _body._thick(t) * scale
	var top := thick
	for p: Vector3 in points:
		var off := p - bone
		var up := off.dot(out)
		# On top of shells and humps, but around fins and between spikes.
		if up > top and absf(off.x) > 0.045 and (off - out * up).length() < 0.11:
			top = minf(up, thick + 0.09)
	_back = bone + out * (top + 0.05) + Vector3(0, 0.09, 0) * out.y


## Moves what was added to m since from to where this body has it.
func fit(m: WGPropMeshes, from: int, where: String, head := 0) -> void:
	if spec.is_empty():
		return
	var turn := Basis()
	var size := Vector3.ONE
	# These two places are the same.
	var old := Vector3.ZERO
	var now := Vector3.ZERO
	var girth := _body._thick(0.3) * scale
	var trunk: Vector3 = _body._along(0.35) * scale
	var flank: float = girth * maxf(_body.shape.wide, 1.0)
	match where:
		"head":
			var h := _heads[head]
			old = _goblin.at
			now = h.at
			turn = Basis(h.side, h.up, -h.face) * Basis(_goblin.side, _goblin.up, -_goblin.face).inverse()
			size = Vector3.ONE * h.r / _goblin.r
		"hand", "left_hand":
			var side := 1.0 if where == "hand" else -1.0
			old = WGBattleMeshes.HAND * Vector3(side, 1, 1)
			now = _hand * Vector3(side, 1, 1)
		"back":
			old = Vector3(0, 0.47, 0.25)
			now = _back
		"flank":
			# A bag at the left side.
			old = Vector3(-0.17, 0.28, 0.02)
			now = Vector3(-flank - 0.02, maxf(trunk.y - 0.04, 0.16), trunk.z)
		"front":
			old = Vector3(0, 0.33, -0.20)
			if _armed:
				now = Vector3(0, _hand.y + 0.03, minf(_hand.z, trunk.z - girth) + 0.02)
			else:
				# In front there is a face. A shield hangs at the side instead.
				turn = Basis(Vector3.UP, PI * 0.5)
				now = Vector3(-flank + 0.08, maxf(trunk.y, 0.30), trunk.z)
		"drum":
			old = Vector3(0, 0.16, -0.41)
			now = Vector3(0, maxf(_hand.y - 0.20, 0.02), minf(_hand.z, trunk.z - girth) - 0.16) if _armed else _back - Vector3(0, 0.14, 0)
		"trunk":
			# Whatever is worn all around the body.
			old = Vector3(0, 0.45, 0.02)
			now = trunk + Vector3(0, girth * 0.5, 0)
			size = Vector3(flank / 0.18, maxf(girth / 0.165, 0.7), maxf(girth, _body.shape.length * scale * 0.4) / 0.18)
		"cloak":
			old = Vector3(0, 0.05, 0.05)
			now = Vector3(0, 0.05, trunk.z)
			size = Vector3(flank / 0.17, (trunk.y + girth) / 0.52, maxf(girth, _body.shape.length * scale * 0.36) / 0.17)
		"behind":
			var end: Vector3 = _body._along(1.0)
			old = Vector3(0, 0, 0.15)
			now = Vector3(0, 0, (end.z + _body._thick(1.0) + _body.shape.tail * 0.55) * scale)
	var straight := turn.inverse().transposed()
	for i in range(from, m.points.size()):
		m.points[i] = now + turn * ((m.points[i] - old) * size)
		m.normals[i] = (straight * (m.normals[i] / size)).normalized()


## Still parts as arrays for creature.gdshader. They wind along with a body that winds.
func arrays(m: WGPropMeshes) -> Array:
	var out := WGTownMeshes._join([], m)
	if not spec.is_empty() and _body.shape.wave > 0.0:
		out[Mesh.ARRAY_TEX_UV] = _winding(m.points)
	return out


func _winding(points: PackedVector3Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(_body._way(p / scale, 0) * Vector2(1, scale))
	return out


# --- Models --------------------------------------------------------------------------------

## Makes all models. Slow, so do it in a thread and call finish() after it.
func sculpt() -> void:
	for how in [["near", FINE], ["far", COARSE]]:
		_made[how[0]] = WGTownMeshes.goblin(how[1]) if spec.is_empty() else _sculpted(how[1])
	if not spec.is_empty():
		var solid: Array = []
		var points: PackedVector3Array = _made.far[Mesh.ARRAY_VERTEX]
		var ways: PackedVector2Array = _made.far[Mesh.ARRAY_TEX_UV]
		for i in points.size():
			if not int(ways[i].x + 0.001) in [WGCreatureMesh.Move.WING, WGCreatureMesh.Move.LEG]:
				solid.append(points[i])
		_find_back(solid)
		_solid = solid
	_made.band = WGTownMeshes.headband(self)
	_made.sledge = WGTownMeshes.sledge(self)
	for good in GOODS:
		_made["load_" + good] = WGTownMeshes.bundle(good, self)
		_made["haul_" + good] = WGTownMeshes.bundle(good, self, true)
	for kind in GEAR:
		_made["gear_" + kind] = WGBattleMeshes.gear(kind, self)


func finish() -> void:
	for key: String in _made:
		meshes[key] = WGCreatureMesh.mesh_of(_made[key])
	near = meshes.near
	far = meshes.far
	_made = {}
	_solid = []
	ready = true


## A wide belt in white, for the nation's color. A rag around the head of a large beast is easy to miss.
func belt(m: WGPropMeshes) -> void:
	if spec.is_empty():
		return
	var t := 0.24
	var bone: Vector3 = _body._along(t) * scale
	var along: Vector3 = (_body._along(t + 0.12) - _body._along(t - 0.12)).normalized()
	var side := Vector3.UP.cross(along).normalized()
	var up := along.cross(side)
	var sides := 14
	# As tight as the skin allows, all the way round.
	var far := PackedFloat32Array()
	far.resize(sides)
	far.fill(_body._thick(t) * scale * 0.9)
	var most := _body._thick(t) * scale * maxf(_body.shape.wide, 1.0) * 1.5
	for p: Vector3 in _solid:
		var off := p - bone
		if absf(off.dot(along)) > 0.05:
			continue
		var flat := Vector2(off.dot(side), off.dot(up))
		var i := posmod(roundi(flat.angle() / TAU * sides), sides)
		far[i] = maxf(far[i], minf(flat.length(), most))
	for i in sides:
		var spot := func(k: int, end: float) -> Vector3:
			var a := TAU * k / sides
			return bone + (side * cos(a) + up * sin(a)) * (far[k % sides] + 0.014) + along * end * 0.042
		var a := TAU * (i + 0.5) / sides
		m.quad(spot.call(i, -1.0), spot.call(i + 1, -1.0), spot.call(i + 1, 1.0), spot.call(i, 1.0), Color.WHITE if i % 3 else Color("#e2e2e2"), side * cos(a) + up * sin(a))


func _sculpted(fine: int) -> Array:
	var out := WGCreatureMesh.arrays(spec, fine)
	var points: PackedVector3Array = out[Mesh.ARRAY_VERTEX]
	var ways: PackedVector2Array = out[Mesh.ARRAY_TEX_UV]
	for i in points.size():
		points[i] *= scale
		ways[i].y *= scale
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_TEX_UV] = ways
	return out
