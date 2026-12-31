shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

// Сектор пола перед ударом корней: яркий клин, заливка бежит от стебля к стене и к моменту удара доходит до края
instance uniform float progress : hint_range(0.0, 1.0) = 0.0;
instance uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform float half_angle = 0.5236;
uniform float inner = 0.13;
uniform vec4 tint : source_color = vec4(0.95, 0.03, 0.06, 1.0);
uniform vec4 line_tint : source_color = vec4(1.0, 0.86, 0.7, 1.0);

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float d = length(p);
	float side = (half_angle - abs(atan(p.x, p.y))) * d;
	float inside = step(d, 1.0) * step(inner, d) * step(0.004, side);
	float line = max(step(0.975, d), step(side, 0.018));
	float fill = mix(0.4, 0.78, step(d, mix(inner, 1.0, progress)));
	ALBEDO = mix(tint.rgb, line_tint.rgb, line);
	ALPHA = inside * max(line * 0.95, fill) * strength;
}
