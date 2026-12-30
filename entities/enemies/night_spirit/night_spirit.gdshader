shader_type spatial;
render_mode depth_prepass_alpha, cull_back, shadows_disabled;

// Чёрный дух: подол тает и колышется, по краю силуэта — холодный отсвет, в ярости красный.
uniform vec4 body_color : source_color = vec4(0.012, 0.01, 0.025, 1.0);
uniform vec4 calm_rim : source_color = vec4(0.30, 0.22, 0.75, 1.0);
uniform vec4 rage_rim : source_color = vec4(1.0, 0.08, 0.05, 1.0);
uniform float rage : hint_range(0.0, 1.0) = 0.0;
uniform float burn : hint_range(0.0, 1.0) = 0.0; // Свет фонаря в лицо: дух бледнеет
uniform float fade : hint_range(0.0, 1.0) = 1.0;

varying float height;

void vertex() {
	height = VERTEX.y;
	float loose = clamp(1.05 - VERTEX.y, 0.0, 1.0);
	float phase = TIME * 2.6 + VERTEX.y * 4.5;
	VERTEX.x += sin(phase + VERTEX.z * 5.0) * 0.09 * loose;
	VERTEX.z += cos(phase * 0.8 + VERTEX.x * 5.0) * 0.09 * loose;
	VERTEX.y += sin(TIME * 3.4 + VERTEX.x * 9.0) * 0.05 * loose;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.6);
	ALBEDO = mix(body_color.rgb, vec3(0.42, 0.34, 0.24), burn * 0.8);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = mix(calm_rim.rgb, rage_rim.rgb, rage) * rim * (0.9 + rage) + vec3(1.0, 0.62, 0.25) * burn * (0.12 + rim);
	ALPHA = smoothstep(-0.05, 0.55, height) * fade;
}
