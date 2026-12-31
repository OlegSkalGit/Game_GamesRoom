class_name CasinoRoom
extends Node3D

signal slot_payout(chips_won: int, msg: String)
signal roulette_spin_finished(win_num: int)

const GamesMapOverlayScript := preload("res://scripts/ui/games_map_overlay.gd")

const EURO_WHEEL: Array[int] = [
	0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10,
	5, 24, 16, 33, 1, 20, 14, 31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26
]
const RED_NUMS: Array[int] = [1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36]

# 34 completely unique games organized strictly by theme across House of Games:
# Main Hall (7 Arcade/Shooters/Paddles), West Hall (5 Board Games), East Landing (1 Sports),
# Basement Card Club (4 Card Games), Basement Tiles & Puzzles Hall (7 Tripods),
# Basement Cellar (Sudoku & Code Lock), Retro Games Vault (Console Table), Mansard Attic (12 Tripods)
const PAINTING_SPECS: Array[Dictionary] = [
	# 1F Main Hall: Retro Arcade, Shooters & Ball-Paddle Sports
	{"id": "mario", "title": "Стрибун", "pos": Vector3(-5.2, 2.75, -8.68), "yaw": 0.0},
	{"id": "pacman", "title": "Ласун", "pos": Vector3(0.0, 2.75, -8.68), "yaw": 0.0},
	{"id": "bomberman", "title": "Підривник", "pos": Vector3(5.2, 2.75, -8.68), "yaw": 0.0},
	{"id": "arcade", "title": "Зореліт", "pos": Vector3(-8.68, 2.75, -5.2), "yaw": PI * 0.5},
	{"id": "tanks", "title": "Танчики", "pos": Vector3(-8.68, 2.75, 5.2), "yaw": PI * 0.5},
	{"id": "arkanoid", "title": "Цеглобій", "pos": Vector3(8.68, 2.75, -5.2), "yaw": -PI * 0.5},
	{"id": "pong", "title": "Теніс", "pos": Vector3(8.68, 2.75, 5.2), "yaw": -PI * 0.5},

	# 1F West Wing: Classic Board & Tabletop Strategy (X: -20 .. -9)
	{"id": "tictactoe", "title": "Хрестики", "pos": Vector3(-14.5, 2.75, -8.68), "yaw": 0.0},
	{"id": "chess", "title": "Шахи", "pos": Vector3(-19.68, 2.75, -5.0), "yaw": PI * 0.5},
	{"id": "checkers", "title": "Шашки", "pos": Vector3(-19.68, 2.75, 0.0), "yaw": PI * 0.5},
	{"id": "corners", "title": "Уголки", "pos": Vector3(-19.68, 2.75, 5.0), "yaw": PI * 0.5},
	{"id": "battleship", "title": "Армада", "pos": Vector3(-14.5, 2.75, 8.68), "yaw": PI},
	{"id": "connect4", "title": "Четвірка", "pos": Vector3(-9.32, 2.75, -5.4), "yaw": -PI * 0.5},
	{"id": "reversi", "title": "Реверсі", "pos": Vector3(-9.32, 2.75, 5.4), "yaw": -PI * 0.5},

	# 1F East Hall: Ball Sports & Vector Arcade (X: +9 .. +20)
	{"id": "soccer", "title": "Соккер", "pos": Vector3(11.9, 2.75, -8.68), "yaw": 0.0},
	{"id": "volleyball", "title": "Волейбол", "pos": Vector3(15.8, 2.75, -8.68), "yaw": 0.0},
	{"id": "billiards", "title": "Більярд", "pos": Vector3(9.32, 2.75, -5.4), "yaw": PI * 0.5},
	{"id": "airhockey", "title": "Аерохокей", "pos": Vector3(9.32, 2.75, 5.4), "yaw": PI * 0.5},
	{"id": "wolfeggs", "title": "Яйцелов", "pos": Vector3(11.9, 2.75, 8.68), "yaw": PI},
	{"id": "asteroids", "title": "Метеори", "pos": Vector3(15.8, 2.75, 8.68), "yaw": PI},

	# Basement Room 1: Card Club — all 4 Card Games (Y = -4.0, X: +5.2 .. +19.0)
	{"id": "durak", "title": "Дурак", "pos": Vector3(7.6, -1.95, -8.12), "yaw": 0.0},
	{"id": "blackjack", "title": "Блекджек", "pos": Vector3(10.8, -1.95, -8.12), "yaw": 0.0},
	{"id": "poker", "title": "Покер", "pos": Vector3(5.68, -1.95, -4.5), "yaw": PI * 0.5},
	{"id": "solitaire", "title": "Косинка", "pos": Vector3(8.6, -1.95, 8.12), "yaw": PI},

	# Basement Room 2: Tiles, Blocks & Color Puzzles on Tripods (X: -6.8 .. +5.2)
	{"id": "tetris", "title": "Блокопад", "pos": Vector3(-3.3, -2.28, -4.4), "yaw": PI * 0.35, "easel": true},
	{"id": "2048", "title": "2048", "pos": Vector3(-3.9, -2.28, 0.0), "yaw": PI * 0.50, "easel": true},
	{"id": "hexa", "title": "Гекса", "pos": Vector3(-3.3, -2.28, 4.4), "yaw": PI * 0.65, "easel": true},
	{"id": "match3", "title": "Самоцвіти", "pos": Vector3(2.2, -2.28, -5.2), "yaw": -PI * 0.30, "easel": true},
	{"id": "zuma", "title": "Сфери", "pos": Vector3(2.2, -2.28, 5.2), "yaw": -PI * 0.70, "easel": true},
	{"id": "puzzle", "title": "Пазли", "pos": Vector3(-0.6, -2.28, -6.5), "yaw": 0.0, "easel": true},
	{"id": "pipes", "title": "Потік", "pos": Vector3(-0.6, -2.28, 6.5), "yaw": PI, "easel": true},

	# Basement Room 3 (Cellar Logic: Sudoku & Code Lock)
	{"id": "sudoku", "title": "Судоку", "pos": Vector3(-10.1, -2.28, -6.1), "yaw": -0.35, "easel": true},
	{"id": "codelock", "title": "Кодозамок", "pos": Vector3(-13.4, -2.28, -6.1), "yaw": 0.25, "easel": true},

	# Mansard Gallery: Snakes & Flight (East), Grid Logic (Center), Memory & Word Games (West) (Floor Y=+6.80 -> Easel Y=+8.52)
	{"id": "snake", "title": "Змійка", "pos": Vector3(12.6, 8.52, -4.6), "yaw": -0.22, "easel": true},
	{"id": "python3d", "title": "Пітон", "pos": Vector3(12.6, 8.52, 4.6), "yaw": PI + 0.22, "easel": true},
	{"id": "flappy", "title": "Сокіл", "pos": Vector3(7.2, 8.52, -4.6), "yaw": 0.0, "easel": true},
	{"id": "sokoban", "title": "Комірник", "pos": Vector3(7.2, 8.52, 4.6), "yaw": PI, "easel": true},
	{"id": "fifteen", "title": "П'ятнашки", "pos": Vector3(1.8, 8.52, -4.6), "yaw": 0.0, "easel": true},
	{"id": "minesweeper", "title": "Сапер", "pos": Vector3(1.8, 8.52, 4.6), "yaw": PI, "easel": true},
	{"id": "memory", "title": "Меморі", "pos": Vector3(-3.6, 8.52, -4.6), "yaw": 0.0, "easel": true},
	{"id": "bullscows", "title": "Числокод", "pos": Vector3(-8.6, 8.52, -4.6), "yaw": 0.28, "easel": true},
	{"id": "balda", "title": "Балда", "pos": Vector3(-8.6, 8.52, 4.6), "yaw": PI - 0.28, "easel": true},
	{"id": "nonogram", "title": "Нонограми", "pos": Vector3(-3.6, 8.52, 4.6), "yaw": PI, "easel": true},
	{"id": "mahjong", "title": "Маджонг", "pos": Vector3(-15.5, 8.52, -5.2), "yaw": -0.25, "easel": true},
	{"id": "plumbing", "title": "Водопровід", "pos": Vector3(-15.5, 8.52, 5.2), "yaw": PI + 0.25, "easel": true}
]

var paintings: Array[Dictionary] = []
var _roulette_table: Node3D
var _roulette_wheel: Node3D
var _roulette_ball: MeshInstance3D
var _roulette_chips_root: Node3D
var _roulette_boost: float = 0.0
var _roulette_spinning: bool = false
var _roulette_spin_t: float = 0.0
var _roulette_spin_dur: float = 4.2
var _roulette_target_idx: int = 0
var _roulette_target_num: int = 0
var _roulette_last_tick_step: int = -1
var _roulette_last_tick_t: float = -1.0
var _slot_levers: Array[Node3D] = []
var _slot_pulls: Array[float] = [0.0, 0.0]
var _slot_states: Array[Dictionary] = []
var _disco_mode: bool = false
var _disco_lights: Array[OmniLight3D] = []
var _arch_shadow_lights: Array[OmniLight3D] = []
var _lab_stair_tunnel: Node3D
var _upper_shadows_allowed: bool = true
var _casino_probe: ReflectionProbe
var _casino_voxel_gi: VoxelGI
var _voxel_gi_baked: bool = false
var _occluders: Array[OccluderInstance3D] = []
var _preview_drawer_nodes: Array[Dictionary] = []
var _painting_lamps: Array[OmniLight3D] = []
var retro_console_node: Node3D
var _vault_door_left: Node3D
var _vault_door_right: Node3D
var _vault_door_led_mats: Array[StandardMaterial3D] = []
var _vault_door_lbl: Label3D
var _vault_door_prompt_shape: CollisionShape3D
var _vault_door_unlocked: bool = false
var _vault_door_open_t: float = 0.0
var _vault_played_cnt: int = 0
var _vault_req_cnt: int = 23
var _interior_lights_visible: bool = true
var _searchlights: Array[Dictionary] = []
var _searchlights_active: bool = false
var _preview_time: float = 0.0
var _frame_counter: int = 0
var _mat_cache: Dictionary = {}
var _lang_labels: Array[Dictionary] = []
var _board_views: Array[Dictionary] = []


func _ready() -> void:
	_build_structure()
	_build_west_wing()
	_build_east_wing_and_stairs()
	_build_basement_vault()
	_build_mansard()
	_build_casino_centerpiece()
	_build_casino_luxury_props()
	_build_games_map_stand()
	_build_chandeliers()
	_build_all_paintings()
	_build_roof_searchlights()
	_build_interior_reflection_probe()
	_batch_static_meshes()
	_build_interior_gi_and_decals()
	ConfigManager.graphics_changed.connect(_apply_lighting_quality)
	ConfigManager.language_changed.connect(_refresh_language)
	_apply_lighting_quality()


func _exit_tree() -> void:
	if ConfigManager.graphics_changed.is_connected(_apply_lighting_quality):
		ConfigManager.graphics_changed.disconnect(_apply_lighting_quality)
	if ConfigManager.language_changed.is_connected(_refresh_language):
		ConfigManager.language_changed.disconnect(_refresh_language)


func _reg_sign(lbl: Label3D, key: String) -> void:
	lbl.font = ConfigManager.get_ui_font()
	lbl.text = ConfigManager.t(key)
	_lang_labels.append({"lbl": lbl, "key": key})


func _refresh_language() -> void:
	for entry in _lang_labels:
		var lbl := entry["lbl"] as Label3D
		if lbl:
			lbl.text = ConfigManager.t(str(entry["key"]))
	for p in paintings:
		var title := ConfigManager.t("g_" + str(p["id"]), str(p["title"]))
		p["title"] = title
		var pl := p.get("plaque_lbl") as Label3D
		if pl:
			pl.text = title
	for bv in _board_views:
		var dr := bv["drawer"] as Control
		var vp := bv["vp"] as SubViewport
		if dr and vp:
			dr.queue_redraw()
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_refresh_vault_door_ui()


