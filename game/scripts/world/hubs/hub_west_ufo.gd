extends DesertHubBase

## Hub 4 (West): Zone-777 UFO Crater & Mirage Station (Seal of Gravity)
## Crater low-gravity anomaly (handled in PlayerController!), 18 levitating shards, 5 energy cores,
## 3 radar dishes, lazy-built Zone-777 Bunker (Y=+6..+15m), and direct beam portal to AsteroidRealm!

var _cores_found: Dictionary = {}
var _core_nodes: Dictionary = {}
var _radars_ok: Array[bool] = [false, false, false]
var _radar_step: Array[int] = [0, 1, 2]
var _radar_target: Array[int] = [2, 3, 1]
var _radar_pivs: Array[Node3D] = []
var _radar_beams: Array[MeshInstance3D] = []
var _bouncer_pts: Array[Vector3] = []
var _bounce_cd: float = 0.0
var _drone_node: Node3D
var _drone_ang: float = 0.0
var _drone_caught: bool = false
var _radio_idx: int = 0
var _reactor_ready: bool = false
var _bunker_exit_pos := Vector3(-865.0, 12.2, 35.0)


func _build_proxy() -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_proxy_cyl(st, Vector3(-815, 22, -10), 23.0, 23.0, 5.5, Color(0.72, 0.78, 0.84), 12)
	_add_proxy_cyl(st, Vector3(-815, 28, -10), 7.5, 11.0, 5.0, Color(0.24, 0.96, 0.56), 10)
	for rp: Vector3 in [Vector3(-790, 42, -145), Vector3(-790, 42, 145), Vector3(-935, 43, 0)]:
		_add_proxy_cyl(st, rp, 8.0, 2.0, 16.0, Color(0.82, 0.84, 0.90), 8)
	_commit_proxy(st)


