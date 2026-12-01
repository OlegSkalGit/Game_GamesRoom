class_name BasementLabyrinth
extends Node3D

signal player_caught
signal teleport_triggered
signal sanctuary_claimed
signal clue_discovered(total_found: int)

const TILE := 6.0
const GRID_N := 69 # 34x34 logical maze cells (odd indices 1..67) -> 414m x 414m under whole valley
const WALL_H := 4.35
const FLOOR_Y := -14.0
const ORIGIN_X := -198.5 # Guarantees tile (35, 29) center == world (14.5, -30.0)
const ORIGIN_Z := -207.0

const ENTRANCE_TILE := Vector2i(35, 29)
const TUNNEL_LINK_TILE := Vector2i(35, 30)

var _grid: PackedByteArray = PackedByteArray() # 0 = open, 1 = wall
var _exit_tile: Vector2i = Vector2i(1, 1)
var _bfs_path: Array[Vector2i] = []

var _player: Node3D
var _lamps: Array[Dictionary] = []
var _bulb_mm: MultiMesh
var _chunks: Array[MeshInstance3D] = []
var _light_pool: Array[OmniLight3D] = []
var _teleports: Array[Dictionary] = [] # {"type":"corridor"|"floor", "pos":Vector3, "dir":Vector3, "dest":Vector3, "ring":Node3D}
var _clues: Array[Dictionary] = []
var _clues_found: int = 0
var _monsters: Array[Dictionary] = []

var _sanctuary_pos: Vector3 = Vector3.ZERO
var _sanctuary_claimed: bool = false
var _altar_crystal: MeshInstance3D
var _altar_light: OmniLight3D

var _tp_cooldown: float = 0.0
var _caught_cooldown: float = 0.0
var _ambience_timer: float = 4.0
var _flicker_sfx_cd: float = 0.0
var _chase_intensity: float = 0.0


func build_labyrinth(p_player: Node3D) -> void:
	_player = p_player
	_generate_maze()
	_build_geometry_and_colliders()
	_build_lamps()
	_build_teleports()
	_build_clues()
	_build_exit_sanctuary()
	_spawn_monsters()
	ConfigManager.graphics_changed.connect(_sync_chunk_shadows)
	set_process(true)


func tile_to_world(tx: int, tz: int) -> Vector3:
	return Vector3(ORIGIN_X + (float(tx) + 0.5) * TILE, FLOOR_Y, ORIGIN_Z + (float(tz) + 0.5) * TILE)


func world_to_tile(pos: Vector3) -> Vector2i:
	var tx := int(floor((pos.x - ORIGIN_X) / TILE))
	var tz := int(floor((pos.z - ORIGIN_Z) / TILE))
	return Vector2i(clampi(tx, 0, GRID_N - 1), clampi(tz, 0, GRID_N - 1))


func is_tile_open(tx: int, tz: int) -> bool:
	if tx < 0 or tz < 0 or tx >= GRID_N or tz >= GRID_N:
		return false
	return _grid[tz * GRID_N + tx] == 0


func get_entrance_pos() -> Vector3:
	return tile_to_world(ENTRANCE_TILE.x, ENTRANCE_TILE.y) + Vector3(0.0, 0.06, 0.0)


func get_exit_pos() -> Vector3:
	return _sanctuary_pos


func get_clues_found() -> int:
	return _clues_found


func get_monsters_count() -> int:
	return _monsters.size()


func get_teleports() -> Array[Dictionary]:
	return _teleports


func get_chase_intensity() -> float:
	return _chase_intensity


func verify_bfs_solvable() -> int:
	return _bfs_path.size()


func _set_open(tx: int, tz: int) -> void:
	if tx > 0 and tz > 0 and tx < GRID_N - 1 and tz < GRID_N - 1:
		_grid[tz * GRID_N + tx] = 0


