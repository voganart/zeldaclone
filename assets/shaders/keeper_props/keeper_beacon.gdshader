shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

// Мягкий столб света: квад, повёрнутый к камере вокруг вертикали.
// Рельеф его закрывает, верх и низ растворяются.
uniform float streaks : hint_range(0.0, 1.0) = 0.35;
uniform float solidity : hint_range(0.0, 1.0) = 0.45; // Насколько столб закрывает фон (0 - чистое сложение)
uniform float near_fade = 18.0; // Вблизи столб гаснет, чтобы не слепить

instance uniform vec4 tint : source_color, instance_index(3) = vec4(0.25, 0.9, 1.0, 1.0);
instance uniform float strength : instance_index(4) = 1.0;

varying float cam_dist;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 to_cam = CAMERA_POSITION_WORLD - origin;
	to_cam.y = 0.0;
	cam_dist = length(to_cam);
	to_cam /= max(cam_dist, 0.001);
	vec3 side = vec3(to_cam.z, 0.0, -to_cam.x);
	float width = length(MODEL_MATRIX[0].xyz);
	float height = length(MODEL_MATRIX[1].xyz);
	// Издали столб не тоньше пары пикселей
	width *= max(1.0, cam_dist / 70.0);
	vec3 world = origin + side * VERTEX.x * width + vec3(0.0, VERTEX.y * height, 0.0);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
}

void fragment() {
	// clamp обязателен: на кромке UV чуть выходит за 0..1, pow() от минуса даёт NaN и вспышку в glow
	float x = clamp(abs(UV.x * 2.0 - 1.0), 0.0, 1.0);
	float y = clamp(1.0 - UV.y, 0.0, 1.0);
	float soft = pow(1.0 - x, 2.0) * (1.0 + x);
	float core = pow(max(1.0 - x * 2.6, 0.0), 1.5);
	float lines = 0.5 + 0.5 * sin(UV.x * 23.0 + 1.7 * sin(y * 5.0 - TIME * 0.7));
	float drift = 0.5 + 0.5 * sin(y * 26.0 - TIME * 2.4 + UV.x * 5.0);

	float a = soft * mix(1.0, lines * (0.5 + 0.5 * drift), streaks) + core * 0.35;
	a *= pow(1.0 - y, 1.6) * smoothstep(0.0, 0.06, y);
	a *= tint.a * strength * mix(0.22, 1.0, smoothstep(2.0, near_fade, cam_dist));

	ALBEDO = mix(tint.rgb, vec3(1.0), core * 0.45) * a;
	ALPHA = clamp(a * solidity, 0.0, 1.0);
}
