extends Node3D

## Спящие монстры: дети этого узла. Не видят и не слышат шагов вприсядку, просыпаются от шума:
## бег рядом, удар, удар о землю, чих гриба. Проснулся один — зовёт только тех, кто совсем близко.

const RUN_NOISE := 4.5 ## Бег слышно с такого расстояния
const HIT_NOISE := 6.0
const SLAM_NOISE := 12.0
const WAKE_NEAR := 4.0

var _asleep: Dictionary[Enemy, Label3D] = {}
var _time := 0.0


func _ready() -> void:
	for i in 6: # Враги сами включают себя через кадр
		await get_tree().physics_frame
	for enemy: Node in get_children():
		if enemy is Enemy:
			_lull(enemy)


func _lull(enemy: Enemy) -> void:
	enemy.set_debug_frozen(true)
	enemy.vision_component.process_mode = Node.PROCESS_MODE_DISABLED
	var label := Label3D.new()
	label.text = "Z z"
	label.font_size = 72
	label.outline_size = 14
	label.pixel_size = 0.008
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(0.75, 0.85, 1.0)
	label.position.y = 2.0
	enemy.add_child(label)
	_asleep[enemy] = label


func _physics_process(delta: float) -> void:
	_time += delta
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not player:
		return
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	var noise := 0.0
	if speed > player.base_speed * 1.1 and player.is_on_floor():
		noise = RUN_NOISE
	if player.is_attacking:
		noise = HIT_NOISE
	if player.ground_slam_ability.is_recovering:
		noise = SLAM_NOISE
	for enemy: Variant in _asleep.keys():
		if not is_instance_valid(enemy):
			_asleep.erase(enemy)
			continue
		_asleep[enemy].position.y = 2.0 + sin(_time * 2.0) * 0.15
		var state := String(enemy.state_machine.current_state.name).to_lower()
		var hurt: bool = enemy.health_component.current_health < enemy.health_component.get_max_health()
		if hurt or state not in ["idle", "patrol"] or enemy.global_position.distance_to(player.global_position) < noise:
			_wake(enemy, player)


func _wake(enemy: Enemy, player: Player) -> void:
	if not _asleep.has(enemy):
		return
	_asleep[enemy].queue_free()
	_asleep.erase(enemy)
	enemy.vision_component.process_mode = Node.PROCESS_MODE_INHERIT
	enemy.set_debug_frozen(false)
	enemy.hear_alert(player)
	for other: Variant in _asleep.keys():
		if is_instance_valid(other) and other.global_position.distance_to(enemy.global_position) < WAKE_NEAR:
			_wake(other, player)


func asleep_count() -> int:
	return _asleep.size()