func _build_architecture() -> void:
	var steel := _make_matte("steel_clean", Color(0.76, 0.78, 0.82), Vector3(2, 2, 1), 0.42)
	var carbon := _make_matte("iron_wrought", Color(0.22, 0.24, 0.26), Vector3(2, 2, 1), 0.62)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.24, 0.98, 0.56); glow.emission_enabled = true
	glow.emission = Color(0.24, 0.98, 0.56); glow.emission_energy_multiplier = 3.0

	# Multi-ring Metallic UFO Disc tilted inside dark scorched crater + rim lights + landing legs
	var ufo := Node3D.new(); ufo.name = "CrashedUFO"; ufo.position = Vector3(-815.0, 16.5, -10.0); ufo.rotation_degrees = Vector3(12, 0, -14)
	_active_root.add_child(ufo)
	_add_mesh_part(ufo, _cyl_mesh(15.0, 24.0, 4.2, 24), steel, Vector3(0, 0.8, 0), Vector3.ZERO, true)
	_add_mesh_part(ufo, _cyl_mesh(24.0, 12.0, 3.2, 24), carbon, Vector3(0, -2.2, 0))
	_add_mesh_part(ufo, _torus_mesh(21.5, 24.2, 24, 8), glow, Vector3(0, -0.4, 0))
	_add_mesh_part(ufo, _cyl_mesh(6.8, 11.8, 5.2, 20), glow, Vector3(0, 4.6, 0))
	_add_static_box_col(ufo, Vector3(0, 0, 0), Vector3(40, 6.5, 40))
	_add_beam(_active_root, Vector3(-815.0, 16.5, -10.0), 190.0, 4.2, 11.0, Color(0.20, 0.98, 0.54), 0.38)
	_add_light_anchor(Vector3(-815.0, 22.0, -10.0), Color(0.20, 0.98, 0.56), 5.2, 42.0)

	# 3 Rotatable Parabolic Radio Telescopes aligning beams onto crashed UFO!
	var r_pts: Array[Vector3] = [Vector3(-790, 32, -145), Vector3(-790, 32, 145), Vector3(-935, 33, 0)]
	_radar_beams.clear(); _radar_pivs.clear()
	for i in range(3):
		var rp := r_pts[i]
		var rd := Node3D.new(); rd.position = rp; _active_root.add_child(rd)
		_add_mesh_part(rd, _cyl_mesh(2.8, 4.2, 4.0, 8), carbon, Vector3(0, 2.0, 0))
		_add_mesh_part(rd, _cyl_mesh(1.3, 2.2, 12.0, 10), steel, Vector3(0, 8.5, 0), Vector3.ZERO, true)
		var rpiv := Node3D.new(); rpiv.position = Vector3(0, 14.5, 0); rd.add_child(rpiv)
		_add_mesh_part(rpiv, _cyl_mesh(10.5, 1.4, 4.0, 16), steel, Vector3.ZERO, Vector3(32, 0, 0))
		_add_mesh_part(rpiv, _cyl_mesh(0.25, 0.45, 7.5, 6), carbon, Vector3(0, 3.3, 3.8), Vector3(32, 0, 0))
		_add_mesh_part(rpiv, _box_mesh(Vector3(1.2, 1.2, 1.2)), glow, Vector3(0, 6.3, 5.8))
		var b_len := rp.distance_to(Vector3(-815.0, 20.0, -10.0))
		var beam := _add_beam(rpiv, Vector3.ZERO, b_len, 0.52, 1.15, Color(1.0, 0.68, 0.16), 0.42)
		beam.position = Vector3(0.0, 0.0, -b_len * 0.5); beam.rotation_degrees = Vector3(90, 0, 0)
		_radar_pivs.append(rpiv); _radar_beams.append(beam)
		_apply_radar_orient(i)
		_add_static_box_col(rd, Vector3(0, 5.5, 0), Vector3(4.5, 11.0, 4.5))
		_add_interact_box(rd, Vector3(0, 2.4, 0), Vector3(5.6, 4.4, 5.6), "w_radar_%d" % i, ConfigManager.t("d_w_radar_prompt") % (i + 1))

	# 4 Gravity Bounce Pads launching player high toward levitating rock shards + flying Courier Drone!
	_bouncer_pts.clear()
	for bi in range(4):
		var ba := float(bi) * TAU / 4.0 + PI * 0.25
		var bp := Vector3(-790.0 + cos(ba) * 44.0, 10.6, sin(ba) * 44.0)
		_add_mesh_part(_active_root, _cyl_mesh(3.2, 3.6, 0.55, 14), carbon, bp)
		_add_mesh_part(_active_root, _torus_mesh(2.4, 2.9, 16, 6), glow, bp + Vector3(0, 0.35, 0))
		_bouncer_pts.append(bp)
	_drone_node = Node3D.new(); _drone_node.name = "CourierDrone"; _active_root.add_child(_drone_node)
	_add_mesh_part(_drone_node, _box_mesh(Vector3(1.8, 0.65, 1.8)), steel, Vector3.ZERO)
	_add_mesh_part(_drone_node, _torus_mesh(1.15, 1.38, 12, 5), glow, Vector3.ZERO)
	_add_lamp_orb(_drone_node, Vector3(0, 0.65, 0), Color(0.24, 0.98, 0.64), 0.35, 3.4)

	# 18 Levitating Crater Rock Shards spiraling above the bowl for low-gravity parkour
	var b_mat := _make_matte("rock_cliff", Color(0.32, 0.28, 0.25), Vector3(0.5, 0.5, 0.5), 0.94, true)
	var core_mat := PbrMat.make_shared("crystal_gem", Color(0.24, 0.98, 0.66), Vector3.ONE, 0.14, 0.25)
	for si in range(18):
		var a := float(si) * TAU / 10.0
		var rr := 58.0 + float(si % 3) * 14.0
		var sy := 15.0 + float(si) * 2.1
		var sp := Vector3(-790.0 + cos(a) * rr, sy, sin(a) * rr)
		var sh := _add_mesh_part(_active_root, _box_mesh(Vector3(7.5, 1.8, 7.5)), b_mat, sp)
		_add_static_box_col(_active_root, sp, Vector3(7.5, 1.8, 7.5))
		_anim_nodes.append({"node": sh, "kind": "bob", "base_y": sy, "amp": 0.4, "spd": 1.4, "ph": float(si)})
		if si in [3, 6, 9, 13, 17]:
			var c_idx := [3, 6, 9, 13, 17].find(si)
			_core_nodes["w_core_%d" % c_idx] = _add_mesh_part(_active_root, _cyl_mesh(0.2, 0.9, 2.2, 6), core_mat, sp + Vector3(0, 2.2, 0))
			_add_interact_box(_active_root, sp + Vector3(0, 2.2, 0), Vector3(2.8, 3.0, 2.8), "w_core_%d" % c_idx, ConfigManager.t("d_w_core") % (c_idx + 1))

	# Enterable Bunker entrance airlock + expanded Crater Rim Research Camp
	var hatch := Node3D.new(); hatch.name = "BunkerAirlock"; hatch.position = Vector3(-888.0, 12.2, 35.0); _active_root.add_child(hatch)
	_build_hollow_room(hatch, Vector3(8.0, 5.2, 8.0), 0.5, 3.0, 3.2, "+x", steel, carbon, steel, true)
	_add_lamp_orb(hatch, Vector3(3.8, 4.1, 0.0), Color(0.24, 0.96, 0.56), 0.28, 3.2)
	_add_interact_box(_active_root, Vector3(-883.0, 13.0, 35.0), Vector3(3.6, 4.0, 4.8), "w_bunker_in", ConfigManager.t("d_w_bunker_in"))
	# Research camp trailer, solar array, caution beacons & crates along crater rim
	var camp_y := DesertMath.sample_desert_height(-695.0, 78.0)
	var camp := Node3D.new(); camp.name = "Zone777Camp"; camp.position = Vector3(-695.0, camp_y, 78.0); _active_root.add_child(camp)
	_build_hollow_room(camp, Vector3(11.0, 4.4, 6.2), 0.35, 2.6, 3.0, "-x", steel, carbon, steel, true)
	_add_mesh_part(camp, _box_mesh(Vector3(4.2, 0.14, 2.4)), _make_matte("denim_fabric", Color(0.14, 0.26, 0.44), Vector3.ONE, 0.38), Vector3(0.0, 5.2, 0.0), Vector3(22, 0, 0))
	_add_crate(camp, Vector3(2.8, 0.0, -1.5), 1.0, carbon)
	_add_lamp_orb(camp, Vector3(-3.0, 3.6, 0.0), Color(0.24, 0.94, 0.88), 0.26, 3.0)
	for bi in range(4):
		var ba := float(bi) * TAU / 4.0
		var bp := Vector3(-790.0 + cos(ba) * 145.0, 32.0, sin(ba) * 145.0)
		_add_mesh_part(_active_root, _cyl_mesh(0.18, 0.26, 4.5, 6), carbon, bp + Vector3(0, 2.25, 0))
		_add_lamp_orb(_active_root, bp + Vector3(0, 4.7, 0), Color(1.0, 0.48, 0.10), 0.32, 3.4)
	# Batch static UFO, airlock, camp, and radar pedestals + solid occluders
	DesertHubBase.batch_static_meshes(ufo)
	DesertHubBase._add_box_occluder(ufo, Vector3(26.0, 3.8, 26.0), Vector3(0.0, 0.2, 0.0))
	DesertHubBase.batch_static_meshes(hatch)
	DesertHubBase.batch_static_meshes(camp)
	DesertHubBase._add_box_occluder(camp, Vector3(10.5, 4.0, 0.35), Vector3(0.0, 2.0, -2.95))
	DesertHubBase._add_box_occluder(camp, Vector3(0.35, 4.0, 5.8), Vector3(5.35, 2.0, 0.0))
	var skip_w: Array = [ufo, hatch, camp, _drone_node]
	for rp in _radar_pivs:
		skip_w.append(rp)
	for cn in _core_nodes.values():
		skip_w.append(cn)
	for an: Dictionary in _anim_nodes:
		skip_w.append(an["node"])
	DesertHubBase.batch_static_meshes(_active_root, skip_w)


