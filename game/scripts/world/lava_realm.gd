extends Node3D

# Volcanic Lava Dimension (Y ≈ -62 .. -46m), completely culled unless player warps into Lava (y < -36m):
# - 10 Entry Start Sanctuaries reached randomly from the 20 crimson Labyrinth Portals
# - Narrow obsidian/basalt walkway bridges (1.05..1.35m wide) with jump gaps, stairs & descents (normal JUMP_VELOCITY)
# - 260 bubbling magma spheres rising from the glowing lava sea below (hitting bubbles or falling < -59m returns player to start)
# - ~38 flying volcanic hazards (sweeping magma blades & darting pyro-orbs)
# - 10 Cyan-Emerald Exit Portals returning player to random open spots inside the Labyrinth
# - Optimized rendering: batched meshes, 2 MultiMeshes, 4-light pool, visibility ranges & paused outside zone.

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
var _bubbles: Array[Dictionary] = [] # {"x": float, "z": float, "rad": float, "spd": float, "y_max": float, "phase": float, "y": float}
var _hazards: Array[Dictionary] = [] # {"kind": "pendulum"|"drifter", "anchor": Vector3, "axis": Vector3, "amp": float, "spd": float, "phase": float, "rad": float, "pos": Vector3}

var _bubble_mm: MultiMeshInstance3D
var _hazard_mm: MultiMeshInstance3D
var _lava_mat: ShaderMaterial
var _light_pool: Array[OmniLight3D] = []
var _portal_lights: Array[Dictionary] = [] # {"pos": Vector3, "col": Color, "energy": float}
var _exit_spinners: Array[Node3D] = []

var _anim_t: float = 0.0
var _hit_cooldown: float = 0.0
var _exit_cooldown: float = 0.0


func build_lava_realm(p_player: Node3D) -> void:
	_player = p_player
	_build_cavern_shell_and_sea()
	_build_courses_bridges_and_portals()
	_build_rising_bubbles()
	_build_flying_hazards()
	_build_light_pool()
	visible = false
	set_process(false)
	set_physics_process(false)


func get_entry_spots() -> Array[Vector3]:
	return _entry_spots


func get_exit_portals() -> Array[Dictionary]:
	return _exit_portals


func get_active_entry_pos() -> Vector3:
	return _active_entry_pos


func get_hazards_count() -> int:
	return _hazards.size()


func get_bubbles_count() -> int:
	return _bubbles.size()


func get_elevation_bounds() -> Vector2:
	return _elev_bounds


func set_zone_active(active: bool) -> void:
	if visible == active and is_processing() == active and is_physics_processing() == active:
		return
	visible = active
	set_process(active)
	set_physics_process(active)
	if not active:
		for l: OmniLight3D in _light_pool:
			if is_instance_valid(l):
				l.light_energy = 0.0


func pick_random_entry_pos(rng_seed_offset: int = -1) -> Vector3:
	if _entry_spots.is_empty():
		return _active_entry_pos
	var idx := (rng_seed_offset % _entry_spots.size()) if rng_seed_offset >= 0 else (randi() % _entry_spots.size())
	_active_entry_pos = _entry_spots[idx] + Vector3(0.0, 0.16, 0.0)
	return _active_entry_pos


func enter_from_portal(p_player: Node3D) -> Vector3:
	var dest := pick_random_entry_pos()
	_hit_cooldown = 1.2
	_exit_cooldown = 1.4
	if is_instance_valid(p_player):
		p_player.global_position = dest
		if "velocity" in p_player:
			p_player.set("velocity", Vector3.ZERO)
		if p_player.has_method("reset_physics_interpolation"):
			p_player.call("reset_physics_interpolation")
		var out_ang := atan2(-dest.x, -dest.z) # Face outward along bridge gauntlet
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
		_player.set("velocity", Vector3.ZERO)
	if _player.has_method("set_view_angles"):
		_player.call("set_view_angles", atan2(-_active_entry_pos.x, -_active_entry_pos.z), -0.10)
	if _player.has_method("reset_physics_interpolation"):
		_player.call("reset_physics_interpolation")
	AudioSfx.play_horror_scare()
	lava_hazard_hit.emit(reason)


func _build_cavern_shell_and_sea() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;

