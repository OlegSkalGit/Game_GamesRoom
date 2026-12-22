extends DesertHubBase

## Hub 2 (East): Necropolis & Great Pyramid of Fortune (Seal of Sun)
## 3 rotatable Solar Mirror Obelisks open the Sphinx mouth -> lazy-built 4-chamber Sun Tomb (Y=+6..+21m),
## 12 dune excavation amphoras, shaded colonnade board-game altars.

var _obelisk_aligned: Array[bool] = [false, false, false]
var _obelisk_beams: Array[MeshInstance3D] = []
var _sphinx_door: Node3D
var _tomb_open: bool = false
var _digs_done: Dictionary = {}
var _sand_timer: float = 0.0
var _sand_active: bool = false
var _tomb_exit_pos := Vector3(684.0, 24.4, 0.0)


func _build_proxy() -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tier in range(6):
		var sz := 130.0 - float(tier) * 20.0
		_add_proxy_box(st, Vector3(780.0, 24.0 + float(tier) * 9.5 + 4.75, 0.0), Vector3(sz, 9.5, sz), Color(0.95, 0.78, 0.42))
	_add_proxy_box(st, Vector3(695.0, 32.0, 0.0), Vector3(24.0, 16.0, 16.0), Color(0.86, 0.68, 0.36))
	for op: Vector3 in [Vector3(640, 42, -145), Vector3(640, 42, 145), Vector3(560, 38, 0)]:
		_add_proxy_cyl(st, op, 1.4, 3.2, 24.0, Color(0.98, 0.85, 0.32), 4)
	_commit_proxy(st)


