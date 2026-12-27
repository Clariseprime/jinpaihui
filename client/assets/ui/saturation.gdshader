shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_image : hint_screen_texture, repeat_disable, filter_nearest;
uniform float saturation : hint_range(0.0, 2.0) = 1.0;
void fragment() {
	vec4 original = textureLod(screen_image, SCREEN_UV, 0.0);
	float luminance = dot(original.rgb, vec3(0.2126, 0.7152, 0.0722));
	COLOR = vec4(clamp(mix(vec3(luminance), original.rgb, saturation), vec3(0.0), vec3(1.0)), original.a);
}
