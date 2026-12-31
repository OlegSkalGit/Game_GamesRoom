extends Node3D

# Grand Subterranean Volcanic Fortress & Magma Catacomb Dungeon (Y ≈ -62 .. -22m, ~400m Cavern Span):
# - Strictly culled unless player warps into Lava (y < -36m)
# - 10 Entry Crypts & Citadel Chambers reached randomly from the 20 crimson Labyrinth Portals
# - Vaulted stone-brick corridors with lancet magma-view windows, overhead arches, corner keep towers,
#   sunken lava crypts (-58.2m), chasm viaducts, towering magma cascades (-30m -> -61.8m), and high battlements (-41m)
# - Giant cavernous dome (-20..-30m) with 115 basalt pillars, 220 stalactites, 360 rising magma bubbles & 65+ hazards
# - 10 Outer Bastion Exit Sanctuaries returning the player to random open spots inside BasementLabyrinth

signal lava_hazard_hit(reason: String)
signal exit_to_dungeon_requested

const LAVA_SEA_Y := -61.8
const LAVA_DEATH_Y := -59.1
const START_Y := -55.0
const CAVERN_RADIUS := 196.0

var _player: Node3D
var _entry_spots: Array[Vector3] = []
var _entry_yaws: Array[float] = []
var _active_entry_pos: Vector3 = Vector3(25.0, START_Y + 0.16, 0.0)
var _active_entry_yaw: float = 0.0
var _exit_portals: Array[Dictionary] = [] # {"pos": Vector3, "ring": Node3D}
var _elev_bounds: Vector2 = Vector2(START_Y, START_Y)
var _bubbles: Array[Dictionary] = []
var _hazards: Array[Dictionary] = []

var _bubble_mm: MultiMeshInstance3D
var _hazard_mm: MultiMeshInstance3D
var _embers_particles: GPUParticles3D
var _lava_mat: ShaderMaterial
var _lava_sea_mat: ShaderMaterial
var _bubble_mat: ShaderMaterial
var _hazard_mat: ShaderMaterial
var _rock_mat: StandardMaterial3D
var _dungeon_mat: StandardMaterial3D
var _light_pool: Array[OmniLight3D] = []
var _portal_lights: Array[Dictionary] = []
var _exit_spinners: Array[Node3D] = []
var _protected_spans: Array[Dictionary] = [] # {"a": Vector3, "b": Vector3, "r": float}

const AltarBuilder = preload("res://scripts/world/minigame_altar_builder.gd")

var _anim_t: float = 0.0
var _hit_cooldown: float = 0.0
var _exit_cooldown: float = 0.0
var _built: bool = false
var _frozen: bool = false
var _game_altars: Dictionary = {}


func is_built() -> bool:
	return _built


func prepare_lazy(p_player: Node3D) -> void:
	_player = p_player
	visible = false
	set_process(false)
	set_physics_process(false)


func ensure_built() -> void:
	if not _built:
		build_lava_realm(_player)


func build_lava_realm(p_player: Node3D) -> void:
	if _built:
		if p_player != null:
			_player = p_player
		return
	_built = true
	_player = p_player
	_rock_mat = _make_basalt_rock_material()
	_dungeon_mat = _make_dungeon_masonry_material()
	_build_cavern_shell_and_sea()
	_build_dungeon_fortress_and_portals()
	_build_mountain_formations()
	_build_rising_bubbles()
	_build_flying_hazards()
	_build_embers_particles()
	_build_light_pool()
	visible = false
	set_process(false)
	set_physics_process(false)


func get_cavern_radius() -> float:
	return CAVERN_RADIUS


func get_entry_spots() -> Array[Vector3]:
	ensure_built()
	return _entry_spots


func get_exit_portals() -> Array[Dictionary]:
	ensure_built()
	return _exit_portals


func get_active_entry_pos() -> Vector3:
	ensure_built()
	return _active_entry_pos


func get_hazards_count() -> int:
	ensure_built()
	return _hazards.size()


func get_bubbles_count() -> int:
	ensure_built()
	return _bubbles.size()


func get_elevation_bounds() -> Vector2:
	ensure_built()
	return _elev_bounds


func set_frozen(frozen: bool) -> void:
	_frozen = frozen


func get_game_altars_count() -> int:
	ensure_built()
	return _game_altars.size()


func activate_game_altar(aid: String, _p_player: Node3D = null) -> Dictionary:
	if not _game_altars.has(aid):
		return {}
	var info: Dictionary = _game_altars[aid]
	var first_time := not bool(info["used"])
	if first_time:
		AltarBuilder.set_altar_used(info, true)
	return {
		"ok": true,
		"id": aid,
		"bonus": 75 if first_time else 0,
		"first_time": first_time,
	}


func reset_state() -> void:
	for info: Dictionary in _game_altars.values():
		AltarBuilder.set_altar_used(info, false)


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
	if is_instance_valid(_embers_particles):
		_embers_particles.visible = active
		_embers_particles.emitting = active
	if not active:
		for l: OmniLight3D in _light_pool:
			if is_instance_valid(l):
				l.light_energy = 0.0


func pick_random_entry_pos(rng_seed_offset: int = -1) -> Vector3:
	ensure_built()
	if _entry_spots.is_empty():
		return _active_entry_pos
	var idx := (rng_seed_offset % _entry_spots.size()) if rng_seed_offset >= 0 else (randi() % _entry_spots.size())
	_active_entry_pos = _entry_spots[idx] + Vector3(0.0, 0.18, 0.0)
	_active_entry_yaw = _entry_yaws[idx] if idx < _entry_yaws.size() else atan2(-_active_entry_pos.x, -_active_entry_pos.z)
	return _active_entry_pos


func enter_from_portal(p_player: Node3D) -> Vector3:
	if is_instance_valid(p_player):
		_player = p_player
	ensure_built()
	var dest := pick_random_entry_pos()
	_hit_cooldown = 1.2
	_exit_cooldown = 1.4
	if is_instance_valid(p_player):
		p_player.global_position = dest
		if "velocity" in p_player:
			p_player.set("velocity", Vector3.ZERO)
		if p_player.has_method("reset_physics_interpolation"):
			p_player.call("reset_physics_interpolation")
		if p_player.has_method("set_view_angles"):
			p_player.call("set_view_angles", _active_entry_yaw, -0.06)
	set_zone_active(true)
	return dest


func _respawn_at_lava_start(reason: String) -> void:
	if _hit_cooldown > 0.0 or not is_instance_valid(_player):
		return
	_hit_cooldown = 1.05
	_player.global_position = _active_entry_pos
	p_set_vel(Vector3.ZERO)
	if _player.has_method("set_view_angles"):
		_player.call("set_view_angles", _active_entry_yaw, -0.06)
	if _player.has_method("reset_physics_interpolation"):
		_player.call("reset_physics_interpolation")
	AudioSfx.play_horror_scare()
	lava_hazard_hit.emit(reason)


func p_set_vel(v: Vector3) -> void:
	if is_instance_valid(_player) and "velocity" in _player:
		_player.set("velocity", v)


func _make_basalt_rock_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	const BASALT := "res://assets/textures/pbr_custom/lava_basalt"
	if ResourceLoader.exists(BASALT + "/diff.png"):
		mat.albedo_texture = load(BASALT + "/diff.png") as Texture2D
		mat.normal_enabled = true
		mat.normal_texture = load(BASALT + "/nor.png") as Texture2D
		mat.normal_scale = 0.72
		mat.roughness_texture = null
		mat.roughness = 0.96
	else:
		var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		var noise := FastNoiseLite.new()
		noise.seed = 91823
		noise.frequency = 0.085
		noise.fractal_octaves = 4
		var strata := FastNoiseLite.new()
		strata.seed = 44219
		strata.frequency = 0.04
		strata.fractal_octaves = 2
		for y: int in range(128):
			for x: int in range(128):
				var n := noise.get_noise_2d(float(x), float(y))
				var s := strata.get_noise_2d(float(x) * 0.45, float(y) * 1.9)
				var fissure := clampf(1.0 - absf(n + s * 0.4) * 7.5, 0.0, 1.0)
				var base := clampf(0.76 + n * 0.24 + s * 0.16 - fissure * 0.24, 0.48, 1.0)
				img.set_pixel(x, y, Color(base * 1.06, base * 0.99, base * 0.95, 1.0))
		img.generate_mipmaps()
		mat.albedo_texture = ImageTexture.create_from_image(img)
		mat.roughness = 0.88
	mat.albedo_color = Color(0.48, 0.42, 0.40)
	mat.vertex_color_use_as_albedo = true
	mat.metallic = 0.0
	return mat


func _make_dungeon_masonry_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var brick_tex := load("res://assets/textures/python3d/stone_brick.png") as Texture2D
	if brick_tex != null:
		mat.albedo_texture = brick_tex
		if ResourceLoader.exists("res://assets/textures/python3d/stone_brick_nor.png"):
			mat.normal_enabled = true
			mat.normal_texture = load("res://assets/textures/python3d/stone_brick_nor.png") as Texture2D
			mat.normal_scale = 0.88
		if ResourceLoader.exists("res://assets/textures/python3d/stone_brick_rough.png"):
			mat.roughness_texture = load("res://assets/textures/python3d/stone_brick_rough.png") as Texture2D
			mat.roughness = 0.90
		else:
			mat.roughness = 0.82
	else:
		mat.albedo_texture = _rock_mat.albedo_texture
		mat.roughness = 0.82
	mat.albedo_color = Color.WHITE
	mat.vertex_color_use_as_albedo = true
	mat.metallic = 0.08
	return mat


func _tri_uv(v: Vector3, scale_uv: float = 0.16) -> Vector2:
	return Vector2((v.x + v.z) * scale_uv, v.y * (scale_uv * 1.25) + (v.x - v.z) * (scale_uv * 0.28))


