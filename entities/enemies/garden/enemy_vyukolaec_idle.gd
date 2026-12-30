extends State

## Дремлет на месте и поглядывает по сторонам

@export var look_angle: float = 40.0 ## На сколько градусов вертится

var enemy: Enemy
var _yaw := 0.0
var _time := 0.0


func enter() -> void:
	enemy = entity as Enemy
	_yaw = enemy.rotation.y
	_time = 0.0
	enemy.set_combat_music(false)
	AIDirector.return_attack_token(enemy)


func physics_update(delta: float) -> void:
	_time += delta
	enemy.update_movement_animation(delta)
	enemy.rotation.y = lerp_angle(enemy.rotation.y, _yaw + sin(_time * 0.7) * deg_to_rad(look_angle), 2.0 * delta)
	if is_instance_valid(enemy.player) and enemy.vision_component.has_noticed(enemy.player):
		transitioned.emit(self, GameConstants.STATE_CHASE)
