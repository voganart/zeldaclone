shader_type spatial;

// Вырезанная в камне руна. UV.x - очередь зажигания (0..1), UV.y - поперёк канавки.
uniform vec3 color : source_color = vec3(0.1, 0.85, 1.0);
uniform vec3 hot_color : source_color = vec3(0.8, 1.0, 1.0);
uniform vec3 groove_color : source_color = vec3(0.13, 0.16, 0.21);
uniform vec3 lip_color : source_color = vec3(0.9, 0.88, 0.82);
uniform float energy = 2.6;

instance uniform float power : instance_index(0) = 0.0; // Яркость зажжённых рун
instance uniform float fill : instance_index(1) = 1.0; // Докуда по очереди зажжены
instance uniform float wave : instance_index(2) = -1.0; // Где сейчас бегущая вспышка

void fragment() {
	float side = UV.y * 2.0 - 1.0;
	float edge = abs(side);
	float lit = power * smoothstep(UV.x - 0.02, UV.x + 0.05, fill * 1.07);
	float gap = (UV.x - wave) * 9.0;
	float spark = exp(-gap * gap);
	float core = 1.0 - smoothstep(0.46, 0.6, edge);
	float hot = 1.0 - smoothstep(0.05, 0.38, edge);
	float glow = lit + spark * 1.5;

	// Одна стенка канавки в тени, другая ловит свет
	vec3 wall = mix(groove_color, lip_color, smoothstep(0.7, 1.0, side) * 0.35);
	ALBEDO = mix(wall, groove_color, core);
	EMISSION = mix(color, hot_color, hot * 0.35 * clamp(glow, 0.0, 1.5)) * core * glow * energy;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
