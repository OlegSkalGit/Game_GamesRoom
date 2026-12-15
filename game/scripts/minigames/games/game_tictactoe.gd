extends MinigameBase

# Tic-Tac-Toe 3x3 & 5x5 Extended vs Smart Minimax AI (from Крестики.html):

const BOARD_ORG := Vector2(100.0, 34.0)
const BOARD_SZ := 332.0
const BTN_2P := Rect2(470, 76, 144, 34)
const BTN_MODE := Rect2(470, 120, 144, 34)
const BTN_FIRST := Rect2(470, 164, 144, 34)
const BTN_NEW := Rect2(470, 208, 144, 34)

var _two_player: bool = false
var _turn: int = 1 # 1=Player 1 (X), 2=Player 2 / AI (O)
var _cursor: Vector2i = Vector2i(1, 1)
var _show_cursor: bool = false
var _n: int = 3 # 3x3 (3-in-row) or 5x5 (4-in-row!)
var _grid: Array[int] = [] # 0=empty, 1=Player(X), 2=AI/P2(O)
var _ai_first: bool = false
var _win_line: Array[Vector2i] = []
var _wins_p: int = 0
var _wins_ai: int = 0
var _draws: int = 0


func get_game_title() -> String:
	return ConfigManager.t("g_tictactoe", "Хрестики")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_tictactoe", "Миша — поставити Х | Перемикайте 3x3 та 5x5 (4 в ряд) або хто ходить першим | R — новий раунд")


func reset_game() -> void:
	_wins_p = 0; _wins_ai = 0; _draws = 0
	super.reset_game()
	_new_round()


func _new_round() -> void:
	_grid.clear()
	for _i: int in range(_n * _n):
		_grid.append(0)
	_win_line.clear()
	_cursor = Vector2i(_n / 2, _n / 2)
	_show_cursor = false
	game_over = false
	score_changed.emit(score)
	_turn = (2 if _ai_first else 1) if _two_player else 1
	if not _two_player and _ai_first:
		_ai_move()
	else:
		_emit_turn_status()
	queue_redraw()


func _emit_turn_status() -> void:
	if _two_player:
		var mark := "X" if _turn == 1 else "O"
		var key := "mg_ttt_turn_p1" if _turn == 1 else "mg_ttt_turn_p2"
		var def := "Хід Гравця 1 (%s) • %d : %d (Нічиї: %d)" if _turn == 1 else "Хід Гравця 2 (%s) • %d : %d (Нічиї: %d)"
		status_changed.emit(ConfigManager.t(key, def) % [mark, _wins_p, _wins_ai, _draws])
	else:
		status_changed.emit(ConfigManager.t("mg_ttt_turn_1p", "Ваш хід (X) • Ви %d : %d Бот (Нічиї: %d)") % [_wins_p, _wins_ai, _draws])


func _place_cell(c: int, r: int) -> void:
	if game_over or c < 0 or c >= _n or r < 0 or r >= _n:
		return
	var idx := r * _n + c
	if _grid[idx] != 0:
		return
	var mover := _turn if _two_player else 1
	_grid[idx] = mover
	AudioSfx.play_puzzle_snap()
	if not _check_end(mover):
		if _two_player:
			_turn = 2 if _turn == 1 else 1
			_emit_turn_status()
		else:
			_ai_move()
	queue_redraw()


func on_mouse_click(pos: Vector2) -> void:
	if BTN_2P.has_point(pos):
		_two_player = not _two_player
		AudioSfx.play_ui_click()
		reset_game()
		return
	if BTN_MODE.has_point(pos):
		_n = 4 if _n == 3 else (5 if _n == 4 else 3)
		AudioSfx.play_ui_click()
		_new_round()
		return
	if BTN_FIRST.has_point(pos):
		_ai_first = not _ai_first
		AudioSfx.play_ui_click()
		_new_round()
		return
	if BTN_NEW.has_point(pos):
		AudioSfx.play_ui_click()
		_new_round()
		return
	if game_over:
		return
	var rel := pos - BOARD_ORG
	if rel.x >= 0 and rel.y >= 0 and rel.x < BOARD_SZ and rel.y < BOARD_SZ:
		var cell := BOARD_SZ / float(_n)
		var c := int(rel.x / cell)
		var r := int(rel.y / cell)
		_cursor = Vector2i(c, r)
		_place_cell(c, r)


