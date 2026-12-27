shader_type canvas_item;
render_mode unshaded;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float grain_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), t.x),
		mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), t.x), t.y);
}

void fragment() {
	vec2 uv = UV;
	vec3 wood = texture(TEXTURE, uv).rgb;
	float warp = grain_noise(uv * vec2(4.0, 7.0));
	float fibers = grain_noise(vec2(uv.x * 11.0, uv.y * 215.0 + warp * 17.0));
	float pores = grain_noise(vec2(uv.x * 29.0, uv.y * 360.0 + warp * 23.0));
	float edge = smoothstep(0.0, 0.34, uv.y) * smoothstep(0.0, 0.13, 1.0 - uv.y);
	wood *= 0.73 + fibers * 0.28 + pores * 0.12 + (1.0 - edge) * 0.16;
	COLOR = vec4(wood, 1.0) * COLOR;
}
