extends MemoryMeeting

## Встреча 3, пропасть: ролика нет, управление не забирается. Она бежит впереди и ступает по воздуху, игрок прыгает следом.
## Путь: run_points, потом edge (край, +Z — куда прыгать) и landing (где она ждёт). Их можно подменить метками уровня.
## Способность даётся у самого края, даже если встречу обежали стороной: дальше без неё не пройти.

const RUN_SPEED := 5.4
const STEP_TIME := 0.5 ## Половина клипа air_step
const STEP_LENGTH := 2.1
const AIR_RISE := 1.5 ## Насколько выше края середина её пути
const CALL_DISTANCE := 7.5 ## Ближе этого к краю — она шагает в воздух
const GIVE_BEFORE := 3.0 ## За столько метров до края открывается прыжок
const LANE := 9.0 ## Полуширина прохода у края
const GIVE_UP := 32.0
const BECKON_EVERY := 4.5
const NOTES: Array[AudioStream] = [
	preload("res://assets/audio/sfx/vabo/vabo_01.wav"), preload("res://assets/audio/sfx/vabo/vabo_03.wav"), preload("res://assets/audio/sfx/vabo/vabo_04.wav"),
	preload("res://assets/audio/sfx/vabo/vabo_05.wav"), preload("res://assets/audio/sfx/vabo/vabo_06.wav"), preload("res://assets/audio/sfx/vabo/vabo_08.wav"),
]
const SOUND_LAUGH := preload("res://assets/audio/sfx/vabita/vabita_laugh_02.wav")

@export var run_points: Array[Node3D]
@export var edge: Node3D
@export var landing: Node3D

var _started := false
var _given := false
var _arrived := false # Она уже на той стороне
var _beckon := 0.0

@onready var _ring: MeshInstance3D = $Ring


func _ready() -> void:
	super()
	if is_queued_for_deletion():
		return
	_ring.hide()
	hint.global_position = edge.global_position - edge.global_basis.z.normalized() * 1.6 + Vector3.UP * 0.5
	set_physics_process(true)


func _play(player: Player) -> void:
	if _started:
		return
	_started = true
	_player = player
	remove_from_group(AmuletGlow.GROUP_MEETINGS)
	MusicBrain.play_story_music(1.2)
	AudioManager.play_ui_sound(SOUND_APPEAR, -4.0)
	_player.amulet.flash(1.5)
	_player.face.show_emotion(&"wonder", 1.4)
	_lead()


func _lead() -> void:
	_vabita.global_position = run_points[0].global_position
	_turn_vabita(run_points[1].global_position if run_points.size() > 1 else edge.global_position, 0.01)
	_vabita.appear(0.6)
	await get_tree().create_timer(0.25).timeout
	_vabita.play(&"run")
	for point: Node3D in run_points.slice(1) + [edge]:
		await _run_to(point.global_position)

	# У края ждёт, пока он не подбежит
	_turn_vabita(_player.global_position, 0.3)
	_vabita.play(&"idle")
	while _ahead() < -CALL_DISTANCE and not _given:
		_call_him(get_physics_process_delta_time())
		await get_tree().physics_frame
	_line.say(NAME_KEY, "vabita_jump", 2.0)
	await _walk_on_air()
	_arrived = true
	_turn_vabita(_player.global_position, 0.35)
	_vabita.play(&"beckon")
	_beckon = 0.0


func _run_to(goal: Vector3) -> void:
	var from := _vabita.global_position
	_turn_vabita(goal, 0.2)
	var tween := create_tween()
	tween.tween_property(_vabita, "global_position", goal, maxf(from.distance_to(goal) / RUN_SPEED, 0.01))
	await tween.finished


## Прыжок за прыжком по пустоте: под ногой вспыхивает круг, ноты поднимаются
func _walk_on_air() -> void:
	var from := edge.global_position
	var to := landing.global_position
	var steps := maxi(roundi(from.distance_to(to) / STEP_LENGTH), 2)
	_turn_vabita(to, 0.2)
	_vabita.play(&"air_step", 0.12)
	for i in steps:
		_step_ring(_vabita.global_position, i)
		var start := _vabita.global_position
		var part := float(i + 1) / steps
		var goal := from.lerp(to, part) + Vector3.UP * AIR_RISE * sin(PI * part)
		var tween := create_tween()
		tween.tween_method(func(weight: float) -> void:
			_vabita.global_position = start.lerp(goal, weight) + Vector3.UP * 0.45 * sin(PI * weight),
			0.0, 1.0, STEP_TIME)
		await tween.finished


func _step_ring(at: Vector3, index: int) -> void:
	AudioManager.play_sfx_3d(NOTES[mini(index, NOTES.size() - 1)], at, false, -3.0)
	var ring: MeshInstance3D = _ring.duplicate()
	add_child(ring)
	ring.global_position = at + Vector3.UP * 0.04
	ring.scale = Vector3.ONE * 0.2
	ring.show()
	var tween := create_tween()
	tween.tween_property(ring, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(ring, "transparency", 1.0, 3.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN) # Не сразу: по ним видно, куда прыгать
	tween.tween_callback(ring.queue_free)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
		return
	if _waiting:
		return # Прощается
	if not _given:
		var place := edge.global_transform.orthonormalized().affine_inverse() * _player.global_position
		if place.z > -GIVE_BEFORE and place.z < GIVE_UP and absf(place.x) < LANE and absf(place.y) < 6.0:
			_give()
		return
	if _arrived:
		_call_him(delta)
	var crossed := _player.is_on_floor() and _crossed() > 0.75 and _player.global_position.distance_to(landing.global_position) < 12.0
	if (crossed and _arrived) or _player.global_position.distance_to(edge.global_position) > GIVE_UP:
		_waiting = true
		_farewell(crossed)


## Где он относительно края: меньше нуля — ещё не добежал
func _ahead() -> float:
	return (edge.global_transform.orthonormalized().affine_inverse() * _player.global_position).z


## Доля пути над пропастью
func _crossed() -> float:
	var way := landing.global_position - edge.global_position
	return (_player.global_position - edge.global_position).dot(way) / way.length_squared()


func _call_him(delta: float) -> void:
	_beckon += delta
	if _beckon > BECKON_EVERY:
		_beckon = 0.0
		_turn_vabita(_player.global_position, 0.3)
		_vabita.play(&"beckon")


func _give() -> void:
	_given = true
	PlayerData.complete_persistent_id(seen_id)
	_grant()
	hint.monitoring = true
	if not _started: # Обежал зону: она сразу на той стороне
		_started = true
		remove_from_group(AmuletGlow.GROUP_MEETINGS)
		_vabita.global_position = landing.global_position
		_vabita.appear(0.8)
		_arrived = true


## Допрыгнул: восторг у обоих
func _praise() -> void:
	_turn_vabita(_player.global_position, 0.3)
	AudioManager.play_sfx_3d(SOUND_LAUGH, _vabita.global_position, false, 0.0)
	_react_soon(&"joy")
	await get_tree().create_timer(_vabita.play(&"clap") + 0.1).timeout
