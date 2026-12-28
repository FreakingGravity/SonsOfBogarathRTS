shader_type spatial;
// The ground does its own lighting: a few brushed steps, pencil hatching in the shade and ink on
// cliff edges. That looks the same in every renderer and costs very little.
render_mode unshaded, world_vertex_coords, fog_disabled;

uniform sampler2D shape_map : filter_linear, repeat_disable;
uniform sampler2D light_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D overlay : source_color, filter_linear, repeat_disable;
uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
uniform bool use_overlay = false;
uniform bool show_water = true;
uniform bool underground = false;
uniform float world_size = 16384.0;
uniform float cells = 1024.0;
uniform float height_scale = 2.0;
// Camera position along the map, with its height above the ground in y.
uniform vec3 eye;
uniform vec3 haze : source_color = vec3(0.72, 0.78, 0.76);
uniform vec3 cave_haze : source_color = vec3(0.055, 0.06, 0.065);
uniform vec3 ink : source_color = vec3(0.14, 0.11, 0.09);

const float PATCH = 64.0;
const float SPLIT = 2.5;

varying vec3 at;

// Smooth (cubic) read of the height texture, so slopes do not show the grid.
vec2 shape_smooth(vec2 uv) {
	vec2 p = uv * cells - 0.5;
	vec2 f = fract(p);
	p -= f;
	vec2 w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
	vec2 w1 = (4.0 - 6.0 * f * f + 3.0 * f * f * f) / 6.0;
	vec2 w3 = f * f * f / 6.0;
	vec2 w2 = 1.0 - w0 - w1 - w3;
	vec2 g0 = w0 + w1;
	vec2 g1 = w2 + w3;
	vec2 a = (p + w1 / g0 - 0.5) / cells;
	vec2 b = (p + w3 / g1 + 1.5) / cells;
	return (textureLod(shape_map, a, 0.0).rg * g0.x + textureLod(shape_map, vec2(b.x, a.y), 0.0).rg * g1.x) * g0.y
			+ (textureLod(shape_map, vec2(a.x, b.y), 0.0).rg * g0.x + textureLod(shape_map, b, 0.0).rg * g1.x) * g1.y;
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
	vec2 shape = shape_smooth(VERTEX.xz / world_size + 0.5);
	VERTEX.y = (shape.r + (show_water ? max(shape.g, 0.0) : 0.0)) * height_scale;
	NORMAL = vec3(0.0, 1.0, 0.0);
	at = VERTEX;
}

// Slanted pencil strokes whose spacing follows the size of a pixel, blended between two sizes.
float hatch(vec2 p, float pixel, float wobble) {
	float size = log2(max(pixel * 7.0, 0.5));
	float whole = floor(size);
	float line = (p.x + p.y * 0.8) + wobble * exp2(whole) * 1.4;
	float a = abs(fract(line / exp2(whole)) - 0.5) * 2.0;
	float b = abs(fract(line / exp2(whole + 1.0)) - 0.5) * 2.0;
	return mix(a, b, size - whole);
}

// The Compatibility renderer hands over colours as stored and shows them as written, so convert
// both ways here. The other renderers do it themselves.
vec3 colour_in(vec3 c, bool stored) {
	return stored ? pow(c, vec3(2.2)) : c;
}

vec3 colour_out(vec3 c, bool stored) {
	return stored ? pow(c, vec3(1.0 / 2.2)) : c;
}