func _generate_maze() -> void:
	_grid.resize(GRID_N * GRID_N)
	_grid.fill(1)

	var rng := RandomNumberGenerator.new()
	rng.seed = 66613

	var visited: Dictionary = {}
	# Reserve the Casino East stairwell footprint (tx=35, tz=31..34 -> Z=-21..+3) so no maze ceiling/corridor slices through the stairs
	visited[Vector2i(35, 31)] = true
	visited[Vector2i(35, 33)] = true
	var stack: Array[Vector2i] = [ENTRANCE_TILE]
	visited[ENTRANCE_TILE] = true
	_set_open(ENTRANCE_TILE.x, ENTRANCE_TILE.y)

	# Force straight North corridor entry from Casino stairwell landing
	_set_open(ENTRANCE_TILE.x, ENTRANCE_TILE.y - 1)
	_set_open(ENTRANCE_TILE.x, ENTRANCE_TILE.y - 2)
	var first_north := Vector2i(ENTRANCE_TILE.x, ENTRANCE_TILE.y - 2)
	visited[first_north] = true
	stack.append(first_north)

	var dirs := [Vector2i(0, -2), Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0)]
	while not stack.is_empty():
		var cur: Vector2i = stack[stack.size() - 1]
		var candidates: Array[Vector2i] = []
		for d: Vector2i in dirs:
			var nx := cur.x + d.x
			var nz := cur.y + d.y
			if nx >= 1 and nz >= 1 and nx <= GRID_N - 2 and nz <= GRID_N - 2:
				var nxt := Vector2i(nx, nz)
				if not visited.has(nxt):
					candidates.append(d)
		if candidates.is_empty():
			stack.pop_back()
		else:
			var pick: Vector2i = candidates[rng.randi() % candidates.size()]
			var mid := Vector2i(cur.x + pick.x / 2, cur.y + pick.y / 2)
			var nxt := cur + pick
			_set_open(mid.x, mid.y)
			_set_open(nxt.x, nxt.y)
			visited[nxt] = true
			stack.append(nxt)

	# Braid ~16% of dead-end walls into scary looping chase routes (never breaching stairwell reserve)
	for cz in range(1, GRID_N - 2, 2):
		for cx in range(1, GRID_N - 2, 2):
			if rng.randf() < 0.16:
				var d: Vector2i = dirs[rng.randi() % dirs.size()]
				var mid := Vector2i(cx + d.x / 2, cz + d.y / 2)
				if mid.x == 35 and mid.y >= 30 and mid.y <= 34:
					continue
				if cx + d.x == 35 and cz + d.y >= 31 and cz + d.y <= 34:
					continue
				if mid.x > 1 and mid.y > 1 and mid.x < GRID_N - 2 and mid.y < GRID_N - 2:
					if is_tile_open(cx + d.x, cz + d.y):
						_set_open(mid.x, mid.y)

	# Open stairwell threshold tile (35, 30) and enforce solid reserve behind stairwell (tz=31..34)
	_grid[TUNNEL_LINK_TILE.y * GRID_N + TUNNEL_LINK_TILE.x] = 0
	for res_tz in [31, 32, 33, 34]:
		_grid[res_tz * GRID_N + 35] = 1

	# BFS from Entrance to locate farthest sanctuary chamber without teleports
	var parent: Dictionary = {ENTRANCE_TILE: ENTRANCE_TILE}
	var dist_map: Dictionary = {ENTRANCE_TILE: 0}
	var queue: Array[Vector2i] = [ENTRANCE_TILE]
	var q_head := 0
	var farthest := ENTRANCE_TILE
	var max_dist := 0
	var step_dirs := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

	while q_head < queue.size():
		var cur := queue[q_head]
		q_head += 1
		var cd := int(dist_map[cur])
		if (cur.x % 2 == 1 and cur.y % 2 == 1) and cd > max_dist:
			max_dist = cd
			farthest = cur
		for sd: Vector2i in step_dirs:
			var n := cur + sd
			if n == TUNNEL_LINK_TILE:
				continue
			if is_tile_open(n.x, n.y) and not dist_map.has(n):
				dist_map[n] = cd + 1
				parent[n] = cur
				queue.append(n)

	_exit_tile = farthest
	_bfs_path.clear()
	var back := _exit_tile
	while back != ENTRANCE_TILE and parent.has(back):
		_bfs_path.append(back)
		back = parent[back]
	_bfs_path.append(ENTRANCE_TILE)
	_bfs_path.reverse()


func _make_catacomb_materials() -> Array[StandardMaterial3D]:
	var wall_img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var floor_img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7711
	for y in range(64):
		for x in range(64):
			var mortar := (y % 16 == 0) or ((x + (y / 16) * 8) % 16 == 0)
			var n := rng.randf_range(-0.04, 0.04)
			var damp := 0.07 if ((x * 7 + y * 13) % 29 == 0) else 0.0
			var wv := (0.15 if mortar else 0.28) + n - damp * 0.35
			wall_img.set_pixel(x, y, Color(wv * 0.92, wv * 0.88, wv * 0.86))
			var fv := (0.12 if ((x % 16 == 0) or (y % 16 == 0)) else 0.22) + n
			floor_img.set_pixel(x, y, Color(fv * 0.86, fv * 0.90, fv * 0.95))
	wall_img.generate_mipmaps()
	floor_img.generate_mipmaps()

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_texture = ImageTexture.create_from_image(wall_img)
	wall_mat.roughness = 0.92
	wall_mat.metallic = 0.05
	wall_mat.uv1_scale = Vector3(1.5, 1.1, 1.0)

	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = ImageTexture.create_from_image(floor_img)
	floor_mat.roughness = 0.78 # Subtle damp sheen under flashlight
	floor_mat.metallic = 0.08
	floor_mat.uv1_scale = Vector3(1.2, 1.2, 1.0)
	return [wall_mat, floor_mat]


