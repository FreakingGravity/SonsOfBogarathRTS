@tool
class_name WGCar
extends Node3D
## A roadster to drive around the world, just for fun. It climbs hills, flies off cliffs and floats.

const COLORS := {"Blue": Color("#2a52c8"), "Red": Color("#d8261f"), "Green": Color("#1f5a24"), "Gold": Color("#d79a1e"),
	"Teal": Color("#1f8478"), "Purple": Color("#9a2aa2"), "Gray": Color("#8a8a8c"), "Orange": Color("#e8701a")}
## Larger than life, so it reads well next to the hills.
const SIZE := 3.0
const TOP_SPEED := 95.0
const BOOST_SPEED := 210.0
const WHEEL_R := 0.36
## Nothing steeper than this can be climbed.
const TOO_STEEP := 2.3

var terrain: WGTerrain3D
var material := ShaderMaterial.new()
var speed := 0.0
var yaw := 0.0
var airborne := false

var _body := MeshInstance3D.new()
var _wheels: Array[MeshInstance3D] = []
var _shade := MeshInstance3D.new()
var _fall := 0.0
var _steer := 0.0
var _roll := 0.0


func _init() -> void:
	material.shader = preload("res://addons/world_generator/view3d/prop.gdshader")
	material.set_shader_parameter("planted", false)
	material.set_shader_parameter("gloss", 0.8)
	_body.scale = Vector3.ONE * SIZE
	add_child(_body)
	var wheel := _wheel_mesh()
	for place: Vector3 in [Vector3(0.70, WHEEL_R, -1.18), Vector3(-0.70, WHEEL_R, -1.18), Vector3(0.72, WHEEL_R, 1.12), Vector3(-0.72, WHEEL_R, 1.12)]:
		var w := MeshInstance3D.new()
		w.mesh = wheel
		w.position = place
		_body.add_child(w)
		_wheels.append(w)
	var under := WGPropMeshes.new()
	under.shadow(1.5, 1.0)
	_shade.mesh = under.mesh()
	_shade.scale = Vector3.ONE * SIZE
	_shade.top_level = true
	add_child(_shade)
	for node: MeshInstance3D in [_body, _shade] + _wheels:
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paint(COLORS.Blue)


func paint(color: Color) -> void:
	_body.mesh = _body_mesh(color)


## Parks the car on open ground near a world position.
func park(at: Vector2, world: WGWorld) -> void:
	var r := terrain.relief
	var start := Vector2i((at / r.world_meters + Vector2(0.5, 0.5)) * r.size).clampi(2, r.size - 3)
	var best := start
	for i in 6000:
		# A spiral outwards from the wanted spot.
		var c := start + Vector2i(Vector2.from_angle(i * 2.4) * sqrt(i) * 1.2)
		if c.x < 2 or c.y < 2 or c.x > r.size - 3 or c.y > r.size - 3:
			continue
		var j := c.y * r.size + c.x
		var good: bool
		if r.layer < 0:
			good = world.passable[j] == 1
		else:
			good = world.underground[r.layer].open[j] == 1 and world.underground[r.layer].flooded[j] == 0
		if good:
			best = c
			break
	var p := ((Vector2(best) + Vector2(0.5, 0.5)) / r.size - Vector2(0.5, 0.5)) * r.world_meters
	position = Vector3(p.x, terrain.smooth_height(p), p.y)
	speed = 0.0
	_fall = 0.0
	basis = Basis(Vector3.UP, yaw)
	_shade.position = position


