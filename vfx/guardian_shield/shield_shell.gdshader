shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled;

// Золотая оболочка Стража: край силуэта горит, по телу течёт свет, от ударов бежит рябь.
// CUSTOM0 — место вершины на теле в покое: узор не плывёт, когда Страж двигается.

uniform float level = 0.0; // 0 — щита нет, 1 — стоит
uniform float rise = 1.0; // Щит поднимается от ног: доля высоты
uniform float crack = 0.0; // 1 — щит истончился, третий удар его сломает
uniform float heat = 0.0; // Щит злится на удары не вовремя
uniform float body_height = 3.6;
uniform float thickness = 0.07;
uniform vec4 gold : source_color = vec4(1.0, 0.72, 0.18, 1.0);
uniform vec4 angry : source_color = vec4(1.0, 0.24, 0.05, 1.0);
uniform vec4 ripple_a = vec4(0.0, 0.0, 0.0, 9.0); // Место удара и сколько секунд прошло
uniform vec4 ripple_b = vec4(0.0, 0.0, 0.0, 9.0);

varying vec3 rest;
varying vec3 world;

vec3 hash3(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}

// Расстояние до края ближайшей ячейки: трещины щита
float cells(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	float near = 8.0;
	float next = 8.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			for (int z = -1; z <= 1; z++) {
				vec3 o = vec3(float(x), float(y), float(z));
				float d = length(o + hash3(cell + o) - f);
				if (d < near) {
					next = near;
					near = d;
				} else if (d < next) {
					next = d;
				}
			}
		}
	}
	return next - near;
}

float ripple(vec4 hit, vec3 at) {
	float d = distance(at, hit.xyz);
	float ring = 1.0 - smoothstep(0.0, 0.16, abs(d - hit.w * 4.5));
	float spot = (1.0 - smoothstep(0.0, 0.55, d)) * (1.0 - smoothstep(0.0, 0.16, hit.w));
	return max(ring * (1.0 - smoothstep(0.1, 0.42, hit.w)), spot);
}

void vertex() {
	rest = CUSTOM0.xyz;
	float wave = ripple(ripple_a, (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	VERTEX += NORMAL * (thickness + wave * 0.06);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.4);
	float height = rest.y / body_height;

	// Ток: светлые волны поднимаются по телу
	float bend = sin(rest.x * 3.1 + TIME * 0.8) * 0.5 + sin(rest.z * 2.7 - TIME * 0.6) * 0.5;
	float flow = pow(0.5 + 0.5 * sin(rest.y * 5.5 - TIME * 2.4 + bend * 1.6), 5.0);

	float hit = clamp(ripple(ripple_a, world) + ripple(ripple_b, world), 0.0, 1.0);
	vec3 color = mix(gold.rgb, angry.rgb, heat * 0.85);
	float alpha = 0.07 + rim * 0.8 + flow * 0.13;
	vec3 light = color * (1.0 + rim * 0.9 + flow * 0.35);

	if (crack > 0.001) {
		// Истончился: тело видно насквозь, остались мерцающие трещины
		float gap = cells(rest * 1.9);
		float line = 1.0 - smoothstep(0.012, 0.055, gap);
		float blink = 0.7 + 0.3 * sin(TIME * 16.0);
		alpha = mix(alpha, 0.03 + rim * 0.22 + line * blink, crack);
		light = mix(light, mix(color, vec3(1.0, 0.86, 0.45), line) * (1.0 + line * blink * 0.7), crack);
	}
	alpha += hit * 0.75;
	light = mix(light, vec3(1.7, 1.5, 0.95), hit * 0.85);

	// Кромка, пока щит растёт от ног к голове
	float edge = rise * 1.15 - height;
	alpha *= step(0.0, edge);
	float lip = (1.0 - smoothstep(0.0, 0.09, edge)) * step(rise, 0.999);
	light += vec3(1.2, 0.9, 0.35) * lip;
	alpha += lip * 0.7 * step(0.0, edge);

	ALBEDO = light;
	ALPHA = clamp(alpha, 0.0, 0.95) * level;
}
