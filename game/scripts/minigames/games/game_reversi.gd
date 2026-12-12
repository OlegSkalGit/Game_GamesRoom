extends MinigameBase

const TOTAL_LEVELS := 12
const BOARD_ORIGIN := Vector2(46.0, 28.0)
const BOARD_PX := 344.0
const BTN_MODE := Rect2(420.0, 236.0, 192.0, 30.0)
const BTN_PREV := Rect2(420.0, 314.0, 92.0, 30.0)
const BTN_NEXT := Rect2(520.0, 314.0, 92.0, 30.0)
const BTN_UNDO := Rect2(420.0, 274.0, 192.0, 30.0)

var _two_player: bool = false
var _n: int = 8
var _lvl: int = 1
var _grid: Array = [] # 0=empty, 1=Black(Player), 2=White(AI)
var _cur: Vector2i = Vector2i(3, 3)
var _player_turn: bool = true
var _ai_timer: float = 0.0
var _last_move: Vector2i = Vector2i(-1, -1)
var _undo_stack: Array = []
var _solved_lvls: Dictionary = {}
var _win_state: int = 0 # 0=playing, 1=win, 2=lose, 3=draw


func get_game_title() -> String:
	return ConfigManager.t("g_reversi", "Реверсі (Отелло)")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_rv_hint", "Клік на підсвічену клітинку — хід | Z — скасувати | PgUp/PgDn — рівень | R — заново")


func reset_game() -> void:
	_lvl = clampi(_lvl, 1, TOTAL_LEVELS)
	_load_level(_lvl)
	super.reset_game()


func _load_level(lv: int) -> void:
	_lvl = clampi(lv, 1, TOTAL_LEVELS)
	_n = 6 if _lvl <= 2 else 8
	_grid.clear()
	for _r in range(_n):
		var row: Array = []
		for _c in range(_n):
			row.append(0)
		_grid.append(row)
	var mid := _n / 2
	_grid[mid - 1][mid - 1] = 2
	_grid[mid][mid] = 2
	_grid[mid - 1][mid] = 1
	_grid[mid][mid - 1] = 1

	# Levels 3..10 add rich symmetric tournament handicaps / opening setups, 11..12 are Master/Grandmaster full 8x8 starts
	match _lvl:
		3: # Cross Opening
			_grid[2][2] = 1; _grid[5][5] = 1; _grid[2][5] = 2; _grid[5][2] = 2
		4: # Diagonal Advantage Challenge
			_grid[2][4] = 1; _grid[5][3] = 1; _grid[2][3] = 2; _grid[5][4] = 2
		5: # Center Fortress
			_grid[2][2] = 1; _grid[2][5] = 1; _grid[5][2] = 1; _grid[5][5] = 1
		6: # Rose Setup (Player slight deficit vs AI extra mid stones)
			_grid[1][3] = 2; _grid[6][4] = 2; _grid[3][1] = 2; _grid[4][6] = 2
		7: # Side Battle
			_grid[2][3] = 1; _grid[2][4] = 2; _grid[5][3] = 2; _grid[5][4] = 1
		8: # Diamond Ring
			_grid[1][3] = 1; _grid[1][4] = 2; _grid[6][3] = 2; _grid[6][4] = 1
			_grid[3][1] = 2; _grid[4][1] = 1; _grid[3][6] = 1; _grid[4][6] = 2
		9: # Corner Gambit (AI holds 1 corner already!)
			_grid[0][0] = 2; _grid[0][1] = 2; _grid[1][0] = 2
		10: # Double Corner Siege (AI holds 2 corners!)
			_grid[0][0] = 2; _grid[7][7] = 2

	_player_turn = true
	_ai_timer = 0.0
	_last_move = Vector2i(-1, -1)
	_cur = Vector2i(mid - 1, mid - 1)
	_undo_stack.clear()
	_win_state = 0
	game_over = false
	var mode_n := ConfigManager.t("mg_rv_6x6", "6x6 Старт") if _n == 6 else (ConfigManager.t("mg_rv_classic_ai", "Класика AI Lv.%d") % ((_lvl - 1) / 3 + 1))
	if _two_player:
		status_changed.emit(ConfigManager.t("mg_rv_start_2p", "Рівень %d/%d — Хід Гравця 1 (Чорні)!") % [_lvl, TOTAL_LEVELS])
	else:
		status_changed.emit(ConfigManager.t("mg_rv_start", "Рівень %d/%d (%s) — Ваш хід (Чорні)!") % [_lvl, TOTAL_LEVELS, mode_n])
	queue_redraw()


