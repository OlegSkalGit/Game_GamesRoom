extends MinigameBase

const ROWS := 6
const COLS := 7

const PUZZLES := [
	{"max_moves": 1, "hint_col": 4, "grid": [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 1, 0, 0, 2, 0], [0, 0, 2, 2, 0, 2, 0], [0, 1, 1, 2, 0, 2, 0], [0, 1, 2, 1, 0, 1, 1]]},
	{"max_moves": 1, "hint_col": 3, "grid": [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [2, 0, 0, 0, 0, 0, 0], [2, 0, 0, 0, 0, 0, 0], [2, 0, 1, 0, 0, 0, 0], [1, 1, 1, 0, 0, 0, 2]]},
	{"max_moves": 1, "hint_col": 3, "grid": [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 1, 0, 0], [0, 0, 0, 0, 2, 0, 0], [0, 2, 0, 0, 2, 1, 0], [2, 2, 1, 0, 1, 1, 0]]},
	{"max_moves": 1, "hint_col": 6, "grid": [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 2, 0, 0, 0, 0], [0, 0, 1, 1, 0, 2, 0], [2, 2, 2, 1, 1, 1, 0]]},
	{"max_moves": 1, "hint_col": 4, "grid": [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 2, 0, 0, 1, 0, 2], [0, 1, 0, 1, 1, 0, 2], [0, 1, 0, 2, 1, 2, 2]]},
	{"max_moves": 1, "hint_col": 5, "grid": [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 1], [0, 0, 0, 0, 0, 0, 2], [0, 0, 1, 0, 2, 0, 1], [0, 0, 1, 0, 2, 0, 2], [2, 2, 2, 1, 1, 0, 1]]},
	{"max_moves": 2, "hint_col": 2, "grid": [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 2, 0, 0, 0], [0, 0, 0, 1, 2, 0, 0], [1, 0, 0, 1, 1, 0, 0], [2, 2, 2, 1, 2, 1, 0]]},
	{"max_moves": 2, "hint_col": 4, "grid": [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [2, 0, 0, 0, 0, 0, 0], [2, 0, 1, 1, 0, 0, 1], [1, 2, 1, 1, 2, 2, 2]]},
	{"max_moves": 2, "hint_col": 3, "grid": [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 2, 0, 1, 0, 2], [0, 0, 1, 0, 1, 0, 2]]},
	{"max_moves": 2, "hint_col": 4, "grid": [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 1, 0, 0, 2], [0, 0, 0, 2, 0, 0, 2], [2, 1, 0, 1, 0, 0, 1]]},
	{"max_moves": 2, "hint_col": 4, "grid": [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 1, 1, 0, 0, 0], [0, 2, 2, 1, 2, 1, 2]]},
	{"max_moves": 2, "hint_col": 3, "grid": [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0], [0, 0, 1, 0, 0, 0, 0], [0, 0, 2, 0, 2, 0, 0], [2, 0, 1, 0, 1, 0, 0]]}
]

const TOTAL_LEVELS := 15 # 1-12: Verified Tactics Puzzles, 13-15: AI Duels (Easy / Med / Grandmaster)

const BOARD_POS := Vector2(44.0, 56.0)
const CELL := 48.0
const BTN_2P := Rect2(416.0, 234.0, 192.0, 30.0)
const BTN_PREV := Rect2(416.0, 314.0, 92.0, 30.0)
const BTN_NEXT := Rect2(516.0, 314.0, 92.0, 30.0)
const BTN_UNDO := Rect2(416.0, 276.0, 92.0, 30.0)
const BTN_HINT := Rect2(516.0, 276.0, 92.0, 30.0)

var _two_player: bool = false
var _grid: Array = []
var _lvl: int = 1
var _hover_col: int = 3
var _player_turn: bool = true
var _ai_timer: float = 0.0
var _winner: int = 0
var _win_line: Array = []
var _drop_anim: Dictionary = {} # {"r": int, "c": int, "y": float, "p": int}
var _moves_used: int = 0
var _hint_col: int = -1
var _undo_stack: Array = []
var _solved_lvls: Dictionary = {}


func get_game_title() -> String:
	return ConfigManager.t("g_connect4", "Чотири в ряд")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_c4_hint", "Клік / A,D + Пробіл — кинути фішку | Z — крок назад | H — підказка | PgUp/PgDn — рівень | R — заново")


