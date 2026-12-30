extends Node3D

## Хранитель Памяти: провожает игрока взглядом, зазывает репликами в облачке,
## по взаимодействию открывает Лавку памяти.

const LOOK_RANGE := 7.0
const LOOK_ANGLE := deg_to_rad(110.0) ## Дальше за спину не оглядывается
const BODY_TURN := deg_to_rad(16.0)
const NECK_TURN := deg_to_rad(50.0)
const STARE_TIME := 0.7 ## Столько смотрит на игрока, прежде чем заговорить
const SILENCE := Vector2(9.0, 15.0) ## Пауза между репликами, с
const RICH := 60 ## Столько Вабо он уже слышит издалека
const LINES: Dictionary[StringName, int] = { # Повод — сколько реплик keeper_<повод>_N в таблице
	&"hello": 3, &"idle": 10, &"poor": 4, &"rich": 4, &"sold_out": 3, &"crouch": 2, &"bye": 3, &"thanks": 2,
}
const CRYSTAL_POWER := 0.55 ## Свечение кристаллов Вабо, 0–1

var _stare := 0.0
var _silence := 0.0
var _greeted := false
var _telling := false
var _said: Array[String] = [] # Последние реплики, чтобы не повторяться

@onready var _bubble: SpeechBubble = $BubblePoint/SpeechBubble
@onready var _voice: KeeperVoice = $Voice
@onready var _body: Node3D = $Model/Keeper
@onready var _neck: Node3D = $Model/Keeper/Torso/Neck
@onready var _anim: AnimationPlayer = $AnimationPlayer
@onready var _shop: MemoryShop = $MemoryShop


func _ready() -> void:
	$InteractionArea.interact_callable = _talk
	_shop.closed.connect(_on_shop_closed)
	_shop.spoke.connect(_voice.speak)
	_voice.syllable.connect(_nod)
	for mesh: MeshInstance3D in $Model.find_children("*", "MeshInstance3D"):
		mesh.set_instance_shader_parameter(&"power", CRYSTAL_POWER)
	_anim.play(&"idle")
	_anim.animation_finished.connect(func(_name): _anim.play(&"idle", 0.3))


func _process(delta: float) -> void:
	var yaw := 0.0
	var near := false
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
	if player:
		var to_player := to_local(player.global_position)
		to_player.y = 0.0
		if to_player.length() < LOOK_RANGE:
			yaw = atan2(to_player.x, to_player.z)
			if absf(yaw) > LOOK_ANGLE:
				yaw = 0.0
			else:
				near = true
	_body.rotation.y = lerpf(_body.rotation.y, clampf(yaw, -BODY_TURN, BODY_TURN), 1.0 - exp(-2.0 * delta))
	var neck_yaw := clampf(yaw - _body.rotation.y, -NECK_TURN, NECK_TURN)
	_neck.rotation.y = lerpf(_neck.rotation.y, neck_yaw, 1.0 - exp(-4.0 * delta))
	_chat(near, player as Player, delta)


func _chat(near: bool, player: Player, delta: float) -> void:
	if _telling:
		return
	_silence -= delta
	if not near:
		if _greeted and _stare > 4.0 and player and not _bubble.is_busy():
			_say(&"bye")
			_silence = SILENCE.x
		_stare = 0.0
		_greeted = false
		return
	_stare += delta
	if _stare < STARE_TIME or _bubble.is_busy() or _silence > 0.0:
		return
	_say(_topic(player))
	_greeted = true
	_silence = randf_range(SILENCE.x, SILENCE.y)


func _topic(player: Player) -> StringName:
	if player.is_crouching and randf() < 0.6:
		return &"crouch"
	if not _greeted and randf() < 0.6:
		return &"hello"
	if PlayerData.UPGRADES.keys().all(PlayerData.is_upgrade_maxed):
		return &"sold_out"
	if randf() < 0.5:
		return &"idle"
	return &"rich" if PlayerData.current_vabo >= RICH else &"poor" if PlayerData.current_vabo < 40 else &"idle"


func _say(topic: StringName) -> void:
	var keys: Array[String] = []
	for i in LINES[topic]:
		keys.append("keeper_%s_%d" % [topic, i + 1])
	var fresh := keys.filter(func(key: String) -> bool: return key not in _said)
	var key: String = (keys if fresh.is_empty() else fresh).pick_random()
	_said.append(key)
	if _said.size() > 12:
		_said.pop_front()
	_bubble.say(tr(key))
	_voice.speak(tr(key))


## Пока идёт рассказ, лавка и обычная болтовня ждут
func set_telling(value: bool) -> void:
	_telling = value
	if value:
		_bubble.close()
	$InteractionArea.set_deferred("monitoring", not value)
	_silence = SILENCE.x
	_greeted = true


func is_telling() -> bool:
	return _telling


## Бормотание к строке внизу экрана
func murmur(key: String) -> void:
	_voice.speak(tr(key))


# Голова чуть вздрагивает на каждом слоге
func _nod() -> void:
	var tween := create_tween()
	tween.tween_property(_neck, "scale", Vector3(1.02, 0.965, 1.02), 0.04)
	tween.tween_property(_neck, "scale", Vector3.ONE, 0.08)


func _talk() -> void:
	_bubble.close()
	_shop.open()


# Под открытой лавкой игра стоит и торговца не видно, поэтому благодарит он после закрытия
func _on_shop_closed(bought: bool) -> void:
	_silence = SILENCE.x
	if bought:
		_anim.play(&"trade", 0.2)
		_say(&"thanks")
