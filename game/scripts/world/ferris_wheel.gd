class_name FerrisWheel
extends Node3D

const FULL_ROT_SECONDS := 60.0
const OMEGA := TAU / FULL_ROT_SECONDS
const WHEEL_RADIUS := 10.5
const HANGER_LEN := 2.18
const HUB_Y := WHEEL_RADIUS + HANGER_LEN + 0.56 # Bottom cabin floor rests at y=0.56m
const CABIN_COUNT := 12

var _angle: float = -PI * 0.5 # Start with cabin #0 right at the bottom boarding platform
var _rotor: Node3D
var _cabins: Array[Dictionary] = []
var _bulb_mats: Array[StandardMaterial3D] = []
var _cabin_lantern_mat: StandardMaterial3D
var _hub_light: OmniLight3D
var _is_dark: bool = false
var _darkness: float = 0.0
var _light_t: float = 0.0


func _ready() -> void:
	_build_structure()
	_sync_cabins()


func _mat(col: Color, rough: float = 0.55, metal: float = 0.15, emit_c: Color = Color.BLACK, emit_e: float = 0.0, coat: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if coat > 0.0:
		m.clearcoat_enabled = true
		m.clearcoat = coat
		m.clearcoat_roughness = 0.22
	if emit_e > 0.0 or emit_c != Color.BLACK:
		m.emission_enabled = true
		m.emission = emit_c if emit_c != Color.BLACK else col
		m.emission_energy_multiplier = emit_e
	return m


func _pbr_mat(folder: String, col: Color, uv_scale: Vector3, rough: float = 0.85, metal: float = 0.04, triplanar: bool = false) -> StandardMaterial3D:
	return PbrMat.make(folder, col, uv_scale, rough, metal, triplanar, 0.85)


func _add_part(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, cast_sh: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	if not cast_sh:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_box_col(body: StaticBody3D, size: Vector3, pos: Vector3, mat: Material = null, visual_parent: Node3D = null) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	body.add_child(cs)
	if mat != null:
		var bm := BoxMesh.new()
		bm.size = size
		_add_part(visual_parent if visual_parent else body, bm, pos, mat)


func _commit_merged(parent: Node3D, st: SurfaceTool, mat: Material, node_name: String, cast_sh: bool = true, gen_tangents: bool = false) -> MeshInstance3D:
	if gen_tangents:
		st.generate_tangents()
	var mesh := st.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return null
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_structure() -> void:
	var pad_mat := _pbr_mat("concrete_clean", Color(0.68, 0.66, 0.62), Vector3(0.45, 0.45, 0.45), 0.96, 0.04, true)
	var steel_mat := _pbr_mat("steel_clean", Color(0.92, 0.88, 0.80), Vector3(2.0, 2.0, 1.0), 0.82, 0.86)
	steel_mat.clearcoat_enabled = true; steel_mat.clearcoat = 0.25; steel_mat.clearcoat_roughness = 0.22
	var red_steel := _pbr_mat("steel_brushed", Color(0.84, 0.18, 0.20), Vector3(2.0, 2.0, 1.0), 0.78, 0.56)
	red_steel.clearcoat_enabled = true; red_steel.clearcoat = 0.45; red_steel.clearcoat_roughness = 0.18
	var gold_mat := _pbr_mat("gold_polished", Color(1.0, 0.92, 0.74), Vector3(2.0, 2.0, 1.0), 0.78, 0.92)
	var deck_wood := _pbr_mat("wood_planks_dirt", Color(0.82, 0.68, 0.52), Vector3(0.75, 0.75, 0.75), 0.94, 0.04, true)

	# 1. Ground concrete pad & Steel A-Frame Support Towers (wide enough in +-Z so cabin & stairs clear!)
	var base_body := StaticBody3D.new()
	base_body.name = "FerrisBaseAndPlatform"
	add_child(base_body)

	var pad_cyl := CylinderMesh.new(); pad_cyl.top_radius = 7.6; pad_cyl.bottom_radius = 8.2; pad_cyl.height = 0.40; pad_cyl.radial_segments = 24; pad_cyl.rings = 1
	_add_part(self, pad_cyl, Vector3(0.0, -0.18, 0.0), pad_mat, Vector3.ZERO, false)
	_add_box_col(base_body, Vector3(13.6, 0.30, 12.6), Vector3(0.0, -0.15, 0.6))

	var leg_len := Vector2(5.6, HUB_Y).length()
	var leg_ang := rad_to_deg(atan2(5.6, HUB_Y))
	var leg_mesh := CylinderMesh.new(); leg_mesh.top_radius = 0.20; leg_mesh.bottom_radius = 0.28; leg_mesh.height = leg_len; leg_mesh.radial_segments = 14; leg_mesh.rings = 1
	var st_legs := SurfaceTool.new()
	st_legs.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sz: float in [-1.62, 1.62]:
		for sx: float in [-1.0, 1.0]:
			var ltf := Transform3D(Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(sx * leg_ang))), Vector3(sx * 2.8, HUB_Y * 0.5, sz))
			st_legs.append_from(leg_mesh, 0, ltf)
			_add_box_col(base_body, Vector3(0.9, 0.7, 0.9), Vector3(sx * 5.6, 0.35, sz), red_steel, self)
	_commit_merged(self, st_legs, steel_mat, "FerrisTowerLegs", true)

	var axle_mesh := CylinderMesh.new(); axle_mesh.top_radius = 0.34; axle_mesh.bottom_radius = 0.34; axle_mesh.height = 4.0; axle_mesh.radial_segments = 16; axle_mesh.rings = 1
	_add_part(self, axle_mesh, Vector3(0.0, HUB_Y, 0.0), gold_mat, Vector3(90.0, 0.0, 0.0))

	# 2. Walkable Boarding Deck (+Z side at y=0.54m) & Gentle 5-step Stairs down to terrain (y=0.0m)
	_add_box_col(base_body, Vector3(4.6, 0.54, 2.20), Vector3(0.0, 0.27, 2.06), deck_wood)
	_add_box_col(base_body, Vector3(4.5, 0.04, 0.14), Vector3(0.0, 0.55, 1.03), gold_mat)
	for side_x: float in [-2.22, 2.22]:
		_add_box_col(base_body, Vector3(0.12, 0.95, 2.20), Vector3(side_x, 0.98, 2.06), red_steel)
	for st_i: int in range(5):
		var sy := 0.44 - float(st_i) * 0.10
		var sz := 3.38 + float(st_i) * 0.44
		_add_box_col(base_body, Vector3(3.4, sy, 0.46), Vector3(0.0, sy * 0.5, sz), deck_wood)

	# 3. Rotating Wheel Rotor: merge 205 static parts by material into just 9 draw calls!
	_rotor = Node3D.new()
	_rotor.name = "FerrisRotor"
	_rotor.position = Vector3(0.0, HUB_Y, 0.0)
	add_child(_rotor)

	var st_steel := SurfaceTool.new(); st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_red := SurfaceTool.new(); st_red.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_gold := SurfaceTool.new(); st_gold.begin(Mesh.PRIMITIVE_TRIANGLES)

	var hub_m := CylinderMesh.new(); hub_m.top_radius = 0.95; hub_m.bottom_radius = 0.95; hub_m.height = 2.65; hub_m.radial_segments = 18; hub_m.rings = 1
	st_red.append_from(hub_m, 0, Transform3D(Basis.from_euler(Vector3(PI * 0.5, 0.0, 0.0)), Vector3.ZERO))

	var rim_seg_len := 2.0 * WHEEL_RADIUS * sin(PI / 24.0) + 0.08
	var rim_mesh := BoxMesh.new(); rim_mesh.size = Vector3(0.18, rim_seg_len, 0.14)
	var inner_seg_len := 2.0 * (WHEEL_RADIUS * 0.68) * sin(PI / 24.0) + 0.06
	var inner_mesh := BoxMesh.new(); inner_mesh.size = Vector3(0.13, inner_seg_len, 0.11)
	var bulb_mesh := SphereMesh.new(); bulb_mesh.radius = 0.19; bulb_mesh.height = 0.38; bulb_mesh.radial_segments = 10; bulb_mesh.rings = 5
	var inner_bulb_mesh := SphereMesh.new(); inner_bulb_mesh.radius = 0.14; inner_bulb_mesh.height = 0.28; inner_bulb_mesh.radial_segments = 10; inner_bulb_mesh.rings = 5

	var palette := [
		Color(1.0, 0.85, 0.24),
		Color(1.0, 0.28, 0.34),
		Color(0.24, 0.88, 1.0),
		Color(0.30, 0.98, 0.50),
		Color(0.96, 0.42, 0.94),
		Color(1.0, 0.62, 0.20)
	]
	var bulb_sts: Array[SurfaceTool] = []
	for b_idx: int in range(palette.size()):
		_bulb_mats.append(_mat(palette[b_idx], 0.18, 0.08, palette[b_idx], 0.0))
		var bst := SurfaceTool.new()
		bst.begin(Mesh.PRIMITIVE_TRIANGLES)
		bulb_sts.append(bst)

	for i: int in range(24):
		var a := (float(i) + 0.5) * TAU / 24.0
		var rot_a := Basis(Vector3.BACK, a)
		for rz: float in [-1.12, 1.12]:
			st_steel.append_from(rim_mesh, 0, Transform3D(rot_a, Vector3(cos(a) * WHEEL_RADIUS, sin(a) * WHEEL_RADIUS, rz)))
			st_red.append_from(inner_mesh, 0, Transform3D(rot_a, Vector3(cos(a) * WHEEL_RADIUS * 0.68, sin(a) * WHEEL_RADIUS * 0.68, rz)))
		var ba := float(i) * TAU / 24.0
		var b_slot := i % _bulb_mats.size()
		for bz: float in [-1.22, 1.22]:
			bulb_sts[b_slot].append_from(bulb_mesh, 0, Transform3D(Basis.IDENTITY, Vector3(cos(ba) * WHEEL_RADIUS, sin(ba) * WHEEL_RADIUS, bz)))
		if i % 2 == 0:
			var b_in_slot := (i / 2 + 3) % _bulb_mats.size()
			for bz_in: float in [-1.19, 1.19]:
				bulb_sts[b_in_slot].append_from(inner_bulb_mesh, 0, Transform3D(Basis.IDENTITY, Vector3(cos(ba) * WHEEL_RADIUS * 0.68, sin(ba) * WHEEL_RADIUS * 0.68, bz_in)))

	var spoke_mesh := CylinderMesh.new(); spoke_mesh.top_radius = 0.055; spoke_mesh.bottom_radius = 0.055; spoke_mesh.height = WHEEL_RADIUS; spoke_mesh.radial_segments = 8; spoke_mesh.rings = 1
	var cross_mesh := CylinderMesh.new(); cross_mesh.top_radius = 0.065; cross_mesh.bottom_radius = 0.065; cross_mesh.height = 2.28; cross_mesh.radial_segments = 8; cross_mesh.rings = 1
	for ci: int in range(CABIN_COUNT):
		var ca := float(ci) * TAU / float(CABIN_COUNT)
		var rot_s := Basis(Vector3.BACK, ca - PI * 0.5)
		for sz: float in [-1.12, 1.12]:
			st_steel.append_from(spoke_mesh, 0, Transform3D(rot_s, Vector3(cos(ca) * WHEEL_RADIUS * 0.5, sin(ca) * WHEEL_RADIUS * 0.5, sz)))
		st_gold.append_from(cross_mesh, 0, Transform3D(Basis.from_euler(Vector3(PI * 0.5, 0.0, 0.0)), Vector3(cos(ca) * WHEEL_RADIUS, sin(ca) * WHEEL_RADIUS, 0.0)))

	_commit_merged(_rotor, st_steel, steel_mat, "RotorSteel", true)
	_commit_merged(_rotor, st_red, red_steel, "RotorRed", true)
	_commit_merged(_rotor, st_gold, gold_mat, "RotorGold", false)
	for b_idx: int in range(bulb_sts.size()):
		var b_mi := _commit_merged(_rotor, bulb_sts[b_idx], _bulb_mats[b_idx], "RotorBulbs_%d" % b_idx, false)
		if b_mi:
			b_mi.visibility_range_end = 240.0

	_hub_light = OmniLight3D.new()
	_hub_light.position = Vector3(0.0, HUB_Y, 0.0)
	_hub_light.light_color = Color(1.0, 0.84, 0.56)
	_hub_light.light_energy = 0.0
	_hub_light.omni_range = 24.0
	_hub_light.shadow_enabled = false
	_hub_light.distance_fade_enabled = true
	_hub_light.distance_fade_begin = 55.0
	_hub_light.distance_fade_length = 20.0
	_hub_light.visible = false
	add_child(_hub_light)

	# 4. 12 Walk-in Upright Gondola Cabins (shared meshes, materials & collision shapes!)
	var cab_cols := [
		Color(0.76, 0.16, 0.20),
		Color(0.12, 0.54, 0.32),
		Color(0.16, 0.36, 0.72),
		Color(0.78, 0.54, 0.14)
	]
	var cab_mats: Array[StandardMaterial3D] = []
	for cc: Color in cab_cols:
		var cm := _pbr_mat("steel_brushed", cc.lightened(0.18), Vector3(2.0, 2.0, 1.0), 0.75, 0.36)
		cm.clearcoat_enabled = true; cm.clearcoat = 0.42; cm.clearcoat_roughness = 0.18
		cab_mats.append(cm)
	var cab_floor_mat := _pbr_mat("wood_planks_dirt", Color(0.62, 0.50, 0.40), Vector3(1.5, 1.5, 1.0), 0.88, 0.06)
	var rod_mat := _pbr_mat("steel_clean", Color(0.92, 0.92, 0.95), Vector3(2.0, 2.0, 1.0), 0.72, 0.88)
	_cabin_lantern_mat = _mat(Color(1.0, 0.92, 0.64), 0.2, 0.0, Color(1.0, 0.88, 0.48), 0.0)

	# Shared cabin geometry & collision shapes built once for all 12 gondolas
	var wall_defs := [
		[Vector3(1.72, 1.02, 0.12), Vector3(0.0, 0.51, -0.80)],
		[Vector3(0.12, 1.02, 1.72), Vector3(-0.80, 0.51, 0.0)],
		[Vector3(0.12, 1.02, 1.72), Vector3(0.80, 0.51, 0.0)]
	]
	var fbox := BoxShape3D.new(); fbox.size = Vector3(1.72, 0.24, 1.72)
	var wall_shapes: Array[BoxShape3D] = []
	var st_shell := SurfaceTool.new(); st_shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	for wd: Array in wall_defs:
		var wbox := BoxShape3D.new(); wbox.size = wd[0] as Vector3
		wall_shapes.append(wbox)
		var wm := BoxMesh.new(); wm.size = wd[0] as Vector3
		st_shell.append_from(wm, 0, Transform3D(Basis.IDENTITY, wd[1] as Vector3))
	var roof_m := BoxMesh.new(); roof_m.size = Vector3(1.56, 0.10, 1.66)
	st_shell.append_from(roof_m, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, HANGER_LEN - 0.10, 0.0)))
	var cab_shell_mesh := st_shell.commit()

	var st_posts := SurfaceTool.new(); st_posts.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p_mesh := BoxMesh.new(); p_mesh.size = Vector3(0.14, 1.02, 0.14)
	for px: float in [-0.79, 0.79]:
		st_posts.append_from(p_mesh, 0, Transform3D(Basis.IDENTITY, Vector3(px, 0.51, 0.79)))
	var cab_posts_mesh := st_posts.commit()

	var st_struts := SurfaceTool.new(); st_struts.begin(Mesh.PRIMITIVE_TRIANGLES)
	var strut_h := HANGER_LEN - 0.12
	var sm := CylinderMesh.new(); sm.top_radius = 0.04; sm.bottom_radius = 0.04; sm.height = strut_h; sm.radial_segments = 8; sm.rings = 1
	for sz: float in [-0.76, 0.76]:
		for sx: float in [-0.62, 0.62]:
			st_struts.append_from(sm, 0, Transform3D(Basis.IDENTITY, Vector3(sx, strut_h * 0.5 + 0.04, sz)))
	var cab_struts_mesh := st_struts.commit()

	var fm := BoxMesh.new(); fm.size = Vector3(1.72, 0.14, 1.72)
	var bench_m := BoxMesh.new(); bench_m.size = Vector3(1.44, 0.34, 0.38)
	var l_sph := SphereMesh.new(); l_sph.radius = 0.10; l_sph.height = 0.20; l_sph.radial_segments = 8; l_sph.rings = 4

	for ci: int in range(CABIN_COUNT):
		var body := AnimatableBody3D.new()
		body.name = "FerrisCabin_%d" % ci
		body.sync_to_physics = false
		body.collision_layer = 1
		body.collision_mask = 0
		add_child(body)

		var cmat: StandardMaterial3D = cab_mats[ci % cab_mats.size()]

		var fcs := CollisionShape3D.new()
		fcs.shape = fbox; fcs.position = Vector3(0.0, -0.12, 0.0)
		body.add_child(fcs)
		for wi: int in range(wall_defs.size()):
			var wcs := CollisionShape3D.new()
			wcs.shape = wall_shapes[wi]; wcs.position = wall_defs[wi][1] as Vector3
			body.add_child(wcs)

		_add_part(body, cab_shell_mesh, Vector3.ZERO, cmat, Vector3.ZERO, true)
		_add_part(body, fm, Vector3(0.0, -0.07, 0.0), cab_floor_mat, Vector3.ZERO, false)
		_add_part(body, bench_m, Vector3(0.0, 0.17, -0.52), deck_wood, Vector3.ZERO, false)
		_add_part(body, cab_posts_mesh, Vector3.ZERO, gold_mat, Vector3.ZERO, false)
		_add_part(body, cab_struts_mesh, Vector3.ZERO, rod_mat, Vector3.ZERO, false)
		var lan_mi := _add_part(body, l_sph, Vector3(0.0, HANGER_LEN - 0.22, 0.0), _cabin_lantern_mat, Vector3.ZERO, false)
		lan_mi.visibility_range_end = 150.0

		_cabins.append({"body": body, "offset": float(ci) * TAU / float(CABIN_COUNT)})


