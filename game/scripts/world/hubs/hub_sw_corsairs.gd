extends DesertHubBase

## Hub 6 (SW): Corsair Bay & Shipwreck Graveyard (Seal of Storm)
## Grounded Stone Fort Bastion with corner turrets & battlements, coastal cannon,
## 4 multi-part Galleon shipwrecks resting directly along the real Skeleton Coast waterline,
## audio metal-detector treasure hunt, and lazy-built Sea Grotto (Y=+2.8..+17m).

var _maps_found: Dictionary = {}
var _grotto_open: bool = false
var _grotto_wall: MeshInstance3D
var _chests_found: Dictionary = {}
var _chest_pts: Array[Vector3] = []
var _ping_t: float = 0.0
var _cannon_hits: int = 0
var _ship_specs: Array[Dictionary] = []


func _find_waterline_r(dir: Vector2) -> float:
	var c_r := DesertMath.coast_radius(dir)
	var r := c_r - 220.0
	while r < c_r + 220.0:
		if DesertMath.sample_desert_height(dir.x * r, dir.y * r) <= DesertMath.OCEAN_Y:
			return r
		r += 4.0
	return c_r


func _ensure_ship_coords() -> void:
	if not _ship_specs.is_empty():
		return
	var dir := Vector2(-1.0, 1.0).normalized()
	var perp := Vector2(-dir.y, dir.x)
	var w_r := _find_waterline_r(dir)
	var offsets := [
		{"dr": -18.0, "dp": -38.0, "rot": Vector3(0.0, 34.0, 12.0), "masts": 3},
		{"dr": 10.0, "dp": 20.0, "rot": Vector3(-5.0, 62.0, -14.0), "masts": 2},
		{"dr": 28.0, "dp": -92.0, "rot": Vector3(7.0, 20.0, 17.0), "masts": 3},
		{"dr": 4.0, "dp": 95.0, "rot": Vector3(-4.0, -28.0, -11.0), "masts": 2},
	]
	for o: Dictionary in offsets:
		var r := w_r + float(o["dr"])
		var dp := float(o["dp"])
		var sx := dir.x * r + perp.x * dp
		var sz := dir.y * r + perp.y * dp
		var sy := maxf(DesertMath.sample_desert_height(sx, sz), DesertMath.OCEAN_Y) - 2.1
		_ship_specs.append({"pos": Vector3(sx, sy, sz), "rot": o["rot"] as Vector3, "masts": int(o["masts"])})


func _build_proxy() -> void:
	_ensure_ship_coords()
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_proxy_box(st, Vector3(-1280, 32, 1280), Vector3(40, 20, 40), Color(0.54, 0.48, 0.42))
	for sp: Dictionary in _ship_specs:
		var p := sp["pos"] as Vector3
		_add_proxy_box(st, p + Vector3(0, 4, 0), Vector3(11, 8, 34), Color(0.42, 0.26, 0.16), sp["rot"] as Vector3)
		_add_proxy_cyl(st, p + Vector3(0, 15, 0), 0.5, 0.8, 26.0, Color(0.36, 0.22, 0.14), 6)
	_commit_proxy(st)


