extends DesertHubBase

## Hub 7 (NE): Wind Ridge & Glider Park (Seal of Wind)
## Accessible Windmill Launch Tower facing NE arches (no blade/beacon clipping!),
## climbable timber stairs to gallery balcony + binocular, 5 ridge companion windmills (6 total),
## 7 curved sandstone sea arches along cliffs/shallows linked by full rope suspension bridges
## directly to the reachable Sea Spire "Eagle Nest".

var _arches_cleared: Dictionary = {}
var _thermals: Array[Dictionary] = []
var _chimes: Array[Dictionary] = []
var _sway_flags: Array[Node3D] = []
var _spire_pos := Vector3(1560.0, 19.0, -1528.0)
var _super_thermal_pos := Vector3(1552.0, 44.5, -1522.0)


func _arch_point(ai: int) -> Vector3:
	var u := float(ai) / 6.0
	var ax := lerpf(1235.0, 1495.0, u)
	var az := lerpf(-1235.0, -1472.0, u)
	var gy := maxf(DesertMath.sample_desert_height(ax, az), DesertMath.OCEAN_Y)
	var ay := maxf(gy + 1.5, lerpf(38.0, 26.0, u))
	return Vector3(ax, ay, az)


func _build_proxy() -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ai in range(7):
		var ap := _arch_point(ai)
		_add_proxy_box(st, ap + Vector3(0.0, 19.0, 0.0), Vector3(36, 7, 10), Color(0.84, 0.66, 0.44), Vector3(0, -45, 0))
	_add_proxy_cyl(st, _spire_pos, 10, 16, 44, Color(0.76, 0.62, 0.46), 8)
	_commit_proxy(st)


func _build_curved_arch(arch: Node3D, rock: Material, span_r: float, base_drop: float) -> void:
	for sx: float in [-span_r, span_r]:
		_add_mesh_part(arch, _flat_prism_mesh(6.8, 4.6, base_drop + 16.0, 6), rock, Vector3(sx, 8.0 - base_drop * 0.5, 0.0), Vector3.ZERO, true)
		_add_static_box_col(arch, Vector3(sx, 8.0 - base_drop * 0.5, 0.0), Vector3(9.0, base_drop + 16.0, 9.0))
	var segs := 7
	for si in range(segs):
		var a := lerpf(-0.42 * PI, 0.42 * PI, float(si) / float(segs - 1))
		var px := sin(a) * (span_r * 0.94)
		var py := 12.0 + cos(a) * 14.0
		var tilt_deg := -rad_to_deg(a)
		_add_mesh_part(arch, _box_mesh(Vector3(10.8, 6.2, 9.6)), rock, Vector3(px, py, 0.0), Vector3(0.0, 0.0, tilt_deg), si % 2 == 0)


func _build_rope_bridge(p_a: Vector3, p_b: Vector3, wood: Material, wood_d: Material, rope: Material, orange: Material) -> void:
	var d := p_b - p_a
	var length := d.length()
	var br := Node3D.new()
	br.position = (p_a + p_b) * 0.5
	_active_root.add_child(br)
	br.look_at(p_b, Vector3.UP)
	# Walkable flat deck + fixed static collision (never rotated per frame so Jolt stays rock solid!)
	_add_mesh_part(br, _box_mesh(Vector3(4.4, 0.5, length + 0.8)), wood, Vector3.ZERO, Vector3.ZERO, false)
	_add_static_box_col(br, Vector3.ZERO, Vector3(4.6, 0.55, length + 1.2))
	# Anchor pylons at both ends grounded downward + side rope handrails & vertical stanchions
	var n_posts := maxi(3, int(length / 12.0) + 1)
	for pi in range(n_posts):
		var pz := lerpf(-length * 0.5, length * 0.5, float(pi) / float(n_posts - 1))
		for sx: float in [-2.05, 2.05]:
			var post_h := 3.4 if (pi == 0 or pi == n_posts - 1) else 1.7
			_add_mesh_part(br, _box_mesh(Vector3(0.28, post_h, 0.28)), wood_d, Vector3(sx, post_h * 0.5, pz))
		if pi == 0 or pi == n_posts - 1:
			for sx: float in [-2.05, 2.05]:
				_add_mesh_part(br, _cyl_mesh(0.28, 0.36, 18.0, 6), wood_d, Vector3(sx, -8.8, pz))
	for sx: float in [-2.05, 2.05]:
		_add_mesh_part(br, _box_mesh(Vector3(0.14, 0.14, length)), rope, Vector3(sx, 1.45, 0.0))
		_add_mesh_part(br, _box_mesh(Vector3(0.10, 0.10, length)), rope, Vector3(sx, 0.85, 0.0))
	# Subtle fluttering pennant flag at midpoint (visual wind motion with zero physics jitter!)
	var fl := _add_mesh_part(br, _box_mesh(Vector3(0.1, 0.85, 1.8)), orange, Vector3(2.2, 2.1, 0.0))
	_sway_flags.append(fl)