void fragment() {
	vec2 uv = UV * 26.0;
	float t = TIME * 0.42;
	float w1 = sin(uv.x * 1.4 + t + cos(uv.y * 1.1 - t * 0.8));
	float w2 = cos(uv.y * 1.8 - t * 1.1 + sin(uv.x * 0.9 + t));
	float crack = smoothstep(0.15, 0.88, 0.5 + 0.5 * sin((w1 + w2) * 2.2));
	vec3 crust = vec3(0.14, 0.025, 0.015);
	vec3 magma = vec3(1.0, 0.34, 0.04) * (1.55 + 0.65 * crack);
	vec3 hot_core = vec3(1.0, 0.82, 0.24) * pow(crack, 3.0) * 2.1;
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

	# Dark basalt cavern ceiling & perimeter rock columns bounding the 230m arena cleanly
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.11, 0.07, 0.06)
	rock_mat.roughness = 0.92
	var ceil_mi := MeshInstance3D.new()
	ceil_mi.name = "LavaCavernCeiling"
	var cm := PlaneMesh.new(); cm.size = Vector2(280.0, 280.0); cm.orientation = PlaneMesh.FACE_Y
	ceil_mi.mesh = cm
	ceil_mi.material_override = rock_mat
	ceil_mi.position = Vector3(0.0, -35.8, 0.0)
	ceil_mi.rotation.x = PI
	ceil_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ceil_mi)

	var rim_st := SurfaceTool.new()
	rim_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 24
	const WALL_R := 112.0
	for si: int in range(SEGS):
		var a0 := float(si) / float(SEGS) * TAU
		var a1 := float(si + 1) / float(SEGS) * TAU
		var p0 := Vector3(cos(a0) * WALL_R, LAVA_SEA_Y - 1.0, sin(a0) * WALL_R)
		var p1 := Vector3(cos(a1) * WALL_R, LAVA_SEA_Y - 1.0, sin(a1) * WALL_R)
		var p2 := Vector3(cos(a1) * WALL_R, -35.5, sin(a1) * WALL_R)
		var p3 := Vector3(cos(a0) * WALL_R, -35.5, sin(a0) * WALL_R)
		rim_st.set_uv(Vector2(0, 0)); rim_st.add_vertex(p0)
		rim_st.set_uv(Vector2(0, 1)); rim_st.add_vertex(p3)
		rim_st.set_uv(Vector2(1, 0)); rim_st.add_vertex(p1)
		rim_st.set_uv(Vector2(0, 1)); rim_st.add_vertex(p3)
		rim_st.set_uv(Vector2(1, 1)); rim_st.add_vertex(p2)
		rim_st.set_uv(Vector2(1, 0)); rim_st.add_vertex(p1)
	rim_st.generate_normals()
	var wall_mi := MeshInstance3D.new()
	wall_mi.name = "LavaCavernWalls"
	wall_mi.mesh = rim_st.commit()
	wall_mi.material_override = rock_mat
	wall_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wall_mi)


