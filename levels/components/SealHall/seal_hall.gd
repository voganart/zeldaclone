extends "res://levels/level_01.gd"

## Зал печатей: подуровень Level_01 под Руинами Зари (docs/design/GDD.md, «Печати и булава»). Спит каменный великан с молотом.
## Первая вдавленная печать запускает отсчёт: не успел нажать остальные — они поднимаются, и броня великана возвращается.
## После третьей он роняет молот. Выход стерегут гоголайцы в горшках: молот учит колоть броню.

const DUST_VFX := 12
const PICKUP_VFX := 7
const SND_CRACK: AudioStream = preload("res://assets/audio/sfx/combat/slam_impact_01.wav")
const SND_FALL: AudioStream = preload("res://assets/audio/sfx/combat/slam_impact_03.wav")
const PRESS_TIME := 1.6 ## Столько печать сама играет нажатие, потом её свет показывает остаток времени

@export_file("*.tscn") var parent_level := "res://levels/Level_01.tscn"
@export var time_limit := 18.0 ## От первой печати до последней, с
@export var take_distance := 2.0 ## Подошёл к молоту ближе — взял
@export var gate_time := 1.6
@export var persistent_id: StringName = &"level_01_seals"

var _left := 0.0
var _pressed: Dictionary[Node, float] = {} # Печать — сколько секунд нажата
var _awake := false
var _can_take := false
var _guards_left := 0
var _leaving := false
var _player: Player

@onready var _seals: Array[Node] = $Seals.get_children()
@onready var _armor: Array[Node] = $Armor.get_children()
@onready var _guards: Array[Node] = $Guards.get_children()
@onready var _prop: Node3D = $HammerProp
@onready var _landing: Marker3D = $HammerLanding
@onready var _gate: Node3D = $GateIn
@onready var _way_out: Area3D = $WayOut


func _ready() -> void:
	_way_out.visible = false
	_way_out.body_entered.connect(func(body: Node3D) -> void:
		if body is Player and _way_out.visible:
			_leave())
	for guard in _guards: # Ждут за дверью
		guard.process_mode = Node.PROCESS_MODE_DISABLED
		guard.died.connect(_on_guard_died, CONNECT_ONE_SHOT)
	_guards_left = _guards.size()
	for seal in _seals:
		seal.activated.connect(_on_seal_pressed.bind(seal))
	await super()
	_player = get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not PlayerData.is_ability_unlocked(&"hammer"):
		GameEvents.save_feedback_requested.emit(&"seals_help")
		return
	# Молот уже взят: печати нажаты, остался выход
	_awake = true
	_prop.queue_free()
	for seal in _seals:
		seal.set_done()
	for plate in _armor:
		plate.queue_free()
	if PlayerData.is_persistent_id_complete(PlayerData.visit_id(persistent_id)):
		for guard in _guards:
			guard.queue_free()
		_gate.queue_free()
		_open_exit()
	else:
		_release_guards()


func _register_level() -> void:
	PlayerData.sublevel_path = scene_file_path
	if PlayerData.current_level_path.is_empty(): # Запущен прямо из редактора
		PlayerData.current_level_path = parent_level


func _physics_process(delta: float) -> void:
	if _can_take and _player.global_position.distance_to(_landing.global_position) < take_distance:
		_take()
	if _awake or _pressed.is_empty():
		return
	_left -= delta
	for seal in _pressed: # Свет нажатых печатей тает вместе со временем
		_pressed[seal] += delta
		if _pressed[seal] > PRESS_TIME:
			seal.light.light_energy = seal.done_light * 2.5 * maxf(_left / time_limit, 0.0)
	if _left <= 0.0:
		_reset_seals()


func _on_seal_pressed(seal: Node) -> void:
	if _pressed.is_empty():
		_left = time_limit
	_set_plate(_armor[_pressed.size()], false)
	_pressed[seal] = 0.0
	if _pressed.size() == _seals.size():
		_wake()


func _reset_seals() -> void:
	for seal in _pressed:
		seal._state = seal.State.DORMANT # Нажатую печать set_available сам не поднимет
		seal.set_available(true)
	_pressed.clear()
	for plate in _armor:
		if not plate.visible:
			_set_plate(plate, true)
	GameEvents.save_feedback_requested.emit(&"seals_late")


func _set_plate(plate: Node3D, on: bool) -> void:
	plate.visible = on
	plate.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED # Без столкновений, пока отколота
	VfxPool.spawn_effect(DUST_VFX, plate.global_position)
	AudioManager.play_sfx_3d(SND_CRACK, plate.global_position)
	GameEvents.camera_shake_requested.emit(0.3, 0.2)


# Рука разжалась: молот падает к ногам героя и становится ему по росту
func _wake() -> void:
	_awake = true
	await get_tree().create_timer(0.9).timeout
	if not is_inside_tree():
		return
	var from := _prop.global_transform
	var tween := create_tween()
	tween.tween_method(func(part: float) -> void:
		var place := from.interpolate_with(_landing.global_transform, part)
		place.origin.y += sin(part * PI) * 1.5
		_prop.global_transform = place, 0.0, 1.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished
	AudioManager.play_sfx_3d(SND_FALL, _landing.global_position)
	VfxPool.spawn_effect(DUST_VFX, _landing.global_position)
	GameEvents.camera_shake_requested.emit(0.8, 0.35)
	_can_take = true


func _take() -> void:
	_can_take = false
	VfxPool.spawn_effect(PICKUP_VFX, _landing.global_position + Vector3.UP * 0.5)
	_prop.queue_free()
	_player.unlock_ability("hammer")
	_release_guards()


func _release_guards() -> void:
	var tween := create_tween()
	tween.tween_property(_gate, "position:y", _gate.position.y - _gate.size.y - 0.1, gate_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished
	for guard in _guards:
		if is_instance_valid(guard):
			guard.process_mode = Node.PROCESS_MODE_INHERIT
			guard.hear_alert(_player)


func _on_guard_died() -> void:
	_guards_left -= 1
	if _guards_left == 0:
		SaveManager.complete_persistent_id(PlayerData.visit_id(persistent_id))
		GameEvents.save_feedback_requested.emit(&"seals_done")
		_open_exit()


func _open_exit() -> void:
	_way_out.visible = true
	create_tween().tween_property($GateOut, "position:y", $GateOut.position.y - $GateOut.size.y - 0.1, gate_time)


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	PlayerData.left_sublevel = scene_file_path
	SceneManager.change_scene_with_loading(parent_level)
