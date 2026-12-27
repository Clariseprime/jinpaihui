float display_sweep(vec2 point) {
	float phase = fract(TIME * .11 + .20);
	float center = mix(470.0, 1970.0, smoothstep(0.0, .48, phase));
	float distance_to_band = point.x + (point.y - 400.0) * .32 - center;
	float core = distance_to_band / 39.0;
	float halo = distance_to_band / 91.0;
	return exp(-core * core) * .70 + exp(-halo * halo) * .30;
}
