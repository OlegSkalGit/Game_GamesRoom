class_name BasementLabyrinth
extends Node3D

signal player_caught
signal teleport_triggered
signal teleport_shortcut
signal scare_pulse
signal sanctuary_claimed
signal clue_discovered(total_found: int)
signal random_door_entered
signal lava_portal_entered
signal dread_pulse

const TILE := 6.0
const GRID_N := 69 # 34x34 logical maze cells (odd indices 1..67) -> 414m x 414m under whole valley
const WALL_H := 4.35
const FLOOR_Y := -14.0
const ORIGIN_X := -198.5 # Guarantees tile (35, 29) center == world (14.5, -30.0)
const ORIGIN_Z := -207.0

const ENTRANCE_TILE := Vector2i(35, 29)
const TUNNEL_LINK_TILE := Vector2i(35, 30)

var _grid: PackedByteArray = PackedByteArray() # 0 = open, 1 = wall
var _tile_elev: PackedFloat32Array = PackedFloat32Array()
var _elev_stats: Vector2 = Vector2.ZERO
var _exit_tile: Vector2i = Vector2i(1, 1)
var _bfs_path: Array[Vector2i] = []

var _player: Node3D
var _lamps: Array[Dictionary] = []
var _bulb_mm: MultiMesh
var _chunks: Array[MeshInstance3D] = []
var _light_pool: Array[OmniLight3D] = []
var _teleports: Array[Dictionary] = [] # {"type":"corridor"|"floor", "pos":Vector3, "dir":Vector3, "dest":Vector3, "ring":Node3D, "shortcut":bool}
var _lava_portals: Array[Dictionary] = [] # {"pos":Vector3, "tile":Vector2i, "ring":Node3D}
var _vortex_rings: Array[Node3D] = []
var _clues: Array[Dictionary] = []
var _clues_found: int = 0
const AltarBuilder = preload("res://scripts/world/minigame_altar_builder.gd")

var _curios: Dictionary = {}
var _fun_props: Dictionary = {}
var _fun_spin_nodes: Array[Node3D] = []
var _game_altars: Dictionary = {}
var _frozen: bool = false
var _maze_body: StaticBody3D
var _wall_mark_nodes: Array[MeshInstance3D] = []
var _wall_mark_tfs: Array[Transform3D] = []
var _wall_mark_col_idxs: Array[int] = []
var _wall_mark_mesh: QuadMesh
var _wall_mark_mats: Array[StandardMaterial3D] = []
var _wall_marks_total: int = 0
var _monsters: Array[Dictionary] = []

const MAX_WALL_MARKS := 256

var _sanctuary_pos: Vector3 = Vector3.ZERO
var _entrance_door_pos: Vector3 = Vector3(12.25, FLOOR_Y, -28.75)
var _sanctuary_claimed: bool = false
var _altar_crystal: MeshInstance3D
var _altar_light: OmniLight3D
var _beacon_pillar: MeshInstance3D
var _beacon_t: float = 0.0

var _tp_cooldown: float = 0.0
var _caught_cooldown: float = 0.0
var _door_prev_z: float = 0.0
var _door_tracking: bool = false
var _ambience_timer: float = 1.6
var _whisper_cd: float = 4.5
var _dread_timer: float = 5.5
var _heartbeat_cd: float = 0.0
var _blackout_t: float = 0.0
var _flicker_sfx_cd: float = 0.0
var _chase_intensity: float = 0.0
var _drip_drops: Array[Dictionary] = []
var _drip_mm: MultiMeshInstance3D
var _drip_mat: ShaderMaterial
var _lamp_last_cols: Array[Color] = []
var _phantom_eyes: Node3D
var _phantom_t: float = 0.0
var _built: bool = false


func is_built() -> bool:
	return _built


func prepare_lazy(p_player: Node3D) -> void:
	_player = p_player
	visible = false
	set_process(false)


func ensure_built() -> void:
	if not _built:
		build_labyrinth(_player)


func build_labyrinth(p_player: Node3D) -> void:
	if _built:
		if p_player != null:
			_player = p_player
		return
	_built = true
	_player = p_player
	_generate_maze()
	_build_geometry_and_colliders()
	_build_lamps()
	_build_horror_props()
	_build_ambient_drips_and_phantom()
	_build_teleports()
	_build_lava_portals()
	_build_entrance_teleport_door()
	_init_wall_marks()
	_build_clues()
	_build_exit_sanctuary()
	_build_curios()
	_build_fun_attractions()
	_build_minigame_altars()
	_precompute_lamp_guidance()
	_spawn_monsters()
	if not ConfigManager.graphics_changed.is_connected(_sync_chunk_shadows):
		ConfigManager.graphics_changed.connect(_sync_chunk_shadows)
	set_process(visible)


func _exit_tree() -> void:
	if ConfigManager.graphics_changed.is_connected(_sync_chunk_shadows):
		ConfigManager.graphics_changed.disconnect(_sync_chunk_shadows)


func get_fun_props_count() -> int:
	ensure_built()
	return _fun_props.size()


func get_clues_total() -> int:
	ensure_built()
	return _clues.size()


func get_tile_elevation(tx: int, tz: int) -> float:
	if tx < 0 or tz < 0 or tx >= GRID_N or tz >= GRID_N or _tile_elev.is_empty():
		return 0.0
	return _tile_elev[tz * GRID_N + tx]


func get_elevation_bounds() -> Vector2:
	ensure_built()
	return _elev_stats


func get_lava_portals() -> Array[Dictionary]:
	ensure_built()
	return _lava_portals


func get_outside_door_pos() -> Vector3:
	return Vector3(14.5, FLOOR_Y + 0.06, -24.8)


func _get_stair_endpoints(tx: int, tz: int) -> Array:
	if _tile_elev.is_empty():
		return [0, 0.0, 0.0]
	var x_odd := (tx % 2 == 1)
	var z_odd := (tz % 2 == 1)
	if (not x_odd) and z_odd and tx > 0 and tx < GRID_N - 1:
		var e0 := get_tile_elevation(tx - 1, tz)
		var e1 := get_tile_elevation(tx + 1, tz)
		if absf(e1 - e0) > 0.05:
			return [1, e0, e1]
	elif x_odd and (not z_odd) and tz > 0 and tz < GRID_N - 1:
		var e0 := get_tile_elevation(tx, tz - 1)
		var e1 := get_tile_elevation(tx, tz + 1)
		if absf(e1 - e0) > 0.05:
			return [2, e0, e1]
	var e := get_tile_elevation(tx, tz)
	return [0, e, e]


func get_floor_y_at(wx: float, wz: float) -> float:
	var tx := clampi(int(floor((wx - ORIGIN_X) / TILE)), 0, GRID_N - 1)
	var tz := clampi(int(floor((wz - ORIGIN_Z) / TILE)), 0, GRID_N - 1)
	var ep := _get_stair_endpoints(tx, tz)
	var axis := int(ep[0])
	if axis == 1:
		var u := clampf((wx - (ORIGIN_X + float(tx) * TILE)) / TILE, 0.0, 1.0)
		return FLOOR_Y + lerpf(float(ep[1]), float(ep[2]), u)
	elif axis == 2:
		var v := clampf((wz - (ORIGIN_Z + float(tz) * TILE)) / TILE, 0.0, 1.0)
		return FLOOR_Y + lerpf(float(ep[1]), float(ep[2]), v)
	return FLOOR_Y + float(ep[1])


func tile_to_world(tx: int, tz: int) -> Vector3:
	return Vector3(ORIGIN_X + (float(tx) + 0.5) * TILE, FLOOR_Y + get_tile_elevation(tx, tz), ORIGIN_Z + (float(tz) + 0.5) * TILE)


func world_to_tile(pos: Vector3) -> Vector2i:
	var tx := int(floor((pos.x - ORIGIN_X) / TILE))
	var tz := int(floor((pos.z - ORIGIN_Z) / TILE))
	return Vector2i(clampi(tx, 0, GRID_N - 1), clampi(tz, 0, GRID_N - 1))


func is_tile_open(tx: int, tz: int) -> bool:
	ensure_built()
	if tx < 0 or tz < 0 or tx >= GRID_N or tz >= GRID_N:
		return false
	return _grid[tz * GRID_N + tx] == 0


func get_entrance_pos() -> Vector3:
	ensure_built()
	return tile_to_world(ENTRANCE_TILE.x, ENTRANCE_TILE.y) + Vector3(0.0, 0.06, 0.0)


func get_exit_pos() -> Vector3:
	ensure_built()
	return _sanctuary_pos


func get_clues_found() -> int:
	return _clues_found


func get_monsters_count() -> int:
	ensure_built()
	return _monsters.size()


func get_teleports() -> Array[Dictionary]:
	ensure_built()
	return _teleports


func get_chase_intensity() -> float:
	return _chase_intensity


func verify_bfs_solvable() -> int:
	ensure_built()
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
	_generate_elevations()


func _generate_elevations() -> void:
	_tile_elev.resize(GRID_N * GRID_N)
	_tile_elev.fill(0.0)
	# 5 vertical dungeon floors: -10.2m (Deep Abyss -3F), -6.8m (-2F), -3.4m (-1F), 0.0m (Main 0F), +3.0m (Upper Vault +1F)
	for cz: int in range(1, GRID_N - 1, 2):
		for cx: int in range(1, GRID_N - 1, 2):
			if not is_tile_open(cx, cz):
				continue
			var t := Vector2i(cx, cz)
			if (t - ENTRANCE_TILE).length() < 4.5 or (t - _exit_tile).length() < 4.0 or (cx == 35 and cz >= 27):
				continue
			var h_field := cos(float(cx - 35) * 0.095) * sin(float(cz - 29) * 0.095) * 6.0 - 3.6 + sin(float(cx + cz) * 0.14) * 4.2 + cos(float(cx) * 0.22 - float(cz) * 0.18) * 2.8
			if h_field < -8.2:
				_tile_elev[cz * GRID_N + cx] = -10.2
			elif h_field < -4.8:
				_tile_elev[cz * GRID_N + cx] = -6.8
			elif h_field < -1.6:
				_tile_elev[cz * GRID_N + cx] = -3.4
			elif h_field > 1.8:
				_tile_elev[cz * GRID_N + cx] = 3.0
			else:
				_tile_elev[cz * GRID_N + cx] = 0.0

	# Guarantee every stair/ramp step between adjacent chambers differs by <= 3.6m (smooth multi-floor climbs/descents!)
	var is_locked_flat := func(lx: int, lz: int) -> bool:
		var t := Vector2i(lx, lz)
		return (t - ENTRANCE_TILE).length() < 4.5 or (t - _exit_tile).length() < 4.0 or (lx == 35 and lz >= 27)
	for _pass: int in range(8):
		for tz: int in range(1, GRID_N - 1):
			for tx: int in range(1, GRID_N - 1):
				if not is_tile_open(tx, tz):
					continue
				var ax := -1
				var bx := -1
				var az := -1
				var bz := -1
				if (tx % 2 == 0) and (tz % 2 == 1):
					ax = tx - 1; az = tz; bx = tx + 1; bz = tz
				elif (tx % 2 == 1) and (tz % 2 == 0):
					ax = tx; az = tz - 1; bx = tx; bz = tz + 1
				else:
					continue
				var ea := _tile_elev[az * GRID_N + ax]
				var eb := _tile_elev[bz * GRID_N + bx]
				if absf(eb - ea) > 3.6:
					var lock_a: bool = is_locked_flat.call(ax, az)
					var lock_b: bool = is_locked_flat.call(bx, bz)
					if lock_a and not lock_b:
						_tile_elev[bz * GRID_N + bx] = clampf(ea + signf(eb - ea) * 3.4, -10.2, 3.0)
					elif lock_b and not lock_a:
						_tile_elev[az * GRID_N + ax] = clampf(eb + signf(ea - eb) * 3.4, -10.2, 3.0)
					elif Vector2i(ax, az).distance_to(ENTRANCE_TILE) > Vector2i(bx, bz).distance_to(ENTRANCE_TILE):
						_tile_elev[az * GRID_N + ax] = clampf(eb + signf(ea - eb) * 3.4, -10.2, 3.0)
					else:
						_tile_elev[bz * GRID_N + bx] = clampf(ea + signf(eb - ea) * 3.4, -10.2, 3.0)

	var min_e := 0.0
	var max_e := 0.0
	for tz: int in range(1, GRID_N - 1):
		for tx: int in range(1, GRID_N - 1):
			if not is_tile_open(tx, tz):
				continue
			if (tx % 2 == 0) and (tz % 2 == 1):
				_tile_elev[tz * GRID_N + tx] = 0.5 * (_tile_elev[tz * GRID_N + (tx - 1)] + _tile_elev[tz * GRID_N + (tx + 1)])
			elif (tx % 2 == 1) and (tz % 2 == 0):
				_tile_elev[tz * GRID_N + tx] = 0.5 * (_tile_elev[(tz - 1) * GRID_N + tx] + _tile_elev[(tz + 1) * GRID_N + tx])
			var e := _tile_elev[tz * GRID_N + tx]
			min_e = minf(min_e, e)
			max_e = maxf(max_e, e)
	_elev_stats = Vector2(min_e, max_e)


func _make_catacomb_materials() -> Array[StandardMaterial3D]:
	const CUSTOM_W := "res://assets/textures/pbr_custom/labyrinth_wall"
	const CUSTOM_F := "res://assets/textures/pbr_custom/labyrinth_floor"
	if ResourceLoader.exists(CUSTOM_W + "/diff.png") and ResourceLoader.exists(CUSTOM_F + "/diff.png"):
		return [
			PbrMat.make("labyrinth_wall", Color(0.96, 0.96, 0.96), Vector3(1.5, 1.1, 1.0), 0.85, 0.05, false, 0.90),
			PbrMat.make("labyrinth_floor", Color(0.92, 0.95, 0.98), Vector3(1.4, 1.4, 1.0), 0.72, 0.08, false, 0.75),
		]
	const SZ := 128
	var wall_img := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	var floor_img := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	var wall_h := PackedFloat32Array()
	var floor_h := PackedFloat32Array()
	wall_h.resize(SZ * SZ)
	floor_h.resize(SZ * SZ)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7711
	for y in range(SZ):
		for x in range(SZ):
			var brick_row := y / 16
			var mortar := (y % 16 == 0) or ((x + brick_row * 16) % 32 == 0)
			var n := rng.randf_range(-0.045, 0.045)
			var damp := 0.08 if ((x * 7 + y * 13) % 37 < 3 or y > SZ - 18) else 0.0
			var mold := 0.035 if ((x * 5 + y * 3) % 41 == 0) else 0.0
			var wv := clampf((0.17 if mortar else 0.36) + n - damp * 0.35, 0.10, 0.54)
			wall_h[y * SZ + x] = 0.15 if mortar else clampf(0.68 + n * 1.8 - damp * 0.25, 0.2, 1.0)
			wall_img.set_pixel(x, y, Color(wv * 0.92, wv * 0.90 + mold, wv * 0.88))
			var slab_seam := (x % 32 == 0) or (y % 32 == 0)
			var scratch := absf(float((x + y * 2) % 64) - 18.0) < 0.9 and x > 28 and x < 92
			var fv := clampf((0.14 if slab_seam else (0.20 if scratch else 0.32)) + n - damp * 0.22, 0.09, 0.50)
			floor_h[y * SZ + x] = 0.18 if slab_seam else (0.28 if scratch else clampf(0.72 + n * 1.4, 0.25, 1.0))
			floor_img.set_pixel(x, y, Color(fv * 0.87, fv * 0.90 + mold * 0.6, fv * 0.95))

	var wall_nor := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	var floor_nor := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	for y in range(SZ):
		var ym := (y - 1 + SZ) % SZ
		var yp := (y + 1) % SZ
		for x in range(SZ):
			var xm := (x - 1 + SZ) % SZ
			var xp := (x + 1) % SZ
			var wn := Vector3((wall_h[y * SZ + xm] - wall_h[y * SZ + xp]) * 2.4, (wall_h[ym * SZ + x] - wall_h[yp * SZ + x]) * 2.4, 1.0).normalized() * 0.5 + Vector3(0.5, 0.5, 0.5)
			wall_nor.set_pixel(x, y, Color(wn.x, wn.y, wn.z, 1.0))
			var fn := Vector3((floor_h[y * SZ + xm] - floor_h[y * SZ + xp]) * 2.1, (floor_h[ym * SZ + x] - floor_h[yp * SZ + x]) * 2.1, 1.0).normalized() * 0.5 + Vector3(0.5, 0.5, 0.5)
			floor_nor.set_pixel(x, y, Color(fn.x, fn.y, fn.z, 1.0))

	wall_img.generate_mipmaps()
	floor_img.generate_mipmaps()
	wall_nor.generate_mipmaps()
	floor_nor.generate_mipmaps()

	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_texture = ImageTexture.create_from_image(wall_img)
	wall_mat.normal_enabled = true
	wall_mat.normal_texture = ImageTexture.create_from_image(wall_nor)
	wall_mat.normal_scale = 0.85
	wall_mat.roughness = 0.78
	wall_mat.metallic = 0.05
	wall_mat.uv1_scale = Vector3(1.5, 1.1, 1.0)

	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = ImageTexture.create_from_image(floor_img)
	floor_mat.normal_enabled = true
	floor_mat.normal_texture = ImageTexture.create_from_image(floor_nor)
	floor_mat.normal_scale = 0.65
	floor_mat.roughness = 0.62 # Damp sheen under flashlight
	floor_mat.metallic = 0.08
	floor_mat.uv1_scale = Vector3(1.4, 1.4, 1.0)
	return [wall_mat, floor_mat]


