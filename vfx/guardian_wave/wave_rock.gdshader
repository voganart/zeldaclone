shader_type spatial;
render_mode specular_disabled;

// Камни волны. Экземпляр по очереди служит на разных радиусах: волна прошла его место -
// плита вздыбилась и ушла в землю, а сам он ждёт фронт дальше. Процессор их не двигает.
// INSTANCE_CUSTOM: x - угол, y - сдвиг по радиусу 0..1, z - размер, w - случайное число.

#include "wave_common.gdshaderinc"

uniform bool flying = false; // Обломки и искры вместо плит
uniform float hop = 1.5; // Через сколько метров экземпляр встаёт снова
uniform vec3 stone : source_color = vec3(0.47, 0.45, 0.45);
uniform vec3 stone_dark : source_color = vec3(0.2, 0.17, 0.17);

const float GRAVITY = 15.0;

varying float above;
varying float heat;
varying float spark;

mat3 turn(vec3 axis, float a) {
	float s = sin(a);
	float c = cos(a);
	vec3 t = axis * (1.0 - c);
	return mat3(vec3(t.x * axis.x + c, t.x * axis.y + s * axis.z, t.x * axis.z - s * axis.y),
			vec3(t.y * axis.x - s * axis.z, t.y * axis.y + c, t.y * axis.z + s * axis.x),
			vec3(t.z * axis.x + s * axis.y, t.z * axis.y - s * axis.x, t.z * axis.z + c));
}

void vertex() {
	float seed = INSTANCE_CUSTOM.w;
	// Камень встаёт внутри полосы удара, а не перед ней
	float travelled = (front + HALF - 0.2) / hop - INSTANCE_CUSTOM.y;
	float index = floor(travelled);
	float passed = fract(travelled) * hop; // Метров с момента, как фронт прошёл это место
	float place = (index + INSTANCE_CUSTOM.y) * hop;
	float h1 = hash(vec2(seed, index));
	float h2 = hash(vec2(index, seed * 3.1));
	float angle = INSTANCE_CUSTOM.x + (h1 - 0.5) * 0.3;
	vec2 g = ground(angle, place);
	// Рядом с центром места мало: лишние камни ждут, пока кольцо вырастет
	float shown = step(h2 * limit, place + 2.5) * step(2.0, place) * step(place, limit) * step(0.6, g.y);
	float size = INSTANCE_CUSTOM.z * mix(0.75, 1.2, h1) * shown;
	vec3 radial = vec3(cos(angle), 0.0, sin(angle));
	vec3 side = vec3(radial.z, 0.0, -radial.x);
	vec3 pos = radial * place + vec3(0.0, g.x, 0.0);
	mat3 basis;
	spark = 0.0;
	if (flying) {
		float t = passed / speed;
		float up = mix(2.2, 4.4, h2);
		spark = step(0.45, seed);
		pos += radial * (t * mix(1.0, 3.4, h1)) + side * (t * (seed - 0.5) * 3.0);
		pos.y += max(up * t * 1.6 - GRAVITY * 0.5 * t * t, -0.2);
		basis = turn(normalize(side + vec3(0.0, h1 - 0.5, 0.0)), seed * 6.0 + t * 14.0);
		size *= mix(1.0, 0.45, spark) * (1.0 - smoothstep(hop * 0.7, hop, passed));
		above = 1.0;
		heat = mix(1.0 - smoothstep(0.0, 0.25, t), 1.0, spark);
	} else {
		float k = clamp(passed / 0.32, 0.0, 1.0) - 1.0;
		float rise = 1.0 + 2.9 * k * k * k + 1.9 * k * k; // Выскакивает с перелётом
		float sink = smoothstep(0.62, hop * 0.97, passed);
		// Плита стоит поперёк луча и завалена наружу
		basis = mat3(side, vec3(0.0, 1.0, 0.0), radial) * turn(vec3(1.0, 0.0, 0.0), mix(0.2, 0.75, h2) + 0.25 * sink)
				* turn(vec3(0.0, 0.0, 1.0), (h1 - 0.5) * 0.7);
		pos.y += size * (0.12 - 1.0 * (1.0 - rise + sink));
		heat = 1.0 - smoothstep(0.1, hop, passed);
	}
	vec3 v = basis * VERTEX * size;
	if (!flying) {
		above = (pos.y + v.y - g.x) / max(INSTANCE_CUSTOM.z, 0.01);
	}
	VERTEX = pos + v;
	NORMAL = basis * NORMAL;
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	ALBEDO = mix(stone_dark, stone, smoothstep(0.05, 0.14, above));
	ALBEDO = mix(ALBEDO, stone * 1.4, step(0.7, n.y));
	EMISSION = lava(heat) * heat * (1.0 - smoothstep(0.05, 0.42, above)) * 1.1;
	if (spark > 0.5) {
		ALBEDO = vec3(0.0);
		EMISSION = HOT * 1.3;
	}
}

void light() {
	DIFFUSE_LIGHT += smoothstep(0.02, 0.1, dot(NORMAL, LIGHT)) * ATTENUATION * LIGHT_COLOR / PI;
}
