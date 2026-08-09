shader_type canvas_item;
render_mode unshaded, blend_mul;

// The tint remains a palette-owned input. It only gives the dark fibres a very
// slight warm bias; the overlay never paints an opaque paper-coloured veil.
uniform vec4 paper_tint : source_color = vec4(0.843137, 0.819608, 0.749020, 1.0);
uniform float paper_strength : hint_range(0.0, 0.035, 0.0025) = 0.03;

float hash_21(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 local = fract(point);
	vec2 blend = local * local * (3.0 - 2.0 * local);

	float bottom = mix(hash_21(cell), hash_21(cell + vec2(1.0, 0.0)), blend.x);
	float top = mix(hash_21(cell + vec2(0.0, 1.0)), hash_21(cell + vec2(1.0, 1.0)), blend.x);
	return mix(bottom, top, blend.y);
}

void fragment() {
	vec2 paper_uv = UV;
	float pulp = value_noise(paper_uv * vec2(5.0, 3.5) + vec2(17.0, 29.0));
	float long_fibres = value_noise(paper_uv * vec2(52.0, 690.0) + vec2(7.0, 41.0));
	float cross_fibres = value_noise(paper_uv * vec2(610.0, 82.0) + vec2(53.0, 11.0));
	float fine_grain = hash_21(floor(paper_uv * vec2(960.0, 540.0)));

	float fibre_pattern = pulp * 0.44 + long_fibres * 0.25 + cross_fibres * 0.23 + fine_grain * 0.08;
	fibre_pattern = smoothstep(0.16, 0.86, fibre_pattern);
	float darkening = paper_strength * mix(0.34, 1.0, fibre_pattern);

	float strongest_tint_channel = max(max(paper_tint.r, paper_tint.g), paper_tint.b);
	vec3 tint_ratio = paper_tint.rgb / max(strongest_tint_channel, 0.0001);
	vec3 warm_bias = mix(vec3(1.0), tint_ratio, paper_strength * 0.22);
	COLOR = vec4(vec3(1.0 - darkening) * warm_bias, 1.0);
}
