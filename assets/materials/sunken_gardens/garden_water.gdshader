shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled;

// Тихая вода: цвет по глубине, пена у берегов, блики. Без чтения экрана и SSR — дёшево.
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D ripple_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D cells : repeat_enable, filter_linear_mipmap;
uniform vec3 shallow_color : source_color = vec3(0.45, 0.85, 0.72);
uniform vec3 mid_color : source_color = vec3(0.1, 0.55, 0.55);
uniform vec3 deep_color : source_color = vec3(0.03, 0.28, 0.36);
uniform vec3 foam_color : source_color = vec3(0.92, 1.0, 0.95);
uniform float mid_depth = 1.4;
uniform float deep_depth = 6.0;
uniform float foam_width = 0.38;
uniform float glint_strength : hint_range(0.0, 1.0) = 0.25;
uniform float flow_speed = 0.02;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float d = texture(depth_texture, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	view.xyz /= view.w;
	float depth = max(wpos.y - (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).y, 0.0);
	float dist = length(VERTEX);

	vec2 p = wpos.xz;
	float t = TIME * flow_speed;
	float c1 = texture(cells, p * 0.055 + vec2(t, t * 0.6)).r;
	float c2 = texture(cells, p * 0.083 - vec2(t * 0.7, t)).r;

	vec3 col = mix(shallow_color, mid_color, smoothstep(0.0, mid_depth, depth));
	col = mix(col, deep_color, smoothstep(mid_depth, deep_depth, depth) * 0.8);

	// светлая сеть каустики, гаснет вдали
	float web = smoothstep(0.80, 0.97, c1) * smoothstep(0.35, 0.9, c2);
	float near = 1.0 - smoothstep(25.0, 80.0, dist);
	col = mix(col, shallow_color * 1.15, web * glint_strength * mix(0.35, 1.0, near));

	// пена: сплошная кромка и бегущее кольцо
	float edge = clamp(1.0 - depth / foam_width, 0.0, 1.0);
	float ring = smoothstep(0.75, 0.95, sin(edge * 9.0 - TIME * 1.1 + c1 * 4.0)) * step(0.02, edge) * 0.55;
	float foam = max(smoothstep(0.72, 0.8, edge + (c2 - 0.5) * 0.25), ring) * (1.0 - smoothstep(60.0, 140.0, dist));
	col = mix(col, foam_color, foam);

	ALBEDO = col;
	ALPHA = clamp(mix(0.62, 1.0, smoothstep(0.0, 2.6, depth)) + foam, 0.0, 1.0);
	ROUGHNESS = mix(0.12, 0.7, foam);
	SPECULAR = 0.45;
	NORMAL_MAP = mix(texture(ripple_normal, p * 0.09 + vec2(t * 1.5, 0.0)).rgb, texture(ripple_normal, p * 0.13 - vec2(0.0, t * 1.9)).rgb, 0.5);
	NORMAL_MAP_DEPTH = mix(0.35, 0.08, smoothstep(20.0, 120.0, dist));
}
