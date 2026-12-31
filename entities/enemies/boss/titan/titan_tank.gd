extends Node3D

## Бак с водой на цепи и рычаг. Начало координат — на полу под баком, рычаг в сторону +Z.
## Рычаг дёргают кнопкой или ударом; вылитый бак наполняется сам. Синий круг на полу — куда льётся вода.
## Пока под баком кулак Титана (is_called), круг мигает, а над рычагом прыгает стрелка: дёргай.

signal poured

const SHAPES := preload("res://entities/enemies/boss/titan/titan_shapes.gd")
const SND_PULL := preload("res://assets/audio/sfx/water/bulk_up.wav")
const SND_POUR: Array[AudioStream] = [preload("res://assets/audio/sfx/water/splash_01.wav"), preload("res://assets/audio/sfx/water/splash_03.wav")]
const SND_FULL := preload("res://assets/audio/sfx/water/bulk_down.wav")
const SND_EMPTY := preload("res://assets/audio/sfx/combat/punch_hit_prop_01.wav")
const LEVER := Vector3(0, 0, 5.0)
const HIGH := 7.2 ## Дно бака
const WATER := Color("#3fb8ee")
const CALL := Color("#e8fbff")
const DROPS := 3
const DROP_TIME := 1.5

@export var refill_time := 20.0
@export var pour_time := 1.4 ## Столько льётся: рычаг можно дёрнуть чуть раньше кулака
@export var ring := 3.4 ## Нарисованный круг
@export var radius := 4.4 ## Кулак ближе этого к середине — остужен: чуть щедрее круга

var is_pouring := false
var is_full := true
var is_called := false

var _time := 0.0
var _handle: Node3D
var _level: MeshInstance3D
var _stream: MeshInstance3D
var _knob := SHAPES.paint(WATER, true)
var _ring_paint := SHAPES.paint(Color(WATER, 0.8), true)
var _pool_paint := SHAPES.paint(Color(WATER, 0.2), true)
var _arrow: Node3D
var _drops: Array[MeshInstance3D] = []
var _clock := 0.0

@onready var _area: InteractionArea = $InteractionArea


func _ready() -> void:
	var iron := SHAPES.paint(Color("#5a5670"))
	var wood := SHAPES.paint(Color("#8f6a58"))
	for x: float in [-4.4, 4.4]: # Опоры по бокам: за рычагом камере должно быть чисто
		SHAPES.box(self, Vector3(0.7, 10.6, 0.7), iron, Vector3(x, 5.3, 6.4))
	SHAPES.box(self, Vector3(9.5, 0.6, 0.6), iron, Vector3(0, 10.4, 6.4))
	SHAPES.box(self, Vector3(0.6, 0.6, 6.8), iron, Vector3(0, 10.4, 3.3))
	for x: float in [-1.0, 1.0]:
		SHAPES.box(self, Vector3(0.12, 1.6, 0.12), iron, Vector3(x, 9.6, 0))
	SHAPES.tube(self, 1.3, 1.6, 1.7, wood, Vector3(0, HIGH + 0.85, 0))
	SHAPES.tube(self, 1.45, 1.5, 0.2, iron, Vector3(0, HIGH + 0.5, 0))
	_level = SHAPES.tube(self, 1.64, 1.64, 1.0, SHAPES.paint(WATER, true), Vector3(0, HIGH + 1.2, 0)) # Полоса воды видна снаружи
	_stream = SHAPES.tube(self, 0.9, 0.6, HIGH, SHAPES.paint(Color(WATER, 0.5), true), Vector3(0, HIGH * 0.5, 0))
	_stream.visible = false
	var hoop := TorusMesh.new()
	hoop.inner_radius = ring - 0.45
	hoop.outer_radius = ring - 0.15
	hoop.rings = 40
	hoop.ring_segments = 6
	SHAPES.part(self, hoop, _ring_paint, Vector3(0, 0.07, 0)).scale.y = 0.2
	SHAPES.tube(self, ring - 0.4, ring - 0.4, 0.02, _pool_paint, Vector3(0, 0.07, 0), 40)
	for i in DROPS: # Капает из бака в круг: видно, что там вода и куда она польётся
		_drops.append(SHAPES.ball(self, 0.13, SHAPES.paint(WATER, true), Vector3.ZERO))
	_arrow = Node3D.new()
	add_child(_arrow)
	SHAPES.tube(_arrow, 0.0, 0.5, 0.7, SHAPES.paint(CALL, true), Vector3(0, 0.35, 0), 4)
	SHAPES.box(_arrow, Vector3(0.28, 0.7, 0.28), SHAPES.paint(CALL, true), Vector3(0, 1.0, 0))
	_arrow.visible = false
	SHAPES.box(self, Vector3(0.8, 0.7, 0.6), iron, LEVER + Vector3(0, 0.35, 0))
	_handle = Node3D.new()
	_handle.position = LEVER + Vector3(0, 0.6, 0)
	add_child(_handle)
	SHAPES.box(_handle, Vector3(0.16, 1.2, 0.16), wood, Vector3(0, 0.6, 0))
	SHAPES.ball(_handle, 0.27, _knob, Vector3(0, 1.3, 0))
	_handle.rotation.x = 0.5
	_area.interact_callable = pull
	$Lever.struck.connect(func(_amount: float, _heavy: bool, _hammer: bool) -> void: pull())
	_show_level(1.0)


