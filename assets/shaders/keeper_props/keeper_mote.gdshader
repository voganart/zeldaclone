shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Частица света для GPUParticles3D: ромб с мягким ореолом. Цвет и угасание - из color_ramp.
uniform float energy = 1.6;
uniform float halo : hint_range(0.0, 1.0) = 0.35;

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float diamond = 1.0 - smoothstep(0.42, 0.5, p.x + p.y);
	float soft = pow(clamp(1.0 - length(p), 0.0, 1.0), 2.0) * halo;
	ALBEDO = mix(COLOR.rgb, vec3(1.0), diamond * 0.45) * energy;
	ALPHA = (diamond + soft) * COLOR.a;
}
