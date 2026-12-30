@tool
class_name WGView3D
extends Control
## Fly-around 3D view of a world. Draws only while something changes, so it costs nothing idle.

signal hovered(cell: Vector2i)
## Emitted for the owner to draw markers on top. Use to_screen() to place them.
signal draw_markers(canvas: Control)
signal driving_changed(on: bool)
signal following_changed(key: String)

const NEAREST := 45.0
## Everything in this group has refit(), which is called when pixelated changes.
const GROUP := &"bogarath_pixels"
## Strokes across a smooth picture. More makes them finer.
const FINE := 800.0
## Art pixels across the view in the Sons of Bogarath look.
const ART_PIXELS := 370
## A camera that flies far in a cutscene passes new herds and towns all the time. They are sorted out in turns, this
## many milliseconds apart, so no frame has to do everything.
const TURN_MSEC := 90
const FLY_KEYS := {KEY_W: Vector2(0, -1), KEY_UP: Vector2(0, -1), KEY_S: Vector2(0, 1), KEY_DOWN: Vector2(0, 1),
	KEY_A: Vector2(-1, 0), KEY_LEFT: Vector2(-1, 0), KEY_D: Vector2(1, 0), KEY_RIGHT: Vector2(1, 0)}
const CAR_KEYS := {KEY_1: WGCar.Mode.WHEELS, KEY_2: WGCar.Mode.WINGS, KEY_3: WGCar.Mode.FLOATIES, KEY_4: WGCar.Mode.SUBMARINE}

## Draws the Sons of Bogarath look in large pixels, everywhere. Use show_pixels() to change it.
static var pixelated := true

var terrain: WGTerrain3D
var camera: Camera3D
var overlay: Control
var scenery: WGScenery
var car: WGCar
## Bogarite crystals and shrines. Set its world to show them.
var landmarks: WGLandmarks
## Wild animals and the creatures of the nations.
var herds: WGHerds
## Giants on their way, and the dragon.
var visitors: WGVisitors
## The towns and their villagers.
var towns: WGTowns3D
## Takes over from far away, once it has a world. See WGWarMap.
var war_map: WGWarMap
## What the player knows of the land, or null to show all of it. See WGFog.
var fog: WGFog:
	set(f):
		fog = f
		fog_sheet.fog = f
		towns.fog = f
		landmarks.fog = f
		visitors.fog = f
		wake()
var fog_sheet := WGFog3D.new()
## A battle in the caves has its own small map, which only looks like land. This puts the dark back over it.
var in_cave := false
## How many times taller than life the land is drawn.
var tallness := 2.0:
	set(v):
		tallness = v
		terrain.height_scale = v
		wake()
## The key of the giant the camera goes along with ("dragon" for the dragon), or "".
var following := "":
	set(key):
		var changed := key != following
		following = key
		if changed:
			following_changed.emit(key)
		wake()
## Draws like an ink drawing seen through a pixel filter, with trees and rocks.
var sketch := false: set = _set_sketch
var art_pixels := ART_PIXELS:
	set(v):
		art_pixels = v
		_fit_pixels()
## True while the car is out. The camera follows it.
var driving := false
## While editing, the left mouse button belongs to the brush.
var editing := false
## The same while a player picks the place for a card.
var aiming := false
## While true, direct() places the camera and the mouse and keys rest. Cutscenes use it.
var directed := false:
	set(on):
		if on and not directed:
			_put_map_away()
		directed = on
		_share_out()
		if not on:
			herds.dirty = true
			towns.dirty = true

var _holder: SubViewportContainer
var _viewport: SubViewport
var _ink: MeshInstance3D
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
var _chase := 34.0
var _look_aside := 0.0
var _look_up := 0.30
var _chase_yaw := 0.0
var _flattened := false
## Something new stands in the picture, and does not know yet how wide strokes are.
var _new_parts := false
var _turn := 0
var _next_turn := 0