func _emit_shaded_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col_a: Color, col_b: Color, col_c: Color, scale_uv: float = 0.16) -> void:
	st.set_color(col_a); st.set_uv(_tri_uv(a, scale_uv)); st.add_vertex(a)
	st.set_color(col_b); st.set_uv(_tri_uv(b, scale_uv)); st.add_vertex(b)
	st.set_color(col_c); st.set_uv(_tri_uv(c, scale_uv)); st.add_vertex(c)


func _rock_shade_at(p: Vector3, top_bias: float = 0.0) -> Color:
	var heat := clampf((LAVA_SEA_Y + 10.5 - p.y) / 10.5, 0.0, 1.0)
	var base := Color(0.28, 0.24, 0.26).lerp(Color(0.46, 0.40, 0.38), clampf(top_bias, 0.0, 1.0))
	var glow := Color(0.86, 0.28, 0.09)
	return base.lerp(glow, heat * heat * 0.72)


func _dungeon_shade_at(p: Vector3, top_bias: float = 0.0) -> Color:
	# Ancient blackened dungeon stone blocks lit by warm magma bounce near the floor
	var heat := clampf((LAVA_SEA_Y + 9.0 - p.y) / 9.0, 0.0, 1.0)
	var base := Color(0.26, 0.24, 0.27).lerp(Color(0.52, 0.47, 0.45), clampf(top_bias, 0.0, 1.0))
	var glow := Color(0.76, 0.30, 0.12)
	return base.lerp(glow, heat * heat * 0.54)


func _emit_box(st: SurfaceTool, col_body: StaticBody3D, center: Vector3, sz: Vector3, rot_basis: Basis = Basis.IDENTITY, make_col: bool = true, tint_top: float = 0.45, use_dungeon_col: bool = false, uv_scale: float = 0.24) -> void:
	if make_col and col_body != null:
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = sz
		cs.shape = bx
		cs.transform = Transform3D(rot_basis, center)
		col_body.add_child(cs)
	if st == null:
		return
	var h := sz * 0.5
	var pts := [
		center + rot_basis * Vector3(-h.x, -h.y, -h.z), center + rot_basis * Vector3(h.x, -h.y, -h.z),
		center + rot_basis * Vector3(h.x, h.y, -h.z), center + rot_basis * Vector3(-h.x, h.y, -h.z),
		center + rot_basis * Vector3(-h.x, -h.y, h.z), center + rot_basis * Vector3(h.x, -h.y, h.z),
		center + rot_basis * Vector3(h.x, h.y, h.z), center + rot_basis * Vector3(-h.x, h.y, h.z),
	]
	var faces := [[3, 2, 1, 0], [4, 5, 6, 7], [0, 3, 7, 4], [5, 6, 2, 1], [3, 2, 6, 7], [0, 4, 5, 1]]
	for fi: int in range(faces.size()):
		var f: Array = faces[fi]
		var is_top := (fi == 4)
		var shade_b := tint_top if is_top else (tint_top * 0.34)
		var a: Vector3 = pts[f[0]]; var b: Vector3 = pts[f[1]]; var c: Vector3 = pts[f[2]]; var d: Vector3 = pts[f[3]]
		var ca := _dungeon_shade_at(a, shade_b) if use_dungeon_col else _rock_shade_at(a, shade_b)
		var cb := _dungeon_shade_at(b, shade_b) if use_dungeon_col else _rock_shade_at(b, shade_b)
		var cc := _dungeon_shade_at(c, shade_b) if use_dungeon_col else _rock_shade_at(c, shade_b)
		var cd := _dungeon_shade_at(d, shade_b) if use_dungeon_col else _rock_shade_at(d, shade_b)
		_emit_shaded_tri(st, a, b, d, ca, cb, cd, uv_scale)
		_emit_shaded_tri(st, b, c, d, cb, cc, cd, uv_scale)


func _build_cavern_shell_and_sea() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;

