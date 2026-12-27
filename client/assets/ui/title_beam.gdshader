shader_type canvas_item;

void fragment() {
	float offset = (UV.x - 0.15 - 0.012 * sin(TIME * 0.17)) / 0.17;
	float beam = exp(-offset * offset) * (1.0 - UV.y);
	COLOR = vec4(0.67, 0.43, 0.16, 0.08 * beam);
}
