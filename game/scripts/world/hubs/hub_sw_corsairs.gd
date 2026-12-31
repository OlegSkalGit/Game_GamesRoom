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
var _chest_nodes: Array[MeshInstance3D] = []
var _buoys: Array[Dictionary] = []
var _cannon_yaw: float = 0.0
var _cannon_piv: Node3D
var _balls: Array[Dictionary] = []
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
	_add_static_box_col(parent, Vector3(0, 2.7, 0.0), Vector3(10.0, 5.4, 24.0))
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
	var stone := _make_matte("travertine", Color(0.82, 0.68, 0.48), Vector3(0.35, 0.35, 0.35), 0.94, true)
	var hull_wood := PbrMat.make_shared("wood_planks_dirt", Color(0.76, 0.56, 0.36), Vector3(3, 2, 1), 0.86, 0.0)
	var trim_wood := PbrMat.make_shared("wood_planks_dirt", Color(0.44, 0.30, 0.18), Vector3(2, 2, 1), 0.90, 0.0)
	var sail_mat := PbrMat.make_shared("denim_fabric", Color(0.84, 0.78, 0.64), Vector3(2, 2, 1), 0.92, 0.0)
	var rust := PbrMat.make_shared("rusted_iron", Color(0.54, 0.34, 0.24), Vector3(2, 2, 1), 0.68, 0.72)
	var flag_m := PbrMat.make_shared("velvet_crimson", Color(0.68, 0.14, 0.14), Vector3.ONE, 0.82, 0.0)

	# Enterable Coastal Fort Bastion Courtyard + Rear Captain's Hall (real 4.6m front arched gate!)
	var fort_y := DesertMath.sample_desert_height(-1280.0, 1280.0)
	var fort := Node3D.new(); fort.name = "CorsairFort"; fort.position = Vector3(-1280.0, fort_y, 1280.0)
	_active_root.add_child(fort)
	_build_hollow_room(fort, Vector3(38.0, 10.5, 38.0), 1.4, 4.6, 5.2, "+z", stone, stone, stone, false)
	# Rear sheltered Captain's Hall inside the courtyard
	var hall := Node3D.new(); hall.name = "CaptainsHall"; hall.position = Vector3(0.0, 0.0, -11.5); fort.add_child(hall)
	_build_hollow_room(hall, Vector3(22.0, 6.4, 11.0), 0.7, 3.8, 3.8, "+z", stone, hull_wood, trim_wood, true)
	_add_mesh_part(hall, _box_mesh(Vector3(5.6, 1.0, 1.6)), trim_wood, Vector3(0.0, 0.5, -3.2))
	_add_lamp_orb(hall, Vector3(0.0, 1.25, -3.2), Color(1.0, 0.78, 0.34), 0.24, 3.2)
	_add_crate(hall, Vector3(-7.5, 0.0, -2.5), 1.2, hull_wood)
	_add_barrel(hall, Vector3(8.0, 0.0, -2.5), trim_wood)
	# Courtyard props: stacked crates, cannonballs, gunpowder barrels, campfire & wall torches
	_add_campfire(fort, Vector3(-5.5, 0.0, 1.5))
	for cx: float in [-11.5, 11.5]:
		_add_crate(fort, Vector3(cx, 0.0, 6.5), 1.3, hull_wood, 12.0)
		_add_barrel(fort, Vector3(cx * 0.85, 0.0, 8.8), trim_wood)
		_add_brazier(fort, Vector3(cx * 0.48, 0.0, 15.2), 1.0)
	# 4 corner watch turrets + merlon battlements
	for tx: float in [-18.5, 18.5]:
		for tz: float in [-18.5, 18.5]:
			_add_mesh_part(fort, _cyl_mesh(4.8, 5.4, 19.0, 10), stone, Vector3(tx, 6.5, tz), Vector3.ZERO, true)
			_add_mesh_part(fort, _cyl_mesh(5.2, 5.2, 1.4, 10), trim_wood, Vector3(tx, 16.2, tz))
	for bi in range(6):
		var bo := lerpf(-13.5, 13.5, float(bi) / 5.0)
		_add_mesh_part(fort, _box_mesh(Vector3(2.8, 2.2, 1.4)), stone, Vector3(bo, 11.5, 18.5))
		_add_mesh_part(fort, _box_mesh(Vector3(2.8, 2.2, 1.4)), stone, Vector3(bo, 11.5, -18.5))
		_add_mesh_part(fort, _box_mesh(Vector3(1.4, 2.2, 2.8)), stone, Vector3(-18.5, 11.5, bo))
		_add_mesh_part(fort, _box_mesh(Vector3(1.4, 2.2, 2.8)), stone, Vector3(18.5, 11.5, bo))
	# Controllable coastal cannon mounted cleanly atop SW watch turret (unobstructed arc over SW bay!)
	_cannon_piv = Node3D.new(); _cannon_piv.position = Vector3(-18.5, 18.2, 18.5); fort.add_child(_cannon_piv)
	_add_mesh_part(_cannon_piv, _cyl_mesh(0.95, 1.25, 8.8, 10), rust, Vector3.ZERO, Vector3(-76, 0, 0))
	_cannon_piv.rotation_degrees.y = 135.0
	_buoys.clear()
	var bay_dir := Vector2(-1.0, 1.0).normalized()
	var bay_r := _find_waterline_r(bay_dir)
	var b_perp := Vector2(-bay_dir.y, bay_dir.x)
	var buoy_m := _make_matte("velvet_crimson", Color(0.92, 0.24, 0.16), Vector3.ONE, 0.65)
	for bi in range(5):
		var lat := lerpf(-62.0, 62.0, float(bi) / 4.0)
		var rr := bay_r + 36.0 + float(bi % 2) * 28.0
		var bp := Vector3(bay_dir.x * rr + b_perp.x * lat, DesertMath.OCEAN_Y + 1.2, bay_dir.y * rr + b_perp.y * lat)
		var b_mi := _add_mesh_part(_active_root, _cyl_mesh(1.4, 2.6, 3.6, 8), buoy_m, bp)
		_buoys.append({"pos": bp, "node": b_mi, "hit": false})
	_add_mesh_part(fort, _cyl_mesh(0.18, 0.25, 16.0, 6), trim_wood, Vector3(18.5, 23.0, -18.5))
	_add_mesh_part(fort, _box_mesh(Vector3(6.8, 3.6, 0.2)), flag_m, Vector3(22.0, 28.5, -18.5))
	_add_light_anchor(Vector3(-1280, fort_y + 4.5, 1268), Color(1.0, 0.74, 0.30), 4.6, 26.0)
	_add_light_anchor(Vector3(-1280, fort_y + 13.0, 1280), Color(1.0, 0.66, 0.28), 4.0, 30.0)

	# 4 Beached Multi-Part Galleons perched along real Skeleton Coast shoreline + walkable gangplanks to #0 & #1!
	for si in range(_ship_specs.size()):
		var sd := _ship_specs[si]
		var sh := Node3D.new(); sh.name = "Shipwreck_%d" % si
		sh.position = sd["pos"] as Vector3
		sh.rotation_degrees = sd["rot"] as Vector3
		_active_root.add_child(sh)
		_build_galleon(sh, int(sd["masts"]), si, hull_wood, trim_wood, sail_mat, rust)
		if si < 2:
			var deck_pt := sh.position + Vector3(0.0, 5.4, 0.0)
			var shore_dir := Vector2(sh.position.x, sh.position.z).normalized()
			var shore_pt := Vector3(sh.position.x - shore_dir.x * 16.0, maxf(DesertMath.sample_desert_height(sh.position.x - shore_dir.x * 16.0, sh.position.z - shore_dir.y * 16.0), 0.4), sh.position.z - shore_dir.y * 16.0)
			var g_len := shore_pt.distance_to(deck_pt)
			var gp := Node3D.new(); gp.position = (shore_pt + deck_pt) * 0.5; _active_root.add_child(gp)
			gp.look_at(deck_pt, Vector3.UP)
			_add_mesh_part(gp, _box_mesh(Vector3(3.2, 0.4, g_len)), hull_wood, Vector3.ZERO)
			_add_static_box_col(gp, Vector3.ZERO, Vector3(3.4, 0.45, g_len))
		DesertHubBase.batch_static_meshes(sh)
	# Batch static fort/hall architecture + occluders inside fort back & captain's hall
	DesertHubBase.batch_static_meshes(hall)
	DesertHubBase._add_box_occluder(hall, Vector3(21.0, 6.0, 0.55), Vector3(0.0, 3.0, -5.3))
	DesertHubBase._add_box_occluder(hall, Vector3(0.55, 6.0, 10.2), Vector3(-10.8, 3.0, 0.0))
	DesertHubBase._add_box_occluder(hall, Vector3(0.55, 6.0, 10.2), Vector3(10.8, 3.0, 0.0))
	DesertHubBase.batch_static_meshes(fort, [hall, _cannon_piv])
	DesertHubBase._add_box_occluder(fort, Vector3(36.0, 10.0, 1.0), Vector3(0.0, 5.0, -18.5))
	DesertHubBase._add_box_occluder(fort, Vector3(1.0, 10.0, 36.0), Vector3(-18.5, 5.0, 0.0))
	DesertHubBase._add_box_occluder(fort, Vector3(1.0, 10.0, 36.0), Vector3(18.5, 5.0, 0.0))

	# Sealed Sea Grotto entrance
	var gy := maxf(DesertMath.sample_desert_height(-1560.0, 1340.0), 1.0)
	_grotto_wall = _add_mesh_part(_active_root, _box_mesh(Vector3(12, 12, 4)), stone, Vector3(-1560, gy + 5.5, 1340))
	_add_interact_box(_active_root, Vector3(-1556, gy + 3.0, 1340), Vector3(5.0, 5.0, 5.0), "sw_grotto_in", ConfigManager.t("d_sw_grotto_in"))


