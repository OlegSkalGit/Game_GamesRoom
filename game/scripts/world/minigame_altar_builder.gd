extends RefCounted

static var _pedestal_mesh: ArrayMesh
static var _ring_mesh: TorusMesh
static var _crystal_mesh: ArrayMesh
static var _col_box: BoxShape3D
static var _stone_mats: Dictionary = {}


static func _get_pedestal_mesh() -> ArrayMesh:
	if _pedestal_mesh != null:
		return _pedestal_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts: Array[Array] = [
		[Vector3(1.18, 0.22, 1.18), Vector3(0.0, 0.11, 0.0)],
		[Vector3(0.76, 0.08, 0.76), Vector3(0.0, 0.26, 0.0)],
		[Vector3(0.50, 0.78, 0.50), Vector3(0.0, 0.69, 0.0)],
		[Vector3(0.86, 0.14, 0.86), Vector3(0.0, 1.12, 0.0)],
	]
	for p: Array in parts:
		var bm := BoxMesh.new()
		bm.size = p[0] as Vector3
		st.append_from(bm, 0, Transform3D(Basis.IDENTITY, p[1] as Vector3))
	st.generate_tangents()
	_pedestal_mesh = st.commit()
	return _pedestal_mesh


static func _get_ring_mesh() -> TorusMesh:
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.68
		_ring_mesh.outer_radius = 0.80
		_ring_mesh.rings = 16
		_ring_mesh.ring_segments = 8
	return _ring_mesh


static func _get_crystal_mesh() -> ArrayMesh:
	if _crystal_mesh != null:
		return _crystal_mesh
	# Crisp flat-faceted 6-sided bipyramid crystal catching sharp specular highlights
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0.0, 0.36, 0.0)
	var bot := Vector3(0.0, -0.36, 0.0)
	var rad := 0.26
	var sides := 6
	for i: int in range(sides):
		var a0 := float(i) * TAU / float(sides)
		var a1 := float(i + 1) * TAU / float(sides)
		var p0 := Vector3(cos(a0) * rad, 0.02, sin(a0) * rad)
		var p1 := Vector3(cos(a1) * rad, 0.02, sin(a1) * rad)
		# Upper facet
		var n_up := (p0 - top).cross(p1 - top).normalized()
		st.set_normal(n_up); st.set_uv(Vector2(0.5, 0.0)); st.add_vertex(top)
		st.set_normal(n_up); st.set_uv(Vector2(1.0, 0.5)); st.add_vertex(p1)
		st.set_normal(n_up); st.set_uv(Vector2(0.0, 0.5)); st.add_vertex(p0)
		# Lower facet
		var n_dn := (p1 - bot).cross(p0 - bot).normalized()
		st.set_normal(n_dn); st.set_uv(Vector2(0.5, 1.0)); st.add_vertex(bot)
		st.set_normal(n_dn); st.set_uv(Vector2(0.0, 0.5)); st.add_vertex(p0)
		st.set_normal(n_dn); st.set_uv(Vector2(1.0, 0.5)); st.add_vertex(p1)
	_crystal_mesh = st.commit()
	return _crystal_mesh


static func _get_stone_mat(stone_col: Color) -> StandardMaterial3D:
	var key := stone_col.to_html(false)
	if _stone_mats.has(key):
		return _stone_mats[key] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = stone_col
	m.roughness = 0.68
	m.metallic = 0.14
	m.uv1_scale = Vector3(1.5, 1.5, 1.0)
	var nor := load("res://assets/textures/pbr/marble_01/nor.jpg") as Texture2D
	if nor:
		m.normal_enabled = true
		m.normal_texture = nor
		m.normal_scale = 0.75
	var rgh := load("res://assets/textures/pbr/marble_01/rough.jpg") as Texture2D
	if rgh:
		m.roughness_texture = rgh
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.roughness = 0.95
	_stone_mats[key] = m
	return m


static func _get_col_box() -> BoxShape3D:
	if _col_box == null:
		_col_box = BoxShape3D.new()
		_col_box.size = Vector3(1.25, 2.1, 1.25)
	return _col_box


## Builds reusable obsidian crystal minigame altars for world realms.
static func create_altar(
	parent: Node3D,
	world_pos: Vector3,
	aid: String,
	title: String,
	accent_col: Color,
	claimed_col: Color,
	stone_col: Color = Color(0.11, 0.10, 0.13)
) -> Dictionary:
	var root := Node3D.new()
	root.name = "GameAltar_%s" % aid
	root.position = world_pos
	parent.add_child(root)

	var pedestal := MeshInstance3D.new()
	pedestal.mesh = _get_pedestal_mesh()
	pedestal.material_override = _get_stone_mat(stone_col)
	pedestal.visibility_range_end = 78.0
	pedestal.visibility_range_end_margin = 6.0
	pedestal.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	root.add_child(pedestal)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = accent_col
	ring_mat.roughness = 0.25
	ring_mat.metallic = 0.20
	ring_mat.emission_enabled = true
	ring_mat.emission = accent_col
	ring_mat.emission_energy_multiplier = 2.6

	var ring := MeshInstance3D.new()
	ring.mesh = _get_ring_mesh()
	ring.material_override = ring_mat
	ring.position = Vector3(0.0, 0.04, 0.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visibility_range_end = 72.0
	ring.visibility_range_end_margin = 5.0
	ring.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	root.add_child(ring)

	var crys_mat := StandardMaterial3D.new()
	crys_mat.albedo_color = accent_col.lerp(Color.WHITE, 0.25)
	crys_mat.emission_enabled = true
	crys_mat.emission = accent_col
	crys_mat.emission_energy_multiplier = 4.0
	crys_mat.roughness = 0.12
	crys_mat.metallic = 0.28

	var crystal := MeshInstance3D.new()
	crystal.mesh = _get_crystal_mesh()
	crystal.material_override = crys_mat
	crystal.position = Vector3(0.0, 1.66, 0.0)
	crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crystal.visibility_range_end = 78.0
	crystal.visibility_range_end_margin = 6.0
	crystal.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	root.add_child(crystal)

	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.position = Vector3(0.0, 1.0, 0.0)
	var cs := CollisionShape3D.new()
	cs.shape = _get_col_box()
	body.add_child(cs)
	body.set_meta("interact_id", aid)
	body.set_meta("interact_title", title)
	root.add_child(body)

	return {
		"id": aid,
		"pos": world_pos,
		"used": false,
		"root": root,
		"crystal": crystal,
		"ring": ring,
		"crys_mat": crys_mat,
		"ring_mat": ring_mat,
		"body": body,
		"base_y": 1.66,
		"accent_col": accent_col,
		"claimed_col": claimed_col,
	}


static func set_altar_used(info: Dictionary, used: bool) -> void:
	info["used"] = used
	var col: Color = (info["claimed_col"] if used else info["accent_col"]) as Color
	var crys_mat: StandardMaterial3D = info.get("crys_mat")
	if crys_mat:
		crys_mat.albedo_color = col.lerp(Color.WHITE, 0.22)
		crys_mat.emission = col
		crys_mat.emission_energy_multiplier = 2.0 if used else 4.0
	var ring_mat: StandardMaterial3D = info.get("ring_mat")
	if ring_mat:
		ring_mat.albedo_color = col
		ring_mat.emission = col
		ring_mat.emission_energy_multiplier = 1.1 if used else 2.6
