extends "res://levels/level_01.gd"

## Осколок Дома: место между уровнями. Лавка, алтарь и врата; врагов нет, часы стоят на вечере.
## Врата сами берут уровни из common/data/levels.gd, их места — узлы Portals.

const ALTAR_USED_ID := "altar_used_hub_altar"
const INTRO_ID := &"hub_keeper_film"
const INTRO_LINES: Array[String] = ["hub_intro_home", "hub_intro_gates", "hub_intro_echo", "hub_intro_shards", "hub_intro_later"]
const PRESENT_ID := &"hub_keeper_present"
const PRESENT := &"heart" ## Первое улучшение он дарит
const LANTERN := &"lantern"
const GIFT_ID := "hub_gift_%d"
const GIFT_DELAY := 1.4
const GIFT_SOUND := preload("res://assets/audio/sfx/SFX_Item_Pickup_Heart.wav")
const START_PITCH := -0.2 ## Камера на входе смотрит на врата, а не под ноги

@export var keeper: Node3D
## Дом оживает: по одному ребёнку этого узла за каждый пройденный уровень, по порядку.
## Дальше по сюжету: бельё на верёвке, окно со светом, первый человек.
@export var gifts: Node3D
@export var intro: HubIntro


func _enter_tree() -> void:
	# Домашний алтарь лечит при каждом возвращении, а не один раз за игру
	PlayerData.completed_persistent_ids.erase(ALTAR_USED_ID)


func _ready() -> void:
	_place_gifts()
	await super()
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if not player:
		return
	player.fall_damage = 0.0 # Дома падать не больно
	_look_along(player)
	var view: Vector3 = phantom_camera.get_third_person_rotation()
	view.x = START_PITCH
	phantom_camera.set_third_person_rotation(view)
	_play_intro(player)
	_give_present(player)


# «Продолжить» тоже ставит на входе: алтарь иначе загородил бы врата
func resolve_player_spawn_transform() -> Transform3D:
	return player_start.global_transform


func _place_gifts() -> void:
	var earned := PlayerData.level_clears.size()
	for i in gifts.get_child_count():
		var gift: Node3D = gifts.get_child(i)
		if i >= earned:
			gift.queue_free()
		elif not PlayerData.is_persistent_id_complete(StringName(GIFT_ID % i)):
			_grow(gift, StringName(GIFT_ID % i))


# Новая вещь вырастает на глазах, один раз
func _grow(gift: Node3D, id: StringName) -> void:
	gift.visible = false
	while SceneManager.is_transitioning():
		await get_tree().process_frame
	await get_tree().create_timer(GIFT_DELAY, false).timeout
	gift.visible = true
	AudioManager.play_sfx_3d(GIFT_SOUND, gift.global_position)
	# Растут только меши: тела с масштабом физика не любит
	for mesh: MeshInstance3D in gift.find_children("*", "MeshInstance3D", true, false):
		mesh.scale = Vector3.ONE * 0.01
		create_tween().tween_property(mesh, "scale", Vector3.ONE, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	SaveManager.complete_persistent_id(id)


# Первый приход: короткий ролик, а дальше Хранитель говорит с Тико издалека, пока тот ходит, и дарит первое улучшение
func _play_intro(player: Player) -> void:
	if not keeper or PlayerData.is_persistent_id_complete(INTRO_ID):
		return
	while SceneManager.is_transitioning() or not player.is_on_floor():
		await get_tree().physics_frame
		if not is_inside_tree():
			return
	keeper.set_telling(true)
	await intro.play(player, keeper, hud, phantom_camera.get_node("CameraInput"))
	SaveManager.complete_persistent_id(INTRO_ID)
	var lines := INTRO_LINES.duplicate()
	if PlayerData.is_ability_unlocked(&"air_dash"):
		lines.push_front("hub_intro_cape")
	for key: String in lines:
		await intro.say(keeper, key)
		if not is_inside_tree(): # Ушёл в врата, не дослушав: подарок остаётся за Хранителем
			return
	keeper.set_telling(false)


# Подарок отдельно от рассказа: не дослушал — получит в следующий приход
func _give_present(player: Player) -> void:
	while SceneManager.is_transitioning() or not PlayerData.is_persistent_id_complete(INTRO_ID) or keeper.is_telling():
		await get_tree().process_frame
		if not is_inside_tree():
			return
	keeper.set_telling(true)
	if not PlayerData.is_persistent_id_complete(PRESENT_ID):
		await intro.say(keeper, "hub_intro_present")
		if not is_inside_tree():
			return
		PlayerData.grant_upgrade(PRESENT)
		player.health_component.heal(player.health_component.max_health)
		AudioManager.play_ui_sound(GIFT_SOUND)
		SaveManager.complete_persistent_id(PRESENT_ID)
	# Эхо первого уровня уже ночное, а духа берёт только свет
	if not PlayerData.is_ability_unlocked(LANTERN):
		await intro.say(keeper, "hub_intro_lantern")
		if not is_inside_tree():
			return
		player.unlock_ability(LANTERN)
		SaveManager.save_permanent_event()
	keeper.set_telling(false)
