extends Node3D

## Бонус «Кормёжка»: минута на то, чтобы накормить как можно больше свинок (docs/design/GUINEA_PIGS.md).
## Кнопка удара бросает кубик сена голодной свинке перед Тико. Сено кончилось — за новым к стогу. Морковка кормит всех рядом.

const PIG := preload("res://levels/components/Blockout/pig_feeding/feed_pig.gd")
const LOOK := preload("res://levels/components/Blockout/common710/look.gd")
const FONT := preload("res://assets/_master/heading_font.tres")
const HUB := "res://levels/Hub.tscn"
const SND_THROW := preload("res://assets/audio/sfx/combat/punch_whoosh_02.wav")
const SND_EAT := preload("res://assets/audio/sfx/SFX_Item_Pickup_Vabo.wav")
const SND_TAKE := preload("res://assets/audio/sfx/SFX_Item_Pickup_Heart.wav")
const HAY := Color("#8fce5a")
const CARROT := Color("#ff8a3c")

@export var pigs := 14
@export var field := 18.0 ## Радиус лужайки
@export var play_time := 60.0
@export var bag := 5 ## Сколько сена в руках
@export var reach := 9.0
@export var flight := 0.4
@export var carrot_every := 13.0
@export var carrot_radius := 6.0
@export var ready_time := 3.0
@export var stacks: Array[Node3D] ## Стога: подбежал — сено полное

var fed := 0

var _left := 0.0
var _ready_left := 0.0
var _hay := 0
var _has_carrot := false
var _next_carrot := 0.0
var _carrot: Node3D
var _state := 0 # 0 отсчёт, 1 игра, 2 итог
var _pigs: Array[Node3D] = []
var _held: MeshInstance3D
var _big := Label.new()
var _info := Label.new()


func _ready() -> void:
	_left = play_time
	_ready_left = ready_time
	_hay = bag
	_next_carrot = carrot_every * 0.6
	for i in pigs:
		var pig: Node3D = PIG.new()
		add_child(pig)
		var turn := TAU * i / pigs
		pig.position = Vector3(sin(turn), 0, cos(turn)) * field * (0.4 + 0.4 * (i % 2))
		pig.setup(i % 6, field)
		_pigs.append(pig)
	_held = LOOK.box(self, Vector3.ONE * 0.3, Vector3.ZERO, LOOK.paint(HAY))
	_held.top_level = true
	var layer := CanvasLayer.new()
	add_child(layer)
	for label: Label in [_big, _info]:
		label.add_theme_font_override("font", FONT)
		label.add_theme_constant_override("outline_size", 16)
		label.add_theme_color_override("font_outline_color", Color("#1c2340"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		layer.add_child(label)
	_info.add_theme_font_size_override("font_size", 52)
	_info.offset_top = 26
	_big.add_theme_font_size_override("font_size", 96)
	_big.offset_top = 200


func _physics_process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not player:
		return
	match _state:
		0:
			_ready_left -= delta
			_big.text = tr("pigs_hint") + "\n" + str(ceili(_ready_left))
			if _ready_left <= 0.0:
				_state = 1
				_big.text = ""
		1:
			_left -= delta
			_play(player, delta)
			if _left <= 0.0:
				_finish()
	_held.visible = _state == 1 and (_hay > 0 or _has_carrot)
	_held.global_position = player.global_position + player.global_basis.z * 0.55 + Vector3.UP * 1.0
	(_held.mesh.material as StandardMaterial3D).albedo_color = CARROT if _has_carrot else HAY
	_info.text = tr("pigs_score") % [fed, maxi(ceili(_left), 0), _hay]


func _play(player: Player, delta: float) -> void:
	for stack in stacks:
		if _hay < bag and flat(stack.global_position - player.global_position).length() < 2.6:
			_hay = bag
			AudioManager.play_sfx_3d(SND_TAKE, stack.global_position)
	_next_carrot -= delta
	if _next_carrot <= 0.0 and not _carrot and not _has_carrot:
		_grow_carrot()
	if _carrot:
		_carrot.rotation.y += delta * 2.0
		if flat(_carrot.global_position - player.global_position).length() < 1.1:
			_carrot.queue_free()
			_carrot = null
			_has_carrot = true
			AudioManager.play_sfx_3d(SND_TAKE, player.global_position)
	if Input.is_action_just_pressed("first_attack") and (_has_carrot or _hay > 0):
		_throw(player)


func _grow_carrot() -> void:
	_next_carrot = carrot_every
	_carrot = Node3D.new()
	add_child(_carrot)
	var turn := randf() * TAU
	_carrot.position = Vector3(sin(turn), 0.5, cos(turn)) * Vector3(field * 0.7, 1, field * 0.7)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.24
	cone.bottom_radius = 0.02
	cone.height = 0.9
	LOOK.add(_carrot, cone, Vector3.ZERO, LOOK.paint(CARROT, 0.6))
	LOOK.box(_carrot, Vector3(0.12, 0.4, 0.12), Vector3.UP * 0.6, LOOK.paint(HAY, 0.4))


func _throw(player: Player) -> void:
	var carrot := _has_carrot
	if carrot:
		_has_carrot = false
	else:
		_hay -= 1
	var from := player.global_position + Vector3.UP
	var pig := _find_pig(player)
	var ground := player.global_position + player.global_basis.z * 5.0
	var cube := LOOK.box(self, Vector3.ONE * (0.45 if carrot else 0.32), Vector3.ZERO, LOOK.paint(CARROT if carrot else HAY))
	cube.global_position = from
	AudioManager.play_sfx_3d(SND_THROW, from)
	var tween := create_tween()
	tween.tween_method(func(k: float) -> void:
		var goal := pig.global_position + Vector3.UP * 0.4 if pig else ground
		cube.global_position = from.lerp(goal, k) + Vector3.UP * sin(k * PI) * 1.4
		cube.rotation += Vector3(0.2, 0.1, 0.0), 0.0, 1.0, flight)
	tween.tween_callback(func() -> void:
		var spot := cube.global_position
		cube.queue_free()
		_land(pig, spot, carrot))


func _land(pig: Node3D, spot: Vector3, carrot: bool) -> void:
	if _state != 1:
		return
	if carrot:
		for each in _pigs:
			var far := flat(each.global_position - spot).length()
			if far < carrot_radius:
				_give(each)
			elif far < carrot_radius * 2.0:
				each.call_to(spot)
	elif pig:
		_give(pig)


func _give(pig: Node3D) -> void:
	if not pig.feed():
		return
	fed += 1
	AudioManager.play_sfx_3d(SND_EAT, pig.global_position)
	VfxPool.spawn_effect(4, pig.global_position + Vector3.UP)


## Голодная свинка перед Тико: ближе и точнее по взгляду — раньше
func _find_pig(player: Player) -> Node3D:
	var best: Node3D
	var best_score := INF
	for pig in _pigs:
		var way := flat(pig.global_position - player.global_position)
		if not pig.is_hungry or way.length() > reach:
			continue
		var turn := way.angle_to(player.global_basis.z)
		var score := way.length() + turn * 4.0
		if turn < 1.2 and score < best_score:
			best_score = score
			best = pig
	return best


func flat(way: Vector3) -> Vector3:
	return way * Vector3(1, 0, 1)


func _finish() -> void:
	_state = 2
	PlayerData.add_vabo(fed)
	_big.text = tr("pigs_result") % [fed, fed]
	await get_tree().create_timer(5.0).timeout
	if is_inside_tree():
		SceneManager.change_scene_with_loading(HUB)
