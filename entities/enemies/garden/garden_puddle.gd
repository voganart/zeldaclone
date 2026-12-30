extends Node3D

## Липкая лужа: пока герой в ней стоит, он медленнее. Перекат и прыжок из неё вытаскивают.
## Скользкая (грязь): шагом пройти можно, а кто добежал до середины — шлёпается на спину.
## Скорость героя не меняем, а придерживаем каждый такт: лужа исчезла — замедления нет

const LOOK := preload("res://entities/enemies/garden/garden_look.gd")
const POINTS := 28
const GROW_TIME := 0.18
const DRY_TIME := 0.5
const SLIP_ZONE := 0.6 ## Доля радиуса, где уже скользко
const SLIP_SPEED := 1.15 ## Во сколько раз быстрее шага надо двигаться, чтобы поскользнуться

static var _mesh: ArrayMesh

var radius := 1.4
var life := 3.0
var slow := 0.45
var color := LOOK.MUD
var slippery := false


static func spill(parent: Node, at: Vector3, puddle_radius: float, time: float, slow_factor: float, tint: Color, is_slippery: bool = false) -> void:
	var space: PhysicsDirectSpaceState3D = parent.get_viewport().find_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN * 1.5, 8 | 64))
	if hit.is_empty() or hit.normal.y < 0.7:
		return
	var puddle := new()
	puddle.radius = puddle_radius
	puddle.life = time
	puddle.slow = slow_factor
	puddle.color = tint
	puddle.slippery = is_slippery
	parent.add_child(puddle)
	var up: Vector3 = hit.normal
	var side := up.cross(Vector3.FORWARD).normalized()
	puddle.global_transform = Transform3D(Basis(side, up, side.cross(up)).rotated(up, randf() * TAU), hit.position)


func _ready() -> void:
	if not _mesh:
		_mesh = _build()
	var view := MeshInstance3D.new()
	view.mesh = _mesh
	view.material_override = LOOK.paint(color, false)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.scale = Vector3(0.1, 1.0, 0.1)
	add_child(view)
	var tween := create_tween()
	tween.tween_property(view, "scale", Vector3(radius, 1.0, radius), GROW_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(maxf(life - GROW_TIME - DRY_TIME, 0.1))
	tween.tween_callback(set_physics_process.bind(false))
	tween.tween_property(view, "scale", Vector3(0.05, 0.5, 0.05), DRY_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not player or player.is_rolling or not player.is_on_floor():
		return
	var gap := player.global_position - global_position
	var reach := Vector2(gap.x, gap.z).length()
	if absf(gap.y) > 0.7 or reach > radius:
		return
	var planar := Vector2(player.velocity.x, player.velocity.z)
	if slippery and planar.length() > player.base_speed * SLIP_SPEED:
		if reach < radius * SLIP_ZONE:
			player.slip(Vector3(planar.x, 0.0, planar.y))
		return
	planar = planar.limit_length(player.run_speed * slow)
	player.velocity.x = planar.x
	player.velocity.z = planar.y


# Выпуклая клякса радиусом 1
static func _build() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var rings := [Vector2(0.0, 0.055), Vector2(0.75, 0.05), Vector2(0.94, 0.035), Vector2(1.0, 0.0)]
	var point := func(ring: int, i: int) -> Vector3:
		var angle := TAU * i / POINTS
		var reach: float = rings[ring].x * (0.92 + 0.08 * cos(3.0 * angle + 0.6) + 0.06 * cos(5.0 * angle))
		return Vector3(sin(angle) * reach, rings[ring].y, cos(angle) * reach)
	for ring in rings.size() - 1:
		for i in POINTS:
			var a: Vector3 = point.call(ring, i)
			var b: Vector3 = point.call(ring, i + 1)
			var c: Vector3 = point.call(ring + 1, i)
			var d: Vector3 = point.call(ring + 1, i + 1)
			for corner: Vector3 in [a, d, c] if ring == 0 else [a, b, d, a, d, c]:
				tool.set_normal(Vector3(corner.x * ring * 0.15, 1.0, corner.z * ring * 0.15).normalized())
				tool.add_vertex(corner)
	return tool.commit()
