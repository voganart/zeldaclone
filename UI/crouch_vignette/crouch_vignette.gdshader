shader_type canvas_item;

// Тёмные чернильные края: центр кадра остаётся чистым
uniform vec4 ink : source_color = vec4(0.04, 0.05, 0.13, 1.0);
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float inner = 0.42;
uniform float outer = 0.98;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	// Рваный край, как мазок кисти в интерфейсе
	float a = atan(p.y, p.x);
	float ragged = sin(a * 5.0 + 0.7) * 0.03 + sin(a * 13.0) * 0.015;
	float edge = pow(pow(abs(p.x), 2.6) + pow(abs(p.y), 2.6), 1.0 / 2.6);
	// Дыхание: край чуть сжимается и отпускает
	edge += ragged + sin(TIME * 1.6) * 0.012;
	COLOR = vec4(ink.rgb, smoothstep(inner, outer, edge) * ink.a * amount);
}
