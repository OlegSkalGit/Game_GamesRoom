extends DesertHubBase

## Hub 1 (South): Dune-Drom & White Salt Flats (Seal of Speed)
## Off-road 3-lap rally vs 3 AI buggies, 800m Salt Flats drag strip, 8 freestyle hoops, cafe & altars.

var _rally_active: bool = false
var _rally_cp: int = 0
var _rally_lap: int = 1
var _rally_t: float = 0.0
var _rally_pts: Array[Vector3] = []
var _ai_buggies: Array[Dictionary] = []
var _hoops: Array[Dictionary] = []
var _drag_done: bool = false
var _rally_done: bool = false
var _cp_marker: MeshInstance3D


func _build_proxy() -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_proxy_box(st, Vector3(0.0, 14.0, 680.0), Vector3(6.0, 28.0, 6.0), Color(0.95, 0.45, 0.16))
	_add_proxy_box(st, Vector3(58.0, 14.0, 680.0), Vector3(6.0, 28.0, 6.0), Color(0.95, 0.45, 0.16))
	_add_proxy_box(st, Vector3(29.0, 29.0, 680.0), Vector3(66.0, 5.0, 5.0), Color(0.98, 0.85, 0.25))
	_add_proxy_box(st, Vector3(0.0, 12.2, 860.0), Vector3(760.0, 1.2, 160.0), Color(0.96, 0.98, 1.0))
	_commit_proxy(st)