func _build_props_mm() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 30606
	_chest_pts.clear()
	_chest_nodes.clear()
	var gold := _make_gold()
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
		_chest_nodes.append(_add_mesh_part(_active_root, _box_mesh(Vector3(1.6, 0.9, 1.1)), gold, Vector3(px, py + 0.25, pz)))
		_add_interact_box(_active_root, Vector3(px, py + 1.0, pz), Vector3(2.4, 2.4, 2.4), "sw_chest_%d" % ci, ConfigManager.t("d_sw_chest"))


func _build_interactives() -> void:
	var fy := DesertMath.sample_desert_height(-1280.0, 1280.0)
	_add_interact_box(_active_root, Vector3(-1298.5, fy + 18.2, 1298.5), Vector3(4.6, 4.6, 4.6), "sw_cannon", ConfigManager.t("d_sw_cannon_prompt"))
	_add_interact_box(_active_root, Vector3(-1294.5, fy + 18.2, 1294.5), Vector3(3.4, 3.4, 3.4), "sw_cannon_aim", ConfigManager.t("d_sw_aim_prompt"))
	_add_altar(Vector3(-1286.0, fy, 1269.0), "desert_altar_battleship", ConfigManager.t("d_alt_battleship"), Color(0.95, 0.66, 0.24))
	_add_altar(Vector3(-1280.0, fy, 1269.2), "desert_altar_solitaire", ConfigManager.t("d_alt_solitaire"), Color(0.28, 0.88, 0.56))
	_add_altar(Vector3(-1274.0, fy, 1269.0), "desert_altar_bullscows", ConfigManager.t("d_alt_bullscows"), Color(0.92, 0.36, 0.28))