func _build_geometry_and_colliders() -> void:
	var mats := _make_catacomb_materials()
	var wall_mat: StandardMaterial3D = mats[0]
	var floor_mat: StandardMaterial3D = mats[1]

	# Chunk into 4x4 regions (24m x 24m) for tight frustum & occlusion culling + build single ArrayOccluder3D for maze walls/ceilings!
	var chunk_sz := 4
	var cast_sh := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if int(ConfigManager.graphics.get("shadows", 1)) >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var occ_pts: Array[Vector3] = []
	var add_occ_quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		occ_pts.append(a); occ_pts.append(b); occ_pts.append(c)
		occ_pts.append(a); occ_pts.append(c); occ_pts.append(d)

	for cz_c in range(0, GRID_N, chunk_sz):
		for cx_c in range(0, GRID_N, chunk_sz):
			var st_w := SurfaceTool.new()
			st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_f := SurfaceTool.new()
			st_f.begin(Mesh.PRIMITIVE_TRIANGLES)
			var has_geom := false

			for tz in range(cz_c, mini(cz_c + chunk_sz, GRID_N)):
				for tx in range(cx_c, mini(cx_c + chunk_sz, GRID_N)):
					if not is_tile_open(tx, tz):
						continue
					has_geom = true
					var x0 := ORIGIN_X + float(tx) * TILE
					var x1 := x0 + TILE
					var z0 := ORIGIN_Z + float(tz) * TILE
					var z1 := z0 + TILE
					var y0 := FLOOR_Y
					var y1 := FLOOR_Y + WALL_H

					# Floor & Ceiling quads (skip ceiling only at stair entrance link tile so Casino stairs descend smoothly)
					_add_quad(st_f, Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1), Vector3.UP)
					if Vector2i(tx, tz) != TUNNEL_LINK_TILE:
						var c0 := Vector3(x0, y1, z1); var c1 := Vector3(x1, y1, z1); var c2 := Vector3(x1, y1, z0); var c3 := Vector3(x0, y1, z0)
						_add_quad(st_f, c0, c1, c2, c3, Vector3.DOWN)
						add_occ_quad.call(c0, c1, c2, c3)

					# Side masonry walls strictly facing closed neighbors
					if not is_tile_open(tx, tz - 1):
						var w0 := Vector3(x0, y0, z0); var w1 := Vector3(x0, y1, z0); var w2 := Vector3(x1, y1, z0); var w3 := Vector3(x1, y0, z0)
						_add_quad(st_w, w0, w1, w2, w3, Vector3.BACK)
						add_occ_quad.call(w0, w1, w2, w3)
					if not is_tile_open(tx, tz + 1) and Vector2i(tx, tz) != TUNNEL_LINK_TILE:
						var w0 := Vector3(x1, y0, z1); var w1 := Vector3(x1, y1, z1); var w2 := Vector3(x0, y1, z1); var w3 := Vector3(x0, y0, z1)
						_add_quad(st_w, w0, w1, w2, w3, Vector3.FORWARD)
						add_occ_quad.call(w0, w1, w2, w3)
					if not is_tile_open(tx - 1, tz):
						var w0 := Vector3(x0, y0, z1); var w1 := Vector3(x0, y1, z1); var w2 := Vector3(x0, y1, z0); var w3 := Vector3(x0, y0, z0)
						_add_quad(st_w, w0, w1, w2, w3, Vector3.RIGHT)
						add_occ_quad.call(w0, w1, w2, w3)
					if not is_tile_open(tx + 1, tz):
						var w0 := Vector3(x1, y0, z0); var w1 := Vector3(x1, y1, z0); var w2 := Vector3(x1, y1, z1); var w3 := Vector3(x1, y0, z1)
						_add_quad(st_w, w0, w1, w2, w3, Vector3.LEFT)
						add_occ_quad.call(w0, w1, w2, w3)

			if not has_geom:
				continue
			var mesh := ArrayMesh.new()
			var w_arr := st_w.commit_to_arrays()
			if w_arr.size() > 0 and w_arr[Mesh.ARRAY_VERTEX] != null and (w_arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 0:
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, w_arr)
				mesh.surface_set_material(mesh.get_surface_count() - 1, wall_mat)
			var f_arr := st_f.commit_to_arrays()
			if f_arr.size() > 0 and f_arr[Mesh.ARRAY_VERTEX] != null and (f_arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 0:
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, f_arr)
				mesh.surface_set_material(mesh.get_surface_count() - 1, floor_mat)
			if mesh.get_surface_count() > 0:
				var mi := MeshInstance3D.new()
				mi.name = "LabChunk_%d_%d" % [cx_c, cz_c]
				mi.mesh = mesh
				mi.cast_shadow = cast_sh
				mi.visibility_range_end = 66.0
				add_child(mi)
				_chunks.append(mi)

	if not occ_pts.is_empty():
		var occ_res := ArrayOccluder3D.new()
		var occ_idxs := PackedInt32Array()
		occ_idxs.resize(occ_pts.size())
		for oi: int in range(occ_pts.size()):
			occ_idxs[oi] = oi
		occ_res.set_arrays(PackedVector3Array(occ_pts), occ_idxs)
		var occ_inst := OccluderInstance3D.new()
		occ_inst.name = "LabyrinthOccluder"
		occ_inst.occluder = occ_res
		add_child(occ_inst)

	# Merged Floor + Wall Physics Body
	var body := StaticBody3D.new()
	body.name = "LabyrinthCollider"
	add_child(body)

	var floor_cs := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(float(GRID_N) * TILE + 8.0, 0.5, float(GRID_N) * TILE + 8.0)
	floor_cs.shape = floor_box
	floor_cs.position = Vector3(ORIGIN_X + float(GRID_N) * TILE * 0.5, FLOOR_Y - 0.25, ORIGIN_Z + float(GRID_N) * TILE * 0.5)
	body.add_child(floor_cs)

	# Merge consecutive closed X-runs per row into minimal BoxShape3Ds
	for tz in range(GRID_N):
		var run_start := -1
		for tx in range(GRID_N + 1):
			var closed := (tx < GRID_N) and (not is_tile_open(tx, tz))
			if closed and run_start < 0:
				run_start = tx
			elif not closed and run_start >= 0:
				var run_len := tx - run_start
				var cs := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(float(run_len) * TILE, WALL_H, TILE)
				cs.shape = box
				cs.position = Vector3(
					ORIGIN_X + (float(run_start) + float(run_len) * 0.5) * TILE,
					FLOOR_Y + WALL_H * 0.5,
					ORIGIN_Z + (float(tz) + 0.5) * TILE
				)
				body.add_child(cs)
				run_start = -1


func _add_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, nrm: Vector3) -> void:
	st.set_normal(nrm)
	st.set_uv(Vector2(0, 1)); st.add_vertex(p0)
	st.set_uv(Vector2(0, 0)); st.add_vertex(p1)
	st.set_uv(Vector2(1, 0)); st.add_vertex(p2)
	st.set_uv(Vector2(0, 1)); st.add_vertex(p0)
	st.set_uv(Vector2(1, 0)); st.add_vertex(p2)
	st.set_uv(Vector2(1, 1)); st.add_vertex(p3)


func _sync_chunk_shadows() -> void:
	var cast_sh := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if int(ConfigManager.graphics.get("shadows", 1)) >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mi in _chunks:
		if is_instance_valid(mi):
			mi.cast_shadow = cast_sh


