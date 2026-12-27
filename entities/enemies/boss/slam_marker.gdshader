shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

// Метка удара: контур зоны и заливка, растущая к моменту удара
instance uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 color : source_color = vec4(1.0, 0.33, 0.08, 1.0);

void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	float edge = step(0.92, d) * step(d, 1.0);
	float fill = step(d, progress) * 0.38;
	ALBEDO = color.rgb;
	ALPHA = max(edge * 0.85, fill);
}
