// Общее для всех частей удара о землю: время, радиус и рельеф под эффектом.

uniform float time = 10.0; // Секунды от касания земли
uniform float radius = 3.0; // Радиус урона, м
uniform sampler2D heights : filter_linear, repeat_disable; // R - высота земли, G - есть ли земля

const float EXTENT = 1.2; // Охват карты трещин и рельефа в радиусах
const float GRID = 13.0; // Узлов в карте высот по стороне

// Цвета жара; по умолчанию лава, ступень удара может подменить
uniform vec3 HOT = vec3(1.0, 0.54, 0.1);
uniform vec3 WARM = vec3(1.0, 0.24, 0.025);
uniform vec3 EMBER = vec3(0.6, 0.045, 0.012);

vec2 ground(vec2 local_xz) {
	// Узлы сетки высот попадают в центры текселей
	vec2 cell = (local_xz / (radius * EXTENT) * 0.5 + 0.5) * (GRID - 1.0);
	return textureLod(heights, (cell + 0.5) / GRID, 0.0).rg;
}

// Фронт ударной волны в долях радиуса: резкий старт, к границе урона приходит за 0.32 с
float wave_front(float t) {
	float k = clamp(t / 0.32, 0.0, 1.0);
	return 1.0 - (1.0 - k) * (1.0 - k);
}

// Цвет раскалённой породы: ступени от жёлтого к тлеющему красному
vec3 lava(float heat) {
	vec3 c = mix(EMBER, WARM, smoothstep(0.24, 0.32, heat));
	return mix(c, HOT, smoothstep(0.76, 0.84, heat));
}