func _flips_for(g: Array, r: int, c: int, p: int) -> Array:
	if r < 0 or r >= _n or c < 0 or c >= _n or int(g[r][c]) != 0:
		return []
	var opp := 3 - p
	var all_flips: Array = []
	for dr in [-1, 0, 1]:
		for dc in [-1, 0, 1]:
			if dr == 0 and dc == 0:
				continue
			var line: Array = []
			var nr: int = r + dr
			var nc: int = c + dc
			while nr >= 0 and nr < _n and nc >= 0 and nc < _n and int(g[nr][nc]) == opp:
				line.append(Vector2i(nc, nr))
				nr += dr
				nc += dc
			if not line.is_empty() and nr >= 0 and nr < _n and nc >= 0 and nc < _n and int(g[nr][nc]) == p:
				for fl in line:
					all_flips.append(fl)
	return all_flips


func _legal_moves(g: Array, p: int) -> Array:
	var out: Array = []
	for r in range(_n):
		for c in range(_n):
			if not _flips_for(g, r, c, p).is_empty():
				out.append(Vector2i(c, r))
	return out


func _counts() -> Vector2i:
	var p1 := 0; var p2 := 0
	for r in range(_n):
		for c in range(_n):
			if int(_grid[r][c]) == 1: p1 += 1
			elif int(_grid[r][c]) == 2: p2 += 1
	return Vector2i(p1, p2)


func _finish_match() -> void:
	var cnt := _counts()
	if cnt.x > cnt.y:
		_win_state = 1
		_solved_lvls[_lvl] = true
		add_score((cnt.x - cnt.y) * 15 + 200)
		AudioSfx.play_fanfare()
		var msg1 := ConfigManager.t("mg_rv_p1_win", "ПЕРЕМІГ ГРАВЕЦЬ 1 (Чорні)! %d:%d") % [cnt.x, cnt.y] if _two_player else (ConfigManager.t("mg_victory_score_next", "ПЕРЕМОГА! %d:%d — «Наст. ▶» або [PgDn]") % [cnt.x, cnt.y])
		status_changed.emit(msg1)
	elif cnt.y > cnt.x:
		_win_state = 2
		game_over = true
		if _two_player:
			AudioSfx.play_fanfare()
			status_changed.emit(ConfigManager.t("mg_rv_p2_win", "ПЕРЕМІГ ГРАВЕЦЬ 2 (Білі)! %d:%d [R] — ще") % [cnt.x, cnt.y])
		else:
			AudioSfx.play_hit()
			status_changed.emit(ConfigManager.t("mg_rv_lose", "Поразка %d : %d. [R] — ще раз") % [cnt.x, cnt.y])
	else:
		_win_state = 3
		_solved_lvls[_lvl] = true
		add_score(100)
		game_over = true
		status_changed.emit(ConfigManager.t("mg_rv_draw", "Нічия %d : %d!") % [cnt.x, cnt.y])
	queue_redraw()


func _advance_turn() -> void:
	var nxt := 2 if _player_turn else 1
	var nxt_moves := _legal_moves(_grid, nxt)
	if not nxt_moves.is_empty():
		_player_turn = (nxt == 1)
		if not _player_turn:
			if _two_player:
				status_changed.emit(ConfigManager.t("mg_rv_turn_p2", "Хід Гравця 2 (Білі)"))
			else:
				_ai_timer = 0.25
				status_changed.emit(ConfigManager.t("mg_turn_ai", "Хід суперника..."))
		else:
			status_changed.emit(ConfigManager.t("mg_rv_turn_p1", "Хід Гравця 1 (Чорні)") if _two_player else ConfigManager.t("mg_turn_you", "Ваш хід"))
		return
	var other_moves := _legal_moves(_grid, 3 - nxt)
	if other_moves.is_empty():
		_finish_match()
	else:
		# Official Reversi Pass rule: opponent has no moves so current side plays again
		_player_turn = (nxt == 2)
		if not _player_turn:
			if _two_player:
				status_changed.emit(ConfigManager.t("mg_rv_pass_p1_2p", "Чорні пасують — хід Білих!"))
			else:
				_ai_timer = 0.28
				status_changed.emit(ConfigManager.t("mg_rv_pass_you", "Немає ходів — пас! Знову ходить AI..."))
		else:
			status_changed.emit(ConfigManager.t("mg_rv_pass_p2_2p", "Білі пасують — хід Чорних!") if _two_player else ConfigManager.t("mg_rv_pass_ai", "AI пропускає хід — Ваш хід знову!"))


