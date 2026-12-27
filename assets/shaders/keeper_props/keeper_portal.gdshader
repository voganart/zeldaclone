shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Мультяшная воронка: плоские цветовые полосы, закрученные к центру, и живой край.
uniform vec3 dark_color : source_color = vec3(0.1, 0.01, 0.03);
uniform vec3 mid_color : source_color = vec3(0.75, 0.08, 0.03);
uniform vec3 light_color : source_color = vec3(1.0, 0.42, 0.1);
uniform vec3 rim_color : source_color = vec3(1.0, 0.8, 0.4);
uniform vec3 accent_color : source_color = vec3(1.0, 0.6, 0.2);
uniform float accent : hint_range(0.0, 1.0) = 0.0; // Доля золотых нитей
uniform float energy = 1.4;
uniform float arms = 3.0; // Только целое число
uniform float twist = 5.0;
uniform float speed = 3.0;
uniform float core_size : hint_range(0.0, 1.0) = 0.3; // Тёмный зрачок
uniform float core_glow : hint_range(0.0, 1.0) = 0.0; // Светлый центр вместо тёмного
uniform float rim_width : hint_range(0.0, 0.5) = 0.1;
uniform float wobble : hint_range(0.0, 0.2) = 0.05;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
uniform bool use_tint = false; // Перекрасить палитру в tint экземпляра

instance uniform float open : instance_index(0) = 1.0;
instance uniform float flash : instance_index(1) = 0.0;
instance uniform vec4 tint : source_color, instance_index(3) = vec4(1.0, 0.25, 0.08, 1.0);

float band(float edge, float value) {
	float aa = fwidth(value) + 0.02;
	return smoothstep(edge - aa, edge + aa, value);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float t = TIME * speed;

	float border = max(open, 0.001) * (0.82 + wobble * (0.6 * sin(a * 5.0 + t * 0.9) + 0.4 * sin(a * 8.0 - t * 1.3)));
	float d = r / border;

	vec3 c_dark = use_tint ? tint.rgb * tint.rgb * 0.09 + vec3(0.012, 0.004, 0.012) : dark_color;
	vec3 c_mid = use_tint ? tint.rgb * 0.62 : mid_color;
	vec3 c_light = use_tint ? mix(tint.rgb, vec3(1.0, 0.7, 0.2), 0.12) : light_color;
	vec3 c_rim = use_tint ? mix(tint.rgb, vec3(1.0, 0.85, 0.4), 0.38) : rim_color;

	float turn = twist * log(d + 0.12);
	float s = 0.5 + 0.5 * sin(arms * a + turn + t + 0.7 * sin(a * 2.0 - t * 0.35 + d * 3.0));
	float s2 = 0.5 + 0.5 * sin(arms * 2.0 * a + turn * 1.6 + t * 1.4);
	float v = s * 0.62 + s2 * 0.16 + d * 0.24;

	vec3 col = mix(c_dark, c_mid, band(0.4, v));
	col = mix(col, c_light, band(0.7, v));
	col = mix(col, accent_color, accent * band(0.8, s2 * (0.55 + 0.45 * s)) * smoothstep(0.15, 0.5, d));

	float core = 1.0 - smoothstep(core_size * 0.75, core_size, d + 0.07 * (s - 0.5));
	col = mix(col, c_dark * 0.35, core * (1.0 - core_glow));
	col = mix(col, c_light * 1.3, (1.0 - smoothstep(0.0, 0.55, d)) * core_glow);

	float rim = band(1.0 - rim_width * (0.8 + 0.5 * s), d);
	col = mix(col, c_rim * 1.25, rim);
	col += c_rim * flash * (1.3 - d * 0.7);

	float aa = fwidth(d);
	float inside = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, d);
	float body = mix(opacity, 1.0, max(rim, core));
	// Ореол снаружи: гаснет до края квада
	float halo = (1.0 - inside) * pow(clamp(1.0 - (d - 1.0) * 4.5, 0.0, 1.0), 2.0) * (1.0 - smoothstep(0.9, 1.0, r));

	ALBEDO = (col * energy * inside * body + mix(c_mid, c_light, 0.5) * halo * 0.55) * step(0.01, open);
	ALPHA = (inside * body + halo * 0.12) * step(0.01, open);
}