func _build_lamps() -> void:
	var fixture_mat := StandardMaterial3D.new()
	fixture_mat.albedo_color = Color(0.14, 0.14, 0.16)
	fixture_mat.metallic = 0.8

	var bulb_mat := StandardMaterial3D.new()
	bulb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb_mat.vertex_color_use_as_albedo = true
	bulb_mat.albedo_color = Color.WHITE

	var bulb_mesh := SphereMesh.new()
	bulb_mesh.radius = 0.16; bulb_mesh.height = 0.24; bulb_mesh.radial_segments = 10; bulb_mesh.rings = 5
	bulb_mesh.material = bulb_mat
	var cage_mesh := BoxMesh.new()
	cage_mesh.size = Vector3(0.46, 0.14, 0.46)
	cage_mesh.material = fixture_mat

	var lamp_positions: Array[Vector3] = []
	var lamp_colors: Array[Color] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 9941
	for tz in range(1, GRID_N - 1, 2):
		for tx in range(1, GRID_N - 1, 2):
			if not is_tile_open(tx, tz):
				continue
			# Keep ~74% of cells dim shadowy stretches while ensuring regular lantern landmarks
			var near_ent := (Vector2i(tx, tz) - ENTRANCE_TILE).length() < 3.0
			if not near_ent and rng.randf() > 0.26:
				continue
			var pos := tile_to_world(tx, tz) + Vector3(0.0, WALL_H - 0.18, 0.0)
			var eerie_sickly := rng.randf() < 0.35
			var col := Color(0.86, 0.32, 0.22) if (eerie_sickly and not near_ent) else Color(1.0, 0.72, 0.36)
			var idx := lamp_positions.size()
			lamp_positions.append(pos)
			lamp_colors.append(col * 2.6)
			_lamps.append({
				"idx": idx,
				"pos": pos - Vector3(0.0, 0.45, 0.0),
				"col": col,
				"phase": rng.randf() * 50.0,
				"broken": (not near_ent) and rng.randf() < 0.65,
				"energy": rng.randf_range(2.6, 4.0) if near_ent else rng.randf_range(2.4, 3.8)
			})

	var n_lamps := lamp_positions.size()
	if n_lamps > 0:
		var cage_mm := MultiMesh.new()
		cage_mm.transform_format = MultiMesh.TRANSFORM_3D
		cage_mm.instance_count = n_lamps
		cage_mm.mesh = cage_mesh
		_bulb_mm = MultiMesh.new()
		_bulb_mm.transform_format = MultiMesh.TRANSFORM_3D
		_bulb_mm.use_colors = true
		_bulb_mm.instance_count = n_lamps
		_bulb_mm.mesh = bulb_mesh
		for li in range(n_lamps):
			var lp := lamp_positions[li]
			cage_mm.set_instance_transform(li, Transform3D(Basis.IDENTITY, lp + Vector3(0.0, 0.12, 0.0)))
			_bulb_mm.set_instance_transform(li, Transform3D(Basis.IDENTITY, lp))
			_bulb_mm.set_instance_color(li, lamp_colors[li])
		var cage_mmi := MultiMeshInstance3D.new()
		cage_mmi.name = "LabLampCagesMM"
		cage_mmi.multimesh = cage_mm
		cage_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cage_mmi)
		var bulb_mmi := MultiMeshInstance3D.new()
		bulb_mmi.name = "LabLampBulbsMM"
		bulb_mmi.multimesh = _bulb_mm
		bulb_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(bulb_mmi)

	# Pooled 4 hardware lights (kept visible=true with energy=0 when idle so OpenGL never recompiles light shaders)
	for i in range(4):
		var l := OmniLight3D.new()
		l.name = "LabFlickerLight_%d" % i
		l.omni_range = 17.5
		l.omni_attenuation = 1.35
		l.shadow_enabled = false
		l.light_energy = 0.0
		l.visible = true
		add_child(l)
		_light_pool.append(l)


func _is_corridor_tile(tx: int, tz: int) -> int:
	# Returns 1 for N/S corridor (walls on X), 2 for E/W corridor (walls on Z), 0 otherwise
	if not is_tile_open(tx, tz):
		return 0
	var n := is_tile_open(tx, tz - 1)
	var s := is_tile_open(tx, tz + 1)
	var w := is_tile_open(tx - 1, tz)
	var e := is_tile_open(tx + 1, tz)
	if n and s and not w and not e:
		return 1
	if w and e and not n and not s:
		return 2
	return 0


