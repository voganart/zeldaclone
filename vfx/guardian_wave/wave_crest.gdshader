shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Огненный гребень над опасной полосой: рваная стенка, которую видно и сбоку, и сквозь камни.
// UV.x - угол, UV.y - высота; UV2.x - ряд языков (передний и задний).

#include "wave_common.gdshaderinc"

uniform float height = 0.62;

varying float present;

void vertex() {
	float angle = UV.x * TAU;
	float r = front + mix(0.12, -0.2, UV2.x) + 0.14 * UV.y;
	vec2 g = ground(angle, r);
	present = g.y;
	float h = height * mix(1.0, 0.75, UV2.x) * level;
	VERTEX = vec3(cos(angle) * r, g.x + h * UV.y - 0.04, sin(angle) * r);
}

float zigzag(float x) {
	return abs(fract(x) * 2.0 - 1.0);
}

void fragment() {
	// Языков на метр одинаково при любом радиусе: ряды частот переливаются один в другой
	float shift = UV2.x * 0.37;
	float octave = log2(max(front, 1.0) * 5.0);
	float base = exp2(floor(octave));
	float t = TIME * 2.2;
	float a = 0.45 * zigzag(UV.x * base + shift + t * 0.35) + 0.3 * zigzag(UV.x * base * 2.0 - t * 0.6);
	float b = 0.45 * zigzag(UV.x * base * 2.0 + shift - t * 0.35) + 0.3 * zigzag(UV.x * base * 4.0 + t * 0.6);
	float top = 0.28 + mix(a, b, smoothstep(0.35, 0.65, fract(octave)));
	float k = UV.y / top;
	float aa = fwidth(k);
	ALBEDO = k < 0.3 ? WHITE_HOT : lava(1.1 - k * 0.75);
	ALPHA = (1.0 - smoothstep(1.0 - aa, 1.0 + aa, k)) * mix(0.95, 0.65, k) * step(0.05, level) * smoothstep(0.45, 0.6, present);
}
