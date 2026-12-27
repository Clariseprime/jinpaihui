shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/character_select/painted_blink.gdshaderinc"

uniform sampler2D portrait_art : source_color, filter_linear, repeat_disable;
uniform float breath = 0.0;
uniform float hair_follow = 0.0;
uniform float sleeve_follow = 0.0;
uniform float blink = 0.0;
uniform float gesture = 0.0;
uniform float weight_shift = 0.0;
uniform float view_angle = 0.0;

float region_weight(vec2 point, vec2 center, vec2 radius) {
	return 1.0 - smoothstep(0.0, 1.0, length((point - center) / radius));
}

vec2 turn_about(vec2 point, vec2 pivot, float angle) {
	vec2 relative = point - pivot;
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * relative.x - s * relative.y, s * relative.x + c * relative.y) - relative;
}

// Motion weights taper before reaching the planted feet.
vec2 pose_uv(vec2 point) {
	float upper_body = 1.0 - smoothstep(475.0, 720.0, point.y);
	vec2 movement = vec2(2.0, -7.0) * upper_body * breath;
	float hair = region_weight(point, vec2(291.0, 416.0), vec2(107.0, 118.0));
	movement += vec2(7.0, 2.5) * hair * hair_follow;
	float left_sleeve = region_weight(point, vec2(343.0, 792.0), vec2(79.0, 125.0));
	float right_sleeve = region_weight(point, vec2(743.0, 634.0), vec2(73.0, 127.0));
	movement += vec2(right_sleeve - left_sleeve, -0.29 * (left_sleeve + right_sleeve)) * 8.0 * sleeve_follow;
	float posture = 1.0 - smoothstep(785.0, 1080.0, point.y);
	movement += vec2(-31.0 * weight_shift, 31.0 * gesture) * posture;
	movement += turn_about(point, vec2(530.0, 497.0), -0.045 * weight_shift) * posture;
	float head = 1.0 - smoothstep(199.0, 282.0, point.y);
	movement += turn_about(point, vec2(495.0, 223.0), 0.39 * view_angle + 0.042 * gesture) * head;
	return point + movement;
}

void vertex() {
	vec2 pixel = UV * vec2(1024.0, 1536.0);
	float legs = region_weight(pixel, vec2(532.0, 1090.0), vec2(150.0, 410.0));
	// Keep the face, collar and bodice on a uniform surface through the turn.
	float depth = mix(0.08, legs * 0.17, smoothstep(550.0, 850.0, pixel.y));
	depth *= 1.0 - smoothstep(1260.0, 1400.0, pixel.y);
	vec2 moved = pose_uv(pixel);
	vec2 surface = (moved - vec2(512.0, 768.0)) / 512.0;
	// Calibrate the neutral camera so the original drawing retains its proportions.
	vec3 body = vec3(vec2(surface.x, -surface.y) * (1.0 - depth / 4.8), depth);
	float angle = view_angle * (1.0 - smoothstep(865.0, 1370.0, pixel.y));
	VERTEX = vec3(body.x * cos(angle) + body.z * sin(angle), body.y, body.z * cos(angle) - body.x * sin(angle));
}

void fragment() {
	vec2 source_size = vec2(1024.0, 1536.0);
	vec2 point = UV * source_size;
	vec4 portrait = texture(portrait_art, UV);
	if (blink > 0.0 && point.x > 476.0 && point.x < 579.0 && point.y > 104.0 && point.y < 168.0) {
		portrait.rgb = painted_blink(portrait.rgb, texture(portrait_art, vec2(502.0, 147.0) / source_size).rgb, point, vec2(502.0, 134.0), vec2(20.0, 12.0), 0.13, vec2(1875.0, 459.0), blink);
		portrait.rgb = painted_blink(portrait.rgb, texture(portrait_art, vec2(552.0, 157.0) / source_size).rgb, point, vec2(552.0, 145.0), vec2(19.0, 11.0), 0.22, vec2(2077.0, 462.0), blink);
	}
	ALBEDO = portrait.rgb;
	ALPHA = smoothstep(0.69, 0.93, portrait.a);
}