func _build_mini_windmill(pos: Vector3, scale_k: float, stone: Material, wood: Material, cloth: Material, copper: Material) -> void:
	var wm := Node3D.new()
	wm.position = pos
	wm.rotation.y = atan2(1.0, -1.0)
	wm.scale = Vector3.ONE * scale_k
	_active_root.add_child(wm)
	_add_mesh_part(wm, _cyl_mesh(2.6, 3.8, 12.0, 10), stone, Vector3(0.0, 6.0, 0.0), Vector3.ZERO, false)
	_add_static_box_col(wm, Vector3(0.0, 6.0, 0.0), Vector3(6.8, 12.0, 6.8))
	var dome := SphereMesh.new(); dome.radius = 2.8; dome.height = 3.2; dome.is_hemisphere = true; dome.radial_segments = 10; dome.rings = 5
	_add_mesh_part(wm, dome, copper, Vector3(0.0, 12.0, 0.0))
	# Axle projecting cleanly past tapered wall so sails never clip!
	_add_mesh_part(wm, _cyl_mesh(0.55, 0.55, 2.0, 8), wood, Vector3(0.0, 10.6, 3.4), Vector3(90, 0, 0))
	var blades := Node3D.new(); blades.position = Vector3(0.0, 10.6, 4.3); wm.add_child(blades)
	for bi in range(4):
		var arm := Node3D.new(); arm.rotation_degrees = Vector3(0.0, 0.0, float(bi) * 90.0); blades.add_child(arm)
		_add_mesh_part(arm, _box_mesh(Vector3(0.28, 7.6, 0.22)), wood, Vector3(0.0, 3.8, 0.0))
		_add_mesh_part(arm, _box_mesh(Vector3(1.8, 5.8, 0.12)), cloth, Vector3(0.95, 4.4, 0.08), Vector3(0, 10, 0))
	_anim_nodes.append({"node": blades, "kind": "spin_z", "spd": randf_range(0.65, 1.15)})
	DesertHubBase.batch_static_meshes(wm, [blades])


