@tool
class_name WGFog3D
extends MeshInstance3D
## Draws what WGFog knows over the picture of a WGView3D, and looks around while the view is awake.

## Seconds between two looks, and how long the picture takes to follow.
const EVERY := 0.5
const EASE := 0.45
## How thick the mist is while a player chooses the place for a world card.
const THIN := 0.7

var fog: WGFog:
	set(f):
		fog = f
		_layer = -9
## How much of the fog shows, from 0 to 1.
var amount := 0.0

var _look := ShaderMaterial.new()
var _layer := -9
var _wait := 0.0
var _turn := 1.0
var _last := 0
var _learned := -1
## What was known and seen a moment ago, and now.
var _known: Array[Texture2D] = [null, null]
var _sight: Array[Texture2D] = [null, null]


func _init() -> void:
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2, 2)
	mesh = sheet
	extra_cull_margin = 16384.0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	position = Vector3(0, 0, -2)
	_look.shader = preload("res://addons/world_generator/view3d/fog.gdshader")
	# After the ink and the crystals.
	_look.render_priority = 110
	material_override = _look
	visible = false


## Returns whether it is still changing.
func refresh(view: WGView3D) -> bool:
	var now := Time.get_ticks_msec()
	var delta := minf((now - _last) / 1000.0, 0.1)
	_last = now
	if fog == null or not fog.exists() or view.terrain.relief == null:
		amount = 0.0
		visible = false
		return false
	if fog.enabled:
		_look_around(view, delta)
	var aim: Variant = view.terrain.shared("aim_zone")
	var goal := 0.0 if not fog.enabled or view.directed else (THIN if aim is Vector4 and aim.w > 0.5 else 1.0)
	amount = move_toward(amount, goal, delta * 2.5)
	_turn = minf(_turn + delta / EASE, 1.0)
	visible = amount > 0.0
	if visible:
		_look.set_shader_parameter("amount", amount)
		_look.set_shader_parameter("turn", _turn)
		_look.set_shader_parameter("drift", view.towns.clock)
		_look.set_shader_parameter("sketch", view.sketch)
		_look.set_shader_parameter("brush", view.terrain.shared("brush"))
		_look.set_shader_parameter("world_size", view.terrain.relief.world_meters)
		_look.set_shader_parameter("underground", _layer >= 0)
		_look.set_shader_parameter("sea", _layer < 0 and view.terrain.show_water)
	return amount != goal or visible and _turn < 1.0


func _look_around(view: WGView3D, delta: float) -> void:
	_wait -= delta
	var layer := view.terrain.relief.layer
	if _wait > 0.0 and layer == _layer:
		return
	_wait = EVERY
	var changed := fog.look()
	if layer != _layer:
		_layer = layer
		_take()
		_take()
		_turn = 1.0
	elif changed:
		_take()
		_turn = 0.0
	else:
		return
	view.towns.dirty = true
	view.visitors.dirty = true
	if fog.learned != _learned:
		_learned = fog.learned
		view.landmarks.dirty = true


func _take() -> void:
	var maps := fog.maps(_layer)
	for i in 2:
		var pair := _known if i == 0 else _sight
		pair[0] = pair[1]
		pair[1] = ImageTexture.create_from_image(Image.create_from_data(fog.side, fog.side, false, Image.FORMAT_R8, maps[i]))
	for at in 2:
		_look.set_shader_parameter(["known_from", "known_to"][at], _known[at])
		_look.set_shader_parameter(["sight_from", "sight_to"][at], _sight[at])


## Hands the same pictures to the war map.
func share(with: ShaderMaterial) -> void:
	with.set_shader_parameter("fog_amount", amount if _layer < 0 else 0.0)
	if amount > 0.0:
		with.set_shader_parameter("known_from", _known[0])
		with.set_shader_parameter("known_to", _known[1])
		with.set_shader_parameter("fog_turn", _turn)