func _init() -> void:
	var holder := SubViewportContainer.new()
	_holder = holder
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
	scenery = WGScenery.new()
	scenery.terrain = terrain
	scenery.visible = false
	_viewport.add_child(scenery)
	landmarks = WGLandmarks.new()
	landmarks.terrain = terrain
	_viewport.add_child(landmarks)
	herds = WGHerds.new()
	herds.terrain = terrain
	_viewport.add_child(herds)
	visitors = WGVisitors.new()
	visitors.terrain = terrain
	landmarks.visitors = visitors
	_viewport.add_child(visitors)
	towns = WGTowns3D.new()
	towns.terrain = terrain
	_viewport.add_child(towns)
	car = WGCar.new()
	car.terrain = terrain
	car.visible = false
	_viewport.add_child(car)
	_ink = MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2, 2)
	_ink.mesh = sheet
	_ink.extra_cull_margin = 16384.0
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://addons/world_generator/view3d/ink.gdshader")
	ink.render_priority = 100
	_ink.material_override = ink
	_ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ink.position = Vector3(0, 0, -2)
	_ink.visible = false
	camera.add_child(_ink)
	camera.add_child(fog_sheet)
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
	war_map = WGWarMap.new(self)
	add_child(war_map)
	overlay = Control.new()
	overlay.set_anchors_preset(PRESET_FULL_RECT)
	overlay.focus_mode = FOCUS_CLICK
	overlay.clip_contents = true
	overlay.gui_input.connect(_on_input)
	overlay.draw.connect(func(): draw_markers.emit(overlay))
	overlay.focus_exited.connect(func(): _keys.clear())
	add_child(overlay)
	resized.connect(_fit_pixels)
	add_to_group(GROUP)
	visibility_changed.connect(wake)


## Shows a layer. The camera stays where it is unless this is the first one.
func show_relief(r: WGRelief) -> void:
	var first := terrain.relief == null or terrain.relief.world_meters != r.world_meters
	if driving and terrain.relief != r:
		stop_driving()
	terrain.relief = r
	scenery.clear()
	_color_air()
	if first:
		show_all(true)
	wake()


func _set_sketch(on: bool) -> void:
	sketch = on
	terrain.sketch = on
	scenery.visible = on
	_ink.visible = on
	_color_air()
	_fit_pixels()


## Whole screen pixels per art pixel, so every art pixel has the same size.
func _fit_pixels() -> void:
	var large := sketch and pixelated
	_holder.stretch_shrink = maxi(1, roundi(size.x / art_pixels)) if large else 1
	_holder.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if large else CanvasItem.TEXTURE_FILTER_LINEAR
	_viewport.msaa_3d = Viewport.MSAA_DISABLED if large else Viewport.MSAA_4X if sketch else Viewport.MSAA_2X
	smoothen(_viewport, stroke_width(size.x) if sketch else 0.0)
	_sky_material.set_shader_parameter("smooth_ink", stroke_width(size.x) if sketch else 0.0)
	wake()


func refit() -> void:
	_fit_pixels()


func _enter_tree() -> void:
	get_tree().node_added.connect(_on_part)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_on_part)


func _on_part(node: Node) -> void:
	if node is GeometryInstance3D and _viewport.is_ancestor_of(node):
		_new_parts = true


## Turns the large pixels on or off in everything that is drawn.
static func show_pixels(tree: SceneTree, on: bool) -> void:
	if pixelated != on:
		pixelated = on
		tree.call_group(GROUP, &"refit")


## How small pictures are drawn on cards and shelves.
static func canvas_filter() -> CanvasItem.TextureFilter:
	return CanvasItem.TEXTURE_FILTER_NEAREST if pixelated else CanvasItem.TEXTURE_FILTER_LINEAR


## Screen pixels per stroke in a picture this wide, or 0 for the pixel look.
static func stroke_width(wide: float) -> float:
	return 0.0 if pixelated else maxf(wide / FINE, 1.0)


## Hands the stroke width to every material below a node.
static func smoothen(node: Node, strokes: float) -> void:
	var part := node as GeometryInstance3D
	if part and part.material_override is ShaderMaterial:
		part.material_override.set_shader_parameter("smooth_ink", strokes)
	for c in node.get_children():
		smoothen(c, strokes)


func _color_air() -> void:
	if terrain.relief == null:
		return
	var dark := terrain.relief.layer >= 0 or in_cave
	# Late afternoon for the drawn look, a clear day for the plain one.
	terrain.haze = Color("#e6cf9f") if sketch else Color("#b8c7c2")
	var air := [Color("#0f1112"), Color("#08090a"), Color("#08090a")] if dark \
			else ([Color("#f8e2b2"), Color("#a9b792"), Color("#8f9a78")] if sketch else [Color("#b8c7c2"), Color("#5c859e"), Color("#2f6178")])
	_sky_material.set_shader_parameter("horizon", air[0])
	_sky_material.set_shader_parameter("top", air[1])
	_sky_material.set_shader_parameter("below", air[2])


