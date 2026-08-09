shader_type spatial;
render_mode unshaded, specular_disabled, cull_back;

// These defaults mirror the locked palette. Runtime materials inject the same
// colors through StylePalette so this shader never invents a new hue.
uniform vec4 shallow_color : source_color = vec4(0.423529, 0.603922, 0.666667, 1.0);
uniform vec4 deep_color : source_color = vec4(0.239216, 0.396078, 0.447059, 1.0);
uniform vec4 edge_color : source_color = vec4(0.843137, 0.819608, 0.749020, 0.278431);
uniform vec4 ink_color : source_color = vec4(0.160784, 0.227451, 0.207843, 1.0);
uniform vec4 ripple_color : source_color = vec4(0.462745, 0.592157, 0.549020, 1.0);
uniform vec4 sparkle_color : source_color = vec4(0.933333, 0.905882, 0.843137, 1.0);
uniform float flow_speed : hint_range(0.0, 0.12, 0.005) = 0.055;
uniform float ripple_scale : hint_range(2.0, 12.0, 0.1) = 7.5;
uniform float ripple_strength : hint_range(0.0, 0.4, 0.01) = 0.14;
uniform float sparkle_scale : hint_range(8.0, 24.0, 0.5) = 16.0;
uniform float sparkle_strength : hint_range(0.0, 0.4, 0.01) = 0.24;
uniform vec4 wave_crest_color : source_color = vec4(0.462745, 0.592157, 0.549020, 1.0);
uniform vec4 wave_trough_color : source_color = vec4(0.239216, 0.396078, 0.447059, 1.0);
uniform float wave_scale : hint_range(1.5, 8.0, 0.1) = 3.6;
uniform float wave_strength : hint_range(0.0, 0.5, 0.01) = 0.34;
uniform float wave_steepness : hint_range(0.0, 0.3, 0.01) = 0.18;

