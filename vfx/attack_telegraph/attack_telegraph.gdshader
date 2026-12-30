shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// Герой и враги пишут в трафарет единицу: на их силуэты дорожка не ложится
stencil_mode read, compare_not_equal, 1;

// Дорожка броска на земле: бледная заливка, поверх растёт яркая, к удару доходит до края.
// Та же форма, что в AttackTelegraph.contains(): отрезок вдоль +Z с радиусом half_width.
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 fill_color : source_color = vec4(1.0, 0.2, 0.1, 1.0);
uniform vec4 edge_color : source_color = vec4(1.0, 0.88, 0.62, 1.0);

instance uniform vec3 lane; // Начало, конец, половина ширины, м
instance uniform float progress : hint_range(0.0, 1.0) = 0.0;
instance uniform float opacity : hint_range(0.0, 1.0) = 0.0;
instance uniform float flash : hint_range(0.0, 1.0) = 0.0;

const float BAND = 0.45; // Насколько земля может отходить от плоскости дорожки
const float LINE = 0.075;

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	vec3 local = (world - MODEL_MATRIX[3].xyz) * mat3(MODEL_MATRIX); // Масштаба у дорожки нет
	vec3 normal = mat3(INV_VIEW_MATRIX) * normalize(cross(dFdx(view.xyz), dFdy(view.xyz)));

	float radius = lane.z;
	vec2 place = vec2(local.x, local.z - clamp(local.z, lane.x + radius, lane.y - radius));
	// Чуть неровный край, как от кисти
	float brush = 0.010 * sin(local.z * 5.0 + local.x * 3.0) + 0.006 * sin(local.z * 17.0 - local.x * 11.0);
	float inside = radius - length(place) + brush - 0.02;
	if (inside < 0.0 || abs(local.y) > BAND) {
		discard;
	}
	float soft = fwidth(inside);
	float edge = 1.0 - smoothstep(LINE, LINE + soft, inside);
	float shape = smoothstep(0.0, soft, inside);

	// Заливка идёт от врага к краю выпуклым фронтом
	float front = mix(lane.x, lane.y, progress) - 0.35 * local.x * local.x / radius + brush;
	float filled = smoothstep(0.0, 0.05, front - local.z);
	float crest = filled * (1.0 - smoothstep(0.05, 0.12, front - local.z)) * step(progress, 0.98);

	ALBEDO = mix(fill_color.rgb, edge_color.rgb, max(max(edge, crest), flash * 0.7));
	float body = mix(0.24, 0.62, filled);
	ALPHA = max(max(body, edge * 0.95), max(crest * 0.9, flash * 0.75)) * shape * opacity
		* smoothstep(0.3, 0.55, abs(normal.y)) * (1.0 - smoothstep(BAND * 0.7, BAND, abs(local.y)));
}