func _mat(col: Color, rough: float = 0.7, metal: float = 0.0, emission: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if emit_e > 0.0 or emission != Color.BLACK:
		m.emission_enabled = true
		m.emission = emission if emission != Color.BLACK else col
		m.emission_energy_multiplier = emit_e
	return m


func _pbr_mat(folder: String, tint: Color, uv_scale: Vector3 = Vector3(3.0, 3.0, 1.0), rough_override: float = -1.0, metal: float = 0.0, triplanar: bool = false, normal_scale: float = 0.85) -> StandardMaterial3D:
	var key := "%s_%s_%s_%s_%s_%s_%s" % [folder, tint, uv_scale, rough_override, metal, triplanar, normal_scale]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := PbrMat.make(folder, tint, uv_scale, rough_override, metal, triplanar, normal_scale)
	_mat_cache[key] = m
	return m


func _glass_pbr(folder: String, tint: Color, uv_scale: Vector3, rough: float, metal: float, clearcoat: float = 0.85, emit_c: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := _pbr_mat(folder, tint, uv_scale, rough, metal, false, 0.55)
	if tint.a < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if clearcoat > 0.0:
		m.clearcoat_enabled = true
		m.clearcoat = clearcoat
		m.clearcoat_roughness = 0.08
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit_c
		m.emission_energy_multiplier = emit_e
	return m


func _textile_mat(albedo_tex: Texture2D, tint: Color, uv_scale: Vector3, rough: float = 0.88, folder: String = "velvet_crimson") -> StandardMaterial3D:
	var key := "tex_%s_%s_%s_%s_%s" % [folder, tint, uv_scale, rough, albedo_tex.get_rid() if albedo_tex else 0]
	if _mat_cache.has(key):
		return _mat_cache[key] as StandardMaterial3D
	var m := PbrMat.make(folder, tint, uv_scale, rough, 0.0, false, 0.22)
	if albedo_tex:
		m.albedo_texture = albedo_tex
	m.roughness_texture = null
	m.metallic_texture = null
	m.roughness = 0.96
	m.metallic = 0.0
	_mat_cache[key] = m
	return m


func _make_woven_rug_texture() -> ImageTexture:
	var sz := 512
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var nx := float(x) / sz
			var ny := float(y) / sz
			var border := minf(minf(nx, 1.0 - nx), minf(ny, 1.0 - ny))
			var weave := sin(float(x) * 1.6) * sin(float(y) * 1.6) * 0.025
			var diamond := absf(fmod(nx * 24.0, 1.0) - 0.5) + absf(fmod(ny * 24.0, 1.0) - 0.5)
			var col := Color(0.48 + weave, 0.10, 0.12)
			if diamond < 0.22:
				col = Color(0.56 + weave, 0.14, 0.15)
			elif diamond > 0.68:
				col = col.darkened(0.14)
			if (border > 0.025 and border < 0.036) or (border > 0.055 and border < 0.068):
				col = Color(0.72, 0.56, 0.26)
			elif border > 0.036 and border < 0.055:
				col = Color(0.22, 0.05, 0.06)
			var dist := Vector2(nx - 0.5, ny - 0.5).length()
			if dist > 0.225 and dist < 0.236:
				col = Color(0.72, 0.56, 0.26)
			elif dist > 0.205 and dist <= 0.225:
				col = Color(0.12, 0.20, 0.14)
			elif dist <= 0.205:
				col = Color(0.14 + weave, 0.30, 0.20)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _add_box_body(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, with_collision: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)

	if with_collision:
		var sb := StaticBody3D.new()
		sb.position = pos
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.add_child(cs)
		parent.add_child(sb)
	return mi


func _add_occluder(sz: Vector3, pos: Vector3, parent: Node3D = self) -> void:
	var oi := OccluderInstance3D.new()
	var bo := BoxOccluder3D.new()
	bo.size = sz
	oi.occluder = bo
	oi.position = pos
	parent.add_child(oi)
	_occluders.append(oi)


func _build_arched_partition(x_pos: float, plaster_wall: Material, walnut_mat: Material, bronze_mat: Material) -> void:
	# Partition wall at x_pos spanning Z=-9..+9 with a grand 4.0m wide x 4.4m tall doorway at Z=-2..+2
	_add_box_body(self, Vector3(0.46, 6.2, 7.0), Vector3(x_pos, 3.1, -5.5), plaster_wall, true)
	_add_box_body(self, Vector3(0.46, 6.2, 7.0), Vector3(x_pos, 3.1, 5.5), plaster_wall, true)
	_add_box_body(self, Vector3(0.46, 1.8, 4.0), Vector3(x_pos, 5.3, 0.0), plaster_wall, true)
	_add_occluder(Vector3(0.28, 6.0, 6.8), Vector3(x_pos, 3.1, -5.5))
	_add_occluder(Vector3(0.28, 6.0, 6.8), Vector3(x_pos, 3.1, 5.5))
	_add_occluder(Vector3(0.28, 1.6, 3.8), Vector3(x_pos, 5.3, 0.0))
	# Arch door casing
	_add_box_body(self, Vector3(0.56, 4.4, 0.22), Vector3(x_pos, 2.2, -2.05), walnut_mat, false)
	_add_box_body(self, Vector3(0.56, 4.4, 0.22), Vector3(x_pos, 2.2, 2.05), walnut_mat, false)
	_add_box_body(self, Vector3(0.58, 0.22, 4.35), Vector3(x_pos, 4.42, 0.0), bronze_mat, false)


func _build_structure() -> void:
	var stone_mat := _pbr_mat("travertine", Color(0.92, 0.88, 0.82), Vector3(0.45, 0.45, 0.45), 0.90, 0.0, true, 0.90)
	var parquet_mat := _pbr_mat("herringbone_parquet", Color(0.84, 0.74, 0.64), Vector3(0.45, 0.45, 0.45), 0.64, 0.02, true, 0.28)
	parquet_mat.roughness_texture = null
	parquet_mat.metallic_texture = null
	parquet_mat.roughness = 0.62
	var plaster_wall := _pbr_mat("painted_plaster_wall", Color(0.22, 0.34, 0.26), Vector3(0.42, 0.42, 0.42), 0.98, 0.0, true, 0.28)
	plaster_wall.roughness_texture = null
	plaster_wall.roughness = 0.94
	var walnut_mat := _pbr_mat("american_walnut_veneer", Color(0.68, 0.52, 0.40), Vector3(0.55, 0.55, 0.55), 0.82, 0.04, true, 0.85)
	var dark_walnut := _pbr_mat("american_walnut_veneer", Color(0.42, 0.30, 0.22), Vector3(0.55, 0.55, 0.55), 0.88, 0.04, true, 0.85)
	var bronze_mat := _pbr_mat("bronze_brushed", Color(0.92, 0.84, 0.72), Vector3(2.0, 2.0, 1.0), 1.0, 0.92, false, 0.75)
	var velvet_drape := _textile_mat(null, Color(0.88, 0.82, 0.84), Vector3(2.5, 5.0, 1.0), 1.0, "velvet_crimson")
	var ceiling_mat := _pbr_mat("american_walnut_veneer", Color(0.44, 0.32, 0.23), Vector3(0.40, 0.40, 0.40), 0.92, 0.02, true, 0.85)
	var roof_ext := _pbr_mat("roof_slate", Color(0.82, 0.84, 0.88), Vector3(0.45, 0.45, 0.45), 0.95, 0.04, true, 1.0)
	var glass_mat := _glass_pbr("glass_pane", Color(0.80, 0.90, 0.96, 0.22), Vector3(2.0, 2.0, 1.0), 0.85, 0.12, 0.85)

	# Exterior travertine terrace slabs strictly OUTSIDE walls (zero overlaps, zero basement protrusion!)
	_add_box_body(self, Vector3(3.2, 0.8, 18.0), Vector3(-21.6, -0.4, 0.0), stone_mat, true)
	_add_box_body(self, Vector3(3.2, 0.8, 18.0), Vector3(21.6, -0.4, 0.0), stone_mat, true)
	_add_box_body(self, Vector3(46.4, 0.8, 2.8), Vector3(0.0, -0.4, -10.4), stone_mat, true)
	_add_box_body(self, Vector3(46.4, 0.8, 3.2), Vector3(0.0, -0.4, 10.6), stone_mat, true)

	# Continuous West Wing + Main Hall Parquet Floor (X: -20..+9, top Y=+0.06 matching East Wing seamlessly!)
	_add_box_body(self, Vector3(29.0, 0.14, 17.8), Vector3(-5.5, -0.01, 0.0), parquet_mat, true)
	_add_occluder(Vector3(28.6, 0.10, 17.4), Vector3(-5.5, -0.02, 0.0))

	# South terrace stone stairs
	for s in range(4):
		var sy := -0.15 - float(s) * 0.22
		var sz := 12.6 + float(s) * 0.75
		_add_box_body(self, Vector3(8.5, 0.24, 0.85), Vector3(0, sy, sz), stone_mat, true)

	# Main Hall woven Monte-Carlo broadloom rug + entrance runner
	var carpet_mat := _textile_mat(_make_woven_rug_texture(), Color(1.0, 1.0, 1.0), Vector3(1.0, 1.0, 1.0), 1.0, "carpet_rug")
	carpet_mat.uv1_scale = Vector3(1.0, 1.0, 1.0)
	var runner_mat := _textile_mat(null, Color(0.92, 0.84, 0.86), Vector3(3.0, 3.0, 1.0), 1.0, "velvet_crimson")
	_add_box_body(self, Vector3(12.6, 0.024, 12.6), Vector3(0, 0.072, 0), carpet_mat, false)
	_add_box_body(self, Vector3(3.0, 0.020, 2.4), Vector3(0, 0.070, 7.8), runner_mat, false)

	# North & South Perimeter Walls spanning entire 40m complex (X: -20 .. +20)
	_add_box_body(self, Vector3(40.6, 6.2, 0.5), Vector3(0.0, 3.1, -9.0), plaster_wall, true)
	_add_box_body(self, Vector3(17.2, 6.2, 0.5), Vector3(-11.6, 3.1, 9.0), plaster_wall, true)
	_add_box_body(self, Vector3(17.2, 6.2, 0.5), Vector3(11.6, 3.1, 9.0), plaster_wall, true)
	_add_box_body(self, Vector3(6.2, 1.8, 0.5), Vector3(0.0, 5.3, 9.0), plaster_wall, true)
	_add_box_body(self, Vector3(3.4, 3.2, 0.08), Vector3(-6.0, 2.7, 9.0), glass_mat, false)
	_add_box_body(self, Vector3(3.4, 3.2, 0.08), Vector3(6.0, 2.7, 9.0), glass_mat, false)

	# Inner arched partitions at X=-9 and X=+9 between Main Hall and Side Wings
	_build_arched_partition(-9.0, plaster_wall, walnut_mat, bronze_mat)
	_build_arched_partition(9.0, plaster_wall, walnut_mat, bronze_mat)

	# Outer West (X=-20) and East (X=+20) walls
	_add_box_body(self, Vector3(0.5, 6.2, 18.6), Vector3(-20.0, 3.1, 0.0), plaster_wall, true)
	_add_box_body(self, Vector3(0.5, 6.2, 18.6), Vector3(20.0, 3.1, 0.0), plaster_wall, true)

	# Occluders embedded INSIDE opaque perimeter & 1F walls (clear of central South entrance!)
	_add_occluder(Vector3(40.0, 6.0, 0.3), Vector3(0.0, 3.1, -9.0))
	_add_occluder(Vector3(17.0, 6.0, 0.3), Vector3(-11.6, 3.1, 9.0))
	_add_occluder(Vector3(17.0, 6.0, 0.3), Vector3(11.6, 3.1, 9.0))
	_add_occluder(Vector3(6.0, 1.6, 0.3), Vector3(0.0, 5.3, 9.0))
	_add_occluder(Vector3(0.3, 6.0, 18.0), Vector3(-20.0, 3.1, 0.0))
	_add_occluder(Vector3(0.3, 6.0, 18.0), Vector3(20.0, 3.1, 0.0))

	# Main Hall Walnut Wainscoting & Dado Rail (with doorway gaps)
	_add_box_body(self, Vector3(17.8, 1.08, 0.14), Vector3(0, 0.54, -8.72), dark_walnut, false)
	_add_box_body(self, Vector3(17.8, 0.09, 0.18), Vector3(0, 1.10, -8.71), bronze_mat, false)
	for side_x in [-8.72, 8.72]:
		_add_box_body(self, Vector3(0.14, 1.08, 6.6), Vector3(side_x, 0.54, -5.5), dark_walnut, false)
		_add_box_body(self, Vector3(0.14, 1.08, 6.6), Vector3(side_x, 0.54, 5.5), dark_walnut, false)
		_add_box_body(self, Vector3(0.18, 0.09, 6.6), Vector3(side_x, 1.10, -5.5), bronze_mat, false)
		_add_box_body(self, Vector3(0.18, 0.09, 6.6), Vector3(side_x, 1.10, 5.5), bronze_mat, false)

	# Fluted Walnut Pilasters & Warm Bronze Sconces in Main Hall
	var sconce_glass := _mat(Color(1.0, 0.88, 0.68), 0.35, 0.0, Color(1.0, 0.78, 0.48), 0.90)
	for off in [-2.6, 2.6]:
		_add_box_body(self, Vector3(0.36, 4.75, 0.14), Vector3(off, 3.45, -8.70), walnut_mat, false)
		_add_box_body(self, Vector3(0.44, 0.14, 0.18), Vector3(off, 5.75, -8.68), bronze_mat, false)
		_add_box_body(self, Vector3(0.10, 0.24, 0.08), Vector3(off, 3.10, -8.56), sconce_glass, false)
		for wx in [-8.70, 8.70]:
			var s_sign := 1.0 if wx < 0.0 else -1.0
			_add_box_body(self, Vector3(0.14, 4.75, 0.36), Vector3(wx, 3.45, off), walnut_mat, false)
			_add_box_body(self, Vector3(0.18, 0.14, 0.44), Vector3(wx, 5.75, off), bronze_mat, false)
			_add_box_body(self, Vector3(0.08, 0.24, 0.10), Vector3(wx + s_sign * 0.14, 3.10, off), sconce_glass, false)

	# Burgundy velvet drapes flanking South entrance
	for dx in [-3.1, 3.1]:
		_add_box_body(self, Vector3(0.55, 4.4, 0.22), Vector3(dx, 2.25, 8.65), velvet_drape, false)
		_add_box_body(self, Vector3(0.62, 0.08, 0.26), Vector3(dx, 1.45, 8.65), bronze_mat, false)

	# Exterior Entrance Columns & Marquee
	for cx in [-3.4, 3.4]:
		var col_mesh := CylinderMesh.new(); col_mesh.top_radius = 0.28; col_mesh.bottom_radius = 0.32; col_mesh.height = 5.6; col_mesh.radial_segments = 18; col_mesh.rings = 1
		var cmi := MeshInstance3D.new(); cmi.mesh = col_mesh; cmi.material_override = stone_mat; cmi.position = Vector3(cx, 2.8, 10.6)
		add_child(cmi)
		_add_box_body(self, Vector3(0.75, 0.30, 0.75), Vector3(cx, 5.65, 10.6), bronze_mat, false)
		_add_box_body(self, Vector3(0.80, 0.30, 0.80), Vector3(cx, 0.15, 10.6), bronze_mat, true)

	var marquee_glow := _mat(Color(0.95, 0.78, 0.36), 0.25, 0.7, Color(0.96, 0.74, 0.28), 1.35)
	_add_box_body(self, Vector3(6.8, 1.05, 0.35), Vector3(0.0, 5.45, 9.45), dark_walnut, false)
	_add_box_body(self, Vector3(6.95, 0.10, 0.42), Vector3(0.0, 5.98, 9.45), marquee_glow, false)
	_add_box_body(self, Vector3(6.95, 0.10, 0.42), Vector3(0.0, 4.92, 9.45), marquee_glow, false)
	var sign_lbl := Label3D.new()
	_reg_sign(sign_lbl, "sign_marquee")
	sign_lbl.position = Vector3(0.0, 5.45, 9.66)
	sign_lbl.pixel_size = 0.0085
	sign_lbl.font_size = 56
	sign_lbl.modulate = Color(1.0, 0.88, 0.48)
	add_child(sign_lbl)

	# CEILING & MANSARD FLOOR DECK WITHOUT Z-FIGHTING (cutout ONLY for East Mansard stairs X:17.3..19.8, Z:-7.8..+1.0):
	_add_box_body(self, Vector3(37.3, 0.16, 17.6), Vector3(-1.35, 6.22, 0.0), ceiling_mat, false)
	_add_box_body(self, Vector3(2.5, 0.16, 7.8), Vector3(18.55, 6.22, 4.9), ceiling_mat, false)
	_add_box_body(self, Vector3(2.5, 0.16, 1.0), Vector3(18.55, 6.22, -8.3), ceiling_mat, false)

	_add_box_body(self, Vector3(38.0, 0.42, 19.6), Vector3(-1.7, 6.59, 0.0), roof_ext, true)
	_add_box_body(self, Vector3(3.4, 0.42, 8.8), Vector3(19.0, 6.59, 5.4), roof_ext, true)
	_add_box_body(self, Vector3(3.4, 0.42, 2.0), Vector3(19.0, 6.59, -8.8), roof_ext, true)
	_add_occluder(Vector3(37.6, 0.24, 19.2), Vector3(-1.7, 6.59, 0.0))
	_add_occluder(Vector3(3.0, 0.24, 8.4), Vector3(19.0, 6.59, 5.4))
	_add_occluder(Vector3(3.0, 0.24, 1.8), Vector3(19.0, 6.59, -8.8))

	# Perimeter bronze fascia ONLY along 4 outer edges
	_add_box_body(self, Vector3(41.8, 0.24, 0.30), Vector3(0, 6.32, 9.75), bronze_mat, false)
	_add_box_body(self, Vector3(41.8, 0.24, 0.30), Vector3(0, 6.32, -9.75), bronze_mat, false)
	_add_box_body(self, Vector3(0.30, 0.24, 19.8), Vector3(-20.75, 6.32, 0), bronze_mat, false)
	_add_box_body(self, Vector3(0.30, 0.24, 19.8), Vector3(20.75, 6.32, 0), bronze_mat, false)

	# Exposed Coffered Walnut Ceiling Beams protruding cleanly below 6.14 (skipping Mansard stair cutout!)
	for beam_x in [-14.5, -5.5, 0.0, 5.5, 14.5]:
		_add_box_body(self, Vector3(0.32, 0.23, 17.6), Vector3(beam_x, 6.045, 0), dark_walnut, false)
	for beam_z in [-5.5, 0.0, 5.5]:
		var max_bx := 17.25 if beam_z < 1.0 else 19.8
		var span_x := max_bx + 19.8
		_add_box_body(self, Vector3(span_x, 0.23, 0.32), Vector3(-19.8 + span_x * 0.5, 6.045, beam_z), dark_walnut, false)


func _build_west_wing() -> void:
	var parquet_mat := _pbr_mat("herringbone_parquet", Color(0.84, 0.74, 0.64), Vector3(0.45, 0.45, 0.45), 0.78, 0.04, true, 0.85)
	var walnut_mat := _pbr_mat("american_walnut_veneer", Color(0.64, 0.48, 0.36), Vector3(1.6, 1.6, 1.0), 0.82)
	var dark_walnut := _pbr_mat("american_walnut_veneer", Color(0.42, 0.30, 0.22), Vector3(0.55, 0.55, 0.55), 0.88, 0.04, true, 0.85)
	var leather_mat := _pbr_mat("leather_fine", Color(0.52, 0.26, 0.20), Vector3(2.0, 2.0, 1.0), 0.82)
	var bronze_mat := _pbr_mat("bronze_brushed", Color(0.92, 0.84, 0.72), Vector3(2.0, 2.0, 1.0), 1.0, 0.92, false, 0.75)
	var runner_mat := _textile_mat(null, Color(0.88, 0.82, 0.84), Vector3(3.0, 5.0, 1.0), 1.0, "velvet_crimson")

	# West Wing runner & wainscoting (floor already spans X:-20..+9 flush at Y=+0.06!)
	_add_box_body(self, Vector3(7.2, 0.022, 4.4), Vector3(-13.8, 0.072, 0), runner_mat, false)

	# Wainscoting along N/W/S West Wing walls
	_add_box_body(self, Vector3(10.6, 1.08, 0.14), Vector3(-14.5, 0.54, -8.72), dark_walnut, false)
	_add_box_body(self, Vector3(10.6, 1.08, 0.14), Vector3(-14.5, 0.54, 8.72), dark_walnut, false)
	_add_box_body(self, Vector3(0.14, 1.08, 17.6), Vector3(-19.72, 0.54, 0), dark_walnut, false)
	_add_box_body(self, Vector3(10.6, 0.09, 0.18), Vector3(-14.5, 1.10, -8.71), bronze_mat, false)
	_add_box_body(self, Vector3(10.6, 0.09, 0.18), Vector3(-14.5, 1.10, 8.71), bronze_mat, false)
	_add_box_body(self, Vector3(0.18, 0.09, 17.6), Vector3(-19.71, 1.10, 0), bronze_mat, false)

	# Wing sign above arch
	var lbl := Label3D.new()
	_reg_sign(lbl, "sign_west")
	lbl.position = Vector3(-12.5, 4.55, 0.0)
	lbl.rotation.y = PI * 0.5
	lbl.pixel_size = 0.0055
	lbl.font_size = 42
	lbl.modulate = Color(0.95, 0.84, 0.45)
	add_child(lbl)

	# Central Lounge Chess Table + 2 Leather Armchairs
	var tbl := Node3D.new()
	tbl.position = Vector3(-14.6, 0.0, 0.0)
	add_child(tbl)
	_add_box_body(tbl, Vector3(0.28, 0.72, 0.28), Vector3(0, 0.36, 0), dark_walnut, true)
	_add_box_body(tbl, Vector3(1.15, 0.07, 1.15), Vector3(0, 0.75, 0), walnut_mat, true)
	var board_mat := _pbr_mat("chessboard_inlay", Color.WHITE, Vector3(1.0, 1.0, 1.0), 0.75, 0.02)
	_add_box_body(tbl, Vector3(0.68, 0.025, 0.68), Vector3(0, 0.795, 0), board_mat, false)
	for side_z in [-1.05, 1.05]:
		_add_box_body(tbl, Vector3(0.65, 0.44, 0.58), Vector3(0, 0.22, side_z), leather_mat, true)
		_add_box_body(tbl, Vector3(0.65, 0.48, 0.12), Vector3(0, 0.66, side_z + (0.24 if side_z > 0 else -0.24)), leather_mat, true)

	var l_west := OmniLight3D.new()
	l_west.position = Vector3(-14.5, 4.8, 0.0)
	l_west.light_color = Color(1.0, 0.90, 0.72)
	l_west.light_energy = 4.2
	l_west.omni_range = 21.0
	l_west.omni_attenuation = 1.15
	l_west.shadow_bias = 0.045
	l_west.shadow_blur = 1.5
	add_child(l_west)


func _build_east_wing_and_stairs() -> void:
	var parquet_mat := _pbr_mat("herringbone_parquet", Color(0.84, 0.74, 0.64), Vector3(0.45, 0.45, 0.45), 0.78, 0.04, true, 0.85)
	var stone_mat := _pbr_mat("travertine", Color(0.92, 0.88, 0.82), Vector3(0.50, 0.50, 0.50), 0.88, 0.0, true, 0.90)
	var dark_walnut := _pbr_mat("american_walnut_veneer", Color(0.42, 0.30, 0.22), Vector3(0.55, 0.55, 0.55), 0.88, 0.04, true, 0.85)
	var bronze_mat := _pbr_mat("bronze_brushed", Color(0.92, 0.84, 0.72), Vector3(2.0, 2.0, 1.0), 1.0, 0.92, false, 0.75)
	var runner_mat := _textile_mat(null, Color(0.88, 0.82, 0.84), Vector3(2.5, 6.0, 1.0), 1.0, "velvet_crimson")

	# East Wing floor tiles (top Y=+0.06 matching Main Hall flush, ZERO overlap!) surrounding stairwell X:[11.6..17.4], Z:[-2.2..+6.4]
	_add_box_body(self, Vector3(2.6, 0.14, 17.8), Vector3(10.3, -0.01, 0.0), parquet_mat, true)
	_add_box_body(self, Vector3(5.8, 0.14, 6.7), Vector3(14.5, -0.01, -5.55), parquet_mat, true)
	_add_box_body(self, Vector3(2.6, 0.14, 17.8), Vector3(18.7, -0.01, 0.0), parquet_mat, true)
	_add_box_body(self, Vector3(5.8, 0.14, 2.5), Vector3(14.5, -0.01, 7.65), parquet_mat, true)

	# Clean dark walnut stairwell fascia lining the vertical gap Y=[-0.40 .. +0.06]
	_add_box_body(self, Vector3(0.08, 0.46, 8.6), Vector3(11.64, -0.17, 2.1), dark_walnut, false)
	_add_box_body(self, Vector3(0.08, 0.46, 8.6), Vector3(17.36, -0.17, 2.1), dark_walnut, false)
	_add_box_body(self, Vector3(5.8, 0.46, 0.08), Vector3(14.5, -0.17, -2.16), dark_walnut, false)
	_add_box_body(self, Vector3(5.8, 0.46, 0.08), Vector3(14.5, -0.17, 6.36), dark_walnut, false)

	# Wainscoting on East Wing N/E/S walls
	_add_box_body(self, Vector3(10.6, 1.08, 0.14), Vector3(14.5, 0.54, -8.72), dark_walnut, false)
	_add_box_body(self, Vector3(10.6, 1.08, 0.14), Vector3(14.5, 0.54, 8.72), dark_walnut, false)
	_add_box_body(self, Vector3(0.14, 1.08, 17.6), Vector3(19.72, 0.54, 0), dark_walnut, false)
	_add_box_body(self, Vector3(10.6, 0.09, 0.18), Vector3(14.5, 1.10, -8.71), bronze_mat, false)
	_add_box_body(self, Vector3(0.18, 0.09, 17.6), Vector3(19.71, 1.10, 0), bronze_mat, false)

	# Staircase Sign
	var lbl := Label3D.new()
	_reg_sign(lbl, "sign_stairs")
	lbl.position = Vector3(14.5, 3.85, -2.1)
	lbl.pixel_size = 0.0052
	lbl.font_size = 38
	lbl.modulate = Color(1.0, 0.85, 0.42)
	add_child(lbl)

	# Guard Railings around East, West & South stairwell edges
	for rx in [11.65, 17.35]:
		_add_box_body(self, Vector3(0.10, 0.95, 8.6), Vector3(rx, 0.48, 2.1), bronze_mat, true)
	_add_box_body(self, Vector3(5.8, 0.95, 0.10), Vector3(14.5, 0.48, 6.45), bronze_mat, true)

	# 16 Grand Marble Stairs descending smoothly from Z=-2.2 (Y=0.0) to Z=+5.8 (Y=-4.0)
	var step_count := 16
	var run_len := 8.0 / float(step_count)
	var drop_h := 4.0 / float(step_count)
	for i in range(step_count):
		var sy := -float(i + 1) * drop_h + drop_h * 0.5
		var sz := -2.2 + (float(i) + 0.5) * run_len
		_add_box_body(self, Vector3(5.2, drop_h + 0.18, run_len + 0.04), Vector3(14.5, sy - 0.08, sz), stone_mat, false)
		_add_box_body(self, Vector3(3.4, 0.02, run_len + 0.05), Vector3(14.5, sy + drop_h * 0.5 + 0.01, sz), runner_mat, false)
		_add_box_body(self, Vector3(5.22, 0.025, 0.04), Vector3(14.5, sy + drop_h * 0.5 + 0.015, sz - run_len * 0.48), bronze_mat, false)

	# Smooth collision ramp ending 0.42m before top landing + horizontal bridge over slab edge (zero capsule snag!)
	_add_stair_ramp_collider("StairRampCollider", 14.5, 5.4, Vector2(-2.24, 0.064), Vector2(5.85, -4.00))

	var l_east := OmniLight3D.new()
	l_east.position = Vector3(14.5, 4.8, -3.5)
	l_east.light_color = Color(1.0, 0.90, 0.72)
	l_east.light_energy = 3.85
	l_east.omni_range = 20.0
	l_east.omni_attenuation = 1.15
	l_east.shadow_bias = 0.045
	l_east.shadow_blur = 1.5
	add_child(l_east)


func get_lab_stair_tunnel() -> Node3D:
	return _lab_stair_tunnel


func _add_stair_ramp_collider(node_name: String, x_pos: float, width: float, p_a: Vector2, p_b: Vector2) -> void:
	_add_stair_ramp_collider_on(self, node_name, x_pos, width, p_a, p_b)


func _add_stair_ramp_collider_on(parent: Node3D, node_name: String, x_pos: float, width: float, p_a: Vector2, p_b: Vector2) -> void:
	# p_a / p_b are Vector2(z, top_surface_y); places ramp reaching hi.y 0.42m early + flat landing bridge across slab edge
	var hi := p_a if p_a.y >= p_b.y else p_b
	var lo := p_b if p_a.y >= p_b.y else p_a
	var dir_to_lo := signf(lo.x - hi.x)
	var bridge_z := hi.x + dir_to_lo * 0.42
	var dz := lo.x - bridge_z
	var dy := hi.y - lo.y
	var seg_len := sqrt(dz * dz + dy * dy)
	var thickness := 0.24
	var rot_x := atan2(dy, dz) if dz >= 0.0 else -atan2(dy, -dz)
	var normal := Vector3(0.0, cos(rot_x), sin(rot_x))
	var mid := Vector3(x_pos, (hi.y + lo.y) * 0.5, (bridge_z + lo.x) * 0.5)

	var sb := StaticBody3D.new()
	sb.name = node_name
	sb.position = mid - normal * (thickness * 0.5)
	sb.rotation.x = rot_x
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, thickness, seg_len)
	cs.shape = box
	sb.add_child(cs)
	parent.add_child(sb)

	# Flat collider bridge covering the 90-deg floor lip cleanly across hi.x..bridge_z
	var br_len := 0.56
	var br_sb := StaticBody3D.new()
	br_sb.name = node_name + "_Bridge"
	br_sb.position = Vector3(x_pos, hi.y - 0.08, (hi.x + bridge_z) * 0.5 - dir_to_lo * 0.05)
	var br_cs := CollisionShape3D.new()
	var br_box := BoxShape3D.new()
	br_box.size = Vector3(width, 0.16, br_len)
	br_cs.shape = br_box
	br_sb.add_child(br_cs)
	parent.add_child(br_sb)


func _build_labyrinth_stair_entrance(bronze_mat: Material, _stone_floor: Material) -> void:
	# Carved underground stone stairwell directly underneath East Wing stairs (X:12.5..16.5, Z:-2.2 -> -27.0)
	var damp_stone := _pbr_mat("concrete_clean", Color(0.34, 0.35, 0.38), Vector3(0.65, 0.65, 0.65), 0.86, 0.06, true, 0.95)
	var step_tread := _pbr_mat("concrete_clean", Color(0.48, 0.49, 0.52), Vector3(0.65, 0.65, 0.65), 0.82, 0.06, true, 0.95)
	var iron_mat := _pbr_mat("iron_wrought", Color(0.62, 0.62, 0.64), Vector3(2.0, 2.0, 1.0), 0.95, 0.88, false, 0.90)
	var crimson_glow := _mat(Color(0.95, 0.20, 0.14), 0.35, 0.1, Color(0.95, 0.18, 0.12), 2.2)
	var sconce_glow := _mat(Color(1.0, 0.62, 0.28), 0.35, 0.0, Color(1.0, 0.55, 0.20), 2.4)

	# Pit Rim Fascia lining basement floor cutout (Y = -4.00 .. -4.42) so slab edges never expose raw gaps
	_add_box_body(self, Vector3(0.14, 0.44, 5.2), Vector3(12.52, -4.21, -4.8), damp_stone, false)
	_add_box_body(self, Vector3(0.14, 0.44, 5.2), Vector3(16.48, -4.21, -4.8), damp_stone, false)
	_add_box_body(self, Vector3(4.1, 0.44, 0.14), Vector3(14.5, -4.21, -7.38), damp_stone, false)
	_add_box_body(self, Vector3(4.1, 0.12, 0.14), Vector3(14.5, -4.05, -2.22), damp_stone, false)

	# Open Wrought-Iron & Bronze Balustrades (left, right & North back rim) leaving clear view down the steps!
	for rx: float in [12.55, 16.45]:
		_add_box_body(self, Vector3(0.16, 0.14, 5.2), Vector3(rx, -3.93, -4.8), damp_stone, true)
		_add_box_body(self, Vector3(0.10, 0.07, 5.2), Vector3(rx, -3.02, -4.8), bronze_mat, true)
		_add_box_body(self, Vector3(0.06, 0.04, 5.2), Vector3(rx, -3.48, -4.8), iron_mat, false)
		for pz_i in range(4):
			var post_z := -2.2 - float(pz_i) * 1.72
			var p_h := 2.65 if pz_i == 0 else 1.02
			var p_y := (-4.0 + p_h * 0.5)
			_add_box_body(self, Vector3(0.22 if pz_i == 0 else 0.09, p_h, 0.22 if pz_i == 0 else 0.09), Vector3(rx, p_y, post_z), iron_mat, pz_i == 0)
		for bal_z in [-2.85, -3.50, -4.55, -5.20, -6.25, -6.90]:
			_add_box_body(self, Vector3(0.04, 0.90, 0.04), Vector3(rx, -3.48, bal_z), iron_mat, false)

	# North Back Safety Balustrade closing Z = -7.36 edge near Card Club paintings
	_add_box_body(self, Vector3(4.0, 0.14, 0.16), Vector3(14.5, -3.93, -7.36), damp_stone, true)
	_add_box_body(self, Vector3(4.0, 0.07, 0.10), Vector3(14.5, -3.02, -7.36), bronze_mat, true)
	_add_box_body(self, Vector3(4.0, 0.04, 0.06), Vector3(14.5, -3.48, -7.36), iron_mat, false)
	for bx in [13.2, 13.85, 14.5, 15.15, 15.8]:
		_add_box_body(self, Vector3(0.04, 0.90, 0.04), Vector3(bx, -3.48, -7.36), iron_mat, false)

	# Imposing Catacomb Entrance Archway at Z = -2.2 with eye-level warning plaque & sleek twin lanterns
	_add_box_body(self, Vector3(4.24, 0.28, 0.30), Vector3(14.5, -1.46, -2.2), iron_mat, false)
	_add_box_body(self, Vector3(3.60, 0.42, 0.10), Vector3(14.5, -1.78, -2.14), iron_mat, false)
	_add_box_body(self, Vector3(3.68, 0.05, 0.12), Vector3(14.5, -1.57, -2.14), bronze_mat, false)
	_add_box_body(self, Vector3(3.68, 0.05, 0.12), Vector3(14.5, -1.99, -2.14), bronze_mat, false)

	var sign_lbl := Label3D.new()
	_reg_sign(sign_lbl, "lab_sign_entrance")
	sign_lbl.position = Vector3(14.5, -1.78, -2.06)
	sign_lbl.pixel_size = 0.0038
	sign_lbl.font_size = 30
	sign_lbl.modulate = Color(1.0, 0.34, 0.24)
	add_child(sign_lbl)

	# Sleek iron threshold bar & caged crimson wall lanterns on entrance pillars
	_add_box_body(self, Vector3(3.84, 0.02, 0.16), Vector3(14.5, -3.99, -2.18), iron_mat, false)
	for rx: float in [12.55, 16.45]:
		_add_box_body(self, Vector3(0.32, 0.12, 0.32), Vector3(rx, -1.34, -2.2), bronze_mat, false)
		_add_box_body(self, Vector3(0.18, 0.04, 0.18), Vector3(rx, -2.18, -2.03), iron_mat, false)
		_add_box_body(self, Vector3(0.18, 0.04, 0.18), Vector3(rx, -2.42, -2.03), iron_mat, false)
		_add_box_body(self, Vector3(0.11, 0.18, 0.11), Vector3(rx, -2.30, -2.03), crimson_glow, false)
	var arch_l := OmniLight3D.new()
	arch_l.position = Vector3(14.5, -2.15, -1.85)
	arch_l.light_color = Color(0.98, 0.42, 0.24)
	arch_l.light_energy = 2.2
	arch_l.omni_range = 11.5
	arch_l.shadow_enabled = false
	add_child(arch_l)

	var tunnel_parent: Node = get_parent() if get_parent() != null else self
	_lab_stair_tunnel = Node3D.new()
	_lab_stair_tunnel.name = "LabStairTunnel"
	if tunnel_parent != self:
		_lab_stair_tunnel.position = position
	tunnel_parent.add_child(_lab_stair_tunnel)
	var tp_root: Node3D = _lab_stair_tunnel

	# Tunnel mouth archway frame at Z = -7.4 under North basement rim
	_add_box_body(tp_root, Vector3(4.16, 0.34, 0.34), Vector3(14.5, -4.38, -7.36), damp_stone, true)
	_add_box_body(tp_root, Vector3(4.16, 0.06, 0.38), Vector3(14.5, -4.55, -7.36), iron_mat, false)

	# 32 wet granite steps from local (Y=-4.0, Z=-2.2) down to (Y=-20.05, Z=-24.2) + flat entry landing
	var step_count := 32
	var run_z := 22.0 / float(step_count)
	var drop_y := 16.05 / float(step_count)
	for i in range(step_count):
		var sy := -4.0 - (float(i) + 0.5) * drop_y
		var sz := -2.2 - (float(i) + 0.5) * run_z
		_add_box_body(tp_root, Vector3(3.84, drop_y + 0.22, run_z + 0.08), Vector3(14.5, sy - 0.10, sz), damp_stone, false)
		_add_box_body(tp_root, Vector3(3.64, 0.03, run_z + 0.04), Vector3(14.5, sy + drop_y * 0.5 - 0.01, sz), step_tread, false)
		_add_box_body(tp_root, Vector3(3.66, 0.03, 0.05), Vector3(14.5, sy + drop_y * 0.5 + 0.008, sz + run_z * 0.45), bronze_mat if i < 12 else iron_mat, false)

	_add_box_body(tp_root, Vector3(4.2, 0.40, 4.2), Vector3(14.5, -20.29, -26.1), damp_stone, true)
	_add_stair_ramp_collider_on(tp_root, "LabEntranceRamp", 14.5, 3.8, Vector2(-2.22, -4.00), Vector2(-24.20, -20.05))

	# Enclosing stone tunnel walls & vault roof starting cleanly below basement floor (Y<-4.0) + airtight bottom junction
	_add_box_body(tp_root, Vector3(0.32, 16.8, 25.2), Vector3(12.44, -12.42, -14.7), damp_stone, true)
	_add_box_body(tp_root, Vector3(0.32, 16.8, 25.2), Vector3(16.56, -12.42, -14.7), damp_stone, true)
	# Airtight jamb columns, ceiling cap & stone doorway lintel bridging 4.12m tunnel cleanly into 6m wide BasementLabyrinth entrance at Z = -27.0
	_add_box_body(tp_root, Vector3(1.15, 4.6, 0.42), Vector3(12.02, -17.85, -27.02), damp_stone, true)
	_add_box_body(tp_root, Vector3(1.15, 4.6, 0.42), Vector3(16.98, -17.85, -27.02), damp_stone, true)
	_add_box_body(tp_root, Vector3(6.2, 0.40, 2.32), Vector3(14.5, -15.48, -25.86), damp_stone, true)
	_add_box_body(tp_root, Vector3(6.2, 0.48, 0.60), Vector3(14.5, -15.80, -27.02), damp_stone, true)

	var roof_p0 := Vector2(-7.36, -4.34)
	var roof_p1 := Vector2(-25.2, -15.70)
	var r_dz := roof_p1.x - roof_p0.x
	var r_dy := roof_p0.y - roof_p1.y
	var r_len := sqrt(r_dz * r_dz + r_dy * r_dy)
	var r_rot_x := -atan2(r_dy, -r_dz)
	var r_normal := Vector3(0.0, cos(r_rot_x), sin(r_rot_x))
	var r_mid := Vector3(14.5, (roof_p0.y + roof_p1.y) * 0.5, (roof_p0.x + roof_p1.x) * 0.5) + r_normal * 0.18
	var roof_node := StaticBody3D.new()
	roof_node.name = "LabTunnelRoof"
	roof_node.position = r_mid
	roof_node.rotation.x = r_rot_x
	var roof_cs := CollisionShape3D.new()
	var roof_box := BoxShape3D.new()
	roof_box.size = Vector3(4.4, 0.36, r_len)
	roof_cs.shape = roof_box
	roof_node.add_child(roof_cs)
	var roof_mi := MeshInstance3D.new()
	var roof_bm := BoxMesh.new()
	roof_bm.size = Vector3(4.4, 0.36, r_len)
	roof_mi.mesh = roof_bm
	roof_mi.material_override = damp_stone
	roof_node.add_child(roof_mi)
	tp_root.add_child(roof_node)

	# Atmospheric wall sconces descending down the catacomb stairway (4 lights keep OpenGL <= 8 per mesh)
	for s_i in [3, 11, 20, 29]:
		var sy_s := -4.0 - float(s_i) * drop_y + 2.15
		var sz_s := -2.2 - float(s_i) * run_z
		var side_x := 12.66 if (s_i % 2 == 1) else 16.34
		_add_box_body(tp_root, Vector3(0.14, 0.24, 0.14), Vector3(side_x, sy_s, sz_s), sconce_glow, false)
		var sl := OmniLight3D.new()
		sl.position = Vector3(14.5, sy_s + 0.15, sz_s)
		sl.light_color = Color(0.98, 0.50, 0.26) if s_i < 20 else Color(0.94, 0.28, 0.22)
		sl.light_energy = 2.0 if s_i < 15 else 1.75
		sl.omni_range = 12.5
		sl.shadow_enabled = false
		sl.distance_fade_enabled = true
		sl.distance_fade_begin = 22.0
		sl.distance_fade_length = 8.0
		tp_root.add_child(sl)


func _build_basement_vault() -> void:
	# Expanded 4-Room Underground Complex (Y = -4.0 .. -0.35, X: -19.5 .. +19.0, Z: -8.5 .. +8.5):
	# 1) East Card Club (X:+5.2..+19.0)  2) Central Exhibition Hall with Tripods (X:-6.8..+5.2)
	# 3) NW Wine Cellar (X:-19.5..-6.8, Z:-8.5..0)  4) SW Secret Bank Vault (X:-19.5..-6.8, Z:0..+8.5)
	var stone_floor := _pbr_mat("marble_01", Color(0.42, 0.40, 0.38), Vector3(0.45, 0.45, 0.45), 0.68, 0.05, true, 0.85)
	var gallery_floor := _pbr_mat("marble_01", Color(0.56, 0.52, 0.46), Vector3(0.45, 0.45, 0.45), 0.62, 0.04, true, 0.35)
	var vault_floor := _pbr_mat("marble_01", Color(0.24, 0.28, 0.32), Vector3(0.50, 0.50, 0.50), 0.60, 0.20, true, 0.85)
	var plaster_dark := _pbr_mat("painted_plaster_wall", Color(0.28, 0.16, 0.14), Vector3(0.42, 0.42, 0.42), 0.98, 0.0, true, 0.85)
	var gallery_wall := _pbr_mat("painted_plaster_wall", Color(0.22, 0.28, 0.34), Vector3(0.42, 0.42, 0.42), 0.94, 0.0, true, 0.85)
	var cellar_stone := _pbr_mat("travertine", Color(0.44, 0.38, 0.32), Vector3(0.50, 0.50, 0.50), 0.96, 0.0, true, 0.95)
	var vault_steel := _pbr_mat("steel_brushed", Color(0.78, 0.82, 0.86), Vector3(1.6, 1.6, 1.0), 0.85, 0.92)
	var gold_mat := _pbr_mat("gold_polished", Color(1.0, 0.92, 0.76), Vector3(2.0, 2.0, 1.0), 0.75, 0.96)
	gold_mat.emission_enabled = true; gold_mat.emission = Color(0.85, 0.65, 0.16); gold_mat.emission_energy_multiplier = 0.12
	var dark_walnut := _pbr_mat("american_walnut_veneer", Color(0.40, 0.27, 0.19), Vector3(0.50, 0.50, 0.50), 0.86, 0.04, true, 0.85)
	var oak_mat := _pbr_mat("oak_wood", Color(0.78, 0.68, 0.58), Vector3(1.6, 1.6, 1.0), 0.88)
	var bronze_mat := _pbr_mat("bronze_brushed", Color(0.92, 0.84, 0.72), Vector3(2.0, 2.0, 1.0), 1.0, 0.92, false, 0.75)
	var baize_mat := _textile_mat(null, Color(0.94, 0.98, 0.94), Vector3(4.0, 4.0, 1.0), 1.0, "casino_baize_felt")
	var leather_mat := _pbr_mat("leather_fine", Color(0.50, 0.24, 0.19), Vector3(2.0, 2.0, 1.0), 0.82)
	var runner_mat := _textile_mat(null, Color(0.88, 0.82, 0.84), Vector3(4.0, 4.0, 1.0), 1.0, "velvet_crimson")

	# Full Continuous Basement Floor & Non-Overlapping Ceiling (cutout strictly for East Wing stairwell + Under-Stairs Labyrinth Shaft!)
	_add_box_body(self, Vector3(32.35, 0.4, 17.6), Vector3(-3.675, -4.2, 0.0), stone_floor, true)
	_add_box_body(self, Vector3(2.85, 0.4, 17.6), Vector3(17.925, -4.2, 0.0), stone_floor, true)
	_add_box_body(self, Vector3(4.0, 0.4, 1.4), Vector3(14.5, -4.2, -8.1), stone_floor, true)
	_add_box_body(self, Vector3(4.0, 0.4, 11.0), Vector3(14.5, -4.2, 3.3), stone_floor, true)
	_add_box_body(self, Vector3(12.0, 0.02, 16.8), Vector3(-0.8, -3.99, 0.0), gallery_floor, false)
	_add_box_body(self, Vector3(12.4, 0.02, 8.2), Vector3(-13.1, -3.99, 4.2), vault_floor, false)
	_add_box_body(self, Vector3(31.2, 0.30, 17.4), Vector3(-4.0, -0.25, 0.0), dark_walnut, true)
	_add_box_body(self, Vector3(7.6, 0.30, 6.5), Vector3(15.4, -0.25, -5.45), dark_walnut, true)
	_add_box_body(self, Vector3(7.6, 0.30, 2.3), Vector3(15.4, -0.25, 7.55), dark_walnut, true)
	_add_box_body(self, Vector3(1.8, 0.30, 8.6), Vector3(18.3, -0.25, 2.1), dark_walnut, true)
	_add_occluder(Vector3(31.0, 0.22, 17.2), Vector3(-4.0, -0.25, 0.0))
	_add_occluder(Vector3(7.4, 0.22, 6.3), Vector3(15.4, -0.25, -5.45))
	_add_occluder(Vector3(7.4, 0.22, 2.1), Vector3(15.4, -0.25, 7.55))
	_add_occluder(Vector3(1.6, 0.22, 8.4), Vector3(18.3, -0.25, 2.1))
	_build_labyrinth_stair_entrance(bronze_mat, stone_floor)

	# Outer Underground Perimeter Walls
	_add_box_body(self, Vector3(39.2, 3.8, 0.4), Vector3(-0.25, -2.1, -8.5), plaster_dark, true)
	_add_box_body(self, Vector3(39.2, 3.8, 0.4), Vector3(-0.25, -2.1, 8.5), plaster_dark, true)
	_add_box_body(self, Vector3(0.4, 3.8, 17.6), Vector3(-19.5, -2.1, 0.0), gallery_wall, true)
	_add_box_body(self, Vector3(0.4, 3.8, 17.6), Vector3(19.0, -2.1, 0.0), plaster_dark, true)
	_add_occluder(Vector3(39.0, 3.6, 0.25), Vector3(-0.25, -2.1, -8.5))
	_add_occluder(Vector3(39.0, 3.6, 0.25), Vector3(-0.25, -2.1, 8.5))
	_add_occluder(Vector3(0.25, 3.6, 17.4), Vector3(-19.5, -2.1, 0.0))
	_add_occluder(Vector3(0.25, 3.6, 17.4), Vector3(19.0, -2.1, 0.0))

	# Partition 1: Card Club <-> Exhibition Hall at X=+5.2 (open doorway Z:+1.8..+5.4)
	_add_box_body(self, Vector3(0.42, 3.8, 10.3), Vector3(5.2, -2.1, -3.35), plaster_dark, true)
	_add_box_body(self, Vector3(0.42, 3.8, 3.1), Vector3(5.2, -2.1, 6.95), plaster_dark, true)
	_add_occluder(Vector3(0.25, 3.6, 10.1), Vector3(5.2, -2.1, -3.35))
	_add_occluder(Vector3(0.25, 3.6, 2.9), Vector3(5.2, -2.1, 6.95))
	_add_box_body(self, Vector3(0.42, 0.9, 3.6), Vector3(5.2, -0.75, 3.6), plaster_dark, true)
	_add_box_body(self, Vector3(0.50, 3.1, 0.22), Vector3(5.2, -2.45, 1.78), bronze_mat, false)
	_add_box_body(self, Vector3(0.50, 3.1, 0.22), Vector3(5.2, -2.45, 5.42), bronze_mat, false)
	_add_box_body(self, Vector3(0.52, 0.20, 3.85), Vector3(5.2, -0.95, 3.6), bronze_mat, false)

	# Partition 2: Exhibition Hall <-> West Chambers (Wine Cellar N, Secret Vault S) at X=-6.8
	_add_box_body(self, Vector3(0.42, 3.8, 2.7), Vector3(-6.8, -2.1, -7.15), gallery_wall, true)
	_add_box_body(self, Vector3(0.42, 3.8, 5.0), Vector3(-6.8, -2.1, 0.0), gallery_wall, true)
	_add_box_body(self, Vector3(0.42, 3.8, 2.7), Vector3(-6.8, -2.1, 7.15), gallery_wall, true)
	_add_occluder(Vector3(0.25, 3.6, 2.5), Vector3(-6.8, -2.1, -7.15))
	_add_occluder(Vector3(0.25, 3.6, 4.8), Vector3(-6.8, -2.1, 0.0))
	_add_occluder(Vector3(0.25, 3.6, 2.5), Vector3(-6.8, -2.1, 7.15))
	_add_box_body(self, Vector3(0.42, 0.9, 3.4), Vector3(-6.8, -0.75, -4.15), gallery_wall, true)
	_add_box_body(self, Vector3(0.42, 0.9, 3.4), Vector3(-6.8, -0.75, 4.15), gallery_wall, true)
	# Wine Cellar Arch Frame (-6.8, -4.15)
	_add_box_body(self, Vector3(0.50, 3.1, 0.20), Vector3(-6.8, -2.45, -5.85), dark_walnut, false)
	_add_box_body(self, Vector3(0.50, 3.1, 0.20), Vector3(-6.8, -2.45, -2.45), dark_walnut, false)
	_add_box_body(self, Vector3(0.52, 0.20, 3.65), Vector3(-6.8, -0.95, -4.15), bronze_mat, false)
	# Retro Games Safe heavy steel frame + double sliding doors (-6.8, +4.15)
	_build_vault_sliding_door(vault_steel, bronze_mat)

	# Partition 3: Solid stone wall separating Wine Cellar and Retro Games Safe (no connecting doorway)
	_add_box_body(self, Vector3(12.7, 3.8, 0.40), Vector3(-13.15, -2.1, 0.0), cellar_stone, true)
	_add_occluder(Vector3(12.5, 3.6, 0.24), Vector3(-13.15, -2.1, 0.0))

	# --- ROOM 1: CARD CLUB DETAILS (X:+5.2..+19.0) ---
	_add_box_body(self, Vector3(5.6, 0.025, 7.6), Vector3(9.6, -3.99, 0.0), runner_mat, false)
	_add_box_body(self, Vector3(0.4, 0.72, 0.4), Vector3(8.8, -3.64, -1.0), dark_walnut, true)
	_add_box_body(self, Vector3(2.8, 0.12, 1.5), Vector3(8.8, -3.22, -1.0), dark_walnut, true)
	_add_box_body(self, Vector3(2.5, 0.04, 1.2), Vector3(8.8, -3.14, -1.0), baize_mat, false)
	for sx in [-1.5, 1.5]:
		_add_box_body(self, Vector3(0.55, 0.42, 0.55), Vector3(8.8 + sx, -3.79, -1.0), leather_mat, true)
	for sz in [-1.05, 1.05]:
		_add_box_body(self, Vector3(0.55, 0.42, 0.55), Vector3(8.8, -3.79, -1.0 + sz), leather_mat, true)

	var brl := CylinderMesh.new(); brl.top_radius = 0.34; brl.bottom_radius = 0.34; brl.height = 0.92; brl.radial_segments = 16; brl.rings = 1
	for bz in [-6.0, -4.4, 4.4, 6.0]:
		var bmi := MeshInstance3D.new(); bmi.mesh = brl; bmi.material_override = dark_walnut; bmi.position = Vector3(17.8, -3.54, bz)
		add_child(bmi)
		_add_box_body(self, Vector3(0.75, 0.92, 0.75), Vector3(17.8, -3.54, bz), dark_walnut, true).visible = false

	var lbl_club := Label3D.new()
	_reg_sign(lbl_club, "sign_club")
	lbl_club.position = Vector3(10.0, -0.68, -8.20)
	lbl_club.pixel_size = 0.0044; lbl_club.font_size = 38; lbl_club.modulate = Color(0.95, 0.80, 0.38)
	add_child(lbl_club)

	var ab := StaticBody3D.new(); ab.collision_layer = 2; ab.collision_mask = 0
	var ped_m := CylinderMesh.new(); ped_m.top_radius = 0.14; ped_m.bottom_radius = 0.16; ped_m.height = 0.90; ped_m.radial_segments = 14; ped_m.rings = 1
	var pm_d := MeshInstance3D.new(); pm_d.mesh = ped_m; pm_d.material_override = bronze_mat; pm_d.position = Vector3(8.8, -3.55, 0.35); add_child(pm_d)
	var btn_m := SphereMesh.new(); btn_m.radius = 0.14; btn_m.height = 0.28; btn_m.radial_segments = 14; btn_m.rings = 7
	var btn_mat := _mat(Color(0.95, 0.12, 0.14), 0.25, 0.2, Color(0.98, 0.16, 0.18), 1.6)
	var bm_d := MeshInstance3D.new(); bm_d.mesh = btn_m; bm_d.material_override = btn_mat; bm_d.position = Vector3(8.8, -3.05, 0.35); add_child(bm_d)
	var dcs := CollisionShape3D.new(); var dbox := BoxShape3D.new(); dbox.size = Vector3(0.8, 1.3, 0.8); dcs.shape = dbox; ab.position = Vector3(8.8, -3.15, 0.35); ab.add_child(dcs)
	ab.set_meta("interact_id", "disco_button"); ab.set_meta("interact_title", "НЕ ТИСНУТИ! (Таємний диско-режим)")
	add_child(ab)

	# --- ROOM 2: CENTRAL EXHIBITION HALL WITH TRIPODS (X:-6.8..+5.2) ---
	_add_box_body(self, Vector3(2.8, 0.025, 13.8), Vector3(-0.8, -3.975, 0.0), runner_mat, false)
	var lbl_ex := Label3D.new()
	_reg_sign(lbl_ex, "sign_ex")
	lbl_ex.position = Vector3(-0.8, -0.68, -8.20)
	lbl_ex.pixel_size = 0.0044; lbl_ex.font_size = 38; lbl_ex.modulate = Color(0.98, 0.86, 0.45)
	add_child(lbl_ex)
	var lbl_west_w := Label3D.new()
	_reg_sign(lbl_west_w, "sign_west_w")
	lbl_west_w.position = Vector3(-6.45, -0.78, 0.0); lbl_west_w.rotation.y = PI * 0.5
	lbl_west_w.pixel_size = 0.0040; lbl_west_w.font_size = 32; lbl_west_w.modulate = Color(0.94, 0.84, 0.52)
	add_child(lbl_west_w)

	# Velvet Museum Stanchions flanking central gallery runner
	var post_m := CylinderMesh.new(); post_m.top_radius = 0.035; post_m.bottom_radius = 0.09; post_m.height = 0.92; post_m.radial_segments = 10; post_m.rings = 1
	var rope_m := CylinderMesh.new(); rope_m.top_radius = 0.025; rope_m.bottom_radius = 0.025; rope_m.height = 2.6; rope_m.radial_segments = 8; rope_m.rings = 1
	for px: float in [-2.1, 0.5]:
		for pz: float in [-2.6, 0.0, 2.6]:
			var ps := MeshInstance3D.new(); ps.mesh = post_m; ps.material_override = bronze_mat; ps.position = Vector3(px, -3.54, pz); add_child(ps)
		for rz: float in [-1.3, 1.3]:
			var rm := MeshInstance3D.new(); rm.mesh = rope_m; rm.material_override = runner_mat; rm.position = Vector3(px, -3.22, rz); rm.rotation.x = PI * 0.5; add_child(rm)

	# Central Relic #1: Golden Casino Trophy Cup on Velvet Plinth
	_add_box_body(self, Vector3(0.95, 1.05, 0.95), Vector3(-0.8, -3.47, 0.0), leather_mat, true)
	_add_box_body(self, Vector3(1.05, 0.08, 1.05), Vector3(-0.8, -2.92, 0.0), gold_mat, false)
	var cup_m := CylinderMesh.new(); cup_m.top_radius = 0.24; cup_m.bottom_radius = 0.08; cup_m.height = 0.48; cup_m.radial_segments = 16; cup_m.rings = 1
	var cpm := MeshInstance3D.new(); cpm.mesh = cup_m; cpm.material_override = gold_mat; cpm.position = Vector3(-0.8, -2.62, 0.0); add_child(cpm)
	var r1 := StaticBody3D.new(); r1.collision_layer = 2; r1.collision_mask = 0; r1.position = Vector3(-0.8, -2.62, 0.0)
	var r1cs := CollisionShape3D.new(); var r1b := BoxShape3D.new(); r1b.size = Vector3(1.2, 1.4, 1.2); r1cs.shape = r1b; r1.add_child(r1cs)
	r1.set_meta("interact_id", "relic_cup"); r1.set_meta("interact_title", "Оглянути Артефакт #1: Золотий Кубок")
	add_child(r1)

	# --- ROOM 3: WINE CELLAR & TASTING LOUNGE (X:-19.5..-6.8, Z:-8.5..0.0) ---
	var lbl_wine := Label3D.new()
	_reg_sign(lbl_wine, "sign_wine")
	lbl_wine.position = Vector3(-13.0, -0.70, -8.20)
	lbl_wine.pixel_size = 0.0044; lbl_wine.font_size = 38; lbl_wine.modulate = Color(0.96, 0.78, 0.42)
	add_child(lbl_wine)
	var wine_glass := _mat(Color(0.32, 0.06, 0.08), 0.15, 0.2, Color(0.45, 0.05, 0.06), 0.45)
	var btl_m := CylinderMesh.new(); btl_m.top_radius = 0.055; btl_m.bottom_radius = 0.065; btl_m.height = 0.34; btl_m.radial_segments = 10; btl_m.rings = 1
	for rx_c: float in [-18.2, -16.0]:
		_add_box_body(self, Vector3(1.8, 2.2, 0.45), Vector3(rx_c, -2.9, -8.0), oak_mat, true)
		for row_y: float in [-3.4, -2.8, -2.2]:
			_add_box_body(self, Vector3(1.7, 0.06, 0.44), Vector3(rx_c, row_y, -7.95), oak_mat, false)
			for bx_i in range(-2, 3):
				var btl := MeshInstance3D.new(); btl.mesh = btl_m; btl.material_override = wine_glass
				btl.position = Vector3(rx_c + float(bx_i) * 0.30, row_y + 0.18, -7.85); btl.rotation.x = PI * 0.35; add_child(btl)
	var cask_m := CylinderMesh.new(); cask_m.top_radius = 0.46; cask_m.bottom_radius = 0.46; cask_m.height = 1.15; cask_m.radial_segments = 16; cask_m.rings = 1
	for cask_z: float in [-6.0, -3.6, -1.6]:
		var cmi := MeshInstance3D.new(); cmi.mesh = cask_m; cmi.material_override = oak_mat; cmi.position = Vector3(-18.4, -3.38, cask_z); cmi.rotation.z = PI * 0.5; add_child(cmi)
		_add_box_body(self, Vector3(1.2, 1.0, 1.0), Vector3(-18.4, -3.45, cask_z), oak_mat, true).visible = false
	# Relic #2: Aged Wine Amphora on Tasting Pedestal
	_add_box_body(self, Vector3(0.85, 0.95, 0.85), Vector3(-15.5, -3.52, -4.2), oak_mat, true)
	var amp_m := SphereMesh.new(); amp_m.radius = 0.24; amp_m.height = 0.48; amp_m.radial_segments = 16; amp_m.rings = 8
	var amp_mi := MeshInstance3D.new(); amp_mi.mesh = amp_m; amp_mi.material_override = gold_mat; amp_mi.position = Vector3(-15.5, -2.82, -4.2); amp_mi.scale = Vector3(0.9, 1.35, 0.9); add_child(amp_mi)
	var r2 := StaticBody3D.new(); r2.collision_layer = 2; r2.collision_mask = 0; r2.position = Vector3(-15.5, -2.82, -4.2)
	var r2cs := CollisionShape3D.new(); var r2b := BoxShape3D.new(); r2b.size = Vector3(1.2, 1.4, 1.2); r2cs.shape = r2b; r2.add_child(r2cs)
	r2.set_meta("interact_id", "relic_amphora"); r2.set_meta("interact_title", "Оглянути Артефакт #2: Винна Амфора 1898")
	add_child(r2)

	# --- ROOM 4: SECRET TREASURE VAULT (X:-19.5..-6.8, Z:0.0..+8.5) ---
	var lbl_v := Label3D.new()
	_reg_sign(lbl_v, "sign_vault")
	lbl_v.position = Vector3(-13.0, -0.70, 8.20); lbl_v.rotation.y = PI
	lbl_v.pixel_size = 0.0044; lbl_v.font_size = 38; lbl_v.modulate = Color(0.50, 0.92, 1.0)
	add_child(lbl_v)
	# Stacked Gold Bullion Pyramid
	for by in range(3):
		for bx in range(3 - by):
			_add_box_body(self, Vector3(0.46, 0.22, 0.28), Vector3(-18.0 + float(bx) * 0.50 + float(by) * 0.25, -3.88 + float(by) * 0.24, 6.2), gold_mat, false)
	_add_box_body(self, Vector3(1.8, 0.9, 0.8), Vector3(-17.5, -3.55, 6.2), gold_mat, true).visible = false
	# Interactive Bank Safe Cabinet (West wall)
	_add_box_body(self, Vector3(1.1, 1.85, 1.45), Vector3(-18.6, -3.05, 3.6), vault_steel, true)
	var dial_m := CylinderMesh.new(); dial_m.top_radius = 0.22; dial_m.bottom_radius = 0.22; dial_m.height = 0.14; dial_m.radial_segments = 16; dial_m.rings = 1
	var dmi := MeshInstance3D.new(); dmi.mesh = dial_m; dmi.material_override = gold_mat; dmi.position = Vector3(-18.0, -2.95, 3.6); dmi.rotation.z = PI * 0.5; add_child(dmi)
	var vsafe := StaticBody3D.new(); vsafe.collision_layer = 2; vsafe.collision_mask = 0; vsafe.position = Vector3(-18.3, -2.95, 3.6)
	var vscs := CollisionShape3D.new(); var vsb := BoxShape3D.new(); vsb.size = Vector3(1.5, 2.0, 1.7); vscs.shape = vsb; vsafe.add_child(vscs)
	vsafe.set_meta("interact_id", "vault_safe"); vsafe.set_meta("interact_title", "Відкрити Сейф Сховища")
	add_child(vsafe)
	# Retro Games Vault centerpiece: walnut table with a 3D retro console, cartridge, gamepads & CRT TV
	_build_retro_console_table(dark_walnut, bronze_mat, gold_mat, vault_steel)

	# --- QUEST BOARDS (Upstairs Lobby facing Main Hall + Basement Exhibition Hall) ---
	for qb_idx: int in range(2):
		var qp: Vector3 = Vector3(-4.15, 0.0, 7.25) if qb_idx == 0 else Vector3(4.2, -4.0, -6.4)
		var qyaw: float = (PI - 0.36) if qb_idx == 0 else -0.45
		var qroot := Node3D.new()
		qroot.name = "QuestBoardStand_%d" % qb_idx
		qroot.position = qp
		qroot.rotation.y = qyaw
		add_child(qroot)
		_add_box_body(qroot, Vector3(1.44, 0.07, 0.42), Vector3(0.0, 0.035, 0.0), dark_walnut, false)
		_add_box_body(qroot, Vector3(1.48, 0.03, 0.46), Vector3(0.0, 0.08, 0.0), bronze_mat, false)
		_add_box_body(qroot, Vector3(0.10, 0.86, 0.09), Vector3(-0.54, 0.51, -0.045), dark_walnut, false)
		_add_box_body(qroot, Vector3(0.10, 0.86, 0.09), Vector3(0.54, 0.51, -0.045), dark_walnut, false)
		# Brass bezel frame (z: -0.030 .. +0.030), solid walnut back (-0.052 .. -0.032), crisp display at z = +0.038 (zero coplanar Z-fighting)
		_add_box_body(qroot, Vector3(1.52, 1.06, 0.06), Vector3(0.0, 1.44, 0.0), bronze_mat, false)
		_add_box_body(qroot, Vector3(1.44, 0.98, 0.02), Vector3(0.0, 1.44, -0.042), dark_walnut, false)
		var qvp := SubViewport.new()
		qvp.disable_3d = true
		qvp.size = Vector2i(760, 500)
		qvp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var qdrawer := QuestBoardDrawer.new()
		qdrawer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		qvp.add_child(qdrawer)
		qroot.add_child(qvp)
		_board_views.append({"drawer": qdrawer, "vp": qvp})
		var qquad := QuadMesh.new()
		qquad.size = Vector2(1.38, 0.92)
		var qmat := StandardMaterial3D.new()
		qmat.albedo_texture = qvp.get_texture()
		qmat.emission_enabled = true
		qmat.emission_texture = qvp.get_texture()
		qmat.emission_energy_multiplier = 0.45
		qmat.roughness = 0.25
		var qmi := MeshInstance3D.new()
		qmi.mesh = qquad
		qmi.material_override = qmat
		qmi.position = Vector3(0.0, 1.44, 0.038)
		qroot.add_child(qmi)
		var qml := OmniLight3D.new()
		qml.position = Vector3(0.0, 2.02, 0.28)
		qml.light_color = Color(1.0, 0.90, 0.72)
		qml.light_energy = 0.65
		qml.omni_range = 2.4
		qroot.add_child(qml)
		var qsb := StaticBody3D.new(); qsb.collision_layer = 3; qsb.collision_mask = 0; qsb.position = Vector3(0.0, 1.15, 0.0)
		var qcs := CollisionShape3D.new(); var qb_sh := BoxShape3D.new(); qb_sh.size = Vector3(1.55, 2.0, 0.55); qcs.shape = qb_sh; qsb.add_child(qcs)
		qsb.set_meta("interact_id", "quest_board"); qsb.set_meta("interact_title", "Відкрити Журнал Квестів")
		qroot.add_child(qsb)

	# --- LIGHTING ACROSS ALL 4 BASEMENT ROOMS ---
	var shade_mat := _mat(Color(1.0, 0.90, 0.72), 0.35, 0.0, Color(1.0, 0.80, 0.50), 0.95)
	var stem_mesh := CylinderMesh.new(); stem_mesh.top_radius = 0.028; stem_mesh.bottom_radius = 0.028; stem_mesh.height = 0.24; stem_mesh.radial_segments = 8; stem_mesh.rings = 1
	var canopy_mesh := CylinderMesh.new(); canopy_mesh.top_radius = 0.14; canopy_mesh.bottom_radius = 0.12; canopy_mesh.height = 0.05; canopy_mesh.radial_segments = 12; canopy_mesh.rings = 1
	var shade_cyl := CylinderMesh.new(); shade_cyl.top_radius = 0.12; shade_cyl.bottom_radius = 0.20; shade_cyl.height = 0.12; shade_cyl.radial_segments = 16; shade_cyl.rings = 1
	var ring_mesh := TorusMesh.new(); ring_mesh.inner_radius = 0.24; ring_mesh.outer_radius = 0.29; ring_mesh.rings = 16; ring_mesh.ring_segments = 8
	var lamp_specs := [
		[Vector3(8.5, -0.40, -3.6), Color(1.0, 0.84, 0.62), 1.65],
		[Vector3(8.5, -0.40, 3.6), Color(1.0, 0.84, 0.62), 1.65],
		[Vector3(15.2, -0.40, -5.2), Color(1.0, 0.84, 0.62), 1.6],
		[Vector3(15.2, -0.40, 7.5), Color(1.0, 0.84, 0.62), 1.6],
		# Exhibition Hall museum spots
		[Vector3(-0.8, -0.40, -4.4), Color(1.0, 0.95, 0.86), 2.1],
		[Vector3(-0.8, -0.40, 4.4), Color(1.0, 0.95, 0.86), 2.1],
		[Vector3(-3.8, -0.40, 0.0), Color(0.95, 0.94, 1.0), 1.85],
		[Vector3(2.2, -0.40, 0.0), Color(0.95, 0.94, 1.0), 1.85],
		# Wine Cellar & Secret Vault
		[Vector3(-13.0, -0.40, -4.2), Color(1.0, 0.76, 0.44), 1.9],
		[Vector3(-13.0, -0.40, 4.2), Color(0.76, 0.94, 1.0), 2.0]
	]
	for ls in lamp_specs:
		var lp: Vector3 = ls[0]
		var cap := MeshInstance3D.new(); cap.mesh = canopy_mesh; cap.material_override = bronze_mat; cap.position = lp + Vector3(0, -0.02, 0); add_child(cap)
		var stm := MeshInstance3D.new(); stm.mesh = stem_mesh; stm.material_override = bronze_mat; stm.position = lp + Vector3(0, -0.14, 0); add_child(stm)
		var shd := MeshInstance3D.new(); shd.mesh = shade_cyl; shd.material_override = shade_mat; shd.position = lp + Vector3(0, -0.24, 0); add_child(shd)
		var rmi := MeshInstance3D.new(); rmi.mesh = ring_mesh; rmi.material_override = bronze_mat; rmi.position = lp + Vector3(0, -0.25, 0); add_child(rmi)
		var bl := OmniLight3D.new()
		bl.position = lp + Vector3(0, -0.42, 0)
		bl.light_color = ls[1]
		bl.light_energy = float(ls[2]) * 0.68
		bl.omni_range = 15.0
		bl.omni_attenuation = 1.65
		bl.shadow_bias = 0.045
		bl.shadow_blur = 1.5
		bl.shadow_enabled = false
		add_child(bl)

	# Stairwell Wall Sconce mounted cleanly on East wall (illuminates marble steps with NO floating fixtures!)
	_add_box_body(self, Vector3(0.08, 0.24, 0.22), Vector3(18.76, -1.75, 1.8), bronze_mat, false)
	_add_box_body(self, Vector3(0.10, 0.22, 0.14), Vector3(18.68, -1.68, 1.8), shade_mat, false)
	var stair_l := OmniLight3D.new()
	stair_l.position = Vector3(17.9, -1.55, 1.8)
	stair_l.light_color = Color(1.0, 0.86, 0.64)
	stair_l.light_energy = 2.4
	stair_l.omni_range = 13.0
	stair_l.shadow_enabled = false
	add_child(stair_l)


func _build_vault_sliding_door(vault_steel: Material, bronze_mat: Material) -> void:
	# Frame jambs, header & guide tracks spanning Z=2.45..5.85 at X=-6.8
	_add_box_body(self, Vector3(0.54, 3.15, 0.28), Vector3(-6.8, -2.42, 2.45), vault_steel, false)
	_add_box_body(self, Vector3(0.54, 3.15, 0.28), Vector3(-6.8, -2.42, 5.85), vault_steel, false)
	_add_box_body(self, Vector3(0.56, 0.28, 3.70), Vector3(-6.8, -0.90, 4.15), vault_steel, false)
	_add_box_body(self, Vector3(0.30, 0.05, 3.16), Vector3(-6.8, -1.06, 4.15), bronze_mat, false)
	_add_box_body(self, Vector3(0.30, 0.03, 3.16), Vector3(-6.8, -3.985, 4.15), bronze_mat, false)

	_vault_door_led_mats.clear()
	for side_idx: int in range(2):
		var dir_sign := -1.0 if side_idx == 0 else 1.0
		var leaf := Node3D.new()
		leaf.name = "VaultSlidingDoorLeft" if side_idx == 0 else "VaultSlidingDoorRight"
		leaf.position = Vector3(-6.8, -2.51, 4.15 + dir_sign * 0.79)
		add_child(leaf)

		_add_box_body(leaf, Vector3(0.20, 2.94, 1.58), Vector3.ZERO, vault_steel, true)
		_add_box_body(leaf, Vector3(0.24, 0.14, 1.56), Vector3(0.0, 0.72, 0.0), bronze_mat, false)
		_add_box_body(leaf, Vector3(0.24, 0.14, 1.56), Vector3(0.0, -0.72, 0.0), bronze_mat, false)
		_add_box_body(leaf, Vector3(0.24, 2.94, 0.09), Vector3(0.0, 0.0, -dir_sign * 0.75), bronze_mat, false)

		var led_mat := _mat(Color(0.95, 0.18, 0.16), 0.25, 0.0, Color(0.95, 0.18, 0.16), 2.4)
		_vault_door_led_mats.append(led_mat)
		_add_box_body(leaf, Vector3(0.25, 0.09, 0.90), Vector3(0.0, 0.12, 0.0), led_mat, false)
		# Heavy handle bar near the center seam on Exhibition Hall (+X) side
		_add_box_body(leaf, Vector3(0.08, 0.56, 0.06), Vector3(0.14, -0.08, -dir_sign * 0.58), bronze_mat, false)

		if side_idx == 0:
			_vault_door_left = leaf
		else:
			_vault_door_right = leaf

	# Status readout above the doorway facing the Exhibition Hall (+X)
	_vault_door_lbl = Label3D.new()
	_vault_door_lbl.font = ConfigManager.get_ui_font()
	_vault_door_lbl.position = Vector3(-6.48, -0.58, 4.15)
	_vault_door_lbl.rotation.y = PI * 0.5
	_vault_door_lbl.pixel_size = 0.0040
	_vault_door_lbl.font_size = 34
	add_child(_vault_door_lbl)

	# Layer-2 interaction target active while locked so pressing E explains the unlock requirement
	var lock_sb := StaticBody3D.new()
	lock_sb.name = "VaultDoorLockCollider"
	lock_sb.collision_layer = 2
	lock_sb.collision_mask = 0
	lock_sb.position = Vector3(-6.64, -2.50, 4.15)
	_vault_door_prompt_shape = CollisionShape3D.new()
	var lbox := BoxShape3D.new()
	lbox.size = Vector3(0.26, 2.90, 3.00)
	_vault_door_prompt_shape.shape = lbox
	lock_sb.add_child(_vault_door_prompt_shape)
	lock_sb.set_meta("interact_id", "vault_door")
	lock_sb.set_meta("interact_title", ConfigManager.t("prop_vault_door", "Двері сейфу"))
	add_child(lock_sb)

	_vault_door_open_t = 0.0
	_vault_door_unlocked = false
	_refresh_vault_door_ui()


func _refresh_vault_door_ui() -> void:
	var col := Color(0.22, 0.96, 0.44) if _vault_door_unlocked else Color(0.95, 0.20, 0.16)
	for lm in _vault_door_led_mats:
		lm.albedo_color = col
		lm.emission = col
	if _vault_door_prompt_shape:
		_vault_door_prompt_shape.disabled = _vault_door_unlocked
	if _vault_door_lbl:
		if _vault_door_unlocked:
			_vault_door_lbl.text = ConfigManager.t("sign_vault_unlocked", "🔓 СЕЙФ РЕТРО ІГОР")
			_vault_door_lbl.modulate = Color(0.45, 0.98, 0.62)
		else:
			_vault_door_lbl.text = ConfigManager.t("sign_vault_locked", "🔒 СЕЙФ РЕТРО ІГОР (%d/%d)") % [_vault_played_cnt, _vault_req_cnt]
			_vault_door_lbl.modulate = Color(1.0, 0.56, 0.36)


func set_vault_door_progress(played: int, required: int, instant: bool = false) -> void:
	_vault_played_cnt = played
	_vault_req_cnt = required
	_vault_door_unlocked = (played >= required)
	if instant:
		_vault_door_open_t = 1.0 if _vault_door_unlocked else 0.0
		_apply_vault_door_positions()
	_refresh_vault_door_ui()


func _apply_vault_door_positions() -> void:
	var u := clampf(_vault_door_open_t, 0.0, 1.0)
	var ease_u := u * u * (3.0 - 2.0 * u)
	if _vault_door_left:
		_vault_door_left.position.z = lerpf(3.36, 1.76, ease_u)
	if _vault_door_right:
		_vault_door_right.position.z = lerpf(4.94, 6.54, ease_u)


func _build_retro_console_table(dark_walnut: Material, bronze_mat: Material, gold_mat: Material, vault_steel: Material) -> void:
	# Replaces Relic #3 in Room 4 (now Retro Games Safe); table faces East toward the sliding safe doors.
	var station := Node3D.new()
	station.name = "RetroConsoleStation"
	station.position = Vector3(-13.4, -4.0, 4.4)
	station.rotation.y = PI * 0.5
	add_child(station)
	retro_console_node = station

	var shell_dark := _mat(Color(0.14, 0.15, 0.19), 0.42, 0.12)
	var shell_mid := _mat(Color(0.24, 0.25, 0.30), 0.46, 0.10)
	var pad_cream := _mat(Color(0.84, 0.80, 0.72), 0.50, 0.05)
	var retro_red := _mat(Color(0.78, 0.16, 0.18), 0.38, 0.10)
	var cart_gold := _mat(Color(0.92, 0.72, 0.16), 0.40, 0.15)
	var led_green := _mat(Color(0.22, 0.96, 0.42), 0.25, 0.0, Color(0.22, 0.96, 0.42), 2.8)
	var crt_glow := _mat(Color(0.08, 0.26, 0.38), 0.14, 0.10, Color(0.18, 0.72, 0.95), 1.05)
	var cable_mat := _mat(Color(0.09, 0.09, 0.11), 0.75, 0.05)

	# Solid walnut table (top surface at y = 0.82)
	_add_box_body(station, Vector3(1.85, 0.08, 1.00), Vector3(0.0, 0.78, 0.0), dark_walnut, false)
	_add_box_body(station, Vector3(1.89, 0.03, 1.04), Vector3(0.0, 0.755, 0.0), bronze_mat, false)
	_add_box_body(station, Vector3(1.56, 0.10, 0.72), Vector3(0.0, 0.69, 0.0), dark_walnut, false)
	for lx: float in [-0.80, 0.80]:
		for lz: float in [-0.38, 0.38]:
			_add_box_body(station, Vector3(0.09, 0.74, 0.09), Vector3(lx, 0.37, lz), dark_walnut, false)
			_add_box_body(station, Vector3(0.11, 0.05, 0.11), Vector3(lx, 0.025, lz), bronze_mat, false)

	# Floor blocker stays strictly below tabletop y=0.82 so standing eye ray hits the console layer-2 box.
	var tbl_col := StaticBody3D.new()
	tbl_col.collision_layer = 1
	tbl_col.collision_mask = 0
	var tbl_cs := CollisionShape3D.new()
	var tbl_box := BoxShape3D.new()
	tbl_box.size = Vector3(1.85, 0.80, 1.00)
	tbl_cs.shape = tbl_box
	tbl_cs.position = Vector3(0.0, 0.40, 0.0)
	tbl_col.add_child(tbl_cs)
	station.add_child(tbl_col)

	# Retro game console resting on table (y = 0.82)
	_add_box_body(station, Vector3(0.50, 0.07, 0.34), Vector3(0.0, 0.855, 0.15), shell_dark, false)
	_add_box_body(station, Vector3(0.46, 0.05, 0.28), Vector3(0.0, 0.915, 0.13), shell_mid, false)
	_add_box_body(station, Vector3(0.47, 0.022, 0.16), Vector3(0.0, 0.918, 0.19), retro_red, false)
	# Cartridge slot + inserted retro cartridge
	_add_box_body(station, Vector3(0.28, 0.02, 0.065), Vector3(0.0, 0.945, 0.08), cable_mat, false)
	_add_box_body(station, Vector3(0.25, 0.15, 0.045), Vector3(0.0, 1.01, 0.08), cart_gold, false)
	_add_box_body(station, Vector3(0.20, 0.08, 0.008), Vector3(0.0, 1.015, 0.105), retro_red, false)
	# Power/Reset switches, LED & front controller ports
	_add_box_body(station, Vector3(0.045, 0.022, 0.035), Vector3(-0.16, 0.948, 0.22), retro_red, false)
	_add_box_body(station, Vector3(0.045, 0.022, 0.035), Vector3(-0.08, 0.948, 0.22), vault_steel, false)
	_add_box_body(station, Vector3(0.028, 0.014, 0.016), Vector3(0.17, 0.943, 0.26), led_green, false)
	for px: float in [-0.11, 0.11]:
		_add_box_body(station, Vector3(0.06, 0.03, 0.018), Vector3(px, 0.86, 0.322), cable_mat, false)

	# Two mini gamepads + cables flanking the console
	for side: float in [-1.0, 1.0]:
		var gx := side * 0.54
		_add_box_body(station, Vector3(0.24, 0.028, 0.11), Vector3(gx, 0.834, 0.24), pad_cream, false)
		_add_box_body(station, Vector3(0.21, 0.008, 0.085), Vector3(gx, 0.851, 0.24), shell_dark, false)
		# D-pad cross & two red buttons
		_add_box_body(station, Vector3(0.05, 0.010, 0.018), Vector3(gx - 0.065, 0.858, 0.242), cable_mat, false)
		_add_box_body(station, Vector3(0.018, 0.010, 0.05), Vector3(gx - 0.065, 0.858, 0.242), cable_mat, false)
		_add_box_body(station, Vector3(0.022, 0.012, 0.022), Vector3(gx + 0.045, 0.858, 0.248), retro_red, false)
		_add_box_body(station, Vector3(0.022, 0.012, 0.022), Vector3(gx + 0.080, 0.858, 0.248), retro_red, false)
		# Cable segment to front port
		_add_box_body(station, Vector3(0.32, 0.010, 0.010), Vector3(side * 0.30, 0.828, 0.34), cable_mat, false)
		_add_box_body(station, Vector3(0.010, 0.010, 0.09), Vector3(gx - side * 0.08, 0.828, 0.295), cable_mat, false)

	# Compact retro CRT TV behind the console
	_add_box_body(station, Vector3(0.86, 0.62, 0.42), Vector3(0.0, 1.13, -0.26), shell_dark, false)
	_add_box_body(station, Vector3(0.88, 0.04, 0.44), Vector3(0.0, 1.43, -0.26), bronze_mat, false)
	_add_box_body(station, Vector3(0.68, 0.48, 0.02), Vector3(-0.04, 1.14, -0.046), crt_glow, false)
	# Dials & speaker slit on right bezel
	_add_box_body(station, Vector3(0.07, 0.22, 0.02), Vector3(0.36, 1.07, -0.046), shell_mid, false)
	_add_box_body(station, Vector3(0.045, 0.045, 0.03), Vector3(0.36, 1.29, -0.042), gold_mat, false)
	_add_box_body(station, Vector3(0.045, 0.045, 0.03), Vector3(0.36, 1.22, -0.042), gold_mat, false)
	# V-antenna on top
	for side: float in [-1.0, 1.0]:
		var ant := Node3D.new()
		ant.position = Vector3(side * 0.06, 1.45, -0.26)
		ant.rotation.z = -side * 0.48
		_add_box_body(ant, Vector3(0.014, 0.26, 0.014), Vector3(0.0, 0.13, 0.0), vault_steel, false)
		station.add_child(ant)

	var glow_l := OmniLight3D.new()
	glow_l.position = Vector3(0.0, 1.72, 0.36)
	glow_l.light_color = Color(0.62, 0.90, 1.0)
	glow_l.light_energy = 1.15
	glow_l.omni_range = 3.4
	glow_l.shadow_enabled = false
	station.add_child(glow_l)

	# Interactive hit volume covering console, gamepads & CRT screen
	var con_sb := StaticBody3D.new()
	con_sb.name = "RetroConsoleCollider"
	con_sb.collision_layer = 2
	con_sb.collision_mask = 0
	con_sb.position = Vector3(0.0, 1.20, 0.04)
	var con_cs := CollisionShape3D.new()
	var con_box := BoxShape3D.new()
	con_box.size = Vector3(1.62, 0.80, 0.92)
	con_cs.shape = con_box
	con_sb.add_child(con_cs)
	con_sb.set_meta("interact_id", "retro_console")
	con_sb.set_meta("interact_title", ConfigManager.t("prop_retro_console", "Сховище ретро ігор"))
	station.add_child(con_sb)


func _build_mansard() -> void:
	# Grand East Staircase ascending from Y=+0.06 to Mansard Roof Loft at Y=+6.80, plus Attic Observatory & West Balcony
	var stone_mat := _pbr_mat("travertine", Color(0.92, 0.88, 0.82), Vector3(0.50, 0.50, 0.50), 0.88, 0.0, true, 0.90)
	var parquet_mat := _pbr_mat("herringbone_parquet", Color(0.80, 0.68, 0.56), Vector3(0.45, 0.45, 0.45), 0.64, 0.02, true, 0.28)
	parquet_mat.roughness_texture = null
	parquet_mat.metallic_texture = null
	parquet_mat.roughness = 0.62
	var walnut_mat := _pbr_mat("american_walnut_veneer", Color(0.64, 0.49, 0.37), Vector3(0.55, 0.55, 0.55), 0.84, 0.04, true, 0.45)
	var dark_walnut := _pbr_mat("american_walnut_veneer", Color(0.40, 0.28, 0.20), Vector3(0.55, 0.55, 0.55), 0.88, 0.04, true, 0.45)
	var roof_slate := _pbr_mat("roof_slate", Color(0.82, 0.84, 0.88), Vector3(0.45, 0.45, 0.45), 0.95, 0.04, true, 1.0)
	var bronze_mat := _pbr_mat("bronze_brushed", Color(0.92, 0.84, 0.72), Vector3(2.0, 2.0, 1.0), 1.0, 0.92, false, 0.75)
	var leather_mat := _pbr_mat("leather_fine", Color(0.54, 0.26, 0.21), Vector3(2.0, 2.0, 1.0), 0.82)
	var runner_mat := _textile_mat(null, Color(0.46, 0.14, 0.16), Vector3(2.5, 8.0, 1.0), 1.0, "velvet_crimson")
	var glass_mat := _glass_pbr("glass_pane", Color(0.80, 0.90, 0.96, 0.22), Vector3(2.0, 2.0, 1.0), 0.85, 0.12, 0.85)
	var shade_mat := _mat(Color(1.0, 0.90, 0.72), 0.35, 0.0, Color(1.0, 0.80, 0.50), 0.95)

	# 1. East Wing Grand Ascent Stairs (X=18.55, rising from Z=+6.6 Y=0.06 -> Z=-5.6 Y=6.80)
	var m_steps := 22
	var z_start := 6.6
	var z_end := -5.6
	var run_len := (z_start - z_end) / float(m_steps) # ~0.5545m per tread going -Z
	var rise_h := (6.80 - 0.06) / float(m_steps)
	for i in range(m_steps):
		var sy := 0.06 + (float(i) + 0.5) * rise_h
		var sz := z_start - (float(i) + 0.5) * run_len
		_add_box_body(self, Vector3(2.1, rise_h + 0.16, run_len + 0.04), Vector3(18.55, sy - 0.08, sz), stone_mat, false)
		_add_box_body(self, Vector3(1.35, 0.02, run_len + 0.04), Vector3(18.55, sy + rise_h * 0.5 + 0.01, sz), runner_mat, false)
		_add_box_body(self, Vector3(2.12, 0.025, 0.04), Vector3(18.55, sy + rise_h * 0.5 + 0.015, sz + run_len * 0.48), bronze_mat, false)

	_add_stair_ramp_collider("MansardStairRampCollider", 18.55, 2.2, Vector2(-5.64, 6.805), Vector2(6.65, 0.06))

	# Upper Mansard Staircase Sign & Side Railing along stairwell
	var lbl_up := Label3D.new()
	_reg_sign(lbl_up, "sign_up")
	lbl_up.position = Vector3(18.55, 4.4, 5.2)
	lbl_up.rotation.y = PI
	lbl_up.pixel_size = 0.0045
	lbl_up.font_size = 34
	lbl_up.modulate = Color(1.0, 0.85, 0.42)
	add_child(lbl_up)

	# Upper Deck Guardrails around East Mansard stair cutout ONLY (leave Z:-7.6..-5.2 OPEN for landing exit!)
	_add_box_body(self, Vector3(0.10, 1.0, 6.2), Vector3(17.25, 7.30, -2.1), bronze_mat, true)
	_add_box_body(self, Vector3(2.55, 1.0, 0.10), Vector3(18.55, 7.30, 1.02), bronze_mat, true)
	# Top arrival landing bridging Z=-7.8..-5.6 at Y=6.80 (zero overlap with East North cap!)
	_add_box_body(self, Vector3(2.5, 0.14, 2.2), Vector3(18.55, 6.73, -6.70), parquet_mat, true)

	# 2. Mansard Interior Floor Inlay & Crimson Rug (X:-11.5 .. +17.25, Z:-7.4 .. +7.4)
	_add_box_body(self, Vector3(28.7, 0.03, 14.8), Vector3(2.85, 6.815, 0.0), parquet_mat, false)
	_add_box_body(self, Vector3(14.0, 0.025, 7.6), Vector3(2.0, 6.842, 0.0), runner_mat, false)

	# 3. Sloped Mansard Roof, Panoramic Dormer Windows & Timber A-Frame Trusses (Y=6.80 .. 11.80, >=2.05m headroom everywhere!)
	# Knee walls + continuous panoramic windows along North (Z=-7.6) & South (Z=+7.6)
	for side_z in [-7.6, 7.6]:
		_add_box_body(self, Vector3(31.6, 0.85, 0.28), Vector3(4.1, 7.225, side_z), walnut_mat, true)
		_add_box_body(self, Vector3(31.6, 0.22, 0.32), Vector3(4.1, 8.76, side_z), dark_walnut, true)
		_add_box_body(self, Vector3(31.2, 1.02, 0.06), Vector3(4.1, 8.15, side_z), glass_mat, false)
		for mx in [-11.5, -5.5, 0.5, 6.5, 12.5, 19.7]:
			_add_box_body(self, Vector3(0.24, 2.08, 0.32), Vector3(mx, 7.84, side_z), dark_walnut, true)

	# North & South pitched roof slopes meeting seamlessly at ridge (Z=0.0, Y=11.80)
	var slope_run := 7.85
	var slope_rise := 2.95
	var slope_hyp := sqrt(slope_run * slope_run + slope_rise * slope_rise)
	var pitch_ang := atan2(slope_rise, slope_run) # ~20.6 deg
	for s_dir in [-1.0, 1.0]:
		var rp := Node3D.new()
		rp.position = Vector3(4.1, 8.85 + slope_rise * 0.5, s_dir * slope_run * 0.5)
		rp.rotation.x = s_dir * pitch_ang
		add_child(rp)
		_add_box_body(rp, Vector3(32.2, 0.22, slope_hyp + 0.45), Vector3.ZERO, roof_slate, true)
		_add_box_body(rp, Vector3(31.8, 0.08, slope_hyp), Vector3(0, -0.14, 0), walnut_mat, false)
		_add_occluder(Vector3(31.6, 0.16, slope_hyp + 0.2), Vector3.ZERO, rp)

	# Ridge Beam + Exposed A-frame Rafters inside Mansard
	_add_box_body(self, Vector3(31.8, 0.28, 0.28), Vector3(4.1, 11.66, 0.0), dark_walnut, false)
	for rx in [-10.5, -5.5, -0.5, 4.5, 9.5, 14.5, 17.2]:
		for s_dir in [-1.0, 1.0]:
			var rf := Node3D.new()
			rf.position = Vector3(rx, 8.85 + slope_rise * 0.5 - 0.18, s_dir * slope_run * 0.5)
			rf.rotation.x = s_dir * pitch_ang
			add_child(rf)
			_add_box_body(rf, Vector3(0.22, 0.22, slope_hyp), Vector3.ZERO, dark_walnut, false)

	# East Mansard Gable Wall (X = +19.85, closing off the top of the stairs cleanly!)
	_add_box_body(self, Vector3(0.32, 2.08, 15.2), Vector3(19.85, 7.84, 0.0), walnut_mat, true)
	_add_box_body(self, Vector3(0.32, 1.70, 9.2), Vector3(19.85, 9.75, 0.0), walnut_mat, true)
	_add_box_body(self, Vector3(0.32, 1.15, 4.2), Vector3(19.85, 11.10, 0.0), walnut_mat, true)
	_add_occluder(Vector3(0.22, 2.0, 15.0), Vector3(19.85, 7.84, 0.0))
	_add_occluder(Vector3(0.22, 1.6, 9.0), Vector3(19.85, 9.75, 0.0))

	# West Gable Wall (X = -11.5) & East Gable Wall (X = +19.85) with full eave infill + open archway at Z:[-2.2..+2.2]
	_add_box_body(self, Vector3(0.32, 2.08, 5.4), Vector3(-11.5, 7.84, -4.9), walnut_mat, true)
	_add_box_body(self, Vector3(0.32, 2.08, 5.4), Vector3(-11.5, 7.84, 4.9), walnut_mat, true)
	_add_box_body(self, Vector3(0.32, 1.55, 13.4), Vector3(-11.5, 9.62, 0.0), walnut_mat, true)
	_add_box_body(self, Vector3(0.32, 1.15, 7.6), Vector3(-11.5, 10.95, 0.0), walnut_mat, true)
	_add_box_body(self, Vector3(0.40, 2.4, 0.20), Vector3(-11.5, 8.0, -2.2), bronze_mat, false)
	_add_box_body(self, Vector3(0.40, 2.4, 0.20), Vector3(-11.5, 8.0, 2.2), bronze_mat, false)
	# Seal outer East wall band around Y=[6.2..6.85] behind stairs
	_add_box_body(self, Vector3(0.55, 0.72, 18.6), Vector3(20.0, 6.48, 0.0), dark_walnut, true)

	# West Roof Scenic Balcony Terrace (X: -20.6..-11.5, Z: -9.6..+9.6, floor Y=6.80) with OPEN Scenic Balustrades!
	_add_box_body(self, Vector3(0.22, 0.14, 19.2), Vector3(-20.4, 6.87, 0.0), dark_walnut, true)
	_add_box_body(self, Vector3(0.14, 0.08, 19.2), Vector3(-20.4, 7.86, 0.0), bronze_mat, true)
	_add_box_body(self, Vector3(0.14, 1.02, 19.2), Vector3(-20.4, 7.35, 0.0), glass_mat, false)
	for bz in range(-9, 10, 2):
		_add_box_body(self, Vector3(0.16, 1.0, 0.16), Vector3(-20.4, 7.36, float(bz)), bronze_mat, false)
	for side_z in [-9.5, 9.5]:
		_add_box_body(self, Vector3(9.0, 0.14, 0.22), Vector3(-16.0, 6.87, side_z), dark_walnut, true)
		_add_box_body(self, Vector3(9.0, 0.08, 0.14), Vector3(-16.0, 7.86, side_z), bronze_mat, true)
		_add_box_body(self, Vector3(9.0, 1.02, 0.14), Vector3(-16.0, 7.35, side_z), glass_mat, false)
		for bx in [-19, -17, -15, -13, -11.6]:
			_add_box_body(self, Vector3(0.16, 1.0, 0.16), Vector3(float(bx), 7.36, side_z), bronze_mat, false)

	# 4. Cozy Mansard Observatory Furniture, Brass Telescope & Warm Pendant Chandeliers
	_add_box_body(self, Vector3(1.1, 0.45, 3.2), Vector3(4.5, 7.04, 0.0), leather_mat, true)
	_add_box_body(self, Vector3(0.25, 0.55, 3.2), Vector3(4.92, 7.50, 0.0), leather_mat, true)
	_add_box_body(self, Vector3(1.2, 0.48, 2.0), Vector3(1.8, 7.06, 0.0), walnut_mat, true)
	var lbl_mansard := Label3D.new()
	_reg_sign(lbl_mansard, "sign_mansard")
	lbl_mansard.position = Vector3(-11.2, 8.88, 0.0)
	lbl_mansard.rotation.y = PI * 0.5
	lbl_mansard.pixel_size = 0.0052
	lbl_mansard.font_size = 38
	lbl_mansard.modulate = Color(1.0, 0.88, 0.48)
	add_child(lbl_mansard)

	# Observatory Brass Telescope / Binoculars on West Balcony (Interactive!)
	var tele_pod := CylinderMesh.new(); tele_pod.top_radius = 0.06; tele_pod.bottom_radius = 0.24; tele_pod.height = 1.25; tele_pod.radial_segments = 14; tele_pod.rings = 1
	var tpm := MeshInstance3D.new(); tpm.mesh = tele_pod; tpm.material_override = dark_walnut; tpm.position = Vector3(-16.5, 7.42, 0.0)
	add_child(tpm)
	var tele_tube := CylinderMesh.new(); tele_tube.top_radius = 0.09; tele_tube.bottom_radius = 0.055; tele_tube.height = 1.45; tele_tube.radial_segments = 14; tele_tube.rings = 1
	var ttm := MeshInstance3D.new(); ttm.mesh = tele_tube; ttm.material_override = bronze_mat
	ttm.position = Vector3(-16.75, 8.15, 0.0); ttm.rotation_degrees = Vector3(0.0, 0.0, 62.0)
	add_child(ttm)
	var tb := StaticBody3D.new(); tb.collision_layer = 2; tb.collision_mask = 0; tb.position = Vector3(-16.6, 7.85, 0.0)
	var tcs := CollisionShape3D.new(); var tbox := BoxShape3D.new(); tbox.size = Vector3(1.6, 1.8, 1.6); tcs.shape = tbox; tb.add_child(tcs)
	tb.set_meta("interact_id", "binoculars"); tb.set_meta("interact_title", "Дивитись у бінокль (локація й гоночна траса)")
	add_child(tb)

	# Mansard Pendant Lights hung from Roof Ridge (Y=11.66)
	var m_rod := CylinderMesh.new(); m_rod.top_radius = 0.025; m_rod.bottom_radius = 0.025; m_rod.height = 1.85; m_rod.radial_segments = 8; m_rod.rings = 1
	var m_shd := CylinderMesh.new(); m_shd.top_radius = 0.16; m_shd.bottom_radius = 0.34; m_shd.height = 0.22; m_shd.radial_segments = 18; m_shd.rings = 1
	for mx in [-4.5, 3.0, 10.5]:
		var mr := MeshInstance3D.new(); mr.mesh = m_rod; mr.material_override = bronze_mat; mr.position = Vector3(mx, 10.72, 0.0); add_child(mr)
		var ms := MeshInstance3D.new(); ms.mesh = m_shd; ms.material_override = shade_mat; ms.position = Vector3(mx, 9.76, 0.0); add_child(ms)
		var ml := OmniLight3D.new()
		ml.position = Vector3(mx, 9.50, 0.0)
		ml.light_color = Color(1.0, 0.88, 0.68)
		ml.light_energy = 3.45
		ml.omni_range = 18.0
		ml.omni_attenuation = 1.12
		ml.shadow_bias = 0.085
		ml.shadow_normal_bias = 1.6
		ml.shadow_blur = 1.5
		add_child(ml)


func _build_casino_centerpiece() -> void:
	var table_root := Node3D.new()
	table_root.name = "CasinoRouletteTable"
	table_root.position = Vector3(0.0, 0.0, 0.2)
	add_child(table_root)
	_roulette_table = table_root

	var walnut_mat := _pbr_mat("american_walnut_veneer", Color(0.64, 0.49, 0.38), Vector3(2.0, 2.0, 1.0), 0.76, 0.05)
	var leather_mat := _pbr_mat("leather_fine", Color(0.56, 0.27, 0.21), Vector3(4.0, 1.5, 1.0), 0.80)
	var baize_mat := _textile_mat(null, Color(0.94, 0.98, 0.94), Vector3(4.0, 4.0, 1.0), 1.0, "casino_baize_felt")
	var bronze_mat := _pbr_mat("bronze_brushed", Color(0.92, 0.84, 0.72), Vector3(2.0, 2.0, 1.0), 0.92, 0.92, false, 0.75)
	var gold_line := _pbr_mat("gold_polished", Color(1.0, 0.94, 0.78), Vector3(2.0, 2.0, 1.0), 0.78, 0.96)

	var ped := CylinderMesh.new(); ped.top_radius = 0.52; ped.bottom_radius = 0.84; ped.height = 0.86; ped.radial_segments = 24; ped.rings = 1
	var ped_mi := MeshInstance3D.new(); ped_mi.mesh = ped; ped_mi.material_override = walnut_mat; ped_mi.position = Vector3(0, 0.43, 0)
	table_root.add_child(ped_mi)

	var rim := CylinderMesh.new(); rim.top_radius = 1.84; rim.bottom_radius = 1.78; rim.height = 0.14; rim.radial_segments = 32; rim.rings = 1
	var rim_mi := MeshInstance3D.new(); rim_mi.mesh = rim; rim_mi.material_override = walnut_mat; rim_mi.position = Vector3(0, 0.90, 0)
	table_root.add_child(rim_mi)

	var bumper := TorusMesh.new(); bumper.inner_radius = 1.72; bumper.outer_radius = 1.90; bumper.rings = 32; bumper.ring_segments = 10
	var bmp_mi := MeshInstance3D.new(); bmp_mi.mesh = bumper; bmp_mi.material_override = leather_mat; bmp_mi.position = Vector3(0, 0.97, 0)
	bmp_mi.scale = Vector3(1.0, 0.65, 1.0)
	table_root.add_child(bmp_mi)

	var felt := CylinderMesh.new(); felt.top_radius = 1.72; felt.bottom_radius = 1.72; felt.height = 0.04; felt.radial_segments = 32; felt.rings = 1
	var felt_mi := MeshInstance3D.new(); felt_mi.mesh = felt; felt_mi.material_override = baize_mat; felt_mi.position = Vector3(0, 0.96, 0)
	table_root.add_child(felt_mi)

	var felt_ring := TorusMesh.new(); felt_ring.inner_radius = 1.12; felt_ring.outer_radius = 1.15; felt_ring.rings = 28; felt_ring.ring_segments = 8
	var fr_mi := MeshInstance3D.new(); fr_mi.mesh = felt_ring; fr_mi.material_override = gold_line; fr_mi.position = Vector3(0, 0.985, 0)
	table_root.add_child(fr_mi)

	var bowl := CylinderMesh.new(); bowl.top_radius = 0.678; bowl.bottom_radius = 0.75; bowl.height = 0.14; bowl.radial_segments = 32; bowl.rings = 1
	var bowl_mi := MeshInstance3D.new(); bowl_mi.mesh = bowl; bowl_mi.material_override = walnut_mat; bowl_mi.position = Vector3(0, 1.03, 0)
	table_root.add_child(bowl_mi)

	var track_prof := [
		Vector2(0.554, 1.098), Vector2(0.554, 1.132), Vector2(0.618, 1.164),
		Vector2(0.630, 1.174), Vector2(0.636, 1.192), Vector2(0.642, 1.202),
		Vector2(0.664, 1.202), Vector2(0.674, 1.164), Vector2(0.678, 1.098),
		Vector2(0.554, 1.098)
	]
	var bt_st := SurfaceTool.new()
	bt_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const BT_SEGS: int = 48
	for bi: int in range(BT_SEGS):
		var a0 := float(bi) / float(BT_SEGS) * TAU
		var a1 := float(bi + 1) / float(BT_SEGS) * TAU
		var c0 := cos(a0); var s0 := sin(a0)
		var c1 := cos(a1); var s1 := sin(a1)
		var u0 := float(bi) / float(BT_SEGS) * 4.0
		var u1 := float(bi + 1) / float(BT_SEGS) * 4.0
		for pi: int in range(track_prof.size() - 1):
			var p0: Vector2 = track_prof[pi]
			var p1: Vector2 = track_prof[pi + 1]
			var v0 := float(pi) / float(track_prof.size() - 1) * 2.0
			var v1 := float(pi + 1) / float(track_prof.size() - 1) * 2.0
			var a := Vector3(c0 * p0.x, p0.y, s0 * p0.x)
			var b := Vector3(c0 * p1.x, p1.y, s0 * p1.x)
			var c := Vector3(c1 * p0.x, p0.y, s1 * p0.x)
			var d := Vector3(c1 * p1.x, p1.y, s1 * p1.x)
			bt_st.set_uv(Vector2(u0, v0)); bt_st.add_vertex(a)
			bt_st.set_uv(Vector2(u0, v1)); bt_st.add_vertex(b)
			bt_st.set_uv(Vector2(u1, v0)); bt_st.add_vertex(c)
			bt_st.set_uv(Vector2(u0, v1)); bt_st.add_vertex(b)
			bt_st.set_uv(Vector2(u1, v1)); bt_st.add_vertex(d)
			bt_st.set_uv(Vector2(u1, v0)); bt_st.add_vertex(c)
	bt_st.generate_normals()
	bt_st.generate_tangents()
	var bowl_track_mi := MeshInstance3D.new()
	bowl_track_mi.mesh = bt_st.commit()
	bowl_track_mi.material_override = walnut_mat
	table_root.add_child(bowl_track_mi)

	_roulette_wheel = Node3D.new()
	_roulette_wheel.position = Vector3(0, 1.11, 0)
	table_root.add_child(_roulette_wheel)

	var disk := CylinderMesh.new(); disk.top_radius = 0.55; disk.bottom_radius = 0.55; disk.height = 0.04; disk.radial_segments = 32; disk.rings = 1
	var disk_mi := MeshInstance3D.new(); disk_mi.mesh = disk; disk_mi.material_override = bronze_mat
	_roulette_wheel.add_child(disk_mi)

	var dial_vp := SubViewport.new()
	dial_vp.disable_3d = true
	dial_vp.size = Vector2i(512, 512)
	dial_vp.transparent_bg = true
	dial_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var dial_drawer := RouletteWheelDrawer.new()
	dial_drawer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dial_vp.add_child(dial_drawer)
	_roulette_wheel.add_child(dial_vp)

	var dial_quad := QuadMesh.new()
	dial_quad.size = Vector2(1.09, 1.09)
	var dial_mat := StandardMaterial3D.new()
	dial_mat.albedo_texture = dial_vp.get_texture()
	dial_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	dial_mat.alpha_scissor_threshold = 0.45
	dial_mat.roughness = 0.35
	dial_mat.metallic = 0.15
	dial_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var dial_mi := MeshInstance3D.new()
	dial_mi.mesh = dial_quad
	dial_mi.material_override = dial_mat
	dial_mi.position = Vector3(0, 0.022, 0)
	dial_mi.rotation_degrees.x = -90.0
	_roulette_wheel.add_child(dial_mi)

	var fret_mesh := BoxMesh.new(); fret_mesh.size = Vector3(0.140, 0.016, 0.005)
	for p_idx in range(37):
		var fa := (float(p_idx) - 0.5) * TAU / 37.0
		var fmi := MeshInstance3D.new(); fmi.mesh = fret_mesh; fmi.material_override = bronze_mat
		fmi.position = Vector3(cos(fa) * 0.420, 0.027, sin(fa) * 0.420)
		fmi.rotation.y = -fa
		_roulette_wheel.add_child(fmi)

	var stud_mesh := BoxMesh.new(); stud_mesh.size = Vector3(0.036, 0.016, 0.024)
	for d_idx in range(8):
		var da := float(d_idx) * TAU / 8.0
		var dmi := MeshInstance3D.new(); dmi.mesh = stud_mesh; dmi.material_override = bronze_mat
		dmi.transform = Transform3D(Basis(Vector3.UP, -da) * Basis(Vector3.BACK, 0.476), Vector3(cos(da) * 0.585, 1.154, sin(da) * 0.585))
		table_root.add_child(dmi)

	for k in range(4):
		var bar := BoxMesh.new(); bar.size = Vector3(0.42, 0.032, 0.032)
		var bar_mi := MeshInstance3D.new(); bar_mi.mesh = bar; bar_mi.material_override = bronze_mat
		bar_mi.position = Vector3(0, 0.065, 0); bar_mi.rotation.y = float(k) * PI * 0.25
		_roulette_wheel.add_child(bar_mi)

	var spire := CylinderMesh.new(); spire.top_radius = 0.018; spire.bottom_radius = 0.085; spire.height = 0.18; spire.radial_segments = 12; spire.rings = 1
	var spire_mi := MeshInstance3D.new(); spire_mi.mesh = spire; spire_mi.material_override = bronze_mat; spire_mi.position = Vector3(0, 0.11, 0)
	_roulette_wheel.add_child(spire_mi)

	var ball_mesh := SphereMesh.new(); ball_mesh.radius = 0.019; ball_mesh.height = 0.038; ball_mesh.radial_segments = 12; ball_mesh.rings = 6
	_roulette_ball = MeshInstance3D.new()
	_roulette_ball.name = "RouletteBall"
	_roulette_ball.mesh = ball_mesh
	_roulette_ball.material_override = _mat(Color(0.97, 0.95, 0.88), 0.14, 0.05)
	_roulette_ball.position = Vector3(0.43, 1.151, 0.0)
	table_root.add_child(_roulette_ball)

	_roulette_chips_root = Node3D.new()
	_roulette_chips_root.name = "RouletteChips"
	table_root.add_child(_roulette_chips_root)
	update_roulette_chips({})

	var stool_post := CylinderMesh.new(); stool_post.top_radius = 0.038; stool_post.bottom_radius = 0.045; stool_post.height = 0.64; stool_post.radial_segments = 10; stool_post.rings = 1
	var stool_base := CylinderMesh.new(); stool_base.top_radius = 0.22; stool_base.bottom_radius = 0.26; stool_base.height = 0.045; stool_base.radial_segments = 16; stool_base.rings = 1
	var foot_ring := TorusMesh.new(); foot_ring.inner_radius = 0.19; foot_ring.outer_radius = 0.215; foot_ring.rings = 18; foot_ring.ring_segments = 8
	var stool_shell := CylinderMesh.new(); stool_shell.top_radius = 0.255; stool_shell.bottom_radius = 0.235; stool_shell.height = 0.055; stool_shell.radial_segments = 18; stool_shell.rings = 1
	var stool_cushion := CylinderMesh.new(); stool_cushion.top_radius = 0.235; stool_cushion.bottom_radius = 0.250; stool_cushion.height = 0.085; stool_cushion.radial_segments = 18; stool_cushion.rings = 1
	var back_pad := BoxMesh.new(); back_pad.size = Vector3(0.42, 0.22, 0.08)

	for s_idx in range(4):
		var sa := float(s_idx) * TAU / 4.0 + 0.78
		var stool := Node3D.new()
		stool.position = Vector3(cos(sa) * 2.38, 0.0, sin(sa) * 2.38)
		stool.rotation.y = atan2(-cos(sa), -sin(sa))
		table_root.add_child(stool)
		var sba := MeshInstance3D.new(); sba.mesh = stool_base; sba.material_override = bronze_mat; sba.position = Vector3(0, 0.022, 0)
		var sp := MeshInstance3D.new(); sp.mesh = stool_post; sp.material_override = bronze_mat; sp.position = Vector3(0, 0.34, 0)
		var fr := MeshInstance3D.new(); fr.mesh = foot_ring; fr.material_override = bronze_mat; fr.position = Vector3(0, 0.24, 0)
		var sh := MeshInstance3D.new(); sh.mesh = stool_shell; sh.material_override = walnut_mat; sh.position = Vector3(0, 0.66, 0)
		var sc := MeshInstance3D.new(); sc.mesh = stool_cushion; sc.material_override = leather_mat; sc.position = Vector3(0, 0.72, 0)
		var bp := MeshInstance3D.new(); bp.mesh = back_pad; bp.material_override = leather_mat; bp.position = Vector3(0, 0.87, -0.22)
		var bbw := BoxMesh.new(); bbw.size = Vector3(0.45, 0.24, 0.04)
		var bwm := MeshInstance3D.new(); bwm.mesh = bbw; bwm.material_override = walnut_mat; bwm.position = Vector3(0, 0.87, -0.26)
		stool.add_child(sba); stool.add_child(sp); stool.add_child(fr); stool.add_child(sh); stool.add_child(sc); stool.add_child(bp); stool.add_child(bwm)

	var sb := StaticBody3D.new()
	sb.collision_layer = 3
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new(); cyl.radius = 2.0; cyl.height = 1.3
	cs.shape = cyl; cs.position = Vector3(0, 0.65, 0)
	sb.add_child(cs)
	sb.set_meta("interact_id", "roulette_spin")
	sb.set_meta("interact_title", "Грати в 3D Рулетку")
	table_root.add_child(sb)


func _build_casino_luxury_props() -> void:
	var bronze_mat := _pbr_mat("bronze_brushed", Color(0.92, 0.84, 0.72), Vector3(2.0, 2.0, 1.0), 0.95, 0.92, false, 0.75)
	var walnut_mat := _pbr_mat("american_walnut_veneer", Color(0.62, 0.46, 0.35), Vector3(2.0, 2.0, 1.0), 0.78, 0.05)
	var chrome_mat := _pbr_mat("steel_clean", Color(0.94, 0.96, 1.0), Vector3(2.0, 2.0, 1.0), 0.65, 0.96)
	var cord_mat := _textile_mat(null, Color(0.92, 0.84, 0.86), Vector3(2.0, 5.0, 1.0), 1.0, "velvet_crimson")
	var bezel_mat := _mat(Color(0.10, 0.08, 0.07), 0.35, 0.45)
	var header_glow := _mat(Color(0.85, 0.24, 0.20), 0.25, 0.0, Color(0.85, 0.20, 0.16), 0.95)

	var slot_ids := ["slot_left", "slot_right"]
	for idx_s: int in range(2):
		var sx: float = -5.8 if idx_s == 0 else 5.8
		var slot := Node3D.new()
		slot.position = Vector3(sx, 0.0, 7.2)
		slot.rotation.y = PI
		add_child(slot)
		_add_box_body(slot, Vector3(0.92, 1.90, 0.70), Vector3(0, 0.95, 0), walnut_mat, true)
		_add_box_body(slot, Vector3(0.98, 0.08, 0.74), Vector3(0, 1.92, 0), bronze_mat, false)
		_add_box_body(slot, Vector3(0.82, 0.50, 0.06), Vector3(0, 1.34, 0.345), bezel_mat, false)
		_add_box_body(slot, Vector3(0.78, 0.30, 0.06), Vector3(0, 1.74, 0.35), header_glow, false)

		var hdr_lbl := Label3D.new()
		hdr_lbl.text = "★ 777 ★"
		hdr_lbl.position = Vector3(0, 1.74, 0.388)
		hdr_lbl.pixel_size = 0.004
		hdr_lbl.font_size = 44
		hdr_lbl.modulate = Color(1.0, 0.92, 0.36)
		slot.add_child(hdr_lbl)

		var r_vp := SubViewport.new()
		r_vp.disable_3d = true
		r_vp.size = Vector2i(300, 160)
		r_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var r_drawer := SlotReelDrawer.new()
		r_drawer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		r_vp.add_child(r_drawer)
		slot.add_child(r_vp)

		var r_quad := QuadMesh.new()
		r_quad.size = Vector2(0.76, 0.44)
		var r_mat := StandardMaterial3D.new()
		r_mat.albedo_texture = r_vp.get_texture()
		r_mat.emission_enabled = true
		r_mat.emission_texture = r_vp.get_texture()
		r_mat.emission_energy_multiplier = 0.95
		r_mat.roughness = 0.22
		var r_mi := MeshInstance3D.new()
		r_mi.mesh = r_quad
		r_mi.material_override = r_mat
		r_mi.position = Vector3(0, 1.34, 0.382)
		slot.add_child(r_mi)

		_slot_states.append({
			"drawer": r_drawer,
			"vp": r_vp,
			"spinning": false,
			"timer": 0.0,
			"start_s": [0.0, 2.0, 4.0],
			"target_s": [0.0, 2.0, 4.0],
			"scroll": [0.0, 2.0, 4.0],
			"stops": [0.58, 1.04, 1.50],
			"locked": [true, true, true],
			"win_chips": 0,
			"win_msg": ""
		})

		var lever_pivot := Node3D.new(); lever_pivot.position = Vector3(0.52, 1.02, 0.0); slot.add_child(lever_pivot)
		var lever := CylinderMesh.new(); lever.top_radius = 0.022; lever.bottom_radius = 0.022; lever.height = 0.52; lever.radial_segments = 8; lever.rings = 1
		var lmi := MeshInstance3D.new(); lmi.mesh = lever; lmi.material_override = chrome_mat; lmi.position = Vector3(0.0, 0.24, 0.05); lmi.rotation_degrees.x = -22.0
		lever_pivot.add_child(lmi)
		var knob := SphereMesh.new(); knob.radius = 0.055; knob.height = 0.11; knob.radial_segments = 12; knob.rings = 6
		var kmi := MeshInstance3D.new(); kmi.mesh = knob; kmi.material_override = cord_mat; kmi.position = Vector3(0.0, 0.50, 0.15)
		lever_pivot.add_child(kmi)
		_slot_levers.append(lever_pivot)
		var slb := StaticBody3D.new(); slb.collision_layer = 2; slb.collision_mask = 0; slb.position = Vector3(0, 1.25, 0.25)
		var scs := CollisionShape3D.new(); var sbox := BoxShape3D.new(); sbox.size = Vector3(1.15, 1.8, 0.9); scs.shape = sbox; slb.add_child(scs)
		slb.set_meta("interact_id", slot_ids[idx_s]); slb.set_meta("interact_title", "Тягнути важіль (Однорукий бандит)")
		slot.add_child(slb)

	var post_mesh := CylinderMesh.new(); post_mesh.top_radius = 0.030; post_mesh.bottom_radius = 0.032; post_mesh.height = 0.90; post_mesh.radial_segments = 10; post_mesh.rings = 1
	var base_mesh := CylinderMesh.new(); base_mesh.top_radius = 0.13; base_mesh.bottom_radius = 0.15; base_mesh.height = 0.04; base_mesh.radial_segments = 14; base_mesh.rings = 1
	var cap_mesh := CylinderMesh.new(); cap_mesh.top_radius = 0.042; cap_mesh.bottom_radius = 0.034; cap_mesh.height = 0.045; cap_mesh.radial_segments = 10; cap_mesh.rings = 1
	var rope_mesh := CylinderMesh.new(); rope_mesh.top_radius = 0.020; rope_mesh.bottom_radius = 0.020; rope_mesh.height = 2.2; rope_mesh.radial_segments = 8; rope_mesh.rings = 1
	for side_x in [-2.65, 2.65]:
		for pz in [6.0, 8.2]:
			var pmi := MeshInstance3D.new(); pmi.mesh = post_mesh; pmi.material_override = bronze_mat; pmi.position = Vector3(side_x, 0.45, pz)
			var bmi := MeshInstance3D.new(); bmi.mesh = base_mesh; bmi.material_override = bronze_mat; bmi.position = Vector3(side_x, 0.02, pz)
			var cmi := MeshInstance3D.new(); cmi.mesh = cap_mesh; cmi.material_override = bronze_mat; cmi.position = Vector3(side_x, 0.92, pz)
			add_child(pmi); add_child(bmi); add_child(cmi)
		var rmi := MeshInstance3D.new(); rmi.mesh = rope_mesh; rmi.material_override = cord_mat
		rmi.position = Vector3(side_x, 0.74, 7.1)
		rmi.rotation_degrees.x = 90.0
		add_child(rmi)


func _build_chandeliers() -> void:
	var bronze_mat := _pbr_mat("bronze_brushed", Color(0.82, 0.74, 0.62), Vector3(2.0, 2.0, 1.0), 0.95, 0.92, false, 0.75)
	var shade_mat := _mat(Color(0.98, 0.91, 0.76), 0.55, 0.0, Color(0.98, 0.82, 0.54), 0.78)
	var crystal_mat := _glass_pbr("crystal_gem", Color(0.92, 0.96, 1.0, 0.52), Vector3(2.0, 2.0, 1.0), 0.75, 0.15, 0.92)

	for cz in [-3.0, 3.0]:
		var ch := Node3D.new()
		ch.position = Vector3(0.0, 5.90, cz)
		add_child(ch)

		var rod := CylinderMesh.new(); rod.top_radius = 0.032; rod.bottom_radius = 0.032; rod.height = 1.25; rod.radial_segments = 10; rod.rings = 1
		var rmi := MeshInstance3D.new(); rmi.mesh = rod; rmi.material_override = bronze_mat; rmi.position = Vector3(0, -0.35, 0)
		ch.add_child(rmi)

		var ring_outer := TorusMesh.new(); ring_outer.inner_radius = 0.84; ring_outer.outer_radius = 0.92; ring_outer.rings = 24; ring_outer.ring_segments = 8
		var ro_mi := MeshInstance3D.new(); ro_mi.mesh = ring_outer; ro_mi.material_override = bronze_mat; ro_mi.position = Vector3(0, -0.92, 0)
		ch.add_child(ro_mi)

		var ring_inner := TorusMesh.new(); ring_inner.inner_radius = 0.42; ring_inner.outer_radius = 0.48; ring_inner.rings = 20; ring_inner.ring_segments = 8
		var ri_mi := MeshInstance3D.new(); ri_mi.mesh = ring_inner; ri_mi.material_override = bronze_mat; ri_mi.position = Vector3(0, -1.20, 0)
		ch.add_child(ri_mi)

		var shade_mesh := CylinderMesh.new(); shade_mesh.top_radius = 0.045; shade_mesh.bottom_radius = 0.075; shade_mesh.height = 0.15; shade_mesh.radial_segments = 12; shade_mesh.rings = 1
		var drop_mesh := CylinderMesh.new(); drop_mesh.top_radius = 0.016; drop_mesh.bottom_radius = 0.004; drop_mesh.height = 0.12; drop_mesh.radial_segments = 8; drop_mesh.rings = 1
		for b in range(8):
			var a := float(b) * TAU / 8.0
			var smi := MeshInstance3D.new(); smi.mesh = shade_mesh; smi.material_override = shade_mat
			smi.position = Vector3(cos(a) * 0.88, -0.78, sin(a) * 0.88)
			ch.add_child(smi)
			var cmi := MeshInstance3D.new(); cmi.mesh = drop_mesh; cmi.material_override = crystal_mat
			cmi.position = Vector3(cos(a) * 0.88, -1.03, sin(a) * 0.88)
			ch.add_child(cmi)

		var light := OmniLight3D.new()
		light.position = Vector3(0, -1.25, 0)
		light.light_color = Color(1.0, 0.88, 0.70)
		light.light_energy = 3.65
		light.omni_range = 20.0
		light.omni_attenuation = 1.15
		light.shadow_bias = 0.045
		light.shadow_blur = 1.5
		light.distance_fade_enabled = true
		light.distance_fade_begin = 26.0
		light.distance_fade_shadow = 20.0
		light.distance_fade_length = 8.0
		ch.add_child(light)
		_disco_lights.append(light)
		if cz < 0.0:
			_arch_shadow_lights.append(light)


func _build_all_paintings() -> void:
	var bronze_mat := _pbr_mat("bronze_brushed", Color(0.90, 0.82, 0.70), Vector3(2.0, 2.0, 1.0), 0.96, 0.92, false, 0.75)
	var walnut_mat := _pbr_mat("american_walnut_veneer", Color(0.54, 0.40, 0.30), Vector3(1.5, 1.5, 1.0), 0.84)
	var oak := _pbr_mat("oak_wood", Color(0.76, 0.66, 0.56), Vector3(1.0, 2.0, 1.0), 0.88)
	var painting_shader := load("res://shaders/painting_canvas.gdshader") as Shader

	for spec in PAINTING_SPECS:
		var p_node := Node3D.new()
		p_node.name = "Painting_" + str(spec["id"])
		p_node.position = spec["pos"] as Vector3
		p_node.rotation.y = float(spec["yaw"])
		add_child(p_node)

		var frame_w := 2.78
		var frame_h := 1.88
		var bar_t := 0.14
		_add_box_body(p_node, Vector3(frame_w, bar_t, 0.12), Vector3(0, frame_h * 0.5, 0.04), bronze_mat, false)
		_add_box_body(p_node, Vector3(frame_w, bar_t, 0.12), Vector3(0, -frame_h * 0.5, 0.04), bronze_mat, false)
		_add_box_body(p_node, Vector3(bar_t, frame_h, 0.12), Vector3(-frame_w * 0.5, 0, 0.04), bronze_mat, false)
		_add_box_body(p_node, Vector3(bar_t, frame_h, 0.12), Vector3(frame_w * 0.5, 0, 0.04), bronze_mat, false)
		_add_box_body(p_node, Vector3(frame_w - 0.18, frame_h - 0.18, 0.05), Vector3(0, 0, 0.01), walnut_mat, false)

		var highlight_mat := _mat(Color(0.85, 0.68, 0.30), 0.25, 0.8, Color(0.95, 0.78, 0.34), 0.0)
		var rim_mesh := BoxMesh.new(); rim_mesh.size = Vector3(frame_w + 0.08, frame_h + 0.08, 0.04)
		var rim_mi := MeshInstance3D.new()
		rim_mi.mesh = rim_mesh; rim_mi.material_override = highlight_mat; rim_mi.position = Vector3(0, 0, -0.01)
		rim_mi.set_meta("no_batch", true)
		p_node.add_child(rim_mi)

		_add_box_body(p_node, Vector3(0.95, 0.045, 0.06), Vector3(0, frame_h * 0.5 + 0.18, 0.24), bronze_mat, false)

		var vp := SubViewport.new()
		vp.disable_3d = true
		vp.size = Vector2i(256, 160)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		vp.transparent_bg = false
		p_node.add_child(vp)

		var drawer := PaintingCanvasDrawer.new()
		drawer.game_id = str(spec["id"])
		vp.add_child(drawer)
		drawer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

		var canvas_mat := ShaderMaterial.new()
		canvas_mat.shader = painting_shader
		canvas_mat.set_shader_parameter("canvas_tex", vp.get_texture())
		canvas_mat.set_shader_parameter("color_mix", 0.0)
		canvas_mat.set_shader_parameter("blur_amount", 2.2)
		canvas_mat.set_shader_parameter("emission_strength", 0.38)

		var canvas_quad := QuadMesh.new()
		canvas_quad.size = Vector2(2.44, 1.54)
		var canvas_mi := MeshInstance3D.new()
		canvas_mi.mesh = canvas_quad; canvas_mi.material_override = canvas_mat; canvas_mi.position = Vector3(0, 0, 0.05)
		p_node.add_child(canvas_mi)

		_add_box_body(p_node, Vector3(1.26, 0.22, 0.04), Vector3(0, -1.16, 0.03), bronze_mat, false)
		var p_title := ConfigManager.t("g_" + str(spec["id"]), str(spec["title"]))
		var lbl3d := Label3D.new()
		lbl3d.font = ConfigManager.get_ui_font()
		lbl3d.text = p_title
		lbl3d.position = Vector3(0, -1.16, 0.06)
		lbl3d.pixel_size = 0.0045
		lbl3d.font_size = 34
		lbl3d.modulate = Color(0.12, 0.07, 0.02)
		lbl3d.outline_size = 0
		p_node.add_child(lbl3d)

		var lamp := OmniLight3D.new()
		lamp.position = Vector3(0, 1.08, 0.42)
		lamp.light_color = Color(1.0, 0.88, 0.70)
		lamp.light_energy = 0.52
		lamp.omni_range = 3.8
		lamp.shadow_enabled = false
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 6.0
		lamp.distance_fade_length = 2.5
		p_node.add_child(lamp)
		_painting_lamps.append(lamp)

		var area := StaticBody3D.new()
		area.collision_layer = 2
		area.collision_mask = 0
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new(); bs.size = Vector3(2.85, 2.0, 0.25)
		cs.shape = bs
		area.add_child(cs)
		area.set_meta("painting_id", str(spec["id"]))
		p_node.add_child(area)

		if bool(spec.get("easel", false)):
			# Solid oak A-frame Artist Tripod ("тринога") reaching down to Basement floor (-4.0, -1.72 local)
			for side_x: float in [-0.52, 0.52]:
				var leg := Node3D.new()
				leg.position = Vector3(side_x * 0.72, -0.78, -0.04)
				leg.rotation = Vector3(-0.08, 0.0, side_x * 0.20)
				_add_box_body(leg, Vector3(0.08, 2.02, 0.08), Vector3.ZERO, oak, false)
				p_node.add_child(leg)
			var back_leg := Node3D.new()
			back_leg.position = Vector3(0.0, -0.62, -0.44)
			back_leg.rotation.x = -0.34
			_add_box_body(back_leg, Vector3(0.08, 2.38, 0.08), Vector3.ZERO, oak, false)
			p_node.add_child(back_leg)
			_add_box_body(p_node, Vector3(2.15, 0.09, 0.18), Vector3(0.0, -0.98, 0.04), oak, false)
			_add_box_body(p_node, Vector3(0.26, 0.14, 0.14), Vector3(0.0, 1.02, 0.02), bronze_mat, false)
			# Floor collider so player walks cleanly around tripods without blocking Layer-2 raycast
			var f_sb := StaticBody3D.new(); f_sb.collision_layer = 1; f_sb.position = Vector3(0.0, -1.10, -0.20)
			var f_cs := CollisionShape3D.new(); var f_b := BoxShape3D.new(); f_b.size = Vector3(1.4, 1.2, 0.85); f_cs.shape = f_b; f_sb.add_child(f_cs)
			p_node.add_child(f_sb)

		paintings.append({
			"id": str(spec["id"]),
			"title": p_title,
			"node": p_node,
			"collider": area,
			"highlight_mat": highlight_mat,
			"canvas_mat": canvas_mat,
			"viewport": vp,
			"plaque_lbl": lbl3d
		})
		_preview_drawer_nodes.append({"drawer": drawer, "vp": vp, "y": float(spec["pos"].y), "pos": spec["pos"]})


func _build_roof_searchlights() -> void:
	var housing_mat := _pbr_mat("steel_brushed", Color(0.32, 0.34, 0.38), Vector3(1.5, 1.5, 1.0), 0.85, 0.90)
	var beam_shader := load("res://shaders/searchlight_beam.gdshader") as Shader

	var roof_configs := [
		{"pos": Vector3(-18.2, 6.80, -7.8), "color": Color(1.0, 0.92, 0.66), "speed_x": 0.65, "speed_y": 0.42, "phase": 0.0},
		{"pos": Vector3(0.0, 11.82, 0.0), "color": Color(0.75, 0.92, 1.0), "speed_x": 0.52, "speed_y": 0.58, "phase": 2.1},
		{"pos": Vector3(-18.2, 6.80, 7.8), "color": Color(1.0, 0.84, 0.56), "speed_x": 0.72, "speed_y": 0.36, "phase": 4.2}
	]

	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 7.5
	cone_mesh.bottom_radius = 0.35
	cone_mesh.height = 70.0
	cone_mesh.radial_segments = 16
	cone_mesh.cap_top = false
	cone_mesh.cap_bottom = false

	for idx in range(roof_configs.size()):
		var cfg: Dictionary = roof_configs[idx]
		var base := Node3D.new()
		base.name = "RoofSearchlight_%d" % idx
		base.position = cfg["pos"]
		add_child(base)

		var ped := CylinderMesh.new(); ped.top_radius = 0.35; ped.bottom_radius = 0.45; ped.height = 0.45
		var pmi := MeshInstance3D.new(); pmi.mesh = ped; pmi.material_override = housing_mat
		base.add_child(pmi)

		var turret := Node3D.new()
		turret.position = Vector3(0, 0.35, 0)
		base.add_child(turret)

		var drum := CylinderMesh.new(); drum.top_radius = 0.38; drum.bottom_radius = 0.36; drum.height = 0.65
		var dmi := MeshInstance3D.new(); dmi.mesh = drum; dmi.material_override = housing_mat; dmi.position = Vector3(0, 0.2, 0)
		turret.add_child(dmi)

		var l_mat := _mat(Color(0.32, 0.32, 0.34), 0.12, 0.05, Color(1.0, 0.92, 0.65), 0.0)
		var lens := CylinderMesh.new(); lens.top_radius = 0.34; lens.bottom_radius = 0.34; lens.height = 0.06
		var lmi := MeshInstance3D.new(); lmi.mesh = lens; lmi.material_override = l_mat; lmi.position = Vector3(0, 0.53, 0)
		turret.add_child(lmi)

		var beam_mat := ShaderMaterial.new()
		beam_mat.shader = beam_shader
		beam_mat.set_shader_parameter("beam_color", cfg["color"])
		beam_mat.set_shader_parameter("intensity", 0.35)

		var beam := MeshInstance3D.new()
		beam.mesh = cone_mesh
		beam.material_override = beam_mat
		beam.position = Vector3(0, 35.4, 0)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.visible = false
		turret.add_child(beam)

		var spot := SpotLight3D.new()
		spot.position = Vector3(0, 0.6, 0)
		spot.rotation_degrees.x = 90.0
		spot.light_color = cfg["color"]
		spot.light_energy = 5.0
		spot.spot_range = 85.0
		spot.spot_angle = 18.0
		spot.shadow_enabled = false
		spot.visible = false
		turret.add_child(spot)

		_searchlights.append({
			"turret": turret,
			"spot": spot,
			"beam": beam,
			"beam_mat": beam_mat,
			"lens_mat": l_mat,
			"speed_x": float(cfg["speed_x"]),
			"speed_y": float(cfg["speed_y"]),
			"phase": float(cfg["phase"])
		})


func set_searchlights_active(active: bool, darkness: float = 1.0) -> void:
	_searchlights_active = active
	var k := clampf(darkness, 0.0, 1.0) if active else 0.0
	for sl: Dictionary in _searchlights:
		var spot := sl["spot"] as SpotLight3D
		var beam := sl["beam"] as MeshInstance3D
		var bmat := sl["beam_mat"] as ShaderMaterial
		var lmat := sl["lens_mat"] as StandardMaterial3D
		spot.visible = active
		spot.light_energy = 5.5 * k
		beam.visible = active
		bmat.set_shader_parameter("intensity", 0.38 * k)
		lmat.emission_energy_multiplier = 3.2 * k if active else 0.0
		lmat.albedo_color = Color(1.0, 0.96, 0.80) if active else Color(0.32, 0.32, 0.34)


func _build_interior_reflection_probe() -> void:
	_casino_probe = ReflectionProbe.new()
	_casino_probe.name = "CasinoReflectionProbe"
	_casino_probe.size = Vector3(44.0, 22.0, 22.0)
	_casino_probe.position = Vector3(0.0, 4.2, 0.0)
	_casino_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_casino_probe.box_projection = true
	_casino_probe.interior = true
	_casino_probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	_casino_probe.ambient_color = Color(0.32, 0.28, 0.22)
	_casino_probe.ambient_color_energy = 0.92
	_casino_probe.intensity = 1.25
	_casino_probe.enable_shadows = int(ConfigManager.graphics.get("shadows", 3)) >= 2
	add_child(_casino_probe)


func _is_dynamic_subtree(node: Node) -> bool:
	if not (node is Node3D):
		return false
	return node == _roulette_wheel or node == _roulette_ball or node == _roulette_chips_root or node == _vault_door_left or node == _vault_door_right or _slot_levers.has(node) or node.name.begins_with("RoofSearchlight")


func _collect_batch_candidates(node: Node, out: Array[MeshInstance3D]) -> void:
	for ch in node.get_children():
		if _is_dynamic_subtree(ch):
			continue
		if ch is MeshInstance3D:
			var mi := ch as MeshInstance3D
			if mi.visible and mi.mesh != null and mi.material_override != null and not (mi.mesh is QuadMesh) and not mi.has_meta("no_batch"):
				out.append(mi)
		elif ch.get_class() == "Node3D":
			_collect_batch_candidates(ch, out)


func _batch_static_meshes() -> void:
	_batch_root_static_meshes(self)
	if is_instance_valid(_lab_stair_tunnel):
		_batch_root_static_meshes(_lab_stair_tunnel)


func _batch_root_static_meshes(root_node: Node3D) -> void:
	var candidates: Array[MeshInstance3D] = []
	_collect_batch_candidates(root_node, candidates)
	var buckets: Dictionary = {}
	var to_free: Array[MeshInstance3D] = []
	var self_inv := root_node.global_transform.affine_inverse()

	for mi in candidates:
		var mat := mi.material_override
		var ltf := self_inv * mi.global_transform
		var lp := ltf.origin
		var sz := mi.get_aabb().size
		var max_dim := maxf(maxf(sz.x, sz.y), sz.z)
		var zone := "S" if (lp.z < -7.5 and lp.y < -1.2) else ("B" if lp.y < -0.2 else ("M" if lp.y > 6.6 else ("W" if lp.x < -8.8 else ("E" if lp.x > 8.8 else "C"))))
		var sh_tag := 1 if max_dim >= 1.15 else 0
		var key := "%s_%d_%d" % [zone, sh_tag, mat.get_instance_id()]
		if not buckets.has(key):
			buckets[key] = {"mat": mat, "shadow": sh_tag == 1, "items": []}
		(buckets[key]["items"] as Array).append({"mesh": mi.mesh, "tf": ltf, "mi": mi})

	for key in buckets.keys():
		var b: Dictionary = buckets[key]
		var items: Array = b["items"]
		if items.size() < 2:
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for it: Dictionary in items:
			var sm: Mesh = it["mesh"]
			var tf: Transform3D = it["tf"]
			for s: int in range(sm.get_surface_count()):
				st.append_from(sm, s, tf)
		var merged := st.commit()
		if merged and merged.get_surface_count() > 0:
			var bmi := MeshInstance3D.new()
			bmi.name = "Batched_" + str(key)
			bmi.mesh = merged
			bmi.material_override = b["mat"]
			bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(b["shadow"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root_node.add_child(bmi)
			for it: Dictionary in items:
				to_free.append(it["mi"] as MeshInstance3D)

	for mi in to_free:
		if is_instance_valid(mi):
			var p := mi.get_parent()
			if p:
				p.remove_child(mi)
			mi.free()


func _build_interior_gi_and_decals() -> void:
	_casino_voxel_gi = VoxelGI.new()
	_casino_voxel_gi.name = "CasinoVoxelGI"
	_casino_voxel_gi.size = Vector3(44.0, 20.0, 22.0)
	_casino_voxel_gi.position = Vector3(0.0, 3.8, 0.0)
	_casino_voxel_gi.subdiv = VoxelGI.SUBDIV_64
	var gi_data := VoxelGIData.new()
	gi_data.interior = true
	gi_data.energy = 0.88
	gi_data.dynamic_range = 1.8
	gi_data.propagation = 0.55
	gi_data.bias = 1.4
	gi_data.normal_bias = 0.9
	_casino_voxel_gi.data = gi_data
	add_child(_casino_voxel_gi)
	if not ConfigManager.is_compatibility_renderer() and DisplayServer.get_name() != "headless" and RenderingServer.get_rendering_device() != null and int(ConfigManager.graphics.get("gi_quality", 0)) >= 1:
		call_deferred(&"_bake_voxel_gi")

	var ent_img := Image.create(256, 128, false, Image.FORMAT_RGBA8)
	for y: int in range(128):
		for x: int in range(256):
			var nx := (float(x) / 255.0 - 0.5) * 2.0
			var ny := (float(y) / 127.0 - 0.5) * 2.0
			var d := Vector2(nx * 0.72, ny).length()
			var col := Color(0, 0, 0, 0)
			if d < 0.94:
				if d > 0.86 or (d > 0.74 and d < 0.79):
					col = Color(0.86, 0.68, 0.24, 0.88)
				else:
					col = Color(0.32, 0.05, 0.07, 0.82)
			ent_img.set_pixel(x, y, col)
	ent_img.generate_mipmaps()
	var ent_decal := Decal.new()
	ent_decal.name = "CasinoEntranceDecal"
	ent_decal.texture_albedo = ImageTexture.create_from_image(ent_img)
	ent_decal.size = Vector3(4.2, 0.35, 2.2)
	ent_decal.position = Vector3(0.0, 0.10, 8.2)
	ent_decal.upper_fade = 0.08
	ent_decal.lower_fade = 0.08
	ent_decal.albedo_mix = 0.88
	add_child(ent_decal)


func _bake_voxel_gi() -> void:
	if is_instance_valid(_casino_voxel_gi) and not _voxel_gi_baked:
		_voxel_gi_baked = true
		_casino_voxel_gi.bake(self)


func set_upper_floor_shadows_enabled(allow: bool) -> void:
	if _upper_shadows_allowed == allow:
		return
	_upper_shadows_allowed = allow
	_apply_lighting_quality()


func _apply_lighting_quality() -> void:
	var shadow_tier := int(ConfigManager.graphics.get("shadows", 1))
	var gi_tier := int(ConfigManager.graphics.get("gi_quality", 0))
	var enable_arch_shadows := (shadow_tier >= 2) and _upper_shadows_allowed
	for l: OmniLight3D in _arch_shadow_lights:
		if is_instance_valid(l):
			l.shadow_enabled = enable_arch_shadows
	if is_instance_valid(_casino_probe):
		_casino_probe.enable_shadows = (shadow_tier >= 2)
	if is_instance_valid(_casino_voxel_gi):
		var use_gi := (not ConfigManager.is_compatibility_renderer()) and (gi_tier >= 1)
		_casino_voxel_gi.visible = use_gi
		if use_gi and not _voxel_gi_baked and DisplayServer.get_name() != "headless" and RenderingServer.get_rendering_device() != null:
			call_deferred(&"_bake_voxel_gi")


func set_highlighted_painting(painting_id: String) -> void:
	for p in paintings:
		var hm: StandardMaterial3D = p["highlight_mat"]
		var active := str(p["id"]) == painting_id
		hm.emission_energy_multiplier = 1.6 if active else 0.0


func set_painting_transition(painting_id: String, color_mix: float, blur_amount: float) -> void:
	var info := get_painting_by_id(painting_id)
	if info.is_empty():
		return
	var cm: ShaderMaterial = info["canvas_mat"]
	cm.set_shader_parameter("color_mix", color_mix)
	cm.set_shader_parameter("blur_amount", blur_amount)
	var vp := info.get("viewport") as SubViewport
	if vp:
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func get_painting_by_id(painting_id: String) -> Dictionary:
	for p in paintings:
		if str(p["id"]) == painting_id:
			return p
	return {}


func trigger_slot(idx: int) -> String:
	if idx < 0 or idx >= _slot_states.size():
		return ""
	var st: Dictionary = _slot_states[idx]
	if bool(st["spinning"]):
		return ConfigManager.t("slot_busy")
	_slot_pulls[idx] = 1.0
	AudioSfx.play_slot_spin()

	var roll := randi() % 20
	var targets: Array = [0, 0, 0]
	var win_chips := 0
	var win_msg := ""
	if roll == 0:
		targets = [0, 0, 0]
		win_chips = 500
		win_msg = ConfigManager.t("slot_777")
	elif roll <= 2:
		targets = [3, 3, 3]
		win_chips = 250
		win_msg = ConfigManager.t("slot_diamond")
	elif roll <= 5:
		targets = [1, 1, 1]
		win_chips = 120
		win_msg = ConfigManager.t("slot_cherry")
	elif roll <= 9:
		targets = [2, 2, 2]
		win_chips = 80
		win_msg = ConfigManager.t("slot_bell")
	elif roll <= 12:
		targets = [4, 4, 4]
		win_chips = 60
		win_msg = ConfigManager.t("slot_star")
	elif roll <= 15:
		var m := randi() % 4 + 1
		var other := (m + 2) % 6
		targets = [m, m, other]
		win_chips = 25
		win_msg = ConfigManager.t("slot_pair")
	else:
		var s0 := randi() % 6
		var s1 := (s0 + 1 + randi() % 2) % 6
		var s2 := (s1 + 1 + randi() % 2) % 6
		targets = [s0, s1, s2]
		win_chips = 0
		win_msg = ConfigManager.t("slot_lose")

	var cur_scrolls: Array = st["scroll"]
	var start_s: Array = []
	var target_s: Array = []
	for r in range(3):
		var c := float(cur_scrolls[r])
		start_s.append(c)
		var base_cycle := floorf(c / 6.0) * 6.0 + float(18 + r * 12)
		var ts := base_cycle + float(targets[r])
		if ts <= c + 6.0:
			ts += 6.0
		target_s.append(ts)

	st["spinning"] = true
	st["timer"] = 0.0
	st["start_s"] = start_s
	st["target_s"] = target_s
	st["locked"] = [false, false, false]
	st["win_chips"] = win_chips
	st["win_msg"] = win_msg
	var drawer: SlotReelDrawer = st["drawer"]
	drawer.win_flash = 0.0
	var vp: SubViewport = st["vp"]
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	return ConfigManager.t("slot_pull")


func is_slot_spinning(idx: int) -> bool:
	if idx < 0 or idx >= _slot_states.size():
		return false
	return bool(_slot_states[idx]["spinning"])


func get_roulette_table() -> Node3D:
	return _roulette_table


func is_roulette_spinning() -> bool:
	return _roulette_spinning


func update_roulette_chips(bets: Dictionary) -> void:
	if _roulette_chips_root == null:
		return
	for ch in _roulette_chips_root.get_children():
		_roulette_chips_root.remove_child(ch)
		ch.queue_free()
	var chip_cols := [Color(0.68, 0.14, 0.16), Color(0.14, 0.28, 0.56), Color(0.76, 0.62, 0.24), Color(0.12, 0.48, 0.28), Color(0.16, 0.16, 0.18)]
	var active_keys := bets.keys()
	if active_keys.is_empty():
		for i in range(8):
			var ang := float(i) * TAU / 8.0 + 0.22
			var stack_h := 0.045 + float(i % 3) * 0.022
			var chip := CylinderMesh.new(); chip.top_radius = 0.042; chip.bottom_radius = 0.042; chip.height = stack_h
			var cm := MeshInstance3D.new(); cm.mesh = chip; cm.material_override = _mat(chip_cols[i % chip_cols.size()], 0.45)
			cm.position = Vector3(cos(ang) * 1.32, 0.985 + stack_h * 0.5, sin(ang) * 1.32)
			_roulette_chips_root.add_child(cm)
		return
	var idx := 0
	for k in active_keys:
		var amt := int(bets[k])
		if amt <= 0:
			continue
		var col_idx := clampi(amt / 50, 0, chip_cols.size() - 1)
		var stack_cnt := clampi(1 + amt / 25, 1, 7)
		var stack_h := float(stack_cnt) * 0.015
		var ang := 0.55 + float(idx % 10) * 0.42 + floorf(float(idx) / 10.0) * 0.18
		var rad := 1.24 + float(idx % 3) * 0.14
		var chip := CylinderMesh.new(); chip.top_radius = 0.042; chip.bottom_radius = 0.042; chip.height = stack_h
		var cm := MeshInstance3D.new(); cm.mesh = chip; cm.material_override = _mat(chip_cols[col_idx], 0.38, 0.12)
		cm.position = Vector3(cos(ang) * rad, 0.985 + stack_h * 0.5, sin(ang) * rad)
		_roulette_chips_root.add_child(cm)
		idx += 1


func start_roulette_spin() -> int:
	if _roulette_spinning:
		return -1
	_roulette_target_idx = randi() % 37
	_roulette_target_num = int(EURO_WHEEL[_roulette_target_idx])
	_roulette_spinning = true
	_roulette_spin_t = 0.0
	_roulette_boost = 0.0
	_roulette_last_tick_step = -1
	_roulette_last_tick_t = -1.0
	AudioSfx.play_slot_spin()
	return _roulette_target_num


func trigger_roulette() -> String:
	var n := start_roulette_spin()
	if n < 0:
		return ConfigManager.t("r_busy_toast")
	var col := ConfigManager.t("r_zero") if n == 0 else ((ConfigManager.t("r_red") if (n in RED_NUMS) else ConfigManager.t("r_black")) % n)
	return ConfigManager.t("r_spin_toast") % col


func toggle_disco() -> bool:
	_disco_mode = not _disco_mode
	if not _disco_mode:
		for dl: OmniLight3D in _disco_lights:
			if dl: dl.light_color = Color(1.0, 0.88, 0.70)
	AudioSfx.play_race_lap()
	return _disco_mode


func is_disco_enabled() -> bool:
	return _disco_mode


func set_disco_enabled(enabled: bool) -> void:
	if _disco_mode != enabled:
		_disco_mode = enabled
		if not _disco_mode:
			for dl: OmniLight3D in _disco_lights:
				if dl: dl.light_color = Color(1.0, 0.88, 0.70)


func get_save_state() -> Dictionary:
	return {
		"disco_mode": _disco_mode,
		"wheel_yaw": _roulette_wheel.rotation.y if _roulette_wheel else 0.0,
		"target_idx": _roulette_target_idx,
		"target_num": _roulette_target_num,
		"preview_time": _preview_time,
	}


func apply_save_state(st: Dictionary) -> void:
	set_disco_enabled(bool(st.get("disco_mode", false)))
	_preview_time = float(st.get("preview_time", 0.0))
	_roulette_spinning = false
	_roulette_boost = 0.0
	_roulette_target_idx = clampi(int(st.get("target_idx", 0)), 0, 36)
	_roulette_target_num = int(st.get("target_num", 0))
	if _roulette_wheel:
		_roulette_wheel.rotation.y = float(st.get("wheel_yaw", 0.0))
		if _roulette_ball and _roulette_table:
			var pa := float(_roulette_target_idx) * TAU / 37.0
			_roulette_ball.position = _roulette_wheel.transform * Vector3(cos(pa) * 0.43, 0.041, sin(pa) * 0.43)
	for sl: Dictionary in _searchlights:
		var t_node: Node3D = sl["turret"]
		if is_instance_valid(t_node):
			var ph := float(sl["phase"])
			t_node.rotation.y = sin(_preview_time * float(sl["speed_y"]) + ph) * 1.35
			t_node.rotation.x = 0.24 + cos(_preview_time * float(sl["speed_x"]) + ph) * 0.28
			t_node.rotation.z = sin(_preview_time * float(sl["speed_x"]) * 0.8 + ph) * 0.24


func _process(delta: float) -> void:
	var target_open := 1.0 if _vault_door_unlocked else 0.0
	if not is_equal_approx(_vault_door_open_t, target_open):
		_vault_door_open_t = move_toward(_vault_door_open_t, target_open, delta * 0.85)
		_apply_vault_door_positions()
	var cam_chk := get_viewport().get_camera_3d()
	var near_casino := (cam_chk == null) or (cam_chk.global_position.distance_squared_to(global_position) < 8100.0)
	var want_roulette_tick := near_casino or _roulette_spinning
	if _roulette_wheel and want_roulette_tick:
		if _roulette_spinning:
			_roulette_spin_t += delta
			var u := clampf(_roulette_spin_t / _roulette_spin_dur, 0.0, 1.0)
			var w_speed := 0.55
			if u < 0.07:
				w_speed = lerpf(0.55, 3.85, smoothstep(0.0, 0.07, u))
			else:
				var decel_u := (u - 0.07) / 0.93
				w_speed = lerpf(3.85, 0.55, 1.0 - pow(1.0 - decel_u, 1.85))
			_roulette_wheel.rotate_y(delta * w_speed)
			var pa := float(_roulette_target_idx) * TAU / 37.0
			var b_u := minf(_roulette_spin_t / (_roulette_spin_dur * 0.86), 1.0)
			var rel_ang := pa - pow(1.0 - b_u, 2.1) * (5.0 * TAU)
			var b_rad := 0.430
			var b_y := 0.041
			if b_u < 0.58:
				var track_u := b_u / 0.58
				b_rad = lerpf(0.612, 0.576, track_u * track_u)
				var apron_y := lerpf(1.132, 1.164, clampf((b_rad - 0.556) / 0.062, 0.0, 1.0))
				b_y = (apron_y + 0.020) - 1.11
			elif b_u < 1.0:
				var drop_u := (b_u - 0.58) / 0.42
				b_rad = lerpf(0.576, 0.430, 1.0 - pow(1.0 - drop_u, 1.75))
				b_y = lerpf(0.052, 0.041, drop_u) + absf(sin(drop_u * PI * 3.0)) * (1.0 - drop_u) * 0.022
			if b_u < 0.99:
				var tick_step := int(floor(rel_ang / (TAU / 37.0)))
				if tick_step != _roulette_last_tick_step and (_roulette_spin_t - _roulette_last_tick_t) >= 0.055:
					_roulette_last_tick_step = tick_step
					_roulette_last_tick_t = _roulette_spin_t
					AudioSfx.play_ui_click()
			if _roulette_ball and _roulette_table:
				_roulette_ball.position = _roulette_wheel.transform * Vector3(cos(rel_ang) * b_rad, b_y, sin(rel_ang) * b_rad)
			if _roulette_spin_t >= _roulette_spin_dur:
				_roulette_spinning = false
				_roulette_boost = 0.0
				roulette_spin_finished.emit(_roulette_target_num)
		else:
			_roulette_boost = maxf(0.0, _roulette_boost - delta * 3.8)
			_roulette_wheel.rotate_y(delta * (0.55 + _roulette_boost))
			if _roulette_ball and _roulette_table:
				var pa := float(_roulette_target_idx) * TAU / 37.0
				_roulette_ball.position = _roulette_wheel.transform * Vector3(cos(pa) * 0.430, 0.041, sin(pa) * 0.430)

	for si: int in range(_slot_levers.size()):
		if _slot_pulls[si] > 0.0:
			_slot_pulls[si] = maxf(0.0, _slot_pulls[si] - delta * 2.2)
			_slot_levers[si].rotation_degrees.x = sin(_slot_pulls[si] * PI) * 58.0

	for idx_s: int in range(_slot_states.size()):
		var st: Dictionary = _slot_states[idx_s]
		if not bool(st["spinning"]):
			continue
		st["timer"] = float(st["timer"]) + delta
		var t_s := float(st["timer"])
		var stops: Array = st["stops"]
		var start_s: Array = st["start_s"]
		var target_s: Array = st["target_s"]
		var locked: Array = st["locked"]
		var cur_sc: Array = st["scroll"]
		var drawer: SlotReelDrawer = st["drawer"]
		var all_done := true
		for r in range(3):
			var st_time := float(stops[r])
			if t_s < st_time:
				all_done = false
				var ru := clampf(t_s / st_time, 0.0, 1.0)
				var ease_u := 1.0 - pow(1.0 - ru, 2.35)
				cur_sc[r] = lerpf(float(start_s[r]), float(target_s[r]), ease_u)
			else:
				cur_sc[r] = float(target_s[r])
				if not bool(locked[r]):
					locked[r] = true
					AudioSfx.play_ui_click()
			drawer.reel_scrolls[r] = float(cur_sc[r])
			drawer.reel_locked[r] = bool(locked[r])
		if all_done:
			st["spinning"] = false
			var wc := int(st["win_chips"])
			var wm := str(st["win_msg"])
			drawer.win_flash = 1.0 if wc > 0 else 0.0
			drawer.queue_redraw()
			var vp: SubViewport = st["vp"]
			vp.render_target_update_mode = SubViewport.UPDATE_ONCE
			if wc >= 250:
				AudioSfx.play_fanfare()
			elif wc > 0:
				AudioSfx.play_coin()
			slot_payout.emit(wc, wm)
		else:
			drawer.queue_redraw()
	_preview_time += delta
	if _disco_mode:
		for di: int in range(_disco_lights.size()):
			var dl: OmniLight3D = _disco_lights[di]
			if dl:
				dl.light_color = Color.from_hsv(fmod(_preview_time * 0.65 + float(di) * 0.35, 1.0), 0.78, 1.0)

	if _searchlights_active:
		for sl in _searchlights:
			var t_node: Node3D = sl["turret"]
			var ph := float(sl["phase"])
			t_node.rotation.y = sin(_preview_time * float(sl["speed_y"]) + ph) * 1.35
			t_node.rotation.x = 0.24 + cos(_preview_time * float(sl["speed_x"]) + ph) * 0.28
			t_node.rotation.z = sin(_preview_time * float(sl["speed_x"]) * 0.8 + ph) * 0.24

	_frame_counter += 1
	var cam := get_viewport().get_camera_3d()
	var want_interior_lights := true
	if cam:
		var cp := cam.global_position
		want_interior_lights = (cp.y > -6.0) and (cp.distance_squared_to(global_position) < 2500.0)
	if want_interior_lights != _interior_lights_visible:
		_interior_lights_visible = want_interior_lights
		for pl: OmniLight3D in _painting_lamps:
			if is_instance_valid(pl):
				pl.visible = want_interior_lights
		for dl: OmniLight3D in _disco_lights:
			if is_instance_valid(dl):
				dl.visible = want_interior_lights
	if cam and not _preview_drawer_nodes.is_empty():
		var local_cam := cam.global_position - global_position
		var inside_hall := absf(local_cam.x) < 22.0 and absf(local_cam.z) < 12.0 and local_cam.y > -5.0 and local_cam.y < 14.0
		if inside_hall and _frame_counter % 3 == 0:
			var count := _preview_drawer_nodes.size()
			var start_i := (_frame_counter / 3) % count
			var cam_fwd := -cam.global_transform.basis.z
			for step_i: int in range(mini(4, count)):
				var item: Dictionary = _preview_drawer_nodes[(start_i + step_i) % count]
				if absf(local_cam.y - float(item.get("y", 2.0))) < 5.2:
					var p_rel: Vector3 = item.get("pos", local_cam)
					var to_p := p_rel - local_cam
					if to_p.length_squared() > 2.25 and cam_fwd.dot(to_p.normalized()) < -0.25:
						continue
					var d: PaintingCanvasDrawer = item["drawer"]
					var vp: SubViewport = item["vp"]
					d.anim_t = _preview_time
					d.queue_redraw()
					vp.render_target_update_mode = SubViewport.UPDATE_ONCE
					break


class PaintingCanvasDrawer extends Control:
	const VIRT_SIZE := Vector2(256.0, 160.0)
	var game_id: String = ""
	var anim_t: float = 0.0

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(maxf(size.x, 1.0) / VIRT_SIZE.x, maxf(size.y, 1.0) / VIRT_SIZE.y))
		var r := Rect2(Vector2.ZERO, VIRT_SIZE)
		var f := ConfigManager.get_ui_font()
		match game_id:
			"python3d":
				draw_rect(r, Color(0.05, 0.12, 0.07))
				for seg in range(9):
					var ang := anim_t * 2.4 - float(seg) * 0.28
					var col := Color(0.22, 0.94, 0.44) if seg < 5 else Color(0.95, 0.24, 0.20)
					draw_circle(Vector2(128.0 + cos(ang) * 52.0, 80.0 + sin(ang * 1.4) * 34.0), 8.5 - seg * 0.4, col)
				draw_circle(Vector2(62, 48), 6.0, Color(0.98, 0.80, 0.16))
				draw_circle(Vector2(198, 114), 6.5, Color(0.24, 0.86, 1.0))
			"hexa":
				draw_rect(r, Color(0.08, 0.09, 0.13))
				var hc := [Color(0.98, 0.56, 0.18), Color(0.26, 0.82, 0.96), Color(0.14, 0.84, 0.58), Color(0.92, 0.24, 0.36), Color(0.66, 0.38, 0.92)]
				for k in range(7):
					var a := float(k) * TAU / 6.0
					var p := Vector2(128, 80) + (Vector2(cos(a), sin(a)) * 36.0 if k < 6 else Vector2.ZERO)
					draw_circle(p, 15.0, hc[k % hc.size()])
			"sokoban":
				draw_rect(r, Color(0.09, 0.11, 0.15))
				draw_rect(Rect2(58, 28, 140, 104), Color(0.28, 0.32, 0.40), false, 4.0)
				draw_circle(Vector2(166, 80), 9.0, Color(0.22, 0.88, 0.48))
				draw_rect(Rect2(108 + sin(anim_t * 2.0) * 14.0, 62, 32, 32), Color(0.76, 0.48, 0.18))
				draw_circle(Vector2(82, 78), 11.0, Color(0.22, 0.72, 0.98))
			"fifteen":
				draw_rect(r, Color(0.07, 0.10, 0.14))
				for idx in range(8):
					var tx := 74.0 + float(idx % 3) * 36.0
					var ty := 24.0 + float(idx / 3) * 36.0
					draw_rect(Rect2(tx, ty, 32, 32), Color(0.20, 0.42, 0.64) if idx != 4 else Color(0.16, 0.60, 0.38))
					draw_string(f, Vector2(tx, ty + 22), str(idx + 1), HORIZONTAL_ALIGNMENT_CENTER, 32, 14, Color.WHITE)
			"pong":
				draw_rect(r, Color(0.04, 0.08, 0.06))
				draw_rect(Rect2(26, 46 + sin(anim_t * 2.5) * 26.0, 10, 44), Color(0.22, 0.78, 0.98))
				draw_rect(Rect2(220, 46 - sin(anim_t * 2.2) * 24.0, 10, 44), Color(0.96, 0.32, 0.28))
				draw_circle(Vector2(128 + cos(anim_t * 3.8) * 70.0, 80 + sin(anim_t * 4.2) * 40.0), 6.0, Color.WHITE)
			"memory":
				draw_rect(r, Color(0.06, 0.12, 0.09))
				var mc := [Color(0.95, 0.26, 0.30), Color(0.24, 0.74, 0.98), Color(0.96, 0.80, 0.18), Color(0.24, 0.88, 0.44)]
				for ci in range(4):
					draw_rect(Rect2(44 + ci * 44, 48, 36, 56), mc[ci])
			"codelock":
				draw_rect(r, Color(0.08, 0.09, 0.13))
				var cc := [Color(0.92, 0.22, 0.22), Color(0.22, 0.56, 0.96), Color(0.22, 0.86, 0.42), Color(0.96, 0.82, 0.16)]
				for ci in range(4):
					draw_circle(Vector2(70 + ci * 38, 80), 13.0, cc[ci])
			"bullscows":
				draw_rect(r, Color(0.07, 0.09, 0.13))
				draw_string(f, Vector2(36, 68), "4 8 1 7", HORIZONTAL_ALIGNMENT_CENTER, 184, 24, Color.WHITE)
				draw_rect(Rect2(56, 88, 66, 24), Color(0.14, 0.58, 0.28))
				draw_rect(Rect2(134, 88, 66, 24), Color(0.76, 0.56, 0.12))
			"tictactoe":
				draw_rect(r, Color(0.06, 0.08, 0.12))
				draw_line(Vector2(106, 26), Vector2(106, 134), Color(0.36, 0.48, 0.62), 3.0)
				draw_line(Vector2(150, 26), Vector2(150, 134), Color(0.36, 0.48, 0.62), 3.0)
				draw_line(Vector2(66, 62), Vector2(190, 62), Color(0.36, 0.48, 0.62), 3.0)
				draw_line(Vector2(66, 98), Vector2(190, 98), Color(0.36, 0.48, 0.62), 3.0)
				draw_circle(Vector2(128, 80), 12.0, Color(0.96, 0.36, 0.34), false, 3.0)
				draw_line(Vector2(74, 34), Vector2(96, 54), Color(0.24, 0.78, 0.98), 3.0)
				draw_line(Vector2(96, 34), Vector2(74, 54), Color(0.24, 0.78, 0.98), 3.0)
			"balda":
				draw_rect(r, Color(0.08, 0.10, 0.14))
				var w := "КАЗКА" if ConfigManager.get_current_language() == "uk" else "WORDS"
				for ci in range(5):
					draw_rect(Rect2(44 + ci * 34, 62, 30, 34), Color(0.18, 0.34, 0.54))
					draw_string(f, Vector2(44 + ci * 34, 86), w[ci], HORIZONTAL_ALIGNMENT_CENTER, 30, 18, Color.WHITE)
			"match3":
				draw_rect(r, Color(0.06, 0.08, 0.14))
				var gc := [Color(0.95, 0.22, 0.26), Color(0.22, 0.56, 0.98), Color(0.22, 0.86, 0.42), Color(0.98, 0.80, 0.16)]
				for row in range(4):
					for col in range(5):
						draw_circle(Vector2(62 + col * 32, 34 + row * 30), 10.0, gc[(row + col) % gc.size()])
			"minesweeper":
				draw_rect(r, Color(0.09, 0.11, 0.14))
				for row in range(4):
					for col in range(6):
						draw_rect(Rect2(44 + col * 28, 24 + row * 28, 25, 25), Color(0.26, 0.32, 0.38))
				draw_circle(Vector2(142, 66), 8.0, Color(0.92, 0.22, 0.22))
				draw_string(f, Vector2(78, 72), "2", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.32, 0.88, 0.42))
			"solitaire":
				draw_rect(r, Color(0.05, 0.24, 0.14))
				for ci in range(4):
					draw_rect(Rect2(36 + ci * 46, 36 + ci * 8, 42, 58), Color(0.97, 0.96, 0.92))
					draw_string(f, Vector2(44 + ci * 46, 62 + ci * 8), ["A", "K", "Q", "J"][ci], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.84, 0.14, 0.14) if ci % 2 == 0 else Color.BLACK)
			"flappy":
				draw_rect(r, Color(0.18, 0.28, 0.52))
				draw_rect(Rect2(150, 0, 28, 52), Color(0.16, 0.62, 0.28))
				draw_rect(Rect2(150, 102, 28, 58), Color(0.16, 0.62, 0.28))
				draw_circle(Vector2(78, 76 + sin(anim_t * 4.5) * 10.0), 11.0, Color(0.98, 0.76, 0.18))
			"sudoku":
				draw_rect(r, Color(0.06, 0.08, 0.13))
				draw_rect(Rect2(60, 14, 136, 136), Color(0.84, 0.68, 0.28), false, 2.0)
				for k in [1, 2]:
					draw_line(Vector2(60 + k * 45, 14), Vector2(60 + k * 45, 150), Color(0.84, 0.68, 0.28), 2.0)
					draw_line(Vector2(60, 14 + k * 45), Vector2(196, 14 + k * 45), Color(0.84, 0.68, 0.28), 2.0)
				draw_string(f, Vector2(76, 46), "9", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.32, 0.90, 0.56))
				draw_string(f, Vector2(120, 90), "5", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
				draw_string(f, Vector2(166, 134), "7", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.98, 0.84, 0.34))
			"2048":
				draw_rect(r, Color(0.14, 0.10, 0.08))
				draw_rect(Rect2(56, 8, 144, 144), Color(0.24, 0.19, 0.15))
				var tiles := [
					["2", Color(0.92, 0.88, 0.80)], ["4", Color(0.92, 0.85, 0.68)], ["8", Color(0.95, 0.62, 0.36)], ["16", Color(0.95, 0.45, 0.24)],
					["32", Color(0.94, 0.32, 0.22)], ["64", Color(0.92, 0.22, 0.16)], ["128", Color(0.92, 0.78, 0.32)], ["2048", Color(0.98, 0.76, 0.14)]
				]
				for idx in range(8):
					var row := idx / 4
					var col := idx % 4
					var tx := 62.0 + float(col) * 34.0
					var ty := 14.0 + float(row) * 34.0 + (sin(anim_t * 2.5 + float(idx)) * 3.0 if idx >= 6 else 0.0)
					draw_rect(Rect2(tx, ty, 30, 30), tiles[idx][1])
					draw_string(f, Vector2(tx, ty + 20), str(tiles[idx][0]), HORIZONTAL_ALIGNMENT_CENTER, 30, 11 if idx == 7 else 13, Color(0.16, 0.12, 0.10) if idx < 2 else Color.WHITE)
			"zuma":
				draw_rect(r, Color(0.07, 0.13, 0.09))
				var z_cols := [Color(0.94, 0.22, 0.24), Color(0.22, 0.56, 0.96), Color(0.96, 0.80, 0.16), Color(0.24, 0.84, 0.38), Color(0.76, 0.26, 0.92)]
				for k in range(18):
					var ang := 0.25 + float(k) * 0.28 + anim_t * 0.55
					var rad := 76.0 - float(k) * 2.6
					var p := Vector2(128.0 + cos(ang) * rad, 80.0 + sin(ang) * rad * 0.72)
					draw_circle(p, 8.5, z_cols[k % z_cols.size()])
					draw_circle(p + Vector2(-2.5, -2.5), 2.5, Color(1, 1, 1, 0.6))
				draw_circle(Vector2(128, 80), 16.0, Color(0.26, 0.24, 0.20))
				draw_circle(Vector2(128, 80), 12.0, Color(0.72, 0.56, 0.20))
				draw_circle(Vector2(128, 69), 4.5, Color(0.20, 0.86, 0.72))
			"puzzle":
				draw_rect(r, Color(0.14, 0.10, 0.07))
				var p_cols := [Color(0.26, 0.56, 0.88), Color(0.86, 0.64, 0.26), Color(0.28, 0.74, 0.44), Color(0.72, 0.32, 0.58), Color(0.92, 0.42, 0.26), Color(0.24, 0.78, 0.86)]
				for r_i in range(2):
					for c_i in range(3):
						var px := 56.0 + float(c_i) * 48.0 + (sin(anim_t * 2.0) * 6.0 if (r_i == 1 and c_i == 2) else 0.0)
						var py := 32.0 + float(r_i) * 48.0
						draw_rect(Rect2(px, py, 44, 44), p_cols[(r_i * 3 + c_i) % p_cols.size()])
						draw_circle(Vector2(px + 44, py + 22), 7.0, p_cols[(r_i * 3 + c_i) % p_cols.size()])
						draw_rect(Rect2(px, py, 44, 44), Color(0.98, 0.88, 0.45), false, 1.5)
			"mario":
				draw_rect(r, Color(0.28, 0.60, 0.96))
				draw_rect(Rect2(0, 126, 256, 34), Color(0.55, 0.28, 0.12))
				draw_rect(Rect2(0, 122, 256, 7), Color(0.22, 0.68, 0.22))
				draw_rect(Rect2(175, 86, 28, 40), Color(0.14, 0.68, 0.20))
				draw_rect(Rect2(170, 80, 38, 9), Color(0.18, 0.78, 0.24))
				draw_rect(Rect2(92, 62, 22, 22), Color(0.95, 0.72, 0.14))
				draw_string(f, Vector2(98, 79), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.35, 0.18, 0.0))
				var mx := 38.0 + fmod(anim_t * 28.0, 96.0)
				draw_rect(Rect2(mx, 96, 18, 26), Color(0.14, 0.68, 0.44))
				draw_rect(Rect2(mx, 94, 18, 5), Color(0.18, 0.24, 0.36))
				draw_rect(Rect2(mx + 11, 95, 5, 3), Color(0.98, 0.82, 0.22))
				draw_circle(Vector2(142, 52), 7.0, Color(0.98, 0.84, 0.20))
			"tetris":
				draw_rect(r, Color(0.06, 0.08, 0.14))
				draw_rect(Rect2(72, 10, 112, 140), Color(0.10, 0.14, 0.24))
				var cy := 22.0 + fmod(anim_t * 18.0, 74.0)
				for b in [Vector2(114, cy), Vector2(128, cy), Vector2(142, cy), Vector2(128, cy + 14)]:
					draw_rect(Rect2(b, Vector2(13, 13)), Color(0.75, 0.30, 0.92))
				for bx in [74, 88, 102, 116, 130, 144, 158]:
					draw_rect(Rect2(bx, 134, 13, 13), Color(0.20, 0.78, 0.88))
				draw_rect(Rect2(74, 120, 27, 13), Color(0.92, 0.32, 0.24))
				draw_rect(Rect2(144, 120, 27, 27), Color(0.95, 0.82, 0.22))
			"snake":
				draw_rect(r, Color(0.06, 0.14, 0.10))
				draw_rect(Rect2(20, 16, 216, 128), Color(0.10, 0.22, 0.14), false, 4.0)
				for seg in range(7):
					var ang := anim_t * 2.0 - float(seg) * 0.32
					draw_circle(Vector2(122.0 + cos(ang) * 44.0, 80.0 + sin(ang * 1.3) * 32.0), 8.0 - seg * 0.4, Color(0.24, 0.85, 0.40))
				draw_circle(Vector2(194, 52), 7.0, Color(0.94, 0.22, 0.18))
				draw_circle(Vector2(66, 108), 6.0, Color(0.68, 0.20, 0.92))
			"bomberman":
				draw_rect(r, Color(0.16, 0.42, 0.18))
				for gy in range(18, 150, 28):
					for gx in range(26, 230, 28):
						draw_rect(Rect2(gx, gy, 22, 22), Color(0.38, 0.40, 0.46) if ((gx + gy) % 56 == 0) else Color(0.72, 0.42, 0.22))
				var pulse := 1.0 + sin(anim_t * 5.0) * 0.18
				draw_circle(Vector2(124, 80), 9.0 * pulse, Color(0.12, 0.12, 0.14))
				draw_rect(Rect2(106, 75, 36, 10), Color(1.0, 0.65, 0.15, 0.85))
			"soccer":
				draw_rect(r, Color(0.12, 0.48, 0.18))
				draw_rect(Rect2(12, 12, 232, 136), Color(1, 1, 1, 0.85), false, 2.0)
				draw_line(Vector2(128, 12), Vector2(128, 148), Color(1, 1, 1, 0.85), 2.0)
				draw_circle(Vector2(128, 80), 22.0, Color(1, 1, 1, 0.85), false, 2.0)
				draw_circle(Vector2(128 + cos(anim_t * 2.4) * 32.0, 80 + sin(anim_t * 3.1) * 18.0), 6.0, Color.WHITE)
			"volleyball":
				draw_rect(r, Color(0.12, 0.34, 0.90))
				draw_rect(Rect2(0, 92, 256, 68), Color(0.76, 0.70, 0.34))
				draw_line(Vector2(128, 72), Vector2(128, 144), Color(0.88, 0.90, 0.96), 4.0)
				draw_circle(Vector2(128, 72), 3.0, Color.WHITE)
				var vy_l := 134.0 - absf(sin(anim_t * 3.1)) * 18.0
				var vy_r := 134.0 - absf(cos(anim_t * 2.7)) * 16.0
				draw_circle(Vector2(76, vy_l), 13.0, Color(0.06, 0.30, 0.88))
				draw_circle(Vector2(76, vy_l - 13.0), 9.0, Color(0.06, 0.30, 0.88))
				draw_circle(Vector2(180, vy_r), 13.0, Color(0.86, 0.10, 0.10))
				draw_circle(Vector2(180, vy_r - 13.0), 9.0, Color(0.86, 0.10, 0.10))
				var vbx := 128.0 + sin(anim_t * 2.5) * 44.0
				var vby := 58.0 - absf(cos(anim_t * 2.5)) * 24.0
				draw_circle(Vector2(vbx, vby), 7.5, Color(0.98, 0.96, 0.88))
			"wolfeggs":
				draw_rect(r, Color(0.36, 0.82, 0.98))
				draw_rect(Rect2(0, 96, 256, 64), Color(0.14, 0.56, 0.20))
				for sx_f: float in [-1.0, 1.0]:
					for py: float in [46.0, 86.0]:
						var px0 := 128.0 + sx_f * 108.0
						var px1 := 128.0 + sx_f * 58.0
						draw_line(Vector2(px0, py), Vector2(px1, py + 16.0), Color(0.56, 0.36, 0.15), 4.5)
						draw_circle(Vector2(px0 - sx_f * 4.0, py - 8.0), 8.0, Color.WHITE)
						draw_circle(Vector2(px0 + sx_f * 1.0, py - 16.0), 3.0, Color(0.88, 0.14, 0.14))
				var w_sw := sin(anim_t * 2.4)
				var wx_p := 128.0 + w_sw * 14.0
				draw_rect(Rect2(wx_p - 9.0, 96.0, 18.0, 26.0), Color(0.18, 0.56, 0.28))
				draw_circle(Vector2(wx_p, 86.0), 10.0, Color(0.60, 0.62, 0.66))
				draw_rect(Rect2(wx_p + (14.0 if w_sw >= 0.0 else -32.0), 102.0, 18.0, 11.0), Color(0.76, 0.54, 0.22))
				var ex_w := 56.0 + fmod(anim_t * 22.0, 28.0)
				var ey_w := 44.0 + fmod(anim_t * 10.0, 14.0)
				draw_circle(Vector2(ex_w, ey_w), 5.5, Color(0.98, 0.96, 0.90))
			"arkanoid":
				draw_rect(r, Color(0.06, 0.08, 0.15))
				var colors := [Color(0.95, 0.28, 0.28), Color(0.95, 0.62, 0.18), Color(0.92, 0.88, 0.22), Color(0.28, 0.86, 0.42)]
				for row in range(4):
					for col in range(8):
						draw_rect(Rect2(18 + col * 28, 18 + row * 14, 24, 10), colors[row])
				var px := 102.0 + sin(anim_t * 2.2) * 48.0
				draw_rect(Rect2(px, 136, 48, 9), Color(0.32, 0.78, 0.98))
				draw_circle(Vector2(128 + sin(anim_t * 3.0) * 52.0, 92 + cos(anim_t * 3.4) * 28.0), 5.0, Color.WHITE)
			"arcade":
				draw_rect(r, Color(0.03, 0.04, 0.09))
				for e_col in range(5):
					var ex := 36.0 + float(e_col) * 40.0 + sin(anim_t * 1.8) * 16.0
					draw_rect(Rect2(ex, 26, 20, 14), Color(0.92, 0.28, 0.52))
					draw_rect(Rect2(ex + 3, 48, 16, 12), Color(0.42, 0.90, 0.48))
				draw_polygon(PackedVector2Array([Vector2(128, 122), Vector2(114, 144), Vector2(142, 144)]), PackedColorArray([Color(0.25, 0.82, 0.98)]))
			"pacman":
				draw_rect(r, Color(0.04, 0.05, 0.12))
				draw_rect(Rect2(34, 26, 68, 22), Color(0.16, 0.28, 0.88), false, 3.0)
				draw_rect(Rect2(154, 26, 68, 22), Color(0.16, 0.28, 0.88), false, 3.0)
				for dot_x in range(30, 230, 22):
					draw_circle(Vector2(dot_x, 92), 3.0, Color(0.98, 0.86, 0.65))
				var orb_x := 44.0 + fmod(anim_t * 36.0, 168.0)
				draw_circle(Vector2(orb_x, 92), 11.5, Color(0.14, 0.88, 0.98))
				draw_circle(Vector2(orb_x + 3.0, 92), 4.5, Color(0.98, 0.96, 0.42))
				draw_polygon(PackedVector2Array([Vector2(180, 51), Vector2(191, 62), Vector2(180, 73), Vector2(169, 62)]), PackedColorArray([Color(0.96, 0.26, 0.42)]))
			"tanks":
				draw_rect(r, Color(0.08, 0.10, 0.08))
				for bx in [48, 96, 168, 196]:
					draw_rect(Rect2(bx, 42, 24, 24), Color(0.66, 0.34, 0.18))
				draw_rect(Rect2(96, 118, 22, 24), Color(0.88, 0.72, 0.22))
				draw_rect(Rect2(158, 34 + sin(anim_t * 1.5) * 14.0, 22, 24), Color(0.75, 0.24, 0.22))
			"chess":
				draw_rect(r, Color(0.26, 0.16, 0.10))
				for row in range(8):
					for col in range(8):
						draw_rect(Rect2(60 + col * 17, 12 + row * 17, 17, 17), Color(0.86, 0.78, 0.62) if (row + col) % 2 == 0 else Color(0.42, 0.26, 0.16))
				draw_circle(Vector2(120, 72 + sin(anim_t * 1.8) * 6.0), 6.0, Color(0.96, 0.94, 0.86))
				draw_circle(Vector2(137, 106), 6.0, Color(0.14, 0.12, 0.12))
			"checkers":
				draw_rect(r, Color(0.22, 0.14, 0.09))
				for row in range(8):
					for col in range(8):
						draw_rect(Rect2(60 + col * 17, 12 + row * 17, 17, 17), Color(0.84, 0.74, 0.56) if (row + col) % 2 == 0 else Color(0.32, 0.20, 0.12))
						if (row + col) % 2 == 1 and row < 2:
							draw_circle(Vector2(68.5 + col * 17, 20.5 + row * 17), 5.5, Color(0.78, 0.14, 0.14))
						elif (row + col) % 2 == 1 and row > 5:
							draw_circle(Vector2(68.5 + col * 17, 20.5 + row * 17), 5.5, Color(0.94, 0.90, 0.80))
			"corners":
				draw_rect(r, Color(0.18, 0.22, 0.18))
				for row in range(8):
					for col in range(8):
						draw_rect(Rect2(60 + col * 17, 12 + row * 17, 17, 17), Color(0.80, 0.78, 0.70) if (row + col) % 2 == 0 else Color(0.35, 0.42, 0.36))
						if row < 3 and col < 3:
							draw_circle(Vector2(68.5 + col * 17, 20.5 + row * 17), 5.5, Color(0.22, 0.55, 0.88))
						elif row > 4 and col > 4:
							draw_circle(Vector2(68.5 + col * 17, 20.5 + row * 17), 5.5, Color(0.94, 0.72, 0.20))
			"battleship":
				draw_rect(r, Color(0.06, 0.18, 0.32))
				for i in range(11):
					draw_line(Vector2(54 + i * 14, 12), Vector2(54 + i * 14, 148), Color(0.22, 0.48, 0.72, 0.5), 1.0)
					draw_line(Vector2(54, 12 + i * 13.6), Vector2(194, 12 + i * 13.6), Color(0.22, 0.48, 0.72, 0.5), 1.0)
				draw_rect(Rect2(84, 54, 54, 12), Color(0.62, 0.68, 0.74))
				draw_circle(Vector2(112, 60), 5.0 + sin(anim_t * 4.0) * 1.5, Color(0.98, 0.42, 0.14))
			"durak":
				draw_rect(r, Color(0.05, 0.28, 0.14))
				for idx in range(3):
					var cp := Vector2(62 + idx * 36, 46 + (idx % 2) * 14)
					draw_rect(Rect2(cp, Vector2(46, 66)), Color(0.97, 0.96, 0.92))
					draw_rect(Rect2(cp, Vector2(46, 66)), Color(0.2, 0.2, 0.2), false, 1.5)
					draw_circle(cp + Vector2(23, 33), 10.0, Color(0.84, 0.14, 0.14) if idx % 2 == 0 else Color(0.14, 0.14, 0.16))
			"blackjack":
				draw_rect(r, Color(0.04, 0.24, 0.14))
				draw_arc(Vector2(128, 30), 90.0, 0.2, PI - 0.2, 24, Color(0.86, 0.70, 0.28), 2.0)
				draw_rect(Rect2(76, 56, 44, 64), Color(0.97, 0.96, 0.92))
				draw_rect(Rect2(132, 56, 44, 64), Color(0.97, 0.96, 0.92))
				draw_string(f, Vector2(84, 96), "A", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.84, 0.14, 0.14))
				draw_string(f, Vector2(140, 96), "K", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.12, 0.12, 0.15))
			"poker":
				draw_rect(r, Color(0.07, 0.22, 0.18))
				for ci in range(4):
					draw_rect(Rect2(34 + ci * 48, 48, 40, 58), Color(0.97, 0.96, 0.92))
				draw_circle(Vector2(90, 128), 10.0, Color(0.84, 0.18, 0.18))
				draw_circle(Vector2(128, 128), 10.0, Color(0.92, 0.74, 0.24))
				draw_circle(Vector2(166, 128), 10.0, Color(0.18, 0.42, 0.85))
			"connect4":
				draw_rect(r, Color(0.06, 0.10, 0.20))
				draw_rect(Rect2(44, 22, 168, 118), Color(0.12, 0.26, 0.58))
				for cy in range(4):
					for cx in range(5):
						var col := Color(0.05, 0.07, 0.12)
						if cx == cy: col = Color(0.94, 0.22, 0.22)
						elif (cx + cy) % 3 == 0: col = Color(0.98, 0.80, 0.16)
						draw_circle(Vector2(68 + cx * 30, 42 + cy * 26), 9.0, col)
			"reversi":
				draw_rect(r, Color(0.05, 0.24, 0.14))
				draw_rect(Rect2(58, 20, 140, 120), Color(0.09, 0.40, 0.22))
				for k in range(16):
					var rx := k % 4; var ry := k / 4
					draw_circle(Vector2(80 + rx * 32, 40 + ry * 27), 9.0, Color(0.10, 0.12, 0.15) if (rx + ry) % 2 == 0 else Color(0.95, 0.94, 0.88))
			"billiards":
				draw_rect(r, Color(0.05, 0.28, 0.16))
				draw_rect(Rect2(24, 20, 208, 120), Color(0.30, 0.16, 0.08), false, 8.0)
				draw_circle(Vector2(76, 80), 10.0, Color.WHITE)
				draw_circle(Vector2(158, 80), 10.0, Color(0.10, 0.10, 0.12))
				draw_circle(Vector2(178, 66), 10.0, Color(0.94, 0.22, 0.22))
				draw_circle(Vector2(178, 94), 10.0, Color(0.98, 0.80, 0.16))
			"airhockey":
				draw_rect(r, Color(0.04, 0.08, 0.15))
				draw_rect(Rect2(16, 16, 224, 128), Color(0.24, 0.82, 0.98), false, 2.5)
				draw_line(Vector2(128, 16), Vector2(128, 144), Color(0.94, 0.22, 0.26), 2.0)
				draw_circle(Vector2(68, 80 + sin(anim_t * 3.0) * 20.0), 12.0, Color(0.20, 0.76, 0.98))
				draw_circle(Vector2(188, 80 - sin(anim_t * 2.6) * 20.0), 12.0, Color(0.96, 0.28, 0.32))
				draw_circle(Vector2(128 + cos(anim_t * 4.0) * 32.0, 80), 7.0, Color(0.98, 0.94, 0.36))
			"asteroids":
				draw_rect(r, Color(0.02, 0.03, 0.08))
				draw_circle(Vector2(68, 52), 16.0, Color(0.75, 0.80, 0.88), false, 2.0)
				draw_circle(Vector2(188, 96), 14.0, Color(0.75, 0.80, 0.88), false, 2.0)
				draw_polyline(PackedVector2Array([Vector2(128, 60), Vector2(114, 96), Vector2(128, 88), Vector2(142, 96), Vector2(128, 60)]), Color(0.24, 0.88, 1.0), 2.5)
			"nonogram":
				draw_rect(r, Color(0.06, 0.08, 0.13))
				for ry in range(5):
					for rx in range(5):
						var on := (rx == ry) or (rx + ry == 4)
						draw_rect(Rect2(68 + rx * 24, 22 + ry * 24, 21, 21), Color(0.20, 0.78, 0.54) if on else Color(0.18, 0.22, 0.30))
			"pipes":
				draw_rect(r, Color(0.05, 0.06, 0.11))
				draw_line(Vector2(48, 42), Vector2(204, 42), Color(0.95, 0.24, 0.24), 8.0)
				draw_line(Vector2(48, 82), Vector2(148, 82), Color(0.22, 0.62, 0.98), 8.0)
				draw_line(Vector2(148, 82), Vector2(148, 122), Color(0.22, 0.62, 0.98), 8.0)
				draw_circle(Vector2(48, 42), 11.0, Color(0.95, 0.24, 0.24))
				draw_circle(Vector2(204, 42), 11.0, Color(0.95, 0.24, 0.24))
				draw_circle(Vector2(48, 82), 11.0, Color(0.22, 0.62, 0.98))
				draw_circle(Vector2(148, 122), 11.0, Color(0.22, 0.62, 0.98))
			"mahjong":
				draw_rect(r, Color(0.05, 0.16, 0.10))
				for mi in range(6):
					var mx := 50.0 + float(mi % 3) * 52.0
					var my := 28.0 + float(mi / 3) * 54.0
					draw_rect(Rect2(mx + 4, my + 4, 40, 48), Color(0.08, 0.42, 0.26))
					draw_rect(Rect2(mx, my, 40, 48), Color(0.97, 0.95, 0.86))
					draw_circle(Vector2(mx + 20, my + 24), 9.0, Color(0.84, 0.18, 0.18) if mi % 2 == 0 else Color(0.14, 0.44, 0.78))
			"plumbing":
				draw_rect(r, Color(0.05, 0.08, 0.13))
				for gy in range(3):
					for gx in range(4):
						draw_rect(Rect2(40.0 + float(gx) * 44.0, 23.0 + float(gy) * 38.0, 42.0, 36.0), Color(0.10, 0.14, 0.22))
				# Connected metallic pipe + cyan water stream: Pump (0,0) -> (1,0) -> (1,1) -> (3,1) -> Drain (3,2)
				var pts := PackedVector2Array([Vector2(62, 41), Vector2(106, 41), Vector2(106, 79), Vector2(194, 79), Vector2(194, 117)])
				draw_polyline(pts, Color(0.56, 0.64, 0.74), 11.0)
				draw_polyline(pts, Color(0.20, 0.78, 0.98), 5.5)
				for j_pt: Vector2 in [Vector2(106, 41), Vector2(106, 79), Vector2(194, 79)]:
					draw_circle(j_pt, 6.0, Color(0.68, 0.74, 0.82))
					draw_circle(j_pt, 3.0, Color(0.26, 0.86, 1.0))
				# Unconnected grey bend pipe & stone boulder
				draw_polyline(PackedVector2Array([Vector2(150, 26), Vector2(150, 41), Vector2(168, 41)]), Color(0.46, 0.52, 0.60), 9.0)
				draw_circle(Vector2(62, 117), 12.0, Color(0.36, 0.39, 0.44))
				draw_circle(Vector2(59, 114), 5.0, Color(0.48, 0.51, 0.56))
				# Blue Pump & Green Drain nozzles
				draw_rect(Rect2(48, 28, 28, 26), Color(0.14, 0.44, 0.92))
				draw_circle(Vector2(62, 41), 8.0, Color(0.35, 0.82, 1.0))
				draw_rect(Rect2(180, 104, 28, 26), Color(0.14, 0.68, 0.36))
				draw_circle(Vector2(194, 117), 8.0, Color(0.32, 0.96, 0.56))
				# Animated water droplet moving along active pipeline
				var wt := fmod(anim_t * 0.45, 1.0)
				var wp := pts[0].lerp(pts[1], wt * 4.0) if wt < 0.25 else (pts[1].lerp(pts[2], (wt - 0.25) * 4.0) if wt < 0.50 else (pts[2].lerp(pts[3], (wt - 0.50) * 4.0) if wt < 0.75 else pts[3].lerp(pts[4], (wt - 0.75) * 4.0)))
				draw_circle(wp, 4.5, Color(0.86, 0.98, 1.0))


