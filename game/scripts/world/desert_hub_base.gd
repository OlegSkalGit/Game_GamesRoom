class_name DesertHubBase
extends Node3D

## Base class for every Desert Hub sector:
## - Always-visible ultra-light Proxy silhouette when unloaded (0 colliders, 0 lights, cast_shadow=OFF)
## - Frame-budgeted incremental Active build (<= 3.5 ms/frame):
##     Stage 0: High-res sector terrain mesh + 1:1 collision + Occluder/Probe setup
##     Stage 1: Static architecture (merged by material)
##     Stage 2: MultiMesh props + SHADOWS_ONLY proxies
##     Stage 3: Interactives, Beacon, Altars, Volumetric Beams, Wildlife, Light Pool
## - Zero Z-fighting because DesertHubManager hides the matching DesertHorizon sector when active.

signal hub_event(hub_id: String, kind: String, data: Dictionary)

const BEAM_SHADER := preload("res://shaders/searchlight_beam.gdshader")
const AltarBuilder := preload("res://scripts/world/minigame_altar_builder.gd")

var hub_id: String = ""
var spec: Dictionary = {}
var _manager = null
var _terrain_mat: ShaderMaterial
var _proxy_root: Node3D
var _active_root: Node3D
var _built: bool = false
var _building: bool = false
var _build_stage: int = 0
var _active: bool = false
var _beacon_unlocked: bool = false
var _seal_claimed: bool = false
var _beacon_orb: MeshInstance3D
var _beacon_beam: MeshInstance3D
var _light_anchors: Array[Dictionary] = [] # {"pos": Vector3, "col": Color, "energy": float, "range": float}
var _light_pool: Array[OmniLight3D] = []
var _light_sync_t: float = 0.0
var _interior_root: Node3D
var _interior_built: bool = false
var _state: Dictionary = {}
var _anim_nodes: Array[Dictionary] = []
var _anim_t: float = 0.0
var _probe: ReflectionProbe


func setup(p_spec: Dictionary, p_manager, p_terrain_mat: ShaderMaterial) -> void:
	spec = p_spec
	hub_id = str(p_spec["id"])
	name = "DesertHub_%s" % hub_id.to_upper()
	_manager = p_manager
	_terrain_mat = p_terrain_mat
	_proxy_root = Node3D.new()
	_proxy_root.name = "Proxy"
	add_child(_proxy_root)
	_build_proxy()
	set_process(false)


func is_built() -> bool:
	return _built


func is_building() -> bool:
	return _building


func is_hub_active() -> bool:
	return _active


func is_beacon_unlocked() -> bool:
	return _beacon_unlocked


func is_seal_claimed() -> bool:
	return _seal_claimed


func get_proxy_node() -> Node3D:
	return _proxy_root


func set_proxy_visible(vis: bool) -> void:
	if is_instance_valid(_proxy_root):
		_proxy_root.visible = vis


func start_build() -> void:
	if _built or _building:
		return
	_building = true
	_build_stage = 0
	if not is_instance_valid(_active_root):
		_active_root = Node3D.new()
		_active_root.name = "Active"
		_active_root.visible = false
		add_child(_active_root)


func step_build(budget_ms: float = 3.5) -> bool:
	if _built:
		return true
	if not _building:
		start_build()
	var t0 := Time.get_ticks_usec()
	var limit_us := int(budget_ms * 1000.0)
	while _building:
		match _build_stage:
			0:
				_build_sector_terrain_and_col()
			1:
				_build_architecture()
			2:
				_build_props_mm()
			3:
				_build_interactives_and_beacon()
				_build_light_pool()
				if bool(spec.get("has_reflection_probe", false)):
					_build_local_probe()
				_built = true
				_building = false
				_active = true
				_apply_active_visibility(true)
				set_process(true)
				return true
		_build_stage += 1
		if Time.get_ticks_usec() - t0 >= limit_us:
			break
	return _built


