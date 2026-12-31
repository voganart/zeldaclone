shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;

// Сфера Эха: слои цветного тумана медленно текут, края светятся, середина прозрачнее — видно огонёк
uniform vec4 mint : source_color = vec4(0.55, 0.95, 0.87, 1.0);
uniform vec4 violet : source_color = vec4(0.56, 0.36, 0.76, 1.0);
uniform float fade = 1.0;
varying vec3 at;

void vertex() {
	at = VERTEX;
	VERTEX += NORMAL * sin(TIME * 0.9 + VERTEX.y * 2.0 + VERTEX.x) * 0.09;
}

void fragment() {
	float wave = at.y * 1.7 + sin(at.x * 1.1 + TIME * 0.35) * 0.9 + sin(at.z * 1.4 - TIME * 0.27) * 0.8;
	float band = smoothstep(-0.25, 0.25, sin(wave * 1.8 + TIME * 0.2));
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.6);
	ALBEDO = mix(violet.rgb, mint.rgb, clamp(band * 0.75 + rim * 0.5, 0.0, 1.0));
	ALPHA = clamp(0.42 + rim * 0.55, 0.0, 0.95) * fade;
}
