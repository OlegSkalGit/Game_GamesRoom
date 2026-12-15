extends MinigameBase

# Classic 8x8 Corners (Уголки, 3x3=9 pieces each) vs Smart BFS Multi-Hop AI!
const CELL := 44.0
const OX := 52.0
const OY := 24.0
const BTN_MODE := Rect2(446, 296, 160, 32)

var _two_player: bool = false
var _cursor: Vector2i = Vector2i(1, 6)
var _show_cursor: bool = false
var _board: Array = [] # 0=empty, 1=Player(bottom-left), -1=AI/P2(top-right)
var _turn: int = 1
var _selected: Vector2i = Vector2i(-1, -1)
var _reachable: Array[Vector2i] = []
var _turns_count: int = 0
var _ai_timer: float = 0.0
var _banner: String = ""


func get_game_title() -> String:
	return ConfigManager.t("g_corners", "Уголки")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_corners", "ЛКМ — переставити фішку у протилежний кут (стрибки ланцюжком!) | R — заново | Esc — вийти")


func reset_game() -> void:
	_board = []
	for r in range(8):
		var row := []
		for c in range(8):
			if r <= 2 and c >= 5: row.append(-1) # AI home (top-right)
			elif r >= 5 and c <= 2: row.append(1) # Player home (bottom-left)
			else: row.append(0)
		_board.append(row)
	_turn = 1; _selected = Vector2i(-1, -1); _reachable.clear()
	_cursor = Vector2i(1, 6); _show_cursor = false
	_turns_count = 0; _ai_timer = 0.0; _banner = ""
	super.reset_game()
	status_changed.emit(ConfigManager.t("mg_cor_turn_p1", "Хід Гравця 1 (Золоті)") if _two_player else ConfigManager.t("mg_cor_start_1p", "Ваш хід — займіть верхній правий кут!"))


func _in_b(r: int, c: int) -> bool:
	return r >= 0 and r < 8 and c >= 0 and c < 8


