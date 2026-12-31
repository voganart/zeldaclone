extends StaticBody3D

## Отголосок: прозрачный Тико. Идёт по его следу с отставанием и повторяет позы.
## helper — помогает: стоит на плитах (echo_plate.gd) там, где недавно стоял ты.
## angry — повторяет и удары: через delay бьёт туда, где ударил ты. Красная метка лежит заранее. Его можно победить.

signal died

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const TRAIL := preload("res://levels/components/Blockout/level_07/echo_trail.gd")
const GROUP := &"echo_shades"
const HELP := Color(0.74, 0.62, 1.0)
const ANGER := Color(1.0, 0.3, 0.62)
const SEEN := 45.0 ## Дальше от героя стоит без движения
const CATCH_UP := 15.0 ## Так быстро догоняет след, м/с
const SND_WINDUP: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/echo_shade/windup_01.wav"), preload("res://assets/audio/sfx/monsters/echo_shade/windup_02.wav"), preload("res://assets/audio/sfx/monsters/echo_shade/windup_03.wav")]
const SND_STRIKE: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/echo_shade/strike_01.wav"), preload("res://assets/audio/sfx/monsters/echo_shade/strike_02.wav"), preload("res://assets/audio/sfx/monsters/echo_shade/strike_03.wav")]
const SND_HURT: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/echo_shade/hurt_01.wav"), preload("res://assets/audio/sfx/monsters/echo_shade/hurt_02.wav"), preload("res://assets/audio/sfx/monsters/echo_shade/hurt_03.wav")]
const SND_BYE: Array[AudioStream] = [preload("res://assets/audio/sfx/monsters/echo_shade/death_01.wav"), preload("res://assets/audio/sfx/monsters/echo_shade/death_02.wav")]
const PERSONAL := 1.15 ## Ближе к герою не подходит

@export_enum("helper", "angry") var kind := "angry"
@export var delay := 2.0 ## Насколько отстаёт, с
@export var zone := Vector3(18.0, 5.0, 18.0) ## Повторяет путь внутри этой зоны вокруг своего места, снаружи стоит и ждёт
@export var zone_shift := Vector3.ZERO ## Середина зоны от места
@export var health := 5.0
@export var warn := 1.0 ## Столько лежит метка до удара
@export var damage := 1.0

var is_awake := false
var bestiary_id := &"echo_shade" ## Страница в дневнике, только у злого

var _home: Transform3D
var _trail: Node
var _model: Node3D
var _paints: Array[ShaderMaterial] = []
var _seen := 0
var _marks: Array[Dictionary] = []


func _ready() -> void:
	collision_layer = 16 if kind == "angry" else 0
	collision_mask = 0
	_home = global_transform
	add_to_group(GROUP)
	if kind == "angry":
		add_to_group(&"bestiary")
	LOOK.solid(self, Vector3(0.9, 1.6, 0.9), Vector3.UP * 0.8)
	_start.call_deferred()


func _start() -> void:
	_trail = TRAIL.of(self)
	var light := OmniLight3D.new()
	light.light_color = _color()
	light.light_energy = 1.1
	light.omni_range = 5.0
	light.position.y = 1.4
	add_child(light)


func _color() -> Color:
	return HELP if kind == "helper" else ANGER


func _build() -> void:
	var look := TRAIL.paint(_color())
	_paints = [look.next_pass]
	_model = _trail.make_ghost(look)
	add_child(_model)
	_trail.get_player().add_collision_exception_with(self) # Бить можно, толкаться нельзя


func _physics_process(delta: float) -> void:
	if not _trail or not _trail.is_ready() or health <= 0.0:
		return
	if not _model:
		_build()
		_show(_trail.rest, _home)
		_seen = _trail.tick
	if _home.origin.distance_to(_trail.get_player().global_position) > SEEN:
		return
	_follow(delta)
	if kind == "angry":
		_read_strikes()
		_count_marks()