func reset_game() -> void:
	_lvl = clampi(_lvl, 1, TOTAL_LEVELS)
	_load_level(_lvl)
	super.reset_game()


func _load_level(lv: int) -> void:
	_lvl = clampi(lv, 1, TOTAL_LEVELS)
	_grid.clear()
	_undo_stack.clear()
	_win_line.clear()
	_drop_anim.clear()
	_winner = 0
	_player_turn = true
	_ai_timer = 0.0
	_moves_used = 0
	_hint_col = -1
	game_over = false
	if _lvl <= PUZZLES.size():
		var p: Dictionary = PUZZLES[_lvl - 1]
		var src: Array = p["grid"]
		for r in range(ROWS):
			_grid.append((src[r] as Array).duplicate())
		status_changed.emit(ConfigManager.t("mg_c4_puzzle_status", "Задачка %d/%d: переможи за %d хід(и)!") % [_lvl, TOTAL_LEVELS, int(p["max_moves"])])
	else:
		for r in range(ROWS):
			var row: Array = []
			for _c in range(COLS):
				row.append(0)
			_grid.append(row)
		var tiers := [
			ConfigManager.t("mg_c4_tier_1", "Новачок"),
			ConfigManager.t("mg_c4_tier_2", "Стратег"),
			ConfigManager.t("mg_c4_tier_3", "Гросмейстер"),
		]
		status_changed.emit(ConfigManager.t("mg_c4_duel_status", "Дуель %d/%d (%s) — Ваш хід!") % [_lvl, TOTAL_LEVELS, tiers[_lvl - PUZZLES.size() - 1]])
	queue_redraw()


func _drop_row(col: int) -> int:
	if col < 0 or col >= COLS:
		return -1
	for r in range(ROWS - 1, -1, -1):
		if int(_grid[r][col]) == 0:
			return r
	return -1


func _check_winner_grid(g: Array) -> Dictionary:
	var dirs := [Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, -1)]
	for r in range(ROWS):
		for c in range(COLS):
			var p: int = int(g[r][c])
			if p == 0:
				continue
			for d: Vector2i in dirs:
				var er := r + 3 * d.x
				var ec := c + 3 * d.y
				if er >= 0 and er < ROWS and ec >= 0 and ec < COLS:
					if int(g[r + d.x][c + d.y]) == p and int(g[r + 2 * d.x][c + 2 * d.y]) == p and int(g[er][ec]) == p:
						return {"winner": p, "line": [Vector2i(c, r), Vector2i(c + d.y, r + d.x), Vector2i(c + 2 * d.y, r + 2 * d.x), Vector2i(ec, er)]}
	return {"winner": 0, "line": []}


func _is_board_full() -> bool:
	for c in range(COLS):
		if int(_grid[0][c]) == 0:
			return false
	return true


func _push_undo() -> void:
	var snap: Array = []
	for r in range(ROWS):
		snap.append((_grid[r] as Array).duplicate())
	_undo_stack.append({"grid": snap, "moves": _moves_used, "turn": _player_turn})
	if _undo_stack.size() > 24:
		_undo_stack.pop_front()


func _do_undo() -> void:
	if _undo_stack.is_empty() or _winner != 0:
		return
	var st: Dictionary = _undo_stack.pop_back()
	_grid = st["grid"]
	_moves_used = int(st["moves"])
	_player_turn = bool(st.get("turn", true)) if _two_player else true
	_ai_timer = 0.0
	_drop_anim.clear()
	_hint_col = -1
	AudioSfx.play_ui_click()
	queue_redraw()


func _place_disc(col: int, player: int) -> bool:
	if not _drop_anim.is_empty():
		return false
	var r := _drop_row(col)
	if r < 0:
		return false
	if player == 1 or _two_player:
		_push_undo()
		if player == 1:
			_moves_used += 1
	_drop_anim = {"r": r, "c": col, "y": BOARD_POS.y - CELL * 0.5, "target_y": BOARD_POS.y + (float(r) + 0.5) * CELL, "p": player}
	_hint_col = -1
	_player_turn = false
	queue_redraw()
	return true


