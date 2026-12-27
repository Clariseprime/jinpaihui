shader_type canvas_item;
render_mode unshaded;
uniform int motif = 0;
uniform vec2 bounds_px = vec2(200.0,240.0);
float spot(vec2 offset,vec2 radius) {
	vec2 d = offset/radius;
	return exp(-2.0*dot(d,d));
}
void fragment() {
	vec2 p=UV*bounds_px;
	vec2 q=abs(p-bounds_px*.5)-(bounds_px*.5-vec2(24.0));
	float edge=length(max(q,vec2(0)))+min(max(q.x,q.y),0.0)-24.0;
	float t=TIME;
	float phase = float(motif)*1.02;
	float beat = .45+.55*pow(.5+.5*sin(t*1.8+phase),2.0);
	float travel = .5+.42*sin(t*.88+phase);
	float rim = spot(p-vec2(bounds_px.x*travel,3.0),vec2(44,8))*.74;
	vec3 tint=vec3(1.0,.77,.40);
	float a=0.0;
	if (motif==0) {
		a=spot(p-vec2(bounds_px.x*travel,8),vec2(70,19))*.56;
		a+=spot(UV-vec2(.39+.20*sin(t*.9),.64),vec2(.085,.065))*beat*.70;
	} else if (motif==1) {
		a=spot(UV-vec2(.58,.23),vec2(.25,.13))*beat*.52;
	} else if (motif==2) {
		tint=vec3(.56,.81,1.0);
		a=spot(UV-vec2(.20,.29+.18*sin(t)),vec2(.12,.17))*beat*.54;
	} else if (motif==3) {
		tint=vec3(1.0,.56,.30);
		float band=UV.y-(.62+.12*sin(UV.x*4.0));
		a=spot(vec2(UV.x-travel,band),vec2(.23,.048))*.72;
	} else if (motif==4) {
		tint=vec3(.90,.68,1.0);
		a=spot(UV-vec2(.46+.17*sin(t*.8),.29),vec2(.10,.17))*beat*.61;
	} else {
		a=spot(UV-vec2(.63,.29),vec2(.17,.17))*beat*.64;
	}
	a+=rim*(motif==0 ? 1.0 : .66);
	COLOR=vec4(mix(tint,vec3(1.0,.96,.80),smoothstep(.45,.95,a)),min(.92,a)*(1.0-smoothstep(-1.5,.5,edge)));
}
