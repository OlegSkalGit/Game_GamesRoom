extends DesertHubBase

## Hub 5 (SE): Tropical Mirage Oasis & Beach Pier Casino (Seal of Tide)
## Emerald lagoon with palms + properly scaled Flamingo/Parrot models, shoreline-anchored
## Beach Casino Pier, Grand Cape Lighthouse, Fishing, and 3 offshore coral-island braziers.

var _lens_fixed: bool = false
var _braziers_lit: Array[bool] = [false, false, false]
var _lh_beam: Node3D
var _fish_cd: float = 0.0
var _pier_center := Vector3.ZERO
var _pier_dir := Vector2(1.0, 1.0).normalized()
var _lh_pos := Vector3.ZERO
var _island_pts: Array[Vector3] = []


func _find_waterline_r(dir: Vector2) -> float:
	var c_r := DesertMath.coast_radius(dir)
	var r := c_r - 220.0
	while r < c_r + 220.0:
		if DesertMath.sample_desert_height(dir.x * r, dir.y * r) <= DesertMath.OCEAN_Y:
			return r
		r += 4.0
	return c_r


func _ensure_coast_coords() -> void:
	if not _island_pts.is_empty():
		return
	_pier_dir = Vector2(1.0, 1.0).normalized()
	var w_r := _find_waterline_r(_pier_dir)
	_pier_center = Vector3(_pier_dir.x * (w_r + 18.0), DesertMath.OCEAN_Y + 2.45, _pier_dir.y * (w_r + 18.0))

	var lh_dir := Vector2(1.08, 0.92).normalized()
	var lh_r := _find_waterline_r(lh_dir) - 34.0
	var lx := lh_dir.x * lh_r
	var lz := lh_dir.y * lh_r
	_lh_pos = Vector3(lx, maxf(DesertMath.sample_desert_height(lx, lz), DesertMath.OCEAN_Y + 1.0), lz)

	var perp := Vector2(-_pier_dir.y, _pier_dir.x)
	_island_pts = [
		Vector3(_pier_dir.x * (w_r + 92.0) + perp.x * 58.0, DesertMath.OCEAN_Y + 0.85, _pier_dir.y * (w_r + 92.0) + perp.y * 58.0),
		Vector3(_pier_dir.x * (w_r + 126.0) - perp.x * 10.0, DesertMath.OCEAN_Y + 0.85, _pier_dir.y * (w_r + 126.0) - perp.y * 10.0),
		Vector3(_pier_dir.x * (w_r + 96.0) - perp.x * 74.0, DesertMath.OCEAN_Y + 0.85, _pier_dir.y * (w_r + 96.0) - perp.y * 74.0),
	]


func _build_proxy() -> void:
	_ensure_coast_coords()
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_proxy_cyl(st, _lh_pos + Vector3(0.0, 27.0, 0.0), 4.0, 7.2, 54.0, Color(0.92, 0.24, 0.20), 8)
	_add_proxy_cyl(st, Vector3(DesertMath.OASIS_CENTER.x, 10.0, DesertMath.OASIS_CENTER.y), 42.0, 48.0, 8.0, Color(0.22, 0.58, 0.24), 10)
	_add_proxy_box(st, _pier_center + Vector3(0.0, 3.0, 0.0), Vector3(18.0, 6.0, 86.0), Color(0.84, 0.66, 0.44), Vector3(0, -45, 0))
	_commit_proxy(st)


