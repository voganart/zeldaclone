shader_type canvas_item;

// Лёгкий 2.5D-параллакс: ближние зоны маски (белые) сдвигаются сильнее дальних.
uniform sampler2D depth_mask : filter_linear, repeat_disable;
uniform vec2 offset = vec2(0.0);
uniform float glow_strength = 0.0;
uniform vec2 glow_center = vec2(0.7, 0.3);
uniform float glow_radius = 0.2;

void fragment() {
	float d = texture(depth_mask, UV).r;
	vec2 uv = (UV - 0.5) * 0.97 + 0.5;
	uv += offset * (d - 0.3);
	vec3 c = texture(TEXTURE, uv).rgb;
	float pulse = 0.5 + 0.5 * sin(TIME * 1.3);
	float g = smoothstep(glow_radius, 0.0, distance((uv - glow_center) * vec2(1.7778, 1.0), vec2(0.0)));
	COLOR.rgb = c + vec3(0.05, 0.42, 0.45) * g * g * pulse * glow_strength;
}
