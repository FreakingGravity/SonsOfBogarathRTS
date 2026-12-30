@tool
class_name WGCutscene
extends Node3D
## Shows a card at work: the camera flies to its place, and there the land itself changes from one
## relief into the next, with weather, fire and dust around it. Lives in a WGView3D.
##
## Everything follows from the clock and the card's seed, so every player sees the same scene.

signal finished

## Seconds for the camera to arrive, and to linger at the end.
const FLIGHT := 1.7
const LINGER := 1.1

## For each scene: seconds after the arrival, distance against the reach of the card, camera pitch,
## when the ground moves and when its colours change, whether the ground moves from the middle out,
## and the light it happens in.
const SCENES := {
	"meteor": {"time": 5.2, "far": 2.9, "pitch": 0.40, "ground": [2.02, 2.4], "paint": [2.05, 3.4], "front": true, "tint": Color(0.80, 0.78, 0.92)},
	"volcano": {"time": 6.0, "far": 3.1, "pitch": 0.30, "ground": [0.5, 3.6], "paint": [1.6, 4.4], "front": false, "tint": Color(0.86, 0.72, 0.72)},
	"rift": {"time": 4.6, "far": 2.0, "pitch": 0.72, "ground": [0.7, 3.4], "paint": [0.7, 3.4], "front": true, "tint": Color(0.92, 0.88, 0.86)},
	"island": {"time": 5.4, "far": 2.7, "pitch": 0.42, "ground": [0.7, 4.0], "paint": [2.2, 4.6], "front": false, "tint": Color(1, 1, 1)},
	"quake": {"time": 4.6, "far": 2.6, "pitch": 0.45, "ground": [0.6, 3.2], "paint": [1.0, 3.6], "front": false, "tint": Color(0.94, 0.9, 0.88)},
	"rain": {"time": 5.6, "far": 1.05, "pitch": 0.52, "ground": [1.2, 5.0], "paint": [1.2, 5.0], "front": false, "tint": Color(0.50, 0.62, 0.76)},
	"drought": {"time": 5.0, "far": 1.05, "pitch": 0.46, "ground": [0.8, 4.4], "paint": [0.8, 4.4], "front": false, "tint": Color(1.18, 1.0, 0.72)},
	"frost": {"time": 5.0, "far": 0.95, "pitch": 0.55, "ground": [0.6, 4.2], "paint": [0.6, 4.2], "front": true, "tint": Color(0.74, 0.90, 1.08)},
	"snow": {"time": 5.4, "far": 1.05, "pitch": 0.50, "ground": [0.8, 4.8], "paint": [0.8, 4.8], "front": true, "tint": Color(0.82, 0.88, 1.0)},
	"fire": {"time": 6.0, "far": 1.25, "pitch": 0.50, "ground": [0.5, 5.0], "paint": [0.5, 5.0], "front": true, "tint": Color(1.02, 0.74, 0.58)},
	"spores": {"time": 5.6, "far": 1.2, "pitch": 0.48, "ground": [0.9, 4.8], "paint": [0.9, 4.8], "front": true, "tint": Color(0.86, 0.72, 0.98)},
	"golden_rain": {"time": 5.2, "far": 1.1, "pitch": 0.50, "ground": [0.8, 4.6], "paint": [0.8, 4.6], "front": true, "tint": Color(1.10, 1.02, 0.80)},
	"moon": {"time": 6.0, "far": 1.1, "pitch": 0.34, "ground": [1.6, 5.2], "paint": [1.6, 5.2], "front": false, "tint": Color(0.40, 0.52, 0.80)},
	"growth": {"time": 5.0, "far": 2.0, "pitch": 0.52, "ground": [0.5, 4.2], "paint": [0.5, 4.2], "front": true, "tint": Color(0.98, 0.95, 1.0)},
}
enum { PUFF, FIREBALL, STREAK, FLAME, FEATHER, STAR, MOON, SUN }
const ON_GROUND := 1.0
const AGAIN := 2.0

var view: WGView3D
## Seconds since the camera arrived. Negative during the flight.
var clock := 0.0

var _style := {}
var _scene := ""
var _play := {}
var _length := 0.0
var _aim_from := {}
var _aim_to := {}
var _before: WGRelief
var _after: WGRelief
var _next: WGWorld
var _rng := RandomNumberGenerator.new()
## Size of one art pixel at the event, in world units.
var _px := 1.0
var _reach := 1.0
var _middle := Vector3.ZERO
var _camera := Transform3D()
var _bits := PackedFloat32Array()
var _lights := PackedFloat32Array()
var _bits_mesh: MultiMesh
var _lights_mesh: MultiMesh
var _bits_look := ShaderMaterial.new()
var _lights_look := ShaderMaterial.new()
var _rock: MeshInstance3D
var _rock_way: Array[Vector3] = []


func _init() -> void:
	_bits_look.shader = preload("res://addons/world_generator/view3d/scene_fx.gdshader")
	_lights_look.shader = preload("res://addons/world_generator/view3d/scene_glow.gdshader")
	_lights_look.render_priority = 2
	_bits_mesh = _sheets(_bits_look)
	_lights_mesh = _sheets(_lights_look)
	process_mode = PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	set_process(false)


func _sheets(material: Material) -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_colors = true
	m.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	m.mesh = quad
	var node := MultiMeshInstance3D.new()
	node.multimesh = m
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	add_child(node)
	return m