func _build_architecture() -> void:
	_ensure_coast_coords()
	var wood := PbrMat.make_shared("wood_planks_dirt", Color(0.76, 0.58, 0.40), Vector3(3, 6, 1), 0.84, 0.0)
	var dark_wood := PbrMat.make_shared("wood_planks_dirt", Color(0.46, 0.34, 0.22), Vector3(2, 2, 1), 0.90, 0.0)
	var red_p := PbrMat.make_shared("velvet_crimson", Color(0.84, 0.18, 0.18), Vector3(2, 2, 1), 0.72, 0.0)
	var cream := PbrMat.make_shared("marble_01", Color(0.90, 0.86, 0.78), Vector3(2, 2, 1), 0.48, 0.0)
	var felt := PbrMat.make_shared("casino_baize_felt", Color(0.16, 0.64, 0.38), Vector3(2, 2, 1), 0.88, 0.0)
	var gold := _make_gold()
	var copper := _make_gold(Color(0.28, 0.54, 0.46), 0.42, 0.36)
	var sand_m := _make_matte("travertine", Color(0.82, 0.70, 0.48), Vector3(2, 2, 1), 0.94)

	# Emerald Oasis Lagoon surface
	var lag_sh := load("res://shaders/water_lake.gdshader") as Shader
	var lag_mat := ShaderMaterial.new(); lag_mat.shader = lag_sh
	var w_nor := load("res://assets/textures/pbr_custom/water_ripples/nor.png") as Texture2D
	if w_nor:
		lag_mat.set_shader_parameter("normal_tex", w_nor)
		lag_mat.set_shader_parameter("use_tex_maps", true)
	var lag_mi := MeshInstance3D.new()
	var lm := CylinderMesh.new(); lm.top_radius = DesertMath.OASIS_LAG_R; lm.bottom_radius = DesertMath.OASIS_LAG_R; lm.height = 0.2; lm.radial_segments = 32; lm.rings = 1
	lag_mi.mesh = lm; lag_mi.material_override = lag_mat
	lag_mi.position = Vector3(DesertMath.OASIS_CENTER.x, DesertMath.OASIS_WATER_Y, DesertMath.OASIS_CENTER.y)
	lag_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_active_root.add_child(lag_mi)

	# Beach Casino Pier anchored from dry sand out over turquoise ocean surf
	var pier := Node3D.new(); pier.name = "BeachCasinoPier"
	pier.position = _pier_center
	pier.rotation.y = atan2(_pier_dir.x, _pier_dir.y)
	_active_root.add_child(pier)
	_add_mesh_part(pier, _box_mesh(Vector3(16.0, 0.65, 98.0)), wood, Vector3.ZERO, Vector3.ZERO, true)
	_add_static_box_col(pier, Vector3.ZERO, Vector3(16.0, 0.65, 98.0))
	# Support pilings into seabed/sand + side deck railings
	for pz_i in range(9):
		var pz := lerpf(-44.0, 44.0, float(pz_i) / 8.0)
		for px: float in [-7.0, 7.0]:
			_add_mesh_part(pier, _cyl_mesh(0.38, 0.44, 11.0, 7), dark_wood, Vector3(px, -5.2, pz))
			_add_mesh_part(pier, _cyl_mesh(0.14, 0.16, 1.3, 6), dark_wood, Vector3(px, 0.95, pz))
	for px: float in [-7.0, 7.0]:
		_add_mesh_part(pier, _box_mesh(Vector3(0.24, 0.16, 94.0)), dark_wood, Vector3(px, 1.55, 0.0))
	# Furnished open-air Casino Pavilion with roulette table, tiki bar, string lanterns & beach loungers
	_add_mesh_part(pier, _cyl_mesh(11.8, 12.6, 0.9, 20), felt, Vector3(0.0, 0.75, 24.0))
	for ci in range(8):
		var ca := float(ci) * TAU / 8.0
		_add_mesh_part(pier, _cyl_mesh(0.26, 0.30, 5.4, 8), cream, Vector3(cos(ca) * 10.6, 3.8, 24.0 + sin(ca) * 10.6))
		_add_lamp_orb(pier, Vector3(cos(ca) * 10.6, 6.2, 24.0 + sin(ca) * 10.6), Color(1.0, 0.80, 0.40), 0.22, 2.8)
	_add_mesh_part(pier, _cyl_mesh(1.1, 12.4, 4.6, 16), red_p, Vector3(0.0, 8.6, 24.0), Vector3.ZERO, true)
	_add_mesh_part(pier, _cyl_mesh(0.6, 1.3, 1.4, 10), gold, Vector3(0.0, 11.2, 24.0))
	# Central Casino roulette table + stools + tiki bar + deck loungers & umbrellas + moored rowboat
	_add_mesh_part(pier, _cyl_mesh(2.6, 2.2, 1.0, 14), dark_wood, Vector3(0.0, 1.65, 24.0))
	_add_mesh_part(pier, _cyl_mesh(2.4, 2.4, 0.14, 14), felt, Vector3(0.0, 2.18, 24.0))
	_add_mesh_part(pier, _box_mesh(Vector3(5.6, 1.15, 1.2)), wood, Vector3(0.0, 1.75, 16.5))
	for li in range(3):
		var lz := -30.0 + float(li) * 15.0
		_add_table_chairs(pier, Vector3(-4.8, 0.35, lz), dark_wood, true, Color(0.92, 0.30, 0.24) if li % 2 == 0 else Color(0.20, 0.72, 0.86))
		_add_brazier(pier, Vector3(5.8, 0.35, lz), 0.75)
	_add_mesh_part(pier, _box_mesh(Vector3(2.4, 0.85, 5.2)), wood, Vector3(11.5, -1.8, 28.0))
	_add_light_anchor(_pier_center + Vector3(_pier_dir.x * 24.0, 5.5, _pier_dir.y * 24.0), Color(1.0, 0.84, 0.48), 4.8, 36.0)

	# Grand Cape Lighthouse with enterable ground keeper's hall (real doorway facing inland!)
	var lh := Node3D.new(); lh.name = "CapeLighthouse"; lh.position = _lh_pos
	_active_root.add_child(lh)
	_build_hollow_room(lh, Vector3(11.6, 8.6, 11.6), 0.7, 3.0, 3.4, "-x", red_p, dark_wood, cream, true)
	# Interior keeper's desk, chart table, central column, crates & warm lantern
	_add_mesh_part(lh, _cyl_mesh(1.1, 1.25, 8.6, 10), cream, Vector3(0.0, 4.3, 0.0))
	_add_mesh_part(lh, _box_mesh(Vector3(2.4, 1.0, 1.2)), dark_wood, Vector3(2.8, 0.5, -2.5))
	_add_lamp_orb(lh, Vector3(2.8, 1.25, -2.5), Color(1.0, 0.82, 0.38), 0.22, 3.0)
	_add_crate(lh, Vector3(3.2, 0.0, 3.2), 1.0, wood)
	_add_barrel(lh, Vector3(-2.6, 0.0, 3.5), dark_wood)
	for ti in range(1, 6):
		var col_m := red_p if (ti % 2 == 0) else cream
		_add_mesh_part(lh, _cyl_mesh(6.6 - float(ti) * 0.46, 7.1 - float(ti) * 0.46, 8.6, 14), col_m, Vector3(0.0, float(ti) * 8.6 + 4.3, 0.0), Vector3.ZERO, ti < 2)
	_add_static_box_col(lh, Vector3(0.0, 30.0, 0.0), Vector3(11.0, 42.0, 11.0))
	# Gallery balcony deck & rail
	_add_mesh_part(lh, _cyl_mesh(5.8, 5.0, 1.2, 14), cream, Vector3(0.0, 51.8, 0.0))
	_add_mesh_part(lh, _torus_mesh(5.3, 5.65, 16, 6), gold, Vector3(0.0, 53.1, 0.0))
	# Glass lantern room & copper dome cupola
	var glass_m := StandardMaterial3D.new()
	glass_m.albedo_color = Color(0.95, 0.92, 0.72, 0.55); glass_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_m.emission_enabled = true; glass_m.emission = Color(1.0, 0.90, 0.55); glass_m.emission_energy_multiplier = 1.6
	_add_mesh_part(lh, _cyl_mesh(3.7, 3.7, 4.4, 12), glass_m, Vector3(0.0, 54.6, 0.0))
	var dome := SphereMesh.new(); dome.radius = 4.0; dome.height = 4.2; dome.is_hemisphere = true; dome.radial_segments = 14; dome.rings = 6
	_add_mesh_part(lh, dome, copper, Vector3(0.0, 56.8, 0.0))
	_add_mesh_part(lh, _cyl_mesh(0.12, 0.25, 3.2, 6), gold, Vector3(0.0, 60.4, 0.0))
	_lh_beam = Node3D.new(); _lh_beam.position = Vector3(0.0, 54.8, 0.0); lh.add_child(_lh_beam)
	var b1 := _add_beam(_lh_beam, Vector3.ZERO, 195.0, 1.5, 15.0, Color(1.0, 0.94, 0.65), 0.36)
	b1.position = Vector3(0.0, 0.0, 97.5); b1.rotation_degrees = Vector3(90, 0, 0)
	_lh_beam.visible = _lens_fixed
	_anim_nodes.append({"node": _lh_beam, "kind": "spin", "spd": 0.42})
	_add_light_anchor(_lh_pos + Vector3(0.0, 56.0, 0.0), Color(1.0, 0.92, 0.65), 5.0, 42.0)

	# 3 Offshore Coral Island Braziers sitting cleanly in turquoise ocean
	var fire_m := StandardMaterial3D.new()
	fire_m.albedo_color = Color(1.0, 0.58, 0.16); fire_m.emission_enabled = true
	fire_m.emission = Color(1.0, 0.52, 0.12); fire_m.emission_energy_multiplier = 2.6
	for bi in range(3):
		var ip := _island_pts[bi]
		_add_mesh_part(_active_root, _cyl_mesh(11.0, 18.0, 4.8, 14), sand_m, ip - Vector3(0.0, 2.0, 0.0))
		_add_static_box_col(_active_root, ip - Vector3(0.0, 1.0, 0.0), Vector3(20.0, 2.4, 20.0))
		_add_mesh_part(_active_root, _cyl_mesh(1.1, 1.7, 2.8, 8), gold, ip + Vector3(0.0, 1.6, 0.0))
		var orb := SphereMesh.new(); orb.radius = 0.85; orb.height = 1.7; orb.radial_segments = 10; orb.rings = 6
		_add_mesh_part(_active_root, orb, fire_m, ip + Vector3(0.0, 3.4, 0.0))
		_add_interact_box(_active_root, ip + Vector3(0.0, 2.0, 0.0), Vector3(3.4, 3.6, 3.4), "se_brazier_%d" % bi, ConfigManager.t("d_se_brazier") % (bi + 1))


