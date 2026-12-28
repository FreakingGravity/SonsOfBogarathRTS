@tool
class_name WGView3D
extends Control
## Fly-around 3D view of a world. Draws only while something changes, so it costs nothing idle.

signal hovered(cell: Vector2i)
## Emitted for the owner to draw markers on top. Use to_screen() to place them.
signal draw_markers(canvas: Control)

const NEAREST := 45.0
const FLY_KEYS := {KEY_W: Vector2(0, -1), KEY_UP: Vector2(0, -1), KEY_S: Vector2(0, 1), KEY_DOWN: Vector2(0, 1),
	KEY_A: Vector2(-1, 0), KEY_LEFT: Vector2(-1, 0), KEY_D: Vector2(1, 0), KEY_RIGHT: Vector2(1, 0)}

var terrain: WGTerrain3D
var camera: Camera3D
var overlay: Control

var _viewport: SubViewport
var _sky_material: ShaderMaterial
var _keys := {}
var _still := 0
## Where the camera looks, how far away it is, and its angles. The _to values are the targets.
var _focus := Vector2.ZERO
var _focus_to := Vector2.ZERO
var _distance := 20000.0
var _distance_to := 20000.0
var _yaw := 0.0
var _yaw_to := 0.0
var _pitch := 0.95
var _pitch_to := 0.95
var _focus_height := 0.0


