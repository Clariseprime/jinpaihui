shader_type canvas_item;

uniform vec2 atlas_offset;
uniform float room_light = 0.0;
uniform vec2 shoulder_left;
uniform vec2 shoulder_right;
uniform vec2 elbow_left;
uniform vec2 elbow_right;
uniform vec4 arm_angles;
uniform vec2 body_offset;
uniform float head_angle;
uniform vec2 neck;
uniform vec2 sleeve_boundary;

vec2 rotate_about(vec2 p, vec2 pivot, float radians) {
	vec2 d = p - pivot;
	float c = cos(radians);
	float s = sin(radians);
	return pivot + vec2(c * d.x - s * d.y, s * d.x + c * d.y);
}

vec2 arm_delta(vec2 p, vec2 shoulder, vec2 elbow, vec2 angle, float side) {
	float cutoff = side < 0.0 ? sleeve_boundary.x : sleeve_boundary.y;
	// Carry forearm, cuff and hand under one rotation. Roll off in the
	// shoulder and the empty space beside the arm, never across the cuff.
	float join = smoothstep(shoulder.y - 28.0, shoulder.y + 84.0, p.y);
	float upper_edge = smoothstep(-42.0, 22.0, side * (p.x - shoulder.x));
	float lower_edge = smoothstep(-12.0, 16.0, side * (p.x - cutoff));
	float edge = mix(upper_edge, lower_edge, smoothstep(209.0, 357.0, p.y));
	float span = join * edge * (1.0 - smoothstep(458.0, 624.0, p.y));
	float bend = smoothstep(elbow.y - 58.0, elbow.y + 58.0, p.y);
	vec2 forearm = rotate_about(p, elbow, angle.y * bend * span);
	return rotate_about(forearm, shoulder, angle.x * span) - p;
}

void vertex() {
	vec2 p = VERTEX;
	float grounded = 1.0 - smoothstep(440.0, 700.0, p.y);
	float head = 1.0 - smoothstep(neck.y - 4.0, neck.y + 44.0, p.y);
	VERTEX += body_offset * grounded;
	VERTEX += (rotate_about(p, neck, head_angle) - p) * head;
	VERTEX += arm_delta(p, shoulder_left, elbow_left, arm_angles.xy, -1.0);
	VERTEX += arm_delta(p, shoulder_right, elbow_right, arm_angles.zw, 1.0);
	UV = (clamp(p, vec2(0.5), vec2(511.5, 767.5)) + atlas_offset) / vec2(1024.0, 1536.0);
}

void fragment() {
	vec2 cell = (UV * vec2(1024.0, 1536.0) - atlas_offset) / vec2(512.0, 768.0);
	float chandelier = smoothstep(0.30, 0.85, cell.x) * (1.0 - smoothstep(0.18, 0.82, cell.y));
	float window_bounce = (1.0 - smoothstep(0.21, 0.60, cell.x)) * smoothstep(0.06, 0.45, cell.y);
	float floor_bounce = smoothstep(0.57, 1.0, cell.y);
	vec3 relit = COLOR.rgb * vec3(0.94, 0.91, 0.94);
	relit += COLOR.rgb * chandelier * vec3(0.17, 0.11, 0.055);
	relit += COLOR.rgb * window_bounce * vec3(0.01, 0.045, 0.12);
	relit += floor_bounce * vec3(0.026, 0.010, 0.017) * COLOR.rgb;
	COLOR.rgb = mix(COLOR.rgb, relit, room_light);
}