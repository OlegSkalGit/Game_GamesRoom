extends MinigameBase

const LEVELS := [
	{"name": "Серце", "rows": [".#.#.", "#####", "#####", ".###.", "..#.."]},
	{"name": "Смайл", "rows": [".#.#.", ".#.#.", ".....", "#...#", ".###."]},
	{"name": "Стрілка", "rows": ["..#..", ".###.", "#####", "..#..", "..#.."]},
	{"name": "Корона", "rows": ["#.#.#", "#####", "#####", ".###.", "#####"]},
	{"name": "Будинок", "rows": ["...#...", "..###..", ".#####.", "#######", ".##.##.", ".##.##.", ".#####."]},
	{"name": "Якір", "rows": ["...#...", "..#.#..", "...#...", ".#####.", "...#...", "#..#..#", ".#####."]},
	{"name": "Ключ", "rows": ["###....", "#.#.###", "###.#.#", "..#....", "..###..", "..#....", "..##..."]},
	{"name": "Ялинка", "rows": ["...#...", "..###..", ".#####.", "..###..", ".#####.", "#######", "...#..."]},
	{"name": "Череп", "rows": ["..####..", ".######.", "########", "##.##.##", "########", ".##..##.", "..####..", "..#..#.."]},
	{"name": "Гриб", "rows": ["..####..", ".##..##.", "##.##.##", "########", ".######.", "..####..", "..#..#..", "..####.."]},
	{"name": "Ракета", "rows": ["...##...", "..####..", "..####..", ".##..##.", ".######.", "###..###", "#.####.#", "..#..#.."]},
	{"name": "Кіт", "rows": ["#......#", "##....##", "########", "##.##.##", "########", ".##..##.", ".######.", "..####.."]},
	{"name": "Метелик", "rows": ["##....##", "###..###", "########", ".######.", "###..###", "##.##.##", "##....##", ".#....#."]},
	{"name": "Діамант", "rows": ["....#....", "...###...", "..#####..", ".#######.", "#########", ".#######.", "..#####..", "...###...", "....#...."]},
	{"name": "Кубок", "rows": [".########.", "##.####.##", "#..####..#", "##.####.##", ".########.", "..######..", "...####...", "....##....", "...####...", ".########."]},
	{"name": "Парусник", "rows": ["....#.....", "....##....", "...###....", "..####....", ".#####....", "######....", "....#.....", "##########", ".########.", "..######.."]},
	{"name": "Замок", "rows": ["##..##..##", "##..##..##", "##########", "##########", "###.##.###", "###.##.###", "##########", "####..####", "####..####", "####..####"]},
	{"name": "Меч і Щит", "rows": ["....##....", "...####...", "..######..", "###.##.###", "##########", "##########", ".########.", "..######..", "...####...", "....##...."]},
	{"name": "Кристал", "rows": ["..######..", ".########.", "##.####.##", "##########", ".########.", "..######..", "...####...", "....##....", "...####...", "..######.."]},
	{"name": "Сова", "rows": [".#......#.", "###....###", "##########", "##.##.##.#", "##########", "..######..", ".########.", "###.##.###", ".###..###.", "..##..##.."]},
	{"name": "Маяк", "rows": ["....##....", "...####...", "..#....#..", "...####...", "...####...", "..######..", "..##..##..", "..######..", ".########.", "##########"]},
	{"name": "Нота", "rows": [".....#####..", ".....#######", ".....##...##", ".....##...##", ".....##...##", ".....##...##", "..#####...##", ".######.####", ".######.####", "..####...##.", "............", "............"]},
	{"name": "Годинник", "rows": ["############", ".##########.", "..########..", "...######...", "....####....", ".....##.....", ".....##.....", "....####....", "...######...", "..########..", ".##########.", "############"]},
	{"name": "Дракон", "rows": ["..###....###", ".#####..####", "###.#######.", "########....", ".######.....", "..########..", "..#########.", ".###.######.", "###..#####..", "....#####...", "...###.###..", "..###...###."]},
	{"name": "Амфора", "rows": ["..######..", "...####...", "....##....", "..######..", ".########.", "##########", "##########", ".########.", "..######..", ".########."]},
	{"name": "Ключ-Хрест", "rows": ["....##....", "....##....", "..######..", "##########", "##########", "..######..", "....##....", "....##....", "...####...", "..######.."]},
	{"name": "Літак", "rows": [".....##.....", ".....##.....", "....####....", "..########..", "############", "############", "....####....", ".....##.....", ".....##.....", "...######...", "..########..", "............"]},
	{"name": "Соняшник", "rows": ["....####....", "..########..", ".###.##.###.", "###.####.###", "###.####.###", ".###.##.###.", "..########..", "....####....", ".....##.....", "..#..##..#..", "..###..###..", "....####...."]}
]

