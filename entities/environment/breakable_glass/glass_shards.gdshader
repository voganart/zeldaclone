shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;

// Все осколки одного удара — одна сетка. Полёт, отскок и падение плашмя считаются здесь.
// CUSTOM0: центр осколка и высота пола. CUSTOM1: скорость и число оборотов.
uniform vec4 tint : source_color = vec4(0.62, 0.95, 0.92, 0.5);
uniform float gravity = 16.0;
uniform float lifetime = 4.0;
instance uniform float age = 0.0;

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
	vec3 velocity = CUSTOM1.xyz;
	float height = max(center.y - CUSTOM0.w, 0.0);
	float landing = (velocity.y + sqrt(velocity.y * velocity.y + 2.0 * gravity * height)) / gravity;
	float bounce = (gravity * landing - velocity.y) * 0.22;
	float bounce_time = 2.0 * bounce / gravity;

	vec3 at = center;
	if (age < landing) {
		at += velocity * age;
		at.y -= 0.5 * gravity * age * age;
	} else {
		float after = min(age - landing, bounce_time);
		at.xz += velocity.xz * (landing + after * 0.5);
		at.y = CUSTOM0.w + bounce * after - 0.5 * gravity * after * after;
	}
	// Последний поворот укладывает осколок плашмя
	vec3 axis = cross(NORMAL, vec3(0.0, 1.0, 0.0));
	axis = length(axis) > 0.01 ? normalize(axis) : vec3(1.0, 0.0, 0.0);
	float whole = acos(clamp(NORMAL.y, -1.0, 1.0)) + TAU * CUSTOM1.w;
	mat3 spin = turn(axis, whole * clamp(age / (landing + bounce_time), 0.0, 1.0));
	float size = 1.0 - smoothstep(lifetime - 0.7, lifetime, age);
	VERTEX = at + spin * (VERTEX - center) * size;
	NORMAL = spin * NORMAL;
}

void fragment() {
	float edge = min(UV.x, min(UV.y, 1.0 - UV.x - UV.y));
	float rim = 1.0 - smoothstep(0.03, 0.09, edge);
	ALBEDO = mix(tint.rgb, vec3(1.0), rim * 0.8);
	EMISSION = vec3(0.75, 1.0, 0.98) * rim * 0.22;
	ALPHA = mix(tint.a, 0.95, rim);
	ROUGHNESS = 0.08;
	SPECULAR = 0.8;
}
