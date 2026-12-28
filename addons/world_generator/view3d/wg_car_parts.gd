@tool
class_name WGCarParts
extends Node3D
## The spy car's hidden gear: wings with a jet, floaties, and fins with propellers for diving. Each set
## folds out of the body and back in.

const FOLD_SECONDS := 0.55
const CREAM := Color("#f3efe2")
const CHROME := Color("#c9ccc6")
const DARK := Color("#2a211d")
const RUBBER := Color("#e6a532")
const STRIPE := Color("#cf4433")
const GLASS := Color("#9fc9c0")

var material: ShaderMaterial
var flame := ShaderMaterial.new()
## How far each set is out, from 0 to 1: wings, floaties, diving gear.
var out: Array[float] = [0.0, 0.0, 0.0]

var _wings: Array[MeshInstance3D] = []
var _tails: Array[MeshInstance3D] = []
var _jet: MeshInstance3D
var _fire: MeshInstance3D
var _floats: Array[MeshInstance3D] = []
var _fins: Array[MeshInstance3D] = []
var _screws: Array[MeshInstance3D] = []
var _dome: MeshInstance3D
var _turned := 0.0


func setup(shared: ShaderMaterial) -> void:
	material = shared
	flame.shader = preload("res://addons/world_generator/view3d/jet.gdshader")
	for side: float in [1.0, -1.0]:
		_wings.append(_part(null, Vector3(side * 0.74, 0.40, 0.10)))
		_tails.append(_part(null, Vector3(side * 0.58, 0.74, 1.50)))
		_floats.append(_part(_float_mesh(), Vector3(side * 0.98, 0.26, 0.0)))
		for z: float in [-1.18, 1.12]:
			_fins.append(_part(null, Vector3(side * 0.80, 0.42, z)))
		_screws.append(_part(_screw_mesh(), Vector3(side * 0.42, 0.46, 2.02)))
	_jet = _part(_jet_mesh(), Vector3(0, 0.60, 1.62))
	_fire = _part(_fire_mesh(), Vector3(0, 0.60, 2.34))
	_fire.material_override = flame
	_dome = _part(_dome_mesh(), Vector3(0, 0.80, 0.24))
	paint(CREAM)
	pose(0.0, -1, 0.0, 0.0, false)


