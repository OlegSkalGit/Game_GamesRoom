extends MinigameBase

const PIPE_COLORS := [
	Color(0.95, 0.24, 0.24),
	Color(0.22, 0.62, 0.98),
	Color(0.22, 0.88, 0.42),
	Color(0.98, 0.82, 0.16),
	Color(0.96, 0.50, 0.16),
	Color(0.78, 0.32, 0.96),
	Color(0.18, 0.90, 0.88),
	Color(0.96, 0.36, 0.72)
]

const LEVELS := [
	{"n": 5, "pairs": [[3, 1, 4, 0], [3, 0, 3, 2], [4, 2, 0, 4], [0, 3, 0, 0]]},
	{"n": 5, "pairs": [[2, 0, 4, 4], [3, 4, 3, 1], [2, 1, 1, 2], [0, 2, 0, 0]]},
	{"n": 5, "pairs": [[4, 2, 3, 3], [3, 2, 2, 3], [2, 4, 0, 2], [0, 1, 4, 0]]},
	{"n": 5, "pairs": [[0, 4, 3, 4], [4, 4, 2, 1], [2, 0, 1, 2], [1, 3, 0, 2]]},
	{"n": 5, "pairs": [[2, 2, 1, 4], [0, 4, 1, 3], [1, 2, 0, 0], [1, 0, 3, 1], [3, 2, 4, 4]]},
	{"n": 5, "pairs": [[0, 2, 0, 0], [1, 0, 3, 0], [4, 0, 1, 1], [1, 2, 3, 2], [4, 2, 0, 4]]},
	{"n": 5, "pairs": [[3, 3, 2, 4], [1, 4, 2, 3], [2, 2, 1, 0], [1, 1, 4, 1], [4, 2, 3, 1]]},
	{"n": 5, "pairs": [[3, 3, 4, 2], [4, 1, 2, 0], [1, 0, 1, 4], [2, 4, 2, 1], [2, 2, 3, 1]]},
	{"n": 6, "pairs": [[0, 5, 3, 5], [4, 5, 5, 4], [4, 4, 0, 1], [0, 0, 5, 3], [5, 2, 2, 0]]},
	{"n": 6, "pairs": [[1, 3, 0, 1], [0, 0, 1, 1], [1, 2, 2, 5], [3, 5, 4, 4], [3, 4, 5, 2]]},
	{"n": 6, "pairs": [[0, 1, 0, 5], [1, 5, 5, 4], [4, 4, 5, 2], [5, 1, 4, 0], [3, 0, 4, 2]]},
	{"n": 6, "pairs": [[5, 1, 4, 5], [3, 5, 1, 4], [2, 4, 4, 3], [3, 3, 1, 3], [0, 3, 1, 2]]},
	{"n": 6, "pairs": [[2, 1, 1, 0], [0, 0, 1, 2], [0, 2, 1, 5], [2, 5, 5, 3], [5, 2, 3, 0], [4, 0, 5, 1]]},
	{"n": 6, "pairs": [[5, 3, 3, 3], [3, 4, 1, 3], [1, 4, 0, 5], [0, 4, 2, 0], [3, 0, 5, 1], [5, 2, 1, 2]]},
	{"n": 6, "pairs": [[3, 5, 5, 4], [5, 3, 5, 1], [5, 0, 4, 3], [4, 4, 0, 4], [1, 4, 0, 2], [1, 2, 1, 0]]},
	{"n": 6, "pairs": [[3, 2, 5, 4], [5, 5, 0, 3], [0, 2, 1, 0], [1, 1, 1, 3], [1, 4, 4, 1], [4, 0, 5, 1]]},
	{"n": 7, "pairs": [[4, 4, 6, 5], [6, 4, 5, 1], [5, 2, 3, 2], [3, 1, 0, 1], [1, 1, 1, 6], [0, 6, 1, 3]]},
	{"n": 7, "pairs": [[0, 6, 5, 5], [4, 5, 1, 0], [1, 1, 4, 4], [5, 4, 2, 2], [3, 2, 6, 0], [5, 0, 3, 1]]},
	{"n": 7, "pairs": [[6, 4, 5, 6], [5, 5, 6, 3], [6, 2, 0, 4], [0, 5, 4, 4], [4, 3, 2, 3], [2, 2, 3, 3]]},
	{"n": 7, "pairs": [[3, 5, 3, 3], [4, 3, 0, 5], [1, 5, 1, 3], [1, 2, 5, 2], [6, 2, 6, 5], [5, 5, 6, 6]]},
	{"n": 8, "pairs": [[0, 7, 4, 7], [5, 7, 1, 6], [0, 6, 5, 0], [6, 0, 4, 1], [3, 1, 1, 5], [2, 5, 6, 2], [7, 2, 7, 5]]},
	{"n": 8, "pairs": [[1, 2, 1, 4], [2, 4, 4, 2], [4, 1, 5, 2], [5, 3, 7, 7], [6, 7, 4, 4], [4, 5, 1, 5], [1, 6, 3, 5]]},
	{"n": 9, "pairs": [[6, 0, 3, 8], [4, 8, 8, 5], [8, 4, 8, 1], [8, 0, 4, 1], [3, 1, 2, 3], [2, 2, 4, 3], [3, 3, 5, 4], [4, 4, 6, 6]]},
	{"n": 9, "pairs": [[7, 3, 8, 0], [7, 0, 5, 3], [5, 4, 8, 6], [8, 7, 7, 8], [7, 7, 5, 8], [4, 8, 2, 3], [2, 2, 3, 4], [4, 4, 4, 6]]}
]

