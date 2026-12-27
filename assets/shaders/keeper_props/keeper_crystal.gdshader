shader_type spatial;

// Огранённый кристалл Вабо. COLOR.r - тон грани, UV.y - высота (0 низ, 1 верх).
uniform vec3 deep_color : source_color = vec3(0.02, 0.33, 0.47);
uniform vec3 mid_color : source_color = vec3(0.08, 0.72, 0.84);
uniform vec3 light_color : source_color = vec3(0.62, 1.0, 1.0);
uniform float idle_glow = 0.35;
uniform float energy = 1.5;

instance uniform float power : instance_index(0) = 0.0;
instance uniform float flash : instance_index(5) = 0.0;

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	float tone = COLOR.r * 0.45 + (dot(NORMAL, up) * 0.5 + 0.5) * 0.4 + UV.y * 0.25;
	vec3 col = mix(deep_color, mid_color, smoothstep(0.2, 0.55, tone));
	col = mix(col, light_color, smoothstep(0.62, 0.95, tone));

	// Блик, ползущий снизу вверх, и свет изнутри
	float sheen = smoothstep(0.86, 1.0, sin(UV.y * 5.0 - TIME * 1.6 + COLOR.r * 0.8)) * 0.5;
	float inner = pow(facing, 2.0) * (1.0 - abs(UV.y - 0.5) * 1.3);
	float glow = idle_glow + power * energy;

	ALBEDO = col * 0.55;
	EMISSION = col * glow + light_color * (inner * 0.3 + sheen * 0.35) * power + light_color * flash;
	EMISSION += light_color * pow(1.0 - facing, 4.0) * (0.15 + 0.4 * power);
	ROUGHNESS = 0.25;
	SPECULAR = 0.6;
}
