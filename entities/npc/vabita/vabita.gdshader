shader_type spatial;
render_mode unshaded, depth_draw_always, shadows_disabled, fog_disabled;

// Вабита — светлое голубое воспоминание. Два прохода одним шейдером: первый (depth_only) пишет только
// глубину, второй рисует цвет. Поэтому сквозь тело виден мир, но не её собственные внутренности.
uniform bool depth_only = false;
uniform vec4 tint : source_color = vec4(1.0);
uniform float energy = 1.0; // Свет тела; выше 1.4 голубой выгорает в белый
uniform float body_alpha : hint_range(0.0, 1.0) = 0.80;
uniform vec4 rim_color : source_color = vec4(0.5, 0.82, 1.0, 1.0);
uniform float rim_energy = 1.3;
uniform float rim_power = 3.4;
uniform float stone_energy = 1.5;
uniform float flow_speed = 0.35;
instance uniform float visibility : hint_range(0.0, 1.0) = 1.0;
instance uniform float eyes_open = 0.0; // 1 — дуг закрытых глаз нет, вместо них глаза из vabita.tscn

// Порядок — как номера частей в gen_vabita.py: кожа, румянец, волосы, шаль, кайма, платье, фартук, линии лица, камень, украшения
const vec3 PART[10] = vec3[](
	vec3(0.15, 0.47, 0.95), vec3(0.14, 0.30, 0.90), vec3(0.32, 0.65, 1.05), vec3(0.02, 0.11, 0.66), vec3(0.24, 0.60, 1.02),
	vec3(0.03, 0.21, 0.74), vec3(0.10, 0.38, 0.90), vec3(0.002, 0.014, 0.08), vec3(0.01, 0.70, 0.13), vec3(0.45, 0.78, 1.08));

varying vec3 place;

float hash(vec3 p) {
	p = fract(p * 0.3183 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
			mix(mix(hash(i), hash(i + vec3(1.0, 0.0, 0.0)), f.x), mix(hash(i + vec3(0.0, 1.0, 0.0)), hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			mix(mix(hash(i + vec3(0.0, 0.0, 1.0)), hash(i + vec3(1.0, 0.0, 1.0)), f.x), mix(hash(i + vec3(0.0, 1.0, 1.0)), hash(i + vec3(1.0)), f.x), f.y), f.z);
}

void vertex() {
	place = VERTEX;
}

void fragment() {
	int part = int(UV.x * 16.0);
	bool is_line = part == 7;
	bool is_stone = part == 8;

	// Свет течёт вверх широкими мягкими волнами
	float flow = noise(vec3(place.x * 3.0, place.y * 2.2 - TIME * flow_speed * 2.2, place.z * 3.0));

	// Растворение: снизу вверх, рваным краем с ярким кантом
	float melt = 0.65 * noise(place * 9.0) + 0.35 * (1.0 - UV2.y);
	float front = visibility * 1.12 - 0.06;
	float edge = visibility < 0.999 ? smoothstep(front - 0.13, front, melt) : 0.0;

	// Подол тает в ничто, граница медленно дышит
	float hem = smoothstep(0.10, 0.95, UV.y + (flow - 0.5) * 0.55);
	if (melt > front || hem < 0.03) {
		discard;
	}
	if (is_line && eyes_open > 0.5 && UV2.y > 0.65) {
		discard;
	}

	if (depth_only) {
		ALBEDO = vec3(0.0);
		ALPHA = 0.0;
	} else {
		float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float rim = pow(1.0 - facing, rim_power);
		// Свет свой, от камеры слева сверху: одинаково читается на солнце и в тени
		float light = smoothstep(-0.02, 0.10, dot(NORMAL, normalize(vec3(-0.45, 0.72, 0.50))) - 0.12);

		vec3 base = PART[part] * tint.rgb;
		vec3 color = base * mix(vec3(0.20, 0.36, 0.62), vec3(1.0), light) * mix(0.62, 1.0, UV2.x) * energy;
		color *= 0.90 + 0.20 * flow;
		float alpha = body_alpha - 0.10 * (1.0 - light) + 0.10 * (flow - 0.5);

		if (is_line) {
			color = base;
			alpha = 0.96;
			rim = 0.0;
		} else if (part == 1) {
			// Блик на носу и щеках
			color += vec3(0.35, 0.45, 0.5) * smoothstep(0.955, 0.975, dot(NORMAL, normalize(vec3(-0.30, 0.52, 0.80))));
		} else if (is_stone) {
			float pulse = 0.85 + 0.15 * sin(TIME * 2.2);
			color = mix(base, vec3(0.45, 1.0, 0.55), pow(facing, 8.0) * 0.35) * stone_energy * pulse;
			alpha = 1.0;
			rim *= 0.2;
		}

		color += mix(base, rim_color.rgb, 0.65) * rim * rim_energy;
		alpha = clamp(alpha + rim * 0.5, 0.0, 1.0) * hem;
		color = mix(color, vec3(0.22, 0.68, 1.0) * 1.5, edge);
		ALBEDO = color;
		ALPHA = max(alpha, edge * 0.95) * smoothstep(0.0, 0.08, visibility);
	}
}
