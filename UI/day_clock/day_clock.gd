class_name DayClock
extends Control

## Часы суток из дневника: акварельное кольцо крутится под стрелкой, охра — день, индиго — ночь.
## Рядом — сколько осталось до смены. Видны, только если время на уровне идёт.

const WARNING_SECONDS := 20.0
const ARROW_INK := preload("res://assets/ui/diary/arrow.png")
const ARROW_RED := preload("res://assets/ui/diary/arrow_red.png")

@onready var time_left: Label = $Stroke/TimeLeft
@onready var _ring: TextureRect = $Ring
@onready var _sun: TextureRect = $Sun
@onready var _moon: TextureRect = $Moon
@onready var _arrow: TextureRect = $Arrow

var _day_night: Node
var _pulse := 0.0
var _warned := false


func _ready() -> void:
	hide()
	_bind.call_deferred()


func _bind() -> void:
	_day_night = get_tree().get_first_node_in_group("day_night")
	if _day_night:
		_day_night.night_changed.connect(_on_night_changed)


func _process(delta: float) -> void:
	visible = is_instance_valid(_day_night) and _day_night.is_playing
	if not visible:
		return
	var seconds: float = _day_night.get_seconds_to_change()
	var night: bool = _day_night.is_night()
	time_left.text = tr("clock_to_dawn" if night else "clock_to_night") % "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]
	# На рисунке полночь стоит вверху
	_ring.rotation = -_day_night.time_of_day / 24.0 * TAU
	_sun.visible = not night
	_moon.visible = night
	var warning := seconds < WARNING_SECONDS
	if warning:
		_pulse += delta * TAU * 0.8
		if not night and not _warned:
			_warned = true
			GameEvents.save_feedback_requested.emit(&"clock_night_soon")
	else:
		_pulse = 0.0
	_arrow.texture = ARROW_RED if warning or night else ARROW_INK
	_arrow.scale = Vector2.ONE * (1.0 + 0.12 * (1.0 - cos(_pulse)))


func _on_night_changed(is_night: bool) -> void:
	_warned = false
	GameEvents.save_feedback_requested.emit(&"clock_night_begins" if is_night else &"clock_dawn")