func _apply_move(c: int, r: int, p: int) -> bool:
	var flips := _flips_for(_grid, r, c, p)
	if flips.is_empty():
		return false
	if p == 1 or _two_player:
		var snap: Array = []
		for rr in range(_n):
			snap.append((_grid[rr] as Array).duplicate())
		_undo_stack.append({"g": snap, "p": p})
		if _undo_stack.size() > 24:
			_undo_stack.pop_front()
	_grid[r][c] = p
	for fl: Vector2i in flips:
		_grid[fl.y][fl.x] = p
	_last_move = Vector2i(c, r)
	if p == 1:
		add_score(flips.size() * 10)
	AudioSfx.play_card_flip()
	_advance_turn()
	queue_redraw()
	return true


func _eval_reversi(g: Array) -> int:
	var s := 0
	var corners := [Vector2i(0, 0), Vector2i(_n - 1, 0), Vector2i(0, _n - 1), Vector2i(_n - 1, _n - 1)]
	for r in range(_n):
		for c in range(_n):
			var v := int(g[r][c])
			if v == 0:
				continue
			var w := 1
			if Vector2i(c, r) in corners:
				w = 32
			elif r == 0 or r == _n - 1 or c == 0 or c == _n - 1:
				w = 5
			elif (r <= 1 or r >= _n - 2) and (c <= 1 or c >= _n - 2):
				w = -6 # Avoid X/C squares before corner taken
			s += w if v == 2 else -w
	s += (_legal_moves(g, 2).size() - _legal_moves(g, 1).size()) * 3
	return s


func _choose_ai_move() -> Vector2i:
	var moves := _legal_moves(_grid, 2)
	if moves.is_empty():
		return Vector2i(-1, -1)
	if _lvl <= 2 and randf() < 0.30:
		return moves[randi() % moves.size()]
	var best_m: Vector2i = moves[0]
	var best_v := -999999
	for m: Vector2i in moves:
		var g2: Array = []
		for r in range(_n):
			g2.append((_grid[r] as Array).duplicate())
		var flips := _flips_for(g2, m.y, m.x, 2)
		g2[m.y][m.x] = 2
		for fl: Vector2i in flips:
			g2[fl.y][fl.x] = 2
		# Lookahead opponent best reply on higher levels
		var sc := _eval_reversi(g2)
		if _lvl >= 5:
			var opp_moves := _legal_moves(g2, 1)
			var worst_opp := 0
			for om: Vector2i in opp_moves:
				var g3: Array = []
				for r in range(_n):
					g3.append((g2[r] as Array).duplicate())
				var oflips := _flips_for(g3, om.y, om.x, 1)
				g3[om.y][om.x] = 1
				for ofl: Vector2i in oflips:
					g3[ofl.y][ofl.x] = 1
				var osc := _eval_reversi(g3)
				if opp_moves[0] == om or osc < worst_opp:
					worst_opp = osc
			if not opp_moves.is_empty():
				sc = worst_opp
		if sc > best_v:
			best_v = sc
			best_m = m
	return best_m


func _pop_undo() -> void:
	var ent = _undo_stack.pop_back()
	if ent is Dictionary:
		_grid = ent["g"]
		_player_turn = int(ent.get("p", 1)) == 1
	else:
		_grid = ent
		_player_turn = true
	_ai_timer = 0.0
	AudioSfx.play_ui_click()
	queue_redraw()


