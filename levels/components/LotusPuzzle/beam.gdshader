shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled, fog_disabled;

// Луч: плотная светлая середина, мягкий золотой край. Ось трубы — локальная Y.
uniform vec4 core : source_color = vec4(1.0, 0.97, 0.78, 1.0);
uniform vec4 glow : source_color = vec4(1.0, 0.74, 0.2, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 1.0;
uniform float fade_up : hint_range(0.0, 1.0) = 0.0;

varying vec3 axis;

void vertex() {
	axis = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

void fragment() {
	vec3 across = VIEW - axis * dot(VIEW, axis);
	float f = clamp(dot(NORMAL, across / max(length(across), 0.05)), 0.0, 1.0);
	float middle = smoothstep(0.86, 0.96, f);
	float wave = 0.92 + 0.08 * sin(TIME * 5.0);
	ALBEDO = mix(glow.rgb, core.rgb, middle);
	ALPHA = strength * mix(f * f * 0.55, 0.95, middle) * wave * mix(1.0, UV.y * 2.0, fade_up);
}
