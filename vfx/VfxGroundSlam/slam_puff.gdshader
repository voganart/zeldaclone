shader_type spatial;
render_mode specular_disabled, shadows_disabled;

// Пыльное кольцо: клубы катятся наружу у самой земли, раздуваются и расползаются дырами.
// INSTANCE_CUSTOM: x - угол, y - доля пути, z - задержка, w - случайное число.

#include "slam_common.gdshaderinc"

uniform sampler2D cracks : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 dust : source_color = vec3(0.6, 0.48, 0.36);
uniform vec3 dust_shade : source_color = vec3(0.36, 0.25, 0.21);

uniform float fire = 1.0; // Подсветка жаром, 0 - просто пыль

varying float age;
varying float seed;
varying vec3 body;
varying float inward;

void vertex() {
	float t = time - INSTANCE_CUSTOM.z;
	seed = INSTANCE_CUSTOM.w;
	age = clamp(t / (0.85 + 0.3 * seed), 0.0, 1.0);
	float path = 1.0 - pow(1.0 - age, 3.0);
	vec2 dir = vec2(cos(INSTANCE_CUSTOM.x), sin(INSTANCE_CUSTOM.x));
	vec2 xz = dir * radius * mix(0.35, INSTANCE_CUSTOM.y, path);
	vec2 g = ground(xz);
	float grow = t <= 0.0 || age >= 1.0 || g.y < 0.6 ? 0.0 : mix(0.35, 1.0, 1.0 - pow(1.0 - min(age * 2.2, 1.0), 2.0));
	float size = length(MODEL_MATRIX[1].xyz) * grow;

	// Перекатывание вперёд по ходу движения
	float a = seed * TAU;
	vec3 v = vec3(VERTEX.x * cos(a) - VERTEX.z * sin(a), VERTEX.y, VERTEX.x * sin(a) + VERTEX.z * cos(a));
	vec3 n = vec3(NORMAL.x * cos(a) - NORMAL.z * sin(a), NORMAL.y, NORMAL.x * sin(a) + NORMAL.z * cos(a));
	float roll = -path * 1.6;
	vec3 fwd = vec3(dir.x, 0.0, dir.y);
	vec3 side = vec3(-dir.y, 0.0, dir.x);
	mat3 basis = mat3(fwd * cos(roll) + vec3(0.0, sin(roll), 0.0), -fwd * sin(roll) + vec3(0.0, cos(roll), 0.0), side);
	body = VERTEX;
	v = basis * v;
	v.y *= 0.75;
	NORMAL = basis * n;
	inward = -dot(NORMAL, fwd);
	vec3 world = (MODEL_MATRIX[3]).xyz + vec3(xz.x, g.x + size * (0.3 + 0.35 * path), xz.y) + v * size;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

void fragment() {
	float n1 = texture(cracks, body.xy * 0.13 + seed).b;
	float n2 = texture(cracks, body.zy * 0.13 + seed * 1.7).b;
	float hole = smoothstep(0.4, 1.0, age);
	if (mix(n1, n2, 0.5) < hole * 0.95) {
		discard;
	}
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Тень снизу и в складках между шарами - клуб читается объёмом без полутонов
	float lit = step(0.0, n.y) * mix(0.3, 1.0, step(0.62, length(body * vec3(1.0, 1.15, 1.0))));
	ALBEDO = mix(dust_shade, dust, lit);
	// Первые мгновения клубы подсвечены жаром из центра
	EMISSION = WARM * fire * step(0.25, inward) * (1.0 - smoothstep(0.08, 0.4, time)) * 0.3;
}

void light() {
	DIFFUSE_LIGHT += smoothstep(-0.1, 0.0, dot(NORMAL, LIGHT)) * ATTENUATION * LIGHT_COLOR / PI;
}