func _build_geometry_and_colliders() -> void:
	var cast_sh := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if int(ConfigManager.graphics.get("shadows", 1)) >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mats := _make_catacomb_materials()
	var wall_mat: StandardMaterial3D = mats[0]
	var floor_mat: StandardMaterial3D = mats[1]

	# Chunk into 4x4 regions (24m x 24m) for tight frustum & occlusion culling + build single ArrayOccluder3D for maze walls/ceilings!
	var chunk_sz := 4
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
					var ep := _get_stair_endpoints(tx, tz)
					var axis := int(ep[0])
					var e0 := float(ep[1])
					var e1 := float(ep[2])
					var y0_nw := FLOOR_Y + e0
					var y0_ne := FLOOR_Y + (e1 if axis == 1 else e0)
					var y0_sw := FLOOR_Y + (e1 if axis == 2 else e0)
					var y0_se := FLOOR_Y + e1
					var yc_nw := y0_nw + WALL_H
					var yc_ne := y0_ne + WALL_H
					var yc_sw := y0_sw + WALL_H
					var yc_se := y0_se + WALL_H

					if axis == 0:
						_add_quad(st_f, Vector3(x0, y0_nw, z0), Vector3(x1, y0_ne, z0), Vector3(x1, y0_se, z1), Vector3(x0, y0_sw, z1), Vector3.UP)
					else:
						# Staircase on even parity tiles, smooth ramp descent on odd parity tiles
						var steps := 14 if ((tx + tz) % 2 == 0) else 1
						for si: int in range(steps):
							var u0 := float(si) / float(steps)
							var u1 := float(si + 1) / float(steps)
							if axis == 1:
								var sx0 := lerpf(x0, x1, u0)
								var sx1 := lerpf(x0, x1, u1)
								var sy0 := FLOOR_Y + lerpf(e0, e1, u0)
								var sy1 := FLOOR_Y + lerpf(e0, e1, u1)
								if steps == 1:
									var n_s := Vector3(e0 - e1, TILE, 0.0).normalized()
									_add_quad(st_f, Vector3(sx0, sy0, z0), Vector3(sx1, sy1, z0), Vector3(sx1, sy1, z1), Vector3(sx0, sy0, z1), n_s)
								else:
									var top_y := sy1 if e1 > e0 else sy0
									_add_quad(st_f, Vector3(sx0, top_y, z0), Vector3(sx1, top_y, z0), Vector3(sx1, top_y, z1), Vector3(sx0, top_y, z1), Vector3.UP)
									if e1 > e0:
										_add_quad(st_w, Vector3(sx0, sy0, z1), Vector3(sx0, top_y, z1), Vector3(sx0, top_y, z0), Vector3(sx0, sy0, z0), Vector3.LEFT)
									else:
										_add_quad(st_w, Vector3(sx1, sy1, z0), Vector3(sx1, top_y, z0), Vector3(sx1, top_y, z1), Vector3(sx1, sy1, z1), Vector3.RIGHT)
							else:
								var sz0 := lerpf(z0, z1, u0)
								var sz1 := lerpf(z0, z1, u1)
								var sy0 := FLOOR_Y + lerpf(e0, e1, u0)
								var sy1 := FLOOR_Y + lerpf(e0, e1, u1)
								if steps == 1:
									var n_s := Vector3(0.0, TILE, e0 - e1).normalized()
									_add_quad(st_f, Vector3(x0, sy0, sz0), Vector3(x1, sy0, sz0), Vector3(x1, sy1, sz1), Vector3(x0, sy1, sz1), n_s)
								else:
									var top_y := sy1 if e1 > e0 else sy0
									_add_quad(st_f, Vector3(x0, top_y, sz0), Vector3(x1, top_y, sz0), Vector3(x1, top_y, sz1), Vector3(x0, top_y, sz1), Vector3.UP)
									if e1 > e0:
										_add_quad(st_w, Vector3(x0, sy0, sz0), Vector3(x0, top_y, sz0), Vector3(x1, top_y, sz0), Vector3(x1, sy0, sz0), Vector3.FORWARD)
									else:
										_add_quad(st_w, Vector3(x1, sy1, sz1), Vector3(x1, top_y, sz1), Vector3(x0, top_y, sz1), Vector3(x0, sy1, sz1), Vector3.BACK)

					if Vector2i(tx, tz) != TUNNEL_LINK_TILE:
						var c0 := Vector3(x0, yc_sw, z1); var c1 := Vector3(x1, yc_se, z1); var c2 := Vector3(x1, yc_ne, z0); var c3 := Vector3(x0, yc_nw, z0)
						var cn := Vector3.DOWN if axis == 0 else (Vector3(e1 - e0, -TILE, 0.0).normalized() if axis == 1 else Vector3(0.0, -TILE, e1 - e0).normalized())
						_add_quad(st_f, c0, c1, c2, c3, cn)
						add_occ_quad.call(c0, c1, c2, c3)

					if not is_tile_open(tx, tz - 1):
						var w0 := Vector3(x0, y0_nw - 0.15, z0); var w1 := Vector3(x0, yc_nw, z0); var w2 := Vector3(x1, yc_ne, z0); var w3 := Vector3(x1, y0_ne - 0.15, z0)
						_add_quad(st_w, w0, w1, w2, w3, Vector3.BACK)
						add_occ_quad.call(w0, w1, w2, w3)
					if not is_tile_open(tx, tz + 1) and Vector2i(tx, tz) != TUNNEL_LINK_TILE:
						var w0 := Vector3(x1, y0_se - 0.15, z1); var w1 := Vector3(x1, yc_se, z1); var w2 := Vector3(x0, yc_sw, z1); var w3 := Vector3(x0, y0_sw - 0.15, z1)
						_add_quad(st_w, w0, w1, w2, w3, Vector3.FORWARD)
						add_occ_quad.call(w0, w1, w2, w3)
					if not is_tile_open(tx - 1, tz):
						var w0 := Vector3(x0, y0_sw - 0.15, z1); var w1 := Vector3(x0, yc_sw, z1); var w2 := Vector3(x0, yc_nw, z0); var w3 := Vector3(x0, y0_nw - 0.15, z0)
						_add_quad(st_w, w0, w1, w2, w3, Vector3.RIGHT)
						add_occ_quad.call(w0, w1, w2, w3)
					if not is_tile_open(tx + 1, tz):
						var w0 := Vector3(x1, y0_ne - 0.15, z0); var w1 := Vector3(x1, yc_ne, z0); var w2 := Vector3(x1, yc_se, z1); var w3 := Vector3(x1, y0_se - 0.15, z1)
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

	# Merged Multi-Level Floor, Sloped Stair/Ramp & Wall Physics Body
	var body := StaticBody3D.new()
	body.name = "LabyrinthCollider"
	_maze_body = body
	add_child(body)

	# Sub-basement safety slab beneath lowest crypt floor so stair tunnel link (tz=31..34) keeps landing collision too
	var base_cs := CollisionShape3D.new()
	var base_box := BoxShape3D.new()
	base_box.size = Vector3(12.0, 0.5, 42.0)
	base_cs.shape = base_box
	base_cs.position = Vector3(14.5, FLOOR_Y - 0.25, -14.0)
	body.add_child(base_cs)

	for tz in range(GRID_N):
		var run_start := -1
		var run_e := 0.0
		for tx in range(GRID_N + 1):
			var open_here := (tx < GRID_N) and is_tile_open(tx, tz)
			var ep_h := _get_stair_endpoints(tx, tz) if open_here else [0, 0.0, 0.0]
			var is_flat := open_here and int(ep_h[0]) == 0
			var e_here := float(ep_h[1])
			if is_flat:
				if run_start < 0:
					run_start = tx
					run_e = e_here
				elif absf(e_here - run_e) > 0.05:
					var run_len := tx - run_start
					var f_cs := CollisionShape3D.new()
					var f_box := BoxShape3D.new()
					f_box.size = Vector3(float(run_len) * TILE + 0.1, 0.5, TILE + 0.1)
					f_cs.shape = f_box
					f_cs.position = Vector3(ORIGIN_X + (float(run_start) + float(run_len) * 0.5) * TILE, FLOOR_Y + run_e - 0.25, ORIGIN_Z + (float(tz) + 0.5) * TILE)
					body.add_child(f_cs)
					run_start = tx
					run_e = e_here
			else:
				if run_start >= 0:
					var run_len := tx - run_start
					var f_cs := CollisionShape3D.new()
					var f_box := BoxShape3D.new()
					f_box.size = Vector3(float(run_len) * TILE + 0.1, 0.5, TILE + 0.1)
					f_cs.shape = f_box
					f_cs.position = Vector3(ORIGIN_X + (float(run_start) + float(run_len) * 0.5) * TILE, FLOOR_Y + run_e - 0.25, ORIGIN_Z + (float(tz) + 0.5) * TILE)
					body.add_child(f_cs)
					run_start = -1
				if open_here and int(ep_h[0]) != 0:
					var axis_h := int(ep_h[0])
					var dy := float(ep_h[2]) - float(ep_h[1])
					var span := sqrt(TILE * TILE + dy * dy)
					var ang := atan2(dy, TILE)
					var mid_y := FLOOR_Y + 0.5 * (float(ep_h[1]) + float(ep_h[2]))
					var cx := ORIGIN_X + (float(tx) + 0.5) * TILE
					var cz := ORIGIN_Z + (float(tz) + 0.5) * TILE
					var s_cs := CollisionShape3D.new()
					var s_box := BoxShape3D.new()
					if axis_h == 1:
						s_box.size = Vector3(span + 0.18, 0.36, TILE + 0.1)
						s_cs.shape = s_box
						var rb := Basis(Vector3.FORWARD, -ang)
						s_cs.transform = Transform3D(rb, Vector3(cx, mid_y, cz) - (rb * Vector3(0.0, 0.18, 0.0)))
					else:
						s_box.size = Vector3(TILE + 0.1, 0.36, span + 0.18)
						s_cs.shape = s_box
						var rb := Basis(Vector3.RIGHT, -ang)
						s_cs.transform = Transform3D(rb, Vector3(cx, mid_y, cz) - (rb * Vector3(0.0, 0.18, 0.0)))
					body.add_child(s_cs)

	# Merge consecutive closed X-runs per row into minimal BoxShape3Ds spanning full multi-floor vertical range!
	var col_wall_h := (_elev_stats.y - _elev_stats.x) + WALL_H + 1.4
	var col_wall_mid_y := FLOOR_Y + (_elev_stats.x + _elev_stats.y + WALL_H) * 0.5
	for tz in range(GRID_N):
		var run_start := -1
		for tx in range(GRID_N + 1):
			var is_stair_reserve := (tx == 35 and tz >= 31 and tz <= 34)
			var closed := (tx < GRID_N) and (not is_tile_open(tx, tz)) and (not is_stair_reserve)
			if closed and run_start < 0:
				run_start = tx
			elif not closed and run_start >= 0:
				var run_len := tx - run_start
				var cs := CollisionShape3D.new()
				var box := BoxShape3D.new()
				var b_sz := Vector3(float(run_len) * TILE, col_wall_h, TILE)
				var b_pos := Vector3(
					ORIGIN_X + (float(run_start) + float(run_len) * 0.5) * TILE,
					col_wall_mid_y,
					ORIGIN_Z + (float(tz) + 0.5) * TILE
				)
				box.size = b_sz
				cs.shape = box
				cs.position = b_pos
				body.add_child(cs)
				run_start = -1

	# Solid roof collider over entire maze (excluding only the stairwell mouth & shaft X:12.0..17.0, Z:-27.2..-1.8) so nothing can fall in from above
	var x_min := ORIGIN_X - 4.0
	var x_max := ORIGIN_X + float(GRID_N) * TILE + 4.0
	var z_min := ORIGIN_Z - 4.0
	var z_max := ORIGIN_Z + float(GRID_N) * TILE + 4.0
	var roof_y := FLOOR_Y + _elev_stats.y + WALL_H + 0.25
	for slab: Array in [
		[Vector2(x_min, z_min), Vector2(x_max, -27.2)],
		[Vector2(x_min, -1.8), Vector2(x_max, z_max)],
		[Vector2(x_min, -27.2), Vector2(12.0, -1.8)],
		[Vector2(17.0, -27.2), Vector2(x_max, -1.8)]
	]:
		var p0: Vector2 = slab[0]
		var p1: Vector2 = slab[1]
		var r_cs := CollisionShape3D.new()
		var r_box := BoxShape3D.new()
		r_box.size = Vector3(p1.x - p0.x, 0.5, p1.y - p0.y)
		r_cs.shape = r_box
		r_cs.position = Vector3((p0.x + p1.x) * 0.5, roof_y, (p0.y + p1.y) * 0.5)
		body.add_child(r_cs)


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
			var tile := Vector2i(tx, tz)
			var near_ent := (tile - ENTRANCE_TILE).length() < 3.0
			var near_exit := (tile - _exit_tile).length() < 2.2
			if not near_ent and not near_exit and rng.randf() > 0.36:
				continue
			var pos := tile_to_world(tx, tz) + Vector3(0.0, WALL_H - 0.18, 0.0)
			var col := Color(0.96, 0.72, 0.36)
			var idx := lamp_positions.size()
			lamp_positions.append(pos)
			lamp_colors.append(col * 2.6)
			_lamps.append({
				"idx": idx,
				"pos": pos - Vector3(0.0, 0.45, 0.0),
				"col": col,
				"dyn_col": col,
				"green_w": 0.0,
				"phase": rng.randf() * 50.0,
				"broken": (not near_ent and not near_exit) and rng.randf() < 0.58,
				"energy": rng.randf_range(2.8, 4.1) if (near_ent or near_exit) else rng.randf_range(2.5, 3.8)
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
		l.omni_range = 24.0
		l.omni_attenuation = 0.95
		l.shadow_enabled = false
		l.light_energy = 0.0
		l.visible = true
		add_child(l)
		_light_pool.append(l)


func _precompute_lamp_guidance() -> void:
	for lmp: Dictionary in _lamps:
		var lp: Vector3 = lmp["pos"]
		var w_exit := clampf(1.0 - lp.distance_to(_sanctuary_pos) / 36.0, 0.0, 1.0)
		var min_c := 9999.0
		for cl: Dictionary in _clues:
			min_c = minf(min_c, lp.distance_to(cl["pos"] as Vector3))
		var w_clue := clampf(1.0 - min_c / 15.0, 0.0, 1.0)
		lmp["green_w"] = maxf(w_exit, w_clue * 0.90)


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


static func _shuffle_with_rng(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _add_prop_mm(mm_name: String, mesh: Mesh, tfs: Array[Transform3D], vis_end: float = 54.0) -> void:
	if tfs.is_empty():
		return
	# Chunk spatially into 8x8 sectors centered at each cell's midpoint so visibility_range_end never culls distant rooms by maze origin!
	const GRID_CHUNKS := 8
	var span := float(GRID_N) * TILE
	var step := span / float(GRID_CHUNKS)
	var cells: Dictionary = {}
	for tf: Transform3D in tfs:
		var gx := clampi(int((tf.origin.x - ORIGIN_X) / step), 0, GRID_CHUNKS - 1)
		var gz := clampi(int((tf.origin.z - ORIGIN_Z) / step), 0, GRID_CHUNKS - 1)
		var k := Vector2i(gx, gz)
		if not cells.has(k):
			cells[k] = [] as Array[Transform3D]
		(cells[k] as Array[Transform3D]).append(tf)

	var eff_vis := maxf(vis_end, 72.0) if vis_end > 0.0 else 0.0
	for k: Vector2i in cells.keys():
		var c_tfs: Array[Transform3D] = cells[k]
		var centroid := Vector3.ZERO
		for tf: Transform3D in c_tfs:
			centroid += tf.origin
		centroid /= float(c_tfs.size())
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = c_tfs.size()
		for i: int in range(c_tfs.size()):
			var loc_tf := c_tfs[i]
			loc_tf.origin -= centroid
			mm.set_instance_transform(i, loc_tf)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d_%d" % [mm_name, k.x, k.y]
		mmi.position = centroid
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mmi.visibility_range_end = eff_vis
		add_child(mmi)


func _build_horror_props() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 61613
	var pillar_tfs: Array[Transform3D] = []
	var chain_tfs: Array[Transform3D] = []
	var puddle_tfs: Array[Transform3D] = []
	var skull_tfs: Array[Transform3D] = []
	var decoy_tfs: Array[Transform3D] = []
	var wall_notes: Array[Dictionary] = []

	for tz in range(1, GRID_N - 1):
		for tx in range(1, GRID_N - 1):
			if not is_tile_open(tx, tz) or Vector2i(tx, tz) == ENTRANCE_TILE or Vector2i(tx, tz) == TUNNEL_LINK_TILE or Vector2i(tx, tz) == _exit_tile:
				continue
			var wp := tile_to_world(tx, tz)
			var n_op := is_tile_open(tx, tz - 1)
			var s_op := is_tile_open(tx, tz + 1)
			var w_op := is_tile_open(tx - 1, tz)
			var e_op := is_tile_open(tx + 1, tz)
			var open_dirs := int(n_op) + int(s_op) + int(w_op) + int(e_op)
			var is_sloped := int(_get_stair_endpoints(tx, tz)[0]) != 0

			# Corner stone ribs strictly hugging walls (+/-2.78m) so passages stay >5.0m clear
			if (not is_sloped) and (tx + tz) % 3 == 0 and (tx % 2 == 1 or tz % 2 == 1):
				var ox := -2.76 if not w_op else (2.76 if not e_op else 0.0)
				var oz := -2.76 if not n_op else (2.76 if not s_op else 0.0)
				if ox != 0.0 and oz != 0.0:
					pillar_tfs.append(Transform3D(Basis.IDENTITY, wp + Vector3(ox, WALL_H * 0.5, oz)))

			# Hanging iron chains overhead in dim corridors (Y > 2.95m, never touches player)
			if (not is_sloped) and open_dirs == 2 and rng.randf() < 0.24:
				var cx := rng.randf_range(-1.6, 1.6)
				var cz := rng.randf_range(-1.6, 1.6)
				var h_sc := rng.randf_range(0.75, 1.25)
				chain_tfs.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, h_sc, 1.0)), wp + Vector3(cx, WALL_H - 0.58 * h_sc, cz)))

			# Dark damp blood/oil stains along corridors
			if (not is_sloped) and rng.randf() < 0.14:
				var sc := rng.randf_range(0.85, 1.85)
				puddle_tfs.append(Transform3D(Basis.from_euler(Vector3(0.0, rng.randf() * TAU, 0.0)).scaled(Vector3(sc, 1.0, sc * rng.randf_range(0.65, 1.25))), wp + Vector3(rng.randf_range(-1.4, 1.4), 0.024, rng.randf_range(-1.4, 1.4))))

			# Dead-end creepy skulls & silent shadow totems (scary silhouettes in blind alcoves!)
			if open_dirs == 1 and Vector2i(tx, tz).distance_to(ENTRANCE_TILE) > 3.5:
				var back_off := Vector3(0.0, 0.0, -2.05) if n_op else (Vector3(0.0, 0.0, 2.05) if s_op else (Vector3(-2.05, 0.0, 0.0) if w_op else Vector3(2.05, 0.0, 0.0)))
				var corner := wp - back_off
				for k in range(rng.randi_range(2, 4)):
					var s_sc := rng.randf_range(0.8, 1.25)
					skull_tfs.append(Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.2, 0.2), rng.randf() * TAU, rng.randf_range(-0.2, 0.2))).scaled(Vector3(s_sc, s_sc, s_sc)), corner + Vector3(rng.randf_range(-0.75, 0.75), 0.16 * s_sc, rng.randf_range(-0.75, 0.75))))
				if decoy_tfs.size() < 10 and rng.randf() < 0.18:
					var yaw := atan2(back_off.x, back_off.z)
					decoy_tfs.append(Transform3D(Basis.from_euler(Vector3(0.0, yaw, 0.0)), corner + Vector3(0.0, 1.05, 0.0)))

			# Atmospheric wall graffiti notes facing into open corridors
			if wall_notes.size() < 32 and Vector2i(tx, tz).distance_to(ENTRANCE_TILE) < 56.0 and rng.randf() < 0.075:
				var walls_here: Array[Array] = []
				if not n_op: walls_here.append([Vector3(0.0, 1.85, -2.92), 0.0])
				if not s_op: walls_here.append([Vector3(0.0, 1.85, 2.92), PI])
				if not w_op: walls_here.append([Vector3(-2.92, 1.85, 0.0), PI * 0.5])
				if not e_op: walls_here.append([Vector3(2.92, 1.85, 0.0), -PI * 0.5])
				if not walls_here.is_empty():
					var w_pick: Array = walls_here[rng.randi() % walls_here.size()]
					wall_notes.append({"pos": wp + (w_pick[0] as Vector3), "yaw": float(w_pick[1])})

	var pil_mat := PbrMat.make("labyrinth_wall", Color(0.84, 0.86, 0.90), Vector3(1.0, 2.0, 1.0), 0.86, 0.05, true)
	var pil_m := BoxMesh.new(); pil_m.size = Vector3(0.46, WALL_H, 0.46); pil_m.material = pil_mat
	_add_prop_mm("LabPillarsMM", pil_m, pillar_tfs, 54.0)
	if is_instance_valid(_maze_body) and not pillar_tfs.is_empty():
		var pil_box := BoxShape3D.new()
		pil_box.size = Vector3(0.46, WALL_H, 0.46)
		for p_tf: Transform3D in pillar_tfs:
			var p_cs := CollisionShape3D.new()
			p_cs.shape = pil_box
			p_cs.position = p_tf.origin
			_maze_body.add_child(p_cs)

	var chain_m := _load_glb_mesh("res://assets/models/generated/labyrinth/iron_chain.glb")
	if chain_m != null:
		_add_prop_mm("LabChainsMM", chain_m, chain_tfs, 48.0)
	else:
		var iron_mat := PbrMat.make("rusted_iron", Color(0.90, 0.86, 0.84), Vector3.ONE, 0.52, 0.80)
		var ch_m := CylinderMesh.new(); ch_m.top_radius = 0.035; ch_m.bottom_radius = 0.055; ch_m.height = 1.15; ch_m.radial_segments = 6; ch_m.material = iron_mat
		_add_prop_mm("LabChainsMM", ch_m, chain_tfs, 48.0)

	var pud_mat := StandardMaterial3D.new()
	pud_mat.albedo_color = Color(0.16, 0.02, 0.03, 0.90); pud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; pud_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED; pud_mat.render_priority = 1; pud_mat.roughness = 0.12; pud_mat.metallic = 0.15
	var pud_m := CylinderMesh.new(); pud_m.top_radius = 0.75; pud_m.bottom_radius = 0.75; pud_m.height = 0.024; pud_m.radial_segments = 10; pud_m.material = pud_mat
	_add_prop_mm("LabPuddlesMM", pud_m, puddle_tfs, 74.0)

	var skull_m := _load_glb_mesh("res://assets/models/generated/labyrinth/skull.glb")
	if skull_m != null:
		_add_prop_mm("LabSkullsMM", skull_m, skull_tfs, 46.0)
	else:
		var bone_mat := PbrMat.make("weathered_bone", Color(0.88, 0.84, 0.76), Vector3.ONE, 0.74, 0.0)
		var sk_m := SphereMesh.new(); sk_m.radius = 0.16; sk_m.height = 0.34; sk_m.radial_segments = 8; sk_m.rings = 4; sk_m.material = bone_mat
		_add_prop_mm("LabSkullsMM", sk_m, skull_tfs, 46.0)

	var dec_mat := PbrMat.make("monster_stalker", Color(0.62, 0.58, 0.72), Vector3.ONE, 0.88, 0.0, true)
	var dec_m := CapsuleMesh.new(); dec_m.radius = 0.28; dec_m.height = 2.05; dec_m.radial_segments = 7; dec_m.rings = 3; dec_m.material = dec_mat
	_add_prop_mm("LabDecoysMM", dec_m, decoy_tfs, 50.0)

	for ni in range(wall_notes.size()):
		var wn: Dictionary = wall_notes[ni]
		var lbl := Label3D.new()
		lbl.font = ConfigManager.get_ui_font()
		lbl.text = ConfigManager.t("lab_wall_msg_%d" % (ni % 10))
		lbl.position = wn["pos"] as Vector3
		lbl.rotation.y = float(wn["yaw"])
		lbl.pixel_size = 0.0046
		lbl.font_size = 34
		lbl.modulate = Color(0.28, 0.95, 0.56, 0.92) if (ni % 3 == 0) else Color(0.86, 0.18, 0.16, 0.88)
		lbl.outline_size = 3
		add_child(lbl)