func _build_interior(root: Node3D) -> void:
	var base := Vector3(-1590.0, 3.0, 1340.0)
	var rock := _make_matte("travertine", Color(0.54, 0.46, 0.38), Vector3(2, 2, 1), 0.92, true)
	var wood_d := _make_matte("oak_wood", Color(0.42, 0.28, 0.16), Vector3(2, 2, 1), 0.90)
	var gold := _make_gold()
	var room := Node3D.new(); room.name = "SeaGrottoHall"; room.position = base; root.add_child(room)
	_build_hollow_room(room, Vector3(38.0, 12.0, 34.0), 1.0, 0.0, 0.0, "none", rock, rock, rock, true)
	# Brighter smuggling wooden jetty + detailed Pirate Flagship wreck inside subterranean sea grotto!
	var plank_l := _make_matte("wood_planks_dirt", Color(0.68, 0.48, 0.30), Vector3(3, 2, 1), 0.88)
	_add_mesh_part(room, _box_mesh(Vector3(24.0, 0.45, 6.2)), plank_l, Vector3(2.0, 0.32, 0.0))
	for px: float in [-8.0, 0.0, 8.0]:
		_add_brazier(room, Vector3(px, 0.4, -5.0), 0.95)
		_add_brazier(room, Vector3(px, 0.4, 5.0), 0.95)
	_add_crate(room, Vector3(-12.5, 0.0, -7.0), 1.2, plank_l)
	_add_barrel(room, Vector3(-11.0, 0.0, 8.0), wood_d)
	_add_mesh_part(room, _box_mesh(Vector3(3.4, 2.0, 2.0)), gold, Vector3(-10, 1.0, 0))
	for gi in range(6):
		var ga := float(gi) * TAU / 6.0
		_add_mesh_part(room, _cyl_mesh(0.32, 0.32, 0.14, 8), gold, Vector3(-10 + cos(ga) * 2.2, 0.55, sin(ga) * 1.9))
	# Multi-part Pirate Flagship inside subterranean sea grotto!
	var ship := Node3D.new(); ship.position = Vector3(-1.5, 0.0, -9.5); room.add_child(ship)
	_add_mesh_part(ship, _box_mesh(Vector3(14.0, 3.0, 5.4)), plank_l, Vector3(0.0, 1.6, 0.0))
	_add_mesh_part(ship, _flat_prism_mesh(2.3, 0.35, 3.8, 4), plank_l, Vector3(8.8, 1.9, 0.0), Vector3(0, 45, -90))
	_add_mesh_part(ship, _box_mesh(Vector3(4.6, 2.6, 5.2)), wood_d, Vector3(-5.2, 3.8, 0.0))
	_add_mesh_part(ship, _box_mesh(Vector3(14.4, 0.4, 5.8)), gold, Vector3(0.0, 3.2, 0.0))
	_add_mesh_part(ship, _cyl_mesh(0.24, 0.34, 9.6, 8), wood_d, Vector3(0.5, 6.2, 0.0))
	_add_mesh_part(ship, _cyl_mesh(0.14, 0.16, 7.6, 6), wood_d, Vector3(0.5, 7.8, 0.35), Vector3(0, 90, 90))
	_add_mesh_part(ship, _box_mesh(Vector3(0.22, 4.2, 6.8)), _make_matte("denim_fabric", Color(0.88, 0.82, 0.70), Vector3.ONE, 0.90), Vector3(0.95, 7.2, 0.0))
	_add_lamp_orb(ship, Vector3(-7.6, 4.8, 0.0), Color(1.0, 0.76, 0.28), 0.32, 3.4)
	_add_light_anchor(base + Vector3(2.0, 7.5, -5.0), Color(1.0, 0.76, 0.36), 4.6, 28.0)
	var sk_sc := load("res://assets/models/generated/labyrinth/skull.glb") as PackedScene
	if sk_sc:
		for si in range(3):
			var sk := sk_sc.instantiate() as Node3D
			sk.position = Vector3(-9.5 + float(si) * 0.9, 2.15, 0.0); sk.scale = Vector3.ONE * 0.95
			room.add_child(sk)
	var occ := OccluderInstance3D.new(); var boc := BoxOccluder3D.new(); boc.size = Vector3(38, 12, 34); occ.occluder = boc; occ.position = Vector3(0, 6, 0); room.add_child(occ)
	_add_interact_box(room, Vector3(-10, 2.0, 0), Vector3(4.2, 3.4, 3.4), "sw_grotto_seal", ConfigManager.t("d_sw_grotto_seal"))
	_add_interact_box(room, Vector3(14, 2.0, 0), Vector3(3.2, 3.2, 3.2), "sw_grotto_exit", ConfigManager.t("d_sw_grotto_exit"))
	_add_light_anchor(base + Vector3(-8, 7.0, 0), Color(0.95, 0.68, 0.24), 4.8, 28.0)