void fragment() {
	vec2 uv = UV * 92.0;
	float t = TIME * 0.34;
	float w1 = sin(uv.x * 1.45 + t + cos(uv.y * 1.25 - t * 0.72));
	float w2 = cos(uv.y * 1.85 - t * 0.95 + sin(uv.x * 0.98 + t * 0.8));
	float w3 = sin((uv.x - uv.y) * 2.9 + t * 0.55);
	float crack = smoothstep(0.32, 0.90, 0.38 + 0.36 * sin((w1 + w2) * 2.2) + 0.26 * w3);
	vec3 crust = vec3(0.09, 0.022, 0.015);
	vec3 magma = vec3(0.92, 0.24, 0.03) * (0.95 + 0.58 * crack);
	vec3 hot_core = vec3(1.0, 0.66, 0.16) * pow(crack, 3.6) * 0.88;
	ALBEDO = mix(crust, magma, crack) + hot_core;
}
"""
	_lava_mat = ShaderMaterial.new()
	_lava_mat.shader = sh

	var sh_sea := Shader.new()
	sh_sea.code = sh.code.replace("cull_disabled", "cull_back")
	_lava_sea_mat = ShaderMaterial.new()
	_lava_sea_mat.shader = sh_sea

	var sea := MeshInstance3D.new()
	sea.name = "LavaSeaFloor"
	var pm := PlaneMesh.new()
	pm.size = Vector2(460.0, 460.0)
	sea.mesh = pm
	sea.material_override = _lava_sea_mat
	sea.position = Vector3(0.0, LAVA_SEA_Y, 0.0)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)

	var cav_noise := FastNoiseLite.new()
	cav_noise.seed = 55109
	cav_noise.frequency = 0.032
	cav_noise.fractal_octaves = 3

	# Monumental Vaulted Cavern Ceiling Dome (-31m rim soaring up to -19.5m zenith)
	var ceil_st := SurfaceTool.new()
	ceil_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const GRID_C := 32
	const SPAN_C := 430.0
	var c_pts: Array[Array] = []
	for iz: int in range(GRID_C + 1):
		var row: Array[Vector3] = []
		var vz := (float(iz) / float(GRID_C) - 0.5) * SPAN_C
		for ix: int in range(GRID_C + 1):
			var vx := (float(ix) / float(GRID_C) - 0.5) * SPAN_C
			var rr := Vector2(vx, vz).length()
			var dome := lerpf(-20.0, -32.5, clampf(rr / (CAVERN_RADIUS + 8.0), 0.0, 1.0))
			var ridge := cav_noise.get_noise_2d(vx * 0.72, vz * 0.72) * 5.2
			var cy := clampf(dome + ridge, -35.0, -18.5)
			row.append(Vector3(vx, cy, vz))
		c_pts.append(row)
	for iz: int in range(GRID_C):
		for ix: int in range(GRID_C):
			var a: Vector3 = c_pts[iz][ix]
			var b: Vector3 = c_pts[iz][ix + 1]
			var c: Vector3 = c_pts[iz + 1][ix]
			var d: Vector3 = c_pts[iz + 1][ix + 1]
			# Flip winding so vaulted cavern ceiling faces DOWN (-Y) into the cavern!
			_emit_shaded_tri(ceil_st, a, c, b, _rock_shade_at(a), _rock_shade_at(c), _rock_shade_at(b))
			_emit_shaded_tri(ceil_st, b, c, d, _rock_shade_at(b), _rock_shade_at(c), _rock_shade_at(d))
	ceil_st.generate_normals()
	var ceil_mi := MeshInstance3D.new()
	ceil_mi.name = "LavaCavernCeiling"
	ceil_mi.mesh = ceil_st.commit()
	ceil_mi.material_override = _rock_mat
	ceil_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ceil_mi)

	# Massive Craggy Cavern Perimeter Walls (~196m radius = ~392m across)
	var rim_st := SurfaceTool.new()
	rim_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 56
	const RINGS := 6
	var w_rings: Array[Array] = []
	for ri: int in range(RINGS + 1):
		var v := float(ri) / float(RINGS)
		var wy := lerpf(LAVA_SEA_Y - 1.5, -26.5, v)
		var ring: Array[Vector3] = []
		for si: int in range(SEGS):
			var a := float(si) / float(SEGS) * TAU
			var ca := cos(a)
			var sa := sin(a)
			var shelf := sin(v * PI * 3.0 + a * 3.0) * 4.5
			var n_off := cav_noise.get_noise_3d(ca * 42.0, wy * 1.1, sa * 42.0) * 16.0
			var rad := clampf(CAVERN_RADIUS + n_off + shelf - v * 9.0, 178.0, 218.0)
			ring.append(Vector3(ca * rad, wy, sa * rad))
		w_rings.append(ring)
	for ri: int in range(RINGS):
		for si: int in range(SEGS):
			var s1 := (si + 1) % SEGS
			var p00: Vector3 = w_rings[ri][si]
			var p10: Vector3 = w_rings[ri][s1]
			var p01: Vector3 = w_rings[ri + 1][si]
			var p11: Vector3 = w_rings[ri + 1][s1]
			_emit_shaded_tri(rim_st, p00, p01, p10, _rock_shade_at(p00), _rock_shade_at(p01), _rock_shade_at(p10))
			_emit_shaded_tri(rim_st, p01, p11, p10, _rock_shade_at(p01), _rock_shade_at(p11), _rock_shade_at(p10))
	rim_st.generate_normals()
	var wall_mi := MeshInstance3D.new()
	wall_mi.name = "LavaCavernWalls"
	wall_mi.mesh = rim_st.commit()
	wall_mi.material_override = _rock_mat
	wall_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wall_mi)


func _add_rough_rock_prism(st: SurfaceTool, center: Vector3, r_bot: float, r_top: float, height: float, sides: int, seed_v: int, top_lit: float = 0.0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var ring_b: Array[Vector3] = []
	var ring_t: Array[Vector3] = []
	var y0 := center.y - height * 0.5
	var y1 := center.y + height * 0.5
	for si: int in range(sides):
		var a := float(si) / float(sides) * TAU + rng.randf_range(-0.12, 0.12)
		var rb := r_bot * rng.randf_range(0.82, 1.18)
		var rt := r_top * rng.randf_range(0.80, 1.18)
		ring_b.append(Vector3(center.x + cos(a) * rb, y0, center.z + sin(a) * rb))
		ring_t.append(Vector3(center.x + cos(a) * rt, y1, center.z + sin(a) * rt))
	for si: int in range(sides):
		var s1 := (si + 1) % sides
		var a: Vector3 = ring_b[si]; var b: Vector3 = ring_b[s1]
		var c: Vector3 = ring_t[s1]; var d: Vector3 = ring_t[si]
		_emit_shaded_tri(st, d, a, b, _rock_shade_at(d, top_lit), _rock_shade_at(a, top_lit * 0.3), _rock_shade_at(b, top_lit * 0.3))
		_emit_shaded_tri(st, d, b, c, _rock_shade_at(d, top_lit), _rock_shade_at(b, top_lit * 0.3), _rock_shade_at(c, top_lit))
	if r_top > 0.08:
		var top_c := Vector3(center.x, y1, center.z)
		for si: int in range(sides):
			var s1 := (si + 1) % sides
			_emit_shaded_tri(st, ring_t[si], ring_t[s1], top_c, _rock_shade_at(ring_t[si], top_lit), _rock_shade_at(ring_t[s1], top_lit), _rock_shade_at(top_c, top_lit))


func _add_lava_cascade(st_casc: SurfaceTool, pos_top: Vector3, y_bot: float, width: float) -> void:
	# Glowing vertical magma waterfall ribbon (two crossed curved sheets for rich 3D parallax)
	var hw := width * 0.5
	var segs := 6
	for pass_i: int in range(2):
		var right := Vector3.RIGHT if pass_i == 0 else Vector3.FORWARD
		for si: int in range(segs):
			var v0 := float(si) / float(segs)
			var v1 := float(si + 1) / float(segs)
			var y0 := lerpf(pos_top.y, y_bot, v0)
			var y1 := lerpf(pos_top.y, y_bot, v1)
			var bulge0 := sin(v0 * PI) * 0.65
			var bulge1 := sin(v1 * PI) * 0.65
			var a := Vector3(pos_top.x, y0, pos_top.z) - right * hw + Vector3(bulge0, 0.0, 0.0)
			var b := Vector3(pos_top.x, y0, pos_top.z) + right * hw + Vector3(bulge0, 0.0, 0.0)
			var c := Vector3(pos_top.x, y1, pos_top.z) + right * hw + Vector3(bulge1, 0.0, 0.0)
			var d := Vector3(pos_top.x, y1, pos_top.z) - right * hw + Vector3(bulge1, 0.0, 0.0)
			st_casc.set_color(Color.WHITE); st_casc.set_uv(Vector2(0.0, v0)); st_casc.add_vertex(a)
			st_casc.set_color(Color.WHITE); st_casc.set_uv(Vector2(1.0, v0)); st_casc.add_vertex(b)
			st_casc.set_color(Color.WHITE); st_casc.set_uv(Vector2(0.0, v1)); st_casc.add_vertex(d)
			st_casc.set_color(Color.WHITE); st_casc.set_uv(Vector2(1.0, v0)); st_casc.add_vertex(b)
			st_casc.set_color(Color.WHITE); st_casc.set_uv(Vector2(1.0, v1)); st_casc.add_vertex(c)
			st_casc.set_color(Color.WHITE); st_casc.set_uv(Vector2(0.0, v1)); st_casc.add_vertex(d)


func _build_dungeon_fortress_and_portals() -> void:
	_entry_spots.clear()
	_entry_yaws.clear()
	_exit_portals.clear()
	_portal_lights.clear()
	_exit_spinners.clear()
	_protected_spans.clear()

	var body := StaticBody3D.new()
	body.name = "LavaDungeonCollider"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var st_stone := SurfaceTool.new()
	st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_rock := SurfaceTool.new()
	st_rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_casc := SurfaceTool.new()
	st_casc.begin(Mesh.PRIMITIVE_TRIANGLES)

	var add_foundation_pillar := func(top_pos: Vector3, top_rad: float, bot_rad: float, seed_v: int) -> void:
		var h := (top_pos.y - 0.35) - (LAVA_SEA_Y - 1.5)
		if h <= 1.0:
			return
		var mid := Vector3(top_pos.x, (LAVA_SEA_Y - 1.5) + h * 0.5, top_pos.z)
		_add_rough_rock_prism(st_rock, mid, bot_rad, top_rad, h, 8, seed_v, 0.28)

	var rng := RandomNumberGenerator.new()
	rng.seed = 77791

	var brazier_spots: Array[Vector3] = []
	var wall_torches: Array[Vector3] = []
	var chambers: Array[Dictionary] = []
	var chamber_dirs: Array[Array] = []
	var edge_hazards_meta: Array[Dictionary] = []

	_elev_bounds = Vector2(START_Y, START_Y)
	var track_y := func(y_val: float) -> void:
		_elev_bounds.x = minf(_elev_bounds.x, y_val)
		_elev_bounds.y = maxf(_elev_bounds.y, y_val)

	# Helper: build a vaulted stone-brick Dungeon Chamber (square floor + tapered crag base +
	# 4 corner masonry piers + overhead coffered stone vault canopy + corner torches)
	var build_chamber := func(pos: Vector3, half_w: float, roof_h: float, style: String, seed_v: int) -> void:
		track_y.call(pos.y)
		_protected_spans.append({"a": pos, "b": pos, "r": half_w + 3.2})
		# Thick dungeon floor flagstone slab + dark bevel trim underneath
		_emit_box(st_stone, body, pos - Vector3(0.0, 0.32, 0.0), Vector3(half_w * 2.0, 0.64, half_w * 2.0), Basis.IDENTITY, true, 0.68, true, 0.22)
		_emit_box(st_stone, null, pos - Vector3(0.0, 0.85, 0.0), Vector3(half_w * 1.65, 0.48, half_w * 1.65), Basis.IDENTITY, false, 0.22, true, 0.18)
		add_foundation_pillar.call(pos, half_w * 0.72, half_w * 1.15, seed_v)

		var yaw_c := float(seed_v % 4) * (PI * 0.25) if style == "bastion" else 0.0
		var b_rot := Basis(Vector3.UP, yaw_c)
		var corner_off := half_w - 0.68
		var corners := [
			Vector3(-corner_off, 0.0, -corner_off), Vector3(corner_off, 0.0, -corner_off),
			Vector3(-corner_off, 0.0, corner_off), Vector3(corner_off, 0.0, corner_off),
		]
		# 4 massive corner stone-brick columns supporting vaulted overhead ceiling dome
		var pier_w := 1.05 if half_w >= 4.2 else 0.82
		for ci: int in range(4):
			var cp := pos + b_rot * (corners[ci] as Vector3)
			_emit_box(st_stone, body, cp + Vector3(0.0, roof_h * 0.5, 0.0), Vector3(pier_w, roof_h, pier_w), b_rot, true, 0.42, true, 0.25)
			_emit_box(st_stone, null, cp + Vector3(0.0, 0.38, 0.0), Vector3(pier_w + 0.32, 0.76, pier_w + 0.32), b_rot, false, 0.48, true, 0.25)
			_emit_box(st_stone, null, cp + Vector3(0.0, roof_h - 0.35, 0.0), Vector3(pier_w + 0.35, 0.70, pier_w + 0.35), b_rot, false, 0.35, true, 0.25)
			if style == "crypt" or style == "citadel" or (ci % 2 == 0):
				var in_dir := -((b_rot * (corners[ci] as Vector3)).normalized())
				brazier_spots.append(cp + in_dir * 1.45)
			else:
				var in_w := -((b_rot * (corners[ci] as Vector3)).normalized())
				wall_torches.append(cp + in_w * (pier_w * 0.58) + Vector3(0.0, 2.35, 0.0))

		# Vaulted Stone Ceiling Ribbing & Roof Canopy (clear headroom = roof_h >= 4.2m)
		if style != "open_tower":
			_emit_box(st_stone, null, pos + Vector3(0.0, roof_h + 0.24, 0.0), Vector3(half_w * 2.05, 0.48, half_w * 2.05), b_rot, false, 0.28, true, 0.20)
			# Cross stone vault beams underneath ceiling
			_emit_box(st_stone, null, pos + Vector3(0.0, roof_h - 0.26, 0.0), Vector3(half_w * 1.92, 0.52, 0.85), b_rot, false, 0.25, true, 0.24)
			_emit_box(st_stone, null, pos + Vector3(0.0, roof_h - 0.26, 0.0), Vector3(0.85, 0.52, half_w * 1.92), b_rot, false, 0.25, true, 0.24)
		else:
			# Battlemented stone keep roof frame (open central skyward vault view)
			for side_s: Vector3 in [Vector3(0.0, 0.0, -corner_off), Vector3(0.0, 0.0, corner_off)]:
				_emit_box(st_stone, null, pos + b_rot * side_s + Vector3(0.0, roof_h + 0.20, 0.0), Vector3(half_w * 2.0, 0.50, 0.82), b_rot, false, 0.34, true, 0.22)
			for side_x: Vector3 in [Vector3(-corner_off, 0.0, 0.0), Vector3(corner_off, 0.0, 0.0)]:
				_emit_box(st_stone, null, pos + b_rot * side_x + Vector3(0.0, roof_h + 0.20, 0.0), Vector3(0.82, 0.50, half_w * 2.0), b_rot, false, 0.34, true, 0.22)

		if half_w >= 4.2:
			_portal_lights.append({
				"pos": pos + Vector3(0.0, minf(roof_h - 0.8, 3.2), 0.0),
				"col": Color(1.0, 0.46, 0.16) if style != "crypt" else Color(1.0, 0.32, 0.10),
				"energy": 3.4,
			})

	# Helper: build a Dungeon Passage / Viaduct connecting Chamber i0 -> Chamber i1
	# mode = "corridor" (arched stone-brick corridor walls + lancet windows + overhead vault ribs & ceiling),
	#      = "gallery"  (colonnaded arched bridge with stone roof arcade),
	#      = "viaduct"  (narrow weathered stone bridge with low battlements + open magma chasm hazards)
	var connect_chambers := func(i0: int, i1: int, mode: String, has_hazard: bool = false) -> void:
		var c0: Dictionary = chambers[i0]
		var c1: Dictionary = chambers[i1]
		var p0_c: Vector3 = c0["pos"]
		var p1_c: Vector3 = c1["pos"]
		var flat_d := Vector3(p1_c.x - p0_c.x, 0.0, p1_c.z - p0_c.z)
		var flat_len := flat_d.length()
		if flat_len < 3.0:
			return
		var fwd_flat := flat_d / flat_len
		var trim0 := float(c0["half_w"]) - 0.45
		var trim1 := float(c1["half_w"]) - 0.45
		var p0 := p0_c + fwd_flat * trim0
		var p1 := p1_c - fwd_flat * trim1
		var dv := p1 - p0
		var span_len := dv.length()
		if span_len < 1.2:
			return

		while chamber_dirs.size() < chambers.size():
			chamber_dirs.append([])
		chamber_dirs[i0].append(fwd_flat)
		chamber_dirs[i1].append(-fwd_flat)

		var width := 3.0 if mode == "corridor" else (2.45 if mode == "gallery" else 1.75)
		_protected_spans.append({"a": p0, "b": p1, "r": width + 3.2})

		var fwd := dv / span_len
		var right := fwd.cross(Vector3.UP).normalized()
		var up := right.cross(fwd).normalized()
		var basis_r := Basis(right, up, -fwd)
		var mid := (p0 + p1) * 0.5

		# Carve jumpable molten chasms into longer open viaduct spans (gap 2.65-2.75m < 5m jump reach)
		var gap_u: Array[float] = []
		var gap_half_u := 0.0
		if mode == "viaduct" and span_len >= 22.0 and absf(p1.y - p0.y) <= 4.5:
			if span_len >= 34.0:
				gap_u = [0.36, 0.66]
				gap_half_u = (2.65 * 0.5) / span_len
			else:
				gap_u = [0.50]
				gap_half_u = (2.75 * 0.5) / span_len

		var deck_segs: Array[Vector2] = []
		var seg_a := -0.3 / span_len
		var seg_end := 1.0 + 0.3 / span_len
		for gu: float in gap_u:
			deck_segs.append(Vector2(seg_a, gu - gap_half_u))
			seg_a = gu + gap_half_u
		deck_segs.append(Vector2(seg_a, seg_end))

		for sg: Vector2 in deck_segs:
			var s_len := (sg.y - sg.x) * span_len
			if s_len <= 0.4:
				continue
			var s_mid := p0.lerp(p1, (sg.x + sg.y) * 0.5)
			_emit_box(st_stone, body, s_mid - up * 0.28, Vector3(width, 0.56, s_len), basis_r, true, 0.68, true, 0.24)
			_emit_box(st_stone, null, s_mid - up * 0.78, Vector3(width * 0.72, 0.52, maxf(s_len - 0.3, 0.4)), basis_r, false, 0.20, true, 0.20)

		# Carved stone stairs whenever height changes cleanly (> 0.6m vertical change)
		var dy_abs := absf(p1.y - p0.y)
		if dy_abs > 0.65:
			var n_steps := clampi(int(round(dy_abs / 0.26)), 5, 24)
			var step_b := Basis(Vector3.UP, atan2(fwd.x, fwd.z))
			var step_d := (span_len / float(n_steps)) * 1.15
			for si: int in range(n_steps):
				var u := (float(si) + 0.5) / float(n_steps)
				var in_gap := false
				for gu: float in gap_u:
					if absf(u - gu) < gap_half_u * 1.15:
						in_gap = true
						break
				if in_gap:
					continue
				var sp := p0.lerp(p1, u)
				_emit_box(st_stone, null, sp - Vector3(0.0, 0.04, 0.0), Vector3(width * 0.92, 0.20, step_d), step_b, false, 0.72, true, 0.26)

		# Ruined jump hurdles across enclosed corridors & galleries
		if (mode == "corridor" or mode == "gallery") and span_len >= 18.0:
			var h_pos := p0.lerp(p1, 0.45) + up * 0.36
			_emit_box(st_stone, body, h_pos, Vector3(width - 0.55, 0.72, 0.78), basis_r, true, 0.56, true, 0.26)

		var bay_len := 5.2
		var n_bays := maxi(1, int(floor(span_len / bay_len)))
		var step_z := span_len / float(n_bays)
		var side_off := width * 0.5 - 0.22

		if mode == "corridor" or mode == "gallery":
			var wall_h := 3.95
			# Low continuous parapet curbs along both sides so enclosed dungeon passages guide cleanly without clipping camera
			for sgn: float in [-1.0, 1.0]:
				var curb_p := mid + right * (sgn * side_off) + up * 0.48
				_emit_box(st_stone, body, curb_p, Vector3(0.42, 0.96, span_len), basis_r, true, 0.45, true, 0.25)

			# Overhead vault roof & cornice lintels framing arched lancet windows over the magma chasm
			var roof_sz := Vector3(width + 0.35, 0.44, span_len + 0.4) if mode == "corridor" else Vector3(width * 0.72, 0.36, span_len)
			_emit_box(st_stone, null, mid + up * (wall_h + 0.22), roof_sz, basis_r, false, 0.28, true, 0.20)

			for bi: int in range(n_bays + 1):
				var u := float(bi) / float(n_bays)
				var bp := p0.lerp(p1, u)
				# Masonry pilaster columns & overhead arched vault rib every ~5.2m
				for sgn: float in [-1.0, 1.0]:
					var col_p := bp + right * (sgn * side_off) + up * (wall_h * 0.5)
					_emit_box(st_stone, body if (bi > 0 and bi < n_bays) else null, col_p, Vector3(0.58, wall_h, 0.76), basis_r, bi > 0 and bi < n_bays, 0.38, true, 0.26)
				_emit_box(st_stone, null, bp + up * (wall_h - 0.14), Vector3(width + 0.18, 0.46, 0.68), basis_r, false, 0.26, true, 0.24)
				if bi < n_bays:
					var bay_mid := p0.lerp(p1, (float(bi) + 0.5) / float(n_bays))
					# Top window lintels on both walls & central vaulted beam
					for sgn: float in [-1.0, 1.0]:
						if mode == "corridor":
							_emit_box(st_stone, null, bay_mid + right * (sgn * side_off) + up * (wall_h - 0.52), Vector3(0.40, 0.95, step_z - 0.62), basis_r, false, 0.32, true, 0.26)
						if (bi + (1 if sgn > 0.0 else 0)) % 2 == 0:
							wall_torches.append(bay_mid + right * (sgn * (side_off - 0.35)) + up * 2.25)
			if span_len >= 18.0:
				_portal_lights.append({"pos": mid + up * 2.6, "col": Color(1.0, 0.48, 0.18), "energy": 2.9})
		else:
			# Dramatic Chasm Viaduct: weathered stone battlement teeth + underside stone support piers
			for bi: int in range(n_bays):
				var cu := (float(bi) + 0.5) / float(n_bays)
				var in_gap := false
				for gu: float in gap_u:
					if absf(cu - gu) < gap_half_u * 1.2:
						in_gap = true
						break
				var bp := p0.lerp(p1, cu)
				if not in_gap and bi % 3 == 0:
					for sgn: float in [-1.0, 1.0]:
						_emit_box(st_stone, null, bp + right * (sgn * (width * 0.5 - 0.10)) + up * 0.26, Vector3(0.20, 0.50, 0.95), basis_r, false, 0.52, true, 0.26)
				if not in_gap and bi == n_bays / 2 and span_len >= 16.0:
					add_foundation_pillar.call(bp - up * 0.5, 1.15, 2.35, 5100 + i0 * 31 + i1)

		if has_hazard and span_len >= 12.0:
			var n_haz := 3 if span_len >= 34.0 else (2 if span_len >= 18.0 else 1)
			for hi: int in range(n_haz):
				var hu := (0.24 + float(hi) * 0.26) if n_haz == 3 else (0.34 + float(hi) * 0.32 if n_haz == 2 else 0.5)
				var hp := p0.lerp(p1, hu) + up * 1.22
				edge_hazards_meta.append({
					"anchor": hp,
					"axis": right if ((i0 + i1 + hi) % 2 == 0) else (right * 0.78 + fwd * 0.62).normalized(),
					"kind": "pendulum" if ((i0 + hi) % 2 == 0) else "drifter",
					"amp": rng.randf_range(3.2, 4.6),
					"spd": rng.randf_range(2.35, 3.30),
					"rad": rng.randf_range(0.82, 1.02),
				})
		for gu: float in gap_u:
			var gp := p0.lerp(p1, gu)
			edge_hazards_meta.append({
				"anchor": gp + Vector3(0.0, -3.2, 0.0),
				"axis": Vector3.UP,
				"kind": "geyser",
				"amp": 5.3,
				"spd": rng.randf_range(1.65, 2.25),
				"rad": 0.74,
			})

	# === LAYOUT THE 30-CHAMBER SUBTERRANEAN FORTRESS GRAPH (Diameter ~300m, Y = -58.2m .. -41.0m) ===
	# Ring 0 (indices 0..7): Inner Citadel Octagon (r = 25m, Y alternating -55.0 & -49.2)
	const INNER_N := 8
	for k: int in range(INNER_N):
		var a := float(k) * (TAU / float(INNER_N))
		var pos := Vector3(cos(a) * 25.0, START_Y if (k % 2 == 0) else -49.2, sin(a) * 25.0)
		chambers.append({"pos": pos, "half_w": 4.6, "style": "citadel"})
		build_chamber.call(pos, 4.6, 5.2, "citadel", 1100 + k)

	# Ring 1 (indices 8..19): 12 Mid-Dungeon Crypts & Crossroad Halls (r = 68..92m, Y = -58.2 .. -46.8)
	const MID_N := 12
	var mid_heights: Array[float] = [-58.2, -52.5, -47.0, -56.4, -50.8, -58.0, -46.8, -53.8, -57.9, -49.5, -55.4, -48.2]
	var mid_radii: Array[float] = [74.0, 86.0, 72.0, 90.0, 78.0, 84.0, 70.0, 88.0, 75.0, 91.0, 73.0, 85.0]
	for k: int in range(MID_N):
		var a := float(k) * (TAU / float(MID_N)) + (0.14 if k % 2 == 1 else -0.09)
		var r_m: float = mid_radii[k]
		var y_m: float = mid_heights[k]
		var style_m := "crypt" if y_m <= -56.0 else "vault"
		var pos := Vector3(cos(a) * r_m, y_m, sin(a) * r_m)
		chambers.append({"pos": pos, "half_w": 5.4, "style": style_m})
		build_chamber.call(pos, 5.4, 5.0, style_m, 2200 + k)

	# Ring 2 (indices 20..29): 10 Outer Fortress Bastion Sanctuaries (r = 124..148m, Y = -57.6 .. -41.0)
	const OUTER_N := 10
	var outer_heights: Array[float] = [-41.2, -57.2, -45.5, -54.0, -41.0, -57.6, -44.2, -51.5, -42.0, -56.2]
	var outer_radii: Array[float] = [138.0, 128.0, 146.0, 132.0, 142.0, 126.0, 145.0, 134.0, 140.0, 130.0]
	for k: int in range(OUTER_N):
		var a := float(k) * (TAU / float(OUTER_N)) + 0.08 * sin(float(k) * 1.7)
		var r_o: float = outer_radii[k]
		var y_o: float = outer_heights[k]
		var style_o := "open_tower" if y_o >= -46.0 else "bastion"
		var pos := Vector3(cos(a) * r_o, y_o, sin(a) * r_o)
		chambers.append({"pos": pos, "half_w": 5.8, "style": style_o})
		build_chamber.call(pos, 5.8, 5.4, style_o, 3300 + k)

	# Connect Inner Citadel Ring around the glowing Central Caldera
	for k: int in range(INNER_N):
		var k_next := (k + 1) % INNER_N
		connect_chambers.call(k, k_next, "corridor", k % 2 == 1)

	# Connect Inner Citadel -> Mid Dungeon Wings (enclosed vaulted corridors + galleries)
	for m: int in range(MID_N):
		var mid_idx := INNER_N + m
		var inner_idx := int(round(float(m) * float(INNER_N) / float(MID_N))) % INNER_N
		var passage_mode := "corridor" if (m % 2 == 0) else "gallery"
		connect_chambers.call(inner_idx, mid_idx, passage_mode, m % 2 == 1)
		# Mid-ring lateral dungeon passages linking neighboring crypts/halls into true maze loops
		var m_next := INNER_N + ((m + 1) % MID_N)
		var loop_mode := "corridor" if (m % 3 != 2) else "viaduct"
		connect_chambers.call(mid_idx, m_next, loop_mode, true)

	# Connect Mid Dungeon -> 10 Outer Fortress Bastion Exit Sanctuaries (+ outer ring bridges)
	for o: int in range(OUTER_N):
		var out_idx := INNER_N + MID_N + o
		var m_primary := INNER_N + int(round(float(o) * float(MID_N) / float(OUTER_N))) % MID_N
		var m_alt := INNER_N + ((int(round(float(o) * float(MID_N) / float(OUTER_N))) + 1) % MID_N)
		connect_chambers.call(m_primary, out_idx, "corridor" if (o % 2 == 0) else "viaduct", true)
		connect_chambers.call(m_alt, out_idx, "viaduct" if (o % 2 == 0) else "gallery", true)
		if o % 2 == 0:
			var o_next := INNER_N + MID_N + ((o + 1) % OUTER_N)
			connect_chambers.call(out_idx, o_next, "viaduct", true)

	# Populate 10 diverse Spawn Entry Alcoves deep in Inner Citadel & deepest Sunken Crypts (all Y < -45.0)
	var entry_indices: Array[int] = [0, 1, 2, 3, 4, 5, 6, 7, 11, 15]
	for ei: int in range(entry_indices.size()):
		var ch_i: int = entry_indices[ei]
		var ep: Vector3 = chambers[ch_i]["pos"]
		_entry_spots.append(ep)
		# Face outward toward the mid/outer dungeon wings so the player immediately sees the grand halls!
		var look_out := atan2(-ep.x, -ep.z)
		_entry_yaws.append(look_out)

	# Place 12 volcanic Minigame Altars in clear side nooks across all Mid Ring crypts (indices 8..19)
	_game_altars.clear()
	var altar_corners: Array[Vector3] = [
		Vector3(2.9, 0.0, 2.9),
		Vector3(-2.9, 0.0, 2.9),
		Vector3(2.9, 0.0, -2.9),
		Vector3(-2.9, 0.0, -2.9),
	]
	for mi: int in range(MID_N):
		var ch_idx := INNER_N + mi
		var ch_pos: Vector3 = chambers[ch_idx]["pos"]
		var dirs: Array = chamber_dirs[ch_idx] if ch_idx < chamber_dirs.size() else []
		var best_off := altar_corners[mi % 4]
		var best_score := -1.0
		for cand: Vector3 in altar_corners:
			var cn := Vector2(cand.x, cand.z).normalized()
			var min_align := 2.0
			for dv_v in dirs:
				var d2 := dv_v as Vector3
				min_align = minf(min_align, 1.0 - maxf(0.0, cn.dot(Vector2(d2.x, d2.z).normalized())))
			if min_align > best_score:
				best_score = min_align
				best_off = cand
		var aid := "lava_game_altar_%d" % mi
		var a_info := AltarBuilder.create_altar(
			self, ch_pos + best_off, aid, ConfigManager.t("prop_lava_game_altar"),
			Color(1.0, 0.38, 0.14), Color(0.96, 0.78, 0.28), Color(0.14, 0.08, 0.08)
		)
		a_info["phase"] = float(mi) * 0.78
		_game_altars[aid] = a_info

	# Populate 10 Ornate Ancient Stone Sanctuary Exit Portals on Outer Fortress Bastions (r = 126..146m)
	var exit_arch_mat := StandardMaterial3D.new()
	exit_arch_mat.albedo_color = Color(0.16, 0.88, 0.78, 0.66)
	exit_arch_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	exit_arch_mat.emission_enabled = true
	exit_arch_mat.emission = Color(0.18, 0.92, 0.80)
	exit_arch_mat.emission_energy_multiplier = 2.6
	exit_arch_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var exit_ring_mat := StandardMaterial3D.new()
	exit_ring_mat.albedo_color = Color(0.38, 0.94, 0.72)
	exit_ring_mat.emission_enabled = true
	exit_ring_mat.emission = Color(0.32, 0.94, 0.68)
	exit_ring_mat.emission_energy_multiplier = 2.4

	for o: int in range(OUTER_N):
		var out_idx := INNER_N + MID_N + o
		var exit_c: Vector3 = chambers[out_idx]["pos"]
		var r_dir := Vector3(exit_c.x, 0.0, exit_c.z).normalized()
		var side_dir := Vector3(-r_dir.z, 0.0, r_dir.x)
		var arch_pos := exit_c + r_dir * 2.2
		var arch_basis := Basis(Vector3.UP, atan2(side_dir.x, side_dir.z))
		_emit_box(st_stone, null, arch_pos + side_dir * 1.55 + Vector3(0.0, 1.85, 0.0), Vector3(0.68, 3.7, 0.76), arch_basis, false, 0.35, true, 0.25)
		_emit_box(st_stone, null, arch_pos - side_dir * 1.55 + Vector3(0.0, 1.85, 0.0), Vector3(0.68, 3.7, 0.76), arch_basis, false, 0.35, true, 0.25)
		_emit_box(st_stone, null, arch_pos + Vector3(0.0, 3.85, 0.0), Vector3(4.1, 0.72, 0.92), arch_basis, false, 0.42, true, 0.24)
		_build_exit_portal(o, arch_pos, arch_basis, exit_arch_mat, exit_ring_mat)
		_portal_lights.append({"pos": arch_pos + Vector3(0.0, 2.4, 0.0), "col": Color(0.24, 1.0, 0.84), "energy": 4.4})

	# Central Erupting Obsidian Caldera Peak (r <= 11m) + 8 Dramatic Overhead Lava Aqueduct Waterfalls!
	_add_rough_rock_prism(st_rock, Vector3(0.0, -47.0, 0.0), 10.5, 4.8, 33.0, 10, 9901, 0.30)
	_add_rough_rock_prism(st_rock, Vector3(4.2, -52.5, -3.5), 6.2, 2.8, 22.0, 7, 9902, 0.25)
	_add_rough_rock_prism(st_rock, Vector3(-4.6, -54.0, 3.2), 5.8, 2.4, 19.0, 7, 9903, 0.25)

	var cascade_angles: Array[float] = [0.4, 1.2, 2.0, 2.8, 3.6, 4.4, 5.1, 5.9]
	for ci: int in range(cascade_angles.size()):
		var ca: float = cascade_angles[ci]
		var r_ca := 112.0 if (ci % 2 == 0) else 54.0
		var y_ca := -31.5 if (ci % 2 == 0) else -33.5
		var sp_p := Vector3(cos(ca) * r_ca, y_ca, sin(ca) * r_ca)
		var out_dir := Vector3(cos(ca), 0.0, sin(ca))
		var b_sp := Basis(Vector3.UP, atan2(out_dir.x, out_dir.z))
		# Stone-brick aqueduct spout framing each glowing magma fall
		_emit_box(st_stone, null, sp_p - out_dir * 2.2 + Vector3(0.0, 0.9, 0.0), Vector3(3.2, 2.2, 5.8), b_sp, false, 0.34, true, 0.22)
		_add_lava_cascade(st_casc, sp_p, LAVA_SEA_Y - 0.5, 2.4)
		_portal_lights.append({"pos": Vector3(sp_p.x, -53.0, sp_p.z), "col": Color(1.0, 0.38, 0.08), "energy": 3.8})

	# Store hazards generated along chasm viaducts
	_hazards.clear()
	for hm: Dictionary in edge_hazards_meta:
		var anc: Vector3 = hm["anchor"]
		_hazards.append({
			"kind": hm["kind"],
			"anchor": anc,
			"axis": hm["axis"],
			"amp": float(hm["amp"]),
			"spd": float(hm["spd"]),
			"phase": rng.randf() * TAU,
			"rad": float(hm["rad"]),
			"pos": anc,
		})

	for tp_s: Vector3 in wall_torches:
		_emit_box(st_stone, null, tp_s - Vector3(0.0, 0.24, 0.0), Vector3(0.24, 0.44, 0.24), Basis.IDENTITY, false, 0.25, true, 0.30)

	st_stone.generate_normals()
	var masonry_mi := MeshInstance3D.new()
	masonry_mi.name = "LavaDungeonMasonryMesh"
	masonry_mi.mesh = st_stone.commit()
	masonry_mi.material_override = _dungeon_mat
	masonry_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(masonry_mi)

	st_rock.generate_normals()
	var rock_sub_mi := MeshInstance3D.new()
	rock_sub_mi.name = "LavaFoundationRocksMesh"
	rock_sub_mi.mesh = st_rock.commit()
	rock_sub_mi.material_override = _rock_mat
	rock_sub_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rock_sub_mi)

	var casc_mesh := st_casc.commit()
	if casc_mesh and casc_mesh.get_surface_count() > 0:
		var casc_sh := Shader.new()
		casc_sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
void fragment() {
	vec2 uv = vec2(UV.x * 2.6, UV.y * 3.8 - TIME * 0.55);
	float s1 = sin(uv.x * 3.2 + sin(uv.y * 2.1) * 0.8);
	float s2 = cos(uv.y * 4.4 - TIME * 0.7 + uv.x * 1.9);
	float edge = 1.0 - smoothstep(0.32, 0.50, abs(UV.x - 0.5));
	float flow = smoothstep(-0.3, 0.85, 0.55 * s1 + 0.45 * s2) * (0.45 + 0.55 * edge);
	vec3 crust = vec3(0.16, 0.03, 0.015);
	vec3 molten = mix(vec3(0.92, 0.24, 0.03), vec3(1.0, 0.68, 0.16), pow(flow, 1.8));
	ALBEDO = mix(crust, molten, 0.35 + 0.65 * flow);
}
"""
		var casc_mat := ShaderMaterial.new()
		casc_mat.shader = casc_sh
		var casc_mi := MeshInstance3D.new()
		casc_mi.name = "LavaCascadesMesh"
		casc_mi.mesh = casc_mesh
		casc_mi.material_override = casc_mat
		casc_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(casc_mi)

	# Dungeon Stone Fire Braziers & Glowing Wall Torches
	if not brazier_spots.is_empty():
		var br_base_m := CylinderMesh.new()
		br_base_m.top_radius = 0.38; br_base_m.bottom_radius = 0.26; br_base_m.height = 0.72; br_base_m.radial_segments = 7
		br_base_m.material = _rock_mat
		var br_mm := MultiMesh.new()
		br_mm.transform_format = MultiMesh.TRANSFORM_3D
		br_mm.mesh = br_base_m
		br_mm.instance_count = brazier_spots.size()

		var ember_mat := StandardMaterial3D.new()
		ember_mat.albedo_color = Color(1.0, 0.40, 0.08)
		ember_mat.emission_enabled = true; ember_mat.emission = Color(1.0, 0.34, 0.05); ember_mat.emission_energy_multiplier = 2.0
		var em_m := SphereMesh.new(); em_m.radius = 0.26; em_m.height = 0.24; em_m.radial_segments = 8; em_m.rings = 4
		em_m.material = ember_mat
		var em_mm := MultiMesh.new()
		em_mm.transform_format = MultiMesh.TRANSFORM_3D
		em_mm.mesh = em_m
		em_mm.instance_count = brazier_spots.size() + wall_torches.size()

		for bi: int in range(brazier_spots.size()):
			var bp := brazier_spots[bi]
			br_mm.set_instance_transform(bi, Transform3D(Basis.IDENTITY, bp + Vector3(0.0, 0.36, 0.0)))
			em_mm.set_instance_transform(bi, Transform3D(Basis.IDENTITY, bp + Vector3(0.0, 0.76, 0.0)))
		for ti: int in range(wall_torches.size()):
			var tp := wall_torches[ti]
			em_mm.set_instance_transform(brazier_spots.size() + ti, Transform3D(Basis.IDENTITY.scaled(Vector3(0.58, 1.10, 0.58)), tp))

		var br_mmi := MultiMeshInstance3D.new()
		br_mmi.name = "LavaBraziersMultiMesh"
		br_mmi.multimesh = br_mm
		br_mmi.visibility_range_end = 195.0
		br_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(br_mmi)

		var em_mmi := MultiMeshInstance3D.new()
		em_mmi.name = "LavaBrazierCoalsMultiMesh"
		em_mmi.multimesh = em_mm
		em_mmi.visibility_range_end = 195.0
		em_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(em_mmi)