void fragment() {
	vec2 uv = at.xz / world_size + 0.5;
	float pixel = max(length(dFdx(at.xz)), length(dFdy(at.xz)));
	float far = length(at - CAMERA_POSITION_WORLD);

	vec2 soft = texture(brush, at.xz / 1900.0).rg;
	vec2 mid = texture(brush, at.xz / 260.0 + 0.37).rg;
	vec2 near = texture(brush, at.xz / 34.0 + 0.71).rg;
	float close = 1.0 - smoothstep(0.08, 0.7, pixel);
	float closer = 1.0 - smoothstep(1.0, 9.0, pixel);

	vec2 shape = texture(shape_map, uv).rg;
	vec4 light = texture(light_map, uv);
	vec2 slope = light.xy * height_scale;
	// Brush strokes also bend the surface a little, so near ground is not smooth plastic.
	slope += ((mid - 0.5) * 0.35 * closer + (near - 0.5) * 0.45 * close);
	float steep = length(slope);
	vec3 normal = normalize(vec3(-slope.x, 1.0, -slope.y));

	// Biomes melt into each other along a brushed edge.
	vec2 wander = (vec2(mid.r, texture(brush, at.zx / 260.0 + 0.11).r) - 0.5) * 2.6 / cells;
	vec4 ground = texture(color_map, uv + wander);
	vec3 paint = colour_in(ground.rgb, OUTPUT_IS_SRGB);
	paint *= 1.0 + (soft.r - 0.5) * 0.35 + (mid.g - 0.5) * 0.34 * closer + (near.r - 0.5) * 0.5 * close;
	paint = mix(paint, paint.gbr, (soft.g - 0.5) * 0.12);

	vec3 stone = mix(vec3(0.19, 0.16, 0.13), vec3(0.40, 0.355, 0.30), mid.r * 0.6 + near.g * 0.4 * close + 0.2 * (1.0 - close));
	// Layers in the rock follow the height, like strata.
	stone *= 0.86 + 0.28 * smoothstep(0.35, 0.65, texture(brush, vec2(at.y / 90.0 + mid.r * 0.25, 0.3)).r);
	stone = mix(stone, paint, 0.22);
	float rock = smoothstep(0.62, 1.0, steep + (mid.r - 0.5) * 0.5);
	paint = mix(paint, stone, rock);
	if (underground) {
		// Solid rock is cut open, so its top is plain and dark.
		paint = mix(vec3(0.022, 0.024, 0.023) * (0.6 + mid.r * 0.9), paint, max(smoothstep(0.35, 0.65, ground.a), rock * 0.8));
	}

	float wet = show_water ? smoothstep(0.0, 0.35, shape.g + (near.r - 0.5) * 0.3 * close) : 0.0;
	// Cliff walls that rise out of the water stay rock.
	wet *= 1.0 - smoothstep(1.0, 3.0, at.y / height_scale - shape.r - max(shape.g, 0.0));
	vec3 sun = normalize(vec3(-1.0, 1.25, -1.0));
	float lit = clamp(dot(normal, sun), 0.0, 1.0);
	lit = mix(lit, 0.62, wet);
	float shadow = light.b * (1.0 - wet * 0.6);
	float hollow = light.a * (1.0 - wet);
	lit = lit * (1.0 - shadow * 0.62) * (1.0 - hollow * 0.3);

	// Five steps with a narrow blend, hatched where one step meets the next.
	float pencil = hatch(at.xz, pixel, mid.r * 2.0 + near.r * close);
	float tone = lit * 5.0 + (pencil - 0.5) * 0.75 + (mid.g - 0.5) * 0.5 * closer;
	float base = floor(tone);
	tone = (base + smoothstep(0.3, 0.7, tone - base)) / 5.0;
	vec3 shade = mix(vec3(0.22, 0.19, 0.25), vec3(1.08, 1.03, 0.93), clamp(tone * 1.3, 0.0, 1.0));

	if (use_overlay) {
		paint = colour_in(texture(overlay, uv).rgb, OUTPUT_IS_SRGB);
		wet = 0.0;
		shade = mix(vec3(1.0), shade, 0.35);
	}

	if (wet > 0.0) {
		float deep = 1.0 - exp(-max(shape.g, 0.0) / 34.0);
		vec3 water = mix(vec3(0.13, 0.42, 0.47), vec3(0.030, 0.125, 0.215), deep);
		water *= 0.93 + (soft.r - 0.5) * 0.3 + (mid.g - 0.5) * 0.16 * closer;
		// The bed shows through where it is shallow.
		water = mix(paint * vec3(0.55, 0.8, 0.85), water, clamp(0.42 + deep * 0.75, 0.0, 1.0));
		float glint = smoothstep(0.66, 0.74, near.g * 0.6 + mid.r * 0.45) * close;
		water += glint * 0.10;
		float shore = (1.0 - smoothstep(0.35, 1.6, shape.g + (mid.r - 0.5) * 1.2)) * (1.0 - smoothstep(4.0, 16.0, pixel));
		water = mix(water, vec3(0.72, 0.82, 0.78), shore * 0.55);
		paint = mix(paint, water, wet);
	}

	vec3 result = paint * shade;
	if (!use_overlay) {
		// Ink along the edge where a slope turns into a cliff.
		float edge = smoothstep(0.55, 0.8, steep) * (1.0 - smoothstep(0.95, 1.35, steep));
		result = mix(result, colour_in(ink, OUTPUT_IS_SRGB) * 0.45, edge * 0.5 * (1.0 - wet));
	}
	vec3 air = colour_in(underground ? cave_haze : haze, OUTPUT_IS_SRGB);
	float reach = max(world_size * 0.55, eye.y * 3.2);
	ALBEDO = colour_out(mix(result, air, (1.0 - exp(-pow(far / reach, 2.0))) * 0.5), OUTPUT_IS_SRGB);
}
