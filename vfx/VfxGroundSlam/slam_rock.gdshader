shader_type spatial;
render_mode specular_disabled;

// Камни удара. Плиты вылезают из земли вслед за волной и потом уходят обратно,
// обломки (flying) летят по баллистике. INSTANCE_CUSTOM плиты: x - задержка, y - сдвиг ухода;
// обломка: x - угол, y - скорость вбок, z - скорость вверх, w - случайное число.

#include "slam_common.gdshaderinc"

uniform bool flying = false;
uniform vec3 stone : source_color = vec3(0.56, 0.5, 0.46);
uniform float fire = 1.0; // Жар на нижних гранях, 0 - холодный камень
uniform vec3 stone_dark : source_color = vec3(0.3, 0.22, 0.2);

const float GRAVITY = 17.0;

varying float above;
varying vec3 tint;
varying float late;

mat3 spin_matrix(vec3 axis, float a) {
	float s = sin(a);
	float c = cos(a);
	vec3 t = axis * (1.0 - c);
	return mat3(vec3(t.x * axis.x + c, t.x * axis.y + s * axis.z, t.x * axis.z - s * axis.y),
			vec3(t.y * axis.x - s * axis.z, t.y * axis.y + c, t.y * axis.z + s * axis.x),
			vec3(t.z * axis.x + s * axis.y, t.z * axis.y - s * axis.x, t.z * axis.z + c));
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	vec3 world;
	if (flying) {
		float angle = INSTANCE_CUSTOM.x;
		float land = 2.0 * INSTANCE_CUSTOM.z / GRAVITY;
		float hop_speed = INSTANCE_CUSTOM.z * 0.32;
		float hop = 2.0 * hop_speed / GRAVITY;
		float t1 = min(time, land);
		float t2 = clamp(time - land, 0.0, hop);
		float along = INSTANCE_CUSTOM.y * (t1 + t2 * 0.45);
		float up = INSTANCE_CUSTOM.z * t1 - GRAVITY * 0.5 * t1 * t1 + hop_speed * t2 - GRAVITY * 0.5 * t2 * t2;
		vec2 dir = vec2(cos(angle), sin(angle));
		vec3 shift = vec3(dir.x * along, up, dir.y * along);
		vec2 start = INSTANCE_CUSTOM.y * 0.4 * dir;
		shift.y += ground(start + shift.xz).x;
		mat3 roll = spin_matrix(normalize(vec3(dir.y, INSTANCE_CUSTOM.w - 0.5, -dir.x)),
				INSTANCE_CUSTOM.w * 6.0 + (t1 + t2 * 0.6) * (7.0 + 6.0 * INSTANCE_CUSTOM.w));
		float shrink = 1.0 - smoothstep(1.15, 1.6, time + INSTANCE_CUSTOM.w * 0.35);
		vec3 rolled = roll * VERTEX * size * shrink;
		world = origin + shift + rolled + vec3(0.0, size * 0.2, 0.0);
		NORMAL = roll * NORMAL;
		above = 0.35 + rolled.y / size;
		late = time * 1.3;
	} else {
		float k = clamp((time - INSTANCE_CUSTOM.x) / 0.16, 0.0, 1.0) - 1.0;
		float rise = 1.0 + 2.9 * k * k * k + 1.9 * k * k; // Выскакивает с перелётом
		float sink = smoothstep(1.35, 1.95, time + INSTANCE_CUSTOM.y);
		world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		world.y -= size * 0.95 * (1.0 - rise + sink);
		above = (world.y - origin.y) / size;
		late = time;
	}
	tint = mix(stone, stone * 0.8, fract(origin.x * 7.3 + origin.z * 3.1));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	if (time > 2.2) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Верхние грани светлые, снизу камень в сырой земле
	ALBEDO = mix(stone_dark, tint, smoothstep(0.05, 0.12, above));
	ALBEDO = mix(ALBEDO, tint * 1.35, step(0.72, n.y));
	float heat = 1.0 - smoothstep(0.1, 0.95, late);
	EMISSION = WARM * fire * heat * heat * (1.0 - smoothstep(0.0, 0.38, above)) * 0.9;
}

void light() {
	DIFFUSE_LIGHT += smoothstep(0.02, 0.1, dot(NORMAL, LIGHT)) * ATTENUATION * LIGHT_COLOR / PI;
}