func _is_clear_of_bridges(xz: Vector2, min_margin: float) -> bool:
	if xz.length() < 13.0:
		return false
	for sp: Dictionary in _protected_spans:
		var a3: Vector3 = sp["a"]
		var b3: Vector3 = sp["b"]
		var a := Vector2(a3.x, a3.z)
		var b := Vector2(b3.x, b3.z)
		var ab := b - a
		var len2 := ab.length_squared()
		var t := clampf((xz - a).dot(ab) / len2, 0.0, 1.0) if len2 > 0.001 else 0.0
		var closest := a + ab * t
		if xz.distance_to(closest) < float(sp["r"]) + min_margin:
			return false
	return true


func _build_jagged_spire_mesh(bottom_r: float, top_r: float, sides: int, seed_v: int, is_stalactite: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	const RINGS := 5
	var rings: Array[Array] = []
	for ri: int in range(RINGS + 1):
		var v := float(ri) / float(RINGS)
		var y := (v - 0.5) if not is_stalactite else (0.5 - v)
		var base_rad := lerpf(bottom_r, top_r, pow(v, 0.85))
		var row: Array[Vector3] = []
		var twist := float(ri) * 0.16
		for si: int in range(sides):
			var a := float(si) / float(sides) * TAU + twist
			var rr := base_rad * rng.randf_range(0.76, 1.24)
			row.append(Vector3(cos(a) * rr, y, sin(a) * rr))
		rings.append(row)
	for ri: int in range(RINGS):
		var v0 := float(ri) / float(RINGS)
		var v1 := float(ri + 1) / float(RINGS)
		var c0 := Color(0.46, 0.18, 0.07).lerp(Color(0.20, 0.17, 0.18), clampf(v0 * 1.4, 0.0, 1.0)) if not is_stalactite else Color(0.18, 0.15, 0.16).lerp(Color(0.28, 0.20, 0.18), v0)
		var c1 := Color(0.46, 0.18, 0.07).lerp(Color(0.20, 0.17, 0.18), clampf(v1 * 1.4, 0.0, 1.0)) if not is_stalactite else Color(0.18, 0.15, 0.16).lerp(Color(0.28, 0.20, 0.18), v1)
		for si: int in range(sides):
			var s1 := (si + 1) % sides
			var p00: Vector3 = rings[ri][si]; var p10: Vector3 = rings[ri][s1]
			var p01: Vector3 = rings[ri + 1][si]; var p11: Vector3 = rings[ri + 1][s1]
			if not is_stalactite:
				_emit_shaded_tri(st, p01, p00, p10, c1, c0, c0, 0.95)
				_emit_shaded_tri(st, p01, p10, p11, c1, c0, c1, 0.95)
			else:
				_emit_shaded_tri(st, p00, p01, p10, c0, c1, c0, 0.95)
				_emit_shaded_tri(st, p10, p01, p11, c0, c1, c1, 0.95)
	st.generate_normals()
	return st.commit()


func _build_mountain_formations() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 661133

	# 1. Towering Basalt Crag Pillars rising out of the Magma Sea between fortress wings (115 spires)
	var spire_tfs: Array[Transform3D] = []
	for pi: int in range(360):
		if spire_tfs.size() >= 115:
			break
		var a := rng.randf() * TAU
		var rr := rng.randf_range(28.0, CAVERN_RADIUS - 16.0)
		var p2 := Vector2(cos(a) * rr, sin(a) * rr)
		var rad := rng.randf_range(2.2, 5.8)
		if not _is_clear_of_bridges(p2, rad + 1.2):
			continue
		var tall := rng.randf() < 0.46
		var h := rng.randf_range(26.0, 39.0) if tall else rng.randf_range(10.0, 22.0)
		var y_c := (LAVA_SEA_Y - 1.0) + h * 0.5
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(rad, h, rad * rng.randf_range(0.75, 1.2)))
		spire_tfs.append(Transform3D(b, Vector3(p2.x, y_c, p2.y)))

	if not spire_tfs.is_empty():
		var spire_mesh := _build_jagged_spire_mesh(1.0, 0.40, 7, 1077, false)
		spire_mesh.surface_set_material(0, _rock_mat)
		var sm_mm := MultiMesh.new()
		sm_mm.transform_format = MultiMesh.TRANSFORM_3D
		sm_mm.mesh = spire_mesh
		sm_mm.instance_count = spire_tfs.size()
		for i: int in range(spire_tfs.size()):
			sm_mm.set_instance_transform(i, spire_tfs[i])
		var sp_mmi := MultiMeshInstance3D.new()
		sp_mmi.name = "LavaRockPillarsMultiMesh"
		sp_mmi.multimesh = sm_mm
		sp_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sp_mmi)

	# 2. Hanging Mountain Cavern Stalactites descending from the vaulted ceiling (220 formations)
	var stal_tfs: Array[Transform3D] = []
	for si: int in range(220):
		var a := rng.randf() * TAU
		var rr := sqrt(rng.randf()) * (CAVERN_RADIUS - 10.0)
		var vx := cos(a) * rr
		var vz := sin(a) * rr
		var ceil_y := lerpf(-20.5, -31.5, clampf(rr / (CAVERN_RADIUS + 8.0), 0.0, 1.0))
		var len_h := rng.randf_range(4.2, 11.5)
		if ceil_y - len_h < -35.8:
			len_h = maxf(2.6, ceil_y + 35.8)
		var rad := rng.randf_range(0.65, 2.25)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(rad, len_h, rad * rng.randf_range(0.78, 1.22)))
		stal_tfs.append(Transform3D(b, Vector3(vx, ceil_y - len_h * 0.45, vz)))

	if not stal_tfs.is_empty():
		var stal_mesh := _build_jagged_spire_mesh(1.0, 0.06, 6, 2077, true)
		stal_mesh.surface_set_material(0, _rock_mat)
		var st_mm := MultiMesh.new()
		st_mm.transform_format = MultiMesh.TRANSFORM_3D
		st_mm.mesh = stal_mesh
		st_mm.instance_count = stal_tfs.size()
		for i: int in range(stal_tfs.size()):
			st_mm.set_instance_transform(i, stal_tfs[i])
		var st_mmi := MultiMeshInstance3D.new()
		st_mmi.name = "LavaStalactitesMultiMesh"
		st_mmi.multimesh = st_mm
		st_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(st_mmi)


