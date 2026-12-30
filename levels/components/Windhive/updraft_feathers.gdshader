shader_type particles;

// Пёрышки поднимаются по спирали вместе с потоком
uniform float height = 8.0;
uniform float radius = 1.2;

float rand(float n) {
	return fract(sin(n * 78.233) * 43758.5453);
}

void place(uint index, uint seed, float t, inout mat4 xform) {
	float a = rand(float(seed % 4096u) + 1.0);
	float b = rand(float(index) + 7.0);
	float turn = a * TAU + t * height * 0.75;
	float grow = smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.85, 1.0, t)) * mix(0.9, 1.5, b);
	float r = radius * mix(0.45, 1.0, b);
	vec3 x = vec3(cos(turn), 0.0, sin(turn));
	float lean = 0.7 + 0.5 * sin(turn * 1.7 + a * 9.0);
	vec3 y = normalize(vec3(-sin(turn) * sin(lean), cos(lean), cos(turn) * sin(lean)));
	xform[0].xyz = x * grow;
	xform[1].xyz = y * grow;
	xform[2].xyz = cross(x, y) * grow;
	xform[3].xyz = vec3(cos(turn) * r, t * height, sin(turn) * r);
}

void start() {
	place(INDEX, NUMBER, 0.0, TRANSFORM);
	CUSTOM.y = 0.0;
	CUSTOM.x = float(NUMBER % 4096u);
}

void process() {
	CUSTOM.y += DELTA / LIFETIME;
	place(INDEX, uint(CUSTOM.x), CUSTOM.y, TRANSFORM);
}
