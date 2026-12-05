extends Node3D

# 10 km Radius Cosmic Asteroid World (World Y ≈ 3200m .. 3650m):
# - Reached by boarding the Flying Saucer atop the highest sky comet
# - Flat regolith plateau pierced by towering chasms (-240m), 26 craters, rugged mountain ranges (+420m Summit),
#   and 8 carved crystal rock tunnels with bridge spans across abyssal rifts
# - All 42 casino games evenly distributed across the 10 km asteroid & tunnel walls, inlaid in figured oval stone/bronze frames

signal abyss_fall_respawned
signal summit_reached(bonus: int)

const ASTEROID_ORIGIN := Vector3(0.0, 3200.0, 0.0)
const ASTEROID_RADIUS := 10000.0
const ABYSS_DEATH_Y := 2960.0
const ARRIVAL_LOCAL := Vector3(0.0, 0.0, 0.0)
const SUMMIT_LOCAL := Vector3(1950.0, 0.0, -1750.0)
const DETAIL_HALF_QUADS := 40 # 80x80 quads = 320m x 320m around player
const DETAIL_STEP := 4.0

var _player: Node3D
var _casino_room: CasinoRoom
var _built: bool = false
var _anim_t: float = 0.0
var _respawn_cooldown: float = 0.0
var _active_respawn_local: Vector3 = Vector3(0.0, 0.15, 11.0)
var _summit_claimed: bool = false
var _unlocked_beacons: Dictionary = {}

var _noise_rock: FastNoiseLite
var _noise_ridge: FastNoiseLite
var _craters: Array[Dictionary] = []
var _chasms: Array[Dictionary] = []
var _tunnels: Array[Dictionary] = []
var _trail_points: Array[Vector3] = []
var _game_stations: Array[Dictionary] = []
var _beacon_nodes: Array[Dictionary] = []
var _lang_entries: Array[Dictionary] = []

var _terrain_mat: StandardMaterial3D
var _macro_mesh_inst: MeshInstance3D
var _detail_mesh_inst: MeshInstance3D
var _detail_body: StaticBody3D
var _detail_shape: ConcavePolygonShape3D
var _patch_center: Vector2 = Vector2(1e9, 1e9)

var _space_dome: MeshInstance3D
var _ufo_root: Node3D
var _summit_beacon_orb: MeshInstance3D
var _oval_frame_mesh: ArrayMesh
var _oval_disc_mesh: ArrayMesh
var _frame_bronze_mat: StandardMaterial3D
var _frame_stone_mat: StandardMaterial3D
var _crystal_mat: StandardMaterial3D
var _highlighted_game_id: String = ""


func is_built() -> bool:
	return _built


func prepare_lazy(p_player: Node3D, p_casino: CasinoRoom) -> void:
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
		if is_instance_valid(_player):
			_ensure_detail_patch(_player.global_position.x, _player.global_position.z, true)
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
	var dest := ASTEROID_ORIGIN + Vector3(0.0, 0.25, 11.5)
	_active_respawn_local = Vector3(0.0, 0.15, 11.5)
	_respawn_cooldown = 1.2
	_ensure_detail_patch(dest.x, dest.z, true)
	if is_instance_valid(p_player):
		p_player.global_position = dest
		if "velocity" in p_player:
			p_player.set("velocity", Vector3.ZERO)
		if "_sky_airborne" in p_player:
			p_player.set("_sky_airborne", false)
		if "_standing_cloud_idx" in p_player:
			p_player.set("_standing_cloud_idx", -1)
		if "_on_comet_airborne" in p_player:
			p_player.set("_on_comet_airborne", false)
		if p_player.has_method("set_view_angles"):
			p_player.call("set_view_angles", -0.72, 0.08)
		if p_player.has_method("reset_physics_interpolation"):
			p_player.call("reset_physics_interpolation")
	AudioSfx.play_pipe_warp()
	return dest


func _exit_tree() -> void:
	if ConfigManager.language_changed.is_connected(_refresh_language_texts):
		ConfigManager.language_changed.disconnect(_refresh_language_texts)
	_game_stations.clear()
	_beacon_nodes.clear()
	_lang_entries.clear()


func _reg_lang_entry(node: Node, key: String, is_label: bool = false, raw_title: String = "") -> void:
	_lang_entries.append({"node": node, "key": key, "is_label": is_label, "raw": raw_title})


func _refresh_language_texts() -> void:
	for e: Dictionary in _lang_entries:
		var n := e.get("node") as Node
		var k := str(e.get("key", ""))
		if not is_instance_valid(n) or k == "":
			continue
		var txt := ConfigManager.t(k, str(e.get("raw", k)))
		if bool(e.get("is_label", false)):
			(n as Label3D).text = txt
		else:
			n.set_meta("interact_title", txt)
	for gs: Dictionary in _game_stations:
		var gid := str(gs["id"])
		var title := ConfigManager.t("g_" + gid, str(gs["raw_title"]))
		gs["title"] = title
		var lbl := gs.get("label") as Label3D
		if is_instance_valid(lbl):
			lbl.text = title
		var col := gs.get("collider") as StaticBody3D
		if is_instance_valid(col):
			col.set_meta("interact_title", title)


