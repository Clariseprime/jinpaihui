shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://assets/character_select/painted_blink.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform float column;
uniform vec4 eye_centers;
uniform vec4 eye_shape;
uniform vec4 lid_centers;
uniform vec2 neck_pivot;
uniform vec4 idle_pose;
uniform float blink;
uniform vec2 cuff;
uniform vec2 arm_tip;
uniform float arm_angle;
uniform bool arm_layer = false;

float arm_partition(vec2 pixel) {
	vec2 axis = normalize(arm_tip - cuff);
	vec2 delta = pixel - cuff;
	float along = dot(delta, axis);
	float across = abs(delta.x * axis.y - delta.y * axis.x);
	return smoothstep(-3.0, 2.0, along) * (1.0 - smoothstep(23.0, 27.0, across))
		* (1.0 - smoothstep(distance(cuff, arm_tip) + 10.0, distance(cuff, arm_tip) + 18.0, along));
}

vec4 sample_art(vec2 pixel) {
	return texture(atlas, vec2((pixel.x / 512.0 + column) / 4.0, pixel.y / 1024.0));
}

void vertex() {
	vec2 source = UV * vec2(512.0, 1024.0);
	vec2 offset = source - neck_pivot;
	float c = cos(idle_pose.y);
	float s = sin(idle_pose.y);
	vec2 rotated = vec2(c * offset.x - s * offset.y, s * offset.x + c * offset.y);
	float head = 1.0 - smoothstep(neck_pivot.y - 18.0, neck_pivot.y + 30.0, source.y);
	vec2 model = source + (rotated - offset) * head;
	if (arm_layer) {
		vec2 forearm = source - cuff;
		float angle = arm_angle * smoothstep(-1.0, 16.0, length(forearm));
		float arm_cos = cos(angle);
		float arm_sin = sin(angle);
		model = cuff + vec2(arm_cos * forearm.x - arm_sin * forearm.y, arm_sin * forearm.x + arm_cos * forearm.y);
	}
	// Collar and shoulder line move together, with the hips and feet fixed.
	model.y -= idle_pose.x * (1.0 - smoothstep(292.0, 485.0, source.y));
	if (column > 2.5) {
		float braid = (1.0 - smoothstep(166.0, 190.0, source.x))
			* smoothstep(73.0, 144.0, source.y) * (1.0 - smoothstep(204.0, 233.0, source.y));
		model.x += idle_pose.w * braid;
	}
	vec2 surface = (model - vec2(256.0, 512.0)) * (3.0 / 1024.0);
	surface.x *= 0.75;
	VERTEX = vec3(surface.x, -surface.y, 0.012 * float(arm_layer));
}

void fragment() {
	vec2 pixel = UV * vec2(512.0, 1024.0);
	vec4 art = sample_art(pixel);
	if (blink > 0.0) {
		vec2 bounds = vec2(eye_shape.x + 1.0, eye_shape.y * 1.6);
		vec2 cheek = vec2(0.0, bounds.y);
		art.rgb = painted_blink(art.rgb, sample_art(eye_centers.xy + cheek).rgb, pixel, eye_centers.xy, bounds, eye_shape.z, lid_centers.xy, blink);
		art.rgb = painted_blink(art.rgb, sample_art(eye_centers.zw + cheek).rgb, pixel, eye_centers.zw, bounds, eye_shape.w, lid_centers.zw, blink);
	}
	ALBEDO = art.rgb;
	float partition = arm_partition(pixel);
	float arm_pixel = step(0.5, partition);
	ALPHA = smoothstep(0.61, 0.94, art.a) * (arm_layer ? arm_pixel : 1.0 - arm_pixel);
}
