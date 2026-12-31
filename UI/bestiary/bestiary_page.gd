extends Control

## Записи: разворот дневника. Слева карточки, справа выбранное. Четыре вкладки: чудовища (common/data/bestiary.gd),
## находки (common/data/finds.gd), уровни (common/data/levels.gd, счёт — PlayerData.level_stats) и приёмы (common/data/moves.gd).

signal closed

const BESTIARY := preload("res://common/data/bestiary.gd")
const FINDS := preload("res://common/data/finds.gd")
const LEVELS := preload("res://common/data/levels.gd")
const MOVES := preload("res://common/data/moves.gd")
const SILHOUETTE := preload("res://ui/bestiary/ink_silhouette.gdshader")
const KEY_INK := preload("res://ui/menus/controls_ink.gdshader")
const DOT := preload("res://assets/ui/shop/dot.png")
const DOT_EMPTY := preload("res://assets/ui/shop/dot_empty.png")
const VABO := preload("res://assets/ui/diary/vabo.png")
const ARROW_WEAKNESS := preload("res://assets/ui/diary/arrow_red.png")
const ARROW_RESISTANCE := preload("res://assets/ui/diary/arrow.png")
const SOUND_SELECT := preload("res://assets/audio/bookFlip2.ogg")
const CARD_SIZE := Vector2(330, 326)
const TITLE_SIZE := 38
const UNKNOWN := "???"
const PAGE_SIZE := 4 ## Карточек на левой странице
const ROMAN: Array[String] = ["", "I", "II", "III"]
const FADED := 0.45
const GLOW_ALPHA := 0.55
const GOLD_GLOW_ALPHA := 0.95

enum Tab { MONSTERS, FINDS, LEVELS, MOVES }

var _tab := Tab.MONSTERS
var _levels: Dictionary[StringName, Dictionary] = {} ## Путь уровня — строка из levels.gd
var _selected: StringName
var _cards: Dictionary[StringName, Button] = {}
var _fresh: Array[StringName] = [] ## Открыты, но ещё не прочитаны
var _ink := ShaderMaterial.new()
var _key_ink := ShaderMaterial.new()
var _glow_texture := _make_round([0.0, 0.45, 1.0], [0.9, 0.55, 0.0])
var _dot_texture := _make_round([0.0, 0.8, 0.95], [1.0, 1.0, 0.0])

@onready var _center: Control = $Center
@onready var _grid: GridContainer = $Center/Cards
@onready var _portrait: TextureRect = $Center/Portrait
@onready var _name: Label = $Center/MonsterName
@onready var _about: Label = $Center/About
@onready var _traits: Label = $Center/Traits
@onready var _marks: HBoxContainer = $Center/Marks
@onready var _page: Label = $Center/PageNumber
@onready var _count: Label = $Center/FindsCount
@onready var _btn_prev: Button = $Center/BtnPrev
@onready var _btn_next: Button = $Center/BtnNext
@onready var _btn_back: Button = $Center/BtnBack
@onready var _level_stats: VBoxContainer = $Center/LevelStats
@onready var _glow: TextureRect = $Center/Glow
@onready var _btn_skin: Button = $Center/BtnSkin
@onready var _tabs: Array[Button] = [$Center/Tabs/BtnMonsters, $Center/Tabs/BtnFinds, $Center/Tabs/BtnLevels, $Center/Tabs/BtnMoves]


