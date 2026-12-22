extends DesertHubBase

## Hub 3 (North): Red Mesa Canyon & "Golden Pickaxe" Mine (Seal of Earth)
## Ghost town saloon target range, gold panning, 4 ziplines, 3 repair parts -> Minecart ride into Crystal Grotto (Y=+20..+38m).

var _parts_found: Dictionary = {}
var _targets_hit: Dictionary = {}
var _cart_riding: bool = false
var _cart_t: float = 0.0
var _cart_node: Node3D
var _cart_rider: Node3D
var _grotto_exit_pos := Vector3(132.0, 38.6, -812.0)


func _build_proxy() -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_proxy_box(st, Vector3(-135, 36, -730), Vector3(110, 28, 95), Color(0.84, 0.42, 0.25))
	_add_proxy_box(st, Vector3(135, 38, -730), Vector3(120, 32, 100), Color(0.82, 0.40, 0.24))
	_add_proxy_box(st, Vector3(0, 44, -730), Vector3(170, 5, 10), Color(0.58, 0.36, 0.20))
	_add_proxy_cyl(st, Vector3(-48, 28, -540), 4.0, 4.5, 18.0, Color(0.62, 0.40, 0.22), 6)
	_commit_proxy(st)


func _build_architecture() -> void:
	var red_rock := PbrMat.make_shared("rock_cliff", Color(0.68, 0.30, 0.18), Vector3(0.18, 0.18, 0.18), 0.92, 0.0, true, 1.2)
	var wood := PbrMat.make_shared("wood_planks_dirt", Color(0.68, 0.48, 0.32), Vector3(2, 2, 1), 0.88, 0.0)
	var wood_dark := PbrMat.make_shared("oak_wood", Color(0.46, 0.32, 0.20), Vector3(2, 2, 1), 0.90, 0.0)
	var rust := PbrMat.make_shared("rusted_iron", Color(0.76, 0.58, 0.48), Vector3(2, 2, 1), 0.62, 0.72)
	var warm_win := StandardMaterial3D.new()
	warm_win.albedo_color = Color(1.0, 0.80, 0.38); warm_win.emission_enabled = true
	warm_win.emission = Color(1.0, 0.72, 0.28); warm_win.emission_energy_multiplier = 2.0

	# Multi-part Western Saloon & Porch + Water Tower at (-10, 18.5, -540)
	var saloon := Node3D.new(); saloon.position = Vector3(-10.0, 18.5, -540.0); _active_root.add_child(saloon)
	_add_mesh_part(saloon, _box_mesh(Vector3(16.0, 8.2, 10.0)), wood, Vector3(0, 4.1, 0), Vector3.ZERO, true)
	_add_static_box_col(saloon, Vector3(0, 4.1, 0), Vector3(16.0, 8.2, 10.0))
	# Western false-front facade & pitched awning porch
	_add_mesh_part(saloon, _box_mesh(Vector3(16.4, 2.8, 1.0)), wood_dark, Vector3(0, 9.4, 4.8))
	_add_mesh_part(saloon, _box_mesh(Vector3(18.0, 0.5, 4.5)), wood_dark, Vector3(0, 0.25, 7.0))
	_add_mesh_part(saloon, _box_mesh(Vector3(18.0, 0.4, 4.8)), wood_dark, Vector3(0, 4.1, 7.0), Vector3(12, 0, 0))
	for px: float in [-7.8, -2.6, 2.6, 7.8]:
		_add_mesh_part(saloon, _box_mesh(Vector3(0.45, 4.0, 0.45)), wood_dark, Vector3(px, 2.1, 9.0))
	for wx: float in [-5.2, 0.0, 5.2]:
		_add_mesh_part(saloon, _box_mesh(Vector3(2.2, 2.0, 0.2)), warm_win, Vector3(wx, 6.2, 5.05))
		_add_mesh_part(saloon, _box_mesh(Vector3(1.8, 1.8, 0.2)), warm_win, Vector3(wx, 2.4, 5.05))
	# Timber Water Tower beside Saloon
	var wt := Node3D.new(); wt.position = Vector3(-48.0, 18.5, -536.0); _active_root.add_child(wt)
	for lx: float in [-2.2, 2.2]:
		for lz: float in [-2.2, 2.2]:
			_add_mesh_part(wt, _box_mesh(Vector3(0.55, 11.0, 0.55)), wood_dark, Vector3(lx, 5.5, lz))
	_add_mesh_part(wt, _cyl_mesh(3.6, 3.6, 5.8, 12), wood, Vector3(0, 13.8, 0), Vector3.ZERO, true)
	_add_mesh_part(wt, _cyl_mesh(0.2, 4.2, 2.8, 12), rust, Vector3(0, 18.0, 0))
	_add_light_anchor(Vector3(-10, 23, -532), Color(1.0, 0.66, 0.28), 3.8, 28.0)

	# Towering Wooden X-Truss Trestle Bridge joining West & East mesas at Y=44
	var bridge := Node3D.new(); bridge.position = Vector3(0, 44.0, -730.0); _active_root.add_child(bridge)
	_add_mesh_part(bridge, _box_mesh(Vector3(210, 1.6, 9.2)), wood, Vector3(0, 0, 0), Vector3.ZERO, true)
	_add_static_box_col(bridge, Vector3(0, 0, 0), Vector3(210, 1.6, 9.2))
	for gz: float in [-4.4, 4.4]:
		_add_mesh_part(bridge, _box_mesh(Vector3(210, 1.2, 0.35)), wood_dark, Vector3(0, 1.4, gz))
	for px: float in [-66.0, -33.0, 0.0, 33.0, 66.0]:
		for pz: float in [-3.4, 3.4]:
			_add_mesh_part(bridge, _box_mesh(Vector3(1.5, 36.0, 1.5)), wood_dark, Vector3(px, -18.0, pz), Vector3.ZERO, true)
		for hy: float in [-8.0, -18.0, -28.0]:
			_add_mesh_part(bridge, _box_mesh(Vector3(1.2, 0.9, 8.2)), wood, Vector3(px, hy, 0))
			_add_mesh_part(bridge, _box_mesh(Vector3(0.6, 12.0, 0.6)), wood, Vector3(px, hy + 4.5, 0), Vector3(34, 0, 0))
			_add_mesh_part(bridge, _box_mesh(Vector3(0.6, 12.0, 0.6)), wood, Vector3(px, hy + 4.5, 0), Vector3(-34, 0, 0))
	for rz: float in [-1.8, 1.8]:
		_add_mesh_part(bridge, _box_mesh(Vector3(210, 0.35, 0.35)), rust, Vector3(0, 1.0, rz))

	# Mine Depot & cart at (145, 38, -820)
	var depot := Node3D.new(); depot.position = Vector3(145.0, 38.0, -820.0); _active_root.add_child(depot)
	_add_mesh_part(depot, _box_mesh(Vector3(14, 6.5, 12)), wood, Vector3(0, 3.25, 0))
	_add_mesh_part(depot, _box_mesh(Vector3(15.5, 1.2, 13.5)), red_rock, Vector3(0, 7.0, 0))
	_cart_node = _add_mesh_part(_active_root, _box_mesh(Vector3(2.6, 1.8, 3.8)), rust, Vector3(135.0, 39.2, -820.0))


