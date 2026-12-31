extends DesertHubBase

## Hub 5 (SE): Tropical Mirage Oasis & Beach Pier Casino (Seal of Tide)
## Emerald lagoon with palms + properly scaled Flamingo/Parrot models, shoreline-anchored
## Beach Casino Pier, Grand Cape Lighthouse, Fishing, and 3 offshore coral-island braziers.

var _lens_fixed: bool = false
var _lens_step: int = 0
var _braziers_lit: Array[bool] = [false, false, false]
var _brazier_flames: Array[MeshInstance3D] = []
var _lh_beam: Node3D
var _wheel_node: Node3D
var _wheel_spinning: bool = false
var _wheel_vel: float = 0.0
var _wheel_prize: int = 0
var _disco_orbs: Array[MeshInstance3D] = []
var _fish_state: int = 0 # 0 idle, 1 waiting bite, 2 BITE!
var _fish_t: float = 0.0
var _bobber: MeshInstance3D
var _slalom_flags: Array[Dictionary] = []
var _slalom_done: bool = false
var _fish_cd: float = 0.0
var _pier_center := Vector3.ZERO
var _pier_dir := Vector2(1.0, 1.0).normalized()
var _lh_pos := Vector3.ZERO
var _island_pts: Array[Vector3] = []
var _ferry_idx: int = 0
var _vip_yacht: Node3D
var _yacht_t: float = 0.0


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
	_lh_pos = Vector3(lx, maxf(DesertMath.sample_desert_height(lx, lz), DesertMath.OCEAN_Y + 1.0) + 0.85, lz)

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

	# Emerald Oasis Lagoon surface (subdivided concentric disc so waves ripple smoothly with zero fan seam!)
	var lag_sh := load("res://shaders/water_lake.gdshader") as Shader
	var lag_mat := ShaderMaterial.new(); lag_mat.shader = lag_sh
	lag_mat.set_shader_parameter("shallow_color", Color(0.04, 0.56, 0.50, 0.72))
	lag_mat.set_shader_parameter("deep_color", Color(0.01, 0.24, 0.34, 0.92))
	lag_mat.set_shader_parameter("sky_tint", Color(0.28, 0.62, 0.80, 1.0))
	lag_mat.set_shader_parameter("wave_height", 0.08)
	var w_nor := load("res://assets/textures/pbr_custom/water_ripples/nor.png") as Texture2D
	if w_nor:
		lag_mat.set_shader_parameter("normal_tex", w_nor)
		lag_mat.set_shader_parameter("use_tex_maps", true)
	var lag_st := SurfaceTool.new(); lag_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lag_rings := 10; var lag_segs := 36
	lag_st.set_normal(Vector3.UP); lag_st.set_uv(Vector2(0.5, 0.5)); lag_st.add_vertex(Vector3.ZERO)
	for ri in range(1, lag_rings + 1):
		var rr := DesertMath.OASIS_LAG_R * (float(ri) / float(lag_rings))
		for ai in range(lag_segs):
			var aa := float(ai) * TAU / float(lag_segs)
			lag_st.set_normal(Vector3.UP)
			lag_st.set_uv(Vector2(0.5 + cos(aa) * 0.5 * (float(ri) / float(lag_rings)), 0.5 + sin(aa) * 0.5 * (float(ri) / float(lag_rings))))
			lag_st.add_vertex(Vector3(cos(aa) * rr, 0.0, sin(aa) * rr))
	for ai in range(lag_segs):
		var an := (ai + 1) % lag_segs
		lag_st.add_index(0); lag_st.add_index(1 + ai); lag_st.add_index(1 + an)
	for ri in range(1, lag_rings):
		var r0 := 1 + (ri - 1) * lag_segs
		var r1 := 1 + ri * lag_segs
		for ai in range(lag_segs):
			var an := (ai + 1) % lag_segs
			lag_st.add_index(r0 + ai); lag_st.add_index(r1 + ai); lag_st.add_index(r0 + an)
			lag_st.add_index(r1 + ai); lag_st.add_index(r1 + an); lag_st.add_index(r0 + an)
	var lag_mi := MeshInstance3D.new()
	lag_mi.mesh = lag_st.commit(); lag_mi.material_override = lag_mat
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
	_disco_orbs.clear()
	for ci in range(8):
		var ca := float(ci) * TAU / 8.0
		_add_mesh_part(pier, _cyl_mesh(0.26, 0.30, 5.4, 8), cream, Vector3(cos(ca) * 10.6, 3.8, 24.0 + sin(ca) * 10.6))
		var dom := StandardMaterial3D.new(); dom.albedo_color = Color(1.0, 0.80, 0.40); dom.emission_enabled = true; dom.emission = Color(1.0, 0.80, 0.40); dom.emission_energy_multiplier = 2.8
		var dsp := SphereMesh.new(); dsp.radius = 0.28; dsp.height = 0.56; dsp.radial_segments = 8; dsp.rings = 5
		_disco_orbs.append(_add_mesh_part(pier, dsp, dom, Vector3(cos(ca) * 10.6, 6.2, 24.0 + sin(ca) * 10.6)))
	# Real spinning 3D Wheel of Fortune mounted on a wooden pedestal stand inside pier pavilion!
	_add_mesh_part(pier, _box_mesh(Vector3(0.85, 3.0, 0.95)), dark_wood, Vector3(4.65, 2.2, 24.0))
	_wheel_node = Node3D.new(); _wheel_node.position = Vector3(4.2, 3.6, 24.0); pier.add_child(_wheel_node)
	_add_mesh_part(_wheel_node, _cyl_mesh(1.8, 1.8, 0.24, 16), gold, Vector3.ZERO, Vector3(0, 0, 90))
	for si in range(6):
		var sa := float(si) * TAU / 6.0
		_add_mesh_part(_wheel_node, _box_mesh(Vector3(0.32, 0.26, 3.3)), red_p if si % 2 == 0 else cream, Vector3.ZERO, Vector3(rad_to_deg(sa), 0, 0))
	# Fishing bobber floating off pier tip
	var bm := StandardMaterial3D.new(); bm.albedo_color = Color(1.0, 0.22, 0.16); bm.emission_enabled = true; bm.emission = Color(1.0, 0.22, 0.16); bm.emission_energy_multiplier = 1.6
	var bsp := SphereMesh.new(); bsp.radius = 0.28; bsp.height = 0.42; bsp.radial_segments = 8; bsp.rings = 5
	_bobber = _add_mesh_part(pier, bsp, bm, Vector3(0.0, -2.0, 56.0))
	_bobber.visible = false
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
	_add_interact_box(pier, Vector3(9.5, 0.8, 28.0), Vector3(4.2, 4.2, 5.6), "se_ferry", ConfigManager.t("d_se_ferry_prompt"))
	# Beach Disco Stage & speakers on sandy shore beside pier entrance
	var stg := Node3D.new(); stg.name = "BeachStage"; stg.position = Vector3(0.0, -0.4, -44.0); pier.add_child(stg)
	for sx: float in [-5.8, 5.8]:
		_add_mesh_part(stg, _box_mesh(Vector3(1.6, 3.2, 1.4)), dark_wood, Vector3(sx, 2.0, 2.0))
		_add_mesh_part(stg, _cyl_mesh(0.18, 0.22, 5.2, 6), copper, Vector3(sx, 3.4, 2.0))
	_add_mesh_part(stg, _box_mesh(Vector3(12.2, 0.45, 0.45)), gold, Vector3(0.0, 6.0, 2.0))
	# VIP Yacht anchored offshore (sails close once lighthouse + 3 braziers are lit!)
	var w_r_y := _find_waterline_r(_pier_dir)
	_vip_yacht = Node3D.new(); _vip_yacht.name = "VIPYacht"
	_vip_yacht.position = Vector3(_pier_dir.x * (w_r_y + 175.0), DesertMath.OCEAN_Y + 0.1, _pier_dir.y * (w_r_y + 175.0))
	_vip_yacht.rotation.y = atan2(-_pier_dir.x, -_pier_dir.y)
	_active_root.add_child(_vip_yacht)
	_add_mesh_part(_vip_yacht, _box_mesh(Vector3(6.8, 2.6, 18.0)), cream, Vector3(0, 1.2, 0))
	_add_mesh_part(_vip_yacht, _flat_prism_mesh(3.8, 0.4, 6.5, 4), cream, Vector3(0, 1.4, 12.2), Vector3(90, 45, 0))
	_add_mesh_part(_vip_yacht, _box_mesh(Vector3(5.6, 2.8, 8.2)), cream, Vector3(0, 3.6, -2.2))
	_add_mesh_part(_vip_yacht, _box_mesh(Vector3(5.8, 0.45, 8.4)), red_p, Vector3(0, 5.1, -2.2))
	_add_lamp_orb(_vip_yacht, Vector3(0, 6.2, -2.2), Color(1.0, 0.85, 0.35), 0.45, 3.6)
	_add_light_anchor(_pier_center + Vector3(_pier_dir.x * 24.0, 5.5, _pier_dir.y * 24.0), Color(1.0, 0.84, 0.48), 4.8, 36.0)

	# Grand Cape Lighthouse with enterable ground keeper's hall (elevated floor + bright lantern!)
	var lh := Node3D.new(); lh.name = "CapeLighthouse"; lh.position = _lh_pos
	_active_root.add_child(lh)
	_build_hollow_room(lh, Vector3(11.6, 8.6, 11.6), 0.7, 3.0, 3.4, "-x", cream, dark_wood, cream, true)
	# Interior keeper's desk, chart table, warm rug, central column, crates & bright lantern
	_add_mesh_part(lh, _box_mesh(Vector3(6.8, 0.08, 6.8)), red_p, Vector3(0.0, 0.08, 0.0))
	_add_mesh_part(lh, _cyl_mesh(1.1, 1.25, 8.6, 10), cream, Vector3(0.0, 4.3, 0.0))
	_add_mesh_part(lh, _box_mesh(Vector3(2.4, 1.0, 1.2)), dark_wood, Vector3(2.8, 0.5, -2.5))
	_add_lamp_orb(lh, Vector3(2.8, 1.25, -2.5), Color(1.0, 0.82, 0.38), 0.28, 3.8)
	_add_lamp_orb(lh, Vector3(-2.6, 5.4, -2.6), Color(1.0, 0.86, 0.48), 0.32, 3.6)
	_add_light_anchor(_lh_pos + Vector3(0.0, 4.4, 0.0), Color(1.0, 0.84, 0.52), 5.2, 22.0)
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

	# 3 Offshore Coral Island Braziers (start UNLIT — light each with E!)
	_brazier_flames.clear()
	for bi in range(3):
		var ip := _island_pts[bi]
		_add_mesh_part(_active_root, _cyl_mesh(11.0, 18.0, 4.8, 14), sand_m, ip - Vector3(0.0, 2.0, 0.0))
		_add_static_box_col(_active_root, ip - Vector3(0.0, 1.0, 0.0), Vector3(20.0, 2.4, 20.0))
		_add_mesh_part(_active_root, _cyl_mesh(1.1, 1.7, 2.8, 8), gold, ip + Vector3(0.0, 1.6, 0.0))
		var fire_m := StandardMaterial3D.new()
		fire_m.albedo_color = Color(0.25, 0.22, 0.20)
		fire_m.emission_enabled = true; fire_m.emission = Color(1.0, 0.48, 0.08); fire_m.emission_energy_multiplier = 0.0
		var orb := SphereMesh.new(); orb.radius = 0.92; orb.height = 1.9; orb.radial_segments = 10; orb.rings = 6
		_add_mesh_part(_active_root, orb, fire_m, ip + Vector3(0.0, 3.4, 0.0))
		_brazier_flames.append(_active_root.get_child(_active_root.get_child_count() - 1) as MeshInstance3D)
		_add_interact_box(_active_root, ip + Vector3(0.0, 2.0, 0.0), Vector3(3.4, 3.6, 3.4), "se_brazier_%d" % bi, ConfigManager.t("d_se_brazier_prompt") % (bi + 1))
		_add_interact_box(_active_root, ip + Vector3(-4.5, 1.8, 0.0), Vector3(3.8, 3.4, 3.8), "se_ferry", ConfigManager.t("d_se_ferry_next"))

	# Beach Horse Slalom Flags along sandy shoreline (ride through all 5 on DesertHorse!)
	_slalom_flags.clear()
	var perp_s := Vector2(-_pier_dir.y, _pier_dir.x)
	var wr_s := _find_waterline_r(_pier_dir)
	for fi in range(5):
		var lat := lerpf(-68.0, 68.0, float(fi) / 4.0)
		var rr := wr_s - (24.0 if fi % 2 == 0 else 44.0)
		var fx := _pier_dir.x * rr + perp_s.x * lat
		var fz := _pier_dir.y * rr + perp_s.y * lat
		var fy := DesertMath.sample_desert_height(fx, fz)
		_add_mesh_part(_active_root, _cyl_mesh(0.09, 0.12, 5.2, 6), cream, Vector3(fx, fy + 2.6, fz))
		var fm := _add_mesh_part(_active_root, _box_mesh(Vector3(2.2, 1.1, 0.12)), red_p if fi % 2 == 0 else gold, Vector3(fx + 1.1, fy + 4.8, fz))
		_slalom_flags.append({"pos": Vector3(fx, fy, fz), "node": fm, "done": false})
	# Batch static pier, lighthouse, and island/brazier meshes (preserves all animated nodes & shaders!)
	var skip_pier: Array = [_wheel_node, _bobber]
	for orb in _disco_orbs:
		skip_pier.append(orb)
	DesertHubBase.batch_static_meshes(pier, skip_pier)
	DesertHubBase.batch_static_meshes(lh, [_lh_beam])
	DesertHubBase._add_box_occluder(lh, Vector3(8.5, 40.0, 8.5), Vector3(0.0, 29.5, 0.0))
	var skip_root: Array = [pier, lh, _vip_yacht]
	for bf in _brazier_flames:
		skip_root.append(bf)
	for fl_d: Dictionary in _slalom_flags:
		skip_root.append(fl_d["node"])
	DesertHubBase.batch_static_meshes(_active_root, skip_root)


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
			_populate_mm(_active_root, "OasisReeds", rm, null, r_tfs, 220.0, false)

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

	# Swimming Ducks & floating Water Lilies inside the emerald Oasis Lagoon!
	var duck_sc := load("res://assets/models/animals/Duck.glb") as PackedScene
	if duck_sc:
		for di in range(5):
			var da := float(di) * TAU / 5.0 + 0.3
			var dr := 26.0 + float(di % 3) * 16.0
			var dn := duck_sc.instantiate() as Node3D
			dn.scale = Vector3.ONE * 0.0052
			_hide_lod1(dn)
			dn.position = Vector3(DesertMath.OASIS_CENTER.x + cos(da) * dr, DesertMath.OASIS_WATER_Y + 0.06, DesertMath.OASIS_CENTER.y + sin(da) * dr)
			dn.rotation.y = -(da + PI * 0.5) # Duck.glb faces +X -> align nose to CCW swim tangent!
			_active_root.add_child(dn)
			_anim_nodes.append({"node": dn, "kind": "bob", "base_y": DesertMath.OASIS_WATER_Y + 0.06, "amp": 0.08, "spd": 2.2, "ph": float(di) * 1.3})
	var lily_sc := load("res://assets/models/generated/flora/water_lily.glb") as PackedScene
	if lily_sc:
		var tmp_l := lily_sc.instantiate()
		var lm_w: Mesh = null
		var stk: Array[Node] = [tmp_l]
		while not stk.is_empty():
			var nd: Node = stk.pop_back()
			if nd is MeshInstance3D:
				lm_w = (nd as MeshInstance3D).mesh; break
			for ch in nd.get_children(): stk.append(ch)
		tmp_l.queue_free()
		if lm_w:
			var l_tfs: Array[Transform3D] = []
			for li in range(28):
				var la := rng.randf() * TAU
				var lr := rng.randf_range(18.0, DesertMath.OASIS_LAG_R - 14.0)
				l_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3.ONE * rng.randf_range(1.2, 2.2)), Vector3(DesertMath.OASIS_CENTER.x + cos(la) * lr, DesertMath.OASIS_WATER_Y + 0.08, DesertMath.OASIS_CENTER.y + sin(la) * lr)))
			_populate_mm(_active_root, "OasisLilies", lm_w, null, l_tfs, 200.0, false)

	# Visible schooling reef fish swimming beneath the Beach Casino Pier tip!
	var fish_paths := ["res://assets/models/generated/fish/fish_gold.glb", "res://assets/models/generated/fish/fish_koi.glb", "res://assets/models/generated/fish/fish_perch.glb"]
	var p_tip := _pier_center + Vector3(_pier_dir.x * 46.0, 0.0, _pier_dir.y * 46.0)
	var school := Node3D.new(); school.name = "ReefFishSchool"
	school.position = Vector3(p_tip.x, DesertMath.OCEAN_Y - 0.10, p_tip.z)
	_active_root.add_child(school)
	_anim_nodes.append({"node": school, "kind": "spin", "spd": 0.24})
	for fi in range(9):
		var fp_glb := load(fish_paths[fi % fish_paths.size()]) as PackedScene
		if fp_glb:
			var fsh := fp_glb.instantiate() as Node3D
			fsh.scale = Vector3.ONE * rng.randf_range(1.9, 2.7)
			var fa := float(fi) * TAU / 9.0
			var fr := rng.randf_range(5.5, 13.5)
			fsh.position = Vector3(cos(fa) * fr, float(fi % 2) * -0.08, sin(fa) * fr)
			fsh.rotation.y = -fa
			school.add_child(fsh)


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
	# Real bobber fishing minigame!
	if _fish_state == 1:
		_fish_t -= delta
		if is_instance_valid(_bobber):
			_bobber.position.y = -2.0 + sin(_anim_t * 3.0) * 0.12
		if _fish_t <= 0.0:
			_fish_state = 2; _fish_t = 2.2
			AudioSfx.play_step("water")
			if _manager: _manager.toast_requested.emit(ConfigManager.t("d_se_fish_bite"))
	elif _fish_state == 2:
		_fish_t -= delta
		if is_instance_valid(_bobber):
			_bobber.position.y = -2.55 + sin(_anim_t * 18.0) * 0.25
		if _fish_t <= 0.0:
			_fish_state = 0
			if is_instance_valid(_bobber): _bobber.visible = false
			if _manager: _manager.toast_requested.emit(ConfigManager.t("d_se_fish_lost"))
	# Real spinning 3D Wheel of Fortune!
	if _wheel_spinning and is_instance_valid(_wheel_node):
		_wheel_node.rotate_x(_wheel_vel * delta)
		_wheel_vel = maxf(0.0, _wheel_vel - delta * 2.8)
		if _wheel_vel <= 0.08:
			_wheel_spinning = false
			AudioSfx.play_fanfare() if _wheel_prize >= 100 else AudioSfx.play_coin()
			if _manager:
				_manager.chips_awarded.emit(_wheel_prize)
				_manager.toast_requested.emit(ConfigManager.t("d_se_wheel_win") % _wheel_prize)
	# Nighttime Beach Disco pulsing RGB pavilion lanterns!
	var is_disco: bool = (_manager != null and bool(_manager.is_desert_night_or_storm()))
	var cnt_b := (1 if _braziers_lit[0] else 0) + (1 if _braziers_lit[1] else 0) + (1 if _braziers_lit[2] else 0)
	if is_instance_valid(_vip_yacht) and _lens_fixed and cnt_b >= 3 and _yacht_t < 1.0:
		_yacht_t = minf(1.0, _yacht_t + delta * 0.14)
		var wr_y := _find_waterline_r(_pier_dir)
		var yp := lerpf(wr_y + 175.0, wr_y + 62.0, _yacht_t)
		_vip_yacht.position.x = _pier_dir.x * yp
		_vip_yacht.position.z = _pier_dir.y * yp
	for di in range(_disco_orbs.size()):
		var dm := _disco_orbs[di].material_override as StandardMaterial3D
		if dm:
			if is_disco:
				var c := Color.from_hsv(fmod(_anim_t * 0.65 + float(di) * 0.125, 1.0), 0.92, 1.0)
				dm.albedo_color = c; dm.emission = c; dm.emission_energy_multiplier = 3.8
			else:
				dm.albedo_color = Color(1.0, 0.80, 0.40); dm.emission = Color(1.0, 0.80, 0.40); dm.emission_energy_multiplier = 2.0
	# Beach Horse Slalom check
	if not _slalom_done and _manager:
		var focus: Node3D = _manager._horse if (_manager._horse and _manager._horse.active) else _manager._player
		if focus:
			var done_n := 0
			for fl: Dictionary in _slalom_flags:
				if bool(fl["done"]):
					done_n += 1
				elif Vector2(focus.global_position.x - (fl["pos"] as Vector3).x, focus.global_position.z - (fl["pos"] as Vector3).z).length() < 5.5:
					fl["done"] = true
					done_n += 1
					(fl["node"] as Node3D).visible = false
					AudioSfx.play_coin()
					_manager.toast_requested.emit(ConfigManager.t("d_se_slalom_flag") % done_n)
			if done_n >= 5:
				_slalom_done = true
				_manager.chips_awarded.emit(160)
				AudioSfx.play_fanfare()
				_manager.toast_requested.emit(ConfigManager.t("d_se_slalom_win"))


