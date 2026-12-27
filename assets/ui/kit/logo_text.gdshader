shader_type canvas_item;

// Чисто белая заливка букв получает светотень камня; обводки (не чисто белые) не трогаем.
uniform vec3 top_color : source_color = vec3(1.0, 1.0, 0.98);
uniform vec3 bottom_color : source_color = vec3(0.55, 0.86, 0.93);
uniform float split = 78.0;
varying float y;
varying float fill;

void vertex() {
	y = VERTEX.y;
	fill = step(2.99, COLOR.r + COLOR.g + COLOR.b);
}

void fragment() {
	vec3 stone = mix(top_color, bottom_color, smoothstep(split - 1.5, split + 1.5, y));
	COLOR.rgb = mix(COLOR.rgb, stone, fill);
}
