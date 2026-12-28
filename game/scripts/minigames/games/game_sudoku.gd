extends MinigameBase

const BOARD_POS := Vector2(40.0, 24.0)
const CELL := 39.0
const DIFFS := [
	{"name": "Легко", "holes": 32},
	{"name": "Норма", "holes": 43},
	{"name": "Важко", "holes": 51}
]
const NUM_STAGES := 15

var _diff_idx: int = 0
var _stage: int = 1
var _sol: Array = []
var _grid: Array = []
var _fixed: Array = []
var _notes: Dictionary = {} # Vector2i -> Array of int
var _note_mode: bool = false
var _help_missing: bool = false
var _sel: Vector2i = Vector2i(0, 0)
var _won: bool = false
var _mistakes: int = 0
var _scored_cells: Dictionary = {}
var _solved_lvls: Dictionary = {}

const BTN_NUMS_OX := 424.0
const BTN_NUMS_OY := 124.0
const BTN_NUMS_SY := 42.0
const BTN_NUMS_H := 36.0


func get_game_title() -> String:
	return ConfigManager.t("g_sudoku", "Судоку")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_sudoku", "Миша/Стрілки — клітинка | 1-9 — цифра | N — нотатки | H — підказка | PgUp/PgDn — завдання")


func reset_game() -> void:
	_build_puzzle(_diff_idx, _stage)
	super.reset_game()


func _count_solutions(g: Array, limit: int) -> int:
	# MRV backtracking counter verifying unique Sudoku solution (< 2ms!)
	var best_r := -1; var best_c := -1; var best_mask := 0; var best_cnt := 10
	for r in range(9):
		for c in range(9):
			if int(g[r][c]) != 0:
				continue
			var used := 0
			for k in range(9):
				var rv := int(g[r][k])
				var cv := int(g[k][c])
				if rv > 0: used |= (1 << rv)
				if cv > 0: used |= (1 << cv)
			var br := (r / 3) * 3; var bc := (c / 3) * 3
			for dr in range(3):
				for dc in range(3):
					var bv := int(g[br + dr][bc + dc])
					if bv > 0: used |= (1 << bv)
			var cand_mask := 0; var cand_cnt := 0
			for d in range(1, 10):
				if (used & (1 << d)) == 0:
					cand_mask |= (1 << d)
					cand_cnt += 1
			if cand_cnt == 0:
				return 0
			if cand_cnt < best_cnt:
				best_cnt = cand_cnt; best_r = r; best_c = c; best_mask = cand_mask
				if cand_cnt == 1:
					break
		if best_cnt == 1:
			break
	if best_r == -1:
		return 1
	var total := 0
	for d in range(1, 10):
		if (best_mask & (1 << d)) != 0:
			g[best_r][best_c] = d
			total += _count_solutions(g, limit - total)
			g[best_r][best_c] = 0
			if total >= limit:
				return total
	return total


