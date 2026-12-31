extends Node3D

## Зона тишины: под куполом работают только кулаки, один прыжок и присед. В середине рычаг: купол гаснет, силы возвращаются.
## Умения не отнимаются: PlayerData.abilities не трогаем, глушим их у самого героя, пока он внутри. Вышел, погиб, сменил сцену — всё как было.

signal solved

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const PROMPT := preload("res://common/interaction/InteractionArea.tscn")
const SND := preload("res://assets/audio/Bluezone_BC0297_stone_impact_041.wav") ## Заглушка звука
const TONE := Color(0.62, 0.45, 0.95)
const FISTS := &"fists"

@export var radius := 13.0
@export var has_lever := true ## Без рычага купол гасит кто-то другой: pull()

var is_cleared := false

var _player: Player ## Кто сейчас внутри
var _weapon := FISTS ## Что было в руках до купола
var _dome: Node3D
var _handle: Node3D
var _prompt: InteractionArea


func _ready() -> void:
	process_physics_priority = 100 # После героя: сменил оружие — тут же вернули кулаки
	_dome = Node3D.new()
	add_child(_dome)
	var half := SphereMesh.new()
	half.radius = radius
	half.height = radius
	half.is_hemisphere = true
	var film := LOOK.paint(Color(TONE, 0.16), 0.5)
	film.cull_mode = BaseMaterial3D.CULL_DISABLED
	film.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	LOOK.add(_dome, half, Vector3.ZERO, film).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var edge := TorusMesh.new()
	edge.inner_radius = radius - 0.3
	edge.outer_radius = radius
	edge.rings = 72
	edge.ring_segments = 6
	LOOK.add(_dome, edge, Vector3.UP * 0.06, LOOK.paint(TONE, 2.0)).scale.y = 0.4
	var stain := CylinderMesh.new()
	stain.top_radius = radius
	stain.bottom_radius = radius
	stain.height = 0.02
	LOOK.add(_dome, stain, Vector3.UP * 0.05, LOOK.paint(Color(TONE, 0.22), 0.2)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var post := LOOK.box(self, Vector3(1.2, 0.7, 1.2), Vector3.UP * 0.35, LOOK.paint(Color(0.4, 0.36, 0.55)))
	_handle = Node3D.new()
	_handle.position.y = 0.7
	_handle.rotation.x = -0.6
	add_child(_handle)
	LOOK.box(_handle, Vector3(0.14, 1.3, 0.14), Vector3.UP * 0.65, LOOK.paint(Color(0.85, 0.8, 0.9)))
	LOOK.box(_handle, Vector3(0.34, 0.34, 0.34), Vector3.UP * 1.35, LOOK.paint(TONE, 1.5))
	_prompt = PROMPT.instantiate()
	_prompt.interact_callable = pull
	add_child(_prompt)
	if not has_lever:
		post.hide()
		_handle.hide()
		_prompt.hide()
		_prompt.monitoring = false
	SaveManager.save_completed.connect(_on_saved)


func _exit_tree() -> void:
	_release()


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if is_cleared or not player or not _covers(player.global_position):
		_release()
		return
	if _player != player:
		_release()
		_player = player
		_weapon = PlayerData.weapon
		player.glide_ability.stop()
		GameEvents.save_feedback_requested.emit(&"silence_in")
	# Каждый кадр: панель F10 и находки обновляют умения заново
	player.movement_component.max_jump_count = 1
	player.air_dash_ability.is_unlocked = false
	player.glide_ability.is_unlocked = false
	player.ground_slam_ability.is_unlocked = false
	player.roll_ability.is_unlocked = false
	player.lantern.stow()
	if PlayerData.weapon != FISTS:
		PlayerData.set_weapon(FISTS)


func _covers(point: Vector3) -> bool:
	var way := point - global_position
	return way.y > -2.0 and way.length() < radius


## Всё как было: заново из PlayerData, как при появлении героя
func _release() -> void:
	if _player == null:
		return
	if is_instance_valid(_player):
		var own := PlayerData.is_ability_unlocked
		_player.movement_component.max_jump_count = 2 if _player.debug_unlock_double_jump or own.call(&"double_jump") else 1
		_player.air_dash_ability.is_unlocked = _player.debug_unlock_air_dash or own.call(&"air_dash")
		_player.glide_ability.is_unlocked = own.call(&"glide")
		_player.ground_slam_ability.is_unlocked = _player.debug_unlock_ground_slam or own.call(&"ground_slam")
		_player.roll_ability.is_unlocked = _player.debug_unlock_roll or own.call(&"roll_ability")
	_player = null
	if PlayerData.weapon == FISTS:
		PlayerData.set_weapon(_weapon)


## Сохранились под куполом: в файл идёт своё оружие, а не вынужденные кулаки
func _on_saved(_reason: StringName) -> void:
	if _player == null or _weapon == FISTS or PlayerData.weapon == _weapon:
		return
	PlayerData.weapon = _weapon
	SaveManager.save_permanent_event()
	PlayerData.weapon = FISTS


func pull() -> void:
	if is_cleared:
		return
	is_cleared = true
	_release()
	_prompt.set_deferred(&"monitoring", false)
	_prompt.hide()
	AudioManager.play_sfx_3d(SND, global_position, true, 2.0)
	GameEvents.camera_shake_requested.emit(0.3, 0.3)
	GameEvents.save_feedback_requested.emit(&"silence_off")
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(_handle, "rotation:x", 0.6, 0.3)
	tween.tween_property(_dome, "scale", Vector3.ONE * 0.01, 0.7).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(_dome.hide)
	solved.emit()
