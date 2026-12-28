// Moving bits of a cutscene. Each is a sheet that faces the camera, and its place follows from the
// clock alone, so a scene can be skipped, paused or shown the same on every screen.
//
// The rows of the transform hold: where it starts, its speed, (birth, life, gravity) and
// (first size, last size, drag). Custom data holds: kind, seed, flags (1 rests on the ground,
// 2 starts again when its life is over) and how far it sways.

#include "sketch.gdshaderinc"

uniform sampler2D shape_map : filter_linear, repeat_disable;
uniform float world_size = 16384.0;
uniform float cells = 1024.0;
uniform float height_scale = 2.0;
uniform float clock = 0.0;
// Nothing starts again after this.
uniform float last_start = 1000.0;

varying vec2 face;
// Kind, seed, and how much of its life is over.
varying flat vec3 state;

vec3 sheet(mat4 row, vec4 custom, vec2 uv, vec3 camera, mat4 turned, out vec2 side, out vec3 now) {
	vec3 from = row[3].xyz;
	vec3 speed = row[0].xyz;
	vec3 span = row[1].xyz;
	vec3 size = row[2].xyz;
	float age = clock - span.x;
	float alive = step(0.0, age);
	if (custom.z > 1.5) {
		age = mod(max(age, 0.0), span.y);
		alive *= step(clock - age, last_start);
	}
	float part = age / span.y;
	alive *= step(part, 1.0);
	side = uv * 2.0 - 1.0;
	side.y = -side.y;
	now = vec3(custom.x, custom.y, part);
	vec3 at = from + speed * (size.z > 0.0 ? (1.0 - exp(-size.z * age)) / size.z : age);
	at.y -= span.z * age * age * 0.5;
	at.xz += custom.w * vec2(sin(age * 2.1 + custom.y * 6.0), cos(age * 1.7 + custom.y * 9.0));
	if (mod(custom.z, 2.0) > 0.5) {
		at.y += ground_shape(shape_map, from.xz / world_size + 0.5, cells).r * height_scale;
	}
	float s = mix(size.x, size.y, part) * alive;
	vec3 right = turned[0].xyz;
	vec3 up = turned[1].xyz;
	if (custom.x > 1.5 && custom.x < 2.5) {
		// Streaks lie along their way.
		up = normalize(speed);
		right = normalize(cross(up, at - camera)) * 0.07;
	}
	return at + (right * side.x + up * side.y) * s;
}

float bayer(vec2 pixel_at) {
	vec2 cell = mod(floor(pixel_at), 4.0);
	vec2 low = mod(cell, 2.0);
	vec2 high = floor(cell / 2.0);
	float a = low.x * 2.0 + abs(low.x - low.y);
	float b = high.x * 2.0 + abs(high.x - high.y);
	return (a * 4.0 + b + 0.5) / 16.0;
}