func _build_architecture() -> void:
	var concrete := _make_matte("concrete_clean", Color(0.92, 0.84, 0.72), Vector3(3, 3, 1), 0.92)
	var asphalt := _make_matte("track_asphalt", Color(0.28, 0.28, 0.30), Vector3(4, 18, 1), 0.92)
	var orange := _make_matte("painted_plaster_wall", Color(0.92, 0.40, 0.12), Vector3(2, 2, 1), 0.94)
	var steel := _make_matte("steel_brushed", Color(0.64, 0.66, 0.70), Vector3(2, 2, 1), 0.48)

	# Enterable Dune-Drom Diner & Pit Garage at (12, ground_y, 520)
	var cy := DesertMath.sample_desert_height(12.0, 520.0)
	var cream := _make_matte("travertine", Color(0.86, 0.80, 0.68), Vector3(2, 2, 1), 0.88)
	var rubber := _make_matte("track_asphalt", Color(0.16, 0.16, 0.18), Vector3(1, 1, 1), 0.94)
	var floor_m := _make_matte("marble_01", Color(0.76, 0.72, 0.66), Vector3(6, 4, 1), 0.62)
	var wood_m := _make_matte("oak_wood", Color(0.54, 0.36, 0.22), Vector3(2, 2, 1), 0.86)
	var cafe := Node3D.new(); cafe.name = "DuneCafe"; cafe.position = Vector3(12.0, cy + 0.65, 520.0)
	_active_root.add_child(cafe)
	_build_hollow_room(cafe, Vector3(20.0, 6.2, 13.0), 0.55, 4.4, 3.8, "+z", concrete, floor_m, concrete, true)
	_add_mesh_part(cafe, _box_mesh(Vector3(22.4, 0.85, 14.8)), orange, Vector3(0.0, 6.75, 0.0))
	_add_mesh_part(cafe, _box_mesh(Vector3(22.6, 0.35, 15.0)), cream, Vector3(0.0, 7.25, 0.0))
	# Interior furnishings: Diner bar counter, 4 barstools, Slot-777 machine, garage workbench & racks
	_add_mesh_part(cafe, _box_mesh(Vector3(7.6, 1.15, 1.2)), wood_m, Vector3(-4.2, 0.58, -3.6))
	_add_mesh_part(cafe, _box_mesh(Vector3(7.9, 0.14, 1.45)), cream, Vector3(-4.2, 1.18, -3.6))
	for si in range(4):
		var sx := -6.8 + float(si) * 1.7
		_add_mesh_part(cafe, _cyl_mesh(0.24, 0.24, 0.10, 8), orange, Vector3(sx, 0.82, -2.2))
		_add_mesh_part(cafe, _cyl_mesh(0.06, 0.09, 0.80, 6), steel, Vector3(sx, 0.40, -2.2))
	# Glowing retro Slot-777 cabinet inside back wall
	_add_mesh_part(cafe, _box_mesh(Vector3(1.5, 2.3, 1.0)), orange, Vector3(0.2, 1.15, -5.2))
	_add_lamp_orb(cafe, Vector3(0.2, 1.65, -4.65), Color(1.0, 0.86, 0.24), 0.22, 3.0)
	_add_mesh_part(cafe, _box_mesh(Vector3(4.6, 1.0, 1.1)), wood_m, Vector3(6.2, 0.50, -5.0))
	_add_crate(cafe, Vector3(7.8, 0.0, -2.0), 1.1, wood_m, 14.0)
	_add_barrel(cafe, Vector3(8.2, 0.0, 1.2))
	_add_table_chairs(cafe, Vector3(-5.2, 0.0, 1.8), wood_m, false)
	_add_table_chairs(cafe, Vector3(4.4, 0.0, 1.8), wood_m, false)
	for lx: float in [-4.5, 4.5]:
		_add_mesh_part(cafe, _cyl_mesh(0.05, 0.05, 1.5, 6), steel, Vector3(lx, 5.4, 0.0))
		_add_lamp_orb(cafe, Vector3(lx, 4.55, 0.0), Color(1.0, 0.78, 0.36), 0.30, 3.2)
	# Extended front awning canopy + steel poles
	for si in range(5):
		var sx := lerpf(-8.4, 8.4, float(si) / 4.0)
		var stripe_m := orange if (si % 2 == 0) else cream
		_add_mesh_part(cafe, _box_mesh(Vector3(4.1, 0.28, 6.2)), stripe_m, Vector3(sx, 4.55, 9.4), Vector3(10, 0, 0))
	for px: float in [-8.5, 8.5]:
		_add_mesh_part(cafe, _cyl_mesh(0.14, 0.14, 4.8, 6), steel, Vector3(px, 1.8, 12.1))
	# Exterior terrace tables + umbrellas, tire stacks, bleachers & racing flags
	for tx: float in [-6.8, 6.8]:
		_add_table_chairs(cafe, Vector3(tx, 0.0, 9.4), wood_m, true, Color(0.92, 0.40, 0.12))
	for ti in range(4):
		_add_mesh_part(cafe, _torus_mesh(0.32, 0.65, 10, 6), rubber, Vector3(11.8, 0.35 + float(ti) * 0.45, 4.5))
		_add_mesh_part(cafe, _torus_mesh(0.32, 0.65, 10, 6), rubber, Vector3(-11.8, 0.35 + float(ti) * 0.45, 4.5))
	# Spectator bleacher bench & checkered flags near rally start
	var b_pos := Vector3(-16.0, DesertMath.sample_desert_height(-16.0, 540.0), 540.0)
	for bi in range(3):
		_add_mesh_part(_active_root, _box_mesh(Vector3(11.0, 0.45, 1.1)), wood_m, b_pos + Vector3(0.0, 0.6 + float(bi) * 0.72, -float(bi) * 1.15))
	for fx: float in [-10.0, 10.0]:
		var fp := Vector3(12.0 + fx, DesertMath.sample_desert_height(12.0 + fx, 535.0), 535.0)
		_add_mesh_part(_active_root, _cyl_mesh(0.08, 0.10, 6.8, 6), steel, fp + Vector3(0, 3.4, 0))
		_add_mesh_part(_active_root, _box_mesh(Vector3(2.2, 1.1, 0.12)), orange, fp + Vector3(1.1, 6.2, 0))
	_add_light_anchor(Vector3(12.0, cy + 4.4, 520.0), Color(1.0, 0.76, 0.36), 4.6, 26.0)
	_add_light_anchor(Vector3(12.0, cy + 5.0, 529.0), Color(1.0, 0.65, 0.26), 4.0, 28.0)

	# Salt Flats 800m Drag Strip markers (-390..+390 at Z=860) with checkered gantries
	var strip := _add_mesh_part(_active_root, _box_mesh(Vector3(780.0, 0.14, 22.0)), asphalt, Vector3(0.0, DesertMath.SALT_Y + 0.04, 860.0))
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for gx: float in [-390.0, 390.0]:
		var gate := Node3D.new(); gate.position = Vector3(gx, DesertMath.SALT_Y, 860.0); _active_root.add_child(gate)
		for gz: float in [-12.5, 12.5]:
			_add_mesh_part(gate, _box_mesh(Vector3(1.8, 12.0, 1.8)), steel, Vector3(0.0, 6.0, gz), Vector3.ZERO, true)
			_add_static_box_col(gate, Vector3(0.0, 6.0, gz), Vector3(1.8, 12.0, 1.8))
		for ci in range(6):
			var cz := lerpf(-11.2, 11.2, float(ci) / 5.0)
			_add_mesh_part(gate, _box_mesh(Vector3(2.1, 2.4, 4.5)), orange if (ci % 2 == 0) else cream, Vector3(0.0, 12.2, cz))
		_add_beam(gate, Vector3(0.0, 13.0, 0.0), 65.0, 0.9, 3.2, Color(0.24, 0.96, 1.0) if gx < 0 else Color(1.0, 0.85, 0.22), 0.24)

	# 6-waypoint Rally Loop around (20, y, 680) + 6 dune jump ramps
	_rally_pts.clear()
	for i in range(6):
		var a := float(i) * TAU / 6.0
		var rx := 20.0 + cos(a) * 240.0
		var rz := 680.0 + sin(a) * 145.0
		var ry := DesertMath.sample_desert_height(rx, rz)
		_rally_pts.append(Vector3(rx, ry, rz))
		var arch := Node3D.new(); arch.position = Vector3(rx, ry, rz); arch.rotation.y = -a
		_active_root.add_child(arch)
		_add_mesh_part(arch, _box_mesh(Vector3(1.2, 8.0, 1.2)), orange, Vector3(0.0, 4.0, -9.5))
		_add_mesh_part(arch, _box_mesh(Vector3(1.2, 8.0, 1.2)), orange, Vector3(0.0, 4.0, 9.5))
		for bi in range(4):
			_add_mesh_part(arch, _box_mesh(Vector3(1.4, 1.5, 5.0)), orange if ((i + bi) % 2 == 0) else cream, Vector3(0.0, 8.2, lerpf(-7.5, 7.5, float(bi) / 3.0)))
		# Angled jump ramp along track tangent
		var ramp_y := ry + 1.4
		_add_mesh_part(arch, _box_mesh(Vector3(12.0, 0.8, 7.0)), concrete, Vector3(14.0, 1.2, 0.0), Vector3(0, 0, 14))
		_add_static_box_col(arch, Vector3(14.0, 1.2, 0.0), Vector3(12.0, 0.8, 7.0), 1, Vector3(0, 0, 14))
		_add_light_anchor(Vector3(rx, ramp_y + 7.5, rz), Color(1.0, 0.52, 0.16), 2.5, 22.0)

	# Active checkpoint beacon ring
	_cp_marker = _add_mesh_part(_active_root, _torus_mesh(5.2, 6.2, 16, 8), orange, _rally_pts[0] + Vector3(0, 5.5, 0), Vector3(90, 0, 0))
	_cp_marker.visible = false

	# 3 animated AI rally buggies orbiting the loop (chassis + rollcage + 4 wheels)
	var ai_cols := [Color(0.86, 0.28, 0.16), Color(0.92, 0.68, 0.18), Color(0.24, 0.52, 0.64)]
	for bi in range(3):
		var b_node := Node3D.new()
		var bm := PbrMat.make_shared("steel_brushed", ai_cols[bi], Vector3(1, 1, 1), 0.48, 0.26)
		_add_mesh_part(b_node, _box_mesh(Vector3(1.9, 0.52, 3.8)), bm, Vector3(0.0, 0.72, 0.0))
		_add_mesh_part(b_node, _box_mesh(Vector3(1.42, 0.58, 1.55)), PbrMat.make_shared("iron_wrought", Color(0.22, 0.23, 0.26), Vector3.ONE, 0.62, 0.32), Vector3(0.0, 1.24, 0.15))
		for wx: float in [-1.05, 1.05]:
			for wz: float in [-1.2, 1.2]:
				_add_mesh_part(b_node, _cyl_mesh(0.45, 0.45, 0.40, 8), rubber, Vector3(wx, 0.45, wz), Vector3(0, 0, 90))
		_active_root.add_child(b_node)
		_ai_buggies.append({"node": b_node, "ang": float(bi) * TAU / 3.0, "spd": 0.12 + float(bi) * 0.018})