func build_asteroid(p_player: Node3D, p_casino: CasinoRoom) -> void:
	if _built:
		return
	_built = true
	if p_player != null:
		_player = p_player
	if p_casino != null:
		_casino_room = p_casino

	position = ASTEROID_ORIGIN
	_init_topography_data()
	_build_materials()
	_build_space_dome_and_lights()
	_build_macro_terrain()
	_build_detail_patch_rig()
	_build_tunnels_and_bridges()
	_build_landing_pad_and_return_ufo()
	_build_trail_beacons_and_summit()
	_build_42_oval_wall_games()
	_ensure_detail_patch(ARRIVAL_LOCAL.x, ARRIVAL_LOCAL.z, true)

	if not ConfigManager.language_changed.is_connected(_refresh_language_texts):
		ConfigManager.language_changed.connect(_refresh_language_texts)
	visible = false
	set_process(false)
	set_physics_process(false)


func _init_topography_data() -> void:
	_noise_rock = FastNoiseLite.new()
	_noise_rock.seed = 773129
	_noise_rock.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_rock.frequency = 0.0024
	_noise_rock.fractal_octaves = 4

	_noise_ridge = FastNoiseLite.new()
	_noise_ridge.seed = 319421
	_noise_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise_ridge.frequency = 0.00055
	_noise_ridge.fractal_octaves = 3

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261205

	# 1. Six deep dramatic abyssal Chasms cutting across sectors (avoiding Arrival plaza r<210m & Summit crest)
	_chasms = [
		{"a": Vector2(-580.0, -420.0), "b": Vector2(460.0, -520.0), "w": 64.0, "d": -220.0},
		{"a": Vector2(420.0, 260.0), "b": Vector2(1650.0, 520.0), "w": 76.0, "d": -245.0},
		{"a": Vector2(-1800.0, -900.0), "b": Vector2(-720.0, 1450.0), "w": 84.0, "d": -255.0},
		{"a": Vector2(2100.0, -3400.0), "b": Vector2(4600.0, -950.0), "w": 92.0, "d": -265.0},
		{"a": Vector2(-4800.0, -2400.0), "b": Vector2(-2400.0, -4900.0), "w": 88.0, "d": -250.0},
		{"a": Vector2(-2800.0, 3200.0), "b": Vector2(2900.0, 4600.0), "w": 96.0, "d": -260.0},
	]

	# 2. Twenty-six impact Craters scattered from r = 340m out to r = 8900m
	_craters.clear()
	for ci: int in range(26):
		var frac := float(ci + 1) / 27.0
		var cr_r := lerpf(340.0, 8800.0, pow(frac, 1.35))
		var cr_ang := float(ci) * 2.399963 + rng.randf_range(-0.18, 0.18)
		var cp := Vector2(cos(cr_ang), sin(cr_ang)) * cr_r
		# Keep Arrival & Summit core flat/pure
		if cp.length() < 320.0 or cp.distance_to(Vector2(SUMMIT_LOCAL.x, SUMMIT_LOCAL.z)) < 580.0:
			cp = -cp
		var rad := rng.randf_range(135.0, 420.0) if cr_r < 3200.0 else rng.randf_range(280.0, 740.0)
		var depth := rng.randf_range(22.0, 58.0)
		var rim := rng.randf_range(16.0, 44.0)
		_craters.append({"pos": cp, "rad": rad, "depth": depth, "rim": rim})

	# 3. Eight Rock Tunnels piercing ridges & crater walls toward high ground & across the 10 km plateau
	_tunnels = [
		{"a": Vector2(180.0, -140.0), "b": Vector2(290.0, -245.0)},
		{"a": Vector2(620.0, -540.0), "b": Vector2(745.0, -660.0)},
		{"a": Vector2(1140.0, -1020.0), "b": Vector2(1265.0, -1140.0)},
		{"a": Vector2(-840.0, -320.0), "b": Vector2(-975.0, -355.0)},
		{"a": Vector2(-420.0, 1280.0), "b": Vector2(-380.0, 1410.0)},
		{"a": Vector2(2480.0, 1340.0), "b": Vector2(2610.0, 1410.0)},
		{"a": Vector2(-3650.0, -2900.0), "b": Vector2(-3790.0, -2960.0)},
		{"a": Vector2(4550.0, -3200.0), "b": Vector2(4690.0, -3240.0)},
	]
	for t_i: int in range(_tunnels.size()):
		var td: Dictionary = _tunnels[t_i]
		var ta: Vector2 = td["a"]
		var tb: Vector2 = td["b"]
		# Temporarily evaluate base elevation before tunnel carve so tunnel floor hugs natural slope
		var ya := _sample_base_mountain_plateau(ta.x, ta.y)
		var yb := _sample_base_mountain_plateau(tb.x, tb.y)
		var y_mid := minf(ya, yb)
		td["ya"] = ya
		td["yb"] = yb
		td["y_mid"] = y_mid
		td["ridge_h"] = maxf(ya, yb) + 42.0


static func _seg_dist_2d(p: Vector2, a: Vector2, b: Vector2) -> Array:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return [p.distance_to(a), 0.0]
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	var proj := a + ab * t
	return [p.distance_to(proj), t]


func _edge_radius(dir: Vector2) -> float:
	var a := atan2(dir.y, dir.x)
	return ASTEROID_RADIUS * (0.97 + 0.025 * sin(a * 5.0 + 0.4) + 0.015 * cos(a * 9.0 - 1.2))