func _build_architecture() -> void:
	var rock := _make_matte("travertine", Color(0.84, 0.62, 0.36), Vector3(0.24, 0.24, 0.24), 0.94, true)
	var stone_base := _make_matte("travertine", Color(0.80, 0.68, 0.50), Vector3(2, 2, 1), 0.92)
	var wood := _make_matte("wood_planks_dirt", Color(0.68, 0.50, 0.34), Vector3(2, 2, 1), 0.90)
	var wood_d := _make_matte("oak_wood", Color(0.42, 0.28, 0.16), Vector3(2, 2, 1), 0.90)
	var rope := _make_matte("wood_planks_dirt", Color(0.76, 0.62, 0.42), Vector3.ONE, 0.94)
	var cloth := _make_matte("fabric_velvet", Color(0.92, 0.88, 0.78), Vector3(2, 2, 1), 0.92)
	var orange := _make_matte("fabric_velvet", Color(1.0, 0.42, 0.14), Vector3.ONE, 0.90)
	var copper := _make_gold(Color(0.28, 0.54, 0.46), 0.42, 0.36)
	var gold := _make_gold()

	# Main Windmill Launch Tower raised slightly on a stone plinth skirt (zero sand poking inside!)
	var ty := DesertMath.sample_desert_height(1160.0, -1160.0) + 1.15
	var ne_yaw := atan2(1.0, -1.0)
	var tw := Node3D.new(); tw.name = "WindmillTower"; tw.position = Vector3(1160.0, ty, -1160.0); tw.rotation.y = ne_yaw
	_active_root.add_child(tw)
	_add_mesh_part(tw, _box_mesh(Vector3(13.2, 2.8, 13.2)), stone_base, Vector3(0.0, -1.4, 0.0))
	_build_hollow_room(tw, Vector3(12.4, 8.2, 12.4), 0.75, 3.6, 3.8, "+z", stone_base, wood, wood, true)
	# Workshop interior (now completely free of the Beacon podium!)
	_add_mesh_part(tw, _cyl_mesh(0.75, 0.88, 8.0, 10), wood_d, Vector3(0.0, 4.0, -1.5))
	_add_mesh_part(tw, _box_mesh(Vector3(4.2, 1.0, 1.3)), wood_d, Vector3(-3.4, 0.5, -3.5))
	_add_mesh_part(tw, _box_mesh(Vector3(4.8, 0.22, 1.6)), cloth, Vector3(3.2, 1.6, -3.8), Vector3(0, 0, 22))
	_add_crate(tw, Vector3(3.8, 0.0, 2.8), 1.1, wood)
	_add_barrel(tw, Vector3(-4.0, 0.0, 3.2), wood_d)
	_add_lamp_orb(tw, Vector3(0.0, 6.2, 2.0), Color(1.0, 0.80, 0.36), 0.28, 3.2)
	_add_light_anchor(Vector3(1160.0, ty + 4.8, -1160.0), Color(1.0, 0.78, 0.34), 4.4, 24.0)

	# Front launch ramp deck aimed cleanly NE toward SeaArch_0 + windsocks
	_add_mesh_part(tw, _box_mesh(Vector3(5.6, 0.5, 14.0)), wood, Vector3(0.0, 0.35, 12.2), Vector3(0, 0, 0), true)
	_add_static_box_col(tw, Vector3(0.0, 0.35, 12.2), Vector3(5.6, 0.5, 14.0))
	for sx: float in [-4.5, 4.5]:
		_add_mesh_part(tw, _cyl_mesh(0.09, 0.12, 6.2, 6), wood_d, Vector3(sx, 3.1, 8.2))
		_add_mesh_part(tw, _cyl_mesh(0.18, 0.55, 2.8, 7), orange, Vector3(sx + 1.4, 5.8, 8.2), Vector3(0, 0, 82))
	# Exterior climbable timber staircase ascending to the Gallery Balcony (y = 8.4)!
	var ramp_len := 18.0
	var ramp_ang := -rad_to_deg(atan2(8.4, 15.8))
	_add_mesh_part(tw, _box_mesh(Vector3(2.8, 0.4, ramp_len)), wood, Vector3(7.8, 4.2, 0.0), Vector3(ramp_ang, 0, 0))
	_add_static_box_col(tw, Vector3(7.8, 4.2, 0.0), Vector3(2.8, 0.45, ramp_len), 1, Vector3(ramp_ang, 0, 0))
	_add_mesh_part(tw, _box_mesh(Vector3(0.18, 1.2, ramp_len)), wood_d, Vector3(9.1, 4.9, 0.0), Vector3(ramp_ang, 0, 0))
	_add_mesh_part(tw, _box_mesh(Vector3(5.6, 2.2, 3.6)), stone_base, Vector3(0.0, -1.0, 7.2))
	# Balcony brass binocular pedestal on gallery front edge!
	_add_mesh_part(tw, _cyl_mesh(0.14, 0.22, 1.35, 8), gold, Vector3(3.6, 9.45, 5.2))
	_add_mesh_part(tw, _box_mesh(Vector3(0.55, 0.24, 0.72)), gold, Vector3(3.6, 10.2, 5.2))
	_add_interact_box(tw, Vector3(3.6, 9.8, 5.2), Vector3(2.4, 2.4, 2.4), "ne_binocular", ConfigManager.t("d_ne_bino_prompt"))

	_add_campfire(_active_root, Vector3(1148.0, ty - 1.15, -1168.0))
	# Upper tapered stone cylinder & timber gallery deck
	_add_mesh_part(tw, _cyl_mesh(4.3, 6.4, 17.8, 12), stone_base, Vector3(0.0, 17.1, 0.0), Vector3.ZERO, true)
	_add_static_box_col(tw, Vector3(0.0, 17.1, 0.0), Vector3(9.2, 17.8, 9.2))
	_add_mesh_part(tw, _cyl_mesh(7.0, 6.4, 0.9, 12), wood, Vector3(0.0, 8.4, 0.0))
	_add_static_box_col(tw, Vector3(0.0, 8.4, 0.0), Vector3(13.6, 0.9, 13.6))
	_add_mesh_part(tw, _torus_mesh(6.5, 6.85, 16, 6), wood_d, Vector3(0.0, 9.7, 0.0))
	var dome := SphereMesh.new(); dome.radius = 4.6; dome.height = 5.4; dome.is_hemisphere = true; dome.radial_segments = 14; dome.rings = 7
	_add_mesh_part(tw, dome, copper, Vector3(0.0, 25.8, 0.0))
	_add_mesh_part(tw, _cyl_mesh(0.14, 0.28, 3.8, 6), gold, Vector3(0.0, 30.2, 0.0))

	# Spinning windmill sails mounted cleanly OUTSIDE wall (z = 6.2) & ABOVE gallery roof (tips stop at y = 12.2 >= 8.4)!
	_add_mesh_part(tw, _cyl_mesh(0.75, 0.85, 2.8, 10), wood_d, Vector3(0.0, 24.6, 4.9), Vector3(90, 0, 0))
	var hub_blades := Node3D.new(); hub_blades.position = Vector3(0.0, 24.6, 6.25); tw.add_child(hub_blades)
	_add_mesh_part(hub_blades, _cyl_mesh(0.85, 0.85, 1.1, 10), wood_d, Vector3.ZERO, Vector3(90, 0, 0))
	for bi in range(4):
		var arm := Node3D.new(); arm.rotation_degrees = Vector3(0.0, 0.0, float(bi) * 90.0); hub_blades.add_child(arm)
		_add_mesh_part(arm, _box_mesh(Vector3(0.42, 12.4, 0.32)), wood_d, Vector3(0.0, 6.2, 0.0))
		_add_mesh_part(arm, _box_mesh(Vector3(2.8, 9.0, 0.14)), cloth, Vector3(1.38, 7.2, 0.10), Vector3(0, 12, 0))
		for ri in range(4):
			_add_mesh_part(arm, _box_mesh(Vector3(2.9, 0.20, 0.22)), wood_d, Vector3(1.35, 3.4 + float(ri) * 2.5, 0.12))
	_anim_nodes.append({"node": hub_blades, "kind": "spin_z", "spd": 0.88})
	DesertHubBase.batch_static_meshes(tw, [hub_blades])
	DesertHubBase._add_box_occluder(tw, Vector3(8.0, 16.0, 8.0), Vector3(0.0, 17.0, 0.0))

	# 5 Companion Windmills across NE Wind Ridge (total 6 windmills matching the plan!)
	var extra_wms := [
		[1106.0, -1210.0, 0.82],
		[1214.0, -1106.0, 0.88],
		[1078.0, -1272.0, 0.72],
		[1278.0, -1068.0, 0.76],
		[1135.0, -1312.0, 0.80],
	]
	for ew: Array in extra_wms:
		var ex := float(ew[0]); var ez := float(ew[1])
		_build_mini_windmill(Vector3(ex, DesertMath.sample_desert_height(ex, ez) - 0.5, ez), float(ew[2]), stone_base, wood_d, cloth, copper)

	# 7 Curved Golden-Sandstone Sea Arches spanning cliffs -> shore (ALL reachable!)
	_thermals.clear()
	_sway_flags.clear()
	var arch_deck_pts: Array[Vector3] = []
	for ai in range(7):
		var ap := _arch_point(ai)
		var arch := Node3D.new(); arch.name = "SeaArch_%d" % ai
		arch.position = ap
		arch.rotation.y = -PI * 0.25
		_active_root.add_child(arch)
		var gy := DesertMath.sample_desert_height(ap.x, ap.z)
		var drop := maxf(24.0, ap.y - minf(gy, -2.5) + 12.0)
		_build_curved_arch(arch, rock, 18.5, drop)
		DesertHubBase.batch_static_meshes(arch)
		# Soft translucent wind-thermal updraft column + glowing speed-boost ring cleanly ABOVE deck (y+13.0)!
		_add_beam(arch, Vector3(0.0, -2.0, 0.0), 30.0, 3.8, 5.6, Color(0.76, 0.94, 1.0), 0.14)
		var ring_m := StandardMaterial3D.new(); ring_m.albedo_color = Color(0.28, 0.96, 1.0); ring_m.emission_enabled = true; ring_m.emission = Color(0.28, 0.96, 1.0); ring_m.emission_energy_multiplier = 2.6
		_add_mesh_part(arch, _torus_mesh(5.2, 5.8, 16, 6), ring_m, Vector3(0.0, 13.0, 0.0), Vector3(90, 0, 0))
		_thermals.append({"pos": ap, "r": 16.0, "vy": 26.0, "arch": ai})
		arch_deck_pts.append(ap + Vector3(0.0, 4.8, 0.0))

	# Continuous Rope Suspension Bridges linking Windmill ramp -> Arch0 -> ... -> Arch6 -> EagleNestSpire!
	var ramp_tip := Vector3(1160.0 + sin(ne_yaw) * 19.0, ty + 0.35, -1160.0 + cos(ne_yaw) * 19.0)
	_build_rope_bridge(ramp_tip, arch_deck_pts[0], wood, wood_d, rope, orange)
	for ai in range(6):
		_build_rope_bridge(arch_deck_pts[ai], arch_deck_pts[ai + 1], wood, wood_d, rope, orange)
	_build_rope_bridge(arch_deck_pts[6], _spire_pos + Vector3(0.0, 24.4, 0.0), wood, wood_d, rope, orange)

	# 8 floating wind-chime kites positioned cleanly above the bridge path
	_chimes.clear()
	var ch_m := StandardMaterial3D.new(); ch_m.albedo_color = Color(1.0, 0.82, 0.24); ch_m.emission_enabled = true; ch_m.emission = Color(1.0, 0.72, 0.16); ch_m.emission_energy_multiplier = 2.8
	for ci in range(8):
		var ap_c := arch_deck_pts[mini(ci, 6)] + Vector3(sin(float(ci) * 1.4) * 5.0, 4.5 + float(ci % 3) * 2.2, cos(float(ci) * 1.2) * 5.0)
		var cm := _add_mesh_part(_active_root, _flat_prism_mesh(1.1, 0.12, 2.8, 4), ch_m, ap_c)
		_chimes.append({"pos": ap_c, "node": cm, "done": false})

	# Reachable Sea Spire "Eagle Nest" just offshore (~88m past coast, well inside player limit!)
	var sp := Node3D.new(); sp.name = "EagleNestSpire"; sp.position = _spire_pos; _active_root.add_child(sp)
	_add_mesh_part(sp, _flat_prism_mesh(20.0, 11.5, 48.0, 7), rock, Vector3.ZERO, Vector3.ZERO, true)
	_add_static_box_col(sp, Vector3.ZERO, Vector3(24.0, 48.0, 24.0))
	_add_mesh_part(sp, _cyl_mesh(11.0, 12.0, 1.2, 10), stone_base, Vector3(0.0, 24.2, 0.0))
	_add_mesh_part(sp, _flat_prism_mesh(1.8, 0.25, 6.2, 6), gold, Vector3(0.0, 27.8, 0.0))
	_add_beam(sp, Vector3(0.0, 25.0, 0.0), 135.0, 3.6, 7.0, Color(0.45, 0.95, 1.0), 0.24)
	DesertHubBase.batch_static_meshes(sp)
	DesertHubBase._add_box_occluder(sp, Vector3(18.0, 36.0, 18.0), Vector3(0.0, 0.0, 0.0))
	_add_interact_box(_active_root, _spire_pos + Vector3(0.0, 26.0, 0.0), Vector3(4.5, 4.5, 4.5), "ne_spire_seal", ConfigManager.t("d_ne_spire_seal"))
	_add_interact_box(_active_root, _super_thermal_pos + Vector3(0.0, 0.5, 0.0), Vector3(4.2, 4.2, 4.2), "ne_super_thermal", ConfigManager.t("d_ne_thermal"))


