shader_type spatial;
// The ground does its own lighting: a few brushed steps, pencil hatching in the shade and ink on
// cliff edges. That looks the same in every renderer and costs very little.
render_mode unshaded, world_vertex_coords, fog_disabled;

#include "sketch.gdshaderinc"
#include "aim.gdshaderinc"

uniform sampler2D shape_map : filter_linear, repeat_disable;
uniform sampler2D light_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// Shading and colours after a cutscene.
uniform sampler2D next_light : filter_linear_mipmap, repeat_disable;
uniform sampler2D next_color : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D overlay : source_color, filter_linear, repeat_disable;
uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
uniform bool use_overlay = false;
uniform bool show_water = true;
uniform bool underground = false;
// The Sons of Bogarath look: hard pencil steps, warm light and stronger ink.
uniform bool sketch = false;
// True while the camera is under water, and the colour everything fades into there.
uniform bool submerged = false;
uniform vec3 murk = vec3(0.05, 0.2, 0.28);
uniform float world_size = 16384.0;
uniform float cells = 1024.0;
uniform float height_scale = 2.0;
// Camera position along the map, with its height above the ground in y.
uniform vec3 eye;
uniform vec3 haze : source_color = vec3(0.72, 0.78, 0.76);
uniform vec3 cave_haze : source_color = vec3(0.055, 0.06, 0.065);
// Part of the map under a brush, whose slopes are read from the heights until they are baked again.
uniform vec4 live_area = vec4(2.0);
// The brush: its middle along the map and its radius, in metres.
uniform vec3 ring = vec3(0.0);
// What towers cover: middle and reach in metres, then 0 for ballistas, 1 for nets and 2 for lookouts, and 4 more for those that
// can't do anything yet.
const int COVERS = 48;
uniform vec4 covers[COVERS];
uniform int cover_count = 0;
uniform vec3 cover_colors[3] : source_color;
uniform vec3 ink : source_color = vec3(0.14, 0.11, 0.09);

// Ground that towns have worn bare (red) and paved (green), one picture for each, and its middle and reach in metres.
const int TOWNS = 12;
uniform sampler2DArray bare : filter_linear, repeat_disable;
uniform vec4 bare_spots[TOWNS];
uniform int bare_count = 0;
uniform vec3 trail : source_color = vec3(0.769, 0.604, 0.384);
uniform vec3 paving : source_color = vec3(0.50, 0.53, 0.56);
uniform vec3 mud : source_color = vec3(0.518, 0.337, 0.204);

const float PATCH = 64.0;
const float SPLIT = 2.5;

varying vec3 at;

// Areas of the same sort flow into one, so the line around them shows where the gaps are.
vec3 covered(vec3 result, vec2 spot, float pixel, bool srgb) {
	float width = max(pixel * 1.1, 2.2);
	for (int sort = 0; sort < 3; sort++) {
		float ready = 1e6;
		float idle = 1e6;
		for (int i = 0; i < cover_count; i++) {
			float what = covers[i].w;
			if (int(mod(what, 4.0)) == sort) {
				float off = distance(spot, covers[i].xy) - covers[i].z;
				if (what < 4.0) {
					ready = min(ready, off);
				} else {
					idle = min(idle, off);
				}
			}
		}
		vec3 tint = colour_in(cover_colors[sort], srgb);
		// Lookouts see far. Without colour inside, they don't drown the rest.
		result = mix(result, tint, ready < 0.0 && sort < 2 ? 0.13 : 0.0);
		float dash = sort == 2 ? step(0.4, fract((spot.x + spot.y) / max(pixel * 18.0, 36.0))) : 1.0;
		float dots = step(0.55, fract((spot.x - spot.y) / max(pixel * 9.0, 18.0)));
		float line = max((1.0 - smoothstep(width * 0.8, width * 1.3, abs(ready))) * dash, (1.0 - smoothstep(width * 0.6, width, abs(idle))) * dots * 0.75);
		float rim = (1.0 - smoothstep(width * 1.7, width * 2.4, abs(ready))) * dash;
		result = mix(mix(result, vec3(0.02), rim * 0.5), tint, line);
	}
	return result;
}