func _get_moves_from(b: Array, start: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen: Dictionary = {start: true}
	var dirs: Array[Vector2i] = [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]
	# 1-tile orthogonal steps
	for d in dirs:
		var nr := start.y + d.y; var nc := start.x + d.x
		if _in_b(nr, nc) and int(b[nr][nc]) == 0:
			out.append(Vector2i(nc, nr))
	# Multi-hop orthogonal jump BFS over any piece!
	var q: Array[Vector2i] = [start]
	while not q.is_empty():
		var cur: Vector2i = q.pop_front()
		for d in dirs:
			var mr := cur.y + d.y; var mc := cur.x + d.x
			var jr := cur.y + d.y * 2; var jc := cur.x + d.x * 2
			var jp := Vector2i(jc, jr)
			if _in_b(jr, jc) and int(b[mr][mc]) != 0 and int(b[jr][jc]) == 0 and not seen.has(jp):
				seen[jp] = true
				out.append(jp)
				q.append(jp)
	return out


func _check_win(b: Array, side: int) -> bool:
	if side == 1:
		for r in range(0, 3):
			for c in range(5, 8):
				if int(b[r][c]) != 1: return false
		return true
	else:
		for r in range(5, 8):
			for c in range(0, 3):
				if int(b[r][c]) != -1: return false
		return true


func _do_move(from_p: Vector2i, to_p: Vector2i) -> void:
	_board[to_p.y][to_p.x] = _board[from_p.y][from_p.x]
	_board[from_p.y][from_p.x] = 0
	AudioSfx.play_tetris_move()
	if _turn == 1:
		_turns_count += 1
		var gain := (from_p.y - to_p.y) + (to_p.x - from_p.x)
		if gain > 0: add_score(gain * 5)

	if _check_win(_board, _turn):
		game_over = true
		if _turn == 1:
			add_score(500); AudioSfx.play_fanfare()
			_banner = (ConfigManager.t("mg_p1_wins_turns", "ПЕРЕМІГ ГРАВЕЦЬ 1 (%d ХОДІВ)!") % _turns_count) if _two_player else (ConfigManager.t("mg_cor_win_turns", "ПЕРЕМОГА ЗА %d ХОДІВ!") % _turns_count)
		else:
			AudioSfx.play_fanfare() if _two_player else AudioSfx.play_hit()
			_banner = ConfigManager.t("mg_p2_wins_title", "ПЕРЕМІГ ГРАВЕЦЬ 2!") if _two_player else ConfigManager.t("mg_cor_ai_win", "ШІ ЗІБРАВ КУТ ПЕРШИМ!")
		status_changed.emit(_banner)
		queue_redraw()
		return

	_turn = -_turn
	_selected = Vector2i(-1, -1)
	_reachable.clear()
	if _turn == -1:
		if _two_player:
			status_changed.emit(ConfigManager.t("mg_cor_turn_p2", "Хід Гравця 2 (Сині) — нижній лівий кут"))
		else:
			_ai_timer = 0.25
			status_changed.emit(ConfigManager.t("mg_cor_opp_turn", "Хід суперника..."))
	else:
		status_changed.emit((ConfigManager.t("mg_cor_turn_p1", "Хід Гравця 1 (Золоті)")) if _two_player else (ConfigManager.t("mg_cor_your_turn", "Ваш хід (ходів: %d)") % _turns_count))
	queue_redraw()


func _ai_move() -> void:
	var best_score := -999999.0
	var best_f := Vector2i(-1, -1); var best_t := Vector2i(-1, -1)
	var goal := Vector2(0.5, 6.5)
	for r in range(8):
		for c in range(8):
			if int(_board[r][c]) != -1: continue
			var fp := Vector2i(c, r)
			var dests := _get_moves_from(_board, fp)
			for dp in dests:
				var cur_d := Vector2(fp).distance_to(goal)
				var new_d := Vector2(dp).distance_to(goal)
				var sc := (cur_d - new_d) * 100.0 + float(dp.y - dp.x) * 6.0 + randf() * 2.0
				if r >= 5 and c <= 2 and (dp.y < 5 or dp.x > 2):
					sc -= 120.0
				if sc > best_score:
					best_score = sc; best_f = fp; best_t = dp
	if best_f.x >= 0:
		_do_move(best_f, best_t)


func step_game(delta: float) -> void:
	if game_over: return
	if _turn == -1 and not _two_player:
		_ai_timer -= delta
		if _ai_timer <= 0.0:
			_ai_move()


func _click_cell(gc: int, gr: int) -> void:
	if not _in_b(gr, gc) or game_over or (not _two_player and _turn != 1): return
	var clicked := Vector2i(gc, gr)
	if _reachable.has(clicked) and _selected.x >= 0:
		_do_move(_selected, clicked)
		return
	if int(_board[gr][gc]) == _turn:
		_selected = clicked
		_reachable = _get_moves_from(_board, _selected)
		queue_redraw()


func on_mouse_click(pos: Vector2) -> void:
	if BTN_MODE.has_point(pos):
		_two_player = not _two_player; AudioSfx.play_ui_click(); reset_game(); return
	var gc := floori((pos.x - OX) / CELL)
	var gr := floori((pos.y - OY) / CELL)
	if _in_b(gr, gc):
		_cursor = Vector2i(gc, gr)
	_click_cell(gc, gr)


func on_key_pressed(phys_key: int) -> void:
	if game_over or (not _two_player and _turn != 1):
		return
	var active_p := 1 if (_two_player and _turn == -1) else 0
	var step := get_key_move_step(phys_key, active_p, _two_player)
	if step != Vector2i.ZERO:
		_cursor = Vector2i(clampi(_cursor.x + step.x, 0, 7), clampi(_cursor.y + step.y, 0, 7))
		_show_cursor = true
		queue_redraw()
		return
	if is_player_action_key(phys_key, active_p, _two_player):
		_show_cursor = true
		_click_cell(_cursor.x, _cursor.y)


func _draw() -> void:
	draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.10, 0.14, 0.11), Color(0.05, 0.07, 0.06))
	draw_bevel_rect(self, Rect2(OX - 8, OY - 8, CELL * 8 + 16, CELL * 8 + 16), Color(0.26, 0.17, 0.10), Color(0.75, 0.58, 0.24), 0.28)

	for r in range(8):
		for c in range(8):
			var sq := Rect2(OX + c * CELL, OY + r * CELL, CELL, CELL)
			var col := Color(0.84, 0.80, 0.70) if (r + c) % 2 == 0 else Color(0.34, 0.42, 0.36)
			if r <= 2 and c >= 5: col = col.lerp(Color(0.95, 0.72, 0.20), 0.22)
			elif r >= 5 and c <= 2: col = col.lerp(Color(0.22, 0.55, 0.90), 0.22)
			if Vector2i(c, r) == _selected: col = Color(0.28, 0.72, 0.44)
			draw_rect(sq, col)

			var v := int(_board[r][c])
			if v != 0:
				var ctr := sq.get_center()
				var pc := Color(0.95, 0.75, 0.20) if v == 1 else Color(0.22, 0.56, 0.92)
				draw_gloss_orb(self, ctr, 15.0, pc)
				draw_arc(ctr, 10.0, 0, TAU, 18, pc.darkened(0.28), 1.6)
				draw_arc(ctr, 15.0, 0, TAU, 22, Color(0.14, 0.12, 0.10), 1.4)

	for dp in _reachable:
		var ctr := Vector2(OX + dp.x * CELL + CELL * 0.5, OY + dp.y * CELL + CELL * 0.5)
		draw_circle(ctr, 6.5, Color(0.24, 0.92, 0.40, 0.85))

	if _show_cursor and not game_over and (_two_player or _turn == 1):
		draw_rect(Rect2(OX + _cursor.x * CELL + 2, OY + _cursor.y * CELL + 2, CELL - 4, CELL - 4), Color(0.95, 0.78, 0.22) if _turn == 1 else Color(0.32, 0.72, 0.98), false, 2.5)

	var f := ConfigManager.get_ui_font()
	draw_bevel_rect(self, Rect2(432, 24, 188, 352), Color(0.08, 0.10, 0.09), Color(0.68, 0.52, 0.22), 0.24)
	draw_shadow_string(self, f, Vector2(446, 56), ConfigManager.t("mg_cor_hdr", "УГОЛКИ"), HORIZONTAL_ALIGNMENT_CENTER, 160, 22, Color(0.96, 0.84, 0.42))
	draw_string(f, Vector2(446, 98), ConfigManager.t("mg_moves", "Ходів: %d") % _turns_count, HORIZONTAL_ALIGNMENT_CENTER, 160, 16, Color(0.86, 0.94, 0.86))
	var ct_lbl := (ConfigManager.t("mg_cor_turn_p1", "Хід Гр.1 (Золоті)") if _turn == 1 else ConfigManager.t("mg_cor_turn_p2", "Хід Гр.2 (Сині)")) if _two_player else ConfigManager.t("mg_cor_goal_lbl", "Ваша ціль:")
	draw_string(f, Vector2(446, 138), ct_lbl, HORIZONTAL_ALIGNMENT_LEFT, 160, 13, Color(0.95, 0.78, 0.30) if _turn == 1 else Color(0.38, 0.76, 1.0))
	draw_string(f, Vector2(446, 155), ConfigManager.t("mg_cor_bot_left", "в лівий низ") if (_two_player and _turn == -1) else ConfigManager.t("mg_cor_top_right", "верхній правий кут"), HORIZONTAL_ALIGNMENT_LEFT, 160, 13, Color(0.85, 0.88, 0.85))
	draw_mode_btn(self, BTN_MODE, _two_player)
	draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.22)
	draw_game_over_banner(ConfigManager.t("mg_banner_restart", "%s — [R] Restart") % _banner)