func is_player_indoors(p: Vector3) -> bool:
	var ty := DesertMath.sample_desert_height(1160.0, -1160.0)
	return Vector2(p.x - 1160.0, p.z + 1160.0).length() <= 6.2 and p.y >= ty - 0.5 and p.y <= ty + 8.4


func _build_interactives() -> void:
	var ty := DesertMath.sample_desert_height(1160.0, -1160.0)
	_add_interact_box(_active_root, Vector3(1170.2, ty + 1.8, -1170.2), Vector3(4.5, 4.5, 4.5), "ne_launch", ConfigManager.t("d_ne_launch"))
	_add_altar(Vector3(1148.0, DesertMath.sample_desert_height(1148.0, -1152.0), -1152.0), "desert_altar_flappy", ConfigManager.t("d_alt_flappy"), Color(0.76, 0.92, 1.0))
	_add_altar(Vector3(1148.0, DesertMath.sample_desert_height(1148.0, -1168.0), -1168.0), "desert_altar_wolfeggs", ConfigManager.t("d_alt_wolfeggs"), Color(0.98, 0.85, 0.25))
	_add_altar(Vector3(1168.0, DesertMath.sample_desert_height(1168.0, -1148.0), -1148.0), "desert_altar_plumbing", ConfigManager.t("d_alt_plumbing"), Color(0.32, 0.92, 0.85))