func _build_props_mm() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 30303
	var r_tfs: Array[Transform3D] = []
	for i in range(42):
		var a := rng.randf_range(-PI * 0.72, -PI * 0.28)
		var rr := rng.randf_range(360.0, 1080.0)
		var rx := cos(a) * rr; var rz := sin(a) * rr
		var sc := rng.randf_range(2.2, 6.0)
		r_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3(sc, sc * 1.3, sc)), Vector3(rx, DesertMath.sample_desert_height(rx, rz) - 0.8, rz)))
	_populate_mm(_active_root, "RedMesaRocks", _box_mesh(Vector3(2.5, 2.5, 2.5)), PbrMat.make_shared("rock_cliff", Color(0.86, 0.42, 0.26), Vector3(0.5, 0.5, 0.5), 0.92, 0.0, true), r_tfs, 400.0, false)


func _build_interactives() -> void:
	# 6 Saloon target bottles
	var bottle_mat := PbrMat.make_shared("crystal_gem", Color(0.32, 0.90, 0.36), Vector3.ONE, 0.16, 0.10)
	for ti in range(6):
		var tp := Vector3(-16.0 + float(ti) * 2.4, 20.5, -533.0)
		_add_mesh_part(_active_root, _cyl_mesh(0.18, 0.28, 0.85, 8), bottle_mat, tp)
		_add_interact_box(_active_root, tp, Vector3(1.1, 1.8, 1.1), "n_target_%d" % ti, ConfigManager.t("d_n_target") % (ti + 1))

	# Gold panning trough
	_add_mesh_part(_active_root, _box_mesh(Vector3(4.0, 1.0, 1.8)), PbrMat.make_shared("wood_planks_dirt"), Vector3(-48.0, 19.0, -540.0))
	_add_interact_box(_active_root, Vector3(-48.0, 19.8, -540.0), Vector3(4.4, 2.4, 2.4), "n_gold_pan", ConfigManager.t("d_n_gold_pan"))

	# 4 Canyon Ziplines & 3 Minecart Repair Parts
	_add_interact_box(_active_root, Vector3(-35.0, 19.8, -565.0), Vector3(2.8, 3.0, 2.8), "n_zip_w", ConfigManager.t("d_n_zip_w"))
	_add_interact_box(_active_root, Vector3(20.0, 19.8, -565.0), Vector3(2.8, 3.0, 2.8), "n_zip_e", ConfigManager.t("d_n_zip_e"))
	var parts := [["n_part_lever", Vector3(-135, 49.2, -730), ConfigManager.t("d_n_part_lever")], ["n_part_gear", Vector3(135, 53.2, -730), ConfigManager.t("d_n_part_gear")], ["n_part_key", Vector3(0, 45.2, -730), ConfigManager.t("d_n_part_key")]]
	var gold := PbrMat.make_shared("gold_polished", Color(1, 0.84, 0.25), Vector3.ONE, 0.22, 0.94)
	for pr: Array in parts:
		_add_mesh_part(_active_root, _box_mesh(Vector3(1.2, 1.2, 1.2)), gold, pr[1] as Vector3)
		_add_interact_box(_active_root, pr[1] as Vector3, Vector3(2.6, 2.6, 2.6), str(pr[0]), ConfigManager.t("d_n_pick_part") % str(pr[2]))

	_add_interact_box(_active_root, Vector3(135.0, 39.8, -820.0), Vector3(3.8, 3.4, 4.2), "n_minecart_go", ConfigManager.t("d_n_cart_prompt"))
	_add_altar(Vector3(-25.0, 18.5, -525.0), "desert_altar_minesweeper", ConfigManager.t("d_alt_minesweeper"), Color(0.92, 0.34, 0.20))
	_add_altar(Vector3(-12.0, 18.5, -525.0), "desert_altar_pipes", ConfigManager.t("d_alt_pipes"), Color(0.98, 0.62, 0.22))
	_add_altar(Vector3(1.0, 18.5, -525.0), "desert_altar_sokoban", ConfigManager.t("d_alt_sokoban"), Color(0.84, 0.48, 0.28))


