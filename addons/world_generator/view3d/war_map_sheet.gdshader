shader_type canvas_item;
// The paper of the war map with everything that has no picture of its own: the coast, the sea in wavy
// lines, lakes, rivers, a thin wash of colour and the frame. Drawn once into a texture by wg_war_map.gd.
// The unit is the width of the world, and 0 to 1 is the world itself.

// Red is the way to the coast, positive on land. Green the same for lakes, blue for rivers, positive inside.
// Alpha is the height, 0 to 1. All blurred a little.
uniform sampler2D land_map : filter_linear, repeat_disable;
uniform sampler2D wash_map : filter_linear, repeat_disable;
// The part of the world's plane the sheet covers: corner and size.
uniform vec4 sheet = vec4(-0.45, -0.08, 1.9, 1.16);

const vec3 PAPER = vec3(0.925, 0.855, 0.700);
const vec3 INK = vec3(0.205, 0.130, 0.080);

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

float cloud(vec2 p) {
	return noise(p) * 0.5 + noise(p * 2.1 + 7.3) * 0.3 + noise(p * 4.3 + 3.1) * 0.2;
}

// A pen line: 1 in the middle, soft over about one texel.
float pen(float off, float half_width, float texel) {
	return 1.0 - smoothstep(half_width - texel * 0.6, half_width + texel * 0.6, abs(off));
}

void fragment() {
	vec2 at = sheet.xy + UV * sheet.zw;
	float texel = sheet.z * TEXTURE_PIXEL_SIZE.x;
	texel = max(texel * 0.0 + abs(dFdx(at.x)), 0.00001);
	// A shaky hand.
	vec2 shake = (vec2(noise(at * 70.0), noise(at * 70.0 + 31.0)) - 0.5) * 0.0042
			+ (vec2(noise(at * 240.0), noise(at * 240.0 + 57.0)) - 0.5) * 0.0016;
	vec4 land = texture(land_map, at + shake);
	vec2 out_by = max(abs(at - 0.5) - 0.5, 0.0);
	// Past the edge of the world there is only sea.
	float beyond = smoothstep(0.0, 0.02, max(out_by.x, out_by.y));
	float coast = mix(land.r, -1.0, beyond);
	float lake = mix(land.g, -1.0, beyond);
	float river = mix(land.b, -1.0, beyond);

	float stain = cloud(at * 3.0 + 1.7);
	vec3 paper = PAPER * (0.90 + 0.17 * stain) * (0.965 + 0.07 * noise(at * 900.0));
	paper = mix(paper, paper * vec3(0.90, 0.80, 0.62), smoothstep(0.52, 0.86, cloud(at * mat2(vec2(3.1, 1.9), vec2(-1.9, 3.1)) + 9.0)) * 0.45);

	float dry = smoothstep(-texel, texel, coast) * (1.0 - smoothstep(-texel, texel, lake));
	// The wash: watered colours that keep to their place only roughly.
	vec3 tint = texture(wash_map, at + shake * 5.0).rgb;
	tint = mix(vec3(dot(tint, vec3(0.3, 0.55, 0.15))), tint, 0.85) + 0.32;
	vec3 color = mix(paper * vec3(0.875, 0.895, 0.835), paper * mix(vec3(1.0), tint, 0.44), dry);
	color *= mix(1.0, 0.90 + 0.14 * noise(at * 26.0), dry);

	float ink = 0.0;
	// The sea in long wavy lines, now and then lifted off the paper.
	float apart = 0.0094;
	float swell = sin(at.x * 300.0 + noise(vec2(at.x * 9.0, floor(at.y / apart) * 3.7)) * 12.0) * 0.0011
			+ (noise(at * vec2(22.0, 60.0)) - 0.5) * 0.0052;
	float row = (at.y + swell) / apart;
	float line_id = floor(row);
	float off = (fract(row) - 0.5) * apart;
	float lift = noise(vec2(at.x * 34.0 + line_id * 17.3, line_id * 5.1));
	float wide = 0.00072 * (0.45 + 0.9 * noise(vec2(at.x * 60.0, line_id * 2.3)));
	float wave = pen(off, wide, texel) * smoothstep(0.24, 0.34, lift);
	float wet = 1.0 - smoothstep(-texel, texel, coast);
	ink = max(ink, wave * wet * 0.62);
	// Close strokes that hug the shore.
	float shore = 1.0 - smoothstep(0.002, 0.0125 + 0.007 * noise(at * 55.0), -coast);
	float stroke = pen((fract(at.y / 0.0031 + noise(at * 40.0) * 0.6) - 0.5) * 0.0031, 0.00056, texel);
	ink = max(ink, stroke * shore * wet * 0.85);
	color *= 1.0 - 0.16 * wet * (1.0 - smoothstep(0.0, 0.030, -coast));

	// The coast: a bold line, heavier on the side away from the light, and a thin one inside.
	vec2 e = vec2(0.004, 0.0);
	float away = texture(land_map, at + e.xx).r - texture(land_map, at - e.xx).r;
	float bold = 0.00135 + 0.0011 * smoothstep(0.004, -0.010, away) + 0.0005 * noise(at * 90.0);
	ink = max(ink, pen(coast, bold, texel) * 0.97);
	ink = max(ink, pen(coast - 0.0052, 0.00035, texel) * dry * 0.45);

	// Lakes and rivers.
	float in_lake = smoothstep(-texel, texel, lake) * smoothstep(-texel, texel, coast);
	ink = max(ink, pen(lake, 0.0010, texel) * step(0.0, coast) * 0.92);
	ink = max(ink, in_lake * 0.70 * pen((fract((at.y + swell * 0.6) / 0.0052) - 0.5) * 0.0052, 0.0005, texel) * smoothstep(0.2, 0.35, lift));
	float stream = smoothstep(-texel, texel, river + 0.0007) * dry;
	ink = max(ink, stream * 0.88);

	// The frame: two lines with a checkered band between them.
	vec2 side = min(at - sheet.xy, sheet.xy + sheet.zw - at);
	float rim = min(side.x, side.y);
	float band = smoothstep(0.0165 - texel, 0.0165 + texel, rim) * (1.0 - smoothstep(0.0235 - texel, 0.0235 + texel, rim));
	float along = side.x < side.y ? at.y : at.x;
	float margin = 1.0 - smoothstep(0.029 - texel, 0.029 + texel, rim);
	color = mix(color, paper, margin);
	ink *= 1.0 - margin;
	ink = max(ink, band * step(0.5, fract((along - 0.5) / 0.05)) * 0.86);
	ink = max(ink, max(max(pen(rim - 0.0165, 0.0008, texel), pen(rim - 0.0235, 0.0008, texel)), pen(rim - 0.029, 0.0013, texel)) * 0.92);

	// Folded twice each way, and worn along the folds.
	vec2 fold = abs(fract((at - sheet.xy) / sheet.zw * vec2(4.0, 2.0) + 0.5) - 0.5) * sheet.zw / vec2(4.0, 2.0);
	float crease = 1.0 - smoothstep(0.0, 0.0035, min(fold.x, fold.y));
	color *= 1.0 - crease * 0.10;
	ink *= 1.0 - crease * 0.35 * noise(at * 300.0);
	color *= 1.0 - 0.22 * (1.0 - smoothstep(0.0, 0.09, rim + 0.04 * (stain - 0.5)));

	// Worn plates print unevenly.
	ink *= 0.80 + 0.26 * noise(at * 420.0);
	COLOR = vec4(mix(color, INK, clamp(ink, 0.0, 1.0)), 1.0);
}
