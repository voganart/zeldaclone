extends SkeletonModifier3D

## Двуручный молот Тико. Лежит за спиной, `swap_weapon` листает его вместе с остальным оружием (кнопку слушает sword.gd).
## Медленный: ясный замах, задержка в точке удара, тряска. Бьёт всех в малом круге впереди, колет броню и щит, третий удар роняет.
## Правая рука держит рукоять, левая дотягивается до неё сама. Позы молота — клипы узла Swings (hammer_swings.tres),
## тело — hammer_moves.tres: ключи можно двигать в редакторе. Собирает их tools/gen_hammer_moves.gd.
## Направления — от лица Тико: x вправо, y вверх, z вперёд.

const SMOOTH_OUTLINE := preload("res://common/utils/smooth_outline.gd")
const ID := &"hammer"
const CALM_STATES: Array[StringName] = [&"Move", &"Air", &"Crouch"]
const LAST_STEP := 2
const LIGHT := 1.0 ## Урон, который CombatComponent ещё не считает тяжёлым
const VFX_DUST := 12
const VFX_SLAM := 2
const FINGERS: Array[String] = ["middle1", "middle2", "middle3", "thumb1", "thumb2", "thumb3"]
const RUN_STRIDE := 0.32 ## Разнос стоп на бегу, при котором клип run доходит до края
const ARM_IN := 0.05
const FLIP_CENTER := 0.75 ## Вокруг этой высоты Тико кувыркается перед ударом сверху
const WHOOSH: Array[AudioStream] = [
	preload("res://assets/audio/sfx/combat/sword_whoosh_heavy_01.wav"),
	preload("res://assets/audio/sfx/combat/sword_whoosh_heavy_02.wav"),
]
const THUD: Array[AudioStream] = [
	preload("res://assets/audio/sfx/combat/slam_impact_01.wav"),
	preload("res://assets/audio/sfx/combat/slam_impact_02.wav"),
	preload("res://assets/audio/sfx/combat/slam_impact_03.wav"),
]

@export var player: Player
@export var hold_time := 5.0 ## Столько молот в руках после удара или смены, потом за спину
@export var draw_time := 0.28

@export_group("Strikes") # По числу на каждый из трёх ударов
@export var damage: PackedFloat32Array = [2.0, 2.0, 4.0]
@export var radius: PackedFloat32Array = [1.45, 1.45, 1.9] ## Круг удара
@export var ahead: PackedFloat32Array = [1.2, 1.2, 1.35] ## Его середина перед Тико, м
@export var speed: PackedFloat32Array = [1.0, 1.0, 1.0] ## Скорость клипа
@export var hit_at: PackedFloat32Array = [0.42, 0.44, 0.64] ## Когда голова молота на земле, секунды клипа
@export var recover_at: PackedFloat32Array = [0.62, 0.64, 0.94] ## С этого места удар можно прервать
@export var lunge: PackedFloat32Array = [0.9, 1.0, 1.5] ## Шаг вперёд, как в клипе
@export var armor_breaks: PackedInt32Array = [1, 1, 2] ## Сколько частей брони сбивает: вся серия — четыре, это вся броня
@export var push: PackedFloat32Array = [4.0, 4.0, 10.0]
@export var push_up: PackedFloat32Array = [2.0, 2.0, 6.0]

@export_group("Impact")
@export var stop_scale := 0.05 ## Скорость времени в точке удара
@export var stop_hit: PackedFloat32Array = [0.08, 0.08, 0.15] ## Задержка, если попал, реальных секунд
@export var stop_ground: PackedFloat32Array = [0.03, 0.03, 0.07] ## ...и если только по земле
@export var shake: PackedFloat32Array = [0.35, 0.35, 0.8]
@export var shake_time: PackedFloat32Array = [0.14, 0.14, 0.28]

@export_group("Back")
@export var back_offset := Vector3(-0.2, 0.1, -0.36) ## Где рукоять за спиной, от груди
@export var back_shaft := Vector3(0.62, -0.78, -0.05)

@export_group("Hands")
@export var max_stretch := 1.3 ## На сколько тянутся руки, если не достают
@export var palm := 0.085 ## От запястья до середины кулака
@export var right_hand := Vector3(0.6, -0.7, -0.35) ## Куда отведён правый локоть
@export var left_hand := Vector3(-0.6, -0.7, -0.35)

@export_group("Pose") # Ведут клипы узла Swings
@export var grip := Vector3(0.12, -0.2, 0.34) ## Правый кулак от середины груди
@export var shaft := Vector3(0.6, 0.7, 0.1) ## От кулака к голове молота
@export var flat := Vector3.RIGHT ## Вокруг этой оси молот бьёт
@export var spread := 0.26 ## Между кулаками
@export var twist := 0.0 ## Поворот груди, градусы: плюс — вправо

