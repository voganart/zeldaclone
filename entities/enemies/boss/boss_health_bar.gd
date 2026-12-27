extends CanvasLayer

## Полоса босса вверху экрана. Появляется с началом боя, исчезает после смерти.

@export var name_key: StringName = &"boss_ancient_guardian"
@export var fallback_name: String = "Древний Страж"
@export var drain_speed: float = 0.35

@onready var _root: Control = $Root
@onready var _name: Label = $Root/Box/Name
@onready var _bar: ProgressBar = $Root/Box/Bars/Health
@onready var _delayed: ProgressBar = $Root/Box/Bars/Delayed

var _tween: Tween

func _ready() -> void:
	visible = false
	_root.modulate.a = 0.0
	_update_name()
	var boss := get_parent()
	boss.fight_started.connect(_show)
	boss.died.connect(_hide)
	GameEvents.player_died.connect(_hide)
	boss.get_node("Components/HealthComponent").health_changed.connect(_on_health_changed)

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_update_name()

func _update_name() -> void:
	var translated := tr(name_key)
	_name.text = fallback_name if translated == String(name_key) else translated

func _process(delta: float) -> void:
	_delayed.value = move_toward(_delayed.value, _bar.value, drain_speed * delta)

func _on_health_changed(value: float, max_value: float) -> void:
	_bar.value = value / max_value

func _show() -> void:
	visible = true
	_fade(1.0, 0.6)

func _hide() -> void:
	_fade(0.0, 1.2)
	_tween.tween_callback(func(): visible = false)

func _fade(alpha: float, time: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_root, "modulate:a", alpha, time)
