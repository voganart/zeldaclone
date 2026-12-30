shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

// Дом из памяти: светлый контур и едва видные грани. COLOR.r: 1 — контур, 0 — грань.
uniform vec3 line_color : source_color = vec3(0.35, 0.82, 1.0);
uniform vec3 fill_color : source_color = vec3(0.10, 0.42, 0.95);
uniform float line_energy = 2.1;
uniform float fill_alpha : hint_range(0.0, 1.0) = 0.13;
instance uniform float visibility : hint_range(0.0, 1.0) = 1.0;
instance uniform float wall_top = 1000.0; // До этой высоты (в мире) дом уже проступил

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
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float below = wall_top - place.y - noise(place * 3.0) * 0.35;
	float melt = noise(place * 5.0);
	if (below < 0.0 || melt > visibility * 1.1 - 0.02) {
		discard;
	}
	float fresh = 1.0 - smoothstep(0.0, 0.5, below); // Верхний край, пока дом растёт
	float pulse = 0.92 + 0.08 * sin(TIME * 3.0 + place.y * 2.0);
	vec3 color = mix(fill_color, line_color * line_energy, COLOR.r) * pulse;
	ALBEDO = mix(color, vec3(0.8, 1.0, 1.0) * 1.3, fresh * 0.7);
	ALPHA = mix(fill_alpha, 0.95, COLOR.r) + fresh * 0.35;
	ALPHA = clamp(ALPHA, 0.0, 1.0) * smoothstep(0.0, 0.15, visibility);
}