func _ready() -> void:
	visible = false
	_ink.shader = SILHOUETTE
	_key_ink.shader = KEY_INK
	_glow.texture = _glow_texture
	for id in BESTIARY.PORTRAITS:
		_add_card(id, BESTIARY.PORTRAITS[id])
	for id in FINDS.PORTRAITS:
		_add_card(id, FINDS.PORTRAITS[id])
	for level in LEVELS.LEVELS:
		_levels[StringName(level["path"])] = level
		_add_card(StringName(level["path"]), level["picture"])
	for id in MOVES.MOVES:
		_add_card(id, load(MOVES.ART % MOVES.MOVES[id]["icon"]))
	_selected = _cards.keys()[0]
	_btn_back.pressed.connect(close)
	_btn_skin.pressed.connect(_toggle_skin)
	_btn_skin.focus_neighbor_left = _btn_skin.get_path_to(_cards[FINDS.SWORD_SKIN])
	_cards[FINDS.SWORD_SKIN].focus_neighbor_right = _cards[FINDS.SWORD_SKIN].get_path_to(_btn_skin)
	_btn_prev.pressed.connect(_turn.bind(-1))
	_btn_next.pressed.connect(_turn.bind(1))
	for tab in _tabs.size():
		_tabs[tab].pressed.connect(_open_tab.bind(tab))
	PlayerData.monster_seen.connect(func(id: StringName): _fresh.append(id))
	PlayerData.persistent_id_completed.connect(func(id: StringName):
		if FINDS.PORTRAITS.has(id):
			_fresh.append(id)
			if id in FINDS.SWORD_SKIN_SET and PlayerData.is_sword_skin_open():
				_fresh.erase(FINDS.SWORD_SKIN)
				_fresh.append(FINDS.SWORD_SKIN))
	PlayerData.level_cleared.connect(func(path: String): _fresh.append(StringName(path)))
	PlayerData.ability_unlocked.connect(func(ability: StringName):
		for id in MOVES.MOVES:
			if MOVES.MOVES[id]["need"] == ability and MOVES.is_known(id):
				_fresh.append(id))
	resized.connect(_fit_to_view)
	_fit_to_view()


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		close()
	elif visible and _turn_step(event) != 0:
		get_viewport().set_input_as_handled()
		_turn(_turn_step(event))


func open() -> void:
	for id in _cards:
		_refresh_card(id)
	visible = true
	# Сразу показываем последнюю новую запись
	var id: StringName = _selected if _fresh.is_empty() else _fresh[-1]
	_tab = _tab_of(id)
	_show_page_of(id)
	_cards[id].grab_focus()
	_select(id)


func _open_tab(tab: Tab) -> void:
	if tab == _tab:
		return
	_tab = tab
	var id := _ids()[0]
	_show_page_of(id)
	_select(id)
	AudioManager.play_ui_sound(SOUND_SELECT, -8.0)


func _ids() -> Array[StringName]:
	match _tab:
		Tab.FINDS:
			return FINDS.PORTRAITS.keys()
		Tab.LEVELS:
			return _levels.keys()
		Tab.MOVES:
			return MOVES.MOVES.keys()
	return BESTIARY.PORTRAITS.keys()


func _tab_of(id: StringName) -> Tab:
	if _levels.has(id):
		return Tab.LEVELS
	if MOVES.MOVES.has(id):
		return Tab.MOVES
	return Tab.FINDS if FINDS.PORTRAITS.has(id) else Tab.MONSTERS


func _is_known(id: StringName) -> bool:
	match _tab_of(id):
		Tab.FINDS:
			return PlayerData.is_persistent_id_complete(id)
		Tab.LEVELS:
			return PlayerData.level_clears.has(String(id))
		Tab.MOVES:
			return MOVES.is_known(id)
	return PlayerData.is_monster_seen(id)


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


# Колесо мыши, PageUp/PageDown и L1/R1 листают страницы
func _turn_step(event: InputEvent) -> int:
	if not event.is_pressed():
		return 0
	if event is InputEventMouseButton:
		return int(event.button_index == MOUSE_BUTTON_WHEEL_DOWN) - int(event.button_index == MOUSE_BUTTON_WHEEL_UP)
	if event is InputEventKey:
		return int(event.keycode == KEY_PAGEDOWN) - int(event.keycode == KEY_PAGEUP)
	if event is InputEventJoypadButton:
		return int(event.button_index == JOY_BUTTON_RIGHT_SHOULDER) - int(event.button_index == JOY_BUTTON_LEFT_SHOULDER)
	return 0


func _turn(step: int) -> void:
	var pages := _pages()
	var id: StringName = pages[posmod(_page_of(pages, _selected) + step, pages.size())][0]
	_show_page_of(id)
	_cards[id].grab_focus()


