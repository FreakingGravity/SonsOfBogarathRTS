shader_type spatial;
// Bogarite: clear glass balls, a bit over half full of slow, swirling magic.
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
varying flat vec3 middle;
varying flat float radius;
varying flat float waterline;
// How full, and where in its swirl.
varying flat vec2 state;

void vertex() {
	// The ball stands beside its root, so the whole pile rests on one height.
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec2 foot = ground_shape(shape_map, (origin.xz - INSTANCE_CUSTOM.xy) / world_size + 0.5, cells);
	VERTEX.y += foot.r * height_scale;
	middle = origin + vec3(0.0, foot.r * height_scale, 0.0);
	radius = length(MODEL_MATRIX[0].xyz);
	waterline = show_water && foot.g > 0.0 ? (foot.r + foot.g) * height_scale : -100000.0;
	state = INSTANCE_CUSTOM.zw;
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
	vec3 p = normalize(at - middle);
	float t = TIME * 0.5 + state.y;
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	// The surface of the liquid tilts and sloshes a little.
	float level = state.x * 2.0 - 1.0;
	vec2 lean = 0.13 * vec2(sin(t * 1.3), cos(t * 0.9));
	float over = p.y - level - dot(lean, p.xz);
	float closing = way.y - dot(lean, way.xz);
	float through = -2.0 * dot(p, way);
	float reach = closing < -0.001 ? over / -closing : 1000.0;
	vec3 result;
	if (over < 0.0) {
		float s = floor(swirl(p * 1.2, t) * 4.0) / 3.0;
		result = mix(tint * 0.22, mix(tint, vec3(1.0, 0.85, 1.0), 0.18), s * s);
		result = mix(result, tint * 1.6 + 0.12, smoothstep(-0.10, -0.03, over));
	} else if (state.x > 0.01 && reach < through) {
		float s = swirl((p + way * reach) * 1.5, t);
		result = mix(tint * 0.8, tint + 0.30, floor(s * 3.0) * 0.5);
	} else {
		// Empty glass, with a faint pencil shade.
		result = mix(vec3(0.21, 0.17, 0.26), tint, 0.18) * (stroke(drawn_at(FRAGCOORD.xy), 0.0) > 0.7 ? 0.82 : 1.0);
	}
	float edge = 1.0 - max(dot(p, -way), 0.0);
	result = mix(result, tint + 0.40, step(0.58, edge) * 0.7);
	result = mix(result, tint * 0.16, step(0.80, edge) * 0.85);
	vec3 shine = normalize(normalize(vec3(-1.0, 1.25, -1.0)) - way);
	result = mix(result, vec3(1.0, 0.98, 0.92), step(0.955, dot(p, shine)));
	float depth = (waterline - at.y) / height_scale;
	if (depth > 0.0) {
		// Its own light keeps it visible in the deep.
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