const BTN_PREV := Rect2(442.0, 294.0, 82.0, 30.0)
const BTN_NEXT := Rect2(532.0, 294.0, 82.0, 30.0)
const BTN_HINT := Rect2(442.0, 254.0, 82.0, 30.0)
const BTN_CLEAR := Rect2(532.0, 254.0, 82.0, 30.0)

var _lvl_idx: int = 0
var _rows: int = 5
var _cols: int = 5
var _target: Array = [] # 0 or 1
var _grid: Array = []   # 0=empty, 1=filled, 2=X mark
var _row_clues: Array = []
var _col_clues: Array = []
var _cur: Vector2i = Vector2i.ZERO
var _paint_val: int = -1
var _dragging_paint: bool = false
var _solved: bool = false
var _solved_lvls: Dictionary = {}


func get_game_title() -> String:
	return ConfigManager.t("g_nonogram", "Нонограми")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_ng_hint", "ЛКМ — замалювати | ПКМ — хрестик (X) | H — підказка | PgUp/PgDn — рівень | R — заново")


func reset_game() -> void:
	_lvl_idx = clampi(_lvl_idx, 0, LEVELS.size() - 1)
	_load_level(_lvl_idx)
	super.reset_game()


func _compute_line_clues(seq: Array) -> Array:
	var out: Array = []
	var run := 0
	for v in seq:
		if int(v) == 1:
			run += 1
		elif run > 0:
			out.append(run)
			run = 0
	if run > 0:
		out.append(run)
	if out.is_empty():
		out.append(0)
	return out


func _load_level(idx: int) -> void:
	_lvl_idx = posmod(idx, LEVELS.size())
	var lv: Dictionary = LEVELS[_lvl_idx]
	var lines: Array = lv["rows"]
	_rows = lines.size()
	_cols = str(lines[0]).length()
	_target.clear()
	_grid.clear()
	for r in range(_rows):
		var s := str(lines[r])
		var trow: Array = []
		var grow: Array = []
		for c in range(_cols):
			trow.append(1 if s[c] == "#" else 0)
			grow.append(0)
		_target.append(trow)
		_grid.append(grow)
	_row_clues.clear()
	for r in range(_rows):
		_row_clues.append(_compute_line_clues(_target[r]))
	_col_clues.clear()
	for c in range(_cols):
		var col_seq: Array = []
		for r in range(_rows):
			col_seq.append(_target[r][c])
		_col_clues.append(_compute_line_clues(col_seq))
	_cur = Vector2i.ZERO
	_solved = false
	_dragging_paint = false
	_paint_val = -1
	status_changed.emit(ConfigManager.t("mg_ng_start", "Нонограма %d/%d (%dx%d): відкрийте малюнок за підказками!") % [_lvl_idx + 1, LEVELS.size(), _cols, _rows])
	queue_redraw()


func _layout() -> Dictionary:
	var clue_w := 88.0
	var clue_h := 72.0
	var max_board := Vector2(418.0 - clue_w, 376.0 - clue_h)
	var cell := floorf(minf(max_board.x / float(_cols), max_board.y / float(_rows)))
	cell = clampf(cell, 20.0, 46.0)
	var ox := 16.0 + clue_w
	var oy := 16.0 + clue_h
	return {"ox": ox, "oy": oy, "cell": cell}


