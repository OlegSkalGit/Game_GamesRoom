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
var _drag_state: String = "" # "", "countdown", "go"
var _drag_t: float = 0.0
var _drag_lights: Array[MeshInstance3D] = []
var _slot_spinning: bool = false
var _slot_t: float = 0.0
var _slot_stage: int = 0
var _slot_reels: Array[String] = ["7", "7", "7"]
var _slot_lamp: MeshInstance3D
var _jump_hooked: bool = false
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
	# Retro Slot-777 cabinet with 3 real 3D cylinder reels, side pull-lever & glowing marquee!
	_add_mesh_part(cafe, _box_mesh(Vector3(2.2, 2.5, 1.1)), orange, Vector3(0.2, 1.25, -5.2))
	_add_mesh_part(cafe, _box_mesh(Vector3(1.8, 0.45, 0.25)), cream, Vector3(0.2, 2.35, -4.62))
	for ri in range(3):
		var rx := -0.35 + float(ri) * 0.55
		var reel := _add_mesh_part(cafe, _cyl_mesh(0.24, 0.24, 0.40, 10), cream, Vector3(rx, 1.55, -4.66), Vector3(0, 0, 90))
		_anim_nodes.append({"node": reel, "kind": "spin_x", "spd": 0.45 + float(ri) * 0.15})
	_add_mesh_part(cafe, _cyl_mesh(0.05, 0.06, 0.9, 6), steel, Vector3(1.42, 1.55, -5.0), Vector3(18, 0, 0))
	_slot_lamp = _add_mesh_part(cafe, SphereMesh.new(), _make_matte("travertine", Color(1.0, 0.86, 0.24), Vector3.ONE, 0.4), Vector3(1.42, 2.02, -4.85))
	var sl_sp := SphereMesh.new(); sl_sp.radius = 0.18; sl_sp.height = 0.36; sl_sp.radial_segments = 8; sl_sp.rings = 5
	_slot_lamp.mesh = sl_sp
	var sl_m := StandardMaterial3D.new(); sl_m.albedo_color = Color(1.0, 0.86, 0.24); sl_m.emission_enabled = true; sl_m.emission = Color(1.0, 0.86, 0.24); sl_m.emission_energy_multiplier = 3.2
	_slot_lamp.material_override = sl_m
	# Outdoor Retro Drive-In Movie Screen facing the DuneCafe terrace (0 KB procedural sunset cinema frame + back steel trusses!)
	_add_mesh_part(cafe, _box_mesh(Vector3(16.0, 8.8, 0.7)), steel, Vector3(0.0, 7.6, 26.0))
	var scr_img := Image.create(128, 64, false, Image.FORMAT_RGB8)
	for sy in range(64):
		var v := float(sy) / 63.0
		var sky_c := Color(0.14, 0.10, 0.34).lerp(Color(0.98, 0.38, 0.16), smoothstep(0.0, 0.62, v)) if v < 0.66 else Color(0.98, 0.72, 0.24).lerp(Color(0.28, 0.10, 0.18), smoothstep(0.66, 1.0, v))
		for sx in range(128):
			var u := float(sx) / 127.0
			var c := sky_c
			if Vector2((u - 0.5) * 2.0, v - 0.54).length() < 0.24 and v < 0.68:
				c = Color(1.0, 0.94, 0.50)
			if v >= 0.66:
				var dune := 0.67 + sin(u * 8.5) * 0.045 + cos(u * 15.0) * 0.025
				if v >= dune: c = Color(0.11, 0.06, 0.12)
			scr_img.set_pixel(sx, sy, c)
	var scr_tex := ImageTexture.create_from_image(scr_img)
	var scr_mat := StandardMaterial3D.new()
	scr_mat.albedo_texture = scr_tex; scr_mat.emission_enabled = true; scr_mat.emission_texture = scr_tex; scr_mat.emission_energy_multiplier = 0.95
	scr_mat.roughness = 0.42
	var scr_q := QuadMesh.new(); scr_q.size = Vector2(14.8, 7.6)
	_add_mesh_part(cafe, scr_q, scr_mat, Vector3(0.0, 7.6, 25.60), Vector3(0, 180, 0))
	# Structural diagonal X-brace steel trusses tucked cleanly behind screen frame + concrete footings
	for sx_t: float in [-4.2, 0.0, 4.2]:
		_add_mesh_part(cafe, _box_mesh(Vector3(0.26, 7.2, 0.26)), steel, Vector3(sx_t, 7.6, 26.46), Vector3(0, 0, 22))
		_add_mesh_part(cafe, _box_mesh(Vector3(0.26, 7.2, 0.26)), steel, Vector3(sx_t, 7.6, 26.46), Vector3(0, 0, -22))
	for px_s: float in [-6.5, 6.5]:
		_add_mesh_part(cafe, _box_mesh(Vector3(0.85, 5.8, 0.85)), steel, Vector3(px_s, 1.4, 26.25))
		_add_mesh_part(cafe, _box_mesh(Vector3(1.8, 1.2, 1.8)), concrete, Vector3(px_s, -0.6, 26.25))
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
		if gx < 0.0:
			_add_mesh_part(gate, _box_mesh(Vector3(0.45, 7.6, 2.1)), steel, Vector3(0.85, 8.6, 0.0), Vector3.ZERO, true)
			_drag_lights.clear()
			for li in range(3):
				var lm := StandardMaterial3D.new(); lm.albedo_color = Color(0.25, 0.25, 0.28); lm.emission_enabled = true; lm.emission = Color(0.1, 0.1, 0.1); lm.emission_energy_multiplier = 0.5
				var lsp := SphereMesh.new(); lsp.radius = 0.85; lsp.height = 1.7; lsp.radial_segments = 10; lsp.rings = 6
				var lmi := _add_mesh_part(gate, lsp, lm, Vector3(1.4, 10.6 - float(li) * 2.1, 0.0))
				_drag_lights.append(lmi)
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
	# Batch static cafe & hub architecture + occluders inside solid diner back wall & Drive-In screen
	var skip_cafe: Array = [_slot_lamp]
	for an: Dictionary in _anim_nodes:
		skip_cafe.append(an["node"])
	DesertHubBase.batch_static_meshes(cafe, skip_cafe)
	DesertHubBase._add_box_occluder(cafe, Vector3(19.0, 5.8, 0.45), Vector3(0.0, 3.0, -6.5))
	DesertHubBase._add_box_occluder(cafe, Vector3(15.6, 8.4, 0.5), Vector3(0.0, 7.6, 26.0))
	var skip_s: Array = [cafe, _cp_marker]
	for dl in _drag_lights:
		skip_s.append(dl)
	for an: Dictionary in _anim_nodes:
		skip_s.append(an["node"])
	DesertHubBase.batch_static_meshes(_active_root, skip_s)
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
		_ai_buggies.append({"node": b_node, "ang": float(bi) * TAU / 3.0, "spd": 0.13 + float(bi) * 0.015, "prog": 0.0, "finished": false})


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
		r_tfs.append(Transform3D(Basis.from_euler(Vector3(0, rng.randf() * TAU, 0)).scaled(Vector3.ONE * sc), Vector3(rx, DesertMath.sample_desert_height(rx, rz) - sc * 0.65, rz)))
	if rm:
		var tmp := rm.instantiate()
		var mi := _find_first_mesh(tmp)
		if mi:
			_populate_mm(_active_root, "SouthRocks", mi, _make_matte("travertine", Color(0.82, 0.64, 0.42), Vector3(0.45, 0.45, 0.45), 0.94, true), r_tfs, 360.0, false)
			var rock_sb := StaticBody3D.new(); rock_sb.name = "SouthRockCols"; rock_sb.collision_layer = 1; rock_sb.collision_mask = 0
			for tf: Transform3D in r_tfs:
				var cs := CollisionShape3D.new(); var sp := SphereShape3D.new(); sp.radius = tf.basis.x.length() * 1.15; cs.shape = sp; cs.position = tf.origin + Vector3(0.0, tf.basis.y.length() * 0.65, 0.0); rock_sb.add_child(cs)
			_active_root.add_child(rock_sb)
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
	_add_interact_box(_active_root, Vector3(-378.0, DesertMath.SALT_Y + 2.0, 860.0), Vector3(4.8, 3.8, 6.0), "s_drag_start", ConfigManager.t("d_s_drag_prompt"))
	_add_interact_box(_active_root, Vector3(12.2, cy + 1.5, 515.4), Vector3(2.8, 2.8, 2.4), "s_slot_777", ConfigManager.t("d_s_slot"))
	# Winner Podium Seal pedestal
	var p_pos := Vector3(28.0, 14.0, 526.0)
	_add_mesh_part(_active_root, _box_mesh(Vector3(3.2, 1.4, 3.2)), _make_gold(), p_pos + Vector3(0, 0.3, 0))
	_add_interact_box(_active_root, p_pos + Vector3(0, 1.6, 0), Vector3(3.4, 3.0, 3.4), "s_seal_podium", ConfigManager.t("d_s_seal_podium"))
	# Minigame Altars at Cafe
	_add_altar(Vector3(-4.0, 14.0, 520.0), "desert_altar_tanks", ConfigManager.t("d_alt_tanks"), Color(1.0, 0.45, 0.16))
	_add_altar(Vector3(-4.0, 14.0, 526.0), "desert_altar_arkanoid", ConfigManager.t("d_alt_arkanoid"), Color(0.24, 0.92, 1.0))
	_add_altar(Vector3(-4.0, 14.0, 532.0), "desert_altar_soccer", ConfigManager.t("d_alt_soccer"), Color(0.32, 0.94, 0.45))