func _sync_dark_lights() -> void:
	if not _is_dark or _darkness <= 0.01:
		return
	var mode_mix := 0.5 + 0.5 * sin(_light_t * 0.45)
	for bi: int in range(_bulb_mats.size()):
		var chase := pow(0.5 + 0.5 * sin(_light_t * 5.2 - float(bi) * (TAU / float(_bulb_mats.size()))), 2.2)
		var alt := pow(0.5 + 0.5 * sin(_light_t * 7.5 + float(bi % 2) * PI), 3.0)
		var pulse := lerpf(chase, alt, mode_mix * 0.65)
		_bulb_mats[bi].emission_energy_multiplier = (0.35 + pulse * 4.85) * _darkness
	if is_instance_valid(_hub_light):
		_hub_light.light_energy = (1.55 + 0.35 * sin(_light_t * 2.2)) * _darkness


func set_darkness(active: bool, darkness: float = 1.0) -> void:
	_is_dark = active
	_darkness = clampf(darkness, 0.0, 1.0) if active else 0.0
	if _cabin_lantern_mat:
		_cabin_lantern_mat.emission_energy_multiplier = 1.65 * _darkness if _is_dark else 0.0
	if is_instance_valid(_hub_light):
		_hub_light.visible = _is_dark and _darkness > 0.01
	if not _is_dark or _darkness <= 0.01:
		for bm: StandardMaterial3D in _bulb_mats:
			bm.emission_energy_multiplier = 0.0
	else:
		_sync_dark_lights()


