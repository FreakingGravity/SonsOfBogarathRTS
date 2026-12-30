@tool
class_name WGTerrain3D
extends MultiMeshInstance3D
## Draws a whole world in one draw call. The map is split into square patches, small near the
## camera and large far away, and the graphics card lifts every patch from the height texture.
## Patches blend into the next size before they switch, so there are no cracks or jumps.
##
## The world is centred on the origin. Works in a game too: set relief and camera.

const SHADER := preload("res://addons/world_generator/view3d/terrain.gdshader")
## Quads along one side of a patch.
const PATCH := 64
const LEVELS := 7
## A patch splits when the camera is closer than this many times its width.
const SPLIT := 2.5

var camera: Camera3D
var height_scale := 2.0:
	set(v):
		height_scale = v
		_moved = true
var show_water := true:
	set(v):
		show_water = v
		_material.set_shader_parameter("show_water", v)
		_show_water_parts()
		_moved = true
## As many as the shader takes.
const COVERS := 48
## One for each of WGDefense.COVERS.
const COVER_COLORS: Array[Color] = [Color("#f2643a"), Color("#52b9f0"), Color("#fbe88a")]
var relief: WGRelief: set = _set_relief
var patch_count := 0
var _shape_map: ImageTexture
var _light_map: ImageTexture
var _color_map: ImageTexture
var _swapping := false
## The patches in view, as (level, column, row).
var patches: Array[Vector3i] = []
## The Sons of Bogarath look: pencil shading, warm light and stronger ink.
var sketch := false:
	set(v):
		sketch = v
		_share("sketch", v)
		_moved = true
## Colour of the far distance on the surface.
var haze := Color("#b8c7c2"):
	set(v):
		haze = v
		_share("haze", v)
		_moved = true

## True while the camera is under water.
var submerged := false

var _material := ShaderMaterial.new()
var _far_sea := MeshInstance3D.new()
## Draws the water surface, on the patches that hold any.
var _water := MultiMeshInstance3D.new()
var _water_material := ShaderMaterial.new()
var _wet_rows := PackedFloat32Array()
var _wet_count := 0
var _overlaid := false
var _moved := true
var _last_view := Transform3D()
var _last_aspect := 0.0
var _rows := PackedFloat32Array()
var _planes: Array[Plane] = []
var _eye := Vector3.ZERO


func _init() -> void:
	_material.shader = SHADER
	_water_material.shader = preload("res://addons/world_generator/view3d/water.gdshader")
	var picture := _brush_texture()
	_material.set_shader_parameter("brush", picture)
	_water_material.set_shader_parameter("brush", picture)
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _patch_mesh()
	var sea := ShaderMaterial.new()
	sea.shader = preload("res://addons/world_generator/view3d/far_sea.gdshader")
	_far_sea.mesh = _frame_mesh()
	_far_sea.material_override = sea
	_far_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_far_sea)
	_water.multimesh = MultiMesh.new()
	_water.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_water.multimesh.use_custom_data = true
	_water.multimesh.mesh = multimesh.mesh
	_water.material_override = _water_material
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_water)


func _set_relief(r: WGRelief) -> void:
	relief = r
	visible = r != null
	if r == null or _swapping:
		return
	_shape_map = ImageTexture.create_from_image(r.shape)
	_light_map = ImageTexture.create_from_image(r.light)
	_color_map = ImageTexture.create_from_image(r.color)
	_share("shape_map", _shape_map)
	_material.set_shader_parameter("light_map", _light_map)
	_share("color_map", _color_map)
	show_live_area(Rect2i())
	_share("world_size", r.world_meters)
	_share("cells", float(r.size))
	_share("underground", r.layer >= 0)
	var s := r.world_meters
	_show_water_parts()
	custom_aabb = AABB(Vector3(-s, -s, -s), Vector3(s, s, s) * 2.0)
	_water.custom_aabb = custom_aabb
	_moved = true