## The scene a card asks for, or the one that fits what it does.
static func scene_for(card: Dictionary) -> String:
	if SCENES.has(card.get("scene", "")):
		return card.scene
	for e in card.effects:
		match str(e.do):
			"freeze":
				return "frost"
			"water":
				return "rain" if float(e.get("metres", 0.0)) > 0.0 else "drought"
			"ground":
				return {"rift": "rift", "volcano": "volcano", "crater": "meteor", "island": "island"}.get(e.get("shape", "hill"), "quake")
	return "growth"


## Plays one card. view has to show before, on the right layer. bridge comes from WGRelief.bridge(),
## and next is the world that after was made from. Returns when the scene is over.
func show_card(card: Dictionary, play: Dictionary, bridge: Dictionary, after: WGRelief, next: WGWorld, area: Rect2i) -> void:
	_scene = scene_for(card)
	_style = SCENES[_scene]
	_play = play
	_before = bridge.from
	_after = after
	_next = next
	_length = _style.time
	_rng.seed = play.seed
	clock = -FLIGHT
	var terrain := view.terrain
	var side := after.world_meters
	view.stop_driving()
	terrain.replace_relief(_before, false, false, false)
	# The event starts as wide as the card reaches now, a little less for shapes in the ground.
	_reach = WGEffects.reach(play)
	var at: Vector2 = (play.at - Vector2(0.5, 0.5)) * side
	_middle = Vector3(at.x, 0.0, at.y)
	_aim_from = view.aim()
	_aim_to = _choose_aim()
	var target: Vector3 = _aim_to.target
	var back := Vector3(sin(_aim_to.yaw) * cos(_aim_to.pitch), sin(_aim_to.pitch), cos(_aim_to.yaw) * cos(_aim_to.pitch))
	_camera = Transform3D(Basis(), target + back * _aim_to.away).looking_at(target, Vector3.UP)
	_px = _aim_to.away * 0.0040
	var shape := ImageTexture.create_from_image(bridge.shape)
	terrain._material.set_shader_parameter("next_light", ImageTexture.create_from_image(after.light))
	var colors := ImageTexture.create_from_image(after.color)
	terrain._material.set_shader_parameter("next_color", colors)
	terrain._water_material.set_shader_parameter("next_color", colors)
	for m in _materials():
		m.set_shader_parameter("next_shape", shape)
		m.set_shader_parameter("scene_spot", Vector4(play.at.x, play.at.y, _reach * 1.2 / side, 1.0 if _style.front else 0.0))
	view.scenery.begin_change(next, area)
	view.direct(target, _aim_to.away, _aim_to.yaw, _aim_to.pitch)
	terrain.refresh()
	view.scenery.look_ahead()
	_bits.clear()
	_lights.clear()
	call("_make_" + _scene)
	_fill(_bits_mesh, _bits)
	_fill(_lights_mesh, _lights)
	view.directed = true
	visible = true
	_set_frame()
	set_process(true)
	await finished


## Draws one of everything that only cutscenes use, too small to be seen, for a few frames. The graphics card
## then has it ready, and the first cutscene doesn't stop for it. Call it behind a loading screen.
func warm_up() -> void:
	if is_processing() or view.terrain.relief == null:
		return
	for pair: Array in [[_bits_mesh, _bits], [_lights_mesh, _lights]]:
		pair[1].clear()
		_add(pair[1], PUFF, Vector3.ZERO, Vector3.UP, 1e6, 1.0, 0.0, Vector2.ONE, Color.WHITE)
		_fill(pair[0], pair[1])
	_make_rock(0.001)
	_rock.position = view.aim().target
	_rock.custom_aabb = AABB(Vector3.ONE * -1e8, Vector3.ONE * 2e8)
	visible = true
	for i in 4:
		view.wake()
		await get_tree().process_frame
	if not is_processing():
		visible = false
		_drop_rock()


func skip() -> void:
	if is_processing():
		clock = INF


func _materials() -> Array[ShaderMaterial]:
	var out := view.materials()
	out.append_array([_bits_look, _lights_look])
	if _rock:
		out.append(_rock.material_override)
	return out


func _process(delta: float) -> void:
	clock += minf(delta, 0.1)
	if clock >= _length + LINGER:
		_end()
		return
	_set_frame()


func _end() -> void:
	set_process(false)
	visible = false
	_drop_rock()
	for m in _materials():
		m.set_shader_parameter("scene_time", Vector4.ZERO)
		m.set_shader_parameter("scene_wave", Vector4.ZERO)
		m.set_shader_parameter("scene_tint", Vector3.ONE)
		m.set_shader_parameter("scene_flash", Vector3.ZERO)
	view.terrain.replace_relief(_after)
	view.scenery.finish_change()
	view.direct(_target_now(1.0), _aim_to.away, _aim_to.yaw + _drift(_length + LINGER), _aim_to.pitch)
	view.directed = false
	view.wake()
	finished.emit()


func _drop_rock() -> void:
	if _rock:
		_rock.queue_free()
		_rock = null
	_rock_way.clear()


