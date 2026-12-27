shader_type canvas_item;
uniform vec4 atlas_rect;
uniform vec2 card_size;
void fragment() {
 vec2 uv = (UV-atlas_rect.xy)/atlas_rect.zw;
 vec2 q = abs(uv*card_size-card_size*0.5)-(card_size*0.5-vec2(26.0));
 float d=length(max(q,vec2(0.0)))+min(max(q.x,q.y),0.0)-26.0;
 vec4 c=texture(TEXTURE,UV);
 c.a*=1.0-smoothstep(-0.7,0.7,d);
 COLOR=c;
}
