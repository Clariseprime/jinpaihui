shader_type canvas_item;

void fragment() {
	float radius = length((UV - vec2(0.61, 0.47)) * vec2(0.85, 1.0));
	float alpha = 0.12 + 0.42 * smoothstep(0.22, 0.74, radius);
	COLOR = vec4(0.006, 0.009, 0.008, alpha);
}
