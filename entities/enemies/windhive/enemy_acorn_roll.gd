extends State

## Прячется под шляпку и катится по прямой. Дорожка ложится заранее и больше не двигается.
## Перед обрывом тормозит сам, но если герой стоит у края — не успевает и падает.

enum Phase { TUCK, BALL, BRAKE }

@export_group("When")
@export var min_distance: float = 4.2 ## Ближе этого идёт боксировать, м
@export var max_distance: float = 10.0 ## Дальше не катится, м
@export var cooldown: float = 5.0 ## Отдых между перекатами, с

@export_group("Roll")
@export var tuck_time: float = 0.95 ## Сворачивается: время отойти в сторону, с
@export var lock_time: float = 0.5 ## За столько до старта дорожка ложится, с
@export var speed: float = 8.5 ## Скорость шара, м/с
@export var past_hero: float = 5.0 ## На сколько прокатывается дальше героя, м
@export var max_length: float = 14.0 ## Длиннее этого не катится, м
@export var ball_radius: float = 0.75 ## Ближе этого к середине шара задевает, м
@export var brake_time: float = 0.9 ## Остановился сам: раскрывается, это тоже окно для удара, с

@export_group("Edge")
@export var lure_distance: float = 2.2 ## Герой ближе этого к обрыву — жёлудь не успеет затормозить, м
@export var edge_margin: float = 1.0 ## За столько до обрыва останавливается сам, м

@export_group("Ram")
@export var ram_damage: float = 2.0 ## Урон другому врагу или ящику на пути
@export var ram_push: float = 8.0
@export var deflect_speed: float = 12.0 ## Скорость, если отбить ударом с неба, м/с
@export var deflect_length: float = 12.0 ## Докуда тогда летит, м
@export var deflect_damage: float = 1.0 ## Сколько здоровья теряет сам, когда отбили

const TELEGRAPH := preload("res://vfx/attack_telegraph/attack_telegraph.gd")
const WALL_MASK := 8 | 16 | 64 | 128 | 256
const PLAYER_BIT := 1
const CLIP_SPEED := 4.6 # При такой скорости шар в клипе roll не скользит, м/с
const SCAN_STEP := 0.5
const THINK_TIME := 0.25
const HEIGHT_GAP := 1.0
const FALL_CRASH := 1.2 # Упал ниже этого — разбился, а не покатился дальше
const BRAKE := 20.0 # Торможение, м/с²
const STUCK_TIME := 4.0
const DUST := 8
const DUST_TIME := 0.14

var enemy: Enemy
var heading := Vector3.FORWARD
var _phase := Phase.TUCK
var _time := 0.0
var _marked := false
var _hit_hero := false
var _deflected := false
var _runs_off := false ## Заманили: перед обрывом не тормозит
var _length := 0.0
var _travelled := 0.0
var _last_place := Vector3.ZERO
var _start_y := 0.0
var _mask := 0
var _dust := 0.0
var _ready_at := 0.0
var _think_at := 0.0
var _telegraph: TELEGRAPH


func is_ball() -> bool:
	return _phase == Phase.BALL


func is_deflected() -> bool:
	return _deflected


func faces(place: Vector3) -> bool:
	return enemy.flat(place - enemy.global_position).normalized().dot(heading) > 0.3


func wants_to_roll(who: Enemy) -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if now < _ready_at or now < _think_at:
		return false
	_think_at = now + THINK_TIME
	enemy = who
	if not is_instance_valid(enemy.player) or not enemy.is_on_floor() or not enemy.sees_player():
		return false
	var gap: Vector3 = enemy.player.global_position - enemy.global_position
	var distance: float = enemy.flat(gap).length()
	if distance < min_distance or distance > max_distance or absf(gap.y) > HEIGHT_GAP:
		return false
	var way: Vector3 = enemy.flat(gap).normalized()
	return _edge_distance(way, distance) >= distance - 0.6 and _wall_distance(way, distance - 0.6) == INF