## Puts the car on open ground near the middle of the view and follows it.
func start_driving(world: WGWorld) -> void:
	if terrain.relief == null or driving:
		return
	_put_map_away()
	car.yaw = _yaw
	car.park(_focus, world)
	car.visible = true
	driving = true
	_chase_yaw = car.yaw
	_look_aside = 0.0
	_keys.clear()
	overlay.grab_focus()
	driving_changed.emit(true)
	wake()


func stop_driving() -> void:
	if not driving:
		return
	driving = false
	car.visible = false
	_keys.clear()
	_focus = Vector2(car.position.x, car.position.z)
	_focus_to = _focus
	_focus_height = car.position.y
	_yaw = _chase_yaw + _look_aside
	_yaw_to = _yaw
	_distance = _chase
	_distance_to = 600.0
	_pitch = _look_up
	_pitch_to = 0.6
	driving_changed.emit(false)
	wake()


func show_all(at_once := false) -> void:
	if terrain.relief == null:
		return
	following = ""
	stop_driving()
	_focus_to = Vector2(0.0, 0.0 if war_map.enabled and war_map._world else terrain.relief.world_meters * 0.04)
	_distance_to = _farthest()
	_yaw_to = 0.0
	_pitch_to = 0.95
	if at_once:
		_jump()
	wake()


## Flies to a cell. Give a yaw to look from there, or INF to keep the direction.
func look_at_cell(cell: Vector2, distance: float, at_once := false, yaw := INF) -> void:
	following = ""
	var p := terrain.to_world(cell)
	_focus_to = Vector2(p.x, p.z)
	_distance_to = clampf(distance, NEAREST, _farthest())
	_pitch_to = minf(_pitch_to, 0.75)
	if yaw != INF:
		_yaw = _yaw_to + angle_difference(_yaw_to, _yaw)
		_yaw_to = _yaw + angle_difference(_yaw, yaw)
		_pitch_to = minf(_pitch_to, 0.4)
	if at_once:
		_jump()
	wake()


## Slides over the land, such as when something is held against the edge of the view.
func push(way: Vector2, delta: float) -> void:
	following = ""
	_focus_to += way.rotated(-_yaw) * _distance * 0.8 * delta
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
	return _chase if driving else _distance


## Screen position of a cell, or Vector2.INF if it is out of view.
func to_screen(cell: Vector2) -> Vector2:
	# Places under water are shown on the seafloor, where they really are.
	var p := terrain.to_world(cell, true)
	# Under water, only what can be seen through it.
	if camera.is_position_behind(p) or (terrain.submerged and camera.position.distance_to(p) > 2600.0):
		return Vector2.INF
	var s := camera.unproject_position(p) * _holder.stretch_shrink
	return s if Rect2(Vector2.ZERO, size).grow(24.0).has_point(s) else Vector2.INF


func triangles() -> int:
	return terrain.patch_count * WGTerrain3D.PATCH * WGTerrain3D.PATCH * 2


## Draws again until the view has been still for a moment.
func wake() -> void:
	_still = 0
	set_process(true)


func _farthest() -> float:
	if war_map._world and war_map.enabled and terrain.relief.layer < 0:
		# Far enough to see the whole sheet, up to its frame.
		return terrain.relief.world_meters * maxf(1.42, 2.42 * size.y / maxf(size.x, 1.0))
	# A narrow view has to stand further back to fit the whole map.
	return terrain.relief.world_meters * 1.2 * maxf(1.0, 1.35 * size.y / maxf(size.x, 1.0))


func _jump() -> void:
	_focus = _focus_to
	_distance = _distance_to
	_yaw = _yaw_to
	_pitch = _pitch_to
	_focus_height = _focus_goal()


## Over water, zooming in goes on from the surface down to the bed.
func _focus_goal() -> float:
	return lerpf(terrain.surface_height(_focus, true), terrain.surface_height(_focus), smoothstep(250.0, 900.0, _distance))


