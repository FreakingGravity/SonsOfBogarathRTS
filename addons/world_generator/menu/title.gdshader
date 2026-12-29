shader_type canvas_item;
// The colors of the painted title: gold over red over deep green. Dark letters, which are shadows, stay dark.

uniform float high = 100.0;
varying float down;

void vertex() {
	down = VERTEX.y / high;
}

void fragment() {
	vec3 gold = vec3(0.90, 0.70, 0.05);
	vec3 orange = vec3(0.90, 0.42, 0.03);
	vec3 red = vec3(0.78, 0.13, 0.03);
	vec3 olive = vec3(0.32, 0.34, 0.08);
	vec3 green = vec3(0.07, 0.42, 0.15);
	vec3 c = mix(gold, orange, smoothstep(0.24, 0.42, down));
	c = mix(c, red, smoothstep(0.40, 0.52, down));
	c = mix(c, olive, smoothstep(0.52, 0.63, down));
	c = mix(c, green, smoothstep(0.62, 0.76, down));
	COLOR.rgb = mix(COLOR.rgb, c, step(0.5, COLOR.r));
}