func _build_props_mm() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 30101
	var bollard_tfs: Array[Transform3D] = []
	for i in range(48):
		var bx := lerpf(-380.0, 380.0, float(i) / 47.0)
		for bz: float in [846.0, 874.0]:
			bollard_tfs.append(Transform3D(Basis.IDENTITY, Vector3(bx, DesertMath.SALT_Y + 0.7, bz)))
	_populate_mm(_active_root, "SaltBollards", _cyl_mesh(0.22, 0.28, 1.4, 6), _make_matte("painted_plaster_wall", Color(0.94, 0.34, 0.12), Vector3.ONE, 0.78), bollard_tfs, 320.0, false)

	var hoop_mat := StandardMaterial3D.new()
	hoop_mat.albedo_color = Color(0.20, 0.96, 1.0); hoop_mat.emission_enabled = true
	hoop_mat.emission = Color(0.20, 0.96, 1.0); hoop_mat.emission_energy_multiplier = 2.6
	for hi in range(8):
		var a := float(hi) * TAU / 8.0
		var hx := 20.0 + cos(a) * 145.0; var hz := 680.0 + sin(a) * 95.0
		var hy := DesertMath.sample_desert_height(hx, hz) + 4.8
		var hm := _add_mesh_part(_active_root, _torus_mesh(3.2, 3.6, 16, 6), hoop_mat, Vector3(hx, hy, hz), Vector3(0, rad_to_deg(-a), 0))
		_hoops.append({"pos": Vector3(hx, hy, hz), "node": hm, "done": false})

	# Perimeter dunes boulders
	var r_tfs: Array[Transform3D] = []
	var rm := load("res://assets/models/generated/RockA.glb") as PackedScene
	for ri in range(36):
		var ang := rng.randf_range(PI * 0.28, PI * 0.72)
		var rad := rng.randf_range(340.0, 1080.0)
		var rx := cos(ang) * rad; var rz := sin(ang) * rad
		if absf(rz - 860.0) < 120.0: continue
		var sc := rng.randf_range(1.6, 4.2)
		r_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3.ONE * sc), Vector3(rx, DesertMath.sample_desert_height(rx, rz) - 0.5, rz)))
	if rm:
		var tmp := rm.instantiate()
		var mi := _find_first_mesh(tmp)
		if mi:
			_populate_mm(_active_root, "SouthRocks", mi, _make_matte("travertine", Color(0.82, 0.64, 0.42), Vector3(0.45, 0.45, 0.45), 0.94, true), r_tfs, 360.0, false)
		tmp.queue_free()