func _build_galleon(parent: Node3D, masts: int, idx: int, hull_mat: Material, trim_mat: Material, sail_mat: Material, rust_mat: Material) -> void:
	# Tapered keel & wide upper hull
	_add_mesh_part(parent, _flat_prism_mesh(5.2, 6.4, 3.8, 4), hull_mat, Vector3(0, 1.9, 0), Vector3(0, 0, 0), idx < 2)
	_add_mesh_part(parent, _box_mesh(Vector3(9.8, 4.4, 24.0)), hull_mat, Vector3(0, 2.8, 0), Vector3.ZERO, idx < 2)
	_add_static_box_col(parent, Vector3(0, 2.8, 0), Vector3(10.0, 5.2, 32.0))
	# Tapered bow wedge (wide aft joining hull, sharp tip forward) + bowsprit spar
	_add_mesh_part(parent, _flat_prism_mesh(5.2, 0.5, 9.5, 4), hull_mat, Vector3(0, 3.1, 15.2), Vector3(90, 45, 0))
	_add_mesh_part(parent, _cyl_mesh(0.18, 0.36, 13.0, 7), trim_mat, Vector3(0, 6.4, 22.0), Vector3(68, 0, 0))
	# Raised stern poop-deck cabin + gold trim + stern lantern
	_add_mesh_part(parent, _box_mesh(Vector3(9.2, 4.2, 9.4)), trim_mat, Vector3(0, 6.4, -10.5), Vector3.ZERO, idx < 2)
	_add_mesh_part(parent, _box_mesh(Vector3(10.2, 0.5, 25.0)), trim_mat, Vector3(0, 5.1, 0.0))
	_add_mesh_part(parent, _box_mesh(Vector3(10.0, 0.35, 24.0)), rust_mat, Vector3(0, 3.6, 0.0))
	# Gunwale railings
	for sx: float in [-4.8, 4.8]:
		_add_mesh_part(parent, _box_mesh(Vector3(0.45, 1.3, 24.0)), trim_mat, Vector3(sx, 5.8, 0.0))
	# Masts, horizontal yardarms & billowing weathered sails
	var m_zs: Array[float] = []
	var m_hs: Array[float] = []
	if masts >= 3:
		m_zs = [-2.0, 8.5, -9.0]
		m_hs = [25.0, 20.0, 17.0]
	else:
		m_zs = [-1.0, 9.0]
		m_hs = [24.0, 19.0]
	for mi in range(m_zs.size()):
		var mz := m_zs[mi]
		var mh := m_hs[mi]
		_add_mesh_part(parent, _cyl_mesh(0.32, 0.62, mh, 8), trim_mat, Vector3(0, 4.5 + mh * 0.5, mz))
		# Two cross yardarms & cream sails
		var y1 := 4.5 + mh * 0.52
		var y2 := 4.5 + mh * 0.82
		_add_mesh_part(parent, _cyl_mesh(0.16, 0.22, 13.5, 6), trim_mat, Vector3(0, y1, mz + 0.5), Vector3(0, 0, 90))
		_add_mesh_part(parent, _cyl_mesh(0.12, 0.16, 9.5, 6), trim_mat, Vector3(0, y2, mz + 0.5), Vector3(0, 0, 90))
		_add_mesh_part(parent, _box_mesh(Vector3(12.2, mh * 0.30, 0.28)), sail_mat, Vector3(0, y1 - 2.6, mz + 1.1), Vector3(-12, 0, 0))
		if mi == 0:
			_add_mesh_part(parent, _box_mesh(Vector3(8.6, mh * 0.20, 0.24)), sail_mat, Vector3(0, y2 - 1.9, mz + 1.0), Vector3(-10, 0, 0))
	_add_interact_box(parent, Vector3(0, 7.6, -7.0), Vector3(3.4, 3.4, 3.4), "sw_map_%d" % idx, ConfigManager.t("d_sw_map") % (idx + 1))