func _finish_drop() -> void:
	if _drop_anim.is_empty():
		return
	var r := int(_drop_anim["r"])
	var col := int(_drop_anim["c"])
	var player := int(_drop_anim["p"])
	_drop_anim.clear()
	_grid[r][col] = player
	AudioSfx.play_brick_bump()

	var res := _check_winner_grid(_grid)
	var w := int(res["winner"])
	if w != 0:
		_winner = w
		_win_line = res["line"]
		if w == 1:
			_solved_lvls[_lvl] = true
			var pts := 260 + (_lvl - PUZZLES.size()) * 80
			if _lvl <= PUZZLES.size():
				pts = 180 if _moves_used <= int(PUZZLES[_lvl - 1]["max_moves"]) else 100
			add_score(pts)
			AudioSfx.play_fanfare()
			var m1 := ConfigManager.t("mg_p1_wins_title", "ПЕРЕМІГ ГРАВЕЦЬ 1!") if _two_player else (ConfigManager.t("mg_c4_win_status", "ПЕРЕМОГА на рівні %d! Клацніть «Далі» або [PgDn]") % _lvl)
			status_changed.emit(m1)
		else:
			game_over = true
			if _two_player:
				AudioSfx.play_fanfare()
				status_changed.emit(ConfigManager.t("mg_p2_wins_title", "ПЕРЕМІГ ГРАВЕЦЬ 2!"))
			else:
				AudioSfx.play_hit()
				status_changed.emit(ConfigManager.t("mg_c4_lose_status", "Суперник зібрав 4 в ряд! [R] — ще раз"))
	elif _is_board_full():
		_winner = -1
		game_over = true
		status_changed.emit(ConfigManager.t("mg_c4_draw_status", "Нічия! Дошка заповнена. [R] — ще раз"))
	elif player == 1:
		_player_turn = false
		if _two_player:
			status_changed.emit(ConfigManager.t("mg_c4_turn_p2", "Хід Гравця 2 (Жовті)!"))
		else:
			_ai_timer = 0.22
			status_changed.emit(ConfigManager.t("mg_turn_ai", "Хід суперника..."))
	else:
		_player_turn = true
		status_changed.emit(ConfigManager.t("mg_c4_turn_p1", "Хід Гравця 1 (Червоні)!") if _two_player else (ConfigManager.t("mg_c4_your_turn", "Ваш хід! (Зроблено ходів: %d)") % _moves_used))
	queue_redraw()


func export_state() -> Dictionary:
	_finish_drop()
	return super.export_state()


func _score_window(w: Array) -> int:
	var ai_c := 0; var pl_c := 0; var emp := 0
	for v in w:
		if v == 2: ai_c += 1
		elif v == 1: pl_c += 1
		else: emp += 1
	if ai_c > 0 and pl_c > 0:
		return 0
	if ai_c == 4: return 10000
	if pl_c == 4: return -10000
	if ai_c == 3 and emp == 1: return 45
	if ai_c == 2 and emp == 2: return 9
	if pl_c == 3 and emp == 1: return -60
	if pl_c == 2 and emp == 2: return -10
	return 0


func _eval_grid(g: Array) -> int:
	var s := 0
	for r in range(ROWS):
		if int(g[r][3]) == 2: s += 6
		elif int(g[r][3]) == 1: s -= 6
	for r in range(ROWS):
		for c in range(COLS - 3):
			s += _score_window([g[r][c], g[r][c + 1], g[r][c + 2], g[r][c + 3]])
	for r in range(ROWS - 3):
		for c in range(COLS):
			s += _score_window([g[r][c], g[r + 1][c], g[r + 2][c], g[r + 3][c]])
	for r in range(ROWS - 3):
		for c in range(COLS - 3):
			s += _score_window([g[r][c], g[r + 1][c + 1], g[r + 2][c + 2], g[r + 3][c + 3]])
			s += _score_window([g[r + 3][c], g[r + 2][c + 1], g[r + 1][c + 2], g[r][c + 3]])
	return s


