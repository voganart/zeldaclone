shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Расширяющееся кольцо для GPUParticles3D (amount = 1). Лежит в плоскости XY эмиттера.
// Растёт сам квад, поэтому прозрачная площадь минимальна. INSTANCE_CUSTOM.y - фаза жизни.

uniform vec4 inner_color : source_color = vec4(1.0, 0.72, 0.12, 1.0);
uniform vec4 outer_color : source_color = vec4(1.0, 0.98, 0.85, 1.0);
uniform float start_scale : hint_range(0.0, 1.0) = 0.2;
uniform float thickness : hint_range(0.05, 1.0) = 0.45;

varying float phase;

void vertex() {
	phase = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	VERTEX.xy *= mix(start_scale, 1.0, 1.0 - pow(1.0 - phase, 3.0));
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float aa = max(fwidth(r), 0.0001);
	float inner = 1.0 - thickness * (1.0 - phase);

	ALBEDO = mix(inner_color.rgb, outer_color.rgb, smoothstep(inner, 1.0, r));
	ALPHA = smoothstep(inner - aa, inner, r) * (1.0 - smoothstep(1.0 - aa, 1.0, r)) * (1.0 - smoothstep(0.85, 1.0, phase));
}