# Страницы вкладки. У находок новый уровень начинается с новой страницы
func _pages() -> Array[Array]:
	var pages: Array[Array] = []
	var groups: Array = FINDS.BY_LEVEL if _tab == Tab.FINDS else [_ids()]
	for group: Array in groups:
		for start in range(0, group.size(), PAGE_SIZE):
			pages.append(group.slice(start, start + PAGE_SIZE))
	return pages


func _page_of(pages: Array[Array], id: StringName) -> int:
	return maxi(pages.find_custom(func(page: Array) -> bool: return id in page), 0)


func _show_page_of(id: StringName) -> void:
	var pages := _pages()
	var page := _page_of(pages, id)
	for card_id in _cards:
		_cards[card_id].visible = card_id in pages[page]
	_count.visible = _tab == Tab.FINDS
	if _count.visible:
		_fill_count(pages[page][0])
	for tab in _tabs.size():
		_tabs[tab].modulate.a = 1.0 if tab == _tab else FADED
	_page.text = "%d / %d" % [page + 1, pages.size()]
	for node: Control in [_page, _btn_prev, _btn_next]:
		node.visible = pages.size() > 1


func _add_card(id: StringName, texture: Texture2D) -> void:
	var card := Button.new()
	card.add_to_group(AudioManager.GROUP_OWN_SOUND)
	card.theme_type_variation = &"PaperButton"
	card.custom_minimum_size = CARD_SIZE
	card.focus_entered.connect(_on_card_focused.bind(id))
	# В этой группе наведение мышью само не выбирает
	card.mouse_entered.connect(card.grab_focus)
	_grid.add_child(card)
	_cards[id] = card

	if FINDS.PORTRAITS.has(id):
		var glow := TextureRect.new()
		glow.name = "Glow"
		glow.texture = _glow_texture
		glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glow.position = Vector2(12, -6)
		glow.size = Vector2(CARD_SIZE.x - 24.0, 286)
		glow.modulate = _glow_color(id)
		card.add_child(glow)

	var picture := TextureRect.new()
	picture.name = "Picture"
	picture.texture = texture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS # Уменьшены в 5 раз
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.position = Vector2(12, 8)
	picture.size = Vector2(CARD_SIZE.x - 24.0, 258)
	card.add_child(picture)

	var title := _make_label(TITLE_SIZE)
	title.name = "Title"
	title.position = Vector2(0, 262)
	title.size = Vector2(CARD_SIZE.x, 54)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.add_child(title)

	var mark := _make_label(34)
	mark.name = "Mark"
	mark.text = "bestiary_new"
	mark.add_theme_color_override("font_color", card.get_theme_color("font_hover_color", &"PaperButton"))
	mark.position = Vector2(8, 0)
	mark.rotation = -0.12
	card.add_child(mark)


func _make_label(font_size: int) -> Label:
	var label := Label.new()
	label.theme_type_variation = &"PaperLabel"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	if font_size >= 38: # Крупное — заголовок
		label.add_theme_font_override("font", preload("res://assets/_master/heading_font.tres"))
	return label


# Длинное имя — мельче, иначе залезает на соседнюю карточку
func _fit_title(title: Label) -> void:
	var font := title.get_theme_font("font")
	var width := font.get_string_size(tr(title.text), HORIZONTAL_ALIGNMENT_LEFT, -1, TITLE_SIZE).x
	title.add_theme_font_size_override("font_size", mini(TITLE_SIZE, int(TITLE_SIZE * CARD_SIZE.x / width)))
	title.size.x = CARD_SIZE.x


func _refresh_card(id: StringName) -> void:
	var known := _is_known(id)
	_cards[id].get_node("Picture").material = null if known else _ink
	var title: Label = _cards[id].get_node("Title")
	title.text = _name_key(id) if known else UNKNOWN
	_fit_title(title)
	_cards[id].get_node("Mark").visible = known and id in _fresh
	if FINDS.PORTRAITS.has(id):
		_cards[id].get_node("Glow").visible = known


func _on_card_focused(id: StringName) -> void:
	if id == _selected:
		return
	_select(id)
	AudioManager.play_ui_sound(SOUND_SELECT, -12.0)


