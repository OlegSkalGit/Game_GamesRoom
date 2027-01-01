extends DesertHubBase

## Hub 8 (NW): Glass Desert & Solar Mirror Labyrinth (Seal of Mirage)
## Meridian-ringed Solar Observatory Dome, octagonal brass-framed Mirror Labyrinth,
## faceted fulgurite crystal spires in varied cyan/violet/amber/magenta tints,
## 4 spectral prism portals, 5 singing Musical Crystals, and glowing storm shards.

var _prisms_ok: Array[bool] = [false, false, false, false]
var _prism_step: Array[int] = [1, 2, 3, 1]
var _prism_beams: Array[MeshInstance3D] = []
var _song_target: Array[int] = [0, 2, 1, 4, 3]
var _song_prog: int = 0
var _song_done: bool = false
var _song_playing: bool = false
var _song_t: float = 0.0
var _song_idx: int = -1
var _song_mats: Array[StandardMaterial3D] = []
var _storm_found: Dictionary = {}
var _storm_mats: Array[StandardMaterial3D] = []
var _storm_nodes: Array[MeshInstance3D] = []
var _portal_cd: float = 0.0


func _build_proxy() -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var oy := DesertMath.sample_desert_height(-1510.0, -1510.0)
	_add_proxy_cyl(st, Vector3(-1510, oy + 16.0, -1510), 16.0, 22.0, 34.0, Color(0.62, 0.36, 0.90), 12)
	for i in range(7):
		var a := float(i) * TAU / 7.0
		var sx := -1380.0 + cos(a) * 140.0
		var sz := -1380.0 + sin(a) * 140.0
		var sy := DesertMath.sample_desert_height(sx, sz)
		_add_proxy_cyl(st, Vector3(sx, sy + 12.0, sz), 0.8, 3.8, 28.0, Color(0.45, 0.78, 0.96), 5)
	_commit_proxy(st)


