class_name WGShadyGuyStand
extends SubViewport
## The Shady Guy on a stage of his own, for the cellar of the lobby. He is the model of the Small Farm game,
## without the hat he only wears over there, with its painted look (menu/shady_guy.gdshader). Draw its texture where he stands.

const MODEL := preload("res://addons/world_generator/menu/shady_guy.res")
const PAINT := preload("res://addons/world_generator/menu/shady_guy.gdshader")
## Where his only eye sits in the model.
const EYE := Vector3(-3.0, 50.4, 11.0)
## The part of him that the picture shows, from his belt to above the cap, in units of the model.
const TALL := 58.0
const MIDDLE := 48.0
const AWAY := 250.0

## Where he looks, from (-1, -1) to (1, 1).
var look := Vector2.ZERO

var _pixels := Vector2i.ZERO
var _guy := MeshInstance3D.new()
var _camera := Camera3D.new()


## [param pixels] is the size with large pixels. A smooth picture has more.
func _init(pixels := Vector2i(200, 160)) -> void:
	own_world_3d = true
	transparent_bg = true
	_pixels = pixels
	add_to_group(WGView3D.GROUP)
	render_target_update_mode = UPDATE_ALWAYS
	process_mode = PROCESS_MODE_ALWAYS
	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	_guy.mesh = MODEL
	_guy.material_override = paint
	add_child(_guy)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 400.0
	sun.basis = Basis.looking_at(Vector3(62, -62, -50))
	add_child(sun)
	_camera.fov = rad_to_deg(2.0 * atan(TALL * 0.5 / AWAY))
	_camera.near = 50.0
	_camera.far = 500.0
	_camera.position = Vector3(0, MIDDLE, AWAY)
	add_child(_camera)
	var sheet := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	sheet.mesh = quad
	sheet.extra_cull_margin = 16384.0
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://addons/world_generator/view3d/ink.gdshader")
	ink.render_priority = 100
	sheet.material_override = ink
	sheet.position = Vector3(0, 0, -100)
	_camera.add_child(sheet)
	refit()


## Large pixels, or a smooth picture, see WGView3D.pixelated.
func refit() -> void:
	size = _pixels if WGView3D.pixelated else _pixels * 4
	msaa_3d = Viewport.MSAA_DISABLED if WGView3D.pixelated else Viewport.MSAA_4X
	WGView3D.smoothen(self, 0.0 if WGView3D.pixelated else 2.0)


func set_room(light: Color) -> void:
	_guy.material_override.set_shader_parameter("room", Vector3(light.r, light.g, light.b))


## Where his eye is in the picture, from (0, 0) to (1, 1).
func eye() -> Vector2:
	var at := _guy.basis * EYE - _camera.position
	var half := TALL * 0.5 * -at.z / AWAY
	return Vector2(0.5 + at.x / half * 0.5 * size.y / size.x, 0.5 - at.y / half * 0.5)


func _process(_delta: float) -> void:
	_guy.basis = Basis.from_euler(Vector3(look.y * 0.10, 0.12 + look.x * 0.45, 0.0))
