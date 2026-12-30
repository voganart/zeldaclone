shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

// Метка удара Королевы: круг с крестом (cross_on) или сектор взмаха. Заливка дорастает до края к моменту удара
instance uniform float progress : hint_range(0.0, 1.0) = 0.0;
instance uniform float half_angle = 4.0; // Больше PI — целый круг
instance uniform float cross_on = 0.0;
instance uniform vec4 tint : source_color = vec4(0.9, 0.02, 0.06, 1.0);
instance uniform vec4 line_tint : source_color = vec4(1.0, 0.93, 0.82, 1.0);

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float d = length(p);
	float turn = abs(atan(p.x, p.y)); // Ноль — вперёд, +Z
	float side = (half_angle - turn) * d; // Сколько до боковой кромки сектора
	float inside = step(d, 1.0) * step(0.0, side);
	float edge = max(step(0.93, d), step(side, 0.05) * step(half_angle, 3.2));
	float bar = min(abs(p.x), abs(p.y));
	float cross_line = cross_on * step(bar, 0.045) * step(d, 0.93);
	float ring = cross_on * step(abs(d - 0.8), 0.025);
	float line = max(edge, max(cross_line, ring));
	float fill = mix(0.38, 0.72, step(d, progress));
	ALBEDO = mix(tint.rgb, line_tint.rgb, line);
	ALPHA = inside * max(line * 0.95, fill);
}