func _check_win() -> void:
	if _solved:
		return
	for r in range(_rows):
		for c in range(_cols):
			var filled := 1 if int(_grid[r][c]) == 1 else 0
			if filled != int(_target[r][c]):
				return
	_solved = true
	_solved_lvls[_lvl_idx] = true
	add_score(100 + _rows * _cols * 2)
	AudioSfx.play_fanfare()
	status_changed.emit(ConfigManager.t("mg_ng_solved_msg", "РОЗГАДАНО «%s»! Натисніть «Далі ▶» або [PgDn]") % ConfigManager.t("mg_ng_lvl_%d" % (_lvl_idx + 1), str(LEVELS[_lvl_idx]["name"])))
	queue_redraw()


func _toggle_cell(c: int, r: int, target_val: int) -> void:
	if _solved or r < 0 or r >= _rows or c < 0 or c >= _cols:
		return
	if int(_grid[r][c]) == target_val:
		return
	_grid[r][c] = target_val
	_cur = Vector2i(c, r)
	AudioSfx.play_switch()
	_check_win()
	queue_redraw()


func _give_hint() -> void:
	if _solved:
		return
	for r in range(_rows):
		for c in range(_cols):
			if int(_target[r][c]) == 1 and int(_grid[r][c]) != 1:
				_grid[r][c] = 1
				AudioSfx.play_coin()
				_check_win()
				queue_redraw()
				return
	for r in range(_rows):
		for c in range(_cols):
			if int(_target[r][c]) == 0 and int(_grid[r][c]) == 1:
				_grid[r][c] = 2
				AudioSfx.play_switch()
				_check_win()
				queue_redraw()
				return


func _cell_at(pos: Vector2) -> Vector2i:
	var lay := _layout()
	var ox := float(lay["ox"])
	var oy := float(lay["oy"])
	var cell := float(lay["cell"])
	var c := int(floorf((pos.x - ox) / cell))
	var r := int(floorf((pos.y - oy) / cell))
	if c >= 0 and c < _cols and r >= 0 and r < _rows:
		return Vector2i(c, r)
	return Vector2i(-1, -1)


func on_mouse_click(pos: Vector2) -> void:
	if BTN_PREV.has_point(pos):
		_load_level(_lvl_idx - 1)
		AudioSfx.play_ui_click()
		return
	if BTN_NEXT.has_point(pos):
		_load_level(_lvl_idx + 1)
		AudioSfx.play_ui_click()
		return
	if BTN_HINT.has_point(pos):
		_give_hint()
		return
	if BTN_CLEAR.has_point(pos):
		for r in range(_rows):
			for c in range(_cols):
				_grid[r][c] = 0
		_solved = false
		AudioSfx.play_ui_click()
		queue_redraw()
		return
	var rc := _cell_at(pos)
	if rc.x >= 0 and not _solved:
		var cur_v := int(_grid[rc.y][rc.x])
		_paint_val = 0 if cur_v == 1 else 1
		_dragging_paint = true
		_toggle_cell(rc.x, rc.y, _paint_val)


func on_right_click(pos: Vector2) -> void:
	var rc := _cell_at(pos)
	if rc.x >= 0 and not _solved:
		var cur_v := int(_grid[rc.y][rc.x])
		var nxt := 0 if cur_v == 2 else 2
		_toggle_cell(rc.x, rc.y, nxt)


func on_mouse_move(pos: Vector2) -> void:
	if not _dragging_paint or _solved or _paint_val < 0:
		return
	var rc := _cell_at(pos)
	if rc.x >= 0:
		_toggle_cell(rc.x, rc.y, _paint_val)


