extends Node

## Удар мечом с воздуха. Зажал удар — время замедляется, цель у середины экрана светится. Отпустил — Тико
## летит в неё вниз головой и пронзает. Ступени: I убивает мелочь, II — средних, III — и тех, кто в броне или закрыт щитом.
## Кого ступень не берёт, того сильно ранит и сбивает. Боссов не убивает никогда.
## Ступени продаёт Лавка памяти (PlayerData.UPGRADES, player.set_plunge_tier). Пока не куплен, с мечом работает удар о землю.

enum Phase { OFF, AIM, DIVE, REST }
enum Grade { SMALL = 1, MEDIUM = 2, GUARDED = 3, BOSS = 9 }

const WRAP := preload("res://entities/player/yarn/yarn_wrap.gd")
const POSE := preload("res://entities/player/plunge/plunge_pose.gd")
const FX := preload("res://entities/player/plunge/plunge_fx.gd")
const MARK := preload("res://entities/player/plunge/plunge_mark.gdshader")
const VEIL := preload("res://entities/player/plunge/plunge_veil.gdshader")
const TRAIL := preload("res://entities/player/plunge/plunge_trail.gdshader")
const SND_DIVE: AudioStream = preload("res://assets/audio/sfx/combat/sword_whoosh_heavy_02.wav")
const SND_AIM: AudioStream = preload("res://assets/audio/sfx/combat/sword_whoosh_01.wav")
const ARMORED: Array[String] = ["enemy_armored_gogolaec.tscn", "enemy_acorn.tscn"]
const SMALL_HEALTH := 2.5
const KILLS := Color(0.25, 1.0, 0.85) ## Цвет подсветки: этот удар убьёт
const WOUNDS := Color(1.0, 0.5, 0.2) ## ...только ранит
const WALLS := 8 | 64 | 256
const CENTER := 0.62 # Середина тела Тико: вокруг неё он переворачивается
const AIM_ARMS := { # Направления от лица Тико, как в sword.gd
	&"upper": Vector3(0.7, 0.15, -0.7), &"fore": Vector3(-0.15, 0.45, 0.55), &"blade": Vector3(-0.12, -0.12, 1.0), &"flat": Vector3.UP,
	&"off_upper": Vector3(-0.35, -0.1, 0.95), &"off_fore": Vector3(-0.05, 0.05, 1.0), &"twist": 0.0,
}
const DIVE_ARMS := {
	&"upper": Vector3(0.25, 1.0, 0.12), &"fore": Vector3(-0.1, 1.0, 0.1), &"blade": Vector3(0.0, 1.0, 0.0), &"flat": Vector3.BACK,
	&"off_upper": Vector3(-0.75, -0.55, -0.35), &"off_fore": Vector3(-0.45, -0.35, -0.8), &"twist": 0.0,
}

@export_range(0, 3) var tier := 0 ## 0 — не куплен
@export var plunge_reach := 12.0 ## Дальность, м
@export var plunge_damage := 4.0 ## Урон тем, кого ступень не убивает
@export var plunge_cooldown := 3.0
@export var slow := 0.13 ## Скорость времени, пока целится
@export var aim_limit := 2.0 ## Дольше не висит, реальных секунд
@export var min_aim := 0.16 ## Короткое нажатие: столько видно замах
@export var lift := 13.0 ## Подскок в начале, чтобы было откуда падать
@export var dive_speed := 34.0
@export var arc := 2.4 ## Взмывает над целью на столько, чтобы упасть почти отвесно
@export_range(0.1, 1.0) var screen_reach := 0.75

var phase := Phase.OFF
var target: Node3D

var _wait := 0.0
var _aim_real := 0.0
var _phase_time := 0.0
var _way := Vector3.DOWN
var _pitch := 0.0
var _from := Vector3.ZERO
var _top := 0.0
var _part := 0.0 # Доля дуги к цели
var _rest_from := 0.0
var _pose: SkeletonModifier3D
var _veil: ColorRect
var _trail: MeshInstance3D
var _lit: Dictionary[GeometryInstance3D, Material] = {}
var _mark := ShaderMaterial.new()