func _build_exit_portal(idx: int, pos: Vector3, gate_basis: Basis, arch_mat: Material, ring_mat: Material) -> void:
	var root := Node3D.new()
	root.name = "LavaToDungeonExit_%d" % idx
	root.position = pos
	root.basis = gate_basis
	add_child(root)

	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 1.28; dm.bottom_radius = 1.28; dm.height = 0.14; dm.radial_segments = 16
	disc.mesh = dm; disc.material_override = arch_mat; disc.position = Vector3(0.0, 1.72, 0.0)
	disc.rotation.x = PI * 0.5
	disc.visibility_range_end = 210.0
	root.add_child(disc)

	var spinner := Node3D.new()
	spinner.position = Vector3(0.0, 1.72, 0.0)
	root.add_child(spinner)
	var seg_m := PrismMesh.new(); seg_m.size = Vector3(0.24, 0.36, 0.10); seg_m.material = ring_mat
	for si: int in range(6):
		var a := float(si) * (TAU / 6.0)
		var smi := MeshInstance3D.new(); smi.mesh = seg_m
		smi.position = Vector3(cos(a) * 1.38, sin(a) * 1.38, 0.0)
		smi.rotation.z = a + PI * 0.5
		smi.visibility_range_end = 210.0
		spinner.add_child(smi)
	_exit_spinners.append(spinner)

	var trig := StaticBody3D.new()
	trig.collision_layer = 2; trig.collision_mask = 0
	trig.position = Vector3(0.0, 1.5, 0.0)
	var cs := CollisionShape3D.new(); var sp := SphereShape3D.new(); sp.radius = 1.55; cs.shape = sp
	trig.add_child(cs)
	trig.set_meta("interact_id", "lava_exit_%d" % idx)
	trig.set_meta("interact_title", ConfigManager.t("prop_lava_exit"))
	root.add_child(trig)

	_exit_portals.append({"pos": pos, "ring": spinner})


