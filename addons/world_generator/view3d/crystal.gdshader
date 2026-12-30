shader_type spatial;
// Wild bogarite: sharp, clear spires. The shader follows the line of sight through the spire to the side where it
// leaves, so the back edges show through the front and the land behind is bent by every facet.
render_mode unshaded, world_vertex_coords, depth_draw_always, fog_disabled;

#include "sketch.gdshaderinc"

uniform sampler2D shape_map : filter_linear, repeat_disable;
uniform sampler2D seen_map : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform float world_size = 16384.0;
uniform float cells = 1024.0;
uniform float height_scale = 2.0;
uniform vec3 eye;
uniform vec3 haze : source_color = vec3(0.72, 0.78, 0.76);
uniform bool show_water = true;
uniform bool submerged = false;
uniform bool sketch = true;
uniform vec3 murk = vec3(0.05, 0.2, 0.28);
// The flat sides the spire is cut from, see WGCrystalMeshes.sides().
uniform vec4 sides[13];

varying vec3 at;
// The same place and the camera, measured in the spire.
varying vec3 inside;
varying flat vec3 looker;
varying flat mat3 turned;
varying flat float waterline;
varying flat float wide;
// How much power is left, and a number of its own.
varying flat vec2 state;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec2 foot = ground_shape(shape_map, (origin.xz - INSTANCE_CUSTOM.xy) / world_size + 0.5, cells);
	float lift = foot.r * height_scale;
	mat3 back = inverse(mat3(MODEL_MATRIX));
	inside = back * (VERTEX - origin);
	looker = back * (CAMERA_POSITION_WORLD - origin - vec3(0.0, lift, 0.0));
	turned = transpose(back);
	wide = length(MODEL_MATRIX[0].xyz);
	VERTEX.y += lift;
	waterline = show_water && foot.g > 0.0 ? (foot.r + foot.g) * height_scale : -100000.0;
	state = INSTANCE_CUSTOM.zw;
	at = VERTEX;
}

float swirl(vec3 p, float t) {
	p.xz += 0.55 * vec2(sin(p.y * 3.1 + t), cos(p.y * 2.7 - t * 0.8));
	p.xy += 0.35 * vec2(cos(p.z * 3.7 - t * 0.6), sin(p.x * 4.1 + t * 0.7));
	return 0.5 + 0.5 * sin(p.x * 3.3 + p.y * 2.1 + p.z * 3.9 + t * 0.5);
}

// 1 on the edge between two sides. Gap is how far apart the line of sight meets them, both in metres.
float drawn_edge(float gap, vec3 one, vec3 other, vec3 way, float pixel, float pixels_wide) {
	float steep = length(one / dot(one, way) - other / dot(other, way));
	return 1.0 - smoothstep(pixels_wide * 0.5, pixels_wide * 0.5 + 0.8, gap / max(steep * pixel, 0.0000001));
}

void fragment() {
	float far = length(at - CAMERA_POSITION_WORLD);
	vec3 way = (at - CAMERA_POSITION_WORLD) / far;
	// Through the spire: the side where the line of sight goes in, the one where it comes out, and the runners-up.
	vec3 ray = inside - looker;
	float in_at = -1e6;
	float in_next = -1e6;
	float out_at = 1e6;
	float out_next = 1e6;
	int in_side = 0;
	int out_side = 0;
	int in_beside = 0;
	int out_beside = 0;
	for (int i = 0; i < 13; i++) {
		float speed = dot(sides[i].xyz, ray);
		float t = (sides[i].w - dot(sides[i].xyz, looker)) / (abs(speed) > 0.000001 ? speed : 0.000001);
		if (speed < 0.0) {
			if (t > in_at) {
				in_next = in_at;
				in_beside = in_side;
				in_at = t;
				in_side = i;
			} else if (t > in_next) {
				in_next = t;
				in_beside = i;
			}
		} else if (t < out_at) {
			out_next = out_at;
			out_beside = out_side;
			out_at = t;
			out_side = i;
		} else if (t < out_next) {
			out_next = t;
			out_beside = i;
		}
	}
	vec3 front = normalize(turned * sides[in_side].xyz);
	vec3 rear = normalize(turned * sides[out_side].xyz);
	float thick = max(out_at - in_at, 0.0) * far / wide;
	vec3 heart = looker + ray * (in_at + out_at) * 0.5;

	// The land behind, bent once going in and once coming out.
	vec2 bend = (-(VIEW_MATRIX * vec4(front, 0.0)).xy * 0.30 + (VIEW_MATRIX * vec4(rear, 0.0)).xy * 0.22) * min(thick, 1.6);
	bend *= wide / far * abs(PROJECTION_MATRIX[1][1]) * 0.5;
	vec2 spot = clamp(SCREEN_UV + bend * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, -1.0), vec2(0.002), vec2(0.998));
	float z = texture(depth_map, spot).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 found = INV_PROJECTION_MATRIX * vec4(spot * 2.0 - 1.0, z * 2.0 - 1.0, 1.0);
