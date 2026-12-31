extends SkeletonModifier3D

## Фонарь Тико: висит на поясе справа, по кнопке `lantern` переходит в руку и светит.
## Удар, кувырок, рывок, боль и ролики сами возвращают его на пояс; достать снова — той же кнопкой.
## Духам светит в лицо: см. shine() в night_spirit.gd.

signal lit_changed(lit: bool)

const SMOOTH_OUTLINE := preload("res://common/utils/smooth_outline.gd")
const ACTION := &"lantern"
const ABILITY := &"lantern"
const TEST_LEVELS := "res://levels/test_level/"
const SPIRITS := &"night_spirits"
const CALM_STATES: Array[StringName] = [&"Move", &"Air", &"Crouch"] ## В остальных руки заняты
const LATCH := preload("res://assets/audio/sfx/ui/ui_click.wav")
const WALLS := 8 | 64 | 256
const LIT_FROM := 0.75 ## С какой доли движения фонарь горит

# Пальцы в кулаке: повороты костей из ударов Тико, сжатые сильнее
const FIST: Dictionary[String, Quaternion] = {
	"middle1.r": Quaternion(-0.6, 0.03, 0.0, 0.8),
	"middle2.r": Quaternion(-0.64, 0.05, 0.0, 0.767),
	"middle3.r": Quaternion(-0.55, 0.0, 0.0, 0.835),
	"thumb1.r": Quaternion(-0.0910, -0.7974, 0.4363, 0.4068),
	"thumb2.r": Quaternion(-0.2874, 0.1277, 0.2139, 0.9249),
	"thumb3.r": Quaternion(-0.3025, 0.0435, 0.2689, 0.9134),
}

@export var player: Player
@export var draw_time := 0.32
@export var stow_time := 0.24
@export var break_time := 0.1 ## Рука нужна срочно
@export var press_memory := 0.4 ## Нажали в конце удара — достанет сразу после него

@export_group("Pose")
@export var belt_offset := Vector3(-0.245, 0.135, 0.12) ## Крючок на поясе, от таза
@export var grip_offset := Vector3(0.0, 0.055, 0.0) ## Ладонь, вдоль кисти
@export var reach_upper := Vector3(0.45, -0.85, 0.1) ## К поясу: плечо (в сторону, вверх, вперёд)
@export var reach_fore := Vector3(-0.35, -0.75, 0.55)
@export var hold_upper := Vector3(0.45, -0.55, 0.7) ## Держит перед собой
@export var hold_fore := Vector3(0.28, 0.4, 0.88)
@export var hand_turn := 35.0 ## Кисть повёрнута внутрь, градусы
@export var hand_bend := 40.0 ## Кисть опущена от предплечья, градусы

@export_group("Light")
@export var light_energy := 1.6
@export var beam_energy := 6.0
@export var reach := 3.8 ## Отсюда свет останавливает духа
@export var reach_keep := 0.9 ## Уже остановленного держит чуть дальше
@export_range(0.0, 90.0) var half_angle := 32.0

var is_lit := false

var _wanted := false
var _hand := 0.0 # 0 — на поясе, 1 — поднят в руке
var _arm := 0.0 # Насколько рука слушается фонаря
var _press := 0.0
var _swing := Vector2.ZERO # Качается на ходу: вперёд-назад и вбок
var _swing_speed := Vector2.ZERO
var _last_velocity := Vector3.ZERO
var _glass: StandardMaterial3D

@onready var _model: Node3D = $Model
@onready var _light: OmniLight3D = $Model/Light
@onready var _beam: SpotLight3D = $Beam


func _ready() -> void:
	_glass = $Model/Lantern.get_surface_override_material(1)
	SMOOTH_OUTLINE.apply($Model/Lantern)
	get_skeleton().skeleton_updated.connect(_place)
	PlayerData.ability_state_changed.connect(func(id: StringName, _on: bool) -> void: if id == ABILITY: _refresh())
	_refresh()


func is_unlocked() -> bool:
	if PlayerData.is_ability_unlocked(ABILITY):
		return true
	if not is_inside_tree(): # Уровень как раз сменяется
		return false
	var level := get_tree().current_scene # На полигоне фонарь есть всегда
	return level != null and level.scene_file_path.begins_with(TEST_LEVELS)


## В руке или на пути к ней
func is_out() -> bool:
	return _wanted or _hand > 0.0


## Убрать на пояс
func stow() -> void:
	_wanted = false


func _refresh() -> void:
	var unlocked := is_unlocked()
	_model.visible = unlocked
	active = unlocked
	if not unlocked:
		_wanted = false


func _physics_process(delta: float) -> void:
	if _model.visible != is_unlocked():
		_refresh()
	if not _model.visible:
		return
	_press -= delta
	var free := player.input_handler.input_enabled and not DebugTools.is_gameplay_input_blocked()
	if free and Input.is_action_just_pressed(ACTION):
		_press = press_memory
	var can_hold := _can_hold()
	if not can_hold or not player.input_handler.input_enabled:
		_wanted = false
	elif _press > 0.0:
		_press = 0.0
		_wanted = not _wanted
		AudioManager.play_sfx_3d(LATCH, player.global_position + Vector3.UP * 0.6, true, -12.0)
	_hand = move_toward(_hand, 1.0 if _wanted else 0.0, delta / (draw_time if _wanted else stow_time if can_hold else break_time))
	# Удару рука нужна сразу: фонарь догонит пояс сам
	_arm = move_toward(_arm, 1.0 if can_hold and _hand > 0.0 else 0.0, delta / (0.12 if can_hold else 0.06))
	var lit := _wanted and _hand >= LIT_FROM
	if lit != is_lit:
		is_lit = lit
		lit_changed.emit(lit)
	_sway(delta)
	if is_lit:
		_shine(delta)


