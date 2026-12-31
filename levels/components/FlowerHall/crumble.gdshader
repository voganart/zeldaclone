shader_type spatial;

// Колючки на входе: осыпаются в пыль сверху вниз. amount: 0 — целые, 1 — ничего не осталось.
#include "res://levels/components/Windhive/windhive_cut.gdshaderinc" // Вырез перед героем: occlusion_cut.gd

uniform sampler2D albedo_texture : source_color, filter_nearest;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform float base_y = 0.0; // Низ и рост зарослей в мире
uniform float height = 9.0;
uniform vec3 dust : source_color = vec3(0.62, 0.46, 0.74); // Кромка, которая вот-вот осыплется
uniform vec3 shadow_tint : source_color = vec3(0.42, 0.36, 0.62);

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
	if (!IN_SHADOW_PASS && cut_amount(VERTEX, INV_VIEW_MATRIX, VIEW_MATRIX, PROJECTION_MATRIX) > cut_dither(FRAGCOORD.xy)) {
		discard;
	}
	vec3 paint = texture(albedo_texture, UV).rgb;
	float low = 1.0 - clamp((world.y - base_y) / height, 0.0, 1.0);
	float turn = low * 0.6 + mix(noise(world * 3.5), noise(world * 13.0), 0.45) * 0.4;
	float edge = turn - amount * 1.05;
	if (amount > 0.0 && edge < 0.0) {
		discard;
	}
	float ash = amount > 0.0 ? 1.0 - smoothstep(0.02, 0.14, edge) : 0.0;
	ALBEDO = mix(paint, dust, ash);
	EMISSION = dust * ash * 0.12;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float band = smoothstep(0.0, 0.25, dot(NORMAL, LIGHT) * ATTENUATION);
	DIFFUSE_LIGHT += mix(shadow_tint * 0.35, vec3(1.0), band) * LIGHT_COLOR / PI * (LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION);
}
