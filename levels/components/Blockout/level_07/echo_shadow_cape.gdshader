shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// Плащ Тени: красный и светится сам, нижний край горит рваными языками
uniform vec4 color : source_color = vec4(1.0, 0.07, 0.04, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.55, 0.1, 1.0);
uniform float body = 1.0;
uniform float glow = 1.0;

void fragment() {
	float across = fract(UV.x * 2.0) * 7.0;
	float tongue = abs(fract(across + sin(TIME * 3.0 + floor(across)) * 0.12) - 0.5) * 2.0;
	float flame = UV.y + tongue * 0.2 + sin(TIME * 7.0 + across * 2.0) * 0.03;
	if (flame > 0.2 + color.a * 0.95) {
		discard;
	}
	vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	float light = 0.62 + 0.38 * abs(face.y);
	ALBEDO = mix(color.rgb * light, hot.rgb, smoothstep(0.78, 0.92, flame)) * (0.6 + 0.4 * glow) * max(body, 0.3);
}