func _build_teleports() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31415

	var path_set: Dictionary = {}
	for pt: Vector2i in _bfs_path:
		path_set[pt] = true

	var floor_early: Array[Dictionary] = []
	var floor_far: Array[Dictionary] = []
	var corr_early: Array[Dictionary] = []
	var corr_far: Array[Dictionary] = []
	var dest_tiles: Array[Vector2i] = []

	for tz in range(3, GRID_N - 3):
		for tx in range(3, GRID_N - 3):
			var t := Vector2i(tx, tz)
			if not is_tile_open(tx, tz) or t == ENTRANCE_TILE or t == _exit_tile or int(_get_stair_endpoints(tx, tz)[0]) != 0:
				continue
			var d_ent := (t - ENTRANCE_TILE).length()
			if d_ent < 4.5 or (t - _exit_tile).length() < 4.5:
				continue
			var ctype := _is_corridor_tile(tx, tz)
			if ctype != 0:
				var rec := {"tile": t, "axis": ctype}
				if d_ent <= 28.0:
					if path_set.has(t): floor_early.append(rec)
					else: corr_early.append(rec)
				else:
					if path_set.has(t): floor_far.append(rec)
					else: corr_far.append(rec)
			elif tx % 2 == 1 and tz % 2 == 1:
				dest_tiles.append(t)

	_shuffle_with_rng(floor_early, rng)
	_shuffle_with_rng(floor_far, rng)
	_shuffle_with_rng(corr_early, rng)
	_shuffle_with_rng(corr_far, rng)
	_shuffle_with_rng(dest_tiles, rng)

	var floor_candidates: Array[Dictionary] = []
	floor_candidates.append_array(floor_early.slice(0, 4))
	floor_candidates.append_array(floor_far)
	floor_candidates.append_array(floor_early.slice(4))

	var corr_candidates: Array[Dictionary] = []
	corr_candidates.append_array(corr_early.slice(0, 3))
	corr_candidates.append_array(corr_far)
	corr_candidates.append_array(corr_early.slice(3))

	var used_spots: Array[Vector2i] = []
	var pick_dest := func(src_tile: Vector2i, want_shortcut: bool) -> Vector3:
		if want_shortcut and _bfs_path.size() >= 14:
			var sc_idx := clampi(int(round(float(_bfs_path.size()) * rng.randf_range(0.55, 0.78))), 4, _bfs_path.size() - 3)
			var sc_t := _bfs_path[sc_idx]
			if (sc_t - src_tile).length() > 6.0:
				return tile_to_world(sc_t.x, sc_t.y) + Vector3(0.0, 0.08, 0.0)
		for dt_t: Vector2i in dest_tiles:
			if (dt_t - src_tile).length() > 14.0 and (dt_t - ENTRANCE_TILE).length() > 4.0:
				return tile_to_world(dt_t.x, dt_t.y) + Vector3(0.0, 0.08, 0.0)
		return get_entrance_pos()

	# Keep total _teleports.size() == 10 (6 Floor Traps + 4 Spinning Vortex Corridor Archways)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.06, 0.01, 0.08)
	floor_mat.emission_enabled = true
	floor_mat.emission = Color(0.92, 0.16, 0.48)
	floor_mat.emission_energy_multiplier = 2.8

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.98, 0.28, 0.40)
	rim_mat.emission_enabled = true; rim_mat.emission = Color(0.98, 0.22, 0.38); rim_mat.emission_energy_multiplier = 3.6

	var placed_floor := 0
	for fc: Dictionary in floor_candidates:
		if placed_floor >= 10:
			break
		var t: Vector2i = fc["tile"]
		var too_close := false
		for u: Vector2i in used_spots:
			if (u - t).length() < 3.8:
				too_close = true; break
		if too_close:
			continue
		used_spots.append(t)
		var is_shortcut := (placed_floor == 2 or placed_floor == 5 or placed_floor == 8)
		placed_floor += 1
		var wpos := tile_to_world(t.x, t.y)
		var axis := int(fc["axis"])
		var trap_sz := Vector3(5.6, 0.08, 2.8) if axis == 1 else Vector3(2.8, 0.08, 5.6)

		var p_mi := MeshInstance3D.new()
		var pm := BoxMesh.new(); pm.size = trap_sz
		p_mi.mesh = pm; p_mi.material_override = floor_mat; p_mi.position = wpos + Vector3(0, 0.03, 0)
		p_mi.visibility_range_end = 52.0
		add_child(p_mi)

		for side: float in [-1.0, 1.0]:
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(5.6, 0.14, 0.22) if axis == 1 else Vector3(0.22, 0.14, 5.6)
			bar.mesh = bm; bar.material_override = rim_mat
			bar.position = wpos + (Vector3(0, 0.06, side * 1.4) if axis == 1 else Vector3(side * 1.4, 0.06, 0))
			bar.visibility_range_end = 52.0
			add_child(bar)

		_teleports.append({
			"type": "floor",
			"pos": wpos,
			"half_x": trap_sz.x * 0.46,
			"half_z": trap_sz.z * 0.46,
			"dest": pick_dest.call(t, is_shortcut),
			"shortcut": is_shortcut,
			"ring": p_mi
		})

	var arch_mat := StandardMaterial3D.new()
	arch_mat.albedo_color = Color(0.45, 0.14, 0.92, 0.72)
	arch_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	arch_mat.emission_enabled = true
	arch_mat.emission = Color(0.58, 0.24, 1.0)
	arch_mat.emission_energy_multiplier = 3.8
	arch_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var halo_mat := StandardMaterial3D.new()
	halo_mat.albedo_color = Color(0.24, 0.92, 0.86)
	halo_mat.emission_enabled = true
	halo_mat.emission = Color(0.24, 0.92, 0.86)
	halo_mat.emission_energy_multiplier = 3.6

	var placed_corr := 0
	for cc: Dictionary in corr_candidates:
		if placed_corr >= 8:
			break
		var t: Vector2i = cc["tile"]
		var too_close := false
		for u: Vector2i in used_spots:
			if (u - t).length() < 3.8:
				too_close = true; break
		if too_close:
			continue
		used_spots.append(t)
		var is_shortcut := (placed_corr == 1 or placed_corr == 4 or placed_corr == 6)
		placed_corr += 1
		var wpos := tile_to_world(t.x, t.y)
		var axis := int(cc["axis"])
		var gate := MeshInstance3D.new()
		var gm := CylinderMesh.new()
		gm.top_radius = 2.2; gm.bottom_radius = 2.2; gm.height = 0.22; gm.radial_segments = 18
		gate.mesh = gm; gate.material_override = arch_mat
		gate.position = wpos + Vector3(0, 2.0, 0)
		gate.rotation = Vector3(PI * 0.5, 0.0 if axis == 1 else PI * 0.5, 0.0)
		gate.visibility_range_end = 54.0
		add_child(gate)

		# Spinning glowing frame segments around portal edge so it pulses from afar!
		var spinner := Node3D.new()
		spinner.position = wpos + Vector3(0, 2.0, 0)
		spinner.rotation.y = 0.0 if axis == 1 else PI * 0.5
		add_child(spinner)
		var seg_m := BoxMesh.new(); seg_m.size = Vector3(0.42, 0.14, 0.14); seg_m.material = halo_mat
		for si in range(6):
			var ang := float(si) * (TAU / 6.0)
			var smi := MeshInstance3D.new(); smi.mesh = seg_m
			smi.position = Vector3(cos(ang) * 2.28, sin(ang) * 2.28, 0.0)
			smi.rotation.z = ang + PI * 0.5
			smi.visibility_range_end = 54.0
			spinner.add_child(smi)
		_vortex_rings.append(spinner)

		_teleports.append({
			"type": "corridor",
			"pos": wpos,
			"half_x": 2.1,
			"half_z": 2.1,
			"dest": pick_dest.call(t, is_shortcut),
			"shortcut": is_shortcut,
			"ring": gate
		})


