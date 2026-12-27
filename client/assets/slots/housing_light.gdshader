shader_type canvas_item;
render_mode unshaded;

uniform bool revealed_environment = false;

float cabinet_mask(vec2 uv) {
	vec2 p = uv * vec2(1672.0, 941.0);
	float x = min(p.x, 1672.0 - p.x);
	float side = 0.0;
	if (p.y < 360.0) {
		side = mix(244.0, 191.0, smoothstep(72.0, 360.0, p.y));
	} else if (p.y < 620.0) {
		side = mix(191.0, 119.0, pow((p.y - 360.0) / 260.0, 1.65));
	} else {
		side = mix(119.0, 11.0, smoothstep(620.0, 875.0, p.y));
	}
	float roof = 91.0 - 42.0 * exp(-pow((p.x - 836.0) / 155.0, 2.0));
	roof = min(roof, 72.0 + abs(x - 270.0) * .27);
	roof = min(roof, 14.0 + abs(p.x - 836.0) * .70);
	return smoothstep(side - 2.0, side + 2.0, x) * smoothstep(roof - 2.0, roof + 2.0, p.y) * (1.0 - smoothstep(910.0, 922.0, p.y));
}

float patch(vec2 uv, vec2 center, vec2 radius) {
	vec2 p = (uv - center) / radius;
	return exp(-dot(p, p) * 2.0);
}

void fragment() {
	vec2 uv = UV;
	vec4 housing = texture(TEXTURE, uv);
	float amber = max(housing.r - housing.b, 0.0) * housing.g;
	float bars = patch(uv, vec2(0.355, 0.124), vec2(0.040, 0.017))
		+ patch(uv, vec2(0.647, 0.124), vec2(0.040, 0.017));
	housing.rgb += vec3(0.25, 0.10, 0.018) * amber * bars
		* (0.68 + 0.32 * sin(TIME * 1.7));
	float glint = patch(uv, vec2(0.18 + fract(TIME / 9.0) * 0.64, 0.913), vec2(0.021, 0.006));
	housing.rgb += vec3(0.34, 0.16, 0.035) * glint * amber;
	float plaque = patch(uv, vec2(0.5, 0.703), vec2(0.19, 0.027));
	housing.rgb += vec3(0.16, 0.027, 0.012) * plaque;
	if (revealed_environment) { housing.a *= cabinet_mask(uv); } COLOR = housing;
}
