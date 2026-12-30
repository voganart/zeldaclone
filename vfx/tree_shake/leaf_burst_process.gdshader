shader_type particles;

// Лист срывает ударной волной: летит от push, тормозит о воздух и планирует к земле.
uniform vec3 crown_center = vec3(-0.2, 3.1, 0.0);
uniform vec3 crown_radius = vec3(1.9, 1.3, 1.9);
uniform vec3 push = vec3(1.0, 0.0, 0.0); // Мировое направление от удара, длина — сила 0..1
uniform float leaf_scale_min = 1.5;
uniform float leaf_scale_max = 2.4;

float hash(uint n) {
	n = (n << 13U) ^ n;
	n = n * (n * n * 15731U + 789221U) + 1376312589U;
	return float(n & 0x7fffffffU) / float(0x7fffffff);
}

void start() {
	uint id = NUMBER * 11U + RANDOM_SEED;
	float angle = hash(id) * TAU;
	float up = hash(id + 1U) * 2.0 - 1.0;
	float ring = sqrt(1.0 - up * up);
	vec3 dir = vec3(cos(angle) * ring, up, sin(angle) * ring);
	TRANSFORM[3] = EMISSION_TRANSFORM * vec4(crown_center + crown_radius * dir * mix(0.95, 1.12, hash(id + 2U)), 1.0);

	CUSTOM = vec4(hash(id + 3U), 0.0, hash(id + 4U), 0.0);
	USERDATA1 = vec4(hash(id + 5U) * TAU, mix(5.0, 11.0, hash(id + 6U)),
			mix(0.7, 1.3, hash(id + 7U)),
			length(EMISSION_TRANSFORM[1].xyz) * mix(leaf_scale_min, leaf_scale_max, hash(id + 8U)));
	VELOCITY = push * mix(5.0, 13.0, hash(id + 9U)) + dir * mix(3.0, 7.0, hash(id + 10U)) * length(push)
			+ vec3(0.0, mix(0.4, 2.2, hash(id + 11U)), 0.0);
}

void process() {
	CUSTOM.y += DELTA / LIFETIME;
	float phase = USERDATA1.x + CUSTOM.y * LIFETIME * USERDATA1.y;
	VELOCITY.xz *= exp(-2.2 * DELTA);
	VELOCITY.y = mix(VELOCITY.y, -USERDATA1.z * 1.6, 1.0 - exp(-2.0 * DELTA));
	VELOCITY.xz += vec2(cos(phase * 0.5), sin(phase * 0.5)) * 1.6 * DELTA;

	vec3 side = vec3(cos(USERDATA1.x), 0.0, sin(USERDATA1.x));
	float dip = sin(phase * 0.6) * 0.9;
	vec3 along = vec3(-side.z * cos(dip), sin(dip), side.x * cos(dip));
	vec3 up = cross(along, side);
	float above_ground = TRANSFORM[3].y - EMISSION_TRANSFORM[3].y;
	float size = max(USERDATA1.w * smoothstep(0.0, 0.04, CUSTOM.y) * smoothstep(-0.4, 0.2, above_ground)
			* (1.0 - smoothstep(0.8, 1.0, CUSTOM.y)), 0.0001);
	TRANSFORM[0].xyz = (side * cos(phase) + up * sin(phase)) * size;
	TRANSFORM[1].xyz = (up * cos(phase) - side * sin(phase)) * size;
	TRANSFORM[2].xyz = along * size;
}