func _minimax(g: Array, depth: int, alpha: int, beta: int, maximizing: bool) -> Array:
	var w := int(_check_winner_grid(g)["winner"])
	if w == 2: return [-1, 100000 + depth]
	if w == 1: return [-1, -100000 - depth]
	var valid := []
	for col in [3, 2, 4, 1, 5, 0, 6]:
		if int(g[0][col]) == 0:
			valid.append(col)
	if valid.is_empty() or depth == 0:
		return [-1, _eval_grid(g)]
	var best_col: int = int(valid[0])
	if maximizing:
		var val := -999999
		for col: int in valid:
			var rr := -1
			for r in range(ROWS - 1, -1, -1):
				if int(g[r][col]) == 0:
					rr = r; break
			g[rr][col] = 2
			var sc := int(_minimax(g, depth - 1, alpha, beta, false)[1])
			g[rr][col] = 0
			if sc > val:
				val = sc; best_col = col
			alpha = maxi(alpha, val)
			if alpha >= beta:
				break
		return [best_col, val]
	else:
		var val := 999999
		for col: int in valid:
			var rr := -1
			for r in range(ROWS - 1, -1, -1):
				if int(g[r][col]) == 0:
					rr = r; break
			g[rr][col] = 1
			var sc := int(_minimax(g, depth - 1, alpha, beta, true)[1])
			g[rr][col] = 0
			if sc < val:
				val = sc; best_col = col
			beta = mini(beta, val)
			if alpha >= beta:
				break
		return [best_col, val]


func _choose_ai_col() -> int:
	var depth := 4
	if _lvl <= PUZZLES.size():
		depth = 4
	elif _lvl == PUZZLES.size() + 1:
		depth = 2
	elif _lvl == PUZZLES.size() + 2:
		depth = 3
	else:
		depth = 5
	if depth == 2 and randf() < 0.25:
		var open_cols := []
		for c in range(COLS):
			if int(_grid[0][c]) == 0: open_cols.append(c)
		if not open_cols.is_empty():
			return int(open_cols[randi() % open_cols.size()])
	var copy_g: Array = []
	for r in range(ROWS):
		copy_g.append((_grid[r] as Array).duplicate())
	return int(_minimax(copy_g, depth, -999999, 999999, true)[0])


func _trigger_hint() -> void:
	if _winner != 0 or not _player_turn or not _drop_anim.is_empty():
		return
	if _lvl <= PUZZLES.size() and _moves_used == 0:
		_hint_col = int(PUZZLES[_lvl - 1]["hint_col"])
	else:
		var copy_g: Array = []
		for r in range(ROWS):
			copy_g.append((_grid[r] as Array).duplicate())
		_hint_col = int(_minimax(copy_g, 4, -999999, 999999, false)[0])
	_hover_col = _hint_col if _hint_col >= 0 else _hover_col
	AudioSfx.play_switch()
	queue_redraw()


func on_mouse_move(pos: Vector2) -> void:
	if pos.x >= BOARD_POS.x and pos.x < BOARD_POS.x + float(COLS) * CELL:
		_hover_col = clampi(int((pos.x - BOARD_POS.x) / CELL), 0, COLS - 1)
		queue_redraw()


func on_mouse_click(pos: Vector2) -> void:
	if BTN_2P.has_point(pos):
		_two_player = not _two_player
		if _two_player and _lvl <= PUZZLES.size():
			_lvl = PUZZLES.size() + 1
		AudioSfx.play_ui_click()
		reset_game()
		return
	if BTN_PREV.has_point(pos):
		_load_level(TOTAL_LEVELS if _lvl <= 1 else _lvl - 1)
		AudioSfx.play_ui_click()
		return
	if BTN_NEXT.has_point(pos):
		_load_level(1 if _lvl >= TOTAL_LEVELS else _lvl + 1)
		AudioSfx.play_ui_click()
		return
	if BTN_UNDO.has_point(pos):
		_do_undo()
		return
	if BTN_HINT.has_point(pos):
		_trigger_hint()
		return
	if game_over or _winner != 0 or (not _player_turn and not _two_player) or not _drop_anim.is_empty():
		return
	var brect := Rect2(BOARD_POS, Vector2(float(COLS) * CELL, float(ROWS) * CELL))
	if brect.has_point(pos) or (pos.x >= BOARD_POS.x and pos.x <= brect.end.x and pos.y >= 10.0 and pos.y <= brect.end.y):
		var col := clampi(int((pos.x - BOARD_POS.x) / CELL), 0, COLS - 1)
		_hover_col = col
		_place_disc(col, 1 if _player_turn else 2)


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEUP:
		_load_level(TOTAL_LEVELS if _lvl <= 1 else _lvl - 1)
		AudioSfx.play_ui_click()
		return
	if phys_key == KEY_PAGEDOWN:
		_load_level(1 if _lvl >= TOTAL_LEVELS else _lvl + 1)
		AudioSfx.play_ui_click()
		return
	if phys_key == KEY_Z:
		_do_undo()
		return
	if phys_key == KEY_H:
		_trigger_hint()
		return
	if game_over or _winner != 0 or (not _player_turn and not _two_player) or not _drop_anim.is_empty():
		return
	var active_p := 1 if (_two_player and not _player_turn) else 0
	var step := get_key_move_step(phys_key, active_p, _two_player)
	if step.x != 0:
		_hover_col = clampi(_hover_col + step.x, 0, COLS - 1)
		queue_redraw()
	elif is_player_action_key(phys_key, active_p, _two_player) or step.y > 0:
		_place_disc(_hover_col, 1 if _player_turn else 2)


