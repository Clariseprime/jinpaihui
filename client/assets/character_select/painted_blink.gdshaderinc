uniform sampler2D lid_art : source_color, filter_linear, repeat_disable;

// Only the eye area comes from the painted closing pose.
vec3 painted_blink(vec3 base, vec3 skin, vec2 point, vec2 eye, vec2 extent, float slope, vec2 lid, float closure) {
	vec2 q = (point - eye) / extent;
	q.y -= slope * q.x;
	if (abs(q.x) >= 1.0 || abs(q.y) >= 1.0) {
		return base;
	}
	float contour = 1.0 - smoothstep(0.73, 1.0, length(q));
	float edge = mix(-1.21, 1.17, closure) + 0.12 * (1.0 - q.x * q.x);
	float reveal = 1.0 - smoothstep(edge - 0.12, edge + 0.12, q.y);
	vec2 dimensions = vec2(2172.0, 724.0);
	vec3 painted = texture(lid_art, (lid + q * vec2(71.0, 49.0)) / dimensions).rgb;
	vec3 reference_skin = texture(lid_art, (lid + vec2(0.0, 38.0)) / dimensions).rgb;
	return mix(base, clamp(painted + (skin - reference_skin) * 0.82, vec3(0.0), vec3(1.0)), contour * reveal);
}
