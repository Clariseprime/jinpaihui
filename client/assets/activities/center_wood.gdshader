shader_type canvas_item;
render_mode unshaded;

uniform sampler2D wood_grain : source_color, filter_linear;

void fragment() {
	vec4 trim = texture(TEXTURE, UV);
	vec3 grain = texture(wood_grain, vec2(UV.x * 0.65, UV.y)).rgb;
	float grain_value = dot(grain, vec3(0.299, 0.587, 0.114));
	float wood_mask = 1.0 - smoothstep(0.25, 0.48, trim.r);
	trim.rgb *= 1.0 + (grain_value - 0.36) * 0.46 * wood_mask;
	COLOR = trim;
}