## Moves the car. gas and turn run from -1 to 1.
func drive(delta: float, gas: float, turn: float, boost: bool, brake: bool) -> void:
	var afloat := _depth_here() > 0.5 and not airborne
	var top := (BOOST_SPEED if boost else TOP_SPEED) * (0.4 if afloat else 1.0)
	if not airborne:
		if gas != 0.0 and signf(gas) != signf(speed) and absf(speed) > 2.0:
			speed = move_toward(speed, 0.0, 130.0 * delta)
		elif gas != 0.0:
			var goal := top * gas * (1.0 if gas > 0.0 else 0.35)
			speed = move_toward(speed, goal, (75.0 if boost else 42.0) * delta)
		else:
			speed = move_toward(speed, 0.0, 22.0 * delta)
		if brake:
			speed = move_toward(speed, 0.0, 110.0 * delta)
	_steer = lerpf(_steer, turn, 1.0 - exp(-delta * 9.0))
	var grip := 0.25 if airborne else 1.0
	yaw -= _steer * grip * delta * clampf(speed / 22.0, -1.0, 1.0) * lerpf(1.75, 0.85, clampf(absf(speed) / BOOST_SPEED, 0.0, 1.0))
	var ahead := Vector2(-sin(yaw), -cos(yaw))
	var here := Vector2(position.x, position.z)
	var ground := terrain.smooth_height(here)
	if speed != 0.0:
		var way := ahead * signf(speed)
		var climb := (terrain.smooth_height(here + way * 9.0) - ground) / 9.0
		if not airborne:
			if climb > TOO_STEEP:
				speed = -speed * 0.25
			else:
				# Hills slow it down and downhill speeds it up.
				speed -= climb * 16.0 * delta * signf(speed)
		elif terrain.smooth_height(here + way * 6.0) - position.y > 9.0:
			speed = -speed * 0.2
	# Moves over the ground, so a steep climb covers less of the map.
	var slope := (terrain.smooth_height(here + ahead * 4.0) - ground) / 4.0
	here += ahead * speed * delta / (1.0 if airborne else sqrt(1.0 + slope * slope))
	var edge := terrain.relief.world_meters * 0.5 - 60.0
	if absf(here.x) > edge or absf(here.y) > edge:
		here = here.clampf(-edge, edge)
		speed *= 0.5
	var old_y := position.y
	ground = terrain.smooth_height(here)
	_fall -= 95.0 * delta
	var y := old_y + _fall * delta
	if y <= ground:
		y = ground
		# Keep the climb, so a crest throws the car into the air.
		_fall = clampf((ground - old_y) / maxf(delta, 0.001), -80.0, 75.0)
		airborne = false
	else:
		airborne = y > ground + 1.2
	position = Vector3(here.x, y, here.y)
	_lean(delta, ahead, ground)
	for i in 4:
		_roll = fmod(_roll + speed * delta / (WHEEL_R * SIZE) * 0.25, TAU)
		_wheels[i].basis = Basis(Vector3.UP, -_steer * 0.45 if i < 2 else 0.0) * Basis(Vector3.RIGHT, -_roll)
	_shade.position = position


func moving() -> bool:
	return absf(speed) > 0.05 or airborne or absf(_steer) > 0.01


func _depth_here() -> float:
	var c := terrain.to_cell(position)
	return terrain.relief.top_at(c.x, c.y) - terrain.relief.ground_at(c.x, c.y)


func _lean(delta: float, ahead: Vector2, ground: float) -> void:
	var side := Vector2(-ahead.y, ahead.x)
	var here := Vector2(position.x, position.z)
	var forward := Vector3(ahead.x, 0.0, ahead.y)
	var right := Vector3(side.x, 0.0, side.y)
	if airborne:
		forward.y = clampf(_fall / maxf(absf(speed), 30.0), -0.6, 0.6)
	else:
		forward.y = (terrain.smooth_height(here + ahead * 4.0) - terrain.smooth_height(here - ahead * 4.0)) / 8.0
		right.y = (terrain.smooth_height(here + side * 2.5) - terrain.smooth_height(here - side * 2.5)) / 5.0
	right.y -= _steer * speed / BOOST_SPEED * 0.12
	var up := right.cross(forward).normalized()
	var goal := Basis(forward.cross(up).normalized(), up, -forward.normalized()).orthonormalized()
	basis = Basis(Quaternion(basis.orthonormalized()).slerp(Quaternion(goal), 1.0 - exp(-delta * (3.0 if airborne else 13.0))))


# --- Model ---------------------------------------------------------------------------------

## The body is a skin over cross-sections from nose to tail. The car faces -Z.
## Each section: [z, half width, sill height, shoulder height, top height].
const SECTIONS: Array = [
	[-1.96, 0.30, 0.34, 0.44, 0.52], [-1.90, 0.52, 0.28, 0.50, 0.62], [-1.76, 0.68, 0.24, 0.56, 0.69],
	[-1.60, 0.77, 0.26, 0.64, 0.74], [-1.50, 0.81, 0.56, 0.71, 0.77], [-1.34, 0.84, 0.72, 0.78, 0.80],
	[-1.18, 0.85, 0.75, 0.80, 0.82], [-1.02, 0.84, 0.72, 0.79, 0.84], [-0.86, 0.81, 0.56, 0.75, 0.85],
	[-0.76, 0.78, 0.24, 0.72, 0.86], [-0.45, 0.75, 0.22, 0.69, 0.87], [-0.14, 0.75, 0.22, 0.69, 0.87],
	[0.20, 0.76, 0.22, 0.69, 0.80], [0.56, 0.79, 0.22, 0.73, 0.82], [0.70, 0.82, 0.24, 0.78, 0.86],
	[0.80, 0.85, 0.56, 0.81, 0.87], [0.96, 0.88, 0.73, 0.85, 0.87], [1.12, 0.89, 0.76, 0.86, 0.87],
	[1.28, 0.88, 0.73, 0.84, 0.86], [1.44, 0.85, 0.56, 0.79, 0.83], [1.55, 0.81, 0.30, 0.74, 0.80],
	[1.76, 0.70, 0.30, 0.65, 0.73], [1.90, 0.52, 0.34, 0.56, 0.64], [1.96, 0.30, 0.40, 0.48, 0.54]]