func _find_anim_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var ap := _find_anim_player(c)
		if ap: return ap
	return null


func _hide_lod1(n: Node) -> void:
	if n is MeshInstance3D and n.name.to_lower().contains("lod1"):
		(n as MeshInstance3D).visible = false
	for c in n.get_children():
		_hide_lod1(c)


func _build_props_mm() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 30505
	var p_pts: Array[Vector3] = []
	for i in range(48):
		var a := float(i) * TAU / 48.0 + rng.randf_range(-0.08, 0.08)
		var rr := DesertMath.OASIS_LAG_R + rng.randf_range(10.0, 56.0)
		var px := DesertMath.OASIS_CENTER.x + cos(a) * rr
		var pz := DesertMath.OASIS_CENTER.y + sin(a) * rr
		p_pts.append(Vector3(px, DesertMath.sample_desert_height(px, pz) - 0.25, pz))
	# Extra coastal palms framing the beach promenade near pier
	_ensure_coast_coords()
	var perp := Vector2(-_pier_dir.y, _pier_dir.x)
	var w_r := _find_waterline_r(_pier_dir)
	for pi in range(12):
		var side := -1.0 if (pi % 2 == 0) else 1.0
		var rr := w_r - rng.randf_range(38.0, 82.0)
		var lat := side * rng.randf_range(24.0, 72.0)
		var px := _pier_dir.x * rr + perp.x * lat
		var pz := _pier_dir.y * rr + perp.y * lat
		p_pts.append(Vector3(px, DesertMath.sample_desert_height(px, pz) - 0.25, pz))
	_add_palm_grove(_active_root, p_pts, 505)

	# Oasis Bedouin camp tents, campfire & cattail lagoon reeds
	for ti in range(3):
		var ta := float(ti) * TAU / 3.0 + 0.4
		var tx := DesertMath.OASIS_CENTER.x + cos(ta) * (DesertMath.OASIS_LAG_R + 24.0)
		var tz := DesertMath.OASIS_CENTER.y + sin(ta) * (DesertMath.OASIS_LAG_R + 24.0)
		var ty := DesertMath.sample_desert_height(tx, tz)
		_add_bedouin_tent(_active_root, Vector3(tx, ty, tz), rad_to_deg(-ta), Color(0.20, 0.62, 0.68) if ti == 0 else Color(0.86, 0.42, 0.22))
		_add_campfire(_active_root, Vector3(tx + cos(ta + 0.5) * 6.0, ty, tz + sin(ta + 0.5) * 6.0))
	var reed_sc := load("res://assets/models/generated/flora/cattail_reed.glb") as PackedScene
	if reed_sc:
		var tmp := reed_sc.instantiate()
		var rm: Mesh = null
		var st_n: Array[Node] = [tmp]
		while not st_n.is_empty():
			var nd: Node = st_n.pop_back()
			if nd is MeshInstance3D:
				rm = (nd as MeshInstance3D).mesh; break
			for ch in nd.get_children(): st_n.append(ch)
		tmp.queue_free()
		if rm:
			var r_tfs: Array[Transform3D] = []
			for ri in range(44):
				var ra := float(ri) * TAU / 44.0 + rng.randf_range(-0.08, 0.08)
				var rr := DesertMath.OASIS_LAG_R - rng.randf_range(2.0, 9.0)
				r_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3.ONE * rng.randf_range(1.1, 1.9)), Vector3(DesertMath.OASIS_CENTER.x + cos(ra) * rr, DesertMath.OASIS_WATER_Y - 0.15, DesertMath.OASIS_CENTER.y + sin(ra) * rr)))
			_populate_mm(_active_root, "OasisReeds", rm, _make_matte("grass_tuft", Color(0.28, 0.46, 0.18), Vector3.ONE, 0.86), r_tfs, 220.0, false)

	# Properly scaled Flamingo.glb (0.0075 * 1.15) & Parrot.glb (0.0046 * 1.15) matching wildlife_controller.gd
	var fl_s := load("res://assets/models/animals/Flamingo.glb") as PackedScene
	if fl_s:
		for fi in range(6):
			var a := float(fi) * TAU / 6.0
			var f := fl_s.instantiate()
			f.scale = Vector3.ONE * 0.0085
			_hide_lod1(f)
			var base_y := DesertMath.OASIS_WATER_Y + 2.8 + float(fi % 2) * 1.2
			f.position = Vector3(DesertMath.OASIS_CENTER.x + cos(a) * 62.0, base_y, DesertMath.OASIS_CENTER.y + sin(a) * 62.0)
			f.rotation.y = a + PI * 0.5
			var ap := _find_anim_player(f)
			if ap and ap.has_animation("flamingo_flyA_"):
				ap.get_animation("flamingo_flyA_").loop_mode = Animation.LOOP_LINEAR
				ap.play("flamingo_flyA_")
			_active_root.add_child(f)
			_anim_nodes.append({"node": f, "kind": "bob", "base_y": base_y, "amp": 0.65, "spd": 1.6, "ph": float(fi)})
	var pa_s := load("res://assets/models/animals/Parrot.glb") as PackedScene
	if pa_s:
		for pi in range(6):
			var a := float(pi) * TAU / 6.0
			var p_n := pa_s.instantiate()
			p_n.scale = Vector3.ONE * 0.0052
			_hide_lod1(p_n)
			var base_y := 13.5 + float(pi % 2) * 2.5
			p_n.position = Vector3(DesertMath.OASIS_CENTER.x + cos(a) * 82.0, base_y, DesertMath.OASIS_CENTER.y + sin(a) * 82.0)
			var ap := _find_anim_player(p_n)
			if ap and ap.has_animation("parrot_A_"):
				ap.get_animation("parrot_A_").loop_mode = Animation.LOOP_LINEAR
				ap.play("parrot_A_")
			_active_root.add_child(p_n)
			_anim_nodes.append({"node": p_n, "kind": "bob", "base_y": base_y, "amp": 1.1, "spd": 2.0, "ph": float(pi)})