func step_game(delta: float) -> void:
	if not _drop_anim.is_empty():
		var ty := float(_drop_anim["target_y"])
		var ny := move_toward(float(_drop_anim["y"]), ty, 920.0 * delta)
		_drop_anim["y"] = ny
		if absf(ny - ty) < 1.0:
			_finish_drop()
		else:
			queue_redraw()
		return
	if _winner == 0 and not game_over and not _player_turn and not _two_player:
		_ai_timer -= delta
		if _ai_timer <= 0.0:
			var col := _choose_ai_col()
			if col >= 0:
				_place_disc(col, 2)


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	draw_rect(Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.06, 0.08, 0.13))

	# Drop preview disc above column
	if _winner == 0 and not game_over and (_player_turn or _two_player) and _drop_row(_hover_col) >= 0:
		var hx := BOARD_POS.x + (float(_hover_col) + 0.5) * CELL
		var prev_col := Color(0.95, 0.24, 0.22, 0.90) if _player_turn else Color(0.98, 0.80, 0.16, 0.92)
		draw_circle(Vector2(hx, 30.0), 17.0, prev_col)
		draw_circle(Vector2(hx, 30.0), 17.0, Color(1.0, 0.85, 0.65, 0.85), false, 2.0)

	# Hint outline above column
	if _hint_col >= 0 and _winner == 0:
		var htx := BOARD_POS.x + (float(_hint_col) + 0.5) * CELL
		draw_circle(Vector2(htx, 30.0), 21.0, Color(0.32, 0.96, 0.56), false, 3.0)

	# Board outer mahogany & royal blue plate
	var bw := float(COLS) * CELL
	var bh := float(ROWS) * CELL
	draw_rect(Rect2(BOARD_POS - Vector2(8, 8), Vector2(bw + 16, bh + 18)), Color(0.10, 0.24, 0.54))
	draw_rect(Rect2(BOARD_POS - Vector2(8, 8), Vector2(bw + 16, bh + 18)), Color(0.84, 0.68, 0.28), false, 3.0)
	draw_rect(Rect2(BOARD_POS.x - 16.0, BOARD_POS.y + bh + 6.0, bw + 32.0, 14.0), Color(0.28, 0.16, 0.09))

	for r in range(ROWS):
		for c in range(COLS):
			var center := BOARD_POS + Vector2((float(c) + 0.5) * CELL, (float(r) + 0.5) * CELL)
			draw_circle(center, 19.0, Color(0.05, 0.07, 0.11))
			if c == _hover_col and _winner == 0 and _player_turn:
				draw_circle(center, 19.0, Color(1.0, 1.0, 1.0, 0.10))
			var val := int(_grid[r][c])
			var is_anim := (not _drop_anim.is_empty() and int(_drop_anim["r"]) == r and int(_drop_anim["c"]) == c)
			if val != 0 and not is_anim:
				var col := Color(0.92, 0.20, 0.20) if val == 1 else Color(0.98, 0.80, 0.16)
				draw_circle(center, 17.5, col)
				draw_circle(center, 12.5, col.darkened(0.18), false, 2.0)

	if not _drop_anim.is_empty():
		var cx := BOARD_POS.x + (float(int(_drop_anim["c"])) + 0.5) * CELL
		var cy := float(_drop_anim["y"])
		var col := Color(0.92, 0.20, 0.20) if int(_drop_anim["p"]) == 1 else Color(0.98, 0.80, 0.16)
		draw_circle(Vector2(cx, cy), 17.5, col)
		draw_circle(Vector2(cx, cy), 12.5, col.darkened(0.18), false, 2.0)

	for wp in _win_line:
		var wc := BOARD_POS + Vector2((float(wp.x) + 0.5) * CELL, (float(wp.y) + 0.5) * CELL)
		draw_circle(wc, 21.0, Color(1.0, 1.0, 1.0, 0.95), false, 3.5)

	# Side Panel
	draw_rect(Rect2(404, 52, 218, 304), Color(0.09, 0.12, 0.18))
	draw_rect(Rect2(404, 52, 218, 304), Color(0.84, 0.68, 0.28), false, 2.0)
	var mode_txt := (ConfigManager.t("mg_c4_mode_puzzle", "ЗАДАЧКА %d/%d") if _lvl <= PUZZLES.size() else ConfigManager.t("mg_c4_mode_duel", "ДУЕЛЬ %d/%d")) % [_lvl, TOTAL_LEVELS]
	draw_string(f, Vector2(414, 80), mode_txt, HORIZONTAL_ALIGNMENT_CENTER, 198, 17, Color(1.0, 0.86, 0.36))
	var sub_txt := (ConfigManager.t("mg_c4_limit", "Ліміт ходів: %d/%d") % [_moves_used, int(PUZZLES[_lvl - 1]["max_moves"])]) if _lvl <= PUZZLES.size() else (ConfigManager.t("mg_c4_ai_lvl", "AI Рівень %d/3") % (_lvl - PUZZLES.size()))
	draw_string(f, Vector2(414, 108), sub_txt, HORIZONTAL_ALIGNMENT_CENTER, 198, 14, Color(0.86, 0.92, 0.96))

	draw_circle(Vector2(436, 146), 12.0, Color(0.92, 0.20, 0.20))
	draw_string(f, Vector2(458, 151), ConfigManager.t("mg_c4_p1", "Гр.1 (Червоні)") if _two_player else ConfigManager.t("mg_c4_you", "Ви (Червоні)"), HORIZONTAL_ALIGNMENT_LEFT, 150, 14, Color.WHITE)
	draw_circle(Vector2(436, 178), 12.0, Color(0.98, 0.80, 0.16))
	draw_string(f, Vector2(458, 183), ConfigManager.t("mg_c4_p2", "Гр.2 (Жовті)") if _two_player else ConfigManager.t("mg_c4_opp", "Суперник (Жовті)"), HORIZONTAL_ALIGNMENT_LEFT, 150, 14, Color.WHITE)

	draw_string(f, Vector2(414, 214), ConfigManager.t("mg_solved", "Пройдено: %d/%d") % [_solved_lvls.size(), TOTAL_LEVELS], HORIZONTAL_ALIGNMENT_CENTER, 198, 14, Color(0.45, 0.95, 0.60))

	draw_mode_btn(self, BTN_2P, _two_player)
	draw_ui_btn(self, BTN_UNDO, ConfigManager.t("mg_undo_z", "Назад [Z]"), not _undo_stack.is_empty() and _winner == 0, Color(0.32, 0.68, 0.92))
	draw_ui_btn(self, BTN_HINT, ConfigManager.t("mg_hint_h", "Підказка [H]"), _winner == 0 and _player_turn, Color(0.28, 0.86, 0.48))
	draw_ui_btn(self, BTN_PREV, ConfigManager.t("mg_prev", "◀ Попер."), true, Color(0.82, 0.66, 0.28))
	draw_ui_btn(self, BTN_NEXT, ConfigManager.t("mg_next", "Наст. ▶"), true, Color(0.28, 0.86, 0.56) if _winner == 1 else Color(0.82, 0.66, 0.28))

	if _winner == 1:
		draw_rect(Rect2(58, 356, 524, 34), Color(0.10, 0.42, 0.20, 0.92))
		draw_rect(Rect2(58, 356, 524, 34), Color(0.42, 0.98, 0.56), false, 2.0)
		draw_string(f, Vector2(64, 379), ConfigManager.t("mg_c4_win_banner", "ЧОТИРИ В РЯД! Натисніть «Наст. ▶» або [PgDn]"), HORIZONTAL_ALIGNMENT_CENTER, 512, 15, Color.WHITE)
	elif game_over:
		draw_game_over_banner(ConfigManager.t("mg_c4_lose_banner", "ПРОГРАШ — [R] Заново") if _winner == 2 else ConfigManager.t("mg_c4_draw_banner", "НІЧИЯ — [R] Заново"))
