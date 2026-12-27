shader_type canvas_item;
render_mode unshaded;
uniform vec4 ground : source_color = vec4(0.2,0.07,0.13,1.0);
uniform vec4 light_color : source_color = vec4(0.58,0.29,0.34,1.0);
uniform vec4 metal : source_color = vec4(0.82,0.68,0.4,1.0);
uniform float design = 0.0;
uniform float selected = 0.0;
uniform bool medallion = false;
varying vec4 portrait_tint;
void vertex() { portrait_tint = COLOR; }

float box_distance(vec2 p, vec2 b, float radius) {
	vec2 q = abs(p) - b + radius;
	return min(max(q.x,q.y),0.0) + length(max(q,0.0)) - radius;
}
float stroke(float d, float w) { return 1.0 - smoothstep(w, w+0.0015, abs(d)); }
void fragment() {
	vec2 uv = UV;
	float d = box_distance(uv-vec2(0.5), vec2(0.477), 0.14);
	float silhouette = 1.0-smoothstep(-0.002,0.002,d);
	float halo = exp(-5.0*length((uv-vec2(0.5,0.40))*vec2(1.0,0.8)));
	vec3 bg = mix(ground.rgb, light_color.rgb, halo*0.85+uv.y*0.12);
	float motif = mod(design,4.0);
	float pattern = 0.0;
	vec2 p = uv-vec2(0.5,0.56);
	if (motif < 0.5) {
		// Layered arched windows.
		pattern = stroke(length(p*vec2(1.0,0.78))-0.31,0.0025);
		pattern += stroke(length(p*vec2(1.0,0.78))-0.40,0.0018)*0.6;
		pattern += stroke(abs(p.x)-0.34,0.0015)*step(0.51,uv.y);
	} else if (motif < 1.5) {
		// Engraved fan rays, bounded behind the head.
		float angle = atan(p.y,p.x);
		pattern = pow(max(0.0,cos(angle*(12.0+design))),32.0)*smoothstep(0.14,0.42,length(p))*0.65;
		pattern += stroke(length(p)-0.39,0.002)*0.7;
	} else if (motif < 2.5) {
		// Woven diamond lattice.
		vec2 lattice = abs(fract((uv*vec2(1.0,0.8)+vec2(design*0.03))*5.0)-0.5);
		pattern = stroke(lattice.x+lattice.y-0.36,0.012)*0.45;
	} else {
		// Asymmetric orbital filigree.
		pattern = stroke(length((uv-vec2(0.26,0.28))*vec2(0.9,1.0))-0.34,0.002);
		pattern += stroke(length((uv-vec2(0.72,0.67))*vec2(1.0,0.8))-0.32,0.002)*0.7;
	}
	if (design > 6.5 && design < 7.5) {
		float a = atan(p.y,p.x);
		pattern = stroke(length(p)-(0.32+0.036*cos(a*8.0)),0.0025);
		pattern += stroke(length(p)-0.41,0.0015)*0.5;
	} else if (design > 7.5 && design < 8.5) {
		pattern = pow(0.5+0.5*cos(uv.x*38.0),22.0)*0.6;
		pattern += stroke(uv.y-0.19-0.05*cos(uv.x*6.28),0.002);
	} else if (design > 11.5) {
		float arch = abs(p.x)*0.58 + p.y*0.68;
		pattern = stroke(arch+0.14,0.002)*step(-0.34,p.y);
		pattern += stroke(arch+0.23,0.0015)*step(-0.40,p.y);
		pattern += stroke(abs(p.x)-0.36,0.002);
	}
	bg += metal.rgb * pattern * 0.22;
	float footlight = exp(-18.0*abs(uv.y-0.88))*0.15;
	bg += light_color.rgb*footlight;
	vec2 portrait_uv = (uv-vec2(0.5,0.47))/0.90+vec2(0.5);
	if (medallion) {
		portrait_uv = (uv-vec2(0.5,0.55))/0.92+vec2(0.5);
	}
	vec4 portrait = texture(TEXTURE,portrait_uv);
	// The lobby reduces full portraits to about 90 pixels without source mipmaps.
	if (medallion) {
		vec2 tap = fwidth(portrait_uv) * 0.34;
		for (int i = -1; i <= 1; i++) {
			for (int j = -1; j <= 1; j++) {
				if (i != 0 || j != 0) {
					portrait += texture(TEXTURE,portrait_uv + vec2(float(i),float(j))*tap);
				}
			}
		}
		portrait /= 9.0;
	}
	portrait.a *= step(0.0,portrait_uv.x)*step(portrait_uv.x,1.0)*step(0.0,portrait_uv.y)*step(portrait_uv.y,1.0);
	if (!medallion) {
		portrait.a *= 1.0-smoothstep(0.89,0.92,uv.y);
	}
	vec3 ink = mix(bg, portrait.rgb, portrait.a);
	// The bust sits inside a complete double frame, rather than overhanging it.
	float outer = stroke(d+0.008,0.003);
	float inner = stroke(d+0.024,0.0012);
	vec3 frame = metal.rgb * (0.70+0.25*cos((uv.y-uv.x)*3.14));
	ink = mix(ink,frame,clamp(outer+inner*0.7,0.0,1.0));
	float gem = 1.0-smoothstep(0.008,0.012,abs(uv.x-0.5)+abs(uv.y-0.045));
	ink = mix(ink,metal.rgb*1.15,gem);
	ink += selected*outer*0.15;
	if (medallion) {
		vec2 q = uv - 0.5;
		float r = length(q);
		float aa = max(fwidth(r)*0.56, 0.001);
		float a = atan(q.y, q.x + 0.00001);
		// Polished gold lips around a dark enamel channel.
		float shine = 0.5 + 0.34*cos(2.0*a-1.15) + 0.16*cos(5.0*a+1.4);
		vec3 bronze = vec3(0.39,0.16,0.035);
		vec3 gold = mix(vec3(0.79,0.43,0.12),vec3(1.0,0.94,0.66),shine);
		vec3 rim = vec3(0.14,0.055,0.018);
		float bevel = 1.0-smoothstep(0.0,0.021,abs(r-0.448));
		rim = mix(rim, mix(bronze,gold,bevel),1.0-smoothstep(0.012,0.012+aa,abs(r-0.448)));
		rim += vec3(0.33,0.26,0.14)*exp(-180.0*abs(r-0.451));
		rim = mix(rim,gold,1.0-smoothstep(0.004,0.004+aa,abs(r-0.406)));
		float marks = smoothstep(0.68,0.98,cos(a*48.0));
		rim += gold*marks*0.6*(1.0-smoothstep(0.003,0.003+aa,abs(r-0.423)));
		ink = mix(mix(bg,portrait.rgb,portrait.a),rim,smoothstep(0.39-aa,0.39+aa,r));
		silhouette = 1.0-smoothstep(0.477-aa,0.477+aa,r);
		// A single faceted lozenge at six o'clock.
		vec2 facet = q-vec2(0.0,0.422);
		float cut = abs(facet.x)*0.73+abs(facet.y);
		vec3 jewel = mix(vec3(0.87,0.49,0.11),vec3(1.0,0.97,0.73),step(facet.y,0.0)*0.62+step(facet.x,0.0)*0.38);
		ink = mix(ink,mix(jewel,bronze,smoothstep(0.036,0.048,cut)),1.0-smoothstep(0.048,0.048+aa,cut));
	}
	COLOR = vec4(ink,silhouette)*portrait_tint;
}
