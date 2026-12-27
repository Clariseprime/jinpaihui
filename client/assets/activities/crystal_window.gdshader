shader_type canvas_item;
render_mode unshaded;
void fragment() {
	vec2 sample_uv = UV;
	// Move only the seam while preserving the full outer crystal silhouette.
	sample_uv.y = UV.y < 0.386 ? UV.y * (0.452 / 0.386) : 0.452 + (UV.y - 0.386) * (0.548 / 0.614);
	vec4 art = texture(TEXTURE, sample_uv);
	float luma = dot(art.rgb, vec3(0.299, 0.587, 0.114));
	float interior = smoothstep(0.03, 0.13, UV.x) * (1.0 - smoothstep(0.87, 0.98, UV.x));
	if (UV.y < 0.386) {
		vec3 plum = mix(vec3(0.18, 0.051, 0.13), vec3(0.54, 0.29, 0.43), clamp(luma * 1.5, 0.0, 1.0));
		art.rgb = mix(art.rgb, plum, interior * 0.55);
	} else {
		art.rgb = mix(art.rgb, vec3(1.0, 0.962, 0.95) * (0.90 + luma * 0.10), interior * 0.48 * (1.0 - smoothstep(0.86, 1.0, UV.y)));
	}
	COLOR = art;
}