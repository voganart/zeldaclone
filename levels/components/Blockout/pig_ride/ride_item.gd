@tool
extends Node3D

## Предмет на трассе скачки. Место — сам узел (двигать в редакторе), столкновения считает ride.gd по кривой.
## size: ширина поперёк дороги, высота (выше — не перепрыгнуть), длина вдоль дороги.

const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const PIG := preload("res://entities/npc/guinea_pig/guinea_pig.tscn")
const VABO := preload("res://assets/models/interactive/items_Vabo.res")
const WOOD := Color("#a8693f")
const WOOD_END := Color("#e3b47a")
const STONE := Color("#8f8aa8")
const SPIKE := Color("#5b6078")
const CARROT := Color("#ff8a3c")
const LEAF := Color("#6cc04a")
const FUR: Array[Color] = [Color("#ff7fa8"), Color("#5cc8d8"), Color("#a78bfa"), Color("#ffc94d")]

@export_enum("log", "rock", "spikes", "ditch", "monster", "carrot", "vabo", "pig") var form := "rock":
	set(value):
		form = value
		_build()
@export var size := Vector3(2, 2, 2):
	set(value):
		size = value
		_build()
@export var sway := 0.0 ## Монстр ходит поперёк дороги на столько метров в обе стороны
@export var look := 0 ## Окраска монстра или свинки

## Заполняет ride.gd
var at := 0.0
var side := 0.0
var height := 0.0
var spent := false

var _body: Node3D
var _time := 0.0
var _shift := 0.0


func _ready() -> void:
	_build()


func blocks() -> bool:
	return form in ["log", "rock", "spikes", "ditch", "monster"]


## Где сейчас по ширине дороги
func side_now() -> float:
	return side + _shift


func tick(delta: float, track: Path3D, rider: float, rider_side: float) -> void:
	if spent:
		return
	_time += delta
	match form:
		"vabo", "carrot":
			_body.rotation.y += delta * 2.5
		"monster":
			_shift = sin(_time * 1.6 + look) * sway
			_body.position = Vector3(-_shift, absf(sin(_time * 6.0)) * 0.35, 0)
			_body.rotation.y = PI + cos(_time * 1.6 + look) * 0.5 * signf(sway)
		"pig":
			_run_along(delta, track, rider, rider_side)


# Стадо бежит в ту же сторону, но тише; перед большой свинкой расступается
func _run_along(delta: float, track: Path3D, rider: float, rider_side: float) -> void:
	at += delta * 5.5
	var near := absf(at - rider) < 9.0 and absf(side_now() - rider_side) < 2.4
	var away := signf(side_now() - rider_side + 0.01)
	_shift += delta * (away * 5.0 if near else sin(_time * 0.9 + look * 2.0) * 0.8)
	_shift = clampf(_shift, -7.0 - side, 7.0 - side)
	var spot: Transform3D = track.frame(at)
	global_transform = Transform3D(spot.basis, spot.origin - spot.basis.x * side_now() + Vector3.UP * (absf(sin(_time * 9.0)) * 0.3 if near else 0.0))