func _set_drag_light(idx: int, col: Color, energy: float) -> void:
	if idx < 0 or idx >= _drag_lights.size(): return
	var lm := _drag_lights[idx].material_override as StandardMaterial3D
	if lm:
		lm.albedo_color = col; lm.emission = col; lm.emission_energy_multiplier = energy


func _hub_tick(delta: float) -> void:
	var buggy: DesertBuggy = _manager.get_buggy() if _manager else null
	if buggy and not _jump_hooked:
		_jump_hooked = true
		buggy.jump_landed.connect(func(dist: float, peak_h: float):
			if _manager and dist >= 10.0:
				var bonus := clampi(int(dist * 1.6 + peak_h * 4.0), 15, 140)
				_manager.chips_awarded.emit(bonus)
				_manager.toast_requested.emit(ConfigManager.t("d_s_jump_bonus") % [dist, peak_h, bonus])
		)

	# 3-AI Rally Buggies (simultaneous race tracking when _rally_active!)
	for ai: Dictionary in _ai_buggies:
		var spd := float(ai["spd"])
		if _rally_active:
			var dp := spd * delta
			ai["ang"] = float(ai["ang"]) + dp
			ai["prog"] = float(ai["prog"]) + dp
			if float(ai["prog"]) >= TAU * 3.0:
				ai["finished"] = true
		else:
			ai["ang"] = float(ai["ang"]) + spd * delta
		var a := float(ai["ang"])
		var ax := 20.0 + cos(a) * 240.0; var az := 680.0 + sin(a) * 145.0
		var n := ai["node"] as Node3D
		n.global_position = Vector3(ax, DesertMath.sample_desert_height(ax, az), az)
		n.rotation.y = -a

	# Animated 3-reel Slot-777 machine in DuneCafe
	if _slot_spinning:
		_slot_t += delta
		if is_instance_valid(_slot_lamp):
			var sm := _slot_lamp.material_override as StandardMaterial3D
			if sm:
				sm.emission = Color.from_hsv(fmod(_slot_t * 2.8, 1.0), 0.9, 1.0)
				sm.emission_energy_multiplier = 4.5
		if _slot_stage == 0 and _slot_t >= 0.45:
			_slot_stage = 1; AudioSfx.play_ui_click()
			if _manager: _manager.toast_requested.emit(ConfigManager.t("d_s_slot_r1") % _slot_reels[0])
		elif _slot_stage == 1 and _slot_t >= 0.95:
			_slot_stage = 2; AudioSfx.play_ui_click()
			if _manager: _manager.toast_requested.emit(ConfigManager.t("d_s_slot_r2") % [_slot_reels[0], _slot_reels[1]])
		elif _slot_stage == 2 and _slot_t >= 1.45:
			_slot_spinning = false
			var payout := 220 if (_slot_reels[0] == _slot_reels[1] and _slot_reels[1] == _slot_reels[2]) else (55 if (_slot_reels[0] == _slot_reels[1] or _slot_reels[1] == _slot_reels[2] or _slot_reels[0] == _slot_reels[2]) else 10)
			if payout >= 220: AudioSfx.play_fanfare()
			else: AudioSfx.play_coin()
			if _manager:
				_manager.chips_awarded.emit(payout)
				_manager.toast_requested.emit(ConfigManager.t("d_s_slot_done") % [_slot_reels[0], _slot_reels[1], _slot_reels[2], payout])

	var focus: Node3D = buggy if (buggy and buggy.active) else (_manager._player if _manager else null)
	if focus == null:
		return
	var fp := focus.global_position

	# Real Drag Strip 3-2-1-GO Light Tree countdown & 800m finish trap!
	if _drag_state == "countdown":
		_drag_t += delta
		if _drag_t < 1.0:
			_set_drag_light(0, Color(1.0, 0.14, 0.12), 4.0)
			_set_drag_light(1, Color(0.2, 0.2, 0.2), 0.3)
			_set_drag_light(2, Color(0.2, 0.2, 0.2), 0.3)
		elif _drag_t < 2.0:
			_set_drag_light(0, Color(0.2, 0.2, 0.2), 0.3)
			_set_drag_light(1, Color(1.0, 0.72, 0.10), 4.0)
		elif _drag_t < 3.0:
			_set_drag_light(1, Color(0.2, 0.2, 0.2), 0.3)
			_set_drag_light(2, Color(0.18, 0.98, 0.34), 4.6)
			_drag_state = "go"; _drag_t = 0.0
			AudioSfx.play_fanfare()
			if _manager: _manager.toast_requested.emit(ConfigManager.t("d_s_drag_go"))
	elif _drag_state == "go":
		_drag_t += delta
		if fp.x >= 382.0 and absf(fp.z - 860.0) < 22.0:
			_drag_state = ""
			var pk := buggy.get_peak_speed() if buggy else 0.0
			if not _drag_done and pk >= 34.0:
				_drag_done = true
				if buggy: buggy.set_turbo_unlocked(true)
			var rw := clampi(int(260.0 - _drag_t * 6.0), 80, 220)
			AudioSfx.play_fanfare()
			if _manager:
				_manager.chips_awarded.emit(rw)
				_manager.toast_requested.emit(ConfigManager.t("d_s_drag_finish") % [_drag_t, pk, rw])
		elif _drag_t > 45.0:
			_drag_state = ""
			if _manager: _manager.toast_requested.emit(ConfigManager.t("d_s_drag_timeout"))

	# Drag strip speed trap bonus (even outside countdown)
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

	# Active Rally checkpoint loop with live race placement vs 3 AI rivals!
	if _rally_active:
		_rally_t += delta
		var target := _rally_pts[_rally_cp]
		_cp_marker.visible = true
		_cp_marker.global_position = target + Vector3(0, 5.5, 0)
		var p_prog := ((float(_rally_lap - 1) * float(_rally_pts.size()) + float(_rally_cp)) / float(_rally_pts.size())) * TAU
		if Vector2(fp.x - target.x, fp.z - target.z).length() < 18.0:
			AudioSfx.play_coin()
			_rally_cp += 1
			if _rally_cp >= _rally_pts.size():
				_rally_cp = 0
				_rally_lap += 1
				var place := 1
				for ai: Dictionary in _ai_buggies:
					if float(ai["prog"]) > p_prog:
						place += 1
				if _rally_lap > 3:
					_rally_active = false
					_rally_done = true
					_cp_marker.visible = false
					if buggy and place <= 2: buggy.set_turbo_unlocked(true)
					var prize := 350 if place == 1 else (220 if place == 2 else 110)
					AudioSfx.play_fanfare()
					if _manager:
						_manager.chips_awarded.emit(prize)
						_manager.toast_requested.emit(ConfigManager.t("d_s_rally_finish") % [place, _rally_t, prize])
				elif _manager:
					_manager.toast_requested.emit("%s • #%d/4" % [ConfigManager.t("d_s_rally_lap") % _rally_lap, place])


