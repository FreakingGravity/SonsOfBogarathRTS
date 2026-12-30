shader_type spatial;
// Animals and creatures. They walk, flap, wind and breathe here, so a whole herd costs one draw.
// INSTANCE_CUSTOM holds: how far along its stride, how long its strides are, how hard the wings beat,
// and a phase of its own.
render_mode unshaded, skip_vertex_transform, cull_disabled, fog_disabled;

#include "sketch.gdshaderinc"

uniform sampler2D shape_map : filter_linear, repeat_disable;
uniform float world_size = 16384.0;
uniform float cells = 1024.0;
uniform float height_scale = 2.0;
uniform vec3 eye;
uniform vec3 haze : source_color = vec3(0.72, 0.78, 0.76);
uniform bool show_water = true;
uniform bool submerged = false;
uniform vec3 murk = vec3(0.05, 0.2, 0.28);
uniform float clock = 0.0;
// In the creator there is no ground: the shadow lies on the floor and the air is clear.
uniform bool on_show = false;
uniform bool sketch = true;

varying vec3 at;
varying vec3 facing;
varying vec3 own;
varying flat float is_shadow;
varying flat float waterline;

void vertex() {
	vec3 p = VERTEX;
	int kind = int(floor(UV.x + 0.001));
	float phase = fract(UV.x + 0.001);
	float stride = INSTANCE_CUSTOM.x;
	float beat = INSTANCE_CUSTOM.w * 6.28;
	is_shadow = COLOR.a < 0.25 ? 1.0 : 0.0;
	if (kind == 1) {
		float turn = (stride + phase) * 6.28;
		p.z -= sin(turn) * UV.y * 0.55 * INSTANCE_CUSTOM.y;
		p.y += max(cos(turn), 0.0) * UV.y * 0.30 * INSTANCE_CUSTOM.y;
	} else if (kind == 2) {
		// Below zero the wings are folded up over the back, at -1 all the way.
		float beats = max(INSTANCE_CUSTOM.z, 0.0);
		float fold = max(-INSTANCE_CUSTOM.z, 0.0);
		float up = sin(clock * (4.0 + 5.0 * beats) + beat) * (0.12 + 0.75 * beats) * (1.0 - 0.7 * fold);
		p.y += UV.y * up;
		p.x -= sign(p.x) * UV.y * up * up * 0.35;
		p += vec3(-sign(p.x) * UV.y * 0.66, UV.y * 0.46, UV.y * 0.42) * fold;
	} else if (kind == 3) {
		p.x += sin(clock * 2.6 + stride * 6.28 - VERTEX.z * 5.0 + beat) * UV.y;
	}
	if (is_shadow < 0.5) {
		// Breathing, and a bob in the step.
		p.y += sin(clock * 2.1 + beat) * 0.008 * smoothstep(0.1, 0.5, VERTEX.y) + abs(sin(stride * 6.28)) * 0.03 * INSTANCE_CUSTOM.y * float(kind != 1);
	}
	own = VERTEX;
	at = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	facing = normalize(mat3(MODEL_MATRIX) * NORMAL);
	vec2 foot = on_show ? vec2(0.0) : ground_shape(shape_map, MODEL_MATRIX[3].xz / world_size + 0.5, cells);
	waterline = !on_show && show_water && foot.g > 0.0 ? (foot.r + foot.g) * height_scale : -100000.0;
	if (is_shadow > 0.5 && !on_show) {
		// Shadows lie on the ground, or on the water below a bird.
		vec2 shape = ground_shape(shape_map, at.xz / world_size + 0.5, cells);
		float water = (shape.r + max(shape.g, 0.0)) * height_scale;
		at.y = (MODEL_MATRIX[3].y > water - 1.0 && show_water ? water : shape.r * height_scale) + 0.25 + length(at.xz - CAMERA_POSITION_WORLD.xz) * 0.004;
	}
	VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(facing, 0.0)).xyz);
}

void fragment() {
	float far = length(at - CAMERA_POSITION_WORLD);
	vec3 result;
	if (is_shadow > 0.5) {
		if (stroke(drawn_at(FRAGCOORD.xy), 0.0) > 0.62) {
			discard;
		}
		result = vec3(0.045, 0.034, 0.036);
	} else {
		vec3 n = normalize(facing);
		vec3 sun = normalize(vec3(-1.0, 1.25, -1.0));
		vec3 look = normalize(CAMERA_POSITION_WORLD - at);
		if (on_show) {
			// The light stands beside the camera, at the upper left.
			sun = normalize((INV_VIEW_MATRIX * vec4(-0.75, 0.85, 0.62, 0.0)).xyz);
		}
		vec3 paint = pow(COLOR.rgb, vec3(2.2));
		if (COLOR.a < 0.75) {
			// Glowing parts keep their light, with a bright spot like glass.
			float rim = pow(1.0 - abs(dot(n, look)), 2.0);
			float pulse = 0.92 + 0.14 * sin(clock * 2.4 + own.z * 9.0);
			result = paint * (0.75 + 0.55 * max(dot(n, sun), 0.0) + 0.6 * rim) * pulse * 1.25;
			result += vec3(1.0, 0.95, 0.9) * step(0.94, dot(n, normalize(sun + look))) * 0.6;
		} else {
			float lit = dot(n, sun) * 0.5 + 0.5;
			lit = lit * lit * 1.02 + 0.08;
			// Brush dabs that stay on the skin. They fade where one pixel covers a lot of it.
			float pixel = length(fwidth(own)) * max(smooth_ink, 1.0);
			vec3 dab = floor(own / 0.028);
			lit += (fract(sin(dot(dab, vec3(12.9, 78.2, 37.7))) * 43758.5) - 0.5) * (smooth_ink > 0.0 ? 0.0 : 0.17) * (1.0 - smoothstep(0.03, 0.10, pixel));
			result = paint * (smooth_ink > 0.0 ? clean_shade(lit) : sketch_shade(lit, FRAGCOORD.xy, 0.0));
		}
	}
	float depth = (waterline - at.y) / height_scale;
	if (depth > 0.0) {
		result *= mix(vec3(1.0), sunk_light(depth), COLOR.a < 0.75 ? 0.3 : 1.0);
	}
	if (!on_show) {
		if (submerged) {
			result = mix(murk, result, exp(-far / DIVE_CLEAR));
		} else {
			if (depth > 0.0) {
				result = through_water(result, depth / max((CAMERA_POSITION_WORLD.y - at.y) / far, 0.3), 0.14, clearness(far), true);
			}
			float reach = max(world_size * 0.55, eye.y * 3.2);
			result = mix(result, colour_in(haze, OUTPUT_IS_SRGB), (1.0 - exp(-pow(far / reach, 2.0))) * 0.42);
		}
	}
	ALBEDO = finish(result, FRAGCOORD.xy, sketch, OUTPUT_IS_SRGB);
}
