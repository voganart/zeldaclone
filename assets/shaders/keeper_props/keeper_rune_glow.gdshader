shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Рунный круг из чистого света (без камня под ним). UV как у keeper_rune.
uniform float energy = 1.6;

instance uniform float power : instance_index(0) = 1.0;
instance uniform float fill : instance_index(1) = 1.0;
instance uniform vec4 tint : source_color, instance_index(3) = vec4(1.0, 0.25, 0.08, 1.0);

void fragment() {
	float edge = abs(UV.y * 2.0 - 1.0);
	float lit = power * smoothstep(UV.x - 0.02, UV.x + 0.05, fill * 1.07);
	float a = (1.0 - smoothstep(0.55, 0.95, edge)) * clamp(lit, 0.0, 1.0);
	ALBEDO = mix(tint.rgb, vec3(1.0, 0.8, 0.4), (1.0 - smoothstep(0.1, 0.5, edge)) * 0.35) * energy * lit * a;
	ALPHA = a * 0.8;
}
