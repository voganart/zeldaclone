shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

// Светлая кромка вокруг Тени: без неё чёрное тело пропадает на тёмном
uniform vec4 color : source_color = vec4(0.62, 0.42, 1.0, 1.0);
uniform float body = 1.0;
uniform float glow = 1.0;
uniform float width = 0.022;
varying vec3 place;

void vertex() {
	place = VERTEX;
	VERTEX += NORMAL * width;
}

void fragment() {
	if (fract(sin(dot(floor(place * 9.0), vec3(12.99, 78.23, 37.72))) * 43758.5) > color.a || distance(UV, vec2(0.13, 0.027)) < 0.012) { // И линии лица героя
		discard;
	}
	ALBEDO = color.rgb * glow * (0.4 + 0.6 * body);
}