func enter() -> void:
	enemy = entity as Enemy
	_phase = Phase.TUCK
	_time = 0.0
	_marked = false
	_hit_hero = false
	_deflected = false
	_runs_off = false
	_mask = enemy.collision_mask
	if not _telegraph:
		_telegraph = TELEGRAPH.new()
		add_child(_telegraph)
	enemy.nav_agent.set_velocity(Vector3.ZERO)
	enemy.play_action(&"tuck", tuck_time)
	enemy.say(enemy.sfx_attack_voice, true)
	enemy.attack_component.register_attack()
	_ready_at = Time.get_ticks_msec() / 1000.0 + cooldown * GameSettings.enemy_pause_factor()


func physics_update(delta: float) -> void:
	_time += delta
	match _phase:
		Phase.TUCK:
			_tuck(delta)
		Phase.BALL:
			_roll(delta)
		Phase.BRAKE:
			_slow_down(delta, BRAKE)
			if not enemy.ground_ahead(heading, 0.8):
				_slow_down(delta, 200.0)
			if _time > brake_time:
				transitioned.emit(self, GameConstants.STATE_CHASE)


func _tuck(delta: float) -> void:
	_slow_down(delta, 20.0)
	if not _marked:
		if is_instance_valid(enemy.player):
			enemy.handle_rotation(delta, enemy.player.global_position, 9.0)
		if _time >= tuck_time - lock_time:
			_aim()
	else:
		_telegraph.set_progress((_time - tuck_time + lock_time) / lock_time)
	if _time >= tuck_time:
		_telegraph.strike()
		_start_ball(speed)


func _aim() -> void:
	_marked = true
	enemy.alert_indicator.play_attack_warning(lock_time)
	heading = enemy.flat(enemy.global_basis.z).normalized()
	var to_hero := min_distance
	if is_instance_valid(enemy.player):
		to_hero = enemy.flat(enemy.player.global_position - enemy.global_position).dot(heading)
	_length = minf(to_hero + past_hero, max_length)
	var braking := speed * speed / (2.0 * BRAKE)
	var reach := _length + braking + edge_margin
	var edge := _edge_distance(heading, reach)
	if edge < reach:
		_runs_off = edge - to_hero < lure_distance
		_length = edge if _runs_off else maxf(edge - edge_margin - braking, 0.5)
	var full := edge if _runs_off else _length + braking
	var shown := minf(full, _wall_distance(heading, full))
	var ground: Vector3 = enemy.global_position
	var end := _ground(ground + heading * shown, ground.y)
	var along: Vector3 = (end - ground).normalized() if end != Vector3.INF else heading
	var right := Vector3.UP.cross(along).normalized()
	_telegraph.aim(Transform3D(Basis(right, along.cross(right), along), ground), 0.4, shown + (0.0 if _runs_off else ball_radius), ball_radius)
	_telegraph.appear()


func _start_ball(ball_speed: float) -> void:
	_phase = Phase.BALL
	_time = 0.0
	_travelled = 0.0
	_last_place = enemy.global_position
	_start_y = _last_place.y
	enemy.collision_mask = _mask & ~PLAYER_BIT # Шар проносится сквозь сбитого героя, а не толкает его перед собой
	enemy.play_loop(&"roll", ball_speed / CLIP_SPEED)
	enemy.say(enemy.sfx_strike, true)


func _roll(delta: float) -> void:
	var place: Vector3 = enemy.global_position
	_travelled += enemy.flat(place - _last_place).length()
	_last_place = place
	var grounded: bool = enemy.is_on_floor()
	if grounded and place.y < _start_y - FALL_CRASH:
		_crash()
		return
	if _time > STUCK_TIME: # Застрял: дальше не докатится
		_crash()
		return
	if _time > 0.05 and (_rammed_wall() or _rammed_enemy()):
		return
	if not _deflected:
		_touch_hero()
	var pace := deflect_speed if _deflected else speed
	enemy.velocity.x = heading.x * pace
	enemy.velocity.z = heading.z * pace
	enemy.rotation.y = atan2(heading.x, heading.z)
	_dust -= delta
	if grounded and _dust <= 0.0:
		_dust = DUST_TIME
		VfxPool.spawn_effect(DUST, place)
	if _travelled >= _length and grounded and not _runs_off:
		if _deflected:
			_crash()
		else:
			_open_up()


