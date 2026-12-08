shader_type canvas_item;
// Chrome lettering: light blue to white, then a hard edge to magenta and pink.

uniform float top = 8.0;
uniform float bottom = 34.0;
varying float y;

void vertex() { y = VERTEX.y; }

void fragment() {
	float h = (y - top) / (bottom - top);
	vec3 upper = mix(vec3(0.56, 0.86, 1.0), vec3(1.0), clamp((h - 0.05) / 0.45, 0.0, 1.0));
	vec3 lower = mix(vec3(0.69, 0.17, 0.56), vec3(1.0, 0.70, 0.87), clamp((h - 0.54) / 0.38, 0.0, 1.0));
	COLOR.rgb = mix(upper, lower, smoothstep(0.50, 0.54, h));
}