func _find_first_mesh(n: Node) -> Mesh:
	if n is MeshInstance3D:
		return (n as MeshInstance3D).mesh
	for c in n.get_children():
		var m := _find_first_mesh(c)
		if m: return m
	return null


func is_player_indoors(p: Vector3) -> bool:
	var cy := DesertMath.sample_desert_height(12.0, 520.0)
	return absf(p.x - 12.0) <= 9.6 and absf(p.z - 520.0) <= 6.2 and p.y >= cy - 0.5 and p.y <= cy + 6.4


func _build_interactives() -> void:
	# Rally start stand
	var start_pos := _rally_pts[0] + Vector3(8.0, 0.0, 0.0)
	var cy := DesertMath.sample_desert_height(12.0, 520.0)
	_add_interact_box(_active_root, start_pos + Vector3(0, 1.5, 0), Vector3(4.5, 3.5, 4.5), "s_rally_start", ConfigManager.t("d_s_rally_start"))
	_add_interact_box(_active_root, Vector3(12.2, cy + 1.5, 515.4), Vector3(2.8, 2.8, 2.4), "s_slot_777", ConfigManager.t("d_s_slot"))
	# Winner Podium Seal pedestal
	var p_pos := Vector3(28.0, 14.0, 526.0)
	_add_mesh_part(_active_root, _box_mesh(Vector3(3.2, 1.4, 3.2)), _make_gold(), p_pos + Vector3(0, 0.3, 0))
	_add_interact_box(_active_root, p_pos + Vector3(0, 1.6, 0), Vector3(3.4, 3.0, 3.4), "s_seal_podium", ConfigManager.t("d_s_seal_podium"))
	# Minigame Altars at Cafe
	_add_altar(Vector3(-4.0, 14.0, 520.0), "desert_altar_tanks", ConfigManager.t("d_alt_tanks"), Color(1.0, 0.45, 0.16))
	_add_altar(Vector3(-4.0, 14.0, 526.0), "desert_altar_arkanoid", ConfigManager.t("d_alt_arkanoid"), Color(0.24, 0.92, 1.0))
	_add_altar(Vector3(-4.0, 14.0, 532.0), "desert_altar_soccer", ConfigManager.t("d_alt_soccer"), Color(0.32, 0.94, 0.45))


