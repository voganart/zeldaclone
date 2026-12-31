extends StaticBody3D

## Поливалка оранжереи. В третьей фазе у неё встают корни; срубил — бей по маховику, и она льёт на Цветок.
## Круг под ней показывает, сколько воды осталось.

signal opened
signal dried

const ROOT := preload("res://entities/enemies/garden/flower/flower_root.tscn")
const SND_TURN: Array[AudioStream] = [preload("res://assets/audio/sfx/water/bulk_up.wav")]
const SND_DRY: Array[AudioStream] = [preload("res://assets/audio/sfx/water/bulk_down.wav")]
const SND_WATER: Array[AudioStream] = [preload("res://assets/audio/sfx/water/splash_01.wav"), preload("res://assets/audio/sfx/water/splash_02.wav"), preload("res://assets/audio/sfx/water/splash_03.wav")]

var is_open := false

var _ready_to_turn := false
var _roots: Array[Node3D] = []
var _left := 0.0
var _whole := 1.0
var _splash := 0.0

@onready var _anim: AnimationPlayer = $Model/AnimationPlayer
@onready var _water: GPUParticles3D = $Water
@onready var _ring: MeshInstance3D = $Ring


func _ready() -> void:
	_water.emitting = false
	_ring.visible = false
	_anim.play("idle")


## Третья фаза: корни закрывают кран
func guard(count: int, look: RefCounted) -> void:
	_ready_to_turn = true
	_show_ring(1.0, 0.0)
	for i in count:
		var root := ROOT.instantiate()
		get_parent().add_child(root)
		root.global_position = to_global(Vector3((i - (count - 1) * 0.5) * 0.85, 0.0, 1.15))
		root.setup(look)
		root.cut_down.connect(func(cut: Node3D) -> void: _roots.erase(cut))
		_roots.append(root)


func take_damage(_amount: float, _knockback: Vector3, _is_heavy: bool = false) -> void:
	if not _ready_to_turn or is_open:
		return
	if not _roots.is_empty(): # Маховик зажат корнями
		_anim.play("spray", 0.05)
		_anim.queue("idle")
		return
	is_open = true
	_anim.play("open", 0.1)
	_anim.queue("spray")
	_water.emitting = true
	AudioManager.play_sfx_3d(SND_TURN[0], global_position, true, 4.0)
	opened.emit()


## Столько ещё льёт; зовёт зал сразу после opened
func pour(time: float) -> void:
	_whole = time
	_left = time


## Последний кран: теперь вода не кончится
func pour_forever() -> void:
	_left = INF
	_ring.visible = false


func close() -> void:
	_ready_to_turn = false
	_water.emitting = false
	_ring.visible = false
	for root in _roots:
		if is_instance_valid(root):
			root.leave()
	_roots.clear()
	if is_open:
		is_open = false
		_anim.play("close", 0.2)
		_anim.queue("idle")


func _process(delta: float) -> void:
	if not is_open:
		return
	_splash -= delta
	if _splash <= 0.0:
		_splash = 0.8
		AudioManager.play_sfx_3d(SND_WATER.pick_random(), global_position, true, -8.0)
	if _left == INF:
		return
	_left -= delta
	_show_ring(_left / _whole, 1.0)
	if _left <= 0.0:
		is_open = false
		_water.emitting = false
		_anim.play("close", 0.2)
		_anim.queue("idle")
		_show_ring(1.0, 0.0)
		AudioManager.play_sfx_3d(SND_DRY[0], global_position)
		dried.emit()


func _show_ring(share: float, fill: float) -> void:
	_ring.visible = true
	_ring.set_instance_shader_parameter("half_angle", PI * share if share < 0.999 else 4.0)
	_ring.set_instance_shader_parameter("progress", fill)