func _build_interactives() -> void:
	_add_interact_box(_active_root, Vector3(-786.0, 13.5, -10.0), Vector3(4.5, 4.5, 4.5), "w_ufo_reactor", ConfigManager.t("d_w_reactor"))
	_add_altar(Vector3(-500.0, 22.0, 35.0), "desert_altar_asteroids", ConfigManager.t("d_alt_asteroids"), Color(0.24, 0.96, 0.56))
	_add_altar(Vector3(-500.0, 22.0, 55.0), "desert_altar_arcade", ConfigManager.t("d_alt_arcade"), Color(0.28, 0.90, 1.0))


func _build_interior(root: Node3D) -> void:
	# Richly furnished Zone-777 underground research bunker at Y = +7..+16m
	var base := Vector3(-920.0, 7.0, 35.0)
	var steel := _make_matte("steel_brushed", Color(0.68, 0.72, 0.76), Vector3(2, 2, 1), 0.56)
	var dark_m := _make_matte("iron_wrought", Color(0.20, 0.22, 0.25), Vector3(2, 2, 1), 0.62)
	var glow_g := StandardMaterial3D.new(); glow_g.albedo_color = Color(0.24, 0.98, 0.58, 0.52)
	glow_g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; glow_g.emission_enabled = true
	glow_g.emission = Color(0.24, 0.98, 0.58); glow_g.emission_energy_multiplier = 2.6
	var scr_c := StandardMaterial3D.new(); scr_c.albedo_color = Color(0.18, 0.88, 1.0)
	scr_c.emission_enabled = true; scr_c.emission = Color(0.18, 0.88, 1.0); scr_c.emission_energy_multiplier = 2.0
	var room := Node3D.new(); room.name = "Zone777Bunker"; room.position = base; root.add_child(room)
	_build_hollow_room(room, Vector3(46.0, 9.0, 22.0), 0.8, 0.0, 0.0, "none", steel, dark_m, steel, true)
	# Overhead fluorescent light bars, 4 server racks, lab benches & central alien specimen tube!
	for lx: float in [-14.0, 0.0, 14.0]:
		_add_mesh_part(room, _box_mesh(Vector3(6.0, 0.22, 0.85)), scr_c, Vector3(lx, 8.6, 0.0))
	for si in range(4):
		var sx := -14.0 + float(si) * 9.0
		_add_mesh_part(room, _box_mesh(Vector3(2.4, 4.2, 1.4)), dark_m, Vector3(sx, 2.1, -9.2))
		_add_mesh_part(room, _box_mesh(Vector3(1.8, 1.1, 0.14)), scr_c, Vector3(sx, 2.8, -8.42))
	_add_mesh_part(room, _cyl_mesh(2.6, 2.8, 0.7, 14), dark_m, Vector3(0.0, 0.35, 0.0))
	_add_mesh_part(room, _cyl_mesh(2.1, 2.1, 6.2, 14), glow_g, Vector3(0.0, 3.8, 0.0))
	var core_sp := _add_mesh_part(room, _flat_prism_mesh(0.95, 0.15, 2.8, 6), scr_c, Vector3(0.0, 3.8, 0.0))
	_anim_nodes.append({"node": core_sp, "kind": "spin", "spd": 1.25})
	_add_mesh_part(room, _cyl_mesh(2.6, 2.6, 0.8, 14), dark_m, Vector3(0.0, 7.2, 0.0))
	for px: float in [-6.5, 6.5]:
		_add_mesh_part(room, _box_mesh(Vector3(4.5, 1.1, 1.6)), steel, Vector3(px, 0.55, 7.8))
		_add_mesh_part(room, _box_mesh(Vector3(2.8, 0.12, 0.75)), scr_c, Vector3(px, 1.16, 7.6))
	_add_crate(room, Vector3(18.0, 0.0, 7.0), 1.2, dark_m)
	_add_crate(room, Vector3(19.6, 0.0, 6.8), 0.9, steel)
	var occ := OccluderInstance3D.new(); var boc := BoxOccluder3D.new(); boc.size = Vector3(46, 9, 22); occ.occluder = boc; occ.position = Vector3(0, 4.5, 0); room.add_child(occ)
	_add_interact_box(room, Vector3(0, 2.0, 4.0), Vector3(3.2, 3.0, 3.2), "w_radio_lore", ConfigManager.t("d_w_radio"))
	_add_interact_box(room, Vector3(16, 2.0, 0), Vector3(3.0, 3.0, 3.0), "w_bunker_out", ConfigManager.t("d_w_bunker_exit"))
	_add_altar(base + Vector3(-12, 0.1, -5), "desert_altar_python3d", ConfigManager.t("d_alt_python3d"), Color(0.24, 0.96, 0.56))
	_add_altar(base + Vector3(-12, 0.1, 5), "desert_altar_codelock", ConfigManager.t("d_alt_codelock"), Color(0.96, 0.82, 0.25))
	_add_light_anchor(base + Vector3(0, 6.5, 0), Color(0.24, 0.96, 0.62), 4.8, 28.0)