func _build_interior(root: Node3D) -> void:
	# Crystal Grotto safely inside East Mesa volume (Y = +22..+36m)
	var base := Vector3(145.0, 24.0, -760.0)
	var rock := PbrMat.make_shared("rock_cliff", Color(0.65, 0.34, 0.26), Vector3(2, 2, 1), 0.90, 0.0, true)
	var crys := PbrMat.make_shared("crystal_gem", Color(0.32, 0.94, 0.98), Vector3.ONE, 0.14, 0.15)
	_add_mesh_part(root, _box_mesh(Vector3(44, 0.8, 44)), rock, base)
	_add_static_box_col(root, base, Vector3(44, 0.8, 44))
	_add_mesh_part(root, _box_mesh(Vector3(44, 14, 44)), rock, base + Vector3(0, 14, 0))
	var occ := OccluderInstance3D.new(); var boc := BoxOccluder3D.new(); boc.size = Vector3(44, 14, 44); occ.occluder = boc; occ.position = base + Vector3(0, 7, 0); root.add_child(occ)
	for i in range(6):
		var a := float(i) * TAU / 6.0
		_add_mesh_part(root, _cyl_mesh(0.2, 1.4, 7.5, 6), crys, base + Vector3(cos(a) * 14.0, 3.8, sin(a) * 14.0), Vector3(10, 0, -8))
	_add_mesh_part(root, _cyl_mesh(0.3, 1.8, 5.2, 6), PbrMat.make_shared("gold_polished"), base + Vector3(0, 3.0, 0))
	_add_interact_box(root, base + Vector3(0, 2.5, 0), Vector3(4.0, 4.0, 4.0), "n_grotto_seal", ConfigManager.t("d_n_grotto_seal"))
	_add_interact_box(root, base + Vector3(-16, 2.0, 0), Vector3(3.0, 3.0, 3.0), "n_grotto_exit", ConfigManager.t("d_n_grotto_exit"))
	_add_light_anchor(base + Vector3(0, 7.0, 0), Color(0.28, 0.94, 0.98), 4.5, 28.0)


