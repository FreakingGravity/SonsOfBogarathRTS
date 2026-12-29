shader_type spatial;
// Soft light around bogarite, in dithered steps so it still looks like pixels.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, world_vertex_coords;

uniform sampler2D shape_map : filter_linear, repeat_disable;
uniform float world_size = 16384.0;
uniform float cells = 1024.0;
uniform float height_scale = 2.0;

#include "sketch.gdshaderinc"

varying vec2 across;
varying flat float strength;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float r = length(MODEL_MATRIX[0].xyz);
	vec2 foot = ground_shape(shape_map, (origin.xz - INSTANCE_CUSTOM.xy) / world_size + 0.5, cells);
	origin.y += foot.r * height_scale;
	strength = INSTANCE_CUSTOM.z;
	across = UV * 2.0 - 1.0;
	// Faces the camera, and stands a little closer so the ground does not cut it.
	vec3 way = normalize(CAMERA_POSITION_WORLD - origin);
	VERTEX = origin + way * r * 0.55 + (INV_VIEW_MATRIX[0].xyz * across.x - INV_VIEW_MATRIX[1].xyz * across.y) * r;
}

void fragment() {
	float a = pow(max(1.0 - length(across), 0.0), 1.8) * strength;
	vec2 cell = mod(floor(FRAGCOORD.xy), 2.0);
	float grid = (cell.x * 2.0 + abs(cell.x - cell.y) + 0.5) / 4.0 - 0.5;
	ALBEDO = colour_out(pow(COLOR.rgb, vec3(2.2)), OUTPUT_IS_SRGB) * (smooth_ink > 0.0 ? a : max(floor(a * 7.0 + 0.5 + grid) / 7.0, 0.0));
}
