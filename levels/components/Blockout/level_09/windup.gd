extends AnimatableBody3D

## Заводной голем (заглушка): ходит за героем и бьёт в метку. Побей его — заклинит: звёзды, ключ мигает. Тогда удар сзади выбивает ключ.

signal stopped
signal placed ## Голем-мост встал на своё место

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const SHIELD := preload("res://vfx/guard_shield/guard_shield.gd")
const PROMPT := preload("res://common/interaction/InteractionArea.tscn")
const SND_WINDUP: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/golem/windup_01.wav"), preload("res://assets/audio/sfx/monsters/golem/windup_02.wav"), preload("res://assets/audio/sfx/monsters/golem/windup_03.wav")]
const SND_STRIKE: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/golem/strike_01.wav"), preload("res://assets/audio/sfx/monsters/golem/strike_02.wav"), preload("res://assets/audio/sfx/monsters/golem/strike_03.wav")]
const SND_HIT: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/golem/hit_01.wav"), preload("res://assets/audio/sfx/monsters/golem/hit_02.wav"), preload("res://assets/audio/sfx/monsters/golem/hit_03.wav")]
const SND_JAM: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/golem/hurt_01.wav"), preload("res://assets/audio/sfx/monsters/golem/hurt_02.wav"), preload("res://assets/audio/sfx/monsters/golem/hurt_03.wav")]
const SND_OFF: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/golem/death_01.wav"), preload("res://assets/audio/sfx/monsters/golem/death_02.wav")]

@export var sleepy := false ## Стоит спиной и не бьёт: на ней показываем, где ключ
@export var watch := 8.0 ## Дальше этого от своего места героя не замечает
@export var leash := 4.0 ## Дальше этого от места не отходит
@export var speed := 3.2
@export var turn := 110.0 ## Градусов в секунду
@export var windup := 0.6
@export var rest := 0.9 ## После удара стоит и не поворачивается
@export var armor := 5.0 ## Столько урона до заклинивания
@export var jam_time := 3.5 ## Столько стоит заклиненный, потом заводится снова
@export var persistent_id: StringName ## Выключен один раз — после смерти героя так и стоит

@export_group("Bridge") ## Вставил выбитый ключ — идёт по route и встаёт в последней точке опорой моста
@export var route := PackedVector3Array() ## Места на уровне, не от голема. Пусто — обычный голем
@export var pad := 3.2 ## Ширина площадки на голове
@export var walk_speed := 5.0

var bestiary_id := &"clockwork_golem" ## Страница в дневнике, одна с большим
var is_stopped := false
var is_cleared := false ## Для mover.gd: дверь уже открыта
var is_placed := false

var _home: Vector3
var _busy := false
var _key: Node3D
var _paint: StandardMaterial3D
var _gold: StandardMaterial3D
var _stars: Node3D
var _armor := 0.0
var _jam := 0.0
var _step := -1 ## К какой точке route идёт
var _prompt: InteractionArea


func _ready() -> void:
	collision_layer = 16
	collision_mask = 0
	sync_to_physics = false
	_home = global_position
	add_to_group(&"bestiary")
	_paint = LOOK.paint(Color(0.45, 0.62, 0.7))
	LOOK.solid(self, Vector3(1.5, 1.8, 1.3), Vector3.UP * 0.9)
	LOOK.box(self, Vector3(1.5, 1.8, 1.3), Vector3.UP * 0.9, _paint)
	LOOK.box(self, Vector3(1.0, 0.3, 0.1), Vector3(0.0, 1.35, -0.68), LOOK.paint(Color(1.0, 0.4, 0.3), 1.0)) # Глаза
	_key = Node3D.new()
	_key.position = Vector3(0.0, 1.0, 0.65)
	add_child(_key)
	_armor = armor
	_gold = LOOK.paint(Color(1.0, 0.8, 0.25), 0.5)
	_add_stars()
	LOOK.box(_key, Vector3(0.12, 0.12, 0.5), Vector3(0.0, 0.0, 0.25), _gold)
	LOOK.box(_key, Vector3(0.9, 0.4, 0.12), Vector3(0.0, 0.0, 0.5), _gold)
	stopped.connect(_on_stopped)
	if not persistent_id.is_empty() and SaveManager.is_persistent_id_complete(PlayerData.visit_id(persistent_id)):
		is_stopped = true
		is_cleared = true
		_paint.albedo_color = Color(0.4, 0.4, 0.43)
		_key.hide()


func _physics_process(delta: float) -> void:
	if is_stopped:
		if _step >= 0:
			_walk(delta)
		return
	if _jam > 0.0:
		_jam -= delta
		var beat := absf(sin(_jam * 7.0))
		_key.scale = Vector3.ONE * (1.0 + beat * 0.45)
		_gold.emission_energy_multiplier = 0.5 + beat * 4.0
		_stars.rotate_y(delta * 5.0)
		if _jam <= 0.0:
			_unjam()
		return
	_key.rotation.z += delta * 3.0
	var player := get_tree().get_first_node_in_group("player") as Player
	if sleepy or _busy or not player:
		return
	var goal := player.global_position
	if (goal - _home).length() > watch or absf(goal.y - _home.y) > 2.5:
		goal = _home
	var way := (goal - global_position) * Vector3(1.0, 0.0, 1.0)
	if way.length() < 0.3:
		return
	var angle := angle_difference(rotation.y, atan2(-way.x, -way.z))
	rotation.y += clampf(angle, -deg_to_rad(turn) * delta, deg_to_rad(turn) * delta)
	if absf(angle) > 0.4:
		return
	if goal != _home and way.length() < 2.4:
		_strike(player)
		return
	var next := global_position + way.normalized() * speed * delta
	if ((next - _home) * Vector3(1.0, 0.0, 1.0)).length() < leash:
		global_position = next