func _build_architecture() -> void:
	var glass := PbrMat.make_shared("glass_pane", Color(0.62, 0.80, 1.0, 0.52), Vector3(2, 2, 1), 0.06, 0.84)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var obsidian := PbrMat.make_shared("rock_cliff", Color(0.18, 0.17, 0.24), Vector3(1.5, 1.5, 1.0), 0.36, 0.18)
	var marble := PbrMat.make_shared("marble_01", Color(0.76, 0.74, 0.86), Vector3(2, 2, 1), 0.42, 0.06)
	var bronze := PbrMat.make_shared("bronze_brushed", Color(0.86, 0.66, 0.28), Vector3.ONE, 0.34, 0.56)

	# Enterable Solar Observatory Hall under glass dome with rotating brass armillary orrery & telescope!
	var oy := DesertMath.sample_desert_height(-1510.0, -1510.0)
	var obs := Node3D.new(); obs.name = "SolarObservatory"; obs.position = Vector3(-1510.0, oy, -1510.0)
	_active_root.add_child(obs)
	_build_hollow_room(obs, Vector3(22.0, 12.0, 22.0), 0.9, 4.2, 4.6, "+z", marble, obsidian, marble, false)
	# Illuminated star-compass floor ring, central spinning brass orrery, telescope & lecterns
	var orrery := Node3D.new(); orrery.position = Vector3(0.0, 6.2, 0.0); obs.add_child(orrery)
	for ri in range(3):
		_add_mesh_part(orrery, _torus_mesh(3.2 + float(ri) * 1.1, 3.45 + float(ri) * 1.1, 20, 6), bronze, Vector3.ZERO, Vector3(ri * 35.0, ri * 55.0, 15.0))
	_add_lamp_orb(orrery, Vector3.ZERO, Color(0.86, 0.62, 1.0), 0.85, 3.4)
	_anim_nodes.append({"node": orrery, "kind": "spin", "spd": 0.48})
	# Grounded brass refractor telescope on fork-mount tripod + star chart table & curved benches!
	_add_mesh_part(obs, _cyl_mesh(1.1, 1.6, 0.65, 10), obsidian, Vector3(5.2, 0.32, -3.6))
	_add_mesh_part(obs, _cyl_mesh(0.45, 0.72, 3.6, 8), bronze, Vector3(5.2, 2.3, -3.6))
	_add_mesh_part(obs, _box_mesh(Vector3(1.5, 0.9, 0.5)), bronze, Vector3(5.2, 4.3, -3.6))
	_add_mesh_part(obs, _cyl_mesh(0.52, 0.82, 7.6, 10), bronze, Vector3(5.2, 5.6, -3.2), Vector3(-42, 18, 0))
	_add_mesh_part(obs, _box_mesh(Vector3(3.6, 1.0, 2.0)), obsidian, Vector3(-5.0, 0.5, -4.5))
	_add_mesh_part(obs, _box_mesh(Vector3(3.0, 0.08, 1.5)), glass, Vector3(-5.0, 1.04, -4.5))
	for bz: float in [-7.2, 7.2]:
		_add_mesh_part(obs, _box_mesh(Vector3(5.5, 0.65, 1.1)), marble, Vector3(0.0, 0.32, bz))
	_add_lamp_orb(obs, Vector3(-6.2, 2.2, -5.0), Color(0.32, 0.92, 1.0), 0.34, 2.8)
	_add_lamp_orb(obs, Vector3(6.2, 2.2, 5.0), Color(0.84, 0.42, 1.0), 0.34, 2.8)
	_add_mesh_part(obs, _torus_mesh(16.2, 17.3, 24, 8), bronze, Vector3(0.0, 12.6, 0.0))
	# Faceted bronze-ribbed observatory glass dome + 3 meridian rings
	var dome := SphereMesh.new(); dome.radius = 16.0; dome.height = 17.5; dome.is_hemisphere = true; dome.radial_segments = 20; dome.rings = 10
	_add_mesh_part(obs, dome, glass, Vector3(0.0, 12.6, 0.0))
	for ri in range(3):
		_add_mesh_part(obs, _torus_mesh(16.0, 16.65, 24, 8), bronze, Vector3(0.0, 12.6, 0.0), Vector3(90.0, float(ri) * 60.0, 0.0))
	_add_mesh_part(obs, _flat_prism_mesh(1.2, 0.15, 7.5, 6), bronze, Vector3(0.0, 33.0, 0.0))
	# 2 Astronomer field tents beside Mirror Labyrinth entrance
	for ti in range(2):
		var tx := -1332.0 + float(ti) * 18.0
		var tz := -1315.0
		var ty := DesertMath.sample_desert_height(tx, tz)
		_add_bedouin_tent(_active_root, Vector3(tx, ty, tz), 45.0, Color(0.38, 0.24, 0.56) if ti == 0 else Color(0.24, 0.46, 0.64))
		_add_campfire(_active_root, Vector3(tx - 4.5, ty, tz + 4.0))
	_add_beam(obs, Vector3(0.0, 18.0, 0.0), 175.0, 1.8, 5.8, Color(0.76, 0.56, 1.0), 0.30)
	_add_light_anchor(Vector3(-1510.0, oy + 6.0, -1510.0), Color(0.78, 0.52, 1.0), 5.0, 28.0)
	_add_light_anchor(Vector3(-1510.0, oy + 20.0, -1510.0), Color(0.72, 0.44, 1.0), 4.6, 42.0)
	DesertHubBase.batch_static_meshes(obs, [orrery])

	# Octagonal Brass-Framed Mirror Labyrinth (4 wide doorway gaps between glass walls)
	var my := DesertMath.sample_desert_height(-1380.0, -1380.0)
	var mz := Node3D.new(); mz.name = "MirrorLabyrinth"; mz.position = Vector3(-1380.0, my, -1380.0)
	_active_root.add_child(mz)
	for side_i in range(8):
		var a := float(side_i) * TAU / 8.0 + PI / 8.0
		var r := 48.0
		var pos := Vector3(cos(a) * r, 0.0, sin(a) * r)
		var wall := Node3D.new(); wall.position = pos; wall.rotation.y = -a + PI * 0.5; mz.add_child(wall)
		var w_len := 24.0
		_add_mesh_part(wall, _box_mesh(Vector3(w_len, 7.2, 0.55)), glass, Vector3(0.0, 4.0, 0.0))
		_add_mesh_part(wall, _box_mesh(Vector3(w_len + 0.8, 0.65, 1.1)), bronze, Vector3(0.0, 0.35, 0.0))
		_add_mesh_part(wall, _box_mesh(Vector3(w_len + 0.8, 0.55, 1.0)), bronze, Vector3(0.0, 7.7, 0.0))
		for px: float in [-w_len * 0.5, w_len * 0.5]:
			_add_mesh_part(wall, _flat_prism_mesh(0.58, 0.46, 8.8, 6), bronze, Vector3(px, 4.4, 0.0))
		_add_static_box_col(wall, Vector3(0.0, 4.0, 0.0), Vector3(w_len, 8.0, 0.85))

	# Internal intersecting mirror labyrinth walls (brass-framed to match outer octagon mirrors!) + 2 paired portals
	for mw: Array in [
		[Vector3(-18, 0.0, -8), 22.0, 0.0],
		[Vector3(16, 0.0, 12), 20.0, 90.0],
		[Vector3(-4, 0.0, 24), 24.0, 0.0],
		[Vector3(24, 0.0, -18), 18.0, 45.0],
	]:
		var m_len := float(mw[1])
		var iw := Node3D.new(); iw.position = mw[0] as Vector3; iw.rotation_degrees = Vector3(0, float(mw[2]), 0); mz.add_child(iw)
		_add_mesh_part(iw, _box_mesh(Vector3(m_len, 7.2, 0.52)), glass, Vector3(0.0, 4.0, 0.0))
		_add_mesh_part(iw, _box_mesh(Vector3(m_len + 0.6, 0.62, 1.0)), bronze, Vector3(0.0, 0.35, 0.0))
		_add_mesh_part(iw, _box_mesh(Vector3(m_len + 0.6, 0.52, 0.92)), bronze, Vector3(0.0, 7.7, 0.0))
		for px: float in [-m_len * 0.5, m_len * 0.5]:
			_add_mesh_part(iw, _flat_prism_mesh(0.52, 0.42, 8.6, 6), bronze, Vector3(px, 4.3, 0.0))
		_add_static_box_col(iw, Vector3(0.0, 4.0, 0.0), Vector3(m_len, 8.0, 0.8))
	for pp: Array in [[Vector3(-1352, my + 2.0, -1380), Color(0.20, 0.94, 1.0), "nw_portal_a"], [Vector3(-1408, my + 2.0, -1380), Color(0.96, 0.28, 0.90), "nw_portal_b"]]:
		var pm_p := StandardMaterial3D.new(); pm_p.albedo_color = pp[1] as Color; pm_p.emission_enabled = true; pm_p.emission = pp[1] as Color; pm_p.emission_energy_multiplier = 2.8
		_add_mesh_part(_active_root, _torus_mesh(1.8, 2.2, 16, 6), pm_p, pp[0] as Vector3, Vector3(90, 0, 0))
		_add_interact_box(_active_root, pp[0] as Vector3, Vector3(3.2, 3.6, 3.2), str(pp[2]), ConfigManager.t("d_nw_portal_prompt"))

	# 4 Spectral Prism Switches with faceted crystal heads converging beams onto Observatory
	var p_cols := [Color(1.0, 0.28, 0.32), Color(0.24, 0.92, 0.46), Color(0.20, 0.82, 1.0), Color(1.0, 0.78, 0.20)]
	var p_pts: Array[Vector3] = [Vector3(-1348, my, -1348), Vector3(-1412, my, -1348), Vector3(-1348, my, -1412), Vector3(-1412, my, -1412)]
	_prism_beams.clear()
	for i in range(4):
		var pm := StandardMaterial3D.new()
		pm.albedo_color = p_cols[i]; pm.roughness = 0.14; pm.metallic = 0.22
		pm.emission_enabled = true; pm.emission = p_cols[i]; pm.emission_energy_multiplier = 0.85
		_add_mesh_part(_active_root, _cyl_mesh(1.1, 1.5, 1.8, 6), obsidian, p_pts[i] + Vector3(0.0, 0.9, 0.0))
		_add_mesh_part(_active_root, _flat_prism_mesh(1.35, 0.12, 4.8, 6), pm, p_pts[i] + Vector3(0.0, 4.2, 0.0))
		_add_interact_box(_active_root, p_pts[i] + Vector3(0.0, 2.2, 0.0), Vector3(3.4, 4.0, 3.4), "nw_prism_%d" % i, ConfigManager.t("d_nw_prism") % (i + 1))
		var b_start := p_pts[i] + Vector3(0.0, 5.2, 0.0)
		var b_end := Vector3(-1510.0, oy + 26.0, -1510.0)
		var diff := b_end - b_start
		var beam := _add_beam(_active_root, Vector3.ZERO, diff.length(), 0.45, 1.0, p_cols[i], 0.42)
		beam.global_position = (b_start + b_end) * 0.5
		beam.look_at_from_position((b_start + b_end) * 0.5, b_end, Vector3.UP)
		beam.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		beam.visible = _prisms_ok[i]
		_prism_beams.append(beam)
	DesertHubBase.batch_static_meshes(mz)


