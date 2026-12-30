shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

// Волна рёва: золотой купол раздувается и толкает героя
instance uniform float fade = 0.0; // 1 — видна полностью
uniform vec4 gold : source_color = vec4(1.0, 0.74, 0.22, 1.0);

void fragment() {
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.6);
	ALBEDO = gold.rgb * (1.0 + rim);
	ALPHA = (rim * 0.85 + 0.05) * fade;
}