func _select(id: StringName) -> void:
	_selected = id
	_fresh.erase(id)
	_refresh_card(id)
	var known := _is_known(id)
	_portrait.texture = _cards[id].get_node("Picture").texture
	_portrait.material = null if known else _ink
	_name.text = _name_key(id) if known else UNKNOWN
	_traits.text = ""
	_fill_marks(id if known else &"")
	_glow.visible = known and _tab == Tab.FINDS
	_btn_skin.visible = false
	_level_stats.visible = known and _tab == Tab.LEVELS
	match _tab:
		Tab.MONSTERS:
			_about.text = BESTIARY.about_key(id) if known else "bestiary_unknown_about"
		Tab.FINDS:
			_about.text = FINDS.about_key(id) if known else "find_unknown_about"
			_glow.modulate = _glow_color(id)
			if known and id == FINDS.SWORD_SKIN:
				_refresh_skin()
		Tab.LEVELS:
			_about.text = "" if known else "level_unknown_about"
			if known:
				_fill_level_stats(String(id))
		Tab.MOVES:
			_about.text = MOVES.about_key(id) if known else "move_unknown_about"
			if known:
				_fill_keys(id)


# Уровень этой страницы и сколько на нём найдено. Названия не пишем: дальних уровней игрок ещё не видел
func _fill_count(id: StringName) -> void:
	for level in FINDS.BY_LEVEL.size():
		var group: Array = FINDS.BY_LEVEL[level]
		if id in group:
			var found := group.filter(PlayerData.is_persistent_id_complete).size()
			_count.text = tr("finds_count") % [level + 1, found, group.size()]


# Собран весь набор — скалку можно взять в руки вместо меча
func _refresh_skin() -> void:
	_btn_skin.visible = PlayerData.is_sword_skin_open()
	_btn_skin.text = "skin_sword_take_off" if PlayerData.sword_skin else "skin_sword_wear"
	if not _btn_skin.visible:
		_traits.text = "skin_sword_locked"
	else:
		_traits.text = "skin_sword_waits" if PlayerData.sword_skin and not PlayerData.is_ability_unlocked(&"sword") else ""


func _toggle_skin() -> void:
	PlayerData.set_sword_skin(not PlayerData.sword_skin)
	SaveManager.save_permanent_event()
	_refresh_skin()


func _glow_color(id: StringName) -> Color:
	return Color(FINDS.color_of(id), GOLD_GLOW_ALPHA if FINDS.rank_of(id) == PlayerData.MAX_ECHO else GLOW_ALPHA)


static func _make_round(offsets: PackedFloat32Array, alphas: PackedFloat32Array) -> GradientTexture2D:
	var texture := GradientTexture2D.new()
	texture.gradient = Gradient.new()
	texture.gradient.offsets = offsets
	texture.gradient.colors = PackedColorArray(Array(alphas).map(func(alpha: float) -> Color: return Color(1, 1, 1, alpha)))
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


func _name_key(id: StringName) -> String:
	match _tab_of(id):
		Tab.FINDS:
			return FINDS.name_key(id)
		Tab.LEVELS:
			return _levels[id]["name"]
		Tab.MOVES:
			return MOVES.name_key(id)
	return BESTIARY.name_key(id)


# Находки и последнее прохождение, ниже по строке на каждую ступень. «?» — счёт из времён до этой страницы
func _fill_level_stats(path: String) -> void:
	for row in _level_stats.get_children():
		_level_stats.remove_child(row)
		row.queue_free()
	var stats: Dictionary = PlayerData.level_stats.get(path, {})
	_add_finds_stat(path, stats)
	var last_title := tr("level_last_run")
	if stats.has("last_rank"):
		last_title += " (%s)" % _rank_title(stats["last_rank"])
	_add_stat(last_title, str(stats.get("last", "?")), VABO)

	var cleared: int = PlayerData.level_clears.get(path, 0)
	for rank in PlayerData.MAX_ECHO + 1:
		var score: Dictionary = stats.get("ranks", {}).get(str(rank), {})
		if rank > PlayerData.get_open_rank(path):
			_add_stat(_rank_title(rank), tr("level_rank_locked"), null, DOT_EMPTY).modulate.a = FADED
		elif rank >= cleared and score.is_empty():
			_add_stat(_rank_title(rank), tr("level_rank_open"), null, DOT_EMPTY)
		else:
			_add_stat(_rank_title(rank), "%s / %s" % [score.get("vabo", "?"), score.get("total", "?")], VABO, DOT if rank < cleared else DOT_EMPTY)