func _build_props_mm() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 30808
	var sp_tfs: Array[Transform3D] = []
	var sp_cols: Array[Color] = []
	var palette: Array[Color] = [
		Color(0.24, 0.88, 1.0),
		Color(0.72, 0.36, 1.0),
		Color(1.0, 0.34, 0.72),
		Color(1.0, 0.74, 0.24),
		Color(0.42, 0.60, 1.0),
	]
	for i in range(46):
		var a := rng.randf() * TAU
		var rr := rng.randf_range(82.0, 290.0)
		var px := -1380.0 + cos(a) * rr
		var pz := -1380.0 + sin(a) * rr
		var py := DesertMath.sample_desert_height(px, pz)
		var sc_h := rng.randf_range(1.6, 5.4)
		var sc_w := rng.randf_range(0.85, 1.85)
		sp_tfs.append(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.26, 0.26), rng.randf() * TAU, rng.randf_range(-0.26, 0.26))).scaled(Vector3(sc_w, sc_h, sc_w)), Vector3(px, py + sc_h * 1.4, pz)))
		sp_cols.append(palette[i % palette.size()])
	var cryst_m := StandardMaterial3D.new()
	cryst_m.vertex_color_use_as_albedo = true
	cryst_m.roughness = 0.14; cryst_m.metallic = 0.28
	cryst_m.emission_enabled = true; cryst_m.emission = Color(0.22, 0.16, 0.36); cryst_m.emission_energy_multiplier = 0.45
	_populate_mm(_active_root, "GlassFulgurites", _flat_prism_mesh(1.15, 0.08, 3.8, 6), cryst_m, sp_tfs, 420.0, false, sp_cols)


