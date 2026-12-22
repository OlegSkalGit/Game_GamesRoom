extends DesertHubBase

## Hub 7 (NE): Wind Ridge & Glider Park (Seal of Wind)
## Detailed Windmill Launch Tower with gallery deck & domed copper cap,
## 7 curved golden-sandstone sea arches cascading cleanly toward the ocean & Sea Spire "Eagle Nest".

var _arches_cleared: Dictionary = {}
var _thermals: Array[Dictionary] = []
var _super_thermal_pos := Vector3(1760.0, 44.0, -1690.0)


func _arch_point(ai: int) -> Vector3:
	var u := float(ai) / 6.0
	var ax := lerpf(1245.0, 1690.0, u)
	var az := lerpf(-1245.0, -1628.0, u)
	var gy := maxf(DesertMath.sample_desert_height(ax, az), DesertMath.OCEAN_Y)
	var ay := maxf(gy + 4.0, lerpf(46.0, 16.0, u))
	return Vector3(ax, ay, az)


func _build_proxy() -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ai in range(7):
		var ap := _arch_point(ai)
		_add_proxy_box(st, ap + Vector3(0.0, 19.0, 0.0), Vector3(36, 7, 10), Color(0.84, 0.66, 0.44), Vector3(0, -45, 0))
	_add_proxy_cyl(st, Vector3(1760, 22, -1690), 10, 16, 44, Color(0.76, 0.62, 0.46), 8)
	_commit_proxy(st)


func _build_curved_arch(arch: Node3D, rock: Material, span_r: float, base_drop: float) -> void:
	# Twin tapered sandstone piers sunk deep into terrain/seabed
	for sx: float in [-span_r, span_r]:
		_add_mesh_part(arch, _flat_prism_mesh(6.8, 4.6, base_drop + 16.0, 6), rock, Vector3(sx, 8.0 - base_drop * 0.5, 0.0), Vector3.ZERO, true)
		_add_static_box_col(arch, Vector3(sx, 8.0 - base_drop * 0.5, 0.0), Vector3(9.0, base_drop + 16.0, 9.0))
	# 7-segment true curved golden-honey coastal stone arch crown
	var segs := 7
	for si in range(segs):
		var a := lerpf(-0.42 * PI, 0.42 * PI, float(si) / float(segs - 1))
		var px := sin(a) * (span_r * 0.94)
		var py := 12.0 + cos(a) * 14.0
		var tilt_deg := -rad_to_deg(a)
		_add_mesh_part(arch, _box_mesh(Vector3(10.8, 6.2, 9.6)), rock, Vector3(px, py, 0.0), Vector3(0.0, 0.0, tilt_deg), si % 2 == 0)


