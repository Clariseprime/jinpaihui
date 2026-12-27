shader_type canvas_item;

uniform bool vertical = false;
uniform bool reverse = false;

void fragment() {
	if (vertical) {
		float ramp = smoothstep(0.0, 1.0, UV.y);
		COLOR = vec4(0.055, 0.065, 0.12, reverse ? 0.48 * (1.0 - ramp) : 0.50 * ramp);
	} else {
		float fade = smoothstep(0.0, 0.52, reverse ? 1.0 - UV.x : UV.x);
		COLOR = vec4(0.11, 0.12, 0.23, 0.62 * fade);
	}
}