func _build_games_map_stand() -> void:
	var bronze_mat := _pbr_mat("bronze_brushed", Color(0.92, 0.84, 0.72), Vector3(2.0, 2.0, 1.0), 0.94, 0.92, false, 0.75)
	var walnut_mat := _pbr_mat("american_walnut_veneer", Color(0.58, 0.44, 0.33), Vector3(2.0, 2.0, 1.0), 0.82, 0.05)
	var stand := Node3D.new()
	stand.name = "GamesMapStand"
	# Left side when walking out South exit (+Z): +X wing near Z=8.10 angled toward central hall
	stand.position = Vector3(3.95, 0.0, 8.10)
	stand.rotation.y = PI + 0.36
	add_child(stand)

	_add_box_body(stand, Vector3(0.94, 0.08, 0.56), Vector3(0.0, 0.04, 0.0), walnut_mat, true)
	_add_box_body(stand, Vector3(0.98, 0.03, 0.60), Vector3(0.0, 0.095, 0.0), bronze_mat, false)
	for px in [-0.34, 0.34]:
		_add_box_body(stand, Vector3(0.09, 1.05, 0.09), Vector3(px, 0.62, 0.0), walnut_mat, false)
		_add_box_body(stand, Vector3(0.12, 0.05, 0.12), Vector3(px, 1.12, 0.0), bronze_mat, false)

	var board := Node3D.new()
	board.position = Vector3(0.0, 1.48, 0.04)
	board.rotation_degrees.x = -20.0
	stand.add_child(board)

	_add_box_body(board, Vector3(1.52, 1.08, 0.06), Vector3(0.0, 0.0, 0.0), bronze_mat, false)
	_add_box_body(board, Vector3(1.44, 1.00, 0.07), Vector3(0.0, 0.0, 0.005), walnut_mat, false)

	var vp := SubViewport.new()
	vp.disable_3d = true
	vp.size = Vector2i(860, 600)
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var drawer := GamesMapDrawer.new()
	drawer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vp.add_child(drawer)
	board.add_child(vp)
	_board_views.append({"drawer": drawer, "vp": vp})

	var quad := QuadMesh.new()
	quad.size = Vector2(1.40, 0.96)
	var qmat := StandardMaterial3D.new()
	qmat.albedo_texture = vp.get_texture()
	qmat.emission_enabled = true
	qmat.emission_texture = vp.get_texture()
	qmat.emission_energy_multiplier = 0.42
	qmat.roughness = 0.25
	var qmi := MeshInstance3D.new()
	qmi.mesh = quad
	qmi.material_override = qmat
	qmi.position = Vector3(0.0, 0.0, 0.044)
	board.add_child(qmi)

	_add_box_body(board, Vector3(0.86, 0.04, 0.14), Vector3(0.0, 0.56, 0.10), bronze_mat, false)
	var ml := OmniLight3D.new()
	ml.position = Vector3(0.0, 0.52, 0.28)
	ml.light_color = Color(1.0, 0.90, 0.72)
	ml.light_energy = 0.85
	ml.omni_range = 2.6
	board.add_child(ml)

	var col := StaticBody3D.new()
	col.collision_layer = 3
	col.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cbox := BoxShape3D.new(); cbox.size = Vector3(1.55, 1.95, 0.75)
	cs.shape = cbox; cs.position = Vector3(0.0, 1.0, 0.0)
	col.add_child(cs)
	col.set_meta("interact_id", "games_map")
	col.set_meta("interact_title", ConfigManager.t("prop_games_map", "Карта всіх ігор (45 ігор)"))
	stand.add_child(col)


