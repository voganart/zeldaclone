// Общее для частей волны Стража. Опасная полоса: |расстояние - front| <= HALF, рисуем ровно её.
// Рельеф лежит в полярной карте: x - угол, y - радиус; G - есть ли там пол.

instance uniform float front = -10.0; // Радиус опасной полосы, м
instance uniform float level = 0.0; // Высота огня: 1 - волна идёт, 0 - погасла
uniform float speed = 5.0; // м/с, задаёт guardian_wave.gd
uniform float limit = 13.0; // Дальше волна не бьёт и не рисуется
uniform sampler2D heights : filter_linear, repeat_enable;

const float HALF = 0.35;
const float R_MIN = 1.5; // Как в guardian_wave.gd
const float R_STEP = 0.5;
const float ROWS = 26.0;

const vec3 WHITE_HOT = vec3(1.5, 1.12, 0.62);
const vec3 HOT = vec3(1.25, 0.6, 0.12);
const vec3 WARM = vec3(1.1, 0.25, 0.03);
const vec3 EMBER = vec3(0.55, 0.05, 0.015);

vec2 ground(float angle, float r) {
	float row = clamp((r - R_MIN) / R_STEP, 0.0, ROWS - 1.0);
	return textureLod(heights, vec2(angle / TAU, (row + 0.5) / ROWS), 0.0).rg;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// Жар ступенями: красный уголь, оранжевый, жёлтый
vec3 lava(float heat) {
	vec3 c = mix(EMBER, WARM, smoothstep(0.24, 0.32, heat));
	return mix(c, HOT, smoothstep(0.66, 0.74, heat));
}
