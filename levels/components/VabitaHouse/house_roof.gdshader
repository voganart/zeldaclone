shader_type spatial;

// Доски, мох и листья крыши: цвет лежит в вершинах. Тает той же сеткой, что и листва деревьев.
instance uniform float dither_opacity : hint_range(0.0, 1.0) = 1.0;

const float dither_matrix[16] = float[](
	0.0625, 0.5625, 0.1875, 0.6875,
	0.8125, 0.3125, 0.9375, 0.4375,
	0.2500, 0.7500, 0.1250, 0.6250,
	1.0000, 0.5000, 0.8750, 0.3750
);

void fragment() {
	int cell = int(FRAGCOORD.x) % 4 + int(FRAGCOORD.y) % 4 * 4;
	if (dither_opacity < 0.99 && dither_opacity < dither_matrix[cell]) {
		discard;
	}
	vec3 color = COLOR.rgb;
	ALBEDO = mix(pow((color + vec3(0.055)) / 1.055, vec3(2.4)), color / 12.92, lessThan(color, vec3(0.04045)));
	ROUGHNESS = 0.8;
	RIM = 0.25;
	RIM_TINT = 0.5;
}
