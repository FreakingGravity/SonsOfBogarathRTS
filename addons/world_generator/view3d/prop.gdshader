shader_type spatial;
// Trees, rocks, the car and their pencil shadows.
render_mode unshaded, world_vertex_coords, cull_disabled, fog_disabled;

#include "sketch.gdshaderinc"

uniform sampler2D shape_map : filter_linear, repeat_disable;
uniform sampler2D light_map : filter_linear_mipmap, repeat_disable;
uniform float world_size = 16384.0;
uniform float cells = 1024.0;
uniform float height_scale = 2.0;
uniform vec3 eye;
uniform vec3 haze : source_color = vec3(0.72, 0.78, 0.76);
// True for scenery, which stands on the ground by itself. The car sets its own height.
uniform bool planted = true;
uniform float gloss = 0.0;
uniform bool show_water = true;
uniform bool submerged = false;
uniform vec3 murk = vec3(0.05, 0.2, 0.28);

const float SPLIT = 2.5;

varying vec3 at;
varying vec3 facing;
varying flat float is_shadow;
varying flat vec2 root;
// Height of the water surface here, or far below where it is dry.
varying flat float waterline;
// How far this is above what has been built so far, in metres.
varying float unbuilt;
// How close this is to the three edges of its triangle: 1 on an edge that is worn. See WGPropMeshes.worn().
varying vec3 rims;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 from_root = VERTEX - origin;
	is_shadow = 1.0 - COLOR.a;
	// Buildings go up from the ground. INSTANCE_CUSTOM.w is then minus the height they have.
	unbuilt = planted && INSTANCE_CUSTOM.w < 0.0 && is_shadow < 0.5 ? from_root.y + INSTANCE_CUSTOM.w : -100.0;
	facing = NORMAL;
	root = origin.xz;
	rims = CUSTOM0.rgb;
	vec2 foot = ground_shape(shape_map, origin.xz / world_size + 0.5, cells);
	waterline = show_water && foot.g > 0.0 ? (foot.r + foot.g) * height_scale : -100000.0;
	if (planted) {
		float d = length(vec3(origin.x - eye.x, eye.y, origin.z - eye.z));
		float s = INSTANCE_CUSTOM.x;
		// Three in four shrink away and the fourth takes their place before the patch below changes size.
		float grow = s > 0.0
				? mix(1.0, INSTANCE_CUSTOM.y * 2.0, smoothstep(SPLIT * s * 1.68, SPLIT * s * 1.98, d) * mod(max(INSTANCE_CUSTOM.w, 0.0), 2.0))
				: 1.0 - smoothstep(-s * 0.6, -s, d);
		// During a cutscene old growth withers where the event arrives, and new growth follows.
		if (scene_time.z > 0.5 && INSTANCE_CUSTOM.w > 1.5) {
			float here = scene_front(origin.xz / world_size + 0.5, scene_time.y);
			grow *= INSTANCE_CUSTOM.w > 3.5 ? smoothstep(0.45, 1.0, here) : 1.0 - smoothstep(0.0, 0.5, here);
		}
		from_root *= grow;
		if (is_shadow < 0.5) {
			float c = cos(INSTANCE_CUSTOM.z);
			float n = sin(INSTANCE_CUSTOM.z);
			from_root.xz = mat2(vec2(c, n), vec2(-n, c)) * from_root.xz;
			facing.xz = mat2(vec2(c, n), vec2(-n, c)) * facing.xz;
			from_root.y += foot.r * height_scale;
		}
		// Scenery has height 0 here. Moving parts of buildings are lifted by it.
		VERTEX = origin + from_root;
	}
	if (is_shadow > 0.5) {
		// Shadows lie on the ground, whatever its slope.
		vec2 shape = ground_shape(shape_map, VERTEX.xz / world_size + 0.5, cells);
		// The car floats, so its shadow lies on the water.
		VERTEX.y = (shape.r + (planted ? 0.0 : max(shape.g, 0.0))) * height_scale + 0.25 + length(VERTEX.xz - CAMERA_POSITION_WORLD.xz) * 0.004;
	}
	at = VERTEX;
}

