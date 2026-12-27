shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

// Сектор обзора на земле: одна ровная полупрозрачная заливка, к краю тает.
// Рисуется по буферу глубины, поэтому ложится на любую поверхность.
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 calm_color : source_color = vec4(1.0, 0.95, 0.8, 1.0);
uniform vec4 alert_color : source_color = vec4(1.0, 0.22, 0.12, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.2;

const int RAYS = 24;
uniform vec3 center;
uniform float yaw = 0.0;
uniform float half_angle = 1.0;
uniform float sight_radius = 7.0;
uniform float awareness : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.0;
uniform float clip_dist[24]; // Расстояние до стены слева направо по сектору

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	vec2 offset = world.xz - center.xz;
	float dist = length(offset);
	float angle = mod(atan(offset.x, offset.y) - yaw + PI, TAU) - PI;
	float height = abs(world.y - center.y);
	if (dist > sight_radius || abs(angle) > half_angle || height > 0.7) {
		discard;
	}

	float slot = (angle / half_angle * 0.5 + 0.5) * float(RAYS - 1);
	int left = clamp(int(floor(slot)), 0, RAYS - 2);
	float wall = mix(clip_dist[left], clip_dist[left + 1], fract(slot));

	float edge = min(min(sight_radius, wall) - dist, (half_angle - abs(angle)) * dist);
	float inside = smoothstep(0.0, 0.25, edge);
	float fade = 1.0 - 0.6 * dist / sight_radius;
	// Тревога заливает сектор от врага наружу
	float filled = (1.0 - smoothstep(awareness * sight_radius - 0.4, awareness * sight_radius, dist)) * step(0.001, awareness);

	ALBEDO = mix(calm_color.rgb, alert_color.rgb, filled);
	ALPHA = strength * mix(fade, 1.6, filled) * inside * opacity * (1.0 - smoothstep(0.4, 0.7, height));
}