func _build_interactives() -> void:
	_ensure_coast_coords()
	var perp := Vector2(-_pier_dir.y, _pier_dir.x)
	var p_deck := _pier_center + Vector3(0.0, 1.3, 0.0)
	var p_pav := p_deck + Vector3(_pier_dir.x * 24.0, 0.0, _pier_dir.y * 24.0)
	var p_tip := p_deck + Vector3(_pier_dir.x * 42.0, 0.0, _pier_dir.y * 42.0)
	_add_interact_box(_active_root, _lh_pos + Vector3(-5.0, 2.0, -5.0), Vector3(4.5, 4.0, 4.5), "se_lens", ConfigManager.t("d_se_lens"))
	_add_interact_box(_active_root, p_tip, Vector3(4.0, 3.6, 4.0), "se_fish", ConfigManager.t("d_se_fish"))
	_add_interact_box(_active_root, p_pav + Vector3(perp.x * 4.5, 0.0, perp.y * 4.5), Vector3(3.4, 3.4, 3.4), "se_wheel", ConfigManager.t("d_se_wheel"))
	_add_interact_box(_active_root, p_pav - Vector3(perp.x * 4.5, 0.0, perp.y * 4.5), Vector3(4.0, 3.6, 4.0), "se_seal_dock", ConfigManager.t("d_se_dock"))
	var land_p := _pier_center - Vector3(_pier_dir.x * 38.0, 0.0, _pier_dir.y * 38.0)
	var land_y := DesertMath.sample_desert_height(land_p.x, land_p.z)
	_add_altar(Vector3(land_p.x + perp.x * 12.0, land_y, land_p.z + perp.y * 12.0), "desert_altar_poker", ConfigManager.t("d_alt_poker"), Color(0.18, 0.86, 0.96))
	_add_altar(Vector3(land_p.x + perp.x * 20.0, land_y, land_p.z + perp.y * 20.0), "desert_altar_blackjack", ConfigManager.t("d_alt_blackjack"), Color(0.24, 0.92, 0.56))
	_add_altar(Vector3(land_p.x - perp.x * 12.0, land_y, land_p.z - perp.y * 12.0), "desert_altar_volleyball", ConfigManager.t("d_alt_volleyball"), Color(0.98, 0.78, 0.22))
	_add_altar(Vector3(land_p.x - perp.x * 20.0, land_y, land_p.z - perp.y * 20.0), "desert_altar_airhockey", ConfigManager.t("d_alt_airhockey"), Color(0.96, 0.42, 0.58))