func _sample_base_mountain_plateau(lx: float, lz: float) -> float:
	var p := Vector2(lx, lz)
	var r := p.length()
	var sum2 := Vector2(SUMMIT_LOCAL.x, SUMMIT_LOCAL.z)
	var d_sum := p.distance_to(sum2)

	# 1. Gradual grand Summit Mountain Massif climbing toward SUMMIT_LOCAL (+420m peak)
	var summit_massif := exp(-pow(d_sum / 1180.0, 1.8)) * 420.0
	var ridge_spine_res := _seg_dist_2d(p, Vector2(180.0, -140.0), sum2)
	var spine_w := clampf(1.0 - float(ridge_spine_res[0]) / 260.0, 0.0, 1.0)
	var spine_elev := smoothstep(0.0, 1.0, float(ridge_spine_res[1])) * 395.0 * (spine_w * spine_w * (3.0 - 2.0 * spine_w))
	var h := maxf(summit_massif, spine_elev)
	# Flat crest terrace right on top of the Summit so Observatory & Beacon sit cleanly
	var sum_pad_t := 1.0 - smoothstep(22.0, 72.0, d_sum)
	if sum_pad_t > 0.001:
		h = lerpf(h, 420.0, sum_pad_t)

	# 2. Broad secondary mountain ranges scattered across the 10 km plateau
	var n_mtn := maxf(0.0, _noise_ridge.get_noise_2d(lx, lz))
	var mtn_mask := smoothstep(0.08, 0.42, n_mtn) * smoothstep(320.0, 950.0, r)
	h += pow(mtn_mask, 1.35) * 235.0

	# 3. Micro crags & terraced basalt roughness (zero on Arrival Plaza & Summit Crest)
	var flat_arrival := 1.0 - smoothstep(70.0, 185.0, r)
	var flat_zone := maxf(flat_arrival, sum_pad_t)
	var crag := _noise_rock.get_noise_2d(lx, lz) * 14.0
	h += crag * (1.0 - flat_zone)
	h *= (1.0 - flat_arrival)

	# 4. Impact Craters (concave bowl + sharp ejecta rim)
	for cr: Dictionary in _craters:
		var cp: Vector2 = cr["pos"]
		var crad := float(cr["rad"])
		var d := p.distance_to(cp)
		if d < crad * 1.48:
			var u := d / crad
			if u < 0.85:
				var bowl := 1.0 - smoothstep(0.25, 0.88, u)
				h -= bowl * float(cr["depth"]) * (1.0 - flat_zone)
			var rim_ring := exp(-pow((u - 0.98) / 0.16, 2.0))
			h += rim_ring * float(cr["rim"]) * (1.0 - flat_zone)
	return h


func sample_local_height(lx: float, lz: float) -> float:
	var p := Vector2(lx, lz)
	var r := p.length()
	var h := _sample_base_mountain_plateau(lx, lz)

	# Towering Abyssal Chasms (-190..-265m vertical canyons)
	var flat_arrival := 1.0 - smoothstep(90.0, 175.0, r)
	var d_sum := p.distance_to(Vector2(SUMMIT_LOCAL.x, SUMMIT_LOCAL.z))
	var protect := maxf(flat_arrival, 1.0 - smoothstep(60.0, 140.0, d_sum))
	for ch: Dictionary in _chasms:
		var res := _seg_dist_2d(p, ch["a"] as Vector2, ch["b"] as Vector2)
		var d := float(res[0])
		var w := float(ch["w"])
		if d < w * 1.45:
			var edge_n := _noise_rock.get_noise_2d(lx * 3.1, lz * 3.1) * 14.0
			var trench_w := clampf(1.0 - smoothstep(w * 0.32, w + edge_n * 0.4, d), 0.0, 1.0)
			h = lerpf(h, float(ch["d"]), trench_w * (1.0 - protect))

	# Carved 3D Tunnel Corridors (open walkable slot inside mountain ridges)
	for td: Dictionary in _tunnels:
		var ta: Vector2 = td["a"]
		var tb: Vector2 = td["b"]
		var tres := _seg_dist_2d(p, ta, tb)
		var td_perp := float(tres[0])
		var tt := float(tres[1])
		var floor_y := lerpf(float(td["ya"]), float(td["yb"]), tt)
		if tt > 0.04 and tt < 0.96 and td_perp < 28.0:
			var mid_w := sin(clampf((tt - 0.04) / 0.92, 0.0, 1.0) * PI)
			if td_perp < 8.4:
				var slot_w := 1.0 - smoothstep(5.4, 8.4, td_perp)
				h = lerpf(h, floor_y - 0.35, slot_w)
			else:
				var wall_ridge := exp(-pow((td_perp - 14.0) / 8.5, 2.0)) * mid_w
				h = lerpf(h, float(td["ridge_h"]), wall_ridge * 0.72)

	# 10 km Asteroid Outer Rim Cliff Drop-off into Deep Space
	var dir := p / maxf(r, 1.0)
	var edge_r := _edge_radius(dir)
	var cliff_t := smoothstep(edge_r - 220.0, edge_r, r)
	if cliff_t > 0.0001:
		h = lerpf(h, -320.0, cliff_t)
	return h


