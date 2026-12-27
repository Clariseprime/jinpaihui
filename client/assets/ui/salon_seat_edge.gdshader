shader_type canvas_item;
varying vec2 pos;
void vertex() { pos = VERTEX.xy; }
void fragment() {
	float edge = smoothstep(329.0, 350.0, pos.y) * (1.0 - smoothstep(83.0, 99.0, pos.x));
	COLOR.rgb *= 1.0 - edge * 0.6;
	COLOR.a *= 1.0 - edge;
}
