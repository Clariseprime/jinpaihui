shader_type canvas_item;

uniform vec2 atlas_origin = vec2(0.0, 0.0);
uniform vec4 shadow_color : source_color = vec4(0.12, 0.035, 0.07, 0.28);
uniform vec2 shadow_offset = vec2(-0.011, -0.008);

float portrait_alpha(vec2 local_uv, vec2 atlas_size) {
	vec2 padded = clamp(local_uv + shadow_offset, vec2(-0.006), vec2(1.006));
	vec2 pixel = atlas_origin + padded * vec2(512.0, 768.0);
	return texture(TEXTURE, pixel / atlas_size).a;
}

void fragment() {
	vec2 atlas_size = vec2(textureSize(TEXTURE, 0));
	vec2 blur = vec2(2.2 / 512.0, 2.2 / 768.0);
	float a = portrait_alpha(UV, atlas_size) * 0.40;
	a += portrait_alpha(UV + vec2(blur.x, 0.0), atlas_size) * 0.15;
	a += portrait_alpha(UV - vec2(blur.x, 0.0), atlas_size) * 0.15;
	a += portrait_alpha(UV + vec2(0.0, blur.y), atlas_size) * 0.15;
	a += portrait_alpha(UV - vec2(0.0, blur.y), atlas_size) * 0.15;
	COLOR = vec4(shadow_color.rgb, shadow_color.a * clamp(a, 0.0, 1.0));
}