func _build_teleports() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31415

	var path_set: Dictionary = {}
	for pt: Vector2i in _bfs_path:
		path_set[pt] = true

	var floor_candidates: Array[Dictionary] = []
	var corr_candidates: Array[Dictionary] = []
	var dest_tiles: Array[Vector2i] = []

	for tz in range(3, GRID_N - 3):
		for tx in range(3, GRID_N - 3):
			var t := Vector2i(tx, tz)
			if not is_tile_open(tx, tz) or t == ENTRANCE_TILE or t == _exit_tile:
				continue
			if (t - ENTRANCE_TILE).length() < 4.5 or (t - _exit_tile).length() < 4.5:
				continue
			var ctype := _is_corridor_tile(tx, tz)
			if ctype != 0:
				if path_set.has(t):
					floor_candidates.append({"tile": t, "axis": ctype})
				else:
					corr_candidates.append({"tile": t, "axis": ctype})
			elif tx % 2 == 1 and tz % 2 == 1:
				dest_tiles.append(t)

	floor_candidates.shuffle()
	corr_candidates.shuffle()
	dest_tiles.shuffle()

	var used_spots: Array[Vector2i] = []
	var pick_dest := func(src_tile: Vector2i) -> Vector3:
		for dt_t: Vector2i in dest_tiles:
			if (dt_t - src_tile).length() > 14.0 and (dt_t - ENTRANCE_TILE).length() > 4.0:
				return tile_to_world(dt_t.x, dt_t.y) + Vector3(0, 0.08, 0)
		return get_entrance_pos()

	# 6 Jumpable Floor One-Way Teleports
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.06, 0.01, 0.08)
	floor_mat.emission_enabled = true
	floor_mat.emission = Color(0.88, 0.14, 0.42)
	floor_mat.emission_energy_multiplier = 2.4

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.95, 0.25, 0.35)
	rim_mat.emission_enabled = true; rim_mat.emission = Color(0.95, 0.20, 0.35); rim_mat.emission_energy_multiplier = 3.2

	var placed_floor := 0
	for fc: Dictionary in floor_candidates:
		if placed_floor >= 6:
			break
		var t: Vector2i = fc["tile"]
		var too_close := false
		for u: Vector2i in used_spots:
			if (u - t).length() < 7.0:
				too_close = true; break
		if too_close:
			continue
		used_spots.append(t)
		placed_floor += 1
		var wpos := tile_to_world(t.x, t.y)
		var axis := int(fc["axis"]) # 1 = runs N/S, 2 = runs E/W
		var trap_sz := Vector3(5.6, 0.08, 2.8) if axis == 1 else Vector3(2.8, 0.08, 5.6)

		var p_mi := MeshInstance3D.new()
		var pm := BoxMesh.new(); pm.size = trap_sz
		p_mi.mesh = pm; p_mi.material_override = floor_mat; p_mi.position = wpos + Vector3(0, 0.03, 0)
		p_mi.visibility_range_end = 48.0
		add_child(p_mi)

		# Glowing edge bars clearly signaling jumpable abyss rift!
		for side: float in [-1.0, 1.0]:
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(5.6, 0.12, 0.18) if axis == 1 else Vector3(0.18, 0.12, 5.6)
			bar.mesh = bm; bar.material_override = rim_mat
			bar.position = wpos + (Vector3(0, 0.05, side * 1.4) if axis == 1 else Vector3(side * 1.4, 0.05, 0))
			bar.visibility_range_end = 48.0
			add_child(bar)

		_teleports.append({
			"type": "floor",
			"pos": wpos,
			"half_x": trap_sz.x * 0.46,
			"half_z": trap_sz.z * 0.46,
			"dest": pick_dest.call(t),
			"ring": p_mi
		})

	# 4 Corridor Archway One-Way Teleports (along passage width)
	var arch_mat := StandardMaterial3D.new()
	arch_mat.albedo_color = Color(0.45, 0.14, 0.92, 0.72)
	arch_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	arch_mat.emission_enabled = true
	arch_mat.emission = Color(0.55, 0.20, 1.0)
	arch_mat.emission_energy_multiplier = 3.4
	arch_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var placed_corr := 0
	for cc: Dictionary in corr_candidates:
		if placed_corr >= 4:
			break
		var t: Vector2i = cc["tile"]
		var too_close := false
		for u: Vector2i in used_spots:
			if (u - t).length() < 6.0:
				too_close = true; break
		if too_close:
			continue
		used_spots.append(t)
		placed_corr += 1
		var wpos := tile_to_world(t.x, t.y)
		var axis := int(cc["axis"])
		var gate := MeshInstance3D.new()
		var gm := CylinderMesh.new()
		gm.top_radius = 2.2; gm.bottom_radius = 2.2; gm.height = 0.22; gm.radial_segments = 18
		gate.mesh = gm; gate.material_override = arch_mat
		gate.position = wpos + Vector3(0, 2.0, 0)
		gate.rotation = Vector3(PI * 0.5, 0.0 if axis == 1 else PI * 0.5, 0.0)
		gate.visibility_range_end = 48.0
		add_child(gate)

		_teleports.append({
			"type": "corridor",
			"pos": wpos,
			"half_x": 2.1,
			"half_z": 2.1,
			"dest": pick_dest.call(t),
			"ring": gate
		})


func _build_clues() -> void:
	# Only a FEW subtle phosphorescent wall arrows along ~7 widely-spaced junction tiles!
	if _bfs_path.size() < 12:
		return
	var clue_mat := StandardMaterial3D.new()
	clue_mat.albedo_color = Color(0.28, 0.94, 0.58)
	clue_mat.emission_enabled = true
	clue_mat.emission = Color(0.22, 0.92, 0.52)
	clue_mat.emission_energy_multiplier = 1.6

	var count := 7
	for ci in range(count):
		var p_idx := clampi(int(round(float(ci + 1) / float(count + 1) * float(_bfs_path.size() - 2))), 2, _bfs_path.size() - 2)
		var cur := _bfs_path[p_idx]
		var nxt := _bfs_path[p_idx + 1]
		var d := nxt - cur
		var yaw := atan2(float(-d.x), float(-d.y))
		var wpos := tile_to_world(cur.x, cur.y) + Vector3(0, 1.55, 0)

		var lbl := Label3D.new()
		lbl.font = ConfigManager.get_ui_font()
		lbl.text = "➜"
		lbl.position = wpos + Vector3(0, 0.2, 0)
		lbl.rotation.y = yaw
		lbl.pixel_size = 0.012
		lbl.font_size = 44
		lbl.modulate = Color(0.32, 0.96, 0.58, 0.72)
		lbl.outline_size = 2
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		add_child(lbl)

		var stone_mark := MeshInstance3D.new()
		var sm := PrismMesh.new(); sm.size = Vector3(0.45, 0.55, 0.12)
		stone_mark.mesh = sm; stone_mark.material_override = clue_mat
		stone_mark.position = wpos + Vector3(float(d.x) * 1.1, -1.45, float(d.y) * 1.1)
		stone_mark.rotation = Vector3(-PI * 0.5, yaw, 0.0)
		add_child(stone_mark)

		_clues.append({"pos": tile_to_world(cur.x, cur.y), "found": false})


