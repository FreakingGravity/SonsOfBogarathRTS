shader_type spatial;
// The surface of every sea, river, lake and flooded cave. The ground below does the darkening, so
// this only draws what lies on the surface: shorelines, ripples and the sky at a low angle.
render_mode unshaded, world_vertex_coords, cull_disabled, depth_draw_never, fog_disabled;

#include "sketch.gdshaderinc"
#include "aim.gdshaderinc"

uniform sampler2D shape_map : filter_linear, repeat_disable;
// Its alpha is 0 where the water is frozen.
uniform sampler2D color_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D next_color : filter_linear_mipmap, repeat_disable;
uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
uniform float world_size = 16384.0;
uniform float cells = 1024.0;
uniform float height_scale = 2.0;
uniform vec3 eye;
uniform bool underground = false;
uniform bool sketch = false;
uniform bool submerged = false;
uniform vec3 murk = vec3(0.05, 0.2, 0.28);
uniform vec3 haze : source_color = vec3(0.72, 0.78, 0.76);

const float PATCH = 64.0;
const float SPLIT = 2.5;

varying vec3 at;

void vertex() {
	// The same grid as the ground, so both meet cleanly at the shore.
	float s = INSTANCE_CUSTOM.x;
	vec2 corner = MODEL_MATRIX[3].xz;
	vec2 grid = floor((VERTEX.xz - corner) / s * PATCH + 0.5);
	float d = length(vec3(VERTEX.x - eye.x, eye.y, VERTEX.z - eye.z));
	float fade = smoothstep(SPLIT * s * 1.68, SPLIT * s * 1.98, d) * INSTANCE_CUSTOM.y;
	grid -= mod(grid, 2.0) * fade;
	VERTEX.xz = corner + grid / PATCH * s;
	vec2 shape = ground_shape(shape_map, VERTEX.xz / world_size + 0.5, cells);
	// On dry land this ends up below the ground and stays hidden.
	VERTEX.y = (shape.r + shape.g) * height_scale;
	at = VERTEX;
}

void fragment() {
	float pixel = max(length(dFdx(at.xz)), length(dFdy(at.xz))) * max(smooth_ink, 1.0);
	vec2 uv = at.xz / world_size + 0.5;
	float depth = pixel < 5.0 ? ground_shape(shape_map, uv, cells).g : rough_shape(shape_map, uv).g;
	float far = length(at - CAMERA_POSITION_WORLD);
	vec3 way = (at - CAMERA_POSITION_WORLD) / far;
	vec2 mid = texture(brush, at.xz / 260.0 + 0.37).rg;
	vec2 near = texture(brush, at.xz / 34.0 + 0.71).rg;
	float close = 1.0 - smoothstep(0.08, 0.9, pixel);
	float level = 1.0 - smoothstep(0.02, 0.6, abs(way.y));
	vec3 color;
	float cover;
	// Long, flat pencil strokes where the water ripples.
	float line = abs(fract(at.z / 13.0 + mid.r * 5.0 + near.r * 0.7) - 0.5) * 2.0;
	float ripple = (1.0 - smoothstep(0.05, 0.13, line)) * smoothstep(0.52, 0.62, mid.g);
	float still = texture(color_map, uv).a;
	if (scene_time.z > 0.5) {
		still = mix(still, texture(next_color, uv).a, scene_front(uv + (mid - 0.5) * 0.004, scene_time.y));
	}
	float frozen = underground ? 0.0 : smoothstep(0.35, 0.65, 1.0 - still);
	// Pale ice under drifting snow, with long cracks.
	float crack = 1.0 - smoothstep(0.012, 0.03 + pixel * 0.004, abs(mid.r - 0.5));
	float drift = smoothstep(0.45, 0.6, near.r * 0.35 + mid.g * 0.65);
	vec3 ice = mix(vec3(0.42, 0.60, 0.66), vec3(0.80, 0.84, 0.82), drift);
	ice = mix(ice, vec3(0.16, 0.30, 0.38), crack * (1.0 - drift * 0.7) * 0.7) * water_tint(sketch);
	if (submerged) {
		// Seen from below: bright overhead, dark further off.
		vec3 bright = mix(vec3(0.42, 0.72, 0.70), WATER_SHALLOW, level) * water_tint(sketch);
		color = bright * (0.85 + ripple * 0.7 + (mid.r - 0.5) * 0.5);
		color = mix(color, ice * 0.45, frozen);
		color = mix(murk, color, exp(-far / DIVE_CLEAR));
		cover = 0.82;
	} else {
		vec3 sky = colour_in(haze, OUTPUT_IS_SRGB) * (underground ? 0.12 : 0.62) * water_tint(sketch);
		float shore = (1.0 - smoothstep(0.35, 1.6, depth + (mid.r - 0.5) * 1.2)) * (1.0 - smoothstep(4.0, 16.0, pixel));
		cover = level * level * 0.5;
		color = sky;
		color = mix(color, vec3(0.72, 0.82, 0.78) * water_tint(sketch), max(shore, ripple));
		cover = max(cover, ripple * 0.30 * (1.0 - smoothstep(0.4, 2.2, pixel)));
		cover = max(cover, shore * 0.55);
		float glint = smoothstep(0.66, 0.74, near.g * 0.6 + mid.r * 0.45) * close;
		cover = max(cover, glint * 0.22);
		cover *= 1.0 - smoothstep(6.0, 20.0, pixel);
		color = mix(color, ice, frozen);
		cover = mix(cover, 0.95, frozen);
		float reach = max(world_size * 0.55, eye.y * 3.2);
		color = mix(color, colour_in(haze, OUTPUT_IS_SRGB), underground ? 0.0 : (1.0 - exp(-pow(far / reach, 2.0))) * 0.42);
	}
	vec4 mark = submerged ? vec4(0.0) : aim_mark(at.xz, uv, pixel, drawn_at(FRAGCOORD.xy), TIME, OUTPUT_IS_SRGB);
	color = mix(color, mark.rgb, mark.a);
	cover = max(cover, mark.a);
	ALBEDO = finish(color, FRAGCOORD.xy, sketch, OUTPUT_IS_SRGB);
	ALPHA = clamp(cover, 0.0, 1.0) * smoothstep(-0.1, 0.25, depth);
}
