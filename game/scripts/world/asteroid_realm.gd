extends Node3D

# 1 km Shattered Floating Asteroid Archipelago (Radius <= 272 m, Summit = +1,000 m):
# - World Y: 3,200 m (Arrival Island) .. 4,200 m (1 km Summit Sanctuary Asteroid)
# - Composed of THOUSANDS (~2,700+) of unique levitating cosmic rock pieces in open starry space
#   (zero uniform tube, zero spiral track):
#     * ~220+ unique fractured convex polyhedral walkable asteroids (StaticBody3D + 1:1 ConvexPolygonShape3D)
#     * ~2,500+ ambient tumbling space rock fragments & shards (8 MultiMesh archetypes across 3D volume)
# - Every navigable piece has its own subtle unique 3D Lissajous/orbital trajectory & speed (zero identical rocks!),
#   mixing compact stepping-stone chains (3-6 small stones in a row), long narrow asteroid ridges to walk across,
#   and huge monolithic bastion islands hosting embedded minigames on clean inward-facing rock steles.
# - 2-3 braided chaotic climbing routes per altitude tier + subtle cross-links & optional side-spurs ("є кілька шляхів щоб добратися але вибір невеликий").
# - Wide, thrilling void gaps calibrated specifically for Asteroid 3x jump / 1/3 fall gravity ("як раз щоб дострибнути з невеликим запасом").
# - Return Flying Saucer both on Arrival Asteroid (0 m) & Summit Sanctuary (1,000 m), activatable below beam & atop bright dome.

signal abyss_fall_respawned
signal summit_reached(bonus: int)

const ASTEROID_ORIGIN := Vector3(0.0, 3200.0, 0.0)
const ASTEROID_RADIUS := 272.0
const FIELD_BOUND_R := 236.0
const SUMMIT_Y := 1000.0
const ABYSS_DEATH_Y := ASTEROID_ORIGIN.y + ARRIVAL_LOCAL.y - 5.0

const ARRIVAL_CENTER := Vector3(0.0, 0.0, 144.0)
const ARRIVAL_LOCAL := Vector3(0.0, 0.0, 152.0)
const SUMMIT_LOCAL := Vector3(6.0, 0.0, -14.0)

const DEBRIS_ARCHETYPES := 8
const DEBRIS_PER_ARCHETYPE := 320 # 8 * 320 = 2,560 ambient drifting shards + ~220+ playable pieces = ~2,780+ total!

var _player: Node3D
var _casino_room: CasinoRoom
var _built: bool = false
var _frozen: bool = false
var _anim_t: float = 0.0
var _respawn_cooldown: float = 0.0
var _active_respawn_local: Vector3 = ARRIVAL_LOCAL + Vector3(0.0, 0.25, -11.5)
var _summit_claimed: bool = false
var _ufo_hover_locked: bool = false

var _rock_tex: Texture2D
var _rock_mat: ShaderMaterial
var _crystal_cyan_mat: StandardMaterial3D
var _crystal_amber_mat: StandardMaterial3D
var _crystal_emerald_mat: StandardMaterial3D
var _frame_stone_mat: StandardMaterial3D
var _frame_bronze_mat: StandardMaterial3D
var _oval_frame_mesh: ArrayMesh
var _oval_disc_mesh: ArrayMesh
var _cliff_niche_mesh: ArrayMesh

var _macro_mesh_inst: MeshInstance3D # Unused visibility keeper / ref
var _ufo_root: Node3D
var _summit_ufo_root: Node3D
var _ufo_base_y: float = 1.45
var _summit_ufo_base_y: float = 1.45
var _summit_beacon_orb: MeshInstance3D

# Playable asteroid chunks (~220+ unique pieces):
# {idx, kind, route, tier, base_pos, pos, vel, hx, hy, hz, yaw, bound_r, top_poly,
#  in_pt, out_pt, amp_u, amp_v, amp_y, ax_u, ax_v, spd, ph_a, ph_b, ph_c,
#  edges: Array[int], body: StaticBody3D, mesh: MeshInstance3D, slot_dirs: Array[Dictionary]}
var _chunks: Array[Dictionary] = []
var _hub_indices: Array[int] = []
var _jump_edges: Array[Dictionary] = [] # {"from": int, "to": int, "gap": float, "dy": float, "worst_gap": float}

# Ambient levitating MultiMesh debris shards (2,560 pieces across 8 unique jagged rock archetypes):
var _debris_mms: Array[MultiMeshInstance3D] = []
var _debris_items: Array[Dictionary] = []
var _debris_sync_slice: int = 0

# Compatibility & inspection pools:
var _craters: Array[Dictionary] = []
var _chasms: Array[Dictionary] = []
var _tunnels: Array[Dictionary] = []
var _climbing_hills: Array[Dictionary] = []
var _geysers: Array[Dictionary] = []
var _beacon_nodes: Dictionary = {}
var _game_stations: Array[Dictionary] = []
var _lang_entries: Array[Dictionary] = []


func prepare_lazy(p_player: Node3D, p_casino: CasinoRoom = null) -> void:
	if p_player != null:
		_player = p_player
	if p_casino != null:
		_casino_room = p_casino
	visible = false
	set_process(false)
	set_physics_process(false)


func set_zone_active(active: bool) -> void:
	if active:
		ensure_built()
	set_asteroid_active(active)


func set_frozen(frozen: bool) -> void:
	_frozen = frozen


func is_built() -> bool:
	return _built


func ensure_built() -> void:
	if not _built:
		build_asteroid(_player, _casino_room)


func reset_state() -> void:
	_summit_claimed = false
	_active_respawn_local = ARRIVAL_LOCAL + Vector3(0.0, 0.25, -11.5)


func enter_from_ufo(p_player: Node3D) -> Vector3:
	if p_player != null:
		_player = p_player
	ensure_built()
	set_asteroid_active(true)
	_active_respawn_local = ARRIVAL_LOCAL + Vector3(0.0, 0.25, -11.5)
	var dest := ASTEROID_ORIGIN + _active_respawn_local
	if is_instance_valid(_player):
		_player.global_position = dest
		if "velocity" in _player:
			_player.set("velocity", Vector3.ZERO)
		if _player.has_method("set_view_angles"):
			_player.call("set_view_angles", 0.0, 0.22)
		if _player.has_method("reset_physics_interpolation"):
			_player.call("reset_physics_interpolation")
	return dest


func set_asteroid_active(active: bool) -> void:
	visible = active
	set_physics_process(active)
	if active and is_instance_valid(_casino_room):
		_refresh_station_textures()


func _refresh_station_textures() -> void:
	if not is_instance_valid(_casino_room):
		return
	for gs: Dictionary in _game_stations:
		var gid := str(gs["id"])
		var info := _casino_room.get_painting_by_id(gid)
		var vp := info.get("viewport") as SubViewport
		var mat := gs.get("disc_mat") as StandardMaterial3D
		if is_instance_valid(vp) and mat != null:
			var tex := vp.get_texture()
			mat.albedo_texture = tex
			mat.emission_texture = tex


func get_save_state() -> Dictionary:
	return {
		"summit_claimed": _summit_claimed,
		"respawn": [_active_respawn_local.x, _active_respawn_local.y, _active_respawn_local.z],
	}


func apply_save_state(st: Dictionary) -> void:
	_summit_claimed = bool(st.get("summit_claimed", false))
	var rv = st.get("respawn", null)
	if rv is Array and (rv as Array).size() == 3:
		_active_respawn_local = Vector3(float(rv[0]), float(rv[1]), float(rv[2]))
	else:
		_active_respawn_local = ARRIVAL_LOCAL + Vector3(0.0, 0.25, -11.5)


func _ready() -> void:
	if not ConfigManager.language_changed.is_connected(_refresh_language):
		ConfigManager.language_changed.connect(_refresh_language)


func _exit_tree() -> void:
	if ConfigManager.language_changed.is_connected(_refresh_language):
		ConfigManager.language_changed.disconnect(_refresh_language)


func _reg_lang_entry(node: Node, key: String, is_label: bool = false) -> void:
	_lang_entries.append({"node": node, "key": key, "is_label": is_label})


func _refresh_language() -> void:
	for entry: Dictionary in _lang_entries:
		var nd := entry["node"] as Node
		if not is_instance_valid(nd):
			continue
		var txt := ConfigManager.t(str(entry["key"]))
		if bool(entry.get("is_label", false)):
			(nd as Label3D).text = txt
		else:
			nd.set_meta("interact_title", txt)
	for gs: Dictionary in _game_stations:
		var gid := str(gs["id"])
		var t_str := ConfigManager.t("g_" + gid, str(gs.get("raw_title", gid)))
		gs["title"] = t_str
		var lbl := gs.get("label") as Label3D
		if is_instance_valid(lbl):
			lbl.text = t_str
		var col := gs.get("collider") as StaticBody3D
		if is_instance_valid(col):
			col.set_meta("interact_title", t_str)


func build_asteroid(p_player: Node3D = null, p_casino: CasinoRoom = null) -> void:
	if _built:
		return
	_built = true
	if p_player != null:
		_player = p_player
	if p_casino != null:
		_casino_room = p_casino
	position = ASTEROID_ORIGIN

	_build_materials()
	_build_lights()
	_build_shattered_archipelago()
	_build_landing_pad_and_return_ufo()
	_build_summit_sanctuary()
	_build_43_embedded_rock_games()
	_build_ambient_debris_thousands()


func sample_local_height(lx: float, lz: float) -> float:
	var p := Vector2(lx, lz)
	if p.distance_to(Vector2(SUMMIT_LOCAL.x, SUMMIT_LOCAL.z)) <= 22.0:
		return SUMMIT_Y
	if p.distance_to(Vector2(ARRIVAL_CENTER.x, ARRIVAL_CENTER.z)) <= 18.0:
		return 0.0
	return -10.0


