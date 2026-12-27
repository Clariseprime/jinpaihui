shader_type canvas_item;
uniform vec4 region;
uniform bool near_side;
uniform vec2 fan;
uniform int identity;
uniform vec4 pose;
uniform vec2 idle;
uniform float aspect;
uniform vec2 neck;

vec2 hinge(vec2 p,vec2 joint,float angle){
	float s=sin(angle), c=cos(angle);
	vec2 metric=vec2(aspect,1.);
	return joint+(mat2(vec2(c,s),vec2(-s,c))*((p-joint)*metric))/metric;
}

void vertex(){
	vec2 p=UV;
	UV=region.xy+p*region.zw;
	// Rotate in screen units. The face and the fan each move as one piece.
	float head=1.-smoothstep(neck.y,neck.y+.19,p.y);
	float shoulders=1.-smoothstep(neck.y,.72,p.y);
	float chair=1.-smoothstep(.06,.31,p.x);
	shoulders*=1.-chair*smoothstep(.29,.51,p.y);
	vec2 v=hinge(p,neck,(pose.y+idle.x)*head);
	v=hinge(v,vec2(.48,.65),pose.x*shoulders);
	v.y-=idle.y*shoulders;

	// Blend only at the sleeve. Keep knees and far arm out of the wrist chain.
	vec2 d=p-fan;
	float hand=1.-smoothstep(.15,.34,abs(d.x));
	hand*=1.-smoothstep(.107,.245,abs(d.y));
	if(near_side){
		hand*=1.-smoothstep(.09,.18,d.y);
		if(identity==2) hand*=smoothstep(.66,.78,p.x);
	}
	vec2 pivot=fan+vec2(near_side?-.18:.10,.15);
	v=hinge(v,pivot,pose.z*hand);
	v+=vec2(pose.w,-.45*pose.w)*hand;
	VERTEX=v-vec2(.5);
	if(identity==1 || identity==2 || identity==3 || identity==8 || identity==12 || identity==15){
		float clip_side=identity==8?.108:.054;
		if(identity==1) clip_side=.133;
		COLOR.a*=smoothstep(0.,.017,p.x-clip_side*smoothstep(.56,.78,p.y));
	}
}