## Everything that depends on the clock.
func _set_frame() -> void:
	var ground := smoothstep(_style.ground[0], _style.ground[1], clock)
	if _style.front:
		ground = clampf(inverse_lerp(_style.ground[0], _style.ground[1], clock), 0.0, 1.0)
	var paint := clampf(inverse_lerp(_style.paint[0], _style.paint[1], clock), 0.0, 1.0)
	var wave := Vector4.ZERO
	var flash := Vector3.ZERO
	var shake := 0.0
	var side := _after.world_meters
	match _scene:
		"meteor":
			var hit := clock - HIT
			if hit > 0.0:
				wave = Vector4((0.25 + hit * 1.25) * _reach / side, _reach * 0.16 / side, 26.0 * maxf(1.0 - hit / 2.2, 0.0), 0.0)
				flash = Vector3(1.0, 0.82, 0.55) * maxf(0.9 - hit * 5.5, 0.0)
				shake = 7.0 * exp(-hit * 1.7)
			elif absf(clock - BOUNCE) < 0.12:
				flash = Vector3(0.09, 0.09, 0.11)
		"volcano":
			shake = 2.4 * smoothstep(0.2, 0.9, clock) * (1.0 - smoothstep(3.8, 5.6, clock)) + 5.0 * exp(-absf(clock - ERUPTS) * 5.0)
			flash = Vector3(0.5, 0.2, 0.05) * maxf(0.5 - absf(clock - ERUPTS) * 2.5, 0.0)
		"rift", "quake":
			shake = 3.4 * smoothstep(0.1, 0.8, clock) * (1.0 - smoothstep(2.8, 4.0, clock))
		"island":
			shake = 1.6 * smoothstep(0.3, 0.9, clock) * (1.0 - smoothstep(3.4, 4.6, clock))
		"growth":
			# The ground takes a breath as the new land spreads.
			wave = Vector4((paint * 1.24 - 0.07) * _reach * 1.2 / side, _reach * 0.07 / side, 7.0 * sin(clampf(paint, 0.0, 1.0) * PI), 0.0)
		"spores":
			for cough: float in COUGHS:
				shake += 2.0 * exp(-absf(clock - cough) * 9.0)
	var mood := smoothstep(-FLIGHT * 0.7, 0.4, clock) * (1.0 - smoothstep(_length, _length + LINGER, clock))
	var tint := Vector3.ONE.lerp(Vector3(_style.tint.r, _style.tint.g, _style.tint.b), mood)
	for m in _materials():
		m.set_shader_parameter("scene_time", Vector4(ground, paint, 1.0, 0.0))
		m.set_shader_parameter("scene_wave", wave)
		m.set_shader_parameter("scene_tint", tint)
		m.set_shader_parameter("scene_flash", flash)
	for m: ShaderMaterial in [_bits_look, _lights_look]:
		m.set_shader_parameter("clock", clock)
		m.set_shader_parameter("last_start", _length - 0.7)
		for key in ["shape_map", "world_size", "cells", "height_scale"]:
			m.set_shader_parameter(key, view.terrain.shared(key))
	_bits_look.set_shader_parameter("sketch", view.sketch)
	_move_rock()
	# Fly there on a small arc, then drift on slowly.
	var way := smoothstep(-FLIGHT, 0.0, clock)
	way = way * way * (3.0 - 2.0 * way)
	var goal := _target_now(ground)
	var target: Vector3 = _aim_from.target.lerp(goal, way)
	var far := Vector2(_aim_from.target.x - goal.x, _aim_from.target.z - goal.z).length()
	var away := exp(lerpf(log(_aim_from.away), log(_aim_to.away), way)) + sin(way * PI) * far * 0.22
	var push := Vector3(sin(clock * 53.0), sin(clock * 61.0 + 1.0), sin(clock * 47.0 + 2.0)) * shake * _px * 0.55
	view.direct(target, away, lerp_angle(_aim_from.yaw, _aim_to.yaw, way) + _drift(clock), lerpf(_aim_from.pitch, _aim_to.pitch, way), push)


func _drift(t: float) -> float:
	return maxf(t, 0.0) * 0.018


## The camera's target, which rises and sinks with the ground below it.
func _target_now(ground: float) -> Vector3:
	var p := _middle
	p.y = lerpf(_height(_before), _height(_after), ground) + _aim_to.lift
	return p


func _height(r: WGRelief, at := _middle, water := true) -> float:
	var c := (Vector2(at.x, at.z) / r.world_meters + Vector2(0.5, 0.5)) * r.size
	return r.smooth_top_at(c.x, c.y, water and view.terrain.show_water) * view.terrain.height_scale


