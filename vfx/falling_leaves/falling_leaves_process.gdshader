shader_type particles;

// Лист рождается в нижней половине кроны и качается маятником до основания дерева.
// Крона задана в координатах дерева, поэтому масштаб инстанса учитывается сам.
uniform vec3 crown_center = vec3(-0.2, 3.1, 0.0);
uniform vec3 crown_radius = vec3(2.1, 1.2, 2.1);
uniform float leaf_scale_min = 0.8;
uniform float leaf_scale_max = 1.25;
uniform float sway_speed = 1.7;
uniform float sway_amount = 0.55;
uniform float tilt = 1.15;
uniform float pitch = 0.9;
uniform vec3 wind = vec3(0.16, 0.0, 0.08);

float hash(uint n) {
	n = (n << 13U) ^ n;
	n = n * (n * n * 15731U + 789221U) + 1376312589U;
	return float(n & 0x7fffffffU) / float(0x7fffffff);
}

void start() {
	uint id = NUMBER * 7U + RANDOM_SEED;
	float angle = hash(id) * TAU;
	float down = hash(id + 1U);
	// Ближе к краю кроны: там листья видно на свету, а не в тени под деревом
	float ring = mix(0.55, 1.0, sqrt(hash(id + 2U))) * sqrt(1.0 - down * down * 0.6);
	vec3 local = crown_center + crown_radius * vec3(cos(angle) * ring, -down, sin(angle) * ring);

	TRANSFORM[3] = EMISSION_TRANSFORM * vec4(local, 1.0);
	float height = TRANSFORM[3].y - EMISSION_TRANSFORM[3].y;

	CUSTOM = vec4(hash(id + 3U), 0.0, hash(id + 4U), 0.0);
	// x: фаза, y: куда качается, z: скорость падения, w: размер
	USERDATA1 = vec4(hash(id + 5U) * TAU, hash(id + 6U) * TAU,
			height / (LIFETIME * mix(0.8, 0.98, hash(id + 8U))),
			length(EMISSION_TRANSFORM[1].xyz) * mix(leaf_scale_min, leaf_scale_max, hash(id + 9U)));
	VELOCITY = vec3(0.0);
}

void process() {
	CUSTOM.y += DELTA / LIFETIME;
	float phase = USERDATA1.x + CUSTOM.y * LIFETIME * sway_speed;
	float yaw = USERDATA1.y + CUSTOM.y * 2.5 * (CUSTOM.z - 0.5);
	vec3 side = vec3(cos(yaw), 0.0, sin(yaw));

	// Внизу дуги лист летит быстрее, на краях почти зависает
	VELOCITY = side * cos(phase) * sway_amount + wind
			+ vec3(0.0, -USERDATA1.z * (1.0 + 0.6 * cos(phase * 2.0)), 0.0);

	// Часть листьев вдобавок кувыркается вокруг своей длинной оси
	float roll = sin(phase) * tilt + step(0.6, CUSTOM.z) * CUSTOM.y * LIFETIME * 2.2;
	float dip = pitch * (0.6 + 0.4 * sin(phase * 0.7)) * sign(CUSTOM.x - 0.5);
	vec3 along = vec3(-side.z * cos(dip), sin(dip), side.x * cos(dip));
	vec3 up = cross(along, side);
	vec3 x_axis = side * cos(roll) + up * sin(roll);
	vec3 y_axis = up * cos(roll) - side * sin(roll);

	float above_ground = TRANSFORM[3].y - EMISSION_TRANSFORM[3].y;
	float size = USERDATA1.w * smoothstep(0.0, 0.08, CUSTOM.y)
			* smoothstep(0.05, 0.5, above_ground) * (1.0 - smoothstep(0.94, 1.0, CUSTOM.y));
	size = max(size, 0.0001);
	TRANSFORM[0].xyz = x_axis * size;
	TRANSFORM[1].xyz = y_axis * size;
	TRANSFORM[2].xyz = along * size;
}
