shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Полосы ветра вдоль дороги: бегут туда, куда лететь (вдоль -Z)
uniform vec4 color : source_color = vec4(0.45, 0.92, 1.0, 1.0);

void vertex() {
	VERTEX.y += sin(UV.x * 6.3) * 0.35 - pow(abs(UV.y * 2.0 - 1.0), 2.0) * 1.6;
}

void fragment() {
	float lane = floor(UV.x * 9.0);
	float seed = fract(sin(lane * 41.7) * 917.3);
	float edge = abs(fract(UV.x * 9.0) * 2.0 - 1.0);
	float run = fract(UV.y * (0.8 + seed) + seed * 7.0 + TIME * (0.7 + seed * 0.6));
	float dash = smoothstep(0.35, 0.95, 1.0 - run) * step(0.12, run);
	ALBEDO = mix(color.rgb, vec3(1.0), dash * 0.4);
	ALPHA = step(edge, 0.15 + 0.35 * dash) * dash * smoothstep(0.0, 0.2, UV.y) * smoothstep(1.0, 0.8, UV.y) * 0.65;
}
