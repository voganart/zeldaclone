class_name EchoNight
extends Area3D

## Эхо вспоминает это место ночным: вместо стражи — духи. Подошёл — небо темнеет, ушёл — светлеет.
## На первом проходе узла нет. Стоять должен раньше испытания в дереве, иначе оно возьмёт дневную стражу.

const NIGHT := 23.4 ## Луна уже высоко: в сумерках видно хуже всего
const TURN_TIME := 2.2
const SPIRIT := preload("res://entities/enemies/night_spirit/night_spirit.tscn")

@export var from_rank := 1
@export var size := Vector3(30, 20, 30)
@export var challenge: StealthChallenge
@export var routes: Node3D ## Ребёнок — маршрут одного духа, в нём Marker3D

var _day_hour := 0.0
var _tween: Tween


func _ready() -> void:
	if PlayerData.echo_rank < from_rank:
		queue_free()
		return
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	add_child(shape)
	var spirits: Array[Node3D] = []
	for guard in challenge.guards:
		guard.queue_free()
	for route: Node3D in routes.get_children():
		var spirit: NightSpirit = SPIRIT.instantiate()
		spirit.route = route
		add_child(spirit)
		spirit.global_position = route.get_child(0).global_position
		spirits.append(spirit)
	challenge.guards = spirits
	challenge.night_only = true
	challenge.start_message = &"stealth_start_night"
	body_entered.connect(func(body: Node3D) -> void:
		if body is Player:
			_turn(true))
	body_exited.connect(func(body: Node3D) -> void:
		if body is Player:
			_turn(false))


func _turn(to_night: bool) -> void:
	var sky := get_tree().get_first_node_in_group("day_night") if is_inside_tree() else null
	if not sky:
		return
	if to_night and not sky.is_night() and not (_tween and _tween.is_running()):
		_day_hour = sky.time_of_day
	var from: float = sky.time_of_day
	var goal := NIGHT if to_night else _day_hour
	# Туда — через вечер, обратно тем же путём: рассвет за спиной выглядел бы как прыжок на сутки
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(sky, "time_of_day", goal, TURN_TIME * absf(goal - from) / maxf(NIGHT - _day_hour, 1.0)).set_trans(Tween.TRANS_SINE)
