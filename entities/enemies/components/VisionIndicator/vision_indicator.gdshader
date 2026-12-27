shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

// Обзор врага на земле: сектор зрения и круг слуха. Рисуется по буферу глубины,
// поэтому ложится на любую поверхность. Стены обрезают область через clip_dist.
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 calm_color : source_color = vec4(1.0, 0.93, 0.68, 1.0);
uniform vec4 alert_color : source_color = vec4(1.0, 0.25, 0.1, 1.0);

const int RAYS = 48;
uniform vec3 center;
uniform float yaw = 0.0;
uniform float half_angle = 1.2;
uniform float sight_radius = 9.0;
uniform float hear_radius = 1.2;
uniform float awareness : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.0;
uniform float clip_dist[48]; // По кругу от направления взгляда

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	vec2 offset = world.xz - center.xz;
	float dist = length(offset);
	float height = abs(world.y - center.y);
	if (dist > sight_radius || height > 0.7) {
		discard;
	}

	float angle = mod(atan(offset.x, offset.y) - yaw + PI, TAU) - PI;
	float slot = (angle / TAU + 0.5) * float(RAYS);
	int left = int(floor(slot)) % RAYS;
	float wall = mix(clip_dist[left], clip_dist[(left + 1) % RAYS], fract(slot));

	// Расстояние до края области, м: внутри положительное
	float cone = min(sight_radius - dist, (half_angle - abs(angle)) * dist);
	float edge = min(max(cone, hear_radius - dist), wall - dist);
	float inside = smoothstep(0.0, 0.08, edge);
	float rim = inside * (1.0 - smoothstep(0.08, 0.2, edge));

	// Тревога заливает область от врага наружу
	float reach = awareness * max(sight_radius, 0.01);
	float filled = (1.0 - smoothstep(reach - 0.25, reach, dist)) * step(0.001, awareness);
	float stripes = 0.75 + 0.25 * smoothstep(0.35, 0.65, fract(dist * 0.8 - TIME * 0.45));
	float base = mix(0.3 * stripes, 0.42, filled) + rim * 0.55;

	ALBEDO = mix(calm_color.rgb, alert_color.rgb, max(filled, awareness * 0.6));
	ALPHA = base * inside * opacity * (1.0 - smoothstep(0.4, 0.7, height));
}