func _can_hold() -> bool:
	return (
		player.state_machine.current_state.name in CALM_STATES
		and not player.is_knockbacked and not player.interaction_cast.is_active
		and not player.is_in_water and not player.is_respawning
	)


func _process(delta: float) -> void:
	var glow := smoothstep(0.5, 1.0, _hand)
	var flicker := 1.0 + sin(Time.get_ticks_msec() * 0.011) * 0.04 + sin(Time.get_ticks_msec() * 0.027) * 0.03
	var weight := 1.0 - exp(-14.0 * delta)
	_light.light_energy = lerpf(_light.light_energy, light_energy * glow * flicker, weight)
	_beam.light_energy = lerpf(_beam.light_energy, beam_energy * glow * flicker, weight)
	_light.visible = _light.light_energy > 0.02
	_beam.visible = _light.visible
	_glass.emission_energy_multiplier = lerpf(0.12, 2.6 * flicker, glow)


# Маятник на пружине: отстаёт, когда Тико разгоняется
func _sway(delta: float) -> void:
	var push := player.global_basis.inverse() * (player.velocity - _last_velocity) / maxf(delta, 0.001)
	_last_velocity = player.velocity
	var pull := Vector2(push.z, push.x).limit_length(25.0) * 0.9
	_swing_speed += (-_swing * 90.0 - _swing_speed * 7.0 + pull) * delta
	_swing = (_swing + _swing_speed * delta).limit_length(0.6)


func _shine(delta: float) -> void:
	var from := player.global_position + Vector3.UP * 0.8
	var forward := Vector3(player.global_basis.z.x, 0.0, player.global_basis.z.z).normalized()
	for spirit: Node3D in get_tree().get_nodes_in_group(SPIRITS):
		var offset := spirit.global_position + Vector3.UP - from
		var flat := Vector3(offset.x, 0.0, offset.z)
		var limit := reach + (reach_keep if spirit.is_cowering() else 0.0)
		if flat.length() > limit or absf(offset.y) > 3.0:
			continue
		if flat.length() > 0.6 and rad_to_deg(forward.angle_to(flat)) > half_angle:
			continue
		var query := PhysicsRayQueryParameters3D.create(from, spirit.global_position + Vector3.UP, WALLS)
		if player.get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			spirit.shine(player.global_position, delta)


# Рука: сначала к поясу, потом с фонарём вперёд
func _process_modification() -> void:
	var skeleton := get_skeleton()
	if not skeleton or _arm <= 0.0:
		return
	var weight := smoothstep(0.0, 1.0, _arm) * smoothstep(0.0, 0.35, _hand)
	var raise := smoothstep(0.35, 1.0, _hand)
	var mirror := Vector3(-1.0, 1.0, 1.0) # Правая
	var arm := skeleton.find_bone("arm_stretch.r")
	var elbow := skeleton.find_bone("forearm_stretch.r")
	var hand := skeleton.find_bone("hand.r")
	CrouchPose.turn(skeleton, arm, elbow, (reach_upper.lerp(hold_upper, raise) * mirror).normalized(), weight)
	CrouchPose.turn(skeleton, elbow, hand, (reach_fore.lerp(hold_fore, raise) * mirror).normalized(), weight)
	var pose := skeleton.get_bone_global_pose(hand)
	var along := (pose.origin - skeleton.get_bone_global_pose(elbow).origin).normalized()
	var side := along.cross(Vector3.UP).normalized()
	pose.basis = Basis(side, -deg_to_rad(hand_bend) * raise * weight) * Basis(along, deg_to_rad(hand_turn) * raise * weight) * pose.basis
	skeleton.set_bone_global_pose(hand, pose)
	for finger: String in FIST:
		var bone := skeleton.find_bone(finger)
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(FIST[finger].normalized(), weight))


# После всех модификаторов: кости уже там, где их увидят
func _place() -> void:
	if not _model.visible:
		return
	var skeleton := get_skeleton()
	var hips := skeleton.get_bone_global_pose(skeleton.find_bone("root.x"))
	var hand := skeleton.get_bone_global_pose(skeleton.find_bone("hand.r"))
	var belt := Transform3D(hips.basis.orthonormalized() * Basis.from_euler(Vector3(_swing.x * 0.4, 0.35, -0.12 + _swing.y * 0.4)), hips * belt_offset)
	var grip := Transform3D(Basis.from_euler(Vector3(_swing.x, 0.0, _swing.y)), hand.origin + hand.basis.orthonormalized() * grip_offset)
	_model.transform = belt.interpolate_with(grip, smoothstep(0.3, 0.5, _hand))
	_beam.position = grip.origin
