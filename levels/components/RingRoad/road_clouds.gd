@tool
extends MultiMeshInstance3D

## Море облаков под дорогой: сплюснутые шары, лежат слоем и чуть покачиваются все вместе

const PAINT := "shader_type spatial;
render_mode unshaded, shadows_disabled;
varying vec3 way;
void vertex() { way = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
void fragment() {
	float up = smoothstep(-0.2, 0.9, way.y + way.x * 0.35);
	ALBEDO = mix(vec3(0.13, 0.07, 0.27), mix(vec3(0.33, 0.2, 0.48), vec3(0.66, 0.42, 0.6), smoothstep(0.55, 0.62, up)), smoothstep(0.2, 0.27, up));
}"

@export var count := 260
@export var spread := 125.0


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var ball := SphereMesh.new()
	ball.radial_segments = 18
	ball.rings = 9
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = PAINT
	ball.material = paint
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = ball
	multimesh.instance_count = count
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in count:
		var turn := rng.randf() * TAU
		var away := sqrt(rng.randf()) * spread
		var size := rng.randf_range(9.0, 24.0)
		var place := Vector3(cos(turn) * away, rng.randf_range(-3.0, 1.0) + away * 0.05, sin(turn) * away)
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(size, size * rng.randf_range(0.35, 0.55), size)), place))
