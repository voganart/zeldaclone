shader_type spatial;
render_mode blend_mix, depth_draw_opaque, unshaded, cull_back;
stencil_mode read, compare_not_equal, 1;

// Белая обводка; гаснет чуть раньше самого предмета
#include "res://levels/components/Windhive/windhive_cut.gdshaderinc"

uniform float grow = 0.03;

void vertex() {
	VERTEX += NORMAL * grow;
}

void fragment() {
	ALBEDO = vec3(1.0);
	ALPHA = 1.0 - smoothstep(0.0, 0.4, cut_amount(VERTEX, INV_VIEW_MATRIX, VIEW_MATRIX, PROJECTION_MATRIX));
}
