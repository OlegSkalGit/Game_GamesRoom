extends Node3D

# 10 km Radius Towering 5 km Mountain Asteroid World (World Y ≈ 3200m .. 8200m):
# - Open foothill landing basin at (0, 0, 0) looking straight north toward the jagged 5 km Peak (0, 0, -4500)
# - Progressive stepped hill-hopping crags, narrow squeeze gorges, chasm bridges, and
#   6 branching underground tunnel-labyrinths (18 corridors) rising smoothly up to +5000 m
# - Fast AABB-indexed height queries + exact 1:1 macro cutout shader eliminating terrain fall-throughs & freezes
# - All 42 casino games embedded directly into Tunnel walls & living Mountain Cliffs (zero freestanding boxes)
# - Second solid Return Flying Saucer perched atop the +5000 m Summit Peak

signal abyss_fall_respawned
signal summit_reached(bonus: int)

const ASTEROID_ORIGIN := Vector3(0.0, 3200.0, 0.0)
const ASTEROID_RADIUS := 10000.0
const SUMMIT_Y := 5000.0
const ABYSS_DEATH_Y := 2960.0
const ARRIVAL_LOCAL := Vector3(0.0, 0.0, 0.0)
const SUMMIT_LOCAL := Vector3(0.0, 0.0, -4500.0)
const DETAIL_HALF_QUADS := 28 # 56x56 quads = 336m x 336m exact collider/visual patch
const DETAIL_STEP := 6.0
const MACRO_CUTOUT_HALF := 156.0

var _player: Node3D
var _casino_room: CasinoRoom
var _built: bool = false
var _anim_t: float = 0.0
var _respawn_cooldown: float = 0.0
var _active_respawn_local: Vector3 = Vector3(0.0, 0.15, 11.5)
var _summit_claimed: bool = false
var _unlocked_beacons: Dictionary = {}
var _ufo_hover_locked: bool = false

var _noise_rock: FastNoiseLite
var _noise_ridge: FastNoiseLite

var _ridge_waypoints: Array[Vector2] = [
	Vector2(0.0, -180.0),
	Vector2(-240.0, -520.0),
	Vector2(-920.0, -1480.0),
	Vector2(-740.0, -2580.0),
	Vector2(560.0, -3150.0),
	Vector2(420.0, -3880.0),
	Vector2(SUMMIT_LOCAL.x, SUMMIT_LOCAL.z),
]
var _ridge_heights: Array[float] = [28.0, 620.0, 1450.0, 2320.0, 3220.0, 4150.0, SUMMIT_Y]
var _sec_peaks: Array = [
	[Vector2(3600.0, -2400.0), 3150.0, 1550.0],
	[Vector2(-4100.0, -2700.0), 3450.0, 1750.0],
	[Vector2(3400.0, 3400.0), 2250.0, 1550.0],
	[Vector2(-3800.0, 3300.0), 2550.0, 1600.0],
	[Vector2(4900.0, -5400.0), 3100.0, 1650.0],
]
var _craters: Array[Dictionary] = []
var _chasms: Array[Dictionary] = []
var _tunnels: Array[Dictionary] = []
var _trail_points: Array[Vector3] = []
var _climbing_hills: Array[Dictionary] = []
var _game_stations: Array[Dictionary] = []
var _beacon_nodes: Array[Dictionary] = []
var _lang_entries: Array[Dictionary] = []

var _rock_tex: Texture2D
var _terrain_mat: StandardMaterial3D
var _macro_mat: ShaderMaterial
var _frame_stone_mat: StandardMaterial3D
var _frame_bronze_mat: StandardMaterial3D
var _crystal_mat: StandardMaterial3D
var _macro_mesh_inst: MeshInstance3D
var _detail_mesh_inst: MeshInstance3D
var _detail_body: StaticBody3D
var _detail_shape: ConcavePolygonShape3D
var _patch_center: Vector2 = Vector2(1e9, 1e9)
var _space_dome: MeshInstance3D
var _ufo_root: Node3D
var _summit_ufo_root: Node3D
var _ufo_base_y: float = 1.45
var _summit_ufo_base_y: float = 1.45
var _summit_beacon_orb: MeshInstance3D
var _oval_frame_mesh: ArrayMesh
var _oval_disc_mesh: ArrayMesh
var _cliff_niche_mesh: ArrayMesh


func is_built() -> bool:
	return _built


func prepare_lazy(p_player: Node3D, p_casino: CasinoRoom) -> void:
	position = ASTEROID_ORIGIN
	_player = p_player
	_casino_room = p_casino
	visible = false
	set_process(false)
	set_physics_process(false)


func ensure_built() -> void:
	if not _built:
		build_asteroid(_player, _casino_room)


func set_zone_active(active: bool) -> void:
	if active:
		ensure_built()
	elif not _built:
		visible = false
		set_process(false)
		set_physics_process(false)
		return
	if visible == active and is_processing() == active and is_physics_processing() == active:
		return
	visible = active
	set_process(active)
	set_physics_process(active)


func enter_from_ufo(p_player: Node3D) -> Vector3:
	if is_instance_valid(p_player):
		_player = p_player
	ensure_built()
	set_zone_active(true)
	_active_respawn_local = Vector3(0.0, 0.15, 11.5)
	_respawn_cooldown = 1.2
	var dest := ASTEROID_ORIGIN + _active_respawn_local
	_ensure_detail_patch(dest.x, dest.z, true)
	if is_instance_valid(p_player):
		p_player.global_position = dest
		if "velocity" in p_player:
			p_player.set("velocity", Vector3.ZERO)
		if "_sky_airborne" in p_player:
			p_player.set("_sky_airborne", false)
		if "_on_comet_airborne" in p_player:
			p_player.set("_on_comet_airborne", false)
		if "_standing_cloud_idx" in p_player:
			p_player.set("_standing_cloud_idx", -1)
		if p_player.has_method("reset_physics_interpolation"):
			p_player.call("reset_physics_interpolation")
		if p_player.has_method("set_view_angles"):
			p_player.call("set_view_angles", 0.0, 0.22)
	return dest


func _exit_tree() -> void:
	var cfg := get_node_or_null("/root/ConfigManager")
	if cfg:
		var cb := Callable(self, "_refresh_language_texts")
		if cfg.has_signal("language_changed") and cfg.is_connected("language_changed", cb):
			cfg.disconnect("language_changed", cb)


func _reg_lang_entry(node: Node, key: String, is_label: bool = false, raw_title: String = "") -> void:
	_lang_entries.append({"node": node, "key": key, "is_label": is_label, "raw_title": raw_title})


func _refresh_language_texts() -> void:
	for entry: Dictionary in _lang_entries:
		var nd: Node = entry.get("node") as Node
		if not is_instance_valid(nd):
			continue
		var key := str(entry["key"])
		var txt := ConfigManager.t(key, str(entry.get("raw_title", key)))
		if bool(entry.get("is_label", false)) and nd is Label3D:
			(nd as Label3D).text = txt
		else:
			nd.set_meta("interact_title", txt)
	for gs: Dictionary in _game_stations:
		var lbl := gs.get("label") as Label3D
		var col := gs.get("collider") as StaticBody3D
		var gid := str(gs["id"])
		var raw := str(gs["raw_title"])
		var loc := ConfigManager.t("g_" + gid, raw)
		gs["title"] = loc
		if is_instance_valid(lbl):
			lbl.text = loc
		if is_instance_valid(col):
			col.set_meta("interact_title", loc)


func build_asteroid(p_player: Node3D, p_casino: CasinoRoom) -> void:
	if _built:
		if p_player != null:
			_player = p_player
		if p_casino != null:
			_casino_room = p_casino
		return
	_built = true
	position = ASTEROID_ORIGIN
	_player = p_player
	_casino_room = p_casino

	_init_topography_data()
	_build_materials()
	_build_space_dome_and_lights()
	_build_detail_patch_rig()
	_build_macro_terrain()
	_build_climbing_hills_and_gorges()
	_build_tunnels_and_bridges()
	_build_landing_pad_and_return_ufo()
	_build_trail_beacons_and_summit()
	_build_42_oval_wall_games()
	_ensure_detail_patch(ASTEROID_ORIGIN.x, ASTEROID_ORIGIN.z, true)

	if not ConfigManager.language_changed.is_connected(_refresh_language_texts):
		ConfigManager.language_changed.connect(_refresh_language_texts)
	visible = false
	set_process(false)
	set_physics_process(false)


