shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// След ветра под рывком: полосы вдоль пути. UV.x — поперёк, UV.y — метры от начала

uniform vec4 color : source_color = vec4(0.8, 1.0, 1.0, 1.0);
uniform float fade = 1.0;
uniform float track_length = 1.0;
uniform float lanes = 9.0;

float hash(float n) {
	return fract(sin(n * 91.7) * 4375.5);
}

void fragment() {
	float lane = floor(UV.x * lanes);
	float across = abs(fract(UV.x * lanes) - 0.5) * 2.0;
	float seed = hash(lane + 1.0);
	// Каждая полоса своей длины и бежит со своей скоростью
	float along = fract(UV.y * mix(0.3, 0.5, seed) - TIME * mix(2.0, 3.5, seed) + seed * 7.0);
	float width = along * smoothstep(1.0, 0.85, along) * 0.8;
	float streak = 1.0 - smoothstep(width - 0.12, width, across);
	float edge = 1.0 - pow(abs(UV.x * 2.0 - 1.0), 3.0);
	ALBEDO = color.rgb;
	ALPHA = streak * edge * smoothstep(0.0, 1.2, UV.y) * clamp(fade, 0.0, 1.0) * 0.85;
}