func _build_architecture() -> void:
	_ensure_ship_coords()
	var stone := PbrMat.make_shared("rock_cliff", Color(0.76, 0.70, 0.60), Vector3(0.35, 0.35, 0.35), 0.90, 0.0, true)
	var hull_wood := PbrMat.make_shared("wood_planks_dirt", Color(0.68, 0.46, 0.28), Vector3(3, 2, 1), 0.88, 0.0)
	var trim_wood := PbrMat.make_shared("wood_planks_dirt", Color(0.44, 0.30, 0.18), Vector3(2, 2, 1), 0.90, 0.0)
	var sail_mat := PbrMat.make_shared("denim_fabric", Color(0.84, 0.78, 0.64), Vector3(2, 2, 1), 0.92, 0.0)
	var rust := PbrMat.make_shared("rusted_iron", Color(0.54, 0.34, 0.24), Vector3(2, 2, 1), 0.68, 0.72)
	var flag_m := PbrMat.make_shared("velvet_crimson", Color(0.68, 0.14, 0.14), Vector3.ONE, 0.82, 0.0)

	# Grounded Coastal Fort Bastion (deep 14m foundation skirt so it never floats on slopes)
	var fort_y := DesertMath.sample_desert_height(-1280.0, 1280.0)
	var fort := Node3D.new(); fort.name = "CorsairFort"; fort.position = Vector3(-1280.0, fort_y, 1280.0)
	_active_root.add_child(fort)
	_add_mesh_part(fort, _box_mesh(Vector3(38, 24, 38)), stone, Vector3(0, -2, 0), Vector3.ZERO, true)
	_add_static_box_col(fort, Vector3(0, -2, 0), Vector3(38, 24, 38))
	# 4 corner watch turrets + merlon battlements
	for tx: float in [-18.5, 18.5]:
		for tz: float in [-18.5, 18.5]:
			_add_mesh_part(fort, _cyl_mesh(4.8, 5.4, 28.0, 10), stone, Vector3(tx, 1.0, tz), Vector3.ZERO, true)
			_add_mesh_part(fort, _cyl_mesh(5.2, 5.2, 1.4, 10), trim_wood, Vector3(tx, 15.6, tz))
	for bi in range(6):
		var bo := lerpf(-13.5, 13.5, float(bi) / 5.0)
		_add_mesh_part(fort, _box_mesh(Vector3(2.8, 2.2, 1.4)), stone, Vector3(bo, 11.1, 18.5))
		_add_mesh_part(fort, _box_mesh(Vector3(2.8, 2.2, 1.4)), stone, Vector3(bo, 11.1, -18.5))
		_add_mesh_part(fort, _box_mesh(Vector3(1.4, 2.2, 2.8)), stone, Vector3(-18.5, 11.1, bo))
		_add_mesh_part(fort, _box_mesh(Vector3(1.4, 2.2, 2.8)), stone, Vector3(18.5, 11.1, bo))
	# Dark arched gate + coastal cannon + pennant flagpole
	_add_mesh_part(fort, _box_mesh(Vector3(7.0, 8.2, 2.2)), trim_wood, Vector3(0, 4.5, 18.8))
	_add_mesh_part(fort, _cyl_mesh(0.95, 1.25, 8.8, 10), rust, Vector3(-12, 12.2, 15), Vector3(14, 42, 0))
	_add_mesh_part(fort, _cyl_mesh(0.18, 0.25, 16.0, 6), trim_wood, Vector3(18.5, 23.0, -18.5))
	_add_mesh_part(fort, _box_mesh(Vector3(6.8, 3.6, 0.2)), flag_m, Vector3(22.0, 28.5, -18.5))
	_add_light_anchor(Vector3(-1280, fort_y + 13.0, 1280), Color(1.0, 0.66, 0.28), 4.0, 30.0)

	# 4 Beached Multi-Part Galleons perched along real Skeleton Coast shoreline + surf
	for si in range(_ship_specs.size()):
		var sd := _ship_specs[si]
		var sh := Node3D.new(); sh.name = "Shipwreck_%d" % si
		sh.position = sd["pos"] as Vector3
		sh.rotation_degrees = sd["rot"] as Vector3
		_active_root.add_child(sh)
		_build_galleon(sh, int(sd["masts"]), si, hull_wood, trim_wood, sail_mat, rust)

	# Sealed Sea Grotto entrance
	var gy := maxf(DesertMath.sample_desert_height(-1560.0, 1340.0), 1.0)
	_grotto_wall = _add_mesh_part(_active_root, _box_mesh(Vector3(12, 12, 4)), stone, Vector3(-1560, gy + 5.5, 1340))
	_add_interact_box(_active_root, Vector3(-1556, gy + 3.0, 1340), Vector3(5.0, 5.0, 5.0), "sw_grotto_in", ConfigManager.t("d_sw_grotto_in"))


func _build_props_mm() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 30606
	_chest_pts.clear()
	var gold := PbrMat.make_shared("gold_polished", Color(0.95, 0.78, 0.25))
	var dir := Vector2(-1.0, 1.0).normalized()
	var w_r := _find_waterline_r(dir)
	var perp := Vector2(-dir.y, dir.x)
	for ci in range(10):
		var rr := w_r - rng.randf_range(28.0, 190.0)
		var lat := rng.randf_range(-160.0, 160.0)
		var px := dir.x * rr + perp.x * lat
		var pz := dir.y * rr + perp.y * lat
		var py := maxf(DesertMath.sample_desert_height(px, pz), 0.6)
		_chest_pts.append(Vector3(px, py, pz))
		_add_mesh_part(_active_root, _box_mesh(Vector3(1.6, 0.9, 1.1)), gold, Vector3(px, py + 0.25, pz))
		_add_interact_box(_active_root, Vector3(px, py + 1.0, pz), Vector3(2.4, 2.4, 2.4), "sw_chest_%d" % ci, ConfigManager.t("d_sw_chest"))


func _build_interactives() -> void:
	var fy := DesertMath.sample_desert_height(-1280.0, 1280.0) + 10.2
	_add_interact_box(_active_root, Vector3(-1292.0, fy + 1.8, 1295.0), Vector3(4.2, 4.2, 4.2), "sw_cannon", ConfigManager.t("d_sw_cannon"))
	_add_altar(Vector3(-1268.0, fy, 1280.0), "desert_altar_battleship", ConfigManager.t("d_alt_battleship"), Color(0.95, 0.66, 0.24))
	_add_altar(Vector3(-1280.0, fy, 1268.0), "desert_altar_solitaire", ConfigManager.t("d_alt_solitaire"), Color(0.28, 0.88, 0.56))
	_add_altar(Vector3(-1270.0, fy, 1268.0), "desert_altar_bullscows", ConfigManager.t("d_alt_bullscows"), Color(0.92, 0.36, 0.28))