func _follow(delta: float) -> void:
	var shot: Dictionary = _trail.frame(int(delay * Engine.physics_ticks_per_second))
	is_awake = not shot.is_empty() and _inside(shot["at"].origin)
	var goal: Transform3D = shot["at"] if is_awake else _home
	var spot := global_position.move_toward(goal.origin, CATCH_UP * delta)
	# Герой стоит на том же месте — встаёт рядом, а не внутрь него
	var hero: Vector3 = _trail.get_player().global_position
	var away := (spot - hero) * Vector3(1.0, 0.0, 1.0)
	if away.length() < PERSONAL and absf(spot.y - hero.y) < 1.5:
		var side: Vector3 = away.normalized() if away.length() > 0.3 else goal.basis.x.normalized()
		spot = Vector3(hero.x, spot.y, hero.z) + side * PERSONAL
	_show(shot if is_awake else _trail.rest, Transform3D(goal.basis, spot))


func _show(shot: Dictionary, at: Transform3D) -> void:
	global_position = at.origin
	_model.global_transform = at
	_trail.apply(_model, shot)


func _inside(point: Vector3) -> bool:
	var way := (point - _home.origin - zone_shift).abs()
	return way.x < zone.x * 0.5 and way.y < zone.y * 0.5 and way.z < zone.z * 0.5


## Удары героя, которые пора объявить
func _read_strikes() -> void:
	for strike: Dictionary in _trail.strikes:
		var due: int = strike["tick"] + int((delay - warn) * Engine.physics_ticks_per_second)
		if strike["tick"] <= _seen or due > _trail.tick:
			continue
		_seen = strike["tick"]
		if is_awake and _inside(strike["spot"]):
			_put_mark(strike["spot"], strike["radius"], warn)


func _put_mark(spot: Vector3, radius: float, time: float) -> void:
	_sound(_voice()[0])
	_marks.append({"spot": spot, "radius": radius, "at": _trail.tick + int(time * Engine.physics_ticks_per_second), "view": LOOK.ring(self, radius, spot)})


func _count_marks() -> void:
	for mark: Dictionary in _marks.duplicate():
		if _trail.tick >= mark["at"]:
			mark["view"].queue_free()
			_marks.erase(mark)
			_hit(mark["spot"], mark["radius"])


func _hit(spot: Vector3, radius: float) -> bool:
	var player: Player = _trail.get_player()
	VfxPool.spawn_effect(12, spot + Vector3.UP * 0.2)
	_sound(_voice()[1])
	var way := player.global_position - spot
	if (way * Vector3(1.0, 0.0, 1.0)).length() > radius or absf(way.y) > 1.6:
		return false
	var push := (player.global_position - global_position) * Vector3(1.0, 0.0, 1.0)
	player.take_damage(damage, (push.normalized() if push.length() > 0.1 else Vector3.BACK) * 6.0)
	return true


func take_damage(amount: float, _force: Vector3, _heavy: bool = false) -> void:
	if health <= 0.0 or kind == "helper":
		return
	health -= amount
	_flash()
	if health <= 0.0:
		vanish()
	else:
		_sound(_voice()[2])


## Замах, удар, боль, прощание
func _voice() -> Array:
	return [SND_WINDUP, SND_STRIKE, SND_HURT, SND_BYE]


func _sound(list: Array[AudioStream], volume_db := 0.0) -> void:
	AudioManager.play_sfx_3d(list.pick_random(), global_position + Vector3.UP, true, volume_db)


func _flash() -> void:
	for look in _paints:
		var tween := create_tween()
		tween.tween_property(look, "shader_parameter/glow", 3.0, 0.05)
		tween.tween_property(look, "shader_parameter/glow", 1.0, 0.2)


func vanish(time := 0.45) -> void:
	health = 0.0
	collision_layer = 0
	for mark: Dictionary in _marks:
		mark["view"].queue_free()
	_marks.clear()
	died.emit()
	_sound(_voice()[3])
	var tween := create_tween()
	tween.tween_property(_model, "scale", Vector3(1.15, 1.25, 1.15), time * 0.4)
	for look in _paints:
		tween.parallel().tween_property(look, "shader_parameter/body", 0.0, time)
		tween.parallel().tween_property(look, "shader_parameter/color:a", 0.0, time)
	tween.tween_callback(queue_free)
