class_name SkyClouds
extends Node3D

# Hot-Air Balloon Luna-Park, Bridge Clouds & 1000 High-Altitude Comets:
# - ~324 balloons + ~111 bridge clouds (y = 35m .. 335m) topped by the Royal Golden Balloon
# - 1000 Comets ascending after the balloons (y = 337m .. 1580m) moving along smooth elliptical orbits,
#   variable jump heights by color (from standard Casino jump to 2x Red-Balloon boost) & long misty fading tails
# - Lighthouse Beacons (~108m, ~208m, ~322m Crown), Edge Firework Balloons, ~15% Patrolling Shuttle Cruisers,
#   every 20th Red-Top 2x bounce balloon, neon accelerator hoops, bells, kiosk teleport & sky combo multiplier.

signal cloud_bonus_awarded(cloud_idx: int, bonus: int, visited_count: int, total_count: int)
signal hoop_boost_triggered(hoop_idx: int, bonus: int)
signal sky_bell_rung(bell_idx: int, bonus: int)
signal beacon_activated(balloon_idx: int, kind: String, bonus: int)

const BALLOON_SHADER_PATH := "res://shaders/balloon_envelope.gdshader"

const COMET_COUNT := 1000
const OLD_CLOUD_STEP_XZ := 13.4
const BALLOON_STEP_XZ := 20.1 # 1.5x spacing vs old sky clouds
const DIRECT_MAX_XZ := 21.5
const DIRECT_MAX_DY := 5.2
const BRIDGE_MAX_XZ := 13.8
const BRIDGE_MAX_DY := 4.8

const BASE_BALLOON_BONUS := 40
const BASE_CLOUD_BONUS := 25
const BASE_COMET_BONUS := 30
const TIER_BONUS := 12

const COMET_PALETTES: Array[Color] = [
	Color(0.32, 0.76, 1.00), # 0: Ice Blue (standard casino jump)
	Color(0.28, 0.96, 0.80), # 1: Turquoise
	Color(0.42, 0.96, 0.44), # 2: Emerald Green
	Color(1.00, 0.90, 0.28), # 3: Starlight Gold
	Color(0.78, 0.44, 1.00), # 4: Electric Violet
	Color(1.00, 0.50, 0.16), # 5: Solar Orange
	Color(1.00, 0.16, 0.18), # 6: Crimson Red (2x red-balloon jump)
]
const COMET_TAIL_SHADER_PATH := "res://shaders/comet_tail.gdshader"
const COMET_MIST_POOL_COUNT := 240
const ARTIFACT_COUNT := 50

# Primary & secondary vibrant luna-park balloon palette pairs [primary, secondary]
const BALLOON_PALETTES: Array[Array] = [
	[Color(0.95, 0.22, 0.26), Color(0.99, 0.94, 0.78)], # Ruby & Cream
	[Color(0.98, 0.56, 0.14), Color(0.18, 0.30, 0.68)], # Tangerine & Navy
	[Color(0.96, 0.80, 0.18), Color(0.86, 0.18, 0.32)], # Sun Gold & Crimson
	[Color(0.16, 0.76, 0.44), Color(0.98, 0.92, 0.42)], # Emerald & Lemon
	[Color(0.14, 0.74, 0.90), Color(0.98, 0.96, 0.94)], # Turquoise & Snow
	[Color(0.24, 0.42, 0.94), Color(0.98, 0.78, 0.22)], # Royal Blue & Gold
	[Color(0.64, 0.26, 0.88), Color(0.42, 0.95, 0.86)], # Violet & Mint
	[Color(0.95, 0.26, 0.62), Color(0.98, 0.95, 0.86)], # Magenta & Ivory
	[Color(0.96, 0.42, 0.36), Color(0.22, 0.74, 0.76)], # Coral & Teal
	[Color(0.30, 0.86, 0.68), Color(0.22, 0.28, 0.56)], # Seafoam & Indigo
	[Color(0.88, 0.20, 0.34), Color(0.26, 0.80, 0.94)], # Cherry & Sky Blue
	[Color(0.98, 0.72, 0.24), Color(0.98, 0.97, 0.95)], # Saffron & Pearl
]

var clouds: Array[Dictionary] = [] # Unified walkable platforms (balloons & bridge clouds)
var hoops: Array[Dictionary] = []
var bells: Array[Dictionary] = []
var beacons: Array[Dictionary] = []

var _visited: Dictionary = {}
var _combo_streak: int = 0
var _active_checkpoint_idx: int = -1
var _unlocked_checkpoints: Dictionary = {}
var _fired_beacons: Dictionary = {}
var _bells_rung: Dictionary = {}
var _hoop_cd: Dictionary = {}

var _player: Node3D
var _ferris_pos: Vector3 = Vector3(-56.0, 14.5, 32.0)
var _height_fn: Callable = Callable()

# Batched rendering nodes
var _envelope_mm: MultiMeshInstance3D
var _basket_mm: MultiMeshInstance3D
var _flame_mm: MultiMeshInstance3D
var _puff_mm: MultiMeshInstance3D
var _beacon_halo_mm: MultiMeshInstance3D
var _super_cap_mm: MultiMeshInstance3D
var _comet_mm: MultiMeshInstance3D
var _comet_tail_mm: MultiMeshInstance3D
var _comet_mist_mm: MultiMeshInstance3D

var _envelope_mat: ShaderMaterial
var _flame_mat: StandardMaterial3D
var _cloud_mat: StandardMaterial3D
var _super_cap_mat: StandardMaterial3D
var _comet_mat: ShaderMaterial
var _comet_tail_mat: ShaderMaterial
var _comet_mist_mat: ShaderMaterial
var _comet_mesh_hi: Mesh
var _comet_mesh_lo: Mesh
var _tail_mesh_hi: Mesh
var _tail_mesh_lo: Mesh
var _puff_mesh_hi: Mesh
var _puff_mesh_lo: Mesh
var _far_sky_lod: bool = false
var _puff_tfs: Array[Transform3D] = []
var _balloon_indices: Array[int] = []
var _comet_indices: Array[int] = []
var _comet_sync_parity: int = 0
var _far_sync_accum: float = 0.0
const COMET_COL_POOL_COUNT := 48
var _comet_col_pool: Array[Dictionary] = []
var _comet_col_by_ci: Dictionary = {}
var _shadow_tier: int = 0
var _balloon_shadows_on: bool = false
var _mist_pool: Array[Dictionary] = []
var _mist_cursor: int = 0
var _mist_spawn_accum: float = 0.0
var _mist_spawn_rr: int = 0
var _crown_claimed: bool = false

var _bounce_t: Dictionary = {} # cloud_idx -> remaining bounce anim time
var _burner_lift_t: Dictionary = {} # balloon cloud_idx -> remaining burner boost time
var _static_tfs_built: bool = false
var _anim_t: float = 0.0
var _minigame_frozen: bool = false
var _is_dark: bool = false
var _darkness: float = 0.0

var _fx_burst_particles: GPUParticles3D
var _fx_firework_particles: GPUParticles3D
var _hoop_nodes: Array[Node3D] = []
var _bell_nodes: Array[Dictionary] = []
var _beacon_nodes: Dictionary = {} # balloon_idx -> basket props + flag_mat
var _top_beacon_nodes: Dictionary = {} # balloon_idx -> top observation deck props + flag_mat_top
var _lang_entries: Array[Dictionary] = [] # {"node": Node, "key": String, "is_label": bool}
var _highest_comet_idx: int = -1
var _comet_ufo_root: Node3D
var _ufo_deck_body: StaticBody3D
var _ufo_saucer_body: StaticBody3D
var _artifacts: Array[Dictionary] = []
var _collected_artifacts: Dictionary = {}
var _last_artifact_game_id: String = ""
var _artifact_prism_mm: MultiMeshInstance3D
var _artifact_ring_mm: MultiMeshInstance3D


func _reg_lang_prop(node: Node, key: String, is_label: bool = false) -> void:
	_lang_entries.append({"node": node, "key": key, "is_label": is_label})


func _refresh_language_texts() -> void:
	for e: Dictionary in _lang_entries:
		var n := e.get("node") as Node
		var k := str(e.get("key", ""))
		if not is_instance_valid(n) or k == "":
			continue
		if bool(e.get("is_label", false)):
			(n as Label3D).text = ConfigManager.t(k)
		else:
			n.set_meta("interact_title", ConfigManager.t(k))


func setup(ferris_pos: Vector3, ferris_rot_y: float, terrain_height_fn: Callable = Callable()) -> void:
	_ferris_pos = ferris_pos
	_height_fn = terrain_height_fn
	_lang_entries.clear()
	_build_layout(ferris_pos, ferris_rot_y)
	_build_visuals_and_colliders(ferris_pos, ferris_rot_y)
	_refresh_visual_states()
	if not ConfigManager.language_changed.is_connected(_refresh_language_texts):
		ConfigManager.language_changed.connect(_refresh_language_texts)


func _exit_tree() -> void:
	if ConfigManager.language_changed.is_connected(_refresh_language_texts):
		ConfigManager.language_changed.disconnect(_refresh_language_texts)


func set_player(p_player: Node3D) -> void:
	_player = p_player


func set_shadow_quality(shadow_tier: int) -> void:
	_shadow_tier = shadow_tier
	var ref_y := _player.global_position.y if is_instance_valid(_player) else 6.0
	_update_balloon_shadow_mode(ref_y)


func _update_balloon_shadow_mode(ref_y: float) -> void:
	var want_sh := _shadow_tier >= 2 and ref_y < 140.0
	if is_instance_valid(_envelope_mm) and (want_sh != _balloon_shadows_on or (_envelope_mm.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON) != want_sh):
		_balloon_shadows_on = want_sh
		_envelope_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if want_sh else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func set_darkness(is_dark: bool, dark_k: float) -> void:
	_is_dark = is_dark
	_darkness = clampf(dark_k, 0.0, 1.0)
	if _envelope_mat:
		_envelope_mat.set_shader_parameter("dark_glow", _darkness if _is_dark else 0.0)
	if _flame_mat:
		_flame_mat.emission_energy_multiplier = lerpf(2.2, 4.4, _darkness if _is_dark else 0.0)
	if _cloud_mat:
		_cloud_mat.emission_energy_multiplier = lerpf(0.0, 0.16, _darkness if _is_dark else 0.0)
	if _super_cap_mat:
		_super_cap_mat.emission_energy_multiplier = lerpf(0.45, 1.35, _darkness if _is_dark else 0.0)
	if _comet_mat:
		_comet_mat.set_shader_parameter("dark_glow", _darkness if _is_dark else 0.0)


func _build_layout(ferris_pos: Vector3, ferris_rot_y: float) -> void:
	clouds.clear()
	hoops.clear()
	bells.clear()
	beacons.clear()

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261203

	var door_dir := Vector3(sin(ferris_rot_y), 0.0, cos(ferris_rot_y)).normalized()
	var c0_pos := ferris_pos + door_dir * 6.4 + Vector3(0.0, 20.9, 0.0)
	# Index 0: Starter Plush Cloud directly outside Ferris Wheel top doorway
	clouds.append({
		"kind": "cloud",
		"pos": c0_pos,
		"base_pos": c0_pos,
		"radius": 3.6,
		"tier": 0,
		"parent": -1,
		"mm_idx": -1,
		"puff_start": 0,
		"puff_count": 0,
	})

	# Generate ~260 hot-air balloons in a chaotic staggered checkerboard 3D volume
	# spanning X:[-198..198], Z:[-194..194], rising across strata from ~37m up to ~335m.
	var balloons: Array[int] = []

	# First balloon immediately next to Ferris starter cloud (y+3.0, clear celebratory entrance)
	var b1_pos := c0_pos + (door_dir * 7.8 + Vector3(6.5, 3.2, -3.5))
	var b1_idx := _append_balloon(b1_pos, 3.85, 0, rng, false, false)
	clouds[b1_idx]["has_burner"] = true
	balloons.append(b1_idx)

	# Anchor steps ascending smoothly out from Ferris area up into the lower-mid valley field
	var seed_steps: Array[Vector3] = [
		Vector3(-42.0, 44.0, 14.0),
		Vector3(-24.0, 49.0, 2.0),
		Vector3(-8.0, 54.0, -14.0),
		Vector3(-64.0, 50.0, -10.0),
		Vector3(-46.0, 56.0, -28.0),
	]
	for sp: Vector3 in seed_steps:
		var bi := _append_balloon(sp, rng.randf_range(3.35, 3.9), -1, rng, false, false)
		balloons.append(bi)

	# Chaotic 3D staggered checkerboard growth covering ALL valley quadrants (y=36..115m)
	# and climbing organically into a high-altitude sky parkour archipelago (y=115..335m).
	# Every balloon grows at ~1.5x old cloud spacing (14.5..22.5m horizontal, varied closer/farther & higher/lower).
	var is_clear_3d := func(cand: Vector3) -> bool:
		if absf(cand.x) > 198.0 or absf(cand.z) > 194.0 or cand.y < 34.0 or cand.y > 338.0:
			return false
		if Vector2(cand.x - ferris_pos.x, cand.z - ferris_pos.z).length() < 15.0 and cand.y < 46.0:
			return false
		for ex_i: int in balloons:
			var ep: Vector3 = clouds[ex_i]["base_pos"]
			if Vector2(ep.x - cand.x, ep.z - cand.z).length() < 12.4 and absf(ep.y - cand.y) < 12.2:
				return false
		return true

	# Phase A: Valley-wide staggered archipelago reaching NW, NE, SE, SW & Center (~145 balloons, y=36..118m)
	var valley_sectors: Array[Vector2] = [
		Vector2(-168.0, -148.0), # NW
		Vector2(168.0, -142.0),  # NE
		Vector2(168.0, 142.0),   # SE
		Vector2(-162.0, 148.0),  # SW
		Vector2(0.0, 0.0),       # Center fill
	]
	for sec_i: int in range(valley_sectors.size()):
		var goal_xz := valley_sectors[sec_i]
		var target_total := 26 * (sec_i + 1) + 6
		var fails := 0
		while balloons.size() < target_total and fails < 260:
			# Pick frontier balloon biased toward goal_xz for 65% of spawns, random cluster growth for 35%
			var anchor_i := balloons[rng.randi_range(0, balloons.size() - 1)]
			if rng.randf() < 0.72:
				var best_a := anchor_i
				var best_ad := 1e9
				var check_cnt := mini(balloons.size(), 24)
				for _t: int in range(check_cnt):
					var cand_i := balloons[rng.randi_range(0, balloons.size() - 1)]
					var cp: Vector3 = clouds[cand_i]["base_pos"]
					if cp.y > 108.0:
						continue
					var d := Vector2(cp.x - goal_xz.x, cp.z - goal_xz.y).length()
					if d < best_ad:
						best_ad = d
						best_a = cand_i
				anchor_i = best_a

			var ap: Vector3 = clouds[anchor_i]["base_pos"]
			var best_cand := Vector3.ZERO
			var best_score := -1e9
			var found := false
			for _k: int in range(10):
				var ang := float(_k) * (TAU / 6.0) + rng.randf_range(-0.45, 0.45)
				var step_r := rng.randf_range(14.5, 22.2) # Varied 1.5x checkerboard distance
				var checker_y := 3.9 if ((balloons.size() + _k) % 2 == 0) else -3.5
				var dy := clampf(checker_y + rng.randf_range(-1.8, 2.4), -6.5, 5.1)
				var cand := Vector3(ap.x + cos(ang) * step_r, clampf(ap.y + dy, 36.0, 114.0), ap.z + sin(ang) * step_r)
				if not is_clear_3d.call(cand):
					continue
				var dist_goal := Vector2(cand.x - goal_xz.x, cand.z - goal_xz.y).length()
				var min_ex_d := 1e9
				for ex_j: int in balloons:
					min_ex_d = minf(min_ex_d, (clouds[ex_j]["base_pos"] as Vector3).distance_to(cand))
				var sc := -dist_goal * 0.45 + minf(min_ex_d, 26.0) * 1.4 + rng.randf_range(0.0, 6.0)
				if sc > best_score:
					best_score = sc
					best_cand = cand
					found = true
			if found:
				balloons.append(_append_balloon(best_cand, rng.randf_range(3.3, 4.05), _tier_for_height(best_cand.y), rng, false, false))
				fails = 0
			else:
				fails += 1

	# Phase B: Climbing sky-archipelago (~142 balloons rising broadly across mid/high tiers from ~100m up to ~332m)
	var b_fails := 0
	var climb_phase := 0.0
	while balloons.size() < 278 and b_fails < 400:
		# Advance peak altitude cleanly with top-4 leaders (~76%), while widening checkerboard shelves laterally (~24%)
		var top_pool: Array[int] = balloons.duplicate()
		top_pool.sort_custom(func(a: int, b: int) -> bool: return float(clouds[a]["base_pos"].y) > float(clouds[b]["base_pos"].y))
		var is_shelf := rng.randf() >= 0.76
		var pick_lim := mini(top_pool.size(), 16 if is_shelf else 4)
		var anchor_i := top_pool[rng.randi_range(0, pick_lim - 1)]
		var ap: Vector3 = clouds[anchor_i]["base_pos"]
		climb_phase += 0.48
		var lat_goal := Vector2(cos(climb_phase) * 95.0, sin(climb_phase * 0.85) * 95.0)
		var best_cand := Vector3.ZERO
		var best_score := -1e9
		var found := false
		for _k: int in range(12):
			var ang := float(_k) * (TAU / 6.0) + rng.randf_range(-0.42, 0.42)
			var step_r := rng.randf_range(14.5, 22.0)
			var dy := rng.randf_range(-2.8, 3.2) if is_shelf else rng.randf_range(4.1, 5.2)
			var cand := Vector3(ap.x + cos(ang) * step_r, clampf(ap.y + dy, 45.0, 334.0), ap.z + sin(ang) * step_r)
			if absf(cand.x) > 165.0 or absf(cand.z) > 165.0:
				continue
			if not is_clear_3d.call(cand):
				continue
			var goal_pen := Vector2(cand.x - lat_goal.x, cand.z - lat_goal.y).length() * 0.14
			var sc := (cand.y - ap.y) * 2.5 - goal_pen + rng.randf_range(0.0, 4.5)
			if sc > best_score:
				best_score = sc
				best_cand = cand
				found = true
		if found:
			balloons.append(_append_balloon(best_cand, rng.randf_range(3.25, 4.0), _tier_for_height(best_cand.y), rng, false, false))
			b_fails = 0
		else:
			b_fails += 1

	# Promote 3 showcase balloons at key altitudes (~108m, ~208m, ~322m Crown) to Giant Beacon Lighthouses
	var target_beacon_heights: Array[float] = [108.0, 208.0, 322.0]
	var crown_bi := -1
	for b_h: float in target_beacon_heights:
		var best_bi := -1
		var best_score := 1e9
		for bi: int in balloons:
			if bool(clouds[bi].get("is_beacon", false)):
				continue
			var bp: Vector3 = clouds[bi]["base_pos"]
			var score := absf(bp.y - b_h) * 2.4 + Vector2(bp.x, bp.z).length() * 0.25
			if score < best_score:
				best_score = score
				best_bi = bi
		if best_bi >= 0:
			var is_cr := b_h >= 300.0
			_promote_to_beacon(best_bi, is_cr)
			if is_cr:
				crown_bi = best_bi

	# Promote 3 vibrant edge Firework Balloons (W lake side, E mountain side, S race track side)
	var fw_targets: Array[Vector2] = [Vector2(-125.0, -35.0), Vector2(125.0, -45.0), Vector2(45.0, 125.0)]
	for fwt: Vector2 in fw_targets:
		var best_fb := -1
		var best_d := 1e9
		for bi: int in balloons:
			if bool(clouds[bi].get("is_beacon", false)) or bool(clouds[bi].get("is_firework_balloon", false)):
				continue
			var bp: Vector3 = clouds[bi]["base_pos"]
			if bp.y < 65.0 or bp.y > 185.0:
				continue
			var d := Vector2(bp.x - fwt.x, bp.z - fwt.y).length()
			if d < best_d:
				best_d = d
				best_fb = bi
		if best_fb >= 0:
			clouds[best_fb]["is_firework_balloon"] = true
			clouds[best_fb]["radius"] = maxf(float(clouds[best_fb]["radius"]), 4.9)
			clouds[best_fb]["basket_drop"] = float(clouds[best_fb]["radius"]) * 2.42
			clouds[best_fb]["col_primary"] = Color(0.95, 0.24, 0.62)
			clouds[best_fb]["col_secondary"] = Color(0.24, 0.92, 0.98)
			clouds[best_fb]["pattern_code"] = 0.94

	# ~15% Patrolling Shuttle Cruisers ("Аеростати-маршрутки") orbit smoothly across valley sectors;
	# ~28% get interactive burners.
	var cruiser_cnt := 0
	for bi: int in balloons:
		if bool(clouds[bi].get("is_beacon", false)) or bool(clouds[bi].get("is_firework_balloon", false)) or bi <= 2:
			continue
		if rng.randf() < 0.28:
			clouds[bi]["has_burner"] = true
		if rng.randf() < 0.16 and cruiser_cnt < 46:
			cruiser_cnt += 1
			clouds[bi]["is_cruiser"] = true
			clouds[bi]["orbit_rx"] = rng.randf_range(16.0, 28.0)
			clouds[bi]["orbit_rz"] = rng.randf_range(12.0, 22.0)
			clouds[bi]["orbit_ry"] = rng.randf_range(1.6, 3.4)
			clouds[bi]["drift_spd"] = rng.randf_range(0.18, 0.30)

	# Build Connectivity Spanning Graph from #0 & insert Bridge Clouds (1-2 clouds between ~30% of pairs)
	# Any step wider than BRIDGE_MAX or steeper than DIRECT_MAX automatically gets stepped!
	_connect_and_bridge_balloons(rng)

	# After balloons & Royal Crown peak, build 1000 fast sharp-trajectory Comets rising up into space
	_build_comets_sky_belt(rng, crown_bi)

	# Initialize exact starting live position for every balloon/comet & mark every 20th balloon as Red Top (2x bounce height)
	var b_seq := 0
	for i: int in range(clouds.size()):
		if clouds[i]["kind"] == "balloon":
			b_seq += 1
			if b_seq % 20 == 0:
				clouds[i]["is_super_bounce"] = true
			clouds[i]["pos"] = _compute_balloon_live_pos(i)
		elif clouds[i]["kind"] == "comet":
			clouds[i]["pos"] = _compute_balloon_live_pos(i)