func on_key_pressed(phys_key: int) -> void:
	if game_over:
		return
	var active_p := 1 if (_two_player and _turn == 2) else 0
	var step := get_key_move_step(phys_key, active_p, _two_player)
	if step != Vector2i.ZERO:
		_cursor = Vector2i(clampi(_cursor.x + step.x, 0, _n - 1), clampi(_cursor.y + step.y, 0, _n - 1))
		_show_cursor = true
		queue_redraw()
		return
	if is_player_action_key(phys_key, active_p, _two_player):
		_show_cursor = true
		_place_cell(_cursor.x, _cursor.y)


func _find_win(player_val: int) -> Array[Vector2i]:
	var need := 3 if _n == 3 else 4
	for r: int in range(_n):
		for c: int in range(_n):
			for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
				var line: Array[Vector2i] = []
				var ok := true
				for k: int in range(need):
					var rr := r + d.y * k
					var cc := c + d.x * k
					if rr < 0 or rr >= _n or cc < 0 or cc >= _n or _grid[rr * _n + cc] != player_val:
						ok = false; break
					line.append(Vector2i(cc, rr))
				if ok:
					return line
	return []


func _check_end(who: int) -> bool:
	var wl := _find_win(who)
	if not wl.is_empty():
		_win_line = wl
		game_over = true
		if who == 1:
			_wins_p += 1
			add_score(150)
			AudioSfx.play_fanfare()
			var m1 := ConfigManager.t("mg_ttt_p1_win", "ПЕРЕМІГ ГРАВЕЦЬ 1 (X)! • %d : %d | R — ще") if _two_player else ConfigManager.t("mg_ttt_win_1p", "ВИ ПЕРЕМОГЛИ! • Ви %d : %d Бот | R — ще")
			status_changed.emit(m1 % [_wins_p, _wins_ai])
		else:
			_wins_ai += 1
			AudioSfx.play_fanfare() if _two_player else AudioSfx.play_hit()
			var m2 := ConfigManager.t("mg_ttt_p2_win", "ПЕРЕМІГ ГРАВЕЦЬ 2 (O)! • %d : %d | R — реванш") if _two_player else ConfigManager.t("mg_ttt_lose_1p", "БОТ ПЕРЕМІГ • Ви %d : %d Бот | R — реванш")
			status_changed.emit(m2 % [_wins_p, _wins_ai])
		return true
	if not (0 in _grid):
		_draws += 1
		game_over = true
		add_score(30)
		AudioSfx.play_coin()
		var md := ConfigManager.t("mg_ttt_draw", "НІЧИЯ! • %d : %d | R — ще") if _two_player else ConfigManager.t("mg_ttt_draw_1p", "НІЧИЯ! • Ви %d : %d Бот | R — ще")
		status_changed.emit(md % [_wins_p, _wins_ai])
		return true
	return false


func _win3_fast(p: int) -> bool:
	var g := _grid
	if (g[0] == p and g[1] == p and g[2] == p) or (g[3] == p and g[4] == p and g[5] == p) or (g[6] == p and g[7] == p and g[8] == p):
		return true
	if (g[0] == p and g[3] == p and g[6] == p) or (g[1] == p and g[4] == p and g[7] == p) or (g[2] == p and g[5] == p and g[8] == p):
		return true
	return (g[0] == p and g[4] == p and g[8] == p) or (g[2] == p and g[4] == p and g[6] == p)


func _eval_big_board() -> int:
	# Tactical 4x4 / 5x5 line-window evaluator (need=4): heavily scores open-3s & 2s
	var need := 4
	var total := 0
	for r: int in range(_n):
		for c: int in range(_n):
			for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
				var er := r + d.y * (need - 1)
				var ec := c + d.x * (need - 1)
				if er < 0 or er >= _n or ec < 0 or ec >= _n:
					continue
				var c1 := 0; var c2 := 0
				for k: int in range(need):
					var v := _grid[(r + d.y * k) * _n + (c + d.x * k)]
					if v == 1: c1 += 1
					elif v == 2: c2 += 1
				if c1 > 0 and c2 > 0:
					continue
				if c2 == 4: total += 50000
				elif c1 == 4: total -= 50000
				elif c2 == 3: total += 180
				elif c1 == 3: total -= 240
				elif c2 == 2: total += 22
				elif c1 == 2: total -= 26
				elif c2 == 1: total += 3
				elif c1 == 1: total -= 3
	return total