func _build_architecture() -> void:
	# Rich matte sun-baked Giza limestone & non-green royal gold
	var stone := _make_matte("travertine", Color(0.76, 0.58, 0.36), Vector3(6, 2.2, 1), 0.94, true, 1.25)
	var stone_dark := _make_matte("travertine", Color(0.56, 0.40, 0.24), Vector3(4, 2, 1), 0.95, true, 1.15)
	var marble := _make_matte("travertine", Color(0.82, 0.70, 0.50), Vector3(2, 2, 1), 0.88)
	var gold := _make_gold(Color(1.0, 0.66, 0.10), 0.38, 0.12)
	var bronze := _make_gold(Color(0.76, 0.48, 0.20), 0.46, 0.16)
	var dark_port := _make_matte("rock_cliff", Color(0.14, 0.12, 0.10), Vector3.ONE, 0.95)

	# Great Stepped Pyramid (12 crisp limestone tiers + capstone + causeway) centered at (780, 24, 0)
	var pyr := Node3D.new(); pyr.name = "GreatPyramid"; pyr.position = Vector3(780.0, 24.0, 0.0)
	_active_root.add_child(pyr)
	for tier in range(12):
		var sz := 132.0 - float(tier) * 10.6
		var h_t := 5.0
		var y_c := float(tier) * h_t + h_t * 0.5
		_add_mesh_part(pyr, _box_mesh(Vector3(sz, h_t, sz)), stone if (tier % 2 == 0) else stone_dark, Vector3(0.0, y_c, 0.0), Vector3.ZERO, tier < 5)
		if tier >= 3:
			_add_static_box_col(pyr, Vector3(0.0, y_c, 0.0), Vector3(sz, h_t, sz))
	_add_mesh_part(pyr, _flat_prism_mesh(6.8, 0.02, 8.6, 4), gold, Vector3(0.0, 64.0, 0.0), Vector3.ZERO, true)

	# Sculpted Sphinx guarding West face at (695, 24, 0): paws, chest, nemes headdress, dark portal
	var sphinx := Node3D.new(); sphinx.name = "Sphinx"; sphinx.position = Vector3(695.0, 24.0, 0.0)
	_active_root.add_child(sphinx)
	_add_mesh_part(sphinx, _box_mesh(Vector3(18.0, 3.0, 20.0)), stone_dark, Vector3(-1.0, 1.5, 0.0), Vector3.ZERO, true)
	for pz: float in [-7.2, 7.2]:
		_add_mesh_part(sphinx, _box_mesh(Vector3(18.0, 3.2, 4.4)), stone, Vector3(-11.0, 1.6, pz), Vector3.ZERO, true)
		_add_mesh_part(sphinx, _box_mesh(Vector3(4.5, 3.8, 5.2)), stone_dark, Vector3(-19.5, 1.9, pz))
	_add_mesh_part(sphinx, _box_mesh(Vector3(18.0, 11.5, 17.5)), stone, Vector3(0.0, 8.2, 0.0), Vector3.ZERO, true)
	_add_mesh_part(sphinx, _box_mesh(Vector3(9.5, 10.5, 11.0)), stone, Vector3(-6.2, 16.5, 0.0), Vector3.ZERO, true)
	_add_mesh_part(sphinx, _box_mesh(Vector3(4.2, 9.8, 17.5)), bronze, Vector3(-4.2, 16.0, 0.0))
	_add_mesh_part(sphinx, _box_mesh(Vector3(1.6, 1.6, 6.0)), gold, Vector3(-10.8, 19.6, 0.0))
	# Sculpted Sphinx brow, eyes & nose bridge + flanking temple braziers
	_add_mesh_part(sphinx, _box_mesh(Vector3(1.0, 2.8, 1.4)), stone_dark, Vector3(-11.2, 16.2, 0.0))
	for ez: float in [-2.6, 2.6]:
		_add_mesh_part(sphinx, _box_mesh(Vector3(0.8, 1.1, 1.8)), dark_port, Vector3(-11.0, 17.6, ez))
	_add_brazier(sphinx, Vector3(-16.5, 0.0, -5.2), 1.35)
	_add_brazier(sphinx, Vector3(-16.5, 0.0, 5.2), 1.35)
	_add_mesh_part(sphinx, _box_mesh(Vector3(3.2, 8.2, 7.2)), dark_port, Vector3(-8.2, 4.1, 0.0))
	_sphinx_door = _add_mesh_part(sphinx, _box_mesh(Vector3(1.6, 7.2, 5.4)), gold, Vector3(-9.4, 3.6, 0.0))
	_add_interact_box(sphinx, Vector3(-11.2, 3.0, 0.0), Vector3(3.6, 5.8, 6.4), "e_sphinx_door", ConfigManager.t("d_e_sphinx_door"))
	# Stone causeway + Bedouin excavation tents & market camp beside colonnade
	_add_mesh_part(_active_root, _box_mesh(Vector3(120.0, 0.5, 18.0)), stone_dark, Vector3(618.0, 23.6, 0.0))
	for ti: int in range(4):
		var tx := 565.0 + float(ti) * 24.0
		var tz := -32.0 if (ti % 2 == 0) else 32.0
		var ty := DesertMath.sample_desert_height(tx, tz)
		_add_bedouin_tent(_active_root, Vector3(tx, ty, tz), 0.0 if tz < 0 else 180.0, Color(0.86, 0.34, 0.18) if ti % 2 == 0 else Color(0.90, 0.72, 0.28))
		_add_crate(_active_root, Vector3(tx + 4.2, ty, tz), 1.0)
		_add_brazier(_active_root, Vector3(tx - 4.5, ty, tz + (3.2 if tz < 0 else -3.2)), 0.9)

	# 3 Crisp flat-faceted Square Granite Obelisks with bronze pedestals & sharp pyramidion tips
	var ob_pts: Array[Vector3] = [Vector3(640, 31, -145), Vector3(640, 31, 145), Vector3(560, 27, 0)]
	_obelisk_beams.clear()
	for i in range(3):
		var op := ob_pts[i]
		var ob := Node3D.new(); ob.position = op; _active_root.add_child(ob)
		_add_mesh_part(ob, _box_mesh(Vector3(7.0, 3.2, 7.0)), stone_dark, Vector3(0, 1.6, 0), Vector3.ZERO, true)
		_add_mesh_part(ob, _box_mesh(Vector3(5.6, 1.0, 5.6)), bronze, Vector3(0, 3.6, 0))
		_add_mesh_part(ob, _flat_prism_mesh(2.6, 1.45, 21.0, 4), stone, Vector3(0, 14.5, 0), Vector3.ZERO, true)
		_add_mesh_part(ob, _flat_prism_mesh(1.5, 0.02, 4.2, 4), gold, Vector3(0, 27.1, 0), Vector3.ZERO, true)
		_add_static_box_col(ob, Vector3(0, 11.0, 0), Vector3(5.2, 22.0, 5.2))
		_add_interact_box(ob, Vector3(0, 2.2, 0), Vector3(6.2, 4.6, 6.2), "e_obelisk_%d" % i, ConfigManager.t("d_e_obelisk") % (i + 1))
		_add_light_anchor(op + Vector3(0, 26.0, 0), Color(1.0, 0.82, 0.28), 3.4, 24.0)
		var b_start := op + Vector3(0, 25.0, 0)
		var b_end := Vector3(695.0, 39.0, 0.0)
		var diff := b_end - b_start
		var beam := _add_beam(_active_root, Vector3.ZERO, diff.length(), 0.7, 1.4, Color(1.0, 0.86, 0.28), 0.45)
		beam.global_position = (b_start + b_end) * 0.5
		beam.look_at_from_position((b_start + b_end) * 0.5, b_end, Vector3.UP)
		beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		beam.visible = _obelisk_aligned[i]
		_obelisk_beams.append(beam)

	# 12 Classical Temple Columns with square bases, capitals & cross lintels
	for ci in range(6):
		var cx := 580.0 + float(ci) * 18.0
		for cz: float in [-14.0, 14.0]:
			var cy := DesertMath.sample_desert_height(cx, cz)
			_add_mesh_part(_active_root, _box_mesh(Vector3(3.0, 1.4, 3.0)), stone_dark, Vector3(cx, cy + 0.7, cz))
			_add_mesh_part(_active_root, _cyl_mesh(0.9, 1.15, 11.5, 10), marble, Vector3(cx, cy + 7.1, cz), Vector3.ZERO, true)
			_add_mesh_part(_active_root, _box_mesh(Vector3(3.2, 1.2, 3.2)), stone_dark, Vector3(cx, cy + 13.4, cz))
	for cz: float in [-14.0, 14.0]:
		_add_mesh_part(_active_root, _box_mesh(Vector3(96.0, 1.5, 3.0)), stone_dark, Vector3(625.0, 38.4, cz))