func _physics_process(delta: float) -> void:
	_angle = fmod(_angle + OMEGA * delta, TAU)
	_sync_cabins()


func _process(delta: float) -> void:
	if not _is_dark or _darkness <= 0.01:
		return
	_light_t += delta
	_sync_dark_lights()


func get_save_angle() -> float:
	return _angle


func set_save_angle(ang: float) -> void:
	_angle = fposmod(ang, TAU)
	_sync_cabins()
	for c: Dictionary in _cabins:
		var body: AnimatableBody3D = c["body"]
		if is_instance_valid(body):
			body.reset_physics_interpolation()


func get_save_state() -> Dictionary:
	return {"angle": _angle, "light_t": _light_t}


func apply_save_state(st: Dictionary) -> void:
	_light_t = float(st.get("light_t", 0.0))
	set_save_angle(float(st.get("angle", -PI * 0.5)))
	_sync_dark_lights()


func _sync_cabins() -> void:
	if _rotor:
		_rotor.rotation.z = _angle
	var rot_basis := global_transform.basis if is_inside_tree() else Basis.IDENTITY
	for c: Dictionary in _cabins:
		var a := _angle + float(c["offset"])
		var ca := cos(a)
		var sa := sin(a)
		var body: AnimatableBody3D = c["body"]
		body.position = Vector3(ca * WHEEL_RADIUS, HUB_Y + sa * WHEEL_RADIUS - HANGER_LEN, 0.0)
		body.rotation = Vector3.ZERO
		var v_loc := Vector3(-sa * OMEGA * WHEEL_RADIUS, ca * OMEGA * WHEEL_RADIUS, 0.0)
		body.constant_linear_velocity = rot_basis * v_loc
