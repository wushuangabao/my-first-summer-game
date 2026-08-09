shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;

uniform vec4 base_color : source_color = vec4(0.56, 0.66, 0.51, 1.0);
uniform vec4 light_tint : source_color = vec4(0.93, 0.91, 0.84, 1.0);
uniform vec4 shadow_tint : source_color = vec4(0.16, 0.23, 0.21, 1.0);
uniform vec4 ink_color : source_color = vec4(0.16, 0.23, 0.21, 1.0);
uniform sampler2D wash_texture : repeat_enable, filter_linear_mipmap;
uniform float wash_scale : hint_range(0.05, 1.0, 0.01) = 0.18;
uniform float wash_strength : hint_range(0.0, 0.3, 0.01) = 0.16;
uniform float brush_scale : hint_range(0.5, 8.0, 0.1) = 3.6;
uniform float brush_strength : hint_range(0.0, 0.2, 0.005) = 0.075;
uniform float ink_strength : hint_range(0.0, 0.35, 0.01) = 0.16;
uniform vec4 height_tint_color : source_color = vec4(0.9333, 0.9059, 0.8431, 1.0);
uniform float height_tint_strength : hint_range(0.0, 1.0, 0.01) = 0.0;
uniform float height_gradient_start = 0.0;
uniform float height_gradient_end = 1.0;

varying vec3 world_position;
varying vec3 world_normal;
varying float wash_variation;
varying float local_height;

vec2 dominant_plane_uv(vec3 position, vec3 normal) {
	vec3 weights = abs(normalize(normal));
	if (weights.y >= weights.x && weights.y >= weights.z) {
		return position.xz;
	}
	if (weights.x >= weights.z) {
		return position.zy;
	}
	return position.xy;
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	local_height = VERTEX.y;
}

void fragment() {
	vec3 stable_normal = normalize(world_normal);
	vec2 projection_uv = dominant_plane_uv(world_position, stable_normal);

	float wash_raw = texture(wash_texture, projection_uv * wash_scale).r;
	wash_variation = clamp((wash_raw - 0.82) / 0.18, 0.0, 1.0);

	vec2 brush_uv = vec2(
		projection_uv.x * brush_scale,
		projection_uv.y * brush_scale * 0.16
	);
	float brush_raw = texture(wash_texture, brush_uv + vec2(0.37, 0.61)).r;
	float brush_value = clamp((brush_raw - 0.82) / 0.18, 0.0, 1.0);
	float dry_brush = smoothstep(0.38, 0.76, brush_value);

	float wash_signed = wash_variation * 2.0 - 1.0;
	float safe_gradient_end = max(height_gradient_end, height_gradient_start + 0.0001);
	float height_tint = smoothstep(
		height_gradient_start,
		safe_gradient_end,
		local_height
	) * height_tint_strength;
	vec3 pigment = mix(base_color.rgb, height_tint_color.rgb, height_tint);
	pigment = mix(pigment, ink_color.rgb, max(-wash_signed, 0.0) * wash_strength);
	pigment = mix(pigment, light_tint.rgb, max(wash_signed, 0.0) * wash_strength);
	pigment = mix(pigment, ink_color.rgb, dry_brush * brush_strength);

	float slope = 1.0 - abs(stable_normal.y);
	float grazing = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	float edge_deposit = clamp(
		max(slope * 0.58, grazing) * ink_strength * mix(0.72, 1.0, wash_variation),
		0.0,
		0.28
	);
	pigment = mix(pigment, ink_color.rgb, edge_deposit);

	ALBEDO = pigment;
	METALLIC = 0.0;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	AO = 1.0 - edge_deposit * 0.32;
}

void light() {
	float lambert = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float disturbed_light = clamp(lambert + (wash_variation - 0.5) * 0.10, 0.0, 1.0);
	float middle_mix = smoothstep(0.20, 0.48, disturbed_light);
	float light_mix = smoothstep(0.58, 0.84, disturbed_light);
	float light_level = mix(0.54, 0.78, middle_mix);
	light_level = mix(light_level, 1.0, light_mix);

	vec3 painted_light = mix(ALBEDO, shadow_tint.rgb, (1.0 - light_level) * 0.22);
	painted_light = mix(painted_light, light_tint.rgb, light_mix * 0.08);

	float middle_boundary = 1.0 - smoothstep(0.035, 0.14, abs(disturbed_light - 0.38));
	float light_boundary = 1.0 - smoothstep(0.035, 0.14, abs(disturbed_light - 0.71));
	float boundary_ink = max(middle_boundary, light_boundary) * ink_strength * 0.32;
	painted_light = mix(painted_light, ink_color.rgb, boundary_ink);

	DIFFUSE_LIGHT += painted_light * light_level * LIGHT_COLOR * ATTENUATION / PI;
}