func _gnames(ids: Array) -> String:
	var out: Array[String] = []
	for gid in ids:
		out.append(ConfigManager.t("g_" + str(gid), str(gid)))
	return ", ".join(out)


func get_games_map_text() -> String:
	return (
		ConfigManager.t("map_modal_hdr") + "\n\n"
		+ ConfigManager.t("map_z1") + ":\n"
		+ "  " + ConfigManager.t("map_1f_main") + ": " + _gnames(["mario", "pacman", "bomberman", "arcade", "tanks", "arkanoid", "pong"]) + "\n"
		+ "  " + ConfigManager.t("map_1f_west") + ": " + _gnames(["chess", "checkers", "corners", "tictactoe", "battleship", "connect4", "reversi"]) + "\n"
		+ "  " + ConfigManager.t("map_1f_east") + ": " + _gnames(["soccer", "volleyball", "wolfeggs", "billiards", "airhockey", "asteroids"]) + "\n"
		+ "  " + ConfigManager.t("map_1f_center") + "\n\n"
		+ ConfigManager.t("map_z2") + ":\n"
		+ "  " + ConfigManager.t("map_b_vip") + ": " + _gnames(["durak", "blackjack", "poker", "solitaire"]) + "\n"
		+ "  " + ConfigManager.t("map_b_ex") + ": " + _gnames(["tetris", "2048", "hexa", "match3", "zuma", "puzzle", "pipes"]) + "\n"
		+ "  " + ConfigManager.t("map_b_cellar") + ": " + _gnames(["sudoku", "codelock"]) + "\n"
		+ "  " + ConfigManager.t("map_b_labyrinth") + "\n\n"
		+ ConfigManager.t("map_z3") + ":\n"
		+ "  " + ConfigManager.t("map_attic_line") + ": " + _gnames(["snake", "python3d", "flappy", "sokoban", "fifteen", "minesweeper", "memory", "bullscows", "balda", "nonogram", "mahjong", "plumbing"]) + "\n\n"
		+ ConfigManager.t("map_z4") + ":\n"
		+ "  " + ConfigManager.t("map_nav_ferris") + "\n"
		+ "  " + ConfigManager.t("map_nav_south") + "\n"
		+ "  " + ConfigManager.t("map_nav_car") + "\n"
		+ "  " + ConfigManager.t("map_nav_bino") + "\n"
		+ "  " + ConfigManager.t("map_nav_quests")
	)


