shader_type sky;

uniform vec3 horizon : source_color = vec3(0.72, 0.78, 0.76);
uniform vec3 top : source_color = vec3(0.36, 0.52, 0.62);
uniform vec3 below : source_color = vec3(0.10, 0.16, 0.20);

#include "sketch.gdshaderinc"

uniform bool sketch = false;
uniform bool submerged = false;
uniform vec3 murk = vec3(0.05, 0.2, 0.28);

void sky() {
	COLOR = EYEDIR.y > 0.0 ? mix(horizon, top, pow(EYEDIR.y, 0.6)) : mix(horizon, below, clamp(-EYEDIR.y * 5.0, 0.0, 1.0));
	COLOR = finish(submerged ? murk : COLOR, FRAGCOORD.xy, sketch, false);
}