func finish_build_sync() -> void:
	if not _built:
		start_build()
		while not step_build(500.0):
			pass


func set_hub_active(active: bool) -> void:
	if not _built:
		if active:
			finish_build_sync()
		return
	if _active == active:
		return
	_active = active
	_apply_active_visibility(active)
	set_process(active)


func _apply_active_visibility(act: bool) -> void:
	if is_instance_valid(_active_root):
		_active_root.visible = act
		_active_root.process_mode = Node.PROCESS_MODE_INHERIT if act else Node.PROCESS_MODE_DISABLED
	if is_instance_valid(_proxy_root):
		_proxy_root.visible = not act


func _process(delta: float) -> void:
	if not _active:
		return
	_anim_t += delta
	for item: Dictionary in _anim_nodes:
		var n := item.get("node") as Node3D
		if not is_instance_valid(n):
			continue
		var kind := str(item.get("kind", "spin"))
		var spd := float(item.get("spd", 1.0))
		if kind == "spin":
			n.rotate_y(spd * delta)
		elif kind == "spin_z":
			n.rotate_z(spd * delta)
		elif kind == "bob":
			var base_y := float(item.get("base_y", n.position.y))
			var amp := float(item.get("amp", 0.35))
			n.position.y = base_y + sin(_anim_t * spd + float(item.get("ph", 0.0))) * amp
	_light_sync_t -= delta
	if _light_sync_t <= 0.0:
		_light_sync_t = 0.22
		_sync_light_pool()
	_hub_tick(delta)


func _hub_tick(_delta: float) -> void:
	pass


# --- Subclass override hooks ---
func _build_proxy() -> void:
	pass


func _build_architecture() -> void:
	pass


func _build_props_mm() -> void:
	pass


func _build_interactives() -> void:
	pass


func _ensure_interior_built() -> void:
	if _interior_built:
		return
	_interior_built = true
	_interior_root = Node3D.new()
	_interior_root.name = "Interior"
	_active_root.add_child(_interior_root)
	_build_interior(_interior_root)


func _build_interior(_root: Node3D) -> void:
	pass


func is_player_indoors(_p: Vector3) -> bool:
	return false


func handle_interact(prop_id: String, _player: Node3D, _quests) -> Dictionary:
	if prop_id == "hub_beacon_%s" % hub_id:
		return _activate_beacon()
	return {}


func _activate_beacon() -> Dictionary:
	if _beacon_unlocked:
		return {"toast": ConfigManager.t("toast_beacon_already") % ConfigManager.t(str(spec["name_key"]), str(spec["name_fb"]))}
	_beacon_unlocked = true
	if is_instance_valid(_beacon_orb):
		var om := _beacon_orb.material_override as StandardMaterial3D
		if om:
			var ac: Color = spec["accent"]
			om.albedo_color = ac
			om.emission = ac
			om.emission_energy_multiplier = 3.2
	if is_instance_valid(_beacon_beam):
		_beacon_beam.visible = true
	AudioSfx.play_fanfare()
	hub_event.emit(hub_id, "beacon", {"hub_id": hub_id})
	return {"chips": 50, "toast": ConfigManager.t("toast_beacon_on") % ConfigManager.t(str(spec["name_key"]), str(spec["name_fb"]))}


func claim_seal(quests) -> bool:
	if _seal_claimed:
		return false
	_seal_claimed = true
	var rw := int(spec.get("reward", 500))
	if quests:
		quests.record_step(str(spec["quest"]), str(spec["seal"]))
		quests.record_step("desert_crown", str(spec["seal"]))
	AudioSfx.play_fanfare()
	hub_event.emit(hub_id, "seal", {"hub_id": hub_id, "seal": str(spec["seal"]), "reward": rw})
	return true


func get_save_state() -> Dictionary:
	return {
		"beacon": _beacon_unlocked,
		"seal": _seal_claimed,
		"state": _state.duplicate(true)
	}