func _build_clues() -> void:
	if _bfs_path.size() < 12:
		return
	var clue_mat := StandardMaterial3D.new()
	clue_mat.albedo_color = Color(0.22, 0.98, 0.58)
	clue_mat.emission_enabled = true
	clue_mat.emission = Color(0.18, 0.98, 0.56)
	clue_mat.emission_energy_multiplier = 2.6

	# Pick up to 48 directional runes spread all the way from entrance to Exit Sanctuary
	var all_cands: Array[int] = [2]
	var last_i := 2
	for p_i in range(4, _bfs_path.size() - 2):
		var d_prev := _bfs_path[p_i] - _bfs_path[p_i - 1]
		var d_next := _bfs_path[p_i + 1] - _bfs_path[p_i]
		var is_turn := (d_prev != d_next)
		var gap := p_i - last_i
		if (is_turn and gap >= 2) or gap >= 4:
			all_cands.append(p_i)
			last_i = p_i
	var chosen_idxs: Array[int] = []
	if all_cands.size() <= 48:
		chosen_idxs = all_cands
	else:
		for k in range(48):
			var idx := int(round(float(k) * float(all_cands.size() - 1) / 47.0))
			if chosen_idxs.is_empty() or all_cands[idx] != chosen_idxs[chosen_idxs.size() - 1]:
				chosen_idxs.append(all_cands[idx])

	var shaft_m := BoxMesh.new(); shaft_m.size = Vector3(0.18, 0.08, 0.72); shaft_m.material = clue_mat
	var tip_m := PrismMesh.new(); tip_m.size = Vector3(0.56, 0.62, 0.12); tip_m.material = clue_mat

	for ci in range(chosen_idxs.size()):
		var p_idx := chosen_idxs[ci]
		var cur := _bfs_path[p_idx]
		var nxt := _bfs_path[p_idx + 1]
		var d := nxt - cur
		var yaw := atan2(float(-d.x), float(-d.y))
		var base_pos := tile_to_world(cur.x, cur.y)
		var f_off := 0.24 if int(_get_stair_endpoints(cur.x, cur.y)[0]) != 0 else 0.05

		# 1. Floor glowing directional chevron pointing physically toward exit next tile!
		var floor_arrow := Node3D.new()
		floor_arrow.position = base_pos + Vector3(0.0, f_off, 0.0)
		floor_arrow.rotation.y = yaw
		add_child(floor_arrow)
		var fl_sh := MeshInstance3D.new(); fl_sh.mesh = shaft_m; fl_sh.position = Vector3(0.0, 0.0, 0.25); fl_sh.visibility_range_end = 52.0
		floor_arrow.add_child(fl_sh)
		var fl_tip := MeshInstance3D.new(); fl_tip.mesh = tip_m; fl_tip.position = Vector3(0.0, 0.0, -0.35); fl_tip.rotation.x = -PI * 0.5; fl_tip.visibility_range_end = 52.0
		floor_arrow.add_child(fl_tip)

		# 2. Eye-level 3D directional arrow pointing along exit corridor (unmistakable regardless of camera angle!)
		var air_arrow := Node3D.new()
		air_arrow.position = base_pos + Vector3(0.0, 1.75, 0.0)
		air_arrow.rotation.y = yaw
		add_child(air_arrow)
		var air_sh := MeshInstance3D.new(); air_sh.mesh = shaft_m; air_sh.position = Vector3(0.0, 0.0, 0.24); air_sh.visibility_range_end = 52.0
		air_arrow.add_child(air_sh)
		var air_tip := MeshInstance3D.new(); air_tip.mesh = tip_m; air_tip.position = Vector3(0.0, 0.0, -0.34); air_tip.rotation.x = -PI * 0.5; air_tip.visibility_range_end = 52.0
		air_arrow.add_child(air_tip)

		_clues.append({"pos": base_pos, "found": false})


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

	var b_mat := StandardMaterial3D.new()
	b_mat.albedo_color = Color(0.98, 0.86, 0.32, 0.55)
	b_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	b_mat.emission_enabled = true; b_mat.emission = Color(1.0, 0.88, 0.36); b_mat.emission_energy_multiplier = 4.2
	_beacon_pillar = MeshInstance3D.new()
	var bpm := CylinderMesh.new(); bpm.top_radius = 0.25; bpm.bottom_radius = 0.55; bpm.height = 4.2; bpm.radial_segments = 10
	_beacon_pillar.mesh = bpm; _beacon_pillar.material_override = b_mat
	_beacon_pillar.position = _sanctuary_pos + Vector3(0, 2.2, 0)
	_beacon_pillar.visible = false
	add_child(_beacon_pillar)


