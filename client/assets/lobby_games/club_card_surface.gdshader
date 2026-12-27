shader_type canvas_item;
uniform sampler2D silk : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 light_tone : source_color;
uniform vec4 dark_tone : source_color;
uniform vec2 card_size = vec2(300.0, 160.0);
uniform vec4 side_insets;
uniform vec2 top_insets;
uniform bool sheen = false;
uniform float emphasis = 0.0;

#include "res://assets/lobby_games/club_display_sweep.gdshaderinc"

uniform vec2 stage_origin;
varying vec2 stage_point;

void vertex() {
	stage_point = stage_origin + VERTEX;
}

void fragment() {
	vec4 sides = vec4(mix(side_insets.x, side_insets.z, UV.y), mix(side_insets.y, side_insets.w, UV.y), mix(top_insets.x, top_insets.y, UV.x), 0.0);
	vec2 face_size = card_size - vec2(sides.x + sides.y, sides.z);
	vec2 face_center = vec2(sides.x, sides.z) + face_size * .5;
	vec2 half_size = face_size * .5;
	vec2 q = abs(UV * card_size - face_center) - (half_size - 18.0);
	float dist = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - 18.0;
	float mask = 1.0 - smoothstep(-1.2, .6, dist);
	float light = .86 - UV.y * .50 - UV.x * .20;
	light += .26 * exp(-dot((UV-vec2(.22,.25))*vec2(2.6,2.0),(UV-vec2(.22,.25))*vec2(2.6,2.0)));
	float fold_line = UV.y - (.78 + .14 * sin(UV.x*4.3-1.0) - UV.x*.1);
	float fold = .12*exp(-abs(fold_line)*23.0) - .12*exp(-abs(fold_line+.09)*22.0);

	float fabric = texture(silk, UV).r;
	vec3 tint = mix(dark_tone.rgb, light_tone.rgb, clamp(light*.55 + fold*.45 + (fabric-.16)*1.30, .02, 1.0));
	tint *= .71 + fabric*.85;
	tint += vec3(.24,.16,.075)*smoothstep(.35,.74,fabric)*.38;

	tint *= 1.0+emphasis*.10;
	float rim = smoothstep(-3.2,-1.2,dist);
	float crest = clamp(.8-UV.y*.48+cos(UV.x*8.0)*.16, 0.0, 1.0);
	vec3 metal = mix(vec3(.34,.21,.10),vec3(1.0,.84,.53),crest+emphasis*.12);
	float inner_distance = (dist + 6.0) * 1.12;
	float inner = exp(-inner_distance * inner_distance) * .25;
	if (sheen) {
		// Feather the moving light into the fabric before it reaches the trim.
		float fabric_mask = 1.0 - smoothstep(-20.0, -8.0, dist);
		tint += vec3(.19, .137, .066) * display_sweep(stage_point) * fabric_mask;
	}
	COLOR = vec4(mix(tint,metal,clamp(rim+inner,0.0,1.0)), mask);
}