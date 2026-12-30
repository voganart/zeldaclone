extends State

## Раздулся, навёл линию прицела — и очередь «ту-ту-туу»: два быстрых семечка и одно крупное, медленное.
## За очередь ранит только одно семечко. Стреляет вне общей очереди врагов: иначе в толпе молчит.

const SEED := preload("res://entities/enemies/garden/garden_seed.gd")
const AIM_CLIP := 1.0 ## Выстрел в ролике attack, с
const REWIND := 0.87 ## Отсюда ролик повторяется на втором и третьем выстреле

@export_group("Burst")
@export var windup: float = 1.1 ## Вдох до первого выстрела, с
@export var lock: float = 0.35 ## За столько до выстрела прицел замирает
@export var shot_delays: Array[float] = [0.0, 0.26, 0.85] ## Ритм: когда вылетает каждое семечко после первого
@export var shot_speeds: Array[float] = [13.0, 13.0, 8.5]
@export var shot_sizes: Array[float] = [0.17, 0.17, 0.32]
@export var aim_speed: float = 5.0 ## Как быстро прицел ведёт героя
@export var recovery: float = 0.5

var hit_time := 1.0
var enemy: Enemy
var _time := 0.0
var _shot := 0
var _aim := Vector3.ZERO
var _burst := {} # Общее на очередь: ранила ли уже
var _marked := false
var _finished_at := -1.0
var _line: MeshInstance3D


func enter() -> void:
	enemy = entity as Enemy
	if not _line:
		_line = _make_line()
	_time = 0.0
	_shot = 0
	_burst = {"hit": false}
	_marked = false
	_finished_at = -1.0
	hit_time = windup
	if not AIDirector.is_in_player_view(enemy):
		hit_time *= 1.3
	enemy.attack_component.register_attack()
	enemy.say(enemy.sfx_attack_voice, true)
	enemy.play_strike(hit_time, AIM_CLIP)
	if is_instance_valid(enemy.player):
		_aim = _chest()


func physics_update(delta: float) -> void:
	_time += delta
	if _finished_at >= 0.0:
		if _time >= _finished_at:
			transitioned.emit(self, GameConstants.STATE_COMBAT_STANCE if is_instance_valid(enemy.player) else GameConstants.STATE_PATROL)
		return
	if not is_instance_valid(enemy.player):
		transitioned.emit(self, GameConstants.STATE_PATROL)
		return
	_shoot(delta)


func _shoot(delta: float) -> void:
	var next: float = hit_time + shot_delays[_shot]
	var left := next - _time
	# Второе семечко летит следом за первым, перед третьим прицел наводится заново
	var gap: float = INF if _shot == 0 else shot_delays[_shot] - shot_delays[_shot - 1]
	if left > lock and gap > lock:
		_aim = _aim.lerp(_chest(), 1.0 - exp(-aim_speed * delta))
		enemy.handle_rotation(delta, _aim, 9.0)
	_line.visible = gap > lock
	if _line.visible:
		_draw_line(left <= lock)
	if _shot == 0 and not _marked and left <= lock:
		_marked = true
		enemy.alert_indicator.play_attack_warning(0.4)
	if left > 0.0:
		return
	var from: Vector3 = enemy.muzzle()
	var seed_shot := SEED.new()
	seed_shot.setup(enemy, (_aim - from).normalized(), shot_speeds[_shot], shot_sizes[_shot], enemy.attack_component.attack_damage, _burst)
	enemy.get_parent().add_child(seed_shot)
	seed_shot.global_position = from
	seed_shot.reset_physics_interpolation()
	enemy.sfx_strike.play_random()
	if _shot > 0:
		enemy.anim.seek(REWIND, true)
	_shot += 1
	if _shot >= shot_delays.size():
		_line.visible = false
		_finished_at = _time + recovery


func _chest() -> Vector3:
	return enemy.player.global_position + Vector3.UP * 0.75


func _draw_line(locked: bool) -> void:
	var from: Vector3 = enemy.muzzle()
	var way := _aim - from
	var to := from + way.normalized() * (way.length() + 3.0)
	var wall: Dictionary = enemy.raycast(from, to, enemy.WALLS)
	if wall:
		to = wall.position
	var length := from.distance_to(to)
	var thick := 0.05 if locked else 0.025
	_line.global_transform = Transform3D(Basis.looking_at(to - from).scaled_local(Vector3(thick, thick, length)), (from + to) * 0.5)
	_line.transparency = 0.1 if locked else 0.55 + 0.2 * sin(_time * 18.0)


func _make_line() -> MeshInstance3D:
	var line := MeshInstance3D.new()
	line.mesh = BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.25, 0.12)
	line.material_override = material
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	line.top_level = true
	line.visible = false
	add_child(line)
	return line


# Удар по колонне выстрел не прерывает, пока она цела
func on_damage_taken(is_heavy: bool = false) -> void:
	if is_heavy and not enemy.is_dead():
		transitioned.emit(self, GameConstants.STATE_CHASE)


func exit() -> void:
	_line.visible = false
