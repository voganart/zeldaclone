extends SkeletonModifier3D

## Меч Тико. Висит за спиной, кнопка `swap_weapon` меняет кулаки на меч. Бьёт дугой сразу всех перед собой.
## Взмахи — анимации slash_1..3 в узле Swings: ключи позы рук и клинка можно двигать в редакторе.
## Направления — от лица Тико: x вправо, y вверх, z вперёд.

const SMOOTH_OUTLINE := preload("res://common/utils/smooth_outline.gd")
const ACTION := &"swap_weapon"
const ABILITY := &"sword"
const CALM_STATES: Array[StringName] = [&"Move", &"Air", &"Crouch"]
const CUTTABLE := &"cuttable" ## Заросли: режет только меч
const WHOOSH: Array[AudioStream] = [
	preload("res://assets/audio/sfx/combat/sword_whoosh_01.wav"),
	preload("res://assets/audio/sfx/combat/sword_whoosh_02.wav"),
	preload("res://assets/audio/sfx/combat/sword_whoosh_03.wav"),
	preload("res://assets/audio/sfx/combat/sword_whoosh_04.wav"),
]
const WHOOSH_HEAVY: Array[AudioStream] = [
	preload("res://assets/audio/sfx/combat/sword_whoosh_heavy_01.wav"),
	preload("res://assets/audio/sfx/combat/sword_whoosh_heavy_02.wav"),
]
# Времена — в секундах взмаха, как в player_attack.gd. hit — клинок проходит перед Тико
const STEPS: Array[Dictionary] = [
	{ "anim": GameConstants.ANIM_PLAYER_ATTACK_1, "hit": 0.15, "recover": 0.32, "speed": 0.92, "lunge": 0.8, "angle": 75.0, "reach": 2.1 },
	{ "anim": GameConstants.ANIM_PLAYER_ATTACK_2, "hit": 0.13, "recover": 0.3, "speed": 0.82, "lunge": 1.26, "angle": 75.0, "reach": 2.1 },
	{ "anim": GameConstants.ANIM_PLAYER_ATTACK_3, "hit": 0.27, "recover": 0.44, "speed": 0.82, "lunge": 2.12, "angle": 55.0, "reach": 2.5 },
]
const HIT_WINDOW := 0.08 ## Сколько клинок ещё задевает тех, кто влетел в дугу

@export var player: Player
@export var hold_time := 2.2 ## Столько меч в руке после удара, потом за спину
@export var draw_time := 0.2
@export var press_memory := 0.4 ## Нажали в конце удара — сменит сразу после него

@export_group("Rest")
@export var back_offset := Vector3(0.24, 0.24, -0.36) ## Рукоять за плечом, от груди
@export var back_blade := Vector3(-0.62, -0.78, -0.17)
@export var grip_offset := 0.05 ## Ладонь, вдоль кисти
@export var hold_blade := Vector3(-0.97, 0.12, 0.2) ## Клинок в опущенной руке, в осях кисти

@export_group("Swing")
@export var upper := Vector3(0.5, -0.85, 0.15) ## Правое плечо
@export var fore := Vector3(0.1, -0.5, 0.8)
@export var blade := Vector3(0.2, 0.5, 0.8)
@export var flat := Vector3.UP ## Куда смотрит плоскость клинка
@export var off_upper := Vector3(-0.5, -0.75, -0.2) ## Левое плечо
@export var off_fore := Vector3(-0.35, -0.5, 0.7)
@export var twist := 0.0 ## Поворот груди, градусы: плюс — вправо

var _hand := 0.0 # 0 — за спиной, 1 — в руке
var _hold := 0.0
var _press := 0.0
var _swing := 0.0 # Насколько руки слушаются взмаха
var _swinging := false

@onready var _model: Node3D = $Model
@onready var _swings: AnimationPlayer = $Swings
@onready var _trail: Node3D = $Model/Trail


func _ready() -> void:
	SMOOTH_OUTLINE.apply($Model/Mesh)
	get_skeleton().skeleton_updated.connect(_place)
	PlayerData.ability_unlocked.connect(func(id: StringName) -> void: if id == ABILITY: _equip(true))
	PlayerData.ability_state_changed.connect(func(id: StringName, _on: bool) -> void: if id == ABILITY: _refresh())
	_refresh()


func is_equipped() -> bool:
	return PlayerData.sword_equipped and PlayerData.is_ability_unlocked(ABILITY)


## Начать взмах. speed — как у анимации тела
func swing(step: int, speed: float) -> void:
	_swinging = true
	_hold = hold_time
	_swings.stop(true)
	_swings.play("slash_%d" % (step + 1), -1.0, speed)
	var heavy := step == STEPS.size() - 1
	AudioManager.play_sfx_3d((WHOOSH_HEAVY if heavy else WHOOSH).pick_random(), player.global_position + Vector3.UP, true, -4.0)
	_trail.width = 0.62 if heavy else 0.5
	_trail.start()