func _capture_state() -> void:
	var sf: Array[bool] = []
	for fl: Dictionary in _slalom_flags:
		sf.append(bool(fl["done"]))
	_state = {
		"lens_fixed": _lens_fixed,
		"lens_step": _lens_step,
		"braziers_lit": _braziers_lit.duplicate(),
		"slalom_done": _slalom_done,
		"slalom_flags_done": sf,
	}


func _restore_state() -> void:
	_lens_fixed = bool(_state.get("lens_fixed", _lens_fixed))
	_lens_step = int(_state.get("lens_step", _lens_step))
	if is_instance_valid(_lh_beam):
		_lh_beam.visible = _lens_fixed
	if _state.has("braziers_lit") and _state["braziers_lit"] is Array:
		var bl: Array = _state["braziers_lit"]
		for bi in range(mini(3, bl.size())):
			_braziers_lit[bi] = bool(bl[bi])
			if _braziers_lit[bi] and bi < _brazier_flames.size() and is_instance_valid(_brazier_flames[bi]):
				var fm := _brazier_flames[bi].material_override as StandardMaterial3D
				if fm:
					fm.albedo_color = Color(1.0, 0.56, 0.14); fm.emission_energy_multiplier = 4.2
	_slalom_done = bool(_state.get("slalom_done", _slalom_done))
	if _state.has("slalom_flags_done") and _state["slalom_flags_done"] is Array:
		var sf: Array = _state["slalom_flags_done"]
		for fi in range(mini(_slalom_flags.size(), sf.size())):
			_slalom_flags[fi]["done"] = bool(sf[fi])
			if bool(sf[fi]) and is_instance_valid(_slalom_flags[fi]["node"]):
				(_slalom_flags[fi]["node"] as Node3D).visible = false
	var cnt_b := (1 if _braziers_lit[0] else 0) + (1 if _braziers_lit[1] else 0) + (1 if _braziers_lit[2] else 0)
	if _lens_fixed and cnt_b >= 3 and is_instance_valid(_vip_yacht):
		_yacht_t = 1.0
		var wr_y := _find_waterline_r(_pier_dir)
		_vip_yacht.position.x = _pier_dir.x * (wr_y + 62.0)
		_vip_yacht.position.z = _pier_dir.y * (wr_y + 62.0)


