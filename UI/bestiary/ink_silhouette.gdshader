shader_type canvas_item;

// Чернильная клякса по силуэту рисунка: край чуть расплылся, внутри разводы

uniform vec4 ink : source_color = vec4(0.11, 0.125, 0.25, 1.0);
uniform float bleed = 0.008; // Насколько расплывается край, в долях рисунка

float hash(vec2 p) {
	vec3 q = fract(p.xyx * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 wobble = (vec2(noise(UV * 26.0), noise(UV * 26.0 + 40.0)) - 0.5) * bleed * 1.6;
	float shape = 0.0;
	float core = 0.0;
	for (int i = 0; i < 8; i++) {
		float angle = float(i) * 0.7854;
		vec2 dir = vec2(cos(angle), sin(angle));
		shape += texture(TEXTURE, UV + wobble + dir * bleed).a;
		core += texture(TEXTURE, UV + wobble + dir * bleed * 4.0).a;
	}
	float alpha = smoothstep(0.25, 0.6, shape / 8.0);
	// По краю краска гуще, как у высохшей кляксы
	float wash = noise(UV * 3.5 + 7.0) * 0.65 + noise(UV * 9.0) * 0.35;
	float pale = smoothstep(0.35, 0.8, wash) * smoothstep(0.75, 1.0, core / 8.0);
	COLOR = vec4(ink.rgb * mix(0.8, 1.3, pale), alpha * mix(0.97, 0.86, pale) * COLOR.a);
}
