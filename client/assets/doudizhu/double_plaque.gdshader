shader_type canvas_item;

uniform bool premium = false;
uniform float gleam : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 p = UV * vec2(84.0, 36.0);
	vec2 corner = abs(p - vec2(42.0, 18.0)) - vec2(40.0, 16.0);
	float edge = 2.0 - length(max(corner, vec2(0.0))) - min(max(corner.x, corner.y), 0.0);
	float alpha = smoothstep(-0.5, 0.5, edge);
	float light = exp(-pow((p.y - 8.0) / 9.0, 2.0));
	float brushed = sin(p.y * 3.87 + sin(p.x * 0.31) * 0.7) * 0.022;
	vec3 face = mix(vec3(0.69, 0.32, 0.09), vec3(1.0, 0.77, 0.31), 0.44 + 0.49 * light);
	face += brushed + sin(p.y * 0.29) * 0.025;
	vec3 rim = mix(vec3(0.46, 0.2, 0.065), vec3(1.0, 0.9, 0.57), 1.0 - UV.y);
	face = mix(face, rim, 1.0 - smoothstep(1.4, 2.4, edge));
	float inset = 1.0 - smoothstep(0.4, 1.15, abs(edge - 3.3));
	face = mix(face, vec3(0.99, 0.82, 0.45), inset * 0.76);
	float medallion = abs(abs(p.x - 42.0) - 33.0) + abs(p.y - 18.0);
	float stamp = 1.0 - smoothstep(0.55, 1.45, abs(medallion - (premium ? 4.0 : 3.0)));
	face = mix(face, vec3(1.0, 0.89, 0.59), stamp * 0.9);
	if (premium) {
		float inner_rim = 1.0 - smoothstep(0.35, 0.95, abs(edge - 5.0));
		face = mix(face, vec3(0.99, 0.74, 0.41), inner_rim * 0.68);
	}
	float reflection = exp(-pow((UV.x + UV.y * 0.2 - mix(-0.15, 1.35, gleam)) * 15.0, 2.0));
	face += reflection * vec3(1.0, 0.77, 0.44) * (premium ? 0.40 : 0.22);
	COLOR = vec4(face, alpha * COLOR.a);
}
