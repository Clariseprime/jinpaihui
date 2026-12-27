shader_type canvas_item;
uniform vec4 region;
uniform vec2 source_size;
uniform vec2 neck;
uniform vec4 eyes;
uniform vec4 joint;
uniform vec4 arm_angles;
uniform vec2 body_offset;
uniform float head_angle;
uniform float closure;
uniform float room_light=0.0;
uniform int role;
uniform bool table_bust = false;
varying vec2 local;

vec2 swing(vec2 d,float a){
 float c=cos(a),s=sin(a);
 return vec2(c*d.x-s*d.y,s*d.x+c*d.y)-d;
}
void vertex(){
 // Joint coordinates in a 1024 high drawing, independent of atlas resolution.
 local=UV*region.zw*(1024.0/region.w);
 vec2 p=local;
 vec2 d=p-joint.xy;
 float w=1.0-smoothstep(joint.z,joint.w,length(d));
 if(role==0 || role==4) w=(1.0-smoothstep(-35.0,15.0,d.x))*(1.0-smoothstep(0.0,50.0,d.y));

 if(role==5) w=smoothstep(376.0,414.0,p.x)*smoothstep(365.0,470.0,p.y);
 float head=(1.0-smoothstep(neck.y-14.0,neck.y+35.0,p.y))*smoothstep(-119.0,-78.0,p.x-neck.x);
 if(role==2){
  // Follow the diagonal gap between the fingertips and the bun.
  // Keep the thumb root by the cheek anchored as the palm rotates.
  float gap=clamp(185.0+0.53*(p.y-115.0),180.0,216.0);
  float palm=smoothstep(99.0,114.0,p.y)*(1.0-smoothstep(gap-6.0,gap+4.0,p.x));
  w=palm*(1.0-smoothstep(174.0,210.0,p.y))*(1.0-smoothstep(185.0,207.0,p.x));
  head=(1.0-palm)*(1.0-smoothstep(150.0,199.0,p.y));
 }
 vec2 delta=body_offset*(1.0-smoothstep(252.0,675.0,p.y));
 delta+=swing(p-neck,head_angle)*head;
 delta+=swing(d,arm_angles.x)*w;
 delta+=arm_angles.yz*w;
 float fabric=smoothstep(350.0,610.0,p.y)*(1.0-smoothstep(710.0,872.0,p.y));
 delta.x+=arm_angles.w*fabric*(1.0-smoothstep(-95.0,-40.0,p.x-neck.x));
 VERTEX=vec2(256.,0.)+0.75*(p+delta-vec2(region.z*512./region.w,0.));
 UV=(region.xy+clamp(UV*region.zw,vec2(0.5),region.zw-0.5))/source_size;
}
void fragment(){
 vec4 col=COLOR;
 if(closure>0.0 && local.y<150.0){
  vec2 axis=normalize(eyes.zw-eyes.xy);
  vec2 up=vec2(-axis.y,axis.x);
  vec2 e=distance(local,eyes.xy)<distance(local,eyes.zw)?eyes.xy:eyes.zw;
  vec2 diff=local-e;
  vec2 q=vec2(dot(diff,axis),dot(diff,up));
  float x=q.x/13.0;
  float curve=max(0.0,1.0-x*x);
  float line=mix(-7.0,4.0,closure)*curve;
  float lid=(1.0-smoothstep(0.8,1.08,abs(x)))*smoothstep(-9.,-5.,q.y)*(1.0-smoothstep(line,line+1.2,q.y));
  vec3 skin=texture(TEXTURE,UV+up*(9.0-q.y)*region.w/(1024.0*source_size)).rgb * vec3(.93,.85,.83);
  float lash=(1.0-smoothstep(0.45,2.1,abs(q.y-line)))*curve;
  col.rgb=mix(col.rgb,mix(skin,vec3(.13,.045,.04),lash),lid*smoothstep(0.,.38,closure));
 }
 col.rgb*=mix(vec3(1.),vec3(1.035,.986,.973),room_light);
 if(table_bust){
  col.a*=1.0-smoothstep(376.0,472.0,local.y);
 }
 COLOR=col;
}
