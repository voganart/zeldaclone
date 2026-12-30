shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

// Осколки щита: одна сетка на весь разлёт, полёт считается здесь.
// CUSTOM0: центр осколка и высота пола. CUSTOM1: скорость и число оборотов.

uniform float lifetime = 1.5;
uniform float gravity = 9.0;
uniform float drag = 2.2;
uniform vec4 gold : source_color = vec4(1.0, 0.7, 0.16, 1.0);
instance uniform float age = 0.0;

varying float cooled;

mat3 turn(vec3 axis, float angle) {
	float s = sin(angle), c = cos(angle);
	vec3 o = axis * (1.0 - c);
	return mat3(
		o.x * axis + vec3(c, axis.z * s, -axis.y * s),
		o.y * axis + vec3(-axis.z * s, c, axis.x * s),
		o.z * axis + vec3(axis.y * s, -axis.x * s, c));
}

void vertex() {
	vec3 center = CUSTOM0.xyz;
	float slide = (1.0 - exp(-drag * age)) / drag; // Воздух тормозит: рывок, потом плавный дрейф
	vec3 at = center + CUSTOM1.xyz * slide;
	at.y = max(at.y - 0.5 * gravity * age * age * 0.6, CUSTOM0.w + 0.03);
	vec3 axis = normalize(vec3(CUSTOM1.z, CUSTOM1.w * 0.3, -CUSTOM1.x) + 0.001);
	float left = clamp(age / (lifetime * (0.7 + 0.3 * CUSTOM1.w)), 0.0, 1.0);
	VERTEX = at + turn(axis, CUSTOM1.w * TAU * slide * 2.6) * (VERTEX - center) * (1.0 - left * left);
	cooled = smoothstep(0.0, 0.22, age);
}

void fragment() {
	float edge = min(UV.x, min(UV.y, 1.0 - UV.x - UV.y));
	float rim = 1.0 - smoothstep(0.03, 0.1, edge);
	vec3 color = mix(gold.rgb * 1.25, vec3(1.7, 1.45, 0.85), rim * 0.75);
	ALBEDO = mix(vec3(1.8, 1.65, 1.2), color, cooled);
	ALPHA = mix(0.62, 0.95, max(rim, 1.0 - cooled));
}