@onready var _player := get_node("../..") as Player
@onready var _body: Node3D = _player.get_node(^"character")


func _ready() -> void:
	_mark.shader = MARK
	_pose = POSE.new()
	_pose.active = false
	_player.get_node(^"character/root/Skeleton3D").add_child.call_deferred(_pose)
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	_veil = ColorRect.new()
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.material = ShaderMaterial.new()
	_veil.material.shader = VEIL
	_veil.visible = false
	layer.add_child(_veil)
	_trail = MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 1.0
	cone.bottom_radius = 0.25
	cone.height = 1.0
	cone.cap_top = false
	cone.cap_bottom = false
	_trail.mesh = cone
	_trail.material_override = ShaderMaterial.new()
	_trail.material_override.shader = TRAIL
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.visible = false
	add_child(_trail)


## Меч в руке и удар открыт: с воздуха работает он, а не удар о землю
func is_ready_weapon() -> bool:
	return tier > 0 and _player.sword.is_equipped()


func get_wait() -> float:
	return _wait


func can_plunge() -> bool:
	return is_ready_weapon() and phase == Phase.OFF and _wait <= 0.0 and not _player.is_on_floor()


# ----------------------------------------------------------------------------
# Кого берёт удар
# ----------------------------------------------------------------------------
static func grade_of(enemy: Node) -> Grade:
	if not enemy is Enemy or "phase" in enemy:
		return Grade.BOSS
	if enemy.scene_file_path.get_file() in ARMORED and (not enemy.has_method(&"armor_left") or enemy.armor_left() > 0):
		return Grade.GUARDED
	if enemy.state_machine.current_state.name == &"Guard":
		return Grade.GUARDED
	return Grade.SMALL if enemy.health_component.max_health <= SMALL_HEALTH else Grade.MEDIUM


func kills(enemy: Node) -> bool:
	return grade_of(enemy) <= tier


static func _point_of(enemy: Node3D) -> Vector3:
	return WRAP.middle(enemy)


static func _is_alive(enemy: Node) -> bool:
	return is_instance_valid(enemy) and not (enemy.has_method(&"is_dead") and enemy.is_dead()) and not (enemy is Enemy and enemy.pending_death)


func _find_target() -> Node3D:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return null
	var half := get_viewport().get_visible_rect().size * 0.5
	var chest := _player.global_position + Vector3.UP * CENTER
	var space := _player.get_world_3d().direct_space_state
	var best: Node3D = null
	var best_score := INF
	for enemy: Node3D in get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES):
		if not _is_alive(enemy):
			continue
		var point := _point_of(enemy)
		var distance := chest.distance_to(point)
		if distance > plunge_reach or camera.is_position_behind(point):
			continue
		var off := ((camera.unproject_position(point) - half) / half.y).length()
		if off > screen_reach * half.x / half.y:
			continue
		var score := off + distance / plunge_reach * 0.3 - (0.12 if enemy == target else 0.0)
		if score < best_score and space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, point, WALLS)).is_empty():
			best = enemy
			best_score = score
	return best


# ----------------------------------------------------------------------------
# Ход удара: зовёт состояние Plunge
# ----------------------------------------------------------------------------
func start() -> void:
	phase = Phase.AIM
	_aim_real = 0.0
	_phase_time = 0.0
	_pitch = 0.0
	target = null
	_player.velocity = Vector3.ZERO
	_player.sword.hold_pose(AIM_ARMS)
	_pose.kind = POSE.Kind.AIM
	_pose.active = true
	_veil.visible = true
	if GameManager.active_tween:
		GameManager.active_tween.kill()
	AudioManager.play_sfx_3d(SND_AIM, _player.global_position + Vector3.UP, true, -8.0)