func _color_for_local(lx: float, lz: float, h: float) -> Color:
	var c_flat := Color(0.32, 0.33, 0.38)
	var c_abyss := Color(0.10, 0.11, 0.16)
	var c_peak := Color(0.56, 0.54, 0.62)
	var col := c_flat
	if h < -10.0:
		col = c_flat.lerp(c_abyss, clampf((-h - 10.0) / 170.0, 0.0, 1.0))
	elif h > 15.0:
		col = c_flat.lerp(c_peak, clampf((h - 15.0) / 340.0, 0.0, 1.0))
	var v_n := clampf(_noise_rock.get_noise_2d(lx * 1.9, lz * 1.9) * 0.5 + 0.5, 0.0, 1.0)
	col = col.lerp(Color(0.26, 0.30, 0.36), v_n * 0.32)
	if Vector2(lx, lz).distance_to(Vector2(SUMMIT_LOCAL.x, SUMMIT_LOCAL.z)) < 55.0:
		col = col.lerp(Color(0.48, 0.52, 0.64), 0.35)
	return col


func _build_materials() -> void:
	_terrain_mat = StandardMaterial3D.new()
	_terrain_mat.albedo_color = Color.WHITE
	var alb := load("res://assets/textures/terrain/rock023_alb_ht.png") as Texture2D
	var nrm := load("res://assets/textures/terrain/rock023_nrm_rgh.png") as Texture2D
	if alb:
		_terrain_mat.albedo_texture = alb
	if nrm:
		_terrain_mat.normal_enabled = true
		_terrain_mat.normal_texture = nrm
		_terrain_mat.normal_scale = 1.05
	_terrain_mat.roughness = 0.88
	_terrain_mat.metallic = 0.06
	_terrain_mat.vertex_color_use_as_albedo = true

	_frame_bronze_mat = StandardMaterial3D.new()
	_frame_bronze_mat.albedo_color = Color(0.84, 0.66, 0.30)
	_frame_bronze_mat.metallic = 0.82
	_frame_bronze_mat.roughness = 0.28
	_frame_bronze_mat.emission_enabled = true
	_frame_bronze_mat.emission = Color(0.42, 0.30, 0.10)
	_frame_bronze_mat.emission_energy_multiplier = 0.45

	_frame_stone_mat = StandardMaterial3D.new()
	_frame_stone_mat.albedo_color = Color(0.24, 0.25, 0.30)
	_frame_stone_mat.roughness = 0.86
	_frame_stone_mat.metallic = 0.08
	if alb:
		_frame_stone_mat.albedo_texture = alb
	if nrm:
		_frame_stone_mat.normal_enabled = true
		_frame_stone_mat.normal_texture = nrm

	_crystal_mat = StandardMaterial3D.new()
	_crystal_mat.albedo_color = Color(0.26, 0.94, 0.86)
	_crystal_mat.emission_enabled = true
	_crystal_mat.emission = Color(0.20, 0.88, 0.98)
	_crystal_mat.emission_energy_multiplier = 2.4
	_crystal_mat.roughness = 0.22


func _build_space_dome_and_lights() -> void:
	var sp := SphereMesh.new()
	sp.radius = 13200.0
	sp.height = 26400.0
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

	// Subtle Milky Way / cosmic nebula ribbon
	float band = exp(-pow(abs(d.y * 0.72 + d.x * 0.42 - 0.12) * 3.8, 2.0));
	float neb = 0.5 + 0.5 * sin(d.x * 4.5 + d.z * 3.7) * cos(d.y * 5.2 - d.x * 2.4);
	col += mix(vec3(0.03, 0.05, 0.12), vec3(0.09, 0.04, 0.14), neb) * band * 0.75;

	// Crisp multi-scale stars across full celestial sphere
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

	// Distant cosmic sun flare & bluish Earth-like dwarf globe in upper sky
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
	sun_l.light_color = Color(1.0, 0.96, 0.90)
	sun_l.light_energy = 1.65
	sun_l.shadow_enabled = false
	add_child(sun_l)

	var rim_l := DirectionalLight3D.new()
	rim_l.name = "AsteroidCosmicFill"
	rim_l.rotation_degrees = Vector3(28.0, 48.0, 0.0)
	rim_l.light_color = Color(0.42, 0.58, 0.92)
	rim_l.light_energy = 0.62
	rim_l.shadow_enabled = false
	add_child(rim_l)


