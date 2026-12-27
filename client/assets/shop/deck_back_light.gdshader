shader_type canvas_item;
render_mode unshaded;

uniform vec4 light_tint : source_color = vec4(1.0, 0.8, 0.5, 1.0);
uniform float phase_offset = 0.0;
uniform bool breathing = true;
varying vec4 draw_tint;

void vertex() {
	draw_tint = COLOR;
}

void fragment() {
	vec4 paper = texture(TEXTURE, UV);
	float luminance = dot(paper.rgb, vec3(.2126, .7152, .0722));
	float foil = smoothstep(.27, .74, luminance);
	vec2 center = (UV - vec2(.5)) * vec2(1.5, 1.0);
	float badge = exp(-dot(center, center) * 11.0);
	float edge_distance = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
	float interior = smoothstep(.008, .033, edge_distance);
	float rim = 1.0 - smoothstep(.045, .16, edge_distance);
	float glow = .055 * rim + .047 * badge;
	if (breathing) {
		float pulse = .5 + .5 * cos(TIME * .96 + phase_offset);
		glow += .115 * badge * pulse * pulse;
	}
	vec3 lit = paper.rgb + (1.0 - paper.rgb) * light_tint.rgb * glow * foil * interior;
	COLOR = vec4(lit, paper.a) * draw_tint;
}
