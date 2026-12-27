shader_type canvas_item;
uniform vec2 drift;
uniform vec2 neck;
uniform float tilt;

void fragment() {
	vec2 uv = UV;
	// Constant displacement across the hands and the held object.
	float lifted = 1.0 - smoothstep(0.76, 0.91, uv.y);
	vec2 source = uv - drift * lifted;
	float head_weight = 1.0 - smoothstep(neck.y - 0.013, neck.y + 0.045, uv.y);
	float angle = -tilt * head_weight;
	vec2 aspect = vec2(TEXTURE_PIXEL_SIZE.y / TEXTURE_PIXEL_SIZE.x, 1.0);
	vec2 d = (source - neck) * aspect;
	source = neck + mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * d / aspect;
	COLOR = texture(TEXTURE, source);
	if (any(lessThan(source, vec2(0.0))) || any(greaterThan(source, vec2(1.0)))) {
		COLOR.a = 0.0;
	}
}

