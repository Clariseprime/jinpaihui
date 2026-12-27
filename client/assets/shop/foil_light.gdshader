shader_type canvas_item;
render_mode unshaded;
uniform float strength = 1.0;
uniform float phase = 0.0;
uniform bool category = false;
uniform vec4 halo_color : source_color = vec4(1.0, 0.66, 0.26, 1.0);
uniform vec2 card_size = vec2(674.0, 233.0);

float glow(vec2 delta, vec2 spread) {
	vec2 t = delta / spread;
	return exp(-dot(t,t)*2.0);
}

void fragment() {
	vec2 p = UV * (card_size + vec2(24.0)) - vec2(12.0);
	float cycle = fract(TIME * 0.10 + phase);
	float sweep = smoothstep(0.0, 1.0, cycle);
	float pulse = 0.72 + 0.28*sin(TIME*1.05 + phase*6.283);
	float x = card_size.x * (category ? 0.64 : 0.66);
	float moving = card_size.x * mix(0.22,0.86,sweep);
	float top = glow(p-vec2(x,2.5),vec2(category ? 47.0 : 82.0,11.0)) * 0.51;
	top += glow(p-vec2(x,2.0),vec2(19.0,1.7))*0.63;
	float trace = glow(p-vec2(moving,2.5),vec2(50.0,4.8))*0.38*sin(cycle*3.14159);
	float lower = glow(p-vec2(card_size.x*0.34,card_size.y-2.5),vec2(77.0,5.0))*0.30;
	float backdrop = category ? 0.0 : glow(p/card_size-vec2(0.76,0.50),vec2(0.26,0.52))*0.21;
	float shine = (top+trace+lower)*pulse;
	COLOR = vec4(mix(halo_color.rgb,vec3(1.0,0.91,0.68),smoothstep(0.0,0.6,shine)),min(0.86,(shine+backdrop)*strength));
}
