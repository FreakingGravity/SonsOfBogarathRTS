shader_type spatial;
// Lies over the finished picture. Land that was never seen is under thick mist, and land that nobody watches now is
// in the shade. Both are found from the depth of the picture, so plants, towns and water need to know nothing of it.
render_mode unshaded, depth_test_disabled, depth_draw_never, fog_disabled, cull_disabled;

#include "sketch.gdshaderinc"

uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
// What was seen at some time and what is seen now, a moment ago and next, and how far it is from one to the other.
uniform sampler2D known_from : filter_linear, repeat_disable;
uniform sampler2D known_to : filter_linear, repeat_disable;
uniform sampler2D sight_from : filter_linear, repeat_disable;
uniform sampler2D sight_to : filter_linear, repeat_disable;
uniform float turn = 1.0;
uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
uniform float world_size = 16384.0;
// 0 takes the fog away.
uniform float amount = 1.0;
// There is open water at height 0.
uniform bool sea = false;
uniform bool underground = false;
uniform bool sketch = false;
uniform float drift = 0.0;
uniform vec3 mist : source_color = vec3(0.91, 0.83, 0.66);
uniform vec3 mist_shade : source_color = vec3(0.78, 0.69, 0.52);
uniform vec3 cave_mist : source_color = vec3(0.075, 0.075, 0.085);
uniform vec3 shade : source_color = vec3(0.13, 0.10, 0.14);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float z = texture(depth_map, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z * 2.0 - 1.0, 1.0);
#else
	vec4 p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
#endif
	vec3 world = (INV_VIEW_MATRIX * vec4(p.xyz / max(p.w, 0.0000001), 1.0)).xyz;
	vec3 way = world - CAMERA_POSITION_WORLD;
	if (z <= 0.0 && (way.y >= 0.0 || underground)) {
		// The sky.
		discard;
	}
	if (sea && world.y < 0.0 && CAMERA_POSITION_WORLD.y > 0.0) {
		// The picture has the depth of the bed. The mist lies on the water.
		world = CAMERA_POSITION_WORLD + way * (CAMERA_POSITION_WORLD.y / (CAMERA_POSITION_WORLD.y - world.y));
	}
	vec2 soft = textureLod(brush, world.xz / 1900.0 + drift * 0.0011, 0.0).rg;
	vec2 mid = textureLod(brush, world.xz / 520.0 - drift * 0.0023, 0.0).rg;
	vec2 uv = world.xz / world_size + 0.5 + (vec2(mid.r, soft.r) - 0.5) * 190.0 / world_size;
	float known = mix(texture(known_from, uv).r, texture(known_to, uv).r, turn);
	float sight = mix(texture(sight_from, uv).r, texture(sight_to, uv).r, turn);
	float hidden = 1.0 - smoothstep(0.12, 0.62, known);
	float dim = (1.0 - smoothstep(0.10, 0.60, sight)) * (underground ? 0.55 : 0.44);

	// The mist has soft folds. They lie on a level plane, or they would give away the hills below.
	vec2 level_at = CAMERA_POSITION_WORLD.xz + way.xz * min(abs(CAMERA_POSITION_WORLD.y / min(way.y, -0.001)), 60000.0 / max(length(way.xz), 0.001));
	float folds = texture(brush, level_at / 5200.0 + drift * 0.0008).r * 0.65 + texture(brush, level_at / 2100.0 - drift * 0.0013).r * 0.35;
	float fold = smoothstep(0.22, 0.80, mix(folds, 0.55, smoothstep(6000.0, 20000.0, length(level_at - CAMERA_POSITION_WORLD.xz))));
	vec3 cloud = underground ? cave_mist * (0.7 + 0.5 * fold) : mix(mist_shade, mist, fold);
	if (sketch && !underground) {
		// Pencil strokes where the mist begins.
		float line = stroke(drawn_at(FRAGCOORD.xy), mid.g);
		float rim = hidden * (1.0 - hidden) * 4.0;
		cloud *= 1.0 - 0.22 * rim * (1.0 - smoothstep(0.2, 0.5, line));
	}
	float cover = hidden + (1.0 - hidden) * dim;
	vec3 c = (colour_in(cloud, OUTPUT_IS_SRGB) * hidden + colour_in(shade, OUTPUT_IS_SRGB) * (1.0 - hidden) * dim) / max(cover, 0.0001);
	ALBEDO = pixels(c, FRAGCOORD.xy, sketch, OUTPUT_IS_SRGB);
	ALPHA = cover * amount;
}