func is_player_indoors(p: Vector3) -> bool:
	return _interior_built and absf(p.x - 145.0) <= 22.0 and absf(p.z + 760.0) <= 22.0 and p.y >= 23.0 and p.y <= 38.0


func _hub_tick(delta: float) -> void:
	if _cart_riding and is_instance_valid(_cart_rider):
		_cart_t += delta * 0.45
		var p := Vector3(135.0, 39.2, -820.0).lerp(Vector3(145.0, 25.4, -772.0), clampf(_cart_t, 0.0, 1.0))
		_cart_node.global_position = p
		_cart_rider.global_position = p + Vector3(0, 1.4, 0)
		if _cart_t >= 1.0:
			_cart_riding = false
			_cart_rider.global_position = Vector3(145.0, 25.6, -772.0)
			if _manager: _manager.toast_requested.emit(ConfigManager.t("d_n_cart_done"))


func handle_interact(prop_id: String, player: Node3D, quests) -> Dictionary:
	var base := super.handle_interact(prop_id, player, quests)
	if not base.is_empty(): return base
	if prop_id.begins_with("n_target_"):
		if _targets_hit.has(prop_id): return {"toast": ConfigManager.t("d_n_target_done")}
		_targets_hit[prop_id] = true
		AudioSfx.play_coin()
		return {"chips": 25, "toast": ConfigManager.t("d_n_target_ok") % _targets_hit.size()}
	elif prop_id == "n_gold_pan":
		var g := 20 + randi() % 41
		AudioSfx.play_coin()
		return {"chips": g, "toast": ConfigManager.t("d_n_gold_ok") % g}
	elif prop_id == "n_zip_w":
		player.global_position = Vector3(-135.0, 49.0, -720.0)
		AudioSfx.play_boost_whoosh()
		return {"toast": ConfigManager.t("d_n_zip_w_go")}
	elif prop_id == "n_zip_e":
		player.global_position = Vector3(135.0, 53.0, -720.0)
		AudioSfx.play_boost_whoosh()
		return {"toast": ConfigManager.t("d_n_zip_e_go")}
	elif prop_id.begins_with("n_part_"):
		_parts_found[prop_id] = true
		AudioSfx.play_powerup()
		return {"chips": 50, "toast": ConfigManager.t("d_n_part_ok") % _parts_found.size()}
	elif prop_id == "n_minecart_go":
		if _parts_found.size() < 3:
			return {"toast": ConfigManager.t("d_n_part_need") % _parts_found.size()}
		_ensure_interior_built()
		_cart_riding = true; _cart_t = 0.0; _cart_rider = player
		AudioSfx.play_boost_whoosh()
		return {"toast": ConfigManager.t("d_n_cart_go")}
	elif prop_id == "n_grotto_seal":
		if _seal_claimed: return {"toast": ConfigManager.t("d_n_seal_done")}
		if claim_seal(quests): return {}
	elif prop_id == "n_grotto_exit":
		player.global_position = _grotto_exit_pos
		return {"toast": ConfigManager.t("d_n_depot_out")}
	return {}