void vertex() {
	float s = INSTANCE_CUSTOM.x;
	vec2 corner = MODEL_MATRIX[3].xz;
	vec2 grid = floor((VERTEX.xz - corner) / s * PATCH + 0.5);
	float d = length(vec3(VERTEX.x - eye.x, eye.y, VERTEX.z - eye.z));
	// Slide odd points onto their neighbours until this patch matches the next size up.
	float fade = smoothstep(SPLIT * s * 1.68, SPLIT * s * 1.98, d) * INSTANCE_CUSTOM.y;
	grid -= mod(grid, 2.0) * fade;
	VERTEX.xz = corner + grid / PATCH * s;
	vec2 shape = ground_shape(shape_map, VERTEX.xz / world_size + 0.5, cells);
	// Always the ground. Water has its own surface in water.gdshader.
	VERTEX.y = shape.r * height_scale;
	NORMAL = vec3(0.0, 1.0, 0.0);
	at = VERTEX;
}

void fragment() {
	vec2 uv = at.xz / world_size + 0.5;
	float pixel = max(length(dFdx(at.xz)), length(dFdy(at.xz))) * max(smooth_ink, 1.0);
	float far = length(at - CAMERA_POSITION_WORLD);

	vec2 soft = texture(brush, at.xz / 1900.0).rg;
	vec2 mid = texture(brush, at.xz / 260.0 + 0.37).rg;
	vec2 near = texture(brush, at.xz / 34.0 + 0.71).rg;
	float close = 1.0 - smoothstep(0.08, 0.7, pixel);
	float closer = 1.0 - smoothstep(1.0, 9.0, pixel);

	// Close by, follow the drawn ground exactly, so the shoreline sits where the water meets it.
	vec2 shape = pixel < 5.0 ? ground_shape(shape_map, uv, cells) : rough_shape(shape_map, uv);
	vec4 light = texture(light_map, uv);
	if (scene_time.z > 0.5) {
		light = mix(light, texture(next_light, uv), scene_ground(uv));
	}
	vec2 slope = light.xy * height_scale;
	if (uv.x > live_area.x && uv.y > live_area.y && uv.x < live_area.z && uv.y < live_area.w) {
		vec2 cell = vec2(1.0 / cells, 0.0);
		slope = vec2(texture(shape_map, uv + cell).r - texture(shape_map, uv - cell).r,
				texture(shape_map, uv + cell.yx).r - texture(shape_map, uv - cell.yx).r) * height_scale * cells / (2.0 * world_size);
	}
	// Brush strokes also bend the surface a little, so near ground is not smooth plastic.
	slope += ((mid - 0.5) * 0.35 * closer + (near - 0.5) * 0.45 * close);
	float steep = length(slope);
	vec3 normal = normalize(vec3(-slope.x, 1.0, -slope.y));

	// Biomes melt into each other along a brushed edge.
	vec2 wander = (vec2(mid.r, texture(brush, at.zx / 260.0 + 0.11).r) - 0.5) * 2.6 / cells;
	vec4 ground = texture(color_map, uv + wander);
	if (scene_time.z > 0.5) {
		ground = mix(ground, texture(next_color, uv + wander), scene_front(uv + wander * 3.0, scene_time.y));
	}
	vec3 paint = colour_in(ground.rgb, OUTPUT_IS_SRGB);
	paint *= 1.0 + (soft.r - 0.5) * 0.35 + (mid.g - 0.5) * 0.34 * closer + (near.r - 0.5) * 0.5 * close;
	paint = mix(paint, paint.gbr, (soft.g - 0.5) * 0.12);

	// Trodden ground has a ragged edge, with tufts left between the trails.
	float worn = 0.0;
	float laid = 0.0;
	if (bare_count > 0 && !use_overlay) {
		vec2 stray = at.xz + (vec2(mid.r, mid.g) - 0.5) * 11.0;
		for (int i = 0; i < bare_count; i++) {
			vec2 q = (stray - bare_spots[i].xy) / (2.0 * bare_spots[i].z) + 0.5;
			if (bare_spots[i].w > 0.0 && q.x > 0.0 && q.y > 0.0 && q.x < 1.0 && q.y < 1.0) {
				worn = max(worn, textureLod(bare, vec3(q, float(i)), 0.0).r);
				// Stones have a straighter edge than mud.
				laid = max(laid, textureLod(bare, vec3(mix(q, (at.xz - bare_spots[i].xy) / (2.0 * bare_spots[i].z) + 0.5, 0.8), float(i)), 0.0).g);
			}
		}
		if (worn > 0.02) {
			float edge = worn + (mid.r - 0.5) * 0.3 * closer + (near.r - 0.5) * 0.45 * close;
			vec3 dirt = mix(colour_in(mud, OUTPUT_IS_SRGB), colour_in(trail, OUTPUT_IS_SRGB), smoothstep(0.35, 0.85, edge + (near.g - 0.5) * 0.5 * close));
			// The dust is mostly the land it comes from, only paler and drier.
			dirt = mix(dirt, paint * (dot(dirt, vec3(0.34)) / max(dot(paint, vec3(0.34)), 0.02)), 0.5) * 0.88;
			dirt *= 1.0 + (mid.g - 0.5) * 0.3 * closer + (near.r - 0.5) * 0.35 * close;
			worn = smoothstep(0.24, 0.66, edge);
			paint = mix(paint, dirt, worn * 0.78);
			laid = smoothstep(0.35, 0.6, laid + (near.r - 0.5) * 0.3 * close);
			if (laid > 0.0) {
				// Rows of flat stones, each a little different. From far away only their color is left.
				vec2 row = at.xz / vec2(3.4, 2.4);
				row.x += 0.5 * mod(floor(row.y), 2.0) + (mid.r - 0.5) * 0.5;
				vec2 rest = abs(fract(row) - 0.5);
				float gap = smoothstep(0.36, 0.47, max(rest.x, rest.y)) * (1.0 - smoothstep(0.7, 1.8, pixel));
				float each = fract(sin(dot(floor(row), vec2(12.9, 78.2))) * 43758.5) - 0.5;
				vec3 stones = colour_in(paving, OUTPUT_IS_SRGB) * (1.0 + each * 0.3 * closer + (near.g - 0.5) * 0.2 * close);
				paint = mix(paint, mix(stones, dirt * 0.6, gap), laid * 0.92);
			}
		} else {
			worn = 0.0;
		}
	}

	vec3 stone = mix(vec3(0.19, 0.16, 0.13), vec3(0.40, 0.355, 0.30), mid.r * 0.6 + near.g * 0.4 * close + 0.2 * (1.0 - close));
	// Layers in the rock follow the height, like strata.
	stone *= 0.86 + 0.28 * smoothstep(0.35, 0.65, texture(brush, vec2(at.y / 90.0 + mid.r * 0.25, 0.3)).r);
	stone = mix(stone, paint, 0.22);
	float rock = smoothstep(0.62, 1.0, steep + (mid.r - 0.5) * 0.5);
	rock *= 1.0 - worn * 0.7;
	paint = mix(paint, stone, rock);
	if (underground) {
		// Solid rock is cut open, so its top is plain and dark.
		paint = mix(vec3(0.022, 0.024, 0.023) * (0.6 + mid.r * 0.9), paint, max(smoothstep(0.35, 0.65, ground.a), rock * 0.8));
	}

	// Depth of the water over this spot, in metres.
	float depth = show_water && !use_overlay ? shape.g : 0.0;
	float wet = show_water && !use_overlay ? smoothstep(0.0, 0.35, shape.g + (near.r - 0.5) * 0.3 * close) : 0.0;
	vec3 sun = normalize(vec3(-1.0, 1.25, -1.0));
	float lit = clamp(dot(normal, sun), 0.0, 1.0);
	float shadow = light.b * (1.0 - wet * 0.5);
	float hollow = light.a;
	lit = lit * (1.0 - shadow * 0.62) * (1.0 - hollow * 0.3);

	// Five steps with a narrow blend, hatched where one step meets the next.
	float pencil = hatch(at.xz, pixel, mid.r * 2.0 + near.r * close);
	float tone = lit * 5.0 + (pencil - 0.5) * 0.75 + (mid.g - 0.5) * 0.5 * closer;
	float base = floor(tone);
	tone = (base + smoothstep(0.3, 0.7, tone - base)) / 5.0;
	vec3 shade = mix(vec3(0.22, 0.19, 0.25), vec3(1.08, 1.03, 0.93), clamp(tone * 1.3, 0.0, 1.0));

	if (sketch) {
		// Muted a little, and warmer, like paint over a pencil drawing.
		paint = mix(vec3(dot(paint, vec3(0.3, 0.55, 0.15))), paint, 0.88) * vec3(1.10, 1.0, 0.84);
		shade = sketch_shade(lit * 1.12 + (mid.g - 0.5) * 0.12 * closer + (near.g - 0.5) * 0.16 * close, FRAGCOORD.xy, mid.r * 0.6);
	}

	if (use_overlay) {
		paint = colour_in(texture(overlay, uv).rgb, OUTPUT_IS_SRGB);
		shade = mix(vec3(1.0), shade, 0.35);
	}

	vec3 result = paint * shade;
	if (!use_overlay) {
		// Ink along the edge where a slope turns into a cliff.
		float edge = smoothstep(0.55, 0.8, steep) * (1.0 - smoothstep(0.95, 1.35, steep));
		edge *= sketch ? 1.35 : 1.0;
		result = mix(result, colour_in(ink, OUTPUT_IS_SRGB) * 0.45, edge * 0.5);
	}

	vec3 way = normalize(at - CAMERA_POSITION_WORLD);
	if (wet > 0.0) {
		vec3 bed = result * sunk_light(depth);
		// Light that ripples over a shallow bed.
		float web = abs(mid.r - 0.5) + abs(near.g - 0.5) * 0.5;
		bed *= 1.0 + (1.0 - smoothstep(0.02, 0.07, web)) * close * 0.55 * exp(-depth / 18.0);
		if (!submerged) {
			// From far away even a brook has to read as water.
			float least = mix(0.14, 0.42, smoothstep(1.5, 14.0, pixel));
			bed = through_water(bed, depth / max(-way.y, 0.3), least, clearness(far), sketch);
			// The map sinks into open water at its border.
			vec2 rim = abs(uv - 0.5) * 2.0;
			bed = mix(bed, WATER_DEEP * water_tint(sketch), underground ? 0.0 : smoothstep(0.94, 0.995, max(rim.x, rim.y)));
		}
		result = mix(result, bed, wet);
	}

	if (submerged) {
		result = mix(murk, result, exp(-far / DIVE_CLEAR));
	} else {
		vec3 air = colour_in(underground ? cave_haze : haze, OUTPUT_IS_SRGB);
		float reach = max(world_size * 0.55, eye.y * 3.2);
		result = mix(result, air, (1.0 - exp(-pow(far / reach, 2.0))) * (sketch ? 0.42 : 0.5));
	}
	if (ring.z > 0.0) {
		float band = abs(length(at.xz - ring.xy) - ring.z);
		float width = max(pixel, ring.z * 0.008);
		result = mix(result, vec3(0.02), 0.6 * (1.0 - smoothstep(width * 1.2, width * 1.9, band)));
		result = mix(result, vec3(0.95, 0.85, 0.55), 1.0 - smoothstep(width * 0.5, width * 0.9, band));
	}
	if (cover_count > 0) {
		result = covered(result, at.xz, pixel, OUTPUT_IS_SRGB);
	}
	vec4 mark = aim_mark(at.xz, uv, pixel, drawn_at(FRAGCOORD.xy), TIME, OUTPUT_IS_SRGB);
	result = mix(result, mark.rgb, mark.a);
	ALBEDO = finish(result, FRAGCOORD.xy, sketch, OUTPUT_IS_SRGB);
}
