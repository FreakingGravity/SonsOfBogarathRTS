shader_type canvas_item;
// Lays the finished war map on the ground plane of the 3D view, seen through the same camera, so
// everything on it is where it is in the world. It soaks in like ink while the camera rises.

uniform sampler2D paper : filter_linear, repeat_disable;
uniform vec4 sheet = vec4(-0.45, -0.08, 1.9, 1.16);
uniform float world_size = 16384.0;
uniform vec3 eye;
uniform mat3 eye_basis;
// How far the view reaches sideways and upwards at a distance of 1.
uniform vec2 reach = vec2(1.0);
// 0 is the painted world, 1 only the map.
uniform float amount = 1.0;
// The land that the player has never seen is still blank. See WGFog3D.
uniform sampler2D known_from : filter_linear, repeat_disable;
uniform sampler2D known_to : filter_linear, repeat_disable;
uniform float fog_turn = 1.0;
uniform float fog_amount = 0.0;

float rough(vec2 p) {
	vec2 q = fract(p * vec2(0.1031, 0.1030));
	q += dot(q, q.yx + 33.33);
	return fract((q.x + q.y) * q.x * 97.0);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(rough(i), rough(i + vec2(1.0, 0.0)), f.x), mix(rough(i + vec2(0.0, 1.0)), rough(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec2 ground(vec2 uv) {
	vec3 way = eye_basis * vec3((uv.x * 2.0 - 1.0) * reach.x, (1.0 - uv.y * 2.0) * reach.y, -1.0);
	float t = way.y < -0.0001 ? min(-eye.y / way.y, world_size * 20.0) : world_size * 20.0;
	return (eye.xz + way.xz * t) / world_size + 0.5;
}

void fragment() {
	vec2 at = ground(UV);
	vec2 dx = dFdx(at);
	vec2 dy = dFdy(at);
	vec2 uv = (at - sheet.xy) / sheet.zw;
	vec2 ux = dx / sheet.zw;
	vec2 uy = dy / sheet.zw;
	// The map is larger than the screen from far away, so take four looks for each pixel.
	vec3 color = (textureLod(paper, uv + ux * 0.125 + uy * 0.375, 0.0).rgb + textureLod(paper, uv - ux * 0.375 + uy * 0.125, 0.0).rgb
			+ textureLod(paper, uv + ux * 0.375 - uy * 0.125, 0.0).rgb + textureLod(paper, uv - ux * 0.125 - uy * 0.375, 0.0).rgb) * 0.25;
	float pixel = max(length(dx), length(dy));
	if (fog_amount > 0.0) {
		vec2 stray = at + (vec2(noise(at * 70.0), noise(at * 70.0 + 31.0)) - 0.5) * 0.012;
		float known = mix(texture(known_from, stray).r, texture(known_to, stray).r, fog_turn);
		vec2 rim_in = min(at, 1.0 - at);
		float blank = (1.0 - smoothstep(0.25, 0.45, known)) * smoothstep(0.0, 0.035, min(rim_in.x, rim_in.y) + (noise(at * 24.0) - 0.5) * 0.02);
		float stain = noise(at * 7.0) * 0.6 + noise(at * 27.0) * 0.4;
		vec3 empty = mix(vec3(0.80, 0.71, 0.53), vec3(0.90, 0.83, 0.67), stain);
		// A thin line of ink where the knowledge ends.
		float edge = blank * (1.0 - blank) * 4.0;
		color = mix(color, mix(mix(color, empty, blank), vec3(0.36, 0.25, 0.16), edge * 0.55), fog_amount);
	}

	// The sheet has a torn edge and lies on a table.
	vec2 side = min(at - sheet.xy, sheet.xy + sheet.zw - at);
	float torn = (noise(at * 60.0) - 0.5) * 0.007 + (noise(at * 260.0) - 0.5) * 0.003 - 0.004;
	float rim = min(side.x, side.y) + torn;
	float plank = floor(at.y / 0.11);
	float grain = noise(vec2(at.x * 5.0 + plank * 13.0, at.y * 210.0)) * 0.6 + noise(vec2(at.x * 17.0, at.y * 640.0)) * 0.4;
	vec3 table = mix(vec3(0.255, 0.160, 0.100), vec3(0.400, 0.262, 0.165), grain) * (0.86 + 0.22 * rough(vec2(plank, 3.0)));
	table *= 0.45 + 0.55 * smoothstep(0.0, 0.0022 + pixel, abs(fract(at.y / 0.11 + 0.5) - 0.5) * 0.11);
	vec2 cast = min(at - sheet.xy - 0.012, sheet.xy + sheet.zw + 0.012 - at);
	table *= 0.42 + 0.58 * smoothstep(-0.03, 0.012, -min(cast.x, cast.y));
	color = mix(table, color * (0.72 + 0.28 * smoothstep(0.0, 0.004, rim)), smoothstep(-pixel * 0.5, pixel * 0.5, rim));

	// Ink runs ahead of the paper as it soaks through.
	float soak = noise(at * 9.0) * 0.55 + noise(at * 31.0) * 0.30 + noise(at * 110.0) * 0.15;
	float front = amount * 1.36 - 0.18 - soak;
	float cover = smoothstep(0.0, 0.10, front);
	color *= mix(0.55, 1.0, smoothstep(0.02, 0.17, front));
	COLOR = vec4(color, amount >= 1.0 ? 1.0 : (amount <= 0.0 ? 0.0 : cover));
}