func _build_macro_terrain() -> void:
	const ANG_SEGS := 160
	const RAD_RINGS := 96
	const MACRO_OFFSET_Y := -0.45

	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(RAD_RINGS * ANG_SEGS)
	cols.resize(RAD_RINGS * ANG_SEGS)
	uvs.resize(RAD_RINGS * ANG_SEGS)

	for ri: int in range(RAD_RINGS):
		var u := float(ri) / float(RAD_RINGS - 1)
		var r_frac := pow(u, 1.55)
		for ai: int in range(ANG_SEGS):
			var ang := float(ai) / float(ANG_SEGS) * TAU
			var dir := Vector2(cos(ang), sin(ang))
			var r := lerpf(4.0, _edge_radius(dir) + 60.0, r_frac)
			var lp := dir * r
			var h := sample_local_height(lp.x, lp.y) + MACRO_OFFSET_Y
			var idx := ri * ANG_SEGS + ai
			verts[idx] = Vector3(lp.x, h, lp.y)
			cols[idx] = _color_for_local(lp.x, lp.y, h)
			uvs[idx] = Vector2(lp.x * 0.045, lp.y * 0.045)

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
	for ri: int in range(RAD_RINGS):
		for ai: int in range(ANG_SEGS):
			var idx := ri * ANG_SEGS + ai
			var v := verts[idx]
			var eps := 4.0
			var hx := sample_local_height(v.x + eps, v.z) - sample_local_height(v.x - eps, v.z)
			var hz := sample_local_height(v.x, v.z + eps) - sample_local_height(v.x, v.z - eps)
			norms[idx] = Vector3(-hx, eps * 2.0, -hz).normalized()

	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, _terrain_mat)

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
	if not force and cand.distance_squared_to(_patch_center) <= 44.0 * 44.0:
		return
	_patch_center = cand

	var quads := DETAIL_HALF_QUADS * 2
	var gw := quads + 1
	var v_cnt := gw * gw
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	verts.resize(v_cnt)
	norms.resize(v_cnt)
	cols.resize(v_cnt)
	uvs.resize(v_cnt)

	var x0 := snap_x - float(DETAIL_HALF_QUADS) * DETAIL_STEP
	var z0 := snap_z - float(DETAIL_HALF_QUADS) * DETAIL_STEP
	for iz: int in range(gw):
		var pz := z0 + float(iz) * DETAIL_STEP
		for ix: int in range(gw):
			var px := x0 + float(ix) * DETAIL_STEP
			var idx := iz * gw + ix
			var h := sample_local_height(px, pz)
			verts[idx] = Vector3(px, h, pz)
			cols[idx] = _color_for_local(px, pz, h)
			uvs[idx] = Vector2(px * 0.09, pz * 0.09)
			var hx := sample_local_height(px + 1.5, pz) - sample_local_height(px - 1.5, pz)
			var hz := sample_local_height(px, pz + 1.5) - sample_local_height(px, pz - 1.5)
			norms[idx] = Vector3(-hx, 3.0, -hz).normalized()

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