func pull() -> void:
	if not is_full:
		AudioManager.play_sfx_3d(SND_EMPTY, to_global(LEVER), true, -4.0)
		return
	is_full = false
	is_pouring = true
	_time = 0.0
	AudioManager.play_sfx_3d(SND_PULL, to_global(LEVER), true, 2.0)
	AudioManager.play_sfx_3d(SND_POUR[0], global_position, true, 5.0)
	VfxPool.spawn_effect(13, global_position)
	create_tween().tween_property(_handle, "rotation:x", -0.6, 0.15)
	poured.emit()


## Победа: льёт, пока Титан остывает
func pour_out() -> void:
	is_full = true
	pull()


func _process(delta: float) -> void:
	_clock += delta
	for i in DROPS:
		var part := fposmod(_clock / DROP_TIME + float(i) / DROPS, 1.0)
		_drops[i].visible = is_full
		_drops[i].position = Vector3([0.5, -0.7, 0.1][i], HIGH * (1.0 - part * part), [-0.3, 0.2, 0.7][i])
	_arrow.visible = is_called
	_arrow.position = LEVER + Vector3(0, 2.4 + 0.3 * absf(sin(_clock * 6.0)), 0)
	var blink := 0.5 + 0.5 * sin(_clock * 12.0) if is_called else 0.0
	var color := WATER.lerp(CALL, blink)
	_ring_paint.albedo_color = Color(color, 0.85 if is_full else 0.15)
	_pool_paint.albedo_color = Color(color, (0.2 + 0.3 * blink) if is_full else 0.0)
	_knob.albedo_color = color if is_full else Color("#6a6878")


func _physics_process(delta: float) -> void:
	if is_full:
		return
	_time += delta
	if is_pouring:
		_stream.visible = true
		_stream.scale = Vector3(1.0 + 0.08 * sin(_time * 40.0), 1.0, 1.0 + 0.08 * cos(_time * 34.0))
		_show_level(1.0 - _time / pour_time)
		if _time >= pour_time:
			is_pouring = false
			_stream.visible = false
			AudioManager.play_sfx_3d(SND_POUR[1], global_position)
		return
	_show_level((_time - pour_time) / refill_time)
	if _time - pour_time >= refill_time:
		is_full = true
		AudioManager.play_sfx_3d(SND_FULL, global_position)
		create_tween().tween_property(_handle, "rotation:x", 0.5, 0.3)
		_show_level(1.0)


func _show_level(share: float) -> void:
	share = clampf(share, 0.0, 1.0)
	_level.scale.y = maxf(share * 0.8, 0.02)
	_level.position.y = HIGH + 0.75 + share * 0.4
