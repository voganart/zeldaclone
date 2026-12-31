shader_type spatial;
render_mode cull_back;

#include "res://levels/components/Windhive/windhive_cut.gdshaderinc" // Вырез перед героем: occlusion_cut.gd

// Земля и камень Затопленных Садов: мох сверху, камень на склонах, тропа и мокрая кромка у воды.
// COLOR.g — запечённая тень, COLOR.r — тропа (только у островов).
uniform sampler2D top_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D top_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D side_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D side_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D path_albedo : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D macro_noise : repeat_enable, filter_linear_mipmap;

uniform vec3 top_tint : source_color = vec3(1.0);
uniform vec3 top_tint_b : source_color = vec3(1.0);
uniform vec3 side_tint : source_color = vec3(1.0);
uniform vec3 path_tint : source_color = vec3(1.0);
uniform vec3 wet_tint : source_color = vec3(0.3, 0.45, 0.35);
uniform float top_scale = 0.16;
uniform float side_scale = 0.18;
uniform float path_scale = 0.25;
uniform float moss_start = 0.6; // наклон, с которого начинается мох
uniform float moss_soft = 0.15;
uniform float moss_noise = 0.2;
uniform float normal_strength = 1.0;
uniform bool use_path = false;
uniform float wet_height = 0.35;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	if (!IN_SHADOW_PASS && cut_amount(VERTEX, INV_VIEW_MATRIX, VIEW_MATRIX, PROJECTION_MATRIX) > cut_dither(FRAGCOORD.xy)) {
		discard;
	}
	vec3 n = normalize(wnrm);
	float macro = texture(macro_noise, wpos.xz * 0.045).r;
	float detail = texture(macro_noise, (wpos.xz + wpos.yy) * 0.31).r;

	vec2 side_w = pow(abs(n.xz), vec2(3.0)) + 0.001;
	side_w /= side_w.x + side_w.y;
	float side_top = smoothstep(0.55, 0.85, n.y);
	vec2 uv_x = wpos.zy * side_scale;
	vec2 uv_z = wpos.xy * side_scale;
	vec2 uv_y = wpos.xz * side_scale;
	vec3 side = texture(side_albedo, uv_x).rgb * side_w.x + texture(side_albedo, uv_z).rgb * side_w.y;
	vec3 side_n = texture(side_normal, uv_x).rgb * side_w.x + texture(side_normal, uv_z).rgb * side_w.y;
	side = mix(side, texture(side_albedo, uv_y).rgb, side_top) * side_tint;
	side_n = mix(side_n, texture(side_normal, uv_y).rgb, side_top);

	vec3 top = texture(top_albedo, wpos.xz * top_scale).rgb * mix(top_tint, top_tint_b, smoothstep(0.35, 0.65, macro));
	vec3 top_n = texture(top_normal, wpos.xz * top_scale).rgb;
	if (use_path) {
		float path = smoothstep(0.35, 0.65, COLOR.r + (detail - 0.5) * 0.7);
		top = mix(top, texture(path_albedo, wpos.xz * path_scale).rgb * path_tint, path * 0.85);
	}

	float moss = smoothstep(moss_start - moss_soft, moss_start + moss_soft, n.y + (detail - 0.5) * moss_noise * 2.0 + (macro - 0.5) * moss_noise);
	vec3 col = mix(side, top, moss) * mix(0.35, 1.0, COLOR.g);

	float wet = 1.0 - smoothstep(wet_height - 0.12, wet_height + 0.12, wpos.y + (detail - 0.5) * 0.35);
	col = mix(col, col * wet_tint * 1.6, wet);

	ALBEDO = col;
	ROUGHNESS = mix(0.9, 0.35, wet);
	SPECULAR = 0.35;
	NORMAL_MAP = mix(side_n, top_n, moss);
	NORMAL_MAP_DEPTH = normal_strength;
}
