class_name InteractionArea
extends Area3D

# Сигнал, который срабатывает при нажатии кнопки взаимодействия
signal triggered

@export var action_label_key: String = "ui_interact" # Текст подсказки (ключ локализации)
@export var input_action: String = "interact" # Кнопка (E, F, Квадрат и т.д.)

# Для обратной совместимости с кодом (сундуки)
var interact_callable: Callable = Callable()

var _overlay: TutorialOverlay # Где сейчас показана подсказка

func _ready():
	# Слой 0 не сталкивается ни с чем, кроме того что в маске
	collision_layer = 0 
	# Маска 2 (Игрок). Убедись, что слой игрока - это 2. 
	set_collision_mask_value(2, true) 
	
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

# Эту функцию вызывает InteractionManager, когда игрок жмет кнопку
func do_interact():
	# 1. Испускаем сигнал (для объектов, настроенных через редактор)
	triggered.emit()
	
	# 2. Вызываем функцию (для объектов, настроенных через код, типа сундуков)
	if interact_callable.is_valid():
		interact_callable.call()

func _on_body_entered(body):
	if body.is_in_group("player"):
		InteractionManager.register_area(self)
		_show_hint()

func _on_body_exited(body):
	if body.is_in_group("player"):
		InteractionManager.unregister_area(self)
		_hide_hint()

func _show_hint():
	var hud := get_tree().get_first_node_in_group("hud") as PlayerHUD
	if not hud: return
	_overlay = hud.tutorial_overlay
	_overlay.show_area_prompt(self, input_action, action_label_key)

func set_prompt(new_action: String, new_label_key: String) -> void:
	input_action = new_action
	action_label_key = new_label_key
	if is_instance_valid(_overlay):
		_show_hint()

func _hide_hint():
	if is_instance_valid(_overlay):
		_overlay.hide_area_prompt(self)
	_overlay = null

func _exit_tree() -> void:
	_hide_hint()
