shader_type canvas_item;
render_mode unshaded;
uniform bool hero = false;
uniform float sweep = -0.3;

void fragment() {
	vec2 uv = UV;
	vec2 pixel_size = 1.0 / max(fwidth(uv), vec2(0.0001));
	vec2 half_size = pixel_size * 0.5;
	float radius = min(half_size.x, half_size.y);
	vec2 edge = abs((uv - 0.5) * pixel_size) - half_size + radius;
	float distance_to_edge = length(max(edge, vec2(0.0))) + min(max(edge.x, edge.y), 0.0) - radius;
	float cover = 1.0 - smoothstep(-0.7, 0.5, distance_to_edge);
	vec3 ink = mix(vec3(0.37, 0.76, 0.29), vec3(0.07, 0.33, 0.21), uv.y);
	float highlight = exp(-pow((uv.y - 0.19) * 11.0, 2.0));
	float travel = sweep;
	float shine = exp(-pow((uv.x - uv.y * 0.12 - travel) * 14.0, 2.0));
	float tip = exp(-pow((uv.x - 0.97) * 17.0, 2.0)) * sin(uv.y * 3.14159265);
	ink += vec3(0.36, 0.32, 0.13) * (highlight * 0.48 + shine * 0.46);
	if (hero) {
		ink *= 1.12;
		ink += vec3(0.45, 0.57, 0.19) * (tip * 0.36 + shine * 0.32);
	}
	COLOR = vec4(ink, cover);
}
