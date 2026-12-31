shader_type spatial;

#include "res://levels/components/Windhive/windhive_cut.gdshaderinc" // Вырез перед героем: occlusion_cut.gd

// Камень и бронза Хранителей: цвет и запечённая тень лежат в вершинах.
uniform vec3 tint : source_color = vec3(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.9;

void fragment() {
	if (!IN_SHADOW_PASS && cut_amount(VERTEX, INV_VIEW_MATRIX, VIEW_MATRIX, PROJECTION_MATRIX) > cut_dither(FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = COLOR.rgb * tint;
	ROUGHNESS = roughness;
	SPECULAR = 0.25;
}