func _build_exit_sanctuary() -> void:
	_sanctuary_pos = tile_to_world(_exit_tile.x, _exit_tile.y)
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.24, 0.24, 0.28); base_mat.roughness = 0.6; base_mat.metallic = 0.4
	var ped := MeshInstance3D.new()
	var pm := CylinderMesh.new(); pm.top_radius = 0.75; pm.bottom_radius = 1.05; pm.height = 1.15; pm.radial_segments = 12
	ped.mesh = pm; ped.material_override = base_mat; ped.position = _sanctuary_pos + Vector3(0, 0.58, 0)
	add_child(ped)

	var crys_mat := StandardMaterial3D.new()
	crys_mat.albedo_color = Color(0.98, 0.86, 0.34)
	crys_mat.emission_enabled = true; crys_mat.emission = Color(1.0, 0.88, 0.38); crys_mat.emission_energy_multiplier = 4.0
	_altar_crystal = MeshInstance3D.new()
	var cm := BoxMesh.new(); cm.size = Vector3(0.46, 0.72, 0.46)
	_altar_crystal.mesh = cm; _altar_crystal.material_override = crys_mat
	_altar_crystal.position = _sanctuary_pos + Vector3(0, 1.72, 0)
	_altar_crystal.rotation = Vector3(0.35, 0.45, 0.25)
	add_child(_altar_crystal)

	_altar_light = OmniLight3D.new()
	_altar_light.position = _sanctuary_pos + Vector3(0, 2.35, 0)
	_altar_light.light_color = Color(1.0, 0.86, 0.42)
	_altar_light.light_energy = 5.5
	_altar_light.omni_range = 18.0
	_altar_light.shadow_enabled = false
	add_child(_altar_light)

	var ab := StaticBody3D.new()
	ab.collision_layer = 2; ab.collision_mask = 0
	ab.position = _sanctuary_pos + Vector3(0, 1.25, 0)
	var cs := CollisionShape3D.new(); var box := BoxShape3D.new(); box.size = Vector3(2.0, 2.4, 2.0); cs.shape = box
	ab.add_child(cs)
	ab.set_meta("interact_id", "labyrinth_altar")
	ab.set_meta("interact_title", ConfigManager.t("prop_lab_exit_altar"))
	add_child(ab)


func _build_monster_mesh(is_crawler: bool, mats: Dictionary) -> Node3D:
	var root := Node3D.new()
	var skin: StandardMaterial3D = mats["crawler_skin"] if is_crawler else mats["stalker_skin"]
	var eye_mat: StandardMaterial3D = mats["eye"]
	var mask_mat: StandardMaterial3D = mats["mask"]

	var h_scale := 0.85 if is_crawler else 1.28
	var torso := MeshInstance3D.new()
	var tm := CapsuleMesh.new(); tm.radius = 0.34; tm.height = 1.45 * h_scale
	torso.mesh = tm; torso.material_override = skin
	torso.position = Vector3(0, 1.15 * h_scale, 0)
	torso.rotation.x = 0.45 if is_crawler else 0.18
	root.add_child(torso)

	var head := MeshInstance3D.new()
	var hm := SphereMesh.new(); hm.radius = 0.30; hm.height = 0.72
	head.mesh = hm; head.material_override = mask_mat
	head.position = Vector3(0, 2.02 * h_scale, -0.22)
	root.add_child(head)

	for sx: float in [-0.11, 0.11]:
		var eye := MeshInstance3D.new()
		var em := SphereMesh.new(); em.radius = 0.055; em.height = 0.10
		eye.mesh = em; eye.material_override = eye_mat
		eye.position = head.position + Vector3(sx, 0.04, -0.25)
		root.add_child(eye)

	for side: float in [-1.0, 1.0]:
		var arm := MeshInstance3D.new()
		var am := CylinderMesh.new(); am.top_radius = 0.07; am.bottom_radius = 0.03; am.height = 1.35 * h_scale
		arm.mesh = am; arm.material_override = skin
		arm.position = Vector3(side * 0.42, 1.18 * h_scale, -0.18)
		arm.rotation = Vector3(-0.65, 0.0, side * 0.16)
		root.add_child(arm)

	return root


func _spawn_monsters() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40404
	var open_cells: Array[Vector2i] = []
	for tz in range(3, GRID_N - 3, 2):
		for tx in range(3, GRID_N - 3, 2):
			var t := Vector2i(tx, tz)
			if is_tile_open(tx, tz) and (t - ENTRANCE_TILE).length() > 7.5 and (t - _exit_tile).length() > 4.0:
				open_cells.append(t)
	open_cells.shuffle()

	var stalker_skin := StandardMaterial3D.new()
	stalker_skin.albedo_color = Color(0.05, 0.04, 0.06); stalker_skin.roughness = 0.85
	var crawler_skin := StandardMaterial3D.new()
	crawler_skin.albedo_color = Color(0.11, 0.06, 0.07); crawler_skin.roughness = 0.85
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(1.0, 0.10, 0.12)
	eye_mat.emission_enabled = true; eye_mat.emission = Color(1.0, 0.08, 0.10); eye_mat.emission_energy_multiplier = 6.5
	var mask_mat := StandardMaterial3D.new()
	mask_mat.albedo_color = Color(0.68, 0.64, 0.58); mask_mat.roughness = 0.7
	var m_mats := {"stalker_skin": stalker_skin, "crawler_skin": crawler_skin, "eye": eye_mat, "mask": mask_mat}

	for i in range(mini(9, open_cells.size())):
		var cell := open_cells[i]
		var is_crawler := (i % 3 == 2)
		var mnode := _build_monster_mesh(is_crawler, m_mats)
		mnode.position = tile_to_world(cell.x, cell.y)
		add_child(mnode)
		_monsters.append({
			"node": mnode,
			"tile": cell,
			"target_pos": tile_to_world(cell.x, cell.y),
			"crawler": is_crawler,
			"speed": 4.9 if is_crawler else 4.2,
			"chase_speed": 7.6 if is_crawler else 6.8,
			"chasing": false,
			"groan_cd": rng.randf_range(2.0, 7.0),
			"phase": rng.randf() * TAU,
			"stagger_t": 0.0
		})