func _hub_tick(delta: float) -> void:
	for ai: Dictionary in _ai_buggies:
		ai["ang"] = float(ai["ang"]) + float(ai["spd"]) * delta
		var a := float(ai["ang"])
		var ax := 20.0 + cos(a) * 240.0; var az := 680.0 + sin(a) * 145.0
		var n := ai["node"] as Node3D
		n.global_position = Vector3(ax, DesertMath.sample_desert_height(ax, az), az)
		n.rotation.y = -a

	var buggy: DesertBuggy = _manager.get_buggy() if _manager else null
	var focus: Node3D = buggy if (buggy and buggy.active) else (_manager._player if _manager else null)
	if focus == null:
		return
	var fp := focus.global_position

	# Drag strip speed trap check
	if buggy and buggy.active and not _drag_done and absf(fp.z - 860.0) < 16.0 and absf(fp.x) < 400.0:
		if buggy.get_peak_speed() >= 42.0 or buggy.get_speed() >= 42.0:
			_drag_done = true
			buggy.set_turbo_unlocked(true)
			AudioSfx.play_fanfare()
			if _manager:
				_manager.toast_requested.emit(ConfigManager.t("d_s_drag_win"))
				_manager.chips_awarded.emit(150)

	# Freestyle hoops
	for hp: Dictionary in _hoops:
		if not bool(hp["done"]) and fp.distance_to(hp["pos"] as Vector3) < 5.5:
			hp["done"] = true
			(hp["node"] as Node3D).visible = false
			AudioSfx.play_coin()
			if _manager:
				_manager.chips_awarded.emit(40)
				_manager.toast_requested.emit(ConfigManager.t("d_s_hoop"))

	# Active Rally checkpoint loop
	if _rally_active:
		_rally_t += delta
		var target := _rally_pts[_rally_cp]
		_cp_marker.visible = true
		_cp_marker.global_position = target + Vector3(0, 5.5, 0)
		if Vector2(fp.x - target.x, fp.z - target.z).length() < 18.0:
			AudioSfx.play_coin()
			_rally_cp += 1
			if _rally_cp >= _rally_pts.size():
				_rally_cp = 0
				_rally_lap += 1
				if _rally_lap > 3:
					_rally_active = false
					_rally_done = true
					_cp_marker.visible = false
					if buggy: buggy.set_turbo_unlocked(true)
					AudioSfx.play_fanfare()
					if _manager:
						_manager.chips_awarded.emit(250)
						_manager.toast_requested.emit(ConfigManager.t("d_s_rally_win") % _rally_t)
				elif _manager:
					_manager.toast_requested.emit(ConfigManager.t("d_s_rally_lap") % _rally_lap)


func handle_interact(prop_id: String, player: Node3D, quests) -> Dictionary:
	var base := super.handle_interact(prop_id, player, quests)
	if not base.is_empty(): return base
	match prop_id:
		"s_rally_start":
			_rally_active = true; _rally_cp = 0; _rally_lap = 1; _rally_t = 0.0
			_cp_marker.visible = true
			AudioSfx.play_powerup()
			return {"toast": ConfigManager.t("d_s_rally_go")}
		"s_slot_777":
			var won := 100 if randf() < 0.2 else (40 if randf() < 0.45 else 10)
			AudioSfx.play_coin()
			return {"chips": won, "toast": ConfigManager.t("d_s_slot_win") % won}
		"s_seal_podium":
			if _seal_claimed:
				return {"toast": ConfigManager.t("d_s_seal_done")}
			if _rally_done or _drag_done:
				if claim_seal(quests):
					return {}
			return {"toast": ConfigManager.t("d_s_seal_lock")}
	return {}