func _build_puzzle(d_idx: int, st: int = -1) -> void:
	_diff_idx = clampi(d_idx, 0, DIFFS.size() - 1)
	if st > 0: _stage = clampi(st, 1, NUM_STAGES)
	_won = false
	_mistakes = 0
	_notes.clear()
	_scored_cells.clear()
	game_over = false

	var rng := RandomNumberGenerator.new()
	rng.seed = 90000 + _diff_idx * 1000 + _stage * 73

	var digits := [1, 2, 3, 4, 5, 6, 7, 8, 9]
	for i in range(digits.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp := int(digits[i]); digits[i] = digits[j]; digits[j] = tmp
	var row_ord: Array = []
	var col_ord: Array = []
	for band in range(3):
		var sr := [0, 1, 2]
		for i in range(2, 0, -1):
			var j := rng.randi() % (i + 1); var t := int(sr[i]); sr[i] = sr[j]; sr[j] = t
		for r: int in sr: row_ord.append(band * 3 + r)
		var sc := [0, 1, 2]
		for i in range(2, 0, -1):
			var j := rng.randi() % (i + 1); var t := int(sc[i]); sc[i] = sc[j]; sc[j] = t
		for c: int in sc: col_ord.append(band * 3 + c)

	_sol = []
	_grid = []
	_fixed = []
	for r in range(9):
		var srow: Array = []; var grow: Array = []; var frow: Array = []
		for c in range(9):
			var base_v := (int(row_ord[r]) * 3 + int(row_ord[r]) / 3 + int(col_ord[c])) % 9
			var val := int(digits[base_v])
			srow.append(val); grow.append(val); frow.append(true)
		_sol.append(srow); _grid.append(grow); _fixed.append(frow)

	var cells: Array = []
	for r in range(9):
		for c in range(9):
			cells.append(Vector2i(c, r))
	for i in range(cells.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp: Vector2i = cells[i]; cells[i] = cells[j]; cells[j] = tmp

	# Unique-solution preserving hole removal!
	var target_holes := int(DIFFS[_diff_idx]["holes"])
	var removed := 0
	var g_test: Array = []
	for r in range(9): g_test.append((_grid[r] as Array).duplicate())
	for p: Vector2i in cells:
		if removed >= target_holes:
			break
		var backup := int(g_test[p.y][p.x])
		g_test[p.y][p.x] = 0
		if _count_solutions(g_test, 2) == 1:
			_grid[p.y][p.x] = 0
			_fixed[p.y][p.x] = false
			removed += 1
		else:
			g_test[p.y][p.x] = backup

	_sel = cells[0]
	status_changed.emit(ConfigManager.t("mg_su_start", "%s #%d/%d | Порожніх: %d (унікальний розв'язок!)") % [ConfigManager.t("mg_su_d%d" % _diff_idx, str(DIFFS[_diff_idx]["name"])), _stage, NUM_STAGES, removed])
	queue_redraw()


func _put_digit(d: int) -> void:
	if _won or bool(_fixed[_sel.y][_sel.x]):
		return
	if _note_mode and d > 0:
		var arr: Array = _notes.get(_sel, [])
		if d in arr: arr.erase(d)
		else: arr.append(d); arr.sort()
		_notes[_sel] = arr
		AudioSfx.play_ui_click()
		queue_redraw()
		return
	_notes.erase(_sel)
	_grid[_sel.y][_sel.x] = d
	if d == 0:
		AudioSfx.play_switch()
	elif d == int(_sol[_sel.y][_sel.x]):
		if not _scored_cells.has(_sel):
			_scored_cells[_sel] = true
			add_score(35)
		AudioSfx.play_puzzle_snap()
		_check_win()
	else:
		_mistakes += 1
		AudioSfx.play_hit()
	queue_redraw()


func _use_hint() -> void:
	if _won:
		return
	for r in range(9):
		for c in range(9):
			if int(_grid[r][c]) != int(_sol[r][c]):
				_sel = Vector2i(c, r)
				_notes.erase(_sel)
				_grid[r][c] = int(_sol[r][c])
				_fixed[r][c] = true
				AudioSfx.play_powerup()
				_check_win()
				queue_redraw()
				return


func _check_win() -> void:
	var rem := 0
	for r in range(9):
		for c in range(9):
			if int(_grid[r][c]) != int(_sol[r][c]):
				rem += 1
	if rem == 0:
		_won = true
		_solved_lvls["%d_%d" % [_diff_idx, _stage]] = true
		game_over = true
		add_score(400)
		AudioSfx.play_fanfare()
		status_changed.emit(ConfigManager.t("mg_su_win", "СУДОКУ #%d ВИРІШЕНО!") % _stage)
	else:
		status_changed.emit(ConfigManager.t("mg_su_hud", "%s #%d | Залишилось: %d | Помилок: %d") % [ConfigManager.t("mg_su_d%d" % _diff_idx, str(DIFFS[_diff_idx]["name"])), _stage, rem, _mistakes])


func _missing_digits_for_cell(cell: Vector2i) -> Dictionary:
	var present := {}
	for k in range(9):
		if k != cell.x:
			var rv := int(_grid[cell.y][k])
			if rv > 0: present[rv] = true
		if k != cell.y:
			var cv := int(_grid[k][cell.x])
			if cv > 0: present[cv] = true
	var br := (cell.y / 3) * 3
	var bc := (cell.x / 3) * 3
	for dr in range(3):
		for dc in range(3):
			var r := br + dr
			var c := bc + dc
			if r == cell.y and c == cell.x:
				continue
			var bv := int(_grid[r][c])
			if bv > 0: present[bv] = true
	var missing := {}
	for d in range(1, 10):
		if not present.has(d):
			missing[d] = true
	return missing


func on_mouse_click(pos: Vector2) -> void:
	for i in range(DIFFS.size()):
		if Rect2(424.0 + float(i) * 62.0, 88.0, 58.0, 28.0).has_point(pos):
			_build_puzzle(i, _stage); score = 0; score_changed.emit(0); AudioSfx.play_ui_click(); return

	for d in range(1, 10):
		var r := (d - 1) / 3
		var c := (d - 1) % 3
		if Rect2(BTN_NUMS_OX + float(c) * 62.0, BTN_NUMS_OY + float(r) * BTN_NUMS_SY, 56.0, BTN_NUMS_H).has_point(pos):
			_put_digit(d); return

	if Rect2(424.0, 256.0, 88.0, 32.0).has_point(pos):
		_put_digit(0); return
	if Rect2(518.0, 256.0, 88.0, 32.0).has_point(pos):
		_use_hint(); return
	if Rect2(424.0, 294.0, 88.0, 32.0).has_point(pos):
		_note_mode = not _note_mode; AudioSfx.play_switch(); queue_redraw(); return
	if Rect2(518.0, 294.0, 88.0, 32.0).has_point(pos):
		_build_puzzle(_diff_idx, 1 if _stage >= NUM_STAGES else _stage + 1); AudioSfx.play_ui_click(); return
	if Rect2(424.0, 332.0, 182.0, 32.0).has_point(pos):
		_help_missing = not _help_missing; AudioSfx.play_switch(); queue_redraw(); return

	var gc := int(floor((pos.x - BOARD_POS.x) / CELL))
	var gr := int(floor((pos.y - BOARD_POS.y) / CELL))
	if gc >= 0 and gc < 9 and gr >= 0 and gr < 9:
		_sel = Vector2i(gc, gr)
		AudioSfx.play_ui_click()
		queue_redraw()


func on_right_click(pos: Vector2) -> void:
	var gc := int(floor((pos.x - BOARD_POS.x) / CELL))
	var gr := int(floor((pos.y - BOARD_POS.y) / CELL))
	if gc >= 0 and gc < 9 and gr >= 0 and gr < 9:
		_sel = Vector2i(gc, gr)
		_note_mode = not _note_mode
		queue_redraw()


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEDOWN:
		_build_puzzle(_diff_idx, 1 if _stage >= NUM_STAGES else _stage + 1); return
	elif phys_key == KEY_PAGEUP:
		_build_puzzle(_diff_idx, NUM_STAGES if _stage <= 1 else _stage - 1); return
	elif phys_key == KEY_N:
		_note_mode = not _note_mode; AudioSfx.play_switch(); queue_redraw(); return
	elif phys_key == KEY_M:
		_help_missing = not _help_missing; AudioSfx.play_switch(); queue_redraw(); return
	if is_left_key(phys_key): _sel.x = maxi(0, _sel.x - 1)
	elif is_right_key(phys_key): _sel.x = mini(8, _sel.x + 1)
	elif is_up_key(phys_key): _sel.y = maxi(0, _sel.y - 1)
	elif is_down_key(phys_key): _sel.y = mini(8, _sel.y + 1)
	elif phys_key == KEY_H or is_action_key(phys_key): _use_hint(); return
	elif phys_key == KEY_BACKSPACE or phys_key == KEY_DELETE or phys_key == KEY_0 or phys_key == KEY_KP_0: _put_digit(0); return
	elif phys_key >= KEY_1 and phys_key <= KEY_9: _put_digit(phys_key - KEY_0); return
	elif phys_key >= KEY_KP_1 and phys_key <= KEY_KP_9: _put_digit(phys_key - KEY_KP_0); return
	queue_redraw()


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	draw_rect(Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.06, 0.08, 0.12))
	var bw := CELL * 9.0
	draw_rect(Rect2(BOARD_POS - Vector2(4, 4), Vector2(bw + 8, bw + 8)), Color(0.84, 0.68, 0.28), false, 2.5)
	var sel_val := int(_grid[_sel.y][_sel.x])

	for r in range(9):
		for c in range(9):
			var rect := Rect2(BOARD_POS.x + float(c) * CELL, BOARD_POS.y + float(r) * CELL, CELL, CELL)
			var is_sel := (_sel.x == c and _sel.y == r)
			var is_peer := (_sel.x == c or _sel.y == r or (_sel.x / 3 == c / 3 and _sel.y / 3 == r / 3))
			var v := int(_grid[r][c])
			var bg := Color(0.20, 0.34, 0.46) if is_sel else (Color(0.14, 0.20, 0.28) if (sel_val > 0 and v == sel_val) else (Color(0.10, 0.13, 0.19) if is_peer else Color(0.08, 0.10, 0.15)))
			draw_rect(rect, bg)
			draw_rect(rect, Color(0.20, 0.24, 0.32), false, 1.0)
			if v > 0:
				var col := Color(0.95, 0.94, 0.88) if bool(_fixed[r][c]) else (Color(0.32, 0.90, 0.56) if v == int(_sol[r][c]) else Color(0.96, 0.32, 0.32))
				draw_string(f, Vector2(rect.position.x, rect.position.y + CELL * 0.72), str(v), HORIZONTAL_ALIGNMENT_CENTER, CELL, 20, col)
			elif _notes.has(Vector2i(c, r)):
				for nd in (_notes[Vector2i(c, r)] as Array):
					var ndi := int(nd) - 1
					var nx := rect.position.x + float(ndi % 3) * (CELL / 3.0) + 2.0
					var ny := rect.position.y + float(ndi / 3 + 1) * (CELL / 3.0) - 2.0
					draw_string(f, Vector2(nx, ny), str(nd), HORIZONTAL_ALIGNMENT_LEFT, 12, 9, Color(0.68, 0.82, 0.96))

	for b in [3, 6]:
		var p := float(b) * CELL
		draw_line(BOARD_POS + Vector2(p, 0), BOARD_POS + Vector2(p, bw), Color(0.86, 0.70, 0.30), 2.4)
		draw_line(BOARD_POS + Vector2(0, p), BOARD_POS + Vector2(bw, p), Color(0.86, 0.70, 0.30), 2.4)

	draw_rect(Rect2(414, 24, 204, 351), Color(0.09, 0.11, 0.16))
	draw_rect(Rect2(414, 24, 204, 351), Color(0.75, 0.60, 0.26), false, 2.0)
	draw_string(f, Vector2(420, 56), ConfigManager.t("mg_su_hdr", "СУДОКУ #%d/%d") % [_stage, NUM_STAGES], HORIZONTAL_ALIGNMENT_CENTER, 192, 17, Color(0.98, 0.84, 0.34))
	draw_string(f, Vector2(420, 78), ConfigManager.t("mg_su_solved_cnt", "Вирішено: %d") % _solved_lvls.size(), HORIZONTAL_ALIGNMENT_CENTER, 192, 12, Color(0.45, 0.94, 0.56))
	for i in range(DIFFS.size()):
		draw_ui_btn(self, Rect2(424.0 + float(i) * 62.0, 88.0, 58.0, 28.0), ConfigManager.t("mg_su_d%d" % i, str(DIFFS[i]["name"])), _diff_idx == i)
	var missing_map := _missing_digits_for_cell(_sel) if _help_missing else {}
	for d in range(1, 10):
		var r := (d - 1) / 3
		var c := (d - 1) % 3
		var brect := Rect2(BTN_NUMS_OX + float(c) * 62.0, BTN_NUMS_OY + float(r) * BTN_NUMS_SY, 56.0, BTN_NUMS_H)
		if _help_missing:
			var is_miss := missing_map.has(d)
			draw_ui_btn(self, brect, str(d), is_miss, Color(0.24, 0.88, 0.54) if is_miss else Color(0.32, 0.36, 0.44))
			if is_miss:
				draw_rect(brect, Color(0.98, 0.86, 0.34), false, 2.0)
		else:
			draw_ui_btn(self, brect, str(d), true)
	draw_ui_btn(self, Rect2(424.0, 256.0, 88.0, 32.0), ConfigManager.t("mg_clear", "Clear"), true)
	draw_ui_btn(self, Rect2(518.0, 256.0, 88.0, 32.0), ConfigManager.t("mg_hint", "Hint"), true)
	draw_ui_btn(self, Rect2(424.0, 294.0, 88.0, 32.0), "N", _note_mode, Color(0.32, 0.78, 0.98))
	draw_ui_btn(self, Rect2(518.0, 294.0, 88.0, 32.0), ConfigManager.t("mg_next", "Next ▶"), true, Color(0.28, 0.86, 0.50))
	draw_ui_btn(self, Rect2(424.0, 332.0, 182.0, 32.0), ConfigManager.t("mg_su_missing", "Відсутні [M]"), _help_missing, Color(0.24, 0.88, 0.54))

	if _won:
		draw_game_over_banner(ConfigManager.t("mg_banner_win", "VICTORY! — [R] Play again"))
