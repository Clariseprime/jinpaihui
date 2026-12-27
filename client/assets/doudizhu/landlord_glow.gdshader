shader_type canvas_item;

uniform vec4 glow_color : source_color = vec4(1.0, 0.72, 0.22, 1.0);
uniform float glow_strength = 0.12;

void fragment() {
	vec4 base = texture(TEXTURE, UV) * COLOR;
	vec2 inner = vec2(0.025, 0.025);
	vec2 outer = vec2(0.050, 0.050);
	float near_alpha = max(max(texture(TEXTURE, UV + vec2(inner.x, 0.0)).a, texture(TEXTURE, UV - vec2(inner.x, 0.0)).a), max(texture(TEXTURE, UV + vec2(0.0, inner.y)).a, texture(TEXTURE, UV - vec2(0.0, inner.y)).a));
	float far_alpha = max(max(texture(TEXTURE, UV + vec2(outer.x, 0.0)).a, texture(TEXTURE, UV - vec2(outer.x, 0.0)).a), max(texture(TEXTURE, UV + vec2(0.0, outer.y)).a, texture(TEXTURE, UV - vec2(0.0, outer.y)).a));
	float halo = max(near_alpha - base.a, 0.0) * 0.65 + max(far_alpha - base.a, 0.0) * 0.35;
	vec3 rgb = base.rgb + glow_color.rgb * halo * glow_strength;
	float alpha = max(base.a, halo * glow_strength * glow_color.a * 0.72);
	COLOR = vec4(rgb, alpha);
}
