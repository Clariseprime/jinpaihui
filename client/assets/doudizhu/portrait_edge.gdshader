shader_type canvas_item;
void fragment() {
 vec4 c = texture(TEXTURE, UV);
 float l=dot(c.rgb,vec3(0.2126,0.7152,0.0722));
 c.rgb=mix(vec3(l),c.rgb,0.88)*vec3(0.97,0.98,1.0);
 c.rgb *= 1.0 - .23*smoothstep(.75,1.,UV.y);
 COLOR = c;
}