## A view of the place that no mountain stands in, close to how the camera already looks.
func _choose_aim() -> Dictionary:
	var side := _after.world_meters
	var deep := false
	var c: Vector2 = _play.at * _after.size
	var depth := (_after.top_at(c.x, c.y) - _after.ground_at(c.x, c.y)) * view.terrain.height_scale
	var away := clampf(_reach * _style.far, 700.0, 3600.0)
	var pitch: float = _style.pitch
	var lift := 0.0
	if _scene == "growth":
		if _after.layer >= 0:
			away = clampf(_reach * 1.5, 500.0, 1300.0)
			pitch = 0.85
		elif depth > 60.0:
			# Under water, look along the bed.
			deep = true
			away = minf(_reach, 620.0)
			pitch = clampf(asin(clampf(depth * 0.5 / away, 0.0, 1.0)), 0.16, 0.5)
	elif _scene == "volcano":
		lift = -(_height(_after) - _height(_before)) * 0.45
	elif _scene == "moon":
		lift = away * 0.16
	elif _scene in ["meteor", "rain", "drought"]:
		lift = away * 0.06
	var ground := _middle
	ground.y = _height(_after, _middle, not deep)
	var best := {}
	var least := INF
	for turn in 12:
		var yaw: float = _aim_from.yaw + TAU * ((turn + 1) / 2) / 12.0 * (1 if turn % 2 else -1)
		for steeper in 3:
			var up := pitch + steeper * 0.16
			var back := Vector3(sin(yaw) * cos(up), sin(up), cos(yaw) * cos(up))
			var blocked := 0.0
			for i in range(3, 21):
				var p := ground + back * away * i / 20.0
				if absf(p.x) < side * 0.5 and absf(p.z) < side * 0.5:
					blocked = maxf(blocked, maxf(_height(_before, p, not deep), _height(_after, p, not deep)) + away * 0.02 - p.y)
			var cost := blocked / away * 20.0 + absf(angle_difference(yaw, _aim_from.yaw)) * 0.25 + steeper * 0.5
			if deep and (ground + back * away).y > ground.y + depth:
				cost += 1.0
			if cost < least:
				least = cost
				best = {"yaw": yaw, "pitch": up, "away": away, "lift": lift}
	best.target = ground + Vector3(0, lift, 0)
	if deep:
		# _height counts the water, so come down from its surface.
		best.lift = lift - depth
	return best


# --- Bits and lights -----------------------------------------------------------------------

func _add(rows: PackedFloat32Array, kind: int, at: Vector3, speed: Vector3, birth: float, life: float, gravity: float,
		sizes: Vector2, color: Color, flags := 0.0, drag := 0.0, sway := 0.0) -> void:
	rows.append_array([speed.x, birth, sizes.x, at.x, speed.y, life, sizes.y, at.y, speed.z, gravity, drag, at.z,
		color.r, color.g, color.b, color.a, float(kind), _rng.randf(), flags, sway])


func _bit(kind: int, at: Vector3, speed: Vector3, birth: float, life: float, gravity: float, sizes: Vector2, color: Color, flags := 0.0, drag := 0.0, sway := 0.0) -> void:
	_add(_bits, kind, at, speed, birth, life, gravity, sizes, color, flags, drag, sway)


func _light(at: Vector3, birth: float, life: float, sizes: Vector2, color: Color, flags := 0.0, speed := Vector3.ZERO) -> void:
	_add(_lights, 0, at, speed, birth, life, 0.0, sizes, color, flags)


func _fill(m: MultiMesh, rows: PackedFloat32Array) -> void:
	var n := rows.size() / 20
	m.instance_count = n
	if n > 0:
		m.buffer = rows


func _r(low: float, high: float) -> float:
	return _rng.randf_range(low, high)


func _any_way() -> Vector3:
	var a := _r(0.0, TAU)
	return Vector3(cos(a), 0, sin(a))


## A place on the flat, at a share of the reach from the middle.
func _spot(low := 0.0, high := 1.0) -> Vector3:
	return _middle + _any_way() * _reach * sqrt(_r(low * low, high * high))


## The same, but only where the land turns into another one. Falls back to the middle.
func _changed_spot(high: float) -> Vector3:
	var old := view.scenery.world
	for i in 12:
		var p := _spot(0.0, high)
		var cell := Vector2i(((Vector2(p.x, p.z) / _after.world_meters + Vector2(0.5, 0.5)) * old.size).floor())
		if cell.x < 0 or cell.y < 0 or cell.x >= old.size or cell.y >= old.size or _after.layer >= 0:
			continue
		var at := old.index(cell)
		if old.water[at] == WGWorld.Water.NONE and old.biome[at] != _next.biome[at]:
			return p
	return _middle


## A place in the picture: x and y from -1 to 1 across the view, z closer (-1) or further away.
func _in_view(x: float, y: float, z := 0.0) -> Vector3:
	var away: float = _aim_to.away * (1.0 + z)
	return _camera.origin + _camera.basis * (Vector3(x * 0.62, y * 0.414, -1.0) * away)


## When the spreading edge passes a place.
func _passes(at: Vector3, span: Array = _style.paint) -> float:
	var d := Vector2(at.x - _middle.x, at.z - _middle.z).length() / (_reach * 1.2)
	return lerpf(span[0], span[1], clampf((d + 0.07) / 1.24, 0.0, 1.0))


func _dust(n: int, ring: Vector2, span: Vector2, color: Color, out := 1.0, big := 1.0) -> void:
	for i in n:
		var way := _any_way()
		var s := _px * _r(3.0, 7.0) * big
		_bit(PUFF, _middle + way * _reach * _r(ring.x, ring.y), (way * out + Vector3(0, _r(0.3, 0.9), 0)) * _px * 16.0,
				_r(span.x, span.y), _r(0.9, 1.8), 0.0, Vector2(s * 0.4, s), color.lightened(_r(0.0, 0.15)), ON_GROUND, 1.2)


const BOUNCE := 0.95
const HIT := 2.0


