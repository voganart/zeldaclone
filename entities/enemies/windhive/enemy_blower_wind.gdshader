shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Полосы ветра на конусе от клюва. Меш: y от −0,5 (клюв) до 0,5 (край), радиус у края 1
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.8;
uniform float lanes = 15.0; // Сколько полос по кругу
uniform float speed = 1.9; // Длин конуса в секунду
uniform float seed = 0.0;
instance uniform float power = 0.0;
instance uniform float flow = 1.0; // 1 — от клюва, -1 — к клюву

varying vec3 local;

float hash(float n) {
	return fract(sin(n * 91.7 + seed) * 4375.5);
}

void vertex() {
	local = VERTEX;
}

void fragment() {
	float along = local.y + 0.5;
	float turn = (atan(local.z, local.x) / TAU + 0.5) * lanes + along * 0.8;
	float lane = mod(floor(turn), lanes);
	float r = hash(lane);
	float travel = fract(along * 0.75 - TIME * flow * speed * (0.6 + 0.5 * r) + r * 5.0);
	float tail = flow > 0.0 ? travel : 1.0 - travel; // Острый конец впереди
	float dash = smoothstep(0.35, 0.95, tail) * (1.0 - smoothstep(0.95, 1.0, tail));
	float thin = mix(0.10, 0.30, hash(lane + 7.0)) * dash;
	float line = 1.0 - smoothstep(thin, thin + 0.05, abs(fract(turn) - 0.5));
	float ends = smoothstep(0.02, 0.15, along) * (1.0 - smoothstep(0.7, 1.0, along));
	ALBEDO = tint;
	ALPHA = line * step(0.02, dash) * ends * power * opacity;
}