## Swaps in a relief of the same layer and size whose pictures changed.
func replace_relief(r: WGRelief, heights := true, lights := true, colors := true) -> void:
	if relief == null or r.size != relief.size or r.layer != relief.layer:
		relief = r
		return
	_swapping = true
	relief = r
	_swapping = false
	if heights:
		_shape_map.update(r.shape)
	if lights:
		_light_map.update(r.light)
	if colors:
		_color_map.update(r.color)
	_moved = true


## The cells whose baked light is out of date.
func show_live_area(cells: Rect2i) -> void:
	var n := float(relief.size)
	_material.set_shader_parameter("live_area", Vector4(cells.position.x / n, cells.position.y / n, cells.end.x / n, cells.end.y / n)
			if cells.has_area() else Vector4.ONE * 2.0)
	_moved = true


## Shows where towns have worn the ground bare. See WGTownGround.
func show_bare(pictures: Texture2DArray, spots: PackedVector4Array) -> void:
	var some := spots.duplicate()
	some.resize(WGTownGround.MOST)
	_material.set_shader_parameter("bare", pictures)
	_material.set_shader_parameter("bare_spots", some)
	_material.set_shader_parameter("bare_count", spots.size() if pictures else 0)
	_moved = true


## Draws a ring on the ground. The radius is in cells, 0 hides it.
func show_ring(cell: Vector2, radius: float) -> void:
	var side := relief.world_meters if relief else 1.0
	var n := relief.size if relief else 1
	var p := (cell / n - Vector2(0.5, 0.5)) * side
	_material.set_shader_parameter("ring", Vector3(p.x, p.y, radius * side / n))
	_moved = true


## Draws what towers cover, see WGDefense.cover(). An empty list takes it away.
func show_cover(some: Array) -> void:
	var out := PackedVector4Array()
	if relief:
		for c: Dictionary in some.slice(0, COVERS):
			var p: Vector2 = (c.at / relief.size - Vector2(0.5, 0.5)) * relief.world_meters
			out.append(Vector4(p.x, p.y, c.reach, WGDefense.COVERS.find(c.what) + (0 if c.ready else 4)))
	var count := out.size()
	out.resize(COVERS)
	_material.set_shader_parameter("covers", out)
	_material.set_shader_parameter("cover_colors", PackedVector3Array(COVER_COLORS.map(func(c): return Vector3(c.r, c.g, c.b))))
	_material.set_shader_parameter("cover_count", count)
	_moved = true


## Draws the area of a card that waits for its place. cell INF shows only where it may go, and an empty
## play takes all of it away. allowed is a picture of the map, white where the card may go.
func show_zone(play: Dictionary, cell := Vector2.INF, color := Color.WHITE, allowed: Texture2D = null) -> void:
	var zone := Vector4.ZERO
	if not play.is_empty():
		zone.w = 1.0
		if cell != Vector2.INF:
			var p := (cell / relief.size - Vector2(0.5, 0.5)) * relief.world_meters
			zone = Vector4(p.x, p.y, WGEffects.reach(play), 1.0)
		_share("aim_grown", play.radius * WGEffects.widest(play) if WGEffects.grown(play) < 1.0 else 0.0)
		_share("aim_line", WGEffects.rift_way(play))
		_share("aim_color", color)
		_share("aim_map", allowed)
	_share("aim_zone", zone)
	_moved = true


## Shows a flat map picture on the terrain instead of the painted ground. Null goes back.
func set_overlay(picture: Texture2D) -> void:
	_material.set_shader_parameter("overlay", picture)
	_material.set_shader_parameter("use_overlay", picture != null)
	_overlaid = picture != null
	_show_water_parts()


func _show_water_parts() -> void:
	_water.visible = show_water and not _overlaid
	_far_sea.visible = show_water and relief != null and relief.layer < 0


func materials() -> Array[ShaderMaterial]:
	return [_material, _water_material, _far_sea.material_override]


## Sets a value in every shader that draws the map.
func _share(key: String, value: Variant) -> void:
	for m: ShaderMaterial in [_material, _water_material, _far_sea.material_override]:
		m.set_shader_parameter(key, value)


## A place on the surface, or on the bed below the water if through is true.
func to_world(cell: Vector2, through := false) -> Vector3:
	var p := (cell / relief.size - Vector2(0.5, 0.5)) * relief.world_meters
	return Vector3(p.x, surface_height(p, through), p.y)