func _make_meteor() -> void:
	var end := _middle
	end.y = _height(_before)
	_rock_way = [_in_view(-1.15, 0.62, -0.1), _in_view(0.44, 0.70, 0.05), end]
	var size := _px * 5.0
	_make_rock(size)
	# The trail is laid along the way before anyone sees it.
	for i in 150:
		var t := lerpf(0.0, HIT, i / 150.0)
		var p := _rock_at(t)
		_bit(FIREBALL, p + _any_way() * size * 0.5, Vector3(_r(-1, 1), _r(-0.5, 1), _r(-1, 1)) * _px * 3.0, t + 0.02, _r(0.45, 0.95), 0.0, Vector2(size * _r(0.8, 1.15), size * 0.35), Color("#e0662b"))
	for i in 40:
		var t := lerpf(0.0, HIT, i / 40.0)
		_light(_rock_at(t), t, 0.16, Vector2(size * 5.0, size * 4.0), Color(1.0, 0.55, 0.2, 0.75))
	# Something up there was in the way.
	var struck := _rock_way[1]
	_bit(STAR, struck, Vector3.ZERO, BOUNCE - 0.03, 0.55, 0.0, Vector2(_px * 26.0, _px * 8.0), Color("#fff3c4"))
	_light(struck, BOUNCE - 0.03, 0.5, Vector2(_px * 34.0, _px * 20.0), Color(1.0, 0.9, 0.7, 0.9))
	for i in 26:
		_bit(STREAK, struck, Vector3(_r(-1, 1), _r(-1, 1), _r(-1, 1)).normalized() * _px * _r(30, 70), BOUNCE, _r(0.3, 0.7), _px * 40.0, Vector2(_px * 6.0, _px * 2.0), Color("#ffd98a"), 0.0, 1.5)
	# The impact.
	_light(end, HIT - 0.02, 1.0, Vector2(_reach * 1.6, _reach * 1.1), Color(1.0, 0.72, 0.4, 1.0))
	_light(_middle, HIT + 0.3, 6.0, Vector2(_reach * 0.75, _reach * 0.45), Color(1.0, 0.38, 0.1, 0.85), ON_GROUND)
	for i in 70:
		var way := _any_way()
		_bit(FIREBALL, end + way * _reach * _r(0.0, 0.25), (way * _r(0.2, 1.0) + Vector3(0, _r(0.4, 1.5), 0)) * _px * 45.0, HIT + _r(0.0, 0.25), _r(0.7, 1.7), 0.0, Vector2(_px * 4.0, _px * _r(8, 15)), Color("#e0662b"), 0.0, 1.8)
	for i in 90:
		var way := _any_way()
		_bit(STREAK, end, (way * _r(0.4, 1.2) + Vector3(0, _r(0.8, 1.9), 0)) * _px * 62.0, HIT + _r(0.0, 0.1), _r(1.0, 2.1), _px * 95.0, Vector2(_px * 6.0, _px * 3.0), Color("#ffb347") if i % 3 else Color("#6e4a3c"))
	_dust(110, Vector2(0.25, 0.5), Vector2(HIT + 0.05, HIT + 0.45), Color("#a58a6c"), 4.2, 1.5)
	for i in 26:
		_bit(PUFF, _spot(0.0, 0.3), Vector3(_r(-0.2, 0.5), 1.0, _r(-0.2, 0.2)) * _px * _r(12, 22), HIT + _r(0.5, 3.2), _r(1.6, 2.6), 0.0, Vector2(_px * 4.0, _px * 11.0), Color("#5a4e4a"), ON_GROUND, 0.4)


func _make_rock(size: float) -> void:
	var m := WGPropMeshes.new()
	m.blob(Vector3.ZERO, Vector3(1.0, 0.86, 0.92), Color("#6e4a3c"), 0.35, 8, 5)
	m.blob(Vector3(0.5, 0.35, 0.3), Vector3(0.5, 0.45, 0.5), Color("#e0662b"), 0.4, 6, 4)
	_rock = MeshInstance3D.new()
	_rock.mesh = m.mesh()
	_rock.scale = Vector3.ONE * size
	var look := ShaderMaterial.new()
	look.shader = preload("res://addons/world_generator/view3d/prop.gdshader")
	look.set_shader_parameter("planted", false)
	view.scenery.follow_terrain(look)
	_rock.material_override = look
	_rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rock)


func _rock_at(t: float) -> Vector3:
	if t < BOUNCE:
		return _rock_way[0].lerp(_rock_way[1], t / BOUNCE)
	var p := (t - BOUNCE) / (HIT - BOUNCE)
	# It hangs for a blink before it comes down.
	return _rock_way[1].lerp(_rock_way[2], pow(p, 1.7)) + Vector3(0, sin(p * PI) * _px * 9.0, 0)


func _move_rock() -> void:
	if _rock == null:
		return
	_rock.visible = clock > 0.0 and clock < HIT
	if _rock.visible:
		_rock.position = _rock_at(clock)
		_rock.rotation = Vector3(clock * 7.0, clock * 5.0, clock * (3.0 if clock < BOUNCE else -9.0))


const ERUPTS := 3.3


