shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// Кольцо строится в вершинном шейдере: толщина и высота постоянны при любом радиусе
instance uniform float radius = 1.0;
instance uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform vec4 base_color : source_color = vec4(0.35, 0.14, 0.05, 1.0);
uniform vec4 crest_color : source_color = vec4(1.0, 0.62, 0.15, 1.0);
uniform float crest_energy = 2.0;

void vertex() {
	vec2 dir = VERTEX.xz;
	VERTEX = vec3(dir.x * (radius + UV.x), VERTEX.y * fade, dir.y * (radius + UV.x));
}

void fragment() {
	ALBEDO = mix(base_color.rgb, crest_color.rgb * crest_energy, smoothstep(0.25, 0.9, UV.y));
}
