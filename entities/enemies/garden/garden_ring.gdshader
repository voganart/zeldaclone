shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// На силуэты героя и врагов кольцо не ложится, как и дорожка удара
stencil_mode read, compare_not_equal, 1;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 fill_color : source_color = vec4(1.0, 0.45, 0.16, 1.0);
uniform vec4 edge_color : source_color = vec4(1.0, 0.92, 0.7, 1.0);
uniform float radius = 1.0;
uniform float half_width = 0.35;
uniform float opacity = 1.0;

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	vec3 local = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz - MODEL_MATRIX[3].xyz;
	float angle = atan(local.x, local.z);
	float ragged = 0.05 * sin(angle * 9.0) + 0.03 * sin(angle * 23.0);
	float away = (length(local.xz) + ragged - radius) / half_width; // -1 хвост, 1 передний край
	if (abs(away) > 1.0 || abs(local.y) > 0.6) {
		discard;
	}
	float front = smoothstep(0.35, 0.55, away);
	ALBEDO = mix(fill_color.rgb, edge_color.rgb, front);
	ALPHA = mix(smoothstep(-1.0, 0.4, away) * 0.75, 0.95, front) * opacity;
}