func _build_courses_bridges_and_portals() -> void:
	_entry_spots.clear()
	_exit_portals.clear()
	_portal_lights.clear()
	_exit_spinners.clear()

	var body := StaticBody3D.new()
	body.name = "LavaBridgesCollider"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)

	var st_stone := SurfaceTool.new()
	st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_trim := SurfaceTool.new()
	st_trim.begin(Mesh.PRIMITIVE_TRIANGLES)

	var add_box := func(parent_st: SurfaceTool, col_body: StaticBody3D, center: Vector3, sz: Vector3, rot_basis: Basis = Basis.IDENTITY, make_col: bool = true) -> void:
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
		for f: Array in faces:
			var a: Vector3 = pts[f[0]]; var b: Vector3 = pts[f[1]]; var c: Vector3 = pts[f[2]]; var d: Vector3 = pts[f[3]]
			parent_st.set_uv(Vector2(0, 0)); parent_st.add_vertex(a)
			parent_st.set_uv(Vector2(1, 0)); parent_st.add_vertex(b)
			parent_st.set_uv(Vector2(0, 1)); parent_st.add_vertex(d)
			parent_st.set_uv(Vector2(1, 0)); parent_st.add_vertex(b)
			parent_st.set_uv(Vector2(1, 1)); parent_st.add_vertex(c)
			parent_st.set_uv(Vector2(0, 1)); parent_st.add_vertex(d)

	var add_bridge_span := func(p0: Vector3, p1: Vector3, width: float, with_steps: bool = false) -> void:
		var dv := p1 - p0
		var span_len := dv.length()
		if span_len < 0.4:
			return
		var mid := (p0 + p1) * 0.5
		var fwd := dv / span_len
		var right := fwd.cross(Vector3.UP).normalized() if absf(fwd.y) < 0.96 else Vector3.RIGHT
		var up := right.cross(fwd).normalized()
		var basis_r := Basis(right, up, -fwd)
		add_box.call(st_stone, body, mid - up * 0.18, Vector3(width, 0.36, span_len), basis_r, true)
		# Crisp glowing ember edge strips so ultra-thin walkways stand out cleanly against lava below
		for side: float in [-1.0, 1.0]:
			add_box.call(st_trim, null, mid + right * (side * (width * 0.5 - 0.04)) + up * 0.02, Vector3(0.08, 0.06, span_len), basis_r, false)
		if with_steps:
			var n_steps := clampi(int(round(span_len / 0.72)), 4, 14)
			var step_b := Basis(Vector3.UP, atan2(fwd.x, fwd.z))
			for si: int in range(n_steps):
				var u := (float(si) + 0.5) / float(n_steps)
				var sp := p0.lerp(p1, u)
				add_box.call(st_stone, null, sp - Vector3(0.0, 0.06, 0.0), Vector3(width * 0.96, 0.16, (span_len / float(n_steps)) * 1.08), step_b, false)

	# Portal materials for 10 glowing Cyan-Emerald Dungeon Exits
	var exit_arch_mat := StandardMaterial3D.new()
	exit_arch_mat.albedo_color = Color(0.14, 0.92, 0.84, 0.78)
	exit_arch_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	exit_arch_mat.emission_enabled = true
	exit_arch_mat.emission = Color(0.20, 1.0, 0.88)
	exit_arch_mat.emission_energy_multiplier = 3.8
	exit_arch_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var exit_ring_mat := StandardMaterial3D.new()
	exit_ring_mat.albedo_color = Color(0.55, 1.0, 0.75)
	exit_ring_mat.emission_enabled = true
	exit_ring_mat.emission = Color(0.40, 1.0, 0.72)
	exit_ring_mat.emission_energy_multiplier = 3.4

	var rng := RandomNumberGenerator.new()
	rng.seed = 77791

	const SPOKE_COUNT := 10
	var mid_hubs: Array[Vector3] = []
	var upper_hubs: Array[Vector3] = []
	var lower_hubs: Array[Vector3] = []
	_elev_bounds = Vector2(START_Y, START_Y)
	var track_y := func(v: Vector3) -> void:
		_elev_bounds.x = minf(_elev_bounds.x, v.y)
		_elev_bounds.y = maxf(_elev_bounds.y, v.y)

	for k: int in range(SPOKE_COUNT):
		var ang := float(k) * (TAU / float(SPOKE_COUNT))
		var r_dir := Vector3(cos(ang), 0.0, sin(ang))
		var side_dir := Vector3(-sin(ang), 0.0, cos(ang))
		var go_high_first := (k % 2 == 1)

		# 1) Entry Sanctuary Platform (4.2 x 4.2m safe obsidian pad around inner ring)
		var entry_c := r_dir * 16.5 + Vector3(0.0, START_Y, 0.0)
		add_box.call(st_stone, body, entry_c - Vector3(0.0, 0.24, 0.0), Vector3(4.2, 0.48, 4.2), Basis.IDENTITY, true)
		add_box.call(st_trim, null, entry_c + Vector3(0.0, 0.03, 0.0), Vector3(4.26, 0.06, 0.14), Basis.IDENTITY, false)
		_entry_spots.append(entry_c)
		track_y.call(entry_c)
		_portal_lights.append({"pos": entry_c + Vector3(0.0, 2.0, 0.0), "col": Color(1.0, 0.42, 0.14), "energy": 3.4})

		# 2) Truly Multi-Level Gauntlet: diverging Abyss Trench (-58.4m) vs Sky Spire (-42.5m) with stairs & steep slopes
		var a0 := entry_c + r_dir * 2.1
		var y_a1 := (START_Y + 5.4) if go_high_first else (START_Y - 3.4) # -49.6m HIGH vs -58.4m LOW right above lava!
		var a1 := a0 + r_dir * 7.6 + Vector3(0.0, y_a1 - START_Y, 0.0)
		add_bridge_span.call(a0, a1, 1.24, go_high_first)
		track_y.call(a1)

		# Gap jump onto mid-low or upper landing + steep vertical ramp/stairs
		var b0 := a1 + r_dir * 2.15
		var b1_dy := 6.6 if go_high_first else 5.2
		var b1 := b0 + r_dir * 8.2 + Vector3(0.0, b1_dy, 0.0) # Even: -58.4 -> -53.2 | Odd: -49.6 -> -43.0 HIGH PEAK!
		add_bridge_span.call(b0, b1, 1.18, true)
		track_y.call(b1)

		# Mid Hub Platform sitting at strikingly different heights between odd (-43.0) & even (-53.0) spokes
		var pad_c := b1 + r_dir * 2.10 + side_dir * rng.randf_range(-1.8, 1.8)
		add_box.call(st_stone, body, pad_c - Vector3(0.0, 0.20, 0.0), Vector3(1.65, 0.40, 1.65), Basis.IDENTITY, true)
		mid_hubs.append(pad_c)
		if go_high_first:
			upper_hubs.append(pad_c)
		else:
			lower_hubs.append(pad_c)

		# Segment D: Dramatic switchback -> Odd plunges steeply DOWN (-15m total drop!); Even climbs UP toward Sky!
		var d0 := pad_c + r_dir * 0.80
		var d1_dy := -7.2 if go_high_first else 4.8
		var d1 := d0 + r_dir * 9.8 + side_dir * rng.randf_range(-3.6, 3.6) + Vector3(0.0, d1_dy, 0.0)
		add_bridge_span.call(d0, d1, 1.06, not go_high_first) # Odd smooth steep drop (-43 -> -50.2), Even climb (-53.2 -> -48.4)
		track_y.call(d1)

		var e0 := d1 + r_dir * 2.15 # Tight jump over chasm between tiers
		var e1_dy := -7.8 if go_high_first else 5.8
		var e1 := e0 + r_dir * 8.8 + Vector3(0.0, e1_dy, 0.0) # Odd plunges down to -58.0m Abyss! Even climbs to -42.6m Summit!
		add_bridge_span.call(e0, e1, 1.14, not go_high_first)
		track_y.call(e1)

		# Segment E: Stepping stone over boiling bubbles -> Final stair/descent to Exit Island
		var st_pad := e1 + r_dir * 2.10
		add_box.call(st_stone, body, st_pad - Vector3(0.0, 0.20, 0.0), Vector3(1.55, 0.40, 1.55), Basis.IDENTITY, true)

		var f0 := st_pad + r_dir * 2.05 + Vector3(0.0, 0.10, 0.0)
		var f1_dy := 1.4 if go_high_first else -0.4
		var f1 := f0 + r_dir * 6.4 + Vector3(0.0, f1_dy, 0.0)
		add_bridge_span.call(f0, f1, 1.16, true)
		track_y.call(f1)

		# 3) Exit Island: Alternating High Towers (~ -42.8m) and Low Caldera Basins (~ -56.5m)
		var exit_c := f1 + r_dir * 2.05
		add_box.call(st_stone, body, exit_c - Vector3(0.0, 0.24, 0.0), Vector3(3.8, 0.48, 3.8), Basis.IDENTITY, true)
		track_y.call(exit_c)
		_build_exit_portal(k, exit_c, exit_arch_mat, exit_ring_mat)
		_portal_lights.append({"pos": exit_c + Vector3(0.0, 2.2, 0.0), "col": Color(0.24, 1.0, 0.84), "energy": 4.2})

	# Upper & Lower Cross-Bridges (vertical separated rings + diagonal climbing connectors!)
	for k: int in range(SPOKE_COUNT):
		var m0: Vector3 = mid_hubs[k]
		var m_next: Vector3 = mid_hubs[(k + 2) % SPOKE_COUNT] # Same-tier neighbors form full Upper (-43m) & Mid-Low (-53m) rings!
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
		# Diagonal steep staircase connecting Lower (-53m) <-> Upper (-43m) adjacent hubs directly!
		if k % 2 == 0:
			var lo_p: Vector3 = mid_hubs[k]
			var hi_p: Vector3 = mid_hubs[(k + 1) % SPOKE_COUNT]
			var sv := hi_p - lo_p
			var dl := sv.length()
			if dl > 6.0:
				var dn := sv / dl
				add_bridge_span.call(lo_p + dn * 1.4, hi_p - dn * 1.4, 1.12, true)

	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.18, 0.15, 0.17)
	stone_mat.roughness = 0.84
	stone_mat.metallic = 0.14

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(1.0, 0.44, 0.12)
	trim_mat.emission_enabled = true
	trim_mat.emission = Color(1.0, 0.36, 0.08)
	trim_mat.emission_energy_multiplier = 2.6

	st_stone.generate_normals()
	st_trim.generate_normals()
	var br_mesh := ArrayMesh.new()
	var s_arr := st_stone.commit_to_arrays()
	if s_arr.size() > 0 and s_arr[Mesh.ARRAY_VERTEX] != null:
		br_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s_arr)
		br_mesh.surface_set_material(0, stone_mat)
	var t_arr := st_trim.commit_to_arrays()
	if t_arr.size() > 0 and t_arr[Mesh.ARRAY_VERTEX] != null:
		br_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, t_arr)
		br_mesh.surface_set_material(br_mesh.get_surface_count() - 1, trim_mat)

	var br_mi := MeshInstance3D.new()
	br_mi.name = "LavaBridgesMesh"
	br_mi.mesh = br_mesh
	br_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(br_mi)