func stop_trail() -> void:
	_trail.stop()


func end_swing() -> void:
	_swinging = false
	_trail.stop()


func _refresh() -> void:
	_model.visible = PlayerData.is_ability_unlocked(ABILITY)
	active = _model.visible


func _equip(on: bool) -> void:
	PlayerData.set_sword_equipped(on)
	_hold = hold_time if on else 0.0
	AudioManager.play_sfx_3d(WHOOSH[0], player.global_position + Vector3.UP, true, -14.0)


func _physics_process(delta: float) -> void:
	if not _model.visible:
		return
	_press -= delta
	if player.input_handler.input_enabled and not DebugTools.is_gameplay_input_blocked() and Input.is_action_just_pressed(ACTION):
		_press = press_memory
	if _press > 0.0 and not _swinging:
		_press = 0.0
		_equip(not PlayerData.sword_equipped)
	_hold = maxf(_hold - delta, 0.0)
	if not _swinging and (player.state_machine.current_state.name not in CALM_STATES or player.lantern.is_out() or not player.input_handler.input_enabled):
		_hold = 0.0 # Рука нужна для другого
	var out := _swinging or (_hold > 0.0 and is_equipped())
	_hand = move_toward(_hand, 1.0 if out else 0.0, delta / (0.05 if _swinging else draw_time))
	_swing = move_toward(_swing, 1.0 if _swinging else 0.0, delta / (0.05 if _swinging else 0.16))


static func _side(v: Vector3) -> Vector3:
	return Vector3(-v.x, v.y, v.z) # У скелета правая сторона — минус X


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if not skeleton:
		return
	var arm := skeleton.find_bone("arm_stretch.r")
	var elbow := skeleton.find_bone("forearm_stretch.r")
	var hand := skeleton.find_bone("hand.r")
	if _swing > 0.0:
		var weight := smoothstep(0.0, 1.0, _swing)
		var chest := skeleton.find_bone("spine_02.x")
		var pose := skeleton.get_bone_global_pose(chest)
		pose.basis = Basis(Vector3.UP, -deg_to_rad(twist) * weight) * pose.basis
		skeleton.set_bone_global_pose(chest, pose)
		CrouchPose.turn(skeleton, arm, elbow, _side(upper).normalized(), weight)
		CrouchPose.turn(skeleton, elbow, hand, _side(fore).normalized(), weight)
		var off_arm := skeleton.find_bone("arm_stretch.l")
		var off_elbow := skeleton.find_bone("forearm_stretch.l")
		CrouchPose.turn(skeleton, off_arm, off_elbow, _side(off_upper).normalized(), weight)
		CrouchPose.turn(skeleton, off_elbow, skeleton.find_bone("hand.l"), _side(off_fore).normalized(), weight)
	elif _hand > 0.0 and _hand < 1.0: # Рука тянется за плечо
		var weight := sin(_hand * PI)
		CrouchPose.turn(skeleton, arm, elbow, _side(Vector3(0.55, 0.75, -0.1)).normalized(), weight)
		CrouchPose.turn(skeleton, elbow, hand, _side(Vector3(-0.2, 0.4, -0.85)).normalized(), weight)


# После всех модификаторов: кости уже там, где их увидят
func _place() -> void:
	if not _model.visible:
		return
	var skeleton := get_skeleton()
	var chest := skeleton.find_bone("spine_02.x")
	var pose := skeleton.get_bone_global_pose(chest)
	var turn := pose.basis.orthonormalized() * skeleton.get_bone_global_rest(chest).basis.orthonormalized().inverse()
	var back := Transform3D(turn * _facing(_side(back_blade), Vector3.BACK), pose.origin + turn * _side(back_offset))
	var hand := skeleton.get_bone_global_pose(skeleton.find_bone("hand.r")).orthonormalized()
	var rest := Quaternion(hand.basis * _facing(hold_blade, Vector3.BACK))
	var cut := Quaternion(_facing(_side(blade), flat))
	var grip := Transform3D(Basis(rest.slerp(cut, smoothstep(0.0, 1.0, _swing))), hand * Vector3(0.0, grip_offset, 0.0))
	_model.transform = back.interpolate_with(grip, smoothstep(0.35, 0.65, _hand))


# Клинок вдоль direction, плоскостью к normal
static func _facing(direction: Vector3, normal: Vector3) -> Basis:
	var y := direction.normalized()
	var x := y.cross(normal).normalized()
	return Basis(x, y, x.cross(y))