class GamesMapDrawer extends Control:
	static func _gn(ids: Array) -> String:
		var out: Array[String] = []
		for gid in ids:
			out.append(ConfigManager.t("g_" + str(gid), str(gid)))
		return ", ".join(out)

	static func _map_pt(xz: Vector2, bounds: Rect2, plan: Rect2) -> Vector2:
		return Vector2(
			plan.position.x + ((xz.x - bounds.position.x) / bounds.size.x) * plan.size.x,
			plan.position.y + ((xz.y - bounds.position.y) / bounds.size.y) * plan.size.y
		)

	func _draw_mini_box(plan: Rect2, b: Rect2, x0: float, z0: float, x1: float, z1: float, fill: Color, bd: Color) -> Rect2:
		var p0 := _map_pt(Vector2(x0, z0), b, plan)
		var p1 := _map_pt(Vector2(x1, z1), b, plan)
		var r := Rect2(p0, p1 - p0)
		draw_rect(r, fill)
		draw_rect(r, bd, false, 1.5)
		return r

	func _draw_floor_pins(floor_idx: int, bounds: Rect2, plan: Rect2, f: Font, fsize: int) -> void:
		for gid_v: Variant in GamesMapOverlayScript.GAME_MAP_SPOTS.keys():
			var gid := str(gid_v)
			var spot: Dictionary = GamesMapOverlayScript.GAME_MAP_SPOTS[gid]
			if int(spot.get("floor", 0)) != floor_idx:
				continue
			var xz := spot.get("xz", Vector2.ZERO) as Vector2
			var off := spot.get("off", Vector2.ZERO) as Vector2
			var col := spot.get("col", Color.GOLD) as Color
			var p := _map_pt(xz, bounds, plan)
			var lp := _map_pt(xz + off * 0.85, bounds, plan)
			draw_line(p, lp, Color(col.r, col.g, col.b, 0.45), 1.0)
			draw_circle(p, 2.8, col)
			var nm := ConfigManager.t("g_" + gid, gid)
			if nm.length() > 10:
				nm = nm.substr(0, 9) + "…"
			var bx := clampf(lp.x - 30.0, plan.position.x + 2.0, plan.end.x - 62.0)
			var by := clampf(lp.y + 3.0, plan.position.y + 10.0, plan.end.y - 3.0)
			draw_string(f, Vector2(bx, by), nm, HORIZONTAL_ALIGNMENT_CENTER, 60.0, fsize, Color(0.95, 0.96, 0.90))

	func _draw() -> void:
		var f := ConfigManager.get_ui_font()
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.08, 0.09))
		draw_rect(Rect2(8, 8, size.x - 16, size.y - 16), Color(0.84, 0.68, 0.28), false, 3.0)
		draw_rect(Rect2(12, 12, size.x - 24, 52), Color(0.11, 0.16, 0.14))
		draw_string(f, Vector2(20, 38), ConfigManager.t("map_board_title"), HORIZONTAL_ALIGNMENT_CENTER, size.x - 40, 21, Color(1.0, 0.88, 0.42))
		draw_string(f, Vector2(20, 56), ConfigManager.t("map_board_sub"), HORIZONTAL_ALIGNMENT_CENTER, size.x - 40, 11, Color(0.76, 0.86, 0.80))

		# Quadrant 1: 1F Architectural Blueprint
		var r1 := Rect2(20, 74, 405, 250)
		draw_rect(r1, Color(0.07, 0.10, 0.12))
		draw_rect(Rect2(r1.position, Vector2(r1.size.x, 24)), Color(0.24, 0.20, 0.08))
		draw_rect(r1, Color(0.95, 0.78, 0.30), false, 1.8)
		draw_string(f, r1.position + Vector2(8, 17), ConfigManager.t("map_z1"), HORIZONTAL_ALIGNMENT_LEFT, r1.size.x - 14, 11, Color(0.98, 0.84, 0.36))
		var p1 := Rect2(r1.position.x + 8, r1.position.y + 28, r1.size.x - 16, r1.size.y - 34)
		var b1 := Rect2(-21.2, -10.2, 42.4, 20.4)
		_draw_mini_box(p1, b1, -20.0, -9.0, -9.0, 9.0, Color(0.09, 0.11, 0.13), Color(0.68, 0.54, 0.28))
		_draw_mini_box(p1, b1, -9.0, -9.0, 9.0, 9.0, Color(0.07, 0.13, 0.10), Color(0.84, 0.68, 0.30))
		_draw_mini_box(p1, b1, 9.0, -9.0, 20.0, 9.0, Color(0.08, 0.12, 0.11), Color(0.45, 0.78, 0.52))
		var r_c := _map_pt(Vector2.ZERO, b1, p1)
		draw_circle(r_c, 11.0, Color(0.08, 0.32, 0.18))
		draw_circle(r_c, 11.0, Color(0.92, 0.76, 0.28), false, 1.4)
		_draw_mini_box(p1, b1, 12.2, -2.0, 16.8, 5.2, Color(0.16, 0.13, 0.10), Color(0.84, 0.68, 0.30))
		_draw_floor_pins(0, b1, p1, f, 8)
		var you_p := _map_pt(Vector2(3.95, 8.10), b1, p1)
		draw_circle(you_p, 6.0, Color(0.96, 0.24, 0.22))
		draw_circle(you_p, 8.5, Color(1.0, 0.86, 0.32), false, 1.5)
		draw_string(f, you_p + Vector2(-34, -8), ConfigManager.t("map_you_here"), HORIZONTAL_ALIGNMENT_CENTER, 72, 9, Color(1.0, 0.88, 0.38))

		# Quadrant 2: Basement Architectural Blueprint
		var r2 := Rect2(435, 74, 405, 250)
		draw_rect(r2, Color(0.07, 0.10, 0.12))
		draw_rect(Rect2(r2.position, Vector2(r2.size.x, 24)), Color(0.08, 0.22, 0.14))
		draw_rect(r2, Color(0.28, 0.86, 0.56), false, 1.8)
		draw_string(f, r2.position + Vector2(8, 17), ConfigManager.t("map_z2"), HORIZONTAL_ALIGNMENT_LEFT, r2.size.x - 14, 11, Color(0.32, 0.90, 0.60))
		var p2 := Rect2(r2.position.x + 8, r2.position.y + 28, r2.size.x - 16, r2.size.y - 34)
		var b2 := Rect2(-20.4, -9.6, 40.4, 19.2)
		_draw_mini_box(p2, b2, -19.5, -8.5, -6.8, 0.0, Color(0.11, 0.08, 0.08), Color(0.78, 0.54, 0.30))
		_draw_mini_box(p2, b2, -19.5, 0.0, -6.8, 8.5, Color(0.07, 0.11, 0.14), Color(0.42, 0.80, 0.96))
		_draw_mini_box(p2, b2, -6.8, -8.5, 5.2, 8.5, Color(0.08, 0.11, 0.14), Color(0.40, 0.72, 0.92))
		_draw_mini_box(p2, b2, 5.2, -8.5, 19.0, 8.5, Color(0.07, 0.13, 0.10), Color(0.32, 0.82, 0.56))
		_draw_mini_box(p2, b2, 12.6, -7.2, 16.6, -2.0, Color(0.24, 0.08, 0.08), Color(0.96, 0.34, 0.24))
		_draw_floor_pins(1, b2, p2, f, 8)

		# Quadrant 3: Mansard Gallery Blueprint
		var r3 := Rect2(20, 334, 515, 246)
		draw_rect(r3, Color(0.07, 0.10, 0.12))
		draw_rect(Rect2(r3.position, Vector2(r3.size.x, 24)), Color(0.08, 0.18, 0.24))
		draw_rect(r3, Color(0.32, 0.80, 0.98), false, 1.8)
		draw_string(f, r3.position + Vector2(8, 17), ConfigManager.t("map_z3"), HORIZONTAL_ALIGNMENT_LEFT, r3.size.x - 14, 11, Color(0.36, 0.84, 0.98))
		var p3 := Rect2(r3.position.x + 8, r3.position.y + 28, r3.size.x - 16, r3.size.y - 34)
		var b3 := Rect2(-19.5, -8.8, 40.0, 17.6)
		_draw_mini_box(p3, b3, -18.5, -7.6, 19.7, 7.6, Color(0.08, 0.10, 0.14), Color(0.36, 0.78, 0.96))
		_draw_mini_box(p3, b3, -12.0, -2.0, 14.0, 2.0, Color(0.24, 0.07, 0.09, 0.7), Color(0.70, 0.24, 0.26, 0.6))
		_draw_floor_pins(2, b3, p3, f, 9)

		# Quadrant 4: Navigation & Shared Saves Note
		var r4 := Rect2(545, 334, 295, 246)
		draw_rect(r4, Color(0.07, 0.10, 0.12))
		draw_rect(Rect2(r4.position, Vector2(r4.size.x, 24)), Color(0.24, 0.13, 0.08))
		draw_rect(r4, Color(0.98, 0.54, 0.32), false, 1.8)
		draw_string(f, r4.position + Vector2(8, 17), ConfigManager.t("map_z4"), HORIZONTAL_ALIGNMENT_LEFT, r4.size.x - 14, 11, Color(0.98, 0.58, 0.34))
		var nav_lines := [
			ConfigManager.t("map_nav_ferris"),
			ConfigManager.t("map_nav_south"),
			ConfigManager.t("map_nav_car"),
			ConfigManager.t("map_nav_bino"),
			ConfigManager.t("map_nav_quests"),
			ConfigManager.t("map_nav_shared_save", "★ Спільне збереження усюди!"),
		]
		var ny := r4.position.y + 50.0
		for n_idx: int in range(nav_lines.size()):
			var ncol := Color(0.44, 0.95, 0.68) if n_idx == nav_lines.size() - 1 else Color(0.92, 0.94, 0.90)
			draw_string(f, Vector2(r4.position.x + 10.0, ny), str(nav_lines[n_idx]), HORIZONTAL_ALIGNMENT_LEFT, r4.size.x - 18.0, 10, ncol)
			ny += 30.0