func _build_interactives() -> void:
	# 5 Musical Singing Crystals (auto-play Simon melody via Replay Crystal!)
	_song_mats.clear(); _storm_mats.clear()
	var s_cols := [Color(1, 0.3, 0.4), Color(1, 0.7, 0.2), Color(0.3, 0.95, 0.5), Color(0.25, 0.85, 1), Color(0.8, 0.4, 1)]
	for si in range(5):
		var sx := -1185.0 - float(si) * 8.0; var sz := -1185.0
		var sy := DesertMath.sample_desert_height(sx, sz)
		var sm := StandardMaterial3D.new(); sm.albedo_color = s_cols[si]; sm.roughness = 0.14; sm.metallic = 0.24
		sm.emission_enabled = true; sm.emission = s_cols[si]; sm.emission_energy_multiplier = 0.55
		_song_mats.append(sm)
		_add_mesh_part(_active_root, _flat_prism_mesh(0.88, 0.12, 4.4, 6), sm, Vector3(sx, sy + 2.2, sz))
		_add_interact_box(_active_root, Vector3(sx, sy + 2.0, sz), Vector3(2.4, 4.0, 2.4), "nw_song_%d" % si, ConfigManager.t("d_nw_song") % (si + 1))
	var r_y := DesertMath.sample_desert_height(-1177.0, -1185.0)
	_add_mesh_part(_active_root, _flat_prism_mesh(0.95, 0.35, 3.0, 6), _make_gold(), Vector3(-1177.0, r_y + 1.5, -1185.0))
	_add_interact_box(_active_root, Vector3(-1177.0, r_y + 1.6, -1185.0), Vector3(2.6, 3.4, 2.6), "nw_song_play", ConfigManager.t("d_nw_song_play_prompt"))

	# 6 Storm / Night glowing shards on beach (active at night OR during sandstorm/fog!)
	_storm_nodes.clear()
	for gi in range(6):
		var gx := -1560.0 - float(gi) * 18.0; var gz := -1560.0 + float(gi % 2) * 28.0
		var gy := maxf(DesertMath.sample_desert_height(gx, gz), 0.6)
		var gm := StandardMaterial3D.new(); gm.albedo_color = Color(0.28, 0.96, 1.0); gm.roughness = 0.12; gm.metallic = 0.25
		gm.emission_enabled = true; gm.emission = Color(0.24, 0.90, 1.0); gm.emission_energy_multiplier = 0.25
		_storm_mats.append(gm)
		_storm_nodes.append(_add_mesh_part(_active_root, _flat_prism_mesh(0.68, 0.08, 2.6, 5), gm, Vector3(gx, gy + 1.3, gz)))
		_add_interact_box(_active_root, Vector3(gx, gy + 1.4, gz), Vector3(2.4, 3.0, 2.4), "nw_storm_%d" % gi, ConfigManager.t("d_nw_storm_prompt"))

	var oy := DesertMath.sample_desert_height(-1510.0, -1510.0)
	_add_interact_box(_active_root, Vector3(-1510.0, oy + 2.2, -1486.0), Vector3(4.5, 4.0, 4.5), "nw_obs_seal", ConfigManager.t("d_nw_obs_seal"))
	_add_altar(Vector3(-1140.0, DesertMath.sample_desert_height(-1140.0, -1140.0), -1140.0), "desert_altar_2048", ConfigManager.t("d_alt_2048"), Color(0.78, 0.44, 1.0))
	_add_altar(Vector3(-1140.0, DesertMath.sample_desert_height(-1140.0, -1160.0), -1160.0), "desert_altar_hexa", ConfigManager.t("d_alt_hexa"), Color(0.32, 0.92, 1.0))
	_add_altar(Vector3(-1160.0, DesertMath.sample_desert_height(-1160.0, -1140.0), -1140.0), "desert_altar_zuma", ConfigManager.t("d_alt_zuma"), Color(1.0, 0.56, 0.24))
	_add_altar(Vector3(-1160.0, DesertMath.sample_desert_height(-1160.0, -1160.0), -1160.0), "desert_altar_memory", ConfigManager.t("d_alt_memory"), Color(0.45, 0.96, 0.56))
	_add_altar(Vector3(-1150.0, DesertMath.sample_desert_height(-1150.0, -1172.0), -1172.0), "desert_altar_nonogram", ConfigManager.t("d_alt_nonogram", "Нонограма"), Color(0.92, 0.46, 0.96))


