// Close the upper and lower lids toward the center of the eye. Once covered,
// sample nearby skin instead of squeezing the pupil into a dark horizontal bar.
vec2 blink_sample_position(vec2 pixel, vec2 center, vec2 radius, float slope, float closure) {
	vec2 q = pixel - center;
	float x = q.x / radius.x;
	if (abs(x) >= 1.0 || closure <= 0.0) {
		return pixel;
	}
	q.y -= slope * q.x;
	float silhouette = sqrt(max(0.0, 1.0 - x * x));
	float eye_half_height = radius.y * silhouette;
	if (abs(q.y) >= eye_half_height) {
		return pixel;
	}
	float amount = closure * (1.0 - smoothstep(0.82, 1.0, abs(x)));
	float aperture = max(0.24, eye_half_height * (1.0 - amount));
	float sampled_y;
	if (q.y < -aperture) {
		sampled_y = -eye_half_height * 1.12;
	} else if (q.y > aperture) {
		sampled_y = eye_half_height * 1.12;
	} else {
		float open_y = q.y / max(aperture, 0.24) * eye_half_height * 0.72;
		float closed_lid_line = -eye_half_height * 0.56;
		sampled_y = mix(open_y, closed_lid_line, amount);
	}
	return pixel + vec2(0.0, sampled_y - q.y);
}