func _build_minigame_altars() -> void:
	_game_altars.clear()
	var occ_tiles: Dictionary = {ENTRANCE_TILE: true, TUNNEL_LINK_TILE: true, _exit_tile: true}
	for cid in _curios.keys():
		occ_tiles[_curios[cid]["tile"]] = true
	for fid in _fun_props.keys():
		occ_tiles[world_to_tile(_fun_props[fid]["pos"] as Vector3)] = true
	for lp: Dictionary in _lava_portals:
		if lp.has("tile"):
			occ_tiles[lp["tile"]] = true

	var candidates: Array[Vector2i] = []
	for tz: int in range(3, GRID_N - 3):
		for tx: int in range(3, GRID_N - 3):
			var t := Vector2i(tx, tz)
			if not is_tile_open(tx, tz) or occ_tiles.has(t):
				continue
			if int(_get_stair_endpoints(tx, tz)[0]) != 0:
				continue
			if (t - ENTRANCE_TILE).length() < 4.5 or (t - _exit_tile).length() < 4.0:
				continue
			candidates.append(t)

	var rng := RandomNumberGenerator.new()
	rng.seed = 42911
	for i: int in range(candidates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp

	var placed: Array[Vector2i] = []
	for min_sep: float in [6.0, 3.0]:
		for t: Vector2i in candidates:
			if placed.size() >= 12:
				break
			if t in placed:
				continue
			var wp := tile_to_world(t.x, t.y)
			var near_tp := false
			for tp: Dictionary in _teleports:
				if (tp["pos"] as Vector3).distance_to(wp) < 3.6:
					near_tp = true
					break
			if near_tp:
				continue
			var far_ok := true
			for pt: Vector2i in placed:
				if (pt - t).length() < min_sep:
					far_ok = false
					break
			if not far_ok:
				continue
			var idx := placed.size()
			var aid := "lab_game_altar_%d" % idx
			var pos := Vector3(wp.x, get_floor_y_at(wp.x, wp.z), wp.z)
			var info := AltarBuilder.create_altar(
				self, pos, aid, ConfigManager.t("prop_lab_game_altar"),
				Color(0.20, 0.94, 0.88), Color(0.95, 0.78, 0.28), Color(0.11, 0.11, 0.15)
			)
			info["tile"] = t
			info["phase"] = float(idx) * 0.85
			_game_altars[aid] = info
			placed.append(t)
		if placed.size() >= 12:
			break


func activate_game_altar(aid: String, _p_player: Node3D = null) -> Dictionary:
	if not _game_altars.has(aid):
		return {}
	var info: Dictionary = _game_altars[aid]
	var first_time := not bool(info["used"])
	if first_time:
		AltarBuilder.set_altar_used(info, true)
	AudioSfx.play_horror_clue()
	return {
		"ok": true,
		"id": aid,
		"bonus": 50 if first_time else 0,
		"first_time": first_time,
	}


func _build_curios() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 80808
	var alcoves: Array[Vector2i] = []
	for tz in range(3, GRID_N - 3, 2):
		for tx in range(3, GRID_N - 3, 2):
			var t := Vector2i(tx, tz)
			if not is_tile_open(tx, tz) or t == ENTRANCE_TILE or t == _exit_tile:
				continue
			if (t - ENTRANCE_TILE).length() < 4.0 or (t - _exit_tile).length() < 3.5:
				continue
			var opens := int(is_tile_open(tx, tz - 1)) + int(is_tile_open(tx, tz + 1)) + int(is_tile_open(tx - 1, tz)) + int(is_tile_open(tx + 1, tz))
			if opens == 1:
				alcoves.append(t)
	_shuffle_with_rng(alcoves, rng)

	var chest_mat := PbrMat.make("american_walnut_veneer", Color(0.58, 0.46, 0.38), Vector3.ONE, 0.72, 0.12, true)
	var lid_iron_mat := PbrMat.make("rusted_iron", Color(0.95, 0.90, 0.86), Vector3.ONE, 0.56, 0.78, true)
	var seal_mats: Array[StandardMaterial3D] = []
	for sc: Color in [Color(0.22, 0.96, 0.62), Color(0.98, 0.78, 0.24), Color(0.92, 0.16, 0.24), Color(0.45, 0.72, 1.0), Color(0.18, 0.96, 1.0), Color(0.98, 0.36, 0.88)]:
		var sm := PbrMat.make("crystal_gem", sc, Vector3.ONE, 0.18, 0.10, false, 0.5)
		sm.emission_enabled = true; sm.emission = sc; sm.emission_energy_multiplier = 3.2
		seal_mats.append(sm)

	var count := mini(22, alcoves.size())
	for ci in range(count):
		var c_tile := alcoves[ci]
		var wp := tile_to_world(c_tile.x, c_tile.y)
		var back := Vector3.ZERO
		var face_yaw := 0.0
		if is_tile_open(c_tile.x, c_tile.y - 1):
			back = Vector3(0, 0, 1.9); face_yaw = PI
		elif is_tile_open(c_tile.x, c_tile.y + 1):
			back = Vector3(0, 0, -1.9); face_yaw = 0.0
		elif is_tile_open(c_tile.x - 1, c_tile.y):
			back = Vector3(1.9, 0, 0); face_yaw = -PI * 0.5
		else:
			back = Vector3(-1.9, 0, 0); face_yaw = PI * 0.5
		var pos := wp + back
		var base := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(1.25, 0.75, 0.85)
		base.mesh = bm; base.material_override = chest_mat; base.position = pos + Vector3(0, 0.38, 0)
		base.rotation.y = face_yaw
		base.visibility_range_end = 48.0
		add_child(base)

		var lid := MeshInstance3D.new()
		var lm := BoxMesh.new(); lm.size = Vector3(1.32, 0.16, 0.92)
		lid.mesh = lm; lid.material_override = lid_iron_mat; lid.position = pos + Vector3(0, 0.82, 0)
		lid.rotation.y = face_yaw
		lid.visibility_range_end = 48.0
		add_child(lid)

		var gem := MeshInstance3D.new()
		var gm := PrismMesh.new(); gm.size = Vector3(0.32, 0.28, 0.32)
		gem.mesh = gm; gem.material_override = seal_mats[ci % 6]; gem.position = pos + Vector3(0, 1.04, 0)
		gem.visibility_range_end = 48.0
		add_child(gem)

		var cid := "lab_curio_%d" % ci
		var body := StaticBody3D.new()
		body.collision_layer = 2; body.collision_mask = 0
		body.position = pos + Vector3(0, 0.75, 0)
		var cs_c := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(1.5, 1.6, 1.5); cs_c.shape = bx
		body.add_child(cs_c)
		body.set_meta("interact_id", cid)
		body.set_meta("interact_title", ConfigManager.t("prop_lab_curio"))
		add_child(body)
		_curios[cid] = {"pos": pos, "tile": c_tile, "used": false, "kind": ci % 6, "lid": lid, "gem": gem, "body": body}


func _set_curio_visual(c: Dictionary, used: bool) -> void:
	c["used"] = used
	var pos: Vector3 = c["pos"]
	var lid: Node3D = c["lid"]
	if is_instance_valid(lid):
		if used:
			lid.position = pos + Vector3(0.22, 0.90, 0.0)
			lid.rotation.z = -0.55
		else:
			lid.position = pos + Vector3(0.0, 0.82, 0.0)
			lid.rotation.z = 0.0
	var gem: Node3D = c["gem"]
	if is_instance_valid(gem):
		gem.visible = not used
	var body: StaticBody3D = c["body"]
	if is_instance_valid(body):
		body.collision_layer = 0 if used else 2


func activate_curio(cid: String, p_player: Node3D) -> Dictionary:
	ensure_built()
	if not _curios.has(cid):
		return {}
	var c: Dictionary = _curios[cid]
	if bool(c["used"]):
		return {}
	_set_curio_visual(c, true)

	var kind := int(c["kind"])
	if kind == 0:
		_beacon_t = 18.0
		if is_instance_valid(_beacon_pillar):
			_beacon_pillar.visible = true
		var delta_v := _sanctuary_pos - (p_player.global_position if p_player else (c["pos"] as Vector3))
		var dist_m := int(round(Vector2(delta_v.x, delta_v.z).length()))
		var ns := ConfigManager.t("lab_dir_n") if delta_v.z < -6.0 else (ConfigManager.t("lab_dir_s") if delta_v.z > 6.0 else "")
		var ew := ConfigManager.t("lab_dir_w") if delta_v.x < -6.0 else (ConfigManager.t("lab_dir_e") if delta_v.x > 6.0 else "")
		var dir_str := (ns + ("-" if ns != "" and ew != "" else "") + ew)
		if dir_str == "": dir_str = ConfigManager.t("lab_dir_n")
		AudioSfx.play_horror_curio(false)
		return {"kind": "compass", "dir": dir_str, "dist": dist_m}
	elif kind == 1:
		AudioSfx.play_horror_curio(false)
		return {"kind": "chips", "chips": 75}
	elif kind == 2:
		_blackout_t = 4.5
		for m: Dictionary in _monsters:
			var m_pos := (m["node"] as Node3D).global_position
			if p_player and m_pos.distance_to(p_player.global_position) < 38.0:
				m["target_pos"] = Vector3(p_player.global_position.x, get_floor_y_at(p_player.global_position.x, p_player.global_position.z), p_player.global_position.z)
				m["chasing"] = true
		AudioSfx.play_horror_scare()
		AudioSfx.play_horror_curio(true)
		return {"kind": "curse"}
	elif kind == 3:
		for m: Dictionary in _monsters:
			m["stagger_t"] = 3.5
		AudioSfx.play_horror_curio(false)
		return {"kind": "flare", "chips": 35}
	elif kind == 4:
		AudioSfx.play_boost_whoosh()
		return {"kind": "speed", "chips": 40}
	else:
		AudioSfx.play_fanfare()
		return {"kind": "jackpot", "chips": 120}


func _build_fun_attractions() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 51515
	var occ_tiles: Dictionary = {ENTRANCE_TILE: true, TUNNEL_LINK_TILE: true, _exit_tile: true}
	for cid in _curios.keys():
		occ_tiles[_curios[cid]["tile"]] = true

	var spots: Array[Vector2i] = []
	for tz in range(3, GRID_N - 3, 2):
		for tx in range(3, GRID_N - 3, 2):
			var t := Vector2i(tx, tz)
			if not is_tile_open(tx, tz) or occ_tiles.has(t):
				continue
			if (t - ENTRANCE_TILE).length() < 4.5 or (t - _exit_tile).length() < 3.5:
				continue
			spots.append(t)
	_shuffle_with_rng(spots, rng)

	var chosen: Array[Vector2i] = []
	for s_t: Vector2i in spots:
		var far_ok := true
		for c_t: Vector2i in chosen:
			if (c_t - s_t).length() < 6.5:
				far_ok = false; break
		if far_ok:
			chosen.append(s_t)
			if chosen.size() >= 12:
				break

	var stone_mat := StandardMaterial3D.new(); stone_mat.albedo_color = Color(0.18, 0.16, 0.22); stone_mat.roughness = 0.72
	var dice_mat := StandardMaterial3D.new()
	dice_mat.albedo_color = Color(0.62, 0.28, 1.0)
	dice_mat.emission_enabled = true; dice_mat.emission = Color(0.66, 0.30, 1.0); dice_mat.emission_energy_multiplier = 3.2
	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color(0.86, 0.64, 0.22); brass_mat.metallic = 0.85; brass_mat.roughness = 0.28
	var glow_ring_mat := StandardMaterial3D.new()
	glow_ring_mat.albedo_color = Color(1.0, 0.82, 0.24)
	glow_ring_mat.emission_enabled = true; glow_ring_mat.emission = Color(1.0, 0.80, 0.22); glow_ring_mat.emission_energy_multiplier = 3.0

	var dice_i := 0
	var gong_i := 0
	for si in range(chosen.size()):
		var tile := chosen[si]
		var wp := tile_to_world(tile.x, tile.y)
		var is_dice := (si % 2 == 0)
		var fid := ("lab_dice_%d" % dice_i) if is_dice else ("lab_gong_%d" % gong_i)
		if is_dice:
			dice_i += 1
			var ped := MeshInstance3D.new()
			var pm := CylinderMesh.new(); pm.top_radius = 0.44; pm.bottom_radius = 0.56; pm.height = 1.05; pm.radial_segments = 8
			ped.mesh = pm; ped.material_override = stone_mat; ped.position = wp + Vector3(0, 0.52, 0)
			ped.visibility_range_end = 50.0; add_child(ped)

			var die := MeshInstance3D.new()
			var dm := BoxMesh.new(); dm.size = Vector3(0.46, 0.46, 0.46)
			die.mesh = dm; die.material_override = dice_mat; die.position = wp + Vector3(0, 1.48, 0)
			die.rotation = Vector3(0.45, 0.65, 0.35)
			die.visibility_range_end = 50.0; add_child(die)
			_fun_spin_nodes.append(die)

			var ring := MeshInstance3D.new()
			var rm := CylinderMesh.new(); rm.top_radius = 0.62; rm.bottom_radius = 0.62; rm.height = 0.05; rm.radial_segments = 12
			ring.mesh = rm; ring.material_override = glow_ring_mat; ring.position = wp + Vector3(0, 0.04, 0)
			ring.visibility_range_end = 50.0; add_child(ring)

			var dbody := StaticBody3D.new()
			dbody.collision_layer = 2; dbody.collision_mask = 0
			dbody.position = wp + Vector3(0, 1.15, 0)
			var dcs := CollisionShape3D.new(); var dbox := BoxShape3D.new(); dbox.size = Vector3(1.4, 2.0, 1.4); dcs.shape = dbox
			dbody.add_child(dcs)
			dbody.set_meta("interact_id", fid)
			dbody.set_meta("interact_title", ConfigManager.t("prop_lab_dice"))
			add_child(dbody)
			_fun_props[fid] = {"pos": wp, "type": "dice", "used": false, "spin_node": die, "glow_node": ring, "body": dbody}
		else:
			gong_i += 1
			for sx: float in [-0.75, 0.75]:
				var post := MeshInstance3D.new()
				var psm := BoxMesh.new(); psm.size = Vector3(0.16, 2.45, 0.16)
				post.mesh = psm; post.material_override = stone_mat; post.position = wp + Vector3(sx, 1.22, 0)
				post.visibility_range_end = 50.0; add_child(post)
			var bar := MeshInstance3D.new()
			var brm := BoxMesh.new(); brm.size = Vector3(1.85, 0.18, 0.22)
			bar.mesh = brm; bar.material_override = stone_mat; bar.position = wp + Vector3(0, 2.42, 0)
			bar.visibility_range_end = 50.0; add_child(bar)

			var disc := MeshInstance3D.new()
			var dcm := CylinderMesh.new(); dcm.top_radius = 0.56; dcm.bottom_radius = 0.56; dcm.height = 0.10; dcm.radial_segments = 16
			disc.mesh = dcm; disc.material_override = brass_mat; disc.position = wp + Vector3(0, 1.42, 0)
			disc.rotation = Vector3(PI * 0.5, 0.0, 0.0)
			disc.visibility_range_end = 50.0; add_child(disc)

			var gring := MeshInstance3D.new()
			var grm := CylinderMesh.new(); grm.top_radius = 0.72; grm.bottom_radius = 0.72; grm.height = 0.05; grm.radial_segments = 12
			gring.mesh = grm; gring.material_override = glow_ring_mat; gring.position = wp + Vector3(0, 0.04, 0)
			gring.visibility_range_end = 50.0; add_child(gring)

			var gbody := StaticBody3D.new()
			gbody.collision_layer = 2; gbody.collision_mask = 0
			gbody.position = wp + Vector3(0, 1.25, 0)
			var gcs := CollisionShape3D.new(); var gbox := BoxShape3D.new(); gbox.size = Vector3(1.7, 2.3, 1.4); gcs.shape = gbox
			gbody.add_child(gcs)
			gbody.set_meta("interact_id", fid)
			gbody.set_meta("interact_title", ConfigManager.t("prop_lab_gong"))
			add_child(gbody)
			_fun_props[fid] = {"pos": wp, "type": "gong", "used": false, "spin_node": disc, "glow_node": gring, "body": gbody}


func _set_fun_visual(f: Dictionary, used: bool) -> void:
	f["used"] = used
	var sn: Node3D = f.get("spin_node")
	if is_instance_valid(sn):
		if str(f["type"]) == "dice":
			sn.scale = Vector3(0.62, 0.62, 0.62) if used else Vector3.ONE
		else:
			sn.rotation.z = 0.25 if used else 0.0
	var gn: Node3D = f.get("glow_node")
	if is_instance_valid(gn):
		gn.visible = not used
	var body: StaticBody3D = f.get("body")
	if is_instance_valid(body):
		body.collision_layer = 0 if used else 2


func activate_fun_prop(fid: String, p_player: Node3D) -> Dictionary:
	ensure_built()
	if not _fun_props.has(fid):
		return {}
	var f: Dictionary = _fun_props[fid]
	if bool(f["used"]):
		return {}
	_set_fun_visual(f, true)
	if str(f["type"]) == "gong":
		AudioSfx.play_tone(112.0, 0.90, "sine", 94.0, 0.42)
		AudioSfx.play_tone(168.0, 0.72, "triangle", 148.0, 0.24, 0.0, 0.02)
		_beacon_t = maxf(_beacon_t, 10.0)
		if is_instance_valid(_beacon_pillar):
			_beacon_pillar.visible = true
		var p_pos := p_player.global_position if p_player else (f["pos"] as Vector3)
		for m: Dictionary in _monsters:
			var m_pos := (m["node"] as Node3D).global_position
			if m_pos.distance_to(p_pos) < 42.0:
				m["stagger_t"] = 5.0
				m["chasing"] = false
		return {"kind": "gong", "chips": 25}

	var roll := randi() % 4
	if roll == 0:
		AudioSfx.play_fanfare()
		return {"kind": "dice_chips", "chips": 150}
	elif roll == 1 and _bfs_path.size() >= 14 and p_player != null:
		var idx := clampi(int(round(float(_bfs_path.size()) * randf_range(0.60, 0.80))), 4, _bfs_path.size() - 3)
		var pick := _bfs_path[idx]
		var dest := tile_to_world(pick.x, pick.y) + Vector3(0.0, 0.08, 0.0)
		_tp_cooldown = 1.6
		p_player.global_position = dest
		p_player.velocity = Vector3.ZERO
		for dir_v: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			if is_tile_open(pick.x + dir_v.x, pick.y + dir_v.y):
				var open_yaw := atan2(float(-dir_v.x), float(-dir_v.y))
				if "_yaw" in p_player:
					p_player.set("_yaw", open_yaw)
				if p_player.has_method("get_camera"):
					var cam: Camera3D = p_player.get_camera()
					if cam:
						cam.rotation = Vector3(float(p_player.get("_pitch")), open_yaw, 0.0)
						cam.reset_physics_interpolation()
				break
		if p_player.has_method("reset_physics_interpolation"):
			p_player.reset_physics_interpolation()
		AudioSfx.play_horror_teleport()
		return {"kind": "dice_warp"}
	elif roll == 2:
		_beacon_t = 16.0
		if is_instance_valid(_beacon_pillar):
			_beacon_pillar.visible = true
		for m: Dictionary in _monsters:
			m["stagger_t"] = 3.5
		AudioSfx.play_horror_clue()
		return {"kind": "dice_beacon", "chips": 50}
	else:
		AudioSfx.play_horror_scare()
		return {"kind": "dice_jester", "chips": 30}


func _load_glb_mesh(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var root := ps.instantiate()
	var found: Mesh = null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			found = (n as MeshInstance3D).mesh.duplicate() as Mesh
			break
		for c in n.get_children():
			stack.append(c)
	root.free()
	return found


func _build_monster_mesh(variant: int, mats: Dictionary) -> Node3D:
	var root := Node3D.new()
	var is_crawler := (variant == 1)
	var is_wraith := (variant == 2)
	var skin: StandardMaterial3D = mats["crawler_skin"] if is_crawler else (mats["wraith_skin"] if is_wraith else mats["stalker_skin"])
	var eye_mat: StandardMaterial3D = mats["eye"]
	var mask_mat: StandardMaterial3D = mats["mask"]

	var h_scale := 0.85 if is_crawler else (1.42 if is_wraith else 1.24)
	var torso := MeshInstance3D.new()
	var tm := CapsuleMesh.new(); tm.radius = 0.28 if is_wraith else 0.34; tm.height = 1.48 * h_scale
	torso.mesh = tm; torso.material_override = skin
	torso.position = Vector3(0, 1.15 * h_scale, 0)
	torso.rotation.x = 0.48 if is_crawler else (0.12 if is_wraith else 0.22)
	root.add_child(torso)

	var head := MeshInstance3D.new()
	var mask_glb: Mesh = mats.get("mask_mesh") as Mesh
	if mask_glb != null:
		head.mesh = mask_glb
		head.scale = Vector3(1.55, 1.55, 1.55)
		head.rotation.y = PI
	else:
		var hm := SphereMesh.new(); hm.radius = 0.30; hm.height = 0.76
		head.mesh = hm; head.material_override = mask_mat
	head.position = Vector3(0, 2.02 * h_scale, -0.22)
	root.add_child(head)

	for sx: float in [-0.11, 0.11]:
		var eye := MeshInstance3D.new()
		var em := SphereMesh.new(); em.radius = 0.062; em.height = 0.11
		eye.mesh = em; eye.material_override = eye_mat
		eye.position = head.position + Vector3(sx, 0.04, -0.25)
		root.add_child(eye)

	for side: float in [-1.0, 1.0]:
		var arm := MeshInstance3D.new()
		var am := CylinderMesh.new(); am.top_radius = 0.065; am.bottom_radius = 0.025; am.height = 1.45 * h_scale
		arm.mesh = am; arm.material_override = skin
		arm.position = Vector3(side * 0.44, 1.18 * h_scale, -0.22)
		arm.rotation = Vector3(-0.72, 0.0, side * 0.18)
		root.add_child(arm)

	return root


func _spawn_monsters() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40404
	var near_cells: Array[Vector2i] = []
	var far_cells: Array[Vector2i] = []
	for tz in range(3, GRID_N - 3, 2):
		for tx in range(3, GRID_N - 3, 2):
			var t := Vector2i(tx, tz)
			var d_ent := (t - ENTRANCE_TILE).length()
			if is_tile_open(tx, tz) and d_ent > 7.5 and (t - _exit_tile).length() > 4.0:
				if d_ent <= 24.0:
					near_cells.append(t)
				else:
					far_cells.append(t)
	_shuffle_with_rng(near_cells, rng)
	_shuffle_with_rng(far_cells, rng)
	var chosen: Array[Vector2i] = []
	chosen.append_array(near_cells.slice(0, 27))
	chosen.append_array(far_cells.slice(0, 90 - chosen.size()))

	var stalker_skin := PbrMat.make("monster_stalker", Color(0.85, 0.82, 0.95), Vector3(1.5, 2.5, 1.0), 0.82, 0.0, false)
	var crawler_skin := PbrMat.make("monster_crawler", Color(0.95, 0.86, 0.86), Vector3(1.5, 2.5, 1.0), 0.78, 0.0, false)
	var wraith_skin := PbrMat.make("monster_stalker", Color(0.65, 0.72, 0.88), Vector3(1.5, 2.5, 1.0), 0.88, 0.0, false)
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(1.0, 0.10, 0.12)
	eye_mat.emission_enabled = true; eye_mat.emission = Color(1.0, 0.08, 0.10); eye_mat.emission_energy_multiplier = 8.0
	var mask_mat := PbrMat.make("weathered_bone", Color(0.92, 0.90, 0.86), Vector3.ONE, 0.65, 0.0, false)
	var mask_glb := _load_glb_mesh("res://assets/models/generated/labyrinth/horror_mask.glb")
	var m_mats := {"stalker_skin": stalker_skin, "crawler_skin": crawler_skin, "wraith_skin": wraith_skin, "eye": eye_mat, "mask": mask_mat, "mask_mesh": mask_glb}

	for i in range(chosen.size()):
		var cell := chosen[i]
		var variant := i % 3 # 0: Stalker, 1: Crawler, 2: Wraith
		var mnode := _build_monster_mesh(variant, m_mats)
		mnode.position = tile_to_world(cell.x, cell.y)
		add_child(mnode)
		_monsters.append({
			"node": mnode,
			"spawn_tile": cell,
			"tile": cell,
			"target_pos": tile_to_world(cell.x, cell.y),
			"crawler": variant == 1,
			"speed": 4.6 if variant == 1 else (4.1 if variant == 2 else 3.8),
			"chase_speed": 6.6 if variant == 1 else (6.0 if variant == 2 else 5.7),
			"chasing": false,
			"groan_cd": rng.randf_range(1.5, 6.0),
			"step_cd": rng.randf_range(0.1, 0.5),
			"phase": rng.randf() * TAU,
			"stagger_t": 0.0
		})


func claim_sanctuary() -> bool:
	ensure_built()
	if _sanctuary_claimed:
		return false
	_sanctuary_claimed = true
	if _altar_crystal:
		_altar_crystal.visible = false
	sanctuary_claimed.emit()
	return true


func _build_lava_portals() -> void:
	_lava_portals.clear()
	var used_tiles: Dictionary = {ENTRANCE_TILE: true, TUNNEL_LINK_TILE: true, _exit_tile: true}
	for tp: Dictionary in _teleports:
		used_tiles[world_to_tile(tp["pos"] as Vector3)] = true

	var red_core_mat := StandardMaterial3D.new()
	red_core_mat.albedo_color = Color(1.0, 0.08, 0.04)
	red_core_mat.emission_enabled = true
	red_core_mat.emission = Color(1.0, 0.05, 0.02)
	red_core_mat.emission_energy_multiplier = 4.6
	red_core_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var red_rim_mat := StandardMaterial3D.new()
	red_rim_mat.albedo_color = Color(0.95, 0.14, 0.06)
	red_rim_mat.emission_enabled = true
	red_rim_mat.emission = Color(1.0, 0.18, 0.04)
	red_rim_mat.emission_energy_multiplier = 3.8

	var obsidian_mat := StandardMaterial3D.new()
	obsidian_mat.albedo_color = Color(0.10, 0.04, 0.04)
	obsidian_mat.roughness = 0.78

	var base_m := CylinderMesh.new(); base_m.top_radius = 1.48; base_m.bottom_radius = 1.65; base_m.height = 0.14; base_m.radial_segments = 16; base_m.material = obsidian_mat
	var pool_m := CylinderMesh.new(); pool_m.top_radius = 1.18; pool_m.bottom_radius = 1.18; pool_m.height = 0.06; pool_m.radial_segments = 16; pool_m.material = red_core_mat
	var arch_m := CylinderMesh.new(); arch_m.top_radius = 1.15; arch_m.bottom_radius = 1.15; arch_m.height = 0.08; arch_m.radial_segments = 16; arch_m.material = red_core_mat
	var seg_m := BoxMesh.new(); seg_m.size = Vector3(0.30, 0.09, 0.09); seg_m.material = red_rim_mat

	# 4 x 5 spatial sectors -> 20 evenly distributed bright-red portals to the Lava realm!
	const SX_COUNT := 4
	const SZ_COUNT := 5
	var x_lo := 3
	var x_hi := GRID_N - 4
	var z_lo := 3
	var z_hi := GRID_N - 4
	var rng := RandomNumberGenerator.new()
	rng.seed = 90202
	var portal_idx := 0

	for sz: int in range(SZ_COUNT):
		for sx: int in range(SX_COUNT):
			var tx0 := x_lo + int(floor(float(sx) * float(x_hi - x_lo + 1) / float(SX_COUNT)))
			var tx1 := x_lo + int(floor(float(sx + 1) * float(x_hi - x_lo + 1) / float(SX_COUNT))) - 1
			var tz0 := z_lo + int(floor(float(sz) * float(z_hi - z_lo + 1) / float(SZ_COUNT)))
			var tz1 := z_lo + int(floor(float(sz + 1) * float(z_hi - z_lo + 1) / float(SZ_COUNT))) - 1
			var sec_center := Vector2(0.5 * float(tx0 + tx1), 0.5 * float(tz0 + tz1))

			var cands: Array[Vector2i] = []
			for tz: int in range(tz0, tz1 + 1):
				for tx: int in range(tx0, tx1 + 1):
					var t := Vector2i(tx, tz)
					if not is_tile_open(tx, tz) or used_tiles.has(t) or int(_get_stair_endpoints(tx, tz)[0]) != 0:
						continue
					if (t - ENTRANCE_TILE).length() < 4.5 or (t - _exit_tile).length() < 3.5:
						continue
					cands.append(t)
			# Fallback across whole maze if any edge sector is unusually tight
			if cands.is_empty():
				for tz: int in range(3, GRID_N - 3, 2):
					for tx: int in range(3, GRID_N - 3, 2):
						var t := Vector2i(tx, tz)
						if is_tile_open(tx, tz) and not used_tiles.has(t) and (t - ENTRANCE_TILE).length() >= 4.5 and (t - _exit_tile).length() >= 3.5:
							cands.append(t)
			if cands.is_empty():
				continue

			cands.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
				return Vector2(a).distance_squared_to(sec_center) < Vector2(b).distance_squared_to(sec_center)
			)
			var pick := cands[rng.randi() % mini(3, cands.size())]
			used_tiles[pick] = true
			var wp := tile_to_world(pick.x, pick.y)

			var root := Node3D.new()
			root.name = "LabLavaPortal_%d" % portal_idx
			root.position = wp
			add_child(root)

			var bm := MeshInstance3D.new(); bm.mesh = base_m; bm.position = Vector3(0.0, 0.05, 0.0); bm.visibility_range_end = 56.0; root.add_child(bm)
			var pm := MeshInstance3D.new(); pm.mesh = pool_m; pm.position = Vector3(0.0, 0.12, 0.0); pm.visibility_range_end = 56.0; root.add_child(pm)
			var am := MeshInstance3D.new(); am.mesh = arch_m; am.position = Vector3(0.0, 1.55, 0.0); am.rotation.x = PI * 0.5; am.visibility_range_end = 56.0; root.add_child(am)

			var ring := Node3D.new()
			ring.position = Vector3(0.0, 1.55, 0.0)
			root.add_child(ring)
			for ri: int in range(8):
				var ang := float(ri) * (TAU / 8.0)
				var smi := MeshInstance3D.new(); smi.mesh = seg_m
				smi.position = Vector3(cos(ang) * 1.24, sin(ang) * 1.24, 0.0)
				smi.rotation.z = ang + PI * 0.5
				smi.visibility_range_end = 56.0
				ring.add_child(smi)
			_vortex_rings.append(ring)

			var trig := StaticBody3D.new()
			trig.collision_layer = 2; trig.collision_mask = 0
			trig.position = Vector3(0.0, 1.4, 0.0)
			var cs := CollisionShape3D.new(); var sp := SphereShape3D.new(); sp.radius = 1.3; cs.shape = sp
			trig.add_child(cs)
			trig.set_meta("interact_id", "lab_lava_portal_%d" % portal_idx)
			trig.set_meta("interact_title", ConfigManager.t("prop_lab_lava_portal"))
			root.add_child(trig)

			_lava_portals.append({"pos": wp, "tile": pick, "ring": ring})
			portal_idx += 1


func _build_ambient_drips_and_phantom() -> void:
	_drip_drops.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 67891
	var drip_sh := Shader.new()
	drip_sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
uniform float u_time = 0.0;
void vertex() {
	float drop_h = INSTANCE_CUSTOM.x;
	float spd = INSTANCE_CUSTOM.y;
	float ph = INSTANCE_CUSTOM.z;
	float fall_u = fract(u_time * spd + ph);
	VERTEX.y -= drop_h * (fall_u * fall_u);
}
void fragment() {
	ALBEDO = vec3(0.55, 0.82, 0.96);
	EMISSION = vec3(0.28, 0.62, 0.85) * 1.6;
	ALPHA = 0.78;
}
"""
	_drip_mat = ShaderMaterial.new()
	_drip_mat.shader = drip_sh
	var dm := SphereMesh.new(); dm.radius = 0.045; dm.height = 0.14; dm.radial_segments = 6; dm.rings = 3; dm.material = _drip_mat

	var cands: Array[Vector2i] = []
	for tz: int in range(3, GRID_N - 3):
		for tx: int in range(3, GRID_N - 3):
			if is_tile_open(tx, tz) and int(_get_stair_endpoints(tx, tz)[0]) == 0 and (Vector2i(tx, tz) - ENTRANCE_TILE).length() > 3.5:
				cands.append(Vector2i(tx, tz))
	_shuffle_with_rng(cands, rng)
	var take_n := mini(88, cands.size())
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = dm
	mm.instance_count = take_n
	for i: int in range(take_n):
		var t := cands[i]
		var wp := tile_to_world(t.x, t.y)
		var ox := rng.randf_range(-1.9, 1.9)
		var oz := rng.randf_range(-1.9, 1.9)
		var spd := rng.randf_range(0.65, 1.25)
		var ph := rng.randf()
		var cy := wp.y + WALL_H - 0.15
		_drip_drops.append({"x": wp.x + ox, "z": wp.z + oz, "fy": wp.y, "spd": spd, "ph": ph})
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(wp.x + ox, cy, wp.z + oz)))
		mm.set_instance_custom_data(i, Color(WALL_H - 0.20, spd, ph, 0.0))
	_drip_mm = MultiMeshInstance3D.new()
	_drip_mm.name = "LabWaterDripsMM"
	_drip_mm.multimesh = mm
	_drip_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_drip_mm)

	# Fleeting phantom silhouette eyes appearing briefly in dark corridors on dread pulses
	_phantom_eyes = Node3D.new()
	_phantom_eyes.name = "LabPhantomEyes"
	_phantom_eyes.visible = false
	var eye_m := StandardMaterial3D.new()
	eye_m.albedo_color = Color(1.0, 0.08, 0.08)
	eye_m.emission_enabled = true; eye_m.emission = Color(1.0, 0.05, 0.05); eye_m.emission_energy_multiplier = 7.5
	var es := SphereMesh.new(); es.radius = 0.065; es.height = 0.10; es.material = eye_m
	for sx: float in [-0.12, 0.12]:
		var emi := MeshInstance3D.new(); emi.mesh = es; emi.position = Vector3(sx, 0.0, 0.0)
		_phantom_eyes.add_child(emi)
	add_child(_phantom_eyes)


func _build_entrance_teleport_door() -> void:
	# One-way Directional Portal Doorway across stairwell bottom (14.5, -14.0, -27.05):
	# Walking IN from stairs (+Z -> -Z) warps immediately to a random deep room;
	# Walking OUT from maze (-Z -> +Z) exits cleanly up the stairs!
	var frame_mat := StandardMaterial3D.new(); frame_mat.albedo_color = Color(0.14, 0.12, 0.16); frame_mat.roughness = 0.72; frame_mat.metallic = 0.35
	var bronze_mat := StandardMaterial3D.new(); bronze_mat.albedo_color = Color(0.72, 0.54, 0.24); bronze_mat.metallic = 0.85; bronze_mat.roughness = 0.32
	var portal_mat := StandardMaterial3D.new()
	portal_mat.albedo_color = Color(0.46, 0.14, 0.96, 0.36)
	portal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	portal_mat.emission_enabled = true; portal_mat.emission = Color(0.58, 0.22, 1.0); portal_mat.emission_energy_multiplier = 3.2
	portal_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rune_mat := StandardMaterial3D.new()
	rune_mat.albedo_color = Color(0.24, 0.96, 0.90)
	rune_mat.emission_enabled = true; rune_mat.emission = Color(0.24, 0.96, 0.90); rune_mat.emission_energy_multiplier = 3.8

	var door_root := Node3D.new()
	door_root.name = "LabEntranceTeleportDoor"
	door_root.position = Vector3(14.5, FLOOR_Y, -27.05)
	_entrance_door_pos = door_root.position
	add_child(door_root)

	var step := MeshInstance3D.new(); var sm := BoxMesh.new(); sm.size = Vector3(4.2, 0.08, 0.75)
	step.mesh = sm; step.material_override = frame_mat; step.position = Vector3(0.0, 0.03, 0.0)
	door_root.add_child(step)

	for sx: float in [-1.88, 1.88]:
		var jamb := MeshInstance3D.new(); var jm := BoxMesh.new(); jm.size = Vector3(0.34, 3.25, 0.42)
		jamb.mesh = jm; jamb.material_override = frame_mat; jamb.position = Vector3(sx, 1.62, 0.0)
		door_root.add_child(jamb)

	var lintel := MeshInstance3D.new(); var lm := BoxMesh.new(); lm.size = Vector3(4.25, 0.36, 0.46)
	lintel.mesh = lm; lintel.material_override = bronze_mat; lintel.position = Vector3(0.0, 3.32, 0.0)
	door_root.add_child(lintel)

	var veil := MeshInstance3D.new(); var pm := BoxMesh.new(); pm.size = Vector3(3.46, 3.12, 0.05)
	veil.mesh = pm; veil.material_override = portal_mat; veil.position = Vector3(0.0, 1.56, 0.0)
	door_root.add_child(veil)

	var door_ring := Node3D.new()
	door_ring.position = Vector3(0.0, 1.65, 0.06)
	door_root.add_child(door_ring)
	var rseg_m := BoxMesh.new(); rseg_m.size = Vector3(0.28, 0.08, 0.06); rseg_m.material = rune_mat
	for ri in range(8):
		var ang := float(ri) * (TAU / 8.0)
		var rmi := MeshInstance3D.new(); rmi.mesh = rseg_m
		rmi.position = Vector3(cos(ang) * 0.92, sin(ang) * 0.92, 0.0)
		rmi.rotation.z = ang + PI * 0.5
		door_ring.add_child(rmi)
	_vortex_rings.append(door_ring)

	var lbl := Label3D.new()
	lbl.font = ConfigManager.get_ui_font()
	lbl.text = ConfigManager.t("lab_door_sign")
	lbl.position = Vector3(0.0, 3.66, 0.25)
	lbl.pixel_size = 0.0042
	lbl.font_size = 30
	lbl.modulate = Color(0.74, 0.56, 1.0)
	lbl.outline_size = 3
	door_root.add_child(lbl)

	var lbl_in := Label3D.new()
	lbl_in.font = ConfigManager.get_ui_font()
	lbl_in.text = ConfigManager.t("lab_entrance_sign")
	lbl_in.position = Vector3(0.0, 3.66, -0.25)
	lbl_in.rotation.y = PI
	lbl_in.pixel_size = 0.0042
	lbl_in.font_size = 28
	lbl_in.modulate = Color(0.32, 0.98, 0.62)
	lbl_in.outline_size = 3
	door_root.add_child(lbl_in)

	var d_body := StaticBody3D.new()
	d_body.collision_layer = 2; d_body.collision_mask = 0
	d_body.position = Vector3(1.55, 1.5, 0.25)
	var d_cs := CollisionShape3D.new(); var d_box := BoxShape3D.new(); d_box.size = Vector3(0.9, 2.8, 0.6); d_cs.shape = d_box
	d_body.add_child(d_cs)
	d_body.set_meta("interact_id", "lab_random_door")
	d_body.set_meta("interact_title", ConfigManager.t("prop_lab_random_door"))
	door_root.add_child(d_body)


func teleport_player_outside_doors(p_player: Node3D) -> Vector3:
	ensure_built()
	if p_player == null:
		return Vector3.ZERO
	var dest := get_outside_door_pos()
	p_player.global_position = dest
	if "velocity" in p_player:
		p_player.set("velocity", Vector3.ZERO)
	_tp_cooldown = 1.6
	_caught_cooldown = maxf(_caught_cooldown, 2.5)
	_door_tracking = false
	if p_player.has_method("set_view_angles"):
		p_player.call("set_view_angles", PI, -0.05) # Face +Z straight up stairs!
	if p_player.has_method("reset_physics_interpolation"):
		p_player.call("reset_physics_interpolation")
	return dest


func teleport_player_to_entrance_doors(p_player: Node3D) -> Vector3:
	ensure_built()
	if p_player == null:
		return Vector3.ZERO
	var dest := get_entrance_pos()
	p_player.global_position = dest
	if "velocity" in p_player:
		p_player.set("velocity", Vector3.ZERO)
	_caught_cooldown = maxf(_caught_cooldown, 2.5)
	_door_tracking = false
	var to_door := Vector2(_entrance_door_pos.x - dest.x, _entrance_door_pos.z - dest.z)
	if to_door.length_squared() > 0.01 and p_player.has_method("set_view_angles"):
		p_player.call("set_view_angles", atan2(-to_door.x, -to_door.y), -0.04)
	return dest


func teleport_player_random(p_player: Node3D) -> Vector3:
	ensure_built()
	if p_player == null:
		return Vector3.ZERO
	var p_tile := world_to_tile(p_player.global_position)
	var safe_cells: Array[Vector2i] = []
	var fallback_cells: Array[Vector2i] = []
	for tz in range(3, GRID_N - 3, 2):
		for tx in range(3, GRID_N - 3, 2):
			var t := Vector2i(tx, tz)
			if not is_tile_open(tx, tz) or t == ENTRANCE_TILE or t == _exit_tile:
				continue
			if (t - ENTRANCE_TILE).length() < 14.0 or (t - _exit_tile).length() < 12.0 or (t - p_tile).length() < 4.0:
				continue
			var wp := tile_to_world(tx, tz)
			var far_from_monsters := true
			for m: Dictionary in _monsters:
				if ((m["node"] as Node3D).global_position.distance_to(wp)) < 14.0:
					far_from_monsters = false
					break
			fallback_cells.append(t)
			if far_from_monsters:
				safe_cells.append(t)
	if fallback_cells.is_empty():
		for tz in range(3, GRID_N - 3, 2):
			for tx in range(3, GRID_N - 3, 2):
				var t := Vector2i(tx, tz)
				if is_tile_open(tx, tz) and (t - ENTRANCE_TILE).length() >= 8.0 and (t - _exit_tile).length() >= 5.0:
					fallback_cells.append(t)
	var pool := safe_cells if not safe_cells.is_empty() else fallback_cells
	if pool.is_empty():
		return get_entrance_pos()
	var pick := pool[randi() % pool.size()]
	var dest := tile_to_world(pick.x, pick.y) + Vector3(0.0, 0.08, 0.0)
	_tp_cooldown = 1.6
	_door_tracking = false
	p_player.global_position = dest
	p_player.velocity = Vector3.ZERO
	for dir_v: Vector2i in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		if is_tile_open(pick.x + dir_v.x, pick.y + dir_v.y):
			var open_yaw := atan2(float(-dir_v.x), float(-dir_v.y))
			if "_yaw" in p_player:
				p_player.set("_yaw", open_yaw)
			if p_player.has_method("get_camera"):
				var cam: Camera3D = p_player.get_camera()
				if cam:
					cam.rotation = Vector3(float(p_player.get("_pitch")), open_yaw, 0.0)
					cam.reset_physics_interpolation()
			break
	if p_player.has_method("reset_physics_interpolation"):
		p_player.reset_physics_interpolation()
	AudioSfx.play_horror_teleport()
	teleport_triggered.emit()
	return dest


func _make_splat_texture() -> ImageTexture:
	const SZ := 128
	var img := Image.create(SZ, SZ, false, Image.FORMAT_RGBA8)
	var drops := [
		[Vector2(0.24, 0.24), 0.048], [Vector2(0.78, 0.27), 0.042], [Vector2(0.21, 0.72), 0.045],
		[Vector2(0.76, 0.76), 0.050], [Vector2(0.52, 0.14), 0.036], [Vector2(0.15, 0.50), 0.038],
		[Vector2(0.86, 0.52), 0.040], [Vector2(0.46, 0.85), 0.044], [Vector2(0.64, 0.87), 0.032]
	]
	for y in range(SZ):
		var v := float(y) / float(SZ - 1)
		for x in range(SZ):
			var u := float(x) / float(SZ - 1)
			var dx := u - 0.5
			var dy := v - 0.5
			var d := sqrt(dx * dx + dy * dy)
			var ang := atan2(dy, dx)
			var r_blob := 0.25 + 0.052 * sin(ang * 5.0 + 0.7) + 0.036 * cos(ang * 8.0 - 0.3) + 0.022 * sin(ang * 3.0 - 1.1)
			var inside := (d <= r_blob)
			if not inside:
				for dr: Array in drops:
					if Vector2(u, v).distance_to(dr[0] as Vector2) <= float(dr[1]):
						inside = true; break
			if not inside and v > 0.55 and v < 0.90:
				if absf(u - 0.41) < 0.016 or (v < 0.83 and absf(u - 0.59) < 0.014):
					inside = true
			if inside:
				var rim_shade := 0.85 if (d > r_blob * 0.80 and d <= r_blob) else 1.0
				img.set_pixel(x, y, Color(rim_shade, rim_shade, rim_shade, 1.0))
			else:
				img.set_pixel(x, y, Color(1.0, 1.0, 1.0, 0.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _init_wall_marks() -> void:
	_wall_mark_mesh = QuadMesh.new()
	_wall_mark_mesh.size = Vector2(1.12, 1.12)
	var splat_tex := _make_splat_texture()
	const COLORS := [
		Color(1.0, 0.88, 0.14),
		Color(1.0, 0.44, 0.12),
		Color(0.20, 0.96, 1.0),
		Color(1.0, 0.24, 0.68)
	]
	_wall_mark_mats.clear()
	for c: Color in COLORS:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = c
		mat.albedo_texture = splat_tex
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.08
		mat.render_priority = 2
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_wall_mark_mats.append(mat)


func _apply_wall_mark_slot(slot: int, tf: Transform3D, col_idx: int) -> void:
	if _wall_mark_mesh == null or _wall_mark_mats.is_empty():
		return
	while _wall_mark_nodes.size() <= slot:
		var mi := MeshInstance3D.new()
		mi.name = "LabWallMark_%d" % _wall_mark_nodes.size()
		mi.mesh = _wall_mark_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.ignore_occlusion_culling = true
		mi.visibility_range_end = 76.0
		mi.visible = false
		add_child(mi)
		_wall_mark_nodes.append(mi)
		_wall_mark_tfs.append(Transform3D.IDENTITY)
		_wall_mark_col_idxs.append(0)
	var node := _wall_mark_nodes[slot]
	node.transform = tf
	var safe_ci := posmod(col_idx, _wall_mark_mats.size())
	node.material_override = _wall_mark_mats[safe_ci]
	node.visible = true
	_wall_mark_tfs[slot] = tf
	_wall_mark_col_idxs[slot] = safe_ci


func place_wall_mark_from_camera(cam: Camera3D) -> bool:
	if cam == null or _player == null or _player.global_position.y > -6.0:
		return false
	ensure_built()
	if _wall_mark_mesh == null:
		return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var from := cam.global_position
	var to := from + (-cam.global_transform.basis.z) * 6.8
	var q := PhysicsRayQueryParameters3D.create(from, to, 1) # Layer 1 walls/floors ONLY
	q.collide_with_areas = false
	if _player is CollisionObject3D:
		q.exclude = [(_player as CollisionObject3D).get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return false

	var pos := hit["position"] as Vector3
	var n := (hit["normal"] as Vector3).normalized()
	if n.length_squared() < 0.5:
		return false
	var up_ref := Vector3.UP if absf(n.y) < 0.95 else Vector3.FORWARD
	var right := up_ref.cross(n).normalized()
	var up := n.cross(right).normalized()
	var slot := _wall_marks_total % MAX_WALL_MARKS
	var sc := randf_range(0.86, 1.18)
	var roll := randf_range(-0.45, 0.45) if absf(n.y) < 0.8 else randf() * TAU
	var b := Basis(right, up, n).rotated(n, roll).scaled(Vector3(sc, sc, 1.0))
	var offset_pos := pos + n * (0.068 + 0.0005 * float(slot % 32))

	_apply_wall_mark_slot(slot, Transform3D(b, offset_pos), slot % maxi(_wall_mark_mats.size(), 1))
	_wall_marks_total += 1
	AudioSfx.play_paint_splat()
	return true


func get_wall_marks_count() -> int:
	return _wall_marks_total


func clear_wall_marks() -> void:
	_wall_marks_total = 0
	for mi in _wall_mark_nodes:
		if is_instance_valid(mi):
			mi.visible = false


func get_save_state() -> Dictionary:
	if not _built:
		return {}
	var vis_n := mini(_wall_marks_total, _wall_mark_tfs.size())
	var wall_tfs: Array = _wall_mark_tfs.slice(0, vis_n)
	var wall_cols: Array = _wall_mark_col_idxs.slice(0, vis_n)
	var clues_found_idxs: Array = []
	for ci in range(_clues.size()):
		if bool(_clues[ci]["found"]):
			clues_found_idxs.append(ci)
	var curios_used: Array = []
	for cid in _curios.keys():
		if bool(_curios[cid]["used"]):
			curios_used.append(str(cid))
	var fun_used: Array = []
	for fid in _fun_props.keys():
		if bool(_fun_props[fid]["used"]):
			fun_used.append(str(fid))
	var altars_used: Array = []
	for aid in _game_altars.keys():
		if bool(_game_altars[aid]["used"]):
			altars_used.append(str(aid))
	var mon_st: Array = []
	for m: Dictionary in _monsters:
		var nd: Node3D = m["node"]
		mon_st.append({
			"pos": nd.global_position,
			"rot_y": nd.rotation.y,
			"tile": m["tile"],
			"target_pos": m["target_pos"],
			"chasing": bool(m["chasing"]),
			"stagger_t": float(m["stagger_t"])
		})
	return {
		"wall_tfs": wall_tfs,
		"wall_cols": wall_cols,
		"wall_total": _wall_marks_total,
		"clues_found_idxs": clues_found_idxs,
		"curios_used": curios_used,
		"fun_used": fun_used,
		"game_altars_used": altars_used,
		"sanctuary_claimed": _sanctuary_claimed,
		"beacon_t": _beacon_t,
		"blackout_t": _blackout_t,
		"tp_cooldown": _tp_cooldown,
		"caught_cooldown": _caught_cooldown,
		"monsters": mon_st
	}


func apply_save_state(st: Dictionary) -> void:
	if not _built:
		var has_progress := (
			not (st.get("wall_tfs", []) as Array).is_empty()
			or not (st.get("clues_found_idxs", []) as Array).is_empty()
			or not (st.get("curios_used", []) as Array).is_empty()
			or not (st.get("fun_used", []) as Array).is_empty()
			or not (st.get("game_altars_used", []) as Array).is_empty()
			or bool(st.get("sanctuary_claimed", false))
			or float(st.get("beacon_t", 0.0)) > 0.0
			or not (st.get("monsters", []) as Array).is_empty()
		)
		if not has_progress:
			return
		ensure_built()
	for mi in _wall_mark_nodes:
		if is_instance_valid(mi):
			mi.visible = false
	var wtfs: Array = st.get("wall_tfs", []) as Array
	var wcols: Array = st.get("wall_cols", []) as Array
	var vis_n := mini(wtfs.size(), mini(wcols.size(), MAX_WALL_MARKS))
	_wall_marks_total = maxi(vis_n, int(st.get("wall_total", vis_n)))
	for i in range(vis_n):
		var col_v: Variant = wcols[i]
		var c_idx := int(col_v) if (col_v is int or col_v is float) else (i % maxi(_wall_mark_mats.size(), 1))
		_apply_wall_mark_slot(i, wtfs[i] as Transform3D, c_idx)

	var clue_set: Dictionary = {}
	for idx_v in (st.get("clues_found_idxs", []) as Array):
		clue_set[int(idx_v)] = true
	_clues_found = 0
	for ci in range(_clues.size()):
		var f := clue_set.has(ci)
		_clues[ci]["found"] = f
		if f:
			_clues_found += 1

	var curio_set: Dictionary = {}
	for cid_v in (st.get("curios_used", []) as Array):
		curio_set[str(cid_v)] = true
	for cid in _curios.keys():
		_set_curio_visual(_curios[cid], curio_set.has(str(cid)))

	var fun_set: Dictionary = {}
	for fid_v in (st.get("fun_used", []) as Array):
		fun_set[str(fid_v)] = true
	for fid in _fun_props.keys():
		_set_fun_visual(_fun_props[fid], fun_set.has(str(fid)))

	var altar_set: Dictionary = {}
	for aid_v in (st.get("game_altars_used", []) as Array):
		altar_set[str(aid_v)] = true
	for aid in _game_altars.keys():
		AltarBuilder.set_altar_used(_game_altars[aid], altar_set.has(str(aid)))

	_sanctuary_claimed = bool(st.get("sanctuary_claimed", false))
	if _altar_crystal:
		_altar_crystal.visible = not _sanctuary_claimed
	_beacon_t = float(st.get("beacon_t", 0.0))
	if is_instance_valid(_beacon_pillar):
		_beacon_pillar.visible = _beacon_t > 0.0 and not _sanctuary_claimed
	_blackout_t = float(st.get("blackout_t", 0.0))
	_tp_cooldown = float(st.get("tp_cooldown", 0.0))
	_caught_cooldown = float(st.get("caught_cooldown", 0.0))
	_door_tracking = false
	_chase_intensity = 0.0

	var mon_saved: Array = st.get("monsters", []) as Array
	for mi in range(_monsters.size()):
		var m: Dictionary = _monsters[mi]
		var nd: Node3D = m["node"]
		if mi < mon_saved.size() and mon_saved[mi] is Dictionary:
			var ms: Dictionary = mon_saved[mi]
			nd.global_position = ms.get("pos", nd.global_position) as Vector3
			nd.rotation.y = float(ms.get("rot_y", 0.0))
			m["tile"] = ms.get("tile", m["spawn_tile"])
			m["target_pos"] = ms.get("target_pos", nd.global_position) as Vector3
			m["chasing"] = bool(ms.get("chasing", false))
			m["stagger_t"] = float(ms.get("stagger_t", 0.0))
			nd.reset_physics_interpolation()
		else:
			var sp_t: Vector2i = m.get("spawn_tile", m["tile"])
			var sp_pos := tile_to_world(sp_t.x, sp_t.y)
			nd.global_position = sp_pos
			nd.rotation = Vector3.ZERO
			m["tile"] = sp_t
			m["target_pos"] = sp_pos
			m["chasing"] = false
			m["stagger_t"] = 0.0
			nd.reset_physics_interpolation()


func reset_state() -> void:
	if not _built:
		return
	apply_save_state({})


func set_frozen(frozen: bool) -> void:
	_frozen = frozen


func get_game_altars_count() -> int:
	return _game_altars.size()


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
	if _frozen:
		return
	var t_now := Time.get_ticks_msec() * 0.001
	_tp_cooldown = maxf(0.0, _tp_cooldown - delta)
	_caught_cooldown = maxf(0.0, _caught_cooldown - delta)
	_flicker_sfx_cd = maxf(0.0, _flicker_sfx_cd - delta)
	_blackout_t = maxf(0.0, _blackout_t - delta)
	if _beacon_t > 0.0:
		_beacon_t = maxf(0.0, _beacon_t - delta)
		if is_instance_valid(_beacon_pillar):
			_beacon_pillar.visible = _beacon_t > 0.0 and not _sanctuary_claimed

	if _altar_crystal and not _sanctuary_claimed:
		_altar_crystal.rotate_y(delta * 1.4)
		_altar_crystal.position.y = FLOOR_Y + 1.72 + sin(t_now * 2.5) * 0.14

	if _player == null:
		return
	var p_pos := _player.global_position
	var in_labyrinth := p_pos.y < -2.0 and p_pos.y >= -36.0
	if not in_labyrinth:
		_door_tracking = false
		_phantom_t = 0.0
		if is_instance_valid(_phantom_eyes):
			_phantom_eyes.visible = false
		for l: OmniLight3D in _light_pool:
			l.light_energy = 0.0
		_chase_intensity = 0.0
		return

	# Directional Entrance Door at stairwell mouth (Z = -27.05):
	# Walking IN from stairs (+Z -> -Z) warps immediately to a random deep maze room;
	# Walking OUT from maze (-Z -> +Z) or spawning/teleporting exits freely up the stairs!
	if absf(p_pos.x - 14.5) < 2.6 and p_pos.z > -32.0 and p_pos.z < -21.5 and absf(p_pos.y - FLOOR_Y) < 2.2:
		if not _door_tracking:
			_door_prev_z = p_pos.z
			_door_tracking = true
		else:
			var dz := p_pos.z - _door_prev_z
			var vel_z := (_player.velocity.z as float) if ("velocity" in _player) else 0.0
			if _tp_cooldown <= 0.0 and _door_prev_z > -27.05 and p_pos.z <= -27.05 and dz < -0.001 and dz > -1.2 and vel_z < -0.25:
				_door_tracking = false
				teleport_player_random(_player)
				random_door_entered.emit()
				return
			_door_prev_z = p_pos.z
	else:
		_door_tracking = false

	for sp: Node3D in _vortex_rings:
		if is_instance_valid(sp):
			sp.rotate_object_local(Vector3.FORWARD, delta * 1.65)
	for fd: Node3D in _fun_spin_nodes:
		if is_instance_valid(fd):
			fd.rotate_y(delta * 1.45)
	for ga: Dictionary in _game_altars.values():
		var cr: Node3D = ga.get("crystal")
		if is_instance_valid(cr):
			cr.rotate_y(delta * 1.65)
			cr.position.y = float(ga["base_y"]) + sin(t_now * 2.7 + float(ga["phase"])) * 0.10

	# Flickering sparse cage lamps (keep ONLY 4 closest hardware lights active; nearby-only monster check!)
	var mon_positions: Array[Vector3] = []
	for m_l: Dictionary in _monsters:
		var mn: Node3D = m_l["node"]
		if is_instance_valid(mn) and mn.global_position.distance_squared_to(p_pos) < 2809.0:
			mon_positions.append(mn.global_position)
	if _lamp_last_cols.size() != _lamps.size():
		_lamp_last_cols.resize(_lamps.size())
		for lc_i: int in range(_lamps.size()):
			_lamp_last_cols[lc_i] = Color(-1.0, -1.0, -1.0, -1.0)
	var b_d2: Array[float] = [1e9, 1e9, 1e9, 1e9]
	var b_i: Array[int] = [-1, -1, -1, -1]
	var b_m: Array[float] = [1.0, 1.0, 1.0, 1.0]
	var surge_dark := (_blackout_t > 0.0) or (_chase_intensity > 0.45 and sin(t_now * 21.0) < -0.25)
	var low_gi := ConfigManager.is_compatibility_renderer() or (int(ConfigManager.graphics.get("gi_quality", 0)) == 0 and int(ConfigManager.graphics.get("ssil_quality", 0)) == 0)
	var low_boost := 1.35 if low_gi else 1.0
	for li in range(_lamps.size()):
		var lmp: Dictionary = _lamps[li]
		var lp: Vector3 = lmp["pos"]
		var d2 := lp.distance_squared_to(p_pos)
		if d2 < 900.0:
			var min_m_d2 := 9999.0
			for m_pos_d: Vector3 in mon_positions:
				var md2 := lp.distance_squared_to(m_pos_d)
				if md2 < min_m_d2:
					min_m_d2 = md2
			var danger_w := clampf(1.0 - sqrt(min_m_d2) / 22.0, 0.0, 1.0)
			var green_w := float(lmp.get("green_w", 0.0))
			var dyn_col := (lmp["col"] as Color).lerp(Color(0.14, 1.0, 0.44), green_w * 0.94).lerp(Color(1.0, 0.08, 0.08), danger_w * 0.96)
			lmp["dyn_col"] = dyn_col

			var mult := 0.14 if surge_dark else 1.0
			if not surge_dark and bool(lmp["broken"]):
				var ph := float(lmp["phase"])
				var s := sin(t_now * 17.0 + ph) * sin(t_now * 6.3 + ph * 0.7)
				if s < -0.52:
					mult = 0.18
					if d2 < 144.0 and _flicker_sfx_cd <= 0.0:
						_flicker_sfx_cd = 2.8
						AudioSfx.play_horror_flicker(0.0)
				elif s < 0.05:
					mult = 0.55
			if not surge_dark and danger_w > 0.35:
				mult = maxf(mult, 0.62)
			var e_mult := mult * (1.0 + danger_w * 0.35 + green_w * 0.18) * low_boost
			if _bulb_mm:
				var bulb_col := dyn_col * (2.6 * e_mult)
				var prev_col := _lamp_last_cols[li]
				if absf(bulb_col.r - prev_col.r) + absf(bulb_col.g - prev_col.g) + absf(bulb_col.b - prev_col.b) > 0.015:
					_lamp_last_cols[li] = bulb_col
					_bulb_mm.set_instance_color(int(lmp["idx"]), bulb_col)
			for k in range(4):
				if d2 < b_d2[k]:
					for m_shift in range(3, k, -1):
						b_d2[m_shift] = b_d2[m_shift - 1]
						b_i[m_shift] = b_i[m_shift - 1]
						b_m[m_shift] = b_m[m_shift - 1]
					b_d2[k] = d2
					b_i[k] = li
					b_m[k] = e_mult
					break
	for pi in range(_light_pool.size()):
		var ol := _light_pool[pi]
		var idx := b_i[pi]
		if idx >= 0:
			var lmp: Dictionary = _lamps[idx]
			ol.global_position = lmp["pos"]
			ol.light_color = lmp["dyn_col"] as Color
			ol.light_energy = float(lmp["energy"]) * b_m[pi]
		else:
			ol.light_energy = 0.0

	# Track discovered exit clues
	for cl: Dictionary in _clues:
		if not bool(cl["found"]) and p_pos.distance_squared_to(cl["pos"] as Vector3) < 25.0:
			cl["found"] = true
			_clues_found += 1
			AudioSfx.play_horror_clue()
			clue_discovered.emit(_clues_found)

	# One-way teleports (corridor arches & jumpable floor traps!) + 20 crimson Lava Portals
	var fy_player := get_floor_y_at(p_pos.x, p_pos.z)
	if _tp_cooldown <= 0.0:
		for lp: Dictionary in _lava_portals:
			var lpos: Vector3 = lp["pos"]
			if absf(p_pos.x - lpos.x) < 1.35 and absf(p_pos.z - lpos.z) < 1.35 and absf(p_pos.y - lpos.y) < 1.85:
				_tp_cooldown = 1.6
				lava_portal_entered.emit()
				return
		for tp: Dictionary in _teleports:
			var tp_pos: Vector3 = tp["pos"]
			if absf(p_pos.x - tp_pos.x) < float(tp["half_x"]) and absf(p_pos.z - tp_pos.z) < float(tp["half_z"]) and absf(p_pos.y - tp_pos.y) < 2.4:
				var is_floor := str(tp["type"]) == "floor"
				# Floor rifts can cleanly be jumped over (apex ~0.95m above floor)!
				if (not is_floor) or (p_pos.y < fy_player + 0.48):
					_tp_cooldown = 1.6
					_player.global_position = tp["dest"] as Vector3
					_player.velocity = Vector3.ZERO
					if _player.has_method("reset_physics_interpolation"):
						_player.reset_physics_interpolation()
					AudioSfx.play_horror_teleport()
					teleport_triggered.emit()
					if bool(tp.get("shortcut", false)):
						teleport_shortcut.emit()
					return

	# Ambient ceiling water drops + creepy dread (distant scrapes, hallucinations, deep whispers)
	_ambience_timer -= delta
	if _ambience_timer <= 0.0:
		_ambience_timer = randf_range(0.85, 2.35)
		var drip_pan := randf_range(-0.92, 0.92)
		AudioSfx.play_horror_drip(drip_pan, randf_range(0.76, 1.36))
		if randf() < 0.38:
			AudioSfx.play_horror_drip(-drip_pan * 0.6, randf_range(0.82, 1.28))

	_whisper_cd -= delta
	if _whisper_cd <= 0.0:
		_whisper_cd = randf_range(4.8, 9.5)
		AudioSfx.play_horror_whisper(randf_range(-0.95, 0.95))

	_dread_timer -= delta
	if _dread_timer <= 0.0:
		_dread_timer = randf_range(5.2, 10.5)
		var d_pan := randf_range(-0.9, 0.9)
		AudioSfx.play_horror_dread(d_pan, randi() % 3)
		if p_pos.y < FLOOR_Y - 1.5 and randf() < 0.45:
			_blackout_t = maxf(_blackout_t, 0.55)
		dread_pulse.emit()
		if is_instance_valid(_phantom_eyes):
			var pc_cam: Camera3D = _player.get_camera() if _player.has_method("get_camera") else null
			var fwd: Vector3 = (-pc_cam.global_transform.basis.z) if pc_cam != null else Vector3.FORWARD
			var h_dir := Vector3(fwd.x, 0.0, fwd.z).normalized()
			if randf() < 0.45:
				h_dir = -h_dir
			var ep := p_pos + h_dir * randf_range(13.0, 20.0)
			var et := world_to_tile(ep)
			if is_tile_open(et.x, et.y):
				_phantom_eyes.global_position = Vector3(ep.x, get_floor_y_at(ep.x, ep.z) + 1.85, ep.z)
				_phantom_eyes.look_at(p_pos + Vector3(0.0, 1.6, 0.0), Vector3.UP)
				_phantom_eyes.visible = true
				_phantom_t = 1.35

	if _phantom_t > 0.0:
		_phantom_t -= delta
		if is_instance_valid(_phantom_eyes) and (_phantom_t <= 0.0 or _phantom_eyes.global_position.distance_to(p_pos) < 6.5):
			_phantom_eyes.visible = false
			_phantom_t = 0.0

	if _drip_mat:
		_drip_mat.set_shader_parameter("u_time", t_now)

	# Stalker, Crawler & Wraith AI + Camera-Relative Directional Proximity Sound
	var p_cam: Camera3D = _player.get_camera() if _player.has_method("get_camera") else null
	var cam_right: Vector3 = p_cam.global_transform.basis.x if p_cam else _player.global_transform.basis.x
	var flashlight_on := _player.has_method("is_lantern_on") and bool(_player.call("is_lantern_on"))
	var detect_r := 28.0 if flashlight_on else 15.0
	var p_tile := world_to_tile(p_pos)
	var max_threat := 0.0

	for m: Dictionary in _monsters:
		var node: Node3D = m["node"]
		var m_pos := node.global_position
		var dist := m_pos.distance_to(p_pos)
		m["groan_cd"] = float(m["groan_cd"]) - delta
		m["step_cd"] = float(m["step_cd"]) - delta
		m["stagger_t"] = maxf(0.0, float(m["stagger_t"]) - delta)

		var m_vis := dist < 54.0
		if node.visible != m_vis:
			node.visible = m_vis
		if dist > 64.0:
			continue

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
			elif dist < (7.0 if flashlight_on else 3.6):
				sees_player = true

		var pan := clampf(cam_right.dot((m_pos - p_pos).normalized()) if dist > 0.2 else 0.0, -1.0, 1.0)
		var was_chasing := bool(m["chasing"])
		m["chasing"] = sees_player
		if sees_player and not was_chasing and float(m["groan_cd"]) <= 1.8:
			m["groan_cd"] = 2.8
			AudioSfx.play_horror_monster(pan, clampf(1.1 - dist / 28.0, 0.4, 1.0))
			if dist < 24.0:
				scare_pulse.emit()
		elif float(m["groan_cd"]) <= 0.0:
			m["groan_cd"] = randf_range(3.2, 6.8) if sees_player else randf_range(4.5, 9.0)
			if dist < 38.0:
				AudioSfx.play_horror_monster(pan, clampf(1.0 - dist / 38.0, 0.25, 0.90))

		# Directional heavy monster footsteps audible up to 30m away!
		if float(m["step_cd"]) <= 0.0:
			m["step_cd"] = 0.29 if sees_player else 0.54
			if dist < 30.0 and float(m["stagger_t"]) <= 0.0:
				AudioSfx.play_horror_footstep(pan, clampf((1.0 - dist / 30.0) * (1.0 if sees_player else 0.65), 0.15, 1.0))

		if dist < 26.0:
			max_threat = maxf(max_threat, clampf(1.0 - dist / 26.0, 0.0, 1.0))

		if flashlight_on and dist < 11.5 and sees_player and p_cam:
			var to_m := (m_pos - p_pos).normalized()
			if (-p_cam.global_transform.basis.z).dot(to_m) > 0.72:
				m["stagger_t"] = maxf(float(m["stagger_t"]), 0.90)

		var spd := float(m["chase_speed"] if sees_player else m["speed"])
		if float(m["stagger_t"]) > 0.0:
			spd *= 0.25

		var tgt_pos: Vector3 = m["target_pos"]
		if sees_player:
			if cur_tile == p_tile:
				tgt_pos = Vector3(p_pos.x, get_floor_y_at(p_pos.x, p_pos.z), p_pos.z)
			else:
				var step_dir := Vector2i(signi(p_tile.x - cur_tile.x), 0)
				if step_dir == Vector2i.ZERO or not is_tile_open(cur_tile.x + step_dir.x, cur_tile.y):
					step_dir = Vector2i(0, signi(p_tile.y - cur_tile.y))
				if is_tile_open(cur_tile.x + step_dir.x, cur_tile.y + step_dir.y):
					tgt_pos = tile_to_world(cur_tile.x + step_dir.x, cur_tile.y + step_dir.y)
				elif dist < 6.0:
					tgt_pos = Vector3(p_pos.x, get_floor_y_at(p_pos.x, p_pos.z), p_pos.z)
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
			node.global_position.y = get_floor_y_at(node.global_position.x, node.global_position.z) + absf(sin(t_now * spd * 1.4 + float(m["phase"]))) * 0.08
			var desired_yaw := atan2(-dir_n.x, -dir_n.z)
			node.rotation.y = lerp_angle(node.rotation.y, desired_yaw, clampf(delta * 6.5, 0.0, 1.0))
			node.rotation.z = sin(t_now * spd * 1.4 + float(m["phase"])) * 0.08

		var can_jump_past := bool(m["crawler"]) and p_pos.y > get_floor_y_at(p_pos.x, p_pos.z) + 0.55
		if dist < 0.90 and float(m["stagger_t"]) <= 0.0 and not can_jump_past and _caught_cooldown <= 0.0 and p_pos.distance_to(get_entrance_pos()) > 7.0:
			_caught_cooldown = 2.0
			_player.global_position = get_entrance_pos()
			_player.velocity = Vector3.ZERO
			AudioSfx.play_horror_scare()
			player_caught.emit()
			return

	_chase_intensity = max_threat
	_heartbeat_cd = maxf(0.0, _heartbeat_cd - delta)
	if _chase_intensity > 0.06 and _heartbeat_cd <= 0.0:
		_heartbeat_cd = lerpf(1.05, 0.34, clampf(_chase_intensity, 0.0, 1.0))
		AudioSfx.play_horror_heartbeat(clampf(_chase_intensity, 0.25, 1.0))