func _make_volcano() -> void:
	_dust(90, Vector2(0.45, 0.95), Vector2(0.4, 3.4), Color("#8a7868"), 0.8, 1.3)
	for i in 60:
		_bit(PUFF, _spot(0.0, 0.75), (_any_way() + Vector3(0, 0.4, 0)) * _px * 8.0, _r(0.6, 3.2), _r(0.7, 1.3), 0.0, Vector2(_px * 2.0, _px * 4.0), Color("#6b5a50"), ON_GROUND, 1.0)
	_light(_middle, 1.2, 7.0, Vector2(_reach * 0.45, _reach * 0.7), Color(1.0, 0.35, 0.08, 0.9), ON_GROUND)
	_light(_middle, ERUPTS - 0.05, 1.1, Vector2(_reach * 1.2, _reach * 0.7), Color(1.0, 0.6, 0.25, 1.0), ON_GROUND)
	for i in 170:
		var t := ERUPTS + _r(0.0, 2.4) * _r(0.3, 1.0)
		_bit(STREAK if i % 2 else FIREBALL, _middle + _any_way() * _reach * 0.05, (_any_way() * _r(0.1, 0.75) + Vector3(0, _r(1.0, 1.9), 0)) * _px * 48.0, t, _r(1.1, 2.0), _px * 62.0,
				Vector2(_px * 3.2, _px * 1.6) if i % 2 == 0 else Vector2(_px * 5.0, _px * 3.0), Color("#ff8a2b") if i % 3 else Color("#ffd05a"), ON_GROUND)
	for i in 70:
		var t := ERUPTS - 0.5 + _r(0.0, 3.4)
		_bit(PUFF, _middle + _any_way() * _reach * 0.07, Vector3(_r(0.1, 0.5), 1.0, _r(-0.2, 0.2)) * _px * _r(22, 36), t, _r(1.5, 2.8), 0.0, Vector2(_px * 4.0, _px * _r(9, 16)), Color("#4e4448").lightened(_r(0.0, 0.2)), ON_GROUND, 0.25)
	# Stones that roll down the new slopes.
	for i in 40:
		var way := _any_way()
		_bit(FLAME, _middle + way * _reach * _r(0.18, 0.5), Vector3.ZERO, ERUPTS + _r(0.3, 1.8), _r(0.8, 2.0), 0.0, Vector2(_px * 3.0, _px * 4.0), Color("#e0461f"), ON_GROUND)


func _make_rift() -> void:
	# The same line the ground splits along. See WGEffects.
	var along := Vector2.from_angle(WGHash.unit(_play.seed, 7) * TAU)
	var line := Vector3(along.x, 0, along.y)
	for i in 170:
		var s := _r(-0.95, 0.95)
		var p := _middle + line * s * _reach + _any_way() * _reach * 0.09
		var t := _passes(p, _style.ground)
		_bit(PUFF, p, Vector3(_r(-0.4, 0.4), _r(0.6, 1.5), _r(-0.4, 0.4)) * _px * 20.0, t + _r(-0.15, 0.5), _r(0.8, 1.7), 0.0, Vector2(_px * 2.0, _px * _r(4, 9)), Color("#a08468").lightened(_r(0.0, 0.2)), ON_GROUND, 1.0)
		if i % 2:
			_bit(STREAK, p, (_any_way() * 0.6 + Vector3(0, _r(0.8, 1.6), 0)) * _px * 40.0, t, _r(0.7, 1.3), _px * 75.0, Vector2(_px * 3.0, _px * 3.0), Color("#5b4636"), ON_GROUND)


func _make_quake() -> void:
	_dust(130, Vector2(0.1, 1.0), Vector2(0.4, 3.0), Color("#a08468"), 0.7, 1.1)


func _make_island() -> void:
	var sea := _height(_before)
	for i in 230:
		var way := _any_way()
		var d := _r(0.35, 0.8)
		var p := _middle + way * _reach * d
		p.y = sea
		var t := _r(0.4, 4.0)
		if i % 3 == 0:
			_bit(PUFF, p, (way * 0.7 + Vector3(0, _r(0.4, 0.9), 0)) * _px * 13.0, t, _r(0.7, 1.4), _px * 6.0, Vector2(_px * 2.0, _px * _r(3, 6)), Color("#e4ece2"), 0.0, 1.0)
		else:
			_bit(STREAK, p, (way * _r(0.2, 0.8) + Vector3(0, _r(0.8, 1.7), 0)) * _px * 32.0, t, _r(0.6, 1.1), _px * 70.0, Vector2(_px * 3.0, _px * 2.0), Color("#dff0ea") if i % 2 else Color("#9fc9c8"))
	# Water still runs off its back.
	for i in 90:
		var p := _spot(0.0, 0.55)
		_bit(STREAK, p + Vector3(0, _px * 2.0, 0), ((p - _middle).normalized() * 0.8 + Vector3(0, -0.12, 0)) * _px * 16.0, _r(1.6, 4.4), 0.7, 0.0, Vector2(_px * 3.0, _px * 2.0), Color("#cfe6df"), ON_GROUND)
	for i in 14:
		_bit(STAR, _spot(0.0, 0.6) + Vector3(0, _px * 5.0, 0), Vector3.ZERO, _r(3.2, 5.0), _r(0.5, 0.9), 0.0, Vector2(_px * 5.0, _px * 2.0), Color("#fff6c8"), ON_GROUND)


## Something that falls across the whole view for as long as the scene lasts.
func _falling(n: int, kind: int, way: Vector3, seconds: float, sizes: Vector2, colors: Array, sway := 0.0) -> void:
	for i in n:
		var z := _r(-0.72, 0.5)
		var top := _in_view(_r(-1.4, 1.4), 1.0, z)
		var close := 1.0 + z
		var drop: float = _aim_to.away * close * 0.95
		_bit(kind, top - way * drop * _r(0.0, 0.25), way * drop / seconds, _r(-0.3, seconds), seconds, 0.0, sizes * _px * close * _r(0.8, 1.2), colors[i % colors.size()], AGAIN, 0.0, sway * _px * close)


