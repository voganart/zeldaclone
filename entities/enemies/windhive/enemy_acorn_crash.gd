extends State

## Врезался: шляпка съехала, сидит оглушённый. Бить можно сколько угодно.

@export var stun_time: float = 2.6 ## Сколько оглушён, с
@export var bounce: float = 3.0 ## С какой скоростью отлетает от стены, м/с

var direction := Vector3.ZERO ## Куда катился
var enemy: Enemy
var _time := 0.0


func enter() -> void:
	enemy = entity as Enemy
	_time = 0.0
	enemy.velocity = -enemy.flat(direction).normalized() * bounce + Vector3.UP * 2.0
	enemy.play_action(&"crash", stun_time)
	AIDirector.return_attack_token(enemy)


func physics_update(delta: float) -> void:
	_time += delta
	enemy.velocity.x = move_toward(enemy.velocity.x, 0.0, 6.0 * delta)
	enemy.velocity.z = move_toward(enemy.velocity.z, 0.0, 6.0 * delta)
	if _time > stun_time:
		transitioned.emit(self, GameConstants.STATE_CHASE)