const BOARD_ORIGIN := Vector2(44.0, 26.0)
const BOARD_PX := 342.0
const BTN_PREV := Rect2(422.0, 310.0, 92.0, 32.0)
const BTN_NEXT := Rect2(522.0, 310.0, 92.0, 32.0)
const BTN_RESET := Rect2(422.0, 268.0, 192.0, 32.0)

var _lvl_idx: int = 0
var _n: int = 5
var _endpoints: Dictionary = {} # Vector2i(c, r) -> color_idx
var _pairs: Array = []          # Array of [Vector2i, Vector2i]
var _paths: Dictionary = {}     # int color_idx -> Array of Vector2i
var _drag_color: int = -1
var _solved: bool = false
var _solved_lvls: Dictionary = {}
var _anim_t: float = 0.0


func get_game_title() -> String:
	return ConfigManager.t("g_pipes", "Потік")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_pp_hint", "Протягніть трубу між кружками одного кольору | ПКМ — стерти | PgUp/PgDn — рівень")


func reset_game() -> void:
	_lvl_idx = clampi(_lvl_idx, 0, LEVELS.size() - 1)
	_load_level(_lvl_idx)
	super.reset_game()


func _load_level(idx: int) -> void:
	_lvl_idx = posmod(idx, LEVELS.size())
	var lv: Dictionary = LEVELS[_lvl_idx]
	_n = int(lv["n"])
	_endpoints.clear()
	_pairs.clear()
	_paths.clear()
	_drag_color = -1
	_solved = false
	var raw_pairs: Array = lv["pairs"]
	for ci in range(raw_pairs.size()):
		var p: Array = raw_pairs[ci]
		var a := Vector2i(int(p[1]), int(p[0]))
		var b := Vector2i(int(p[3]), int(p[2]))
		_pairs.append([a, b])
		_endpoints[a] = ci
		_endpoints[b] = ci
		_paths[ci] = []
	status_changed.emit(ConfigManager.t("mg_pp_start", "Рівень %d/%d (%dx%d): з'єднайте всі %d потоки!") % [_lvl_idx + 1, LEVELS.size(), _n, _n, _pairs.size()])
	queue_redraw()


func _cell_size() -> float:
	return BOARD_PX / float(_n)


func _cell_at(pos: Vector2) -> Vector2i:
	var cs := _cell_size()
	var c := int(floorf((pos.x - BOARD_ORIGIN.x) / cs))
	var r := int(floorf((pos.y - BOARD_ORIGIN.y) / cs))
	if c >= 0 and c < _n and r >= 0 and r < _n:
		return Vector2i(c, r)
	return Vector2i(-1, -1)


func _is_pair_connected(ci: int) -> bool:
	var path: Array = _paths.get(ci, [])
	if path.size() < 2:
		return false
	var pair: Array = _pairs[ci]
	var a: Vector2i = pair[0]
	var b: Vector2i = pair[1]
	return (path[0] == a and path[-1] == b) or (path[0] == b and path[-1] == a)


func _occupied_cells_count() -> int:
	var seen := {}
	for ep in _endpoints.keys():
		seen[ep] = true
	for ci in _paths.keys():
		for cell in (_paths[ci] as Array):
			seen[cell] = true
	return seen.size()


func _owner_at(cell: Vector2i) -> int:
	if _endpoints.has(cell):
		return int(_endpoints[cell])
	for ci in _paths.keys():
		if (_paths[ci] as Array).has(cell):
			return int(ci)
	return -1


