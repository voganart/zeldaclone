shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_disabled, shadows_disabled;

// Трещины, вспышка и волна на земле. Сетка повторяет рельеф по карте высот,
// поэтому эффект ложится только на землю и не красит героя и врагов.

#include "slam_common.gdshaderinc"

uniform sampler2D cracks : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float spin = 0.0;
uniform float depth = 0.42; // Глубина щели, м
uniform vec3 soil : source_color = vec3(0.2, 0.13, 0.1);
// Ступень удара; значения по умолчанию - полный эффект
uniform float fire = 1.0; // Сила жара в щелях
uniform float reach = 9.0; // Докуда дорастают трещины (путь от центра в радиусах)
uniform float thin = 0.0; // Насколько щели уже нарисованных
uniform float ring_tail = 1.0; // Длина хвоста волны, 0 - волны нет
uniform float burst_size = 1.0; // Вспышка под кулаком, 0 - нет
uniform vec3 edge : source_color = vec3(0.86, 0.74, 0.56);

const float SDF_RANGE = 0.1;
const float GROW_MAX = 1.4;
const int STEPS = 14;

varying vec2 local_pos;
varying vec3 view_ray;
varying float on_ground;

void vertex() {
	local_pos = VERTEX.xz * radius * EXTENT;
	vec2 g = ground(local_pos);
	on_ground = g.y;
	float e = radius * EXTENT / 12.0;
	vec3 n = vec3(ground(local_pos - vec2(e, 0.0)).x - ground(local_pos + vec2(e, 0.0)).x, 2.0 * e,
			ground(local_pos - vec2(0.0, e)).x - ground(local_pos + vec2(0.0, e)).x);
	NORMAL = normalize(n);
	vec3 world = (MODEL_MATRIX * vec4(local_pos.x, g.x, local_pos.y, 1.0)).xyz;
	view_ray = world - CAMERA_POSITION_WORLD;
	// Сдвиг вдоль луча к камере: картинка та же, но не тонет в мелких неровностях
	world -= normalize(view_ray) * 0.09;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

vec2 to_map(vec2 p) {
	float s = sin(spin);
	float c = cos(spin);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c) / EXTENT * 0.5 + 0.5;
}

// Расстояние до края щели с учётом роста от центра и закрытия к концу
float gap(vec2 p, out vec3 map) {
	map = textureLod(cracks, to_map(p), 0.0).rgb;
	float path = map.g * GROW_MAX;
	float grown = min(1.75 * wave_front(time * 0.85), reach);
	float closing = smoothstep(1.35, 2.1, time);
	float shrink = 0.1 * smoothstep(grown - 0.22, grown + 0.02, path);
	shrink += 0.075 * smoothstep(1.35 - closing * 1.6, 1.75 - closing * 1.6, path);
	return (map.r - 0.5) * 2.0 * SDF_RANGE + thin + shrink;
}

