extends CanvasLayer

## Настройка Стража на полигоне, F9. По колонке на фазу: галочки и ползунки строятся сами из полей
## guardian_phase.gd. «Сохранить» пишет в phases/*.tres, те же числа возьмёт и уровень.

const BOSS := preload("res://entities/enemies/boss/ancient_guardian.tscn")
const PHASES: Array[Resource] = [
	preload("res://entities/enemies/boss/phases/phase_1.tres"),
	preload("res://entities/enemies/boss/phases/phase_2.tres"),
	preload("res://entities/enemies/boss/phases/phase_3.tres"),
]
const KEY := KEY_F9

@export var spawn_point: Node3D

var _panel: PanelContainer
var _status: Label
var _mouse_mode: Input.MouseMode


func _ready() -> void:
	layer = 90
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not key or not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY and (visible or not get_tree().paused):
		_toggle()
		get_viewport().set_input_as_handled()
	elif visible and key.physical_keycode == KEY_ESCAPE:
		_toggle()
		get_viewport().set_input_as_handled()


func _toggle() -> void:
	visible = not visible
	get_tree().paused = visible
	if visible:
		_status.text = ""
		var view := get_viewport().get_visible_rect().size
		_panel.pivot_offset = _panel.size * 0.5
		_panel.scale = Vector2.ONE * minf(1.0, minf(view.x / _panel.size.x, view.y / _panel.size.y) * 0.96)
		_mouse_mode = Input.get_mouse_mode()
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		Input.set_mouse_mode(_mouse_mode)


func _build() -> void:
	var panel := PanelContainer.new()
	_panel = panel
	panel.theme = preload("res://ui/debug_panel/debug_theme.tres")
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	panel.add_child(margin)
	var rows := VBoxContainer.new()
	margin.add_child(rows)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 28)
	rows.add_child(columns)
	for i in PHASES.size():
		columns.add_child(_make_column(i))

	var buttons := HBoxContainer.new()
	rows.add_child(buttons)
	for i in PHASES.size():
		_add_button(buttons, "Бой с фазы %d" % (i + 1), _fight.bind(i + 1))
	_add_button(buttons, "Сохранить", _save)
	_add_button(buttons, "Закрыть (F9)", _toggle)
	_status = Label.new()
	rows.add_child(_status)


func _make_column(index: int) -> Control:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 540.0
	var title := Label.new()
	title.text = "Фаза %d" % (index + 1)
	box.add_child(title)
	var phase := PHASES[index]
	for property in phase.get_property_list():
		if not phase.LABELS.has(property.name):
			continue
		var text: String = phase.LABELS[property.name]
		if property.type == TYPE_BOOL:
			var check := CheckBox.new()
			check.text = text
			check.button_pressed = phase.get(property.name)
			check.toggled.connect(func(on: bool) -> void: phase.set(property.name, on))
			box.add_child(check)
			continue
		var label := Label.new()
		var slider := HSlider.new()
		var limits: PackedStringArray = property.hint_string.split(",") # «от,до,шаг» из @export_range
		slider.min_value = float(limits[0])
		slider.max_value = float(limits[1])
		slider.step = float(limits[2]) if limits.size() > 2 else 1.0
		slider.value = phase.get(property.name)
		label.text = "%s: %s" % [text, slider.value]
		slider.value_changed.connect(func(value: float) -> void:
			phase.set(property.name, value)
			label.text = "%s: %s" % [text, value])
		label.custom_minimum_size.x = 250.0
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := HBoxContainer.new()
		row.add_child(label)
		row.add_child(slider)
		box.add_child(row)
	return box


func _add_button(row: Control, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	row.add_child(button)


## Старый Страж уходит, новый встаёт с нужной фазы; здоровье героя полное
func _fight(from_phase: int) -> void:
	_toggle()
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.has_method("start_fight"):
			enemy.stop_fight()
			enemy.queue_free()
	var player := get_tree().get_first_node_in_group(GameConstants.GROUP_PLAYER) as Player
	player.health_component.heal(player.health_component.max_health)
	var boss := BOSS.instantiate()
	boss.start_phase = from_phase
	spawn_point.add_child(boss)


func _save() -> void:
	for phase in PHASES:
		if ResourceSaver.save(phase) != OK:
			_status.text = "Не сохранилось: игра запущена не из проекта"
			return
	_status.text = "Сохранено. Уровень возьмёт эти же числа"
