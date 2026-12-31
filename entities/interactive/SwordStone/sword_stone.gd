extends Node3D

## Меч в камне. Держишь кнопку — четыре сердца гаснут по одному, меч выходит, тряска сильнее.
## Отпустил — сердца возвращаются. Меньше пяти сердец — Тико отдёргивает руку и ничего не теряет.

signal pulled

const SMOOTH_OUTLINE := preload("res://common/utils/smooth_outline.gd")
const ABILITY := &"sword"
const PRICE := 4
const REFUSE_TIME := 2.2
const GRIND := preload("res://assets/audio/sfx/water/stone_rattle.wav")

@export var hold_time := 4.5
@export var trail: Array[Node3D] = [] ## Свет у начала пути к мечу: гаснет вместе с маяком
@export var hint_key := &"sword_hint" ## Скажет в начале уровня, где меч; пусто — молчит
@export var hint_delay := 7.0
@export var rise := 0.35 ## Насколько меч выходит, пока Тико тянет
@export var ambush_scene: PackedScene ## Кто выскочит, когда меч вынут
@export var ambush_points: Node3D
@export var ambush_delay := 1.2
@export var navigation: NavigationRegion3D ## Запекается, когда меч вынут: слизням нужен пол

var _player: Player
var _start_health := 0.0
var _lost := 0
var _pulling := false

@onready var _area: InteractionArea = $InteractionArea
@onready var _sword: Node3D = $Sword
@onready var _beacon: Node3D = $Beacon
@onready var _rest := _sword.position


func _ready() -> void:
	SMOOTH_OUTLINE.apply($Sword/Mesh)
	_area.interact_callable = _on_interact
	PlayerData.ability_state_changed.connect(func(id: StringName, _on: bool) -> void: if id == ABILITY: _refresh())
	_refresh()
	if not hint_key.is_empty():
		get_tree().create_timer(hint_delay, false).timeout.connect(func() -> void:
			if is_inside_tree() and not PlayerData.is_ability_unlocked(ABILITY):
				GameEvents.hint_requested.emit(hint_key))


func _refresh() -> void:
	var taken := PlayerData.is_ability_unlocked(ABILITY)
	_sword.visible = not taken
	_beacon.visible = not taken
	for light in trail:
		light.visible = not taken
	_area.set_deferred("monitoring", not taken)


func _on_interact() -> void:
	if _pulling or PlayerData.is_ability_unlocked(ABILITY):
		return
	_player = get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	if _player.health_component.current_health < PRICE + 1:
		_refuse()
		return
	_start_health = _player.health_component.current_health
	_lost = 0
	_player.interaction_cast.begin(self, hold_time, "sword_pull", _on_pulled, null, false)
	_pulling = _player.interaction_cast.is_active


func _physics_process(_delta: float) -> void:
	if not _pulling:
		return
	var cast: Node = _player.interaction_cast
	if cast.is_active and not Input.is_action_pressed("interact"):
		cast.cancel()
	if not cast.is_active:
		_let_go()
		return
	var progress: float = cast.get_progress()
	_sword.position = _rest + Vector3.UP * rise * progress + Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * 0.02 * progress
	var lost := mini(floori(progress * (PRICE + 1)), PRICE)
	if lost > _lost:
		_lost = lost
		_player.health_component.current_health = _start_health - lost
		_player.show_pain()
		GameEvents.camera_shake_requested.emit(0.12 * lost, 0.25)
		AudioManager.play_sfx_3d(GRIND, global_position, true)


func _let_go() -> void:
	_pulling = false
	_sword.position = _rest
	_player.health_component.current_health = _start_health


func _refuse() -> void:
	_player.trigger_hit()
	_area.set_prompt("", "sword_needs_hearts")
	await get_tree().create_timer(REFUSE_TIME).timeout
	if is_inside_tree():
		_area.set_prompt("interact", "sword_pull_prompt")


func _on_pulled() -> void:
	_pulling = false
	_player.health_component.current_health = 1.0
	GameEvents.camera_shake_requested.emit(0.8, 0.4)
	VfxPool.spawn_effect(7, _sword.global_position)
	_player.unlock_ability(String(ABILITY))
	if navigation:
		navigation.bake_navigation_mesh()
	pulled.emit()
	await get_tree().create_timer(ambush_delay, false).timeout
	if is_inside_tree():
		_spawn_ambush()


func _spawn_ambush() -> void:
	if not ambush_scene or not ambush_points:
		return
	for point: Node3D in ambush_points.get_children():
		var enemy := ambush_scene.instantiate() as Node3D
		get_tree().current_scene.add_child(enemy)
		enemy.global_transform = point.global_transform
		VfxPool.spawn_effect(5, point.global_position)