func _build_architecture() -> void:
	var rock := _make_matte("travertine", Color(0.84, 0.62, 0.36), Vector3(0.24, 0.24, 0.24), 0.94, true)
	var stone_base := _make_matte("travertine", Color(0.80, 0.68, 0.50), Vector3(2, 2, 1), 0.92)
	var wood := _make_matte("wood_planks_dirt", Color(0.68, 0.50, 0.34), Vector3(2, 2, 1), 0.90)
	var cloth := _make_matte("fabric_velvet", Color(0.92, 0.88, 0.78), Vector3(2, 2, 1), 0.92)
	var copper := _make_gold(Color(0.28, 0.54, 0.46), 0.42, 0.36)
	var gold := _make_gold()

	# Enterable Windmill Launch Tower Ground Hall + upper mill shaft & glider workshop
	var ty := DesertMath.sample_desert_height(1160.0, -1160.0)
	var tw := Node3D.new(); tw.name = "WindmillTower"; tw.position = Vector3(1160.0, ty, -1160.0); tw.rotation.y = PI * 0.25
	_active_root.add_child(tw)
	_build_hollow_room(tw, Vector3(12.4, 8.2, 12.4), 0.75, 3.4, 3.6, "+z", stone_base, wood, wood, true)
	# Workshop furnishings inside Windmill Tower: central gear shaft, workbench, glider wings & lantern
	_add_mesh_part(tw, _cyl_mesh(0.9, 1.0, 8.0, 10), wood, Vector3(0.0, 4.0, 0.0))
	_add_mesh_part(tw, _box_mesh(Vector3(4.2, 1.0, 1.3)), wood, Vector3(-3.4, 0.5, -3.5))
	_add_mesh_part(tw, _box_mesh(Vector3(4.8, 0.22, 1.6)), cloth, Vector3(3.2, 1.6, -3.8), Vector3(0, 0, 22))
	_add_crate(tw, Vector3(3.8, 0.0, 2.8), 1.1, wood)
	_add_barrel(tw, Vector3(-4.0, 0.0, 3.2), wood)
	_add_lamp_orb(tw, Vector3(0.0, 6.2, 2.4), Color(1.0, 0.80, 0.36), 0.28, 3.2)
	_add_light_anchor(Vector3(1160.0, ty + 4.8, -1160.0), Color(1.0, 0.78, 0.34), 4.4, 24.0)
	# Cantilevered launch ramp deck + colorful windsock poles + stone lookout campfire
	_add_mesh_part(tw, _box_mesh(Vector3(5.4, 0.45, 13.0)), wood, Vector3(0.0, 0.35, 11.5), Vector3(-6, 0, 0), true)
	_add_static_box_col(tw, Vector3(0.0, 0.35, 11.5), Vector3(5.4, 0.45, 13.0), 1, Vector3(-6, 0, 0))
	for sx: float in [-4.5, 4.5]:
		_add_mesh_part(tw, _cyl_mesh(0.09, 0.12, 6.2, 6), wood, Vector3(sx, 3.1, 8.2))
		_add_mesh_part(tw, _cyl_mesh(0.18, 0.55, 2.8, 7), _make_matte("fabric_velvet", Color(1.0, 0.42, 0.14), Vector3.ONE, 0.9), Vector3(sx + 1.4, 5.8, 8.2), Vector3(0, 0, 82))
	_add_campfire(_active_root, Vector3(1152.0, ty, -1172.0))
	_add_mesh_part(tw, _cyl_mesh(4.3, 6.4, 17.8, 12), stone_base, Vector3(0.0, 17.1, 0.0), Vector3.ZERO, true)
	_add_static_box_col(tw, Vector3(0.0, 17.1, 0.0), Vector3(10.0, 17.8, 10.0))
	# Timber cantilevered gallery deck + rail
	_add_mesh_part(tw, _cyl_mesh(6.8, 6.2, 0.9, 12), wood, Vector3(0.0, 8.4, 0.0))
	_add_mesh_part(tw, _torus_mesh(6.3, 6.65, 16, 6), wood, Vector3(0.0, 9.7, 0.0))
	# Domed copper cap + brass weathervane finial
	var dome := SphereMesh.new(); dome.radius = 4.6; dome.height = 5.4; dome.is_hemisphere = true; dome.radial_segments = 14; dome.rings = 7
	_add_mesh_part(tw, dome, copper, Vector3(0.0, 25.8, 0.0))
	_add_mesh_part(tw, _cyl_mesh(0.14, 0.28, 3.8, 6), gold, Vector3(0.0, 30.2, 0.0))
	# 4 lattice-ribbed windmill sails
	var hub_blades := Node3D.new(); hub_blades.position = Vector3(0.0, 22.8, 4.9); tw.add_child(hub_blades)
	_add_mesh_part(hub_blades, _cyl_mesh(0.85, 0.85, 1.8, 10), wood, Vector3.ZERO, Vector3(90, 0, 0))
	for bi in range(4):
		var arm := Node3D.new(); arm.rotation_degrees = Vector3(0.0, 0.0, float(bi) * 90.0); hub_blades.add_child(arm)
		_add_mesh_part(arm, _box_mesh(Vector3(0.45, 18.0, 0.35)), wood, Vector3(0.0, 9.0, 0.0))
		_add_mesh_part(arm, _box_mesh(Vector3(3.1, 13.5, 0.16)), cloth, Vector3(1.5, 10.6, 0.12), Vector3(0, 12, 0))
		for ri in range(4):
			_add_mesh_part(arm, _box_mesh(Vector3(3.3, 0.22, 0.24)), wood, Vector3(1.4, 5.2 + float(ri) * 3.8, 0.14))
	_anim_nodes.append({"node": hub_blades, "kind": "spin_z", "spd": 0.88})

	# 7 Curved Golden-Sandstone Sea Arches cascading down cliff & into turquoise ocean
	_thermals.clear()
	for ai in range(7):
		var ap := _arch_point(ai)
		var arch := Node3D.new(); arch.name = "SeaArch_%d" % ai
		arch.position = ap
		arch.rotation.y = -PI * 0.25
		_active_root.add_child(arch)
		var gy := DesertMath.sample_desert_height(ap.x, ap.z)
		var drop := maxf(24.0, ap.y - minf(gy, -2.5) + 12.0)
		_build_curved_arch(arch, rock, 18.5, drop)
		# Soft translucent wind-thermal updraft column inside arch
		_add_beam(arch, Vector3(0.0, -4.0, 0.0), 28.0, 3.8, 5.6, Color(0.76, 0.94, 1.0), 0.14)
		_thermals.append({"pos": ap, "r": 16.0, "vy": 26.0, "arch": ai})

	# Isolated Sea Spire "Eagle Nest" offshore at (1760, -1690)
	var sp := Node3D.new(); sp.name = "EagleNestSpire"; sp.position = Vector3(1760.0, 19.0, -1690.0); _active_root.add_child(sp)
	_add_mesh_part(sp, _flat_prism_mesh(20.0, 11.5, 48.0, 7), rock, Vector3(0.0, 0.0, 0.0), Vector3.ZERO, true)
	_add_static_box_col(sp, Vector3(0.0, 0.0, 0.0), Vector3(24.0, 48.0, 24.0))
	_add_mesh_part(sp, _cyl_mesh(11.0, 12.0, 1.2, 10), stone_base, Vector3(0.0, 24.2, 0.0))
	_add_mesh_part(sp, _flat_prism_mesh(1.8, 0.25, 6.2, 6), gold, Vector3(0.0, 27.8, 0.0))
	_add_beam(sp, Vector3(0.0, 25.0, 0.0), 135.0, 3.6, 7.0, Color(0.45, 0.95, 1.0), 0.24)
	_add_interact_box(_active_root, Vector3(1760.0, 45.0, -1690.0), Vector3(4.5, 4.5, 4.5), "ne_spire_seal", ConfigManager.t("d_ne_spire_seal"))
	_add_interact_box(_active_root, Vector3(1752.0, 45.0, -1684.0), Vector3(4.2, 4.2, 4.2), "ne_super_thermal", ConfigManager.t("d_ne_thermal"))