#else
	vec4 found = INV_PROJECTION_MATRIX * vec4(spot * 2.0 - 1.0, z, 1.0);
#endif
	// Something that stands in front of the spire must not show inside it.
	if (-found.z / max(found.w, 0.0000001) < -VERTEX.z) {
		spot = SCREEN_UV;
	}
	vec3 behind = colour_in(texture(seen_map, spot).rgb, OUTPUT_IS_SRGB);

	// Power fills the spire from the foot up. Where it is used up, plain glass is left.
	float power = state.x > 0.99 ? 1.0 : 1.0 - smoothstep(state.x - 0.05, state.x + 0.05, heart.y);
	vec3 tint = pow(COLOR.rgb, vec3(2.2));
	vec3 clear = mix(vec3(0.80, 0.78, 0.86), mix(tint / max(tint.r, max(tint.g, tint.b)), vec3(1.0), 0.40), power);
	vec3 result = behind * pow(clear, vec3(min(thick, 2.2) * 0.55));

	// Every facet has one tone, from its own light and from the light that comes in on the far side.
	vec3 sun = normalize(vec3(-1.0, 1.25, -1.0));
	float lit = dot(front, sun) * 0.5 + 0.5;
	float through = dot(rear, sun) * 0.5 + 0.5;
	float tone = lit * lit * 0.62 + through * through * 0.55;
	vec3 shade = sketch_shade(tone, FRAGCOORD.xy, 0.0);
	vec3 glass = mix(vec3(0.30, 0.27, 0.36), tint * 1.25 + 0.03, power) * shade;
	result = mix(result, glass, mix(0.16, 0.32, power));
	// Slow veils of magic deep inside.
	float veil = floor(swirl(heart * vec3(1.3, 3.2, 1.3), TIME * 0.5 + state.y) * 4.0) / 3.0;
	result += (tint * 0.55 + 0.02) * veil * veil * power * smoothstep(0.2, 1.4, thick) * (0.35 + tone * 0.65);
	// Skimming sides mirror the sky, and the side to the sun has two slanted strokes of light.
	float skim = 1.0 + dot(front, way);
	result += vec3(0.42, 0.38, 0.46) * pow(clamp(skim, 0.0, 1.0), 4.0);
	float slant = inside.y * 2.4 + dot(inside, normalize(cross(vec3(0.0, 1.0, 0.0), sides[in_side].xyz))) * 0.55;
	slant = fract(slant * 0.8 + 0.15);
	float gleam = max(step(abs(slant - 0.30), 0.055), step(abs(slant - 0.42), 0.02));
	result = mix(result, vec3(1.0, 0.97, 0.93), gleam * smoothstep(0.70, 0.78, lit) * 0.62);

	// Back edges faint, front edges bright, and ink around the whole.
	float pen = max(smooth_ink, 1.0);
	// Some renderers turn the picture over, so only the size of this counts.
	float pixel = far * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	vec3 rear_beside = turned * sides[out_beside].xyz;
	vec3 front_beside = turned * sides[in_beside].xyz;
	result = mix(result, tint * 1.3 + 0.24, drawn_edge((out_next - out_at) * far, rear, rear_beside, way, pixel, pen * 0.7) * 0.5);
	result = mix(result, tint * 0.5 + 0.62, drawn_edge((in_at - in_next) * far, front, front_beside, way, pixel, pen) * 0.88);
	result = mix(result, tint * 0.13, drawn_edge((out_at - in_at) * far, front, rear, way, pixel, pen * 2.0) * 0.9);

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
