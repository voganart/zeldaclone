extends Node3D

## Низкая балка в колючках. Перекат проскакивает под ней целым, а кто ползёт в приседе,
## того колючки успевают уколоть на одно сердце. Остался под балкой — колют снова через repeat_time.

@export var grace := 0.45 ## Столько под балкой безопасно: хватает выкатиться
@export var roll_grace := 0.9 ## Недокатился — ещё есть время выползти
@export var repeat_time := 1.4 ## Следующий укол тому, кто так и сидит под ней
@export var damage := 1.0
@export var sound: AudioStream

@onready var _area: Area3D = $Area3D
@onready var _thorns: MeshInstance3D = $Thorns

var _left := 0.0


func _ready() -> void:
	_area.body_entered.connect(_on_body_entered)
	_area.body_exited.connect(_on_body_exited)
	set_physics_process(false)


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		_left = grace
		set_physics_process(true)


func _on_body_exited(body: Node3D) -> void:
	if body is Player:
		set_physics_process(false)


func _physics_process(delta: float) -> void:
	for body in _area.get_overlapping_bodies():
		var player := body as Player
		if not player:
			continue
		if player.is_rolling:
			_left = maxf(_left, roll_grace)
			continue
		_left -= delta
		if _left <= 0.0:
			_left = repeat_time
			_prick(player)


# Без отбрасывания: под балкой некуда лететь
func _prick(player: Player) -> void:
	if player.is_invincible:
		return
	player.take_damage(damage, Vector3.ZERO, false, true)
	player.get_node("HitFlash").flash()
	player.face.show_emotion(&"annoyed", 0.7, 0.05)
	player.sfx_hurt.play_random()
	GameEvents.camera_shake_requested.emit(0.25, 0.15)
	if sound:
		AudioManager.play_sfx_3d(sound, player.global_position)
	var tween := create_tween()
	tween.tween_property(_thorns, "position:y", -0.1, 0.06)
	tween.tween_property(_thorns, "position:y", 0.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