func _init_topography_data() -> void:
	_noise_rock = FastNoiseLite.new()
	_noise_rock.seed = 773129
	_noise_rock.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_rock.frequency = 0.0022
	_noise_rock.fractal_octaves = 3

	_noise_ridge = FastNoiseLite.new()
	_noise_ridge.seed = 319421
	_noise_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_ridge.frequency = 0.00052
	_noise_ridge.fractal_octaves = 3

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261205

	# 1. Eight abyssal Chasms/Canyons slicing mountain flanks & outer plains (clear of Arrival r<320m & Summit)
	var raw_chasms: Array[Dictionary] = [
		{"a": Vector2(-820.0, -640.0), "b": Vector2(640.0, -780.0), "w": 58.0, "d": -275.0},
		{"a": Vector2(480.0, -1520.0), "b": Vector2(1850.0, -1040.0), "w": 68.0, "d": -280.0},
		{"a": Vector2(-1950.0, -1900.0), "b": Vector2(-560.0, -2450.0), "w": 72.0, "d": -285.0},
		{"a": Vector2(-420.0, -3420.0), "b": Vector2(1420.0, -3180.0), "w": 68.0, "d": -285.0},
		{"a": Vector2(-1800.0, 950.0), "b": Vector2(-720.0, 1750.0), "w": 84.0, "d": -280.0},
		{"a": Vector2(2200.0, -3500.0), "b": Vector2(4700.0, -1200.0), "w": 90.0, "d": -290.0},
		{"a": Vector2(-4800.0, -2500.0), "b": Vector2(-2400.0, -4900.0), "w": 86.0, "d": -285.0},
		{"a": Vector2(-2900.0, 3200.0), "b": Vector2(2900.0, 4600.0), "w": 94.0, "d": -290.0},
	]
	_chasms.clear()
	for ch: Dictionary in raw_chasms:
		var a := ch["a"] as Vector2
		var b := ch["b"] as Vector2
		var pad := float(ch["w"]) * 1.65
		ch["min_x"] = minf(a.x, b.x) - pad
		ch["max_x"] = maxf(a.x, b.x) + pad
		ch["min_z"] = minf(a.y, b.y) - pad
		ch["max_z"] = maxf(a.y, b.y) + pad
		_chasms.append(ch)

	# 2. Twenty-six impact Craters scattered across outer basin, mountain flanks & 10 km plains
	_craters.clear()
	for ci: int in range(26):
		var frac := float(ci + 1) / 27.0
		var cr_r := lerpf(420.0, 8800.0, pow(frac, 1.32))
		var cr_ang := float(ci) * 2.399963 + rng.randf_range(-0.18, 0.18)
		var cp := Vector2(cos(cr_ang), sin(cr_ang)) * cr_r
		if cp.length() < 380.0 or cp.distance_to(Vector2(SUMMIT_LOCAL.x, SUMMIT_LOCAL.z)) < 580.0:
			cp = -cp
		var rad := rng.randf_range(140.0, 420.0) if cr_r < 3200.0 else rng.randf_range(280.0, 760.0)
		var depth := rng.randf_range(28.0, 68.0)
		var rim := rng.randf_range(22.0, 56.0)
		var mr := rad * 1.5
		_craters.append({
			"pos": cp, "rad": rad, "depth": depth, "rim": rim, "mr2": mr * mr,
			"min_x": cp.x - mr, "max_x": cp.x + mr, "min_z": cp.y - mr, "max_z": cp.y + mr,
		})

	# 3. 6 Multi-Branching Underground Tunnel-Labyrinths (18 carved passages) climbing the 5 km Mountain
	_tunnels.clear()
	var add_labyrinth_hub := func(hub_c: Vector2, main_dir: Vector2, rot_seed: float) -> void:
		var fwd := main_dir.normalized()
		var side := Vector2(-fwd.y, fwd.x)
		_tunnels.append({"a": hub_c - fwd * 68.0, "b": hub_c + fwd * 68.0, "is_branch": false})
		var b1 := hub_c + side * (58.0 if int(rot_seed) % 2 == 0 else -58.0)
		_tunnels.append({"a": hub_c - side * 12.0, "b": b1, "is_branch": true})
		var b2_dir := (fwd * 0.45 - side * (0.89 if int(rot_seed) % 2 == 0 else -0.89)).normalized()
		_tunnels.append({"a": hub_c - b2_dir * 8.0, "b": hub_c + b2_dir * 46.0, "is_branch": true})

	var lab_centers: Array[Array] = [
		[Vector2(-240.0, -520.0), Vector2(-0.45, -0.89), 0.0],
		[Vector2(-920.0, -1480.0), Vector2(-0.30, -0.95), 1.0],
		[Vector2(-740.0, -2580.0), Vector2(0.45, -0.89), 2.0],
		[Vector2(560.0, -3150.0), Vector2(-0.15, -0.99), 3.0],
		[Vector2(420.0, -3880.0), Vector2(-0.55, -0.83), 4.0],
		[Vector2(-120.0, -4180.0), Vector2(0.42, -0.91), 5.0],
	]
	for lh: Array in lab_centers:
		add_labyrinth_hub.call(lh[0] as Vector2, lh[1] as Vector2, float(lh[2]))

	for t_i: int in range(_tunnels.size()):
		var td: Dictionary = _tunnels[t_i]
		var ta := td["a"] as Vector2
		var tb := td["b"] as Vector2
		var ya := _sample_base_mountain_plateau(ta.x, ta.y)
		var yb := _sample_base_mountain_plateau(tb.x, tb.y)
		td["ya"] = ya
		td["yb"] = yb
		td["y_mid"] = minf(ya, yb)
		td["ridge_h"] = maxf(ya, yb) + 42.0
		td["min_x"] = minf(ta.x, tb.x) - 30.0
		td["max_x"] = maxf(ta.x, tb.x) + 30.0
		td["min_z"] = minf(ta.y, tb.y) - 30.0
		td["max_z"] = maxf(ta.y, tb.y) + 30.0


