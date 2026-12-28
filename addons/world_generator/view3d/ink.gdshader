shader_type spatial;
// Draws over the finished picture: a one-pixel ink line around every shape, found from depth.
render_mode unshaded, depth_test_disabled, depth_draw_never, fog_disabled, cull_disabled;

#include "sketch.gdshaderinc"

uniform sampler2D picture : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 ink : source_color = vec3(0.19, 0.12, 0.08);
// Weaker from far away, so the whole map stays calm.
uniform float strength = 1.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

// One over the distance. Flat surfaces change evenly in this measure, so only real edges stand out.
float closeness(vec2 uv, mat4 unproject) {
	float z = texture(depth_map, uv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 p = unproject * vec4(uv * 2.0 - 1.0, z * 2.0 - 1.0, 1.0);
#else
	vec4 p = unproject * vec4(uv * 2.0 - 1.0, z, 1.0);
#endif
	return p.w / max(-p.z, 0.00001);
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float c = closeness(SCREEN_UV, INV_PROJECTION_MATRIX);
	float x = closeness(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX) + closeness(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX) - 2.0 * c;
	float y = closeness(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX) + closeness(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX) - 2.0 * c;
	float near = max(c, 0.0000001);
	// Outside a shape the neighbour is closer. Inside, a ridge or crease only gets a faint line.
	float outline = smoothstep(0.035, 0.10, max(x, y) / near);
	float crease = smoothstep(0.03, 0.12, max(-x, -y) / near) * 0.25;
	vec3 seen = colour_in(texture(picture, SCREEN_UV).rgb, OUTPUT_IS_SRGB);
	vec3 line = colour_in(ink, OUTPUT_IS_SRGB);
	vec3 result = mix(seen, line + seen * 0.12, max(outline * 0.92, crease) * strength);
	// Only a trace of dither, enough to look like pixels.
	vec2 cell = mod(floor(FRAGCOORD.xy), 2.0);
	float grid = (cell.x * 2.0 + abs(cell.x - cell.y) * 1.0 + 0.5) / 4.0 - 0.5;
	vec3 stored = pow(max(result, vec3(0.0)), vec3(1.0 / 2.2));
	stored = floor(stored * 28.0 + 0.5 + grid * 0.3) / 28.0;
	ALBEDO = colour_out(pow(stored, vec3(2.2)), OUTPUT_IS_SRGB);
}