func is_player_indoors(p: Vector3) -> bool:
	var in_airlock := absf(p.x + 888.0) <= 3.8 and absf(p.z - 35.0) <= 3.8 and p.y >= 11.8 and p.y <= 17.5
	var in_camp := absf(p.x + 695.0) <= 5.2 and absf(p.z - 78.0) <= 3.0 and p.y >= 10.0 and p.y <= 42.0
	var in_bunker := _interior_built and absf(p.x + 920.0) <= 23.0 and absf(p.z - 35.0) <= 11.5 and p.y >= 6.0 and p.y <= 16.5
	return in_airlock or in_camp or in_bunker


func _apply_radar_orient(i: int) -> void:
	var r_pts: Array[Vector3] = [Vector3(-790, 32, -145), Vector3(-790, 32, 145), Vector3(-935, 33, 0)]
	var aim := Vector3(-815.0, 20.0, -10.0) - (r_pts[i] + Vector3(0, 14.5, 0))
	var t_yaw := atan2(-aim.x, -aim.z)
	_radar_pivs[i].rotation.y = t_yaw + float(_radar_step[i] - _radar_target[i]) * (PI * 0.5)
	_radars_ok[i] = (_radar_step[i] == _radar_target[i])
	var bm := _radar_beams[i].material_override as ShaderMaterial
	if bm:
		bm.set_shader_parameter("beam_color", Color(0.24, 0.98, 0.72) if _radars_ok[i] else Color(1.0, 0.62, 0.16))


