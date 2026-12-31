extends State

## Удар с воздуха клубком: всё делает способность, здесь только вход и выход

var player: Player


func enter() -> void:
	player = entity as Player
	player.set_jump_state("Mid")
	player.yarn_storm.start()


func physics_update(delta: float) -> void:
	player.yarn_storm.physics_step(delta)
	if player.yarn_storm.phase == 0:
		transitioned.emit(self, GameConstants.STATE_AIR)


func exit() -> void:
	player.yarn_storm.stop()
