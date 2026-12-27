shader_type canvas_item;
render_mode unshaded;
uniform vec4 high_color : source_color;
uniform vec4 low_color : source_color;
uniform vec2 card_size = vec2(198.0,216.0);
uniform float motif = 0.0;
float soft_glow(vec2 uv, vec2 center, vec2 spread) {
	vec2 q=(uv-center)/spread;
	return exp(-dot(q,q)*2.0);
}
void fragment() {
	vec2 p = UV*card_size;
	vec2 q = abs(p-card_size*0.5)-(card_size*0.5-vec2(22.0));
	float dist = length(max(q,vec2(0.0)))+min(max(q.x,q.y),0.0)-22.0;
	float mask = 1.0-smoothstep(-0.7,0.7,dist);
	vec3 ink = mix(high_color.rgb,low_color.rgb,smoothstep(0.0,1.0,UV.y));
	vec3 light = vec3(1.0,.82,.49);
	float pulse = pow(max(0.0,sin(TIME*.65 + motif*1.047)),4.0);
	float fx = 0.0;
	if (motif < .5) {
		float sweep = fract(TIME*.078);
		fx = soft_glow(UV,vec2(.26+.5*sweep,.027),vec2(.27,.076))*.52;
		fx += soft_glow(UV,vec2(.57,.53),vec2(.55,.34))*(.23+pulse*.10);
	} else if (motif < 1.5) {
		fx = soft_glow(UV,vec2(.56,.43),vec2(.55,.33))*(.17+pulse*.20);
		fx += soft_glow(UV,vec2(.74,.18),vec2(.19,.16))*.16;
	} else if (motif < 2.5) {
		light = vec3(.56,.78,1.0);
		fx = soft_glow(UV,vec2(.20,.30),vec2(.44,.43))*(.16+pulse*.085);
	} else if (motif < 3.5) {
		float trail = abs(UV.y-(.53+.22*sin(UV.x*3.0)));
		fx = (1.0-smoothstep(.012,.075,trail))*(.11+.15*pulse);
	} else if (motif < 4.5) {
		light = vec3(.94,.66,1.0);
		fx = soft_glow(UV,vec2(.47,.38),vec2(.57,.50))*(.15+pulse*.17);
	} else {
		fx = soft_glow(UV,vec2(.66,.30),vec2(.49,.43))*(.19+pulse*.19);
	}
	float grain = fract(sin(dot(floor(p),vec2(12.9898,78.233)))*43758.5453);
	ink += (grain-.5)*.025;
	float inner = (1.0-smoothstep(.45,1.5,abs(dist+3.0)))*(.09+.11*fx);
	ink = mix(ink,light,clamp(fx+inner,0.0,.62));
	COLOR = vec4(ink,mask);
}
