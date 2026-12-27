extends State

# Смена фазы: босс оседает на кулаки, ядро открыто, затем рёв
@export var duration: float = 1.55

var boss # ancient_guardian.gd
var _time := 0.0

func enter() -> void:
	boss = entity
	boss.nav_agent.set_velocity(Vector3.ZERO)
	boss.set_tree_state("stagger")
	boss.core_exposed = true
	boss.sfx_hurt_voice.play_random()
	GameEvents.camera_shake_requested.emit(0.4, 0.25)
	_time = 0.0

func physics_update(delta: float) -> void:
	_time += delta
	boss.update_movement_animation(delta)
	if _time >= duration:
		transitioned.emit(self, "roar")

func exit() -> void:
	boss.core_exposed = false
