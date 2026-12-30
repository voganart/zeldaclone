extends Node3D

## Ударное кольцо: бежит по земле от кулаков босса, перепрыгивается.
## Кольца лежат в запасе у босса: launch() запускает, погасшее ждёт следующего удара.

@export var speed: float = 5.0
@export var start_radius: float = 2.3
@export var max_radius: float = 13.0
@export var damage: float = 1.0
@export var half_width: float = 0.35 ## Полуширина опасной полосы; столько же занимает огонь (HALF в шейдере)
@export var danger_height: float = 0.45 ## Ступни выше — кольцо проходит под ногами
@export var knockback: float = 6.0

const RETURN_RADIUS := 8.0 # Отсюда возвратное кольцо поворачивает к Стражу
const RETURN_PAUSE := 0.4
const COOL_TIME := 0.9 # После конца пути дотлевают трещины

var active := false
var running := false
var boss # ancient_guardian.gd: общая пауза между попаданиями
var _radius := 0.0
var _last_radius := 0.0
var _cooling := 0.0
var _returning := false
var _heading := 1.0
var _pause := 0.0

@onready var _wave := $Wave

func _ready() -> void:
	set_process(false)
	set_physics_process(false)

## returning — добежит до RETURN_RADIUS, замрёт и пойдёт обратно
func launch(center: Vector3, returning: bool = false) -> void:
	global_position = center
	_radius = start_radius
	_last_radius = start_radius
	_cooling = 0.0
	_returning = returning
	_heading = 1.0
	_pause = 0.0
	active = true
	running = true
	_wave.launch(speed, max_radius)
	set_process(true)
	set_physics_process(true)
	_process(0.0)

func prewarm(spot: Vector3) -> void:
	global_position = spot
	_wave.prewarm()

func stop() -> void:
	active = false
	running = false
	_wave.stop()
	set_process(false)
	set_physics_process(false)

func _physics_process(delta: float) -> void:
	_last_radius = _radius
	if _pause > 0.0:
		_pause -= delta
	else:
		_radius += speed * delta * _heading
	if _returning and _heading > 0.0 and _radius >= RETURN_RADIUS:
		_heading = -1.0
		_pause = RETURN_PAUSE
		active = true
	if _radius >= max_radius or (_heading < 0.0 and _radius <= start_radius):
		active = false
		_cooling += delta
		if _cooling >= COOL_TIME:
			stop()
		return
	if active:
		_try_hit()

func _process(_delta: float) -> void:
	var front := lerpf(_last_radius, _radius, Engine.get_physics_interpolation_fraction())
	# К концу пути огонь ниже, но виден, пока бьёт
	var level := lerpf(0.65, 1.0, clampf(max_radius - front, 0.0, 1.0))
	var gone := front >= max_radius or _cooling > 0.0
	_wave.advance(front, 0.0 if gone else level)

func _try_hit() -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Node3D
	if not player:
		return
	var to_player := player.global_position - global_position
	var height := to_player.y
	to_player.y = 0.0
	if absf(to_player.length() - _radius) > half_width or height > danger_height or height < -1.0:
		return
	active = false
	var push := to_player.normalized() * knockback
	push.y = 3.0
	if boss == null or (is_instance_valid(boss) and boss.claim_hit()):
		player.take_damage(damage, push, true)