func _build_interior(root: Node3D) -> void:
	var base := Vector3(-1590.0, 3.0, 1340.0)
	var rock := PbrMat.make_shared("rock_cliff", Color(0.45, 0.44, 0.48), Vector3(2, 2, 1), 0.85, 0.0, true)
	var gold := PbrMat.make_shared("gold_polished", Color(1, 0.85, 0.28), Vector3.ONE, 0.20, 0.94)
	_add_mesh_part(root, _box_mesh(Vector3(38, 0.8, 34)), rock, base)
	_add_static_box_col(root, base, Vector3(38, 0.8, 34))
	_add_mesh_part(root, _box_mesh(Vector3(38, 12, 34)), rock, base + Vector3(0, 12, 0))
	var occ := OccluderInstance3D.new(); var boc := BoxOccluder3D.new(); boc.size = Vector3(38, 12, 34); occ.occluder = boc; occ.position = base + Vector3(0, 6, 0); root.add_child(occ)
	_add_mesh_part(root, _box_mesh(Vector3(3.4, 2.0, 2.0)), gold, base + Vector3(-10, 1.4, 0))
	_add_interact_box(root, base + Vector3(-10, 2.0, 0), Vector3(4.2, 3.4, 3.4), "sw_grotto_seal", ConfigManager.t("d_sw_grotto_seal"))
	_add_interact_box(root, base + Vector3(14, 2.0, 0), Vector3(3.2, 3.2, 3.2), "sw_grotto_exit", ConfigManager.t("d_sw_grotto_exit"))
	_add_light_anchor(base + Vector3(-8, 7.0, 0), Color(0.95, 0.68, 0.24), 4.5, 28.0)


func is_player_indoors(p: Vector3) -> bool:
	return _interior_built and absf(p.x + 1590.0) <= 19.0 and absf(p.z - 1340.0) <= 17.0 and p.y >= 2.0 and p.y <= 16.0


func _hub_tick(delta: float) -> void:
	var pl: Node3D = _manager._player if _manager else null
	if pl == null: return
	var best_d := 999.0
	for i in range(_chest_pts.size()):
		if _chests_found.has("sw_chest_%d" % i): continue
		best_d = minf(best_d, pl.global_position.distance_to(_chest_pts[i]))
	if best_d < 36.0:
		_ping_t -= delta
		if _ping_t <= 0.0:
			_ping_t = lerpf(0.22, 1.35, clampf(best_d / 36.0, 0.0, 1.0))
			AudioSfx.play_tone(1280.0, 0.05, "sine", 1420.0, 0.09)


func handle_interact(prop_id: String, player: Node3D, quests) -> Dictionary:
	var base := super.handle_interact(prop_id, player, quests)
	if not base.is_empty(): return base
	if prop_id.begins_with("sw_map_"):
		_maps_found[prop_id] = true
		AudioSfx.play_coin()
		return {"chips": 45, "toast": ConfigManager.t("d_sw_map_ok") % _maps_found.size()}
	elif prop_id == "sw_cannon":
		AudioSfx.play_thunder()
		_cannon_hits += 1
		if not _grotto_open:
			_grotto_open = true
			if is_instance_valid(_grotto_wall): _grotto_wall.visible = false
			return {"chips": 80, "toast": ConfigManager.t("d_sw_cannon_open")}
		return {"chips": 25, "toast": ConfigManager.t("d_sw_cannon_hit")}
	elif prop_id == "sw_grotto_in":
		if not _grotto_open: return {"toast": ConfigManager.t("d_sw_grotto_lock")}
		_ensure_interior_built()
		player.global_position = Vector3(-1578.0, 4.4, 1340.0)
		return {"toast": ConfigManager.t("d_sw_grotto_entered")}
	elif prop_id == "sw_grotto_exit":
		player.global_position = Vector3(-1548.0, 3.6, 1340.0)
		return {"toast": ConfigManager.t("d_sw_bay_out")}
	elif prop_id == "sw_grotto_seal":
		if _seal_claimed: return {"toast": ConfigManager.t("d_sw_seal_done")}
		if _maps_found.size() < 4: return {"toast": ConfigManager.t("d_sw_map_need") % _maps_found.size()}
		if claim_seal(quests): return {}
	elif prop_id.begins_with("sw_chest_"):
		if _chests_found.has(prop_id): return {"toast": ConfigManager.t("d_sw_chest_done")}
		_chests_found[prop_id] = true
		AudioSfx.play_coin()
		return {"chips": 55, "toast": ConfigManager.t("d_sw_chest_ok")}
	return {}
