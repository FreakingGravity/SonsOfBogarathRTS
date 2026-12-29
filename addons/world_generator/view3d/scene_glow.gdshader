shader_type spatial;
// Light that spills from a cutscene, in dithered steps. Its strength is the alpha of its colour.
render_mode unshaded, blend_add, depth_draw_never, world_vertex_coords, cull_disabled, fog_disabled;

#include "scene_fx.gdshaderinc"

void vertex() {
	vec2 side;
	vec3 now;
	VERTEX = sheet(MODEL_MATRIX, INSTANCE_CUSTOM, UV, CAMERA_POSITION_WORLD, INV_VIEW_MATRIX, side, now);
	face = side;
	state = now;
	// A little closer, so the ground does not cut it.
	VERTEX = mix(VERTEX, CAMERA_POSITION_WORLD, 0.06);
}

void fragment() {
	float a = pow(max(1.0 - length(face), 0.0), 1.7) * COLOR.a * (1.0 - state.z * state.z);
	ALBEDO = colour_out(pow(COLOR.rgb, vec3(2.2)) * (smooth_ink > 0.0 ? a : floor(a * 7.0 + bayer(FRAGCOORD.xy)) / 7.0), OUTPUT_IS_SRGB);
}