func to_cell(at: Vector3) -> Vector2:
	return (Vector2(at.x, at.z) / relief.world_meters + Vector2(0.5, 0.5)) * relief.size


## Height of the visible surface at a world position, with the height scale applied.
func surface_height(at: Vector2, through := false) -> float:
	var c := (at / relief.world_meters + Vector2(0.5, 0.5)) * relief.size
	return (relief.top_at(c.x, c.y) if show_water and not through else relief.ground_at(c.x, c.y)) * height_scale


## The same height as the drawn ground, which is smoother than surface_height. For things that
## stand or drive on it.
func smooth_height(at: Vector2) -> float:
	var c := (at / relief.world_meters + Vector2(0.5, 0.5)) * relief.size
	return relief.smooth_top_at(c.x, c.y, show_water) * height_scale


## The camera's place along the map, with its height above the ground in y.
func eye() -> Vector3:
	return _eye


## A setting of the terrain shader, for other things drawn on the same ground.
func shared(key: String) -> Variant:
	return _material.get_shader_parameter(key)


## Where a ray first meets the terrain, or Vector3.INF if it misses the map. Through looks past water.
func pick(from: Vector3, way: Vector3, through := false) -> Vector3:
	var half := relief.world_meters * 0.5
	var b: Vector2 = relief.bounds[-1][0] * height_scale
	var box := AABB(Vector3(-half, b.x - 1.0, -half), Vector3(half * 2.0, b.y - b.x + 2.0, half * 2.0))
	var start := from
	if not box.has_point(from):
		var hit: Variant = box.intersects_ray(from, way)
		if hit == null:
			return Vector3.INF
		start = hit
	var t := 0.0
	var step := 4.0
	while t < half * 4.0:
		var p := start + way * t
		if absf(p.x) > half + 1.0 or absf(p.z) > half + 1.0 or p.y < box.position.y - 1.0:
			return Vector3.INF
		var gap := p.y - surface_height(Vector2(p.x, p.z), through)
		if gap <= 0.0:
			# Narrow it down between the last two samples.
			var low := maxf(t - step, 0.0)
			var high := t
			for i in 12:
				var mid := (low + high) * 0.5
				var q := start + way * mid
				if q.y > surface_height(Vector2(q.x, q.z), through):
					low = mid
				else:
					high = mid
			return start + way * high
		step = clampf(gap * 0.4, 2.0, 200.0)
		t += step
	return Vector3.INF


## Rebuilds the list of patches if the view changed. Returns whether it did.
func refresh() -> bool:
	if relief == null or camera == null or not camera.is_inside_tree():
		return false
	var view := camera.get_camera_transform()
	var area := camera.get_viewport().get_visible_rect().size
	var aspect := area.x / maxf(area.y, 1.0)
	if not _moved and view == _last_view and aspect == _last_aspect:
		return false
	_moved = false
	_last_view = view
	_last_aspect = aspect
	_planes = camera.get_frustum()
	var under := Vector2(view.origin.x, view.origin.z)
	var half := relief.world_meters * 0.5
	var top := smooth_height(under.clampf(-half, half))
	# Detail depends on distance along the map and height above whatever is below the camera.
	var above := view.origin.y - top
	_dive(-above / height_scale if show_water and not _overlaid else -1.0)
	if submerged:
		above = minf(-above, view.origin.y - surface_height(under.clampf(-half, half), true))
	_eye = Vector3(under.x, maxf(above, 0.0), under.y)
	_rows.clear()
	patch_count = 0
	patches.clear()
	_wet_rows.clear()
	_wet_count = 0
	_visit(LEVELS - 1, 0, 0)
	if multimesh.instance_count < patch_count:
		multimesh.instance_count = patch_count + 64
	multimesh.visible_instance_count = patch_count
	if patch_count > 0:
		_rows.resize(multimesh.instance_count * 16)
		multimesh.buffer = _rows
	if _water.multimesh.instance_count < _wet_count:
		_water.multimesh.instance_count = _wet_count + 64
	_water.multimesh.visible_instance_count = _wet_count
	if _wet_count > 0:
		_wet_rows.resize(_water.multimesh.instance_count * 16)
		_water.multimesh.buffer = _wet_rows
	_share("eye", _eye)
	_share("height_scale", height_scale)
	_share("eye_height", _eye.y)
	_far_sea.scale = Vector3(relief.world_meters, height_scale, relief.world_meters)
	return true


