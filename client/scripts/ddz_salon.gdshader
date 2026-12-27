shader_type canvas_item;
uniform sampler2D rail : filter_linear, repeat_disable;
uniform int felt = 0;
uniform bool miniature = false;

// Stationary fibres and stars catch a slowly changing light field.
vec3 flecks(vec2 cell) {
	vec3 h=fract(cell.xyx*vec3(.1031,.1030,.0973));
	h+=dot(h,h.yzx+33.33);
	return fract((h.xxy+h.yzz)*h.zyx);
}

float dust(vec2 point,float t,float spacing,float density) {
	vec2 grid=point/spacing;
	vec3 seed=flecks(floor(grid));
	vec2 delta=(fract(grid)-.22-.56*seed.xy)*spacing;
	float flicker=.5+.5*sin(t*(.68+seed.y)+seed.x*26.);
	float r2=dot(delta,delta);
	float glint=exp(-r2*.48)+.12*exp(-r2*.035);
	return glint*smoothstep(1.-density,1.,seed.z)*(.12+.88*flicker*flicker);
}

vec3 fabric_light(vec2 p,float t,vec3 cloth){
	// Coordinates are attached to the felt, including the shop's cropped view.
	float x=p.x, y=p.y;
	float phase=t*.36;
	float soft=sin(5.*x+2.8*y+phase)+.45*sin(9.*x-4.*y-.74*phase);
	vec2 pixels=p*vec2(836.,260.);
	if(felt==1){
		float curl=y+.34*sin(x*5.+phase*.8)+.10*sin(x*11.-phase+y*3.);
		float cloud=sin(curl*5.+soft+phase*.64)+.37*cos(11.*curl-phase);
		float folds=exp(-abs(cloud)*3.8);
		float sheen=.5+.5*sin(curl*4.+phase+soft);
		return vec3(.18,.97,.73)*(.024+.105*sheen*sheen+.054*folds)
			+vec3(.58,1.,.83)*dust(pixels,t,42.,.39)*.40;
	}
	if(felt==2){
		float u=x+.32*y+.13*sin(phase*.73);
		float rays=pow(.5+.5*cos(10.*u+soft*.35),5.);
		float silk=pow(.5+.5*cos(23.*u+.7*sin(phase)+.25*soft),4.);
		float gleam=.018+.135*rays+.044*silk;
		float gold=dust(pixels,t,31.,.46)*(.24+.95*rays);
		return vec3(1.,.34,.095)*gleam*(.68+cloth.r*1.7)+vec3(1.,.73,.32)*gold;
	}
	float band=y+.42*sin(3.3*x-phase*.38)+.12*soft;
	float mist=exp(-band*band*5.);
	float violet=.5+.5*sin(7.*x+3.*y+phase);
	vec3 haze=mix(vec3(.16,.44,1.),vec3(.87,.34,1.),violet);
	float stars=dust(pixels,t,47.,.78)+.34*dust(pixels+71.,t*.67,22.,.38);
	return haze*(.022+mist*(.085+.037*soft))+vec3(.8,.89,1.)*stars*(.52+.72*mist);
}

void fragment(){
	vec2 uv=UV;
	if(miniature) uv.y=.455+.545*uv.y;
	else {
		uv.x=(uv.x-.551)/.818+.5;
		uv.y=1.-(1.-uv.y)/1.105;
	}
	vec2 xy = uv * vec2(1672.,941.) - vec2(836.,730.);
	vec2 p = xy / vec2(836.,260.);
	float angle = atan(abs(p.x)+.000001,-p.y)/PI;
	vec3 edge = texture(rail, vec2((angle*1535.+.5)/1536.,.5)).rgb;
	float d = (edge.x-length(p))*edge.y;
	float aa = max(.85, fwidth(d)*.68);
	vec4 c = texture(TEXTURE,uv);
	if(d < -30.) discard;
	float border=1.-smoothstep(.499,.502,abs(uv.x-.5));
	if(felt==0){
		float l=dot(c.rgb,vec3(.2126,.7152,.0722));
		float depth=smoothstep(.45,.58,uv.y);
		c.rgb=((mix(vec3(l),c.rgb,mix(.64,.86,depth))-.5)*.92+.5)*mix(.76,.94,depth);
	}else if(d>26.){
		float velvet=smoothstep(26.,77.,d);
		float sides=smoothstep(.10,.54,abs(p.x));
		float strength=velvet*(.13+.87*sides);
		vec3 light=fabric_light(p,TIME,c.rgb)*strength;
		c.rgb+=(1.-c.rgb)*light/(1.+light);
	}
	float coverage=smoothstep(-aa,aa,d);
	coverage*=border;
	float shadow=.58*exp(min(min(0.,d),(.5-abs(uv.x-.5))*1672.)*.118);
	COLOR=vec4(mix(vec3(.025,.017,.045),c.rgb,coverage),mix(shadow,1.,coverage));
}