func _part(mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## The body's color goes on the wings and fins too.
func paint(color: Color) -> void:
	for i in 2:
		var side := 1.0 - i * 2.0
		_wings[i].mesh = _blade_mesh(side, 2.35, 0.62, 0.30, 0.42, color, true)
		_tails[i].mesh = _tail_mesh(side, color)
		for f in 2:
			_fins[i * 2 + f].mesh = _blade_mesh(side, 0.62, 0.24, 0.12, 0.16, color, false)


## True while something folds.
func folding(want: int) -> bool:
	for i in 3:
		if out[i] != float(i == want):
			return true
	return false


## Moves every part. want is the set to have out, or -1. thrust is how hard the jet burns, and screw how
## fast the propellers turn.
func pose(delta: float, want: int, thrust: float, screw: float, diving: bool) -> void:
	for i in 3:
		out[i] = move_toward(out[i], float(i == want), delta / FOLD_SECONDS)
	var wings := _spring(out[0])
	for i in 2:
		var side := 1.0 - i * 2.0
		# Swept back along the door, then forward into place, with a little lift at the tips.
		_wings[i].basis = Basis(Vector3.UP, -side * (1.0 - wings) * 1.45) * Basis(Vector3.BACK, side * 0.07 * wings) \
				* Basis.from_scale(Vector3(lerpf(0.55, 1.0, wings), 1.0, lerpf(0.4, 1.0, wings)))
		_tails[i].basis = Basis.from_scale(Vector3(1.0, maxf(wings, 0.01), 1.0))
	_show(_wings + _tails, out[0])
	_jet.scale = Vector3(1, 1, maxf(wings, 0.01))
	_show([_jet], out[0])
	_fire.visible = out[0] >= 1.0 and thrust > 0.02
	_fire.scale = Vector3(1.0, 1.0, maxf(thrust, 0.01))
	var air := _spring(out[1])
	for node in _floats:
		node.scale = Vector3(maxf(air, 0.01), maxf(air, 0.01), lerpf(0.7, 1.0, air))
	_show(_floats, out[1])
	var gear := _spring(out[2])
	_turned = fmod(_turned + screw * delta, TAU)
	for i in _fins.size():
		_fins[i].scale = Vector3(maxf(gear, 0.01), 1.0, 1.0)
	for i in 2:
		_screws[i].basis = Basis(Vector3.BACK, _turned * (1.0 - i * 2.0)) * Basis.from_scale(Vector3.ONE * maxf(gear, 0.01))
	_dome.scale = Vector3(1.0, maxf(gear, 0.01), 1.0)
	_show(_fins + _screws + [_dome], out[2])


func _show(nodes: Array, amount: float) -> void:
	for node: MeshInstance3D in nodes:
		node.visible = amount > 0.0


## Shoots a little past the end and settles.
func _spring(t: float) -> float:
	var u := t - 1.0
	return 1.0 + 2.6 * u * u * u + 1.6 * u * u


# --- Models --------------------------------------------------------------------------------

## A wing or a fin, thick at the root, with a cream band and a colored lamp near the tip.
func _blade_mesh(side: float, reach: float, front: float, tip: float, back: float, color: Color, lamp: bool) -> ArrayMesh:
	var m := WGPropMeshes.new()
	var rows: Array[PackedVector3Array] = []
	for t: float in [0.0, 0.62, 0.76, 1.0]:
		var x := side * reach * t
		var z0 := lerpf(-front, -tip * 0.2, t)
		var z1 := lerpf(back, tip + 0.06, t)
		var thick := lerpf(0.075, 0.03, t)
		rows.append(PackedVector3Array([Vector3(x, 0, z0), Vector3(x, thick, lerpf(z0, z1, 0.32)), Vector3(x, 0.01, z1), Vector3(x, -thick * 0.6, lerpf(z0, z1, 0.4))]))
	for r in 3:
		var tone := CREAM if r == 1 else color
		for i in 4:
			var j := (i + 1) % 4
			var n := (rows[r + 1][i] - rows[r][i]).cross(rows[r][j] - rows[r][i]).normalized()
			n = n if n.dot(Vector3.UP if i < 2 else Vector3.DOWN) > 0.0 else -n
			m.quad(rows[r][i], rows[r + 1][i], rows[r + 1][j], rows[r][j], tone, n)
	m.quad(rows[3][0], rows[3][1], rows[3][2], rows[3][3], color, Vector3(side, 0, 0))
	if lamp:
		m.blob(rows[3][1], Vector3(0.05, 0.05, 0.09), Color("#cf2f24") if side < 0.0 else Color("#5fa33a"), 0.0, 6)
		# The hinge, and a strut below.
		m.limb(Vector3(side * 0.02, 0, -front), Vector3(side * 0.02, 0, back), 0.05, CHROME)
	return m.mesh()


func _tail_mesh(side: float, color: Color) -> ArrayMesh:
	var m := WGPropMeshes.new()
	var a := [Vector3(0, 0, -0.30), Vector3(0, 0, 0.30), Vector3(side * 0.16, 0.62, 0.52), Vector3(side * 0.16, 0.62, 0.22)]
	var t := Vector3(0.03, 0, 0)
	m.quad(a[0] - t, a[1] - t, a[2] - t, a[3] - t, color, Vector3(-1, 0.2, 0).normalized())
	m.quad(a[0] + t, a[1] + t, a[2] + t, a[3] + t, color, Vector3(1, 0.2, 0).normalized())
	for i in 4:
		var j := (i + 1) % 4
		m.quad(a[i] - t, a[j] - t, a[j] + t, a[i] + t, CREAM if i == 2 else color)
	return m.mesh()


func _jet_mesh() -> ArrayMesh:
	var m := WGPropMeshes.new()
	_tube(m, [[0.0, 0.16], [0.18, 0.25], [0.46, 0.25], [0.72, 0.18]], CHROME, 10)
	_tube(m, [[0.24, 0.262], [0.32, 0.262]], STRIPE, 10)
	_tube(m, [[0.72, 0.18], [0.60, 0.13]], DARK, 10)
	m.blob(Vector3(0, 0, 0.56), Vector3(0.13, 0.13, 0.04), Color("#e8701a"), 0.0, 8)
	return m.mesh()


## Rings along the car, joined up. Each ring is [z, radius].
func _tube(m: WGPropMeshes, rings: Array, color: Color, sides: int) -> void:
	for r in rings.size() - 1:
		for i in sides:
			var a := Vector3(cos(TAU * i / sides), sin(TAU * i / sides), 0)
			var b := Vector3(cos(TAU * (i + 1) / sides), sin(TAU * (i + 1) / sides), 0)
			var low := Vector3(0, 0, rings[r][0])
			var high := Vector3(0, 0, rings[r + 1][0])
			m.triangle(low + a * rings[r][1], high + a * rings[r + 1][1], high + b * rings[r + 1][1], a, a, b, color)
			m.triangle(low + a * rings[r][1], high + b * rings[r + 1][1], low + b * rings[r][1], a, b, b, color)


## A cone that points backwards. UV.y runs along the flame.
func _fire_mesh() -> ArrayMesh:
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var rings := [[0.0, 0.15], [0.35, 0.21], [1.0, 0.13], [2.0, 0.02]]
	for r in rings.size() - 1:
		for i in 10:
			var spot := func(ring: int, k: int) -> void:
				points.append(Vector3(cos(TAU * k / 10.0) * rings[ring][1], sin(TAU * k / 10.0) * rings[ring][1], rings[ring][0]))
				uvs.append(Vector2(k / 10.0, rings[ring][0] / 2.0))
			for c: Array in [[r, i], [r + 1, i], [r + 1, i + 1], [r, i], [r + 1, i + 1], [r, i + 1]]:
				spot.call(c[0], c[1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A fat striped tube, tied on with two straps.
func _float_mesh() -> ArrayMesh:
	var m := WGPropMeshes.new()
	var rings := [[-1.95, 0.02], [-1.90, 0.13], [-1.72, 0.24], [-1.35, 0.30], [-0.95, 0.31], [-0.45, 0.31], [0.0, 0.31], [0.45, 0.31], [0.95, 0.31], [1.35, 0.30], [1.72, 0.24], [1.90, 0.13], [1.95, 0.02]]
	for r in rings.size() - 1:
		_tube(m, [rings[r], rings[r + 1]], CREAM if r % 2 else RUBBER, 9)
	for z: float in [-0.95, 0.95]:
		_tube(m, [[z - 0.05, 0.325], [z + 0.05, 0.325]], DARK, 9)
	m.blob(Vector3(0, 0.30, -1.35), Vector3(0.05, 0.06, 0.05), DARK, 0.0, 6)
	return m.mesh()


func _screw_mesh() -> ArrayMesh:
	var m := WGPropMeshes.new()
	m.blob(Vector3.ZERO, Vector3(0.06, 0.06, 0.12), CHROME, 0.0, 6)
	for i in 3:
		var way := Vector3(cos(TAU * i / 3.0), sin(TAU * i / 3.0), 0)
		var side := Vector3(-way.y, way.x, 0) * 0.07 + Vector3(0, 0, 0.05)
		m.quad(way * 0.04 - side * 0.5, way * 0.25 - side, way * 0.25 + side, way * 0.04 + side * 0.5, RUBBER, Vector3(0, 0, 1))
	return m.mesh()


## A riveted glass lid with a periscope.
func _dome_mesh() -> ArrayMesh:
	var m := WGPropMeshes.new()
	var half := Vector3(0.56, 0.52, 0.72)
	for r in 3:
		for i in 12:
			var spot := func(ring: int, k: int) -> Vector3:
				var up := PI * 0.5 * ring / 3.0
				return Vector3(cos(up) * cos(TAU * k / 12.0), sin(up), cos(up) * sin(TAU * k / 12.0))
			var c: Array = [spot.call(r, i), spot.call(r, i + 1), spot.call(r + 1, i + 1), spot.call(r + 1, i)]
			m.triangle(c[0] * half, c[1] * half, c[2] * half, c[0], c[1], c[2], GLASS)
			if r < 2:
				m.triangle(c[0] * half, c[2] * half, c[3] * half, c[0], c[2], c[3], GLASS)
			if i % 3 == 0:
				m.limb(c[0] * half * 1.01, c[3] * half * 1.01, 0.028, CHROME)
			if r == 0:
				m.limb(c[0] * half * 1.02, c[1] * half * 1.02, 0.04, CHROME)
	m.limb(Vector3(0.18, 0.44, 0.30), Vector3(0.18, 0.92, 0.30), 0.045, CHROME, 6)
	m.limb(Vector3(0.18, 0.90, 0.34), Vector3(0.18, 0.90, 0.12), 0.06, CHROME, 6)
	m.blob(Vector3(0.18, 0.90, 0.11), Vector3(0.045, 0.045, 0.03), DARK, 0.0, 6)
	return m.mesh()