func on_mouse_click(pos: Vector2) -> void:
	if BTN_MODE.has_point(pos):
		_two_player = not _two_player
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
	if BTN_UNDO.has_point(pos) and not _undo_stack.is_empty() and _win_state == 0:
		_pop_undo()
		return
	if _win_state != 0 or game_over or (not _player_turn and not _two_player):
		return
	var cs := BOARD_PX / float(_n)
	var c := int(floorf((pos.x - BOARD_ORIGIN.x) / cs))
	var r := int(floorf((pos.y - BOARD_ORIGIN.y) / cs))
	if c >= 0 and c < _n and r >= 0 and r < _n:
		_cur = Vector2i(c, r)
		_apply_move(c, r, 1 if _player_turn else 2)


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEUP:
		_load_level(TOTAL_LEVELS if _lvl <= 1 else _lvl - 1); return
	if phys_key == KEY_PAGEDOWN:
		_load_level(1 if _lvl >= TOTAL_LEVELS else _lvl + 1); return
	if phys_key == KEY_Z and not _undo_stack.is_empty() and _win_state == 0:
		_pop_undo(); return
	if _win_state != 0 or game_over or (not _player_turn and not _two_player):
		return
	var active_p := 1 if (_two_player and not _player_turn) else 0
	var step := get_key_move_step(phys_key, active_p, _two_player)
	if step != Vector2i.ZERO:
		_cur = Vector2i(clampi(_cur.x + step.x, 0, _n - 1), clampi(_cur.y + step.y, 0, _n - 1))
		queue_redraw()
	elif is_player_action_key(phys_key, active_p, _two_player):
		_apply_move(_cur.x, _cur.y, 1 if _player_turn else 2)