func _tier_for_height(y: float) -> int:
	if y >= 250.0:
		return 3
	if y >= 165.0:
		return 2
	if y >= 85.0:
		return 1
	return 0


func _append_balloon(pos: Vector3, rad: float, tier: int, rng: RandomNumberGenerator, is_beacon: bool, is_crown: bool) -> int:
	var idx := clouds.size()
	var pal_i := rng.randi_range(0, BALLOON_PALETTES.size() - 1)
	var pal: Array = BALLOON_PALETTES[pal_i]
	# Mix evenly: ~25% Solid, ~35% Checkered ("кубиками"), ~40% Striped ("у смужку" vertical/spiral)
	var r_pat := rng.randf()
	var pat_code := 0.05 if r_pat < 0.25 else (0.36 if r_pat < 0.60 else (0.70 if r_pat < 0.85 else 0.94))
	if is_crown:
		pal = [Color(0.98, 0.82, 0.20), Color(0.99, 0.97, 0.90)]
		pat_code = 0.70
	var da := rng.randf() * TAU
	var dy_tilt := rng.randf_range(-0.55, 0.55)
	var d_axis := Vector3(cos(da), dy_tilt, sin(da)).normalized()
	var d_dist := rng.randf_range(1.2, 4.2) if not is_beacon else rng.randf_range(0.9, 1.8)
	var d_spd := rng.randf_range(0.26, 0.56)
	var d_phase := rng.randf() * TAU
	var b_drop := rad * 2.55
	clouds.append({
		"kind": "balloon",
		"pos": pos,
		"base_pos": pos,
		"radius": rad,
		"tier": tier,
		"parent": -1,
		"mm_idx": -1,
		"super_mm_idx": -1,
		"col_primary": pal[0],
		"col_secondary": pal[1],
		"pattern_code": pat_code,
		"basket_drop": b_drop,
		"is_beacon": is_beacon,
		"is_crown": is_crown,
		"is_firework_balloon": false,
		"is_super_bounce": false,
		"has_burner": is_beacon or rng.randf() < 0.26,
		"is_cruiser": false,
		"drift_axis": d_axis,
		"drift_dist": d_dist,
		"drift_spd": d_spd,
		"drift_phase": d_phase,
		"puff_start": 0,
		"puff_count": 0,
	})
	return idx


func _promote_to_beacon(idx: int, is_crown: bool) -> void:
	var c := clouds[idx]
	c["is_beacon"] = true
	c["is_crown"] = is_crown
	c["is_cruiser"] = false
	c["drift_dist"] = minf(float(c.get("drift_dist", 1.2)), 1.3)
	c["drift_spd"] = minf(float(c.get("drift_spd", 0.30)), 0.34)
	c["has_burner"] = true
	c["radius"] = 7.4 if is_crown else 6.1
	c["basket_drop"] = float(c["radius"]) * 2.38
	if is_crown:
		c["col_primary"] = Color(0.99, 0.82, 0.22)
		c["col_secondary"] = Color(1.0, 0.98, 0.92)
		c["pattern_code"] = 0.70
	else:
		c["col_primary"] = Color(0.92, 0.20, 0.42) if int(idx) % 2 == 0 else Color(0.18, 0.78, 0.92)
		c["col_secondary"] = Color(0.99, 0.95, 0.76)
		c["pattern_code"] = 0.36
	beacons.append({"balloon_idx": idx, "is_crown": is_crown})


func _build_comets_sky_belt(rng: RandomNumberGenerator, crown_bi: int) -> void:
	var start_bi := crown_bi
	if start_bi < 0:
		var best_y := -1e9
		for i: int in range(clouds.size()):
			if clouds[i]["kind"] == "balloon" and float(clouds[i]["base_pos"].y) > best_y:
				best_y = float(clouds[i]["base_pos"].y)
				start_bi = i
	if start_bi < 0:
		return

	var spine_idxs: Array[int] = []
	var prev_anchor := start_bi
	var orbit_ang := 0.25
	for ci: int in range(COMET_COUNT):
		var use_recent := (spine_idxs.size() >= 1)
		var anchor_i := prev_anchor
		if use_recent:
			var win := mini(spine_idxs.size(), 12 if rng.randf() < 0.25 else 5)
			anchor_i = spine_idxs[spine_idxs.size() - rng.randi_range(1, win)]
		var ap: Vector3 = clouds[anchor_i]["base_pos"]

		var chosen := Vector3.ZERO
		var found := false
		for _try: int in range(14):
			orbit_ang += rng.randf_range(0.42, 1.15)
			var step_xz := rng.randf_range(13.5, 20.5)
			var dy := rng.randf_range(1.3, 3.9) if ci > 0 else rng.randf_range(2.8, 4.6)
			if ap.y >= 1950.0:
				dy = rng.randf_range(-1.8, 1.2)
			var dx := cos(orbit_ang)
			var dz := sin(orbit_ang)
			if absf(ap.x + dx * step_xz) > 400.0:
				dx = -dx
			if absf(ap.z + dz * step_xz) > 400.0:
				dz = -dz
			var cand := Vector3(clampf(ap.x + dx * step_xz, -420.0, 420.0), minf(ap.y + dy, 2150.0), clampf(ap.z + dz * step_xz, -420.0, 420.0))
			var too_close := false
			var check_start := maxi(0, spine_idxs.size() - 96)
			for j: int in range(check_start, spine_idxs.size()):
				if (clouds[spine_idxs[j]]["base_pos"] as Vector3).distance_to(cand) < 12.2:
					too_close = true
					break
			if not too_close:
				chosen = cand
				found = true
				break

		if not found:
			var fp: Vector3 = clouds[prev_anchor]["base_pos"]
			var back_dir := Vector2(-fp.x, -fp.z).normalized() if Vector2(fp.x, fp.z).length() > 160.0 else Vector2(cos(float(ci) * 0.9), sin(float(ci) * 0.9))
			chosen = Vector3(clampf(fp.x + back_dir.x * 16.5, -420.0, 420.0), minf(fp.y + 2.4, 2150.0), clampf(fp.z + back_dir.y * 16.5, -420.0, 420.0))
			anchor_i = prev_anchor

		var ang_o := rng.randf() * TAU
		var d_ax1 := Vector3(cos(ang_o), rng.randf_range(-0.11, 0.11), sin(ang_o)).normalized()
		var d_ax2 := d_ax1.cross(Vector3.UP).normalized()
		if d_ax2.length_squared() < 0.01:
			d_ax2 = Vector3.FORWARD
		d_ax2 = (d_ax2 + Vector3(0.0, rng.randf_range(-0.11, 0.11), 0.0)).normalized()
		d_ax2 = (d_ax2 - d_ax1 * d_ax2.dot(d_ax1)).normalized()

		# Each comet gets a unique elliptical orbit size & individual speed (1.3-2.0x slower than walk..sprint)
		var orbit_rx := rng.randf_range(6.8, 16.5)
		var orbit_rz := orbit_rx * rng.randf_range(0.54, 0.86)
		var orbit_lin_spd := rng.randf_range(PlayerController.WALK_SPEED, PlayerController.SPRINT_SPEED) / rng.randf_range(1.3, 2.0)
		var eff_r := sqrt((orbit_rx * orbit_rx + orbit_rz * orbit_rz) * 0.5)
		var ang_spd := orbit_lin_spd / maxf(eff_r, 0.5)
		var orbit_dir := -1.0 if rng.randf() < 0.5 else 1.0
		var phase0 := rng.randf() * TAU

		var pal_idx := 4 if ci == 0 else ((ci * 5 + 4) % COMET_PALETTES.size())
		var jump_t := float(pal_idx) / float(maxi(1, COMET_PALETTES.size() - 1))
		# Halve comet jump heights (1/sqrt(2) velocity), with minimum height = 3x valley jump height
		var old_v_eff := lerpf(PlayerController.JUMP_VELOCITY, PlayerController.CLOUD_JUMP_VELOCITY * sqrt(2.0), jump_t) * PlayerController.COMET_JUMP_MULT
		var min_v_eff := PlayerController.JUMP_VELOCITY * sqrt(3.0 / PlayerController.COMET_GRAVITY_DIV)
		var jump_vy := maxf(min_v_eff, old_v_eff / sqrt(2.0)) / PlayerController.COMET_JUMP_MULT

		var comet_idx := clouds.size()
		var c_dict := {
			"kind": "comet",
			"pos": chosen,
			"base_pos": chosen,
			"vel": Vector3(0.0, 0.0, orbit_lin_spd),
			"accel": Vector3.ZERO,
			"radius": rng.randf_range(2.65, 3.35),
			"tier": 3 + clampi(int((chosen.y - 335.0) / 280.0), 0, 5),
			"parent": anchor_i,
			"mm_idx": ci,
			"halo_mm_idx": -1,
			"pal_idx": pal_idx,
			"jump_vy": jump_vy,
			"col_primary": COMET_PALETTES[pal_idx],
			"drift_axis": d_ax1,
			"drift_axis_b": d_ax2,
			"orbit_rx": orbit_rx,
			"orbit_rz": orbit_rz,
			"orbit_lin_spd": orbit_lin_spd,
			"drift_dist": orbit_rx,
			"drift_spd": ang_spd,
			"orbit_dir": orbit_dir,
			"drift_phase": phase0,
			"puff_start": 0,
			"puff_count": 0,
		}
		var init_st := _eval_comet_orbit(c_dict, 0.0)
		c_dict["pos"] = init_st["pos"]
		c_dict["vel"] = init_st["vel"]
		c_dict["accel"] = init_st["accel"]
		clouds.append(c_dict)
		spine_idxs.append(comet_idx)
		prev_anchor = comet_idx

	_highest_comet_idx = -1
	var peak_comet_y := -1e9
	for ci_h: int in spine_idxs:
		var cy := float(clouds[ci_h]["base_pos"].y)
		if cy > peak_comet_y:
			peak_comet_y = cy
			_highest_comet_idx = ci_h
	if _highest_comet_idx >= 0:
		clouds[_highest_comet_idx]["radius"] = 4.5
		var h_orb := _eval_comet_orbit(clouds[_highest_comet_idx], 0.0)
		clouds[_highest_comet_idx]["pos"] = h_orb["pos"]
		clouds[_highest_comet_idx]["vel"] = h_orb["vel"]
		clouds[_highest_comet_idx]["accel"] = h_orb["accel"]


func _connect_and_bridge_balloons(rng: RandomNumberGenerator) -> void:
	# Build Minimum-Cost Spanning Tree rooted at #0 over all balloons so every island is connected!
	var n_init := clouds.size()
	var in_tree: Array[bool] = []
	in_tree.resize(n_init)
	for k: int in range(n_init):
		in_tree[k] = (k == 0)

	var edges: Array[Vector2i] = []
	for _step: int in range(n_init - 1):
		var best_u := -1
		var best_v := -1
		var best_cost := 1e9
		for v: int in range(n_init):
			if in_tree[v]:
				continue
			var pv: Vector3 = clouds[v]["base_pos"]
			for u: int in range(n_init):
				if not in_tree[u]:
					continue
				var pu: Vector3 = clouds[u]["base_pos"]
				var d_xz := Vector2(pv.x - pu.x, pv.z - pu.z).length()
				var dy := pv.y - pu.y
				# Strongly prefer upward climbs <= 5m per hop or clean horizontal 1.5x hops (~15..24m)
				var dy_pen := absf(dy) * (4.2 if dy > 4.8 else (1.3 if dy >= 0.0 else 0.7))
				var cost := d_xz + dy_pen
				if cost < best_cost:
					best_cost = cost
					best_u = u
					best_v = v
		if best_v < 0:
			break
		in_tree[best_v] = true
		clouds[best_v]["parent"] = best_u
		edges.append(Vector2i(best_u, best_v))

	# Subdivide overly wide/tall tree gaps with staggered intermediate Balloons so direct neighbor links
	# keep ~1.5x checkerboard spacing (d_xz <= 24m, |dy| <= 8.5m) instead of turning into cloud lines.
	var refined_links: Array[Vector2i] = []
	for link: Vector2i in edges:
		var pu: Vector3 = clouds[link.x]["base_pos"]
		var pv: Vector3 = clouds[link.y]["base_pos"]
		var d_xz := Vector2(pv.x - pu.x, pv.z - pu.z).length()
		var dy := pv.y - pu.y
		var steps := maxi(1, maxi(int(ceil(d_xz / 21.5)), int(ceil(absf(dy) / 7.8))))
		if steps <= 1:
			refined_links.append(link)
		else:
			var perp := Vector3(-(pv.z - pu.z), 0.0, pv.x - pu.x)
			perp = perp.normalized() if perp.length_squared() > 0.01 else Vector3.RIGHT
			var prev_b := link.x
			for s: int in range(1, steps):
				var t := float(s) / float(steps)
				var jitter := (5.2 if (s % 2 == 1) else -5.2) + rng.randf_range(-2.2, 2.2)
				var b_pos := pu.lerp(pv, t) + perp * jitter + Vector3(0.0, (2.2 if (s % 2 == 1) else -2.2), 0.0)
				b_pos.x = clampf(b_pos.x, -198.0, 198.0)
				b_pos.z = clampf(b_pos.z, -194.0, 194.0)
				var new_b := _append_balloon(b_pos, rng.randf_range(3.3, 4.0), _tier_for_height(b_pos.y), rng, false, false)
				refined_links.append(Vector2i(prev_b, new_b))
				prev_b = new_b
			refined_links.append(Vector2i(prev_b, link.y))

	# Also collect ~40 secondary cross-sector balloon pairs for loops/alternative routes
	var extra_pairs: Array[Vector2i] = []
	var edge_set: Dictionary = {}
	for e: Vector2i in refined_links:
		edge_set[Vector2i(mini(e.x, e.y), maxi(e.x, e.y))] = true

	var bal_total := clouds.size()
	for a: int in range(1, bal_total, 3):
		var pa: Vector3 = clouds[a]["base_pos"]
		for b: int in range(a + 1, bal_total):
			if clouds[b]["kind"] != "balloon":
				continue
			var key := Vector2i(a, b)
			if edge_set.has(key):
				continue
			var pb: Vector3 = clouds[b]["base_pos"]
			var d_xz := Vector2(pb.x - pa.x, pb.z - pa.z).length()
			if d_xz >= 13.5 and d_xz <= 25.5 and absf(pb.y - pa.y) <= 7.8:
				extra_pairs.append(key)
				edge_set[key] = true
				if extra_pairs.size() >= 42:
					break
		if extra_pairs.size() >= 42:
			break

	var all_links: Array[Vector2i] = []
	all_links.append_array(refined_links)
	all_links.append_array(extra_pairs)

	# Place 1-2 fluffy Bridge Clouds between ~30% of adjacent balloon pairs (prioritizing wider/steeper hops)
	var desired_bridged := int(round(float(all_links.size()) * 0.30))
	var bridged_count := 0
	var chosen_links: Dictionary = {}
	var hoops_cand: Array[Dictionary] = []

	for li: int in range(all_links.size()):
		var link := all_links[li]
		var pa: Vector3 = clouds[link.x]["base_pos"]
		var pb: Vector3 = clouds[link.y]["base_pos"]
		var d_xz := Vector2(pb.x - pa.x, pb.z - pa.z).length()
		var dy := pb.y - pa.y
		var rad_bonus := (float(clouds[link.x]["radius"]) + float(clouds[link.y]["radius"])) * 0.45
		var must_bridge := (d_xz > 19.2 + rad_bonus * 0.25) or (dy > 5.0) or (dy < -16.0)
		if must_bridge:
			_insert_bridge_clouds(link.x, link.y, rng)
			chosen_links[li] = true
			bridged_count += 1
		elif d_xz >= 12.5 and d_xz <= 23.0 and absf(dy) <= 5.5 and hoops_cand.size() < 24 and rng.randf() < 0.28:
			hoops_cand.append({"a": link.x, "b": link.y, "pa": pa, "pb": pb})

	# Top up remaining bridge budget up to ~30% of balloon links cleanly on scenic pairs
	for li: int in range(all_links.size()):
		if bridged_count >= desired_bridged:
			break
		if chosen_links.has(li):
			continue
		if rng.randf() < 0.42:
			var link2 := all_links[li]
			_insert_bridge_clouds(link2.x, link2.y, rng)
			chosen_links[li] = true
			bridged_count += 1

	# Final strict BFS guarantee: if ANY node in `clouds` isn't reachable via comfortable steps from #0,
	# chain 1-2 bridge clouds from nearest reachable platform until 100% connected!
	for _fix_round: int in range(180):
		var reach_set := _compute_reachable_set()
		if reach_set.size() == clouds.size():
			break
		for idx: int in range(clouds.size()):
			if reach_set.has(idx):
				continue
			var p_un: Vector3 = clouds[idx]["base_pos"]
			var best_r := 0
			var best_d := 1e9
			for r_idx_v in reach_set.keys():
				var r_idx := int(r_idx_v)
				var d := (clouds[r_idx]["base_pos"] as Vector3).distance_to(p_un)
				if d < best_d:
					best_d = d
					best_r = r_idx
			_insert_bridge_clouds(best_r, idx, rng)
			break

	# Create ~24 Neon Sky Hoops on clear airy spans + ~28 Sky Bells beside baskets/hoops
	for hc: Dictionary in hoops_cand:
		if hoops.size() >= 24:
			break
		var pa: Vector3 = hc["pa"]
		var pb: Vector3 = hc["pb"]
		var mid := pa.lerp(pb, 0.5) + Vector3(0.0, 4.4, 0.0)
		var dir_xz := Vector3(pb.x - pa.x, 0.0, pb.z - pa.z)
		if dir_xz.length_squared() < 0.01:
			dir_xz = Vector3.FORWARD
		dir_xz = dir_xz.normalized()
		hoops.append({
			"pos": mid,
			"dir": dir_xz,
			"radius": 2.75,
			"color": BALLOON_PALETTES[hoops.size() % BALLOON_PALETTES.size()][0],
			"triggered_once": false,
		})

	# Place ~28 Sky Bells near hoops or floating right alongside attractive balloon baskets
	for hi: int in range(mini(16, hoops.size())):
		var h: Dictionary = hoops[hi]
		var side := Vector3(-h["dir"].z, 0.0, h["dir"].x) * (3.6 if hi % 2 == 0 else -3.6)
		bells.append({
			"pos": (h["pos"] as Vector3) + side - Vector3(0.0, 1.1, 0.0),
			"balloon_idx": -1,
			"phase": rng.randf() * TAU,
		})
	for bi: int in range(1, n_init, 20):
		if bells.size() >= 28:
			break
		var bc := clouds[bi]
		if bc["kind"] == "balloon":
			var side_ang := rng.randf() * TAU
			var bp: Vector3 = bc["base_pos"]
			var off := Vector3(cos(side_ang) * 3.4, -float(bc["basket_drop"]) + 2.25, sin(side_ang) * 3.4)
			bells.append({
				"pos": bp + off,
				"offset": off,
				"balloon_idx": bi,
				"phase": rng.randf() * TAU,
			})


