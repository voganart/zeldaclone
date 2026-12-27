shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

// Пунктирная обводка: штрихи медленно бегут по контуру
uniform vec4 color : source_color = vec4(0.86, 0.96, 1.0, 1.0);
uniform float width = 0.035;
uniform float dash = 0.2; // Длина штриха с пропуском, м
uniform float gap : hint_range(0.0, 1.0) = 0.45;
uniform float speed = 0.12;
instance uniform float visibility : hint_range(0.0, 1.0) = 1.0;

varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
	VERTEX += NORMAL * width;
}

void fragment() {
	float along = local_position.y + 0.7 * local_position.x + 0.7 * local_position.z;
	if (fract(along / dash - TIME * speed / dash) < gap) {
		discard;
	}
	ALBEDO = color.rgb;
	ALPHA = 0.95 * visibility;
}
