shader_type canvas_item;

// Белые картинки кнопок — чернилами страницы. Красные метки (какая кнопка мыши, куда стик) остаются.

uniform vec4 ink : source_color = vec4(0.11, 0.125, 0.25, 1.0);

void fragment() {
	vec3 paint = texture(TEXTURE, UV).rgb;
	float white = smoothstep(0.4, 0.8, min(paint.r, min(paint.g, paint.b)));
	COLOR.rgb = mix(paint, ink.rgb, white);
}
