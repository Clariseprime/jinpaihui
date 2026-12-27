shader_type canvas_item;
#include "res://assets/lobby_games/club_display_sweep.gdshaderinc"

uniform vec2 stage_origin;
varying vec2 stage_point;

void vertex() {
	stage_point = stage_origin + VERTEX;
}

void fragment() {
	COLOR.rgb += vec3(.16, .115, .055) * display_sweep(stage_point);
}