class SlotReelDrawer extends Control:
	var reel_scrolls: Array[float] = [0.0, 2.0, 4.0]
	var reel_locked: Array[bool] = [true, true, true]
	var win_flash: float = 0.0

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.05, 0.05))
		var f := ConfigManager.get_ui_font()
		var reel_w := 88.0
		var gap := 8.0
		var start_x := 10.0
		var win_top := 8.0
		var win_h := size.y - 16.0
		var mid_y := win_top + win_h * 0.5
		var cell_h := 56.0

		for r in range(3):
			var rx := start_x + float(r) * (reel_w + gap)
			var box := Rect2(rx, win_top, reel_w, win_h)
			draw_rect(box, Color(0.97, 0.94, 0.85))
			var s := reel_scrolls[r]
			var base := int(floor(s))
			var frac := s - float(base)
			for k in [-1, 0, 1]:
				var sym_idx := posmod(base - k, 6)
				var cy := mid_y + (float(k) + frac) * cell_h
				if cy < win_top - 22.0 or cy > win_top + win_h + 22.0:
					continue
				_draw_symbol(f, Vector2(rx + reel_w * 0.5, cy), sym_idx)
			# Drum curvature shadows top/bottom
			draw_rect(Rect2(rx, win_top, reel_w, 26.0), Color(0.08, 0.05, 0.04, 0.42))
			draw_rect(Rect2(rx, win_top + win_h - 26.0, reel_w, 26.0), Color(0.08, 0.05, 0.04, 0.42))
			var frame_col := Color(0.98, 0.82, 0.24) if (win_flash > 0.5 and reel_locked[r]) else (Color(0.55, 0.42, 0.16) if reel_locked[r] else Color(0.86, 0.34, 0.22))
			draw_rect(box, frame_col, false, 3.0)

		# Center Payline strip & triangle pointers
		var line_col := Color(0.98, 0.86, 0.24, 0.92) if win_flash > 0.5 else Color(0.92, 0.24, 0.18, 0.72)
		draw_line(Vector2(2, mid_y), Vector2(size.x - 2, mid_y), line_col, 2.5)
		draw_colored_polygon(PackedVector2Array([Vector2(2, mid_y - 7), Vector2(10, mid_y), Vector2(2, mid_y + 7)]), Color(0.98, 0.84, 0.24))
		draw_colored_polygon(PackedVector2Array([Vector2(size.x - 2, mid_y - 7), Vector2(size.x - 10, mid_y), Vector2(size.x - 2, mid_y + 7)]), Color(0.98, 0.84, 0.24))

	func _draw_symbol(f: Font, c: Vector2, idx: int) -> void:
		match idx:
			0: # Golden 7
				draw_circle(c, 22.0, Color(0.55, 0.08, 0.10))
				draw_circle(c, 22.0, Color(0.96, 0.80, 0.20), false, 2.5)
				draw_string(f, c + Vector2(-22, 13), "7", HORIZONTAL_ALIGNMENT_CENTER, 44, 34, Color(1.0, 0.88, 0.24))
			1: # Twin Cherries
				draw_line(c + Vector2(-7, 6), c + Vector2(2, -16), Color(0.18, 0.52, 0.16), 2.5)
				draw_line(c + Vector2(9, 8), c + Vector2(2, -16), Color(0.18, 0.52, 0.16), 2.5)
				draw_circle(c + Vector2(5, -16), 5.0, Color(0.20, 0.74, 0.24))
				draw_circle(c + Vector2(-8, 10), 9.5, Color(0.86, 0.08, 0.12))
				draw_circle(c + Vector2(10, 11), 9.5, Color(0.82, 0.06, 0.10))
				draw_circle(c + Vector2(-11, 7), 2.5, Color(1.0, 0.72, 0.72))
			2: # Golden Bell
				draw_colored_polygon(PackedVector2Array([c + Vector2(-13, 12), c + Vector2(-9, -10), c + Vector2(0, -16), c + Vector2(9, -10), c + Vector2(13, 12)]), Color(0.94, 0.74, 0.16))
				draw_circle(c + Vector2(0, 15), 4.0, Color(0.72, 0.44, 0.08))
				draw_rect(Rect2(c + Vector2(-15, 11), Vector2(30, 4)), Color(0.98, 0.86, 0.34))
			3: # Cyan Diamond
				var pts := PackedVector2Array([c + Vector2(0, -18), c + Vector2(17, -2), c + Vector2(0, 18), c + Vector2(-17, -2)])
				draw_colored_polygon(pts, Color(0.22, 0.82, 0.98))
				draw_line(c + Vector2(-17, -2), c + Vector2(17, -2), Color(0.82, 0.97, 1.0), 2.0)
			4: # Gold Star
				var star := PackedVector2Array()
				for i in range(10):
					var a := float(i) * PI / 5.0 - PI * 0.5
					var rr := 18.0 if i % 2 == 0 else 8.0
					star.append(c + Vector2(cos(a), sin(a)) * rr)
				draw_colored_polygon(star, Color(0.98, 0.78, 0.16))
			5: # Bright Lemon
				draw_circle(c, 15.0, Color(0.98, 0.86, 0.14))
				draw_circle(c + Vector2(-14, 0), 5.0, Color(0.96, 0.82, 0.12))
				draw_circle(c + Vector2(14, 0), 5.0, Color(0.96, 0.82, 0.12))
				draw_circle(c + Vector2(12, -10), 4.5, Color(0.22, 0.68, 0.24))