func is_player_indoors(p: Vector3) -> bool:
	var oy := DesertMath.sample_desert_height(-1510.0, -1510.0)
	return absf(p.x + 1510.0) <= 10.6 and absf(p.z + 1510.0) <= 10.6 and p.y >= oy - 0.5 and p.y <= oy + 12.6


func _hub_tick(delta: float) -> void:
	if _portal_cd > 0.0:
		_portal_cd = maxf(0.0, _portal_cd - delta)
	# Glow Storm Crystals brightly at night or during storm/fog!
	var storm_on: bool = (_manager != null and bool(_manager.is_desert_night_or_storm()))
	for gm: StandardMaterial3D in _storm_mats:
		gm.emission_energy_multiplier = (2.6 + sin(_anim_t * 4.5) * 0.8) if storm_on else 0.15
	# Auto-play Simon crystal melody sequence!
	if _song_playing:
		_song_t += delta
		var step_i := int(_song_t / 0.68)
		if step_i != _song_idx:
			if _song_idx >= 0 and _song_idx < _song_target.size():
				_song_mats[_song_target[_song_idx]].emission_energy_multiplier = 0.55
			_song_idx = step_i
			if step_i < _song_target.size():
				var note_i := _song_target[step_i]
				if note_i < _song_mats.size():
					_song_mats[note_i].emission_energy_multiplier = 4.6
				AudioSfx.play_tone(330.0 + float(note_i) * 110.0, 0.32, "sine", 330.0 + float(note_i) * 110.0, 0.28)
			else:
				_song_playing = false; _song_idx = -1
				if _manager: _manager.toast_requested.emit(ConfigManager.t("d_nw_song_turn"))


func _capture_state() -> void:
	_state = {
		"prism_step": _prism_step.duplicate(),
		"prisms_ok": _prisms_ok.duplicate(),
		"song_done": _song_done,
		"storm_found": _storm_found.duplicate(true),
	}


func _restore_state() -> void:
	if _state.has("prism_step") and _state["prism_step"] is Array:
		var ps: Array = _state["prism_step"]
		for i in range(mini(4, ps.size())): _prism_step[i] = int(ps[i])
	if _state.has("prisms_ok") and _state["prisms_ok"] is Array:
		var po: Array = _state["prisms_ok"]
		for i in range(mini(4, po.size())):
			_prisms_ok[i] = bool(po[i])
			if i < _prism_beams.size() and is_instance_valid(_prism_beams[i]):
				_prism_beams[i].visible = _prisms_ok[i]
	_song_done = bool(_state.get("song_done", _song_done))
	if _state.has("storm_found") and _state["storm_found"] is Dictionary:
		_storm_found = (_state["storm_found"] as Dictionary).duplicate(true)
		for k: String in _storm_found.keys():
			var idx := k.trim_prefix("nw_storm_").to_int()
			if idx >= 0 and idx < _storm_nodes.size() and is_instance_valid(_storm_nodes[idx]):
				_storm_nodes[idx].visible = false


