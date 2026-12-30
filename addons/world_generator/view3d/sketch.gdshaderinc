// Shared by everything drawn in the 3D view: colour conversion, pencil strokes and shading steps.

// 0 looks like pixels. Anything else draws smoothly, and is how many screen pixels one stroke is wide.
uniform float smooth_ink = 0.0;

// The place on the screen that strokes are measured in.
vec2 drawn_at(vec2 pixel_at) {
	return smooth_ink > 0.0 ? pixel_at / smooth_ink : pixel_at;
}

// The Compatibility renderer hands over colours as stored and shows them as written, so convert
// both ways here. The other renderers do it themselves.
vec3 colour_in(vec3 c, bool stored) {
	return stored ? pow(c, vec3(2.2)) : c;
}

vec3 colour_out(vec3 c, bool stored) {
	return stored ? pow(max(c, vec3(0.0)), vec3(1.0 / 2.2)) : c;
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

// Strokes in whole art pixels, for the Sons of Bogarath look. 0 is the middle of a stroke.
float stroke(vec2 pixel_at, float wobble) {
	return abs(fract((pixel_at.x + pixel_at.y + wobble * 5.0) / 5.0) - 0.5) * 2.0;
}

float cross_stroke(vec2 pixel_at, float wobble) {
	return abs(fract((pixel_at.x - pixel_at.y + wobble * 5.0) / 5.0) - 0.5) * 2.0;
}

// Clean tones for a smooth picture. Shadows lean violet and light leans gold.
vec3 clean_shade(float lit) {
	float tone = clamp(lit, 0.0, 1.0) * 6.0;
	float soft = clamp(fwidth(tone), 0.03, 0.5);
	float base = floor(tone);
	tone = base + smoothstep(0.5 - soft, 0.5 + soft, tone - base);
	return mix(vec3(0.20, 0.13, 0.19), vec3(1.18, 1.06, 0.82), clamp(tone / 5.2, 0.0, 1.0));
}

// Five shading steps. Each melts into the next with slanted strokes, crossed in the deepest shade.
vec3 sketch_shade(float lit, vec2 screen_at, float wobble) {
	vec2 pixel_at = drawn_at(screen_at);
	float tone = clamp(lit, 0.0, 1.0) * 5.0;
	float base = floor(tone);
	float part = tone - base;
	float line = stroke(pixel_at, wobble);
	float step_up = smoothstep(line - 0.18, line + 0.18, part * 2.4 - 0.7);
	tone = base + step_up;
	tone -= (1.0 - smoothstep(0.15, 0.45, cross_stroke(pixel_at, wobble))) * (1.0 - smoothstep(0.9, 1.7, tone)) * 0.7;
	// Shadows lean violet-brown and light leans gold.
	return mix(vec3(0.19, 0.125, 0.165), vec3(1.16, 1.04, 0.80), clamp(tone / 4.2, 0.0, 1.0));
}

// --- Water. Lengths are in metres of water, with the height scale taken out. ---

const vec3 WATER_SHALLOW = vec3(0.13, 0.42, 0.47);
const vec3 WATER_DEEP = vec3(0.030, 0.125, 0.215);
// How far light travels before most of it is gone: from close by, and from high above the map.
const float CLEAR_NEAR = 240.0;
const float CLEAR_FAR = 55.0;
// Under water the eye adapts, so the view reaches further. In world units.
const float DIVE_CLEAR = 1000.0;

vec3 water_tint(bool drawn) {
	return drawn ? vec3(1.0, 0.90, 0.72) : vec3(0.83);
}

// What is left of a colour after looking down through water. Least is how much the water always hides.
vec3 through_water(vec3 seen, float path, float least, float clear, bool drawn) {
	vec3 body = mix(WATER_SHALLOW, WATER_DEEP, 1.0 - exp(-path / (clear * 0.6))) * water_tint(drawn);
	return mix(body, seen * vec3(0.58, 0.84, 0.88), (1.0 - least) * exp(-path / clear));
}

float clearness(float far) {
	return mix(CLEAR_NEAR, CLEAR_FAR, smoothstep(900.0, 7000.0, far));
}

// Sunlight fades and turns blue on the way down to the bed.
vec3 sunk_light(float depth) {
	return mix(vec3(0.16, 0.30, 0.42), vec3(1.0), exp(-max(depth, 0.0) / vec3(70.0, 120.0, 150.0)));
}

// --- Cutscenes. All of this rests while scene_time.z is 0. See wg_cutscene.gd. ---

// The ground as it will be when the event is over.
uniform sampler2D next_shape : filter_linear, repeat_disable;
// Middle and reach of the event along the map, and whether the ground changes from the middle out.
uniform vec4 scene_spot = vec4(0.5, 0.5, 1.0, 0.0);
// How far along the ground is, how far along its colours are, and 1 while a cutscene runs.
uniform vec4 scene_time = vec4(0.0);
// A swell that runs over the ground: distance from the middle, width, and height in metres.
uniform vec4 scene_wave = vec4(0.0);
uniform vec3 scene_tint = vec3(1.0);
uniform vec3 scene_flash = vec3(0.0);

// 0 before the event has reached a place, 1 after.
float scene_front(vec2 uv, float done) {
	vec2 way = (uv - scene_spot.xy) / scene_spot.z;
	float d = min(length(way), 1.0);
	d += 0.035 * (sin(way.x * 17.0 + way.y * 9.0) + sin(way.y * 23.0 - way.x * 13.0)) * smoothstep(0.0, 0.3, d);
	return done >= 1.0 ? 1.0 : smoothstep(0.0, 0.14, done * 1.24 - d) * step(0.0001, done);
}

float scene_ground(vec2 uv) {
	return scene_spot.w > 0.5 ? scene_front(uv, scene_time.x) : scene_time.x;
}

// Everything in the drawn look ends here: a trace of dither, enough to look like pixels, unless it is smooth.
vec3 pixels(vec3 c, vec2 pixel_at, bool drawn, bool stored) {
	if (!drawn) {
		return colour_out(c, stored);
	}
	vec2 cell = mod(floor(pixel_at), 2.0);
	float grid = (cell.x * 2.0 + abs(cell.x - cell.y) + 0.5) / 4.0 - 0.5;
	vec3 s = pow(max(c, vec3(0.0)), vec3(1.0 / 2.2));
	s = floor(s * 28.0 + 0.5 + grid * 0.3) / 28.0;
	if (smooth_ink > 0.0) {
		return colour_out(c, stored);
	}
	return stored ? s : pow(s, vec3(2.2));
}

// The same in the light of a cutscene.
vec3 finish(vec3 c, vec2 pixel_at, bool drawn, bool stored) {
	return pixels(c * scene_tint + scene_flash, pixel_at, drawn, stored);
}

// Smooth (cubic) read of the height texture, so slopes do not show the grid.
vec2 smooth_shape(sampler2D map, vec2 uv, float cell_count) {
	vec2 p = uv * cell_count - 0.5;
	vec2 f = fract(p);
	p -= f;
	vec2 w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
	vec2 w1 = (4.0 - 6.0 * f * f + 3.0 * f * f * f) / 6.0;
	vec2 w3 = f * f * f / 6.0;
	vec2 w2 = 1.0 - w0 - w1 - w3;
	vec2 g0 = w0 + w1;
	vec2 g1 = w2 + w3;
	vec2 a = (p + w1 / g0 - 0.5) / cell_count;
	vec2 b = (p + w3 / g1 + 1.5) / cell_count;
	return (textureLod(map, a, 0.0).rg * g0.x + textureLod(map, vec2(b.x, a.y), 0.0).rg * g1.x) * g0.y
			+ (textureLod(map, vec2(a.x, b.y), 0.0).rg * g0.x + textureLod(map, b, 0.0).rg * g1.x) * g1.y;
}

// The drawn ground and water depth, also while a cutscene is changing them.
vec2 ground_shape(sampler2D map, vec2 uv, float cell_count) {
	vec2 now = smooth_shape(map, uv, cell_count);
	if (scene_time.z > 0.5) {
		now = mix(now, smooth_shape(next_shape, uv, cell_count), scene_ground(uv));
		float off = (length(uv - scene_spot.xy) - scene_wave.x) / max(scene_wave.y, 0.00001);
		now.r += scene_wave.z * exp(-off * off);
	}
	return now;
}

vec2 rough_shape(sampler2D map, vec2 uv) {
	vec2 now = texture(map, uv).rg;
	return scene_time.z > 0.5 ? mix(now, texture(next_shape, uv).rg, scene_ground(uv)) : now;
}
