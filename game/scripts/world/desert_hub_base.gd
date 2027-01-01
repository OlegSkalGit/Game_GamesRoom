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
const DesertLifeRef := preload("res://scripts/world/desert_life.gd")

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
var _life_actors: Array[Dictionary] = []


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


func set_probe_visible(vis: bool) -> void:
	if is_instance_valid(_probe):
		_probe.visible = vis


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
				_life_actors = DesertLifeRef.populate_hub_life(_active_root, hub_id, spec, _anim_nodes)
				_build_light_pool()
				if bool(spec.get("has_reflection_probe", false)):
					_build_local_probe()
				_built = true
				_building = false
				_active = true
				_restore_state()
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
		elif kind == "spin_x":
			n.rotate_x(spd * delta)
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
	if not _life_actors.is_empty():
		var pp := Vector3.ZERO
		if _manager:
			var focus: Node3D = _manager._buggy if (_manager._buggy and _manager._buggy.active) else (_manager._horse if (_manager._horse and _manager._horse.active) else _manager._player)
			if focus:
				pp = focus.global_position
		var wk := float(_manager.get_wind_factor()) if (_manager and _manager.has_method("get_wind_factor")) else 0.25
		DesertLifeRef.tick_actors(_life_actors, delta, _anim_t, pp, wk)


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
	if _manager and _manager._quests:
		_manager._quests.record_step("desert_caravan", "beacon_%s" % hub_id)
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


func _capture_state() -> void:
	pass


func _restore_state() -> void:
	pass


func get_save_state() -> Dictionary:
	_capture_state()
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
	_restore_state()


# --- Shared Geometry, Terrain, Optimization & Visual Helpers ---
func _build_sector_terrain_and_col() -> void:
	var inner := bool(spec["inner"])
	var ang0 := float(spec["ang0"])
	var ang1 := float(spec["ang1"])
	var ang_segs := 112
	var rad_segs := 64 if inner else 84

	# 1. Visual sector mesh (exact edges, flush with Valley Terrain3D at +-255.0m)
	var mesh := _build_sector_grid_mesh(inner, ang0, ang1, ang_segs, rad_segs, 0.0, 0.0, true)
	if mesh and mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, _terrain_mat)

	var mi := MeshInstance3D.new()
	mi.name = "SectorTerrain"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_active_root.add_child(mi)

	# 2. 1:1 visual-identical interior collision mesh + flush (-0.06m) high-res boundary strips
	#    (prevents hairline ray slips on 45-deg/1180m seams without coarse cliff-slicing triangles or entering Valley box!)
	var col_faces := mesh.get_faces()
	var seam_pad := _build_flush_seam_strips(inner, ang0, ang1, ang_segs, rad_segs)
	col_faces.append_array(seam_pad)
	var col_shape := ConcavePolygonShape3D.new()
	col_shape.set_faces(col_faces)
	col_shape.backface_collision = false
	var sb := StaticBody3D.new()
	sb.name = "SectorTerrainCol"
	sb.collision_layer = 4
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = col_shape
	sb.add_child(cs)
	_active_root.add_child(sb)