func on_mouse_release(_pos: Vector2) -> void:
	_dragging_paint = false
	_paint_val = -1


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEUP:
		_load_level(_lvl_idx - 1); return
	if phys_key == KEY_PAGEDOWN:
		_load_level(_lvl_idx + 1); return
	if phys_key == KEY_H:
		_give_hint(); return
	if is_left_key(phys_key):
		_cur.x = maxi(0, _cur.x - 1); queue_redraw()
	elif is_right_key(phys_key):
		_cur.x = mini(_cols - 1, _cur.x + 1); queue_redraw()
	elif is_up_key(phys_key):
		_cur.y = maxi(0, _cur.y - 1); queue_redraw()
	elif is_down_key(phys_key):
		_cur.y = mini(_rows - 1, _cur.y + 1); queue_redraw()
	elif is_action_key(phys_key):
		var v := 0 if int(_grid[_cur.y][_cur.x]) == 1 else 1
		_toggle_cell(_cur.x, _cur.y, v)
	elif phys_key == KEY_X:
		var v := 0 if int(_grid[_cur.y][_cur.x]) == 2 else 2
		_toggle_cell(_cur.x, _cur.y, v)


func _row_done(r: int) -> bool:
	var seq: Array = []
	for c in range(_cols):
		seq.append(1 if int(_grid[r][c]) == 1 else 0)
	return _compute_line_clues(seq) == _row_clues[r]


