shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_disabled, shadows_disabled;

// Земля под волной: раскалённая полоса удара, за ней пол расколот на плиты,
// трещины тлеют, остывают и смыкаются. Сетка - кольцо, UV.x - угол, UV.y - от хвоста к фронту.

#include "wave_common.gdshaderinc"

uniform sampler2D plates : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 soil : source_color = vec3(0.13, 0.1, 0.1);
uniform vec3 stone : source_color = vec3(0.4, 0.37, 0.36);

const float TRAIL = 4.4;

varying vec2 flat_pos;
varying float on_ground;

void vertex() {
	float r = max(front + mix(-TRAIL, HALF, UV.y), 0.4);
	float angle = UV.x * TAU;
	flat_pos = vec2(cos(angle), sin(angle)) * r;
	vec2 g = ground(angle, r);
	on_ground = g.y;
	vec3 world = MODEL_MATRIX[3].xyz + vec3(flat_pos.x, g.x, flat_pos.y);
	// К камере вдоль луча: картинка та же, но не тонет в кочках
	world += normalize(CAMERA_POSITION_WORLD - world) * 0.2;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float r = length(flat_pos);
	float behind = front + HALF - r; // Метров за передней кромкой
	float age = behind / speed;
	vec2 uv = (flat_pos + MODEL_MATRIX[3].xz) / 5.0;
	vec3 map = texture(plates, uv).rgb;
	float noise = map.b;
	float d = map.r * 0.35;

	float open = smoothstep(0.0, 0.05, age) * (1.0 - smoothstep(0.42, 0.85, age + noise * 0.12));
	float width = mix(0.025, 0.1, noise) * open;
	float aa = max(fwidth(d), 0.002);
	float gap = (1.0 - smoothstep(width - aa, width + aa, d)) * step(0.004, width);
	float heat = 1.0 - smoothstep(0.02, 0.72, age + noise * 0.16);

	// Плиты вспучены: каждая чуть своего тона, у кромок крошка
	float dust = (1.0 - smoothstep(0.1, 0.62, age + map.g * 0.2)) * 0.5;
	vec3 color = mix(soil, stone, step(0.45, map.g) * 0.6 + 0.2 * noise);
	float alpha = dust * step(map.g, 0.75);
	float crumble = 1.0 - smoothstep(width + 0.02, width + 0.05 + 0.05 * noise, d);
	color = mix(color, soil, crumble);
	alpha = max(alpha, crumble * open * 0.85);

	// Тлеющая кайма и лава в щели
	float rim = 1.0 - smoothstep(width, width + 0.03 + 0.05 * heat, d);
	vec3 glow = WARM * rim * heat * open * 0.9;
	vec3 inner = mix(vec3(0.0), lava(clamp(heat * 1.15 - d / max(width, 0.01) * 0.25, 0.0, 1.0)), smoothstep(0.02, 0.18, heat));
	color = mix(color, soil * 0.12, gap);
	glow = mix(glow, inner, gap);
	alpha = max(alpha, gap);

	// Опасная полоса: белая кромка впереди, рваный огонь до задней границы удара
	float teeth = texture(plates, vec2(atan(flat_pos.y, flat_pos.x) / TAU * 6.0, front * 0.21)).b;
	float q = behind / (2.0 * HALF) + (teeth - 0.5) * 0.35 * smoothstep(0.3, 0.8, behind / (2.0 * HALF));
	float ra = max(fwidth(behind), 0.002);
	float band = smoothstep(0.0, ra, behind) * (1.0 - smoothstep(0.96, 1.0, q));
	// Корка плит темнее, по трещинам и у самой кромки - жёлтый жар
	float crust = smoothstep(0.02, 0.16, d) * (0.55 + 0.5 * map.g);
	vec3 fire = behind < 0.08 ? WHITE_HOT : lava(1.15 - q * 0.62 - crust * 0.62 + noise * 0.15);
	glow = mix(glow, fire, band * 0.95);
	color *= 1.0 - band;
	alpha = max(alpha, band * (q < 0.6 ? 0.96 : 0.82));

	float tail = 1.0 - smoothstep(TRAIL - 1.0, TRAIL, behind);
	ALBEDO = color;
	EMISSION = glow;
	ALPHA = alpha * tail * smoothstep(0.45, 0.6, on_ground) * step(0.0, behind) * step(r, limit + HALF);
}