class RouletteWheelDrawer extends Control:
	const ORDER: Array[int] = [
		0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10,
		5, 24, 16, 33, 1, 20, 14, 31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26
	]
	const REDS: Array[int] = [1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36]

	func _draw() -> void:
		var c := size * 0.5
		var outer_r := minf(size.x, size.y) * 0.495
		var rim_r := outer_r * 0.96
		var pocket_outer_r := outer_r * 0.835
		var inner_r := outer_r * 0.57
		draw_circle(c, outer_r, Color(0.46, 0.34, 0.14))
		var half_w := PI / 37.0
		var f := ConfigManager.get_ui_font()
		draw_set_transform(Vector2.ZERO, 0.0)
		for p_idx in range(37):
			var pa := float(p_idx) * TAU / 37.0
			var n := int(ORDER[p_idx])
			var col := Color(0.05, 0.56, 0.22) if n == 0 else (Color(0.72, 0.08, 0.10) if (n in REDS) else Color(0.08, 0.08, 0.10))
			var pts := PackedVector2Array()
			pts.append(c + Vector2(cos(pa - half_w), sin(pa - half_w)) * inner_r)
			pts.append(c + Vector2(cos(pa - half_w), sin(pa - half_w)) * rim_r)
			pts.append(c + Vector2(cos(pa + half_w), sin(pa + half_w)) * rim_r)
			pts.append(c + Vector2(cos(pa + half_w), sin(pa + half_w)) * inner_r)
			draw_colored_polygon(pts, col)
			draw_line(c + Vector2(cos(pa - half_w), sin(pa - half_w)) * inner_r, c + Vector2(cos(pa - half_w), sin(pa - half_w)) * rim_r, Color(0.86, 0.70, 0.28), 1.8)
		for p_idx in range(37):
			var pa := float(p_idx) * TAU / 37.0
			var n := int(ORDER[p_idx])
			var num_p := c + Vector2(cos(pa), sin(pa)) * lerpf(pocket_outer_r, rim_r, 0.52)
			draw_set_transform(num_p, pa + PI * 0.5)
			draw_string(f, Vector2(-14, 5), str(n), HORIZONTAL_ALIGNMENT_CENTER, 28, 13, Color.WHITE)
		draw_set_transform(Vector2.ZERO, 0.0)
		draw_circle(c, inner_r, Color(0.28, 0.14, 0.08))
		draw_arc(c, inner_r, 0.0, TAU, 64, Color(0.88, 0.72, 0.28), 3.0)
		draw_arc(c, pocket_outer_r, 0.0, TAU, 64, Color(0.88, 0.72, 0.28), 2.2)
		draw_arc(c, rim_r, 0.0, TAU, 64, Color(0.88, 0.72, 0.28), 3.0)
		draw_circle(c, inner_r * 0.72, Color(0.56, 0.42, 0.18))


