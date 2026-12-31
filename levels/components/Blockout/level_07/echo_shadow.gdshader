shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;

// Тень Тико: чёрный граненый кристалл. Грани плоские, на крутых — цветной скол. Накидка красная, как плащ, лица нет: глаза свои (shadow_tiko.gd)
uniform vec4 color : source_color = vec4(0.62, 0.42, 1.0, 1.0); // Сколы; прозрачность — распад на осколки
uniform float body = 1.0; // Яркость самих граней
uniform float glow = 1.0;
uniform vec4 mantle : source_color = vec4(0.0); // Прозрачный — без накидки
const vec2 MANTLE = vec2(0.278, 0.43); // Места на палитре героя
const vec2 FACE = vec2(0.13, 0.027);
varying vec3 place;

void vertex() {
	place = VERTEX;
}

void fragment() {
	if (fract(sin(dot(floor(place * 9.0), vec3(12.99, 78.23, 37.72))) * 43758.5) > color.a || (mantle.a > 0.0 && distance(UV, FACE) < 0.012)) {
		discard;
	}
	vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	face *= sign(dot(face, VIEW) + 0.0001);
	float light = clamp(dot(face, normalize(vec3(-0.35, 0.85, 0.4))), 0.0, 1.0);
	float chip = smoothstep(0.42, 0.5, 1.0 - dot(face, VIEW));
	vec3 paint = mix(vec3(0.006, 0.004, 0.014), vec3(0.05, 0.03, 0.1), light * light) * body;
	paint += color.rgb * (chip * 0.75 + smoothstep(0.93, 0.96, light) * 0.18) * glow;
	paint += color.rgb * max(glow - 1.0, 0.0) * 0.12;
	if (mantle.a > 0.0 && distance(UV, MANTLE) < 0.012) {
		paint = mantle.rgb * (0.45 + 0.55 * light) * (0.6 + 0.4 * glow);
	}
	ALBEDO = paint;
}