func handle_interact(prop_id: String, player: Node3D, quests) -> Dictionary:
	var base := super.handle_interact(prop_id, player, quests)
	if not base.is_empty(): return base
	if prop_id == "nw_portal_a" or prop_id == "nw_portal_b":
		if _portal_cd > 0.0: return {}
		_portal_cd = 0.8
		var ty := DesertMath.sample_desert_height(-1380.0, -1380.0) + 1.2
		player.global_position = Vector3(-1408.0 if prop_id == "nw_portal_a" else -1352.0, ty, -1380.0)
		AudioSfx.play_boost_whoosh()
		return {"toast": ConfigManager.t("d_nw_portal_go")}
	elif prop_id == "nw_song_play":
		_song_playing = true; _song_t = 0.0; _song_idx = -1; _song_prog = 0
		return {"toast": ConfigManager.t("d_nw_song_listen")}
	elif prop_id.begins_with("nw_prism_"):
		var idx := int(prop_id.substr(9))
		if idx >= 0 and idx < 4:
			_prism_step[idx] = (_prism_step[idx] + 1) % 3
			_prisms_ok[idx] = (_prism_step[idx] == 0)
			if idx < _prism_beams.size(): _prism_beams[idx].visible = _prisms_ok[idx]
			AudioSfx.play_powerup() if _prisms_ok[idx] else AudioSfx.play_ui_click()
			var cnt := (1 if _prisms_ok[0] else 0) + (1 if _prisms_ok[1] else 0) + (1 if _prisms_ok[2] else 0) + (1 if _prisms_ok[3] else 0)
			if _prisms_ok[idx]:
				return {"chips": 50, "toast": ConfigManager.t("d_nw_prism_focus") % [idx + 1, cnt]}
			return {"toast": ConfigManager.t("d_nw_prism_turn") % (idx + 1)}
	elif prop_id.begins_with("nw_song_"):
		var idx := int(prop_id.substr(8))
		AudioSfx.play_tone(330.0 + float(idx) * 110.0, 0.22, "sine", 330.0 + float(idx) * 110.0, 0.25)
		if idx < _song_mats.size():
			_song_mats[idx].emission_energy_multiplier = 3.2
		if _song_done: return {"toast": ConfigManager.t("d_nw_song_done")}
		if idx == _song_target[_song_prog]:
			_song_prog += 1
			if _song_prog >= _song_target.size():
				_song_done = true
				AudioSfx.play_fanfare()
				return {"chips": 140, "toast": ConfigManager.t("d_nw_song_win")}
			return {"toast": ConfigManager.t("d_nw_song_note") % _song_prog}
		_song_prog = 0
		return {"toast": ConfigManager.t("d_nw_song_wrong")}
	elif prop_id.begins_with("nw_storm_"):
		if _storm_found.has(prop_id): return {"toast": ConfigManager.t("d_nw_storm_done")}
		if _manager != null and not _manager.is_desert_night_or_storm():
			return {"toast": ConfigManager.t("d_nw_storm_wait")}
		_storm_found[prop_id] = true
		var s_idx := prop_id.trim_prefix("nw_storm_").to_int()
		if s_idx >= 0 and s_idx < _storm_nodes.size() and is_instance_valid(_storm_nodes[s_idx]):
			_storm_nodes[s_idx].visible = false
		AudioSfx.play_coin()
		return {"chips": 70, "toast": ConfigManager.t("d_nw_storm_ok") % _storm_found.size()}
	elif prop_id == "nw_obs_seal":
		if _seal_claimed: return {"toast": ConfigManager.t("d_nw_seal_done")}
		var cnt := (1 if _prisms_ok[0] else 0) + (1 if _prisms_ok[1] else 0) + (1 if _prisms_ok[2] else 0) + (1 if _prisms_ok[3] else 0)
		if cnt < 4: return {"toast": ConfigManager.t("d_nw_prism_need") % cnt}
		if claim_seal(quests): return {}
	return {}
