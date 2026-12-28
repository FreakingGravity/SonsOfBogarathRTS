shader_type sky;

uniform vec3 horizon : source_color = vec3(0.72, 0.78, 0.76);
uniform vec3 top : source_color = vec3(0.36, 0.52, 0.62);
uniform vec3 below : source_color = vec3(0.10, 0.16, 0.20);

void sky() {
	COLOR = EYEDIR.y > 0.0 ? mix(horizon, top, pow(EYEDIR.y, 0.6)) : mix(horizon, below, clamp(-EYEDIR.y * 5.0, 0.0, 1.0));
}
