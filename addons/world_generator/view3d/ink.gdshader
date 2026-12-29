shader_type spatial;
// Draws over the finished picture: a thin ink line around every shape, found from depth.
render_mode unshaded, depth_test_disabled, depth_draw_never, fog_disabled, cull_disabled;

#include "sketch.gdshaderinc"

uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 ink : source_color = vec3(0.19, 0.12, 0.08);
// Weaker from far away, so the whole map stays calm.
uniform float strength = 1.0;
uniform float height_scale = 2.0;
// Lines drown with whatever they surround: below sea level, or all around a diving camera.
uniform bool sea = false;
uniform bool submerged = false;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

vec4 place(vec2 uv, mat4 unproject) {
	float z = texture(depth_map, uv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return unproject * vec4(uv * 2.0 - 1.0, z * 2.0 - 1.0, 1.0);
#else
	return unproject * vec4(uv * 2.0 - 1.0, z, 1.0);
#endif
}

// One over the distance. Flat surfaces change evenly in this measure, so only real edges stand out.
float closeness(vec2 uv, mat4 unproject) {
	vec4 p = place(uv, unproject);
	return p.w / max(-p.z, 0.00001);
}

void fragment() {
	vec2 px = max(smooth_ink * 0.75, 1.0) / VIEWPORT_SIZE;
	float c = closeness(SCREEN_UV, INV_PROJECTION_MATRIX);
	float left = closeness(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float right = closeness(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float up = closeness(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float down = closeness(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float x = left + right - 2.0 * c;
	float y = up + down - 2.0 * c;
	float near = max(c, 0.0000001);
	// Outside a shape the neighbour is closer. Inside, a ridge or crease only gets a faint line.
	float outline = smoothstep(0.035, 0.10, max(x, y) / near);
	float crease = smoothstep(0.03, 0.12, max(-x, -y) / near) * 0.25;
	float amount = max(outline * 0.81, crease) * strength;
	// No line where the open sea ends at the horizon.
	amount *= smoothstep(1.0 / 38000.0, 1.0 / 32000.0, max(max(c, max(left, right)), max(up, down)));
	if (submerged) {
		amount *= exp(-1.0 / (max(max(c, max(left, right)), max(up, down)) * DIVE_CLEAR));
	} else if (sea) {
		vec4 p = place(SCREEN_UV, INV_PROJECTION_MATRIX);
		vec3 spot = p.xyz / max(p.w, 0.0000001);
		vec3 world = (INV_VIEW_MATRIX * vec4(spot, 1.0)).xyz;
		float down_way = (CAMERA_POSITION_WORLD.y - world.y) / max(length(spot), 0.001);
		amount *= exp(min(world.y, 0.0) / height_scale / max(down_way, 0.3) / (clearness(length(spot)) * 0.65));
	}
	ALBEDO = colour_out(colour_in(ink, OUTPUT_IS_SRGB), OUTPUT_IS_SRGB);
	ALPHA = amount;
}
