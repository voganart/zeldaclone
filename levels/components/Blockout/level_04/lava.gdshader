shader_type spatial;
render_mode unshaded, cull_disabled;

// Озеро лавы: тёмная корка клетками, между ними светится. heat — перед приливом трещины шире и ярче
uniform vec4 crust : source_color = vec4(0.62, 0.16, 0.12, 1.0);
uniform vec4 glow : source_color = vec4(1.0, 0.62, 0.18, 1.0);
uniform float heat = 0.0;
varying vec3 spot;

vec2 hash(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = spot.xz * 0.16;
	vec2 cell = floor(at);
	float near = 9.0;
	float next = 9.0;
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 id = cell + vec2(float(x), float(y));
			float d = distance(at, id + 0.5 + 0.38 * sin(TIME * 0.35 + 6.28 * hash(id)));
			next = d < near ? near : min(next, d);
			near = min(near, d);
		}
	}
	float edge = 1.0 - smoothstep(0.05 + heat * 0.12, 0.13 + heat * 0.2, next - near);
	ALBEDO = mix(mix(crust.rgb, glow.rgb, heat * 0.35), glow.rgb, edge);
}