func _build_props_mm() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 30202
	var bone_tfs: Array[Transform3D] = []
	for bi in range(18):
		var a := rng.randf() * TAU; var rr := rng.randf_range(120.0, 280.0)
		var px := 720.0 + cos(a) * rr; var pz := sin(a) * rr
		bone_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0.3)), Vector3(px, DesertMath.sample_desert_height(px, pz) + 0.3, pz)))
	_populate_mm(_active_root, "AncientBones", _cyl_mesh(0.18, 0.24, 3.2, 6), PbrMat.make_shared("weathered_bone", Color(0.92, 0.88, 0.78)), bone_tfs, 220.0, false)

	# 12 Excavation Amphoras in the dunes
	var amp_mat := PbrMat.make_shared("travertine", Color(0.84, 0.58, 0.32), Vector3.ONE, 0.74, 0.05)
	for di in range(12):
		var a := float(di) * TAU / 12.0
		var dx := 720.0 + cos(a) * 195.0; var dz := sin(a) * 175.0
		var dy := DesertMath.sample_desert_height(dx, dz)
		var am := _add_mesh_part(_active_root, _cyl_mesh(0.45, 0.75, 1.6, 8), amp_mat, Vector3(dx, dy + 0.65, dz), Vector3(16, 0, -10))
		_add_interact_box(_active_root, Vector3(dx, dy + 1.0, dz), Vector3(2.2, 2.4, 2.2), "e_dig_%d" % di, ConfigManager.t("d_e_dig"))
		am.name = "Amphora_%d" % di


