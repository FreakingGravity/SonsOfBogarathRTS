shader_type spatial;
// Smoke, sparks, rain, flames, flakes, stars and the moon.
render_mode unshaded, world_vertex_coords, cull_disabled, fog_disabled;

#include "scene_fx.gdshaderinc"

uniform bool sketch = true;
// Puffs shrink away at the end instead of thinning out.
uniform bool shrinking = false;

void vertex() {
	vec2 side;
	vec3 now;
	VERTEX = sheet(MODEL_MATRIX, INSTANCE_CUSTOM, UV, CAMERA_POSITION_WORLD, INV_VIEW_MATRIX, side, now);
	face = side;
	state = now;
}

void fragment() {
	int kind = int(state.x + 0.5);
	float part = state.z;
	float grid = bayer(FRAGCOORD.xy);
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float r = length(face);
	if (kind <= 1) {
		// 0 is a puff of smoke, 1 a ball of fire that turns into smoke.
		float turn = atan(face.y, face.x);
		float lump = 0.86 + 0.09 * sin(turn * 5.0 + state.y * 20.0) + 0.05 * sin(turn * 9.0 - state.y * 31.0);
		if (shrinking) {
			lump *= sqrt(1.0 - smoothstep(0.45, 1.0, part));
		}
		if (r > lump || (shrinking ? 1.0 : (1.0 - part) * 2.2 * COLOR.a) < grid) {
			discard;
		}
		vec2 q = face / lump;
		vec3 n = vec3(q, sqrt(max(1.0 - dot(q, q), 0.0)));
		n.xy += 0.28 * vec2(sin(q.y * 5.0 + state.y * 9.0), sin(q.x * 6.0 + state.y * 5.0));
		float lit = dot(normalize(n), normalize(vec3(-0.6, 0.75, 0.45))) * 0.5 + 0.5;
		if (kind == 0) {
			ALBEDO = finish(paint * sketch_shade(lit * 1.05, FRAGCOORD.xy, 0.0), FRAGCOORD.xy, sketch, OUTPUT_IS_SRGB);
		} else {
			float heat = floor(clamp(1.15 - part * 1.5 + n.z * 0.45 - 0.3 + (grid - 0.5) * 0.2, 0.0, 1.0) * 5.0) / 5.0;
			vec3 fire = mix(vec3(0.05, 0.03, 0.035), paint, smoothstep(0.1, 0.45, heat));
			fire = mix(fire, vec3(1.0, 0.78, 0.26), smoothstep(0.5, 0.8, heat));
			fire = mix(fire, vec3(1.0, 0.97, 0.85), smoothstep(0.85, 1.0, heat));
			ALBEDO = pixels(fire, FRAGCOORD.xy, sketch, OUTPUT_IS_SRGB);
		}
	} else if (kind == 2) {
		if (COLOR.a < grid) {
			discard;
		}
		ALBEDO = pixels(paint, FRAGCOORD.xy, sketch, OUTPUT_IS_SRGB);
	} else if (kind == 3) {
		// A tongue of flame, licking from side to side.
		float y = face.y * 0.5 + 0.5;
		float bend = 0.35 * sin(clock * 9.0 + state.y * 40.0 + y * 4.0) * y;
		float wide = (0.75 - y * 0.75) * smoothstep(-0.05, 0.25, y) * (0.8 + 0.2 * sin(clock * 13.0 + state.y * 60.0));
		float off = abs(face.x - bend) / max(wide, 0.001);
		if (off > 1.0 || (1.0 - part) * 5.0 < grid) {
			discard;
		}
		float heat = (1.0 - off) * 0.7 + (1.0 - y) * 0.6 + (grid - 0.5) * 0.25;
		vec3 fire = mix(paint, vec3(1.0, 0.72, 0.18), step(0.5, heat));
		ALBEDO = pixels(mix(fire, vec3(1.0, 0.96, 0.75), step(0.95, heat)), FRAGCOORD.xy, sketch, OUTPUT_IS_SRGB);
	} else if (kind == 4) {
		// A feather or a straw, tumbling.
		float turn = state.y * 6.28 + clock * (1.0 + state.y);
		vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * face;
		if (abs(q.y + q.x * q.x * 0.35) > 0.34 * (1.0 - q.x * q.x)) {
			discard;
		}
		ALBEDO = finish(paint * (q.y > 0.05 ? 1.0 : 0.78), FRAGCOORD.xy, sketch, OUTPUT_IS_SRGB);
	} else if (kind == 5) {
		// A four-pointed star that twinkles.
		vec2 q = abs(face) / (0.55 + 0.45 * abs(sin(clock * 5.0 + state.y * 30.0)));
		if (q.x * q.y > 0.018 * (1.0 - max(q.x, q.y)) || max(q.x, q.y) > 1.0) {
			discard;
		}
		ALBEDO = pixels(mix(paint, vec3(1.0), 1.0 - smoothstep(0.0, 0.5, r)), FRAGCOORD.xy, sketch, OUTPUT_IS_SRGB);
	} else {
		// 6 is the moon and 7 the sun.
		if (r > 1.0) {
			discard;
		}
		float dark = 0.0;
		if (kind == 6) {
			vec3 pits[6] = {vec3(-0.35, 0.30, 0.20), vec3(0.30, 0.42, 0.13), vec3(0.38, -0.12, 0.24), vec3(-0.22, -0.38, 0.17), vec3(-0.62, -0.12, 0.11), vec3(0.10, -0.68, 0.12)};
			for (int i = 0; i < 6; i++) {
				dark = max(dark, 1.0 - step(pits[i].z, length(face - pits[i].xy)));
			}
			dark = max(dark * 0.32, step(0.62, dot(face, vec2(0.6, -0.6)) + (grid - 0.5) * 0.2) * 0.4);
		}
		ALBEDO = pixels(paint * (1.0 - dark), FRAGCOORD.xy, sketch, OUTPUT_IS_SRGB);
	}
}