func _process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	var real := minf(delta / maxf(Engine.time_scale, 0.01), 0.05)
	var aiming := phase == Phase.AIM
	_pose.weight = move_toward(_pose.weight, 1.0 if aiming or phase == Phase.DIVE else 0.0, real / 0.12)
	if phase == Phase.OFF and _pose.weight <= 0.0:
		_pose.active = false
	var veil: float = _veil.material.get_shader_parameter(&"power") if _veil.material.get_shader_parameter(&"power") else 0.0
	veil = move_toward(veil, 1.0 if aiming else 0.0, real / 0.18)
	_veil.material.set_shader_parameter(&"power", veil)
	_veil.visible = veil > 0.0
	if not aiming or get_tree().paused:
		return
	_aim_real += real
	Engine.time_scale = move_toward(Engine.time_scale, slow * GameManager.base_time_scale, real * 7.0)
	_light_up(_find_target())
	_mark.set_shader_parameter(&"power", 0.8 + 0.2 * sin(_aim_real * 14.0))
	var held := Input.is_action_pressed("first_attack") and not DebugTools.is_gameplay_input_blocked()
	if _aim_real >= min_aim and (not held or _aim_real >= aim_limit):
		_dive()


func physics_step(delta: float) -> void:
	_phase_time += delta
	match phase:
		Phase.AIM:
			_player.velocity = Vector3.UP * lift * maxf(1.0 - _phase_time / 0.14, 0.0)
			_face(target.global_position - _player.global_position if target else _player.global_basis.z, 0.5)
			_tilt(lerpf(_pitch, deg_to_rad(-8.0), 0.4))
		Phase.DIVE:
			_fly(delta)
		Phase.REST: # Кувыркается дальше и встаёт на ноги
			var part := clampf(_phase_time / 0.32, 0.0, 1.0)
			_player.apply_gravity(delta)
			_tilt(lerpf(_rest_from, TAU, smoothstep(0.0, 1.0, part)))
			if part >= 1.0:
				stop()


func _dive() -> void:
	phase = Phase.DIVE
	_phase_time = 0.0
	Engine.time_scale = GameManager.base_time_scale
	_player.is_invincible = true
	_player.set_collision_mask_value(3, false)
	_player.sword.hold_pose(DIVE_ARMS)
	_pose.kind = POSE.Kind.DIVE
	var forward := _player.global_basis.z.slide(Vector3.UP).normalized()
	_way = (forward * 0.55 + Vector3.DOWN).normalized()
	_from = _player.global_position + Vector3.UP * CENTER
	_part = 0.0
	_top = maxf(_from.y, _point_of(target).y + 1.0) + arc if target else 0.0
	_trail.visible = true
	_trail.material_override.set_shader_parameter(&"color", FX.COLORS[tier - 1])
	_trail.material_override.set_shader_parameter(&"power", 1.0)
	_player.input_handler.check_attack()
	AudioManager.play_sfx_3d(SND_DIVE, _player.global_position + Vector3.UP, true, 0.0)


func _fly(delta: float) -> void:
	var chest := _player.global_position + Vector3.UP * CENTER
	if target and not _is_alive(target):
		_clear_light()
		target = null
	if target:
		var end := _point_of(target)
		if chest.distance_to(end) < dive_speed * delta + 0.95:
			_pierce()
			return
		# Дуга: вбок и вверх, потом вниз. Цель может отойти, конец дуги идёт за ней
		var bend := Vector3(lerpf(_from.x, end.x, 0.8), _top, lerpf(_from.z, end.z, 0.8))
		var length := maxf(_from.distance_to(bend) + bend.distance_to(end), 1.0)
		_part = minf(_part + dive_speed * delta / length, 1.0)
		var next := _from.lerp(bend, _part).lerp(bend.lerp(end, _part), _part)
		_way = (bend - _from).lerp(end - bend, _part).normalized()
		_player.velocity = (next - chest) / delta
	else:
		_player.velocity = _way * dive_speed
	_face(_way, 0.8)
	# Макушка смотрит туда, куда летит
	_tilt(lerpf(_pitch, atan2(_way.slide(Vector3.UP).length(), _way.y), minf(delta * 30.0, 1.0)))
	var tail := 1.6 + 0.8 * tier
	var wide := 0.45 + 0.15 * tier
	_trail.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, -_way)).scaled_local(Vector3(wide, tail, wide)), chest - _way * tail * 0.45)
	if _phase_time > 0.03 and (_player.is_on_floor() or not target and _player.is_on_wall()) or _phase_time > 0.9:
		_land()


