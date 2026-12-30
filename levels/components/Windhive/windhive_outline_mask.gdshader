shader_type spatial;
render_mode blend_mix, depth_draw_never, depth_test_disabled, unshaded, cull_back, fog_disabled, shadows_disabled;
stencil_mode write, compare_always, 1;

// Невидимый силуэт: метит трафарет, чтобы обводка рисовалась только снаружи предмета
#include "res://levels/components/Windhive/windhive_cut.gdshaderinc"

void fragment() {
	if (cut_amount(VERTEX, INV_VIEW_MATRIX, VIEW_MATRIX, PROJECTION_MATRIX) > 0.5) {
		discard;
	}
	ALBEDO = vec3(1.0);
	ALPHA = 0.001;
}
