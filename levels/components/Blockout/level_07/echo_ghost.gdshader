shader_type spatial;
render_mode blend_mix, unshaded, cull_back, shadows_disabled;

// Отголосок: прозрачный Тико. Край светится, по телу снизу вверх идут полосы
uniform vec4 color : source_color = vec4(0.72, 0.6, 1.0, 1.0);
uniform float body = 0.34; // Плотность середины
uniform float glow = 1.0;
varying float high;

void vertex() {
	high = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.8);
	float band = 0.5 + 0.5 * sin(high * 16.0 - TIME * 4.0);
	ALBEDO = color.rgb * (0.75 + rim * 0.9 + band * 0.12) * glow;
	ALPHA = clamp(body + rim * 0.6 + band * 0.06, 0.0, 1.0) * color.a;
}
