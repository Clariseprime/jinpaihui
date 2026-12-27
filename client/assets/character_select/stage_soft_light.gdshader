shader_type canvas_item;
uniform vec3 tint : source_color = vec3(0.17, 0.08, 0.13);
uniform float density = 0.28;
void fragment() {
	vec2 uv = UV * 2.0 - 1.0;
	float radius = dot(uv, uv);
	float falloff = exp(-3.6 * radius) * (1.0 - smoothstep(0.43, 1.0, radius));
	COLOR = vec4(tint, density * falloff);
}
