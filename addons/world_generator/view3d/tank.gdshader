shader_type spatial;
// Glass tanks and pipes that hold liquid bogarite. The mesh is a tube from 0 to 1.
render_mode unshaded, world_vertex_coords, fog_disabled;

#include "sketch.gdshaderinc"

uniform sampler2D shape_map : filter_linear, repeat_disable;
uniform float world_size = 16384.0;
uniform float cells = 1024.0;
uniform float height_scale = 2.0;
uniform vec3 eye;
uniform vec3 haze : source_color = vec3(0.72, 0.78, 0.76);
uniform bool show_water = true;
uniform bool submerged = false;
uniform bool sketch = true;
uniform vec3 murk = vec3(0.05, 0.2, 0.28);

varying vec3 at;
varying vec3 out_way;
varying float up;
varying flat float waterline;
varying flat float slim;
// How full, and where in its swirl. Alpha of the color is how hard it boils.
varying flat vec2 state;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec2 foot = ground_shape(shape_map, (origin.xz - INSTANCE_CUSTOM.xy) / world_size + 0.5, cells);
	VERTEX.y += foot.r * height_scale;
	waterline = show_water && foot.g > 0.0 ? (foot.r + foot.g) * height_scale : -100000.0;
	state = INSTANCE_CUSTOM.zw;
	slim = length(MODEL_MATRIX[1].xyz) / length(MODEL_MATRIX[0].xyz);
	up = UV.y;
	out_way = NORMAL;
	at = VERTEX;
}

float swirl(vec3 p, float t) {
	p.xz += 0.55 * vec2(sin(p.y * 3.1 + t), cos(p.y * 2.7 - t * 0.8));
	p.xy += 0.35 * vec2(cos(p.z * 3.7 - t * 0.6), sin(p.x * 4.1 + t * 0.7));
	return 0.5 + 0.5 * sin(p.x * 3.3 + p.y * 2.1 + p.z * 3.9 + t * 0.5);
}

void fragment() {
	float far = length(at - CAMERA_POSITION_WORLD);
	vec3 way = (at - CAMERA_POSITION_WORLD) / far;
	vec3 n = normalize(vec3(out_way.x, 0.0, out_way.z));
	float boil = COLOR.a;
	float t = TIME * mix(0.5, 1.6, boil) + state.y;
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	float level = state.x + (0.03 + 0.05 * boil) * sin(n.x * 2.6 + n.z * 1.7 + t * 1.8) / max(slim, 1.0);
	float over = up - level;
	vec3 result;
	if (over < 0.0) {
		vec3 p = vec3(n.x, up * slim - t * boil * 0.9, n.z);
		float s = floor(swirl(p * 1.2, t) * 4.0) / 3.0;
		result = mix(tint * 0.26, mix(tint, vec3(1.0, 0.85, 1.0), 0.2), s * s);
		// Bubbles that rise while it boils.
		vec2 grid = vec2(atan(n.z, n.x) * 2.2, up * slim * 2.6 - TIME * 1.7);
		vec2 spot = fract(grid) - 0.5;
		float pick = fract(sin(dot(floor(grid), vec2(12.9, 78.2))) * 43758.5);
		result = mix(result, tint + 0.55, step(length(spot), 0.26) * step(1.0 - boil * 0.45, pick));
		result = mix(result, tint * 1.6 + 0.15, step(-0.05 / max(slim, 1.0), over));
	} else {
		result = mix(vec3(0.21, 0.17, 0.26), tint, 0.2) * (stroke(drawn_at(FRAGCOORD.xy), 0.0) > 0.7 ? 0.82 : 1.0);
	}
	// Flat glass at the sides gets a bright rim and an ink edge, like the balls.
	vec2 flat_way = normalize(way.xz);
	float edge = 1.0 - max(dot(n.xz, -flat_way), 0.0);
	result = mix(result, tint + 0.40, step(0.55, edge) * 0.6);
	result = mix(result, tint * 0.16, step(0.82, edge) * 0.85);
	float lit = dot(n.xz, normalize(normalize(vec2(-1.0, -1.0)) - flat_way));
	result = mix(result, vec3(1.0, 0.98, 0.92), step(0.965, lit) * step(0.12, up) * step(up, 0.86));
	float depth = (waterline - at.y) / height_scale;
	if (depth > 0.0) {
		result *= max(sunk_light(depth), vec3(0.6));
	}
	if (submerged) {
		result = mix(murk, result, exp(-far / DIVE_CLEAR * 0.7));
	} else {
		if (depth > 0.0) {
			result = through_water(result, depth / max(-way.y, 0.3), 0.14, clearness(far) * 1.6, true);
		}
		float air = max(world_size * 0.55, eye.y * 3.2);
		result = mix(result, colour_in(haze, OUTPUT_IS_SRGB), (1.0 - exp(-pow(far / air, 2.0))) * 0.3);
	}
	ALBEDO = finish(result, FRAGCOORD.xy, sketch, OUTPUT_IS_SRGB);
}
