shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

#include "res://levels/components/Windhive/windhive_cut.gdshaderinc" // Вырез перед героем: occlusion_cut.gd

// Трава, камыш, листья: цвет из палитры, тень у корней в COLOR, ветер и отклик на игрока.
uniform sampler2D palette : source_color, filter_nearest;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 root_tint : source_color = vec3(0.25, 0.55, 0.5);
uniform float sway = 0.12;
uniform float sway_speed = 1.6;
uniform float player_push = 0.45;
uniform float normal_up : hint_range(0.0, 1.0) = 0.7;
global uniform vec3 player_position;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = max(VERTEX.y, 0.0);
	float k = h * h / (h + 0.6);
	float w = sin(TIME * sway_speed + wp.x * 0.55 + wp.z * 0.4) + 0.4 * sin(TIME * sway_speed * 2.3 + wp.x * 1.7);
	vec3 off = vec3(w * sway * k, 0.0, w * sway * 0.6 * k);
	vec3 away = wp - player_position;
	float near = (1.0 - smoothstep(0.3, 1.2, length(away.xz))) * (1.0 - smoothstep(1.0, 2.0, abs(away.y)));
	off.xz += normalize(away.xz + 0.001) * near * player_push * min(h, 1.0);
	off.y -= near * 0.2 * h;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(off, 0.0)).xyz;
	NORMAL = normalize(mix(NORMAL, normalize((inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz), normal_up));
}

void fragment() {
	if (!IN_SHADOW_PASS && cut_amount(VERTEX, INV_VIEW_MATRIX, VIEW_MATRIX, PROJECTION_MATRIX) > cut_dither(FRAGCOORD.xy)) {
		discard;
	}
	vec3 c = texture(palette, UV).rgb * tint;
	float s = COLOR.g;
	ALBEDO = c * mix(root_tint, vec3(1.0), smoothstep(0.45, 1.0, s)) * mix(0.75, 1.0, s);
	BACKLIGHT = c * 0.35;
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, normal_up));
}