void fragment() {
	vec2 p = local_pos / radius;
	float r = length(p);
	vec3 map;
	float d = gap(p, map);
	float aa = max(fwidth(d), 0.0008);
	float noise = map.b;

	float heat = 1.0 - smoothstep(0.2, 1.65, time + r * 0.3 + noise * 0.3);
	float fade = 1.0 - smoothstep(1.95, 2.3, time + noise * 0.25);

	vec3 color = soil;
	vec3 glow = vec3(0.0);
	float alpha = 0.0;

	// Взрыхлённая земля вдоль щели: рваный край без полутонов
	float path = map.g * GROW_MAX;
	float crumble = (0.008 + 0.026 * noise) * mix(1.0, 0.45, smoothstep(0.3, 0.9, path));
	alpha = (1.0 - smoothstep(crumble - aa, crumble + aa, d)) * 0.82;
	color = mix(soil * 1.6, soil, step(d, crumble * 0.55));

	// Скол кромки: дальний от камеры край ловит свет, ближний в тени
	vec3 side;
	float far_d = gap(p + normalize(view_ray.xz) * 0.008, side);
	float lip_width = 0.0055 * smoothstep(0.25, 0.6, noise) * (1.0 - smoothstep(0.35, 0.7, path));
	float lip = (1.0 - smoothstep(lip_width - aa, lip_width + aa, d)) * step(d, far_d);
	color = mix(color, edge, lip);
	alpha = max(alpha, lip);
	glow += WARM * fire * heat * 0.35 * (1.0 - smoothstep(0.0, 0.03, d));

	if (d < aa) {
		// Идём вглубь щели по лучу зрения, пока не упрёмся в стенку или в дно
		vec2 ray = view_ray.xz / max(-view_ray.y, 0.35 * length(view_ray)) * depth / radius;
		float hit = 1.0;
		float last = d;
		for (int i = 1; i <= STEPS; i++) {
			float k = float(i) / float(STEPS);
			vec3 m;
			float next = gap(p + ray * k, m);
			if (next > 0.0) {
				hit = k - next / max(next - last, 0.0001) / float(STEPS);
				break;
			}
			last = next;
		}
		hit = clamp(hit, 0.0, 1.0);
		// Жар поднимается к самой кромке в момент удара и уходит вниз, остывая
		float level = mix(1.0, 0.0, smoothstep(0.1, 0.95, heat));
		float melt = smoothstep(level - 0.12, level, hit + 0.08 * noise);
		vec3 wall = mix(soil * 0.8, vec3(0.012, 0.006, 0.008), smoothstep(0.02, 0.3, hit));
		float inside = 1.0 - smoothstep(-aa, aa, d);
		float core = clamp(heat * 0.85 - 0.1 + smoothstep(0.0, 0.035, -d) * 0.45 * heat, 0.0, 1.0);
		color = mix(color, wall * (1.0 - melt), inside);
		vec3 inner = lava(core) * melt * (0.7 + 0.7 * heat) * smoothstep(0.0, 0.1, heat);
		inner += mix(EMBER, WARM, heat) * smoothstep(0.0, 0.3, heat) * smoothstep(level - 0.7, level, hit) * 0.6;
		glow = mix(glow, inner * fire, inside);
		alpha = max(alpha, inside);
	}
	alpha *= fade;
	glow *= fade;

	// Волна: белёсая кромка, за ней рваный огненный хвост; гаснет ровно на границе урона
	float front = wave_front(time);
	float spent = smoothstep(0.24, 0.42, time);
	float ang = atan(p.y, p.x);
	float teeth = textureLod(cracks, vec2(abs(ang / PI), 0.37 + front * 0.1), 0.0).b;
	float tail = mix(0.36, 0.05, spent) * (0.35 + 1.1 * teeth) * max(ring_tail, 0.001);
	float q = (front - r) / tail;
	float ra = max(fwidth(r), 0.001);
	float ring = smoothstep(-ra, ra, front - r) * step(q, 1.0) * (1.0 - spent) * step(0.001, ring_tail);
	if (ring > 0.0) {
		vec3 c = q < 0.1 ? vec3(1.0, 0.85, 0.5) * 1.3 : lava(0.95 - q * 0.9) * 1.25;
		float a = ring * (q < 0.55 ? 0.95 : 0.7);
		glow = mix(glow, c, a);
		color *= 1.0 - a;
		alpha = max(alpha, a);
	}

	// Вспышка под кулаком: рваная звезда с лучами разной длины, выгорает из центра
	float burst = clamp(time / 0.13, 0.0, 1.0);
	float turn = (ang + spin) / TAU * 13.0;
	float tip = abs(fract(turn) * 2.0 - 1.0);
	float longest = 0.45 + 0.5 * fract(sin(mod(floor(turn + 0.5), 13.0) * 12.9898) * 43758.5);
	float star = r / (mix(0.26, longest, tip * tip * tip) * mix(0.75, 1.2, burst) * max(burst_size, 0.001));
	if (burst < 1.0 && star < 1.0 && star > burst * burst * 1.05) {
		glow = star < 0.55 ? vec3(1.0, 0.85, 0.5) * 1.5 : (star < 0.82 ? HOT : WARM) * 1.3;
		color = vec3(0.0);
		alpha = 1.0;
	}

	ALBEDO = color;
	EMISSION = glow;
	ALPHA = alpha * smoothstep(0.55, 0.75, on_ground + 0.2 * noise);
}