## Свинка задела: предмет отлетает в сторону
func knock(away: float) -> void:
	spent = true
	if form == "ditch":
		return
	var tween := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_parallel()
	tween.tween_property(_body, "position", _body.position + Vector3(-away * 6.0, 0, 7), 0.7)
	tween.tween_property(_body, "position:y", 3.0, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(_body, "rotation", Vector3(7, 2, away * 5.0), 0.7)
	tween.chain().tween_property(_body, "scale", Vector3.ONE * 0.01, 0.2)
	tween.chain().tween_callback(hide)


func take() -> void:
	spent = true
	hide()


func _build() -> void:
	if not is_node_ready():
		return
	if _body:
		_body.free()
	_body = Node3D.new()
	add_child(_body)
	match form:
		"log":
			var trunk := LOOK.add(_body, _tube(size.y * 0.5, size.y * 0.5, size.x, 9), Vector3.UP * size.y * 0.5, LOOK.paint(WOOD))
			trunk.rotation.z = PI * 0.5
			var core := LOOK.add(_body, _tube(size.y * 0.38, size.y * 0.38, size.x + 0.06, 9), Vector3.UP * size.y * 0.5, LOOK.paint(WOOD_END))
			core.rotation.z = PI * 0.5
			for x: float in [-0.3, 0.22]:
				var twig := LOOK.add(_body, _tube(0.06, 0.12, 0.7, 5), Vector3(size.x * x, size.y * 1.05, 0), LOOK.paint(WOOD))
				twig.rotation.z = -x * 1.6
		"rock":
			var big := LOOK.box(_body, Vector3(size.x * 0.8, size.y, size.z * 0.8), Vector3.UP * size.y * 0.42, LOOK.paint(STONE))
			big.rotation = Vector3(0.18, 0.5 + position.x, 0.14)
			var small := LOOK.box(_body, Vector3(size.x, size.y * 0.55, size.z), Vector3(size.x * 0.12, size.y * 0.2, 0.1), LOOK.paint(STONE.darkened(0.12)))
			small.rotation = Vector3(-0.1, 1.2 + position.x, 0.1)
		"spikes":
			var count := maxi(int(size.x / 0.75), 2)
			for i in count:
				var tall := size.y * (0.8 + 0.2 * (i % 2))
				var spot := Vector3(lerpf(-0.5, 0.5, (i + 0.5) / count) * size.x, tall * 0.5, 0.25 * (i % 2) - 0.12)
				LOOK.add(_body, _tube(0.0, 0.32, tall, 5), spot, LOOK.paint(SPIKE)).rotation.x = -0.12
		"monster":
			_build_monster()
		"carrot":
			LOOK.add(_body, _tube(0.42, 0.04, 1.5, 8), Vector3.UP * 1.1, LOOK.paint(CARROT, 0.5))
			for turn in 3:
				LOOK.box(_body, Vector3(0.14, 0.7, 0.14), Vector3(0, 2.1, 0), LOOK.paint(LEAF, 0.3)).rotation = Vector3(0.35, turn * TAU / 3.0, 0)
		"vabo":
			var gem := MeshInstance3D.new()
			gem.mesh = VABO
			gem.scale = Vector3.ONE * 1.5
			gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_body.add_child(gem)
		"pig":
			var pig := PIG.instantiate()
			pig.habits = false
			pig.coat = look
			pig.scale = Vector3.ONE * 1.35
			_body.add_child(pig)
			pig.get_node("AnimationPlayer").play("run")


# Ушастый шар на ножках: стоит лицом к скачущему
func _build_monster() -> void:
	var fur := LOOK.paint(FUR[look % FUR.size()])
	var white := LOOK.paint(Color.WHITE, 0.2)
	var black := LOOK.paint(Color("#20202c"))
	var ball := SphereMesh.new()
	ball.radius = size.x * 0.5
	ball.height = size.y * 0.85
	ball.radial_segments = 12
	ball.rings = 7
	LOOK.add(_body, ball, Vector3.UP * size.y * 0.55, fur)
	for x: float in [-1.0, 1.0]:
		var eye := SphereMesh.new()
		eye.radius = size.x * (0.17 if x > 0.0 else 0.12)
		eye.height = eye.radius * 2.0
		LOOK.add(_body, eye, Vector3(x * size.x * 0.2, size.y * 0.72, size.x * 0.38), white)
		LOOK.box(_body, Vector3.ONE * size.x * 0.08, Vector3(x * size.x * 0.2, size.y * 0.72, size.x * 0.53), black)
		LOOK.add(_body, _tube(0.0, size.x * 0.13, size.y * 0.4, 6), Vector3(x * size.x * 0.27, size.y * 1.05, 0), white).rotation.z = -x * 0.4
		LOOK.box(_body, Vector3(size.x * 0.25, size.y * 0.16, size.x * 0.4), Vector3(x * size.x * 0.22, size.y * 0.08, 0.1), fur)
	LOOK.box(_body, Vector3(size.x * 0.4, size.y * 0.1, 0.1), Vector3(0, size.y * 0.42, size.x * 0.46), black)


func _tube(top: float, bottom: float, tall: float, sides: int) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = tall
	mesh.radial_segments = sides
	mesh.rings = 1
	return mesh