class QuestBoardDrawer extends Control:
	func _draw() -> void:
		var f := ConfigManager.get_ui_font()
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.10))
		draw_rect(Rect2(8, 8, size.x - 16, size.y - 16), Color(0.86, 0.70, 0.28), false, 3.0)
		draw_rect(Rect2(12, 12, size.x - 24, 52), Color(0.10, 0.15, 0.20))
		draw_string(f, Vector2(20, 44), ConfigManager.t("qb_title"), HORIZONTAL_ALIGNMENT_CENTER, size.x - 40, 22, Color(1.0, 0.88, 0.40))

		var rows := [
			["1. " + ConfigManager.t("q_explorer_basement_t"), ConfigManager.t("q_explorer_basement_d"), "+150"],
			["2. " + ConfigManager.t("q_relic_hunter_t"), ConfigManager.t("q_relic_hunter_d"), "+250"],
			["3. " + ConfigManager.t("q_arcade_newcomer_t"), ConfigManager.t("q_arcade_newcomer_d"), "+200"],
			["4. " + ConfigManager.t("q_vault_heist_t"), ConfigManager.t("q_vault_heist_d"), "+150"],
			["5. " + ConfigManager.t("q_stunt_driver_t"), ConfigManager.t("q_stunt_driver_d"), "+300"],
			["6. " + ConfigManager.t("q_valley_master_t"), ConfigManager.t("q_valley_master_d"), "+200"]
		]
		var y := 86.0
		var chip_unit := ConfigManager.t("q_chips_unit")
		for row in rows:
			draw_rect(Rect2(24, y - 22, size.x - 48, 52), Color(0.08, 0.11, 0.15))
			draw_rect(Rect2(24, y - 22, size.x - 48, 52), Color(0.28, 0.34, 0.42), false, 1.5)
			draw_string(f, Vector2(36, y + 2), str(row[0]), HORIZONTAL_ALIGNMENT_LEFT, 480, 16, Color(0.98, 0.88, 0.46))
			draw_string(f, Vector2(36, y + 22), str(row[1]), HORIZONTAL_ALIGNMENT_LEFT, 530, 13, Color(0.84, 0.88, 0.90))
			draw_string(f, Vector2(size.x - 165, y + 12), "%s %s" % [str(row[2]), chip_unit], HORIZONTAL_ALIGNMENT_RIGHT, 125, 15, Color(0.32, 0.92, 0.56))
			y += 58.0

		draw_rect(Rect2(12, size.y - 46, size.x - 24, 34), Color(0.11, 0.16, 0.14))
		draw_string(f, Vector2(20, size.y - 23), ConfigManager.t("qb_hint"), HORIZONTAL_ALIGNMENT_CENTER, size.x - 40, 14, Color(0.80, 0.94, 0.82))
