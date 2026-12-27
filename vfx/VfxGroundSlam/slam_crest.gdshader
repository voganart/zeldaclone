shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Гребень ударной волны: стенка-кольцо высотой с колено с рваным верхом.

#include "slam_common.gdshaderinc"

uniform float height = 0.75;
uniform float spin = 0.0;

varying float present;

void vertex() {
	float front = wave_front(time);
	float life = clamp(time / 0.42, 0.0, 1.0);
	vec2 dir = normalize(VERTEX.xz);
	// Верх наклонён наружу, волна катится от героя
	vec2 xz = dir * radius * (front - 0.05 * (1.0 - UV.y));
	vec2 g = ground(xz);
	present = g.y;
	float h = height * sqrt(radius / 3.0) * sin(PI * pow(life, 0.6));
	VERTEX = vec3(xz.x, g.x + h * (1.0 - UV.y) - 0.03 * UV.y, xz.y);
}

float zigzag(float x) {
	return abs(fract(x) * 2.0 - 1.0);
}

void fragment() {
	float up = 1.0 - UV.y;
	float a = UV.x + spin;
	float top = 0.42 + 0.33 * zigzag(a * 19.0 + time * 1.5) + 0.25 * zigzag(a * 31.0 - time * 2.5);
	float k = up / top;
	float life = clamp(time / 0.42, 0.0, 1.0);
	float cut = 1.0 - smoothstep(0.55, 1.0, life);
	float aa = fwidth(k);
	ALBEDO = lava(1.0 - k * 0.8 - life * 0.2) * 1.3;
	ALPHA = (1.0 - smoothstep(cut - aa, cut + aa, k)) * mix(0.95, 0.55, k) * step(0.6, present);
}
