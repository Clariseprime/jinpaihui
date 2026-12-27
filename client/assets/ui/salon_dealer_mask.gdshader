shader_type canvas_item;

// The lower-right corner of the dealer atlas overlaps the next silhouette.
void fragment() {
	COLOR = texture(TEXTURE, UV);
	if (UV.x > 0.70 && UV.y > 0.58) {
		COLOR.a = 0.0;
	}
}
