shader_type canvas_item;
render_mode unshaded;

float edge(float distance_to_line) {
	return 1.0 - smoothstep(0.0005, 0.0022, abs(distance_to_line));
}

void fragment() {
	vec2 p = (UV - vec2(0.5, 0.36)) * vec2(1.7778, 1.0);
	float radius = length(p);
	float angle = atan(p.y, p.x);
	float bloom = exp(-radius * radius * 8.5);
	float rays = pow(0.5 + 0.5 * cos(angle * 36.0), 10.0) * bloom * (1.0 - smoothstep(0.16, 0.36, radius));
	float sweep = 0.65 + 0.35 * cos(angle - TIME * 0.8);
	float circles = (edge(radius - 0.206) + 0.52 * edge(radius - 0.221)) * (1.0 - smoothstep(0.13, 0.20, p.y));
	float rail = edge(UV.y - 0.629) * (1.0 - smoothstep(0.11, 0.19, abs(UV.x - 0.5)));
	float diamond = 1.0 - smoothstep(0.006, 0.008, abs(UV.x - 0.5) * 1.7778 + abs(UV.y - 0.629));
	vec3 emerald = vec3(0.024, 0.116, 0.082);
	vec3 brass = vec3(0.81, 0.57, 0.25);
	vec3 base = vec3(0.008, 0.016, 0.013) + emerald * bloom;
	float opacity = max(bloom * 0.85, max(rail, diamond));
	vec3 light = brass * (circles * sweep * 0.52 + rays * 0.14 + rail * 0.47 + diamond * 0.77);
	COLOR = vec4(base + light, max(opacity, circles) * COLOR.a);
}