func _ai_move() -> void:
	if game_over:
		return
	var best_idx := -1
	if _n == 3:
		# Instant opening shortcut on empty 3x3 (avoids 9! freeze!)
		var empty_cnt := 0
		for v: int in _grid:
			if v == 0: empty_cnt += 1
		if empty_cnt == 9:
			var openings := [4, 0, 2, 6, 8]
			best_idx = openings[randi() % openings.size()]
		else:
			var best_val := -999
			var best_cands: Array[int] = []
			for i: int in [4, 0, 2, 6, 8, 1, 3, 5, 7]:
				if _grid[i] == 0:
					_grid[i] = 2
					var v := _minimax(false, 0, -999, 999)
					_grid[i] = 0
					if v > best_val:
						best_val = v; best_cands = [i]
					elif v == best_val:
						best_cands.append(i)
			if not best_cands.is_empty():
				best_idx = best_cands[randi() % best_cands.size()]
	else:
		# Tactical 4x4 / 5x5 AI: immediate win -> immediate block -> strategic 1-ply + center control
		var empty: Array[int] = []
		for i: int in range(_n * _n):
			if _grid[i] == 0: empty.append(i)
		for i: int in empty:
			_grid[i] = 2
			if not _find_win(2).is_empty(): best_idx = i
			_grid[i] = 0
			if best_idx >= 0: break
		if best_idx < 0:
			for i: int in empty:
				_grid[i] = 1
				if not _find_win(1).is_empty(): best_idx = i
				_grid[i] = 0
				if best_idx >= 0: break
		if best_idx < 0 and not empty.is_empty():
			var best_sc := -999999
			var mid := float(_n - 1) * 0.5
			var best_cands: Array[int] = []
			for i: int in empty:
				_grid[i] = 2
				var sc := _eval_big_board()
				var cr := float(i / _n); var cc := float(i % _n)
				sc -= int((absf(cr - mid) + absf(cc - mid)) * 4.0)
				_grid[i] = 0
				if sc > best_sc:
					best_sc = sc; best_cands = [i]
				elif sc == best_sc:
					best_cands.append(i)
			best_idx = best_cands[randi() % best_cands.size()]

	if best_idx >= 0:
		_grid[best_idx] = 2
		if not _check_end(2):
			status_changed.emit(ConfigManager.t("mg_ttt_turn_1p", "Ваш хід (X) • Ви %d : %d Бот (Нічиї: %d)") % [_wins_p, _wins_ai, _draws])


func _minimax(is_max: bool, depth: int, alpha: int, beta: int) -> int:
	if _win3_fast(2): return 10 - depth
	if _win3_fast(1): return depth - 10
	var has_empty := false
	for v: int in _grid:
		if v == 0:
			has_empty = true; break
	if not has_empty: return 0
	if is_max:
		var best := -99
		for i: int in range(9):
			if _grid[i] == 0:
				_grid[i] = 2
				best = maxi(best, _minimax(false, depth + 1, alpha, beta))
				_grid[i] = 0
				alpha = maxi(alpha, best)
				if beta <= alpha: break
		return best
	else:
		var best := 99
		for i: int in range(9):
			if _grid[i] == 0:
				_grid[i] = 1
				best = mini(best, _minimax(true, depth + 1, alpha, beta))
				_grid[i] = 0
				beta = mini(beta, best)
				if beta <= alpha: break
		return best


