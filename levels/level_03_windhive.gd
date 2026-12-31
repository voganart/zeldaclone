extends "res://levels/level_01.gd"

## Гнездо Ветров. Черновик: уровня ещё нет в цепочке, поэтому умения для него выдаются на время захода.

const NEEDED: Array[StringName] = [&"roll_ability", &"double_jump", &"air_dash"]
const GLIDE_LESSON := &"level03_meeting_glide" ## Парению учит Вабита на островке, см. glide_meeting.gd

@export var shaft_door: Node3D ## Заросший вход в шахту: открыт, когда на уровень возвращаются Эхом
@export var fall_return := 10.0 ## Упал ниже последней площадки на столько метров — возврат на неё


func _ready() -> void:
	for ability in NEEDED:
		PlayerData.lend_ability(ability)
	if PlayerData.is_persistent_id_complete(GLIDE_LESSON):
		PlayerData.lend_ability(&"glide")
	if PlayerData.echo_rank > 0:
		shaft_door.queue_free()
	super()
	$EnvironmentSystem.update_environment() # Время стоит на месте: вечерние цвета применяем сами
	var player := get_tree().get_first_node_in_group("player") as Player
	if player: # Внизу всегда остров или другая площадка: не считать их спасением
		player.safe_fall_distance = fall_return
		player.void_check_distance = 1.5


func _exit_tree() -> void:
	# Планирование не уносится на старые уровни: их карты под него не рассчитаны
	PlayerData.return_lent_abilities()