static func _seg_dist_2d(p: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return Vector2(p.distance_to(a), 0.0)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	var proj := a + ab * t
	return Vector2(p.distance_to(proj), t)


func _edge_radius(dir: Vector2) -> float:
	var a := atan2(dir.y, dir.x)
	return ASTEROID_RADIUS * (0.97 + 0.025 * sin(a * 5.0 + 0.4) + 0.015 * cos(a * 9.0 - 1.2))


func _sample_base_mountain_plateau(lx: float, lz: float, craters_list: Array[Dictionary] = _craters) -> float:
	var p := Vector2(lx, lz)
	var r := p.length()
	var sum2 := Vector2(SUMMIT_LOCAL.x, SUMMIT_LOCAL.z)
	var d_sum := p.distance_to(sum2)

	# 1. Open Foothill Arrival (r=0..220m starts smoothly at ~0m -> NO barrel wall around player!)
	#    Primary colossal 5 km mountain massif begins rising naturally north of z < -200m up to +5000m Peak at (0, -4500)
	var peak_u := clampf(1.0 - d_sum / 4300.0, 0.0, 1.0)
	var h := pow(peak_u, 1.52) * SUMMIT_Y

	# Gradual navigable ascent ridge winding from Foothills -> Gorges/Labyrinths -> 5 km Peak
	for wi: int in range(_ridge_waypoints.size() - 1):
		var a := _ridge_waypoints[wi]
		var b := _ridge_waypoints[wi + 1]
		if lx < minf(a.x, b.x) - 440.0 or lx > maxf(a.x, b.x) + 440.0 or lz < minf(a.y, b.y) - 440.0 or lz > maxf(a.y, b.y) + 440.0:
			continue
		var seg := _seg_dist_2d(p, a, b)
		var sw := clampf(1.0 - seg.x / 420.0, 0.0, 1.0)
		if sw > 0.001:
			var sm_w := sw * sw * (3.0 - 2.0 * sw)
			var se := lerpf(_ridge_heights[wi], _ridge_heights[wi + 1], seg.y)
			h = maxf(h, se * sm_w)

	# 2. Secondary Distant Alpine Massifs (far outside Arrival foothills so center remains wide open)
	for sp_d: Array in _sec_peaks:
		var sp_p := sp_d[0] as Vector2
		var sp_r := float(sp_d[2])
		if absf(lx - sp_p.x) > sp_r * 2.4 or absf(lz - sp_p.y) > sp_r * 2.4:
			continue
		var ds := p.distance_to(sp_p)
		if ds < sp_r * 2.4:
			h = maxf(h, exp(-pow(ds / sp_r, 1.65)) * float(sp_d[1]))

	# Gentle rocky tectonic ridges outside open Arrival Basin (smooth fade-in r=220..950m)
	var ridge_fade := smoothstep(220.0, 950.0, r)
	if ridge_fade > 0.001:
		var n_mtn := maxf(0.0, _noise_ridge.get_noise_2d(lx, lz))
		var mtn_mask := smoothstep(0.10, 0.48, n_mtn) * ridge_fade
		h += pow(mtn_mask, 1.3) * 820.0 * clampf(1.0 - d_sum / 7200.0, 0.30, 1.0)

	var flat_arrival := 1.0 - smoothstep(68.0, 180.0, r)
	var sum_pad_t := 1.0 - smoothstep(40.0, 115.0, d_sum)
	var flat_zone := maxf(flat_arrival, sum_pad_t)

	var crag := _noise_rock.get_noise_2d(lx, lz) * 28.0
	h += crag * (1.0 - flat_zone)
	h *= (1.0 - flat_arrival)
	if sum_pad_t > 0.001:
		h = lerpf(h, SUMMIT_Y, sum_pad_t)
	h = clampf(h, -180.0, SUMMIT_Y)

	# 3. Impact Craters (AABB early-out keeps query blazing fast)
	for cr: Dictionary in craters_list:
		if lx < float(cr["min_x"]) or lx > float(cr["max_x"]) or lz < float(cr["min_z"]) or lz > float(cr["max_z"]):
			continue
		var cp: Vector2 = cr["pos"]
		var d2 := p.distance_squared_to(cp)
		if d2 < float(cr["mr2"]):
			var u := sqrt(d2) / float(cr["rad"])
			if u < 0.85:
				var bowl := 1.0 - smoothstep(0.25, 0.88, u)
				h -= bowl * float(cr["depth"]) * (1.0 - flat_zone)
			var rim_ring := exp(-pow((u - 0.98) / 0.16, 2.0))
			h += rim_ring * float(cr["rim"]) * (1.0 - flat_zone)
	return h


func sample_local_height(lx: float, lz: float) -> float:
	return _sample_local_height_with(lx, lz, _craters, _chasms, _tunnels)


func _sample_local_height_with(lx: float, lz: float, craters_list: Array[Dictionary], chasms_list: Array[Dictionary], tunnels_list: Array[Dictionary]) -> float:
	var p := Vector2(lx, lz)
	var r := p.length()
	var h := _sample_base_mountain_plateau(lx, lz, craters_list)

	var flat_arrival := 1.0 - smoothstep(110.0, 220.0, r)
	var d_sum := p.distance_to(Vector2(SUMMIT_LOCAL.x, SUMMIT_LOCAL.z))
	var protect := maxf(flat_arrival, 1.0 - smoothstep(65.0, 155.0, d_sum))
	for ch: Dictionary in chasms_list:
		if lx < float(ch["min_x"]) or lx > float(ch["max_x"]) or lz < float(ch["min_z"]) or lz > float(ch["max_z"]):
			continue
		var res := _seg_dist_2d(p, ch["a"] as Vector2, ch["b"] as Vector2)
		var d := res.x
		var w := float(ch["w"])
		if d < w * 1.45:
			var edge_n := _noise_rock.get_noise_2d(lx * 3.1, lz * 3.1) * 14.0
			var trench_w := clampf(1.0 - smoothstep(w * 0.32, w + edge_n * 0.4, d), 0.0, 1.0)
			h = lerpf(h, float(ch["d"]), trench_w * (1.0 - protect))

	for td: Dictionary in tunnels_list:
		if lx < float(td["min_x"]) or lx > float(td["max_x"]) or lz < float(td["min_z"]) or lz > float(td["max_z"]):
			continue
		var tres := _seg_dist_2d(p, td["a"] as Vector2, td["b"] as Vector2)
		var td_perp := tres.x
		var tt := tres.y
		var floor_y := lerpf(float(td["ya"]), float(td["yb"]), tt)
		if tt > 0.0 and tt < 1.0 and td_perp < 28.0:
			if td_perp < 8.4:
				var slot_w := 1.0 - smoothstep(5.4, 8.4, td_perp)
				h = lerpf(h, floor_y - 0.35, slot_w)
			elif tt > 0.08 and tt < 0.92:
				var mid_w := sin(clampf(tt, 0.0, 1.0) * PI)
				var wall_ridge := exp(-pow((td_perp - 14.0) / 8.5, 2.0)) * mid_w
				h = lerpf(h, float(td["ridge_h"]), wall_ridge * 0.72)

	if r > ASTEROID_RADIUS * 0.90:
		var dir := p / maxf(r, 1.0)
		var edge_r := _edge_radius(dir)
		var cliff_t := smoothstep(edge_r - 240.0, edge_r, r)
		if cliff_t > 0.0001:
			h = lerpf(h, -340.0, cliff_t)
	return h


func _color_for_local(lx: float, lz: float, h: float) -> Color:
	var c_flat := Color(0.42, 0.44, 0.50)
	var c_abyss := Color(0.14, 0.16, 0.22)
	var c_mid := Color(0.56, 0.58, 0.66)
	var c_peak := Color(0.80, 0.84, 0.92)
	var col := c_flat
	if h < -10.0:
		col = c_flat.lerp(c_abyss, clampf((-h - 10.0) / 180.0, 0.0, 1.0))
	elif h > 15.0:
		var t_mid := clampf((h - 15.0) / 2200.0, 0.0, 1.0)
		var t_top := clampf((h - 2200.0) / 2800.0, 0.0, 1.0)
		col = c_flat.lerp(c_mid, t_mid).lerp(c_peak, t_top)
	var v_n := clampf(_noise_rock.get_noise_2d(lx * 1.8, lz * 1.8) * 0.5 + 0.5, 0.0, 1.0)
	col = col.lerp(Color(0.32, 0.36, 0.44), v_n * 0.28)
	return col


func _make_asteroid_regolith_texture() -> ImageTexture:
	# Crisp silver-grey cosmic asteroid basalt & lunar regolith grain (never molten orange magma)
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	var n1 := FastNoiseLite.new(); n1.seed = 4192; n1.frequency = 0.075; n1.fractal_octaves = 4
	var n2 := FastNoiseLite.new(); n2.seed = 8317; n2.frequency = 0.22; n2.fractal_octaves = 2
	for y: int in range(256):
		for x: int in range(256):
			var a := n1.get_noise_2d(float(x), float(y))
			var b := n2.get_noise_2d(float(x), float(y))
			var pit := smoothstep(0.28, 0.48, a + b * 0.25) * 0.16
			var v := clampf(0.74 + a * 0.18 + b * 0.10 - pit, 0.46, 1.0)
			img.set_pixel(x, y, Color(v * 0.96, v * 0.98, v * 1.04, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _build_materials() -> void:
	_rock_tex = _make_asteroid_regolith_texture()

	_terrain_mat = StandardMaterial3D.new()
	_terrain_mat.albedo_texture = _rock_tex
	_terrain_mat.albedo_color = Color(0.92, 0.94, 1.0)
	_terrain_mat.vertex_color_use_as_albedo = true
	_terrain_mat.roughness = 0.88
	_terrain_mat.metallic = 0.06

	# Macro terrain uses an exact square cutout shader matching _detail_mesh_inst so distant mountain renders
	# cleanly while the active 360x360m collider patch NEVER overlaps with coarse macro triangles!
	var m_sh := Shader.new()
	m_sh.code = """
shader_type spatial;
render_mode cull_back;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec2 patch_center = vec2(0.0, 0.0);
uniform float cutout_half = 148.0;
varying vec2 local_xz;
varying vec4 v_col;
varying vec2 v_uv;

void vertex() {
	local_xz = VERTEX.xz;
	v_col = COLOR;
	v_uv = UV;
}

void fragment() {
	vec2 d = abs(local_xz - patch_center);
	if (max(d.x, d.y) < cutout_half) {
		discard;
	}
	vec3 tex_c = texture(rock_tex, v_uv).rgb;
	ALBEDO = tex_c * v_col.rgb * vec3(0.92, 0.94, 1.0);
	ROUGHNESS = 0.88;
	METALLIC = 0.06;
}
"""
	_macro_mat = ShaderMaterial.new()
	_macro_mat.shader = m_sh
	_macro_mat.set_shader_parameter("rock_tex", _rock_tex)
	_macro_mat.set_shader_parameter("cutout_half", MACRO_CUTOUT_HALF)

	_frame_stone_mat = StandardMaterial3D.new()
	var st_tex := load("res://assets/textures/python3d/stone_brick.png") as Texture2D
	_frame_stone_mat.albedo_texture = st_tex if st_tex else _rock_tex
	_frame_stone_mat.albedo_color = Color(0.50, 0.53, 0.60)
	_frame_stone_mat.roughness = 0.78
	_frame_stone_mat.metallic = 0.14

	_frame_bronze_mat = StandardMaterial3D.new()
	_frame_bronze_mat.albedo_color = Color(0.84, 0.64, 0.32)
	_frame_bronze_mat.metallic = 0.74
	_frame_bronze_mat.roughness = 0.30
	_frame_bronze_mat.emission_enabled = true
	_frame_bronze_mat.emission = Color(0.48, 0.34, 0.14)
	_frame_bronze_mat.emission_energy_multiplier = 0.50

	_crystal_mat = StandardMaterial3D.new()
	_crystal_mat.albedo_color = Color(0.28, 0.92, 1.0)
	_crystal_mat.emission_enabled = true
	_crystal_mat.emission = Color(0.24, 0.88, 1.0)
	_crystal_mat.emission_energy_multiplier = 2.6
	_crystal_mat.roughness = 0.18


func _build_space_dome_and_lights() -> void:
	var sp := SphereMesh.new()
	sp.radius = 20000.0
	sp.height = 40000.0
	sp.radial_segments = 48
	sp.rings = 24
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_front, unshaded, fog_disabled;
varying vec3 dir_v;

float hash3(vec3 p) {
	p = fract(p * vec3(443.8975, 397.2973, 491.1871));
	p += dot(p, p.yxz + 19.19);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	dir_v = VERTEX;
}

void fragment() {
	vec3 d = normalize(dir_v);
	vec3 col = vec3(0.010, 0.014, 0.030);

	float band = exp(-pow(abs(d.y * 0.72 + d.x * 0.42 - 0.12) * 3.8, 2.0));
	float neb = 0.5 + 0.5 * sin(d.x * 4.5 + d.z * 3.7) * cos(d.y * 5.2 - d.x * 2.4);
	col += mix(vec3(0.03, 0.05, 0.12), vec3(0.09, 0.04, 0.14), neb) * band * 0.75;

	vec3 g1 = floor(d * 210.0);
	float h1 = hash3(g1);
	if (h1 > 0.992) {
		float s = pow((h1 - 0.992) / 0.008, 1.5);
		col += vec3(0.88, 0.94, 1.0) * (0.65 + s * 1.15);
	}
	vec3 g2 = floor(d * 115.0 + 17.3);
	float h2 = hash3(g2);
	if (h2 > 0.995) {
		col += mix(vec3(0.70, 0.85, 1.0), vec3(1.0, 0.84, 0.62), fract(h2 * 91.7)) * 1.45;
	}

	float sun_dot = max(dot(d, normalize(vec3(-0.52, 0.48, -0.70))), 0.0);
	col += vec3(1.0, 0.88, 0.68) * (pow(sun_dot, 220.0) * 1.4 + pow(sun_dot, 18.0) * 0.16);
	float pl_dot = dot(d, normalize(vec3(0.46, 0.28, 0.84)));
	if (pl_dot > 0.9978) {
		col = mix(col, vec3(0.22, 0.58, 0.96), smoothstep(0.9978, 0.9985, pl_dot));
	}
	ALBEDO = col;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	sp.material = smat
	_space_dome = MeshInstance3D.new()
	_space_dome.name = "AsteroidSpaceDome"
	_space_dome.mesh = sp
	_space_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_space_dome)

	var sun_l := DirectionalLight3D.new()
	sun_l.name = "AsteroidSunLight"
	sun_l.rotation_degrees = Vector3(-34.0, -142.0, 0.0)
	sun_l.light_color = Color(1.0, 0.96, 0.92)
	sun_l.light_energy = 1.75
	sun_l.shadow_enabled = false
	add_child(sun_l)

	var rim_l := DirectionalLight3D.new()
	rim_l.name = "AsteroidCosmicFill"
	rim_l.rotation_degrees = Vector3(28.0, 48.0, 0.0)
	rim_l.light_color = Color(0.46, 0.62, 0.96)
	rim_l.light_energy = 0.70
	rim_l.shadow_enabled = false
	add_child(rim_l)


func _build_macro_terrain() -> void:
	const ANG_SEGS := 144
	const RAD_RINGS := 104
	const MACRO_OFFSET_Y := -0.35

	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(RAD_RINGS * ANG_SEGS)
	cols.resize(RAD_RINGS * ANG_SEGS)
	uvs.resize(RAD_RINGS * ANG_SEGS)

	for ri: int in range(RAD_RINGS):
		var u := float(ri) / float(RAD_RINGS - 1)
		var r_frac := pow(u, 1.48)
		for ai: int in range(ANG_SEGS):
			var ang := float(ai) / float(ANG_SEGS) * TAU
			var dir := Vector2(cos(ang), sin(ang))
			var r := lerpf(4.0, _edge_radius(dir) + 60.0, r_frac)
			var lp := dir * r
			var h := sample_local_height(lp.x, lp.y) + MACRO_OFFSET_Y
			var idx := ri * ANG_SEGS + ai
			verts[idx] = Vector3(lp.x, h, lp.y)
			cols[idx] = _color_for_local(lp.x, lp.y, h)
			uvs[idx] = Vector2(lp.x * 0.09, lp.y * 0.09)

	var indices := PackedInt32Array()
	indices.resize((RAD_RINGS - 1) * ANG_SEGS * 6)
	var ptr := 0
	for ri: int in range(RAD_RINGS - 1):
		var row0 := ri * ANG_SEGS
		var row1 := (ri + 1) * ANG_SEGS
		for ai: int in range(ANG_SEGS):
			var an := (ai + 1) % ANG_SEGS
			var i00 := row0 + ai
			var i01 := row1 + ai
			var i10 := row0 + an
			var i11 := row1 + an
			indices[ptr] = i00; indices[ptr + 1] = i01; indices[ptr + 2] = i10
			indices[ptr + 3] = i01; indices[ptr + 4] = i11; indices[ptr + 5] = i10
			ptr += 6

	var norms := PackedVector3Array()
	norms.resize(verts.size())
	norms.fill(Vector3.UP)
	for ri: int in range(1, RAD_RINGS - 1):
		for ai: int in range(ANG_SEGS):
			var a_prev := (ai - 1 + ANG_SEGS) % ANG_SEGS
			var a_next := (ai + 1) % ANG_SEGS
			var vr := verts[(ri + 1) * ANG_SEGS + ai] - verts[(ri - 1) * ANG_SEGS + ai]
			var vt := verts[ri * ANG_SEGS + a_next] - verts[ri * ANG_SEGS + a_prev]
			var n := vt.cross(vr)
			norms[ri * ANG_SEGS + ai] = (n.normalized() if n.length_squared() > 0.0001 else Vector3.UP)

	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, _macro_mat)

	_macro_mesh_inst = MeshInstance3D.new()
	_macro_mesh_inst.name = "AsteroidMacroMesh"
	_macro_mesh_inst.mesh = mesh
	_macro_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_macro_mesh_inst)


func _build_detail_patch_rig() -> void:
	_detail_mesh_inst = MeshInstance3D.new()
	_detail_mesh_inst.name = "AsteroidDetailPatchMesh"
	_detail_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_detail_mesh_inst)

	_detail_body = StaticBody3D.new()
	_detail_body.name = "AsteroidDetailCollider"
	_detail_body.collision_layer = 1
	_detail_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	_detail_shape = ConcavePolygonShape3D.new()
	cs.shape = _detail_shape
	_detail_body.add_child(cs)
	add_child(_detail_body)


