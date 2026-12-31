extends State

## Удар мечом с воздуха: всё делает способность, здесь только вход и выход

var player: Player


func enter() -> void:
	player = entity as Player
	player.set_jump_state("Mid")
	player.plunge_ability.start()


func physics_update(delta: float) -> void:
	player.plunge_ability.physics_step(delta)
	if player.plunge_ability.phase == 0:
		transitioned.emit(self, GameConstants.STATE_AIR)


func exit() -> void:
	player.plunge_ability.stop()
