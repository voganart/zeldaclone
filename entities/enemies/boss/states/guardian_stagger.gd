extends State

# Щит разбит: Страж осел на кулаки, ядро открыто. Кончилось время или отмеренный урон — рёв
@export var duration: float = 3.1
@export var reel_time: float = 0.56 ## Кадр 17 анимации: опустился на кулаки
@export var kneel_length: float = 0.5 ## Столько анимации длится поза на кулаках; растягиваем её на всю оглушку
@export var leave_delay: float = 0.22 ## Последний удар должен прозвучать, прежде чем он вскочит

const SPEED := "parameters/StaggerSpeed/scale"

var boss # ancient_guardian.gd
var _time := 0.0
var _leaving := 0.0

func enter() -> void:
	boss = entity
	boss.nav_agent.set_velocity(Vector3.ZERO)
	boss.velocity = Vector3.ZERO
	boss.anim_tree.set(SPEED, 1.0)
	boss.set_tree_state("stagger")
	boss.core_exposed = true
	boss.sfx_hurt_voice.play_random()
	_time = 0.0
	_leaving = leave_delay

func physics_update(delta: float) -> void:
	_time += delta
	boss.update_movement_animation(delta)
	if _time >= reel_time:
		boss.anim_tree.set(SPEED, kneel_length / (duration - reel_time))
	if boss.window_spent:
		_leaving -= delta
	if _time >= duration or _leaving <= 0.0:
		transitioned.emit(self, "roar")

func exit() -> void:
	boss.core_exposed = false