func _ensure_detail_patch(world_x: float, world_z: float, force: bool = false) -> void:
	var lx := world_x - ASTEROID_ORIGIN.x
	var lz := world_z - ASTEROID_ORIGIN.z
	var snap_x := roundf(lx / 32.0) * 32.0
	var snap_z := roundf(lz / 32.0) * 32.0
	var cand := Vector2(snap_x, snap_z)
	if not force and absf(cand.x - _patch_center.x) <= 32.0 and absf(cand.y - _patch_center.y) <= 32.0:
		return
	_patch_center = cand
	if _macro_mat:
		_macro_mat.set_shader_parameter("patch_center", _patch_center)

	var quads := DETAIL_HALF_QUADS * 2
	var gw := quads + 1
	var v_cnt := gw * gw
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var hgrid := PackedFloat32Array()
	verts.resize(v_cnt)
	norms.resize(v_cnt)
	cols.resize(v_cnt)
	uvs.resize(v_cnt)
	hgrid.resize(v_cnt)

	var x0 := snap_x - float(DETAIL_HALF_QUADS) * DETAIL_STEP
	var z0 := snap_z - float(DETAIL_HALF_QUADS) * DETAIL_STEP
	var x1 := x0 + float(quads) * DETAIL_STEP
	var z1 := z0 + float(quads) * DETAIL_STEP
	var patch_craters: Array[Dictionary] = []
	for cr: Dictionary in _craters:
		if float(cr["max_x"]) >= x0 and float(cr["min_x"]) <= x1 and float(cr["max_z"]) >= z0 and float(cr["min_z"]) <= z1:
			patch_craters.append(cr)
	var patch_chasms: Array[Dictionary] = []
	for ch: Dictionary in _chasms:
		if float(ch["max_x"]) >= x0 and float(ch["min_x"]) <= x1 and float(ch["max_z"]) >= z0 and float(ch["min_z"]) <= z1:
			patch_chasms.append(ch)
	var patch_tunnels: Array[Dictionary] = []
	for td: Dictionary in _tunnels:
		if float(td["max_x"]) >= x0 and float(td["min_x"]) <= x1 and float(td["max_z"]) >= z0 and float(td["min_z"]) <= z1:
			patch_tunnels.append(td)

	for iz: int in range(gw):
		var pz := z0 + float(iz) * DETAIL_STEP
		for ix: int in range(gw):
			var px := x0 + float(ix) * DETAIL_STEP
			var idx := iz * gw + ix
			var h := _sample_local_height_with(px, pz, patch_craters, patch_chasms, patch_tunnels)
			hgrid[idx] = h
			verts[idx] = Vector3(px, h, pz)
			cols[idx] = _color_for_local(px, pz, h)
			uvs[idx] = Vector2(px * 0.09, pz * 0.09)

	for iz: int in range(gw):
		var iz0 := maxi(0, iz - 1)
		var iz1 := mini(quads, iz + 1)
		var dz := float(iz1 - iz0) * DETAIL_STEP
		for ix: int in range(gw):
			var ix0 := maxi(0, ix - 1)
			var ix1 := mini(quads, ix + 1)
			var dx := float(ix1 - ix0) * DETAIL_STEP
			var hx := hgrid[iz * gw + ix1] - hgrid[iz * gw + ix0]
			var hz := hgrid[iz1 * gw + ix] - hgrid[iz0 * gw + ix]
			norms[iz * gw + ix] = Vector3(-hx / maxf(dx, 0.1), 1.0, -hz / maxf(dz, 0.1)).normalized()

	var indices := PackedInt32Array()
	var faces := PackedVector3Array()
	indices.resize(quads * quads * 6)
	faces.resize(quads * quads * 6)
	var ip := 0
	for iz: int in range(quads):
		var row0 := iz * gw
		var row1 := (iz + 1) * gw
		for ix: int in range(quads):
			var a := row0 + ix
			var b := row0 + ix + 1
			var c := row1 + ix
			var d := row1 + ix + 1
			indices[ip] = a; indices[ip + 1] = b; indices[ip + 2] = c
			indices[ip + 3] = b; indices[ip + 4] = d; indices[ip + 5] = c
			faces[ip] = verts[a]; faces[ip + 1] = verts[b]; faces[ip + 2] = verts[c]
			faces[ip + 3] = verts[b]; faces[ip + 4] = verts[d]; faces[ip + 5] = verts[c]
			ip += 6

	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = indices
	var d_mesh := ArrayMesh.new()
	d_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	d_mesh.surface_set_material(0, _terrain_mat)
	_detail_mesh_inst.mesh = d_mesh
	_detail_shape.set_faces(faces)


func _build_climbing_hills_and_gorges() -> void:
	# Generate 86+ stepped hilltop crag platforms right from Arrival Foothills (0m) all the way up to +5000m Peak,
	# plus 6 towering narrow squeeze canyon Gorges visible straight ahead from landing.
	_climbing_hills.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 992026

	var hill_body := StaticBody3D.new()
	hill_body.name = "AsteroidClimbingHillsCollider"
	hill_body.collision_layer = 1
	hill_body.collision_mask = 0
	add_child(hill_body)

	var st_hills := SurfaceTool.new()
	st_hills.begin(Mesh.PRIMITIVE_TRIANGLES)

	var add_crag_hill := func(center: Vector3, top_rad: float, bot_rad: float, height_skirt: float, seed_v: int) -> void:
		var r2 := RandomNumberGenerator.new()
		r2.seed = seed_v
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = top_rad * 0.96
		cyl.height = 1.8
		cs.shape = cyl
		cs.position = center - Vector3(0.0, 0.9, 0.0)
		hill_body.add_child(cs)

		const SIDES := 9
		var top_r: Array[Vector3] = []
		var bot_r: Array[Vector3] = []
		for si: int in range(SIDES):
			var a := float(si) * TAU / float(SIDES) + r2.randf_range(-0.1, 0.1)
			var tr := top_rad * r2.randf_range(0.88, 1.12)
			var br := bot_rad * r2.randf_range(0.85, 1.18)
			top_r.append(center + Vector3(cos(a) * tr, 0.0, sin(a) * tr))
			bot_r.append(center + Vector3(cos(a) * br, -height_skirt, sin(a) * br))

		var col_t := _color_for_local(center.x, center.z, center.y)
		var col_b := col_t.darkened(0.30)
		for si: int in range(SIDES):
			var s1 := (si + 1) % SIDES
			var a := top_r[si]; var b := top_r[s1]
			var c := bot_r[s1]; var d := bot_r[si]
			st_hills.set_color(col_t); st_hills.set_uv(Vector2(a.x * 0.12, a.z * 0.12)); st_hills.add_vertex(a)
			st_hills.set_color(col_t); st_hills.set_uv(Vector2(b.x * 0.12, b.z * 0.12)); st_hills.add_vertex(b)
			st_hills.set_color(col_b); st_hills.set_uv(Vector2(d.x * 0.12, d.z * 0.12)); st_hills.add_vertex(d)
			st_hills.set_color(col_t); st_hills.set_uv(Vector2(b.x * 0.12, b.z * 0.12)); st_hills.add_vertex(b)
			st_hills.set_color(col_b); st_hills.set_uv(Vector2(c.x * 0.12, c.z * 0.12)); st_hills.add_vertex(c)
			st_hills.set_color(col_b); st_hills.set_uv(Vector2(d.x * 0.12, d.z * 0.12)); st_hills.add_vertex(d)
			st_hills.set_color(col_t); st_hills.set_uv(Vector2(center.x * 0.12, center.z * 0.12)); st_hills.add_vertex(center)
			st_hills.set_color(col_t); st_hills.set_uv(Vector2(b.x * 0.12, b.z * 0.12)); st_hills.add_vertex(b)
			st_hills.set_color(col_t); st_hills.set_uv(Vector2(a.x * 0.12, a.z * 0.12)); st_hills.add_vertex(a)

	# Four jumpable hill-hopping parkour crag chains starting right in front of Arrival Pad (z = -38m!)
	var flights: Array[Array] = [
		[Vector2(0.0, -38.0), Vector2(-180.0, -280.0), 22],
		[Vector2(-520.0, -780.0), Vector2(-680.0, -940.0), 20],
		[Vector2(-780.0, -2450.0), Vector2(-500.0, -2680.0), 22],
		[Vector2(-120.0, -4340.0), Vector2(0.0, -4455.0), 24],
	]
	for fi: int in range(flights.size()):
		var fl: Array = flights[fi]
		var p_start := fl[0] as Vector2
		var p_end := fl[1] as Vector2
		var n_steps := int(fl[2])
		var y0 := sample_local_height(p_start.x, p_start.y)
		var y1 := sample_local_height(p_end.x, p_end.y)
		var dir2 := (p_end - p_start).normalized()
		var side2 := Vector2(-dir2.y, dir2.x)
		var prev_hy := y0
		for si: int in range(n_steps):
			var u := float(si + 1) / float(n_steps + 1)
			var zig := sin(float(si) * 1.10 + float(fi)) * 9.0
			var pos2 := p_start.lerp(p_end, u) + side2 * zig
			var target_y := lerpf(y0, y1, u) + 3.8
			var ground_y := sample_local_height(pos2.x, pos2.y)
			var hy := clampf(maxf(target_y, ground_y + 2.4), prev_hy - 6.8, prev_hy + 6.8)
			prev_hy = hy
			var tr := rng.randf_range(6.4, 9.6)
			var skirt := maxf(18.0, (hy - ground_y) + 14.0)
			var h_pos := Vector3(pos2.x, hy, pos2.y)
			add_crag_hill.call(h_pos, tr, tr * 1.65, skirt, 4100 + fi * 100 + si)
			_climbing_hills.append({"pos": h_pos, "rad": tr})

	# Six Towering Rock Squeeze Gorges (including first foothill canyon pass visible right ahead of Arrival!)
	var gorge_spots: Array[Array] = [
		[Vector2(-115.0, -220.0), Vector2(-0.52, -0.85)],
		[Vector2(-620.0, -880.0), Vector2(-0.42, -0.91)],
		[Vector2(-880.0, -2140.0), Vector2(0.25, -0.97)],
		[Vector2(180.0, -2960.0), Vector2(0.85, -0.52)],
		[Vector2(490.0, -3560.0), Vector2(-0.20, -0.98)],
		[Vector2(-65.0, -4340.0), Vector2(0.45, -0.89)],
	]
	for gi: int in range(gorge_spots.size()):
		var gc := gorge_spots[gi][0] as Vector2
		var gf := (gorge_spots[gi][1] as Vector2).normalized()
		var gs := Vector2(-gf.y, gf.x)
		for side_s: float in [-1.0, 1.0]:
			for row_i: int in range(3):
				var w_p := gc + gf * float(row_i - 1) * 18.0 + gs * (side_s * rng.randf_range(10.5, 14.5))
				var gy := sample_local_height(w_p.x, w_p.y)
				var top_y := gy + rng.randf_range(26.0, 48.0)
				add_crag_hill.call(Vector3(w_p.x, top_y, w_p.y), rng.randf_range(7.0, 10.5), rng.randf_range(12.0, 17.5), top_y - gy + 24.0, 7700 + gi * 20 + row_i * 2 + (1 if side_s > 0.0 else 0))

	st_hills.generate_normals()
	var hmesh := st_hills.commit()
	if hmesh and hmesh.get_surface_count() > 0:
		hmesh.surface_set_material(0, _terrain_mat)
	var hmi := MeshInstance3D.new()
	hmi.name = "AsteroidClimbingHillsMesh"
	hmi.mesh = hmesh
	hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(hmi)


