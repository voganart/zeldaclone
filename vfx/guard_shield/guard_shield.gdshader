shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Щит из пластин: прозрачная середина, яркие рёбра. UV2.x — расстояние до края пластины, UV2.y — её номер
uniform vec4 plate_color : source_color = vec4(0.16, 0.62, 0.85, 1.0);
uniform vec4 edge_color : source_color = vec4(0.75, 1.0, 1.0, 1.0);

instance uniform float opacity : hint_range(0.0, 1.0) = 1.0;
instance uniform float flash : hint_range(0.0, 1.0) = 0.0;
instance uniform float burst : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	VERTEX += NORMAL * (burst * (1.0 + UV2.y * 1.4) - flash * 0.07);
	VERTEX.y -= burst * burst * 0.9;
}

void fragment() {
	float width = fwidth(UV2.x);
	float edge = 1.0 - smoothstep(0.045, 0.045 + width, UV2.x);
	float shimmer = 0.5 + 0.5 * sin(TIME * 3.0 + UV2.y * 21.0);
	ALBEDO = mix(plate_color.rgb, edge_color.rgb, max(edge, flash));
	ALPHA = max(mix(0.2, 0.34, shimmer) + flash * 0.5, edge * 0.9) * opacity;
}
