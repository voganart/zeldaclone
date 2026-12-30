shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// Огонёк очага: рисованное пламя в два тона, всегда лицом к камере, но стоит прямо.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 outer : source_color = vec3(1.0, 0.36, 0.1);
uniform vec3 inner : source_color = vec3(1.0, 0.8, 0.32);
uniform float glow = 1.6;

void vertex() {
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), (INV_VIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz));
	mat4 stand = mat4(vec4(side, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(cross(side, vec3(0.0, 1.0, 0.0)), 0.0), MODEL_MATRIX[3]);
	stand[0] *= length(MODEL_MATRIX[0].xyz);
	stand[1] *= length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * stand;
}

void fragment() {
	float up = 1.0 - UV.y;
	float n = texture(noise, vec2(UV.x * 0.35, UV.y * 0.3 + TIME * 0.42)).r - 0.5;
	float lean = n * 0.55 * up;
	float x = abs(UV.x - 0.5 + lean) * 2.0;
	float width = 0.92 * pow(1.0 - up, 0.75) * smoothstep(-0.12, 0.2, up);
	float body = width - x + n * 0.35;
	if (body < 0.06) {
		discard;
	}
	ALBEDO = mix(outer, inner, step(0.3 + up * 0.25, body)) * glow;
}