func _col_done(c: int) -> bool:
	var seq: Array = []
	for r in range(_rows):
		seq.append(1 if int(_grid[r][c]) == 1 else 0)
	return _compute_line_clues(seq) == _col_clues[c]


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	MinigameBase.draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.07, 0.10, 0.15), Color(0.03, 0.05, 0.08))

	var lay := _layout()
	var ox := float(lay["ox"])
	var oy := float(lay["oy"])
	var cell := float(lay["cell"])

	# Row clues
	for r in range(_rows):
		var done := _row_done(r)
		var clues_arr: Array = _row_clues[r]
		var txt := ""
		for k in clues_arr:
			txt += str(k) + " "
		var cy := oy + float(r) * cell
		draw_rect(Rect2(10.0, cy + 1.0, ox - 14.0, cell - 2.0), Color(0.11, 0.14, 0.21))
		MinigameBase.draw_shadow_string(self, f, Vector2(12.0, cy + cell * 0.68), txt.strip_edges(), HORIZONTAL_ALIGNMENT_RIGHT, ox - 20.0, 12, Color(0.38, 0.56, 0.44) if done else Color(0.92, 0.94, 0.98))

	# Column clues
	for c in range(_cols):
		var done := _col_done(c)
		var clues_arr: Array = _col_clues[c]
		var cx := ox + float(c) * cell
		draw_rect(Rect2(cx + 1.0, 10.0, cell - 2.0, oy - 14.0), Color(0.11, 0.14, 0.21))
		var base_y := oy - 8.0 - float(clues_arr.size() - 1) * 14.0
		for ci in range(clues_arr.size()):
			MinigameBase.draw_shadow_string(self, f, Vector2(cx, base_y + float(ci) * 14.0), str(clues_arr[ci]), HORIZONTAL_ALIGNMENT_CENTER, cell, 12, Color(0.38, 0.56, 0.44) if done else Color(0.92, 0.94, 0.98))

	# Grid cells
	for r in range(_rows):
		for c in range(_cols):
			var cr := Rect2(ox + float(c) * cell, oy + float(r) * cell, cell, cell)
			var val := int(_grid[r][c])
			if val == 1:
				var fcol := Color(0.16, 0.72, 0.48) if _solved else Color(0.16, 0.28, 0.46)
				MinigameBase.draw_bevel_rect(self, cr, fcol, Color(0.45, 0.62, 0.80), 0.22)
			else:
				draw_rect(cr, Color(0.90, 0.92, 0.95))
				draw_rect(cr, Color(0.55, 0.60, 0.68), false, 1.0)
			if val == 2:
				var p1 := cr.position + Vector2(cell * 0.24, cell * 0.24)
				var p2 := cr.end - Vector2(cell * 0.24, cell * 0.24)
				draw_line(p1, p2, Color(0.76, 0.24, 0.24), 2.0)
				draw_line(Vector2(p2.x, p1.y), Vector2(p1.x, p2.y), Color(0.76, 0.24, 0.24), 2.0)
			if not _solved and _cur == Vector2i(c, r):
				draw_rect(cr.grow(-1.0), Color(0.98, 0.76, 0.18), false, 2.0)

	# 5x5 major subgrid dividers
	for r in range(0, _rows + 1, 5):
		draw_line(Vector2(ox, oy + float(r) * cell), Vector2(ox + float(_cols) * cell, oy + float(r) * cell), Color(0.10, 0.14, 0.22), 2.5)
	for c in range(0, _cols + 1, 5):
		draw_line(Vector2(ox + float(c) * cell, oy), Vector2(ox + float(c) * cell, oy + float(_rows) * cell), Color(0.10, 0.14, 0.22), 2.5)
	draw_rect(Rect2(ox, oy, float(_cols) * cell, float(_rows) * cell), Color(0.84, 0.68, 0.28), false, 2.5)

	# Right info panel
	MinigameBase.draw_bevel_rect(self, Rect2(432, 24, 192, 336), Color(0.09, 0.12, 0.18), Color(0.84, 0.68, 0.28), 0.18)
	MinigameBase.draw_shadow_string(self, f, Vector2(440, 52), ConfigManager.t("mg_level_of", "Рівень %d / %d") % [_lvl_idx + 1, LEVELS.size()], HORIZONTAL_ALIGNMENT_CENTER, 176, 17, Color(1.0, 0.86, 0.34))
	draw_string(f, Vector2(440, 78), ConfigManager.t("mg_ng_size", "Розмір: %dx%d") % [_cols, _rows], HORIZONTAL_ALIGNMENT_CENTER, 176, 14, Color(0.80, 0.88, 0.95))
	draw_string(f, Vector2(440, 106), ConfigManager.t("mg_solved", "Пройдено: %d/%d") % [_solved_lvls.size(), LEVELS.size()], HORIZONTAL_ALIGNMENT_CENTER, 176, 14, Color(0.42, 0.94, 0.56))
	if _solved:
		MinigameBase.draw_shadow_string(self, f, Vector2(440, 144), "★ %s ★" % ConfigManager.t("mg_ng_lvl_%d" % (_lvl_idx + 1), str(LEVELS[_lvl_idx]["name"])), HORIZONTAL_ALIGNMENT_CENTER, 176, 16, Color(0.45, 0.98, 0.58))
	else:
		draw_string(f, Vector2(440, 144), ConfigManager.t("mg_ng_unknown", "Малюнок: ???"), HORIZONTAL_ALIGNMENT_CENTER, 176, 15, Color(0.70, 0.75, 0.82))
	draw_string(f, Vector2(440, 184), ConfigManager.t("mg_ng_controls_box", "ЛКМ: заповнити\nПКМ: відмітка X"), HORIZONTAL_ALIGNMENT_CENTER, 176, 13, Color(0.75, 0.82, 0.88))

	draw_ui_btn(self, BTN_HINT, ConfigManager.t("mg_hint", "Підказка"), not _solved, Color(0.28, 0.86, 0.50))
	draw_ui_btn(self, BTN_CLEAR, ConfigManager.t("mg_clear", "Очистити"), true, Color(0.84, 0.34, 0.28))
	draw_ui_btn(self, BTN_PREV, ConfigManager.t("mg_prev", "◀ Попер."), true, Color(0.82, 0.66, 0.28))
	draw_ui_btn(self, BTN_NEXT, ConfigManager.t("mg_next", "Наст. ▶"), true, Color(0.28, 0.86, 0.56) if _solved else Color(0.82, 0.66, 0.28))
	MinigameBase.draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.22)