void fragment() {
	if (unbuilt > -3.0) {
		// The top is as uneven as anything goblins build.
		vec2 post = floor((at.xz - root) / 2.2);
		if (unbuilt > -2.6 * fract(sin(dot(post, vec2(12.9, 78.2))) * 43758.5)) {
			discard;
		}
	}
	float far = length(at - CAMERA_POSITION_WORLD);
	vec3 result;
	if (is_shadow > 0.5) {
		// Skid marks are drawn heavier than shadows.
		if (stroke(drawn_at(FRAGCOORD.xy), 0.0) > (is_shadow > 0.9 ? 0.62 : 0.86)) {
			discard;
		}
		result = vec3(0.045, 0.034, 0.036);
	} else {
		vec3 n = normalize(facing);
		bool clean = planted && smooth_ink > 0.0;
		if (clean) {
			// Cut from flat sides. A little of the round form stays.
			vec3 side = normalize(cross(dFdx(at), dFdy(at)));
			n = normalize(mix(n, side * (dot(side, n) < 0.0 ? -1.0 : 1.0), 0.7));
		}
		vec3 sun = normalize(vec3(-1.0, 1.25, -1.0));
		vec3 paint = pow(COLOR.rgb, vec3(2.2));
		vec3 look = normalize(CAMERA_POSITION_WORLD - at);
		float lit = dot(n, sun) * 0.5 + 0.5;
		lit = lit * lit * 1.05 + 0.06;
		if (planted) {
			// Dabs of light and dark, like leaves and rough stone.
			vec3 dab = floor((at - vec3(root.x, 0.0, root.y)) / max(length(dFdx(at)) * 2.0 * max(smooth_ink, 1.0), 0.6));
			lit += (fract(sin(dot(dab, vec3(12.9, 78.2, 37.7))) * 43758.5) - 0.5) * (clean ? 0.0 : 0.26);
			lit *= 1.0 - texture(light_map, root / world_size + 0.5).b * 0.5;
		}
		result = paint * (clean ? clean_shade(lit) : sketch_shade(lit, FRAGCOORD.xy, 0.0));
		if (clean) {
			// Corners that stand out are worn bright. From far away the line is thinner than a pixel and fades.
			float pixel = far * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
			float wide = 0.17 / pixel;
			vec3 off = (1.0 - rims) / max(fwidth(rims), vec3(0.00001));
			float line = 1.0 - smoothstep(min(wide, 3.0) * 0.5, min(wide, 3.0) * 0.5 + 0.9, min(off.x, min(off.y, off.z)));
			line *= step(0.02, max(rims.x, max(rims.y, rims.z))) * clamp(wide * 1.3 - 0.35, 0.0, 1.0);
			result = mix(result, paint * 1.35 + vec3(0.10, 0.085, 0.06), line * (0.25 + 0.5 * smoothstep(0.25, 0.7, lit)));
		}
		float shine = pow(max(dot(n, normalize(sun + look)), 0.0), 40.0);
		result += gloss * vec3(0.9, 0.82, 0.62) * step(0.35, shine);
	}
	float depth = (waterline - at.y) / height_scale;
	if (depth > 0.0) {
		result *= sunk_light(depth);
	}
	if (submerged) {
		result = mix(murk, result, exp(-far / DIVE_CLEAR));
	} else {
		if (depth > 0.0) {
			result = through_water(result, depth / max((CAMERA_POSITION_WORLD.y - at.y) / far, 0.3), 0.14, clearness(far), true);
		}
		float reach = max(world_size * 0.55, eye.y * 3.2);
		result = mix(result, colour_in(haze, OUTPUT_IS_SRGB), (1.0 - exp(-pow(far / reach, 2.0))) * 0.42);
	}
	ALBEDO = finish(result, FRAGCOORD.xy, true, OUTPUT_IS_SRGB);
}