func claim_sanctuary() -> bool:
	if _sanctuary_claimed:
		return false
	_sanctuary_claimed = true
	if _altar_crystal:
		_altar_crystal.visible = false
	sanctuary_claimed.emit()
	return true


func _pick_next_patrol_target(cur_tile: Vector2i, prev_dir: Vector2i = Vector2i.ZERO) -> Vector2i:
	var opts: Array[Vector2i] = []
	for d: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		var n := cur_tile + d
		if n == TUNNEL_LINK_TILE:
			continue
		if is_tile_open(n.x, n.y):
			opts.append(n)
	if opts.is_empty():
		return cur_tile
	if opts.size() > 1 and prev_dir != Vector2i.ZERO:
		var back := cur_tile - prev_dir
		if back in opts:
			opts.erase(back)
	return opts[randi() % opts.size()]


func _process(delta: float) -> void:
	var t_now := Time.get_ticks_msec() * 0.001
	_tp_cooldown = maxf(0.0, _tp_cooldown - delta)
	_caught_cooldown = maxf(0.0, _caught_cooldown - delta)
	_flicker_sfx_cd = maxf(0.0, _flicker_sfx_cd - delta)

	if _altar_crystal and not _sanctuary_claimed:
		_altar_crystal.rotate_y(delta * 1.4)
		_altar_crystal.position.y = FLOOR_Y + 1.72 + sin(t_now * 2.5) * 0.14

	if _player == null:
		return
	var p_pos := _player.global_position
	var in_labyrinth := p_pos.y < -2.0
	if not in_labyrinth:
		for l: OmniLight3D in _light_pool:
			l.light_energy = 0.0
		_chase_intensity = 0.0
		return

	# Flickering sparse cage lamps (keep ONLY 4 closest hardware lights active, zero allocations)
	var b_d2: Array[float] = [1e9, 1e9, 1e9, 1e9]
	var b_i: Array[int] = [-1, -1, -1, -1]
	var b_m: Array[float] = [1.0, 1.0, 1.0, 1.0]
	for li in range(_lamps.size()):
		var lmp: Dictionary = _lamps[li]
		var lp: Vector3 = lmp["pos"]
		var d2 := lp.distance_squared_to(p_pos)
		if d2 < 900.0:
			var mult := 1.0
			if bool(lmp["broken"]):
				var ph := float(lmp["phase"])
				var s := sin(t_now * 17.0 + ph) * sin(t_now * 6.3 + ph * 0.7)
				if s < -0.52:
					mult = 0.04
					if d2 < 144.0 and _flicker_sfx_cd <= 0.0:
						_flicker_sfx_cd = 2.8
						AudioSfx.play_horror_flicker(0.0)
				elif s < 0.05:
					mult = 0.45
				if _bulb_mm:
					_bulb_mm.set_instance_color(int(lmp["idx"]), (lmp["col"] as Color) * (2.6 * mult))
			for k in range(4):
				if d2 < b_d2[k]:
					for m_shift in range(3, k, -1):
						b_d2[m_shift] = b_d2[m_shift - 1]
						b_i[m_shift] = b_i[m_shift - 1]
						b_m[m_shift] = b_m[m_shift - 1]
					b_d2[k] = d2
					b_i[k] = li
					b_m[k] = mult
					break
	for pi in range(_light_pool.size()):
		var ol := _light_pool[pi]
		var idx := b_i[pi]
		if idx >= 0:
			var lmp: Dictionary = _lamps[idx]
			ol.global_position = lmp["pos"]
			ol.light_color = lmp["col"]
			ol.light_energy = float(lmp["energy"]) * b_m[pi]
		else:
			ol.light_energy = 0.0

	# Track discovered exit clues
	for cl: Dictionary in _clues:
		if not bool(cl["found"]) and p_pos.distance_squared_to(cl["pos"] as Vector3) < 25.0:
			cl["found"] = true
			_clues_found += 1
			clue_discovered.emit(_clues_found)

	# One-way teleports (corridor arches & jumpable floor traps!)
	if _tp_cooldown <= 0.0:
		for tp: Dictionary in _teleports:
			var tp_pos: Vector3 = tp["pos"]
			if absf(p_pos.x - tp_pos.x) < float(tp["half_x"]) and absf(p_pos.z - tp_pos.z) < float(tp["half_z"]):
				var is_floor := str(tp["type"]) == "floor"
				# Floor rifts can cleanly be jumped over (apex ~0.95m above floor)!
				if (not is_floor) or (p_pos.y < FLOOR_Y + 0.48):
					_tp_cooldown = 1.6
					_player.global_position = tp["dest"] as Vector3
					_player.velocity = Vector3.ZERO
					AudioSfx.play_horror_teleport()
					teleport_triggered.emit()
					return

	# Scary ambient stone drips & distant metallic echoes
	_ambience_timer -= delta
	if _ambience_timer <= 0.0:
		_ambience_timer = randf_range(3.5, 7.8)
		AudioSfx.play_horror_drip(randf_range(-0.75, 0.75))

	# Stalker & Crawler Monster AI + Patrol/Hunt
	var flashlight_on := _player.has_method("is_lantern_on") and bool(_player.call("is_lantern_on"))
	var detect_r := 26.0 if flashlight_on else 14.0
	var p_tile := world_to_tile(p_pos)
	var max_threat := 0.0

	for m: Dictionary in _monsters:
		var node: Node3D = m["node"]
		var m_pos := node.global_position
		var dist := m_pos.distance_to(p_pos)
		m["groan_cd"] = float(m["groan_cd"]) - delta
		m["stagger_t"] = maxf(0.0, float(m["stagger_t"]) - delta)

		var m_vis := dist < 52.0
		if node.visible != m_vis:
			node.visible = m_vis
		if dist > 64.0:
			continue

		# Line-of-sight along tile row/col or close corridor hearing
		var cur_tile := world_to_tile(m_pos)
		var sees_player := false
		if dist < detect_r:
			if cur_tile.x == p_tile.x:
				var clear_z := true
				for step_z in range(mini(cur_tile.y, p_tile.y), maxi(cur_tile.y, p_tile.y) + 1):
					if not is_tile_open(cur_tile.x, step_z):
						clear_z = false; break
				sees_player = clear_z
			elif cur_tile.y == p_tile.y:
				var clear_x := true
				for step_x in range(mini(cur_tile.x, p_tile.x), maxi(cur_tile.x, p_tile.x) + 1):
					if not is_tile_open(step_x, cur_tile.y):
						clear_x = false; break
				sees_player = clear_x
			elif dist < (11.5 if flashlight_on else 6.8):
				sees_player = true

		var was_chasing := bool(m["chasing"])
		m["chasing"] = sees_player
		if sees_player and not was_chasing and float(m["groan_cd"]) <= 1.5:
			m["groan_cd"] = 3.2
			AudioSfx.play_horror_monster(clampf((m_pos.x - p_pos.x) / 14.0, -1.0, 1.0), clampf(1.0 - dist / 26.0, 0.3, 1.0))
		elif float(m["groan_cd"]) <= 0.0:
			m["groan_cd"] = randf_range(4.5, 9.5)
			if dist < 34.0:
				AudioSfx.play_horror_monster(clampf((m_pos.x - p_pos.x) / 18.0, -1.0, 1.0), clampf(1.0 - dist / 34.0, 0.2, 0.75))

		if dist < 24.0:
			max_threat = maxf(max_threat, clampf(1.0 - dist / 24.0, 0.0, 1.0))

		# Flashlight glare in monster's face briefly slows its lunge!
		if flashlight_on and dist < 9.5 and sees_player:
			var to_m := (m_pos - p_pos).normalized()
			var p_cam: Camera3D = _player.get_camera() if _player.has_method("get_camera") else null
			if p_cam and (-p_cam.global_transform.basis.z).dot(to_m) > 0.84:
				m["stagger_t"] = 0.28

		var spd := float(m["chase_speed"] if sees_player else m["speed"])
		if float(m["stagger_t"]) > 0.0:
			spd *= 0.42

		var tgt_pos: Vector3 = m["target_pos"]
		if sees_player:
			if cur_tile == p_tile:
				tgt_pos = Vector3(p_pos.x, FLOOR_Y, p_pos.z)
			else:
				var step_dir := Vector2i(signi(p_tile.x - cur_tile.x), 0)
				if step_dir == Vector2i.ZERO or not is_tile_open(cur_tile.x + step_dir.x, cur_tile.y):
					step_dir = Vector2i(0, signi(p_tile.y - cur_tile.y))
				if is_tile_open(cur_tile.x + step_dir.x, cur_tile.y + step_dir.y):
					tgt_pos = tile_to_world(cur_tile.x + step_dir.x, cur_tile.y + step_dir.y)
				elif dist < 6.0:
					tgt_pos = Vector3(p_pos.x, FLOOR_Y, p_pos.z)
			m["target_pos"] = tgt_pos
		elif m_pos.distance_to(tgt_pos) < 0.55:
			var prev_t: Vector2i = m["tile"]
			var next_t := _pick_next_patrol_target(cur_tile, cur_tile - prev_t)
			m["tile"] = cur_tile
			m["target_pos"] = tile_to_world(next_t.x, next_t.y)
			tgt_pos = m["target_pos"]

		var move_v := Vector3(tgt_pos.x - m_pos.x, 0.0, tgt_pos.z - m_pos.z)
		if move_v.length_squared() > 0.01:
			var dir_n := move_v.normalized()
			node.global_position += dir_n * spd * delta
			node.global_position.y = FLOOR_Y + absf(sin(t_now * spd * 1.4 + float(m["phase"]))) * 0.08
			var desired_yaw := atan2(-dir_n.x, -dir_n.z)
			node.rotation.y = lerp_angle(node.rotation.y, desired_yaw, clampf(delta * 6.5, 0.0, 1.0))
			node.rotation.z = sin(t_now * spd * 1.4 + float(m["phase"])) * 0.08

		if dist < 1.45 and _caught_cooldown <= 0.0 and p_pos.distance_to(get_entrance_pos()) > 7.0:
			_caught_cooldown = 2.0
			_player.global_position = get_entrance_pos()
			_player.velocity = Vector3.ZERO
			AudioSfx.play_horror_scare()
			player_caught.emit()
			return

	_chase_intensity = max_threat