# У каждой ступени свой цвет и счёт. Про запертые ступени молчим: сюрприз
func _add_finds_stat(path: String, stats: Dictionary) -> void:
	var counts: Dictionary[int, Vector2i] = {} # Ступень — найдено, всего
	for id: String in stats.get("finds", []):
		var rank := FINDS.rank_of(id)
		if rank <= PlayerData.get_open_rank(path):
			counts[rank] = counts.get(rank, Vector2i.ZERO) + Vector2i(int(PlayerData.is_persistent_id_complete(id)), 1)
	if counts.is_empty():
		_add_stat(tr("finds_title"), tr("level_finds_none") if stats.has("finds") else "?")
		return
	var ranks := counts.keys()
	ranks.sort()
	var row: Control
	for rank: int in ranks:
		var text := "%d / %d" % [counts[rank].x, counts[rank].y]
		if row:
			var label := _make_label(38)
			label.text = text
			row.add_child(label)
		else:
			row = _add_stat(tr("finds_title"), text)
		if ranks.size() > 1:
			var dot := _make_icon(_dot_texture, Vector2(24, 24))
			dot.modulate = FINDS.COLORS[rank]
			row.add_child(dot)


func _rank_title(rank: int) -> String:
	return tr("echo_normal") if rank == 0 else tr("echo_title") % ROMAN[rank]


func _add_stat(title: String, value: String, icon: Texture2D = null, dot: Texture2D = null) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	if dot:
		row.add_child(_make_icon(dot, Vector2(30, 30)))
	for text: String in [title, value]:
		var label := _make_label(38)
		label.text = text
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		if text == title:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
	if icon:
		row.add_child(_make_icon(icon, Vector2(26, 34)))
	_level_stats.add_child(row)
	return row


func _make_icon(texture: Texture2D, icon_size: Vector2) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = icon_size
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


# Кнопки приёма по порядку, для того устройства, что в руках
func _fill_keys(id: StringName) -> void:
	for key: String in MOVES.MOVES[id]["keys"]:
		if key.begins_with(MOVES.HOLD):
			var hold := _make_label(34)
			hold.text = "move_hold"
			_marks.add_child(hold)
		var icon := _make_icon(InputHelper.get_icon(key.trim_prefix(MOVES.HOLD)), Vector2(80, 80))
		icon.material = _key_ink
		_marks.add_child(icon)


# Слабости и стойкость значками: умение и стрелка рядом
func _fill_marks(id: StringName) -> void:
	for old: Node in _marks.get_children():
		old.free()
	for group: Array in [["bestiary_strong", BESTIARY.STRONG, ARROW_WEAKNESS], ["bestiary_weak", BESTIARY.WEAK, ARROW_RESISTANCE]]:
		if not group[1].has(id):
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		var title := _make_label(34)
		title.text = group[0]
		title.custom_minimum_size.x = 142.0
		row.add_child(title)
		for key: String in group[1][id]:
			var icon := _make_icon(BESTIARY.ICONS[key], Vector2(76, 76))
			row.add_child(icon)
			if key == "combo":
				var times := _make_label(34)
				times.text = "×3"
				row.add_child(times)
			var arrow := _make_icon(group[2], Vector2(58, 72))
			arrow.flip_v = group[2] == ARROW_RESISTANCE
			row.add_child(arrow)
		_marks.add_child(row)


# Разворот нарисован под 1920x1080: в проекте нет window/stretch, поэтому масштабируем сами
func _fit_to_view() -> void:
	_center.scale = Vector2.ONE * minf(size.x / 1920.0, size.y / 1080.0)