func _hub_tick(delta: float) -> void:
	if _bounce_cd > 0.0:
		_bounce_cd = maxf(0.0, _bounce_cd - delta)
	var pl: Node3D = _manager._player if _manager else null
	if pl and _bounce_cd <= 0.0:
		for bp: Vector3 in _bouncer_pts:
			if Vector2(pl.global_position.x - bp.x, pl.global_position.z - bp.z).length() < 3.4 and absf(pl.global_position.y - bp.y) < 2.2:
				_bounce_cd = 0.65
				pl.grant_air_impulse(Vector3(0.0, 20.5, 0.0))
				AudioSfx.play_boost_whoosh()
				break
	if is_instance_valid(_drone_node) and not _drone_caught:
		_drone_ang += delta * 0.85
		var dp := Vector3(-790.0 + cos(_drone_ang) * 52.0, 16.5 + sin(_drone_ang * 2.3) * 3.8, sin(_drone_ang) * 52.0)
		_drone_node.global_position = dp
		_drone_node.rotation.y = -_drone_ang
		if pl and pl.global_position.distance_to(dp) < 4.5:
			_drone_caught = true; _drone_node.visible = false
			AudioSfx.play_fanfare()
			if _manager:
				_manager.chips_awarded.emit(120)
				_manager.toast_requested.emit(ConfigManager.t("d_w_drone_ok"))


func _capture_state() -> void:
	_state = {
		"cores_found": _cores_found.duplicate(true),
		"radar_step": _radar_step.duplicate(),
		"drone_caught": _drone_caught,
		"reactor_ready": _reactor_ready,
	}