func _strike(player: Player) -> void:
	_busy = true
	var spot := global_position - global_basis.z * 1.8
	var mark := LOOK.ring(self, 1.4, spot)
	_sound(_voice()[0])
	await get_tree().create_timer(windup).timeout
	mark.queue_free()
	if not is_stopped and _jam <= 0.0:
		_sound(_voice()[1])
	if not is_stopped and _jam <= 0.0 and is_instance_valid(player) and (player.global_position - spot).length() < 1.5:
		player.take_damage(1.0, -global_basis.z * 7.0)
	await get_tree().create_timer(rest).timeout
	_busy = false


## Завод, удар, звон, заклинило, выключился
func _voice() -> Array:
	return [SND_WINDUP, SND_STRIKE, SND_HIT, SND_JAM, SND_OFF]


func _sound(list: Array[AudioStream], volume_db := 0.0) -> void:
	AudioManager.play_sfx_3d(list.pick_random(), global_position + Vector3.UP, true, volume_db)


func _add_stars() -> void:
	if not SHIELD._star:
		SHIELD._build_shared()
	_stars = Node3D.new()
	_stars.position.y = 2.4
	_stars.visible = false
	add_child(_stars)
	for i in 3:
		var star := MeshInstance3D.new()
		star.mesh = SHIELD._star
		star.material_override = SHIELD._star_material
		star.position = Vector3(0.7, 0.0, 0.0).rotated(Vector3.UP, TAU * i / 3.0)
		_stars.add_child(star)


func _unjam() -> void:
	_jam = 0.0
	_armor = armor
	_stars.hide()
	_key.scale = Vector3.ONE
	_gold.emission_energy_multiplier = 0.5


func take_damage(amount: float, _force: Vector3, _heavy: bool = false) -> void:
	if is_stopped:
		return
	_sound(_voice()[2])
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if not sleepy and _jam <= 0.0:
		_armor -= amount
		if _armor <= 0.0:
			_jam = jam_time
			_sound(_voice()[3], 2.0)
			_stars.show()
		return
	if to_local(player.global_position).z < 0.3:
		return # Ключ сзади
	is_stopped = true
	_sound(_voice()[4], 2.0)
	_unjam()
	_paint.albedo_color = Color(0.4, 0.4, 0.43)
	_key.top_level = true
	_key.global_position = global_position + Vector3.UP * 1.2 + global_basis.z
	var tween := create_tween()
	tween.tween_property(_key, "global_position:y", global_position.y + 3.2, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(_key, "global_position:y", global_position.y + 0.2, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(stopped.emit)


func _on_stopped() -> void:
	is_cleared = true
	if not persistent_id.is_empty():
		SaveManager.complete_persistent_id(PlayerData.visit_id(persistent_id))
	if route.is_empty():
		return
	_prompt = PROMPT.instantiate()
	_prompt.position.y = 0.4
	add_child(_prompt)
	var near := SphereShape3D.new() # Голем толстый: достаём с любого бока
	near.radius = 2.6
	(_prompt.get_node("CollisionShape3D") as CollisionShape3D).shape = near
	_prompt.set_prompt("interact", "blockout_wind_key")
	_prompt.interact_callable = _wind


func _wind() -> void:
	if _step >= 0:
		return
	_step = 0
	_prompt.queue_free()
	_key.top_level = false
	_key.position = Vector3(0.0, 1.0, 0.65)
	_key.rotation = Vector3.ZERO
	_paint.albedo_color = Color(0.45, 0.75, 0.55)
	_sound(_voice()[0])


func _walk(delta: float) -> void:
	if is_placed:
		return
	_key.rotation.z += delta * 8.0
	var goal := route[_step]
	var way := (goal - global_position) * Vector3(1.0, 0.0, 1.0)
	if way.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-way.x, -way.z), minf(delta * 8.0, 1.0))
	global_position = global_position.move_toward(goal, walk_speed * delta)
	if not global_position.is_equal_approx(goal):
		return
	_step += 1
	if _step < route.size():
		return
	is_placed = true
	rotation.y = 0.0
	collision_layer = 8
	LOOK.solid(self, Vector3(pad, 0.3, pad), Vector3.UP * 1.85)
	LOOK.box(self, Vector3(pad, 0.3, pad), Vector3.UP * 1.85, LOOK.paint(Color(1.0, 0.8, 0.25), 0.4))
	GameEvents.camera_shake_requested.emit(0.25, 0.2)
	placed.emit()