## Sections with the open cockpit between them.
const COCKPIT := Vector2i(11, 14)


func _body_mesh(color: Color) -> ArrayMesh:
	var m := WGPropMeshes.new()
	var white := Color("#f3efe2")
	var chrome := Color("#c9ccc6")
	var dark := Color("#2a211d")
	var leather := Color("#4a3026")
	# Across: middle, inner stripe edge, outer stripe edge, flank, shoulder, belly bulge, sill.
	var rings: Array[PackedVector3Array] = []
	for s: Array in SECTIONS:
		var w: float = s[1]
		var stripe := minf(0.29, w * 0.62)
		rings.append(PackedVector3Array([Vector3(0, s[4], s[0]), Vector3(minf(0.035, w * 0.1), s[4], s[0]),
			Vector3(stripe, s[4] - 0.012, s[0]), Vector3(lerpf(stripe, w, 0.55), lerpf(s[4], s[3], 0.25) , s[0]),
			Vector3(w * 0.955, s[3], s[0]), Vector3(w, lerpf(s[3], s[2], 0.45), s[0]), Vector3(w * 0.93, s[2], s[0])]))
	var smooth: Array[PackedVector3Array] = []
	for r in rings.size():
		var row := PackedVector3Array()
		for p in 7:
			var along := rings[mini(r + 1, rings.size() - 1)][p] - rings[maxi(r - 1, 0)][p]
			var across := rings[r][mini(p + 1, 6)] - (rings[r][p - 1] if p > 0 else Vector3(-rings[r][1].x, rings[r][1].y, rings[r][1].z))
			row.append(along.cross(across).normalized())
		smooth.append(row)
	for r in rings.size() - 1:
		for p in 6:
			if r >= COCKPIT.x and r < COCKPIT.y and p < 3:
				continue
			for flip: float in [1.0, -1.0]:
				var f := Vector3(flip, 1, 1)
				var tone := white if p == 1 else color
				m.triangle(rings[r][p] * f, rings[r][p + 1] * f, rings[r + 1][p + 1] * f, smooth[r][p] * f, smooth[r][p + 1] * f, smooth[r + 1][p + 1] * f, tone)
				m.triangle(rings[r][p] * f, rings[r + 1][p + 1] * f, rings[r + 1][p] * f, smooth[r][p] * f, smooth[r + 1][p + 1] * f, smooth[r + 1][p] * f, tone)
	# Belly, wheel wells and the inside of the cockpit.
	_box(m, Vector3(0, 0.33, 0), Vector3(0.62, 0.11, 1.80), dark)
	_box(m, Vector3(0, 0.52, -1.18), Vector3(0.56, 0.16, 0.36), dark)
	_box(m, Vector3(0, 0.54, 1.12), Vector3(0.58, 0.18, 0.36), dark)
	var front: float = SECTIONS[COCKPIT.x][0]
	var back: float = SECTIONS[COCKPIT.y][0]
	_box(m, Vector3(0, 0.44, (front + back) * 0.5), Vector3(0.58, 0.02, (back - front) * 0.5), dark)
	m.quad(Vector3(-0.56, 0.84, front), Vector3(0.56, 0.84, front), Vector3(0.56, 0.42, front), Vector3(-0.56, 0.42, front), dark)
	m.quad(Vector3(-0.58, 0.84, back), Vector3(0.58, 0.84, back), Vector3(0.58, 0.42, back), Vector3(-0.58, 0.42, back), dark)
	for side: float in [-1.0, 1.0]:
		_box(m, Vector3(side * 0.56, 0.60, (front + back) * 0.5), Vector3(0.02, 0.17, (back - front) * 0.5), dark)
		# Seats
		_box(m, Vector3(side * 0.28, 0.52, 0.36), Vector3(0.20, 0.07, 0.22), leather)
		m.blob(Vector3(side * 0.28, 0.74, 0.60), Vector3(0.20, 0.23, 0.08), leather, 0.0, 8)
		# Headlights, small lamps, tail lamps, side pipes and bumper hoops
		m.blob(Vector3(side * 0.60, 0.62, -1.71), Vector3(0.105, 0.105, 0.07), chrome, 0.0, 8)
		m.blob(Vector3(side * 0.60, 0.62, -1.75), Vector3(0.08, 0.08, 0.06), Color("#fff3cf"), 0.0, 8)
		m.blob(Vector3(side * 0.56, 0.44, -1.80), Vector3(0.045, 0.045, 0.04), Color("#e6a532"), 0.0, 6)
		m.blob(Vector3(side * 0.60, 0.58, 1.81), Vector3(0.05, 0.05, 0.04), Color("#cf2f24"), 0.0, 6)
		m.limb(Vector3(side * 0.80, 0.27, -0.70), Vector3(side * 0.84, 0.25, 0.66), 0.055, chrome, 6)
		for z: float in [-2.02, 2.02]:
			m.limb(Vector3(side * 0.20, 0.32, z), Vector3(side * 0.20, 0.58, z), 0.028, chrome)
			m.limb(Vector3(side * 0.20, 0.45, z), Vector3(side * 0.46, 0.45, z * 0.965), 0.026, chrome)
		# Side vent
		m.quad(Vector3(side * 0.785, 0.62, -0.62), Vector3(side * 0.785, 0.62, -0.44), Vector3(side * 0.80, 0.44, -0.44), Vector3(side * 0.80, 0.44, -0.62), dark)
	# Mouth
	m.blob(Vector3(0, 0.45, -1.93), Vector3(0.27, 0.105, 0.07), dark, 0.0, 10)
	m.blob(Vector3(0, 0.45, -1.90), Vector3(0.31, 0.135, 0.06), chrome, 0.0, 10)
	# Windscreen: a frame with pale glass
	var low := [Vector3(-0.56, 0.84, -0.12), Vector3(0.56, 0.84, -0.12)]
	var high := [Vector3(-0.49, 1.13, 0.05), Vector3(0.49, 1.13, 0.05)]
	m.quad(low[0], high[0], high[1], low[1], Color("#a9c3c0"))
	for pair: Array in [[low[0], high[0]], [low[1], high[1]], [high[0], high[1]], [low[0], low[1]]]:
		m.limb(pair[0], pair[1], 0.022, chrome)
	# Steering wheel and roll bar
	for i in 10:
		var spot := func(k: int) -> Vector3:
			var turn := TAU * k / 10.0
			return Vector3(-0.28 + cos(turn) * 0.15, 0.80 + sin(turn) * 0.14, 0.12 + sin(turn) * 0.05)
		m.limb(spot.call(i), spot.call(i + 1), 0.016, Color("#6e472a"), 4)
	m.limb(Vector3(-0.28, 0.80, 0.12), Vector3(-0.28, 0.72, -0.12), 0.02, chrome)
	var hoop: Array[Vector3] = [Vector3(-0.50, 0.82, 0.76), Vector3(-0.47, 1.10, 0.76), Vector3(-0.36, 1.20, 0.76), Vector3(-0.18, 1.20, 0.76), Vector3(-0.08, 1.10, 0.76), Vector3(-0.06, 0.82, 0.76)]
	for i in hoop.size() - 1:
		m.limb(hoop[i], hoop[i + 1], 0.03, chrome)
	return m.mesh()


