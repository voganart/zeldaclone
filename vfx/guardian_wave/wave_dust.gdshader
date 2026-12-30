shader_type spatial;
render_mode specular_disabled, shadows_disabled;

// Пыль позади волны: клубы встают за опасной полосой, раздуваются и расползаются дырами.
// INSTANCE_CUSTOM - как у камней.

#include "wave_common.gdshaderinc"

uniform sampler2D plates : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float hop = 3.2;
uniform vec3 dust : source_color = vec3(0.5, 0.45, 0.42);
uniform vec3 dust_shade : source_color = vec3(0.27, 0.22, 0.22);

varying float age;
varying vec3 body;
varying float outward;

void vertex() {
	float seed = INSTANCE_CUSTOM.w;
	float travelled = (front - HALF) / hop - INSTANCE_CUSTOM.y;
	float index = floor(travelled);
	age = fract(travelled);
	float place = (index + INSTANCE_CUSTOM.y) * hop;
	float h1 = hash(vec2(seed, index));
	float angle = INSTANCE_CUSTOM.x + (h1 - 0.5) * 0.4;
	vec2 g = ground(angle, place);
	float shown = step(1.6, place) * step(place, limit) * step(0.6, g.y) * step(hash(vec2(index, seed)) * 11.0, place + 2.0);
	float size = INSTANCE_CUSTOM.z * mix(0.4, 1.0, 1.0 - pow(1.0 - min(age * 2.5, 1.0), 2.0)) * shown;
	vec3 radial = vec3(cos(angle), 0.0, sin(angle));
	vec3 side = vec3(radial.z, 0.0, -radial.x);
	float roll = seed * TAU - age * 1.4;
	mat3 basis = mat3(side, radial * sin(roll) + vec3(0.0, cos(roll), 0.0), radial * cos(roll) - vec3(0.0, sin(roll), 0.0));
	body = VERTEX;
	vec3 v = basis * VERTEX * size;
	v.y *= 0.75;
	NORMAL = basis * NORMAL;
	outward = dot(NORMAL, radial);
	VERTEX = radial * (place + age * 0.9) + vec3(0.0, g.x + size * (0.25 + 0.5 * age), 0.0) + v;
}

void fragment() {
	float n1 = texture(plates, body.xy * 0.16).b;
	float n2 = texture(plates, body.zy * 0.16 + 0.4).b;
	if (mix(n1, n2, 0.5) < smoothstep(0.3, 1.0, age) * 0.95) {
		discard;
	}
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float lit = step(0.0, n.y) * mix(0.3, 1.0, step(0.62, length(body * vec3(1.0, 1.15, 1.0))));
	ALBEDO = mix(dust_shade, dust, lit);
	// Со стороны огня клуб подсвечен
	EMISSION = WARM * step(0.3, outward) * (1.0 - smoothstep(0.05, 0.4, age)) * 0.35;
}

void light() {
	DIFFUSE_LIGHT += smoothstep(-0.1, 0.0, dot(NORMAL, LIGHT)) * ATTENUATION * LIGHT_COLOR / PI;
}
