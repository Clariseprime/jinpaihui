shader_type canvas_item;

void fragment() {
	vec2 q = (UV - vec2(0.28 + 0.018 * sin(TIME * 0.15), 0.30)) * vec2(5.8, 2.8);
	COLOR = vec4(0.80, 0.53, 0.16, 0.10 * exp(-dot(q, q)));
}
