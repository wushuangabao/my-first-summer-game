shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix;

uniform vec4 highlight_color : source_color = vec4(0.96, 0.86, 0.54, 0.72);

void fragment() {
    ALBEDO = highlight_color.rgb;
    ALPHA = highlight_color.a;
}