func is_player_indoors(p: Vector3) -> bool:
	var fort_y := DesertMath.sample_desert_height(-1280.0, 1280.0)
	var in_hall := absf(p.x + 1280.0) <= 10.6 and absf(p.z - 1268.5) <= 5.2 and p.y >= fort_y - 0.5 and p.y <= fort_y + 6.6
	var in_grotto := _interior_built and absf(p.x + 1590.0) <= 19.0 and absf(p.z - 1340.0) <= 17.0 and p.y >= 2.0 and p.y <= 16.0
	return in_hall or in_grotto


func _hub_tick(delta: float) -> void:
	# Active ballistic cannonballs!
	var i := _balls.size() - 1
	while i >= 0:
		var b: Dictionary = _balls[i]
		var n := b["node"] as Node3D
		var v: Vector3 = b["vel"]
		v.y -= 28.0 * delta
		b["vel"] = v
		n.global_position += v * delta
		var bp := n.global_position
		var hit_buoy := false
		for by: Dictionary in _buoys:
			if not bool(by["hit"]) and bp.distance_to(by["pos"] as Vector3) < 8.5:
				by["hit"] = true
				(by["node"] as Node3D).visible = false
				hit_buoy = true
				AudioSfx.play_thunder()
				if _manager:
					_manager.chips_awarded.emit(65)
					_manager.toast_requested.emit(ConfigManager.t("d_sw_buoy_hit"))
				break
		if hit_buoy or bp.y <= DesertMath.OCEAN_Y:
			if not hit_buoy: AudioSfx.play_step("water")
			n.queue_free()
			_balls.remove_at(i)
		i -= 1

	# Audio metal detector works on foot, buggy, AND horse!
	var pl: Node3D = _manager._buggy if (_manager and _manager._buggy and _manager._buggy.active) else (_manager._horse if (_manager and _manager._horse and _manager._horse.active) else (_manager._player if _manager else null))
	if pl == null: return
	var best_d := 999.0
	for ci in range(_chest_pts.size()):
		if _chests_found.has("sw_chest_%d" % ci): continue
		best_d = minf(best_d, pl.global_position.distance_to(_chest_pts[ci]))
	if best_d < 38.0:
		_ping_t -= delta
		if _ping_t <= 0.0:
			_ping_t = lerpf(0.22, 1.35, clampf(best_d / 38.0, 0.0, 1.0))
			AudioSfx.play_tone(1280.0, 0.05, "sine", 1420.0, 0.09)