func _pierce() -> void:
	var enemy := target
	var point := _point_of(enemy)
	var deadly := kills(enemy)
	var push := _way.slide(Vector3.UP).normalized() * 5.0
	_clear_light()
	if deadly:
		_kill(enemy, push)
	else:
		enemy.take_damage(plunge_damage, push, true)
	FX.burst(_player.get_parent(), point, _way, _floor_under(point), tier)
	GameEvents.camera_shake_requested.emit(0.25 + 0.2 * tier, 0.2)
	GameManager.hit_stop_smooth(0.05, 0.06 + 0.035 * tier, 0.0, 0.12)
	_rest(-_way.slide(Vector3.UP) * 3.0 + Vector3.UP * 6.0)


# Броня и щит отводят обычный урон сами, поэтому добиваем до конца
func _kill(enemy: Enemy, push: Vector3) -> void:
	enemy.take_damage(999.0, push, true)
	if _is_alive(enemy):
		enemy.state_machine.change_state(GameConstants.STATE_CHASE)
		enemy.take_damage(999.0, push, true)


func _floor_under(point: Vector3) -> float:
	var hit := _player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(point, point + Vector3.DOWN * 6.0, WALLS))
	return point.y - 0.6 if hit.is_empty() else hit.position.y


# Никого не задел: меч в землю. Печати под ударом просыпаются, как от удара о землю
func _land() -> void:
	var tip := _player.global_position
	VfxPool.spawn_effect(5, tip)
	GameEvents.camera_shake_requested.emit(0.25, 0.15)
	if _player.is_on_floor() and _player.ground_slam_ability.is_unlocked:
		for seal in get_tree().get_nodes_in_group("slam_seals"):
			if tip.distance_to(seal.global_position) < seal.radius:
				seal.on_ground_slam()
		_player.ground_slam_ability._break_objects_below()
	_rest(Vector3.UP * 3.5)


func _rest(push: Vector3) -> void:
	phase = Phase.REST
	_phase_time = 0.0
	_rest_from = _pitch
	_wait = plunge_cooldown
	_player.velocity = push
	_trail.visible = false
	_player.sword.release_pose()


## Конец удара, в том числе прерванного: время, тело и столкновения как были
func stop() -> void:
	if phase == Phase.OFF:
		return
	if phase == Phase.AIM:
		Engine.time_scale = GameManager.base_time_scale
	phase = Phase.OFF
	_clear_light()
	target = null
	_trail.visible = false
	_player.sword.release_pose()
	_player.is_invincible = false
	_player.set_collision_mask_value(3, true)
	_body.transform = Transform3D.IDENTITY
	_body.reset_physics_interpolation()


func _exit_tree() -> void:
	stop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and phase == Phase.AIM:
		Engine.time_scale = GameManager.base_time_scale # Меню не должно ползти


func _face(way: Vector3, weight: float) -> void:
	if way.slide(Vector3.UP).length() > 0.05:
		_player.rotation.y = lerp_angle(_player.rotation.y, atan2(way.x, way.z), weight)


func _tilt(angle: float) -> void:
	_pitch = angle
	var turn := Basis(Vector3.RIGHT, angle)
	var center := Vector3.UP * CENTER
	_body.transform = Transform3D(turn, center - turn * center)


# ----------------------------------------------------------------------------
# Подсветка
# ----------------------------------------------------------------------------
func _light_up(enemy: Node3D) -> void:
	if enemy:
		_mark.set_shader_parameter(&"color", KILLS if kills(enemy) else WOUNDS)
	if enemy == target:
		return
	_clear_light()
	target = enemy
	if not enemy:
		return
	for mesh: MeshInstance3D in enemy.find_children("*", "MeshInstance3D", true, false):
		if mesh.is_visible_in_tree() and not mesh.name.contains("Outline"):
			_lit[mesh] = mesh.material_overlay
			mesh.material_overlay = _mark


func _clear_light() -> void:
	for mesh in _lit:
		if is_instance_valid(mesh):
			mesh.material_overlay = _lit[mesh]
	_lit.clear()