func _init() -> void:
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.set_anchors_preset(PRESET_FULL_RECT)
	holder.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(holder)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_2X
	_viewport.handle_input_locally = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	holder.add_child(_viewport)
	terrain = WGTerrain3D.new()
	_viewport.add_child(terrain)
	camera = Camera3D.new()
	camera.fov = 45.0
	_viewport.add_child(camera)
	terrain.camera = camera
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = preload("res://addons/world_generator/view3d/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = _sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var holder_env := WorldEnvironment.new()
	holder_env.environment = env
	_viewport.add_child(holder_env)
	overlay = Control.new()
	overlay.set_anchors_preset(PRESET_FULL_RECT)
	overlay.focus_mode = FOCUS_CLICK
	overlay.clip_contents = true
	overlay.gui_input.connect(_on_input)
	overlay.draw.connect(func(): draw_markers.emit(overlay))
	overlay.focus_exited.connect(func(): _keys.clear())
	add_child(overlay)
	resized.connect(wake)
	visibility_changed.connect(wake)


## Shows a layer. The camera stays where it is unless this is the first one.
func show_relief(r: WGRelief) -> void:
	var first := terrain.relief == null or terrain.relief.world_meters != r.world_meters
	terrain.relief = r
	var dark := r.layer >= 0
	_sky_material.set_shader_parameter("horizon", Color("#0f1112") if dark else Color("#b8c7c2"))
	_sky_material.set_shader_parameter("top", Color("#08090a") if dark else Color("#5c859e"))
	_sky_material.set_shader_parameter("below", Color("#08090a") if dark else Color("#2f6178"))
	if first:
		show_all(true)
	wake()


func show_all(at_once := false) -> void:
	if terrain.relief == null:
		return
	_focus_to = Vector2(0.0, terrain.relief.world_meters * 0.04)
	_distance_to = _farthest()
	_yaw_to = 0.0
	_pitch_to = 0.95
	if at_once:
		_jump()
	wake()


func look_at_cell(cell: Vector2, distance: float, at_once := false) -> void:
	var p := terrain.to_world(cell)
	_focus_to = Vector2(p.x, p.z)
	_distance_to = clampf(distance, NEAREST, _farthest())
	_pitch_to = minf(_pitch_to, 0.75)
	if at_once:
		_jump()
	wake()


func set_angles(yaw: float, pitch: float) -> void:
	_yaw_to = yaw
	_pitch_to = clampf(pitch, 0.12, 1.5)
	_jump()
	wake()


## The cell at the middle of the view.
func looking_at() -> Vector2:
	return terrain.to_cell(Vector3(_focus.x, 0.0, _focus.y))


func distance() -> float:
	return _distance


## Screen position of a cell, or Vector2.INF if it is out of view.
func to_screen(cell: Vector2) -> Vector2:
	var p := terrain.to_world(cell)
	if camera.is_position_behind(p):
		return Vector2.INF
	var s := camera.unproject_position(p)
	return s if Rect2(Vector2.ZERO, size).grow(24.0).has_point(s) else Vector2.INF


func triangles() -> int:
	return terrain.patch_count * WGTerrain3D.PATCH * WGTerrain3D.PATCH * 2


## Draws again until the view has been still for a moment.
func wake() -> void:
	_still = 0
	set_process(true)


func _farthest() -> float:
	# A narrow view has to stand further back to fit the whole map.
	return terrain.relief.world_meters * 1.2 * maxf(1.0, 1.35 * size.y / maxf(size.x, 1.0))


func _jump() -> void:
	_focus = _focus_to
	_distance = _distance_to
	_yaw = _yaw_to
	_pitch = _pitch_to
	_focus_height = terrain.surface_height(_focus)


func _process(delta: float) -> void:
	if terrain.relief == null or not is_visible_in_tree():
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		set_process(false)
		return
	delta = minf(delta, 0.1)
	var fly := Vector2.ZERO
	for key in _keys:
		if FLY_KEYS.has(key):
			fly += FLY_KEYS[key]
	if fly != Vector2.ZERO:
		var speed := _distance * (2.2 if _keys.has(KEY_SHIFT) else 0.9)
		_focus_to += fly.normalized().rotated(-_yaw) * speed * delta
	if _keys.has(KEY_Q):
		_yaw_to += delta * 1.6
	if _keys.has(KEY_E):
		_yaw_to -= delta * 1.6
	var half := terrain.relief.world_meters * 0.5
	_focus_to = _focus_to.clampf(-half, half)
	var ease_by := 1.0 - exp(-delta * 14.0)
	_focus = _focus.lerp(_focus_to, ease_by)
	_distance = lerpf(_distance, _distance_to, ease_by)
	_yaw = lerpf(_yaw, _yaw_to, ease_by)
	_pitch = lerpf(_pitch, _pitch_to, ease_by)
	_focus_height = lerpf(_focus_height, terrain.surface_height(_focus), 1.0 - exp(-delta * 8.0))
	_place_camera()
	if terrain.refresh():
		_still = 0
	else:
		_still += 1
	# A few spare frames let the last change reach the screen.
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	overlay.queue_redraw()
	if _still > 4 and _keys.is_empty():
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		set_process(false)


func _place_camera() -> void:
	var back := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	var target := Vector3(_focus.x, _focus_height, _focus.y)
	var eye := target + back * _distance
	var half := terrain.relief.world_meters * 0.5
	if absf(eye.x) < half and absf(eye.z) < half:
		eye.y = maxf(eye.y, terrain.surface_height(Vector2(eye.x, eye.z)) + 8.0)
	var t := Transform3D(Basis(), eye).looking_at(target, Vector3.UP)
	# Settle on the target, or the easing would keep the view awake for ever.
	if not camera.transform.is_equal_approx(t):
		camera.transform = t
	camera.near = maxf(_distance * 0.01, 1.0)
	camera.far = terrain.relief.world_meters * 8.0


func _on_input(event: InputEvent) -> void:
	if terrain.relief == null:
		return
	if event is InputEventKey:
		if event.keycode == KEY_HOME:
			if event.pressed:
				show_all()
		elif FLY_KEYS.has(event.keycode) or event.keycode in [KEY_Q, KEY_E, KEY_SHIFT]:
			if event.pressed and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
				_keys[event.keycode] = true
			else:
				_keys.erase(event.keycode)
		else:
			return
		overlay.accept_event()
		wake()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var turns: float = event.factor if event.factor > 0.0 else 1.0
			_zoom_by(pow(0.84 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.84, turns), event.position)
			overlay.accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT and event.double_click:
			var p := _pick(event.position)
			if p != Vector3.INF:
				look_at_cell(terrain.to_cell(p), _distance_to * 0.35)
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_yaw_to -= event.relative.x * 0.006
			_pitch_to = clampf(_pitch_to + event.relative.y * 0.005, 0.12, 1.5)
			wake()
		elif event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_MIDDLE):
			_drag(event.position - event.relative, event.position)
			wake()
		else:
			var p := _pick(event.position)
			hovered.emit(Vector2i(terrain.to_cell(p).floor()) if p != Vector3.INF else Vector2i(-1, -1))


func _pick(at: Vector2) -> Vector3:
	return terrain.pick(camera.project_ray_origin(at), camera.project_ray_normal(at))


func _zoom_by(factor: float, at: Vector2) -> void:
	var next := clampf(_distance_to * factor, NEAREST, _farthest())
	var p := _pick(at)
	if p != Vector3.INF:
		# Keep the point under the cursor in place.
		_focus_to = Vector2(p.x, p.z) + (_focus_to - Vector2(p.x, p.z)) * (next / _distance_to)
	_distance_to = next
	wake()


## Moves the ground with the cursor, as if holding it.
func _drag(from: Vector2, to: Vector2) -> void:
	var plane := Plane(Vector3.UP, _focus_height)
	var a: Variant = plane.intersects_ray(camera.project_ray_origin(from), camera.project_ray_normal(from))
	var b: Variant = plane.intersects_ray(camera.project_ray_origin(to), camera.project_ray_normal(to))
	if a == null or b == null:
		return
	var move := Vector2(a.x - b.x, a.z - b.z)
	_focus_to += move.limit_length(_distance * 0.5)