func _check_win() -> void:
	if _solved:
		return
	var all_conn := true
	for ci in range(_pairs.size()):
		if not _is_pair_connected(ci):
			all_conn = false
			break
	if not all_conn:
		return
	var filled := _occupied_cells_count()
	if filled == _n * _n:
		_solved = true
		_solved_lvls[_lvl_idx] = true
		_drag_color = -1
		add_score(120 + _n * 25)
		AudioSfx.play_fanfare()
		status_changed.emit(ConfigManager.t("mg_pp_win", "ПОТІК ЗАМКНЕНО! 100%% заповнення! Натисніть «Наст. ▶» або [PgDn]"))
	else:
		status_changed.emit(ConfigManager.t("mg_pp_need_fill", "Усі пари з'єднано, але заповнено %d/%d клітинок! Займіть усе поле.") % [filled, _n * _n])


func on_mouse_click(pos: Vector2) -> void:
	if BTN_PREV.has_point(pos):
		_load_level(_lvl_idx - 1)
		AudioSfx.play_ui_click()
		return
	if BTN_NEXT.has_point(pos):
		_load_level(_lvl_idx + 1)
		AudioSfx.play_ui_click()
		return
	if BTN_RESET.has_point(pos):
		_load_level(_lvl_idx)
		AudioSfx.play_ui_click()
		return
	if _solved:
		return
	var cell := _cell_at(pos)
	if cell.x < 0:
		return
	if _endpoints.has(cell):
		var ci := int(_endpoints[cell])
		_drag_color = ci
		_paths[ci] = [cell]
		AudioSfx.play_switch()
		queue_redraw()
	else:
		var ow := _owner_at(cell)
		if ow >= 0:
			var arr: Array = _paths[ow]
			var idx := arr.find(cell)
			if idx >= 0:
				_paths[ow] = arr.slice(0, idx + 1)
				_drag_color = ow
				AudioSfx.play_switch()
				queue_redraw()


func on_right_click(pos: Vector2) -> void:
	var cell := _cell_at(pos)
	if cell.x < 0 or _solved:
		return
	var ow := _owner_at(cell)
	if ow >= 0:
		_paths[ow] = []
		AudioSfx.play_ui_click()
		queue_redraw()


func on_mouse_move(pos: Vector2) -> void:
	if _drag_color < 0 or _solved:
		return
	var cell := _cell_at(pos)
	if cell.x < 0:
		return
	var path: Array = _paths.get(_drag_color, [])
	if path.is_empty():
		return
	var head: Vector2i = path[-1]
	if cell == head:
		return
	# Backtrack one step if hovering previous segment
	if path.size() >= 2 and cell == path[-2]:
		path.pop_back()
		queue_redraw()
		return
	# Only allow orthogonal single-cell step (and prevent walking past already finished pair unless backtracking)
	if abs(cell.x - head.x) + abs(cell.y - head.y) != 1:
		return
	var pair: Array = _pairs[_drag_color]
	if path.size() >= 2 and (head == pair[0] or head == pair[1]):
		return
	# Reject stepping onto another color's endpoint
	if _endpoints.has(cell) and int(_endpoints[cell]) != _drag_color:
		return
	# If stepping onto self path earlier, truncate self loop
	var self_idx := path.find(cell)
	if self_idx >= 0:
		_paths[_drag_color] = path.slice(0, self_idx + 1)
		queue_redraw()
		return
	# Cut through another color's pipe if crossed
	for other_ci in _paths.keys():
		if int(other_ci) == _drag_color:
			continue
		var op: Array = _paths[other_ci]
		var oidx := op.find(cell)
		if oidx >= 0:
			_paths[other_ci] = op.slice(0, oidx)
	path.append(cell)
	_paths[_drag_color] = path
	if cell == pair[0] or cell == pair[1]:
		AudioSfx.play_puzzle_snap()
		_check_win()
	queue_redraw()


func on_mouse_release(_pos: Vector2) -> void:
	_drag_color = -1
	_check_win()
	queue_redraw()


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEUP:
		_load_level(_lvl_idx - 1)
	elif phys_key == KEY_PAGEDOWN:
		_load_level(_lvl_idx + 1)


