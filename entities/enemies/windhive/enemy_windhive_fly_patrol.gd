extends State

## Летун спокоен: лениво кружит у своего места.

@export var radius: float = 2.6 ## Радиус круга, м
@export var heal_rate: float = 0.25 ## Лечится, пока никто не бьёт, здоровья в секунду

const FAR := 3.0

var enemy: Enemy
var _angle := randf() * TAU


func enter() -> void:
	enemy = entity as Enemy
	enemy.set_combat_music(false)
	AIDirector.return_attack_token(enemy)
	enemy.play_loop(&"fly_idle")


func physics_update(delta: float) -> void:
	if enemy.frustrated_cooldown <= 0.0 and enemy.vision_component.has_noticed(enemy.player):
		transitioned.emit(self, GameConstants.STATE_CHASE)
		return
	enemy.health_component.heal(heal_rate * delta)
	_angle += enemy.patrol_speed / radius * delta
	var goal: Vector3 = enemy.patrol_origin + Vector3(cos(_angle), 0.0, sin(_angle)) * radius
	goal.y = enemy.flight_y()
	var away: float = enemy.flat(goal - enemy.global_position).length()
	enemy.fly_to(goal, enemy.chase_speed if away > FAR else enemy.patrol_speed, delta)
	enemy.handle_rotation(delta, Vector3.ZERO, 3.0)
