shader_type canvas_item;
render_mode unshaded;
uniform float sharpen : hint_range(0.0, 0.65) = 0.0;

// Only clips the actual 3D viewport at the existing housing opening.
// The live mesh provides the curvature. A small fixed clarity pass restores atlas detail.
void fragment() {
	vec2 q = (UV-0.5)*vec2(2.35,1.0);
	vec2 b = abs(q)-vec2(1.005,0.33);
	float d = length(max(b,vec2(0.0)))+min(max(b.x,b.y),0.0)-0.17;
	vec4 world = texture(TEXTURE,UV);
	float clarity = 0.18 + sharpen;
	{
		vec2 px = TEXTURE_PIXEL_SIZE;
		vec3 neighbors = (texture(TEXTURE,UV+vec2(px.x,0.0)).rgb + texture(TEXTURE,UV-vec2(px.x,0.0)).rgb + texture(TEXTURE,UV+vec2(0.0,px.y)).rgb + texture(TEXTURE,UV-vec2(0.0,px.y)).rgb) * 0.25;
		world.rgb = clamp(world.rgb + clarity * (world.rgb-neighbors), vec3(0.0), vec3(1.0));
	}
	COLOR = vec4(world.rgb,1.0-smoothstep(-0.003,0.001,d));
}