func _build_rising_bubbles() -> void:
	_bubbles.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 445511
	for bi: int in range(360):
		var p := Vector2.ZERO
		for _t: int in range(10):
			var cand := Vector2(rng.randf_range(-175.0, 175.0), rng.randf_range(-175.0, 175.0))
			if cand.length() < 14.0 or cand.length() > 176.0:
				continue
			var safe_pad := true
			for ep: Vector3 in _entry_spots:
				if cand.distance_to(Vector2(ep.x, ep.z)) < 5.5:
					safe_pad = false; break
			if safe_pad:
				for xp: Dictionary in _exit_portals:
					var xpv: Vector3 = xp["pos"]
					if cand.distance_to(Vector2(xpv.x, xpv.z)) < 4.5:
						safe_pad = false; break
			if safe_pad:
				p = cand; break
		_bubbles.append({
			"x": p.x,
			"z": p.y,
			"rad": rng.randf_range(0.30, 0.72),
			"spd": rng.randf_range(4.4, 8.8),
			"y_max": rng.randf_range(-56.5, -45.5),
			"phase": rng.randf_range(0.0, 18.0),
			"y": LAVA_SEA_Y,
		})

	var sm := _build_magma_boulder_mesh()
	_bubble_mat = _make_magma_bubble_material(1.85)
	sm.surface_set_material(0, _bubble_mat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = sm
	mm.instance_count = _bubbles.size()
	for bi: int in range(_bubbles.size()):
		var b: Dictionary = _bubbles[bi]
		var span := float(b["y_max"]) - LAVA_SEA_Y
		mm.set_instance_transform(bi, Transform3D(Basis.IDENTITY, Vector3(float(b["x"]), LAVA_SEA_Y, float(b["z"]))))
		mm.set_instance_custom_data(bi, Color(float(b["phase"]), float(b["spd"]), span, float(b["rad"])))
	_bubble_mm = MultiMeshInstance3D.new()
	_bubble_mm.name = "LavaBubblesMultiMesh"
	_bubble_mm.multimesh = mm
	_bubble_mm.visibility_range_end = 195.0
	_bubble_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bubble_mm)