func handle_interact(prop_id: String, player: Node3D, quests) -> Dictionary:
	var base := super.handle_interact(prop_id, player, quests)
	if not base.is_empty(): return base
	if prop_id == "se_lens":
		if _lens_fixed: return {"toast": ConfigManager.t("d_se_lens_done")}
		_lens_step += 1
		if _lens_step < 3:
			AudioSfx.play_ui_click()
			return {"toast": ConfigManager.t("d_se_lens_step") % _lens_step}
		_lens_fixed = true
		if is_instance_valid(_lh_beam): _lh_beam.visible = true
		AudioSfx.play_fanfare()
		return {"chips": 140, "toast": ConfigManager.t("d_se_lens_ok")}
	elif prop_id.begins_with("se_brazier_"):
		var idx := int(prop_id.substr(11))
		if idx >= 0 and idx < 3:
			if _braziers_lit[idx]: return {"toast": ConfigManager.t("d_se_brazier_on") % (idx + 1)}
			_braziers_lit[idx] = true
			if idx < _brazier_flames.size():
				var fm := _brazier_flames[idx].material_override as StandardMaterial3D
				if fm:
					fm.albedo_color = Color(1.0, 0.56, 0.14); fm.emission_energy_multiplier = 4.2
			AudioSfx.play_powerup()
			var cnt := (1 if _braziers_lit[0] else 0) + (1 if _braziers_lit[1] else 0) + (1 if _braziers_lit[2] else 0)
			return {"chips": 45, "toast": ConfigManager.t("d_se_brazier_lit") % [idx + 1, cnt]}
	elif prop_id == "se_fish":
		if _fish_state == 0:
			if _fish_cd > 0.0: return {"toast": ConfigManager.t("d_se_fish_wait")}
			_fish_state = 1; _fish_t = randf_range(1.6, 3.0)
			if is_instance_valid(_bobber): _bobber.visible = true
			AudioSfx.play_step("water")
			return {"toast": ConfigManager.t("d_se_fish_cast")}
		elif _fish_state == 1:
			_fish_state = 0; _fish_cd = 1.0
			if is_instance_valid(_bobber): _bobber.visible = false
			return {"toast": ConfigManager.t("d_se_fish_early")}
		else:
			_fish_state = 0; _fish_cd = 1.5
			if is_instance_valid(_bobber): _bobber.visible = false
			var fish_names := [ConfigManager.t("d_fish_1"), ConfigManager.t("d_fish_2"), ConfigManager.t("d_fish_3"), ConfigManager.t("d_fish_4"), ConfigManager.t("d_fish_5")]
			var reward := 55 + randi() % 85
			AudioSfx.play_fanfare()
			return {"chips": reward, "toast": ConfigManager.t("d_se_fish_ok") % [fish_names[randi() % fish_names.size()], reward]}
	elif prop_id == "se_ferry":
		_ensure_coast_coords()
		_ferry_idx = (_ferry_idx + 1) % 4
		if _ferry_idx == 0:
			player.global_position = _pier_center + Vector3(0.0, 1.8, 0.0)
			AudioSfx.play_step("water")
			return {"toast": ConfigManager.t("d_se_ferry_pier")}
		var ip_f := _island_pts[_ferry_idx - 1]
		player.global_position = ip_f + Vector3(0.0, 2.4, 0.0)
		AudioSfx.play_step("water")
		return {"toast": ConfigManager.t("d_se_ferry_isle") % _ferry_idx}
	elif prop_id == "se_wheel":
		if _wheel_spinning: return {"toast": ConfigManager.t("d_se_wheel_busy")}
		_wheel_prize = [25, 50, 75, 100, 150, 200][randi() % 6]
		_wheel_vel = randf_range(8.5, 12.5); _wheel_spinning = true
		AudioSfx.play_ui_click()
		return {"toast": ConfigManager.t("d_se_wheel_go")}
	elif prop_id == "se_seal_dock":
		if _seal_claimed: return {"toast": ConfigManager.t("d_se_seal_done")}
		var cnt := (1 if _braziers_lit[0] else 0) + (1 if _braziers_lit[1] else 0) + (1 if _braziers_lit[2] else 0)
		if not _lens_fixed or cnt < 3:
			return {"toast": ConfigManager.t("d_se_seal_need") % cnt}
		if claim_seal(quests): return {}
	return {}
