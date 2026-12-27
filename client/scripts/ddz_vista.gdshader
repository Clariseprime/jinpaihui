shader_type canvas_item;
uniform int vista = 1;

float hash21(vec2 p) {
	vec3 v=fract(p.xyx*vec3(.1031,.1030,.0973));
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float gaussian(vec2 q){return exp(-dot(q,q));}
float lantern(vec2 uv,vec2 c){return gaussian((uv-c)*vec2(43.,70.));}

void fragment(){
	float t=TIME;
	vec2 scene=vec2(UV.x,UV.y+.052*sin(PI*UV.y));
	vec2 uv=scene;
	float x=uv.x;
	float y=uv.y;
	float shore=vista==3 ? .356 : (vista==1 ? .357 : .405);
	if(vista==2) shore-=.038*smoothstep(.315,.38,x)*(1.-smoothstep(.55,.60,x));
	float bank=vista==3 ? .401 : .419;
	float water=smoothstep(shore,shore+.012,y)*(1.-smoothstep(bank-.012,bank,y));
	water*=smoothstep(.183,.214,min(x,1.-x));
	float motion=0.;
	float lamp=0.;
	if(water>0.){
		float depth=smoothstep(.35,.85,y);
		float phase=128.*log(1.+max(y-.335,0.)*3.);
		float a=sin(phase+sin(34.*x+t*.59)*1.9-t*2.2);
		float b=sin(phase*.57+44.*x+2.3*sin(13.*x-t*.67)+t*1.46);
		float f=sin(phase*2.7-81.*x+2.*b-t*3.);
		motion=(a+.65*b+.32*f)*water;
		uv+=vec2(.0017*(b+f*.44)*water,.0029*motion)*(.58+depth);
	}
	if(vista==1){
		float left=lantern(scene,vec2(.266,.399));
		float right=lantern(scene,vec2(.795,.397));
		uv=mix(uv,scene,clamp(2.1*(left+right),0.,1.));
		uv.y+=.0027*(left*sin(1.63*t)+right*sin(1.46*t+2.));
		lamp=left*(.64+.29*sin(t*1.88))+right*(.65+.28*sin(t*2.12));
	}
	vec3 c=texture(TEXTURE,uv).rgb;
	if(water>0.){
		float shine=smoothstep(.69,1.74,motion);
		vec3 glint=vista==3 ? vec3(.29,.92,1.) : vec3(1.,.78,.42);
		c+=glint*shine*(.09+.32*smoothstep(.36,.91,max(c.r,c.g)));
		c*=1.+.054*motion;
	}
	if(vista==1){
		c+=vec3(1.,.56,.12)*lamp*.66;
		float haze=gaussian(vec2((x-.51)*3.4,(y-.249)*24.+.5*sin(17.*x-t*.47)));
		c+=vec3(.10,.128,.14)*haze*(.6+.4*sin(26.*x+t*.5));
		if(y<.53){
			vec2 q=UV*vec2(14.,6.);
			float r=hash21(floor(q));
			vec2 pos=fract(q)-.5-vec2(.32*sin(6.28*r+t*.54),.30*cos(t*.83+r*23.));
			float flicker=pow(.5+.5*cos(t*1.87+r*62.),3.);
			c+=vec3(1.,.78,.26)*flicker*(gaussian(pos*35.)+gaussian(pos*10.)*.26);
		}
	}else if(vista==2){
		// Distant gulls glide above the bay in a loose formation.
		if(y<.32){
			for(int i=0;i<4;i++){
				float k=float(i);
				float drift=mod(t*.044+1.18,2.46)-.34;
				vec2 bird=vec2(drift-k*.054,.197+.019*sin(drift*6.+k)+.035*sin(k*2.));
				vec2 v=(UV-bird)*vec2(1.78,1.);
				float wing=abs(v.x)/(.014+.003*cos(k));
				float flap=sin(t*4.8+k*3.+sin(t+k)*2.);
				float edge=v.y+.0047*sin(wing*2.7)+.005*wing*flap;
				float mask=(1.-smoothstep(.0004,.0021,abs(edge)))*(1.-smoothstep(.6,1.,wing));
				c=mix(c,vec3(.22,.135,.19),.77*mask);
			}
		}
		vec2 sun=(scene-vec2(.487,.337))*vec2(6.,10.);
		c+=vec3(.17,.078,.026)*gaussian(sun)*(.55+.45*sin(t*.8));
		// Two columns of wind-blown petals with different spin and depth.
		if(x<.24 || x>.76){
			vec2 q=vec2(x*17.+.43*sin(t*.85+7.*y),y*6.-t*.36);
			float r=hash21(floor(q));
			vec2 v=fract(q)-.5-vec2(.24*sin(t*1.7+r*18.),.24*cos(t*.78+r*19.));
			float theta=t*(1.4+r)+r*19.;
			v.x*=.68;
			v=mat2(vec2(cos(theta),sin(theta)),vec2(-sin(theta),cos(theta)))*v;
			float petal=length(vec2(v.x*13.,(v.y+v.x*v.x*2.5)*(28.+14.*sin(theta))));
			c=mix(c,mix(vec3(.95,.093,.24),vec3(1.,.76,.71),smoothstep(-.02,.03,v.y)),(1.-smoothstep(.66,1.,petal))*smoothstep(.55,.87,r)*(1.-smoothstep(.06,.24,min(x,1.-x))));
		}
	}else if(vista==3){
		float fire=lantern(scene,vec2(.091,.351))+lantern(scene,vec2(.91,.351));
		c+=vec3(1.,.56,.18)*fire*(.31+.10*sin(t*3.6)+.045*sin(t*8.4));
		if(y<.26){
			float band=.084+.055*sin(x*8.3+t*.59)+.016*sin(23.*x-t*.74);
			float ray=.56+.28*sin(x*117.+t*1.23)+.16*sin(x*257.-t*.72);
			float veil=exp(-abs(y-band)*(y<band?21.:87.))*ray;
			float glow=smoothstep(.06,.31,c.g-c.r);
			float sky=1.-smoothstep(.15,.235,y);
			c+=sky*(vec3(.036,.41,.31)*veil+vec3(.07,.20,.21)*glow*sin(12.*x-t*1.3));
			vec2 q=UV*vec2(94.,50.);
			float r=hash21(floor(q));
			c+=sky*smoothstep(.91,.99,r)*gaussian((fract(q)-.5)*10.)*(.53+.47*cos(r*119.+t*2.1));
			vec2 meteor=(UV-vec2(.76,.038))*vec2(1.78,1.);
			float age=mod(t+2.,9.);
			float tail=meteor.x+age*.57;
			c+=vec3(.74,.88,1.)*exp(-abs(meteor.y+.38*meteor.x)*659.)*smoothstep(0.,.012,tail)*exp(-max(tail,0.)*19.)*(1.-smoothstep(.36,.61,age));
		}
	}
	COLOR=vec4(c,1.);
}