## True once the camera is close enough to aim at the bed instead of the surface.
func _aims_through() -> bool:
	return _distance_to < 600.0


func _process(delta: float) -> void:
	landmarks.clock += minf(delta, 0.1)
	herds.clock += minf(delta, 0.1)
	towns.clock += minf(delta, 0.1)
	if terrain.relief == null or not is_visible_in_tree():
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		set_process(false)
		return
	delta = minf(delta, 0.1)
	var turning := _turn_page(delta)
	if directed:
		_finish_frame(true)
		return
	if driving:
		_follow_car(delta)
		_finish_frame(car.moving() or absf(angle_difference(_chase_yaw, car.yaw)) > 0.005)
		return
	var fly := Vector2.ZERO
	for key in _keys:
		if FLY_KEYS.has(key):
			fly += FLY_KEYS[key]
	if fly != Vector2.ZERO:
		var speed := _distance * (2.2 if _keys.has(KEY_SHIFT) else 0.9)
		following = ""
		_focus_to += fly.normalized().rotated(-_yaw) * speed * delta
	if _keys.has(KEY_Q):
		_yaw_to += delta * 1.6
	if _keys.has(KEY_E):
		_yaw_to -= delta * 1.6
	var spot := visitors.spot_of(following) if following else Vector3.INF
	if spot != Vector3.INF:
		_focus_to = Vector2(spot.x, spot.z)
	var half := terrain.relief.world_meters * 0.5
	_focus_to = _focus_to.clampf(-half, half)
	var ease_by := 1.0 - exp(-delta * 14.0)
	_focus = _focus.lerp(_focus_to, ease_by)
	_distance = lerpf(_distance, _distance_to, ease_by)
	_yaw = lerpf(_yaw, _yaw_to, ease_by)
	_pitch = lerpf(_pitch, _pitch_to, ease_by)
	_focus_height = lerpf(_focus_height, _focus_goal() if spot == Vector3.INF else spot.y, 1.0 - exp(-delta * 8.0))
	turning = _turn_page(0.0) or turning
	_place_camera()
	war_map.follow()
	_finish_frame(turning)


## The land goes flat as the war map takes over, so that every place is where the map shows it.
func _turn_page(delta: float) -> bool:
	var turning := war_map.turn_page(distance(), delta)
	var tall := tallness * maxf(1.0 - war_map.flat(), 0.01)
	if war_map.amount > 0.0 or _flattened:
		_flattened = war_map.amount > 0.0
		if terrain.height_scale != tall:
			terrain.height_scale = tall
	return turning


## Says which part of the work gets done in this frame. Outside of cutscenes that is all of it.
func _share_out() -> void:
	var due := directed and Time.get_ticks_msec() >= _next_turn
	if due:
		_next_turn = Time.get_ticks_msec() + TURN_MSEC
		_turn = (_turn + 1) % 2
	herds.may_sort = not directed or due and _turn == 0
	towns.may_sort = not directed or due and _turn == 1
	scenery.may_fill = not due


func _finish_frame(moving: bool) -> void:
	_share_out()
	if _new_parts:
		_new_parts = false
		if sketch and not pixelated:
			smoothen(_viewport, stroke_width(size.x))
	var changed := terrain.refresh()
	if changed:
		for key in ["submerged", "murk", "sketch"]:
			_sky_material.set_shader_parameter(key, terrain.shared(key))
		_ink.material_override.set_shader_parameter("submerged", terrain.submerged)
		_ink.material_override.set_shader_parameter("sea", terrain.show_water and terrain.relief.layer < 0)
		_ink.material_override.set_shader_parameter("height_scale", terrain.height_scale)
	if sketch:
		if changed:
			scenery.follow_terrain()
			_ink.material_override.set_shader_parameter("strength", lerpf(1.0, 0.6, smoothstep(2500.0, 14000.0, distance())))
		changed = scenery.refresh() or changed
	if driving:
		scenery.follow_terrain(car.material)
		scenery.follow_terrain(car.trail.look)
	if changed or visitors.dirty or visitors.moving:
		visitors.refresh(sketch, herds.clock)
	if changed or landmarks.dirty:
		landmarks.refresh(sketch)
		changed = true
	elif landmarks.working or visitors.burning:
		landmarks.refresh(sketch)
	if changed or herds.dirty or herds.moving:
		herds.refresh(sketch)
	moving = fog_sheet.refresh(self) or moving
	towns.ground.still = directed
	if changed or towns.dirty or towns.moving:
		towns.refresh(sketch)
	_still = 0 if changed or moving or landmarks.moving or herds.moving or visitors.moving or towns.moving else _still + 1
	# A few spare frames let the last change reach the screen.
	# Nothing of it can be seen under the war map, so it need not be drawn.
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED if war_map.covers() else SubViewport.UPDATE_ALWAYS
	overlay.queue_redraw()
	if _still > 4 and _keys.is_empty():
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		set_process(false)