func _insert_bridge_clouds(u_idx: int, v_idx: int, rng: RandomNumberGenerator) -> void:
	var pu: Vector3 = clouds[u_idx]["base_pos"]
	var pv: Vector3 = clouds[v_idx]["base_pos"]
	var d_xz := Vector2(pv.x - pu.x, pv.z - pu.z).length()
	var dy := absf(pv.y - pu.y)
	# Strictly 1 or 2 connecting clouds per bridged pair (steps = 2 -> 1 cloud, steps = 3 -> 2 clouds)
	var steps := clampi(maxi(int(ceil(d_xz / 13.5)), int(ceil(dy / 5.0))), 2, 3)
	var perp := Vector3(-(pv.z - pu.z), 0.0, pv.x - pu.x)
	if perp.length_squared() > 0.01:
		perp = perp.normalized()
	else:
		perp = Vector3.RIGHT
	# Between 30% normal spans: 1-2 clouds; larger rescue gaps subdivide comfortably
	var prev_idx := u_idx
	for s: int in range(1, steps):
		var t := float(s) / float(steps)
		var sway := sin(t * PI) * rng.randf_range(-2.6, 2.6)
		var pos := pu.lerp(pv, t) + perp * sway
		# Arc slightly upward on horizontal steps or smoothly divide elevation
		if absf(pv.y - pu.y) < 3.5:
			pos.y += sin(t * PI) * 1.4
		var c_idx := clouds.size()
		clouds.append({
			"kind": "cloud",
			"pos": pos,
			"base_pos": pos,
			"radius": rng.randf_range(2.85, 3.35),
			"tier": _tier_for_height(pos.y),
			"parent": prev_idx,
			"mm_idx": -1,
			"is_golden_updraft": rng.randf() < 0.22,
			"puff_start": 0,
			"puff_count": 0,
		})
		prev_idx = c_idx


func _compute_reachable_set() -> Dictionary:
	if clouds.is_empty():
		return {}
	# Spatial Y-bucket acceleration so reachability BFS over 1,435+ balloons/clouds/comets runs in < 4 ms.
	var y_buckets: Dictionary = {}
	for k: int in range(clouds.size()):
		var yb := int(floor(float(clouds[k]["base_pos"].y) / 8.0))
		if not y_buckets.has(yb):
			y_buckets[yb] = [] as Array[int]
		(y_buckets[yb] as Array[int]).append(k)

	var seen := {0: true}
	var queue: Array[int] = [0]
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		var p0: Vector3 = clouds[cur]["base_pos"]
		var r0 := float(clouds[cur]["radius"])
		var yb0 := int(floor(p0.y / 8.0))
		for by: int in range(yb0 - 3, yb0 + 3):
			if not y_buckets.has(by):
				continue
			for j: int in (y_buckets[by] as Array[int]):
				if seen.has(j):
					continue
				var p1: Vector3 = clouds[j]["base_pos"]
				var r1 := float(clouds[j]["radius"])
				var dy := p1.y - p0.y
				var d_xz := Vector2(p1.x - p0.x, p1.z - p0.z).length()
				var reach_xz := 16.5 + (r0 + r1 - 6.0) * 0.65
				if clouds[cur]["kind"] == "balloon" and clouds[j]["kind"] == "balloon":
					reach_xz = 21.8
				elif clouds[cur]["kind"] == "comet" or clouds[j]["kind"] == "comet":
					reach_xz = 22.8 + (r0 + r1 - 6.0) * 0.65
				if dy <= 6.2 and dy >= -18.0 and d_xz <= reach_xz:
					seen[j] = true
					queue.append(j)
	return seen


func is_all_reachable_from_start() -> bool:
	return not clouds.is_empty() and _compute_reachable_set().size() == clouds.size()


func get_comet_count() -> int:
	if not _comet_indices.is_empty():
		return _comet_indices.size()
	var n := 0
	for c: Dictionary in clouds:
		if c["kind"] == "comet":
			n += 1
	return n


func get_halo_count() -> int:
	return _beacon_halo_mm.multimesh.instance_count if (_beacon_halo_mm and _beacon_halo_mm.multimesh) else 0


func get_balloon_count() -> int:
	var n := 0
	for c: Dictionary in clouds:
		if c["kind"] == "balloon":
			n += 1
	return n


func get_cloud_bridge_count() -> int:
	var n := 0
	for c: Dictionary in clouds:
		if c["kind"] == "cloud":
			n += 1
	return n


func get_active_checkpoint_pos() -> Vector3:
	if _active_checkpoint_idx >= 0 and _active_checkpoint_idx < clouds.size():
		var c: Dictionary = clouds[_active_checkpoint_idx]
		return (c["pos"] as Vector3) + Vector3(0.0, 0.35, 0.0)
	return Vector3.ZERO


func has_active_checkpoint() -> bool:
	return _active_checkpoint_idx >= 0 and _active_checkpoint_idx < clouds.size()


func _build_envelope_mesh() -> ArrayMesh:
	# Lathe teardrop hot-air balloon crown: top walkable dome apex sits at y=0.0, belly down to y=-2.05
	var profile: Array[Vector2] = [
		Vector2(0.24, -2.06), # Throat opening above burner
		Vector2(0.42, -1.78),
		Vector2(0.64, -1.44),
		Vector2(0.86, -1.04),
		Vector2(1.02, -0.66), # Max equator bulge
		Vector2(1.04, -0.38),
		Vector2(0.95, -0.15), # Shoulder
		Vector2(0.70, -0.04), # Cushion crown rim
		Vector2(0.36, -0.008),
		Vector2(0.0, 0.0),    # Top crown apex
	]
	var segs := 16
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri: int in range(profile.size() - 1):
		var r0 := profile[ri].x
		var y0 := profile[ri].y
		var v0 := float(ri) / float(profile.size() - 1)
		var r1 := profile[ri + 1].x
		var y1 := profile[ri + 1].y
		var v1 := float(ri + 1) / float(profile.size() - 1)
		for si: int in range(segs):
			var u0 := float(si) / float(segs)
			var u1 := float(si + 1) / float(segs)
			var a0 := u0 * TAU
			var a1 := u1 * TAU
			var p00 := Vector3(r0 * cos(a0), y0, r0 * sin(a0))
			var p10 := Vector3(r0 * cos(a1), y0, r0 * sin(a1))
			var p01 := Vector3(r1 * cos(a0), y1, r1 * sin(a0))
			var p11 := Vector3(r1 * cos(a1), y1, r1 * sin(a1))

			# Outward CCW/Godot-clockwise front winding: (v_c - v_a) x (v_b - v_a) -> outward!
			if r0 > 0.0001:
				st.set_uv(Vector2(u0, v0)); st.add_vertex(p00)
				st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
				st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
			if r1 > 0.0001:
				st.set_uv(Vector2(u1, v0)); st.add_vertex(p10)
				st.set_uv(Vector2(u1, v1)); st.add_vertex(p11)
				st.set_uv(Vector2(u0, v1)); st.add_vertex(p01)
	st.generate_normals()
	return st.commit()


func _build_basket_and_cables_mesh() -> ArrayMesh:
	# Unit-scaled open-sided woven gondola basket + 4 angled rigging ropes rising toward throat
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add_box := func(center: Vector3, sz: Vector3) -> void:
		var hx := sz.x * 0.5; var hy := sz.y * 0.5; var hz := sz.z * 0.5
		var p := [
			center + Vector3(-hx, -hy, -hz), center + Vector3(hx, -hy, -hz),
			center + Vector3(hx, hy, -hz), center + Vector3(-hx, hy, -hz),
			center + Vector3(-hx, -hy, hz), center + Vector3(hx, -hy, hz),
			center + Vector3(hx, hy, hz), center + Vector3(-hx, hy, hz),
		]
		var faces := [
			{"idx": [0, 3, 2, 1], "u": sz.x, "v": sz.y},
			{"idx": [5, 6, 7, 4], "u": sz.x, "v": sz.y},
			{"idx": [4, 7, 3, 0], "u": sz.z, "v": sz.y},
			{"idx": [1, 2, 6, 5], "u": sz.z, "v": sz.y},
			{"idx": [3, 7, 6, 2], "u": sz.x, "v": sz.z},
			{"idx": [4, 0, 1, 5], "u": sz.x, "v": sz.z},
		]
		for f: Dictionary in faces:
			var fi: Array = f["idx"]
			var fu := float(f["u"])
			var fv := float(f["v"])
			var a: Vector3 = p[fi[0]]; var b: Vector3 = p[fi[1]]; var c: Vector3 = p[fi[2]]; var d: Vector3 = p[fi[3]]
			st.set_uv(Vector2(0, 0)); st.add_vertex(a)
			st.set_uv(Vector2(fu, 0)); st.add_vertex(b)
			st.set_uv(Vector2(0, fv)); st.add_vertex(d)
			st.set_uv(Vector2(fu, 0)); st.add_vertex(b)
			st.set_uv(Vector2(fu, fv)); st.add_vertex(c)
			st.set_uv(Vector2(0, fv)); st.add_vertex(d)

	# Spacious walkable floor deck
	add_box.call(Vector3(0.0, 0.0, 0.0), Vector3(1.0, 0.10, 1.0))
	# 4 corner posts & short waist-friendly rails leaving clean jump-out/step-in openings at each face
	for sx: float in [-0.45, 0.45]:
		for sz: float in [-0.45, 0.45]:
			add_box.call(Vector3(sx, 0.46, sz), Vector3(0.08, 0.92, 0.08))
			add_box.call(Vector3(sx * 0.72, 1.15, sz * 0.72), Vector3(0.03, 0.88, 0.03))
	# Low perimeter step rim
	add_box.call(Vector3(0.0, 0.16, -0.45), Vector3(0.90, 0.24, 0.06))
	add_box.call(Vector3(0.0, 0.16, 0.45), Vector3(0.90, 0.24, 0.06))
	add_box.call(Vector3(-0.45, 0.16, 0.0), Vector3(0.06, 0.24, 0.90))
	add_box.call(Vector3(0.45, 0.16, 0.0), Vector3(0.06, 0.24, 0.90))
	# Overhead burner frame square bar
	add_box.call(Vector3(0.0, 0.90, 0.0), Vector3(0.28, 0.06, 0.28))

	st.generate_normals()
	return st.commit()


