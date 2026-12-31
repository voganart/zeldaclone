shader_type canvas_item;

// Края экрана темнеют, пока время замедлено
uniform float power : hint_range(0.0, 1.0) = 0.0;
uniform vec4 color : source_color = vec4(0.04, 0.06, 0.2, 1.0);

void fragment() {
	float away = length((UV - 0.5) * vec2(1.25, 1.1));
	COLOR = vec4(color.rgb, smoothstep(0.28, 0.75, away) * 0.8 * power + 0.1 * power);
}
