shader_type spatial;
render_mode unshaded, depth_draw_always, shadows_disabled, fog_disabled;

// Тело призрака: почти прозрачное, край чуть плотнее. Пишет глубину, чтобы обводка не лезла внутрь
uniform vec4 color : source_color = vec4(0.72, 0.9, 1.0, 1.0);
uniform float fill : hint_range(0.0, 1.0) = 0.2;
uniform float rim : hint_range(0.0, 1.0) = 0.1;
instance uniform float visibility : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	ALBEDO = color.rgb;
	ALPHA = (fill + rim * edge) * visibility;
}