func is_player_indoors(p: Vector3) -> bool:
	_ensure_coast_coords()
	return absf(p.x - _lh_pos.x) <= 5.4 and absf(p.z - _lh_pos.z) <= 5.4 and p.y >= _lh_pos.y - 0.6 and p.y <= _lh_pos.y + 8.6


func _hub_tick(delta: float) -> void:
	if _fish_cd > 0.0:
		_fish_cd = maxf(0.0, _fish_cd - delta)


func handle_interact(prop_id: String, player: Node3D, quests) -> Dictionary:
	var base := super.handle_interact(prop_id, player, quests)
	if not base.is_empty(): return base
	if prop_id == "se_lens":
		if _lens_fixed: return {"toast": ConfigManager.t("d_se_lens_done")}
		_lens_fixed = true
		if is_instance_valid(_lh_beam): _lh_beam.visible = true
		AudioSfx.play_fanfare()
		return {"chips": 120, "toast": ConfigManager.t("d_se_lens_ok")}
	elif prop_id.begins_with("se_brazier_"):
		var idx := int(prop_id.substr(11))
		if idx >= 0 and idx < 3:
			_braziers_lit[idx] = true
			AudioSfx.play_powerup()
			var cnt := (1 if _braziers_lit[0] else 0) + (1 if _braziers_lit[1] else 0) + (1 if _braziers_lit[2] else 0)
			return {"chips": 40, "toast": ConfigManager.t("d_se_brazier_ok") % cnt}
	elif prop_id == "se_fish":
		if _fish_cd > 0.0: return {"toast": ConfigManager.t("d_se_fish_wait")}
		_fish_cd = 2.0
		var fish_names := [ConfigManager.t("d_fish_1"), ConfigManager.t("d_fish_2"), ConfigManager.t("d_fish_3"), ConfigManager.t("d_fish_4"), ConfigManager.t("d_fish_5")]
		var reward := 15 + randi() % 55
		AudioSfx.play_coin()
		return {"chips": reward, "toast": ConfigManager.t("d_se_fish_ok") % [fish_names[randi() % fish_names.size()], reward]}
	elif prop_id == "se_wheel":
		var rw: int = [25, 50, 75, 100, 150][randi() % 5]
		AudioSfx.play_coin()
		return {"chips": rw, "toast": ConfigManager.t("d_se_wheel_ok") % rw}
	elif prop_id == "se_seal_dock":
		if _seal_claimed: return {"toast": ConfigManager.t("d_se_seal_done")}
		var cnt := (1 if _braziers_lit[0] else 0) + (1 if _braziers_lit[1] else 0) + (1 if _braziers_lit[2] else 0)
		if not _lens_fixed or cnt < 3:
			return {"toast": ConfigManager.t("d_se_seal_need") % cnt}
		if claim_seal(quests): return {}
	return {}
