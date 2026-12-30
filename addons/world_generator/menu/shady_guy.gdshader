shader_type spatial;
// The painted look of the Small Farm game, for its model of the Shady Guy (menu/shady_guy.res). Brushed color and five
// shading steps, as over there. Pencil strokes blend the steps when the pixelated look is on. In a smooth picture
// the steps have clean edges, like everything else in the world.
render_mode cull_disabled, specular_disabled, ambient_light_disabled;
uniform float calm = 0.0;
uniform float night = 0.0;
uniform float smooth_ink = 0.0;                         // see WGView3D.smoothen()
// How much of him the light in the cellar reaches.
uniform vec3 room = vec3(1.0);
varying vec3 paint_at;
varying flat vec3 info;                                 // glow, material, id
varying vec3 base;
varying float level;
varying float sky;
varying float shade;
float h3(vec3 p) { p = fract(p * vec3(.1031, .103, .0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float ns(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f); vec2 e = vec2(0, 1);
	return mix(mix(mix(h3(i), h3(i + e.yxx), f.x), mix(h3(i + e.xyx), h3(i + e.yyx), f.x), f.y), mix(mix(h3(i + e.xxy), h3(i + e.yxy), f.x), mix(h3(i + e.xyy), h3(i + 1.), f.x), f.y), f.z);
}
float brush(vec3 p, int k) {
	float broad = ns(p * .22 + 9.) - .5;
	if (k == 1) { float a = ns(p * vec3(1.5)), b = ns(p * vec3(.6) + 5.); return (a - .5) * 1.1 + (b - .5) * .7 - smoothstep(.72, .8, ns(p * vec3(2.1) + 20.)) * .45; }
	if (k == 2) { vec2 q = p.xz; float a = ns(vec3(q.x * 1.25 + q.y * .45, 3., q.y * .42 - q.x * .1)), b = ns(vec3(q.x * .9 - q.y * .35, 8., q.y * .38)); return (a - .5) * .95 + (b - .5) * .7 + broad * .9; }
	if (k == 3) { float a = ns(vec3(p.x * 1.15, p.y * 1.6, 1.)), b = ns(vec3(p.x * 2.3, p.y * 2.5, 7.)); return (a - .5) * 1.1 + (b - .5) * .6; }
	if (k == 4) { return (ns(p * 1.1) - .5) * .5 + broad * .4; }
	if (k == 5) { float a = ns(p * vec3(.75)), b = ns(p * vec3(1.5) + 4.); return smoothstep(.35, .65, a) * .7 - .35 + (b - .5) * .8; }
	vec3 w = p + vec3(ns(p * .5), ns(p * .5 + 7.), 0.) * 2.; float a = ns(vec3(w.x * .95 + w.y * .4, w.y * .4, w.z * .9)), b = ns(p * 1.6);
	return (a - .5) * .85 + (b - .5) * .4 + broad * .6;
}
const float BA[16] = {0., 8., 2., 10., 12., 4., 14., 6., 3., 11., 1., 9., 15., 7., 13., 5.};
float bayer(ivec2 p) { return (BA[(p.y & 3) * 4 + (p.x & 3)] + .5) / 16.; }
float h2(vec2 p) { p = fract(p * vec2(.1031, .103)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.3); }
float hatch(vec2 p, float k) {
	float wob = floor(h2(floor(p / vec2(9., 7.))) * 1.6), a = fract((p.x + p.y + wob) / 4.), b = fract((p.x - p.y + wob) / 4.);
	a = abs(a - .5) * 2.; b = abs(b - .5) * 2.; return clamp(mix(a, min(a, b), step(k, .5) * .8) * .92 + h2(p) * .08, .03, .97);
}
vec3 lin(vec3 c) { return mix(pow((c + .055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(.04045))); }
void vertex() {
	paint_at = CUSTOM0.xyz; info = vec3(UV, UV2.x);
	// He breathes, and shifts his weight now and then.
	float w = clamp((VERTEX.y - 14.) / 36., 0., 1.), b = sin(TIME * 1.5);
	VERTEX.y += b * .3 * w; VERTEX.x += sin(TIME * .55) * .5 * w * w; VERTEX.z += b * .2 * w;
}
void fragment() {
	int k = int(info.y + .5); vec3 c = COLOR.rgb, v = normalize(VIEW), n = normalize(NORMAL);
	float br = info.x > .5 || k == 6 || k == 7 || k == 10 ? 0. : mix(brush(paint_at, k), (ns(paint_at * .22 + 9.) - .5) * 1.1, calm * .65);
	float amt = k == 1 ? .34 : k == 2 ? .3 : k == 3 ? .3 : k == 4 ? .24 : k == 5 ? .34 : .27;
	base = c * (1. + br * amt) + br * vec3(.035, .012, -.03); level = -1.;
	float f = max(dot(n, v), 0.), t = smooth_ink > 0. ? TIME : floor(TIME * 15.) / 15.;
	if (k == 7) { float pu = .5 + .5 * sin(t * 1.6 + info.z * .7); base = mix(c * .6, c * 1.12 + .03, smoothstep(.15, .85, f)); base = mix(base, mix(c, vec3(1., .8, 1.), .6), smoothstep(.6, 1., f) * (.15 + .3 * pu)); level = .8; }
	if (k == 9 && c.b > c.g + .04) { base = mix(vec3(.774, .34, 1.), vec3(1.), smoothstep(.36, .86, c.g)); level = .85; }
	if (k == 6 || k == 10) {
		vec3 o = normalize(paint_at), up = normalize(vec3(sin(t * 2.1 + info.z * 1.7) * .24, 1., cos(t * 1.7 + info.z) * .2));
		float hh = k == 10 ? -1. : dot(o, up) - .14 - .035 * sin(o.x * 7. + t * 5.), s1 = ns(paint_at * .3 + vec3(t * .12, -t * .2, info.z));
		base = hh < 0. ? mix(mix(c * .5, c * 1.25, smoothstep(.35, .7, s1)), mix(c, vec3(1.), .7), smoothstep(-.075, -.05, hh) * step(hh, .5)) : mix(c, vec3(.95, .93, .9), .72) * .85;
		base = mix(base, mix(c, vec3(1., .96, .9), .7), smoothstep(.52, .2, f) * .75); base = mix(base, vec3(1.), step(.95, dot(n, normalize(v + vec3(-.7, .9, .1))))); level = .72;
	}
	if (info.x > .5) { level = 1.; }
	sky = .5 + .5 * (INV_VIEW_MATRIX * vec4(n, 0.)).y; float ao = COLOR.a;
	sky = (sky * .2 + .1) * mix(.55, 1., ao) + br * .05 + (k == 8 ? .12 : 0.); ALBEDO = vec3(1.); ROUGHNESS = 1.;
	base = clamp(base, 0., 1.); shade = mix(.55, 1., ao);
}
void light() {
	float key = max(dot(NORMAL, LIGHT), 0.) * ATTENUATION, L = max(level, key * .72 * shade + sky); L = mix(L, L * .74, night);
	ivec2 p = ivec2(FRAGCOORD.xy); float v = clamp(L, 0., 1.) * 4.6, k = floor(v), f = smoothstep(.12 + .2 * calm, .88 - .2 * calm, v - k);
	if (smooth_ink > 0.) { float soft = clamp(fwidth(v), .03, .5); k += smoothstep(.5 - soft, .5 + soft, v - k); }
	else { k += step(mix(bayer(p), hatch(vec2(p), k), .98), f); }
	vec3 ramp = mix(vec3(.36, .27, .36), vec3(.55, .43, .46), clamp(k, 0., 1.));
	ramp = mix(ramp, vec3(.8, .67, .56), clamp(k - 1., 0., 1.));
	ramp = mix(ramp, vec3(1.02, .92, .74), clamp(k - 2., 0., 1.));
	ramp = mix(ramp, vec3(1.2, 1.07, .82), clamp(k - 3., 0., 1.));
	ramp *= mix(vec3(.95, 1.01, 1.08), vec3(.7, .72, 1.02), night);
	float g = dot(base, vec3(.3, .59, .11)); vec3 c = mix(vec3(g), base, .92) * ramp;
	// What glows by itself needs no light from the room.
	c *= mix(room, vec3(1.), step(.75, level));
	DIFFUSE_LIGHT += lin(clamp(c, 0., 1.));
}