func step_game(delta: float) -> void:
	if _win_state == 0 and not game_over and not _player_turn and not _two_player:
		_ai_timer -= delta
		if _ai_timer <= 0.0:
			var m := _choose_ai_move()
			if m.x >= 0:
				_apply_move(m.x, m.y, 2)


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	draw_rect(Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.05, 0.12, 0.08))

	var cs := BOARD_PX / float(_n)
	draw_rect(Rect2(BOARD_ORIGIN - Vector2(6, 6), Vector2(BOARD_PX + 12, BOARD_PX + 12)), Color(0.26, 0.16, 0.08))
	var active_stone := 1 if _player_turn else 2
	var valid := _legal_moves(_grid, active_stone) if (_player_turn or _two_player) and _win_state == 0 else []

	for r in range(_n):
		for c in range(_n):
			var cr := Rect2(BOARD_ORIGIN + Vector2(float(c) * cs, float(r) * cs), Vector2(cs, cs))
			draw_rect(cr, Color(0.08, 0.38, 0.20) if (r + c) % 2 == 0 else Color(0.06, 0.34, 0.18))
			draw_rect(cr, Color(0.04, 0.20, 0.10), false, 1.5)
			var val := int(_grid[r][c])
			var ctr := cr.get_center()
			if val == 1:
				draw_circle(ctr + Vector2(1.5, 2.0), cs * 0.39, Color(0, 0, 0, 0.4))
				draw_circle(ctr, cs * 0.38, Color(0.10, 0.12, 0.15))
				draw_circle(ctr, cs * 0.32, Color(0.24, 0.28, 0.34), false, 1.5)
			elif val == 2:
				draw_circle(ctr + Vector2(1.5, 2.0), cs * 0.39, Color(0, 0, 0, 0.4))
				draw_circle(ctr, cs * 0.38, Color(0.95, 0.94, 0.88))
				draw_circle(ctr, cs * 0.32, Color(0.75, 0.72, 0.64), false, 1.5)
			elif Vector2i(c, r) in valid:
				draw_circle(ctr, cs * 0.14, Color(0.98, 0.82, 0.24, 0.72))
			if _last_move == Vector2i(c, r):
				draw_rect(cr.grow(-2.0), Color(0.98, 0.82, 0.28, 0.7), false, 2.0)
			if _cur == Vector2i(c, r) and _win_state == 0 and (_player_turn or _two_player):
				draw_rect(cr.grow(-1.0), Color(0.32, 0.88, 1.0, 0.72) if _player_turn else Color(0.98, 0.82, 0.24, 0.82), false, 1.8)

	var cnt := _counts()
	draw_rect(Rect2(408, 28, 214, 336), Color(0.07, 0.14, 0.10))
	draw_rect(Rect2(408, 28, 214, 336), Color(0.84, 0.68, 0.28), false, 2.0)
	draw_string(f, Vector2(416, 56), ConfigManager.t("mg_rv_hdr", "РЕВЕРСІ %d/%d") % [_lvl, TOTAL_LEVELS], HORIZONTAL_ALIGNMENT_CENTER, 198, 17, Color(1.0, 0.86, 0.36))
	draw_string(f, Vector2(416, 82), ConfigManager.t("mg_rv_board", "Дошка: %dx%d") % [_n, _n], HORIZONTAL_ALIGNMENT_CENTER, 198, 14, Color(0.84, 0.90, 0.86))

	draw_circle(Vector2(444, 126), 14.0, Color(0.10, 0.12, 0.15))
	draw_circle(Vector2(444, 126), 14.0, Color(0.45, 0.50, 0.56), false, 1.5)
	draw_string(f, Vector2(468, 132), (ConfigManager.t("mg_rv_p1", "Гр.1 (Чорні): %d") if _two_player else ConfigManager.t("mg_rv_you", "Ви (Чорні): %d")) % cnt.x, HORIZONTAL_ALIGNMENT_LEFT, 150, 15, Color.WHITE)

	draw_circle(Vector2(444, 166), 14.0, Color(0.95, 0.94, 0.88))
	draw_string(f, Vector2(468, 172), (ConfigManager.t("mg_rv_p2", "Гр.2 (Білі): %d") if _two_player else ConfigManager.t("mg_rv_ai", "AI (Білі): %d")) % cnt.y, HORIZONTAL_ALIGNMENT_LEFT, 150, 15, Color.WHITE)

	draw_string(f, Vector2(416, 200), ConfigManager.t("mg_rv_avail", "Доступних ходів: %d") % valid.size(), HORIZONTAL_ALIGNMENT_CENTER, 198, 13, Color(0.98, 0.84, 0.32))
	var mid_txt := ((ConfigManager.t("mg_rv_turn_p1", "Хід Гр.1 (Чорні)") if _player_turn else ConfigManager.t("mg_rv_turn_p2", "Хід Гр.2 (Білі)")) if _two_player else (ConfigManager.t("mg_solved", "Пройдено: %d/%d") % [_solved_lvls.size(), TOTAL_LEVELS]))
	draw_string(f, Vector2(416, 224), mid_txt, HORIZONTAL_ALIGNMENT_CENTER, 198, 13, Color(0.45, 0.96, 0.56))

	draw_mode_btn(self, BTN_MODE, _two_player)
	draw_ui_btn(self, BTN_UNDO, ConfigManager.t("mg_undo_z", "Назад [Z]"), not _undo_stack.is_empty() and _win_state == 0, Color(0.32, 0.68, 0.92))
	draw_ui_btn(self, BTN_PREV, ConfigManager.t("mg_prev", "◀ Попер."), true, Color(0.82, 0.66, 0.28))
	draw_ui_btn(self, BTN_NEXT, ConfigManager.t("mg_next", "Наст. ▶"), true, Color(0.28, 0.86, 0.56) if _win_state == 1 else Color(0.82, 0.66, 0.28))

	if _win_state == 1:
		draw_rect(Rect2(46, 376, 344, 20), Color(0.10, 0.46, 0.20, 0.95))
		draw_string(f, Vector2(46, 391), ConfigManager.t("mg_victory_score_next", "ПЕРЕМОГА! %d:%d — «Наст. ▶» або [PgDn]") % [cnt.x, cnt.y], HORIZONTAL_ALIGNMENT_CENTER, 344, 12, Color.WHITE)
	elif game_over:
		if _two_player:
			var ov := (ConfigManager.t("mg_p1_wins_short", "ГР. 1 ПЕРЕМІГ (%d:%d)") if cnt.x > cnt.y else (ConfigManager.t("mg_p2_wins_short", "ГР. 2 ПЕРЕМІГ (%d:%d)") if cnt.y > cnt.x else ConfigManager.t("mg_draw_score_short", "НІЧИЯ (%d:%d)"))) % [cnt.x, cnt.y]
			draw_game_over_banner(ConfigManager.t("mg_banner_restart", "%s — [R] Restart") % ov)
		else:
			draw_game_over_banner()