func _hub_tick(_delta: float) -> void:
	for fi in range(_sway_flags.size()):
		if is_instance_valid(_sway_flags[fi]):
			_sway_flags[fi].rotation.y = sin(_anim_t * 2.4 + float(fi) * 1.1) * 0.24
	var pl: Node3D = _manager._player if _manager else null
	if pl == null: return
	var pp: Vector3 = pl.global_position
	for ch: Dictionary in _chimes:
		if not bool(ch["done"]) and pp.distance_to(ch["pos"] as Vector3) < 6.0:
			ch["done"] = true
			(ch["node"] as Node3D).visible = false
			AudioSfx.play_tone(880.0 + randf() * 320.0, 0.18, "sine", 1320.0, 0.22)
			if _manager:
				if _manager._quests: _manager._quests.record_step("desert_relics", "relic_chime")
				_manager.chips_awarded.emit(45)
				_manager.toast_requested.emit(ConfigManager.t("d_ne_chime_ok"))
	for th: Dictionary in _thermals:
		var tp := th["pos"] as Vector3
		if Vector2(pp.x - tp.x, pp.z - tp.z).length() < float(th["r"]) and pp.y >= tp.y - 2.0 and pp.y <= tp.y + 30.0:
			pl.grant_air_impulse(Vector3(0.65, 1.45, -0.65))
			var ai := int(th["arch"])
			if not _arches_cleared.has(ai):
				_arches_cleared[ai] = true
				AudioSfx.play_coin()
				if _manager:
					_manager.chips_awarded.emit(45)
					_manager.toast_requested.emit(ConfigManager.t("d_ne_arch_ok") % _arches_cleared.size())