var _hand := 0.0 # 0 — за спиной, 1 — в руках
var _hold := 0.0
var _swinging := false
var _slam_phase := &""
var _run_part := 0.5
var _was_equipped := false
var _fist: Dictionary[int, Quaternion] = {}

@onready var _model: Node3D = $Model
@onready var _swings: AnimationPlayer = $Swings
@onready var _trail: Node3D = $Model/Trail


func _ready() -> void:
	SMOOTH_OUTLINE.apply($Model/Mesh)
	_read_fist()
	get_skeleton().skeleton_updated.connect(_place)
	PlayerData.weapon_changed.connect(_on_weapon_changed)
	PlayerData.ability_unlocked.connect(func(id: StringName) -> void: if id == ID: PlayerData.set_weapon(ID))
	PlayerData.ability_state_changed.connect(func(id: StringName, _on: bool) -> void: if id == ID: _refresh())
	_was_equipped = is_equipped()
	_refresh()


func is_equipped() -> bool:
	return PlayerData.held_weapon() == ID


## Идёт взмах: оружие сейчас не сменить
func is_swinging() -> bool:
	return _swinging


## Данные удара, как в STEPS у меча
func get_step(step: int) -> Dictionary:
	return {"anim": "hammer/strike_%d" % (step + 1), "hit": hit_at[step], "recover": recover_at[step], "speed": speed[step], "lunge": lunge[step]}


func swing(step: int, rate: float) -> void:
	_swinging = true
	_hold = hold_time
	_swings.stop(true)
	_swings.play("strike_%d" % (step + 1), -1.0, rate)
	AudioManager.play_sfx_3d(WHOOSH.pick_random(), player.global_position + Vector3.UP, true, -3.0)
	_trail.start()


func stop_trail() -> void:
	_trail.stop()


func end_swing() -> void:
	_swinging = false
	_trail.stop()


## Голова молота на земле: каждый в круге получает удар
func strike(step: int) -> void:
	var forward := player.global_basis.z.slide(Vector3.UP).normalized()
	var center := player.global_position + forward * _reach_ahead(forward, ahead[step])
	var shape := SphereShape3D.new()
	shape.radius = radius[step]
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = center + Vector3.UP * 0.5
	query.collision_mask = player.combat_component.punch_hand_r.collision_mask | BreakableGlass.LAYER
	query.exclude = [player.get_rid()]
	var struck: Array[Node3D] = []
	for hit in player.get_world_3d().direct_space_state.intersect_shape(query, 48):
		var body := hit.collider as Node3D
		if body and body not in struck and body.has_method(&"take_damage") \
				and player.combat_component._has_line_of_sight(body, CombatComponent.ARC_WALLS):
			struck.append(body)
	for body in struck:
		if is_instance_valid(body):
			_hit(body, step, center)
	_thud(step, center, not struck.is_empty())


# В стену молот не проходит: круг встаёт перед ней
func _reach_ahead(forward: Vector3, distance: float) -> float:
	var from := player.global_position + Vector3.UP * 0.7
	var ray := PhysicsRayQueryParameters3D.create(from, from + forward * distance, CombatComponent.ARC_WALLS)
	var wall := player.get_world_3d().direct_space_state.intersect_ray(ray)
	return from.distance_to(wall.position) * 0.8 if wall else distance


# Тяжёлый удар роняет: это третий. Первые два тяжёлые только для брони и щита
func _hit(body: Node3D, step: int, center: Vector3) -> void:
	var combat := player.combat_component
	var is_target := body.is_in_group(GameConstants.GROUP_ENEMIES)
	var power := combat.damage_multiplier
	if step != LAST_STEP and not is_covered(body):
		combat.current_attack_damage = LIGHT
		combat.damage_multiplier = power * damage[step] / LIGHT
	else:
		combat.current_attack_damage = damage[step]
	var breaks: Variant = body.get(&"finisher_breaks")
	if breaks != null:
		body.set(&"finisher_breaks", armor_breaks[step])
	combat._apply_hit(body, not is_target, body.global_position.lerp(center, 0.4) + Vector3.UP * 0.6)
	if breaks != null and is_instance_valid(body):
		body.set(&"finisher_breaks", breaks)
	combat.damage_multiplier = power
	combat.current_attack_damage = damage[step]


## На враге броня или он закрылся щитом
func is_covered(body: Node3D) -> bool:
	if body.has_method(&"armor_left") and body.armor_left() > 0:
		return true
	return body is Enemy and body.state_machine.current_state.name == &"Guard"


