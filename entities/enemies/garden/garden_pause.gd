extends State

## Враг не действует и играет один ролик: оглушён (stun) или злится (armor_lost). Потом снова в бой

@export var clip: StringName = &"stun"
@export var looped: bool = true
@export var duration: float = 2.0 ## Сколько длится, с

var enemy: Enemy
var _time := 0.0


func enter() -> void:
	enemy = entity as Enemy
	_time = 0.0
	enemy.nav_agent.set_velocity(Vector3.ZERO)
	AIDirector.release_slot(enemy)
	enemy.set_combat_music(true)
	if looped:
		enemy._hold = 0.0
		enemy.pose(clip)
	else:
		enemy.play_once(clip, enemy.anim.get_animation(clip).length / duration)


func physics_update(delta: float) -> void:
	_time += delta
	enemy.nav_agent.set_velocity(Vector3.ZERO)
	if looped:
		enemy.pose(clip)
	if _time >= duration:
		transitioned.emit(self, GameConstants.STATE_CHASE)
