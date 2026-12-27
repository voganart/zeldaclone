class_name AmuletGlow
extends BoneAttachment3D

## Свет Амулета на груди Тико: разгорается рядом с местом, где ждёт воспоминание о Вабите.
## Пока Тико не умеет бить, отзывается слабой вспышкой на кнопку удара.

const GROUP_MEETINGS := &"memory_meetings"
const FAR := 16.0 ## С этого расстояния Амулет начинает теплиться
const NEAR := 4.0
const HINT := 0.55 ## Свет у самого места встречи
const LIGHT := 0.9
const LOCKED_SOUND := preload("res://assets/audio/sfx/vabo/vabo_01.wav")

var held := 0.0 ## Свет, который держит ролик

var _power := 0.0
var _flash := 0.0

@onready var _light: OmniLight3D = $Light
@onready var _halo: Sprite3D = $Halo
@onready var _player: Player = owner


## Где сам камень
func gem() -> Vector3:
	return _halo.global_position


func flash(strength := 1.0) -> void:
	_flash = maxf(_flash, strength)


func _process(delta: float) -> void:
	var target := held
	for meeting: Node3D in get_tree().get_nodes_in_group(GROUP_MEETINGS):
		var distance := meeting.global_position.distance_to(global_position)
		target = maxf(target, HINT * smoothstep(FAR, NEAR, distance))
	target *= 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.004) # Дышит
	_power = lerpf(_power, target, 1.0 - exp(-4.0 * delta))
	_flash = move_toward(_flash, 0.0, 1.6 * delta)
	var power := _power + _flash
	visible = power > 0.01
	_light.light_energy = power * LIGHT
	_halo.modulate.a = minf(power, 1.0)
	_halo.scale = Vector3.ONE * (0.6 + 0.5 * power)


func _unhandled_input(event: InputEvent) -> void:
	if (
		event.is_action_pressed(GameConstants.INPUT_ATTACK_PRIMARY)
		and not PlayerData.is_ability_unlocked(&"punch") and _player.input_handler.input_enabled
	):
		flash(0.5)
		AudioManager.play_ui_sound(LOCKED_SOUND, -16.0)
