shader_type spatial;
render_mode diffuse_toon, specular_toon;

uniform vec3 color : source_color = vec3(0.98, 0.86, 0.66);
uniform vec3 shade : source_color = vec3(0.86, 0.6, 0.4);
instance uniform vec3 dent_point = vec3(0.0); // Куда ударили, в координатах меша
instance uniform float dent = 0.0; // 0 — целое, 1 — продавлено
instance uniform float swell = 0.0; // Раздувается перед тем, как лопнуть

varying float depth_mix;

void vertex() {
	vec3 p = VERTEX;
	float breath = sin(TIME * 1.6 + p.y * 2.0) * 0.02;
	float bumps = sin(p.x * 5.0 + 1.0) * sin(p.y * 4.0) * 0.05;
	p += NORMAL * (breath + bumps + swell * 0.18);
	float d = distance(p.xy, dent_point.xy);
	float pit = exp(-d * d * 3.2) * dent;
	float ring = exp(-pow(d - 0.95, 2.0) * 7.0) * dent;
	p.z -= sign(dent_point.z) * pit * 0.55;
	p += NORMAL * ring * 0.12;
	depth_mix = clamp(pit + 0.35 * smoothstep(0.6, -1.2, p.y), 0.0, 1.0);
	VERTEX = p;
}

void fragment() {
	ALBEDO = mix(color, shade, depth_mix);
	ROUGHNESS = 0.75;
	SPECULAR = 0.1;
	EMISSION = ALBEDO * 0.35;
}
