shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always, shadows_disabled, fog_disabled;

// Шаль Вабиты, раскрытая парусом: тот же голубой свет, что у неё самой.
uniform sampler2D albedo_texture : source_color, filter_linear;
uniform float energy = 1.25;
uniform float alpha : hint_range(0.0, 1.0) = 0.78;
instance uniform float visibility : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float flow = 0.5 + 0.5 * sin(UV2.y * 14.0 - TIME * 3.0);
	ALBEDO = texture(albedo_texture, UV).rgb * energy * (0.9 + 0.2 * flow);
	ALPHA = alpha * visibility;
}
