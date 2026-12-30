shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Бледные спирали потока. Меш — труба единичного радиуса и высоты, y от 0 до 1
uniform vec3 tint : source_color = vec3(1.0, 0.98, 0.93);
uniform float opacity : hint_range(0.0, 1.0) = 0.62;
uniform float pitch = 5.5; // Высота одного витка, м
uniform float speed = 3.2; // Подъём витков, м/с
instance uniform float height = 8.0;
instance uniform float power = 1.0;

varying vec3 local;

void vertex() {
	local = VERTEX;
	float m = VERTEX.y * height;
	VERTEX.xz *= 0.62 + 0.38 * smoothstep(0.0, 2.5, m) + 0.08 * sin(m * 1.3 - TIME * 3.0);
}

void fragment() {
	float angle = atan(local.z, local.x);
	float m = local.y * height;
	float turn = m / pitch * TAU - TIME * speed / pitch * TAU;
	float ribbon = smoothstep(0.80, 0.93, cos(angle * 2.0 + turn));
	float thin = smoothstep(0.965, 0.99, cos(angle * 3.0 + turn * 1.5 + 1.7)) * 0.7;
	// Ленты рвутся на пряди
	float gaps = smoothstep(-0.35, 0.35, sin(angle * 1.0 - m * 0.55 + TIME * 1.1));
	float ends = smoothstep(0.0, 0.05, local.y) * (1.0 - smoothstep(0.72, 1.0, local.y));
	ALBEDO = tint;
	ALPHA = max(ribbon * gaps, thin) * ends * opacity * power;
}