func _thud(step: int, center: Vector3, caught: bool) -> void:
	var last := step == LAST_STEP
	AudioManager.play_sfx_3d(THUD.pick_random(), center, true, 0.0 if last else -6.0)
	var effect := VfxPool.spawn_effect(VFX_SLAM if last else VFX_DUST, center)
	if last and effect: # Экземпляр общий с ударом о землю: размер задаём каждый раз
		effect.radius = radius[step]
		effect.tier = 1
	GameManager.hit_stop_smooth(stop_scale, stop_hit[step] if caught else stop_ground[step], 0.0, 0.08)
	GameEvents.camera_shake_requested.emit(shake[step], shake_time[step])


func _refresh() -> void:
	_model.visible = PlayerData.is_ability_unlocked(ID)
	active = _model.visible


func _on_weapon_changed() -> void:
	var now := is_equipped()
	if now != _was_equipped:
		_hold = hold_time if now else 0.0
	_was_equipped = now


func _physics_process(delta: float) -> void:
	if not _model.visible:
		return
	_hold = maxf(_hold - delta, 0.0)
	_follow_slam()
	if not _swinging:
		if player.state_machine.current_state.name not in CALM_STATES or player.lantern.is_out() or not player.input_handler.input_enabled:
			_hold = 0.0 # Руки нужны для другого
		elif _hand > 0.0:
			_carry()
	var out := _swinging or (_hold > 0.0 and is_equipped())
	_hand = move_toward(_hand, 1.0 if out else 0.0, delta / (ARM_IN if _swinging else draw_time))


# Удар о землю с молотом: способность та же, молот только показывает её фазы
func _follow_slam() -> void:
	var slam := player.ground_slam_ability
	var phase := &""
	if is_equipped():
		if slam.is_recovering:
			phase = &"slam_hit"
		elif slam.is_slamming:
			phase = &"slam_start" if slam.is_winding_up() else &"slam_fall"
	if phase == &"slam_start":
		_flip(slam.windup_share())
	if phase == _slam_phase:
		return
	_slam_phase = phase
	if phase != &"slam_start":
		_flip(0.0)
	if phase.is_empty():
		player.anim_controller.abort_attack()
		end_swing()
		return
	if phase != &"slam_fall": # Падает тот же клип, что и кувырок
		_show_slam("HammerLand" if phase == &"slam_hit" else "HammerAir")
	_swinging = true
	_hold = hold_time
	_swings.play(phase)
	if phase == &"slam_start":
		_trail.start()
		AudioManager.play_sfx_3d(WHOOSH.pick_random(), player.global_position + Vector3.UP, true, 0.0)
	elif phase == &"slam_hit":
		_trail.stop()
		AudioManager.play_sfx_3d(THUD.pick_random(), player.global_position, true, 0.0)


# Тело: клипы slam_air и slam_land вместо удара кулаком
func _show_slam(input: String) -> void:
	player.set_tree_attack_speed(1.0)
	player.anim_tree.set(AnimationController.P_ATTACK_IDX, input)
	player.anim_tree.set(AnimationController.P_ATTACK_SHOT, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


# Полный оборот вперёд за время замаха
func _flip(share: float) -> void:
	var turn := Basis(Vector3.RIGHT, TAU * smoothstep(0.0, 1.0, share))
	var center := Vector3.UP * FLIP_CENTER
	(player.get_node(^"character") as Node3D).transform = Transform3D(turn, center - turn * center)


# Стойка и бег. На бегу клип run ведут сами ноги: 0 — впереди левая, 1 — правая
func _carry() -> void:
	if _slam_phase.is_empty() and _swings.current_animation == "slam_hit" and _swings.is_playing():
		return
	var running := player.is_on_floor() and Vector2(player.velocity.x, player.velocity.z).length() > 0.6
	if not running:
		if _swings.current_animation != "idle":
			_swings.play(&"idle", 0.2)
		return
	if _swings.assigned_animation != "run" or not _swings.is_playing():
		_swings.play(&"run", 0.15, 0.0)
	_swings.seek(_run_part * _swings.get_animation(&"run").length)


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if not skeleton or _hand <= 0.0:
		return
	var stride := skeleton.get_bone_global_pose(skeleton.find_bone("foot.r")).origin.z - skeleton.get_bone_global_pose(skeleton.find_bone("foot.l")).origin.z
	_run_part = clampf(0.5 + 0.5 * stride / RUN_STRIDE, 0.0, 1.0)
	var weight := smoothstep(0.0, 0.7, _hand)
	var chest := skeleton.find_bone("spine_02.x")
	var pose := skeleton.get_bone_global_pose(chest)
	pose.basis = Basis(Vector3.UP, -deg_to_rad(twist) * weight) * pose.basis
	skeleton.set_bone_global_pose(chest, pose)
	var place := _grip_place(skeleton)
	var along := place.basis.y
	_hold_with(skeleton, "r", place.origin, along, weight)
	_hold_with(skeleton, "l", place.origin - along * spread, along, weight)
	for bone in _fist:
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(_fist[bone], weight))