func _build_tunnels_and_bridges() -> void:
	for ti: int in range(_tunnels.size()):
		var td: Dictionary = _tunnels[ti]
		var ta: Vector2 = td["a"]
		var tb: Vector2 = td["b"]
		var mid := (ta + tb) * 0.5
		var span := tb - ta
		var t_len := span.length()
		var yaw := atan2(span.x, span.y)
		var ya := float(td["ya"])
		var yb := float(td["yb"])
		var y_mid := (ya + yb) * 0.5
		var pitch := atan2(yb - ya, t_len)

		var t_root := Node3D.new()
		t_root.name = "AsteroidTunnel_%d" % ti
		t_root.position = Vector3(mid.x, y_mid, mid.y)
		t_root.rotation = Vector3(-pitch, yaw, 0.0)
		add_child(t_root)

		var half_w := 6.8
		var arch_h := 13.4
		var fl_sb := StaticBody3D.new(); fl_sb.collision_layer = 1; fl_sb.collision_mask = 0
		var fl_cs := CollisionShape3D.new(); var fl_b := BoxShape3D.new(); fl_b.size = Vector3(half_w * 2.0 + 1.2, 1.4, t_len + 6.0); fl_cs.shape = fl_b
		fl_sb.position = Vector3(0.0, -0.7, 0.0); fl_sb.add_child(fl_cs)
		var fl_m := MeshInstance3D.new(); var fbm := BoxMesh.new(); fbm.size = fl_b.size; fbm.material = _frame_stone_mat
		fl_m.mesh = fbm; fl_sb.add_child(fl_m); t_root.add_child(fl_sb)

		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		const Z_SEGS := 8
		const A_SEGS := 11
		var prev_in: Array[Vector3] = []
		var prev_out: Array[Vector3] = []
		for zi: int in range(Z_SEGS + 1):
			var z := lerpf(-t_len * 0.5, t_len * 0.5, float(zi) / float(Z_SEGS))
			var ring_in: Array[Vector3] = []
			var ring_out: Array[Vector3] = []
			for ai: int in range(A_SEGS):
				var theta := float(ai) / float(A_SEGS - 1) * PI
				var ix := cos(theta) * half_w
				var iy := sin(theta) * arch_h
				var bump := sin(float(zi) * 1.3 + float(ai) * 1.9) * 0.45
				ring_in.append(Vector3(ix, maxf(0.0, iy), z))
				ring_out.append(Vector3(cos(theta) * (half_w + 3.8 + bump), maxf(-1.2, sin(theta) * (arch_h + 4.4 + bump)), z))
			if zi > 0:
				for ai: int in range(A_SEGS - 1):
					var a := prev_in[ai]; var b := prev_in[ai + 1]; var c := ring_in[ai + 1]; var d := ring_in[ai]
					st.set_uv(Vector2(float(ai) * 0.4, float(zi) * 0.5)); st.set_color(Color(0.32, 0.34, 0.40)); st.add_vertex(a)
					st.set_uv(Vector2(float(ai) * 0.4, float(zi + 1) * 0.5)); st.set_color(Color(0.32, 0.34, 0.40)); st.add_vertex(d)
					st.set_uv(Vector2(float(ai + 1) * 0.4, float(zi) * 0.5)); st.set_color(Color(0.32, 0.34, 0.40)); st.add_vertex(b)
					st.set_uv(Vector2(float(ai + 1) * 0.4, float(zi) * 0.5)); st.set_color(Color(0.32, 0.34, 0.40)); st.add_vertex(b)
					st.set_uv(Vector2(float(ai) * 0.4, float(zi + 1) * 0.5)); st.set_color(Color(0.32, 0.34, 0.40)); st.add_vertex(d)
					st.set_uv(Vector2(float(ai + 1) * 0.4, float(zi + 1) * 0.5)); st.set_color(Color(0.32, 0.34, 0.40)); st.add_vertex(c)
					var oa := prev_out[ai]; var ob := prev_out[ai + 1]; var oc := ring_out[ai + 1]; var od := ring_out[ai]
					st.set_uv(Vector2(float(ai) * 0.4, float(zi) * 0.5)); st.set_color(Color(0.38, 0.40, 0.46)); st.add_vertex(oa)
					st.set_uv(Vector2(float(ai + 1) * 0.4, float(zi) * 0.5)); st.set_color(Color(0.38, 0.40, 0.46)); st.add_vertex(ob)
					st.set_uv(Vector2(float(ai) * 0.4, float(zi + 1) * 0.5)); st.set_color(Color(0.38, 0.40, 0.46)); st.add_vertex(od)
					st.set_uv(Vector2(float(ai + 1) * 0.4, float(zi) * 0.5)); st.set_color(Color(0.38, 0.40, 0.46)); st.add_vertex(ob)
					st.set_uv(Vector2(float(ai + 1) * 0.4, float(zi + 1) * 0.5)); st.set_color(Color(0.38, 0.40, 0.46)); st.add_vertex(oc)
					st.set_uv(Vector2(float(ai) * 0.4, float(zi + 1) * 0.5)); st.set_color(Color(0.38, 0.40, 0.46)); st.add_vertex(od)
			prev_in = ring_in
			prev_out = ring_out

		st.generate_normals()
		var tmesh := st.commit()
		if tmesh and tmesh.get_surface_count() > 0:
			tmesh.surface_set_material(0, _terrain_mat)
		var tmi := MeshInstance3D.new(); tmi.mesh = tmesh; tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t_root.add_child(tmi)

		if bool(td.get("is_branch", false)):
			var w_end := BoxShape3D.new(); w_end.size = Vector3(half_w * 2.0 + 3.0, arch_h + 1.0, 2.4)
			var wsb_end := StaticBody3D.new(); wsb_end.collision_layer = 1; wsb_end.collision_mask = 0
			var wcs_end := CollisionShape3D.new(); wcs_end.shape = w_end
			wsb_end.position = Vector3(0.0, (arch_h + 1.0) * 0.5, t_len * 0.5 - 1.2)
			wsb_end.add_child(wcs_end); t_root.add_child(wsb_end)
		for sx: float in [-half_w - 1.2, half_w + 1.2]:
			var wsb := StaticBody3D.new(); wsb.collision_layer = 1; wsb.collision_mask = 0
			var wcs := CollisionShape3D.new(); var wbox := BoxShape3D.new(); wbox.size = Vector3(2.4, arch_h + 1.0, t_len * 0.55 if not bool(td.get("is_branch", false)) else t_len)
			wcs.shape = wbox
			wsb.position = Vector3(sx, (arch_h + 1.0) * 0.5, (t_len * 0.22 if not bool(td.get("is_branch", false)) else 0.0))
			wsb.add_child(wcs); t_root.add_child(wsb)
		var rsb := StaticBody3D.new(); rsb.collision_layer = 1; rsb.collision_mask = 0
		var rcs := CollisionShape3D.new(); var rbox := BoxShape3D.new(); rbox.size = Vector3(half_w * 2.0 + 3.0, 2.2, t_len)
		rcs.shape = rbox; rsb.position = Vector3(0.0, arch_h + 1.1, 0.0); rsb.add_child(rcs); t_root.add_child(rsb)

		var crys_m := CylinderMesh.new(); crys_m.top_radius = 0.04; crys_m.bottom_radius = 0.24; crys_m.height = 1.65; crys_m.radial_segments = 6; crys_m.material = _crystal_mat
		for ci: int in range(6):
			var cz := lerpf(-t_len * 0.42, t_len * 0.42, float(ci) / 5.0)
			for side_s: float in [-1.0, 1.0]:
				var cm := MeshInstance3D.new(); cm.mesh = crys_m
				cm.position = Vector3(side_s * (half_w - 0.15), 2.8 + float(ci % 2) * 1.4, cz)
				cm.rotation = Vector3(0.25, 0.0, side_s * 0.55)
				t_root.add_child(cm)

		var t_lamp := OmniLight3D.new()
		t_lamp.position = Vector3(0.0, 7.5, 0.0)
		t_lamp.light_color = Color(0.38, 0.94, 1.0)
		t_lamp.light_energy = 1.65
		t_lamp.omni_range = 46.0
		t_lamp.shadow_enabled = false
		t_root.add_child(t_lamp)

		td["root"] = t_root
		td["half_w"] = half_w
		td["len"] = t_len

	# 2. Solid Basalt Span Bridges crossing primary chasm trenches along the mountain climb
	var bridge_defs: Array[Array] = [
		[Vector2(-240.0, -560.0), Vector2(-150.0, -680.0), 6.2],
		[Vector2(-1020.0, -1820.0), Vector2(-880.0, -2300.0), 6.4],
		[Vector2(-320.0, -3140.0), Vector2(380.0, -3340.0), 6.4],
		[Vector2(820.0, -1240.0), Vector2(1150.0, -1120.0), 6.2],
	]
	for bi: int in range(bridge_defs.size()):
		var b_def: Array = bridge_defs[bi]
		var ba := b_def[0] as Vector2
		var bb := b_def[1] as Vector2
		var bw := float(b_def[2])
		var ha := maxf(sample_local_height(ba.x, ba.y), 120.0)
		var hb := maxf(sample_local_height(bb.x, bb.y), 120.0)
		var p3a := Vector3(ba.x, ha + 0.5, ba.y)
		var p3b := Vector3(bb.x, hb + 0.5, bb.y)
		var bdv := p3b - p3a
		var blen := bdv.length()
		var bmid := (p3a + p3b) * 0.5
		var fwd := bdv / blen
		var right := fwd.cross(Vector3.UP).normalized()
		var up := right.cross(fwd).normalized()

		var b_node := StaticBody3D.new()
		b_node.name = "AsteroidChasmBridge_%d" % bi
		b_node.position = bmid
		b_node.basis = Basis(right, up, -fwd)
		b_node.collision_layer = 1; b_node.collision_mask = 0
		var b_cs := CollisionShape3D.new(); var b_box := BoxShape3D.new(); b_box.size = Vector3(bw, 0.9, blen + 10.0); b_cs.shape = b_box
		b_node.add_child(b_cs)
		var b_mi := MeshInstance3D.new(); var b_mesh := BoxMesh.new(); b_mesh.size = b_box.size; b_mesh.material = _frame_stone_mat
		b_mi.mesh = b_mesh; b_node.add_child(b_mi)
		add_child(b_node)


