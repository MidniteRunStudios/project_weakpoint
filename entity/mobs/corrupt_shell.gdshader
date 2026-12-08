shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform vec4 outer_color : source_color = vec4(0.7, 0.2, 1.0, 0.5);
uniform vec4 inner_color : source_color = vec4(0.0, 0.0, 0.0, 0.0);

uniform float fresnel_power = 1.0;
uniform float edge_brightness = 3;
uniform float center_radius = 0.6
;

void fragment() {
    // View angle
    float fresnel = pow(
        1.0 - max(dot(NORMAL, VIEW), 0.0),
        fresnel_power
    );

    // Object-space center mask
    vec3 local_pos = VERTEX;
    float dist = length(local_pos);

    float center_mask = 1.0 - smoothstep(
        center_radius,
        center_radius + 0.3,
        dist
    );

    // Blend black center into purple edges
    vec3 color = mix(
        outer_color.rgb,
        inner_color.rgb,
        center_mask
    );

    // Bright purple rim
    color += outer_color.rgb * fresnel * edge_brightness;

    ALBEDO = color;

    // More transparent in center, stronger at edges
float center_alpha = center_mask; // 1.0 in center, 0.0 at edges
float edge_alpha = outer_color.a * fresnel;

ALPHA = max(edge_alpha, center_alpha);
EMISSION = outer_color.rgb * fresnel * 0.8;
}