func is_player_indoors(p: Vector3) -> bool:
	var ty := DesertMath.sample_desert_height(1160.0, -1160.0)
	return Vector2(p.x - 1160.0, p.z + 1160.0).length() <= 6.2 and p.y >= ty - 0.5 and p.y <= ty + 8.4


func _build_interactives() -> void:
	var ty := DesertMath.sample_desert_height(1160.0, -1160.0)
	_add_interact_box(_active_root, Vector3(1172.0, ty + 2.0, -1172.0), Vector3(4.5, 4.5, 4.5), "ne_launch", ConfigManager.t("d_ne_launch"))
	_add_altar(Vector3(1148.0, DesertMath.sample_desert_height(1148.0, -1152.0), -1152.0), "desert_altar_flappy", ConfigManager.t("d_alt_flappy"), Color(0.76, 0.92, 1.0))
	_add_altar(Vector3(1148.0, DesertMath.sample_desert_height(1148.0, -1168.0), -1168.0), "desert_altar_wolfeggs", ConfigManager.t("d_alt_wolfeggs"), Color(0.98, 0.85, 0.25))
	_add_altar(Vector3(1168.0, DesertMath.sample_desert_height(1168.0, -1148.0), -1148.0), "desert_altar_plumbing", ConfigManager.t("d_alt_plumbing"), Color(0.32, 0.92, 0.85))


func _hub_tick(_delta: float) -> void:
	var pl: Node3D = _manager._player if _manager else null
	if pl == null: return
	var pp: Vector3 = pl.global_position
	for th: Dictionary in _thermals:
		var tp := th["pos"] as Vector3
		if Vector2(pp.x - tp.x, pp.z - tp.z).length() < float(th["r"]) and pp.y >= tp.y - 10.0 and pp.y <= tp.y + 34.0:
			pl.grant_air_impulse(Vector3(0.0, 1.35, 0.0))
			var ai := int(th["arch"])
			if not _arches_cleared.has(ai):
				_arches_cleared[ai] = true
				AudioSfx.play_coin()
				if _manager:
					_manager.chips_awarded.emit(45)
					_manager.toast_requested.emit(ConfigManager.t("d_ne_arch_ok") % _arches_cleared.size())


func handle_interact(prop_id: String, player: Node3D, quests) -> Dictionary:
	var base := super.handle_interact(prop_id, player, quests)
	if not base.is_empty(): return base
	match prop_id:
		"ne_launch":
			player.grant_air_impulse(Vector3(24.0, 18.0, -24.0))
			AudioSfx.play_boost_whoosh()
			return {"toast": ConfigManager.t("d_ne_glide_hint")}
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