func _make_magma_bubble_material(glow_mult: float = 1.85) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform float glow_strength = 1.85;
uniform float u_anim_t = 0.0;
varying vec4 v_col;
void vertex() {
	float phase = INSTANCE_CUSTOM.x;
	float spd = INSTANCE_CUSTOM.y;
	float span = max(INSTANCE_CUSTOM.z, 0.01);
	float rad = INSTANCE_CUSTOM.w;
	float cur_y = mod(u_anim_t * spd + phase, span);
	float ang = u_anim_t * 1.4 + float(INSTANCE_ID) * 0.7;
	float ca = cos(ang);
	float sa = sin(ang);
	vec3 sv = VERTEX * vec3(rad * 0.85, rad * 1.38, rad * 0.85);
	VERTEX = vec3(ca * sv.x + sa * sv.z, sv.y + cur_y, -sa * sv.x + ca * sv.z);
	vec3 sn = NORMAL;
	NORMAL = vec3(ca * sn.x + sa * sn.z, sn.y, -sa * sn.x + ca * sn.z);
	v_col = COLOR;
}
void fragment() {
	float glow = smoothstep(0.45, 0.96, v_col.r);
	ALBEDO = mix(v_col.rgb, vec3(0.24, 0.20, 0.21), 1.0 - glow);
	ROUGHNESS = mix(0.88, 0.25, glow);
	EMISSION = vec3(1.0, 0.34, 0.05) * glow * glow_strength;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("glow_strength", glow_mult)
	return mat


func _make_magma_hazard_material(glow_mult: float = 1.70) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform float glow_strength = 1.70;
uniform float u_anim_t = 0.0;
varying vec4 v_col;
void vertex() {
	float amp_s = INSTANCE_CUSTOM.x;
	float spd = INSTANCE_CUSTOM.y;
	float phase = INSTANCE_CUSTOM.z;
	float kind = INSTANCE_CUSTOM.w;
	float ph = u_anim_t * spd + phase;
	float ay = u_anim_t * 2.4 + float(INSTANCE_ID);
	float ax = u_anim_t * 1.6;
	float cy = cos(ay); float sy = sin(ay);
	float cx = cos(ax); float sx = sin(ax);
	// Match Basis(UP, ay) * Basis(RIGHT, ax)
	vec3 rv = vec3(VERTEX.x, cx * VERTEX.y - sx * VERTEX.z, sx * VERTEX.y + cx * VERTEX.z);
	VERTEX = vec3(cy * rv.x + sy * rv.z, rv.y, -sy * rv.x + cy * rv.z);
	vec3 rn = vec3(NORMAL.x, cx * NORMAL.y - sx * NORMAL.z, sx * NORMAL.y + cx * NORMAL.z);
	NORMAL = vec3(cy * rn.x + sy * rn.z, rn.y, -sy * rn.x + cy * rn.z);
	if (kind > 1.5) {
		float dy = max(0.0, sin(ph)) * amp_s;
		vec3 up_l = (inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
		VERTEX += up_l * dy;
	} else {
		float dx = sin(ph) * amp_s;
		float y_w = abs(cos(ph)) * ((kind < 0.5) ? -0.85 : 0.55);
		vec3 up_l = (inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
		VERTEX += vec3(dx, 0.0, 0.0) + up_l * y_w;
	}
	v_col = COLOR;
}
void fragment() {
	float glow = smoothstep(0.45, 0.96, v_col.r);
	ALBEDO = mix(v_col.rgb, vec3(0.24, 0.20, 0.21), 1.0 - glow);
	ROUGHNESS = mix(0.88, 0.25, glow);
	EMISSION = vec3(1.0, 0.34, 0.05) * glow * glow_strength;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("glow_strength", glow_mult)
	return mat


func _make_magma_rock_material(glow_mult: float = 1.65) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform float glow_strength = 1.65;
varying vec4 v_col;
void vertex() { v_col = COLOR; }
void fragment() {
	float glow = smoothstep(0.45, 0.96, v_col.r);
	ALBEDO = mix(v_col.rgb, vec3(0.24, 0.20, 0.21), 1.0 - glow);
	ROUGHNESS = mix(0.88, 0.25, glow);
	EMISSION = vec3(1.0, 0.34, 0.05) * glow * glow_strength;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("glow_strength", glow_mult)
	return mat


func _build_magma_boulder_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_ico := SphereMesh.new()
	base_ico.radius = 1.0; base_ico.height = 1.85; base_ico.radial_segments = 7; base_ico.rings = 4
	var arr := base_ico.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var noise := FastNoiseLite.new()
	noise.seed = 33117; noise.frequency = 1.65
	var displaced: PackedVector3Array = PackedVector3Array()
	displaced.resize(verts.size())
	var v_cols: Array[Color] = []
	v_cols.resize(verts.size())
	for i: int in range(verts.size()):
		var v: Vector3 = verts[i]
		var n := noise.get_noise_3d(v.x * 1.4, v.y * 1.4, v.z * 1.4)
		displaced[i] = v * (0.86 + n * 0.36)
		var hot := smoothstep(0.06, -0.22, n)
		v_cols[i] = Color(0.14, 0.08, 0.08).lerp(Color(1.0, 0.36, 0.06), hot)
	for tri: int in range(0, idxs.size(), 3):
		var i0 := idxs[tri]; var i1 := idxs[tri + 1]; var i2 := idxs[tri + 2]
		_emit_shaded_tri(st, displaced[i0], displaced[i1], displaced[i2], v_cols[i0], v_cols[i1], v_cols[i2])
	st.generate_normals()
	return st.commit()


func _build_flying_hazards() -> void:
	if _hazards.is_empty():
		return
	var hm := _build_magma_boulder_mesh()
	_hazard_mat = _make_magma_hazard_material(1.70)
	hm.surface_set_material(0, _hazard_mat)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = hm
	mm.instance_count = _hazards.size()
	for hi: int in range(_hazards.size()):
		var h: Dictionary = _hazards[hi]
		var anc: Vector3 = h["anchor"]
		var ax_n := (h["axis"] as Vector3).normalized()
		var hr := maxf(float(h["rad"]), 0.001)
		var kind_s := str(h["kind"])
		var kind_f := 2.0 if kind_s == "geyser" else (0.0 if kind_s == "pendulum" else 1.0)
		var base_b := Basis.IDENTITY
		if kind_f < 1.5:
			var up_ref := Vector3.UP if absf(ax_n.y) < 0.95 else Vector3.RIGHT
			var z_b := ax_n.cross(up_ref).normalized()
			var y_b := z_b.cross(ax_n).normalized()
			base_b = Basis(ax_n, y_b, z_b)
		mm.set_instance_transform(hi, Transform3D(base_b.scaled(Vector3.ONE * hr), anc))
		mm.set_instance_custom_data(hi, Color(float(h["amp"]) / hr, float(h["spd"]), float(h["phase"]), kind_f))
	_hazard_mm = MultiMeshInstance3D.new()
	_hazard_mm.name = "LavaHazardsMultiMesh"
	_hazard_mm.multimesh = mm
	_hazard_mm.visibility_range_end = 195.0
	_hazard_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_hazard_mm)


func _build_embers_particles() -> void:
	_embers_particles = GPUParticles3D.new()
	_embers_particles.name = "LavaEmbersParticles"
	_embers_particles.amount = 420
	_embers_particles.lifetime = 5.2
	_embers_particles.preprocess = 2.0
	_embers_particles.position = Vector3(0.0, LAVA_SEA_Y + 2.0, 0.0)
	_embers_particles.visibility_aabb = AABB(Vector3(-175.0, -4.0, -175.0), Vector3(350.0, 44.0, 350.0))
	_embers_particles.emitting = false
	_embers_particles.visible = false

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(145.0, 1.5, 145.0)
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 24.0
	pm.initial_velocity_min = 2.6
	pm.initial_velocity_max = 6.0
	pm.gravity = Vector3(0.0, 0.4, 0.0)
	_embers_particles.process_material = pm

	var em := QuadMesh.new(); em.size = Vector2(0.14, 0.20)
	var e_mat := StandardMaterial3D.new()
	e_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	e_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	e_mat.albedo_color = Color(1.0, 0.56, 0.16)
	em.material = e_mat
	_embers_particles.draw_pass_1 = em
	add_child(_embers_particles)


func _build_light_pool() -> void:
	var up_magma := DirectionalLight3D.new()
	up_magma.name = "LavaMagmaUpLight"
	up_magma.rotation_degrees = Vector3(58.0, -35.0, 0.0)
	up_magma.light_color = Color(1.0, 0.46, 0.16)
	up_magma.light_energy = 1.25
	up_magma.shadow_enabled = false
	add_child(up_magma)

	var top_fill := DirectionalLight3D.new()
	top_fill.name = "LavaCavernTopFill"
	top_fill.rotation_degrees = Vector3(-68.0, 145.0, 0.0)
	top_fill.light_color = Color(0.55, 0.62, 0.78)
	top_fill.light_energy = 0.62
	top_fill.shadow_enabled = false
	add_child(top_fill)

	_light_pool.clear()
	for i: int in range(8):
		var ol := OmniLight3D.new()
		ol.name = "LavaLight_%d" % i
		ol.light_color = Color(1.0, 0.45, 0.15)
		ol.light_energy = 0.0
		ol.omni_range = 32.0 if i == 0 else 28.0
		ol.shadow_enabled = false
		add_child(ol)
		_light_pool.append(ol)


func _physics_process(delta: float) -> void:
	if not visible or _frozen:
		return
	_anim_t += delta
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_exit_cooldown = maxf(0.0, _exit_cooldown - delta)

	var p_pos := _player.global_position if is_instance_valid(_player) else _active_entry_pos
	if _bubble_mat:
		_bubble_mat.set_shader_parameter("u_anim_t", _anim_t)
	if _hazard_mat:
		_hazard_mat.set_shader_parameter("u_anim_t", _anim_t)

	for bi: int in range(_bubbles.size()):
		var b: Dictionary = _bubbles[bi]
		if _hit_cooldown <= 0.0 and is_instance_valid(_player):
			var dx := float(b["x"]) - p_pos.x
			var dz := float(b["z"]) - p_pos.z
			var hit_r := float(b["rad"]) + 0.34
			if dx * dx + dz * dz < hit_r * hit_r:
				var span := float(b["y_max"]) - LAVA_SEA_Y
				var cur_y := LAVA_SEA_Y + fposmod(_anim_t * float(b["spd"]) + float(b["phase"]), span)
				b["y"] = cur_y
				var bp := Vector3(float(b["x"]), cur_y, float(b["z"]))
				if bp.distance_to(p_pos + Vector3(0.0, 0.7, 0.0)) < hit_r:
					_respawn_at_lava_start("bubble")
					return

	for hi: int in range(_hazards.size()):
		var h: Dictionary = _hazards[hi]
		if _hit_cooldown <= 0.0 and is_instance_valid(_player):
			var anc: Vector3 = h["anchor"]
			var max_r := float(h["amp"]) + float(h["rad"]) + 2.2
			if anc.distance_squared_to(p_pos) > max_r * max_r:
				continue
			var ph := _anim_t * float(h["spd"]) + float(h["phase"])
			var ax: Vector3 = h["axis"]
			var new_p: Vector3
			if str(h["kind"]) == "geyser":
				new_p = anc + Vector3(0.0, maxf(0.0, sin(ph)) * float(h["amp"]), 0.0)
			else:
				new_p = anc + ax * (sin(ph) * float(h["amp"])) + Vector3(0.0, absf(cos(ph)) * (-0.85 if h["kind"] == "pendulum" else 0.55), 0.0)
			h["pos"] = new_p
			if new_p.distance_to(p_pos + Vector3(0.0, 0.85, 0.0)) < float(h["rad"]) + 0.38:
				_respawn_at_lava_start("hazard")
				return

	if _hit_cooldown <= 0.0 and is_instance_valid(_player) and p_pos.y <= LAVA_DEATH_Y:
		_respawn_at_lava_start("magma")
		return

	for sp: Node3D in _exit_spinners:
		if is_instance_valid(sp):
			sp.rotate_object_local(Vector3.FORWARD, delta * 2.2)

	for ga: Dictionary in _game_altars.values():
		var cr: Node3D = ga.get("crystal")
		if is_instance_valid(cr):
			cr.rotate_y(delta * 1.75)
			cr.position.y = float(ga["base_y"]) + sin(_anim_t * 2.8 + float(ga["phase"])) * 0.11

	if _exit_cooldown <= 0.0 and is_instance_valid(_player):
		for ep: Dictionary in _exit_portals:
			var epos: Vector3 = ep["pos"]
			if Vector2(p_pos.x - epos.x, p_pos.z - epos.z).length() <= 1.55 and absf(p_pos.y - epos.y) <= 2.2:
				_exit_cooldown = 1.6
				exit_to_dungeon_requested.emit()
				return

	# Slot 0 carries warm player torchlight; slots 1..7 track nearest halls, cascades & portals
	if not _light_pool.is_empty():
		var p_light := _light_pool[0]
		p_light.global_position = p_pos + Vector3(0.0, 2.4, 0.0)
		p_light.light_color = Color(1.0, 0.58, 0.28)
		p_light.light_energy = 1.85
	var slots := maxi(0, _light_pool.size() - 1)
	var best_d: Array[float] = []
	var best_i: Array[int] = []
	best_d.resize(slots); best_i.resize(slots)
	for s_i: int in range(slots):
		best_d[s_i] = 1e9; best_i[s_i] = -1
	for pi: int in range(_portal_lights.size()):
		var d2 := (_portal_lights[pi]["pos"] as Vector3).distance_squared_to(p_pos)
		for k: int in range(slots):
			if d2 < best_d[k]:
				for s: int in range(slots - 1, k, -1):
					best_d[s] = best_d[s - 1]; best_i[s] = best_i[s - 1]
				best_d[k] = d2; best_i[k] = pi
				break
	for li: int in range(slots):
		var ol := _light_pool[li + 1]
		var idx: int = best_i[li]
		if idx >= 0:
			var pl: Dictionary = _portal_lights[idx]
			ol.global_position = pl["pos"]
			ol.light_color = pl["col"]
			ol.light_energy = float(pl["energy"])
		else:
			ol.light_energy = 0.0