func _build_tunnels_and_bridges() -> void:
	# 1. Build 8 carved walkable Rock & Crystal Tunnels through mountain ridges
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
		# Floor slab (walkable solid Layer 1)
		var fl_sb := StaticBody3D.new(); fl_sb.collision_layer = 1; fl_sb.collision_mask = 0
		var fl_cs := CollisionShape3D.new(); var fl_b := BoxShape3D.new(); fl_b.size = Vector3(half_w * 2.0 + 1.2, 1.4, t_len + 6.0); fl_cs.shape = fl_b
		fl_sb.position = Vector3(0.0, -0.7, 0.0); fl_sb.add_child(fl_cs)
		var fl_m := MeshInstance3D.new(); var fbm := BoxMesh.new(); fbm.size = fl_b.size; fbm.material = _frame_stone_mat
		fl_m.mesh = fbm; fl_sb.add_child(fl_m); t_root.add_child(fl_sb)

		# Side basalt tunnel walls & vaulted rock roof arch (extruded cross-section rings along Z)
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
					# Inner vaulted ceiling/wall face (normals inward)
					var a := prev_in[ai]; var b := prev_in[ai + 1]; var c := ring_in[ai + 1]; var d := ring_in[ai]
					st.set_uv(Vector2(float(ai) * 0.4, float(zi) * 0.5)); st.set_color(Color(0.24, 0.25, 0.30)); st.add_vertex(a)
					st.set_uv(Vector2(float(ai) * 0.4, float(zi + 1) * 0.5)); st.set_color(Color(0.24, 0.25, 0.30)); st.add_vertex(d)
					st.set_uv(Vector2(float(ai + 1) * 0.4, float(zi) * 0.5)); st.set_color(Color(0.24, 0.25, 0.30)); st.add_vertex(b)
					st.set_uv(Vector2(float(ai + 1) * 0.4, float(zi) * 0.5)); st.set_color(Color(0.24, 0.25, 0.30)); st.add_vertex(b)
					st.set_uv(Vector2(float(ai) * 0.4, float(zi + 1) * 0.5)); st.set_color(Color(0.24, 0.25, 0.30)); st.add_vertex(d)
					st.set_uv(Vector2(float(ai + 1) * 0.4, float(zi + 1) * 0.5)); st.set_color(Color(0.24, 0.25, 0.30)); st.add_vertex(c)
					# Outer rock mountain roof shell
					var oa := prev_out[ai]; var ob := prev_out[ai + 1]; var oc := ring_out[ai + 1]; var od := ring_out[ai]
					st.set_uv(Vector2(float(ai) * 0.4, float(zi) * 0.5)); st.set_color(Color(0.30, 0.31, 0.36)); st.add_vertex(oa)
					st.set_uv(Vector2(float(ai + 1) * 0.4, float(zi) * 0.5)); st.set_color(Color(0.30, 0.31, 0.36)); st.add_vertex(ob)
					st.set_uv(Vector2(float(ai) * 0.4, float(zi + 1) * 0.5)); st.set_color(Color(0.30, 0.31, 0.36)); st.add_vertex(od)
					st.set_uv(Vector2(float(ai + 1) * 0.4, float(zi) * 0.5)); st.set_color(Color(0.30, 0.31, 0.36)); st.add_vertex(ob)
					st.set_uv(Vector2(float(ai + 1) * 0.4, float(zi + 1) * 0.5)); st.set_color(Color(0.30, 0.31, 0.36)); st.add_vertex(oc)
					st.set_uv(Vector2(float(ai) * 0.4, float(zi + 1) * 0.5)); st.set_color(Color(0.30, 0.31, 0.36)); st.add_vertex(od)
			prev_in = ring_in
			prev_out = ring_out

		st.generate_normals()
		var tmesh := st.commit()
		if tmesh and tmesh.get_surface_count() > 0:
			tmesh.surface_set_material(0, _terrain_mat)
		var tmi := MeshInstance3D.new(); tmi.mesh = tmesh; tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t_root.add_child(tmi)

		# Solid tunnel side wall & top roof colliders so players stay inside & walk atop mountain roof
		for sx: float in [-half_w - 1.2, half_w + 1.2]:
			var wsb := StaticBody3D.new(); wsb.collision_layer = 1; wsb.collision_mask = 0
			var wcs := CollisionShape3D.new(); var wbox := BoxShape3D.new(); wbox.size = Vector3(2.4, arch_h + 1.0, t_len)
			wcs.shape = wbox; wsb.position = Vector3(sx, (arch_h + 1.0) * 0.5, 0.0); wsb.add_child(wcs); t_root.add_child(wsb)
		var rsb := StaticBody3D.new(); rsb.collision_layer = 1; rsb.collision_mask = 0
		var rcs := CollisionShape3D.new(); var rbox := BoxShape3D.new(); rbox.size = Vector3(half_w * 2.0 + 3.0, 2.2, t_len)
		rcs.shape = rbox; rsb.position = Vector3(0.0, arch_h + 1.1, 0.0); rsb.add_child(rcs); t_root.add_child(rsb)

		# Glowing cyan mineral crystals inside tunnel walls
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
		t_lamp.light_energy = 1.45
		t_lamp.omni_range = 42.0
		t_lamp.shadow_enabled = false
		t_lamp.distance_fade_enabled = true
		t_lamp.distance_fade_begin = 85.0
		t_lamp.distance_fade_length = 25.0
		t_root.add_child(t_lamp)

		td["root"] = t_root
		td["mid"] = mid
		td["yaw"] = yaw
		td["pitch"] = pitch
		td["y_mid"] = y_mid
		td["half_w"] = half_w

	# 2. Build 6 Natural Stone Arch Bridges across major Chasms for dramatic chasm crossings
	for ch: Dictionary in _chasms:
		var a: Vector2 = ch["a"]
		var b: Vector2 = ch["b"]
		var mid_b := (a + b) * 0.5
		var d_vec := b - a
		var perp := Vector2(-d_vec.y, d_vec.x).normalized()
		var span_len := float(ch["w"]) * 2.35
		var p1 := mid_b - perp * (span_len * 0.5)
		var p2 := mid_b + perp * (span_len * 0.5)
		var by := maxf(sample_local_height(p1.x, p1.y), sample_local_height(p2.x, p2.y))
		var b_node := StaticBody3D.new()
		b_node.collision_layer = 1; b_node.collision_mask = 0
		b_node.position = Vector3(mid_b.x, by - 0.35, mid_b.y)
		b_node.rotation.y = atan2(perp.x, perp.y)
		var b_box := BoxShape3D.new(); b_box.size = Vector3(8.5, 2.2, span_len)
		var b_cs := CollisionShape3D.new(); b_cs.shape = b_box; b_node.add_child(b_cs)
		var b_mi := MeshInstance3D.new(); var b_mesh := BoxMesh.new(); b_mesh.size = b_box.size; b_mesh.material = _frame_stone_mat
		b_mi.mesh = b_mesh; b_node.add_child(b_mi)
		add_child(b_node)