func _capture_state() -> void:
	var bh: Array[bool] = []
	for by: Dictionary in _buoys:
		bh.append(bool(by["hit"]))
	_state = {
		"maps_found": _maps_found.duplicate(true),
		"grotto_open": _grotto_open,
		"chests_found": _chests_found.duplicate(true),
		"buoys_hit": bh,
		"cannon_yaw": _cannon_yaw,
	}


func _restore_state() -> void:
	if _state.has("maps_found") and _state["maps_found"] is Dictionary:
		_maps_found = (_state["maps_found"] as Dictionary).duplicate(true)
	_grotto_open = bool(_state.get("grotto_open", _grotto_open))
	if is_instance_valid(_grotto_wall):
		_grotto_wall.visible = not _grotto_open
	if _state.has("chests_found") and _state["chests_found"] is Dictionary:
		_chests_found = (_state["chests_found"] as Dictionary).duplicate(true)
		for ck: String in _chests_found.keys():
			var ci := ck.trim_prefix("sw_chest_").to_int()
			if ci >= 0 and ci < _chest_nodes.size() and is_instance_valid(_chest_nodes[ci]):
				_chest_nodes[ci].visible = false
	if _state.has("buoys_hit") and _state["buoys_hit"] is Array:
		var bh: Array = _state["buoys_hit"]
		for bi in range(mini(_buoys.size(), bh.size())):
			_buoys[bi]["hit"] = bool(bh[bi])
			if bool(bh[bi]) and is_instance_valid(_buoys[bi]["node"]):
				(_buoys[bi]["node"] as Node3D).visible = false
	_cannon_yaw = float(_state.get("cannon_yaw", _cannon_yaw))
	if is_instance_valid(_cannon_piv):
		_cannon_piv.rotation_degrees.y = 105.0 + _cannon_yaw


