extends Node3D

## Трещина от удара молотом сверху: бежит вперёд по земле, бьёт каждого на пути один раз и сбивает щиты.
## Кончается у стены и у края. Ставит её ground_slam_ability.gd.

const STEP := 0.9
const SPEED := 22.0
const WIDTH := 1.0
const FADE := 0.7
const VFX_STONES := 12
const HOT := Color(1.0, 0.72, 0.2)

var _hero: Player
var _way := Vector3.FORWARD
var _left := 0.0
var _damage := 2.0
var _struck: Array[Node3D] = []
var _spot := Vector3.ZERO
var _wait := 0.0
var _count := 0
var _paint := StandardMaterial3D.new()


static func launch(hero: Player, length: float, damage: float, ahead: float, struck: Array[Node3D]) -> void:
	var crack: Node3D = new()
	crack._hero = hero
	crack._way = hero.global_basis.z.slide(Vector3.UP).normalized()
	crack._left = length
	crack._damage = damage
	crack._struck = struck
	crack._spot = hero.global_position + crack._way * ahead
	hero.get_parent().add_child(crack)


func _ready() -> void:
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_paint.albedo_color = HOT


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = STEP / SPEED
	if _left <= 0.0 or not _advance():
		set_physics_process(false)
		var tween := create_tween()
		tween.tween_property(_paint, "albedo_color:a", 0.0, FADE)
		tween.tween_callback(queue_free)


func _advance() -> bool:
	var space := get_world_3d().direct_space_state
	var next := _spot + _way * STEP
	var up := Vector3.UP * 0.6
	if space.intersect_ray(PhysicsRayQueryParameters3D.create(_spot + up, next + up, CombatComponent.ARC_WALLS)):
		return false
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(next + up, next - up * 1.6, CombatComponent.ARC_WALLS))
	if not floor_hit:
		return false
	next = floor_hit.position
	_draw(_spot, next)
	_strike(next)
	if _count % 2 == 0:
		VfxPool.spawn_effect(VFX_STONES, next)
	_count += 1
	_spot = next
	_left -= STEP
	return true


# Зубчатая полоса, к концу тоньше
func _draw(from: Vector3, to: Vector3) -> void:
	var side := _way.cross(Vector3.UP)
	var lift := Vector3.UP * 0.05
	var wide := 0.1 + 0.05 * _left
	var bend := side * randf_range(0.12, 0.3) * (1.0 if _count % 2 == 0 else -1.0)
	var middle := from.lerp(to, 0.5) + bend + lift
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner: Vector3 in [from + lift, middle - side * wide, middle + side * wide, to + lift, middle - side * wide, middle + side * wide]:
		tool.add_vertex(corner)
	var view := MeshInstance3D.new()
	view.mesh = tool.commit()
	view.material_override = _paint
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.top_level = true
	add_child(view)


func _strike(place: Vector3) -> void:
	var ball := SphereShape3D.new()
	ball.radius = WIDTH
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.transform.origin = place + Vector3.UP * 0.6
	query.collision_mask = _hero.combat_component.punch_hand_r.collision_mask | BreakableGlass.LAYER
	query.exclude = [_hero.get_rid()]
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 24):
		var body := hit.collider as Node3D
		if body and body not in _struck and body.has_method(&"take_damage"):
			_struck.append(body)
			body.take_damage(_damage, _way * 4.0 + Vector3.UP * 4.0, true)
