extends Node3D

## Общее для кома грязи и семечка: летит, а удар героя вовремя отправляет его обратно хозяину

const LOOK := preload("res://entities/enemies/garden/garden_look.gd")
const PUDDLE := preload("res://entities/enemies/garden/garden_puddle.gd")
const WALLS := 8 | 64 | 128 | 256
const DEFLECT_SOUND := preload("res://assets/audio/sfx/combat/punch_hit_heavy_02.wav")
const OWNER_HEIGHT := 0.9
const MAX_RETURN := 2.0 # Хозяина не нашёл — пропадает

var shooter: Node3D ## Чудовище, которое бросило
var deflect_reach := 2.1 ## Ближе этого до снаряда можно дотянуться кулаком
var deflect_window := 0.3 ## Удар начат не раньше, чем столько секунд назад
var return_speed := 17.0
var deflected := false
var _return_time := 0.0


func get_player() -> Player:
	return get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player


## Герой бьёт в сторону снаряда, и удар свежий: зажать кнопку заранее не выйдет
func try_deflect() -> bool:
	var player := get_player()
	if not player or not player.is_attacking or player.state_machine.current_state.name != &"Attack":
		return false
	if player.state_machine.current_state.elapsed_time > deflect_window:
		return false
	var gap := global_position - player.global_position
	var flat := gap.slide(Vector3.UP)
	if flat.length() > deflect_reach or gap.y < -0.5 or gap.y > 2.4:
		return false
	if flat.length() > 0.6 and player.global_basis.z.dot(flat.normalized()) < 0.2:
		return false
	deflected = true
	VfxPool.spawn_effect(7, global_position, Vector3(0, player.rotation.y, 0))
	GameManager.hit_stop_smooth(0.08, 0.07, 0.0, 0.05)
	GameEvents.camera_shake_requested.emit(0.35, 0.15)
	play_sound(DEFLECT_SOUND, 0.0, 1.15)
	return true


func fly_back(delta: float) -> void:
	_return_time += delta
	if not is_instance_valid(shooter) or shooter.is_dead() or _return_time > MAX_RETURN:
		vanish()
		return
	var goal := shooter.global_position + Vector3.UP * OWNER_HEIGHT
	var way := goal - global_position
	if way.length() < 0.7:
		shooter.on_shot_returned(way.slide(Vector3.UP).normalized())
		vanish()
		return
	global_position += way.normalized() * return_speed * delta


func hurt_player(player: Player, damage: float, from: Vector3, push: float) -> void:
	var way := (player.global_position - from).slide(Vector3.UP).normalized()
	player.take_damage(damage, way * push + Vector3.UP * 3.0)
	GameEvents.camera_shake_requested.emit(0.3, 0.2)


func vanish() -> void:
	queue_free()


## Звук переживает сам снаряд
func play_sound(stream: AudioStream, volume: float, pitch: float) -> void:
	var voice := AudioStreamPlayer3D.new()
	voice.stream = stream
	voice.volume_db = volume
	voice.pitch_scale = pitch * randf_range(0.94, 1.06)
	voice.max_distance = 35.0
	voice.bus = &"SFX"
	get_parent().add_child(voice)
	voice.global_position = global_position
	voice.finished.connect(voice.queue_free)
	voice.play()