func _build_visuals_and_colliders(ferris_pos: Vector3, _ferris_rot_y: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 909102

	_balloon_indices.clear()
	_comet_indices.clear()
	_top_beacon_nodes.clear()
	_beacon_nodes.clear()
	var balloon_indices := _balloon_indices
	var cloud_indices: Array[int] = []
	var super_indices: Array[int] = []
	var halo_indices: Array[int] = []
	for i: int in range(clouds.size()):
		if clouds[i]["kind"] == "balloon":
			clouds[i]["mm_idx"] = balloon_indices.size()
			balloon_indices.append(i)
			if bool(clouds[i].get("is_super_bounce", false)):
				clouds[i]["super_mm_idx"] = super_indices.size()
				super_indices.append(i)
				clouds[i]["halo_mm_idx"] = -1
			else:
				clouds[i]["halo_mm_idx"] = halo_indices.size()
				halo_indices.append(i)
		elif clouds[i]["kind"] == "comet":
			clouds[i]["mm_idx"] = _comet_indices.size()
			_comet_indices.append(i)
			clouds[i]["halo_mm_idx"] = -1
		else:
			clouds[i]["mm_idx"] = cloud_indices.size()
			cloud_indices.append(i)
			clouds[i]["halo_mm_idx"] = halo_indices.size()
			halo_indices.append(i)

	# 1. Colliders for every Balloon (Dome top + Walkable Basket deck + Burner handle) and every Bridge Cloud
	for i: int in range(clouds.size()):
		var c: Dictionary = clouds[i]
		var pos: Vector3 = c["pos"]
		var rad := float(c["radius"])

		if c["kind"] == "balloon":
			var body := StaticBody3D.new()
			body.name = "BalloonDomeCol_%d" % i
			body.position = pos
			body.collision_layer = 1
			body.collision_mask = 0
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = rad * 0.95
			cyl.height = 0.68
			cs.shape = cyl
			cs.position = Vector3(0.0, -0.34, 0.0)
			body.add_child(cs)
			body.set_meta("sky_cloud_idx", i)
			if bool(c.get("is_super_bounce", false)):
				body.set_meta("sky_jump_height_mult", 2.0)
			add_child(body)
			c["col_dome"] = body

			var b_drop := float(c["basket_drop"])
			var b_w := 4.4 if bool(c.get("is_beacon", false)) else clampf(rad * 0.72, 2.25, 3.0)
			var basket_body := StaticBody3D.new()
			basket_body.name = "BalloonBasketCol_%d" % i
			basket_body.position = pos - Vector3(0.0, b_drop, 0.0)
			basket_body.collision_layer = 1
			basket_body.collision_mask = 0
			var b_cs := CollisionShape3D.new()
			var b_box := BoxShape3D.new()
			b_box.size = Vector3(b_w, 0.34, b_w)
			b_cs.shape = b_box
			b_cs.position = Vector3(0.0, -0.17, 0.0)
			basket_body.add_child(b_cs)
			basket_body.set_meta("sky_cloud_idx", i)
			if bool(c.get("is_super_bounce", false)):
				basket_body.set_meta("sky_jump_height_mult", 2.0)
			add_child(basket_body)
			c["col_basket"] = basket_body

			if bool(c.get("has_burner", false)):
				var burn_b := StaticBody3D.new()
				burn_b.name = "BalloonBurner_%d" % i
				burn_b.position = pos - Vector3(0.0, b_drop - 1.55, 0.0)
				burn_b.collision_layer = 2
				burn_b.collision_mask = 0
				var burn_cs := CollisionShape3D.new()
				var burn_sp := SphereShape3D.new()
				burn_sp.radius = 0.95
				burn_cs.shape = burn_sp
				burn_b.add_child(burn_cs)
				burn_b.set_meta("interact_id", "balloon_burner_%d" % i)
				burn_b.set_meta("interact_title", ConfigManager.t("prop_balloon_burner"))
				_reg_lang_prop(burn_b, "prop_balloon_burner")
				add_child(burn_b)
				c["col_burner"] = burn_b

			if bool(c.get("is_beacon", false)) or bool(c.get("is_firework_balloon", false)):
				_build_beacon_deck_props(i, c)
		elif c["kind"] != "comet":
			var sb := StaticBody3D.new()
			sb.name = "SkyBridgeCloudCol_%d" % i
			sb.position = pos
			sb.collision_layer = 1
			sb.collision_mask = 0
			var cs2 := CollisionShape3D.new()
			var cyl2 := CylinderShape3D.new()
			cyl2.radius = rad * 0.95
			cyl2.height = 0.64
			cs2.shape = cyl2
			cs2.position = Vector3(0.0, -0.32, 0.0)
			sb.add_child(cs2)
			sb.set_meta("sky_cloud_idx", i)
			add_child(sb)
			c["col_dome"] = sb

	# Pooled colliders for 1000 high-altitude comets (only nearest comets within 72m get active bodies)
	_comet_col_pool.clear()
	_comet_col_by_ci.clear()
	for cpi: int in range(COMET_COL_POOL_COUNT):
		var sb_c := StaticBody3D.new()
		sb_c.name = "CometColPool_%d" % cpi
		sb_c.collision_layer = 0
		sb_c.collision_mask = 0
		var cs_c := CollisionShape3D.new()
		var cyl_c := CylinderShape3D.new()
		cyl_c.radius = 2.8
		cyl_c.height = 0.64
		cs_c.shape = cyl_c
		cs_c.position = Vector3(0.0, -0.32, 0.0)
		cs_c.disabled = true
		sb_c.add_child(cs_c)
		add_child(sb_c)
		_comet_col_pool.append({"body": sb_c, "cs": cs_c, "cyl": cyl_c, "ci": -1})

	# 2. MultiMesh: Hot-Air Balloon Envelopes (Custom Shader with Solid/Checkered/Striped + Night Self-Glow)
	_envelope_mat = ShaderMaterial.new()
	_envelope_mat.shader = load(BALLOON_SHADER_PATH)
	_envelope_mat.set_shader_parameter("dark_glow", 0.0)

	var env_mesh := _build_envelope_mesh()
	env_mesh.surface_set_material(0, _envelope_mat)

	var env_mm := MultiMesh.new()
	env_mm.transform_format = MultiMesh.TRANSFORM_3D
	env_mm.use_colors = true
	env_mm.use_custom_data = true
	env_mm.mesh = env_mesh
	env_mm.instance_count = balloon_indices.size()

	_envelope_mm = MultiMeshInstance3D.new()
	_envelope_mm.name = "HotAirBalloonsMultiMesh"
	_envelope_mm.multimesh = env_mm
	_envelope_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_envelope_mm)

	# 3. MultiMesh: Baskets + Burner Flames
	var basket_mat := PbrMat.make("wicker_basket", Color(0.95, 0.90, 0.82), Vector3(3.0, 2.0, 1.0), 0.88, 0.04, false)
	var basket_mesh := _build_basket_and_cables_mesh()
	basket_mesh.surface_set_material(0, basket_mat)

	var bask_mm := MultiMesh.new()
	bask_mm.transform_format = MultiMesh.TRANSFORM_3D
	bask_mm.mesh = basket_mesh
	bask_mm.instance_count = balloon_indices.size()
	_basket_mm = MultiMeshInstance3D.new()
	_basket_mm.name = "BalloonBasketsMultiMesh"
	_basket_mm.multimesh = bask_mm
	_basket_mm.visibility_range_end = 460.0
	_basket_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_basket_mm)

	_flame_mat = StandardMaterial3D.new()
	_flame_mat.albedo_color = Color(1.0, 0.72, 0.22)
	_flame_mat.emission_enabled = true
	_flame_mat.emission = Color(1.0, 0.56, 0.14)
	_flame_mat.emission_energy_multiplier = 2.4
	_flame_mat.roughness = 0.35
	var flame_m := SphereMesh.new()
	flame_m.radius = 0.26
	flame_m.height = 0.78
	flame_m.radial_segments = 8
	flame_m.rings = 4
	flame_m.material = _flame_mat

	var fl_mm := MultiMesh.new()
	fl_mm.transform_format = MultiMesh.TRANSFORM_3D
	fl_mm.mesh = flame_m
	fl_mm.instance_count = balloon_indices.size()
	_flame_mm = MultiMeshInstance3D.new()
	_flame_mm.name = "BalloonFlamesMultiMesh"
	_flame_mm.multimesh = fl_mm
	_flame_mm.visibility_range_end = 260.0
	_flame_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flame_mm)

	# 3b. Raised 3D Crimson Red Top Caps on every 20th super-bounce balloon
	_super_cap_mat = StandardMaterial3D.new()
	_super_cap_mat.albedo_color = Color(0.95, 0.08, 0.10)
	_super_cap_mat.roughness = 0.34
	_super_cap_mat.metallic = 0.10
	_super_cap_mat.emission_enabled = true
	_super_cap_mat.emission = Color(0.94, 0.10, 0.10)
	_super_cap_mat.emission_energy_multiplier = 0.45
	var cap_m := CylinderMesh.new()
	cap_m.top_radius = 0.52
	cap_m.bottom_radius = 0.68
	cap_m.height = 0.14
	cap_m.radial_segments = 20
	cap_m.material = _super_cap_mat
	var sc_mm := MultiMesh.new()
	sc_mm.transform_format = MultiMesh.TRANSFORM_3D
	sc_mm.mesh = cap_m
	sc_mm.instance_count = super_indices.size()
	_super_cap_mm = MultiMeshInstance3D.new()
	_super_cap_mm.name = "SuperBounceCapsMultiMesh"
	_super_cap_mm.multimesh = sc_mm
	_super_cap_mm.visibility_range_end = 300.0
	_super_cap_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_super_cap_mm)

	for bi_arr_idx: int in range(balloon_indices.size()):
		var ci := balloon_indices[bi_arr_idx]
		_apply_balloon_instance_transform(ci)
		var c := clouds[ci]
		var p_col: Color = c["col_primary"]
		var s_col: Color = c["col_secondary"]
		env_mm.set_instance_color(bi_arr_idx, Color(p_col.r, p_col.g, p_col.b, float(c["pattern_code"])))
		var st_init := 0.60 if bool(c.get("is_super_bounce", false)) else 0.0
		env_mm.set_instance_custom_data(bi_arr_idx, Color(s_col.r, s_col.g, s_col.b, st_init))

	# 4. MultiMesh: Bridge Clouds (fluffy sculpted clouds connecting ~30% of pairs)
	_puff_tfs.clear()
	for ci: int in cloud_indices:
		var c := clouds[ci]
		var pos: Vector3 = c["pos"]
		var rad := float(c["radius"])
		c["puff_start"] = _puff_tfs.size()
		_puff_tfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(rad * 1.12, 0.54, rad * 1.12)), pos - Vector3(0.0, 0.26, 0.0)))
		var sub_n := 4
		for p_i: int in range(sub_n):
			var ang := float(p_i) * (TAU / float(sub_n)) + rng.randf_range(-0.32, 0.32)
			var dist := rad * rng.randf_range(0.32, 0.56)
			var sub_r := rad * rng.randf_range(0.46, 0.66)
			var sub_h := rng.randf_range(0.46, 0.72)
			var sub_pos := pos + Vector3(cos(ang) * dist, -0.34 + rng.randf_range(-0.10, 0.05), sin(ang) * dist)
			_puff_tfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(sub_r, sub_h, sub_r)), sub_pos))
		c["puff_count"] = _puff_tfs.size() - int(c["puff_start"])

	_cloud_mat = StandardMaterial3D.new()
	_cloud_mat.albedo_color = Color(0.84, 0.88, 0.94)
	_cloud_mat.roughness = 0.94
	_cloud_mat.metallic = 0.0
	_cloud_mat.emission_enabled = true
	_cloud_mat.emission = Color(0.76, 0.88, 1.0)
	_cloud_mat.emission_energy_multiplier = 0.0
	var puff_m := SphereMesh.new()
	puff_m.radius = 1.0; puff_m.height = 1.65; puff_m.radial_segments = 12; puff_m.rings = 6
	puff_m.material = _cloud_mat
	_puff_mesh_hi = puff_m
	var puff_lo := SphereMesh.new()
	puff_lo.radius = 1.0; puff_lo.height = 1.65; puff_lo.radial_segments = 8; puff_lo.rings = 4
	puff_lo.material = _cloud_mat
	_puff_mesh_lo = puff_lo
	var p_mm := MultiMesh.new()
	p_mm.transform_format = MultiMesh.TRANSFORM_3D
	p_mm.use_colors = true
	p_mm.mesh = puff_m
	p_mm.instance_count = _puff_tfs.size()
	for j: int in range(_puff_tfs.size()):
		p_mm.set_instance_transform(j, _puff_tfs[j])
	_puff_mm = MultiMeshInstance3D.new()
	_puff_mm.name = "SkyBridgeCloudsMultiMesh"
	_puff_mm.multimesh = p_mm
	_puff_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_puff_mm)

	# 5. Beacon Halo Rings above unvisited clouds/balloons
	var halo_m := TorusMesh.new()
	halo_m.inner_radius = 0.48; halo_m.outer_radius = 0.72; halo_m.rings = 16; halo_m.ring_segments = 6
	var h_mat := StandardMaterial3D.new()
	h_mat.albedo_color = Color(0.98, 0.86, 0.34)
	h_mat.emission_enabled = true
	h_mat.emission = Color(0.98, 0.84, 0.28)
	h_mat.emission_energy_multiplier = 2.0
	halo_m.material = h_mat
	var bh_mm := MultiMesh.new()
	bh_mm.transform_format = MultiMesh.TRANSFORM_3D
	bh_mm.mesh = halo_m
	bh_mm.instance_count = halo_indices.size()
	_beacon_halo_mm = MultiMeshInstance3D.new()
	_beacon_halo_mm.name = "SkyParkourBeaconsMultiMesh"
	_beacon_halo_mm.multimesh = bh_mm
	_beacon_halo_mm.visibility_range_end = 260.0
	_beacon_halo_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beacon_halo_mm)

	# 5b. MultiMesh: 1000 High-Altitude Comets (Vivid Color-Coded Cores + Trailing Directional Tails)
	var comet_sh := Shader.new()
	comet_sh.code = """
shader_type spatial;
render_mode unshaded;
uniform float dark_glow = 0.0;
varying vec4 v_col;
varying vec3 v_nrm;
void vertex() {
	v_col = COLOR;
	v_nrm = NORMAL;
}
void fragment() {
	float ndv = clamp(dot(normalize(v_nrm), normalize(VIEW)), 0.0, 1.0);
	float top_shade = mix(0.66, 1.08, clamp(v_nrm.y * 0.5 + 0.5, 0.0, 1.0));
	float rim = pow(1.0 - ndv, 2.2);
	vec3 hi = mix(v_col.rgb, vec3(1.0), 0.34);
	ALBEDO = v_col.rgb * (top_shade + dark_glow * 0.42) + hi * ((0.26 + dark_glow * 0.25) * rim);
}
"""
	_comet_mat = ShaderMaterial.new()
	_comet_mat.shader = comet_sh
	_comet_mat.set_shader_parameter("dark_glow", 0.0)
	var comet_core_m := SphereMesh.new()
	comet_core_m.radius = 1.0; comet_core_m.height = 1.1; comet_core_m.radial_segments = 10; comet_core_m.rings = 5
	comet_core_m.material = _comet_mat
	_comet_mesh_hi = comet_core_m
	var comet_core_lo := SphereMesh.new()
	comet_core_lo.radius = 1.0; comet_core_lo.height = 1.1; comet_core_lo.radial_segments = 6; comet_core_lo.rings = 3
	comet_core_lo.material = _comet_mat
	_comet_mesh_lo = comet_core_lo
	var cm_mm := MultiMesh.new()
	cm_mm.transform_format = MultiMesh.TRANSFORM_3D
	cm_mm.use_colors = true
	cm_mm.mesh = comet_core_m
	cm_mm.instance_count = _comet_indices.size()
	_comet_mm = MultiMeshInstance3D.new()
	_comet_mm.name = "CometCoresMultiMesh"
	_comet_mm.multimesh = cm_mm
	_comet_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_comet_mm)

	_comet_tail_mat = ShaderMaterial.new()
	_comet_tail_mat.shader = load(COMET_TAIL_SHADER_PATH)
	var comet_tail_m := _build_comet_tail_mesh(8, 5, 2)
	comet_tail_m.surface_set_material(0, _comet_tail_mat)
	_tail_mesh_hi = comet_tail_m
	var comet_tail_lo := _build_comet_tail_mesh(3, 4, 1)
	comet_tail_lo.surface_set_material(0, _comet_tail_mat)
	_tail_mesh_lo = comet_tail_lo
	var ct_mm := MultiMesh.new()
	ct_mm.transform_format = MultiMesh.TRANSFORM_3D
	ct_mm.use_colors = true
	ct_mm.use_custom_data = true
	ct_mm.mesh = comet_tail_m
	ct_mm.instance_count = _comet_indices.size()
	_comet_tail_mm = MultiMeshInstance3D.new()
	_comet_tail_mm.name = "CometTailsMultiMesh"
	_comet_tail_mm.multimesh = ct_mm
	_comet_tail_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_comet_tail_mm)

	# 5c. Pooled disappearing mist clouds left behind nearby comets in high altitude
	var mist_sh := Shader.new()
	mist_sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;