func _capture_state() -> void:
	var hd: Array[bool] = []
	for hp: Dictionary in _hoops:
		hd.append(bool(hp["done"]))
	_state = {
		"rally_done": _rally_done,
		"drag_done": _drag_done,
		"hoops_done": hd,
	}


func _restore_state() -> void:
	_rally_done = bool(_state.get("rally_done", _rally_done))
	_drag_done = bool(_state.get("drag_done", _drag_done))
	if (_rally_done or _drag_done) and _manager:
		var bg: DesertBuggy = _manager.get_buggy()
		if bg: bg.set_turbo_unlocked(true)
	if _state.has("hoops_done") and _state["hoops_done"] is Array:
		var hd: Array = _state["hoops_done"]
		for hi in range(mini(_hoops.size(), hd.size())):
			_hoops[hi]["done"] = bool(hd[hi])
			if bool(hd[hi]) and is_instance_valid(_hoops[hi]["node"]):
				(_hoops[hi]["node"] as Node3D).visible = false


func handle_interact(prop_id: String, player: Node3D, quests) -> Dictionary:
	var base := super.handle_interact(prop_id, player, quests)
	if not base.is_empty(): return base
	match prop_id:
		"s_rally_start":
			_rally_active = true; _rally_cp = 0; _rally_lap = 1; _rally_t = 0.0
			for bi in range(_ai_buggies.size()):
				_ai_buggies[bi]["ang"] = -0.06 * float(bi + 1)
				_ai_buggies[bi]["prog"] = -0.06 * float(bi + 1)
				_ai_buggies[bi]["finished"] = false
			_cp_marker.visible = true
			AudioSfx.play_powerup()
			return {"toast": ConfigManager.t("d_s_rally_go")}
		"s_drag_start":
			_drag_state = "countdown"; _drag_t = 0.0
			AudioSfx.play_ui_click()
			return {"toast": ConfigManager.t("d_s_drag_wait")}
		"s_slot_777":
			if _slot_spinning:
				return {"toast": ConfigManager.t("d_s_slot_busy")}
			var syms := ["🍒", "🍋", "⭐", "💎", "7️⃣"]
			_slot_reels = [syms[randi() % syms.size()], syms[randi() % syms.size()], syms[randi() % syms.size()]]
			_slot_spinning = true; _slot_t = 0.0; _slot_stage = 0
			AudioSfx.play_ui_click()
			return {"toast": ConfigManager.t("d_s_slot_spin")}
		"s_seal_podium":
			if _seal_claimed:
				return {"toast": ConfigManager.t("d_s_seal_done")}
			if _rally_done or _drag_done:
				if claim_seal(quests):
					return {}
			return {"toast": ConfigManager.t("d_s_seal_lock")}
	return {}