func _build_exit_portal(idx: int, pos: Vector3, arch_mat: Material, ring_mat: Material) -> void:
	var root := Node3D.new()
	root.name = "LavaToDungeonExit_%d" % idx
	root.position = pos
	add_child(root)

	var disc := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = 1.35; dm.bottom_radius = 1.35; dm.height = 0.16; dm.radial_segments = 16
	disc.mesh = dm; disc.material_override = arch_mat; disc.position = Vector3(0.0, 1.55, 0.0)
	disc.rotation.x = PI * 0.5
	disc.visibility_range_end = 86.0
	root.add_child(disc)

	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new(); bm.top_radius = 0.12; bm.bottom_radius = 0.42; bm.height = 10.0; bm.radial_segments = 10
	beam.mesh = bm; beam.material_override = arch_mat; beam.position = Vector3(0.0, 5.0, 0.0)
	beam.visibility_range_end = 92.0
	root.add_child(beam)

	var spinner := Node3D.new()
	spinner.position = Vector3(0.0, 1.55, 0.0)
	root.add_child(spinner)
	var seg_m := BoxMesh.new(); seg_m.size = Vector3(0.32, 0.10, 0.10); seg_m.material = ring_mat
	for si: int in range(6):
		var a := float(si) * (TAU / 6.0)
		var smi := MeshInstance3D.new(); smi.mesh = seg_m
		smi.position = Vector3(cos(a) * 1.45, sin(a) * 1.45, 0.0)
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
			# Keep rising lethal magma bubbles off the 10 starting sanctuary pads!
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
			"rad": rng.randf_range(0.62, 1.52),
			"spd": rng.randf_range(3.8, 7.6),
			"y_max": rng.randf_range(-52.5, -40.5),
			"phase": rng.randf_range(0.0, 18.0),
			"y": LAVA_SEA_Y,
		})

	var bub_mat := StandardMaterial3D.new()
	bub_mat.albedo_color = Color(1.0, 0.42, 0.08)
	bub_mat.emission_enabled = true
	bub_mat.emission = Color(1.0, 0.36, 0.05)
	bub_mat.emission_energy_multiplier = 3.1
	bub_mat.roughness = 0.25
	var sm := SphereMesh.new(); sm.radius = 1.0; sm.height = 2.0; sm.radial_segments = 10; sm.rings = 5
	sm.material = bub_mat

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
		# Multi-level hazards sweeping across both low magma trenches & high sky walkways!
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

	var haz_mat := StandardMaterial3D.new()
	haz_mat.albedo_color = Color(0.95, 0.14, 0.08)
	haz_mat.emission_enabled = true
	haz_mat.emission = Color(1.0, 0.24, 0.04)
	haz_mat.emission_energy_multiplier = 3.8
	haz_mat.metallic = 0.55
	var hm := TorusMesh.new(); hm.inner_radius = 0.35; hm.outer_radius = 0.95; hm.rings = 14; hm.ring_segments = 6
	hm.material = haz_mat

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


