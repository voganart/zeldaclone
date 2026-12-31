extends RefCounted

## Краски Цветка: серая и цветущая палитры в одной картинке, amount 0..1 переводит из первой во вторую.
## Цвет поднимается снизу вверх: корни, стебель, листья, юбка, лепестки, бутон. Одни краски на босса и все его корни.

const GRAY := preload("res://assets/models/characters/flower_boss/flower_palette.png")
const BLOOM := preload("res://assets/models/characters/flower_boss/flower_bloom.png")
const PAINT := preload("res://assets/models/characters/flower_boss/flower_palette.tres")
const GLOW := preload("res://assets/models/characters/flower_boss/flower_glow.tres")
const CELLS := 8
const PIXELS := 4 # Сторона клетки в общей картинке
const SPREAD := 0.65 ## Насколько верх отстаёт от низа
## Порядок клеток тот же, что в PAIRS у tools/blender/gen_flower.py
const HEIGHT: Array[float] = [
	0.85, 0.85, 0.65, 0.65, 0.65, 0.45, 0.45, 0.6,
	0.15, 0.15, 0.3, 0.3, 0.0, 0.0, 0.0, 0.0,
	0.95, 0.9, 0.9, 0.9, 0.9, 0.9, 0.9, 0.95,
	0.5, 0.9, 0.0, 0.0, 0.0, 0.0, 0.0, 0.7, 0.7,
]

var amount := 0.0: set = set_amount

var _image: Image
var _texture: ImageTexture
var _from: Array[Color] = []
var _to: Array[Color] = []
var _paint: ShaderMaterial
var _glow: StandardMaterial3D


func _init() -> void:
	var gray := _pixels(GRAY)
	var bloom := _pixels(BLOOM)
	var size := gray.get_width() / CELLS
	for i in HEIGHT.size():
		var at := Vector2i(i % CELLS, i / CELLS) * size + Vector2i.ONE * (size / 2)
		_from.append(gray.get_pixelv(at))
		_to.append(bloom.get_pixelv(at))
	_image = Image.create_empty(CELLS * PIXELS, CELLS * PIXELS, false, Image.FORMAT_RGBA8)
	_fill()
	_texture = ImageTexture.create_from_image(_image)
	_paint = PAINT.duplicate()
	_paint.set_shader_parameter("albedo_texture", _texture)
	_glow = GLOW.duplicate()
	_glow.albedo_texture = _texture


func set_amount(value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	if is_equal_approx(value, amount):
		return
	amount = value
	_fill()
	_texture.update(_image)


func dress(model: Node) -> void:
	for mesh: MeshInstance3D in model.find_children("Body", "MeshInstance3D", true, false):
		mesh.set_surface_override_material(0, _paint)
		if mesh.get_surface_override_material_count() > 1:
			mesh.set_surface_override_material(1, _glow)


func get_paint() -> ShaderMaterial:
	return _paint


func _pixels(texture: Texture2D) -> Image:
	var image := texture.get_image()
	if image.is_compressed():
		image.decompress()
	return image


func _fill() -> void:
	for i in _from.size():
		var weight := smoothstep(0.0, 1.0, (amount * (1.0 + SPREAD) - HEIGHT[i] * SPREAD))
		_image.fill_rect(Rect2i(Vector2i(i % CELLS, i / CELLS) * PIXELS, Vector2i.ONE * PIXELS), _from[i].lerp(_to[i], weight))