func _build_landing_pad_and_return_ufo() -> void:
	# Circular Basalt Star-Pad & Parked Return Flying Saucer at (0, 0, 0)
	var pad := Node3D.new()
	pad.name = "AsteroidArrivalPad"
	pad.position = ARRIVAL_LOCAL
	add_child(pad)

	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new(); dm.top_radius = 7.2; dm.bottom_radius = 7.8; dm.height = 0.28; dm.radial_segments = 24; dm.material = _frame_stone_mat
	disc.mesh = dm; disc.position = Vector3(0.0, 0.14, 0.0); pad.add_child(disc)

	var ring_m := TorusMesh.new(); ring_m.inner_radius = 6.7; ring_m.outer_radius = 7.1; ring_m.rings = 28; ring_m.ring_segments = 8; ring_m.material = _crystal_mat
	var ring_i := MeshInstance3D.new(); ring_i.mesh = ring_m; ring_i.position = Vector3(0.0, 0.28, 0.0); pad.add_child(ring_i)

	var pad_col := StaticBody3D.new(); pad_col.collision_layer = 1; pad_col.collision_mask = 0
	var p_cs := CollisionShape3D.new(); var p_cyl := CylinderShape3D.new(); p_cyl.radius = 7.4; p_cyl.height = 0.30; p_cs.shape = p_cyl
	pad_col.position = Vector3(0.0, 0.14, 0.0); pad_col.add_child(p_cs); pad.add_child(pad_col)

	_ufo_root = _create_flying_saucer_mesh(Vector3(0.0, 1.45, 0.0))
	pad.add_child(_ufo_root)

	var ufo_hull_col := StaticBody3D.new()
	ufo_hull_col.name = "AsteroidSaucerHullCol"
	ufo_hull_col.position = _ufo_root.position
	ufo_hull_col.collision_layer = 1; ufo_hull_col.collision_mask = 0
	var ah_cs := CollisionShape3D.new(); var ah_cyl := CylinderShape3D.new()
	ah_cyl.radius = 3.1; ah_cyl.height = 0.72; ah_cs.shape = ah_cyl
	ufo_hull_col.add_child(ah_cs)
	var ad_cs := CollisionShape3D.new(); var ad_cyl := CylinderShape3D.new()
	ad_cyl.radius = 1.35; ad_cyl.height = 0.62; ad_cs.shape = ad_cyl; ad_cs.position = Vector3(0.0, 0.52, 0.0)
	ufo_hull_col.add_child(ad_cs)
	pad.add_child(ufo_hull_col)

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
	ub.set_meta("interact_id", "asteroid_ufo_return")
	ub.set_meta("interact_title", ConfigManager.t("prop_asteroid_ufo_return"))
	_reg_lang_entry(ub, "prop_asteroid_ufo_return")
	pad.add_child(ub)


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
	# 10 ascent guide beacons along the ridge road toward SUMMIT_LOCAL
	var sum2 := Vector2(SUMMIT_LOCAL.x, SUMMIT_LOCAL.z)
	for bi: int in range(10):
		var frac := float(bi + 1) / 11.0
		var bp2 := sum2 * frac + Vector2(sin(float(bi) * 1.4) * 55.0, cos(float(bi) * 1.4) * 55.0)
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

	# Grand Asteroid Summit Sanctuary atop (+420m) peak
	var sy := sample_local_height(SUMMIT_LOCAL.x, SUMMIT_LOCAL.z)
	var sum_root := Node3D.new()
	sum_root.name = "AsteroidSummitSanctuary"
	sum_root.position = Vector3(SUMMIT_LOCAL.x, sy, SUMMIT_LOCAL.z)
	add_child(sum_root)

	var base := MeshInstance3D.new(); var bm := CylinderMesh.new(); bm.top_radius = 5.4; bm.bottom_radius = 6.4; bm.height = 0.6; bm.material = _frame_stone_mat
	base.mesh = bm; base.position = Vector3(0.0, 0.3, 0.0); sum_root.add_child(base)
	var spire_mat := StandardMaterial3D.new(); spire_mat.albedo_color = Color(1.0, 0.84, 0.24); spire_mat.emission_enabled = true; spire_mat.emission = Color(1.0, 0.78, 0.20); spire_mat.emission_energy_multiplier = 2.8
	var beam := MeshInstance3D.new(); var bm_beam := CylinderMesh.new(); bm_beam.top_radius = 0.14; bm_beam.bottom_radius = 0.58; bm_beam.height = 65.0; bm_beam.material = spire_mat
	beam.mesh = bm_beam; beam.position = Vector3(0.0, 32.5, 0.0); sum_root.add_child(beam)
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


func _build_oval_frame_meshes() -> void:
	# 1. Shared figured ornamental oval ring mesh (scalloped baroque-cosmic contour around oval recess)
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
		# Front sculpted bevel
		st_f.add_vertex(i0); st_f.add_vertex(o0); st_f.add_vertex(i1)
		st_f.add_vertex(i1); st_f.add_vertex(o0); st_f.add_vertex(o1)
		# Outer rim flange back into wall
		st_f.add_vertex(o0); st_f.add_vertex(b0); st_f.add_vertex(o1)
		st_f.add_vertex(o1); st_f.add_vertex(b0); st_f.add_vertex(b1)
	st_f.generate_normals()
	_oval_frame_mesh = st_f.commit()
	if _oval_frame_mesh and _oval_frame_mesh.get_surface_count() > 0:
		_oval_frame_mesh.surface_set_material(0, _frame_bronze_mat)

	# 2. Shared filled UV-mapped oval game disc recessed inside frame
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


