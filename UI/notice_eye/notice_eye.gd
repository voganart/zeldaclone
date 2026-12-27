class_name NoticeEye
extends Control

## Глаз вверху экрана: закрыт — Тико никто не видит, открыт и краснеет — замечают.
## Виден, пока игрок крадётся или пока его высматривает спокойный враг.

const CHECK_TIME := 0.1
const OPEN_LEVEL := 0.12 # С какой настороженности глаз открывается
const HOLD_TIME := 1.2 # Сколько ещё виден, когда всё стихло
const CALM_COLOR := Color(0.984, 0.945, 0.863)
const ALARM_COLOR := Color(1.0, 0.36, 0.25)

@onready var _closed: TextureRect = $Closed
@onready var _open: TextureRect = $Open

var base_scale: float = 1.0 # Под высоту окна, ставит HUD

var _level: float = 0.0
var _check_left: float = 0.0
var _hold_left: float = 0.0
var _pulse: float = 0.0


func _ready() -> void:
	modulate.a = 0.0


func _process(delta: float) -> void:
	_check_left -= delta
	if _check_left <= 0.0:
		_check_left = CHECK_TIME
		_check()
	_hold_left -= delta
	modulate.a = move_toward(modulate.a, 1.0 if _hold_left > 0.0 else 0.0, delta * 5.0)
	var opened := _level > OPEN_LEVEL
	_closed.visible = not opened
	_open.visible = opened
	if opened:
		_open.modulate = CALM_COLOR.lerp(ALARM_COLOR, _level)
		_pulse += delta * TAU * 1.6
		scale = Vector2.ONE * base_scale * (1.0 + 0.06 * _level * sin(_pulse))
	else:
		scale = Vector2.ONE * base_scale


func _check() -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	_level = 0.0
	if not player:
		_hold_left = 0.0
		return
	var watched := player.is_crouching
	var fighting := false
	for node in get_tree().get_nodes_in_group(VisionComponent.GROUP):
		var vision := node as VisionComponent
		if not vision.can_process() or not vision.actor.has_method("is_unaware"):
			continue
		if vision.actor.is_unaware():
			_level = maxf(_level, vision.awareness)
			watched = watched or vision.awareness > OPEN_LEVEL
		elif vision.actor.has_method("is_alarmed"):
			if vision.actor.is_alarmed():
				_level = 1.0
				watched = true
		elif vision.actor.has_method("is_in_combat") and vision.actor.is_in_combat():
			fighting = true
	# Обычный бой и так виден: глаз лишь вспыхивает, когда заметили, и гаснет. Присевшему он нужен и в бою
	if fighting:
		_level = 1.0
	if watched:
		_hold_left = HOLD_TIME