varying vec3 world_position;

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

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 map_position = world_position.xz;
	float drift = TIME * flow_speed;
	vec2 direction_a = normalize(vec2(0.96, 0.28));
	vec2 direction_b = normalize(vec2(-0.48, 0.88));
	vec2 perpendicular_a = vec2(-direction_a.y, direction_a.x);

	// Keep the mineral wash broad and low contrast. The former hard, low-frequency
	// color islands read as separate glossy plates on the flat water geometry.
	float wash_layer = value_noise(
		map_position * 0.48 + vec2(drift * 0.52, -drift * 0.31) + vec2(7.3, 31.9)
	);
	float flow_layer = value_noise(
		vec2(
			map_position.x * 0.86 + map_position.y * 0.18,
			map_position.y * 1.42 - map_position.x * 0.14
		) + vec2(-drift * 0.76, drift * 1.08) + vec2(53.7, 11.5)
	);
	vec2 warped_position = map_position + (vec2(wash_layer, flow_layer) - 0.5) * 0.18;
	float wash = clamp(
		0.48 + (wash_layer - 0.5) * 0.30 + (flow_layer - 0.5) * 0.10,
		0.31,
		0.66
	);
	vec3 water_color = mix(deep_color.rgb, shallow_color.rgb, wash);

	// Broad crossed waves receive a paired light and dark slope. This is a
	// palette-controlled relief cue rather than physical specular lighting, so
	// the surface gains volume without returning to the former plastic look.
	float wave_phase_a = dot(warped_position, direction_a) * wave_scale;
	wave_phase_a += drift * 5.2 + (wash_layer - 0.5) * 1.10;
	float wave_phase_b = dot(warped_position, direction_b) * (wave_scale * 1.37);
	wave_phase_b -= drift * 3.7 - (flow_layer - 0.5) * 0.92;
	float wave_height = sin(wave_phase_a) * 0.68 + sin(wave_phase_b) * 0.32;
	vec2 wave_gradient = direction_a * cos(wave_phase_a) * wave_scale * 0.68;
	wave_gradient += direction_b * cos(wave_phase_b) * (wave_scale * 1.37) * 0.32;
	wave_gradient *= wave_steepness * mix(0.72, 1.0, flow_layer);
	float slope_facing = dot(wave_gradient, normalize(vec2(-0.55, 0.84)));
	float light_slope = smoothstep(0.015, 0.28, slope_facing);
	float dark_slope = smoothstep(0.015, 0.28, -slope_facing);
	float crest = smoothstep(-0.04, 0.76, wave_height);
	float trough = smoothstep(-0.04, 0.76, -wave_height);
	float crest_mix = clamp(crest * 0.56 + light_slope * 0.82, 0.0, 1.0);
	float trough_mix = clamp(trough * 0.62 + dark_slope * 0.82, 0.0, 1.0);
	water_color = mix(water_color, wave_trough_color.rgb, trough_mix * wave_strength);
	water_color = mix(water_color, wave_crest_color.rgb, crest_mix * wave_strength);
	// A gentle value shift across the two slopes makes the broad forms readable
	// from the default camera. It stays diffuse and pigment-like: no Fresnel,
	// reflection probe, or specular response is involved.
	float relief_value = light_slope - dark_slope;
	water_color *= 1.0 + relief_value * wave_strength * 0.34;

	// Two narrow, gently drifting ridges make the water read as hand-painted
	// ripples. A higher-frequency world-space mask breaks them into short strokes
	// so the center and arm primitives remain visually continuous.
	float breakup_layer = value_noise(
		vec2(
			dot(warped_position, direction_a) * 2.15,
			dot(warped_position, perpendicular_a) * 4.60
		) + vec2(drift * 1.35, -drift * 1.80) + vec2(17.1, 73.4)
	);
	float phase_a = dot(warped_position, direction_a) * ripple_scale;
	phase_a += wave_height * 0.56;
	phase_a += drift * 12.0 + (wash_layer - 0.5) * 1.45;
	float phase_b = dot(warped_position, direction_b) * (ripple_scale * 1.24);
	phase_b -= wave_height * 0.38;
	phase_b -= drift * 8.5 - (flow_layer - 0.5) * 1.20;
	float ridge_a = 1.0 - abs(sin(phase_a));
	float ridge_b = 1.0 - abs(sin(phase_b));
	float antialias_a = max(fwidth(ridge_a) * 1.5, 0.015);
	float antialias_b = max(fwidth(ridge_b) * 1.5, 0.015);
	float ripple_a = smoothstep(0.58 - antialias_a, 0.78 + antialias_a, ridge_a);
	ripple_a *= smoothstep(0.44, 0.70, breakup_layer);
	float ripple_b = smoothstep(0.64 - antialias_b, 0.84 + antialias_b, ridge_b);
	ripple_b *= smoothstep(0.48, 0.76, 1.0 - breakup_layer) * 0.58;
	float ripple = clamp(max(ripple_a, ripple_b), 0.0, 1.0);
	vec3 ripple_tint = mix(ripple_color.rgb, edge_color.rgb, edge_color.a * 0.18);
	water_color = mix(water_color, ripple_tint, ripple * ripple_strength);

	// Sparse warm flecks are painted light, not physical reflection. They use a
	// second crest frequency and the same breakup mask to stay cheap on Mobile.
	float sparkle_phase = dot(warped_position, direction_a) * sparkle_scale;
	sparkle_phase -= drift * 20.0 - (flow_layer - 0.5) * 2.10;
	float sparkle_ridge = 1.0 - abs(sin(sparkle_phase));
	float sparkle_antialias = max(fwidth(sparkle_ridge) * 1.75, 0.02);
	float sparkle = smoothstep(
		0.84 - sparkle_antialias,
		0.96 + sparkle_antialias,
		sparkle_ridge
	);
	sparkle *= smoothstep(0.67, 0.86, breakup_layer);
	sparkle *= smoothstep(0.48, 0.86, wave_height * 0.5 + 0.5);
	water_color = mix(water_color, sparkle_color.rgb, sparkle * sparkle_strength);

	float ink_trace = smoothstep(0.82, 0.97, 1.0 - ridge_b);
	ink_trace *= smoothstep(0.70, 0.88, 1.0 - flow_layer) * 0.035;
	ALBEDO = mix(water_color, ink_color.rgb, ink_trace);
	METALLIC = 0.0;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