func _grip_place(skeleton: Skeleton3D) -> Transform3D:
	var chest := skeleton.get_bone_global_pose(skeleton.find_bone("spine_02.x")).origin
	return Transform3D(_facing(_side(shaft), _side(flat)), chest + _side(grip))


# Кулак на рукояти, большой палец к голове молота. Локоть сгибается, а не хватает руки — она немного вытягивается
func _hold_with(skeleton: Skeleton3D, side: String, fist: Vector3, along: Vector3, weight: float) -> void:
	var arm := skeleton.find_bone("arm_stretch." + side)
	var elbow := skeleton.find_bone("forearm_stretch." + side)
	var hand := skeleton.find_bone("hand." + side)
	var from := skeleton.get_bone_global_pose(arm).origin
	var old_hand := skeleton.get_bone_global_pose(hand)
	var fingers := (fist - from).slide(along).normalized()
	var wrist := old_hand.origin.lerp(fist - fingers * palm, weight)
	var upper := from.distance_to(skeleton.get_bone_global_pose(elbow).origin)
	var lower := skeleton.get_bone_global_pose(elbow).origin.distance_to(old_hand.origin)
	var line := wrist - from
	var stretch := clampf(line.length() / (upper + lower) * 1.002, 1.0, max_stretch)
	upper *= stretch
	lower *= stretch
	var reach := clampf(line.length(), absf(upper - lower) + 0.01, (upper + lower) * 0.999)
	var axis := line.normalized()
	var old_bend := (skeleton.get_bone_global_pose(elbow).origin - from).slide(axis).normalized()
	var bend := old_bend.lerp(_side(right_hand if side == "r" else left_hand).slide(axis).normalized(), weight).slide(axis).normalized()
	var part := (upper * upper - lower * lower + reach * reach) / (2.0 * reach)
	var knee := from + axis * part + bend * sqrt(maxf(upper * upper - part * part, 0.0))
	_stretch_to(skeleton, arm, elbow, knee)
	_stretch_to(skeleton, elbow, hand, from + axis * reach)
	var x := -along if side == "r" else along
	var y := fingers
	var target := Basis(x, y, x.cross(y)).orthonormalized()
	var pose := skeleton.get_bone_global_pose(hand)
	pose.basis = Basis(old_hand.basis.get_rotation_quaternion().slerp(target.get_rotation_quaternion(), weight))
	skeleton.set_bone_global_pose(hand, pose)


static func _stretch_to(skeleton: Skeleton3D, bone: int, child: int, target: Vector3) -> void:
	CrouchPose.aim(skeleton, bone, child, target)
	var pose := skeleton.get_bone_global_pose(child)
	pose.origin = target
	skeleton.set_bone_global_pose(child, pose)


# После всех модификаторов: кости уже там, где их увидят
func _place() -> void:
	if not _model.visible:
		return
	var skeleton := get_skeleton()
	var chest := skeleton.find_bone("spine_02.x")
	var pose := skeleton.get_bone_global_pose(chest)
	var turn := pose.basis.orthonormalized() * skeleton.get_bone_global_rest(chest).basis.orthonormalized().inverse()
	var back := Transform3D(turn * _facing(_side(back_shaft), Vector3.BACK), pose.origin + turn * _side(back_offset))
	if _hand <= 0.0:
		_model.transform = back
		return
	var place := _grip_place(skeleton)
	var hand := skeleton.get_bone_global_pose(skeleton.find_bone("hand.r")).orthonormalized()
	if _hand >= 1.0:
		place.origin = hand * Vector3(0.0, palm, 0.0) # Рука могла не дотянуться: молот всё равно в кулаке
	_model.transform = back.interpolate_with(place, smoothstep(0.2, 1.0, _hand))


# Сжатые пальцы лежат в клипе fist той же библиотеки, что и удары
func _read_fist() -> void:
	var clip := player.anim_player.get_animation(&"hammer/fist") if player.anim_player else null
	if not clip:
		clip = player.get_node(^"character/AnimationPlayer").get_animation(&"hammer/fist")
	for track in clip.get_track_count():
		_fist[get_skeleton().find_bone(clip.track_get_path(track).get_subname(0))] = clip.track_get_key_value(track, 0)


static func _side(v: Vector3) -> Vector3:
	return Vector3(-v.x, v.y, v.z) # У скелета правая сторона — минус X


# Рукоять вдоль direction, ось удара — normal
static func _facing(direction: Vector3, normal: Vector3) -> Basis:
	var y := direction.normalized()
	var x := y.cross(normal).normalized()
	return Basis(x, y, x.cross(y))
