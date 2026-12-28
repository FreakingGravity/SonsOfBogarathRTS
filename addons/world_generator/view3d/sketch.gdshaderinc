// Shared by everything drawn in the 3D view: colour conversion, pencil strokes and shading steps.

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

// Five shading steps. Each melts into the next with slanted strokes, crossed in the deepest shade.
vec3 sketch_shade(float lit, vec2 pixel_at, float wobble) {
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

// Everything in the drawn look ends here: a trace of dither, enough to look like pixels.
vec3 finish(vec3 c, vec2 pixel_at, bool drawn, bool stored) {
	if (!drawn) {
		return colour_out(c, stored);
	}
	vec2 cell = mod(floor(pixel_at), 2.0);
	float grid = (cell.x * 2.0 + abs(cell.x - cell.y) + 0.5) / 4.0 - 0.5;
	vec3 s = pow(max(c, vec3(0.0)), vec3(1.0 / 2.2));
	s = floor(s * 28.0 + 0.5 + grid * 0.3) / 28.0;
	return stored ? s : pow(s, vec3(2.2));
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
