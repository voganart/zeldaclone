shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// Призрачная нить: светлая и тёмная пряди. grow — какая часть уже намоталась

uniform vec4 light : source_color = vec4(0.80, 1.0, 0.94, 1.0);
uniform vec4 dark : source_color = vec4(0.25, 0.78, 0.72, 1.0);
uniform float strands = 40.0;
instance uniform float grow : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	if (UV.x > grow) {
		discard;
	}
	ALBEDO = mix(dark.rgb, light.rgb, smoothstep(0.35, 0.5, fract(UV.x * strands + UV.y))) * 1.15;
}
