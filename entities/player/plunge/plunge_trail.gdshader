shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Рваный конус воздуха за падающим Тико. UV.y: 0 — хвост, 1 — у клинка
uniform vec4 color : source_color = vec4(0.8, 0.95, 1.0, 1.0);
uniform float power : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float lane = floor(UV.x * 14.0);
	float seed = fract(sin(lane * 78.23) * 4375.5);
	float edge = abs(fract(UV.x * 14.0) * 2.0 - 1.0);
	float start = mix(0.05, 0.7, seed);
	float run = fract(UV.y * 1.4 + seed + TIME * 5.0);
	float stripe = step(edge, mix(0.15, 0.75, UV.y) * (0.5 + seed * 0.5)) * step(start, UV.y) * step(0.25, run);
	ALBEDO = mix(color.rgb, vec3(1.0), UV.y * 0.5);
	ALPHA = stripe * power * smoothstep(0.0, 0.35, UV.y) * 0.85;
}
