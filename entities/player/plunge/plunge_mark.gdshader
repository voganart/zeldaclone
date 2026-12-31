shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;

// Подсветка всего тела цели, пока Тико целится сверху
uniform vec4 color : source_color = vec4(0.3, 1.0, 0.9, 1.0);
uniform float power : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	ALBEDO = mix(color.rgb, vec3(1.0), rim * 0.45);
	ALPHA = clamp(0.42 + rim * 0.6, 0.0, 1.0) * power;
}