func _build_interactives() -> void:
	_add_altar(Vector3(525.0, 19.0, 6.0), "desert_altar_chess", ConfigManager.t("d_alt_chess"), Color(0.98, 0.80, 0.22))
	_add_altar(Vector3(525.0, 19.0, 34.0), "desert_altar_mahjong", ConfigManager.t("d_alt_mahjong"), Color(0.98, 0.62, 0.24))
	_add_altar(Vector3(555.0, 19.0, 6.0), "desert_altar_sudoku", ConfigManager.t("d_alt_sudoku"), Color(0.92, 0.86, 0.42))
	_add_altar(Vector3(555.0, 19.0, 34.0), "desert_altar_corners", ConfigManager.t("d_alt_corners"), Color(0.88, 0.56, 0.22))


func _build_interior(root: Node3D) -> void:
	# Richly furnished 4-chamber Sun Tomb safely at Y = +8..+20m inside Great Pyramid volume!
	var w_mat := _make_matte("travertine", Color(0.82, 0.62, 0.34), Vector3(4, 2, 1), 0.92, true)
	var f_mat := _make_matte("travertine", Color(0.62, 0.46, 0.28), Vector3(6, 4, 1), 0.88)
	var carpet := _make_matte("carpet_rug", Color(0.74, 0.16, 0.14), Vector3(12, 2, 1), 0.94)
	var gold := _make_gold(Color(1.0, 0.68, 0.12), 0.34, 0.38)
	var amp_m := _make_matte("travertine", Color(0.78, 0.48, 0.24), Vector3.ONE, 0.88)
	var base := Vector3(776.0, 8.0, 0.0)
	var room := Node3D.new(); room.name = "SunTombHall"; room.position = base; root.add_child(room)
	_build_hollow_room(room, Vector3(96.0, 12.0, 28.0), 1.0, 0.0, 0.0, "none", w_mat, f_mat, w_mat, true)
	# Central royal carpet runner, carved colonnade pillars, 6 flame braziers, offering amphoras & wall reliefs
	_add_mesh_part(room, _box_mesh(Vector3(78.0, 0.08, 6.2)), carpet, Vector3(-2.0, 0.04, 0.0))
	for px: float in [-32.0, -14.0, 4.0, 22.0]:
		for pz: float in [-7.5, 7.5]:
			_add_mesh_part(room, _cyl_mesh(0.95, 1.15, 11.4, 10), w_mat, Vector3(px, 5.7, pz))
			_add_mesh_part(room, _box_mesh(Vector3(2.8, 0.8, 2.8)), gold, Vector3(px, 11.4, pz))
			_add_mesh_part(room, _box_mesh(Vector3(2.6, 0.7, 2.6)), gold, Vector3(px, 0.35, pz))
		_add_brazier(room, Vector3(px, 0.0, -5.2), 1.05)
		_add_brazier(room, Vector3(px, 0.0, 5.2), 1.05)
		_add_mesh_part(room, _box_mesh(Vector3(6.2, 4.4, 0.35)), gold, Vector3(px, 5.8, -13.6))
		_add_mesh_part(room, _box_mesh(Vector3(6.2, 4.4, 0.35)), gold, Vector3(px, 5.8, 13.6))
	for oi in range(8):
		var ox := -36.0 + float(oi) * 9.5
		var oz := -11.5 if oi % 2 == 0 else 11.5
		_add_mesh_part(room, _cyl_mesh(0.42, 0.70, 1.7, 8), amp_m, Vector3(ox, 0.85, oz))
	# Ornate Pharaoh Sarcophagus under 4-pillar golden canopy
	var s_pos := Vector3(36.0, 0.0, 0.0)
	_add_mesh_part(room, _box_mesh(Vector3(10.0, 0.8, 9.0)), f_mat, s_pos + Vector3(0, 0.4, 0))
	for cx: float in [-4.0, 4.0]:
		for cz: float in [-3.5, 3.5]:
			_add_mesh_part(room, _cyl_mesh(0.32, 0.38, 7.6, 8), gold, s_pos + Vector3(cx, 4.2, cz))
	_add_mesh_part(room, _box_mesh(Vector3(9.6, 0.65, 8.6)), gold, s_pos + Vector3(0, 8.2, 0))
	_add_mesh_part(room, _box_mesh(Vector3(4.2, 2.2, 2.4)), gold, s_pos + Vector3(0, 1.9, 0))
	_add_brazier(room, s_pos + Vector3(-5.6, 0.0, -3.5), 1.2)
	_add_brazier(room, s_pos + Vector3(-5.6, 0.0, 3.5), 1.2)
	# Occluder stops rendering outside dunes while inside Tomb
	var occ := OccluderInstance3D.new()
	var boc := BoxOccluder3D.new(); boc.size = Vector3(96.0, 12.0, 28.0)
	occ.occluder = boc; occ.position = Vector3(0, 6, 0); room.add_child(occ)

	_add_interact_box(room, Vector3(-26, 2.0, 0), Vector3(3.0, 3.0, 3.0), "e_tomb_timer", ConfigManager.t("d_e_tomb_timer"))
	_add_interact_box(room, s_pos + Vector3(0, 2.2, 0), Vector3(4.6, 3.4, 3.0), "e_sarcophagus", ConfigManager.t("d_e_sarc"))
	_add_interact_box(room, Vector3(-44, 2.0, 0), Vector3(3.0, 3.2, 3.0), "e_tomb_exit", ConfigManager.t("d_e_tomb_exit"))
	_add_light_anchor(base + Vector3(-26, 8, 0), Color(1.0, 0.72, 0.28), 4.6, 28.0)
	_add_light_anchor(base + Vector3(4, 8, 0), Color(1.0, 0.68, 0.24), 4.4, 28.0)
	_add_light_anchor(base + Vector3(36, 8, 0), Color(1.0, 0.82, 0.24), 5.6, 30.0)


