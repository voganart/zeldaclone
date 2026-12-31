shader_type spatial;

// Сетка блокинга (block_grid.gdshader) с вырезом перед героем
#include "res://levels/components/Windhive/windhive_cut.gdshaderinc"
uniform vec4 color : source_color = vec4(0.7, 0.68, 0.75, 1.0);
uniform float glow = 0.0;
varying vec3 spot;
varying vec3 side;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	side = abs((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float lines(vec2 at, float gap, float width) {
	vec2 away = abs(fract(at / gap + 0.5) - 0.5) * gap;
	vec2 soft = fwidth(at) + 0.0001;
	vec2 line = 1.0 - smoothstep(vec2(width), vec2(width) + soft, away);
	return max(line.x, line.y) * clamp(0.1 * gap / max(soft.x, soft.y), 0.0, 1.0);
}

void fragment() {
	if (cut_amount(VERTEX, INV_VIEW_MATRIX, VIEW_MATRIX, PROJECTION_MATRIX) > cut_dither(FRAGCOORD.xy)) {
		discard;
	}
	vec2 at = side.y > 0.6 ? spot.xz : (side.x > side.z ? spot.zy : spot.xy);
	float grid = max(lines(at, 1.0, 0.012) * 0.35, lines(at, 5.0, 0.03) * 0.8);
	vec3 paint = side.y > 0.6 ? color.rgb : color.rgb * 0.72;
	ALBEDO = mix(paint, paint * 0.55, grid);
	EMISSION = color.rgb * glow;
	ROUGHNESS = 0.95;
}
