extends State

## Поскользнулся: проехал по луже, шлёпнулся на спину и вскочил. Пока лежит — не управляется и уязвим.
## Поза — жест slip поверх обычных анимаций (hero_reactions.gd): в бег и стойку она уходит сама.

@export var slide_friction: float = 7.0 ## Как быстро гаснет скольжение, м/с²
@export var fall_time: float = 0.3 ## Когда спина касается земли, с
@export var control_time: float = 1.12 ## Когда герой снова слушается, с
@export var immunity: float = 1.5 ## Столько после подъёма не скользит, с

var player: Player
var _time := 0.0
var _landed := false
var _ready_at := 0


func can_slip() -> bool:
	return Time.get_ticks_msec() >= _ready_at


func enter() -> void:
	player = entity as Player
	_time = 0.0
	_landed = false
	player.is_running = false
	player.is_auto_running = false
	player.is_trying_to_run = false
	player.current_movement_blend = 0.0
	player.set_locomotion_blend(0.0)
	player.reactions.play(&"slip", true)
	player.sfx_roll.play_random()


func physics_update(delta: float) -> void:
	_time += delta
	player.apply_gravity(delta)
	player.velocity.x = move_toward(player.velocity.x, 0.0, absf(player.velocity.normalized().x) * slide_friction * delta)
	player.velocity.z = move_toward(player.velocity.z, 0.0, absf(player.velocity.normalized().z) * slide_friction * delta)
	if not _landed and _time >= fall_time:
		_landed = true
		player.sfx_land.play_random()
		VfxPool.spawn_effect(13, player.global_position + Vector3.UP * 0.1)
		GameEvents.camera_shake_requested.emit(0.3, 0.15)
	if player.is_knockbacked or _time >= control_time:
		transitioned.emit(self, GameConstants.STATE_MOVE)
	elif not player.is_on_floor():
		transitioned.emit(self, GameConstants.STATE_AIR)


func exit() -> void:
	_ready_at = Time.get_ticks_msec() + int(immunity * 1000.0)