func _make_alpine_granite_texture() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	var n1 := FastNoiseLite.new(); n1.seed = 5182; n1.frequency = 0.070; n1.fractal_octaves = 4
	var n2 := FastNoiseLite.new(); n2.seed = 9421; n2.frequency = 0.24; n2.fractal_octaves = 2
	for y: int in range(256):
		for x: int in range(256):
			var a := n1.get_noise_2d(float(x), float(y))
			var b := n2.get_noise_2d(float(x), float(y))
			var crack := smoothstep(0.24, 0.45, absf(a)) * 0.16
			var v := clampf(0.68 + a * 0.20 + b * 0.11 - crack, 0.38, 0.98)
			img.set_pixel(x, y, Color(v * 0.96, v * 0.98, v * 1.03, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _build_materials() -> void:
	var loaded_rock := load("res://assets/textures/terrain_2k/cliff_alb_ht.png") as Texture2D
	var loaded_nrm := load("res://assets/textures/terrain_2k/cliff_nrm_rgh.png") as Texture2D
	_rock_tex = loaded_rock if loaded_rock != null else _make_alpine_granite_texture()

	# Local-UV PBR Cosmic Granite & Snow-Frost Shader with Normal + Roughness (box-UV baked per face -> 3 fetches vs 9!)
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_back;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_nrm_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_nrm_tex = false;
varying vec3 v_lpos;
varying vec3 v_wpos;
varying vec3 v_wnrm;
varying vec4 v_col;
varying vec3 v_axis_k;

void vertex() {
	v_lpos = VERTEX;
	vec3 an = abs(NORMAL);
	v_axis_k = (an.x >= an.y && an.x >= an.z) ? vec3(1.0, 0.0, 0.0) : ((an.y >= an.z) ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_col = COLOR;
}

void fragment() {
	vec2 pd = UV;
	vec2 pm = UV * 0.25;
	vec3 rock = texture(rock_tex, pd).rgb * 0.68 + texture(rock_tex, pm).rgb * 0.32;
	float r_rough = 0.86;
	if (use_nrm_tex) {
		vec4 ns = texture(rock_nrm_tex, pd);
		vec2 dn = ns.xy * 2.0 - 1.0;
		vec3 n_pert = vec3(0.0, dn.y, dn.x) * v_axis_k.x + vec3(dn.x, 0.0, dn.y) * v_axis_k.y + vec3(dn.x, dn.y, 0.0) * v_axis_k.z;
		vec3 n_ws = normalize(v_wnrm + n_pert * 0.65);
		NORMAL = normalize((VIEW_MATRIX * vec4(n_ws, 0.0)).xyz);
		r_rough = clamp(ns.a, 0.42, 0.94);
	}
	float strata = 0.88 + 0.12 * sin(v_lpos.y * 0.65 + rock.r * 5.0);
	float alt = clamp((v_wpos.y - 3200.0) / 1000.0, 0.0, 1.0);
	float frost = smoothstep(0.50, 0.90, alt) * smoothstep(0.45, 0.82, v_wnrm.y);
	vec3 base_rock = rock * v_col.rgb * strata * 1.46;
	vec3 snow_col = vec3(0.84, 0.90, 0.98);
	ALBEDO = mix(base_rock, snow_col, frost * 0.78);
	ROUGHNESS = mix(r_rough, 0.44, frost);
	METALLIC = 0.06;
}
"""
	_rock_mat = ShaderMaterial.new()
	_rock_mat.shader = sh
	_rock_mat.set_shader_parameter("rock_tex", _rock_tex)
	if loaded_nrm != null:
		_rock_mat.set_shader_parameter("rock_nrm_tex", loaded_nrm)
		_rock_mat.set_shader_parameter("use_nrm_tex", true)

	_frame_stone_mat = PbrMat.make("rock_cliff", Color(0.76, 0.80, 0.88), Vector3(2.2, 2.2, 1.0), 0.86, 0.0, false, 0.90)
	_frame_bronze_mat = PbrMat.make("bronze_brushed", Color(0.95, 0.84, 0.50), Vector3.ONE, 0.25, 0.88)

	var crys_nor := load("res://assets/textures/pbr_custom/crystal_gem/nor.png") as Texture2D
	var crys_rgh := load("res://assets/textures/pbr_custom/crystal_gem/rough.png") as Texture2D
	_crystal_cyan_mat = StandardMaterial3D.new()
	_crystal_cyan_mat.albedo_color = Color(0.30, 0.94, 1.0)
	_crystal_cyan_mat.emission_enabled = true; _crystal_cyan_mat.emission = Color(0.22, 0.88, 1.0); _crystal_cyan_mat.emission_energy_multiplier = 2.4
	_crystal_cyan_mat.roughness = 0.20

	_crystal_amber_mat = StandardMaterial3D.new()
	_crystal_amber_mat.albedo_color = Color(1.0, 0.72, 0.26)
	_crystal_amber_mat.emission_enabled = true; _crystal_amber_mat.emission = Color(1.0, 0.62, 0.16); _crystal_amber_mat.emission_energy_multiplier = 2.2
	_crystal_amber_mat.roughness = 0.22

	_crystal_emerald_mat = StandardMaterial3D.new()
	_crystal_emerald_mat.albedo_color = Color(0.36, 1.0, 0.64)
	_crystal_emerald_mat.emission_enabled = true; _crystal_emerald_mat.emission = Color(0.28, 0.96, 0.56); _crystal_emerald_mat.emission_energy_multiplier = 2.2
	_crystal_emerald_mat.roughness = 0.22
	for cm: StandardMaterial3D in [_crystal_cyan_mat, _crystal_amber_mat, _crystal_emerald_mat]:
		if crys_nor:
			cm.normal_enabled = true; cm.normal_texture = crys_nor; cm.normal_scale = 0.65
		if crys_rgh:
			cm.roughness_texture = crys_rgh


func _build_lights() -> void:
	var rim_sun := DirectionalLight3D.new()
	rim_sun.name = "AsteroidCosmicKeyLight"
	rim_sun.rotation_degrees = Vector3(-36.0, 32.0, 0.0)
	rim_sun.light_color = Color(0.92, 0.96, 1.0)
	rim_sun.light_energy = 1.55
	rim_sun.shadow_enabled = false
	add_child(rim_sun)

	var fill_sun := DirectionalLight3D.new()
	fill_sun.name = "AsteroidCosmicFillLight"
	fill_sun.rotation_degrees = Vector3(-22.0, -142.0, 0.0)
	fill_sun.light_color = Color(0.52, 0.68, 0.98)
	fill_sun.light_energy = 0.76
	fill_sun.shadow_enabled = false
	add_child(fill_sun)


# ─── EXACT CONVEX FRACTURED POLYHEDRON SLICER (Unique Shapes, 0 Holes, 0 Z-Fighting) ───

static func _slice_convex(faces: Array[Dictionary], pn: Vector3, pd: float) -> Array[Dictionary]:
	const EPS := 1e-4
	var out_faces: Array[Dictionary] = []
	var cap_pts: Array[Vector3] = []
	for f: Dictionary in faces:
		var pts: Array = f["pts"]
		var n_pts := pts.size()
		if n_pts < 3:
			continue
		var sd: Array[float] = []
		var any_in := false
		var any_out := false
		for p: Vector3 in pts:
			var d := pn.dot(p) - pd
			sd.append(d)
			if d <= EPS:
				any_in = true
			else:
				any_out = true
		if not any_in:
			continue
		if not any_out:
			out_faces.append(f)
			continue
		var clipped: Array[Vector3] = []
		for i: int in range(n_pts):
			var j := (i + 1) % n_pts
			var a: Vector3 = pts[i]; var b: Vector3 = pts[j]
			var da := sd[i]; var db := sd[j]
			var ina := da <= EPS
			var inb := db <= EPS
			if ina:
				clipped.append(a)
			if ina != inb:
				var denom := da - db
				var t := clampf(da / denom, 0.0, 1.0) if absf(denom) > 1e-7 else 0.5
				var inter := a.lerp(b, t)
				clipped.append(inter)
				cap_pts.append(inter)
		var clean: Array[Vector3] = []
		for p: Vector3 in clipped:
			if clean.is_empty() or clean[-1].distance_squared_to(p) > 0.0004:
				clean.append(p)
		if clean.size() >= 2 and clean[0].distance_squared_to(clean[-1]) <= 0.0004:
			clean.pop_back()
		if clean.size() >= 3:
			out_faces.append({"n": f["n"], "pts": clean})

	if cap_pts.size() >= 3:
		var uniq: Array[Vector3] = []
		for p: Vector3 in cap_pts:
			var dup := false
			for u: Vector3 in uniq:
				if u.distance_squared_to(p) <= 0.0009:
					dup = true
					break
			if not dup:
				uniq.append(p)
		if uniq.size() >= 3:
			var cent := Vector3.ZERO
			for p: Vector3 in uniq:
				cent += p
			cent /= float(uniq.size())
			var ref := Vector3.UP if absf(pn.y) < 0.85 else Vector3.RIGHT
			var u_ax := ref.cross(pn).normalized()
			var v_ax := pn.cross(u_ax).normalized()
			uniq.sort_custom(func(a: Vector3, b: Vector3) -> bool:
				var ra := a - cent
				var rb := b - cent
				return atan2(ra.dot(v_ax), ra.dot(u_ax)) < atan2(rb.dot(v_ax), rb.dot(u_ax))
			)
			out_faces.append({"n": pn, "pts": uniq})
	return out_faces


func _generate_unique_rock(hx: float, hy: float, hz: float, rng: RandomNumberGenerator, tilt_top_deg: float, tint: Color, is_debris: bool = false) -> Dictionary:
	# Strictly convex jagged fractured asteroid chunk with walkable top facet at local y ≈ 0 (or zeroed around origin for debris!)
	var y_top := hy * 0.45 if is_debris else 0.0
	var y_bot := -hy * 0.55 if is_debris else -hy
	var p000 := Vector3(-hx, y_bot, -hz); var p100 := Vector3( hx, y_bot, -hz)
	var p110 := Vector3( hx, y_top, -hz); var p010 := Vector3(-hx, y_top, -hz)
	var p001 := Vector3(-hx, y_bot,  hz); var p101 := Vector3( hx, y_bot,  hz)
	var p111 := Vector3( hx, y_top,  hz); var p011 := Vector3(-hx, y_top,  hz)
	var faces: Array[Dictionary] = [
		{"n": Vector3.UP,      "pts": [p010, p110, p111, p011]},
		{"n": Vector3.DOWN,    "pts": [p001, p101, p100, p000]},
		{"n": Vector3.BACK,    "pts": [p011, p111, p101, p001]},
		{"n": Vector3.FORWARD, "pts": [p110, p010, p000, p100]},
		{"n": Vector3.RIGHT,   "pts": [p111, p110, p100, p101]},
		{"n": Vector3.LEFT,    "pts": [p010, p011, p001, p000]},
	]
	if tilt_top_deg > 0.05:
		var tx := deg_to_rad(rng.randf_range(-tilt_top_deg, tilt_top_deg))
		var tz := deg_to_rad(rng.randf_range(-tilt_top_deg, tilt_top_deg))
		var top_n := Vector3(sin(tx), cos(tx) * cos(tz), sin(tz)).normalized()
		faces = _slice_convex(faces, top_n, 0.0)

	# 8-11 asymmetric perimeter fracture cuts (every boulder gets a distinct polygon!)
	var n_cuts := rng.randi_range(8, 11)
	var ang_off := rng.randf_range(0.0, TAU)
	for ci: int in range(n_cuts):
		var a := ang_off + float(ci) / float(n_cuts) * TAU + rng.randf_range(-0.26, 0.26)
		var tilt_y := rng.randf_range(-0.34, 0.16)
		var ell_n := Vector3(cos(a) / maxf(hx, 0.5), 0.0, sin(a) / maxf(hz, 0.5))
		var n_dir := (ell_n.normalized() + Vector3(0.0, tilt_y, 0.0)).normalized()
		var surf_r := 1.0 / maxf(Vector2(cos(a) / hx, sin(a) / hz).length(), 0.001)
		var dist_frac := rng.randf_range(0.76, 0.96)
		var pd := n_dir.x * (cos(a) * surf_r * dist_frac) + n_dir.z * (sin(a) * surf_r * dist_frac) + n_dir.y * (y_top - hy * 0.18)
		faces = _slice_convex(faces, n_dir, pd)

	# 5-6 jagged under-keel cuts tapering down to a rocky spire/keel beneath
	var n_keel := rng.randi_range(5, 6)
	var k_off := rng.randf_range(0.0, TAU)
	for ki: int in range(n_keel):
		var a := k_off + float(ki) / float(n_keel) * TAU + rng.randf_range(-0.30, 0.30)
		var down_w := rng.randf_range(0.45, 0.86)
		var n_dir := Vector3(cos(a) * (1.0 - down_w * 0.55), -down_w, sin(a) * (1.0 - down_w * 0.55)).normalized()
		var anchor := Vector3(cos(a) * hx * 0.44, y_bot * rng.randf_range(0.55, 0.85), sin(a) * hz * 0.44)
		faces = _slice_convex(faces, n_dir, n_dir.dot(anchor))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hull_pts := PackedVector3Array()
	var top_poly: Array[Vector2] = []
	var top_pt_y: Array[float] = []
	var max_top_r := 0.0

	for f: Dictionary in faces:
		var pts: Array = f["pts"]
		var fn: Vector3 = f["n"]
		if pts.size() < 3:
			continue
		var is_top := fn.y > 0.88
		if is_top:
			top_poly.clear()
			top_pt_y.clear()
		var cent := Vector3.ZERO
		for p: Vector3 in pts:
			cent += p
			hull_pts.append(p)
			if is_top:
				var p2 := Vector2(p.x, p.z)
				top_poly.append(p2)
				top_pt_y.append(p.y)
				max_top_r = maxf(max_top_r, p2.length())
		cent /= float(pts.size())
		var shade_k := 1.02 if fn.y > 0.65 else (0.76 if fn.y > -0.15 else 0.48)
		var f_col := tint * shade_k
		f_col.a = 1.0
		var anx := absf(fn.x); var any_ := absf(fn.y); var anz := absf(fn.z)
		for i: int in range(pts.size()):
			var p0: Vector3 = pts[i]
			var p1: Vector3 = pts[(i + 1) % pts.size()]
			var v1 := p1; var v2 := p0
			if (v2 - cent).cross(v1 - cent).dot(fn) < 0.0:
				var tmp := v1; v1 = v2; v2 = tmp
			var uvc := Vector2(cent.z, cent.y) * 0.16 if (anx >= any_ and anx >= anz) else (Vector2(cent.x, cent.z) * 0.16 if any_ >= anz else Vector2(cent.x, cent.y) * 0.16)
			var uv1 := Vector2(v1.z, v1.y) * 0.16 if (anx >= any_ and anx >= anz) else (Vector2(v1.x, v1.z) * 0.16 if any_ >= anz else Vector2(v1.x, v1.y) * 0.16)
			var uv2 := Vector2(v2.z, v2.y) * 0.16 if (anx >= any_ and anx >= anz) else (Vector2(v2.x, v2.z) * 0.16 if any_ >= anz else Vector2(v2.x, v2.y) * 0.16)
			st.set_color(f_col); st.set_normal(fn); st.set_uv(uvc); st.add_vertex(cent)
			st.set_color(f_col); st.set_normal(fn); st.set_uv(uv1); st.add_vertex(v1)
			st.set_color(f_col); st.set_normal(fn); st.set_uv(uv2); st.add_vertex(v2)

	var mesh := st.commit()
	if mesh and mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, _rock_mat)
	return {
		"mesh": mesh,
		"hull": hull_pts,
		"top_poly": top_poly,
		"bound_r": maxf(max_top_r, maxf(hx, hz) * 0.92),
	}


static func _ray_to_poly_dist(poly: Array[Vector2], dir2: Vector2) -> float:
	# Exact ray distance from local (0,0) in direction dir2 to convex top polygon perimeter!
	if poly.size() < 3:
		return 2.2
	var d := dir2.normalized()
	var best := 999.0
	for i: int in range(poly.size()):
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var e := b - a
		var denom := d.x * e.y - d.y * e.x
		if absf(denom) < 1e-5:
			continue
		var t := (a.x * e.y - a.y * e.x) / denom
		var u := (a.x * d.y - a.y * d.x) / denom
		if t > 0.0 and u >= -0.05 and u <= 1.05:
			best = minf(best, t)
	return clampf(best, 1.5, 30.0) if best < 900.0 else 2.2


func _rotate_poly(poly: Array[Vector2], yaw: float) -> Array[Vector2]:
	var ca := cos(-yaw); var sa := sin(-yaw)
	var out: Array[Vector2] = []
	for p: Vector2 in poly:
		out.append(Vector2(p.x * ca - p.y * sa, p.x * sa + p.y * ca))
	return out


static func _tri_wave(u: float) -> float:
	return 1.0 - absf(fposmod(u, 1.0) * 2.0 - 1.0) * 2.0


func _eval_chunk_offset(c: Dictionary, t: float) -> Vector3:
	var lin_amp := float(c.get("lin_amp", 0.0))
	var lin_spd := float(c.get("lin_spd", 0.0))
	if lin_amp <= 0.0001 or lin_spd <= 0.0001:
		return Vector3.ZERO
	var u := t * (lin_spd / (4.0 * lin_amp)) + float(c.get("lin_ph", 0.0))
	return (c["lin_dir"] as Vector3) * (_tri_wave(u) * lin_amp)


func _spawn_chunk(kind: String, tier: int, route: int, pos: Vector3, hx: float, hy: float, hz: float, yaw: float, tilt_top_deg: float, amp_scale: float, rng: RandomNumberGenerator, can_host_games: bool = true) -> int:
	var idx := _chunks.size()
	var rock_tint := Color(0.50, 0.54, 0.62).lerp(Color(0.68, 0.72, 0.80), rng.randf())
	if kind == "small":
		rock_tint = rock_tint * Color(0.95, 0.97, 1.05)
	elif kind == "long":
		rock_tint = rock_tint * Color(1.03, 0.99, 0.95)
	var geo := _generate_unique_rock(hx, hy, hz, rng, tilt_top_deg, rock_tint, false)
	var world_poly := _rotate_poly(geo["top_poly"] as Array[Vector2], yaw)
	var bound_r := float(geo["bound_r"])

	var body := StaticBody3D.new()
	body.name = "AsteroidChunk_%d_%s" % [idx, kind]
	body.position = pos
	body.rotation.y = yaw
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var mi := MeshInstance3D.new()
	mi.mesh = geo["mesh"] as ArrayMesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)

	var cs := CollisionShape3D.new()
	var cvx := ConvexPolygonShape3D.new()
	cvx.points = geo["hull"] as PackedVector3Array
	cs.shape = cvx
	body.add_child(cs)

	# Embed subtle natural crystal mineral buds strictly along outer side cliff rim (never blocking flat walkable top!)
	var show_crystals := (kind != "arrival" and kind != "summit") and (route > 0 or kind == "hub")
	if show_crystals:
		var cmat := _crystal_cyan_mat if route == 1 else (_crystal_amber_mat if route == 2 else _crystal_emerald_mat)
		var crys_m := CylinderMesh.new()
		crys_m.top_radius = 0.03; crys_m.bottom_radius = 0.16; crys_m.height = 0.78; crys_m.radial_segments = 5; crys_m.material = cmat
		var top_p := geo["top_poly"] as Array[Vector2]
		var n_buds := mini(top_p.size(), 2 if kind == "small" else 3)
		for bi: int in range(n_buds):
			var vp: Vector2 = top_p[(bi * maxi(top_p.size() / n_buds, 1)) % top_p.size()]
			var dir2 := vp.normalized()
			var bud := MeshInstance3D.new()
			bud.mesh = crys_m
			bud.position = Vector3(vp.x * 0.94, -0.45, vp.y * 0.94)
			bud.rotation = Vector3(-dir2.y * 0.65, 0.0, dir2.x * 0.65)
			body.add_child(bud)

	# Assign unique gentle 3D trajectory & speed per chunk (fixed hubs have amp=0 for UFO precision)
	var base_amp := 0.0
	var amp_y := 0.0
	var spd := 0.0
	if kind == "small":
		base_amp = rng.randf_range(0.95, 1.75) * amp_scale
		amp_y = rng.randf_range(0.35, 0.78) * amp_scale
		spd = rng.randf_range(0.32, 0.62)
	elif kind == "long":
		base_amp = rng.randf_range(0.65, 1.25) * amp_scale
		amp_y = rng.randf_range(0.25, 0.55) * amp_scale
		spd = rng.randf_range(0.22, 0.44)
	elif kind == "large":
		base_amp = rng.randf_range(0.35, 0.70) * amp_scale
		amp_y = rng.randf_range(0.15, 0.35) * amp_scale
		spd = rng.randf_range(0.16, 0.30)
	elif kind == "hub":
		base_amp = 0.25 * amp_scale
		amp_y = 0.12 * amp_scale
		spd = 0.18

	var ang_a := rng.randf_range(0.0, TAU)
	var ax_u := Vector3(cos(ang_a), 0.0, sin(ang_a))
	var ax_v := Vector3(-sin(ang_a), 0.0, cos(ang_a))
	var amp_v := base_amp * rng.randf_range(0.65, 1.10)
	var ph_a := rng.randf_range(0.0, TAU)
	var ph_b := rng.randf_range(0.0, TAU)
	var ph_c := rng.randf_range(0.0, TAU)

	# Dedicated RNG preserves block shapes, counts & base positions while giving each moving chunk its own linear direction, speed & amplitude
	var lin_rng := RandomNumberGenerator.new()
	lin_rng.seed = 700000 + idx * 7919
	var d_yaw := lin_rng.randf_range(0.0, TAU)
	var d_pitch := lin_rng.randf_range(-0.48, 0.48)
	var lin_dir := Vector3(cos(d_yaw) * cos(d_pitch), sin(d_pitch), sin(d_yaw) * cos(d_pitch)).normalized()
	var max_xz := maxf(base_amp, amp_v)
	var lin_amp := 0.0
	var lin_spd := 0.0
	if max_xz > 0.0001 or amp_y > 0.0001:
		var h_r := Vector2(lin_dir.x, lin_dir.z).length()
		var v_r := absf(lin_dir.y)
		var bound_lin := 999.0
		if h_r > 0.001:
			bound_lin = minf(bound_lin, max_xz / h_r)
		if v_r > 0.001:
			bound_lin = minf(bound_lin, maxf(amp_y, 0.01) / v_r)
		lin_amp = bound_lin * lin_rng.randf_range(0.55, 1.0)
		if kind == "small":
			lin_spd = lin_rng.randf_range(0.18, 0.42) * maxf(amp_scale, 0.25)
		elif kind == "long":
			lin_spd = lin_rng.randf_range(0.13, 0.30) * maxf(amp_scale, 0.25)
		elif kind == "large":
			lin_spd = lin_rng.randf_range(0.09, 0.22) * maxf(amp_scale, 0.25)
		elif kind == "hub":
			lin_spd = lin_rng.randf_range(0.08, 0.16) * maxf(amp_scale, 0.25)
	var lin_ph := lin_rng.randf()

	_chunks.append({
		"idx": idx,
		"kind": kind,
		"route": route,
		"tier": tier,
		"base_pos": pos,
		"pos": pos,
		"vel": Vector3.ZERO,
		"hx": hx,
		"hy": hy,
		"hz": hz,
		"yaw": yaw,
		"bound_r": bound_r,
		"local_poly": geo["top_poly"],
		"top_poly": world_poly,
		"in_pt": pos,
		"out_pt": pos,
		"amp_u": base_amp,
		"amp_v": amp_v,
		"amp_y": amp_y,
		"ax_u": ax_u,
		"ax_v": ax_v,
		"spd": spd,
		"ph_a": ph_a,
		"ph_b": ph_b,
		"ph_c": ph_c,
		"lin_dir": lin_dir,
		"lin_amp": lin_amp,
		"lin_spd": lin_spd,
		"lin_ph": lin_ph,
		"edges": [] as Array[int],
		"body": body,
		"mesh": mi,
		"can_host_games": can_host_games,
	})
	return idx


func _chunk_footprint_dist_2d(c: Dictionary, pt: Vector2) -> float:
	var cp := c["base_pos"] as Vector3
	var c2 := Vector2(cp.x, cp.z)
	if str(c["kind"]) == "long":
		var yaw := float(c["yaw"])
		var ldir := Vector2(cos(yaw), -sin(yaw))
		var half_seg := maxf(float(c["hx"]) - float(c["hz"]), 0.4)
		var d_seg := _point_to_segment_dist(pt, c2 - ldir * half_seg, c2 + ldir * half_seg)
		return maxf(0.0, d_seg - float(c["hz"]))
	return maxf(0.0, pt.distance_to(c2) - float(c["bound_r"]))


func _chunk_is_clear(pos: Vector3, bound_r: float, hy: float, amp_margin: float, skip_idx: int = -1, relaxed: bool = false, check_hubs: bool = true) -> bool:
	var p2 := Vector2(pos.x, pos.z)
	var r2d := p2.length()
	if r2d > FIELD_BOUND_R - bound_r * 0.45:
		return false
	var extra := 1.8 if relaxed else 3.1
	for c: Dictionary in _chunks:
		var c_idx := int(c["idx"])
		if not check_hubs and str(c["kind"]) in ["arrival", "hub", "summit"]:
			continue
		var cp := c["base_pos"] as Vector3
		var chy := float(c["hy"])
		if pos.y - hy > cp.y + 4.8 or cp.y - chy > pos.y + 4.8:
			continue
		var camp := maxf(float(c["amp_u"]), float(c["amp_v"]))
		var edge_d := _chunk_footprint_dist_2d(c, p2)
		var self_pad := 0.9 if c_idx == skip_idx else extra
		if edge_d - bound_r < amp_margin + camp + self_pad:
			return false
	return true


static func _point_to_segment_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 1e-6:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _poly_min_clearance_to_pt(poly_world: Array[Vector2], c_pos: Vector2, pt: Vector2) -> float:
	# Approximate shortest horizontal distance from world pt to polygon perimeter (0 if inside)
	var rel := pt - c_pos
	if rel.length_squared() < 0.01:
		return 0.0
	var r_dir := _ray_to_poly_dist(poly_world, rel.normalized())
	return maxf(0.0, rel.length() - r_dir)


func _compute_jump_gap(a_idx: int, b_idx: int) -> Dictionary:
	# Computes exact clear surface-to-surface jump gap along jump line from A's exit zone -> B's entry zone
	var a := _chunks[a_idx]
	var b := _chunks[b_idx]
	var pa := a["base_pos"] as Vector3
	var pb := b["base_pos"] as Vector3
	var a_launch := a["out_pt"] as Vector3
	var b_land := b["in_pt"] as Vector3
	# Best launch point: pick A.out_pt (for long slabs) or A.base_pos toward B.in_pt / B.base_pos
	var d_centers := Vector2(pb.x - pa.x, pb.z - pa.z)
	var p_start2 := Vector2(a_launch.x, a_launch.z) if str(a["kind"]) == "long" else Vector2(pa.x, pa.z)
	var p_end2 := Vector2(b_land.x, b_land.z) if str(b["kind"]) == "long" else Vector2(pb.x, pb.z)
	var span2 := p_end2 - p_start2
	var s_len := span2.length()
	var dir2 := (span2 / s_len) if s_len > 0.01 else d_centers.normalized()
	if dir2.length_squared() < 0.01:
		dir2 = Vector2.RIGHT

	# Measure distance from perimeter of A (offset from pa) to perimeter of B (offset from pb) along dir2
	var a_rim := Vector2(pa.x, pa.z)
	if str(a["kind"]) == "long":
		a_rim = Vector2(a_launch.x, a_launch.z) + dir2 * 1.9
	else:
		a_rim = Vector2(pa.x, pa.z) + dir2 * _ray_to_poly_dist(a["top_poly"] as Array[Vector2], dir2)

	var b_rim := Vector2(pb.x, pb.z)
	if str(b["kind"]) == "long":
		b_rim = Vector2(b_land.x, b_land.z) - dir2 * 1.9
	else:
		b_rim = Vector2(pb.x, pb.z) - dir2 * _ray_to_poly_dist(b["top_poly"] as Array[Vector2], -dir2)

	var gap := (b_rim - a_rim).dot(dir2)
	var worst_gap := gap + maxf(float(a["amp_u"]), float(a["amp_v"])) + maxf(float(b["amp_u"]), float(b["amp_v"]))
	return {"gap": gap, "dy": pb.y - pa.y, "worst_gap": worst_gap}


func _add_edge(a_idx: int, b_idx: int) -> void:
	var a := _chunks[a_idx]
	var ea := a["edges"] as Array[int]
	if not ea.has(b_idx):
		ea.append(b_idx)
	var jinfo := _compute_jump_gap(a_idx, b_idx)
	_jump_edges.append({
		"from": a_idx,
		"to": b_idx,
		"gap": float(jinfo["gap"]),
		"dy": float(jinfo["dy"]),
		"worst_gap": float(jinfo["worst_gap"]),
	})


static func _max_walk_reach(dy: float) -> float:
	if dy >= 10.1:
		return 0.0
	var t_up := 16.2 / 12.75
	var t_down := sqrt(maxf(0.0, 2.0 * (10.294 - dy) / 5.0))
	return 5.6 * (t_up + t_down)


static func _max_sprint_reach(dy: float) -> float:
	if dy >= 10.1:
		return 0.0
	var t_up := 16.2 / 12.75
	var t_down := sqrt(maxf(0.0, 2.0 * (10.294 - dy) / 5.0))
	return 9.2 * (t_up + t_down)


func _grow_chaotic_route(start_idx: int, end_idx: int, tier: int, route_id: int, steer_pts: Array, rng: RandomNumberGenerator) -> Array[int]:
	# Builds a chaotic, non-linear ascending route from start_idx -> end_idx through steer_pts,
	# mixing small boulder chains (3-6 in a row), long narrow slabs (16-22m), and large minigame bastions!
	var chain: Array[int] = [start_idx]
	var cur_idx := start_idx
	var cur_exit := _chunks[start_idx]["out_pt"] as Vector3
	var p_end := _chunks[end_idx]["base_pos"] as Vector3
	var wp0 := steer_pts[0] as Vector3
	var dir_init := Vector2(wp0.x - cur_exit.x, wp0.z - cur_exit.z)
	var prev_yaw := atan2(dir_init.y, dir_init.x) if dir_init.length_squared() > 0.1 else rng.randf_range(0.0, TAU)

	var wp_i := 0
	var small_run := rng.randi_range(3, 5)
	var since_large := 0
	var since_long := 0

	for _step: int in range(96):
		var cur_c := _chunks[cur_idx]
		var cur_p := cur_c["base_pos"] as Vector3
		var to_end2 := Vector2(p_end.x - cur_exit.x, p_end.z - cur_exit.z)
		var dist_to_end_c := Vector2(p_end.x - cur_p.x, p_end.z - cur_p.z).length()
		var rem_y := p_end.y - cur_p.y

		while wp_i < steer_pts.size():
			var wp: Vector3 = steer_pts[wp_i]
			if cur_p.y >= wp.y - 16.0 or Vector2(wp.x - cur_p.x, wp.z - cur_p.z).length() < 34.0:
				wp_i += 1
			else:
				break
		var target_pt: Vector3 = p_end if wp_i >= steer_pts.size() else (steer_pts[wp_i] as Vector3)

		# Check clean direct final leap into end_idx!
		if rem_y >= -2.5 and rem_y <= 5.4 and dist_to_end_c > 8.0:
			var j_end := _compute_jump_gap(cur_idx, end_idx)
			var g_dir := float(j_end["gap"])
			if g_dir >= 6.4 and g_dir <= 11.4:
				_add_edge(cur_idx, end_idx)
				chain.append(end_idx)
				return chain

		# Enter closing phase smoothly once near top of tier
		var closing := (rem_y <= 24.0 and wp_i >= steer_pts.size()) or rem_y <= 15.0
		if closing and rem_y <= 15.0 and to_end2.length() <= 40.0:
			_bridge_into_target(cur_idx, end_idx, tier, route_id, rng, chain)
			return chain

		# Select chunk type: keep chains of 3-6 smalls, frequent long slabs (16-22m), and large bastions!
		var kind := "small"
		if closing and rem_y < 12.0:
			kind = "small" if (to_end2.length() < 30.0 or rng.randf() < 0.70) else "long"
		elif small_run > 0:
			kind = "small"
			small_run -= 1
		elif since_large >= 8 and rng.randf() < 0.56:
			kind = "large"
			since_large = 0
			since_long += 1
			small_run = rng.randi_range(2, 5)
		elif since_long >= 3 or rng.randf() < 0.72:
			kind = "long"
			since_long = 0
			since_large += 1
			small_run = rng.randi_range(2, 5)
		else:
			kind = "large"
			since_large = 0
			since_long += 1
			small_run = rng.randi_range(2, 5)
		if kind == "small":
			since_large += 1
			since_long += 1

		var hx := 3.0; var hy := 3.4; var hz := 3.0
		var tilt_deg := 1.4
		if kind == "small":
			hx = rng.randf_range(2.55, 3.60)
			hz = rng.randf_range(2.45, 3.50)
			hy = rng.randf_range(2.8, 4.4)
		elif kind == "long":
			hx = rng.randf_range(8.0, 11.2) # 16..22.4 m elongated ridge!
			hz = rng.randf_range(2.65, 3.35) # Comfortable walkable 5.3..6.7m crest width!
			hy = rng.randf_range(4.4, 6.2)
			tilt_deg = 0.8
		elif kind == "large":
			hx = rng.randf_range(8.4, 11.0)
			hz = rng.randf_range(7.6, 10.0)
			hy = rng.randf_range(7.0, 9.6)
			tilt_deg = 0.0

		var step_dy := 4.8
		if closing:
			var est_hops := maxi(1, int(ceil(rem_y / 4.9)))
			step_dy = clampf(rem_y / float(est_hops), 1.4, 5.2)
		else:
			step_dy = rng.randf_range(3.9, 5.25) if rng.randf() < 0.88 else rng.randf_range(-0.5, 2.5)

		var steer_v := Vector2(target_pt.x - cur_exit.x, target_pt.z - cur_exit.z)
		var radial_v := Vector2(cur_exit.x, cur_exit.z)
		var radial_d := radial_v.length()
		if radial_d > 172.0:
			var pull_w := clampf((radial_d - 172.0) / 52.0, 0.0, 0.78)
			var inward_v := -radial_v / radial_d * maxf(steer_v.length(), 40.0)
			steer_v = steer_v.lerp(inward_v, pull_w)
		var steer_yaw := atan2(steer_v.y, steer_v.x) if steer_v.length_squared() > 0.1 else prev_yaw

		var cur_is_long := str(cur_c["kind"]) == "long"
		var cur_long_dir := Vector2(cos(float(cur_c["yaw"])), -sin(float(cur_c["yaw"])))

		var best_cand: Dictionary = {}
		var best_score := -1e9
		for attempt: int in range(48):
			var relaxed := attempt >= 14
			var use_kind := ("small" if (attempt >= 34 and kind != "small") else kind)
			var use_hx := (rng.randf_range(6.8, 8.8) if use_kind == "long" and attempt >= 18 else (rng.randf_range(2.5, 3.1) if use_kind == "small" and attempt >= 34 else hx))
			var use_hz := (rng.randf_range(2.4, 3.0) if use_kind == "small" and attempt >= 34 else hz)

			var spread := 0.38 if closing else 0.92
			if attempt >= 18:
				spread = 2.15
			var jitter := rng.randf_range(-spread, spread)
			var blend_w := 0.86 if (closing or attempt >= 18) else 0.54
			var step_yaw := lerp_angle(prev_yaw, steer_yaw, blend_w) + jitter
			var step_dir2 := Vector2(cos(step_yaw), sin(step_yaw))
			if cur_is_long and cur_long_dir.dot(step_dir2) < 0.28:
				continue

			# Compute launch rim on cur_c strictly along step_dir2 from cur_exit
			var rim_a2 := Vector2(cur_p.x, cur_p.z) + step_dir2 * _ray_to_poly_dist(cur_c["top_poly"] as Array[Vector2], step_dir2)
			if cur_is_long:
				rim_a2 = Vector2(cur_exit.x, cur_exit.z) + step_dir2 * 1.9

			var want_gap := rng.randf_range(8.1, 10.6) if not relaxed else rng.randf_range(7.0, 10.2)
			var landing_rim2 := rim_a2 + step_dir2 * want_gap

			var stone_yaw := rng.randf_range(0.0, TAU)
			var cand_c2 := Vector2.ZERO
			var in_anchor := Vector3.ZERO
			var out_anchor := Vector3.ZERO
			var cand_y := clampf(cur_p.y + step_dy, 3.5, SUMMIT_Y - 3.5)

			if use_kind == "long":
				var skew := rng.randf_range(-0.56, 0.56)
				var long_dir2 := step_dir2.rotated(skew).normalized()
				var long_yaw_base := atan2(long_dir2.y, long_dir2.x)
				stone_yaw = -long_yaw_base
				var in_2d := landing_rim2 + step_dir2 * 2.0
				cand_c2 = in_2d + long_dir2 * (use_hx - 2.0)
				in_anchor = Vector3(in_2d.x, cand_y, in_2d.y)
				var out_2d := cand_c2 + long_dir2 * (use_hx - 2.0)
				out_anchor = Vector3(out_2d.x, cand_y, out_2d.y)
				if in_2d.length() > FIELD_BOUND_R - 8.0 or out_2d.length() > FIELD_BOUND_R - 8.0:
					continue
			else:
				var in_r := maxf(use_hx, use_hz) * 0.86
				cand_c2 = landing_rim2 + step_dir2 * in_r
				in_anchor = Vector3(cand_c2.x - step_dir2.x * 1.2, cand_y, cand_c2.y - step_dir2.y * 1.2)
				out_anchor = Vector3(cand_c2.x + step_dir2.x * 1.2, cand_y, cand_c2.y + step_dir2.y * 1.2)

			if cand_c2.length() > FIELD_BOUND_R - 10.0:
				continue

			var cand_pos := Vector3(cand_c2.x, cand_y, cand_c2.y)
			# Strict oriented footprint clearance against ALL chunks including end_idx
			var check_ok := true
			if use_kind == "long":
				var c_r := use_hz + 0.5
				var l_ax := Vector2(cos(stone_yaw), -sin(stone_yaw))
				var h_seg := maxf(use_hx - use_hz, 0.5)
				for frac: float in [-0.88, -0.44, 0.0, 0.44, 0.88]:
					var ep2 := cand_c2 + l_ax * (h_seg * frac)
					if not _chunk_is_clear(Vector3(ep2.x, cand_y, ep2.y), c_r, hy, 1.4, cur_idx, relaxed, true):
						check_ok = false
						break
			else:
				check_ok = _chunk_is_clear(cand_pos, maxf(use_hx, use_hz), hy, 1.5, cur_idx, relaxed, true)
			if not check_ok:
				continue

			var end_dist2 := Vector2(cand_c2.x - p_end.x, cand_c2.y - p_end.z).length()
			if rem_y > 14.0 and end_dist2 < float(_chunks[end_idx]["bound_r"]) + 16.0:
				continue
			var d_to_t := Vector2(cand_c2.x - target_pt.x, cand_c2.y - target_pt.z).length()
			var sc := -d_to_t * 0.62 - absf(want_gap - 9.2) * 1.5 + rng.randf_range(0.0, 4.0)
			if radial_d > 170.0 and cand_c2.length() < radial_d:
				sc += 18.0
			if sc > best_score:
				best_score = sc
				best_cand = {
					"kind": use_kind, "pos": cand_pos, "hx": use_hx, "hy": hy, "hz": use_hz,
					"yaw": stone_yaw, "tilt": tilt_deg, "step_dir2": step_dir2,
					"in_pt": in_anchor, "out_pt": out_anchor,
				}

		if best_cand.is_empty():
			break

		var placed_idx := _spawn_chunk(
			str(best_cand["kind"]), tier, route_id,
			best_cand["pos"] as Vector3,
			float(best_cand["hx"]), float(best_cand["hy"]), float(best_cand["hz"]),
			float(best_cand["yaw"]), float(best_cand["tilt"]), 1.0, rng,
			str(best_cand["kind"]) == "large"
		)
		var nc := _chunks[placed_idx]
		if str(best_cand["kind"]) == "small" and kind != "small":
			small_run = 0
		nc["in_pt"] = best_cand["in_pt"] as Vector3
		nc["out_pt"] = best_cand["out_pt"] as Vector3
		_add_edge(cur_idx, placed_idx)
		chain.append(placed_idx)
		cur_idx = placed_idx
		cur_exit = nc["out_pt"] as Vector3
		var s_dir := best_cand["step_dir2"] as Vector2
		prev_yaw = atan2(s_dir.y, s_dir.x)

	if chain[-1] != end_idx:
		_bridge_into_target(cur_idx, end_idx, tier, route_id, rng, chain)
	return chain


func _bridge_into_target(from_idx: int, to_idx: int, tier: int, route_id: int, rng: RandomNumberGenerator, out_chain: Array[int]) -> void:
	# Stepped geometric bridge converging smoothly onto to_idx (with exact 2-hop triangle snap when close!).
	var cur := from_idx
	var p_to := _chunks[to_idx]["base_pos"] as Vector3
	var to_is_long := str(_chunks[to_idx]["kind"]) == "long"
	var p_to_in := (_chunks[to_idx]["in_pt"] as Vector3) if to_is_long else p_to
	var to_anchor2 := Vector2(p_to_in.x, p_to_in.z)
	var b_run := 0

	for _b: int in range(64):
		var j_direct := _compute_jump_gap(cur, to_idx)
		var g_dir := float(j_direct["gap"])
		var dy_dir := float(j_direct["dy"])
		if g_dir >= 6.4 and g_dir <= 11.4 and dy_dir >= -3.5 and dy_dir <= 5.4:
			_add_edge(cur, to_idx)
			out_chain.append(to_idx)
			return

		var cur_c := _chunks[cur]
		var cur_p := cur_c["base_pos"] as Vector3
		var cur_is_long := str(cur_c["kind"]) == "long"
		var cur_long_dir := Vector2(cos(float(cur_c["yaw"])), -sin(float(cur_c["yaw"])))
		var cur_out := cur_c["out_pt"] as Vector3
		var start2 := Vector2(cur_out.x, cur_out.z) if cur_is_long else Vector2(cur_p.x, cur_p.z)

		var dv := to_anchor2 - start2
		var dl := dv.length()
		var dir2 := (dv / dl) if dl > 0.01 else Vector2.RIGHT
		var rem_dy := p_to.y - cur_p.y

		var r_cur := 1.9 if cur_is_long else _ray_to_poly_dist(cur_c["top_poly"] as Array[Vector2], dir2)
		var r_t_edge := 1.9 if to_is_long else _ray_to_poly_dist(_chunks[to_idx]["top_poly"] as Array[Vector2], -dir2)

		var nx := rng.randf_range(2.6, 3.2)
		var nz := rng.randf_range(2.5, 3.1)
		var hy := rng.randf_range(3.0, 4.0)
		var r_n := maxf(nx, nz) * 0.90

		var cand_found := false
		var npos := Vector3.ZERO
		var cand_kind := "small"
		var cand_yaw := rng.randf_range(0.0, TAU)
		var cand_hx := nx; var cand_hy := hy; var cand_hz := nz
		var cand_in := Vector3.ZERO; var cand_out := Vector3.ZERO

		# Exact 2-hop triangle snap whenever close horizontally & within 2 vertical jumps!
		if absf(rem_dy) <= 9.2 and dl > 1.0 and dl < 28.0:
			var s_dy_tri := clampf(rem_dy * 0.5, -3.0, 5.0)
			for target_gap: float in [9.2, 8.4, 10.0, 7.6]:
				var d1 := r_cur + target_gap + r_n
				var d2 := r_n + target_gap + r_t_edge
				if dl >= absf(d1 - d2) + 0.3 and dl <= d1 + d2 - 0.3:
					var x_a := (d1 * d1 - d2 * d2 + dl * dl) / (2.0 * dl)
					var h_sq := maxf(0.0, d1 * d1 - x_a * x_a)
					var h_tri := sqrt(h_sq)
					var perp := Vector2(-dir2.y, dir2.x)
					for side: float in [1.0, -1.0]:
						var c2 := start2 + dir2 * x_a + perp * (h_tri * side)
						var s_dir := (c2 - start2).normalized()
						if cur_is_long and cur_long_dir.dot(s_dir) < 0.25:
							continue
						var np_t := Vector3(c2.x, clampf(cur_p.y + s_dy_tri, 3.0, SUMMIT_Y - 3.0), c2.y)
						if _chunk_is_clear(np_t, maxf(nx, nz), hy, 1.4, cur, true, true):
							npos = np_t
							cand_found = true
							break
				if cand_found:
					break

		# Intermittent long slab while far (> 28m) to prevent small chains getting too long
		if not cand_found and b_run >= 4 and dl > 28.0 and (not cur_is_long or cur_long_dir.dot(dir2) >= 0.35):
			var s_dy_l := clampf(rem_dy / float(maxi(2, int(ceil(absf(rem_dy) / 4.8)))), -3.0, 5.0)
			var lhx := rng.randf_range(7.8, 10.2)
			var lhz := rng.randf_range(2.65, 3.15)
			var lhy := rng.randf_range(4.4, 5.6)
			for ang_i: int in range(9):
				var off := float(ang_i / 2) * (0.30 if (ang_i % 2 == 0) else -0.30)
				var sd := dir2.rotated(off).normalized()
				if cur_is_long and cur_long_dir.dot(sd) < 0.28:
					continue
				var r_ca := 1.9 if cur_is_long else _ray_to_poly_dist(cur_c["top_poly"] as Array[Vector2], sd)
				var rim_a := start2 + sd * r_ca
				var in_2d := rim_a + sd * rng.randf_range(8.2, 10.2) + sd * 2.0
				var c2_l := in_2d + sd * (lhx - 2.0)
				var out_2d := c2_l + sd * (lhx - 2.0)
				if in_2d.length() > FIELD_BOUND_R - 8.0 or out_2d.length() > FIELD_BOUND_R - 8.0:
					continue
				var cy_l := clampf(cur_p.y + s_dy_l, 3.0, SUMMIT_Y - 3.0)
				var l_yaw := -atan2(sd.y, sd.x)
				var h_seg := maxf(lhx - lhz, 0.5)
				var ok_l := true
				for frac: float in [-0.88, -0.44, 0.0, 0.44, 0.88]:
					var ep2 := c2_l + sd * (h_seg * frac)
					if not _chunk_is_clear(Vector3(ep2.x, cy_l, ep2.y), lhz + 0.5, lhy, 1.4, cur, true, true):
						ok_l = false
						break
				if ok_l:
					cand_kind = "long"; cand_hx = lhx; cand_hy = lhy; cand_hz = lhz
					cand_yaw = l_yaw; npos = Vector3(c2_l.x, cy_l, c2_l.y)
					cand_in = Vector3(in_2d.x, cy_l, in_2d.y); cand_out = Vector3(out_2d.x, cy_l, out_2d.y)
					cand_found = true
					b_run = 0
					break

		# Standard swept small hop converging on to_idx perimeter (or orbiting outside rim if still far vertically)
		if not cand_found:
			var rim_gap := dl - r_cur - r_t_edge
			var steps_left := maxi(2, int(ceil(maxf(maxf(rim_gap, 0.0) / 13.0, absf(rem_dy) / 4.8))))
			var s_dy := clampf(rem_dy / float(steps_left), -3.2, 5.1)
			var orbit_bias := 1.0 if ((route_id % 2) == 1) else -1.0
			for ang_k: int in range(28):
				var ang_off := float(ang_k / 2) * (0.24 if (ang_k % 2 == 0) else -0.24)
				if absf(rem_dy) > 5.4 and rim_gap < 24.0:
					ang_off = orbit_bias * (1.72 + float(ang_k / 2) * 0.18 * (1.0 if ang_k % 2 == 0 else -1.0))
				var sd := dir2.rotated(ang_off).normalized()
				if cur_is_long and cur_long_dir.dot(sd) < 0.25:
					continue
				var r_ca := 1.9 if cur_is_long else _ray_to_poly_dist(cur_c["top_poly"] as Array[Vector2], sd)
				var adv := r_ca + rng.randf_range(8.1, 10.4) + r_n
				var np := Vector3(start2.x + sd.x * adv, clampf(cur_p.y + s_dy, 3.0, SUMMIT_Y - 3.0), start2.y + sd.y * adv)
				if _chunk_is_clear(np, maxf(nx, nz), hy, 1.4, cur, true, true):
					npos = np
					cand_found = true
					b_run += 1
					break

		if not cand_found:
			# Full 360-degree obstacle-aware fallback sweep so nothing EVER spawns inside Summit or another rock!
			var base_dir := (-dir2) if (dl < r_t_edge + 18.0) else dir2
			var try_dys := [clampf(rem_dy * 0.45, -3.0, 5.0), clampf(rem_dy, -3.2, 5.1), 3.6, 0.0]
			for dy_opt: float in try_dys:
				for gap_opt: float in [9.2, 7.6, 10.6]:
					for ang_i: int in range(24):
						var off := float(ang_i / 2) * (0.26 if (ang_i % 2 == 0) else -0.26)
						var sd := base_dir.rotated(off).normalized()
						if cur_is_long and cur_long_dir.dot(sd) < 0.22:
							continue
						var r_ca := 1.9 if cur_is_long else _ray_to_poly_dist(cur_c["top_poly"] as Array[Vector2], sd)
						var adv_s := r_ca + gap_opt + r_n
						var np := Vector3(start2.x + sd.x * adv_s, clampf(cur_p.y + dy_opt, 3.0, SUMMIT_Y - 3.0), start2.y + sd.y * adv_s)
						if _chunk_is_clear(np, maxf(nx, nz), hy, 0.45, cur, true, true):
							npos = np
							cand_found = true
							b_run += 1
							break
					if cand_found:
						break
				if cand_found:
					break
			if not cand_found:
				var out_d := (start2 - Vector2(p_to.x, p_to.z)).normalized()
				if out_d.length_squared() < 0.01:
					out_d = dir2.rotated(1.8 if ((route_id % 2) == 1) else -1.8)
				var adv_last := (1.9 if cur_is_long else _ray_to_poly_dist(cur_c["top_poly"] as Array[Vector2], out_d)) + 9.5 + r_n
				npos = Vector3(start2.x + out_d.x * adv_last, clampf(cur_p.y + 4.4, 3.0, SUMMIT_Y - 3.0), start2.y + out_d.y * adv_last)
				b_run += 1

		var nidx := _spawn_chunk(cand_kind, tier, route_id, npos, cand_hx, cand_hy, cand_hz, cand_yaw, 0.8 if cand_kind == "long" else 1.2, 1.0, rng, false)
		if cand_kind == "long":
			_chunks[nidx]["in_pt"] = cand_in
			_chunks[nidx]["out_pt"] = cand_out
		_add_edge(cur, nidx)
		out_chain.append(nidx)
		cur = nidx
	_add_edge(cur, to_idx)
	out_chain.append(to_idx)


func _build_shattered_archipelago() -> void:
	_chunks.clear()
	_hub_indices.clear()
	_jump_edges.clear()
	_chasms.clear()
	_tunnels.clear()
	_climbing_hills.clear()
	_geysers.clear()
	_beacon_nodes.clear()

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261208

	# 1. Place the 5 Asymmetric Anchor Bastion Hubs across the 1 km Cosmic Field (no spiral / no tube!)
	var hub_specs := [
		{"kind": "arrival", "pos": ARRIVAL_CENTER,               "hx": 16.5, "hz": 16.5, "hy": 14.0, "tier": 0},
		{"kind": "hub",     "pos": Vector3(-76.0, 248.0, 24.0),  "hx": 11.2, "hz": 10.6, "hy": 11.5, "tier": 1},
		{"kind": "hub",     "pos": Vector3(84.0, 502.0, -58.0),  "hx": 11.8, "hz": 10.8, "hy": 11.5, "tier": 2},
		{"kind": "hub",     "pos": Vector3(-46.0, 754.0, -76.0), "hx": 11.2, "hz": 10.5, "hy": 11.5, "tier": 3},
		{"kind": "summit",  "pos": Vector3(SUMMIT_LOCAL.x, SUMMIT_Y, SUMMIT_LOCAL.z), "hx": 21.5, "hz": 21.0, "hy": 17.0, "tier": 4},
	]
	for hs: Dictionary in hub_specs:
		var hi := _spawn_chunk(
			str(hs["kind"]), int(hs["tier"]), 0,
			hs["pos"] as Vector3, float(hs["hx"]), float(hs["hy"]), float(hs["hz"]),
			rng.randf_range(0.0, TAU) if str(hs["kind"]) == "hub" else 0.0,
			0.0, 0.0 if (str(hs["kind"]) in ["arrival", "summit"]) else 1.0, rng,
			str(hs["kind"]) != "summit"
		)
		var c_h := _chunks[hi]
		if str(hs["kind"]) == "arrival":
			# Exit from Northern edge of Arrival Island overlooking the floating field!
			c_h["in_pt"] = ARRIVAL_LOCAL
			c_h["out_pt"] = ARRIVAL_CENTER + Vector3(0.0, 0.0, -10.0)
		_hub_indices.append(hi)

	# 2. For each of 4 cosmic tiers (0->248m, 248->502m, 502->754m, 754->1000m):
	#    Generate TWO contrasting braided chaotic paths (Route 1 West/Cyan & Route 2 East/Amber),
	#    plus a mid-tier cross-bridge (Emerald) and optional off-path side-spur game islands!
	var tier_attractors := [
		# Tier 0 (0 -> 248 m): South (0, 144) sweeping chaotically up toward West (-76, 24)
		{
			"a": [Vector3(-118.0, 62.0, 114.0), Vector3(-164.0, 128.0, 8.0), Vector3(-132.0, 192.0, -78.0)],
			"b": [Vector3(98.0, 64.0, 74.0), Vector3(132.0, 130.0, -54.0), Vector3(-4.0, 194.0, -118.0)],
		},
		# Tier 1 (248 -> 502 m): West (-76, 24) swinging wide across N/S sky toward North-East (84, -58)
		{
			"a": [Vector3(-156.0, 312.0, -92.0), Vector3(-28.0, 378.0, -162.0), Vector3(124.0, 442.0, -118.0)],
			"b": [Vector3(-24.0, 316.0, 136.0), Vector3(136.0, 382.0, 84.0), Vector3(154.0, 446.0, 12.0)],
		},
		# Tier 2 (502 -> 754 m): North-East (84, -58) arc-jumping wide to North-West (-46, -76)
		{
			"a": [Vector3(148.0, 566.0, 56.0), Vector3(24.0, 632.0, 146.0), Vector3(-118.0, 696.0, 64.0)],
			"b": [Vector3(-12.0, 568.0, -158.0), Vector3(-146.0, 634.0, -116.0), Vector3(-136.0, 698.0, -24.0)],
		},
		# Tier 3 (754 -> 1000 m): North-West (-46, -76) spreading outward & converging onto Summit Crown (6, -14)
		{
			"a": [Vector3(-142.0, 818.0, -12.0), Vector3(-92.0, 882.0, 124.0), Vector3(36.0, 946.0, 96.0)],
			"b": [Vector3(48.0, 820.0, -148.0), Vector3(148.0, 884.0, -44.0), Vector3(96.0, 948.0, 68.0)],
		},
	]

	for tk: int in range(4):
		var ha := _hub_indices[tk]
		var hb := _hub_indices[tk + 1]
		var attr: Dictionary = tier_attractors[tk]
		var chain_a := _grow_chaotic_route(ha, hb, tk, 1, attr["a"] as Array, rng)
		var chain_b := _grow_chaotic_route(ha, hb, tk, 2, attr["b"] as Array, rng)

		# Connect Route A & Route B via 1 scenic mid-tier cross-link if a clean mid-height pair exists
		if chain_a.size() > 10 and chain_b.size() > 10:
			var mid_a := chain_a[chain_a.size() / 2]
			var best_b := -1
			var best_d := 1e9
			for bj_i: int in range(3, chain_b.size() - 3):
				var bi := chain_b[bj_i]
				var d := (_chunks[mid_a]["base_pos"] as Vector3).distance_to(_chunks[bi]["base_pos"] as Vector3)
				if d < best_d:
					best_d = d
					best_b = bi
			if best_b >= 0 and best_d < 78.0 and best_d > 18.0:
				var dummy_c: Array[int] = [mid_a]
				_bridge_into_target(mid_a, best_b, tk, 3, rng, dummy_c)

		# Add 2 optional 1-hop Side-Spur Game Bastions per tier for bonus exploration!
		var spur_hosts: Array[int] = []
		for ch_list in [chain_a, chain_b]:
			for idx_c: int in ch_list:
				var cc := _chunks[idx_c]
				if (str(cc["kind"]) == "large" or str(cc["kind"]) == "small") and cc["base_pos"].y > float(tk) * 250.0 + 35.0 and cc["base_pos"].y < float(tk + 1) * 250.0 - 35.0:
					spur_hosts.append(idx_c)
					if spur_hosts.size() >= (2 if ch_list == chain_b else 1):
						break
		var added_spurs := 0
		for sh_i: int in spur_hosts:
			if added_spurs >= 2:
				break
			var hp := _chunks[sh_i]["base_pos"] as Vector3
			for ang_try: int in range(12):
				var sa := rng.randf_range(0.0, TAU)
				var sd2 := Vector2(cos(sa), sin(sa))
				var r_h := _ray_to_poly_dist(_chunks[sh_i]["top_poly"] as Array[Vector2], sd2)
				var sp_hx := rng.randf_range(8.2, 9.8); var sp_hz := rng.randf_range(7.8, 9.4)
				var sp_pos := Vector3(hp.x + sd2.x * (r_h + sp_hx + 9.2), hp.y + rng.randf_range(1.8, 4.2), hp.z + sd2.y * (r_h + sp_hz + 9.2))
				if _chunk_is_clear(sp_pos, maxf(sp_hx, sp_hz), 7.5, 1.5, sh_i, true):
					var s_idx := _spawn_chunk("large", tk, 3, sp_pos, sp_hx, 7.6, sp_hz, rng.randf_range(0.0, TAU), 0.0, 1.0, rng, true)
					_add_edge(sh_i, s_idx)
					_add_edge(s_idx, sh_i)
					added_spurs += 1
					break


func _build_ambient_debris_thousands() -> void:
	# Generate 8 distinct fractured convex asteroid shard archetypes -> 2,560 drifting fragments in space!
	_debris_mms.clear()
	_debris_items.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 918273

	for ai: int in range(DEBRIS_ARCHETYPES):
		var ax := rng.randf_range(0.85, 1.45)
		var ay := rng.randf_range(0.55, 1.15)
		var az := rng.randf_range(0.70, 1.35)
		var r_res := _generate_unique_rock(ax, ay, az, rng, 18.0, Color(0.42, 0.46, 0.54), true)
		var mesh := r_res["mesh"] as ArrayMesh

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = DEBRIS_PER_ARCHETYPE

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "AsteroidDebrisCloud_%d" % ai
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_debris_mms.append(mmi)

	# Populate 2,560 unique floating fragments surrounding the 0..1000 m asteroid field,
	# strictly outside every playable boulder's walkable & jump air-corridor clearance!
	for di: int in range(DEBRIS_ARCHETYPES * DEBRIS_PER_ARCHETYPE):
		var arch_i := di % DEBRIS_ARCHETYPES
		var inst_i := di / DEBRIS_ARCHETYPES
		var cand := Vector3.ZERO
		var placed := false
		for _try: int in range(12):
			# Mix dense nearby cloud (R=35..265m) with outer space belt (R=200..340m), Y=-70..+1100m
			var near_band := (di % 3 != 0)
			var r_min := 28.0 if near_band else 160.0
			var r_max := 268.0 if near_band else 355.0
			var r := lerpf(r_min, r_max, pow(rng.randf(), 0.72))
			var th := rng.randf_range(0.0, TAU)
			var cy := rng.randf_range(-65.0, SUMMIT_Y + 95.0)
			cand = Vector3(cos(th) * r, cy, sin(th) * r)
			var clear_play := true
			for ch: Dictionary in _chunks:
				var cp := ch["base_pos"] as Vector3
				if absf(cp.y - cy) > float(ch["hy"]) + 10.5:
					continue
				var safe_r := float(ch["bound_r"]) + 8.8
				if Vector2(cand.x - cp.x, cand.z - cp.z).length() < safe_r:
					clear_play = false
					break
			if clear_play:
				placed = true
				break
		if not placed:
			var fb_th := rng.randf_range(0.0, TAU)
			cand = Vector3(cos(fb_th) * rng.randf_range(265.0, 345.0), rng.randf_range(-60.0, SUMMIT_Y + 80.0), sin(fb_th) * rng.randf_range(265.0, 345.0))

		var base_s := rng.randf_range(0.45, 2.4) if (di % 5 != 0) else rng.randf_range(2.2, 4.6)
		var scl := Vector3(base_s * rng.randf_range(0.75, 1.45), base_s * rng.randf_range(0.55, 1.25), base_s * rng.randf_range(0.75, 1.45))
		var rot0 := Vector3(rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU), rng.randf_range(0.0, TAU))
		var rot_spd := Vector3(rng.randf_range(-0.22, 0.22), rng.randf_range(-0.26, 0.26), rng.randf_range(-0.20, 0.20))
		var u_ang := rng.randf_range(0.0, TAU)
		var d_amp_u := rng.randf_range(1.2, 3.8)
		var d_amp_v := rng.randf_range(1.0, 3.4)
		var d_amp_y := rng.randf_range(0.6, 2.1)
		var d_spd := rng.randf_range(0.14, 0.44)
		var d_ph := rng.randf_range(0.0, TAU)
		var dlin := RandomNumberGenerator.new()
		dlin.seed = 800000 + di * 6271
		var dd_yaw := dlin.randf_range(0.0, TAU)
		var dd_pitch := dlin.randf_range(-0.55, 0.55)
		var dd_dir := Vector3(cos(dd_yaw) * cos(dd_pitch), sin(dd_pitch), sin(dd_yaw) * cos(dd_pitch)).normalized()
		var item := {
			"arch": arch_i,
			"inst": inst_i,
			"base": cand,
			"scale": scl,
			"ax_u": Vector3(cos(u_ang), 0.0, sin(u_ang)),
			"ax_v": Vector3(-sin(u_ang), 0.0, cos(u_ang)),
			"amp_u": d_amp_u,
			"amp_v": d_amp_v,
			"amp_y": d_amp_y,
			"spd": d_spd,
			"ph": d_ph,
			"lin_dir": dd_dir,
			"lin_amp": maxf(d_amp_u, d_amp_v) * dlin.randf_range(0.55, 1.05),
			"lin_spd": dlin.randf_range(0.16, 0.48),
			"lin_ph": dlin.randf(),
			"rot0": rot0,
			"rot_spd": rot_spd,
		}
		_debris_items.append(item)
		_debris_mms[arch_i].multimesh.set_instance_color(inst_i, Color.WHITE)
		_apply_debris_transform(item, 0.0)


func _apply_debris_transform(item: Dictionary, t: float) -> void:
	var arch_i := int(item["arch"])
	var inst_i := int(item["inst"])
	var mm := _debris_mms[arch_i].multimesh
	var base_p := item["base"] as Vector3
	var lin_amp := float(item["lin_amp"])
	var lin_spd := float(item["lin_spd"])
	var u := t * (lin_spd / maxf(4.0 * lin_amp, 0.05)) + float(item["lin_ph"])
	var offset := (item["lin_dir"] as Vector3) * (_tri_wave(u) * lin_amp)
	var r0 := item["rot0"] as Vector3
	var rs := item["rot_spd"] as Vector3
	var euler := r0 + rs * t
	var b := Basis.from_euler(euler).scaled(item["scale"] as Vector3)
	mm.set_instance_transform(inst_i, Transform3D(b, base_p + offset))


# ─── FLYING SAUCERS & 1 KM SUMMIT CROWN ──────────────────────────────────────

func _build_ufo_station(pad_name: String, ufo_col_name: String, local_pos: Vector3, interact_id: String, add_beam: bool) -> Node3D:
	var pad := Node3D.new()
	pad.name = pad_name
	pad.position = local_pos
	add_child(pad)

	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new(); dm.top_radius = 6.2; dm.bottom_radius = 6.8; dm.height = 0.34; dm.radial_segments = 24; dm.material = _frame_stone_mat
	disc.mesh = dm; disc.position = Vector3(0.0, 0.08, 0.0); pad.add_child(disc)

	var ring_m := TorusMesh.new(); ring_m.inner_radius = 5.7; ring_m.outer_radius = 6.1; ring_m.rings = 28; ring_m.ring_segments = 8; ring_m.material = _crystal_cyan_mat
	var ring_i := MeshInstance3D.new(); ring_i.mesh = ring_m; ring_i.position = Vector3(0.0, 0.28, 0.0); pad.add_child(ring_i)

	var pad_col := StaticBody3D.new(); pad_col.collision_layer = 1; pad_col.collision_mask = 0
	var p_cs := CollisionShape3D.new(); var p_cyl := CylinderShape3D.new(); p_cyl.radius = 6.4; p_cyl.height = 0.34; p_cs.shape = p_cyl
	pad_col.position = Vector3(0.0, 0.08, 0.0); pad_col.add_child(p_cs); pad.add_child(pad_col)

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
	ufo_hull_col.set_meta("ufo_interact_id", interact_id)
	ufo_hull_col.set_meta("interact_title", ConfigManager.t("prop_asteroid_ufo_return"))
	_reg_lang_entry(ufo_hull_col, "prop_asteroid_ufo_return")
	pad.add_child(ufo_hull_col)

	if add_beam:
		var beam_m := CylinderMesh.new(); beam_m.top_radius = 0.14; beam_m.bottom_radius = 0.65; beam_m.height = 120.0; beam_m.material = _crystal_cyan_mat
		var beam_i := MeshInstance3D.new(); beam_i.mesh = beam_m; beam_i.position = Vector3(0.0, 60.0, 0.0); pad.add_child(beam_i)

	var lbl := Label3D.new()
	lbl.font = ConfigManager.get_ui_font()
	lbl.text = ConfigManager.t("ufo_asteroid_sign")
	lbl.position = Vector3(0.0, 3.95, 0.0)
	lbl.pixel_size = 0.0055
	lbl.font_size = 32
	lbl.modulate = Color(0.45, 0.98, 1.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_reg_lang_entry(lbl, "ufo_asteroid_sign", true)
	pad.add_child(lbl)

	# Dual Layer-2 trigger zones: tractor beam beneath + bright glowing dome sphere atop saucer
	var ub := StaticBody3D.new(); ub.collision_layer = 2; ub.collision_mask = 0; ub.position = Vector3.ZERO
	var ucs := CollisionShape3D.new(); var ucyl := CylinderShape3D.new(); ucyl.radius = 2.35; ucyl.height = 2.6; ucs.shape = ucyl
	ucs.position = Vector3(0.0, 1.15, 0.0); ub.add_child(ucs)
	var u_dome := CollisionShape3D.new(); var udsp := SphereShape3D.new(); udsp.radius = 1.78; u_dome.shape = udsp
	u_dome.position = Vector3(0.0, 1.97, 0.0); ub.add_child(u_dome)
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
	var hull_mat := PbrMat.make("steel_clean", Color(0.76, 0.82, 0.92), Vector3(3.0, 2.0, 1.0), 0.24, 0.88)
	var hull := MeshInstance3D.new()
	var hm := SphereMesh.new(); hm.radius = 3.2; hm.height = 1.15; hm.radial_segments = 24; hm.rings = 10; hm.material = hull_mat
	hull.mesh = hm; root.add_child(hull)

	var dome_mat := StandardMaterial3D.new()
	dome_mat.albedo_color = Color(0.24, 0.92, 1.0, 0.78)
	dome_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dome_mat.roughness = 0.08; dome_mat.metallic = 0.25
	var g_nor := load("res://assets/textures/pbr_custom/glass_pane/nor.png") as Texture2D
	if g_nor:
		dome_mat.normal_enabled = true; dome_mat.normal_texture = g_nor; dome_mat.normal_scale = 0.22
	dome_mat.emission_enabled = true; dome_mat.emission = Color(0.18, 0.86, 1.0); dome_mat.emission_energy_multiplier = 2.0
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


func _build_summit_sanctuary() -> void:
	var sum_root := Node3D.new()
	sum_root.name = "AsteroidSummit"
	sum_root.position = Vector3(SUMMIT_LOCAL.x, SUMMIT_Y, SUMMIT_LOCAL.z)
	add_child(sum_root)

	var arch_m := TorusMesh.new(); arch_m.inner_radius = 3.6; arch_m.outer_radius = 4.2; arch_m.rings = 28; arch_m.ring_segments = 10; arch_m.material = _crystal_cyan_mat
	var arch_i := MeshInstance3D.new(); arch_i.mesh = arch_m; arch_i.position = Vector3(0.0, 3.6, 0.0); sum_root.add_child(arch_i)

	var s_orb := MeshInstance3D.new(); var som := SphereMesh.new(); som.radius = 0.95; som.height = 1.9; som.material = _crystal_cyan_mat
	s_orb.mesh = som; s_orb.position = Vector3(0.0, 2.2, 0.0); sum_root.add_child(s_orb)
	_summit_beacon_orb = s_orb

	var sum_lbl := Label3D.new(); sum_lbl.font = ConfigManager.get_ui_font()
	sum_lbl.text = ConfigManager.t("prop_asteroid_summit")
	sum_lbl.position = Vector3(0.0, 5.2, 0.0); sum_lbl.pixel_size = 0.0065; sum_lbl.font_size = 36
	sum_lbl.modulate = Color(1.0, 0.92, 0.36); sum_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_reg_lang_entry(sum_lbl, "prop_asteroid_summit", true); sum_root.add_child(sum_lbl)

	var sc := StaticBody3D.new(); sc.collision_layer = 2; sc.collision_mask = 0; sc.position = Vector3(0.0, 2.2, 0.0)
	var scs := CollisionShape3D.new(); var ssp := SphereShape3D.new(); ssp.radius = 2.6; scs.shape = ssp; sc.add_child(scs)
	sc.set_meta("interact_id", "asteroid_summit_claim"); sc.set_meta("interact_title", ConfigManager.t("prop_asteroid_summit"))
	_reg_lang_entry(sc, "prop_asteroid_summit"); sum_root.add_child(sc)

	var suf_pos := Vector3(SUMMIT_LOCAL.x + 11.0, SUMMIT_Y, SUMMIT_LOCAL.z - 5.0)
	_summit_ufo_root = _build_ufo_station("AsteroidSummitUFO", "AsteroidSummitSaucerHullCol", suf_pos, "asteroid_summit_ufo_return", true)
	_summit_ufo_base_y = _summit_ufo_root.position.y


# ─── EMBEDDED ROCK MINIGAME SHRINES ON DRIFTING BASTION ASTEROIDS (0 CLIPPING) ───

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
		var i0: Vector3 = eval_pt.call(a0, -0.10, 0.06); var i1: Vector3 = eval_pt.call(a1, -0.10, 0.06)
		var o0: Vector3 = eval_pt.call(a0, 0.22, 0.16); var o1: Vector3 = eval_pt.call(a1, 0.22, 0.16)
		var b0: Vector3 = eval_pt.call(a0, 0.26, -0.04); var b1: Vector3 = eval_pt.call(a1, 0.26, -0.04)
		st_f.add_vertex(i0); st_f.add_vertex(i1); st_f.add_vertex(o0)
		st_f.add_vertex(i1); st_f.add_vertex(o1); st_f.add_vertex(o0)
		st_f.add_vertex(o0); st_f.add_vertex(o1); st_f.add_vertex(b0)
		st_f.add_vertex(o1); st_f.add_vertex(b1); st_f.add_vertex(b0)
	st_f.generate_normals()
	_oval_frame_mesh = st_f.commit()
	if _oval_frame_mesh and _oval_frame_mesh.get_surface_count() > 0:
		_oval_frame_mesh.surface_set_material(0, _frame_bronze_mat)

	var st_d := SurfaceTool.new()
	st_d.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center_v := Vector3(0.0, 0.0, 0.05)
	for i: int in range(SEGS):
		var a0 := float(i) / float(SEGS) * TAU
		var a1 := float(i + 1) / float(SEGS) * TAU
		var p0: Vector3 = eval_pt.call(a0, -0.09, 0.05); var p1: Vector3 = eval_pt.call(a1, -0.09, 0.05)
		var uv0 := Vector2(0.5 + 0.5 * cos(a0), 0.5 - 0.5 * sin(a0))
		var uv1 := Vector2(0.5 + 0.5 * cos(a1), 0.5 - 0.5 * sin(a1))
		st_d.set_uv(Vector2(0.5, 0.5)); st_d.set_normal(Vector3.BACK); st_d.add_vertex(center_v)
		st_d.set_uv(uv1); st_d.set_normal(Vector3.BACK); st_d.add_vertex(p1)
		st_d.set_uv(uv0); st_d.set_normal(Vector3.BACK); st_d.add_vertex(p0)
	_oval_disc_mesh = st_d.commit()

	# Fractured basalt stele outcrop anchored 0.65m INTO host island top (flat front face strictly behind z = -0.14!)
	var st_c := SurfaceTool.new()
	st_c.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng_c := RandomNumberGenerator.new(); rng_c.seed = 424205
	var n_rings := 4; var n_sides := 10
	var z_vals: Array[float] = [-0.14, -1.1, -2.6, -4.0]
	var rx_vals: Array[float] = [2.35, 2.85, 3.25, 2.75]
	var ry_vals: Array[float] = [2.25, 2.65, 2.85, 2.45]
	var rings_v: Array[Array] = []
	for ri: int in range(n_rings):
		var ring: Array[Vector3] = []
		var zv: float = z_vals[ri]
		for si: int in range(n_sides):
			var ang := float(si) * TAU / float(n_sides)
			var cr := 1.0 if ri == 0 else rng_c.randf_range(0.90, 1.12)
			var vx := cos(ang) * rx_vals[ri] * cr
			var vy := maxf(sin(ang) * ry_vals[ri] * cr, -2.90) # Sink flat base cleanly inside host rock (-2.90 below shrine y=2.25 -> -0.65m in!)
			ring.append(Vector3(vx, vy, zv))
		rings_v.append(ring)
	var c_front := Vector3(0.0, 0.0, -0.14)
	var c_back := Vector3(0.0, 0.0, -4.05)
	var add_uv_tri := func(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
		var n := (c - a).cross(b - a)
		var anx := absf(n.x); var any_ := absf(n.y); var anz := absf(n.z)
		var uva := Vector2(a.z, a.y) * 0.16 if (anx >= any_ and anx >= anz) else (Vector2(a.x, a.z) * 0.16 if any_ >= anz else Vector2(a.x, a.y) * 0.16)
		var uvb := Vector2(b.z, b.y) * 0.16 if (anx >= any_ and anx >= anz) else (Vector2(b.x, b.z) * 0.16 if any_ >= anz else Vector2(b.x, b.y) * 0.16)
		var uvc := Vector2(c.z, c.y) * 0.16 if (anx >= any_ and anx >= anz) else (Vector2(c.x, c.z) * 0.16 if any_ >= anz else Vector2(c.x, c.y) * 0.16)
		st_c.set_color(col)
		st_c.set_uv(uva); st_c.add_vertex(a)
		st_c.set_uv(uvb); st_c.add_vertex(b)
		st_c.set_uv(uvc); st_c.add_vertex(c)
	for si: int in range(n_sides):
		var s1 := (si + 1) % n_sides
		var p0: Vector3 = rings_v[0][si]; var p1: Vector3 = rings_v[0][s1]
		add_uv_tri.call(c_front, p1, p0, Color(0.50, 0.54, 0.62))
		var b0: Vector3 = rings_v[n_rings - 1][si]; var b1: Vector3 = rings_v[n_rings - 1][s1]
		add_uv_tri.call(c_back, b0, b1, Color(0.32, 0.36, 0.44))
	for ri: int in range(n_rings - 1):
		var col_f := Color(0.48, 0.52, 0.60).lerp(Color(0.34, 0.38, 0.46), float(ri) / float(n_rings - 1))
		for si: int in range(n_sides):
			var s1 := (si + 1) % n_sides
			var a: Vector3 = rings_v[ri][si]; var b: Vector3 = rings_v[ri][s1]
			var c: Vector3 = rings_v[ri + 1][s1]; var d: Vector3 = rings_v[ri + 1][si]
			add_uv_tri.call(a, b, d, col_f)
			add_uv_tri.call(b, c, d, col_f)
	st_c.generate_normals()
	_cliff_niche_mesh = st_c.commit()
	if _cliff_niche_mesh and _cliff_niche_mesh.get_surface_count() > 0:
		_cliff_niche_mesh.surface_set_material(0, _rock_mat)


func _build_43_embedded_rock_games() -> void:
	_game_stations.clear()
	_build_oval_frame_meshes()

	# Collect safe inward-facing game slots across Arrival + Hubs 1..3 + all Large Bastion Islands
	var slots: Array[Dictionary] = []
	# First 2 signature slots on Arrival Island flanking the arrival saucer plaza (facing East & West inward!)
	var arr_body := _chunks[0]["body"] as StaticBody3D
	slots.append({"body": arr_body, "local_pos": Vector3(-7.6, 2.25, -4.0), "local_yaw": PI * 0.5})
	slots.append({"body": arr_body, "local_pos": Vector3(7.6, 2.25, -4.0), "local_yaw": -PI * 0.5})

	# Add up to 2 opposing/perpendicular slots on every Large Bastion & Mid-Hub chunk (always in chunks' LOCAL space!)
	for c: Dictionary in _chunks:
		if not bool(c.get("can_host_games", false)):
			continue
		var ck := str(c["kind"])
		if ck == "arrival" or ck == "summit":
			continue
		var ch_body := c["body"] as StaticBody3D
		var local_poly := c["local_poly"] as Array[Vector2]
		if local_poly.size() < 4:
			continue
		# Find 2-3 widest interior rim points so shrine sits safely on flat rock & faces INWARD toward (0,0)
		var rim_r_min := _ray_to_poly_dist(local_poly, Vector2.RIGHT)
		var n_cand := 3 if (ck == "hub" or float(c["hx"]) >= 9.4) else 2
		var dir_angles := [0.0, 2.094, -2.094] if n_cand == 3 else [PI * 0.45, -PI * 0.55]
		for ang_f in dir_angles:
			var d2 := Vector2(cos(ang_f), sin(ang_f))
			var d_edge := _ray_to_poly_dist(local_poly, d2)
			var opp_edge := _ray_to_poly_dist(local_poly, -d2)
			if d_edge + opp_edge < 9.5 or d_edge < 4.5:
				continue
			# Place shrine centered 2.1 m inside d_edge (front face at d_edge - 2.1, backing rock inside edge)
			var shrine_xz := d2 * (d_edge - 2.4)
			var inward := -d2
			slots.append({
				"body": ch_body,
				"local_pos": Vector3(shrine_xz.x, 2.25, shrine_xz.y),
				"local_yaw": atan2(inward.x, inward.y),
			})

	# Put 'plumbing' & 'mario' first so they greet players on Arrival Island!
	var ordered_specs: Array[Dictionary] = []
	for priority_id: String in ["plumbing", "mario"]:
		for sp: Dictionary in CasinoRoom.PAINTING_SPECS:
			if str(sp["id"]) == priority_id:
				ordered_specs.append(sp)
	for sp: Dictionary in CasinoRoom.PAINTING_SPECS:
		var sid := str(sp["id"])
		if sid != "plumbing" and sid != "mario":
			ordered_specs.append(sp)

	var plaque_box := BoxMesh.new(); plaque_box.size = Vector3(2.2, 0.34, 0.14); plaque_box.material = _frame_bronze_mat
	for si: int in range(ordered_specs.size()):
		var spec: Dictionary = ordered_specs[si]
		var gid := str(spec["id"])
		var raw_title := str(spec["title"])
		var title := ConfigManager.t("g_" + gid, raw_title)

		var slot := slots[si % slots.size()]
		var host_body := slot["body"] as StaticBody3D
		var station := Node3D.new()
		station.name = "AsteroidOvalGame_%s" % gid
		station.position = slot["local_pos"] as Vector3
		station.rotation.y = float(slot["local_yaw"])
		host_body.add_child(station)

		var cliff_mi := MeshInstance3D.new()
		cliff_mi.name = "CliffInlayRock"
		cliff_mi.mesh = _cliff_niche_mesh
		cliff_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		station.add_child(cliff_mi)

		var rock_col := StaticBody3D.new(); rock_col.collision_layer = 1; rock_col.collision_mask = 0
		var wcs := CollisionShape3D.new(); var wb_sh := BoxShape3D.new(); wb_sh.size = Vector3(4.4, 4.0, 3.6); wcs.shape = wb_sh
		rock_col.position = Vector3(0.0, 0.0, -2.05); rock_col.add_child(wcs); station.add_child(rock_col)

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

		var plq_mi := MeshInstance3D.new(); plq_mi.mesh = plaque_box; plq_mi.position = Vector3(0.0, -1.30, 0.11); station.add_child(plq_mi)
		var lbl := Label3D.new()
		lbl.font = ConfigManager.get_ui_font()
		lbl.text = title
		lbl.position = Vector3(0.0, -1.30, 0.20)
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
			"in_tunnel": false,
		})


func activate_prop(prop_id: String, p_player: Node3D) -> Dictionary:
	if p_player != null:
		_player = p_player
	if prop_id == "asteroid_summit_claim":
		_active_respawn_local = Vector3(SUMMIT_LOCAL.x, SUMMIT_Y + 0.65, SUMMIT_LOCAL.z + 5.0)
		if not _summit_claimed:
			_summit_claimed = true
			AudioSfx.play_fanfare()
			summit_reached.emit(300)
			return {"kind": "summit", "bonus": 300}
		AudioSfx.play_ui_click()
		return {"kind": "summit", "bonus": 0}
	return {}


func _physics_process(delta: float) -> void:
	if not visible:
		return
	_respawn_cooldown = maxf(0.0, _respawn_cooldown - delta)
	var step_dt := 0.0 if _frozen else delta
	_anim_t += step_dt

	var ref_local_y := (_player.global_position.y - ASTEROID_ORIGIN.y) if is_instance_valid(_player) else 0.0
	if not _ufo_hover_locked:
		if is_instance_valid(_ufo_root) and absf(_ufo_root.position.y - ref_local_y) <= 250.0:
			_ufo_root.rotation.y = _anim_t * 0.65
			_ufo_root.position.y = _ufo_base_y + sin(_anim_t * 2.1) * 0.22
		if is_instance_valid(_summit_ufo_root) and absf(_summit_ufo_root.position.y - ref_local_y) <= 250.0:
			_summit_ufo_root.rotation.y = _anim_t * 0.72
			_summit_ufo_root.position.y = _summit_ufo_base_y + sin(_anim_t * 2.1 + 1.1) * 0.22
	if is_instance_valid(_summit_beacon_orb):
		_summit_beacon_orb.position.y = 2.2 + sin(_anim_t * 2.6) * 0.26

	# Animate playable asteroid chunks every tick nearby (|dy|<=120m) and staggered in 4 slices when far!
	if not _frozen and step_dt > 0.0001:
		_debris_sync_slice = (_debris_sync_slice + 1) % 4
		for ci: int in range(_chunks.size()):
			var c: Dictionary = _chunks[ci]
			if float(c["spd"]) <= 0.0001:
				continue
			var base_p := c["base_pos"] as Vector3
			if absf(base_p.y - ref_local_y) > 120.0 and (ci % 4 != _debris_sync_slice):
				continue
			var body := c["body"] as StaticBody3D
			var old_pos := c["pos"] as Vector3
			var last_t := float(c.get("last_t", _anim_t - step_dt))
			var dt_c := maxf(_anim_t - last_t, 0.0001)
			c["last_t"] = _anim_t
			var new_pos := base_p + _eval_chunk_offset(c, _anim_t)
			var vel := (new_pos - old_pos) / dt_c
			c["pos"] = new_pos
			c["vel"] = vel
			body.position = new_pos
			body.constant_linear_velocity = vel

		# Animate all 2,560+ ambient drifting shards smoothly (all nearby every frame, far staggered in 4 slices!)
		for di: int in range(_debris_items.size()):
			var it := _debris_items[di]
			var dy_p := absf((it["base"] as Vector3).y - ref_local_y)
			if dy_p <= 165.0 or (di % 4 == _debris_sync_slice):
				_apply_debris_transform(it, _anim_t)

	if is_instance_valid(_player):
		var pp := _player.global_position
		if _respawn_cooldown <= 0.0 and pp.y <= ABYSS_DEATH_Y:
			_respawn_cooldown = 1.2
			var start_pad_local := ARRIVAL_LOCAL + Vector3(0.0, 0.25, -11.5)
			_active_respawn_local = start_pad_local
			var dest := ASTEROID_ORIGIN + start_pad_local
			_player.global_position = dest
			if "velocity" in _player:
				_player.set("velocity", Vector3.ZERO)
			if _player.has_method("reset_physics_interpolation"):
				_player.call("reset_physics_interpolation")
			AudioSfx.play_pipe_warp()
			abyss_fall_respawned.emit()


func get_game_stations_count() -> int:
	return _game_stations.size()


func get_game_station(gid: String) -> Dictionary:
	for gs: Dictionary in _game_stations:
		if str(gs["id"]) == gid:
			return gs
	return {}


func get_playable_chunks_count() -> int:
	return _chunks.size()


func get_debris_count() -> int:
	return _debris_items.size()


func get_total_floating_pieces_count() -> int:
	return _chunks.size() + _debris_items.size()


func get_routes_summary() -> Dictionary:
	var small_n := 0; var long_n := 0; var large_n := 0
	var max_small_run := 0; var cur_run := 0
	for c: Dictionary in _chunks:
		match str(c["kind"]):
			"small":
				small_n += 1; cur_run += 1; max_small_run = maxi(max_small_run, cur_run)
			"long":
				long_n += 1; cur_run = 0
			_:
				large_n += 1; cur_run = 0
	return {"small": small_n, "long": long_n, "large": large_n, "max_small_run": max_small_run, "edges": _jump_edges.size()}


func get_tunnels_count() -> int:
	return _tunnels.size()


func get_craters_count() -> int:
	return _craters.size()


func get_chasms_count() -> int:
	return _chasms.size()


func get_hills_count() -> int:
	return _climbing_hills.size()


func get_geysers_count() -> int:
	return _geysers.size()


func get_arrival_ufo_node() -> Node3D:
	return _ufo_root


func get_summit_ufo_node() -> Node3D:
	return _summit_ufo_root
