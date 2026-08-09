shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, fog_disabled;

uniform vec4 highlight_color : source_color = vec4(1.0, 1.0, 1.0, 0.94902);
uniform float hex_radius = 1.03;

varying vec2 local_position;

const float HEX_APOTHEM = 0.8660254;

void vertex() {
    local_position = VERTEX.xz;
}

void fragment() {
    vec2 normalized_position = local_position / max(hex_radius, 0.001);
    vec2 point = abs(normalized_position);
    float hex_distance = max(point.x, point.y * HEX_APOTHEM + point.x * 0.5);
    hex_distance /= HEX_APOTHEM;

    // A broad antialiased glow leads into a solid outer core. Both masks only
    // approach one at the perimeter, so the tile interior remains untouched.
    float soft_glow = smoothstep(0.88, 0.95, hex_distance);
    float core_line = smoothstep(0.92, 0.96, hex_distance);
    float outline_alpha = max(core_line, soft_glow * 0.28);

    ALBEDO = highlight_color.rgb;
    ALPHA = highlight_color.a * outline_alpha;
}
