shader_type spatial;
// Open water beyond the edge of the map, matched to the deep sea in terrain.gdshader.
render_mode unshaded, fog_disabled;

uniform float world_size = 16384.0;
uniform float eye_height = 1000.0;
uniform bool sketch = false;
uniform vec3 haze : source_color = vec3(0.72, 0.78, 0.76);

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float far = length(at - CAMERA_POSITION_WORLD);
	float reach = max(world_size * 0.55, eye_height * 3.2);
	float mist = (1.0 - exp(-pow(far / reach, 2.0))) * 0.5;
	// Past the map the mist closes in fully, so the sea meets the sky.
	mist *= sketch ? 0.84 : 1.0;
	mist = mix(mist, 1.0, smoothstep(world_size * 1.2, world_size * 3.5, far - eye_height));
	vec3 air = OUTPUT_IS_SRGB ? pow(haze, vec3(2.2)) : haze;
	// Same colour as the deep water in terrain.gdshader.
	vec3 water = sketch ? vec3(0.030, 0.125, 0.215) * vec3(1.0, 0.90, 0.72) : vec3(0.025, 0.103, 0.178);
	water = mix(water, air, mist);
	// The Compatibility renderer shows colours as written, so convert here.
	ALBEDO = OUTPUT_IS_SRGB ? pow(water, vec3(1.0 / 2.2)) : water;
}