## Clouds along the top of the view.
func _clouds(n: int, color: Color, low := 0.62) -> void:
	for i in n:
		var p := _in_view(_r(-1.25, 1.25), _r(low, 1.05), _r(0.0, 0.5))
		var s := _px * _r(16, 34)
		_bit(PUFF, p + Vector3(_px * 30.0, _px * 26.0, 0), Vector3(-9, -8, 0) * _px * 1.0, _r(-1.4, -0.2), 9.0, 0.0, Vector2(s, s * 1.15), color.lightened(_r(0.0, 0.15)), 0.0, 0.35)


func _make_rain() -> void:
	_clouds(46, Color("#8b97a6"))
	_falling(520, STREAK, Vector3(-0.22, -1, 0.05).normalized(), 0.75, Vector2(6, 6), [Color(0.72, 0.84, 0.88, 0.75), Color(0.55, 0.70, 0.80, 0.7), Color(0.86, 0.94, 0.94, 0.9)])
	# Splashes on the ground.
	for i in 130:
		_bit(PUFF, _spot(0.0, 0.8), Vector3(0, _px * 5.0, 0), _r(0.2, 1.0), _r(0.5, 0.9), _px * 9.0, Vector2(_px * 0.6, _px * 1.4), Color("#cfe0e2"), ON_GROUND + AGAIN)


func _make_drought() -> void:
	var sun := _in_view(0.42, 0.72, 0.6)
	_bit(SUN, sun + Vector3(0, _px * 34.0, 0), Vector3(0, -34, 0) * _px, -0.6, 8.0, 0.0, Vector2(_px * 26.0, _px * 26.0), Color("#fff2b8"), 0.0, 1.0)
	_light(sun, -0.2, 9.0, Vector2(_px * 100.0, _px * 130.0), Color(1.0, 0.78, 0.35, 0.85))
	# Steam where the water was, and dust that blows over the dry ground.
	for i in 120:
		_bit(PUFF, _spot(0.0, 0.9), Vector3(_r(-0.2, 0.2), 1, 0) * _px * 9.0, _r(0.4, 4.0), _r(0.9, 1.7), 0.0, Vector2(_px * 1.0, _px * _r(2, 4.5)), Color(0.96, 0.92, 0.80, 0.42), ON_GROUND, 0.5)
	for i in 130:
		_bit(STREAK, _spot(0.0, 1.0) + Vector3(0, _px * _r(1, 6), 0), Vector3(1, 0.02, 0.2) * _px * _r(24, 44), _r(0.6, 2.4), _r(0.9, 1.6), 0.0, Vector2(_px * 7.0, _px * 3.0), Color(0.93, 0.80, 0.52, 0.6), ON_GROUND + AGAIN)


func _make_frost() -> void:
	_falling(260, STREAK, Vector3(-1, -0.34, 0.1).normalized(), 1.1, Vector2(5, 5), [Color(0.95, 0.98, 1.0, 0.9), Color(0.78, 0.89, 0.96, 0.7)])
	_falling(150, FEATHER, Vector3(-0.8, -0.6, 0.1).normalized(), 2.4, Vector2(0.9, 0.9), [Color("#ffffff"), Color("#dcebf4")], 2.0)
	for i in 130:
		var p := _spot(0.0, 1.0)
		var t := _passes(p)
		_bit(PUFF, p, Vector3(_r(-0.5, 0.5), 0.5, _r(-0.5, 0.5)) * _px * 10.0, t, _r(0.6, 1.1), 0.0, Vector2(_px * 1.0, _px * _r(2.5, 5)), Color(0.90, 0.97, 1.0, 0.6), ON_GROUND, 1.0)
		if i % 3 == 0:
			_bit(STAR, p + Vector3(0, _px * 2.0, 0), Vector3.ZERO, t + _r(0.1, 0.8), _r(0.5, 0.9), 0.0, Vector2(_px * 5.0, _px * 2.0), Color("#dff4ff"), ON_GROUND)


func _make_snow() -> void:
	_clouds(34, Color("#d4d8dc"), 0.72)
	_falling(420, FEATHER, Vector3(-0.12, -1, 0).normalized(), 2.6, Vector2(2.0, 2.0), [Color("#ffffff"), Color("#eceae0"), Color("#d9dfe2")], 5.0)
	_falling(260, FEATHER, Vector3(0.1, -1, 0).normalized(), 1.9, Vector2(0.8, 0.8), [Color("#ffffff"), Color("#e6eef2")], 2.0)


func _make_fire() -> void:
	for i in 330:
		var p := _changed_spot(0.95)
		var t := _passes(p)
		_bit(FLAME, p + Vector3(0, _px * 1.6, 0), Vector3.ZERO, t - _r(0.0, 0.25), _r(0.7, 1.5), 0.0, Vector2(_px * _r(2.5, 5.0), _px * 2.5), Color("#e0461f"), ON_GROUND)
		if i % 3 == 0:
			_bit(PUFF, p, Vector3(0.35, 1, 0) * _px * _r(10, 20), t + _r(0.1, 0.6), _r(1.1, 2.0), 0.0, Vector2(_px * 1.5, _px * _r(4, 8)), Color("#574a48"), ON_GROUND, 0.3)
		if i % 2 == 0:
			_bit(STREAK, p, Vector3(_r(-0.2, 0.7), 1, _r(-0.3, 0.3)) * _px * _r(14, 32), t + _r(0.0, 0.7), _r(0.7, 1.6), 0.0, Vector2(_px * 1.6, _px * 0.8), Color("#ffb347"), ON_GROUND, 0.0, _px * 1.5)
		if i % 9 == 0:
			_light(p, t - 0.2, 1.4, Vector2(_px * 15.0, _px * 11.0), Color(1.0, 0.42, 0.12, 0.6), ON_GROUND)