func _build_42_oval_wall_games() -> void:
	_game_stations.clear()
	_build_oval_frame_meshes()

	var specs := CasinoRoom.PAINTING_SPECS
	var total := specs.size()
	# Embed 8 of the 42 games seamlessly inside the 8 Tunnel rock walls; distribute remaining 34 evenly across the 10 km asteroid
	var tunnel_slots := {}
	for ti: int in range(_tunnels.size()):
		tunnel_slots[mini(total - 1, ti * 5 + 2)] = ti

	var field_k := 0
	var field_total := total - tunnel_slots.size()
	var rock_box := BoxMesh.new(); rock_box.size = Vector3(5.2, 4.4, 2.3); rock_box.material = _frame_stone_mat
	var side_pil := BoxMesh.new(); side_pil.size = Vector3(1.1, 4.6, 2.5); side_pil.material = _frame_stone_mat
	var apron_box := BoxMesh.new(); apron_box.size = Vector3(4.8, 0.35, 3.2); apron_box.material = _frame_stone_mat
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
			station.position = Vector3(side_s * (float(td["half_w"]) - 0.12), 2.15, 0.0)
			station.rotation.y = -side_s * PI * 0.5
			t_root.add_child(station)
		else:
			# Golden-angle uniform radial spiral covering near landing plaza (65m) out across 8900m radius
			var f := (float(field_k) + 0.5) / float(maxi(1, field_total))
			field_k += 1
			var rad := lerpf(62.0, 8600.0, pow(f, 1.32))
			var ang := float(field_k) * 2.399963
			var gp := Vector2(cos(ang), sin(ang)) * rad
			# Push out of deep chasm trenches onto firm rim/plateau if needed
			for _chk in range(5):
				var h_try := sample_local_height(gp.x, gp.y)
				if h_try > -110.0:
					break
				gp = gp.rotated(0.32)
			var gy := sample_local_height(gp.x, gp.y)
			station.position = Vector3(gp.x, gy + 2.15, gp.y)
			station.rotation.y = atan2(-gp.x, -gp.y)
			add_child(station)

			# Sculpted Basalt Wall Monolith behind frame so game looks carved straight into solid asteroid rock
			var wall_mi := MeshInstance3D.new(); wall_mi.mesh = rock_box; wall_mi.position = Vector3(0.0, 0.0, -1.16); station.add_child(wall_mi)
			for px_s: float in [-2.35, 2.35]:
				var pmi := MeshInstance3D.new(); pmi.mesh = side_pil; pmi.position = Vector3(px_s, 0.05, -0.95); pmi.rotation.z = px_s * 0.03; station.add_child(pmi)
			var cap_mi := MeshInstance3D.new(); cap_mi.mesh = apron_box; cap_mi.position = Vector3(0.0, -2.02, 0.45); station.add_child(cap_mi)

			var wall_col := StaticBody3D.new(); wall_col.collision_layer = 1; wall_col.collision_mask = 0
			var wcs := CollisionShape3D.new(); var wb_sh := BoxShape3D.new(); wb_sh.size = Vector3(5.4, 4.6, 2.4); wcs.shape = wb_sh
			wall_col.position = Vector3(0.0, 0.0, -1.2); wall_col.add_child(wcs); station.add_child(wall_col)
			var fcs := CollisionShape3D.new(); var fb_sh := BoxShape3D.new(); fb_sh.size = Vector3(4.8, 0.5, 3.2); fcs.shape = fb_sh
			var apron_col := StaticBody3D.new(); apron_col.collision_layer = 1; apron_col.collision_mask = 0; apron_col.position = Vector3(0.0, -2.08, 0.45); apron_col.add_child(fcs); station.add_child(apron_col)

		# Figured ornate oval frame + recessed UV oval game artwork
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
		})


func _physics_process(delta: float) -> void:
	if not visible:
		return
	_anim_t += delta
	_respawn_cooldown = maxf(0.0, _respawn_cooldown - delta)

	if is_instance_valid(_ufo_root):
		_ufo_root.rotation.y = _anim_t * 0.65
		_ufo_root.position.y = 1.45 + sin(_anim_t * 2.1) * 0.22
	if is_instance_valid(_summit_beacon_orb):
		_summit_beacon_orb.position.y = 2.2 + sin(_anim_t * 2.6) * 0.26

	if is_instance_valid(_player):
		var pp := _player.global_position
		if is_instance_valid(_space_dome):
			_space_dome.global_position = pp
		_ensure_detail_patch(pp.x, pp.z, false)
		if _respawn_cooldown <= 0.0 and pp.y <= ABYSS_DEATH_Y:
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


func activate_prop(prop_id: String, p_player: Node3D) -> Dictionary:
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


func get_game_station(gid: String) -> Dictionary:
	for gs: Dictionary in _game_stations:
		if str(gs["id"]) == gid:
			return gs
	return {}


func get_game_stations_count() -> int:
	ensure_built()
	return _game_stations.size()


func get_tunnels_count() -> int:
	ensure_built()
	return _tunnels.size()


func get_craters_count() -> int:
	ensure_built()
	return _craters.size()


func get_chasms_count() -> int:
	ensure_built()
	return _chasms.size()


func reset_state() -> void:
	_summit_claimed = false
	_unlocked_beacons.clear()
	_active_respawn_local = Vector3(0.0, 0.15, 11.5)
	for b: Dictionary in _beacon_nodes:
		var om := b.get("orb_mat") as StandardMaterial3D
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
		"beacons": ub,
		"respawn": [_active_respawn_local.x, _active_respawn_local.y, _active_respawn_local.z],
	}


func apply_save_state(st: Dictionary) -> void:
	if not _built:
		return
	reset_state()
	_summit_claimed = bool(st.get("summit_claimed", false))
	var arr: Variant = st.get("beacons", [])
	if arr is Array:
		for v in (arr as Array):
			var bi := int(v)
			if bi >= 0 and bi < _beacon_nodes.size():
				_unlocked_beacons[bi] = true
				var om := _beacon_nodes[bi].get("orb_mat") as StandardMaterial3D
				if om:
					om.albedo_color = Color(0.28, 1.0, 0.56)
					om.emission = Color(0.25, 1.0, 0.52)
					om.emission_energy_multiplier = 3.2
	var rp: Variant = st.get("respawn", [])
	if rp is Array and (rp as Array).size() == 3:
		_active_respawn_local = Vector3(float(rp[0]), float(rp[1]), float(rp[2]))