func apply_save_state(st: Dictionary) -> void:
	_beacon_unlocked = bool(st.get("beacon", false))
	_seal_claimed = bool(st.get("seal", false))
	var rs: Variant = st.get("state", {})
	_state = (rs as Dictionary).duplicate(true) if rs is Dictionary else {}
	if is_instance_valid(_beacon_beam):
		_beacon_beam.visible = _beacon_unlocked
	if is_instance_valid(_beacon_orb) and _beacon_unlocked:
		var om := _beacon_orb.material_override as StandardMaterial3D
		if om:
			var ac: Color = spec["accent"]
			om.albedo_color = ac
			om.emission = ac
			om.emission_energy_multiplier = 3.2


# --- Shared Geometry, Terrain, Optimization & Visual Helpers ---
func _build_sector_terrain_and_col() -> void:
	var inner := bool(spec["inner"])
	var ang0 := float(spec["ang0"])
	var ang1 := float(spec["ang1"])
	var ang_segs := 96 if inner else 76
	var rad_segs := 54 if inner else 58

	# 1. Visual sector mesh (exact edges, flush with Valley Terrain3D at +-255.0m + vertical wall skirt downward)
	var mesh := _build_sector_grid_mesh(inner, ang0, ang1, ang_segs, rad_segs, 0.0, 0.0, true)
	if mesh and mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, _terrain_mat)

	var mi := MeshInstance3D.new()
	mi.name = "SectorTerrain"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_active_root.add_child(mi)

	# 2. Watertight overlapping collision mesh (no drop gap, overlaps every angular/radial seam, backface_collision ON)
	var col_mesh := _build_sector_grid_mesh(inner, ang0, ang1, ang_segs, rad_segs, 0.014, 18.0, false)
	var col_shape := col_mesh.create_trimesh_shape()
	col_shape.backface_collision = true
	var sb := StaticBody3D.new()
	sb.name = "SectorTerrainCol"
	sb.collision_layer = 4
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = col_shape
	sb.add_child(cs)
	_active_root.add_child(sb)


