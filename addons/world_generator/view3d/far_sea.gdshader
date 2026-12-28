shader_type spatial;
// Open water beyond the edge of the map, and the wall of deep water that closes the map in below it.
render_mode unshaded, fog_disabled, cull_disabled;

#include "sketch.gdshaderinc"

uniform float world_size = 16384.0;
uniform float eye_height = 1000.0;
uniform bool sketch = false;
uniform bool submerged = false;
uniform vec3 murk = vec3(0.05, 0.2, 0.28);
uniform vec3 haze : source_color = vec3(0.72, 0.78, 0.76);

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float far = length(at - CAMERA_POSITION_WORLD);
	float reach = max(world_size * 0.55, eye_height * 3.2);
	float mist = (1.0 - exp(-pow(far / reach, 2.0))) * (sketch ? 0.42 : 0.5);
	// Past the map the mist closes in fully, so the sea meets the sky.
	mist = mix(mist, 1.0, smoothstep(world_size * 1.2, world_size * 3.5, far - eye_height));
	vec3 water = mix(WATER_DEEP * water_tint(sketch), colour_in(haze, OUTPUT_IS_SRGB), mist);
	ALBEDO = finish(submerged ? murk : water, FRAGCOORD.xy, sketch, OUTPUT_IS_SRGB);
}
