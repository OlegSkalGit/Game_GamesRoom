class_name PbrMat
extends RefCounted

## Shared PBR texture/material loader across both `assets/textures/pbr/<name>` (.jpg)
## and `assets/textures/pbr_custom/<name>` (.png), avoiding duplicated loaders and
## ensuring normal, roughness, metallic, and AO maps are always bound when present.

static var _tex_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}


static func clear_cache() -> void:
	_tex_cache.clear()
	_mat_cache.clear()


static func make_shared(
	folder: String,
	tint: Color = Color.WHITE,
	uv_scale: Vector3 = Vector3.ONE,
	rough_mult: float = 1.0,
	metal: float = 0.0,
	triplanar: bool = false,
	normal_scale: float = 0.85
) -> StandardMaterial3D:
	var key := "%s|%s|%.3f,%.3f,%.3f|%.3f|%.3f|%d|%.3f" % [
		folder, tint.to_html(true), uv_scale.x, uv_scale.y, uv_scale.z,
		rough_mult, metal, 1 if triplanar else 0, normal_scale
	]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := make(folder, tint, uv_scale, rough_mult, metal, triplanar, normal_scale)
	_mat_cache[key] = m
	return m


static func make_proxy_mat(rough: float = 0.90, metal: float = 0.04) -> StandardMaterial3D:
	var key := "__proxy__|%.3f|%.3f" % [rough, metal]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	m.metallic = metal
	_mat_cache[key] = m
	return m


static func _load_tex(base_dir: String, slot: String, ext: String) -> Texture2D:
	var path := "%s/%s.%s" % [base_dir, slot, ext]
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		_tex_cache[path] = tex
		return tex
	return null


static func resolve_dir_and_ext(folder: String) -> Array:
	var custom_dir := "res://assets/textures/pbr_custom/" + folder
	if ResourceLoader.exists(custom_dir + "/diff.png"):
		return [custom_dir, "png"]
	var pbr_dir := "res://assets/textures/pbr/" + folder
	if ResourceLoader.exists(pbr_dir + "/diff.jpg"):
		return [pbr_dir, "jpg"]
	if ResourceLoader.exists(pbr_dir + "/diff.png"):
		return [pbr_dir, "png"]
	return ["", ""]


static func make(
	folder: String,
	tint: Color = Color.WHITE,
	uv_scale: Vector3 = Vector3.ONE,
	rough_mult: float = 1.0,
	metal: float = 0.0,
	triplanar: bool = false,
	normal_scale: float = 0.85
) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.uv1_scale = uv_scale
	m.metallic = metal
	m.roughness = rough_mult
	if triplanar:
		m.uv1_triplanar = true
		m.uv1_triplanar_sharpness = 2.0

	var info := resolve_dir_and_ext(folder)
	var base_dir: String = info[0]
	var ext: String = info[1]
	if base_dir == "":
		return m

	var diff := _load_tex(base_dir, "diff", ext)
	var nor := _load_tex(base_dir, "nor", ext)
	var rgh := _load_tex(base_dir, "rough", ext)
	var met := _load_tex(base_dir, "metal", ext)
	var ao := _load_tex(base_dir, "ao", ext)

	if diff:
		m.albedo_texture = diff
	if nor:
		m.normal_enabled = true
		m.normal_texture = nor
		m.normal_scale = normal_scale
	if rgh:
		m.roughness_texture = rgh
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		if rough_mult < 0.0:
			m.roughness = 1.0
	if met:
		m.metallic_texture = met
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		if metal <= 0.0:
			m.metallic = 1.0
	if ao:
		m.ao_enabled = true
		m.ao_texture = ao
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.ao_light_affect = 0.35
	return m