func _build_sector_grid_mesh(inner: bool, ang0: float, ang1: float, ang_segs: int, rad_segs: int, ang_pad: float, r_pad: float, with_skirt: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a0 := ang0 - ang_pad
	var a1 := ang1 + ang_pad
	var ctr := Vector2(-0.5, -0.5)

	for ri in range(rad_segs + 1):
		var u := float(ri) / float(rad_segs)
		for ai in range(ang_segs + 1):
			var v := float(ai) / float(ang_segs)
			var ang := lerpf(a0, a1, v)
			var dir := Vector2(cos(ang), sin(ang))
			var sq_inv := 1.0 / maxf(absf(dir.x), absf(dir.y))
			var r_inner := ((254.6 if with_skirt else 246.0) * sq_inv) if inner else (DesertMath.HUB_RING_SPLIT_R - r_pad)
			var r_outer := (DesertMath.HUB_RING_SPLIT_R + r_pad) if inner else minf(DesertMath.coast_radius(dir) + 210.0, DesertMath.OUTER_HORIZON_R)
			var r := lerpf(r_inner, r_outer, u)
			var wx := (ctr.x if (inner and with_skirt) else 0.0) + dir.x * r
			var wz := (ctr.y if (inner and with_skirt) else 0.0) + dir.y * r
			var d := DesertMath.sample_desert_data(wx, wz)
			var h := float(d["h"]) + (0.04 if (inner and ri == 0) else 0.0)
			st.set_uv(Vector2(wx * 0.062, wz * 0.062))
			st.set_uv2(Vector2(float(d["basalt"]), float(d["salt_glass"])))
			st.set_color(d["col"] as Color)
			st.add_vertex(Vector3(wx, h, wz))

	var stride := ang_segs + 1
	for ri in range(rad_segs):
		for ai in range(ang_segs):
			var i00 := ri * stride + ai
			var i01 := (ri + 1) * stride + ai
			var i10 := i00 + 1
			var i11 := i01 + 1
			st.add_index(i00); st.add_index(i01); st.add_index(i10)
			st.add_index(i01); st.add_index(i11); st.add_index(i10)

	st.generate_normals()
	return st.commit()


func _build_interactives_and_beacon() -> void:
	var bp: Vector3 = spec["beacon"]
	var ac: Color = spec["accent"]
	var root := Node3D.new()
	root.name = "HubBeacon"
	root.position = bp
	_active_root.add_child(root)

	var stone_mat := PbrMat.make_shared("travertine", Color(0.88, 0.80, 0.66), Vector3(1.5, 2.0, 1.0), 0.84, 0.0, false, 0.85)
	var bronze_mat := PbrMat.make_shared("bronze_brushed", Color(0.95, 0.80, 0.44), Vector3.ONE, 0.30, 0.88)
	var base := _add_mesh_part(root, _box_mesh(Vector3(3.4, 1.2, 3.4)), stone_mat, Vector3(0.0, 0.6, 0.0))
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_add_mesh_part(root, _cyl_mesh(0.65, 0.95, 5.2, 10), stone_mat, Vector3(0.0, 3.6, 0.0))
	_add_mesh_part(root, _torus_mesh(0.92, 1.12, 12, 6), bronze_mat, Vector3(0.0, 6.2, 0.0))

	var orb_mat := StandardMaterial3D.new()
	orb_mat.albedo_color = ac if _beacon_unlocked else Color(0.45, 0.48, 0.56)
	orb_mat.emission_enabled = true
	orb_mat.emission = ac if _beacon_unlocked else Color(0.28, 0.30, 0.36)
	orb_mat.emission_energy_multiplier = 3.2 if _beacon_unlocked else 0.8
	_beacon_orb = MeshInstance3D.new()
	var sp := SphereMesh.new(); sp.radius = 0.62; sp.height = 1.24; sp.radial_segments = 14; sp.rings = 8
	_beacon_orb.mesh = sp; _beacon_orb.material_override = orb_mat; _beacon_orb.position = Vector3(0.0, 6.85, 0.0)
	root.add_child(_beacon_orb)
	_anim_nodes.append({"node": _beacon_orb, "kind": "bob", "base_y": 6.85, "amp": 0.25, "spd": 2.0, "ph": float(spec["idx"])})

	_beacon_beam = _add_beam(root, Vector3(0.0, 7.2, 0.0), 140.0, 1.6, 5.2, ac, 0.38)
	_beacon_beam.visible = _beacon_unlocked

	_add_static_box_col(root, Vector3(0.0, 2.0, 0.0), Vector3(3.4, 4.0, 3.4), 1)
	_add_interact_box(root, Vector3(0.0, 1.6, 0.0), Vector3(4.0, 3.4, 4.0), "hub_beacon_%s" % hub_id, ConfigManager.t("d_beacon_prompt") % ConfigManager.t(str(spec["name_key"]), str(spec["name_fb"])))
	_add_light_anchor(bp + Vector3(0.0, 6.8, 0.0), ac, 3.2, 22.0)

	# Readable 3D signpost title facing Valley center
	var lbl := Label3D.new()
	lbl.text = ConfigManager.t(str(spec["name_key"]), str(spec["name_fb"]))
	lbl.font_size = 44
	lbl.pixel_size = 0.025
	lbl.outline_size = 10
	lbl.modulate = ac.lightened(0.35)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position = Vector3(0.0, 8.6, 0.0)
	lbl.visibility_range_end = 160.0
	root.add_child(lbl)

	# Also spawn a hub transport summon post next to the beacon
	_add_summon_post(bp + Vector3(5.2, 0.0, 2.4))
	_build_interactives()


func _add_summon_post(pos: Vector3) -> void:
	var gy := DesertMath.sample_desert_height(pos.x, pos.z)
	var p := Vector3(pos.x, gy, pos.z)
	var post := Node3D.new()
	post.position = p
	_active_root.add_child(post)
	var steel := PbrMat.make_shared("steel_brushed", Color(0.84, 0.86, 0.90), Vector3.ONE, 0.35, 0.85)
	var gold := PbrMat.make_shared("gold_polished", Color(1.0, 0.85, 0.38), Vector3.ONE, 0.25, 0.92)
	_add_mesh_part(post, _box_mesh(Vector3(0.45, 1.8, 0.45)), steel, Vector3(0.0, 0.9, 0.0))
	_add_mesh_part(post, _box_mesh(Vector3(1.1, 0.55, 0.16)), gold, Vector3(0.0, 1.85, 0.0))
	_add_interact_box(post, Vector3(0.0, 1.1, 0.0), Vector3(1.8, 2.4, 1.8), "desert_summon_buggy_%s" % hub_id, ConfigManager.t("d_summon_buggy"))


func _build_light_pool() -> void:
	var pool_sz := mini(6, maxi(_light_anchors.size(), 1))
	for i in range(pool_sz):
		var l := OmniLight3D.new()
		l.shadow_enabled = false
		l.omni_attenuation = 1.2
		l.visible = false
		_active_root.add_child(l)
		_light_pool.append(l)


func _sync_light_pool() -> void:
	if _light_pool.is_empty() or _light_anchors.is_empty():
		return
	var cam := get_viewport().get_camera_3d() if get_viewport() else null
	if cam == null:
		return
	var cp := cam.global_position
	var ranked: Array[Dictionary] = []
	for a: Dictionary in _light_anchors:
		var d2 := (a["pos"] as Vector3).distance_squared_to(cp)
		if d2 < 210.0 * 210.0:
			ranked.append({"d2": d2, "a": a})
	ranked.sort_custom(func(u: Dictionary, v: Dictionary) -> bool: return float(u["d2"]) < float(v["d2"]))
	for i in range(_light_pool.size()):
		var l := _light_pool[i]
		if i < ranked.size():
			var a: Dictionary = ranked[i]["a"]
			l.global_position = a["pos"] as Vector3
			l.light_color = a["col"] as Color
			l.light_energy = float(a["energy"])
			l.omni_range = float(a["range"])
			l.visible = true
		else:
			l.visible = false


func _build_local_probe() -> void:
	var fp: Vector2 = spec["focus"]
	var py := DesertMath.sample_desert_height(fp.x, fp.y) + 18.0
	_probe = ReflectionProbe.new()
	_probe.name = "HubReflectionProbe"
	_probe.position = Vector3(fp.x, py, fp.y)
	_probe.size = Vector3(460.0, 120.0, 460.0)
	_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_probe.box_projection = true
	_probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	_probe.enable_shadows = int(ConfigManager.graphics.get("shadows", 1)) >= 3
	_active_root.add_child(_probe)


func _add_light_anchor(world_pos: Vector3, col: Color, energy: float, rng: float) -> void:
	_light_anchors.append({"pos": world_pos, "col": col, "energy": energy, "range": rng})


func _add_beam(parent: Node3D, pos: Vector3, height: float, r_bot: float, r_top: float, col: Color, intensity: float = 0.36) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.bottom_radius = r_bot
	cm.top_radius = r_top
	cm.height = height
	cm.radial_segments = 12
	cm.rings = 1
	cm.cap_top = false
	cm.cap_bottom = false
	var sm := ShaderMaterial.new()
	sm.shader = BEAM_SHADER
	sm.set_shader_parameter("beam_color", col)
	sm.set_shader_parameter("intensity", intensity)
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = sm
	mi.position = pos + Vector3(0.0, height * 0.5, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_mesh_part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, shadow: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_static_box_col(parent: Node3D, pos: Vector3, sz: Vector3, layer: int = 1, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = layer
	sb.collision_mask = 0
	sb.position = pos
	sb.rotation_degrees = rot_deg
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new(); bx.size = sz
	cs.shape = bx
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


func _add_interact_box(parent: Node3D, pos: Vector3, sz: Vector3, iid: String, title: String) -> StaticBody3D:
	var sb := _add_static_box_col(parent, pos, sz, 2)
	sb.set_meta("interact_id", iid)
	sb.set_meta("interact_title", title)
	return sb


func _add_altar(world_pos: Vector3, aid: String, title: String, col: Color, stone_col: Color = Color(0.18, 0.16, 0.14)) -> Dictionary:
	return AltarBuilder.create_altar(_active_root, world_pos, aid, title, col, Color(0.28, 0.92, 0.56), stone_col)


func _populate_mm(parent: Node3D, m_name: String, mesh: Mesh, mat: Material, tfs: Array[Transform3D], vis_end: float = 280.0, shadow: bool = false, colors: Array[Color] = []) -> MultiMeshInstance3D:
	if tfs.is_empty() or mesh == null:
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = tfs.size()
	for i in range(tfs.size()):
		mm.set_instance_transform(i, tfs[i])
		if not colors.is_empty():
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = m_name
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if vis_end > 0.0:
		mmi.visibility_range_end = vis_end
		mmi.visibility_range_end_margin = 20.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(mmi)
	return mmi


func _add_palm_grove(parent: Node3D, positions: Array[Vector3], seed_val: int) -> void:
	if positions.is_empty():
		return
	var rng := RandomNumberGenerator.new(); rng.seed = seed_val
	var trunk_m := _cyl_mesh(0.22, 0.36, 8.6, 7)
	var frond_st := SurfaceTool.new(); frond_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for fi in range(8):
		var fa := float(fi) * TAU / 8.0
		# Curved 2-segment drooping botanical palm frond
		var b_in := BoxMesh.new(); b_in.size = Vector3(0.95, 0.12, 2.3)
		var tf_in := Transform3D(Basis.from_euler(Vector3(-0.22, fa, 0.0)), Vector3(sin(fa) * 1.12, 8.78, cos(fa) * 1.12))
		frond_st.append_from(b_in, 0, tf_in)
		var b_out := BoxMesh.new(); b_out.size = Vector3(0.55, 0.09, 2.15)
		var tf_out := Transform3D(Basis.from_euler(Vector3(0.38, fa, 0.0)), Vector3(sin(fa) * 2.95, 8.58, cos(fa) * 2.95))
		frond_st.append_from(b_out, 0, tf_out)
	frond_st.generate_normals()
	var canopy_m := frond_st.commit()

	var trunk_mat := PbrMat.make_shared("bark_pine", Color(0.70, 0.56, 0.40), Vector3(1.0, 3.0, 1.0), 0.90, 0.0)
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.albedo_color = Color(0.18, 0.46, 0.18)
	leaf_mat.roughness = 0.80

	var trunk_tfs: Array[Transform3D] = []
	var leaf_tfs: Array[Transform3D] = []
	var sh_tfs: Array[Transform3D] = []
	for p in positions:
		var sc := rng.randf_range(0.78, 1.32)
		var yaw := rng.randf() * TAU
		var tilt := rng.randf_range(-0.10, 0.10)
		var b_tf := Transform3D(Basis.from_euler(Vector3(tilt, yaw, tilt * 0.6)).scaled(Vector3.ONE * sc), p)
		trunk_tfs.append(Transform3D(b_tf.basis, p + Vector3(0.0, 4.3 * sc, 0.0)))
		leaf_tfs.append(b_tf)
		sh_tfs.append(Transform3D(Basis.from_scale(Vector3(1.8 * sc, 1.0, 1.8 * sc)), p + Vector3(0.0, 8.2 * sc, 0.0)))
	_populate_mm(parent, "PalmTrunks", trunk_m, trunk_mat, trunk_tfs, 420.0, false)
	_populate_mm(parent, "PalmLeaves", canopy_m, leaf_mat, leaf_tfs, 420.0, false)
	# SHADOWS_ONLY proxy discs match Valley optimization pattern
	var sh_m := _cyl_mesh(1.2, 1.2, 0.5, 6)
	var sh_mm := _populate_mm(parent, "PalmShadowProxy", sh_m, null, sh_tfs, 220.0, true)
	if sh_mm:
		sh_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _add_proxy_box(st: SurfaceTool, pos: Vector3, sz: Vector3, col: Color, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var bm := BoxMesh.new(); bm.size = sz
	var arr := bm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var tf := Transform3D(Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z))), pos)
	for i in idx:
		st.set_color(col)
		st.set_normal((tf.basis * norms[i]).normalized())
		st.add_vertex(tf * verts[i])


func _add_proxy_cyl(st: SurfaceTool, pos: Vector3, r_top: float, r_bot: float, h: float, col: Color, segs: int = 8) -> void:
	var cm := CylinderMesh.new(); cm.top_radius = r_top; cm.bottom_radius = r_bot; cm.height = h; cm.radial_segments = segs; cm.rings = 1
	var arr := cm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	for i in idx:
		st.set_color(col)
		st.set_normal(norms[i])
		st.add_vertex(verts[i] + pos)


func _commit_proxy(st: SurfaceTool) -> void:
	var mesh := st.commit()
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var mi := MeshInstance3D.new()
	mi.name = "ProxySilhouette"
	mi.mesh = mesh
	mi.material_override = PbrMat.make_proxy_mat(0.88, 0.06)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_proxy_root.add_child(mi)


static func _box_mesh(sz: Vector3) -> BoxMesh:
	var b := BoxMesh.new(); b.size = sz; return b


static func _cyl_mesh(rt: float, rb: float, h: float, segs: int = 10) -> CylinderMesh:
	var c := CylinderMesh.new(); c.top_radius = rt; c.bottom_radius = rb; c.height = h; c.radial_segments = segs; c.rings = 1; return c


static func _torus_mesh(ri: float, ro: float, rings: int = 16, rsegs: int = 8) -> TorusMesh:
	var t := TorusMesh.new(); t.inner_radius = ri; t.outer_radius = ro; t.rings = rings; t.ring_segments = rsegs; return t


static func _flat_prism_mesh(r_bot: float, r_top: float, h: float, sides: int = 4) -> ArrayMesh:
	# Crisp flat-shaded square/polygonal prism (obelisk shaft, pyramidion, crystal spire)
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hb := h * 0.5
	for i in range(sides):
		var a0 := float(i) * TAU / float(sides) + PI * 0.25
		var a1 := float(i + 1) * TAU / float(sides) + PI * 0.25
		var b0 := Vector3(cos(a0) * r_bot, -hb, sin(a0) * r_bot)
		var b1 := Vector3(cos(a1) * r_bot, -hb, sin(a1) * r_bot)
		var t0 := Vector3(cos(a0) * r_top, hb, sin(a0) * r_top)
		var t1 := Vector3(cos(a1) * r_top, hb, sin(a1) * r_top)
		var n := (b1 - b0).cross(t0 - b0).normalized()
		st.set_normal(n); st.set_uv(Vector2(0, 1)); st.add_vertex(b0)
		st.set_normal(n); st.set_uv(Vector2(1, 0)); st.add_vertex(t1)
		st.set_normal(n); st.set_uv(Vector2(1, 1)); st.add_vertex(b1)
		st.set_normal(n); st.set_uv(Vector2(0, 1)); st.add_vertex(b0)
		st.set_normal(n); st.set_uv(Vector2(0, 0)); st.add_vertex(t0)
		st.set_normal(n); st.set_uv(Vector2(1, 0)); st.add_vertex(t1)
		if r_top > 0.01:
			st.set_normal(Vector3.UP); st.add_vertex(Vector3(0, hb, 0)); st.add_vertex(t0); st.add_vertex(t1)
	return st.commit()
