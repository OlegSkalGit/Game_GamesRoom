extends Node3D

# Volcanic Mountain Cavern Dungeon (Y ≈ -62 .. -30m), strictly culled unless player warps into Lava (y < -36m):
# - 10 Entry Stone Terraces reached randomly from the 20 crimson Labyrinth Portals
# - Carved basalt ridges, rough stone bridges & cliff steps supported by rock pillars reaching down into the magma sea
# - Multi-level mountain canyon terrain with irregular cavern walls, domed ceiling, 78 rock columns, 145 stalactites & embers
# - 260 bubbling magma spheres & 40 flying jagged volcanic magma boulders over chasms
# - 10 Ancient Stone Archway Exit Portals returning player to random open spots inside the Labyrinth

signal lava_hazard_hit(reason: String)
signal exit_to_dungeon_requested

const LAVA_SEA_Y := -61.8
const LAVA_DEATH_Y := -59.1
const START_Y := -55.0

var _player: Node3D
var _entry_spots: Array[Vector3] = []
var _active_entry_pos: Vector3 = Vector3(18.0, START_Y + 0.15, 0.0)
var _exit_portals: Array[Dictionary] = [] # {"pos": Vector3, "ring": Node3D}
var _elev_bounds: Vector2 = Vector2(START_Y, START_Y)
var _bubbles: Array[Dictionary] = []
var _hazards: Array[Dictionary] = []

var _bubble_mm: MultiMeshInstance3D
var _hazard_mm: MultiMeshInstance3D
var _embers_particles: GPUParticles3D
var _lava_mat: ShaderMaterial
var _rock_mat: StandardMaterial3D
var _light_pool: Array[OmniLight3D] = []
var _portal_lights: Array[Dictionary] = []
var _exit_spinners: Array[Node3D] = []
var _protected_spans: Array[Dictionary] = [] # {"a": Vector3, "b": Vector3, "r": float}

var _anim_t: float = 0.0
var _hit_cooldown: float = 0.0
var _exit_cooldown: float = 0.0
var _built: bool = false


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
	_build_cavern_shell_and_sea()
	_build_courses_bridges_and_portals()
	_build_mountain_formations()
	_build_rising_bubbles()
	_build_flying_hazards()
	_build_embers_particles()
	_build_light_pool()
	visible = false
	set_process(false)
	set_physics_process(false)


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
	_active_entry_pos = _entry_spots[idx] + Vector3(0.0, 0.16, 0.0)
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
		var out_ang := atan2(-dest.x, -dest.z)
		if p_player.has_method("set_view_angles"):
			p_player.call("set_view_angles", out_ang, -0.10)
	set_zone_active(true)
	return dest


func _respawn_at_lava_start(reason: String) -> void:
	if _hit_cooldown > 0.0 or not is_instance_valid(_player):
		return
	_hit_cooldown = 1.05
	_player.global_position = _active_entry_pos
	if "velocity" in _player:
		p_set_vel(Vector3.ZERO)
	if _player.has_method("set_view_angles"):
		_player.call("set_view_angles", atan2(-_active_entry_pos.x, -_active_entry_pos.z), -0.10)
	if _player.has_method("reset_physics_interpolation"):
		_player.call("reset_physics_interpolation")
	AudioSfx.play_horror_scare()
	lava_hazard_hit.emit(reason)


func p_set_vel(v: Vector3) -> void:
	if is_instance_valid(_player) and "velocity" in _player:
		_player.set("velocity", v)


func _make_basalt_rock_material() -> StandardMaterial3D:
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
	var tex := ImageTexture.create_from_image(img)

	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.albedo_color = Color.WHITE
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.86
	mat.metallic = 0.05
	return mat


func _tri_uv(v: Vector3) -> Vector2:
	return Vector2((v.x + v.z) * 0.14, v.y * 0.18 + (v.x - v.z) * 0.04)


func _emit_shaded_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col_a: Color, col_b: Color, col_c: Color) -> void:
	st.set_color(col_a); st.set_uv(_tri_uv(a)); st.add_vertex(a)
	st.set_color(col_b); st.set_uv(_tri_uv(b)); st.add_vertex(b)
	st.set_color(col_c); st.set_uv(_tri_uv(c)); st.add_vertex(c)


func _rock_shade_at(p: Vector3, top_bias: float = 0.0) -> Color:
	# Textured volcanic mountain basalt + warm upward magma glow near sea level
	var heat := clampf((LAVA_SEA_Y + 9.5 - p.y) / 9.5, 0.0, 1.0)
	var base := Color(0.32, 0.28, 0.29).lerp(Color(0.50, 0.44, 0.41), clampf(top_bias, 0.0, 1.0))
	var glow := Color(0.84, 0.28, 0.09)
	return base.lerp(glow, heat * heat * 0.78)


