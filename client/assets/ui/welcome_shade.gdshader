shader_type canvas_item;

void fragment() {
	float dark = mix(0.19, 0.90, smoothstep(0.28, 0.84, UV.x));
	float edge = smoothstep(0.20, 0.76, length((UV - vec2(0.45)) * vec2(0.85, 1.0)));
	COLOR = vec4(0.012, 0.025, 0.02, min(0.96, dark + edge * 0.18));
}