const COUGHS: Array[float] = [0.8, 2.1, 3.5]


func _make_spores() -> void:
	for k in COUGHS.size():
		for i in 40:
			var way := _any_way()
			var s := _px * _r(5, 11)
			_bit(PUFF, _middle + way * _reach * _r(0.0, 0.14) + Vector3(0, _px * 5.0, 0), (way * _r(0.3, 1.0) + Vector3(0, _r(0.05, 0.4), 0)) * _reach * (0.75 + 0.35 * k), COUGHS[k] + _r(0.0, 0.18), _r(1.8, 2.8), 0.0,
					Vector2(s * 0.35, s), Color("#a878c8").lightened(_r(0.0, 0.25)), ON_GROUND, 1.5)
		_light(_middle, COUGHS[k] - 0.05, 0.9, Vector2(_reach * 0.35, _reach * 0.8), Color(0.70, 0.35, 0.95, 0.7), ON_GROUND)
	for i in 220:
		_bit(STREAK, _spot(0.0, 1.0) + Vector3(0, _px * _r(1, 14), 0), Vector3(_r(-0.3, 0.3), _r(0.1, 0.5), _r(-0.3, 0.3)) * _px * 6.0, _r(0.9, 4.0), _r(1.0, 2.0), 0.0, Vector2(_px * 0.9, _px * 0.9), Color("#e6c4ff") if i % 2 else Color("#b98adf"), ON_GROUND, 0.0, _px * 2.0)


func _make_golden_rain() -> void:
	_falling(300, STREAK, Vector3(-0.16, -1, 0).normalized(), 1.15, Vector2(5, 5), [Color(1.0, 0.86, 0.45, 0.9), Color(0.93, 0.74, 0.34, 0.85), Color(1.0, 0.94, 0.70, 0.9)])
	_falling(120, FEATHER, Vector3(-0.1, -1, 0).normalized(), 2.2, Vector2(1.5, 1.5), [Color("#ecc862"), Color("#dcae52")], 3.0)
	_light(_in_view(-0.3, 0.75, 0.5), -0.2, 8.0, Vector2(_px * 70.0, _px * 90.0), Color(1.0, 0.85, 0.45, 0.6))
	_sprout(90, [Color("#fff0a8"), Color("#cfe07a")])


func _make_moon() -> void:
	var high := _in_view(0.30, 1.55, 0.8)
	var low := _in_view(0.30, 0.68, 0.8)
	_bit(MOON, high, (low - high) * 0.95, -0.7, 9.0, 0.0, Vector2(_px * 40.0, _px * 44.0), Color("#f4efd6"), 0.0, 0.95)
	_light(low, -0.2, 9.0, Vector2(_px * 90.0, _px * 120.0), Color(0.72, 0.80, 1.0, 0.75))
	for i in 170:
		_bit(STREAK, _spot(0.0, 1.0) + Vector3(0, _px * 1.5, 0), _any_way() * _px * 6.0, _r(1.2, 5.0), _r(0.6, 1.2), 0.0, Vector2(_px * 3.0, _px * 1.0), Color("#eef3ff"), ON_GROUND)
	for i in 60:
		_bit(STAR, _in_view(_r(-1.2, 1.2), _r(0.35, 1.1), 1.4), Vector3.ZERO, _r(-0.5, 1.5), 7.0, 0.0, Vector2(_px * 3.0, _px * 3.0), Color("#dfe6ff"))


## Glints and small shoots along the spreading edge.
func _sprout(n: int, colors: Array) -> void:
	for i in n:
		var p := _spot(0.0, 1.0)
		var t := _passes(p)
		var c: Color = colors[i % colors.size()]
		_bit(STREAK, p, Vector3(_r(-0.2, 0.2), 1, _r(-0.2, 0.2)) * _px * _r(7, 16), t + _r(-0.1, 0.3), _r(0.6, 1.2), 0.0, Vector2(_px * 1.4, _px * 0.8), c, ON_GROUND, 0.8, _px)
		if i % 4 == 0:
			_bit(STAR, p + Vector3(0, _px * 4.0, 0), Vector3(0, _px * 3.0, 0), t + _r(0.0, 0.5), _r(0.5, 1.0), 0.0, Vector2(_px * 6.0, _px * 2.0), c.lightened(0.5), ON_GROUND)
		if i % 7 == 0:
			_light(p, t - 0.1, 0.9, Vector2(_px * 12.0, _px * 9.0), Color(c, 0.4), ON_GROUND)


func _make_growth() -> void:
	var c := Color(str(_play.color))
	_light(_middle, -0.1, 1.6, Vector2(_reach * 0.15, _reach * 0.8), Color(c.lightened(0.25), 0.8), ON_GROUND)
	_sprout(320, [c.lightened(0.45), c.lightened(0.2), Color("#fff1cf")])
	_dust(50, Vector2(0.05, 0.9), Vector2(0.5, 4.0), c.lerp(Color("#a08468"), 0.6), 0.4, 0.6)