func _build_cavern_shell_and_sea() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;

void fragment() {
	vec2 uv = UV * 52.0;
	float t = TIME * 0.30;
	float w1 = sin(uv.x * 1.45 + t + cos(uv.y * 1.25 - t * 0.72));
	float w2 = cos(uv.y * 1.85 - t * 0.95 + sin(uv.x * 0.98 + t * 0.8));
	float w3 = sin((uv.x - uv.y) * 2.9 + t * 0.55);
	float crack = smoothstep(0.32, 0.90, 0.38 + 0.36 * sin((w1 + w2) * 2.2) + 0.26 * w3);
	vec3 crust = vec3(0.10, 0.025, 0.018);
	vec3 magma = vec3(0.90, 0.24, 0.03) * (0.95 + 0.55 * crack);
	vec3 hot_core = vec3(1.0, 0.64, 0.14) * pow(crack, 3.8) * 0.85;
	ALBEDO = mix(crust, magma, crack) + hot_core;
}
"""
	_lava_mat = ShaderMaterial.new()
	_lava_mat.shader = sh

	var sea := MeshInstance3D.new()
	sea.name = "LavaSeaFloor"
	var pm := PlaneMesh.new()
	pm.size = Vector2(280.0, 280.0)
	sea.mesh = pm
	sea.material_override = _lava_mat
	sea.position = Vector3(0.0, LAVA_SEA_Y, 0.0)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)

	var cav_noise := FastNoiseLite.new()
	cav_noise.seed = 55109
	cav_noise.frequency = 0.048
	cav_noise.fractal_octaves = 3

	# Rugged Mountain Cavern Ceiling Vault (-37.5m ridges up to -27.5m cavernous domes)
	var ceil_st := SurfaceTool.new()
	ceil_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const GRID_C := 26
	const SPAN_C := 240.0
	var c_pts: Array[Array] = []
	for iz: int in range(GRID_C + 1):
		var row: Array[Vector3] = []
		var vz := (float(iz) / float(GRID_C) - 0.5) * SPAN_C
		for ix: int in range(GRID_C + 1):
			var vx := (float(ix) / float(GRID_C) - 0.5) * SPAN_C
			var rr := Vector2(vx, vz).length()
			var dome := lerpf(-28.5, -36.5, clampf(rr / 112.0, 0.0, 1.0))
			var ridge := cav_noise.get_noise_2d(vx * 0.85, vz * 0.85) * 4.2
			var cy := clampf(dome + ridge, -38.4, -26.8)
			row.append(Vector3(vx, cy, vz))
		c_pts.append(row)
	for iz: int in range(GRID_C):
		for ix: int in range(GRID_C):
			var p00: Vector3 = c_pts[iz][ix]
			var p10: Vector3 = c_pts[iz][ix + 1]
			var p01: Vector3 = c_pts[iz + 1][ix]
			var p11: Vector3 = c_pts[iz + 1][ix + 1]
			var ca := Color(0.28, 0.21, 0.22)
			var cb := Color(0.36, 0.25, 0.23)
			_emit_shaded_tri(ceil_st, p00, p01, p10, ca, ca, cb)
			_emit_shaded_tri(ceil_st, p10, p01, p11, cb, ca, ca)
	ceil_st.generate_normals()
	var ceil_mi := MeshInstance3D.new()
	ceil_mi.name = "LavaCavernCeiling"
	ceil_mi.mesh = ceil_st.commit()
	ceil_mi.material_override = _rock_mat
	ceil_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ceil_mi)

	# Jagged Perimeter Mountain Cliffs (36 segments x 8 vertical rock strata rings)
	var rim_st := SurfaceTool.new()
	rim_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 36
	const RINGS := 8
	var w_rings: Array[Array] = []
	for ri: int in range(RINGS + 1):
		var v := float(ri) / float(RINGS)
		var wy := lerpf(LAVA_SEA_Y - 1.5, -28.0, v)
		var ring: Array[Vector3] = []
		for si: int in range(SEGS):
			var a := float(si) / float(SEGS) * TAU
			var ca := cos(a)
			var sa := sin(a)
			var shelf := sin(v * PI * 3.0 + a * 2.0) * 3.2
			var n_off := cav_noise.get_noise_3d(ca * 32.0, wy * 1.4, sa * 32.0) * 11.5
			var rad := clampf(106.0 + n_off + shelf - v * 6.5, 93.0, 124.0)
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


func _build_courses_bridges_and_portals() -> void:
	_entry_spots.clear()
	_exit_portals.clear()
	_portal_lights.clear()
	_exit_spinners.clear()
	_protected_spans.clear()

	var body := StaticBody3D.new()
	body.name = "LavaBridgesCollider"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var st_stone := SurfaceTool.new()
	st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)

	var add_box := func(col_body: StaticBody3D, center: Vector3, sz: Vector3, rot_basis: Basis = Basis.IDENTITY, make_col: bool = true, tint_top: float = 0.45) -> void:
		if make_col and col_body != null:
			var cs := CollisionShape3D.new()
			var bx := BoxShape3D.new()
			bx.size = sz
			cs.shape = bx
			cs.transform = Transform3D(rot_basis, center)
			col_body.add_child(cs)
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
			var shade_b := tint_top if is_top else (tint_top * 0.25)
			var a: Vector3 = pts[f[0]]; var b: Vector3 = pts[f[1]]; var c: Vector3 = pts[f[2]]; var d: Vector3 = pts[f[3]]
			var ca := _rock_shade_at(a, shade_b); var cb := _rock_shade_at(b, shade_b)
			var cc := _rock_shade_at(c, shade_b); var cd := _rock_shade_at(d, shade_b)
			_emit_shaded_tri(st_stone, a, b, d, ca, cb, cd)
			_emit_shaded_tri(st_stone, b, c, d, cb, cc, cd)

	var add_cliff_pillar := func(top_pos: Vector3, top_rad: float, bot_rad: float, seed_v: int) -> void:
		var h := (top_pos.y - 0.15) - (LAVA_SEA_Y - 1.5)
		if h <= 1.0:
			return
		var mid := Vector3(top_pos.x, (LAVA_SEA_Y - 1.5) + h * 0.5, top_pos.z)
		_add_rough_rock_prism(st_stone, mid, bot_rad, top_rad, h, 8, seed_v, 0.25)

	var rng := RandomNumberGenerator.new()
	rng.seed = 77791

	var add_bridge_span := func(p0: Vector3, p1: Vector3, width: float, with_steps: bool = false) -> void:
		_protected_spans.append({"a": p0, "b": p1, "r": width + 2.8})
		var dv := p1 - p0
		var span_len := dv.length()
		if span_len < 0.4:
			return
		var mid := (p0 + p1) * 0.5
		var fwd := dv / span_len
		var right := fwd.cross(Vector3.UP).normalized() if absf(fwd.y) < 0.96 else Vector3.RIGHT
		var up := right.cross(fwd).normalized()
		var basis_r := Basis(right, up, -fwd)
		# Main solid walkable rock deck & rough tapered stone keel underneath
		add_box.call(body, mid - up * 0.22, Vector3(width, 0.44, span_len), basis_r, true, 0.65)
		add_box.call(null, mid - up * 0.58, Vector3(width * 0.68, 0.42, span_len * 0.96), basis_r, false, 0.18)
		# Broken weathered stone curb stones along intermittent edges (looks carved into cliffside)
		var curb_n := maxi(2, int(span_len / 2.2))
		for ci: int in range(curb_n):
			if rng.randf() < 0.42:
				var cu := (float(ci) + 0.5) / float(curb_n)
				var side := -1.0 if (ci % 2 == 0) else 1.0
				var cp := p0.lerp(p1, cu) + right * (side * (width * 0.5 - 0.06)) + up * 0.08
				add_box.call(null, cp, Vector3(0.14, rng.randf_range(0.14, 0.28), rng.randf_range(0.65, 1.35)), basis_r, false, 0.45)
		if with_steps:
			var n_steps := clampi(int(round(span_len / 0.72)), 4, 14)
			var step_b := Basis(Vector3.UP, atan2(fwd.x, fwd.z))
			for si: int in range(n_steps):
				var u := (float(si) + 0.5) / float(n_steps)
				var sp := p0.lerp(p1, u)
				add_box.call(null, sp - Vector3(0.0, 0.06, 0.0), Vector3(width * 0.96, 0.18, (span_len / float(n_steps)) * 1.12), step_b, false, 0.72)

	# Portal materials for 10 Ancient Stone Archways with Emerald-Cyan Dungeon Exits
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

	const SPOKE_COUNT := 10
	var mid_hubs: Array[Vector3] = []
	var brazier_spots: Array[Vector3] = []
	_elev_bounds = Vector2(START_Y, START_Y)
	var track_y := func(v: Vector3) -> void:
		_elev_bounds.x = minf(_elev_bounds.x, v.y)
		_elev_bounds.y = maxf(_elev_bounds.y, v.y)

	for k: int in range(SPOKE_COUNT):
		var ang := float(k) * (TAU / float(SPOKE_COUNT))
		var r_dir := Vector3(cos(ang), 0.0, sin(ang))
		var side_dir := Vector3(-sin(ang), 0.0, cos(ang))
		var go_high_first := (k % 2 == 1)

		# 1) Entry Basalt Cliff Terrace + stone pillar foundation into magma
		var entry_c := r_dir * 16.5 + Vector3(0.0, START_Y, 0.0)
		add_box.call(body, entry_c - Vector3(0.0, 0.24, 0.0), Vector3(4.2, 0.48, 4.2), Basis.IDENTITY, true, 0.68)
		add_cliff_pillar.call(entry_c, 2.35, 3.65, 1100 + k)
		_protected_spans.append({"a": entry_c, "b": entry_c, "r": 5.2})
		_entry_spots.append(entry_c)
		track_y.call(entry_c)
		brazier_spots.append(entry_c + side_dir * 1.65 - r_dir * 1.45)
		_portal_lights.append({"pos": entry_c + Vector3(0.0, 2.0, 0.0), "col": Color(1.0, 0.44, 0.14), "energy": 3.4})

		# 2) Multi-Level Mountain Trench (-58.4m) vs High Cliff Ridge (-42.5m)
		var a0 := entry_c + r_dir * 2.1
		var y_a1 := (START_Y + 5.4) if go_high_first else (START_Y - 3.4)
		var a1 := a0 + r_dir * 7.6 + Vector3(0.0, y_a1 - START_Y, 0.0)
		add_bridge_span.call(a0, a1, 1.24, go_high_first)
		track_y.call(a1)

		var b0 := a1 + r_dir * 2.15
		var b1_dy := 6.6 if go_high_first else 5.2
		var b1 := b0 + r_dir * 8.2 + Vector3(0.0, b1_dy, 0.0)
		add_bridge_span.call(b0, b1, 1.18, true)
		track_y.call(b1)

		# Mid Hub Cliff Pinnacle grounded onto magma floor
		var pad_c := b1 + r_dir * 2.10 + side_dir * rng.randf_range(-1.8, 1.8)
		add_box.call(body, pad_c - Vector3(0.0, 0.22, 0.0), Vector3(1.75, 0.44, 1.75), Basis.IDENTITY, true, 0.70)
		add_cliff_pillar.call(pad_c, 1.15, 2.25, 2200 + k)
		_protected_spans.append({"a": pad_c, "b": pad_c, "r": 4.0})
		mid_hubs.append(pad_c)
		brazier_spots.append(pad_c + side_dir * 0.68)

		# Segment D: Steep switchback chute & cliff stairs
		var d0 := pad_c + r_dir * 0.80
		var d1_dy := -7.2 if go_high_first else 4.8
		var d1 := d0 + r_dir * 9.8 + side_dir * rng.randf_range(-3.6, 3.6) + Vector3(0.0, d1_dy, 0.0)
		add_bridge_span.call(d0, d1, 1.06, not go_high_first)
		track_y.call(d1)

		var e0 := d1 + r_dir * 2.15
		var e1_dy := -7.8 if go_high_first else 5.8
		var e1 := e0 + r_dir * 8.8 + Vector3(0.0, e1_dy, 0.0)
		add_bridge_span.call(e0, e1, 1.14, not go_high_first)
		track_y.call(e1)

		# Segment E: Stepping rock pinnacle -> Final carved stairs to Exit Sanctuary Archway
		var st_pad := e1 + r_dir * 2.10
		add_box.call(body, st_pad - Vector3(0.0, 0.22, 0.0), Vector3(1.62, 0.44, 1.62), Basis.IDENTITY, true, 0.70)
		add_cliff_pillar.call(st_pad, 1.05, 1.95, 3300 + k)
		_protected_spans.append({"a": st_pad, "b": st_pad, "r": 3.8})

		var f0 := st_pad + r_dir * 2.05 + Vector3(0.0, 0.10, 0.0)
		var f1_dy := 1.4 if go_high_first else -0.4
		var f1 := f0 + r_dir * 6.4 + Vector3(0.0, f1_dy, 0.0)
		add_bridge_span.call(f0, f1, 1.16, true)
		track_y.call(f1)

		# 3) Exit Crag Island with Ancient Carved Stone Gate Arch
		var exit_c := f1 + r_dir * 2.05
		add_box.call(body, exit_c - Vector3(0.0, 0.26, 0.0), Vector3(3.9, 0.52, 3.9), Basis.IDENTITY, true, 0.70)
		add_cliff_pillar.call(exit_c, 2.25, 3.45, 4400 + k)
		_protected_spans.append({"a": exit_c, "b": exit_c, "r": 5.2})
		track_y.call(exit_c)
		# Carved stone portal piers + lintel framing the emerald exit (no physics needed outside pad)
		var arch_basis := Basis(Vector3.UP, atan2(side_dir.x, side_dir.z))
		add_box.call(null, exit_c + side_dir * 1.45 + Vector3(0.0, 1.65, 0.0), Vector3(0.56, 3.3, 0.62), arch_basis, false, 0.35)
		add_box.call(null, exit_c - side_dir * 1.45 + Vector3(0.0, 1.65, 0.0), Vector3(0.56, 3.3, 0.62), arch_basis, false, 0.35)
		add_box.call(null, exit_c + Vector3(0.0, 3.42, 0.0), Vector3(3.65, 0.58, 0.72), arch_basis, false, 0.42)
		_build_exit_portal(k, exit_c, exit_arch_mat, exit_ring_mat)
		_portal_lights.append({"pos": exit_c + Vector3(0.0, 2.2, 0.0), "col": Color(0.24, 1.0, 0.84), "energy": 4.2})

	# Cross-Bridges & Diagonal Mountain Stairs connecting adjacent spokes
	for k: int in range(SPOKE_COUNT):
		var m0: Vector3 = mid_hubs[k]
		var m_next: Vector3 = mid_hubs[(k + 2) % SPOKE_COUNT]
		var span_v := m_next - m0
		var d_tot := span_v.length()
		if d_tot > 8.0:
			var dn := span_v / d_tot
			var c_mid0 := m0 + dn * 2.2
			var c_mid1 := m_next - dn * 2.2
			var bridge_a := c_mid0.lerp(c_mid1, 0.43)
			var bridge_b := c_mid0.lerp(c_mid1, 0.57)
			add_bridge_span.call(c_mid0, bridge_a, 1.08, false)
			add_bridge_span.call(bridge_b, c_mid1, 1.08, false)
		if k % 2 == 0:
			var lo_p: Vector3 = mid_hubs[k]
			var hi_p: Vector3 = mid_hubs[(k + 1) % SPOKE_COUNT]
			var sv := hi_p - lo_p
			var dl := sv.length()
			if dl > 6.0:
				var dn := sv / dl
				add_bridge_span.call(lo_p + dn * 1.4, hi_p - dn * 1.4, 1.12, true)

	# Central Magma Crater Massif inside the empty inner ring (R <= 10.5m)
	_add_rough_rock_prism(st_stone, Vector3(0.0, -48.5, 0.0), 8.2, 4.6, 29.0, 10, 9901, 0.30)
	_add_rough_rock_prism(st_stone, Vector3(2.8, -54.0, -2.4), 5.2, 2.4, 18.0, 7, 9902, 0.25)
	_add_rough_rock_prism(st_stone, Vector3(-3.2, -55.5, 2.1), 4.8, 2.0, 15.0, 7, 9903, 0.25)

	st_stone.generate_normals()
	var br_mi := MeshInstance3D.new()
	br_mi.name = "LavaBridgesMesh"
	br_mi.mesh = st_stone.commit()
	br_mi.material_override = _rock_mat
	br_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(br_mi)

	# Dungeon Stone Fire Braziers along entry terraces & mountain landings
	if not brazier_spots.is_empty():
		var br_base_m := CylinderMesh.new()
		br_base_m.top_radius = 0.34; br_base_m.bottom_radius = 0.24; br_base_m.height = 0.65; br_base_m.radial_segments = 7
		br_base_m.material = _rock_mat
		var br_mm := MultiMesh.new()
		br_mm.transform_format = MultiMesh.TRANSFORM_3D
		br_mm.mesh = br_base_m
		br_mm.instance_count = brazier_spots.size()

		var ember_mat := StandardMaterial3D.new()
		ember_mat.albedo_color = Color(1.0, 0.48, 0.12)
		ember_mat.emission_enabled = true; ember_mat.emission = Color(1.0, 0.38, 0.08); ember_mat.emission_energy_multiplier = 2.6
		var em_m := SphereMesh.new(); em_m.radius = 0.24; em_m.height = 0.22; em_m.radial_segments = 8; em_m.rings = 4
		em_m.material = ember_mat
		var em_mm := MultiMesh.new()
		em_mm.transform_format = MultiMesh.TRANSFORM_3D
		em_mm.mesh = em_m
		em_mm.instance_count = brazier_spots.size()

		for bi: int in range(brazier_spots.size()):
			var bp := brazier_spots[bi]
			br_mm.set_instance_transform(bi, Transform3D(Basis.IDENTITY, bp + Vector3(0.0, 0.32, 0.0)))
			em_mm.set_instance_transform(bi, Transform3D(Basis.IDENTITY, bp + Vector3(0.0, 0.68, 0.0)))

		var br_mmi := MultiMeshInstance3D.new()
		br_mmi.name = "LavaBraziersMultiMesh"
		br_mmi.multimesh = br_mm
		br_mmi.visibility_range_end = 85.0
		br_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(br_mmi)
		var em_mmi := MultiMeshInstance3D.new()
		em_mmi.name = "LavaBrazierCoalsMultiMesh"
		em_mmi.multimesh = em_mm
		em_mmi.visibility_range_end = 85.0
		em_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(em_mmi)


func _is_clear_of_bridges(xz: Vector2, min_margin: float) -> bool:
	if xz.length() < 11.5:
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
		var c0 := Color(0.66, 0.22, 0.09).lerp(Color(0.35, 0.30, 0.31), clampf(v0 * 1.4, 0.0, 1.0)) if not is_stalactite else Color(0.28, 0.23, 0.24).lerp(Color(0.42, 0.30, 0.27), v0)
		var c1 := Color(0.66, 0.22, 0.09).lerp(Color(0.35, 0.30, 0.31), clampf(v1 * 1.4, 0.0, 1.0)) if not is_stalactite else Color(0.28, 0.23, 0.24).lerp(Color(0.42, 0.30, 0.27), v1)
		for si: int in range(sides):
			var s1 := (si + 1) % sides
			var p00: Vector3 = rings[ri][si]; var p10: Vector3 = rings[ri][s1]
			var p01: Vector3 = rings[ri + 1][si]; var p11: Vector3 = rings[ri + 1][s1]
			if not is_stalactite:
				_emit_shaded_tri(st, p01, p00, p10, c1, c0, c0)
				_emit_shaded_tri(st, p01, p10, p11, c1, c0, c1)
			else:
				_emit_shaded_tri(st, p00, p01, p10, c0, c1, c0)
				_emit_shaded_tri(st, p10, p01, p11, c0, c1, c1)
	st.generate_normals()
	return st.commit()


func _build_mountain_formations() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 661133

	# 1. Massive Basalt Crag Pillars rising out of the Magma Sea between mountain bridges (78 columns/spires)
	var spire_tfs: Array[Transform3D] = []
	for pi: int in range(180):
		if spire_tfs.size() >= 78:
			break
		var a := rng.randf() * TAU
		var rr := rng.randf_range(20.0, 92.0)
		var p2 := Vector2(cos(a) * rr, sin(a) * rr)
		var rad := rng.randf_range(1.8, 4.4)
		if not _is_clear_of_bridges(p2, rad + 0.8):
			continue
		var tall := rng.randf() < 0.42
		var h := rng.randf_range(24.0, 32.0) if tall else rng.randf_range(8.5, 19.5)
		var y_c := (LAVA_SEA_Y - 1.0) + h * 0.5
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(rad, h, rad * rng.randf_range(0.75, 1.2)))
		spire_tfs.append(Transform3D(b, Vector3(p2.x, y_c, p2.y)))

	if not spire_tfs.is_empty():
		var spire_mesh := _build_jagged_spire_mesh(1.0, 0.42, 7, 1077, false)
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

	# 2. Hanging Mountain Cavern Stalactites descending from the vaulted ceiling (145 formations)
	var stal_tfs: Array[Transform3D] = []
	for si: int in range(145):
		var a := rng.randf() * TAU
		var rr := sqrt(rng.randf()) * 98.0
		var vx := cos(a) * rr
		var vz := sin(a) * rr
		var ceil_y := lerpf(-28.8, -36.0, clampf(rr / 112.0, 0.0, 1.0))
		var len_h := rng.randf_range(3.5, 9.2)
		# Keep ceiling stalactites comfortably above high cliff walkways (max bridge Y = -42.5)
		if ceil_y - len_h < -40.2:
			len_h = maxf(2.4, ceil_y + 40.2)
		var rad := rng.randf_range(0.55, 1.75)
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


func _build_exit_portal(idx: int, pos: Vector3, arch_mat: Material, ring_mat: Material) -> void:
	var root := Node3D.new()
	root.name = "LavaToDungeonExit_%d" % idx
	root.position = pos
	add_child(root)

	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 1.22; dm.bottom_radius = 1.22; dm.height = 0.14; dm.radial_segments = 16
	disc.mesh = dm; disc.material_override = arch_mat; disc.position = Vector3(0.0, 1.55, 0.0)
	disc.rotation.x = PI * 0.5
	disc.visibility_range_end = 86.0
	root.add_child(disc)

	var spinner := Node3D.new()
	spinner.position = Vector3(0.0, 1.55, 0.0)
	root.add_child(spinner)
	var seg_m := PrismMesh.new(); seg_m.size = Vector3(0.24, 0.34, 0.10); seg_m.material = ring_mat
	for si: int in range(6):
		var a := float(si) * (TAU / 6.0)
		var smi := MeshInstance3D.new(); smi.mesh = seg_m
		smi.position = Vector3(cos(a) * 1.32, sin(a) * 1.32, 0.0)
		smi.rotation.z = a + PI * 0.5
		smi.visibility_range_end = 86.0
		spinner.add_child(smi)
	_exit_spinners.append(spinner)

	var trig := StaticBody3D.new()
	trig.collision_layer = 2; trig.collision_mask = 0
	trig.position = Vector3(0.0, 1.4, 0.0)
	var cs := CollisionShape3D.new(); var sp := SphereShape3D.new(); sp.radius = 1.45; cs.shape = sp
	trig.add_child(cs)
	trig.set_meta("interact_id", "lava_exit_%d" % idx)
	trig.set_meta("interact_title", ConfigManager.t("prop_lava_exit"))
	root.add_child(trig)

	_exit_portals.append({"pos": pos, "ring": spinner})


func _build_rising_bubbles() -> void:
	_bubbles.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 445511
	for bi: int in range(260):
		var p := Vector2.ZERO
		for _t: int in range(8):
			var cand := Vector2(rng.randf_range(-95.0, 95.0), rng.randf_range(-95.0, 95.0))
			if cand.length() < 12.0 or cand.length() > 96.0:
				continue
			var safe_pad := true
			for ep: Vector3 in _entry_spots:
				if cand.distance_to(Vector2(ep.x, ep.z)) < 3.6:
					safe_pad = false; break
			if safe_pad:
				for xp: Dictionary in _exit_portals:
					var xpv: Vector3 = xp["pos"]
					if cand.distance_to(Vector2(xpv.x, xpv.z)) < 2.6:
						safe_pad = false; break
			if safe_pad:
				p = cand; break
		_bubbles.append({
			"x": p.x,
			"z": p.y,
			"rad": rng.randf_range(0.28, 0.64),
			"spd": rng.randf_range(4.2, 8.2),
			"y_max": rng.randf_range(-56.8, -46.8),
			"phase": rng.randf_range(0.0, 18.0),
			"y": LAVA_SEA_Y,
		})

	var sm := _build_magma_boulder_mesh()
	sm.surface_set_material(0, _make_magma_rock_material(1.85))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sm
	mm.instance_count = _bubbles.size()
	_bubble_mm = MultiMeshInstance3D.new()
	_bubble_mm.name = "LavaBubblesMultiMesh"
	_bubble_mm.multimesh = mm
	_bubble_mm.visibility_range_end = 88.0
	_bubble_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bubble_mm)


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
	_hazards.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 88991
	for k: int in range(10):
		var ang := float(k) * (TAU / 10.0)
		var r_dir := Vector3(cos(ang), 0.0, sin(ang))
		var side_dir := Vector3(-sin(ang), 0.0, cos(ang))
		var y_tier := -45.0 if (k % 2 == 1) else -56.2
		var y_tier2 := -55.8 if (k % 2 == 1) else -44.2
		for seg: Dictionary in [
			{"r": 27.5, "y": START_Y + (3.6 if k % 2 == 1 else -2.2), "kind": "pendulum", "amp": 4.2, "spd": 2.1, "rad": 0.92},
			{"r": 42.5, "y": y_tier, "kind": "drifter", "amp": 5.0, "spd": 2.45, "rad": 0.85},
			{"r": 56.5, "y": y_tier2, "kind": "pendulum", "amp": 4.6, "spd": 2.3, "rad": 0.96},
			{"r": 67.5, "y": (-55.8 if k % 2 == 1 else -43.2), "kind": "drifter", "amp": 3.8, "spd": 2.65, "rad": 0.82},
		]:
			var anc := r_dir * float(seg["r"]) + Vector3(0.0, float(seg["y"]), 0.0)
			_hazards.append({
				"kind": seg["kind"],
				"anchor": anc,
				"axis": side_dir if seg["kind"] == "pendulum" else (side_dir * 0.85 + r_dir * 0.5).normalized(),
				"amp": float(seg["amp"]),
				"spd": float(seg["spd"]) * rng.randf_range(0.88, 1.15),
				"phase": rng.randf() * TAU,
				"rad": float(seg["rad"]),
				"pos": anc,
			})

	var hm := _build_magma_boulder_mesh()
	hm.surface_set_material(0, _make_magma_rock_material(1.65))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = hm
	mm.instance_count = _hazards.size()
	_hazard_mm = MultiMeshInstance3D.new()
	_hazard_mm.name = "LavaHazardsMultiMesh"
	_hazard_mm.multimesh = mm
	_hazard_mm.visibility_range_end = 88.0
	_hazard_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_hazard_mm)


func _build_embers_particles() -> void:
	_embers_particles = GPUParticles3D.new()
	_embers_particles.name = "LavaEmbersParticles"
	_embers_particles.amount = 180
	_embers_particles.lifetime = 4.6
	_embers_particles.preprocess = 1.8
	_embers_particles.position = Vector3(0.0, LAVA_SEA_Y + 2.0, 0.0)
	_embers_particles.visibility_aabb = AABB(Vector3(-90.0, -2.0, -90.0), Vector3(180.0, 32.0, 180.0))
	_embers_particles.emitting = false
	_embers_particles.visible = false

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(68.0, 1.0, 68.0)
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 22.0
	pm.initial_velocity_min = 2.4
	pm.initial_velocity_max = 5.4
	pm.gravity = Vector3(0.0, 0.35, 0.0)
	_embers_particles.process_material = pm

	var em := BoxMesh.new(); em.size = Vector3(0.11, 0.16, 0.11)
	var e_mat := StandardMaterial3D.new()
	e_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	e_mat.albedo_color = Color(1.0, 0.56, 0.16)
	em.material = e_mat
	_embers_particles.draw_pass_1 = em
	add_child(_embers_particles)


func _build_light_pool() -> void:
	# Unshadowed cavern directional lighting: warm upward magma sea bounce + cool dungeon rim fill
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
	top_fill.light_color = Color(0.58, 0.64, 0.78)
	top_fill.light_energy = 0.58
	top_fill.shadow_enabled = false
	add_child(top_fill)

	_light_pool.clear()
	for i: int in range(4):
		var ol := OmniLight3D.new()
		ol.name = "LavaLight_%d" % i
		ol.light_color = Color(1.0, 0.45, 0.15)
		ol.light_energy = 0.0
		ol.omni_range = 28.0 if i == 0 else 24.0
		ol.shadow_enabled = false
		add_child(ol)
		_light_pool.append(ol)


func _physics_process(delta: float) -> void:
	if not visible:
		return
	_anim_t += delta
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	_exit_cooldown = maxf(0.0, _exit_cooldown - delta)

	var p_pos := _player.global_position if is_instance_valid(_player) else _active_entry_pos

	for bi: int in range(_bubbles.size()):
		var b: Dictionary = _bubbles[bi]
		var span := float(b["y_max"]) - LAVA_SEA_Y
		var cur_y := LAVA_SEA_Y + fposmod(_anim_t * float(b["spd"]) + float(b["phase"]), span)
		b["y"] = cur_y
		var bp := Vector3(float(b["x"]), cur_y, float(b["z"]))
		var rad := float(b["rad"])
		if _bubble_mm and _bubble_mm.multimesh:
			var rot_b := Basis(Vector3.UP, _anim_t * 1.4 + float(bi) * 0.7).scaled(Vector3(rad * 0.85, rad * 1.38, rad * 0.85))
			_bubble_mm.multimesh.set_instance_transform(bi, Transform3D(rot_b, bp))
		if _hit_cooldown <= 0.0 and is_instance_valid(_player) and bp.distance_to(p_pos + Vector3(0.0, 0.7, 0.0)) < rad + 0.34:
			_respawn_at_lava_start("bubble")
			return

	for hi: int in range(_hazards.size()):
		var h: Dictionary = _hazards[hi]
		var ph := _anim_t * float(h["spd"]) + float(h["phase"])
		var anc: Vector3 = h["anchor"]
		var ax: Vector3 = h["axis"]
		var new_p := anc + ax * (sin(ph) * float(h["amp"])) + Vector3(0.0, absf(cos(ph)) * (-0.85 if h["kind"] == "pendulum" else 0.55), 0.0)
		h["pos"] = new_p
		if _hazard_mm and _hazard_mm.multimesh:
			var hr := float(h["rad"])
			var rot := Basis(Vector3.UP, _anim_t * 2.4 + float(hi)) * Basis(Vector3.RIGHT, _anim_t * 1.6)
			_hazard_mm.multimesh.set_instance_transform(hi, Transform3D(rot.scaled(Vector3(hr, hr, hr)), new_p))
		if _hit_cooldown <= 0.0 and is_instance_valid(_player) and new_p.distance_to(p_pos + Vector3(0.0, 0.85, 0.0)) < float(h["rad"]) + 0.38:
			_respawn_at_lava_start("hazard")
			return

	if _hit_cooldown <= 0.0 and is_instance_valid(_player) and p_pos.y <= LAVA_DEATH_Y:
		_respawn_at_lava_start("magma")
		return

	for sp: Node3D in _exit_spinners:
		if is_instance_valid(sp):
			sp.rotate_object_local(Vector3.FORWARD, delta * 2.2)

	if _exit_cooldown <= 0.0 and is_instance_valid(_player):
		for ep: Dictionary in _exit_portals:
			var epos: Vector3 = ep["pos"]
			if Vector2(p_pos.x - epos.x, p_pos.z - epos.z).length() <= 1.55 and absf(p_pos.y - epos.y) <= 2.2:
				_exit_cooldown = 1.6
				exit_to_dungeon_requested.emit()
				return

	# Slot 0 carries warm player torchlight; slots 1..3 dynamically track nearest portals/braziers
	if not _light_pool.is_empty():
		var p_light := _light_pool[0]
		p_light.global_position = p_pos + Vector3(0.0, 2.4, 0.0)
		p_light.light_color = Color(1.0, 0.58, 0.28)
		p_light.light_energy = 1.55
	var slots := maxi(0, _light_pool.size() - 1)
	var best_d: Array[float] = [1e9, 1e9, 1e9]
	var best_i: Array[int] = [-1, -1, -1]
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