varying vec4 v_col;
varying vec3 v_nrm;
void vertex() {
	v_col = COLOR;
	v_nrm = NORMAL;
}
void fragment() {
	float fres = pow(clamp(dot(normalize(v_nrm), normalize(VIEW)), 0.0, 1.0), 1.45);
	float wisp = mix(0.68, 1.0, 0.5 + 0.5 * sin(v_nrm.x * 5.2 + TIME * 2.1) * cos(v_nrm.z * 4.8 - TIME * 1.6));
	ALBEDO = mix(v_col.rgb * 1.05 + vec3(0.12), vec3(0.95, 0.98, 1.0), 0.25) * 1.15;
	ALPHA = v_col.a * fres * wisp;
}
"""
	_comet_mist_mat = ShaderMaterial.new()
	_comet_mist_mat.shader = mist_sh
	var mist_sp := SphereMesh.new()
	mist_sp.radius = 1.0; mist_sp.height = 1.8; mist_sp.radial_segments = 10; mist_sp.rings = 5
	mist_sp.material = _comet_mist_mat
	var mist_mm := MultiMesh.new()
	mist_mm.transform_format = MultiMesh.TRANSFORM_3D
	mist_mm.use_colors = true
	mist_mm.mesh = mist_sp
	mist_mm.instance_count = COMET_MIST_POOL_COUNT
	for mi_k: int in range(COMET_MIST_POOL_COUNT):
		mist_mm.set_instance_transform(mi_k, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
		mist_mm.set_instance_color(mi_k, Color(1.0, 1.0, 1.0, 0.0))
	_comet_mist_mm = MultiMeshInstance3D.new()
	_comet_mist_mm.name = "CometMistTrailMultiMesh"
	_comet_mist_mm.multimesh = mist_mm
	_comet_mist_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_comet_mist_mm.visible = false
	add_child(_comet_mist_mm)
	_mist_pool.clear()
	for _mk: int in range(COMET_MIST_POOL_COUNT):
		_mist_pool.append({"active": false, "pos": Vector3.ZERO, "vel": Vector3.ZERO, "age": 0.0, "max_age": 2.6, "r0": 1.0, "r1": 3.5, "col": Color.WHITE})

	for c_idx: int in _comet_indices:
		_apply_comet_instance_transform(c_idx)

	# 6. Neon Sky Accelerator Hoops, Sky Bells, 50 Random-Game Artifacts, Highest-Comet UFO & Particle Pools
	_build_hoops_and_bells()
	_build_balloon_artifacts()
	_build_highest_comet_ufo()
	_build_particle_pools()
	_static_tfs_built = true


func _build_beacon_deck_props(balloon_idx: int, c: Dictionary) -> void:
	var pos: Vector3 = c["pos"]
	var rad := float(c["radius"])
	var b_drop := float(c["basket_drop"])
	var is_bcn := bool(c.get("is_beacon", false))
	var is_crn := bool(c.get("is_crown", false))
	var is_fw := bool(c.get("is_firework_balloon", false))

	# 1. Top Observation Crown Props right where players land (visible lighthouse beam, flagpole & firework launcher!)
	var top_root := Node3D.new()
	top_root.name = "TopBeaconDeckProps_%d" % balloon_idx
	top_root.position = pos
	add_child(top_root)

	var beam_col := Color(1.0, 0.86, 0.24, 0.22) if is_crn else (Color(0.24, 0.92, 1.0, 0.20) if is_bcn else Color(1.0, 0.34, 0.78, 0.18))
	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = beam_col
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var beam_m := CylinderMesh.new()
	beam_m.top_radius = 0.08
	beam_m.bottom_radius = 0.65 if is_crn else 0.45
	beam_m.height = 28.0 if is_crn else (22.0 if is_bcn else 14.0)
	beam_m.radial_segments = 10
	beam_m.material = beam_mat
	var beam := MeshInstance3D.new()
	beam.mesh = beam_m
	beam.position = Vector3(0.0, beam_m.height * 0.5, 0.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_root.add_child(beam)

	var rim_r := rad * 0.66
	var top_lan_mat := StandardMaterial3D.new()
	top_lan_mat.albedo_color = Color(1.0, 0.88, 0.38) if is_crn else Color(0.45, 0.96, 1.0)
	top_lan_mat.emission_enabled = true
	top_lan_mat.emission = top_lan_mat.albedo_color
	top_lan_mat.emission_energy_multiplier = 2.6
	var top_post_mat := StandardMaterial3D.new()
	top_post_mat.albedo_color = Color(0.88, 0.72, 0.22) if is_crn else Color(0.22, 0.28, 0.42)
	top_post_mat.metallic = 0.65
	var p_post_m := CylinderMesh.new(); p_post_m.top_radius = 0.06; p_post_m.bottom_radius = 0.08; p_post_m.height = 1.05; p_post_m.material = top_post_mat
	var p_orb_m := SphereMesh.new(); p_orb_m.radius = 0.18; p_orb_m.height = 0.32; p_orb_m.material = top_lan_mat
	for k_p: int in range(4):
		var pa := float(k_p) * TAU * 0.25 + 0.785
		var p_xz := Vector3(cos(pa) * rim_r, 0.48, sin(pa) * rim_r)
		var pm_i := MeshInstance3D.new(); pm_i.mesh = p_post_m; pm_i.position = p_xz; pm_i.visibility_range_end = 220.0; top_root.add_child(pm_i)
		var po_i := MeshInstance3D.new(); po_i.mesh = p_orb_m; po_i.position = p_xz + Vector3(0.0, 0.62, 0.0); po_i.visibility_range_end = 220.0; top_root.add_child(po_i)

	var top_flag_mat: StandardMaterial3D = null
	if is_bcn:
		var t_pole := MeshInstance3D.new()
		var tpm := CylinderMesh.new(); tpm.top_radius = 0.05; tpm.bottom_radius = 0.07; tpm.height = 3.2; tpm.material = top_post_mat
		t_pole.mesh = tpm; t_pole.position = Vector3(-1.85, 1.55, -1.85); top_root.add_child(t_pole)
		top_flag_mat = StandardMaterial3D.new()
		top_flag_mat.albedo_color = Color(0.95, 0.30, 0.24)
		top_flag_mat.emission_enabled = true; top_flag_mat.emission = Color(0.95, 0.25, 0.18); top_flag_mat.emission_energy_multiplier = 2.0
		var t_flag := MeshInstance3D.new()
		var tfm := BoxMesh.new(); tfm.size = Vector3(1.25, 0.72, 0.08)
		t_flag.mesh = tfm; t_flag.material_override = top_flag_mat; t_flag.position = Vector3(-1.18, 2.72, -1.85); top_root.add_child(t_flag)
		var tfl_b := StaticBody3D.new(); tfl_b.collision_layer = 2; tfl_b.collision_mask = 0; tfl_b.position = Vector3(-1.6, 1.5, -1.85)
		var tfl_cs := CollisionShape3D.new(); var tfl_sp := SphereShape3D.new(); tfl_sp.radius = 1.35; tfl_cs.shape = tfl_sp
		tfl_b.add_child(tfl_cs)
		tfl_b.set_meta("interact_id", "balloon_checkpoint_%d" % balloon_idx)
		tfl_b.set_meta("interact_title", ConfigManager.t("prop_balloon_checkpoint"))
		_reg_lang_prop(tfl_b, "prop_balloon_checkpoint")
		top_root.add_child(tfl_b)

	if is_bcn or is_fw:
		var f_pos := Vector3(1.85, 0.0, 1.85) if is_bcn else Vector3(1.35, 0.0, 1.35)
		var tfw_ped := MeshInstance3D.new()
		var tfpm := CylinderMesh.new(); tfpm.top_radius = 0.28; tfpm.bottom_radius = 0.38; tfpm.height = 1.05
		var tfpm_mat := StandardMaterial3D.new(); tfpm_mat.albedo_color = Color(0.18, 0.22, 0.36); tfpm_mat.metallic = 0.55
		tfpm.material = tfpm_mat; tfw_ped.mesh = tfpm; tfw_ped.position = f_pos + Vector3(0.0, 0.52, 0.0); top_root.add_child(tfw_ped)
		var tfw_btn := MeshInstance3D.new()
		var tfbm := SphereMesh.new(); tfbm.radius = 0.24; tfbm.height = 0.40
		var tfwb_mat := StandardMaterial3D.new(); tfwb_mat.albedo_color = Color(1.0, 0.30, 0.72)
		tfwb_mat.emission_enabled = true; tfwb_mat.emission = Color(1.0, 0.34, 0.78); tfwb_mat.emission_energy_multiplier = 2.8
		tfbm.material = tfwb_mat; tfw_btn.mesh = tfbm; tfw_btn.position = f_pos + Vector3(0.0, 1.15, 0.0); top_root.add_child(tfw_btn)
		var tfw_b := StaticBody3D.new(); tfw_b.collision_layer = 2; tfw_b.collision_mask = 0; tfw_b.position = f_pos + Vector3(0.0, 1.1, 0.0)
		var tfw_cs := CollisionShape3D.new(); var tfw_sp := SphereShape3D.new(); tfw_sp.radius = 1.35; tfw_cs.shape = tfw_sp
		tfw_b.add_child(tfw_cs)
		tfw_b.set_meta("interact_id", "balloon_firework_%d" % balloon_idx)
		tfw_b.set_meta("interact_title", ConfigManager.t("prop_balloon_firework"))
		_reg_lang_prop(tfw_b, "prop_balloon_firework")
		top_root.add_child(tfw_b)

	if is_crn:
		var crown_arch := MeshInstance3D.new()
		var cam_t := TorusMesh.new(); cam_t.inner_radius = rad * 0.46; cam_t.outer_radius = rad * 0.56; cam_t.rings = 24; cam_t.ring_segments = 8
		var c_mat := StandardMaterial3D.new(); c_mat.albedo_color = Color(1.0, 0.84, 0.18); c_mat.metallic = 0.85; c_mat.roughness = 0.22
		c_mat.emission_enabled = true; c_mat.emission = Color(1.0, 0.82, 0.22); c_mat.emission_energy_multiplier = 1.65
		cam_t.material = c_mat; crown_arch.mesh = cam_t; crown_arch.position = Vector3(0.0, 0.14, 0.0); top_root.add_child(crown_arch)

	_top_beacon_nodes[balloon_idx] = {"root": top_root, "flag_mat": top_flag_mat}

	if not is_bcn:
		return

	# 2. Classic Beacon Basket props (glowing lanterns + mirrored flagpole & firework button)
	var root := Node3D.new()
	root.name = "BeaconDeckProps_%d" % balloon_idx
	root.position = pos - Vector3(0.0, b_drop, 0.0)
	add_child(root)

	# Corner festive glowing lanterns
	var lan_mat := StandardMaterial3D.new()
	lan_mat.albedo_color = Color(1.0, 0.88, 0.45)
	lan_mat.emission_enabled = true
	lan_mat.emission = Color(1.0, 0.78, 0.26)
	lan_mat.emission_energy_multiplier = 2.5
	var lan_m := SphereMesh.new(); lan_m.radius = 0.22; lan_m.height = 0.40; lan_m.material = lan_mat
	var lans: Array[MeshInstance3D] = []
	for sx: float in [-1.85, 1.85]:
		for sz: float in [-1.85, 1.85]:
			var lm := MeshInstance3D.new(); lm.mesh = lan_m; lm.position = Vector3(sx, 1.85, sz); lm.visibility_range_end = 220.0
			root.add_child(lm); lans.append(lm)

	# Checkpoint Flagpole [E]
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new(); pm.top_radius = 0.04; pm.bottom_radius = 0.05; pm.height = 2.4
	var pole_mat := StandardMaterial3D.new(); pole_mat.albedo_color = Color(0.86, 0.76, 0.34); pole_mat.metallic = 0.7
	pm.material = pole_mat
	pole.mesh = pm; pole.position = Vector3(-1.4, 1.2, -1.4)
	root.add_child(pole)

	var flag_mat := StandardMaterial3D.new()
	flag_mat.albedo_color = Color(0.95, 0.30, 0.24)
	flag_mat.emission_enabled = true
	flag_mat.emission = Color(0.95, 0.25, 0.18)
	flag_mat.emission_energy_multiplier = 1.6
	var flag := MeshInstance3D.new()
	var fm := BoxMesh.new(); fm.size = Vector3(0.92, 0.56, 0.06)
	flag.mesh = fm; flag.material_override = flag_mat; flag.position = Vector3(-0.92, 2.05, -1.4)
	root.add_child(flag)

	var fl_body := StaticBody3D.new()
	fl_body.collision_layer = 2; fl_body.collision_mask = 0
	fl_body.position = Vector3(-1.2, 1.4, -1.4)
	var fl_cs := CollisionShape3D.new(); var fl_sp := SphereShape3D.new(); fl_sp.radius = 1.05; fl_cs.shape = fl_sp
	fl_body.add_child(fl_cs)
	fl_body.set_meta("interact_id", "balloon_checkpoint_%d" % balloon_idx)
	fl_body.set_meta("interact_title", ConfigManager.t("prop_balloon_checkpoint"))
	_reg_lang_prop(fl_body, "prop_balloon_checkpoint")
	root.add_child(fl_body)

	# Firework Launcher Button [E]
	var fw_ped := MeshInstance3D.new()
	var fpm := CylinderMesh.new(); fpm.top_radius = 0.24; fpm.bottom_radius = 0.32; fpm.height = 0.95
	var fpm_mat := StandardMaterial3D.new(); fpm_mat.albedo_color = Color(0.18, 0.22, 0.36); fpm_mat.metallic = 0.55
	fpm.material = fpm_mat; fw_ped.mesh = fpm; fw_ped.position = Vector3(1.35, 0.48, 1.35)
	root.add_child(fw_ped)

	var fw_btn := MeshInstance3D.new()
	var fbm := SphereMesh.new(); fbm.radius = 0.20; fbm.height = 0.32
	var fw_b_mat := StandardMaterial3D.new(); fw_b_mat.albedo_color = Color(0.98, 0.32, 0.72)
	fw_b_mat.emission_enabled = true; fw_b_mat.emission = Color(1.0, 0.36, 0.78); fw_b_mat.emission_energy_multiplier = 2.6
	fbm.material = fw_b_mat; fw_btn.mesh = fbm; fw_btn.position = Vector3(1.35, 1.02, 1.35)
	root.add_child(fw_btn)

	var fw_body := StaticBody3D.new()
	fw_body.collision_layer = 2; fw_body.collision_mask = 0
	fw_body.position = Vector3(1.35, 1.0, 1.35)
	var fw_cs := CollisionShape3D.new(); var fw_sp := SphereShape3D.new(); fw_sp.radius = 1.05; fw_cs.shape = fw_sp
	fw_body.add_child(fw_cs)
	fw_body.set_meta("interact_id", "balloon_firework_%d" % balloon_idx)
	fw_body.set_meta("interact_title", ConfigManager.t("prop_balloon_firework"))
	_reg_lang_prop(fw_body, "prop_balloon_firework")
	root.add_child(fw_body)

	_beacon_nodes[balloon_idx] = {"root": root, "flag": flag, "flag_mat": flag_mat, "lanterns": lans}


func _build_hoops_and_bells() -> void:
	_hoop_nodes.clear()
	for hi: int in range(hoops.size()):
		var h: Dictionary = hoops[hi]
		var h_root := Node3D.new()
		h_root.name = "SkyHoop_%d" % hi
		add_child(h_root)
		h_root.look_at_from_position(h["pos"] as Vector3, (h["pos"] as Vector3) + (h["dir"] as Vector3), Vector3.UP)
		var tm := TorusMesh.new()
		tm.inner_radius = float(h["radius"]) - 0.28
		tm.outer_radius = float(h["radius"]) + 0.14
		tm.rings = 24; tm.ring_segments = 8
		var hm := StandardMaterial3D.new()
		var col: Color = h["color"]
		hm.albedo_color = col
		hm.emission_enabled = true; hm.emission = col; hm.emission_energy_multiplier = 2.6
		var mi := MeshInstance3D.new()
		mi.mesh = tm; mi.material_override = hm
		mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		mi.visibility_range_end = 300.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		h_root.add_child(mi)
		_hoop_nodes.append(h_root)

	_bell_nodes.clear()
	var bell_mat := StandardMaterial3D.new()
	bell_mat.albedo_color = Color(0.99, 0.84, 0.22)
	bell_mat.metallic = 0.72; bell_mat.roughness = 0.24
	bell_mat.emission_enabled = true; bell_mat.emission = Color(0.98, 0.78, 0.18); bell_mat.emission_energy_multiplier = 1.65
	for bi: int in range(bells.size()):
		var b: Dictionary = bells[bi]
		var b_root := Node3D.new()
		b_root.name = "SkyBell_%d" % bi
		b_root.position = b["pos"]

		var skirt := MeshInstance3D.new()
		var sm := CylinderMesh.new(); sm.top_radius = 0.22; sm.bottom_radius = 0.56; sm.height = 0.72; sm.radial_segments = 14
		sm.material = bell_mat; skirt.mesh = sm; skirt.visibility_range_end = 220.0; b_root.add_child(skirt)
		var crown := MeshInstance3D.new()
		var cm := SphereMesh.new(); cm.radius = 0.26; cm.height = 0.34; cm.material = bell_mat
		crown.mesh = cm; crown.position = Vector3(0.0, 0.36, 0.0); crown.visibility_range_end = 220.0; b_root.add_child(crown)
		var clapper := MeshInstance3D.new()
		var clm := SphereMesh.new(); clm.radius = 0.14; clm.height = 0.28; clm.material = bell_mat
		clapper.mesh = clm; clapper.position = Vector3(0.0, -0.38, 0.0); clapper.visibility_range_end = 220.0; b_root.add_child(clapper)

		var col_b := StaticBody3D.new()
		col_b.collision_layer = 2; col_b.collision_mask = 0
		var b_cs := CollisionShape3D.new(); var b_sp := SphereShape3D.new(); b_sp.radius = 1.25; b_cs.shape = b_sp
		col_b.add_child(b_cs)
		col_b.set_meta("interact_id", "balloon_bell_%d" % bi)
		col_b.set_meta("interact_title", ConfigManager.t("prop_balloon_bell"))
		_reg_lang_prop(col_b, "prop_balloon_bell")
		b_root.add_child(col_b)

		add_child(b_root)
		_bell_nodes.append({"root": b_root, "base_pos": b["pos"], "ring_t": 0.0})


func _build_particle_pools() -> void:
	_fx_burst_particles = _make_burst_particles(36, 0.9, 6.5, 11.0, Color(1.0, 0.88, 0.32), 0.14)
	_fx_burst_particles.name = "SkyBurstParticles"
	add_child(_fx_burst_particles)

	_fx_firework_particles = _make_burst_particles(96, 1.9, 10.0, 22.0, Color(1.0, 0.42, 0.82), 0.24)
	_fx_firework_particles.name = "SkyFireworkParticles"
	add_child(_fx_firework_particles)


func _make_burst_particles(amt: int, life: float, spd_min: float, spd_max: float, col: Color, sz: float) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.emitting = false
	gp.one_shot = true
	gp.explosiveness = 0.95
	gp.amount = amt
	gp.lifetime = life
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = spd_min
	pm.initial_velocity_max = spd_max
	pm.gravity = Vector3(0, -6.5, 0)
	pm.color = col
	gp.process_material = pm
	var sm := SphereMesh.new()
	sm.radius = sz * 0.5; sm.height = sz; sm.radial_segments = 6; sm.rings = 3
	var mm := StandardMaterial3D.new()
	mm.albedo_color = col; mm.emission_enabled = true; mm.emission = col; mm.emission_energy_multiplier = 3.2
	sm.material = mm
	gp.draw_pass_1 = sm
	return gp


func _emit_burst_at(pos: Vector3, is_firework: bool = false) -> void:
	var gp := _fx_firework_particles if is_firework else _fx_burst_particles
	if gp == null:
		return
	gp.global_position = pos
	gp.restart()
	gp.emitting = true


func _build_balloon_artifacts() -> void:
	_artifacts.clear()
	if _balloon_indices.is_empty():
		return
	var sorted_b: Array[int] = _balloon_indices.duplicate()
	sorted_b.sort_custom(func(a: int, b: int) -> bool:
		return float(clouds[a]["base_pos"].y) < float(clouds[b]["base_pos"].y)
	)
	var n_b := sorted_b.size()
	var cnt := mini(ARTIFACT_COUNT, n_b)

	var prism_mat := StandardMaterial3D.new()
	prism_mat.albedo_color = Color.WHITE
	prism_mat.emission_enabled = true
	prism_mat.emission = Color(0.55, 0.28, 1.0)
	prism_mat.emission_energy_multiplier = 2.0
	prism_mat.roughness = 0.22
	prism_mat.metallic = 0.28
	prism_mat.vertex_color_use_as_albedo = true
	var prism_m := SphereMesh.new()
	prism_m.radius = 0.42; prism_m.height = 1.08; prism_m.radial_segments = 4; prism_m.rings = 2
	prism_m.material = prism_mat
	var p_mm := MultiMesh.new()
	p_mm.transform_format = MultiMesh.TRANSFORM_3D
	p_mm.use_colors = true
	p_mm.mesh = prism_m
	p_mm.instance_count = cnt
	_artifact_prism_mm = MultiMeshInstance3D.new()
	_artifact_prism_mm.name = "BalloonArtifactsMultiMesh"
	_artifact_prism_mm.multimesh = p_mm
	_artifact_prism_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_artifact_prism_mm)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color.WHITE
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.82, 0.26)
	ring_mat.emission_energy_multiplier = 1.8
	ring_mat.vertex_color_use_as_albedo = true
	var ring_m := TorusMesh.new()
	ring_m.inner_radius = 0.56; ring_m.outer_radius = 0.68; ring_m.rings = 16; ring_m.ring_segments = 6
	ring_m.material = ring_mat
	var r_mm := MultiMesh.new()
	r_mm.transform_format = MultiMesh.TRANSFORM_3D
	r_mm.use_colors = true
	r_mm.mesh = ring_m
	r_mm.instance_count = cnt
	_artifact_ring_mm = MultiMeshInstance3D.new()
	_artifact_ring_mm.name = "BalloonArtifactRingsMultiMesh"
	_artifact_ring_mm.multimesh = r_mm
	_artifact_ring_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_artifact_ring_mm)

	for k: int in range(cnt):
		var bi := sorted_b[int(floor((float(k) + 0.5) * float(n_b) / float(cnt)))]
		var b_c: Dictionary = clouds[bi]
		var rad := float(b_c["radius"])
		var ang := float(k) * 2.399963
		var r_off := minf(rad * 0.42, 1.55)
		var off := Vector3(cos(ang) * r_off, 0.92, sin(ang) * r_off)
		var pos := (b_c["pos"] as Vector3) + off

		var ab := StaticBody3D.new()
		ab.name = "BalloonArtifact_%d" % k
		ab.collision_layer = 2
		ab.collision_mask = 0
		ab.position = pos
		var acs := CollisionShape3D.new()
		var asp := SphereShape3D.new()
		asp.radius = 1.45
		acs.shape = asp
		ab.add_child(acs)
		ab.set_meta("interact_id", "balloon_artifact_%d" % k)
		ab.set_meta("interact_title", ConfigManager.t("prop_balloon_artifact"))
		_reg_lang_prop(ab, "prop_balloon_artifact")
		add_child(ab)

		_artifacts.append({"idx": k, "balloon_idx": bi, "offset": off, "pos": pos, "body": ab})
		_apply_artifact_instance(k)


func _apply_artifact_instance(k: int) -> void:
	if k < 0 or k >= _artifacts.size():
		return
	var a: Dictionary = _artifacts[k]
	var pos: Vector3 = a["pos"]
	var collected := _collected_artifacts.has(k)
	var bob := sin(_anim_t * 2.6 + float(k) * 0.7) * 0.16
	var rot_p := Basis(Vector3.UP, _anim_t * 1.9 + float(k))
	if _artifact_prism_mm and _artifact_prism_mm.multimesh:
		_artifact_prism_mm.multimesh.set_instance_transform(k, Transform3D(rot_p, pos + Vector3(0.0, bob, 0.0)))
		_artifact_prism_mm.multimesh.set_instance_color(k, Color(0.26, 0.98, 0.62) if collected else Color(0.74, 0.36, 1.0))
	if _artifact_ring_mm and _artifact_ring_mm.multimesh:
		var rot_r := Basis(Vector3.UP, -_anim_t * 1.3 + float(k)) * Basis(Vector3.RIGHT, 0.55)
		_artifact_ring_mm.multimesh.set_instance_transform(k, Transform3D(rot_r, pos + Vector3(0.0, bob, 0.0)))
		_artifact_ring_mm.multimesh.set_instance_color(k, Color(0.45, 1.0, 0.75) if collected else Color(1.0, 0.84, 0.24))


func _build_highest_comet_ufo() -> void:
	if _highest_comet_idx < 0 or _highest_comet_idx >= clouds.size():
		return
	var cpos := clouds[_highest_comet_idx]["pos"] as Vector3
	_comet_ufo_root = Node3D.new()
	_comet_ufo_root.name = "HighestCometUFO"
	_comet_ufo_root.position = cpos
	add_child(_comet_ufo_root)

	# Dedicated solid UFO comet landing deck (never evicted from collider pool) + hovering solid Flying Saucer overhead
	var h_com: Dictionary = clouds[_highest_comet_idx]
	_ufo_deck_body = StaticBody3D.new()
	_ufo_deck_body.name = "HighestCometDeckCol"
	_ufo_deck_body.collision_layer = 1; _ufo_deck_body.collision_mask = 0
	var d_cs := CollisionShape3D.new(); var d_cyl := CylinderShape3D.new()
	d_cyl.radius = 4.65; d_cyl.height = 0.64
	d_cs.shape = d_cyl; d_cs.position = Vector3(0.0, -0.32, 0.0)
	_ufo_deck_body.add_child(d_cs)
	_ufo_deck_body.set_meta("sky_cloud_idx", _highest_comet_idx)
	_ufo_deck_body.set_meta("sky_is_comet", true)
	if h_com.has("jump_vy"):
		_ufo_deck_body.set_meta("sky_jump_velocity", float(h_com["jump_vy"]))
	_comet_ufo_root.add_child(_ufo_deck_body)

	var saucer := Node3D.new()
	saucer.name = "SaucerMeshRoot"
	saucer.position = Vector3(0.0, 2.65, 0.0)
	_comet_ufo_root.add_child(saucer)

	_ufo_saucer_body = StaticBody3D.new()
	_ufo_saucer_body.name = "HighestSaucerHullCol"
	_ufo_saucer_body.position = saucer.position
	_ufo_saucer_body.collision_layer = 1; _ufo_saucer_body.collision_mask = 0
	var s_hull_cs := CollisionShape3D.new(); var s_hull_cyl := CylinderShape3D.new()
	s_hull_cyl.radius = 3.1; s_hull_cyl.height = 0.68
	s_hull_cs.shape = s_hull_cyl
	_ufo_saucer_body.add_child(s_hull_cs)
	var s_dome_cs := CollisionShape3D.new(); var s_dome_cyl := CylinderShape3D.new()
	s_dome_cyl.radius = 1.32; s_dome_cyl.height = 0.62
	s_dome_cs.shape = s_dome_cyl; s_dome_cs.position = Vector3(0.0, 0.56, 0.0)
	_ufo_saucer_body.add_child(s_dome_cs)
	_ufo_saucer_body.set_meta("sky_cloud_idx", _highest_comet_idx)
	_ufo_saucer_body.set_meta("sky_is_comet", true)
	if h_com.has("jump_vy"):
		_ufo_saucer_body.set_meta("sky_jump_velocity", float(h_com["jump_vy"]))
	_ufo_saucer_body.set_meta("ufo_interact_id", "comet_ufo_board")
	_ufo_saucer_body.set_meta("interact_title", ConfigManager.t("prop_comet_ufo_board"))
	_reg_lang_prop(_ufo_saucer_body, "prop_comet_ufo_board")
	_comet_ufo_root.add_child(_ufo_saucer_body)

	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Color(0.72, 0.78, 0.88)
	hull_mat.metallic = 0.88; hull_mat.roughness = 0.20
	var hull := MeshInstance3D.new()
	var hm := SphereMesh.new(); hm.radius = 3.2; hm.height = 1.15; hm.radial_segments = 24; hm.rings = 10; hm.material = hull_mat
	hull.mesh = hm; saucer.add_child(hull)

	var dome_mat := StandardMaterial3D.new()
	dome_mat.albedo_color = Color(0.24, 0.94, 1.0, 0.82)
	dome_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dome_mat.emission_enabled = true; dome_mat.emission = Color(0.22, 0.90, 1.0); dome_mat.emission_energy_multiplier = 2.4
	var dome := MeshInstance3D.new()
	var dm := SphereMesh.new(); dm.radius = 1.42; dm.height = 1.42; dm.radial_segments = 18; dm.rings = 8; dm.material = dome_mat
	dome.mesh = dm; dome.position = Vector3(0.0, 0.50, 0.0); saucer.add_child(dome)

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.32, 1.0, 0.62)
	rim_mat.emission_enabled = true; rim_mat.emission = Color(0.28, 1.0, 0.58); rim_mat.emission_energy_multiplier = 3.2
	var rim_m := SphereMesh.new(); rim_m.radius = 0.20; rim_m.height = 0.36; rim_m.material = rim_mat
	for k: int in range(12):
		var a := float(k) * TAU / 12.0
		var rm := MeshInstance3D.new(); rm.mesh = rim_m; rm.position = Vector3(cos(a) * 3.05, 0.0, sin(a) * 3.05)
		saucer.add_child(rm)

	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color(0.28, 0.96, 0.82, 0.24)
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new(); bm.top_radius = 1.1; bm.bottom_radius = 2.4; bm.height = 3.4; bm.material = beam_mat
	beam.mesh = bm; beam.position = Vector3(0.0, 1.45, 0.0)
	_comet_ufo_root.add_child(beam)

	var sky_beam := MeshInstance3D.new()
	var sbm := CylinderMesh.new(); sbm.top_radius = 0.14; sbm.bottom_radius = 0.65; sbm.height = 48.0; sbm.material = beam_mat
	sky_beam.mesh = sbm; sky_beam.position = Vector3(0.0, 25.3, 0.0)
	_comet_ufo_root.add_child(sky_beam)

	var u_lbl := Label3D.new()
	u_lbl.font = ConfigManager.get_ui_font()
	u_lbl.text = ConfigManager.t("ufo_comet_sign")
	u_lbl.position = Vector3(0.0, 4.75, 0.0)
	u_lbl.pixel_size = 0.0058
	u_lbl.font_size = 34
	u_lbl.modulate = Color(0.45, 0.98, 1.0)
	u_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_reg_lang_prop(u_lbl, "ufo_comet_sign", true)
	_comet_ufo_root.add_child(u_lbl)

	var ub := StaticBody3D.new()
	ub.collision_layer = 2; ub.collision_mask = 0
	ub.position = Vector3.ZERO
	var ucs := CollisionShape3D.new(); var ucyl := CylinderShape3D.new(); ucyl.radius = 2.35; ucyl.height = 3.2; ucs.shape = ucyl
	ucs.position = Vector3(0.0, 1.55, 0.0)
	ub.add_child(ucs)
	var u_dome_cs := CollisionShape3D.new(); var udsp := SphereShape3D.new(); udsp.radius = 1.80; u_dome_cs.shape = udsp
	u_dome_cs.position = Vector3(0.0, 3.15, 0.0)
	ub.add_child(u_dome_cs)
	ub.set_meta("interact_id", "comet_ufo_board")
	ub.set_meta("interact_title", ConfigManager.t("prop_comet_ufo_board"))
	_reg_lang_prop(ub, "prop_comet_ufo_board")
	_comet_ufo_root.add_child(ub)


func _build_comet_tail_mesh(rings: int = 8, segs: int = 5, layers: int = 2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer_idx: int in range(layers):
		var layer_f := float(layer_idx)
		var ring_verts: Array[Array] = []
		for ri: int in range(rings + 1):
			var y := float(ri) / float(rings)
			var rad: float = lerpf(0.68, 0.06, pow(y, 0.62)) if layer_idx == 0 else lerpf(0.92, 0.34, pow(y, 0.76))
			var row: Array[Vector3] = []
			for si: int in range(segs + 1):
				var a := float(si) / float(segs) * TAU
				row.append(Vector3(cos(a) * rad, y, sin(a) * rad))
			ring_verts.append(row)
		for ri: int in range(rings):
			var y0 := float(ri) / float(rings)
			var y1 := float(ri + 1) / float(rings)
			for si: int in range(segs):
				var u0 := float(si) / float(segs)
				var u1 := float(si + 1) / float(segs)
				var p00: Vector3 = ring_verts[ri][si]
				var p10: Vector3 = ring_verts[ri][si + 1]
				var p01: Vector3 = ring_verts[ri + 1][si]
				var p11: Vector3 = ring_verts[ri + 1][si + 1]
				st.set_uv(Vector2(u0, y0)); st.set_uv2(Vector2(layer_f, y0)); st.add_vertex(p00)
				st.set_uv(Vector2(u1, y0)); st.set_uv2(Vector2(layer_f, y0)); st.add_vertex(p10)
				st.set_uv(Vector2(u0, y1)); st.set_uv2(Vector2(layer_f, y1)); st.add_vertex(p01)
				st.set_uv(Vector2(u1, y0)); st.set_uv2(Vector2(layer_f, y0)); st.add_vertex(p10)
				st.set_uv(Vector2(u1, y1)); st.set_uv2(Vector2(layer_f, y1)); st.add_vertex(p11)
				st.set_uv(Vector2(u0, y1)); st.set_uv2(Vector2(layer_f, y1)); st.add_vertex(p01)
	st.generate_normals()
	return st.commit()


func _eval_comet_orbit(c: Dictionary, t: float) -> Dictionary:
	var base_p: Vector3 = c["base_pos"]
	var rx := float(c.get("orbit_rx", 10.0))
	var rz := float(c.get("orbit_rz", 7.0))
	var spd := float(c.get("drift_spd", 0.72)) * float(c.get("orbit_dir", 1.0))
	var ph := float(c.get("drift_phase", 0.0))
	var ax_u: Vector3 = c.get("drift_axis", Vector3.RIGHT)
	var ax_v: Vector3 = c.get("drift_axis_b", Vector3.FORWARD)
	var th := t * spd + ph
	var cs_t := cos(th)
	var sn_t := sin(th)
	var pos := base_p + ax_u * (cs_t * rx) + ax_v * (sn_t * rz)
	var vel := (-ax_u * (sn_t * rx) + ax_v * (cs_t * rz)) * spd
	var accel := (-ax_u * (cs_t * rx) - ax_v * (sn_t * rz)) * (spd * spd)
	return {"pos": pos, "vel": vel, "accel": accel}


func _compute_balloon_live_pos(i: int) -> Vector3:
	var c: Dictionary = clouds[i]
	if c.get("kind", "") == "comet":
		return _eval_comet_orbit(c, _anim_t)["pos"] as Vector3
	var p: Vector3 = c["base_pos"]
	if bool(c.get("is_cruiser", false)):
		var rx := float(c.get("orbit_rx", 20.0))
		var rz := float(c.get("orbit_rz", 16.0))
		var ry := float(c.get("orbit_ry", 2.4))
		var spd := float(c.get("drift_spd", 0.24))
		var ph := float(c.get("drift_phase", 0.0))
		var th := _anim_t * spd + ph
		p += Vector3(cos(th) * rx, sin(th * 1.6 + ph) * ry, sin(th) * rz)
	else:
		var d_dist := float(c.get("drift_dist", 0.0))
		if d_dist > 0.001:
			var d_axis: Vector3 = c.get("drift_axis", Vector3.RIGHT)
			var spd := float(c.get("drift_spd", 0.35))
			var ph := float(c.get("drift_phase", 0.0))
			p += d_axis * (sin(_anim_t * spd + ph) * d_dist)
	if _burner_lift_t.has(i):
		var rem := float(_burner_lift_t[i])
		var u := 1.0 - clampf(rem / 8.0, 0.0, 1.0)
		var lift_h := sin(u * PI) * 8.8
		p.y += lift_h
	return p


func _apply_comet_instance_transform(i: int) -> void:
	var c: Dictionary = clouds[i]
	var mm_idx := int(c["mm_idx"])
	if mm_idx < 0:
		return
	var pos: Vector3 = c["pos"]
	var rad := float(c["radius"])
	var stretch := 1.0
	if _bounce_t.has(i):
		var u := 1.0 - clampf(float(_bounce_t[i]) / 0.44, 0.0, 1.0)
		stretch = 1.0 + sin(u * PI) * 0.16
	var squash_y := 0.56 / stretch
	if _comet_mm and _comet_mm.multimesh:
		var cb := Basis(Vector3.UP, float(i) * 0.7 + _anim_t * 0.45).scaled(Vector3(rad * 0.98 * stretch, squash_y, rad * 0.98 * stretch))
		_comet_mm.multimesh.set_instance_transform(mm_idx, Transform3D(cb, pos - Vector3(0.0, 0.18, 0.0)))
	if _comet_tail_mm and _comet_tail_mm.multimesh:
		var near_tail := true
		if is_instance_valid(_player):
			var dp := pos - _player.global_position
			near_tail = absf(dp.y) <= 145.0 and dp.length_squared() <= 240.0 * 240.0
		if not near_tail:
			if not bool(c.get("tail_hidden", false)):
				_comet_tail_mm.multimesh.set_instance_transform(mm_idx, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), pos))
				c["tail_hidden"] = true
			return
		c["tail_hidden"] = false
		var vel: Vector3 = c.get("vel", Vector3.RIGHT)
		if vel.length_squared() < 0.01:
			vel = c.get("drift_axis", Vector3.RIGHT)
		var spd_len := maxf(vel.length(), 1.0)
		var tail_dir := -vel / spd_len
		var ref := Vector3.UP if absf(tail_dir.y) < 0.9 else Vector3.RIGHT
		var ax_x := tail_dir.cross(ref).normalized()
		var ax_z := ax_x.cross(tail_dir).normalized()
		var tail_len := clampf(rad * 4.0 + spd_len * 1.45, 16.0, 27.0)
		var width_s := rad * 0.44
		var tb := Basis(ax_x * width_s, tail_dir * tail_len, ax_z * width_s)
		_comet_tail_mm.multimesh.set_instance_transform(mm_idx, Transform3D(tb, pos - Vector3(0.0, 0.18, 0.0)))
		var accel: Vector3 = c.get("accel", Vector3.ZERO)
		var dt_curve := minf(tail_len / spd_len, 1.65)
		var bend_world := accel * (0.42 * dt_curve * dt_curve)
		var bx := clampf((bend_world.dot(ax_x) / maxf(width_s, 0.25)) / 6.5, -1.0, 1.0) * 0.5 + 0.5
		var bz := clampf((bend_world.dot(ax_z) / maxf(width_s, 0.25)) / 6.5, -1.0, 1.0) * 0.5 + 0.5
		var glow_k := _darkness if _is_dark else 0.0
		var ph_norm := fposmod(float(c.get("drift_phase", 0.0)) / TAU, 1.0)
		_comet_tail_mm.multimesh.set_instance_custom_data(mm_idx, Color(bx, bz, glow_k, ph_norm))


func _apply_balloon_instance_transform(i: int) -> void:
	var c: Dictionary = clouds[i]
	var mm_idx := int(c["mm_idx"])
	if mm_idx < 0:
		return
	var pos: Vector3 = c["pos"]
	var rad := float(c["radius"])
	var b_drop := float(c["basket_drop"])
	var stretch := 1.0
	if _bounce_t.has(i):
		var u := 1.0 - clampf(float(_bounce_t[i]) / 0.44, 0.0, 1.0)
		stretch = 1.0 + sin(u * PI) * exp(-u * 1.4) * 0.17
	var squash_y := 1.0 / (stretch * sqrt(stretch))
	var b_scale := rad * 1.04
	if _envelope_mm and _envelope_mm.multimesh:
		var env_basis := Basis(Vector3.UP, float(i) * 0.43).scaled(Vector3(b_scale * stretch, b_scale * squash_y, b_scale * stretch))
		_envelope_mm.multimesh.set_instance_transform(mm_idx, Transform3D(env_basis, pos))

	var basket_pos := pos - Vector3(0.0, b_drop, 0.0)
	var bask_w := 4.4 if bool(c.get("is_beacon", false)) else clampf(rad * 0.72, 2.25, 3.0)
	if _basket_mm and _basket_mm.multimesh:
		_basket_mm.multimesh.set_instance_transform(mm_idx, Transform3D(Basis.IDENTITY.scaled(Vector3(bask_w, 1.0, bask_w)), basket_pos))
	if _flame_mm and _flame_mm.multimesh:
		var boost := 1.85 if _burner_lift_t.has(i) else 1.0
		var fl_pul := boost * (0.85 + 0.25 * sin(_anim_t * 9.0 + float(i)))
		_flame_mm.multimesh.set_instance_transform(mm_idx, Transform3D(Basis.IDENTITY.scaled(Vector3(fl_pul, fl_pul * 1.3, fl_pul)), basket_pos + Vector3(0.0, 1.25, 0.0)))
	var super_mm_idx := int(c.get("super_mm_idx", -1))
	if super_mm_idx >= 0 and _super_cap_mm and _super_cap_mm.multimesh:
		var cap_basis := Basis(Vector3.UP, float(i) * 0.43).scaled(Vector3(b_scale * stretch, squash_y, b_scale * stretch))
		_super_cap_mm.multimesh.set_instance_transform(super_mm_idx, Transform3D(cap_basis, pos + Vector3(0.0, 0.03 * squash_y, 0.0)))


func _sync_dynamic_balloons(delta: float) -> void:
	for i: int in _balloon_indices:
		var c: Dictionary = clouds[i]
		if _burner_lift_t.has(i):
			var rem_b := float(_burner_lift_t[i]) - delta
			if rem_b <= 0.0:
				_burner_lift_t.erase(i)
				_refresh_visual_states()
			else:
				_burner_lift_t[i] = rem_b

		if _bounce_t.has(i):
			var rem_sq := float(_bounce_t[i]) - delta
			if rem_sq <= 0.0:
				_bounce_t.erase(i)
			else:
				_bounce_t[i] = rem_sq

		var old_pos: Vector3 = c["pos"]
		var new_pos := _compute_balloon_live_pos(i)
		c["pos"] = new_pos
		var vel := (new_pos - old_pos) / maxf(delta, 0.001)

		var dome_b := c.get("col_dome") as StaticBody3D
		if is_instance_valid(dome_b):
			dome_b.position = new_pos
			dome_b.constant_linear_velocity = vel
		var b_drop := float(c["basket_drop"])
		var bask_b := c.get("col_basket") as StaticBody3D
		if is_instance_valid(bask_b):
			bask_b.position = new_pos - Vector3(0.0, b_drop, 0.0)
			bask_b.constant_linear_velocity = vel
		var burn_b := c.get("col_burner") as StaticBody3D
		if is_instance_valid(burn_b):
			burn_b.position = new_pos - Vector3(0.0, b_drop - 1.55, 0.0)
		if _beacon_nodes.has(i):
			var bn: Node3D = _beacon_nodes[i].get("root") as Node3D
			if is_instance_valid(bn):
				bn.position = new_pos - Vector3(0.0, b_drop, 0.0)
		if _top_beacon_nodes.has(i):
			var tbn: Node3D = _top_beacon_nodes[i].get("root") as Node3D
			if is_instance_valid(tbn):
				tbn.position = new_pos
		_apply_balloon_instance_transform(i)

	var ref_y := _player.global_position.y if is_instance_valid(_player) else 6.0
	var ref_pos := _player.global_position if is_instance_valid(_player) else Vector3(0.0, ref_y, 0.0)
	_update_balloon_shadow_mode(ref_y)
	var near_comets: Array[int] = []
	_comet_sync_parity = 1 - _comet_sync_parity
	for ci: int in _comet_indices:
		var c: Dictionary = clouds[ci]
		var near := absf(float(c["base_pos"].y) - ref_y) <= 82.0 or (ci == _highest_comet_idx and absf(float(c["base_pos"].y) - ref_y) <= 130.0)
		if near:
			near_comets.append(ci)
		if _bounce_t.has(ci):
			var rem_c := float(_bounce_t[ci]) - delta
			if rem_c <= 0.0:
				_bounce_t.erase(ci)
			else:
				_bounce_t[ci] = rem_c
		if not near and (ci % 2 != _comet_sync_parity) and not _bounce_t.has(ci):
			continue
		var old_p: Vector3 = c["pos"]
		var was_active_prev := near or _comet_col_by_ci.has(ci)
		var orb := _eval_comet_orbit(c, _anim_t)
		var new_p: Vector3 = orb["pos"]
		var vel_c: Vector3 = ((new_p - old_p) / maxf(delta, 0.001)) if (was_active_prev and delta > 0.0001) else (orb["vel"] as Vector3)
		c["pos"] = new_p
		c["vel"] = vel_c
		c["accel"] = orb["accel"]
		_apply_comet_instance_transform(ci)

	_sync_comet_collider_pool(ref_pos, near_comets, false)
	_update_comet_mist_trail(delta, ref_pos, near_comets)

	# Keep bells & 50 artifacts anchored to drifting balloons synced
	for bell_i: int in range(bells.size()):
		var b_info: Dictionary = bells[bell_i]
		var parent_bi := int(b_info.get("balloon_idx", -1))
		if parent_bi >= 0 and parent_bi < clouds.size() and bell_i < _bell_nodes.size():
			var np := (clouds[parent_bi]["pos"] as Vector3) + (b_info["offset"] as Vector3)
			b_info["pos"] = np
			var br := _bell_nodes[bell_i]["root"] as Node3D
			if is_instance_valid(br):
				br.position = np

	for art: Dictionary in _artifacts:
		var bi_a := int(art["balloon_idx"])
		var np_a := (clouds[bi_a]["pos"] as Vector3) + (art["offset"] as Vector3)
		art["pos"] = np_a
		var ab_n := art.get("body") as StaticBody3D
		if is_instance_valid(ab_n):
			ab_n.position = np_a
		_apply_artifact_instance(int(art["idx"]))

	if is_instance_valid(_comet_ufo_root) and _highest_comet_idx >= 0 and _highest_comet_idx < clouds.size():
		_comet_ufo_root.position = clouds[_highest_comet_idx]["pos"] as Vector3
		var h_vel := clouds[_highest_comet_idx].get("vel", Vector3.ZERO) as Vector3
		if is_instance_valid(_ufo_deck_body):
			_ufo_deck_body.constant_linear_velocity = h_vel
		if is_instance_valid(_ufo_saucer_body):
			_ufo_saucer_body.constant_linear_velocity = h_vel
		var u_mesh := _comet_ufo_root.get_node_or_null("SaucerMeshRoot") as Node3D
		if u_mesh:
			u_mesh.rotation.y = _anim_t * 0.85


func _sync_comet_collider_pool(ref_pos: Vector3, near_comets: Array[int], snap: bool) -> void:
	if _comet_col_pool.is_empty():
		return
	if ref_pos.y < 245.0 or near_comets.is_empty():
		if not _comet_col_by_ci.is_empty():
			for slot: Dictionary in _comet_col_pool:
				if int(slot["ci"]) >= 0:
					(slot["body"] as StaticBody3D).collision_layer = 0
					(slot["cs"] as CollisionShape3D).disabled = true
					slot["ci"] = -1
			_comet_col_by_ci.clear()
		return

	var cands: Array[Dictionary] = []
	var max_d2 := 72.0 * 72.0
	for ci: int in near_comets:
		if ci == _highest_comet_idx:
			continue
		var d2 := (clouds[ci]["pos"] as Vector3).distance_squared_to(ref_pos)
		if d2 <= max_d2:
			cands.append({"ci": ci, "d2": d2})
	if cands.size() > COMET_COL_POOL_COUNT:
		cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d2"]) < float(b["d2"]))
		cands.resize(COMET_COL_POOL_COUNT)

	var wanted: Dictionary = {}
	for item: Dictionary in cands:
		wanted[int(item["ci"])] = true

	for slot: Dictionary in _comet_col_pool:
		var old_ci := int(slot["ci"])
		if old_ci >= 0 and not wanted.has(old_ci):
			(slot["body"] as StaticBody3D).collision_layer = 0
			(slot["cs"] as CollisionShape3D).disabled = true
			slot["ci"] = -1
			_comet_col_by_ci.erase(old_ci)

	for item: Dictionary in cands:
		var ci := int(item["ci"])
		var c: Dictionary = clouds[ci]
		var slot_idx := int(_comet_col_by_ci.get(ci, -1))
		var freshly_bound := false
		if slot_idx < 0:
			for si: int in range(_comet_col_pool.size()):
				if int(_comet_col_pool[si]["ci"]) < 0:
					slot_idx = si
					break
			if slot_idx < 0:
				continue
			freshly_bound = true
			var sl_new: Dictionary = _comet_col_pool[slot_idx]
			sl_new["ci"] = ci
			_comet_col_by_ci[ci] = slot_idx
			var sb_n := sl_new["body"] as StaticBody3D
			var cs_n := sl_new["cs"] as CollisionShape3D
			var cyl_n := sl_new["cyl"] as CylinderShape3D
			cyl_n.radius = float(c["radius"]) * (1.02 if ci == _highest_comet_idx else 0.96)
			sb_n.set_meta("sky_cloud_idx", ci)
			sb_n.set_meta("sky_is_comet", true)
			if c.has("jump_vy"):
				sb_n.set_meta("sky_jump_velocity", float(c["jump_vy"]))
			sb_n.collision_layer = 1
			cs_n.disabled = false
		var sb_a := _comet_col_pool[slot_idx]["body"] as StaticBody3D
		sb_a.position = c["pos"] as Vector3
		sb_a.constant_linear_velocity = Vector3.ZERO if snap else (c.get("vel", Vector3.ZERO) as Vector3)
		if freshly_bound or snap:
			sb_a.reset_physics_interpolation()
		if snap or freshly_bound:
			sb_a.reset_physics_interpolation()


func _update_comet_mist_trail(delta: float, ref_pos: Vector3, near_comets: Array[int]) -> void:
	if _comet_mist_mm == null or _comet_mist_mm.multimesh == null or _mist_pool.is_empty():
		return
	var active_sky := ref_pos.y > 240.0 and not near_comets.is_empty()
	_comet_mist_mm.visible = active_sky
	if not active_sky:
		return

	_mist_spawn_accum += delta
	if _mist_spawn_accum >= 0.06:
		_mist_spawn_accum = 0.0
		var spawned := 0
		var n_near := near_comets.size()
		for _try_i: int in range(mini(n_near, 16)):
			var ci := near_comets[_mist_spawn_rr % n_near]
			_mist_spawn_rr += 1
			var cc := clouds[ci]
			var cp: Vector3 = cc["pos"]
			if cp.distance_squared_to(ref_pos) > 155.0 * 155.0:
				continue
			var vel: Vector3 = cc.get("vel", Vector3.RIGHT)
			if vel.length_squared() < 0.01:
				continue
			var tail_dir := -vel.normalized()
			var spread := Vector3(randf_range(-0.75, 0.75), randf_range(-0.45, 0.45), randf_range(-0.75, 0.75))
			var slot: Dictionary = _mist_pool[_mist_cursor]
			_mist_cursor = (_mist_cursor + 1) % _mist_pool.size()
			var rad := float(cc["radius"])
			slot["active"] = true
			slot["pos"] = cp + tail_dir * randf_range(2.2, 12.5) + spread
			slot["vel"] = tail_dir * randf_range(1.1, 2.5) + Vector3(randf_range(-0.45, 0.45), randf_range(0.08, 0.38), randf_range(-0.45, 0.45))
			slot["age"] = 0.0
			slot["max_age"] = randf_range(2.0, 3.0)
			slot["r0"] = rad * 0.34
			slot["r1"] = rad * 1.08
			slot["col"] = cc["col_primary"]
			spawned += 1
			if spawned >= 6:
				break

	var mm := _comet_mist_mm.multimesh
	var zero_tf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO)
	for mi: int in range(_mist_pool.size()):
		var pt: Dictionary = _mist_pool[mi]
		if not bool(pt["active"]):
			continue
		var age := float(pt["age"]) + delta
		var max_age := float(pt["max_age"])
		if age >= max_age:
			pt["active"] = false
			mm.set_instance_transform(mi, zero_tf)
			mm.set_instance_color(mi, Color(1.0, 1.0, 1.0, 0.0))
			continue
		pt["age"] = age
		var np: Vector3 = (pt["pos"] as Vector3) + (pt["vel"] as Vector3) * delta
		pt["pos"] = np
		var u := age / max_age
		var sc := lerpf(float(pt["r0"]), float(pt["r1"]), sqrt(u))
		var fade_a := 0.44 * smoothstep(0.0, 0.14, u) * pow(1.0 - u, 1.45)
		var col: Color = pt["col"]
		mm.set_instance_transform(mi, Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc * 0.72, sc)), np))
		mm.set_instance_color(mi, Color(col.r, col.g, col.b, fade_a))


func _refresh_visual_states() -> void:
	if _envelope_mm and _envelope_mm.multimesh:
		for i: int in range(clouds.size()):
			var c: Dictionary = clouds[i]
			if c["kind"] != "balloon":
				continue
			var mm_idx := int(c["mm_idx"])
			if mm_idx < 0:
				continue
			var s_col: Color = c["col_secondary"]
			var base_st := 0.40 if (_burner_lift_t.has(i) or bool(c.get("is_beacon", false))) else (0.20 if _visited.has(i) else 0.0)
			var st_val := base_st + (0.60 if bool(c.get("is_super_bounce", false)) else 0.0)
			_envelope_mm.multimesh.set_instance_custom_data(mm_idx, Color(s_col.r, s_col.g, s_col.b, st_val))
	if _puff_mm and _puff_mm.multimesh:
		for i: int in range(clouds.size()):
			var c := clouds[i]
			if c["kind"] != "cloud":
				continue
			var ps := int(c["puff_start"])
			var pc := int(c["puff_count"])
			var base_col := Color(0.86, 0.96, 1.0) if _visited.has(i) else (Color(1.0, 0.94, 0.72) if bool(c.get("is_golden_updraft", false)) else Color(0.97, 0.985, 1.0))
			for j: int in range(ps, ps + pc):
				var tint := base_col if j == ps else base_col.lerp(Color.WHITE, 0.25)
				_puff_mm.multimesh.set_instance_color(j, tint)
	if _comet_mm and _comet_mm.multimesh and _comet_tail_mm and _comet_tail_mm.multimesh:
		for ci: int in _comet_indices:
			var cc := clouds[ci]
			var c_mm_i := int(cc["mm_idx"])
			if c_mm_i < 0:
				continue
			var base_cc: Color = cc["col_primary"]
			var draw_cc := base_cc.lerp(Color(0.84, 0.94, 1.0), 0.28) if _visited.has(ci) else base_cc
			_comet_mm.multimesh.set_instance_color(c_mm_i, draw_cc)
			_comet_tail_mm.multimesh.set_instance_color(c_mm_i, Color(draw_cc.r, draw_cc.g, draw_cc.b, 0.62 if _visited.has(ci) else 0.78))


func _sync_beacons() -> void:
	if _beacon_halo_mm == null or _beacon_halo_mm.multimesh == null:
		return
	for i: int in range(clouds.size()):
		var h_idx := int(clouds[i].get("halo_mm_idx", -1))
		if h_idx < 0:
			continue
		if _visited.has(i):
			_beacon_halo_mm.multimesh.set_instance_transform(h_idx, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
		else:
			var pos: Vector3 = clouds[i]["pos"]
			var bob := sin(_anim_t * 2.4 + float(i) * 0.65) * 0.14
			var rot := Basis(Vector3.UP, _anim_t * 1.35 + float(i) * 0.4) * Basis(Vector3.RIGHT, 0.35)
			_beacon_halo_mm.multimesh.set_instance_transform(h_idx, Transform3D(rot, pos + Vector3(0.0, 0.85 + bob, 0.0)))


func set_frozen(frozen: bool) -> void:
	_minigame_frozen = frozen
	if frozen:
		for i: int in _balloon_indices:
			var c: Dictionary = clouds[i]
			var dome_b := c.get("col_dome") as StaticBody3D
			if is_instance_valid(dome_b):
				dome_b.constant_linear_velocity = Vector3.ZERO
			var bask_b := c.get("col_basket") as StaticBody3D
			if is_instance_valid(bask_b):
				bask_b.constant_linear_velocity = Vector3.ZERO
		if is_instance_valid(_ufo_deck_body):
			_ufo_deck_body.constant_linear_velocity = Vector3.ZERO
		if is_instance_valid(_ufo_saucer_body):
			_ufo_saucer_body.constant_linear_velocity = Vector3.ZERO


func _update_far_sky_lod(ref_p: Vector3) -> void:
	var r2 := ref_p.x * ref_p.x + ref_p.z * ref_p.z
	var want_lo := _far_sky_lod
	if r2 > 500.0 * 500.0 and ref_p.y < 120.0:
		want_lo = true
	elif r2 < 440.0 * 440.0 or ref_p.y >= 135.0:
		want_lo = false
	if want_lo == _far_sky_lod:
		return
	_far_sky_lod = want_lo
	if _comet_mm and _comet_mm.multimesh:
		_comet_mm.multimesh.mesh = _comet_mesh_lo if want_lo else _comet_mesh_hi
	if _comet_tail_mm and _comet_tail_mm.multimesh:
		_comet_tail_mm.multimesh.mesh = _tail_mesh_lo if want_lo else _tail_mesh_hi
	if _puff_mm and _puff_mm.multimesh:
		_puff_mm.multimesh.mesh = _puff_mesh_lo if want_lo else _puff_mesh_hi


func _physics_process(delta: float) -> void:
	if not visible or _minigame_frozen:
		return
	_anim_t += delta
	var ref_p := _player.global_position if is_instance_valid(_player) else Vector3(0.0, 6.0, 0.0)
	_update_far_sky_lod(ref_p)
	if ref_p.y < 18.0:
		var r_xz2 := ref_p.x * ref_p.x + ref_p.z * ref_p.z
		var iv := 0.10 if r_xz2 > 550.0 * 550.0 else 0.065
		_far_sync_accum += delta
		if _far_sync_accum < iv:
			return
		var step_d := _far_sync_accum
		_far_sync_accum = 0.0
		_sync_dynamic_balloons(step_d)
		return
	_far_sync_accum = 0.0
	_sync_dynamic_balloons(delta)


func _process(delta: float) -> void:
	if not visible or _minigame_frozen:
		return
	_sync_beacons()

	# Bounce stretch animation for bridge clouds
	if not _bounce_t.is_empty() and _puff_mm and _puff_mm.multimesh:
		for k in _bounce_t.keys():
			var ci := int(k)
			if clouds[ci]["kind"] != "cloud":
				continue
			var rem := float(_bounce_t[ci]) - delta
			var c: Dictionary = clouds[ci]
			var ps := int(c["puff_start"])
			var pc := int(c["puff_count"])
			if rem <= 0.0:
				_bounce_t.erase(ci)
				for j: int in range(ps + 1, ps + pc):
					_puff_mm.multimesh.set_instance_transform(j, _puff_tfs[j])
			else:
				_bounce_t[ci] = rem
				var u := 1.0 - rem / 0.36
				var stretch := 1.0 + sin(u * PI) * 0.14
				var cp: Vector3 = c["pos"]
				for j: int in range(ps + 1, ps + pc):
					var tf: Transform3D = _puff_tfs[j]
					var rel := tf.origin - cp
					_puff_mm.multimesh.set_instance_transform(j, Transform3D(tf.basis.scaled(Vector3(stretch, 1.0 / stretch, stretch)), cp + Vector3(rel.x * stretch, rel.y, rel.z * stretch)))

	if is_instance_valid(_player) and _player.global_position.y < 22.0:
		return
	# Animate spinning hoops, gently swaying bells, waving beacon flags, and player hoop pass-through
	for hi: int in range(_hoop_nodes.size()):
		if hi < _hoop_nodes.size() and is_instance_valid(_hoop_nodes[hi]):
			_hoop_nodes[hi].rotate_object_local(Vector3.FORWARD, delta * 1.6)
		if _hoop_cd.has(hi):
			var cd := float(_hoop_cd[hi]) - delta
			if cd <= 0.0:
				_hoop_cd.erase(hi)
			else:
				_hoop_cd[hi] = cd

	for bi: int in range(_bell_nodes.size()):
		var b_entry: Dictionary = _bell_nodes[bi]
		var br: Node3D = b_entry["root"] as Node3D
		if is_instance_valid(br):
			var rt := float(b_entry["ring_t"])
			if rt > 0.0:
				rt = maxf(0.0, rt - delta * 1.8)
				b_entry["ring_t"] = rt
				br.rotation.z = sin(rt * 26.0) * 0.42 * rt
			else:
				br.rotation.z = sin(_anim_t * 1.9 + float(bi)) * 0.06

	if is_instance_valid(_player) and _player.global_position.y > 22.0:
		var pp := _player.global_position + Vector3(0.0, 0.9, 0.0)
		for hi: int in range(hoops.size()):
			if _hoop_cd.has(hi):
				continue
			var h: Dictionary = hoops[hi]
			var hp: Vector3 = h["pos"]
			if pp.distance_to(hp) <= float(h["radius"]) + 0.85:
				_trigger_hoop_boost(hi, h)


func _trigger_hoop_boost(hi: int, h: Dictionary) -> void:
	_hoop_cd[hi] = 1.6
	_combo_streak = mini(15, _combo_streak + 1)
	var combo_mult := mini(5, 1 + _combo_streak / 3)
	var bonus := 50 * combo_mult
	var fwd: Vector3 = h["dir"]
	if is_instance_valid(_player):
		var cam := _player.call("get_camera") as Camera3D if _player.has_method("get_camera") else null
		if cam:
			var aim_xz := -cam.global_transform.basis.z
			aim_xz.y = 0.0
			if aim_xz.length_squared() > 0.01:
				fwd = aim_xz.normalized()
		if _player.has_method("grant_air_impulse"):
			_player.call("grant_air_impulse", fwd * 12.2 + Vector3(0.0, 8.2, 0.0))
	AudioSfx.play_hoop_boost()
	_emit_burst_at(h["pos"] as Vector3, false)
	hoop_boost_triggered.emit(hi, bonus)


func trigger_jump_puff(idx: int) -> void:
	if idx >= 0 and idx < clouds.size():
		_bounce_t[idx] = 0.42


func visit_cloud(idx: int) -> int:
	if idx < 0 or idx >= clouds.size():
		return 0
	_bounce_t[idx] = 0.44
	if _visited.has(idx):
		return 0
	_visited[idx] = true
	_combo_streak += 1
	_refresh_visual_states()
	var combo_mult := mini(5, 1 + (_combo_streak - 1) / 3)
	var kind_s := str(clouds[idx]["kind"])
	var base := BASE_BALLOON_BONUS if kind_s == "balloon" else (BASE_COMET_BONUS if kind_s == "comet" else BASE_CLOUD_BONUS)
	if bool(clouds[idx].get("is_golden_updraft", false)):
		base += 20
	var bonus := (base + int(clouds[idx]["tier"]) * TIER_BONUS) * combo_mult
	if bool(clouds[idx].get("is_crown", false)) and not _crown_claimed:
		_crown_claimed = true
		bonus += 500
		AudioSfx.play_firework_burst()
		_emit_burst_at((clouds[idx]["pos"] as Vector3) + Vector3(0.0, 5.5, 0.0), true)
		beacon_activated.emit(idx, "crown", 0)
	cloud_bonus_awarded.emit(idx, bonus, _visited.size(), clouds.size())
	return bonus


func get_combo_multiplier() -> int:
	return mini(5, 1 + maxi(0, _combo_streak - 1) / 3)


func get_streak_count() -> int:
	return _combo_streak


func reset_combo() -> void:
	_combo_streak = 0


func try_ring_nearest_bell(cam_pos: Vector3, cam_fwd: Vector3) -> Dictionary:
	var best_bi := -1
	var best_d := 5.6
	for bi: int in range(bells.size()):
		var bp: Vector3 = bells[bi]["pos"]
		var to_b := bp - cam_pos
		var d := to_b.length()
		if d <= best_d and d > 0.05 and cam_fwd.dot(to_b / d) > 0.28:
			best_d = d
			best_bi = bi
	if best_bi >= 0:
		return activate_sky_prop("balloon_bell_%d" % best_bi, _player)
	return {}


func activate_sky_prop(prop_id: String, p_player: Node3D) -> Dictionary:
	if prop_id.begins_with("balloon_burner_"):
		var b_idx := int(prop_id.trim_prefix("balloon_burner_"))
		if b_idx >= 0 and b_idx < clouds.size():
			_burner_lift_t[b_idx] = 8.0
			_refresh_visual_states()
			AudioSfx.play_burner_whoosh()
			_emit_burst_at((clouds[b_idx]["pos"] as Vector3) - Vector3(0.0, float(clouds[b_idx]["basket_drop"]) - 1.8, 0.0), false)
			return {"kind": "burner", "idx": b_idx}
	elif prop_id.begins_with("balloon_bell_"):
		var bell_idx := int(prop_id.trim_prefix("balloon_bell_"))
		if bell_idx >= 0 and bell_idx < bells.size():
			_combo_streak = mini(15, _combo_streak + 1)
			var mult := mini(5, 1 + _combo_streak / 3)
			var first_ring := not _bells_rung.has(bell_idx)
			_bells_rung[bell_idx] = true
			if bell_idx < _bell_nodes.size():
				_bell_nodes[bell_idx]["ring_t"] = 1.0
			var reward := (45 if first_ring else 15) * mult
			AudioSfx.play_sky_bell(mult)
			_emit_burst_at(bells[bell_idx]["pos"] as Vector3, false)
			sky_bell_rung.emit(bell_idx, reward)
			return {"kind": "bell", "idx": bell_idx, "bonus": reward}
	elif prop_id.begins_with("balloon_checkpoint_"):
		var c_idx := int(prop_id.trim_prefix("balloon_checkpoint_"))
		if c_idx >= 0 and c_idx < clouds.size():
			var is_new := not _unlocked_checkpoints.has(c_idx)
			_unlocked_checkpoints[c_idx] = true
			_active_checkpoint_idx = c_idx
			for flag_dict: Dictionary in [_beacon_nodes, _top_beacon_nodes]:
				if flag_dict.has(c_idx):
					var fm := flag_dict[c_idx].get("flag_mat") as StandardMaterial3D
					if fm:
						fm.albedo_color = Color(0.24, 0.96, 0.56)
						fm.emission = Color(0.22, 0.98, 0.54)
						fm.emission_energy_multiplier = 2.6
			var bonus := 100 if is_new else 0
			AudioSfx.play_checkpoint_chime()
			beacon_activated.emit(c_idx, "checkpoint", bonus)
			return {"kind": "checkpoint", "idx": c_idx, "bonus": bonus, "alt": int(round(clouds[c_idx]["pos"].y))}
	elif prop_id.begins_with("balloon_firework_"):
		var f_idx := int(prop_id.trim_prefix("balloon_firework_"))
		if f_idx >= 0 and f_idx < clouds.size():
			var first_fw := not _fired_beacons.has(f_idx)
			_fired_beacons[f_idx] = true
			var fw_bonus := 150 if first_fw else 25
			AudioSfx.play_firework_burst()
			_emit_burst_at((clouds[f_idx]["pos"] as Vector3) + Vector3(0.0, 5.5, 0.0), true)
			beacon_activated.emit(f_idx, "firework", fw_bonus)
			return {"kind": "firework", "idx": f_idx, "bonus": fw_bonus}
	elif prop_id.begins_with("balloon_artifact_"):
		var a_idx := int(prop_id.trim_prefix("balloon_artifact_"))
		if a_idx >= 0 and a_idx < _artifacts.size():
			var first_art := not _collected_artifacts.has(a_idx)
			_collected_artifacts[a_idx] = true
			_apply_artifact_instance(a_idx)
			var specs := CasinoRoom.PAINTING_SPECS
			var pick_spec: Dictionary = specs[randi() % specs.size()]
			if specs.size() > 1 and str(pick_spec["id"]) == _last_artifact_game_id:
				pick_spec = specs[(specs.find(pick_spec) + 1 + (randi() % (specs.size() - 1))) % specs.size()]
			_last_artifact_game_id = str(pick_spec["id"])
			var bonus := 100 if first_art else 15
			AudioSfx.play_powerup()
			_emit_burst_at(_artifacts[a_idx]["pos"] as Vector3, true)
			return {"kind": "artifact_game", "idx": a_idx, "first": first_art, "bonus": bonus, "game_id": _last_artifact_game_id, "raw_title": str(pick_spec["title"])}
	return {}


func get_visited_count() -> int:
	return _visited.size()


func get_total_count() -> int:
	return clouds.size()


func _sync_all_saved_positions() -> void:
	var ref_pos := _player.global_position if is_instance_valid(_player) else Vector3(0.0, 6.0, 0.0)
	var near_comets: Array[int] = []
	for i: int in range(clouds.size()):
		var c: Dictionary = clouds[i]
		if c["kind"] == "comet":
			var orb := _eval_comet_orbit(c, _anim_t)
			c["pos"] = orb["pos"]
			c["vel"] = orb["vel"]
			c["accel"] = orb["accel"]
			if absf(float(c["base_pos"].y) - ref_pos.y) <= 82.0:
				near_comets.append(i)
			_apply_comet_instance_transform(i)
			continue
		if c["kind"] != "balloon":
			c["pos"] = c["base_pos"]
			continue
		var new_pos := _compute_balloon_live_pos(i)
		c["pos"] = new_pos
		var dome_b := c.get("col_dome") as StaticBody3D
		if is_instance_valid(dome_b):
			dome_b.position = new_pos
			dome_b.constant_linear_velocity = Vector3.ZERO
			dome_b.reset_physics_interpolation()
		var b_drop := float(c["basket_drop"])
		var bask_b := c.get("col_basket") as StaticBody3D
		if is_instance_valid(bask_b):
			bask_b.position = new_pos - Vector3(0.0, b_drop, 0.0)
			bask_b.constant_linear_velocity = Vector3.ZERO
			bask_b.reset_physics_interpolation()
		var burn_b := c.get("col_burner") as StaticBody3D
		if is_instance_valid(burn_b):
			burn_b.position = new_pos - Vector3(0.0, b_drop - 1.55, 0.0)
			burn_b.reset_physics_interpolation()
		if _beacon_nodes.has(i):
			var bn: Node3D = _beacon_nodes[i].get("root") as Node3D
			if is_instance_valid(bn):
				bn.position = new_pos - Vector3(0.0, b_drop, 0.0)
				bn.reset_physics_interpolation()
		if _top_beacon_nodes.has(i):
			var tbn: Node3D = _top_beacon_nodes[i].get("root") as Node3D
			if is_instance_valid(tbn):
				tbn.position = new_pos
				tbn.reset_physics_interpolation()
		_apply_balloon_instance_transform(i)

	_sync_comet_collider_pool(ref_pos, near_comets, true)

	for bell_i: int in range(bells.size()):
		var b_info: Dictionary = bells[bell_i]
		var parent_bi := int(b_info.get("balloon_idx", -1))
		if parent_bi >= 0 and parent_bi < clouds.size() and bell_i < _bell_nodes.size():
			var np := (clouds[parent_bi]["pos"] as Vector3) + (b_info["offset"] as Vector3)
			b_info["pos"] = np
			var br := _bell_nodes[bell_i]["root"] as Node3D
			if is_instance_valid(br):
				br.position = np
				br.reset_physics_interpolation()
	for art: Dictionary in _artifacts:
		var bi_a := int(art["balloon_idx"])
		var np_a := (clouds[bi_a]["pos"] as Vector3) + (art["offset"] as Vector3)
		art["pos"] = np_a
		var ab_n := art.get("body") as StaticBody3D
		if is_instance_valid(ab_n):
			ab_n.position = np_a
			ab_n.reset_physics_interpolation()
		_apply_artifact_instance(int(art["idx"]))
	if is_instance_valid(_comet_ufo_root) and _highest_comet_idx >= 0 and _highest_comet_idx < clouds.size():
		_comet_ufo_root.position = clouds[_highest_comet_idx]["pos"] as Vector3
		_comet_ufo_root.reset_physics_interpolation()
		if is_instance_valid(_ufo_deck_body):
			_ufo_deck_body.constant_linear_velocity = Vector3.ZERO
			_ufo_deck_body.reset_physics_interpolation()
		if is_instance_valid(_ufo_saucer_body):
			_ufo_saucer_body.constant_linear_velocity = Vector3.ZERO
			_ufo_saucer_body.reset_physics_interpolation()
	_sync_beacons()


func get_highest_comet_index() -> int:
	return _highest_comet_idx


func get_highest_comet_pos() -> Vector3:
	if _highest_comet_idx >= 0 and _highest_comet_idx < clouds.size():
		return clouds[_highest_comet_idx]["pos"] as Vector3
	return Vector3(0.0, 350.0, 0.0)


func get_artifact_count() -> int:
	return _artifacts.size()


func get_collected_artifact_count() -> int:
	return _collected_artifacts.size()


func reset_state() -> void:
	_visited.clear()
	_bounce_t.clear()
	_burner_lift_t.clear()
	_combo_streak = 0
	_active_checkpoint_idx = -1
	_unlocked_checkpoints.clear()
	_fired_beacons.clear()
	_bells_rung.clear()
	_collected_artifacts.clear()
	_last_artifact_game_id = ""
	_hoop_cd.clear()
	_crown_claimed = false
	_anim_t = 0.0
	_minigame_frozen = false
	for flag_dict: Dictionary in [_beacon_nodes, _top_beacon_nodes]:
		for bi_k in flag_dict.keys():
			var fm := flag_dict[bi_k].get("flag_mat") as StandardMaterial3D
			if fm:
				fm.albedo_color = Color(0.95, 0.30, 0.24)
				fm.emission = Color(0.95, 0.25, 0.18)
				fm.emission_energy_multiplier = 1.6
	_sync_all_saved_positions()
	for ci: int in _comet_indices:
		var orb := _eval_comet_orbit(clouds[ci], _anim_t)
		clouds[ci]["pos"] = orb["pos"]
		clouds[ci]["vel"] = orb["vel"]
		clouds[ci]["accel"] = orb["accel"]
		_apply_comet_instance_transform(ci)
	if _comet_mist_mm and _comet_mist_mm.multimesh:
		for mi: int in range(_mist_pool.size()):
			_mist_pool[mi]["active"] = false
			_comet_mist_mm.multimesh.set_instance_transform(mi, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
	_refresh_visual_states()


func get_save_state() -> Dictionary:
	var vis_arr: Array[int] = []
	for k in _visited.keys():
		vis_arr.append(int(k))
	vis_arr.sort()
	var cp_arr: Array[int] = []
	for k in _unlocked_checkpoints.keys():
		cp_arr.append(int(k))
	cp_arr.sort()
	var fw_arr: Array[int] = []
	for k in _fired_beacons.keys():
		fw_arr.append(int(k))
	fw_arr.sort()
	var bl_arr: Array[int] = []
	for k in _bells_rung.keys():
		bl_arr.append(int(k))
	bl_arr.sort()
	var art_arr: Array[int] = []
	for k in _collected_artifacts.keys():
		art_arr.append(int(k))
	art_arr.sort()
	var lifts_sv: Dictionary = {}
	for k in _burner_lift_t.keys():
		lifts_sv[str(k)] = float(_burner_lift_t[k])
	var bounce_sv: Dictionary = {}
	for k in _bounce_t.keys():
		bounce_sv[str(k)] = float(_bounce_t[k])
	var hoop_sv: Dictionary = {}
	for k in _hoop_cd.keys():
		hoop_sv[str(k)] = float(_hoop_cd[k])
	return {
		"visited": vis_arr,
		"checkpoint_idx": _active_checkpoint_idx,
		"checkpoints": cp_arr,
		"fired_beacons": fw_arr,
		"bells_rung": bl_arr,
		"artifacts": art_arr,
		"anim_t": _anim_t,
		"combo_streak": _combo_streak,
		"burner_lifts": lifts_sv,
		"bounce_t": bounce_sv,
		"hoop_cd": hoop_sv,
		"crown_claimed": _crown_claimed,
	}


func apply_save_state(st: Dictionary) -> void:
	reset_state()
	_anim_t = float(st.get("anim_t", 0.0))
	_combo_streak = int(st.get("combo_streak", 0))
	_crown_claimed = bool(st.get("crown_claimed", false))
	var lifts_sv: Variant = st.get("burner_lifts", {})
	if lifts_sv is Dictionary:
		for k in (lifts_sv as Dictionary).keys():
			var idx := int(str(k))
			if idx >= 0 and idx < clouds.size():
				_burner_lift_t[idx] = float((lifts_sv as Dictionary)[k])
	var bounce_sv: Variant = st.get("bounce_t", {})
	if bounce_sv is Dictionary:
		for k in (bounce_sv as Dictionary).keys():
			var idx := int(str(k))
			if idx >= 0 and idx < clouds.size():
				_bounce_t[idx] = float((bounce_sv as Dictionary)[k])
	var hoop_sv: Variant = st.get("hoop_cd", {})
	if hoop_sv is Dictionary:
		for k in (hoop_sv as Dictionary).keys():
			_hoop_cd[int(str(k))] = float((hoop_sv as Dictionary)[k])
	var arr: Variant = st.get("visited", [])
	if arr is Array:
		for v in (arr as Array):
			var idx := int(v)
			if idx >= 0 and idx < clouds.size():
				_visited[idx] = true
	var c_idx := int(st.get("checkpoint_idx", -1))
	if c_idx >= 0 and c_idx < clouds.size():
		_active_checkpoint_idx = c_idx
	var cp_arr: Variant = st.get("checkpoints", [])
	if cp_arr is Array:
		for v in (cp_arr as Array):
			var idx := int(v)
			_unlocked_checkpoints[idx] = true
			for flag_dict: Dictionary in [_beacon_nodes, _top_beacon_nodes]:
				if flag_dict.has(idx):
					var fm := flag_dict[idx].get("flag_mat") as StandardMaterial3D
					if fm:
						fm.albedo_color = Color(0.24, 0.96, 0.56)
						fm.emission = Color(0.22, 0.98, 0.54)
						fm.emission_energy_multiplier = 2.6
	var fw_arr: Variant = st.get("fired_beacons", [])
	if fw_arr is Array:
		for v in (fw_arr as Array):
			_fired_beacons[int(v)] = true
	var bl_arr: Variant = st.get("bells_rung", [])
	if bl_arr is Array:
		for v in (bl_arr as Array):
			_bells_rung[int(v)] = true
	var art_arr: Variant = st.get("artifacts", [])
	if art_arr is Array:
		for v in (art_arr as Array):
			var ai := int(v)
			if ai >= 0 and ai < _artifacts.size():
				_collected_artifacts[ai] = true
				_apply_artifact_instance(ai)
	_sync_all_saved_positions()
	for ci: int in _comet_indices:
		var orb := _eval_comet_orbit(clouds[ci], _anim_t)
		clouds[ci]["pos"] = orb["pos"]
		clouds[ci]["vel"] = orb["vel"]
		clouds[ci]["accel"] = orb["accel"]
		_apply_comet_instance_transform(ci)
	if _comet_mist_mm and _comet_mist_mm.multimesh:
		for mi: int in range(_mist_pool.size()):
			_mist_pool[mi]["active"] = false
			_comet_mist_mm.multimesh.set_instance_transform(mi, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
	_refresh_visual_states()


func get_super_bounce_indices() -> Array[int]:
	var out: Array[int] = []
	for i: int in range(clouds.size()):
		if clouds[i]["kind"] == "balloon" and bool(clouds[i].get("is_super_bounce", false)):
			out.append(i)
	return out
