shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

// Сектор обзора на земле: одна ровная полупрозрачная заливка, к краю тает.
// Рисуется по буферу глубины, поэтому ложится на любой пол, но не на стены и тела.
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 calm_color : source_color = vec4(1.0, 0.95, 0.8, 1.0);
uniform vec4 alert_color : source_color = vec4(1.0, 0.22, 0.12, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.2;

const int SLOTS = 90;
const float EDGE = 0.25; // Ширина мягкого края, м
const float SPLIT_EDGE = 0.03; // Край тени от угла стены, м

uniform vec3 center;
uniform float yaw = 0.0;
uniform float half_angle = 1.0;
uniform float inner_radius = 0.7;
uniform float sight_radius = 7.0;
uniform float height_band = 0.7;
uniform float awareness : hint_range(0.0, 1.0) = 0.0;
uniform float opacity : hint_range(0.0, 1.0) = 0.0;

// Два последних замера стен по мировым углам, на каждый — две строки:
// обратные дальности (до края слева, после края справа) и место края в ячейке
uniform sampler2D walls : filter_nearest, repeat_disable;
uniform int current_row = 0;
uniform int last_row = 2;
uniform vec3 current_origin;
uniform vec3 last_origin;
uniform float blend : hint_range(0.0, 1.0) = 1.0;

float seen(vec2 place, vec2 origin, int row) {
	vec2 offset = place - origin;
	float dist = length(offset);
	float turn = fract(atan(offset.x, offset.y) / TAU + 1.0) * float(SLOTS);
	int slot = min(int(turn), SLOTS - 1);
	float part = turn - float(slot);
	vec4 wall = texelFetch(walls, ivec2(slot, row), 0);
	float split = texelFetch(walls, ivec2(slot, row + 1), 0).r;
	float left = 1.0 / mix(wall.x, wall.y, clamp(part / split, 0.0, 1.0));
	float right = 1.0 / mix(wall.z, wall.w, clamp((part - split) / (1.0 - split), 0.0, 1.0));
	float side = (part - split) * TAU / float(SLOTS) * dist;
	return mix(smoothstep(0.0, EDGE, left - dist), smoothstep(0.0, EDGE, right - dist), smoothstep(-SPLIT_EDGE, SPLIT_EDGE, side));
}

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	vec3 normal = mat3(INV_VIEW_MATRIX) * normalize(cross(dFdx(view.xyz), dFdy(view.xyz)));
	vec2 offset = world.xz - center.xz;
	float dist = length(offset);
	float angle = abs(mod(atan(offset.x, offset.y) - yaw + PI, TAU) - PI);
	float height = abs(world.y - center.y);
	if (dist < inner_radius || dist > sight_radius || angle > half_angle || height > height_band) {
		discard;
	}

	float edge = min(min(sight_radius - dist, dist - inner_radius), (half_angle - angle) * dist);
	float inside = smoothstep(0.0, EDGE, edge) * seen(world.xz, current_origin.xz, current_row);
	if (blend < 1.0) {
		inside = mix(smoothstep(0.0, EDGE, edge) * seen(world.xz, last_origin.xz, last_row), inside, blend);
	}
	float flat_floor = smoothstep(0.35, 0.6, abs(normal.y));
	float fade = 1.0 - 0.6 * dist / sight_radius;
	// Тревога заливает сектор от врага наружу
	float front = mix(inner_radius, sight_radius, awareness);
	float filled = (1.0 - smoothstep(front - 0.4, front, dist)) * step(0.001, awareness);

	ALBEDO = mix(calm_color.rgb, alert_color.rgb, filled);
	ALPHA = strength * mix(fade, 1.6, filled) * inside * flat_floor * opacity * (1.0 - smoothstep(0.4, height_band, height));
}