# Успел остановиться: сам раскрывается
func _open_up() -> void:
	_phase = Phase.BRAKE
	_time = 0.0
	enemy.collision_mask = _mask
	enemy.play_loop(&"idle")
	AIDirector.return_attack_token(enemy)


func _rammed_wall() -> bool:
	for i in enemy.get_slide_collision_count():
		var hit := enemy.get_slide_collision(i)
		if hit.get_normal().y > 0.5 or hit.get_normal().dot(heading) > -0.5:
			continue
		var body := hit.get_collider() as Node
		if body and body.has_method("take_damage") and not body is Player:
			body.take_damage(ram_damage, heading * ram_push + Vector3.UP * 2.0, true)
		_crash()
		return true
	return false


func _rammed_enemy() -> bool:
	for other: Node3D in get_tree().get_nodes_in_group(GameConstants.GROUP_ENEMIES):
		if other == enemy or other.is_dead():
			continue
		var gap: Vector3 = other.global_position - enemy.global_position
		if enemy.flat(gap).length() > ball_radius + 0.6 or absf(gap.y) > 1.2 or gap.dot(heading) < 0.0:
			continue
		other.take_damage(ram_damage, heading * ram_push + Vector3.UP * 4.0, true)
		_crash()
		return true
	return false


func _touch_hero() -> void:
	if _hit_hero or not is_instance_valid(enemy.player):
		return
	var gap: Vector3 = enemy.player.global_position - enemy.global_position
	if enemy.flat(gap).length() > ball_radius + 0.25 or absf(gap.y) > HEIGHT_GAP:
		return
	_hit_hero = true
	enemy.combat_component._apply_hit(enemy.player, false, enemy.global_position + heading * 0.6 + Vector3.UP * 0.6)


func _crash() -> void:
	VfxPool.spawn_effect(7, enemy.global_position + heading * 0.7 + Vector3.UP * 0.6)
	GameEvents.camera_shake_requested.emit(0.35, 0.18)
	enemy.sfx_heavy_hit.play_random()
	state_machine.states["crash"].direction = heading
	transitioned.emit(self, "crash")


## Удар с неба: летит прочь быстрее, сбивает своих и обрыва не боится
func deflect(direction: Vector3) -> void:
	heading = direction.normalized() if direction.length() > 0.1 else -heading
	_deflected = true
	_runs_off = false
	_length = deflect_length
	enemy.health_component.current_health = maxf(enemy.health_component.current_health - deflect_damage, 0.5)
	_start_ball(deflect_speed)
	VfxPool.spawn_effect(7, enemy.global_position + Vector3.UP * 0.6)


func on_damage_taken(is_heavy: bool = false) -> void:
	if is_heavy and _phase != Phase.BALL and not enemy.is_dead():
		state_machine.states["crash"].direction = -heading
		transitioned.emit(self, "crash")


func exit() -> void:
	enemy.collision_mask = _mask
	_telegraph.cancel()
	AIDirector.return_attack_token(enemy)


func _slow_down(delta: float, brake: float) -> void:
	enemy.velocity.x = move_toward(enemy.velocity.x, 0.0, brake * delta)
	enemy.velocity.z = move_toward(enemy.velocity.z, 0.0, brake * delta)


# Сколько вперёд есть земля; reach — её хватает
func _edge_distance(way: Vector3, reach: float) -> float:
	var place: Vector3 = enemy.global_position
	var y := place.y
	var passed := 0.0
	while passed < reach:
		passed = minf(passed + SCAN_STEP, reach)
		var ground := _ground(place + way * passed, y)
		if ground == Vector3.INF:
			return passed - SCAN_STEP
		y = ground.y
	return reach


func _ground(place: Vector3, y: float) -> Vector3:
	var hit: Dictionary = enemy.ray(Vector3(place.x, y + 0.9, place.z), Vector3(place.x, y - 0.9, place.z), 8 | 64)
	return hit.position if hit else Vector3.INF


func _wall_distance(way: Vector3, reach: float) -> float:
	var from: Vector3 = enemy.global_position + Vector3.UP * 0.6
	var hit: Dictionary = enemy.ray(from, from + way * reach, WALL_MASK)
	return from.distance_to(hit.position) if hit and hit.normal.y < 0.6 else INF
