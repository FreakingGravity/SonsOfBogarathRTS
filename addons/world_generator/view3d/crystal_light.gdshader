shader_type spatial;
// Sunlight that falls through a cluster of wild bogarite: gold rays going in, three colours coming out, the bright patch
// they draw on the ground, and a star on the tip. See WGCrystalMeshes.light().
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, world_vertex_coords;

#include "sketch.gdshaderinc"

uniform sampler2D shape_map : filter_linear, repeat_disable;
uniform float world_size = 16384.0;
uniform float cells = 1024.0;
uniform float height_scale = 2.0;
uniform bool show_water = true;

varying vec2 face;
varying flat float kind;
varying flat vec2 state;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec2 root = ground_shape(shape_map, origin.xz / world_size + 0.5, cells);
	float foot = root.r;
	kind = UV2.x;
	state = INSTANCE_CUSTOM.zw;
	face = UV;
	// Hardly any sun reaches the bed of the sea.
	state.x *= show_water ? exp(-max(root.g, 0.0) / 12.0) : 1.0;
	bool lands = kind > 1.5 && kind < 2.5 || kind > 0.5 && kind < 1.5 && UV.x > 0.5;
	if (lands) {
		vec2 here = ground_shape(shape_map, VERTEX.xz / world_size + 0.5, cells);
		VERTEX.y = here.r * height_scale + 0.35 + length(VERTEX - CAMERA_POSITION_WORLD) * 0.004;
		// Not on the far side of a cliff.
		float off = abs(here.r - foot) * height_scale / size;
		state.x *= (1.0 - smoothstep(2.0, 3.4, off));
	} else {
		VERTEX.y += foot * height_scale;
	}
	if (kind < 1.5) {
		// Rays are flat sheets that turn to the camera.
		vec3 side = cross(NORMAL, VERTEX - CAMERA_POSITION_WORLD);
		VERTEX += side / max(length(side), 0.0001) * UV.y * UV2.y * size;
	} else if (kind > 2.5) {
		// The tip leans a little, and every cluster is turned another way.
		VERTEX.xz += INSTANCE_CUSTOM.xy;
		VERTEX += (INV_VIEW_MATRIX[0].xyz * UV.x + INV_VIEW_MATRIX[1].xyz * UV.y) * UV2.y * size;
		VERTEX += normalize(CAMERA_POSITION_WORLD - VERTEX) * size * 0.4;
	}
}

// Light thrown by a cut stone: a bright rim with six corners, and ridges that meet in the middle.
float cast(vec2 p, float t) {
	float turn = atan(p.y, p.x) + 0.35 + 0.06 * sin(t);
	float corner = abs(fract(turn / 1.0471976) - 0.5) * 2.0;
	float rim = length(p) * cos((corner - 1.0) * 0.5235988) / (0.70 + 0.09 * sin(floor(turn / 1.0471976) * 2.3));
	float glow = 0.16 * (1.0 - smoothstep(0.92, 1.0, rim));
	glow += 0.75 * (1.0 - smoothstep(0.03, 0.11, abs(rim - 0.92)));
	glow += 0.40 * smoothstep(0.90, 0.97, corner) * (1.0 - smoothstep(0.8, 0.95, rim));
	return glow + 0.35 * (1.0 - smoothstep(0.02, 0.09, abs(rim - 0.42 - 0.04 * sin(t * 1.3))));
}

void fragment() {
	float t = TIME * 0.6 + state.y;
	vec3 light;
	if (kind < 1.5) {
		float a = pow(clamp(1.0 - abs(face.y), 0.0, 1.0), 0.8);
		// Rays come out of nowhere, and grow weaker on their way to the ground.
		a *= kind < 0.5 ? smoothstep(0.0, 0.9, face.x) * 0.34 : mix(0.50, 0.24, face.x) * smoothstep(0.0, 0.25, face.x);
		light = pow(COLOR.rgb, vec3(2.2)) * a * (0.88 + 0.12 * sin(t * 1.7 + COLOR.g * 20.0));
	} else if (kind < 2.5) {
		// The colours land next to each other, like behind a prism.
		light = vec3(0.90, 0.10, 0.40) * cast(face - vec2(0.10, 0.0), t) + vec3(0.36, 0.14, 1.0) * cast(face, t)
				+ vec3(0.75, 0.42, 0.05) * cast(face + vec2(0.10, 0.0), t);
		light *= 0.42 * (1.0 - smoothstep(0.85, 1.0, length(face)));
	} else {
		vec2 q = abs(face) / (0.86 + 0.14 * sin(t * 2.0));
		float star = smoothstep(0.030, 0.012, q.x * q.y) * (1.0 - smoothstep(0.35, 1.0, max(q.x, q.y)));
		light = COLOR.rgb * star;
	}
	light *= state.x;
	vec2 cell = mod(floor(FRAGCOORD.xy), 2.0);
	float grid = (cell.x * 2.0 + abs(cell.x - cell.y) + 0.5) / 4.0 - 0.5;
	// Where colours are added as stored, the same light looks far brighter.
	light = colour_out(light * (OUTPUT_IS_SRGB ? 0.22 : 1.0), OUTPUT_IS_SRGB);
	ALBEDO = smooth_ink > 0.0 ? light : max(floor(light * 12.0 + 0.5 + grid) / 12.0, vec3(0.0));
}