func _follow_car(delta: float) -> void:
	var gas := float(_keys.has(KEY_W) or _keys.has(KEY_UP)) - float(_keys.has(KEY_S) or _keys.has(KEY_DOWN))
	var turn := float(_keys.has(KEY_D) or _keys.has(KEY_RIGHT)) - float(_keys.has(KEY_A) or _keys.has(KEY_LEFT))
	# Small steps keep the wheels on the ground at any frame rate.
	var steps := ceili(delta / 0.017)
	for i in steps:
		car.drive(delta / steps, gas, turn, _keys.has(KEY_SHIFT), _keys.has(KEY_SPACE), _keys.has(KEY_C))
	if gas != 0.0 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_look_aside = lerpf(_look_aside, 0.0, 1.0 - exp(-delta * 1.5))
	_chase_yaw = lerp_angle(_chase_yaw, car.yaw - car.slide, 1.0 - exp(-delta * 4.5))
	var turned := _chase_yaw + _look_aside
	var reach := _chase * (1.0 + absf(car.speed) / WGCar.BOOST_SPEED * 0.35)
	var target := car.position + Vector3(0, 3.5, 0)
	var eye := target + Vector3(sin(turned) * cos(_look_up), sin(_look_up), cos(turned) * cos(_look_up)) * reach
	var top := terrain.smooth_height(Vector2(eye.x, eye.z))
	if car.under and car.altitude() < -5.0:
		# Dive along, but never into the bed.
		eye.y = maxf(minf(eye.y, top - 2.5), terrain.surface_height(Vector2(eye.x, eye.z), true) + 2.0)
	else:
		eye.y = maxf(eye.y, top + 3.0)
	camera.transform = Transform3D(Basis(), eye).looking_at(target, Vector3.UP)
	camera.near = 1.0
	camera.far = terrain.relief.world_meters * 8.0
	_focus = Vector2(car.position.x, car.position.z)


## Places the camera for one frame. The view goes on from here when directed ends.
func direct(target: Vector3, away: float, yaw: float, pitch: float, shake := Vector3.ZERO) -> void:
	_focus = Vector2(target.x, target.z)
	_focus_to = _focus
	_focus_height = target.y
	_distance = away
	_distance_to = away
	_yaw = yaw
	_yaw_to = yaw
	_pitch = pitch
	_pitch_to = pitch
	_place_camera()
	camera.position += shake
	wake()


## Where the camera looks now, as { target, away, yaw, pitch }.
func aim() -> Dictionary:
	return {"target": Vector3(_focus.x, _focus_height, _focus.y), "away": _distance, "yaw": _yaw, "pitch": _tilt()}


## Every material that follows the shape of the ground or the light of a cutscene.
func materials() -> Array[ShaderMaterial]:
	var out := terrain.materials()
	out.append_array(landmarks.materials())
	out.append_array(towns.materials())
	out.append_array([herds.material, visitors.material, scenery.material, car.material, _sky_material])
	return out


## For things a cutscene adds to the view.
func stage() -> Node:
	return _viewport


## Cars and cutscenes need the land standing up at once.
func _put_map_away() -> void:
	if war_map.amount > 0.0:
		_pitch = _tilt()
		_pitch_to = _pitch
		war_map.put_away()
		terrain.height_scale = tallness
		_flattened = false


## A map is looked at from above.
func _tilt() -> float:
	return lerpf(_pitch, 1.5, war_map.amount)


