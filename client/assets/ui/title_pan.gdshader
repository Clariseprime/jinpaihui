shader_type canvas_item;

void fragment() {
	vec2 drift = vec2(sin(TIME * 0.19), sin(TIME * 0.13)) * 0.012;
	COLOR = texture(TEXTURE, (UV - 0.5) * 0.955 + 0.5 + drift);
}