func _build_ufo_station(pad_name: String, ufo_col_name: String, local_pos: Vector3, interact_id: String, add_beam: bool) -> Node3D:
	var pad := Node3D.new()
	pad.name = pad_name
	pad.position = local_pos
	add_child(pad)

	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new(); dm.top_radius = 7.2; dm.bottom_radius = 7.8; dm.height = 0.28; dm.radial_segments = 24; dm.material = _frame_stone_mat
	disc.mesh = dm; disc.position = Vector3(0.0, 0.14, 0.0); pad.add_child(disc)

	var ring_m := TorusMesh.new(); ring_m.inner_radius = 6.7; ring_m.outer_radius = 7.1; ring_m.rings = 28; ring_m.ring_segments = 8; ring_m.material = _crystal_mat
	var ring_i := MeshInstance3D.new(); ring_i.mesh = ring_m; ring_i.position = Vector3(0.0, 0.28, 0.0); pad.add_child(ring_i)

	var pad_col := StaticBody3D.new(); pad_col.collision_layer = 1; pad_col.collision_mask = 0
	var p_cs := CollisionShape3D.new(); var p_cyl := CylinderShape3D.new(); p_cyl.radius = 7.4; p_cyl.height = 0.30; p_cs.shape = p_cyl
	pad_col.position = Vector3(0.0, 0.14, 0.0); pad_col.add_child(p_cs); pad.add_child(pad_col)

	var ufo_n := _create_flying_saucer_mesh(Vector3(0.0, 1.45, 0.0))
	pad.add_child(ufo_n)

	var ufo_hull_col := StaticBody3D.new()
	ufo_hull_col.name = ufo_col_name
	ufo_hull_col.position = ufo_n.position
	ufo_hull_col.collision_layer = 1; ufo_hull_col.collision_mask = 0
	var ah_cs := CollisionShape3D.new(); var ah_cyl := CylinderShape3D.new()
	ah_cyl.radius = 3.1; ah_cyl.height = 0.72; ah_cs.shape = ah_cyl
	ufo_hull_col.add_child(ah_cs)
	var ad_cs := CollisionShape3D.new(); var ad_cyl := CylinderShape3D.new()
	ad_cyl.radius = 1.35; ad_cyl.height = 0.62; ad_cs.shape = ad_cyl; ad_cs.position = Vector3(0.0, 0.52, 0.0)
	ufo_hull_col.add_child(ad_cs)
	pad.add_child(ufo_hull_col)

	if add_beam:
		var beam_m := CylinderMesh.new(); beam_m.top_radius = 0.14; beam_m.bottom_radius = 0.65; beam_m.height = 90.0; beam_m.material = _crystal_mat
		var beam_i := MeshInstance3D.new(); beam_i.mesh = beam_m; beam_i.position = Vector3(0.0, 45.0, 0.0); pad.add_child(beam_i)

	var lbl := Label3D.new()
	lbl.font = ConfigManager.get_ui_font()
	lbl.text = ConfigManager.t("ufo_asteroid_sign")
	lbl.position = Vector3(0.0, 3.85, 0.0)
	lbl.pixel_size = 0.0055
	lbl.font_size = 32
	lbl.modulate = Color(0.45, 0.98, 1.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_reg_lang_entry(lbl, "ufo_asteroid_sign", true)
	pad.add_child(lbl)

	var ub := StaticBody3D.new(); ub.collision_layer = 2; ub.collision_mask = 0; ub.position = Vector3(0.0, 1.8, 0.0)
	var ucs := CollisionShape3D.new(); var usp := SphereShape3D.new(); usp.radius = 4.2; ucs.shape = usp; ub.add_child(ucs)
	ub.set_meta("interact_id", interact_id)
	ub.set_meta("interact_title", ConfigManager.t("prop_asteroid_ufo_return"))
	_reg_lang_entry(ub, "prop_asteroid_ufo_return")
	pad.add_child(ub)
	return ufo_n


func _build_landing_pad_and_return_ufo() -> void:
	_ufo_root = _build_ufo_station("AsteroidArrivalPad", "AsteroidSaucerHullCol", ARRIVAL_LOCAL, "asteroid_ufo_return", false)
	_ufo_base_y = _ufo_root.position.y


static func _create_flying_saucer_mesh(offset: Vector3) -> Node3D:
	var root := Node3D.new()
	root.position = offset
	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Color(0.68, 0.74, 0.84)
	hull_mat.metallic = 0.86; hull_mat.roughness = 0.22
	var hull := MeshInstance3D.new()
	var hm := SphereMesh.new(); hm.radius = 3.2; hm.height = 1.15; hm.radial_segments = 24; hm.rings = 10; hm.material = hull_mat
	hull.mesh = hm; root.add_child(hull)

	var dome_mat := StandardMaterial3D.new()
	dome_mat.albedo_color = Color(0.24, 0.92, 1.0, 0.82)
	dome_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dome_mat.emission_enabled = true; dome_mat.emission = Color(0.18, 0.86, 1.0); dome_mat.emission_energy_multiplier = 2.1
	var dome := MeshInstance3D.new()
	var dm := SphereMesh.new(); dm.radius = 1.45; dm.height = 1.45; dm.radial_segments = 18; dm.rings = 8; dm.material = dome_mat
	dome.mesh = dm; dome.position = Vector3(0.0, 0.52, 0.0); root.add_child(dome)

	var orb_mat := StandardMaterial3D.new()
	orb_mat.albedo_color = Color(0.32, 1.0, 0.62)
	orb_mat.emission_enabled = true; orb_mat.emission = Color(0.28, 1.0, 0.58); orb_mat.emission_energy_multiplier = 3.2
	var om := SphereMesh.new(); om.radius = 0.20; om.height = 0.36; om.material = orb_mat
	for k: int in range(12):
		var a := float(k) * TAU / 12.0
		var m := MeshInstance3D.new(); m.mesh = om
		m.position = Vector3(cos(a) * 3.05, 0.0, sin(a) * 3.05)
		root.add_child(m)
	return root


func _build_trail_beacons_and_summit() -> void:
	_beacon_nodes.clear()
	_trail_points.clear()
	var beacon_xy: Array[Vector2] = [
		Vector2(-115.0, -220.0),
		Vector2(-240.0, -520.0),
		Vector2(-620.0, -880.0),
		Vector2(-920.0, -1480.0),
		Vector2(-880.0, -2140.0),
		Vector2(-740.0, -2580.0),
		Vector2(180.0, -2960.0),
		Vector2(560.0, -3150.0),
		Vector2(490.0, -3560.0),
		Vector2(420.0, -3880.0),
		Vector2(-120.0, -4180.0),
		Vector2(-45.0, -4410.0),
	]
	for bi: int in range(beacon_xy.size()):
		var bp2: Vector2 = beacon_xy[bi]
		var by := sample_local_height(bp2.x, bp2.y)
		var lp := Vector3(bp2.x, by, bp2.y)
		_trail_points.append(lp)

		var ped := Node3D.new(); ped.position = lp; add_child(ped)
		var cyl := MeshInstance3D.new(); var cm := CylinderMesh.new(); cm.top_radius = 0.38; cm.bottom_radius = 0.52; cm.height = 1.3; cm.material = _frame_stone_mat
		cyl.mesh = cm; cyl.position = Vector3(0.0, 0.65, 0.0); ped.add_child(cyl)
		var orb_mat := StandardMaterial3D.new(); orb_mat.albedo_color = Color(0.26, 0.78, 1.0); orb_mat.emission_enabled = true; orb_mat.emission = Color(0.22, 0.75, 1.0); orb_mat.emission_energy_multiplier = 2.4
		var orb := MeshInstance3D.new(); var om := SphereMesh.new(); om.radius = 0.36; om.height = 0.56; om.material = orb_mat
		orb.mesh = om; orb.position = Vector3(0.0, 1.68, 0.0); ped.add_child(orb)
		var col := StaticBody3D.new(); col.collision_layer = 2; col.collision_mask = 0; col.position = Vector3(0.0, 1.4, 0.0)
		var cs := CollisionShape3D.new(); var sp := SphereShape3D.new(); sp.radius = 1.4; cs.shape = sp; col.add_child(cs)
		col.set_meta("interact_id", "asteroid_beacon_%d" % bi)
		col.set_meta("interact_title", ConfigManager.t("prop_asteroid_beacon"))
		_reg_lang_entry(col, "prop_asteroid_beacon")
		ped.add_child(col)
		_beacon_nodes.append({"local_pos": lp, "orb_mat": orb_mat})

	var sy := sample_local_height(SUMMIT_LOCAL.x, SUMMIT_LOCAL.z)
	var sum_root := Node3D.new()
	sum_root.name = "AsteroidSummitSanctuary"
	sum_root.position = Vector3(SUMMIT_LOCAL.x, sy, SUMMIT_LOCAL.z)
	add_child(sum_root)

	var base := MeshInstance3D.new(); var bm := CylinderMesh.new(); bm.top_radius = 5.4; bm.bottom_radius = 6.4; bm.height = 0.6; bm.material = _frame_stone_mat
	base.mesh = bm; base.position = Vector3(0.0, 0.3, 0.0); sum_root.add_child(base)
	var spire_mat := StandardMaterial3D.new(); spire_mat.albedo_color = Color(1.0, 0.84, 0.24); spire_mat.emission_enabled = true; spire_mat.emission = Color(1.0, 0.78, 0.20); spire_mat.emission_energy_multiplier = 2.8
	var beam := MeshInstance3D.new(); var bm_beam := CylinderMesh.new(); bm_beam.top_radius = 0.14; bm_beam.bottom_radius = 0.58; bm_beam.height = 95.0; bm_beam.material = spire_mat
	beam.mesh = bm_beam; beam.position = Vector3(0.0, 47.5, 0.0); sum_root.add_child(beam)
	_summit_beacon_orb = MeshInstance3D.new(); var s_om := SphereMesh.new(); s_om.radius = 0.85; s_om.height = 1.25; s_om.material = spire_mat
	_summit_beacon_orb.mesh = s_om; _summit_beacon_orb.position = Vector3(0.0, 2.2, 0.0); sum_root.add_child(_summit_beacon_orb)

	var s_lbl := Label3D.new(); s_lbl.font = ConfigManager.get_ui_font()
	s_lbl.text = ConfigManager.t("prop_asteroid_summit")
	s_lbl.position = Vector3(0.0, 3.6, 0.0); s_lbl.pixel_size = 0.0055; s_lbl.font_size = 34; s_lbl.modulate = Color(1.0, 0.90, 0.38)
	s_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_reg_lang_entry(s_lbl, "prop_asteroid_summit", true)
	sum_root.add_child(s_lbl)

	var sc := StaticBody3D.new(); sc.collision_layer = 2; sc.collision_mask = 0; sc.position = Vector3(0.0, 1.8, 0.0)
	var sc_cs := CollisionShape3D.new(); var sc_sp := SphereShape3D.new(); sc_sp.radius = 2.6; sc_cs.shape = sc_sp; sc.add_child(sc_cs)
	sc.set_meta("interact_id", "asteroid_summit_claim")
	sc.set_meta("interact_title", ConfigManager.t("prop_asteroid_summit"))
	_reg_lang_entry(sc, "prop_asteroid_summit")
	sum_root.add_child(sc)

	var suf_pos := SUMMIT_LOCAL + Vector3(14.0, sy, -4.0)
	_summit_ufo_root = _build_ufo_station("AsteroidSummitUFO", "AsteroidSummitSaucerHullCol", suf_pos, "asteroid_summit_ufo_return", true)
	_summit_ufo_base_y = _summit_ufo_root.position.y


func _build_oval_frame_meshes() -> void:
	const SEGS := 40
	const RX := 1.44
	const RY := 1.02
	var st_f := SurfaceTool.new()
	st_f.begin(Mesh.PRIMITIVE_TRIANGLES)
	var eval_pt := func(ang: float, dr: float, dz: float) -> Vector3:
		var scallop := 1.0 + 0.068 * cos(ang * 8.0) + 0.032 * cos(ang * 4.0)
		return Vector3(cos(ang) * (RX * scallop + dr), sin(ang) * (RY * scallop + dr), dz)
	for i: int in range(SEGS):
		var a0 := float(i) / float(SEGS) * TAU
		var a1 := float(i + 1) / float(SEGS) * TAU
		var i0: Vector3 = eval_pt.call(a0, -0.10, 0.04)
		var i1: Vector3 = eval_pt.call(a1, -0.10, 0.04)
		var o0: Vector3 = eval_pt.call(a0, 0.22, 0.14)
		var o1: Vector3 = eval_pt.call(a1, 0.22, 0.14)
		var b0: Vector3 = eval_pt.call(a0, 0.26, -0.06)
		var b1: Vector3 = eval_pt.call(a1, 0.26, -0.06)
		st_f.add_vertex(i0); st_f.add_vertex(o0); st_f.add_vertex(i1)
		st_f.add_vertex(i1); st_f.add_vertex(o0); st_f.add_vertex(o1)
		st_f.add_vertex(o0); st_f.add_vertex(b0); st_f.add_vertex(o1)
		st_f.add_vertex(o1); st_f.add_vertex(b0); st_f.add_vertex(b1)
	st_f.generate_normals()
	_oval_frame_mesh = st_f.commit()
	if _oval_frame_mesh and _oval_frame_mesh.get_surface_count() > 0:
		_oval_frame_mesh.surface_set_material(0, _frame_bronze_mat)

	var st_d := SurfaceTool.new()
	st_d.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center_v := Vector3(0.0, 0.0, 0.02)
	for i: int in range(SEGS):
		var a0 := float(i) / float(SEGS) * TAU
		var a1 := float(i + 1) / float(SEGS) * TAU
		var p0: Vector3 = eval_pt.call(a0, -0.09, 0.02)
		var p1: Vector3 = eval_pt.call(a1, -0.09, 0.02)
		var uv0 := Vector2(0.5 + 0.5 * cos(a0), 0.5 - 0.5 * sin(a0))
		var uv1 := Vector2(0.5 + 0.5 * cos(a1), 0.5 - 0.5 * sin(a1))
		st_d.set_uv(Vector2(0.5, 0.5)); st_d.set_normal(Vector3.BACK); st_d.add_vertex(center_v)
		st_d.set_uv(uv1); st_d.set_normal(Vector3.BACK); st_d.add_vertex(p1)
		st_d.set_uv(uv0); st_d.set_normal(Vector3.BACK); st_d.add_vertex(p0)
	_oval_disc_mesh = st_d.commit()

	var st_c := SurfaceTool.new()
	st_c.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng_c := RandomNumberGenerator.new()
	rng_c.seed = 424205
	var n_rings := 4
	var n_sides := 10
	var z_vals: Array[float] = [0.06, -1.6, -5.2, -9.8]
	var rx_vals: Array[float] = [3.1, 4.4, 5.8, 7.2]
	var ry_vals: Array[float] = [2.6, 3.8, 5.2, 6.8]
	var rings_v: Array[Array] = []
	for ri: int in range(n_rings):
		var ring: Array[Vector3] = []
		var zv: float = z_vals[ri]
		for si: int in range(n_sides):
			var ang := float(si) * TAU / float(n_sides)
			var cr := 1.0 if ri == 0 else rng_c.randf_range(0.84, 1.24)
			ring.append(Vector3(cos(ang) * rx_vals[ri] * cr, sin(ang) * ry_vals[ri] * cr, zv))
		rings_v.append(ring)
	var c_front := Vector3(0.0, 0.0, 0.0)
	for si: int in range(n_sides):
		var s1 := (si + 1) % n_sides
		var p0: Vector3 = rings_v[0][si]; var p1: Vector3 = rings_v[0][s1]
		st_c.set_color(Color(0.42, 0.44, 0.50)); st_c.set_uv(Vector2(0.5, 0.5)); st_c.add_vertex(c_front)
		st_c.set_color(Color(0.42, 0.44, 0.50)); st_c.set_uv(Vector2(p0.x * 0.2, p0.y * 0.2)); st_c.add_vertex(p0)
		st_c.set_color(Color(0.42, 0.44, 0.50)); st_c.set_uv(Vector2(p1.x * 0.2, p1.y * 0.2)); st_c.add_vertex(p1)
	for ri: int in range(n_rings - 1):
		var col_f := Color(0.40, 0.42, 0.48).lerp(Color(0.28, 0.30, 0.36), float(ri) / float(n_rings - 1))
		for si: int in range(n_sides):
			var s1 := (si + 1) % n_sides
			var a: Vector3 = rings_v[ri][si]; var b: Vector3 = rings_v[ri][s1]
			var c: Vector3 = rings_v[ri + 1][s1]; var d: Vector3 = rings_v[ri + 1][si]
			st_c.set_color(col_f); st_c.set_uv(Vector2(a.x * 0.14, a.z * 0.14)); st_c.add_vertex(a)
			st_c.set_color(col_f); st_c.set_uv(Vector2(d.x * 0.14, d.z * 0.14)); st_c.add_vertex(d)
			st_c.set_color(col_f); st_c.set_uv(Vector2(b.x * 0.14, b.z * 0.14)); st_c.add_vertex(b)
			st_c.set_color(col_f); st_c.set_uv(Vector2(b.x * 0.14, b.z * 0.14)); st_c.add_vertex(b)
			st_c.set_color(col_f); st_c.set_uv(Vector2(d.x * 0.14, d.z * 0.14)); st_c.add_vertex(d)
			st_c.set_color(col_f); st_c.set_uv(Vector2(c.x * 0.14, c.z * 0.14)); st_c.add_vertex(c)
	st_c.generate_normals()
	_cliff_niche_mesh = st_c.commit()
	if _cliff_niche_mesh and _cliff_niche_mesh.get_surface_count() > 0:
		_cliff_niche_mesh.surface_set_material(0, _terrain_mat)


func _build_42_oval_wall_games() -> void:
	_game_stations.clear()
	_build_oval_frame_meshes()

	var specs := CasinoRoom.PAINTING_SPECS
	var total := specs.size()
	var tunnel_slots := {}
	for ti: int in range(mini(_tunnels.size(), total)):
		var s_idx := mini(total - 1, ti * 2 + 1)
		while tunnel_slots.has(s_idx):
			s_idx = (s_idx + 1) % total
		tunnel_slots[s_idx] = ti

	var cliff_anchors: Array[Vector2] = [
		Vector2(-52.0, -185.0), Vector2(56.0, -210.0), Vector2(-145.0, -340.0), Vector2(-410.0, -680.0),
		Vector2(-620.0, -880.0), Vector2(-880.0, -1220.0), Vector2(-940.0, -1720.0), Vector2(-880.0, -2140.0),
		Vector2(-580.0, -2700.0), Vector2(180.0, -2960.0), Vector2(420.0, -3250.0), Vector2(490.0, -3560.0),
		Vector2(290.0, -3980.0), Vector2(-80.0, -4320.0), Vector2(180.0, -640.0), Vector2(680.0, -1350.0),
		Vector2(1450.0, -1950.0), Vector2(-1550.0, -750.0), Vector2(-1680.0, -2420.0), Vector2(1950.0, -2750.0),
		Vector2(2850.0, -2050.0), Vector2(-2850.0, -2250.0), Vector2(1250.0, 1250.0), Vector2(-1350.0, 1180.0),
	]
	var cliff_k := 0
	var plaque_box := BoxMesh.new(); plaque_box.size = Vector3(2.2, 0.34, 0.14); plaque_box.material = _frame_bronze_mat

	for si: int in range(total):
		var spec: Dictionary = specs[si]
		var gid := str(spec["id"])
		var raw_title := str(spec["title"])
		var title := ConfigManager.t("g_" + gid, raw_title)

		var station := Node3D.new()
		station.name = "AsteroidOvalGame_%s" % gid
		var embed_in_tunnel := tunnel_slots.has(si)
		if embed_in_tunnel:
			var t_idx := int(tunnel_slots[si])
			var td: Dictionary = _tunnels[t_idx]
			var t_root := td["root"] as Node3D
			var side_s := -1.0 if (t_idx % 2 == 0) else 1.0
			station.position = Vector3(side_s * (float(td["half_w"]) - 0.12), 2.15, (float(t_idx % 3) - 1.0) * 14.0)
			station.rotation.y = -side_s * PI * 0.5
			t_root.add_child(station)
		else:
			var gp := cliff_anchors[cliff_k % cliff_anchors.size()]
			cliff_k += 1
			var hx := sample_local_height(gp.x + 12.0, gp.y) - sample_local_height(gp.x - 12.0, gp.y)
			var hz := sample_local_height(gp.x, gp.y + 12.0) - sample_local_height(gp.x, gp.y - 12.0)
			var downhill := Vector2(-hx, -hz)
			if downhill.length_squared() < 0.01:
				downhill = gp.normalized()
			else:
				downhill = downhill.normalized()
			var gy := sample_local_height(gp.x, gp.y)
			station.position = Vector3(gp.x, gy + 2.05, gp.y)
			station.rotation.y = atan2(downhill.x, downhill.y)
			add_child(station)

			var cliff_mi := MeshInstance3D.new()
			cliff_mi.name = "CliffInlayRock"
			cliff_mi.mesh = _cliff_niche_mesh
			cliff_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			station.add_child(cliff_mi)

			var rock_col := StaticBody3D.new(); rock_col.collision_layer = 1; rock_col.collision_mask = 0
			var wcs := CollisionShape3D.new(); var wb_sh := BoxShape3D.new(); wb_sh.size = Vector3(6.2, 5.2, 8.8); wcs.shape = wb_sh
			rock_col.position = Vector3(0.0, 0.0, -4.45); rock_col.add_child(wcs); station.add_child(rock_col)

		var frame_mi := MeshInstance3D.new()
		frame_mi.mesh = _oval_frame_mesh
		frame_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		station.add_child(frame_mi)

		var disc_mat := StandardMaterial3D.new()
		var vp_tex: Texture2D = null
		if is_instance_valid(_casino_room):
			var info := _casino_room.get_painting_by_id(gid)
			var vp := info.get("viewport") as SubViewport
			if is_instance_valid(vp):
				vp_tex = vp.get_texture()
		if vp_tex:
			disc_mat.albedo_texture = vp_tex
			disc_mat.emission_texture = vp_tex
		disc_mat.albedo_color = Color.WHITE
		disc_mat.emission_enabled = true
		disc_mat.emission = Color(0.85, 0.88, 1.0)
		disc_mat.emission_energy_multiplier = 0.55
		disc_mat.roughness = 0.35

		var disc_mi := MeshInstance3D.new()
		disc_mi.mesh = _oval_disc_mesh
		disc_mi.material_override = disc_mat
		disc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		station.add_child(disc_mi)

		var plq_mi := MeshInstance3D.new(); plq_mi.mesh = plaque_box; plq_mi.position = Vector3(0.0, -1.30, 0.09); station.add_child(plq_mi)
		var lbl := Label3D.new()
		lbl.font = ConfigManager.get_ui_font()
		lbl.text = title
		lbl.position = Vector3(0.0, -1.30, 0.18)
		lbl.pixel_size = 0.0046
		lbl.font_size = 34
		lbl.modulate = Color(1.0, 0.94, 0.72)
		lbl.outline_size = 4
		lbl.outline_modulate = Color(0.08, 0.05, 0.02)
		station.add_child(lbl)

		var trig := StaticBody3D.new()
		trig.collision_layer = 2; trig.collision_mask = 0
		var tcs := CollisionShape3D.new(); var tbox := BoxShape3D.new(); tbox.size = Vector3(3.1, 2.5, 0.75); tcs.shape = tbox
		trig.add_child(tcs)
		trig.set_meta("interact_id", "asteroid_game_" + gid)
		trig.set_meta("interact_title", title)
		station.add_child(trig)

		_game_stations.append({
			"id": gid,
			"raw_title": raw_title,
			"title": title,
			"node": station,
			"disc_mat": disc_mat,
			"label": lbl,
			"collider": trig,
			"in_tunnel": embed_in_tunnel,
			"cliff_embedded": true,
		})


func _is_inside_tunnel_bounds(lx: float, lz: float) -> bool:
	var p := Vector2(lx, lz)
	for td: Dictionary in _tunnels:
		if lx < float(td["min_x"]) or lx > float(td["max_x"]) or lz < float(td["min_z"]) or lz > float(td["max_z"]):
			continue
		var res := _seg_dist_2d(p, td["a"] as Vector2, td["b"] as Vector2)
		if res.x < 8.5 and res.y > -0.02 and res.y < 1.02:
			return true
	return false


func _physics_process(delta: float) -> void:
	if not visible:
		return
	_anim_t += delta
	_respawn_cooldown = maxf(0.0, _respawn_cooldown - delta)

	if not _ufo_hover_locked:
		if is_instance_valid(_ufo_root):
			_ufo_root.rotation.y = _anim_t * 0.65
			_ufo_root.position.y = _ufo_base_y + sin(_anim_t * 2.1) * 0.22
		if is_instance_valid(_summit_ufo_root):
			_summit_ufo_root.rotation.y = _anim_t * 0.72
			_summit_ufo_root.position.y = _summit_ufo_base_y + sin(_anim_t * 2.1 + 1.1) * 0.22
	if is_instance_valid(_summit_beacon_orb):
		_summit_beacon_orb.position.y = 2.2 + sin(_anim_t * 2.6) * 0.26

	if is_instance_valid(_player):
		var pp := _player.global_position
		if is_instance_valid(_space_dome):
			_space_dome.global_position = pp
		_ensure_detail_patch(pp.x, pp.z, false)
		# Anti-fall-through terrain clamp: prevent clipping under ground meshes outside tunnel mouths/abyss
		var lx := pp.x - ASTEROID_ORIGIN.x
		var lz := pp.z - ASTEROID_ORIGIN.z
		var ground_y := sample_local_height(lx, lz) + ASTEROID_ORIGIN.y
		if ground_y > ASTEROID_ORIGIN.y - 120.0 and pp.y < ground_y - 14.0 and not _is_inside_tunnel_bounds(lx, lz):
			_player.global_position = Vector3(pp.x, ground_y + 0.5, pp.z)
			if "velocity" in _player:
				_player.set("velocity", Vector3.ZERO)
			if _player.has_method("reset_physics_interpolation"):
				_player.call("reset_physics_interpolation")
		elif _respawn_cooldown <= 0.0 and pp.y <= ABYSS_DEATH_Y:
			_respawn_cooldown = 1.2
			var dest := ASTEROID_ORIGIN + _active_respawn_local
			_ensure_detail_patch(dest.x, dest.z, true)
			_player.global_position = dest
			if "velocity" in _player:
				_player.set("velocity", Vector3.ZERO)
			if _player.has_method("reset_physics_interpolation"):
				_player.call("reset_physics_interpolation")
			AudioSfx.play_pipe_warp()
			abyss_fall_respawned.emit()


func activate_prop(prop_id: String, _p_player: Node3D) -> Dictionary:
	ensure_built()
	if prop_id.begins_with("asteroid_beacon_"):
		var bi := int(prop_id.trim_prefix("asteroid_beacon_"))
		if bi >= 0 and bi < _beacon_nodes.size():
			var is_new := not _unlocked_beacons.has(bi)
			_unlocked_beacons[bi] = true
			var b: Dictionary = _beacon_nodes[bi]
			_active_respawn_local = (b["local_pos"] as Vector3) + Vector3(0.0, 0.25, 2.2)
			var om := b["orb_mat"] as StandardMaterial3D
			if om:
				om.albedo_color = Color(0.28, 1.0, 0.56)
				om.emission = Color(0.25, 1.0, 0.52)
				om.emission_energy_multiplier = 3.2
			var bonus := 120 if is_new else 0
			AudioSfx.play_checkpoint_chime()
			return {"kind": "beacon", "idx": bi, "bonus": bonus, "elev": int(round((b["local_pos"] as Vector3).y))}
	elif prop_id == "asteroid_summit_claim":
		var first_sum := not _summit_claimed
		_summit_claimed = true
		var sy := sample_local_height(SUMMIT_LOCAL.x, SUMMIT_LOCAL.z)
		_active_respawn_local = Vector3(SUMMIT_LOCAL.x, sy + 0.35, SUMMIT_LOCAL.z + 4.5)
		var bonus := 1000 if first_sum else 50
		AudioSfx.play_fanfare()
		summit_reached.emit(bonus)
		return {"kind": "summit", "first": first_sum, "bonus": bonus}
	return {}


func get_arrival_ufo_node() -> Node3D:
	return _ufo_root


func get_summit_ufo_node() -> Node3D:
	return _summit_ufo_root


func get_game_station(gid: String) -> Dictionary:
	for gs: Dictionary in _game_stations:
		if str(gs["id"]) == gid:
			return gs
	return {}


func get_game_stations_count() -> int:
	return _game_stations.size()


func get_tunnels_count() -> int:
	return _tunnels.size()


func get_hills_count() -> int:
	return _climbing_hills.size()


func get_craters_count() -> int:
	return _craters.size()


func get_chasms_count() -> int:
	return _chasms.size()


func reset_state() -> void:
	_summit_claimed = false
	_unlocked_beacons.clear()
	_active_respawn_local = Vector3(0.0, 0.15, 11.5)
	for b: Dictionary in _beacon_nodes:
		var om := b["orb_mat"] as StandardMaterial3D
		if om:
			om.albedo_color = Color(0.26, 0.78, 1.0)
			om.emission = Color(0.22, 0.75, 1.0)
			om.emission_energy_multiplier = 2.4


func get_save_state() -> Dictionary:
	var ub: Array[int] = []
	for k in _unlocked_beacons.keys():
		ub.append(int(k))
	ub.sort()
	return {
		"summit_claimed": _summit_claimed,
		"unlocked_beacons": ub,
		"respawn": [_active_respawn_local.x, _active_respawn_local.y, _active_respawn_local.z],
	}


func apply_save_state(st: Dictionary) -> void:
	reset_state()
	_summit_claimed = bool(st.get("summit_claimed", false))
	var ub: Variant = st.get("unlocked_beacons", [])
	if ub is Array:
		for v in (ub as Array):
			var bi := int(v)
			if bi >= 0 and bi < _beacon_nodes.size():
				_unlocked_beacons[bi] = true
				var om := _beacon_nodes[bi]["orb_mat"] as StandardMaterial3D
				if om:
					om.albedo_color = Color(0.28, 1.0, 0.56)
					om.emission = Color(0.25, 1.0, 0.52)
					om.emission_energy_multiplier = 3.2
	var rp: Variant = st.get("respawn", [])
	if rp is Array and (rp as Array).size() >= 3:
		_active_respawn_local = Vector3(float(rp[0]), float(rp[1]), float(rp[2]))