func _wheel_mesh() -> ArrayMesh:
	var m := WGPropMeshes.new()
	var tyre := Color("#2b2422")
	var half := 0.115
	for i in 14:
		var a := Vector3(0, cos(TAU * i / 14.0), sin(TAU * i / 14.0))
		var b := Vector3(0, cos(TAU * (i + 1) / 14.0), sin(TAU * (i + 1) / 14.0))
		var side := Vector3(half, 0, 0)
		m.triangle(a * WHEEL_R - side, a * WHEEL_R + side, b * WHEEL_R + side, a, a, b, tyre)
		m.triangle(a * WHEEL_R - side, b * WHEEL_R + side, b * WHEEL_R - side, a, b, b, tyre)
		for s: float in [-1.0, 1.0]:
			var out := Vector3(s, 0, 0)
			m.quad(a * WHEEL_R + side * s, b * WHEEL_R + side * s, b * 0.24 + side * s, a * 0.24 + side * s, tyre, out)
			m.triangle(side * s * 0.6, a * 0.24 + side * s, b * 0.24 + side * s, out, out, out, Color("#c9ccc6") if i % 2 else Color("#4a4643"))
	for s: float in [-1.0, 1.0]:
		m.blob(Vector3(half * s, 0, 0), Vector3(0.04, 0.06, 0.06), Color("#e8e6dc"), 0.0, 6)
	return m.mesh()


func _box(m: WGPropMeshes, middle: Vector3, half: Vector3, color: Color) -> void:
	for axis in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = half[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = half[(axis + 2) % 3]
			var c := middle + n * half[axis]
			m.quad(c - u - v, c + u - v, c + u + v, c - u + v, color, n)