## Switches every shader between the view from above and the view under water.
func _dive(depth: float) -> void:
	submerged = depth > 0.0
	_share("submerged", submerged)
	if submerged:
		# The deeper, the darker.
		var c := Vector3(0.070, 0.255, 0.31).lerp(Vector3(0.016, 0.070, 0.125), 1.0 - exp(-depth / 75.0))
		_share("murk", c * (Vector3(1.0, 0.90, 0.72) if sketch else Vector3(0.83, 0.83, 0.83)))


func _visit(level: int, tx: int, ty: int) -> void:
	var across := 1 << (LEVELS - 1 - level)
	var s := relief.world_meters / across
	var x := tx * s - relief.world_meters * 0.5
	var z := ty * s - relief.world_meters * 0.5
	var b := relief.bounds[level][ty * across + tx] * height_scale
	for plane in _planes:
		# The corner furthest inside this plane. Frustum planes point outward.
		var corner := Vector3(x if plane.normal.x > 0.0 else x + s,
				b.x if plane.normal.y > 0.0 else b.y, z if plane.normal.z > 0.0 else z + s)
		if plane.is_point_over(corner):
			return
	var dx := maxf(maxf(x - _eye.x, _eye.x - x - s), 0.0)
	var dz := maxf(maxf(z - _eye.z, _eye.z - z - s), 0.0)
	if level > 0 and Vector3(dx, _eye.y, dz).length() < SPLIT * s:
		for i in 4:
			_visit(level - 1, tx * 2 + (i & 1), ty * 2 + (i >> 1))
		return
	patch_count += 1
	patches.append(Vector3i(level, tx, ty))
	var row := [s, 0.0, 0.0, x, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, s, z,
		s, 0.0 if level == LEVELS - 1 else 1.0, 0.0, 0.0]
	_rows.append_array(row)
	if relief.wet[level][ty * across + tx]:
		_wet_rows.append_array(row)
		_wet_count += 1


func _patch_mesh() -> ArrayMesh:
	var points := PackedVector3Array()
	var order := PackedInt32Array()
	for y in PATCH + 1:
		for x in PATCH + 1:
			points.append(Vector3(float(x) / PATCH, 0.0, float(y) / PATCH))
	for y in PATCH:
		for x in PATCH:
			var i := y * (PATCH + 1) + x
			order.append_array([i, i + 1, i + PATCH + 1, i + 1, i + PATCH + 2, i + PATCH + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A flat frame around a 1 x 1 map, five times as wide, with a wall that hangs down at the map edge.
func _frame_mesh() -> ArrayMesh:
	var points := PackedVector3Array()
	for r: float in [0.5, 5.0]:
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			points.append(Vector3(corner.x * r, 0.0, corner.y * r))
	for i in 4:
		points.append(points[i] + Vector3(0, -2000, 0))
	var order := PackedInt32Array()
	for i in 4:
		var j := (i + 1) % 4
		order.append_array([i, i + 4, j + 4, i, j + 4, j])
		order.append_array([i, j, i + 8, j, j + 8, i + 8])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Soft blotches in red and fine grain in green, used for brush strokes.
func _brush_texture() -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.02
	noise.fractal_octaves = 4
	var soft := noise.get_seamless_image(256, 256)
	noise.frequency = 0.11
	noise.fractal_octaves = 3
	var fine := noise.get_seamless_image(256, 256)
	var a := soft.get_data()
	var b := fine.get_data()
	var both := PackedByteArray()
	both.resize(a.size() * 2)
	for i in a.size():
		both[i * 2] = a[i]
		both[i * 2 + 1] = b[i]
	var picture := Image.create_from_data(256, 256, false, Image.FORMAT_RG8, both)
	picture.generate_mipmaps()
	return ImageTexture.create_from_image(picture)