func _place_camera() -> void:
	var tilt := _tilt()
	var back := Vector3(sin(_yaw) * cos(tilt), sin(tilt), cos(_yaw) * cos(tilt))
	var target := Vector3(_focus.x, _focus_height, _focus.y)
	var eye := target + back * _distance
	var half := terrain.relief.world_meters * 0.5
	if absf(eye.x) < half and absf(eye.z) < half:
		eye.y = maxf(eye.y, terrain.surface_height(Vector2(eye.x, eye.z), true) + 8.0)
	var t := Transform3D(Basis(), eye).looking_at(target, Vector3.UP)
	# Settle on the target, or the easing would keep the view awake for ever.
	if not camera.transform.is_equal_approx(t):
		camera.transform = t
	camera.near = maxf(_distance * 0.01, 1.0)
	camera.far = terrain.relief.world_meters * 8.0


func _on_input(event: InputEvent) -> void:
	if terrain.relief == null or directed:
		return
	if event is InputEventKey:
		if event.keycode == KEY_ESCAPE and driving:
			if event.pressed:
				stop_driving()
		elif driving and CAR_KEYS.has(event.keycode):
			if event.pressed and not event.echo:
				car.switch_to(CAR_KEYS[event.keycode])
		elif event.keycode == KEY_HOME:
			if event.pressed:
				show_all()
		elif FLY_KEYS.has(event.keycode) or event.keycode in [KEY_Q, KEY_E, KEY_SHIFT, KEY_SPACE] or (driving and event.keycode == KEY_C):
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
			if driving:
				_chase = clampf(_chase * pow(0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.88, turns), 18.0, 140.0)
				wake()
			else:
				_zoom_by(pow(0.84 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.84, turns), event.position)
			overlay.accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT and event.double_click and not driving and not editing and not aiming:
			var p := _pick(event.position)
			if p != Vector3.INF:
				look_at_cell(terrain.to_cell(p), _distance_to * 0.35)
	elif event is InputEventMouseMotion and driving:
		if event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_LEFT):
			_look_aside = wrapf(_look_aside - event.relative.x * 0.006, -PI, PI)
			_look_up = clampf(_look_up + event.relative.y * 0.004, 0.06, 1.3)
			wake()
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_yaw_to -= event.relative.x * 0.006
			_pitch_to = clampf(_pitch_to + event.relative.y * 0.005, 0.12, 1.5)
			wake()
		elif event.button_mask & (MOUSE_BUTTON_MASK_MIDDLE | (0 if editing or aiming else MOUSE_BUTTON_MASK_LEFT)):
			_drag(event.position - event.relative, event.position)
			wake()
		else:
			var p := _pick(event.position)
			hovered.emit(Vector2i(terrain.to_cell(p).floor()) if p != Vector3.INF else Vector2i(-1, -1))


## The place on the ground under a screen position, in cells and looking through water. Vector2.INF if
## it is off the map.
func cell_under(at: Vector2) -> Vector2:
	var s := at / _holder.stretch_shrink
	var p := terrain.pick(camera.project_ray_origin(s), camera.project_ray_normal(s), true)
	return terrain.to_cell(p) if p != Vector3.INF else Vector2.INF


func _pick(at: Vector2) -> Vector3:
	return terrain.pick(camera.project_ray_origin(at / _holder.stretch_shrink), camera.project_ray_normal(at / _holder.stretch_shrink), _aims_through())


func _zoom_by(factor: float, at: Vector2) -> void:
	var next := clampf(_distance_to * factor, NEAREST, _farthest())
	var p := _pick(at)
	if p != Vector3.INF and following == "":
		# Keep the point under the cursor in place.
		_focus_to = Vector2(p.x, p.z) + (_focus_to - Vector2(p.x, p.z)) * (next / _distance_to)
	_distance_to = next
	wake()


## Moves the ground with the cursor, as if holding it.
func _drag(from: Vector2, to: Vector2) -> void:
	following = ""
	from /= _holder.stretch_shrink
	to /= _holder.stretch_shrink
	var plane := Plane(Vector3.UP, _focus_height)
	var a: Variant = plane.intersects_ray(camera.project_ray_origin(from), camera.project_ray_normal(from))
	var b: Variant = plane.intersects_ray(camera.project_ray_origin(to), camera.project_ray_normal(to))
	if a == null or b == null:
		return
	var move := Vector2(a.x - b.x, a.z - b.z)
	_focus_to += move.limit_length(_distance * 0.5)
