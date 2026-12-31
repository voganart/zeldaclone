shader_type spatial;
render_mode blend_mix, unshaded, depth_draw_always, cull_back, shadows_disabled;

// Невидимый проход: пишет глубину, чтобы у прозрачного Тико не просвечивали руки сквозь тело
void fragment() {
	ALPHA = 0.0;
}