func is_player_indoors(p: Vector3) -> bool:
	return _interior_built and p.x >= 728.0 and p.x <= 824.0 and absf(p.z) <= 14.5 and p.y >= 7.0 and p.y <= 21.0


func _hub_tick(delta: float) -> void:
	if _sand_active:
		_sand_timer -= delta
		if _sand_timer <= 0.0:
			_sand_active = false
			if _manager: _manager.toast_requested.emit(ConfigManager.t("d_e_timer_up"))


func handle_interact(prop_id: String, player: Node3D, quests) -> Dictionary:
	var base := super.handle_interact(prop_id, player, quests)
	if not base.is_empty(): return base
	if prop_id.begins_with("e_obelisk_"):
		var idx := int(prop_id.substr(10))
		if idx >= 0 and idx < 3:
			_obelisk_aligned[idx] = true
			if idx < _obelisk_beams.size():
				_obelisk_beams[idx].visible = true
			AudioSfx.play_powerup()
			var cnt := (1 if _obelisk_aligned[0] else 0) + (1 if _obelisk_aligned[1] else 0) + (1 if _obelisk_aligned[2] else 0)
			if cnt >= 3 and not _tomb_open:
				_tomb_open = true
				if is_instance_valid(_sphinx_door): _sphinx_door.visible = false
				AudioSfx.play_fanfare()
				return {"chips": 80, "toast": ConfigManager.t("d_e_ob_all")}
			return {"toast": ConfigManager.t("d_e_ob_one") % [idx + 1, cnt]}
	elif prop_id == "e_sphinx_door":
		if not _tomb_open:
			return {"toast": ConfigManager.t("d_e_door_lock")}
		_ensure_interior_built()
		player.global_position = Vector3(736.0, 9.2, 0.0)
		return {"toast": ConfigManager.t("d_e_tomb_in")}
	elif prop_id == "e_tomb_timer":
		_sand_active = true; _sand_timer = 45.0
		return {"toast": ConfigManager.t("d_e_timer_go")}
	elif prop_id == "e_tomb_exit":
		player.global_position = _tomb_exit_pos
		return {"toast": ConfigManager.t("d_e_tomb_out")}
	elif prop_id == "e_sarcophagus":
		if _seal_claimed:
			return {"toast": ConfigManager.t("d_e_sarc_done")}
		if claim_seal(quests):
			return {}
	elif prop_id.begins_with("e_dig_"):
		if _digs_done.has(prop_id):
			return {"toast": ConfigManager.t("d_e_dig_done")}
		_digs_done[prop_id] = true
		AudioSfx.play_coin()
		return {"chips": 35, "toast": ConfigManager.t("d_e_dig_ok")}
	return {}
