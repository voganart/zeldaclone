shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

// Круги на воде вокруг кувшинки. progress 0..1 задаёт скрипт листа.
instance uniform float progress : hint_range(0.0, 1.0) = 1.0;
uniform vec4 color : source_color = vec4(0.9, 1.0, 0.95, 0.7);

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float a = smoothstep(0.05, 0.0, abs(r - mix(0.45, 0.98, progress)) - 0.012);
	a += 0.5 * smoothstep(0.04, 0.0, abs(r - mix(0.35, 0.8, progress)) - 0.008);
	ALBEDO = color.rgb;
	ALPHA = a * color.a * (1.0 - progress);
}