func _draw() -> void:
	draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.08, 0.11, 0.17), Color(0.04, 0.05, 0.09))
	var frame_r := Rect2(BOARD_ORG - Vector2(10, 10), Vector2(BOARD_SZ + 20, BOARD_SZ + 20))
	draw_rect(Rect2(frame_r.position + Vector2(5, 6), frame_r.size), Color(0, 0, 0, 0.44))
	draw_bevel_rect(self, frame_r, Color(0.11, 0.15, 0.22), Color(0.84, 0.68, 0.28), 0.22)
	var cell := BOARD_SZ / float(_n)
	for r: int in range(_n):
		for c: int in range(_n):
			var cr := Rect2(BOARD_ORG + Vector2(float(c) * cell, float(r) * cell), Vector2(cell, cell)).grow(-3.0)
			draw_bevel_rect(self, cr, Color(0.14, 0.19, 0.27), Color(0.28, 0.38, 0.52, 0.65), 0.16)
	for i: int in range(_grid.size()):
		var c := i % _n; var r := i / _n
		var ctr := BOARD_ORG + Vector2(float(c) + 0.5, float(r) + 0.5) * cell
		var rad := cell * 0.29
		var sw := clampf(cell * 0.075, 4.0, 7.0)
		if _grid[i] == 1:
			# Glowing Cyan X
			var glow := Color(0.18, 0.78, 1.0, 0.28)
			draw_line(ctr - Vector2(rad, rad), ctr + Vector2(rad, rad), glow, sw + 5.0)
			draw_line(ctr + Vector2(-rad, rad), ctr + Vector2(rad, -rad), glow, sw + 5.0)
			draw_line(ctr - Vector2(rad, rad), ctr + Vector2(rad, rad), Color(0.28, 0.84, 1.0), sw)
			draw_line(ctr + Vector2(-rad, rad), ctr + Vector2(rad, -rad), Color(0.28, 0.84, 1.0), sw)
			draw_line(ctr - Vector2(rad * 0.9, rad * 0.9), ctr + Vector2(rad * 0.9, rad * 0.9), Color(0.82, 0.97, 1.0, 0.55), sw * 0.35)
		elif _grid[i] == 2:
			# Glowing Coral O
			draw_arc(ctr, rad, 0.0, TAU, 36, Color(1.0, 0.32, 0.30, 0.28), sw + 5.0)
			draw_arc(ctr, rad, 0.0, TAU, 36, Color(0.98, 0.38, 0.34), sw)
			draw_arc(ctr, rad, -2.5, -0.7, 16, Color(1.0, 0.86, 0.82, 0.65), sw * 0.35)
	if _win_line.size() >= 2:
		var a := BOARD_ORG + (Vector2(_win_line[0]) + Vector2(0.5, 0.5)) * cell
		var b := BOARD_ORG + (Vector2(_win_line[_win_line.size() - 1]) + Vector2(0.5, 0.5)) * cell
		draw_line(a, b, Color(1.0, 0.84, 0.18, 0.42), 14.0)
		draw_line(a, b, Color(1.0, 0.90, 0.26), 6.5)
		draw_line(a, b, Color(1.0, 0.98, 0.80), 2.4)
		draw_circle(a, 6.0, Color(1.0, 0.94, 0.42))
		draw_circle(b, 6.0, Color(1.0, 0.94, 0.42))

	if _show_cursor and not game_over:
		var csq := Rect2(BOARD_ORG.x + _cursor.x * cell + 3, BOARD_ORG.y + _cursor.y * cell + 3, cell - 6, cell - 6)
		draw_rect(csq, Color(0.24, 0.78, 0.98) if _turn == 1 else Color(0.96, 0.36, 0.34), false, 2.5)

	var f := ConfigManager.get_ui_font()
	var side_r := Rect2(458, 28, 168, 232)
	draw_rect(Rect2(side_r.position + Vector2(3, 5), side_r.size), Color(0, 0, 0, 0.40))
	draw_bevel_rect(self, side_r, Color(0.10, 0.14, 0.21), Color(0.84, 0.68, 0.28), 0.16)
	var sc_str := (ConfigManager.t("mg_ttt_sc_2p", "Г1 %d : %d Г2") if _two_player else ConfigManager.t("mg_ttt_sc_1p", "ВИ %d : %d БОТ")) % [_wins_p, _wins_ai]
	draw_shadow_string(self, f, Vector2(464, 58), sc_str, HORIZONTAL_ALIGNMENT_CENTER, 156, 17, Color(0.99, 0.86, 0.36))
	MinigameBase.draw_mode_btn(self, BTN_2P, _two_player)
	MinigameBase.draw_ui_btn(self, BTN_MODE, ConfigManager.t("mg_ttt_board", "Поле: %dx%d") % [_n, _n], true, Color(0.32, 0.84, 0.96))
	var f_lbl := (ConfigManager.t("mg_p2_label", "Гр. 2") if _ai_first else ConfigManager.t("mg_p1_label", "Гр. 1")) if _two_player else (ConfigManager.t("mg_bot_short", "Бот") if _ai_first else ConfigManager.t("mg_you_short", "Ви"))
	MinigameBase.draw_ui_btn(self, BTN_FIRST, ConfigManager.t("mg_ttt_first", "Перший: %s") % f_lbl, true)
	MinigameBase.draw_ui_btn(self, BTN_NEW, ConfigManager.t("mg_ttt_new", "Новий раунд [R]"), true, Color(0.24, 0.88, 0.48))
	draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.24)
