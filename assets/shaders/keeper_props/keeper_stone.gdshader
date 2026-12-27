shader_type spatial;

// Камень и бронза Хранителей: цвет и запечённая тень лежат в вершинах.
uniform vec3 tint : source_color = vec3(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.9;

void fragment() {
	ALBEDO = COLOR.rgb * tint;
	ROUGHNESS = roughness;
	SPECULAR = 0.25;
}
