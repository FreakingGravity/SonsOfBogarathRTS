// The area of a card while a player picks its place. Drawn on the ground and on the water above it.

// Middle along the map in metres, the reach now, and 1 while aiming.
uniform vec4 aim_zone = vec4(0.0);
// How far it will reach once it has grown, 0 if it does not grow.
uniform float aim_grown = 0.0;
uniform vec3 aim_color : source_color = vec3(1.0);
// Direction of a rift, or nothing.
uniform vec2 aim_line = vec2(0.0);
// 1 where the card may go.
uniform sampler2D aim_map : filter_linear, repeat_disable;

// Color to lay over a point, with its strength in alpha.
vec4 aim_mark(vec2 place, vec2 uv, float pixel, vec2 pixel_at, float time, bool stored) {
	if (aim_zone.w < 0.5) {
		return vec4(0.0);
	}
	vec3 tint = colour_in(aim_color, stored);
	vec4 mark = vec4(0.0);
	vec2 way = place - aim_zone.xy;
	float d = length(way);
	float r = aim_zone.z;
	float line = abs(fract((pixel_at.x - pixel_at.y) / 6.0) - 0.5) * 2.0;
	float allowed = texture(aim_map, uv).r;
	if (allowed < 0.5) {
		mark = vec4(0.16, 0.03, 0.03, line > 0.55 ? 0.42 : 0.24);
	}
	if (r > 0.0) {
		float width = max(pixel * 1.1, r * 0.012);
		if (d < r) {
			// Fuller towards the edge, with a slow pulse that runs outward.
			float pulse = smoothstep(0.86, 1.0, 1.0 - abs(fract(d / r - time * 0.35) - 0.5) * 0.6);
			mark = vec4(tint, 0.20 + 0.16 * smoothstep(0.3, 1.0, d / r) + 0.12 * pulse + (line > 0.6 ? 0.10 : 0.0));
			if (dot(aim_line, aim_line) > 0.5) {
				float along = dot(way, aim_line) / r;
				float across = abs(dot(way, vec2(aim_line.y, -aim_line.x))) / r;
				if (across < 0.13 * (1.0 - along * along)) {
					mark = vec4(tint * 0.12, 0.8);
				}
			}
		}
		if (aim_grown > r) {
			// Dashes for the size it grows to.
			float turn = atan(way.y, way.x) / 6.28318 * 40.0;
			if (abs(d - aim_grown) < width * 0.8 && fract(turn + time * 0.3) < 0.55) {
				mark = vec4(tint + 0.08, 0.9);
			}
		}
		float band = abs(d - r);
		if (band < width * 1.7) {
			mark = vec4(vec3(0.02), 0.7);
		}
		if (band < width) {
			mark = vec4(tint + 0.08, 1.0);
		}
		// A small cross in the middle.
		vec2 cross_way = abs(way);
		if (min(cross_way.x, cross_way.y) < width * 0.4 && max(cross_way.x, cross_way.y) < width * 3.5) {
			mark = vec4(vec3(1.0, 0.97, 0.88), 1.0);
		}
	}
	return mark;
}
