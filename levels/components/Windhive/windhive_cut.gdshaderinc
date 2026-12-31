// Вырез перед героем для дерева и арены. Числа ставит узел occlusion_cut.gd, без него cut_strength = 0 и ничего не меняется.
// Прячется то, что ближе к камере, чем герой, и выше cut_height; враги и герой этим шейдером не рисуются.
uniform float cut_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec3 cut_hero = vec3(0.0); // Грудь героя
uniform float cut_height = 0.0; // Ниже этой высоты ничего не прячется: пол и борт под ногами
uniform float cut_whole : hint_range(0.0, 1.0) = 0.0; // 1 — прячется всё, 0 — только в круге вокруг героя
uniform float cut_radius = 0.33; // Радиус круга в долях высоты экрана
uniform float cut_softness = 0.08;
uniform float cut_near = 3.5; // Что вплотную к камере, прячется и вне круга
uniform float cut_behind = 1.0; // При cut_whole прячет и то, что над головой: на столько метров за героем
// У отдельных предметов: 0 — как все; 1 — только в круге вокруг героя (домики); 2 — только вплотную к камере (шишка и крепление)
// Номера заданы: у ствола и кроны одного дерева разные шейдеры, а места должны совпасть
instance uniform int cut_kind : hint_range(0, 2), instance_index(14) = 0;
instance uniform float cut_roof : hint_range(0.0, 1.0), instance_index(15) = 0.0; // Герой под этой крышей: прячется всё выше него (roof_cut.gd)

float cut_amount(vec3 view_pos, mat4 inv_view, mat4 view, mat4 projection) {
	// Тени и запекание света видят предмет целым
	if (cut_strength <= 0.0 || projection[3][3] > 0.5) {
		return 0.0;
	}
	vec3 hero = (view * vec4(cut_hero, 1.0)).xyz;
	float world_y = (inv_view * vec4(view_pos, 1.0)).y;
	float above = smoothstep(cut_height, cut_height + 0.7, world_y);
	float whole = cut_kind == 0 ? cut_whole : 0.0;
	float in_front = smoothstep(0.3, 1.1, view_pos.z - hero.z + cut_behind * whole);
	vec2 offset = view_pos.xy / view_pos.z - hero.xy / hero.z;
	float circle = 1.0 - smoothstep(cut_radius - cut_softness, cut_radius, length(offset) * abs(projection[1][1]) * 0.5);
	float close = 1.0 - smoothstep(cut_near - 1.5, cut_near, -view_pos.z);
	float front = in_front * max(cut_kind == 2 ? 0.0 : max(circle, whole), close);
	return cut_strength * above * max(front, cut_roof);
}

// Узор 4x4 на экране: край растворяется точками, без прозрачности и сортировки
float cut_dither(vec2 pixel) {
	const float pattern[16] = float[](0.03, 0.53, 0.16, 0.66, 0.78, 0.28, 0.91, 0.41, 0.22, 0.72, 0.09, 0.59, 0.97, 0.47, 0.84, 0.34);
	ivec2 cell = ivec2(pixel) % 4;
	return pattern[cell.y * 4 + cell.x];
}