func _restore_state() -> void:
	if _state.has("cores_found") and _state["cores_found"] is Dictionary:
		_cores_found = (_state["cores_found"] as Dictionary).duplicate(true)
		for ck: String in _cores_found.keys():
			if _core_nodes.has(ck) and is_instance_valid(_core_nodes[ck]):
				(_core_nodes[ck] as Node3D).visible = false
	if _state.has("radar_step") and _state["radar_step"] is Array:
		var ra: Array = _state["radar_step"]
		for i in range(mini(3, ra.size())):
			_radar_step[i] = int(ra[i])
			if i < _radar_pivs.size() and is_instance_valid(_radar_pivs[i]):
				_apply_radar_orient(i)
	_drone_caught = bool(_state.get("drone_caught", _drone_caught))
	if _drone_caught and is_instance_valid(_drone_node):
		_drone_node.visible = false
	_reactor_ready = bool(_state.get("reactor_ready", _reactor_ready))


func handle_interact(prop_id: String, player: Node3D, quests) -> Dictionary:
	var base := super.handle_interact(prop_id, player, quests)
	if not base.is_empty(): return base
	if prop_id.begins_with("w_core_"):
		_cores_found[prop_id] = true
		if _core_nodes.has(prop_id) and is_instance_valid(_core_nodes[prop_id]):
			(_core_nodes[prop_id] as Node3D).visible = false
		AudioSfx.play_coin()
		return {"chips": 60, "toast": ConfigManager.t("d_w_core_ok") % _cores_found.size()}
	elif prop_id.begins_with("w_radar_"):
		var idx := int(prop_id.substr(8))
		if idx >= 0 and idx < 3:
			_radar_step[idx] = (_radar_step[idx] + 1) % 4
			_apply_radar_orient(idx)
			AudioSfx.play_ui_click()
			var cnt := (1 if _radars_ok[0] else 0) + (1 if _radars_ok[1] else 0) + (1 if _radars_ok[2] else 0)
			if cnt >= 3 and _cores_found.size() >= 5: _reactor_ready = true
			return {"toast": ConfigManager.t("d_w_radar_status") % [idx + 1, ConfigManager.t("d_w_radar_locked") if _radars_ok[idx] else ConfigManager.t("d_w_radar_turn"), cnt]}
	elif prop_id == "w_ufo_reactor":
		var rc := (1 if _radars_ok[0] else 0) + (1 if _radars_ok[1] else 0) + (1 if _radars_ok[2] else 0)
		if not _seal_claimed:
			if _cores_found.size() < 5 or rc < 3:
				return {"toast": ConfigManager.t("d_w_reactor_need") % [_cores_found.size(), rc]}
			claim_seal(quests)
			return {"enter_asteroid": true}
		return {"enter_asteroid": true, "toast": ConfigManager.t("d_w_beam_go")}
	elif prop_id == "w_bunker_in":
		_ensure_interior_built()
		player.global_position = Vector3(-906.0, 8.2, 35.0)
		return {"toast": ConfigManager.t("d_w_bunker_entered")}
	elif prop_id == "w_bunker_out":
		player.global_position = _bunker_exit_pos
		return {"toast": ConfigManager.t("d_w_bunker_out")}
	elif prop_id == "w_radio_lore":
		if _manager:
			var unfound: Array[String] = []
			for hid: String in DesertMath.HUB_IDS:
				var h = _manager.get_hub(hid)
				if h and not h.is_seal_claimed():
					unfound.append(ConfigManager.t(str(h.spec["name_key"]), str(h.spec["name_fb"])))
			if unfound.is_empty():
				return {"toast": ConfigManager.t("d_w_radio_all")}
			var hint := unfound[_radio_idx % unfound.size()]
			_radio_idx += 1
			AudioSfx.play_tone(780.0, 0.14, "square", 920.0, 0.12)
			return {"toast": ConfigManager.t("d_w_radio_scan") % [8 - unfound.size(), hint]}
		return {"toast": ConfigManager.t("d_w_lore")}
	return {}
