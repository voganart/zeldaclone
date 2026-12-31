extends Control

## Карточка находки: листок из дневника выезжает справа, игру не останавливает.

const FINDS := preload("res://common/data/finds.gd")
const SHOW_TIME := 6.0
const MIN_TIME := 2.5 ## Следующая находка торопит карточку
const HIDDEN_SHIFT := 520.0
const SKIN_READY := &"skin_rolling_pin" ## Собран набор: карточка про облик

var _queue: Array[StringName] = []
var _busy := false

@onready var _page: Control = $Page
@onready var _portrait: TextureRect = $Page/Portrait
@onready var _name: Label = $Page/ItemName
@onready var _about: Label = $Page/About


func _ready() -> void:
	visible = false
	PlayerData.persistent_id_completed.connect(_on_persistent_id_completed)


func _on_persistent_id_completed(id: StringName) -> void:
	if not FINDS.PORTRAITS.has(id):
		return
	_queue.append(id)
	if id in FINDS.SWORD_SKIN_SET and PlayerData.is_sword_skin_open():
		_queue.append(SKIN_READY)
	if not _busy:
		_show_all()


func _show_all() -> void:
	_busy = true
	while not _queue.is_empty():
		var id: StringName = _queue.pop_front()
		_portrait.texture = FINDS.PORTRAITS[FINDS.SWORD_SKIN if id == SKIN_READY else id]
		_name.text = FINDS.name_key(id)
		_about.text = FINDS.about_key(id)
		var fit := clampf(size.y / 1080.0, 0.6, 2.5)
		_page.scale = Vector2.ONE * fit
		var place := size.x - (_page.size.x + 28.0) * fit
		_page.position = Vector2(place + HIDDEN_SHIFT * fit, size.y * 0.5 - _page.size.y * 0.5 * fit)
		_page.rotation = 0.12
		visible = true
		var tween := create_tween()
		tween.tween_property(_page, "position:x", place, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(_page, "rotation", 0.025, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		await tween.finished
		var time := 0.0
		while time < (SHOW_TIME if _queue.is_empty() else MIN_TIME):
			await get_tree().create_timer(0.25, false).timeout
			if not is_inside_tree():
				return
			time += 0.25
		tween = create_tween()
		tween.tween_property(_page, "position:x", place + HIDDEN_SHIFT * fit, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		await tween.finished
	visible = false
	_busy = false