func _capture_state() -> void:
	var cd: Array[bool] = []
	for ch: Dictionary in _chimes:
		cd.append(bool(ch["done"]))
	_state = {
		"arches_cleared": _arches_cleared.duplicate(true),
		"chimes_done": cd,
	}


func _restore_state() -> void:
	if _state.has("arches_cleared") and _state["arches_cleared"] is Dictionary:
		_arches_cleared = (_state["arches_cleared"] as Dictionary).duplicate(true)
	if _state.has("chimes_done") and _state["chimes_done"] is Array:
		var cd: Array = _state["chimes_done"]
		for ci in range(mini(_chimes.size(), cd.size())):
			_chimes[ci]["done"] = bool(cd[ci])
			if bool(cd[ci]) and is_instance_valid(_chimes[ci]["node"]):
				(_chimes[ci]["node"] as Node3D).visible = false


func handle_interact(prop_id: String, player: Node3D, quests) -> Dictionary:
	var base := super.handle_interact(prop_id, player, quests)
	if not base.is_empty(): return base
	match prop_id:
		"ne_launch":
			player.grant_air_impulse(Vector3(24.0, 18.0, -24.0))
			AudioSfx.play_boost_whoosh()
			return {"toast": ConfigManager.t("d_ne_glide_hint")}
		"ne_binocular":
			var cl := _arches_cleared.size()
			AudioSfx.play_ui_click()
			return {"toast": ConfigManager.t("d_ne_bino_msg") % cl}
		"ne_super_thermal":
			player.global_position = Vector3(-56.0, 125.0, 32.0)
			if "velocity" in player: player.set("velocity", Vector3(0.0, 18.0, 0.0))
			AudioSfx.play_boost_whoosh()
			return {"toast": ConfigManager.t("d_ne_thermal_go")}
		"ne_spire_seal":
			if _seal_claimed: return {"toast": ConfigManager.t("d_ne_seal_done")}
			if _arches_cleared.size() < 4:
				return {"toast": ConfigManager.t("d_ne_arch_need") % _arches_cleared.size()}
			if claim_seal(quests): return {}
	return {}
