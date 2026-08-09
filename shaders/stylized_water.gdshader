shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

uniform vec4 shallow_color : source_color = vec4(0.46, 0.66, 0.69, 1.0);
uniform vec4 deep_color : source_color = vec4(0.25, 0.48, 0.54, 1.0);
uniform vec4 edge_color : source_color = vec4(0.67, 0.83, 0.84, 0.28);
uniform float flow_speed = 0.65;

void fragment() {
    float band = sin((UV.x + UV.y) * 8.0 + TIME * flow_speed) * 0.5 + 0.5;
    vec3 water_color = mix(deep_color.rgb, shallow_color.rgb, band * 0.24 + 0.38);
    vec2 centered_uv = abs(UV - vec2(0.5));
    float edge = smoothstep(0.34, 0.49, max(centered_uv.x, centered_uv.y));
    ALBEDO = mix(water_color, edge_color.rgb, edge * edge_color.a);
    ROUGHNESS = 0.82;
    SPECULAR = 0.18;
}
