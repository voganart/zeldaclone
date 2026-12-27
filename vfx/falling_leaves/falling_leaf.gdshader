shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D leaf_texture : source_color, filter_linear_mipmap;
uniform float brightness : hint_range(0.0, 1.5) = 0.9;
uniform float brightness_random : hint_range(0.0, 0.5) = 0.15;
uniform float fold = 0.35;
uniform float curl = 2.5;
uniform float normal_up : hint_range(0.0, 1.0) = 0.6;

// Те же имена, что в TreeWindShader: значения копирует falling_leaves.gd
group_uniforms Crown;
uniform vec4 color_tint : source_color = vec4(0.506, 0.62, 0.192, 1.0);
uniform vec3 leaf_shadow_color : source_color = vec3(0.056, 0.527, 0.441);
uniform vec3 spherical_center_color : source_color = vec3(0.013, 0.266, 0.128);
uniform vec3 spherical_outer_color : source_color = vec3(0.77, 0.918, 0.406);
uniform float spherical_gradient_strength : hint_range(0.0, 1.0) = 0.6;

varying flat vec3 v_color;

void vertex() {
	// Цвет как у листа кроны со случайной глубиной INSTANCE_CUSTOM.x
	float depth = mix(0.4, 1.0, INSTANCE_CUSTOM.x);
	vec3 vertical = mix(leaf_shadow_color, vec3(1.0), depth * 0.7);
	vec3 spherical = mix(spherical_center_color, spherical_outer_color, mix(0.3, 0.7, depth));
	float light_var = brightness + (INSTANCE_CUSTOM.z - 0.5) * 2.0 * brightness_random;
	v_color = mix(vertical, spherical, spherical_gradient_strength) * color_tint.rgb * light_var;

	// Лист сложен по средней жилке и загнут к кончику
	VERTEX.y += abs(VERTEX.x) * fold + VERTEX.z * VERTEX.z * curl;

	// Крона освещена по нормали вверх, лист отклоняется от неё лишь частично
	vec3 normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	normal *= normal.y < 0.0 ? -1.0 : 1.0;
	normal = normalize(mix(normal, vec3(0.0, 1.0, 0.0), normal_up));
	NORMAL = normalize(transpose(mat3(MODEL_MATRIX)) * normal);
}

void fragment() {
	vec4 tex = texture(leaf_texture, UV);
	if (tex.a < 0.5) {
		discard;
	}
	ALBEDO = v_color * tex.rgb;
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}

// Как в TreeWindShader, иначе лист и крона расходятся по яркости
void light() {
	DIFFUSE_LIGHT += max(0.0, dot(NORMAL, LIGHT)) * ATTENUATION * LIGHT_COLOR * ALBEDO;
}
