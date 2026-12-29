shader_type spatial;
// The flame behind the car's jet: white hot at the nozzle, then amber, and gone in ragged pixels.
render_mode unshaded, cull_disabled, fog_disabled;

#include "sketch.gdshaderinc"

uniform float clock = 0.0;

varying float along;
varying float turn;

void vertex() {
	along = UV.y;
	turn = UV.x;
	float lick = sin(clock * 47.0 + UV.y * 9.0 + UV.x * 12.6) * 0.10 * UV.y;
	VERTEX.xy *= 1.0 + lick;
}

void fragment() {
	vec2 cell = mod(floor(FRAGCOORD.xy), 2.0);
	float grid = (cell.x * 2.0 + abs(cell.x - cell.y) + 0.5) / 4.0;
	grid = smooth_ink > 0.0 ? 0.5 : grid;
	float tongue = along + 0.22 * sin(turn * 18.85 + clock * 31.0) * along;
	if (tongue > 0.62 + grid * 0.38) {
		discard;
	}
	vec3 fire = mix(vec3(1.0, 0.95, 0.78), vec3(1.0, 0.62, 0.14), step(0.22, tongue + (grid - 0.5) * 0.12));
	fire = mix(fire, vec3(0.86, 0.22, 0.05), step(0.6, tongue + (grid - 0.5) * 0.2));
	ALBEDO = pixels(fire, FRAGCOORD.xy, true, OUTPUT_IS_SRGB);
}
