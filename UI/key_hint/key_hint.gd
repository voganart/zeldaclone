extends HBoxContainer

## Кнопки действия под значком в HUD: клавиатура или геймпад, смотря что сейчас в руках.

@export var actions: PackedStringArray ## Порядок нажатий, например jump, jump
@export var key_size := 46.0


func _ready() -> void:
	alignment = BoxContainer.ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in actions.size():
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2.ONE * key_size
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
	InputHelper.device_changed.connect(func(_device, _id): _fill())
	_fill()


func _fill() -> void:
	for i in actions.size():
		get_child(i).texture = InputHelper.get_icon(actions[i])