func _build_light_pool() -> void:
	_light_pool.clear()
	for i: int in range(4):
		var ol := OmniLight3D.new()
		ol.name = "LavaLight_%d" % i
		ol.light_color = Color(1.0, 0.45, 0.15)
		ol.light_energy = 0.0
		ol.omni_range = 24.0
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

	# 1. Animate 260 rising magma bubbles & check hazard collision
	for bi: int in range(_bubbles.size()):
		var b: Dictionary = _bubbles[bi]
		var span := float(b["y_max"]) - LAVA_SEA_Y
		var cur_y := LAVA_SEA_Y + fposmod(_anim_t * float(b["spd"]) + float(b["phase"]), span)
		b["y"] = cur_y
		var bp := Vector3(float(b["x"]), cur_y, float(b["z"]))
		var rad := float(b["rad"])
		if _bubble_mm and _bubble_mm.multimesh:
			_bubble_mm.multimesh.set_instance_transform(bi, Transform3D(Basis.IDENTITY.scaled(Vector3(rad, rad * 1.15, rad)), bp))
		if _hit_cooldown <= 0.0 and is_instance_valid(_player) and bp.distance_to(p_pos + Vector3(0.0, 0.7, 0.0)) < rad + 0.34:
			_respawn_at_lava_start("bubble")
			return

	# 2. Animate ~40 flying volcanic obstacles & check impact
	for hi: int in range(_hazards.size()):
		var h: Dictionary = _hazards[hi]
		var ph := _anim_t * float(h["spd"]) + float(h["phase"])
		var anc: Vector3 = h["anchor"]
		var ax: Vector3 = h["axis"]
		var new_p := anc + ax * (sin(ph) * float(h["amp"])) + Vector3(0.0, absf(cos(ph)) * (-0.85 if h["kind"] == "pendulum" else 0.55), 0.0)
		h["pos"] = new_p
		if _hazard_mm and _hazard_mm.multimesh:
			var hr := float(h["rad"])
			var rot := Basis(Vector3.UP, _anim_t * 3.5 + float(hi)) * Basis(Vector3.RIGHT, _anim_t * 2.1)
			_hazard_mm.multimesh.set_instance_transform(hi, Transform3D(rot.scaled(Vector3(hr, hr, hr)), new_p))
		if _hit_cooldown <= 0.0 and is_instance_valid(_player) and new_p.distance_to(p_pos + Vector3(0.0, 0.85, 0.0)) < float(h["rad"]) + 0.38:
			_respawn_at_lava_start("hazard")
			return

	# 3. Check falling into molten lava floor below bridges
	if _hit_cooldown <= 0.0 and is_instance_valid(_player) and p_pos.y <= LAVA_DEATH_Y:
		_respawn_at_lava_start("magma")
		return

	# 4. Spin Exit Portals & auto-trigger walk-in exit back to Dungeon random point!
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

	# 5. Update 4 closest OmniLight3Ds cleanly
	var best_d: Array[float] = [1e9, 1e9, 1e9, 1e9]
	var best_i: Array[int] = [-1, -1, -1, -1]
	for pi: int in range(_portal_lights.size()):
		var d2 := (_portal_lights[pi]["pos"] as Vector3).distance_squared_to(p_pos)
		for k: int in range(4):
			if d2 < best_d[k]:
				for s: int in range(3, k, -1):
					best_d[s] = best_d[s - 1]; best_i[s] = best_i[s - 1]
				best_d[k] = d2; best_i[k] = pi
				break
	for li: int in range(_light_pool.size()):
		var ol := _light_pool[li]
		var idx: int = best_i[li]
		if idx >= 0:
			var pl: Dictionary = _portal_lights[idx]
			ol.global_position = pl["pos"]
			ol.light_color = pl["col"]
			ol.light_energy = float(pl["energy"])
		else:
			ol.light_energy = 0.0
