extends RefCounted

## Готовит уровень к вырезу перед героем (occlusion_cut.gd): находит материалы, которые его умеют,
## а обычным материалам неподвижных предметов подбирает такую же краску с вырезом.
## Меняется только наложение на узлах, сами файлы материалов и моделей не трогаем.

const INCLUDE := "windhive_cut.gdshaderinc"
const CODE := """shader_type spatial;
render_mode blend_mix, depth_draw_opaque, %s, diffuse_burley, specular_schlick_ggx;
#include "res://levels/components/Windhive/windhive_cut.gdshaderinc"
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D texture_albedo : source_color, %s, repeat_enable;
uniform float roughness = 1.0;
uniform float specular = 0.5;
uniform float metallic = 0.0;
uniform float rim = 0.0;
uniform float rim_tint = 0.5;
uniform float ao_light_affect = 0.0;
uniform vec4 roughness_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform vec4 metallic_channel = vec4(0.0, 0.0, 1.0, 0.0);
uniform vec4 ao_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform vec3 uv1_scale = vec3(1.0);
uniform vec3 uv1_offset = vec3(0.0);
uniform sampler2D texture_roughness : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D texture_metallic : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D texture_ao : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D texture_normal : hint_roughness_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_scale = 1.0;
void vertex() {
	%s
	UV = UV * uv1_scale.xy + uv1_offset.xy;
}
void fragment() {
	if (!IN_SHADOW_PASS && cut_amount(VERTEX, INV_VIEW_MATRIX, VIEW_MATRIX, PROJECTION_MATRIX) > cut_dither(FRAGCOORD.xy)) {
		discard;
	}
	vec4 paint = albedo * texture(texture_albedo, UV)%s;
	ALBEDO = paint.rgb;
	METALLIC = dot(texture(texture_metallic, UV), metallic_channel) * metallic;
	SPECULAR = specular;
	ROUGHNESS = dot(texture(texture_roughness, UV), roughness_channel) * roughness;
	%s
}
"""
const SRGB := "COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), COLOR.rgb * (1.0 / 12.92), lessThan(COLOR.rgb, vec3(0.04045)));"
const CHANNELS: Array[Vector4] = [Vector4(1, 0, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 0, 1, 0), Vector4(0, 0, 0, 1), Vector4(0.3333333, 0.3333333, 0.3333333, 0)]

static var _shaders: Dictionary[String, Shader] = {}
static var _twins: Dictionary[Material, ShaderMaterial] = {}


## Все материалы уровня, которым надо сообщать место героя
static func prepare(level: Node) -> Array[ShaderMaterial]:
	var found: Dictionary[ShaderMaterial, bool] = {}
	_walk(level, found)
	var list: Array[ShaderMaterial] = []
	list.assign(found.keys())
	return list


static func _walk(node: Node, found: Dictionary[ShaderMaterial, bool]) -> void:
	if node is CharacterBody3D or node is RigidBody3D or node is CanvasItem \
			or (node is Skeleton3D and not node.is_in_group(&"cut_view")):
		return # Живое и то, что катается, видно всегда; cut_view — заросли на костях
	if node is MeshInstance3D and node.mesh:
		if node.material_override:
			node.material_override = _pick(node.material_override, found)
		else:
			for i: int in node.mesh.get_surface_count():
				var old: Material = node.get_active_material(i)
				var fresh := _pick(old, found)
				if fresh != old:
					node.set_surface_override_material(i, fresh)
	elif node is MultiMeshInstance3D and node.multimesh and node.multimesh.mesh:
		var mesh: Mesh = node.multimesh.mesh
		if node.material_override:
			node.material_override = _pick(node.material_override, found)
		elif mesh.get_surface_count() == 1:
			var old := mesh.surface_get_material(0)
			var fresh := _pick(old, found)
			if fresh != old:
				node.material_override = fresh
		else:
			for i in mesh.get_surface_count():
				_note(mesh.surface_get_material(i), found)
	for child in node.get_children():
		_walk(child, found)


static func _pick(material: Material, found: Dictionary[ShaderMaterial, bool]) -> Material:
	if material is StandardMaterial3D and _can_copy(material):
		if not _twins.has(material):
			_twins[material] = _copy(material)
		material = _twins[material]
	_note(material, found)
	return material


static func _note(material: Material, found: Dictionary[ShaderMaterial, bool]) -> void:
	if material is ShaderMaterial and material.shader and material.shader.code.contains(INCLUDE):
		found[material as ShaderMaterial] = true


# Только общие материалы из assets: свои, встроенные в сцену, меняют скрипты
static func _can_copy(m: StandardMaterial3D) -> bool:
	return m.resource_path.begins_with("res://assets/") and not m.resource_path.contains("::") \
		and m.transparency in [BaseMaterial3D.TRANSPARENCY_DISABLED, BaseMaterial3D.TRANSPARENCY_ALPHA] \
		and m.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL \
		and m.diffuse_mode == BaseMaterial3D.DIFFUSE_BURLEY and m.specular_mode == BaseMaterial3D.SPECULAR_SCHLICK_GGX \
		and m.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED and m.blend_mode == BaseMaterial3D.BLEND_MODE_MIX \
		and not (m.emission_enabled or m.detail_enabled or m.uv1_triplanar or m.heightmap_enabled or m.clearcoat_enabled \
			or m.backlight_enabled or m.no_depth_test or m.grow)


static func _copy(m: StandardMaterial3D) -> ShaderMaterial:
	var tail := ""
	if m.rim_enabled:
		tail += "RIM = rim; RIM_TINT = rim_tint; "
	if m.normal_enabled:
		tail += "NORMAL_MAP = texture(texture_normal, UV).rgb; NORMAL_MAP_DEPTH = normal_scale; "
	if m.ao_enabled:
		tail += "AO = dot(texture(texture_ao, UV), ao_channel); AO_LIGHT_AFFECT = ao_light_affect; "
	if m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
		tail += "ALPHA = paint.a; "
	var code := CODE % [
		["cull_back", "cull_front", "cull_disabled"][m.cull_mode],
		"filter_nearest" if m.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST else "filter_linear_mipmap",
		SRGB if m.vertex_color_is_srgb else "",
		" * COLOR" if m.vertex_color_use_as_albedo else "", tail]
	if not _shaders.has(code):
		var shader := Shader.new()
		shader.code = code
		_shaders[code] = shader
	var twin := ShaderMaterial.new()
	twin.shader = _shaders[code]
	twin.render_priority = m.render_priority
	twin.next_pass = m.next_pass
	var values := {
		&"albedo": m.albedo_color, &"texture_albedo": m.albedo_texture, &"roughness": m.roughness,
		&"specular": m.metallic_specular, &"metallic": m.metallic, &"rim": m.rim, &"rim_tint": m.rim_tint,
		&"ao_light_affect": m.ao_light_affect, &"normal_scale": m.normal_scale, &"texture_normal": m.normal_texture,
		&"texture_roughness": m.roughness_texture, &"texture_metallic": m.metallic_texture, &"texture_ao": m.ao_texture,
		&"roughness_channel": CHANNELS[m.roughness_texture_channel], &"metallic_channel": CHANNELS[m.metallic_texture_channel],
		&"ao_channel": CHANNELS[m.ao_texture_channel], &"uv1_scale": m.uv1_scale, &"uv1_offset": m.uv1_offset,
	}
	for key: StringName in values:
		if values[key] != null:
			twin.set_shader_parameter(key, values[key])
	return twin