func _build_flush_seam_strips(inner: bool, ang0: float, ang1: float, ang_segs: int, rad_segs: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var ctr := Vector2(-0.5, -0.5)
	var eps_ang := 0.008
	var eps_r := 2.4
	var drop := 0.02

	var add_strip := func(sa0: float, sa1: float, a_steps: int, r_mode: String, r_steps: int) -> void:
		var pts: Array[Vector3] = []
		for ri in range(r_steps + 1):
			var u := float(ri) / float(r_steps)
			for ai in range(a_steps + 1):
				var v := float(ai) / float(a_steps)
				var ang := lerpf(sa0, sa1, v)
				var dir := Vector2(cos(ang), sin(ang))
				var sq_inv := 1.0 / maxf(absf(dir.x), absf(dir.y))
				var r_lo: float
				var r_hi: float
				if r_mode == "full":
					r_lo = (254.6 * sq_inv) if inner else DesertMath.HUB_RING_SPLIT_R
					r_hi = DesertMath.HUB_RING_SPLIT_R if inner else minf(DesertMath.coast_radius(dir) + 210.0, DesertMath.OUTER_HORIZON_R)
				elif r_mode == "split_out":
					r_lo = DesertMath.HUB_RING_SPLIT_R - 2.0
					r_hi = DesertMath.HUB_RING_SPLIT_R + eps_r
				else:
					r_lo = DesertMath.HUB_RING_SPLIT_R - eps_r
					r_hi = DesertMath.HUB_RING_SPLIT_R + 2.0
				var r := lerpf(r_lo, r_hi, u)
				var wx := (ctr.x if inner else 0.0) + dir.x * r
				var wz := (ctr.y if inner else 0.0) + dir.y * r
				var h := DesertMath.sample_desert_height(wx, wz) - drop
				pts.append(Vector3(wx, h, wz))
		var strd := a_steps + 1
		for ri in range(r_steps):
			for ai in range(a_steps):
				var i00 := ri * strd + ai
				var i01 := (ri + 1) * strd + ai
				var i10 := i00 + 1
				var i11 := i01 + 1
				out.append(pts[i00]); out.append(pts[i01]); out.append(pts[i10])
				out.append(pts[i01]); out.append(pts[i11]); out.append(pts[i10])

	# Angular side strips (flush, outside ang0 & ang1)
	add_strip.call(ang0 - eps_ang, ang0 + 0.002, 2, "full", rad_segs)
	add_strip.call(ang1 - 0.002, ang1 + eps_ang, 2, "full", rad_segs)
	# Radial split strip (never pokes inside +-254.6 Valley box!)
	add_strip.call(ang0 - eps_ang, ang1 + eps_ang, ang_segs, "split_out" if inner else "split_in", 2)
	return out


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

	var stone_mat := _make_matte("travertine", Color(0.84, 0.74, 0.58), Vector3(1.5, 2.0, 1.0), 0.92, false, 0.85)
	var bronze_mat := _make_gold(Color(0.88, 0.62, 0.22), 0.36, 0.44)
	var base := _add_mesh_part(root, _box_mesh(Vector3(3.6, 2.8, 3.6)), stone_mat, Vector3(0.0, -0.2, 0.0))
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


static var _buggy_sign_mat: StandardMaterial3D = null


static func _get_buggy_sign_mat() -> StandardMaterial3D:
	if _buggy_sign_mat != null:
		return _buggy_sign_mat
	const W := 256
	const H := 160
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var bg_top := Color(0.09, 0.13, 0.20)
	var bg_bot := Color(0.05, 0.08, 0.13)
	var amber := Color(1.0, 0.68, 0.14)
	var amber_dim := Color(0.82, 0.50, 0.08)
	var white := Color(0.96, 0.98, 1.0)
	var glass := Color(0.42, 0.78, 0.96)
	var tire := Color(0.11, 0.12, 0.15)

	for y in range(H):
		var c := bg_top.lerp(bg_bot, float(y) / float(H - 1))
		for x in range(W):
			img.set_pixel(x, y, c)

	var fill_rect := func(x0: int, y0: int, x1: int, y1: int, col: Color) -> void:
		for yy in range(maxi(0, y0), mini(H, y1)):
			for xx in range(maxi(0, x0), mini(W, x1)):
				img.set_pixel(xx, yy, col)

	var fill_circle := func(cx: float, cy: float, r: float, col: Color) -> void:
		var r2 := r * r
		for yy in range(maxi(0, int(floor(cy - r))), mini(H, int(ceil(cy + r)) + 1)):
			for xx in range(maxi(0, int(floor(cx - r))), mini(W, int(ceil(cx + r)) + 1)):
				var dx := float(xx) - cx
				var dy := float(yy) - cy
				if dx * dx + dy * dy <= r2:
					img.set_pixel(xx, yy, col)

	var draw_line := func(x0: float, y0: float, x1: float, y1: float, thick: float, col: Color) -> void:
		var steps := maxi(1, int(ceil(Vector2(x1 - x0, y1 - y0).length() * 1.5)))
		var hr := thick * 0.5
		for i in range(steps + 1):
			var t := float(i) / float(steps)
			fill_circle.call(lerpf(x0, x1, t), lerpf(y0, y1, t), hr, col)

	# Double amber hazard border + ground line
	fill_rect.call(0, 0, W, 8, amber)
	fill_rect.call(0, H - 8, W, H, amber)
	fill_rect.call(0, 0, 8, H, amber)
	fill_rect.call(W - 8, 0, W, H, amber)
	fill_rect.call(14, 14, W - 14, 17, amber_dim)
	fill_rect.call(14, H - 17, W - 14, H - 14, amber_dim)
	fill_rect.call(14, 14, 17, H - 14, amber_dim)
	fill_rect.call(W - 17, 14, W - 14, H - 14, amber_dim)
	fill_rect.call(28, 128, W - 28, 134, amber)

	# Speed lines behind the buggy (left side)
	draw_line.call(30.0, 62.0, 58.0, 62.0, 4.0, amber_dim)
	draw_line.call(24.0, 78.0, 52.0, 78.0, 4.0, amber_dim)
	draw_line.call(36.0, 94.0, 56.0, 94.0, 3.5, amber_dim)

	# Chassis body + hood + rear spoiler
	fill_rect.call(68, 86, 198, 102, amber)
	draw_line.call(162.0, 82.0, 206.0, 90.0, 12.0, amber) # sloped hood
	fill_rect.call(62, 66, 86, 73, white) # rear wing
	draw_line.call(74.0, 70.0, 78.0, 88.0, 6.0, white)

	# Tubular roll-cage & tinted windshield
	draw_line.call(86.0, 86.0, 102.0, 44.0, 7.0, white)
	draw_line.call(102.0, 44.0, 154.0, 44.0, 7.0, white)
	draw_line.call(154.0, 44.0, 176.0, 86.0, 7.0, white)
	draw_line.call(128.0, 44.0, 124.0, 86.0, 5.5, white)
	draw_line.call(153.0, 50.0, 169.0, 80.0, 9.0, glass)

	# Driver seat silhouette inside cage
	draw_line.call(104.0, 84.0, 100.0, 62.0, 7.0, Color(0.28, 0.34, 0.44))

	# Headlight beam dot & wheel arches
	fill_circle.call(206.0, 91.0, 6.0, Color(1.0, 0.96, 0.72))
	fill_circle.call(88.0, 104.0, 28.0, bg_bot)
	fill_circle.call(186.0, 106.0, 24.0, bg_bot)

	# Knobby rear (larger) and front dune tires with bright rims
	fill_circle.call(88.0, 105.0, 24.0, white)
	fill_circle.call(88.0, 105.0, 20.0, tire)
	fill_circle.call(88.0, 105.0, 11.0, amber)
	fill_circle.call(88.0, 105.0, 5.0, tire)

	fill_circle.call(186.0, 108.0, 21.0, white)
	fill_circle.call(186.0, 108.0, 17.0, tire)
	fill_circle.call(186.0, 108.0, 9.0, amber)
	fill_circle.call(186.0, 108.0, 4.0, tire)

	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.42
	mat.emission_enabled = true
	mat.emission_texture = tex
	mat.emission_energy_multiplier = 0.55
	_buggy_sign_mat = mat
	return mat


static func populate_buggy_sign_post(post: Node3D) -> void:
	var steel := _make_matte("steel_brushed", Color(0.56, 0.60, 0.66), Vector3.ONE, 0.44)
	var dark_steel := _make_matte("steel_brushed", Color(0.24, 0.27, 0.32), Vector3.ONE, 0.55)
	var gold := _make_gold()

	var base_m := CylinderMesh.new()
	base_m.top_radius = 0.26; base_m.bottom_radius = 0.34; base_m.height = 0.32; base_m.radial_segments = 12
	var base_mi := MeshInstance3D.new(); base_mi.mesh = base_m; base_mi.material_override = dark_steel
	base_mi.position = Vector3(0.0, 0.04, 0.0); post.add_child(base_mi)

	var pole_m := CylinderMesh.new()
	pole_m.top_radius = 0.07; pole_m.bottom_radius = 0.085; pole_m.height = 2.04; pole_m.radial_segments = 10
	var pole_mi := MeshInstance3D.new(); pole_mi.mesh = pole_m; pole_mi.material_override = steel
	pole_mi.position = Vector3(0.0, 1.02, 0.0); post.add_child(pole_mi)

	var cap_mi := MeshInstance3D.new(); cap_mi.mesh = _box_mesh(Vector3(0.28, 0.10, 0.14))
	cap_mi.material_override = dark_steel; cap_mi.position = Vector3(0.0, 1.99, 0.0); post.add_child(cap_mi)

	# Double-sided framed sign board mounted cleanly above the pole (no clipping!)
	var frame_mi := MeshInstance3D.new(); frame_mi.mesh = _box_mesh(Vector3(1.38, 0.90, 0.10))
	frame_mi.material_override = gold; frame_mi.position = Vector3(0.0, 2.48, 0.0); post.add_child(frame_mi)

	var plate_m := QuadMesh.new(); plate_m.size = Vector2(1.26, 0.78)
	var sign_mat := _get_buggy_sign_mat()
	for side: float in [1.0, -1.0]:
		var pl := MeshInstance3D.new()
		pl.mesh = plate_m
		pl.material_override = sign_mat
		pl.position = Vector3(0.0, 2.48, side * 0.056)
		if side < 0.0:
			pl.rotation.y = PI
		post.add_child(pl)

	# Subtle glowing amber top marker so the sign is easy to spot at dusk/night
	var lamp_m := SphereMesh.new(); lamp_m.radius = 0.10; lamp_m.height = 0.16; lamp_m.radial_segments = 10; lamp_m.rings = 6
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(1.0, 0.78, 0.24)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(1.0, 0.68, 0.14)
	lamp_mat.emission_energy_multiplier = 1.6
	var lamp_mi := MeshInstance3D.new(); lamp_mi.mesh = lamp_m; lamp_mi.material_override = lamp_mat
	lamp_mi.position = Vector3(0.0, 2.98, 0.0); post.add_child(lamp_mi)


func _add_summon_post(pos: Vector3) -> void:
	var gy := DesertMath.sample_desert_height(pos.x, pos.z)
	var p := Vector3(pos.x, gy, pos.z)
	var post := Node3D.new()
	post.position = p
	_active_root.add_child(post)
	populate_buggy_sign_post(post)
	_add_static_box_col(post, Vector3(0.0, 1.0, 0.0), Vector3(0.58, 2.8, 0.58), 1)
	_add_interact_box(post, Vector3(0.0, 1.35, 0.0), Vector3(1.8, 2.8, 1.8), "desert_summon_buggy_%s" % hub_id, ConfigManager.t("d_summon_buggy"))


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
	_probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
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
	# Active hubs already stream completely in/out; skip origin-centered visibility_range_end that hides outer instances
	var _unused_vis := vis_end
	parent.add_child(mmi)
	return mmi


func _add_palm_grove(parent: Node3D, positions: Array[Vector3], seed_val: int) -> void:
	if positions.is_empty():
		return
	var rng := RandomNumberGenerator.new(); rng.seed = seed_val
	# Curved tapered ringed date-palm trunk (Phoenix dactylifera silhouette)
	var tr_st := SurfaceTool.new(); tr_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 6
	var prev_p := Vector3(0.0, -0.35, 0.0)
	var prev_r := 0.42
	for si in range(segs):
		var u := float(si + 1) / float(segs)
		var next_p := Vector3(sin(u * 1.45) * 0.72, lerpf(-0.35, 8.8, u), cos(u * 0.8) * 0.18 - 0.18)
		var next_r := lerpf(0.42, 0.21, u)
		var seg_d := next_p - prev_p
		var cm := CylinderMesh.new(); cm.top_radius = next_r; cm.bottom_radius = prev_r; cm.height = seg_d.length() * 1.08; cm.radial_segments = 8; cm.rings = 1
		var up_d := seg_d.normalized()
		var b_seg := Basis(Quaternion(Vector3.UP, up_d))
		tr_st.append_from(cm, 0, Transform3D(b_seg, (prev_p + next_p) * 0.5))
		prev_p = next_p; prev_r = next_r
	tr_st.generate_normals()
	var trunk_m := tr_st.commit()
	var crown_pt := prev_p

	# 16 lush arched curved V-fold feather-palm fronds (tapered diamond leaf blades, zero box planks!)
	var frond_st := SurfaceTool.new(); frond_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add_tri := func(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
		var n := (b - a).cross(c - a).normalized()
		frond_st.set_color(col); frond_st.set_normal(n); frond_st.add_vertex(a)
		frond_st.set_color(col); frond_st.set_normal(n); frond_st.add_vertex(b)
		frond_st.set_color(col); frond_st.set_normal(n); frond_st.add_vertex(c)

	var tiers := [[7, 0.28, 0.38, 1.0, Color(0.13, 0.31, 0.09), Color(0.24, 0.47, 0.14)], [9, 0.0, -0.02, 1.18, Color(0.17, 0.36, 0.11), Color(0.32, 0.52, 0.16)]]
	for tr: Array in tiers:
		var cnt := int(tr[0]); var ph := float(tr[1]); var up_ang := float(tr[2]); var k := float(tr[3])
		var c_in: Color = tr[4]; var c_out: Color = tr[5]
		for fi in range(cnt):
			var fa := float(fi) * TAU / float(cnt) + ph
			var fwd := Vector3(sin(fa), 0.0, cos(fa))
			var side := Vector3(cos(fa), 0.0, -sin(fa))
			var n_seg := 6
			var prev_c := crown_pt + Vector3(0.0, 0.15, 0.0)
			var p_left := prev_c - side * (0.08 * k)
			var p_right := prev_c + side * (0.08 * k)
			var prev_col := c_in
			for si in range(n_seg):
				var u := float(si + 1) / float(n_seg)
				var reach := u * 4.55 * k
				var arch_y := (sin(u * PI * 0.85) * (1.28 + up_ang * 1.15) - u * u * 1.52) * k + 0.15
				var w := sin(pow(u, 0.65) * PI) * 0.68 * k
				var droop_y := -w * 0.42
				var cur_c := crown_pt + fwd * reach + Vector3(0.0, arch_y, 0.0)
				var c_left := cur_c - side * w + Vector3(0.0, droop_y, 0.0)
				var c_right := cur_c + side * w + Vector3(0.0, droop_y, 0.0)
				var cur_col := c_in.lerp(c_out, u)
				if u > 0.72: cur_col = cur_col.lightened(0.08 * (u - 0.72) / 0.28)
				add_tri.call(prev_c, c_left, p_left, prev_col)
				add_tri.call(prev_c, cur_c, c_left, cur_col)
				add_tri.call(prev_c, p_right, c_right, prev_col)
				add_tri.call(prev_c, c_right, cur_c, cur_col)
				prev_c = cur_c; p_left = c_left; p_right = c_right; prev_col = cur_col
	# Golden-amber hanging date fruit clusters beneath fronds
	var date_sp := SphereMesh.new(); date_sp.radius = 0.26; date_sp.height = 0.56; date_sp.radial_segments = 6; date_sp.rings = 4
	for di in range(4):
		var da := float(di) * TAU / 4.0 + 0.35
		var d_arr := date_sp.surface_get_arrays(0)
		var dvs: PackedVector3Array = d_arr[Mesh.ARRAY_VERTEX]; var dns: PackedVector3Array = d_arr[Mesh.ARRAY_NORMAL]; var dix: PackedInt32Array = d_arr[Mesh.ARRAY_INDEX]
		var d_off := crown_pt + Vector3(cos(da) * 0.42, -0.56, sin(da) * 0.42)
		for ii in range(dix.size()):
			frond_st.set_color(Color(0.76, 0.44, 0.10))
			frond_st.set_normal(dns[dix[ii]])
			frond_st.add_vertex(dvs[dix[ii]] + d_off)
	var canopy_m := frond_st.commit()

	var trunk_mat := PbrMat.make_shared("bark_pine", Color(0.56, 0.42, 0.28), Vector3(1.0, 3.0, 1.0), 0.94, 0.0)
	var leaf_mat := StandardMaterial3D.new()
	leaf_mat.vertex_color_use_as_albedo = true; leaf_mat.vertex_color_is_srgb = true; leaf_mat.roughness = 0.72
	leaf_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var trunk_tfs: Array[Transform3D] = []
	var leaf_tfs: Array[Transform3D] = []
	var sh_tfs: Array[Transform3D] = []
	for p in positions:
		var sc := rng.randf_range(0.78, 1.32)
		var yaw := rng.randf() * TAU
		var tilt := rng.randf_range(-0.08, 0.08)
		var b_tf := Transform3D(Basis.from_euler(Vector3(tilt, yaw, tilt * 0.6)).scaled(Vector3.ONE * sc), p)
		trunk_tfs.append(b_tf)
		leaf_tfs.append(b_tf)
		sh_tfs.append(Transform3D(Basis.from_scale(Vector3(2.2 * sc, 1.0, 2.2 * sc)), p + Vector3(0.0, 8.6 * sc, 0.0)))
	_populate_mm(parent, "PalmTrunks", trunk_m, trunk_mat, trunk_tfs, 460.0, false)
	_populate_mm(parent, "PalmLeaves", canopy_m, leaf_mat, leaf_tfs, 460.0, false)
	var palm_sb := StaticBody3D.new(); palm_sb.name = "PalmColliders"; palm_sb.collision_layer = 1; palm_sb.collision_mask = 0
	var p_sh := CylinderShape3D.new(); p_sh.radius = 0.46; p_sh.height = 8.4
	for tf: Transform3D in trunk_tfs:
		var cs := CollisionShape3D.new(); cs.shape = p_sh; cs.position = tf.origin + Vector3(0.0, 4.2, 0.0); palm_sb.add_child(cs)
	parent.add_child(palm_sb)
	var sh_m := _cyl_mesh(1.5, 1.5, 0.5, 7)
	var sh_mm := _populate_mm(parent, "PalmShadowProxy", sh_m, null, sh_tfs, 240.0, true)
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


static var _matte_gold_cache: Dictionary = {}


static func clear_mat_cache() -> void:
	_matte_gold_cache.clear()


static func batch_static_meshes(root_node: Node3D, skip_nodes: Array = []) -> void:
	if not is_instance_valid(root_node):
		return
	var skip_set: Dictionary = {}
	for sn in skip_nodes:
		skip_set[sn] = true
	var candidates: Array[MeshInstance3D] = []
	_collect_static_batch_candidates(root_node, skip_set, candidates)
	if candidates.size() < 2:
		return
	var buckets: Dictionary = {}
	var to_free: Array[MeshInstance3D] = []
	var root_inv := root_node.global_transform.affine_inverse()
	for mi in candidates:
		var mat := mi.material_override
		var ltf := root_inv * mi.global_transform
		var sh_tag := 1 if mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON else 0
		var key := "%d_%d" % [sh_tag, mat.get_instance_id()]
		if not buckets.has(key):
			buckets[key] = {"mat": mat, "shadow": sh_tag == 1, "items": []}
		(buckets[key]["items"] as Array).append({"mesh": mi.mesh, "tf": ltf, "mi": mi})
	for key in buckets.keys():
		var b: Dictionary = buckets[key]
		var items: Array = b["items"]
		if items.size() < 2:
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for it: Dictionary in items:
			var sm: Mesh = it["mesh"]
			var tf: Transform3D = it["tf"]
			for s: int in range(sm.get_surface_count()):
				st.append_from(sm, s, tf)
		var merged := st.commit()
		if merged and merged.get_surface_count() > 0:
			var bmi := MeshInstance3D.new()
			bmi.name = "Batched_" + str(key)
			bmi.mesh = merged
			bmi.material_override = b["mat"]
			bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(b["shadow"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root_node.add_child(bmi)
			for it: Dictionary in items:
				to_free.append(it["mi"] as MeshInstance3D)
	for mi in to_free:
		if is_instance_valid(mi):
			var p := mi.get_parent()
			if p:
				p.remove_child(mi)
			mi.free()


static func _collect_static_batch_candidates(node: Node, skip_set: Dictionary, out: Array[MeshInstance3D]) -> void:
	for ch in node.get_children():
		if skip_set.has(ch):
			continue
		if ch is MeshInstance3D:
			var mi := ch as MeshInstance3D
			if mi.visible and mi.mesh != null and mi.material_override != null and not (mi.material_override is ShaderMaterial) and not (mi.mesh is QuadMesh) and not mi.has_meta("no_batch"):
				out.append(mi)
		elif ch.get_class() == "Node3D":
			_collect_static_batch_candidates(ch, skip_set, out)


static func _add_box_occluder(parent: Node3D, sz: Vector3, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> OccluderInstance3D:
	var oi := OccluderInstance3D.new()
	var bo := BoxOccluder3D.new()
	bo.size = sz
	oi.occluder = bo
	oi.position = pos
	if rot_deg != Vector3.ZERO:
		oi.rotation_degrees = rot_deg
	parent.add_child(oi)
	return oi


static func _make_matte(folder: String, tint: Color, uv_scale: Vector3 = Vector3.ONE, rough: float = 0.92, triplanar: bool = false, nor_scale: float = 0.90) -> StandardMaterial3D:
	# Detaches glossy source roughness/metal maps (travertine/painted_plaster) so desert stone & walls stay truly matte
	var key := "m|%s|%s|%.3f,%.3f,%.3f|%.3f|%d|%.3f" % [
		folder, tint.to_html(true), uv_scale.x, uv_scale.y, uv_scale.z, rough, 1 if triplanar else 0, nor_scale
	]
	if _matte_gold_cache.has(key):
		return _matte_gold_cache[key] as StandardMaterial3D
	var m := PbrMat.make(folder, tint, uv_scale, rough, 0.0, triplanar, nor_scale)
	m.roughness_texture = null
	m.metallic_texture = null
	m.roughness = rough
	m.metallic = 0.0
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	_matte_gold_cache[key] = m
	return m


static func _make_gold(tint: Color = Color(1.0, 0.64, 0.10), rough: float = 0.34, metal: float = 0.42) -> StandardMaterial3D:
	# Warm desert gold immune to blue-sky x yellow = green shift under Sky3D!
	var key := "g|%s|%.3f|%.3f" % [tint.to_html(true), rough, metal]
	if _matte_gold_cache.has(key):
		return _matte_gold_cache[key] as StandardMaterial3D
	var m := PbrMat.make("gold_polished", tint, Vector3.ONE, rough, metal)
	m.roughness_texture = null
	m.metallic_texture = null
	m.roughness = rough
	m.metallic = metal
	_matte_gold_cache[key] = m
	return m


func _build_hollow_room(parent: Node3D, sz: Vector3, wall_t: float, door_w: float, door_h: float, door_face: String, wall_mat: Material, floor_mat: Material, ceil_mat: Material, with_ceil: bool = true) -> void:
	# Enterable room with floor top raised +0.10m above terrain pad (prevents z-fighting), -1.6m grounded skirt.
	var hx := sz.x * 0.5
	var hy := sz.y
	var hz := sz.z * 0.5
	_add_mesh_part(parent, _box_mesh(Vector3(sz.x, 1.7, sz.z)), floor_mat, Vector3(0.0, -0.75, 0.0))
	_add_static_box_col(parent, Vector3(0.0, -0.75, 0.0), Vector3(sz.x, 1.7, sz.z))
	if with_ceil:
		_add_mesh_part(parent, _box_mesh(Vector3(sz.x + wall_t * 2.0, wall_t, sz.z + wall_t * 2.0)), ceil_mat, Vector3(0.0, hy + wall_t * 0.5, 0.0), Vector3.ZERO, true)
		_add_static_box_col(parent, Vector3(0.0, hy + wall_t * 0.5, 0.0), Vector3(sz.x + wall_t * 2.0, wall_t, sz.z + wall_t * 2.0))
	var faces := [
		{"id": "+z", "pos": Vector3(0.0, 0.0, hz), "len": sz.x, "along_x": true},
		{"id": "-z", "pos": Vector3(0.0, 0.0, -hz), "len": sz.x, "along_x": true},
		{"id": "+x", "pos": Vector3(hx, 0.0, 0.0), "len": sz.z, "along_x": false},
		{"id": "-x", "pos": Vector3(-hx, 0.0, 0.0), "len": sz.z, "along_x": false},
	]
	for fc: Dictionary in faces:
		var fid := str(fc["id"])
		var fp: Vector3 = fc["pos"]
		var flen := float(fc["len"])
		var along_x := bool(fc["along_x"])
		if fid != door_face:
			var ws := Vector3(flen + wall_t, hy, wall_t) if along_x else Vector3(wall_t, hy, flen + wall_t)
			_add_mesh_part(parent, _box_mesh(ws), wall_mat, fp + Vector3(0.0, hy * 0.5, 0.0), Vector3.ZERO, true)
			_add_static_box_col(parent, fp + Vector3(0.0, hy * 0.5, 0.0), ws)
		else:
			var side_len := maxf(0.2, (flen - door_w) * 0.5)
			var off := door_w * 0.5 + side_len * 0.5
			for sgn: float in [-1.0, 1.0]:
				var sp := fp + (Vector3(sgn * off, hy * 0.5, 0.0) if along_x else Vector3(0.0, hy * 0.5, sgn * off))
				var ss := Vector3(side_len, hy, wall_t) if along_x else Vector3(wall_t, hy, side_len)
				_add_mesh_part(parent, _box_mesh(ss), wall_mat, sp, Vector3.ZERO, true)
				_add_static_box_col(parent, sp, ss)
			if hy > door_h + 0.15:
				var lh := hy - door_h
				var ls := Vector3(door_w + 0.1, lh, wall_t) if along_x else Vector3(wall_t, lh, door_w + 0.1)
				_add_mesh_part(parent, _box_mesh(ls), wall_mat, fp + Vector3(0.0, door_h + lh * 0.5, 0.0))
				_add_static_box_col(parent, fp + Vector3(0.0, door_h + lh * 0.5, 0.0), ls)


func _add_crate(parent: Node3D, pos: Vector3, sz: float = 1.0, wood_mat: Material = null, rot_y: float = 0.0) -> void:
	var m := wood_mat if wood_mat else _make_matte("wood_planks_dirt", Color(0.68, 0.50, 0.30), Vector3.ONE, 0.90)
	_add_mesh_part(parent, _box_mesh(Vector3(sz, sz * 0.85, sz)), m, pos + Vector3(0.0, sz * 0.425, 0.0), Vector3(0.0, rot_y, 0.0))


func _add_barrel(parent: Node3D, pos: Vector3, wood_mat: Material = null) -> void:
	var m := wood_mat if wood_mat else _make_matte("oak_wood", Color(0.50, 0.34, 0.20), Vector3.ONE, 0.88)
	_add_mesh_part(parent, _cyl_mesh(0.36, 0.34, 1.05, 8), m, pos + Vector3(0.0, 0.525, 0.0))


func _add_brazier(parent: Node3D, pos: Vector3, scale_k: float = 1.0) -> void:
	var iron := _make_matte("iron_wrought", Color(0.24, 0.22, 0.20), Vector3.ONE, 0.72)
	var coal_m := StandardMaterial3D.new(); coal_m.albedo_color = Color(0.65, 0.16, 0.04); coal_m.emission_enabled = true; coal_m.emission = Color(0.95, 0.24, 0.04); coal_m.emission_energy_multiplier = 2.0
	var flame := StandardMaterial3D.new()
	flame.albedo_color = Color(1.0, 0.52, 0.08); flame.emission_enabled = true
	flame.emission = Color(1.0, 0.46, 0.06); flame.emission_energy_multiplier = 3.2
	var core_f := StandardMaterial3D.new()
	core_f.albedo_color = Color(1.0, 0.90, 0.42); core_f.emission_enabled = true
	core_f.emission = Color(1.0, 0.84, 0.30); core_f.emission_energy_multiplier = 4.2
	_add_mesh_part(parent, _cyl_mesh(0.46 * scale_k, 0.24 * scale_k, 1.0 * scale_k, 8), iron, pos + Vector3(0.0, 0.5 * scale_k, 0.0))
	_add_mesh_part(parent, _cyl_mesh(0.38 * scale_k, 0.38 * scale_k, 0.12 * scale_k, 8), coal_m, pos + Vector3(0.0, 1.02 * scale_k, 0.0))
	_add_mesh_part(parent, _cyl_mesh(0.04 * scale_k, 0.28 * scale_k, 0.78 * scale_k, 7), flame, pos + Vector3(0.0, 1.38 * scale_k, 0.0))
	_add_mesh_part(parent, _cyl_mesh(0.03 * scale_k, 0.16 * scale_k, 0.56 * scale_k, 6), core_f, pos + Vector3(0.04 * scale_k, 1.28 * scale_k, -0.02 * scale_k), Vector3(8, 0, -10))


func _add_campfire(parent: Node3D, pos: Vector3) -> void:
	var stone := _make_matte("rock_cliff", Color(0.42, 0.38, 0.34), Vector3.ONE, 0.94)
	var log_m := _make_matte("bark_pine", Color(0.36, 0.24, 0.16), Vector3.ONE, 0.92)
	for i in range(8):
		var a := float(i) * TAU / 8.0
		_add_mesh_part(parent, _box_mesh(Vector3(0.45, 0.28, 0.38)), stone, pos + Vector3(cos(a) * 0.92, 0.12, sin(a) * 0.92), Vector3(0, rad_to_deg(-a), 0))
	for li in range(4):
		_add_mesh_part(parent, _cyl_mesh(0.08, 0.12, 1.32, 6), log_m, pos + Vector3(0, 0.18, 0), Vector3(68, float(li) * 45.0, 0))
	var fl := StandardMaterial3D.new(); fl.albedo_color = Color(1.0, 0.48, 0.08); fl.emission_enabled = true
	fl.emission = Color(1.0, 0.42, 0.05); fl.emission_energy_multiplier = 3.4
	var core := StandardMaterial3D.new(); core.albedo_color = Color(1.0, 0.90, 0.40); core.emission_enabled = true
	core.emission = Color(1.0, 0.85, 0.32); core.emission_energy_multiplier = 4.2
	_add_mesh_part(parent, _cyl_mesh(0.05, 0.34, 0.92, 7), fl, pos + Vector3(0.0, 0.56, 0.0))
	_add_mesh_part(parent, _cyl_mesh(0.04, 0.20, 0.65, 6), core, pos + Vector3(0.06, 0.46, -0.04), Vector3(8, 0, -12))


func _add_bedouin_tent(parent: Node3D, pos: Vector3, rot_y: float, cloth_col: Color = Color(0.84, 0.30, 0.22)) -> void:
	var t := Node3D.new(); t.position = pos; t.rotation_degrees = Vector3(0, rot_y, 0); parent.add_child(t)
	var wood := _make_matte("oak_wood", Color(0.48, 0.34, 0.20), Vector3.ONE, 0.90)
	var cloth := _make_matte("fabric_velvet", cloth_col, Vector3(2, 2, 1), 0.92)
	var trim_c := _make_matte("fabric_velvet", cloth_col.darkened(0.32), Vector3(2, 2, 1), 0.94)
	var rug := _make_matte("carpet_rug", Color(0.76, 0.28, 0.18), Vector3(2, 2, 1), 0.94)
	var amp_m := _make_matte("travertine", Color(0.78, 0.48, 0.24), Vector3.ONE, 0.88)
	# Corner & taller center ridge poles (sunk -0.8m so slopes never show floating pole bottoms!)
	for px: float in [-3.4, 3.4]:
		for pz: float in [-2.5, 2.5]:
			_add_mesh_part(t, _cyl_mesh(0.08, 0.11, 3.55, 6), wood, Vector3(px, 0.98, pz))
		_add_mesh_part(t, _cyl_mesh(0.09, 0.12, 4.85, 6), wood, Vector3(px, 1.62, 0.0))
	_add_mesh_part(t, _cyl_mesh(0.075, 0.075, 7.6, 6), wood, Vector3(0.0, 4.02, 0.0), Vector3(0.0, 0.0, 90.0))
	# Authentic pitched ^ gable tent roof + draped rear curtain + fringed rug
	_add_mesh_part(t, _box_mesh(Vector3(7.5, 0.14, 3.25)), cloth, Vector3(0.0, 3.35, -1.44), Vector3(-24, 0, 0), true)
	_add_mesh_part(t, _box_mesh(Vector3(7.5, 0.14, 3.25)), trim_c, Vector3(0.0, 3.35, 1.44), Vector3(24, 0, 0), true)
	_add_mesh_part(t, _box_mesh(Vector3(7.2, 2.8, 0.14)), trim_c, Vector3(0.0, 1.3, -2.5))
	_add_mesh_part(t, _box_mesh(Vector3(5.8, 0.08, 4.4)), rug, Vector3(0, 0.06, 0))
	for px: float in [-1.7, 0.0, 1.7]:
		_add_mesh_part(t, _box_mesh(Vector3(0.9, 0.34, 0.62)), cloth if px != 0.0 else trim_c, Vector3(px, 0.22, -1.35))
	_add_mesh_part(t, _cyl_mesh(0.24, 0.38, 0.92, 8), amp_m, Vector3(2.4, 0.46, 1.2))
	_add_lamp_orb(t, Vector3(0.0, 3.45, 0.0), Color(1.0, 0.78, 0.36), 0.22, 2.8)


func _add_table_chairs(parent: Node3D, pos: Vector3, wood_mat: Material = null, with_umbrella: bool = false, umb_col: Color = Color(0.92, 0.42, 0.14)) -> void:
	var wm := wood_mat if wood_mat else _make_matte("oak_wood", Color(0.54, 0.36, 0.20), Vector3.ONE, 0.86)
	_add_mesh_part(parent, _cyl_mesh(0.92, 0.92, 0.10, 10), wm, pos + Vector3(0, 0.78, 0))
	_add_mesh_part(parent, _cyl_mesh(0.11, 0.16, 0.78, 6), wm, pos + Vector3(0, 0.39, 0))
	for ci in range(3):
		var a := float(ci) * TAU / 3.0
		var cp := pos + Vector3(cos(a) * 1.25, 0.0, sin(a) * 1.25)
		_add_mesh_part(parent, _box_mesh(Vector3(0.52, 0.08, 0.52)), wm, cp + Vector3(0, 0.46, 0))
		_add_mesh_part(parent, _cyl_mesh(0.06, 0.06, 0.46, 5), wm, cp + Vector3(0, 0.23, 0))
	if with_umbrella:
		var um := _make_matte("fabric_velvet", umb_col, Vector3.ONE, 0.90)
		_add_mesh_part(parent, _cyl_mesh(0.05, 0.05, 2.5, 6), wm, pos + Vector3(0, 1.5, 0))
		_add_mesh_part(parent, _cyl_mesh(0.18, 2.1, 0.75, 10), um, pos + Vector3(0, 2.8, 0), Vector3.ZERO, true)


func _add_lamp_orb(parent: Node3D, pos: Vector3, col: Color = Color(1.0, 0.82, 0.46), r: float = 0.26, energy: float = 2.8) -> void:
	var lm := StandardMaterial3D.new()
	lm.albedo_color = col; lm.emission_enabled = true; lm.emission = col; lm.emission_energy_multiplier = energy
	var sp := SphereMesh.new(); sp.radius = r; sp.height = r * 2.0; sp.radial_segments = 8; sp.rings = 5
	_add_mesh_part(parent, sp, lm, pos)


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
		var n := (t0 - b0).cross(b1 - b0).normalized()
		st.set_normal(n); st.set_uv(Vector2(0, 1)); st.add_vertex(b0)
		st.set_normal(n); st.set_uv(Vector2(1, 0)); st.add_vertex(t1)
		st.set_normal(n); st.set_uv(Vector2(1, 1)); st.add_vertex(b1)
		st.set_normal(n); st.set_uv(Vector2(0, 1)); st.add_vertex(b0)
		st.set_normal(n); st.set_uv(Vector2(0, 0)); st.add_vertex(t0)
		st.set_normal(n); st.set_uv(Vector2(1, 0)); st.add_vertex(t1)
		if r_top > 0.01:
			st.set_normal(Vector3.UP); st.add_vertex(Vector3(0, hb, 0)); st.add_vertex(t0); st.add_vertex(t1)
	return st.commit()
