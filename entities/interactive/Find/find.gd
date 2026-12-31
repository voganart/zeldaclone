extends Area3D

## Находка: парит и блестит, пока Тико не подойдёт. Подбирается один раз за игру, карточку показывает HUD.

const FINDS := preload("res://common/data/finds.gd")
const SMOOTH_OUTLINE := preload("res://common/utils/smooth_outline.gd")
const PALETTE := preload("res://assets/_master/MasterPalette.tres")
const SOUND := preload("res://assets/audio/bookFlip3.ogg")
const VFX_COLLECT := 2
const TURN_SPEED := 0.9
const FLOAT_HEIGHT := 0.08
const GOLD := Color(1.0, 0.85, 0.45)
const GOLD_GLOW := 1.4 ## Золотая светит дальше

@export var find_id: StringName

var _time := 0.0

@onready var _visual: Node3D = $Visual


func _ready() -> void:
	add_to_group(PlayerData.GROUP_FINDS)
	if not FINDS.PORTRAITS.has(find_id) or PlayerData.is_persistent_id_complete(find_id) or not PlayerData.is_find_out(find_id):
		queue_free()
		return
	var glow: Sprite3D = $Glow
	glow.modulate = FINDS.color_of(find_id).lightened(0.12)
	var material: Material = PALETTE
	if FINDS.rank_of(find_id) == PlayerData.MAX_ECHO:
		material = FINDS.make_glow_material(GOLD, 0.8)
		glow.pixel_size *= GOLD_GLOW
	var model: Node = load(FINDS.MODELS % find_id).instantiate()
	_visual.add_child(model)
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = material
		SMOOTH_OUTLINE.apply(mesh)
	body_entered.connect(func(body: Node3D) -> void:
		if body is Player:
			collect())


func _process(delta: float) -> void:
	_time += delta
	_visual.rotation.y = _time * TURN_SPEED
	_visual.position.y = sin(_time * 2.0) * FLOAT_HEIGHT


## Из сундука: взлетает над крышкой, даёт себя рассмотреть и сама уходит в сумку
func rise(height := 1.5) -> void:
	set_deferred(&"monitoring", false)
	scale = Vector3.ONE * 0.2
	var tween := create_tween().set_parallel()
	tween.tween_property(self, "global_position:y", global_position.y + height, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", Vector3.ONE, 0.4)
	tween.chain().tween_interval(0.9)
	tween.chain().tween_callback(collect)


func collect() -> void:
	if is_queued_for_deletion() or not SaveManager.complete_persistent_id(find_id):
		return
	AudioManager.play_ui_sound(SOUND, -4.0)
	VfxPool.spawn_effect(VFX_COLLECT, global_position)
	queue_free()
