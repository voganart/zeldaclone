extends Node3D

## Вспышка удара с воздуха. I — белая звезда и кольцо, II — бирюзовый росчерк насквозь и осколки,
## III — золотой столб, трещины по земле и двойное кольцо. Сама себя убирает.

const STAR := preload("res://vfx/shared/burst_star.gdshader")
const RING := preload("res://vfx/shared/burst_ring.gdshader")
const COLORS: Array[Color] = [Color(0.72, 0.9, 1.0), Color(0.2, 0.95, 0.85), Color(1.0, 0.72, 0.18)]
const LIFE := 1.4
const CRACKS_VFX := 2 # Трещины те же, что у удара о землю


## way — куда летел клинок, floor_y — земля под целью
static func burst(parent: Node, point: Vector3, way: Vector3, floor_y: float, tier: int) -> void:
	var fx := new()
	parent.add_child(fx)
	fx.global_position = point
	fx._build(way, floor_y, tier)


func _build(way: Vector3, floor_y: float, tier: int) -> void:
	var color := COLORS[tier - 1]
	var size := 0.9 + 0.45 * tier
	_flat(STAR, Vector3.ZERO, Basis.IDENTITY, size * 1.5, 0.28, color, true)
	var ground := Vector3(0.0, floor_y - global_position.y + 0.08, 0.0)
	var lying := Basis(Vector3.RIGHT, -PI * 0.5)
	_flat(RING, ground, lying, size * 2.4, 0.45, color, false)
	_shards(color, 6 + 9 * tier, 3.5 + tier)
	if tier >= 2:
		_streak(way, color, 3.0 + tier)
	if tier >= 3:
		_flat(RING, ground + Vector3.UP * 0.05, lying, size * 3.8, 0.7, Color.WHITE, false)
		_pillar(ground, color)
		var cracks = VfxPool.spawn_effect(CRACKS_VFX, Vector3(global_position.x, floor_y, global_position.z))
		if cracks:
			cracks.radius = 2.2
			cracks.tier = 2
	get_tree().create_timer(LIFE).timeout.connect(queue_free)


func _flat(shader: Shader, place: Vector3, turn: Basis, size: float, life: float, color: Color, to_camera: bool) -> void:
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.render_priority = 3
	paint.set_shader_parameter(&"edge_color" if to_camera else &"inner_color", color)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = paint
	var flow := ParticleProcessMaterial.new()
	flow.gravity = Vector3.ZERO
	flow.initial_velocity_min = 0.0
	flow.initial_velocity_max = 0.0
	if to_camera:
		flow.angle_max = 180.0
	var spray := _spray(quad, flow, 1, life)
	spray.local_coords = true
	if to_camera:
		spray.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD
	spray.transform = Transform3D(turn, place)


func _shards(color: Color, count: int, speed: float) -> void:
	var prism := PrismMesh.new()
	prism.size = Vector3(0.1, 0.26, 0.06)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = color.lerp(Color.WHITE, 0.35)
	prism.material = paint
	var flow := ParticleProcessMaterial.new()
	flow.direction = Vector3.UP
	flow.spread = 75.0
	flow.initial_velocity_min = speed * 0.5
	flow.initial_velocity_max = speed
	flow.gravity = Vector3(0.0, -11.0, 0.0)
	flow.angle_min = -180.0
	flow.angle_max = 180.0
	flow.angular_velocity_min = -400.0
	flow.angular_velocity_max = 400.0
	flow.scale_min = 0.5
	flow.scale_max = 1.3
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(0.6, 0.9))
	shrink.add_point(Vector2(1.0, 0.0))
	var ramp := CurveTexture.new()
	ramp.curve = shrink
	flow.scale_curve = ramp
	_spray(prism, flow, count, 0.75)


func _spray(mesh: Mesh, flow: ParticleProcessMaterial, count: int, life: float) -> GPUParticles3D:
	var spray := GPUParticles3D.new()
	spray.amount = count
	spray.lifetime = life
	spray.one_shot = true
	spray.explosiveness = 1.0
	spray.draw_pass_1 = mesh
	spray.process_material = flow
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.visibility_aabb = AABB(Vector3.ONE * -6.0, Vector3.ONE * 12.0)
	add_child(spray)
	spray.emitting = true
	return spray


# Росчерк насквозь вдоль удара
func _streak(way: Vector3, color: Color, length: float) -> void:
	var cone := _solid(0.0, 0.16, length, color.lerp(Color.WHITE, 0.5))
	cone.quaternion = Quaternion(Vector3.UP, way.normalized())
	var tween := create_tween().set_parallel()
	tween.tween_property(cone, "scale", Vector3(0.0, 1.35, 0.0), 0.3).from(Vector3(1.6, 0.7, 1.6)).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.chain().tween_callback(cone.hide)


func _pillar(ground: Vector3, color: Color) -> void:
	var glow := _solid(0.75, 0.55, 7.0, Color(color, 0.4))
	var core := _solid(0.3, 0.2, 7.0, Color(1.0, 0.97, 0.85, 0.9))
	for part: MeshInstance3D in [glow, core]:
		part.position = ground + Vector3.UP * 3.5
		var tween := create_tween()
		tween.tween_property(part, "scale", Vector3(1.0, 1.0, 1.0), 0.07).from(Vector3(0.2, 0.3, 0.2))
		tween.tween_property(part, "scale", Vector3(0.0, 1.2, 0.0), 0.38).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_callback(part.hide)
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = 7.0
	light.position = ground + Vector3.UP
	add_child(light)
	create_tween().tween_property(light, "light_energy", 0.0, 0.5).from(5.0)


func _solid(top: float, bottom: float, height: float, color: Color) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = top
	shape.bottom_radius = bottom
	shape.height = height
	shape.radial_segments = 12
	shape.rings = 1
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = color
	paint.disable_fog = true
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node
