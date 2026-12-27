shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Мультяшная звезда удара для GPUParticles3D (amount = 1, transform_align = Z Billboard).
// INSTANCE_CUSTOM.x - угол, INSTANCE_CUSTOM.y - фаза жизни (0 -> 1).

uniform vec4 core_color : source_color = vec4(1.0, 0.98, 0.85, 1.0);
uniform vec4 edge_color : source_color = vec4(1.0, 0.72, 0.12, 1.0);
uniform float spikes = 10.0; // Только чётное число
uniform float inner_radius : hint_range(0.1, 1.0) = 0.36;
uniform float camera_offset = 0.4; // Сдвиг к камере, чтобы вспышка не тонула в теле врага

varying float phase;

void vertex() {
	phase = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	float s = sin(INSTANCE_CUSTOM.x);
	float c = cos(INSTANCE_CUSTOM.x);
	vec2 p = VERTEX.xy * mix(0.6, 1.0, 1.0 - pow(1.0 - phase, 4.0));
	VERTEX.xy = vec2(p.x * c - p.y * s, p.x * s + p.y * c);
	VERTEX.z += camera_offset;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float turn = atan(p.y, p.x) / TAU * spikes;
	float tip = abs(fract(turn) * 2.0 - 1.0);
	float spike_length = mix(1.0, 0.68, mod(floor(turn + 0.5), 2.0));
	float d = length(p) / mix(inner_radius, spike_length, tip * tip);
	float aa = max(fwidth(d), 0.0001);
	// Звезда выгорает из центра
	float hole = smoothstep(0.3, 1.0, phase) * 1.02;

	ALBEDO = mix(core_color.rgb, edge_color.rgb, smoothstep(0.55, 0.62, d));
	ALPHA = (1.0 - smoothstep(1.0 - aa, 1.0, d)) * smoothstep(hole - aa, hole, d);
}
