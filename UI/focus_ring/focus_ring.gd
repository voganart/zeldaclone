extends CanvasLayer

## Красная рамка вокруг выбранной кнопки или ползунка: одна на все меню,
## одинаково работает с клавиатурой, геймпадом и мышью.

const RING := preload("res://assets/ui/shop/row_ring.png") ## Для длинных строк
const RING_SHORT := preload("res://assets/ui/diary/ring.png")
const RING_CARD := preload("res://assets/ui/diary/ring_card.png")
const SHORT_RATIO := 4.5 ## Короче этого — рамка для кнопки
const CARD_RATIO := 1.3 ## Ещё короче — рамка для карточки
const CARD_MARGIN := 0.1 ## У высокой карточки запас меньше
const MARGIN := 0.14 ## Запас вокруг кнопки в долях её высоты
const MIN_HEIGHT := 0.045 ## Доля высоты экрана: у тонкого ползунка рамка не сплющится
const FOLLOW_SPEED := 26.0
const LAYER := 150 ## Выше всех меню, ниже панели отладки
const STEP_KEYS: Dictionary[StringName, Key] = {
	&"ui_up": KEY_W, &"ui_down": KEY_S, &"ui_left": KEY_A, &"ui_right": KEY_D,
}

var _target: Control
var _rect := Rect2()

@onready var _ring := TextureRect.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100 # После меню, которые двигают свои кнопки
	layer = LAYER
	_ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ring.stretch_mode = TextureRect.STRETCH_SCALE
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.visible = false
	add_child(_ring)
	get_tree().node_added.connect(_on_node_added)
	for action in STEP_KEYS:
		var key := InputEventKey.new()
		key.physical_keycode = STEP_KEYS[action]
		InputMap.action_add_event(action, key)


func _process(delta: float) -> void:
	var target := get_viewport().gui_get_focus_owner()
	if not _is_framed(target):
		_target = null
		_ring.visible = false
		return
	var place := _frame_of(target)
	var fresh := _target == null
	if target != _target:
		_target = target
		var ratio := place.size.x / place.size.y
		_ring.texture = RING_CARD if ratio < CARD_RATIO else RING_SHORT if ratio < SHORT_RATIO else RING
	var weight := 1.0 if fresh else 1.0 - exp(-FOLLOW_SPEED * delta)
	_rect = Rect2(_rect.position.lerp(place.position, weight), _rect.size.lerp(place.size, weight))
	_ring.position = _rect.position
	_ring.size = _rect.size
	_ring.visible = true


func _frame_of(target: Control) -> Rect2:
	var place := target.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, target.size)
	var lack := maxf(get_viewport().get_visible_rect().size.y * MIN_HEIGHT - place.size.y, 0.0) * 0.5
	var is_card := place.size.x < place.size.y * CARD_RATIO
	var margin := (place.size.y + lack * 2.0) * (CARD_MARGIN if is_card else MARGIN)
	return place.grow_individual(margin * 1.6, margin + lack, margin * 1.6, margin + lack)


func _is_framed(target: Control) -> bool:
	if not target or not target.is_visible_in_tree() or not (target is BaseButton or target is Slider):
		return false
	var canvas := target.get_canvas_layer_node()
	return not canvas or canvas.layer < LAYER


# Наведение мышью выбирает так же, как стрелки. В лавке по пути к кнопке «Купить» выбор сбивался бы
func _on_node_added(node: Node) -> void:
	if node is BaseButton or node is Slider:
		node.mouse_entered.connect(_on_hovered.bind(node))


func _on_hovered(control: Control) -> void:
	if (
		control.focus_mode == Control.FOCUS_ALL and _is_framed(control)
		and not control.is_in_group(AudioManager.GROUP_OWN_SOUND)
		and not (control is BaseButton and control.disabled)
	):
		control.grab_focus()