func step_game(delta: float) -> void:
	_anim_t += delta
	if _solved:
		queue_redraw()


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.06, 0.08, 0.14), Color(0.03, 0.04, 0.08))

	var cs := _cell_size()
	draw_bevel_rect(self, Rect2(BOARD_ORIGIN - Vector2(5, 5), Vector2(BOARD_PX + 10, BOARD_PX + 10)), Color(0.09, 0.11, 0.18), Color(0.34, 0.58, 0.86), 0.26)

	# Grid cells & subtle tint of occupied pipe
	for r in range(_n):
		for c in range(_n):
			var cr := Rect2(BOARD_ORIGIN + Vector2(float(c) * cs, float(r) * cs), Vector2(cs, cs))
			var ow := _owner_at(Vector2i(c, r))
			if ow >= 0:
				var oc: Color = PIPE_COLORS[ow % PIPE_COLORS.size()]
				draw_rect(cr, Color(oc.r, oc.g, oc.b, 0.18))
			draw_rect(cr, Color(0.18, 0.24, 0.34), false, 1.0)

	# Draw pipe paths with soft glow core
	for ci in range(_pairs.size()):
		var path: Array = _paths.get(ci, [])
		var col: Color = PIPE_COLORS[ci % PIPE_COLORS.size()]
		var done := _is_pair_connected(ci)
		var pw := cs * (0.34 + (0.04 * sin(_anim_t * 5.0) if done else 0.0))
		if path.size() >= 2:
			var pts := PackedVector2Array()
			for cell: Vector2i in path:
				pts.append(BOARD_ORIGIN + Vector2((float(cell.x) + 0.5) * cs, (float(cell.y) + 0.5) * cs))
			draw_polyline(pts, Color(col.r, col.g, col.b, 0.28), pw * 1.35, true)
			draw_polyline(pts, col, pw, true)
			draw_polyline(pts, col.lightened(0.32), pw * 0.30, true)
			for pt in pts:
				draw_circle(pt, pw * 0.48, col)

	# Draw glossy port nodes
	for ci in range(_pairs.size()):
		var col: Color = PIPE_COLORS[ci % PIPE_COLORS.size()]
		var pair: Array = _pairs[ci]
		for pt_cell: Vector2i in pair:
			var center := BOARD_ORIGIN + Vector2((float(pt_cell.x) + 0.5) * cs, (float(pt_cell.y) + 0.5) * cs)
			draw_gloss_orb(self, center, cs * 0.36, col)
			draw_circle(center, cs * 0.15, Color(1, 1, 1, 0.82))

	# Info panel
	draw_bevel_rect(self, Rect2(410, 26, 216, 338), Color(0.09, 0.12, 0.19), Color(0.84, 0.68, 0.28), 0.24)
	draw_shadow_string(self, f, Vector2(418, 56), ConfigManager.t("mg_pp_hdr", "ПОТІК %d / %d") % [_lvl_idx + 1, LEVELS.size()], HORIZONTAL_ALIGNMENT_CENTER, 200, 18, Color(1.0, 0.86, 0.36))
	draw_string(f, Vector2(418, 84), ConfigManager.t("mg_pp_grid", "Сітка: %dx%d  |  Пар: %d") % [_n, _n, _pairs.size()], HORIZONTAL_ALIGNMENT_CENTER, 200, 14, Color(0.84, 0.90, 0.96))

	var conn_cnt := 0
	for ci in range(_pairs.size()):
		if _is_pair_connected(ci):
			conn_cnt += 1
	var occ := _occupied_cells_count()
	var pct := int(roundf(100.0 * float(occ) / float(_n * _n)))
	draw_shadow_string(self, f, Vector2(418, 122), ConfigManager.t("mg_pp_connected", "З'єднано: %d / %d") % [conn_cnt, _pairs.size()], HORIZONTAL_ALIGNMENT_CENTER, 200, 15, Color(0.45, 0.95, 0.60) if conn_cnt == _pairs.size() else Color.WHITE)
	draw_string(f, Vector2(418, 150), ConfigManager.t("mg_pp_fill", "Заповнення: %d%% (%d/%d)") % [pct, occ, _n * _n], HORIZONTAL_ALIGNMENT_CENTER, 200, 14, Color(0.38, 0.88, 1.0))
	draw_string(f, Vector2(418, 190), ConfigManager.t("mg_solved", "Пройдено: %d/%d") % [_solved_lvls.size(), LEVELS.size()], HORIZONTAL_ALIGNMENT_CENTER, 200, 14, Color(0.95, 0.80, 0.36))

	draw_ui_btn(self, BTN_RESET, ConfigManager.t("mg_pp_reset_lvl", "Скинути рівень"), true, Color(0.84, 0.34, 0.28))
	draw_ui_btn(self, BTN_PREV, ConfigManager.t("mg_prev", "◀ Попер."), true, Color(0.82, 0.66, 0.28))
	draw_ui_btn(self, BTN_NEXT, ConfigManager.t("mg_next", "Наст. ▶"), true, Color(0.28, 0.86, 0.56) if _solved else Color(0.82, 0.66, 0.28))
	draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.22)

	if _solved:
		draw_bevel_rect(self, Rect2(44, 372, 342, 24), Color(0.10, 0.44, 0.20, 0.95), Color(0.55, 0.98, 0.65), 0.20)
		draw_shadow_string(self, f, Vector2(44, 389), ConfigManager.t("mg_victory_next", "ПЕРЕМОГА! Натисніть «Наст. ▶» або [PgDn]"), HORIZONTAL_ALIGNMENT_CENTER, 342, 13, Color.WHITE)
