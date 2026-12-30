extends MeshInstance3D

## Призрачный силуэт героя там, где враги видели его в последний раз. Туда они и пойдут.

const FILL := preload("res://vfx/last_seen_ghost/ghost_fill.gdshader")
const OUTLINE := preload("res://vfx/last_seen_ghost/ghost_outline.gdshader")
const FADE_IN := 0.25
const FADE_OUT := 0.45

var is_shown := false

var _tween: Tween
var _visibility := 0.0:
	set(value):
		_visibility = value
		set_instance_shader_parameter(&"visibility", value)


func _ready() -> void:
	top_level = true
	visible = false
	layers = 2 # Как у героя: следы на силуэт не ложатся
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var outline := ShaderMaterial.new()
	outline.shader = OUTLINE
	outline.render_priority = 1
	var fill := ShaderMaterial.new()
	fill.shader = FILL
	fill.next_pass = outline
	material_override = fill


## Запоминает позу, в которой героя видели
func capture(player: Player, place: Vector3) -> void:
	var body := player.get_node("character/root/Skeleton3D/Character_mesh") as MeshInstance3D
	var pose := body.bake_mesh_from_current_skeleton_pose()
	var head := player.face.bake_mesh_from_current_skeleton_pose()
	pose.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, head.surface_get_arrays(0))
	mesh = pose
	global_transform = Transform3D(body.global_basis, body.global_position + place - player.global_position)
	# Мог быть в прыжке с поджатыми ногами: ставим силуэт на землю
	global_position.y += place.y - (global_transform * mesh.get_aabb()).position.y


func appear() -> void:
	if is_shown or not mesh:
		return
	is_shown = true
	visible = true
	_fade(1.0, FADE_IN)


func vanish() -> void:
	if not is_shown:
		return
	is_shown = false
	_fade(0.0, FADE_OUT).tween_callback(hide)


func _fade(to: float, time: float) -> Tween:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "_visibility", to, time)
	return _tween
