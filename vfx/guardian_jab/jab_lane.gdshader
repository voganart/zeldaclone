shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

// Полоса прямого удара. Замах: контур и заливка от Стража, на фиксации вспыхивает.
// После удара (burn > 0) по земле проносится и догорает огненный след. UV.y: 0 - у Стража, 1 - кулак.
instance uniform float progress : hint_range(0.0, 1.0) = 0.0;
instance uniform float locked : hint_range(0.0, 1.0) = 0.0;
instance uniform float burn = 0.0; // 0..1 - догорание
uniform sampler2D plates : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 color : source_color = vec4(1.0, 0.33, 0.08, 1.0);

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float y = UV.y;
	if (burn > 0.0) {
		float n = texture(plates, vec2(UV.x * 0.5, y * 0.9 - burn * 0.7)).b;
		// Клин: у кулака широко, к Стражу сходит на нет; рвётся к краям по мере сгорания
		// За кулаком закругляется языками и не доходит ни до одного края плоскости
		float edge = x / mix(0.15, 0.8, min(y / 0.75, 1.0)) + (n - 0.35) * 1.1 + burn * 1.25
				+ smoothstep(0.68, 1.0, y) * 1.7 + smoothstep(0.7, 1.0, x) * 0.8;
		float k = 1.0 - edge;
		ALBEDO = k > 0.55 ? vec3(1.5, 1.1, 0.6) : (k > 0.25 ? vec3(1.25, 0.6, 0.12) : vec3(1.0, 0.2, 0.03));
		ALPHA = step(0.0, k) * smoothstep(0.0, 0.12, y) * 0.95;
	} else {
		float tip = smoothstep(0.86, 1.0, y); // Наконечник стрелы
		float inside = step(x, 1.0 - tip * 0.75);
		float edge = inside * max(step(0.86 - tip * 0.75, x), step(0.965, y));
		float fill = inside * step(y, progress) * mix(0.34, 0.6, locked);
		ALBEDO = mix(color.rgb, vec3(1.5, 0.95, 0.45), locked);
		ALPHA = max(edge * 0.85, fill) * smoothstep(0.0, 0.2, y);
	}
}