func handle_interact(prop_id: String, player: Node3D, quests) -> Dictionary:
	var base := super.handle_interact(prop_id, player, quests)
	if not base.is_empty(): return base
	if prop_id.begins_with("sw_map_"):
		_maps_found[prop_id] = true
		AudioSfx.play_coin()
		return {"chips": 45, "toast": ConfigManager.t("d_sw_map_ok") % _maps_found.size()}
	elif prop_id == "sw_cannon_aim":
		_cannon_yaw = fmod(_cannon_yaw + 15.0, 60.0)
		var deg := 105.0 + _cannon_yaw
		if is_instance_valid(_cannon_piv):
			_cannon_piv.rotation_degrees.y = deg
		AudioSfx.play_ui_click()
		return {"toast": ConfigManager.t("d_sw_cannon_deg") % (_cannon_yaw - 30.0)}
	elif prop_id == "sw_cannon":
		AudioSfx.play_thunder()
		_cannon_hits += 1
		# Launch visible ballistic cannonball along aimed azimuth toward SW bay!
		var ang := deg_to_rad(105.0 + _cannon_yaw)
		var dir := Vector3(-sin(ang), 0.34, -cos(ang)).normalized()
		var sp := SphereMesh.new(); sp.radius = 0.72; sp.height = 1.44; sp.radial_segments = 8; sp.rings = 5
		var bm := _add_mesh_part(_active_root, sp, _make_matte("iron_wrought", Color(0.14, 0.14, 0.16), Vector3.ONE, 0.55), Vector3.ZERO)
		bm.global_position = (_cannon_piv.global_position if is_instance_valid(_cannon_piv) else Vector3(-1298.5, 44.0, 1298.5)) + dir * 4.5
		_balls.append({"node": bm, "vel": dir * 115.0})
		if not _grotto_open:
			_grotto_open = true
			if is_instance_valid(_grotto_wall): _grotto_wall.visible = false
			return {"chips": 80, "toast": ConfigManager.t("d_sw_cannon_open")}
		return {"toast": ConfigManager.t("d_sw_cannon_fire")}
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
		var c_idx := prop_id.trim_prefix("sw_chest_").to_int()
		if c_idx >= 0 and c_idx < _chest_nodes.size() and is_instance_valid(_chest_nodes[c_idx]):
			_chest_nodes[c_idx].visible = false
		if quests: quests.record_step("desert_relics", "relic_chest")
		AudioSfx.play_coin()
		return {"chips": 55, "toast": ConfigManager.t("d_sw_chest_ok")}
	return {}
