extends State

# Спит до прихода игрока; сюда же возвращается, если игрок погиб
var boss # ancient_guardian.gd

func enter() -> void:
	boss = entity
	boss.nav_agent.set_velocity(Vector3.ZERO)
	boss.set_tree_state("alive")

func physics_update(delta: float) -> void:
	boss.update_movement_animation(delta)
	if not boss.auto_wake or not is_instance_valid(boss.player):
		return
	if boss.player.health_component.current_health <= 0.0:
		return
	if boss.global_position.distance_to(boss.player.global_position) <= boss.wake_radius:
		boss.start_fight()
