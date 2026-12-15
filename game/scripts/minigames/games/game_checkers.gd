extends MinigameBase

# Full Russian/Classic 8x8 Checkers vs AI:
# - Mandatory captures, multi-jump capture chains, flying Kings (Damka)!
# Piece values: 1=White Man, 2=White King, -1=Black Man, -2=Black King
const CELL := 44.0
const OX := 52.0
const OY := 24.0

var _two_player: bool = false
var _cursor: Vector2i = Vector2i(2, 5)
var _show_cursor: bool = false
var _board: Array = []
var _turn: int = 1 # 1=Player(White), -1=AI/P2(Black/Red)
var _selected: Vector2i = Vector2i(-1, -1)
var _chain_pos: Vector2i = Vector2i(-1, -1)
var _last_from: Vector2i = Vector2i(-1, -1)
var _last_to: Vector2i = Vector2i(-1, -1)
var _legal: Array[Dictionary] = []
var _ai_timer: float = 0.0
var _banner: String = ""
var _undo_stack: Array = []
const BTN_MODE := Rect2(446, 258, 160, 32)
const BTN_UNDO := Rect2(446, 304, 160, 32)


func get_game_title() -> String:
	return ConfigManager.t("g_checkers", "Шашки")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_checkers", "ЛКМ — обрати шашку й бити/ходити (биття обов'язкове) | Z — крок назад | R — заново")


func reset_game() -> void:
	_undo_stack.clear()
	_board = []
	for r in range(8):
		var row := []
		for c in range(8):
			if (r + c) % 2 == 1:
				if r < 3: row.append(-1)
				elif r > 4: row.append(1)
				else: row.append(0)
			else:
				row.append(0)
		_board.append(row)
	_turn = 1; _selected = Vector2i(-1, -1); _chain_pos = Vector2i(-1, -1)
	_last_from = Vector2i(-1, -1); _last_to = Vector2i(-1, -1)
	_cursor = Vector2i(2, 5); _show_cursor = false
	_ai_timer = 0.0; _banner = ""
	_refresh_legal()
	super.reset_game()
	status_changed.emit(ConfigManager.t("mg_chk_turn_p1", "Хід Гравця 1 (Світлі)") if _two_player else ConfigManager.t("mg_chk_turn_you", "Ваш хід (Світлі)"))


func _in_b(r: int, c: int) -> bool:
	return r >= 0 and r < 8 and c >= 0 and c < 8


func _captures_for_piece(b: Array, r: int, c: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var p := int(b[r][c])
	if p == 0: return out
	var side := 1 if p > 0 else -1
	var is_k := absi(p) == 2

	for d: Vector2i in [Vector2i(1,1), Vector2i(1,-1), Vector2i(-1,1), Vector2i(-1,-1)]:
		if not is_k:
			var mr := r + d.y; var mc := c + d.x
			var lr := r + d.y * 2; var lc := c + d.x * 2
			if _in_b(lr, lc) and int(b[mr][mc]) * side < 0 and int(b[lr][lc]) == 0:
				out.append({"from": Vector2i(c, r), "to": Vector2i(lc, lr), "cap": Vector2i(mc, mr)})
		else:
			var nr := r + d.y; var nc := c + d.x
			var enemy := Vector2i(-1, -1)
			while _in_b(nr, nc):
				var v := int(b[nr][nc])
				if v != 0:
					if v * side > 0 or enemy.x >= 0:
						break
					enemy = Vector2i(nc, nr)
				elif enemy.x >= 0:
					out.append({"from": Vector2i(c, r), "to": Vector2i(nc, nr), "cap": enemy})
				nr += d.y; nc += d.x
	return out


func _all_moves_for(b: Array, side: int, only_pos: Vector2i = Vector2i(-1, -1)) -> Array[Dictionary]:
	var caps: Array[Dictionary] = []
	var steps: Array[Dictionary] = []
	for r in range(8):
		for c in range(8):
			if only_pos.x >= 0 and Vector2i(c, r) != only_pos: continue
			var p := int(b[r][c])
			if p * side <= 0: continue
			caps.append_array(_captures_for_piece(b, r, c))

	if not caps.is_empty():
		return caps
	if only_pos.x >= 0:
		return []

	for r in range(8):
		for c in range(8):
			var p := int(b[r][c])
			if p * side <= 0: continue
			var is_k := absi(p) == 2
			if not is_k:
				var dr := -1 if side == 1 else 1
				for dc in [-1, 1]:
					if _in_b(r + dr, c + dc) and int(b[r + dr][c + dc]) == 0:
						steps.append({"from": Vector2i(c, r), "to": Vector2i(c + dc, r + dr), "cap": Vector2i(-1, -1)})
			else:
				for d: Vector2i in [Vector2i(1,1), Vector2i(1,-1), Vector2i(-1,1), Vector2i(-1,-1)]:
					var nr := r + d.y; var nc := c + d.x
					while _in_b(nr, nc) and int(b[nr][nc]) == 0:
						steps.append({"from": Vector2i(c, r), "to": Vector2i(nc, nr), "cap": Vector2i(-1, -1)})
						nr += d.y; nc += d.x
	return steps


func _refresh_legal() -> void:
	_legal = _all_moves_for(_board, _turn, _chain_pos)


func _emit_turn_status() -> void:
	if _turn == -1:
		if _two_player:
			status_changed.emit(ConfigManager.t("mg_chk_turn_p2", "Хід Гравця 2 (Темні)"))
		else:
			status_changed.emit(ConfigManager.t("mg_chk_ai_turn", "Хід комп'ютера..."))
	else:
		status_changed.emit(ConfigManager.t("mg_chk_turn_p1", "Хід Гравця 1 (Світлі)") if _two_player else ConfigManager.t("mg_chk_turn_you", "Ваш хід (Світлі)"))


func _apply_step(mv: Dictionary) -> void:
	var f: Vector2i = mv["from"]; var t: Vector2i = mv["to"]; var cap: Vector2i = mv["cap"]
	var p := int(_board[f.y][f.x])
	_board[t.y][t.x] = p
	_board[f.y][f.x] = 0
	_last_from = f; _last_to = t
	if p == 1 and t.y == 0: _board[t.y][t.x] = 2
	elif p == -1 and t.y == 7: _board[t.y][t.x] = -2

	if cap.x >= 0:
		_board[cap.y][cap.x] = 0
		if _turn == 1: add_score(50)
		AudioSfx.play_brick_break()
		var more := _captures_for_piece(_board, t.y, t.x)
		if not more.is_empty():
			_chain_pos = t
			_selected = t
			_refresh_legal()
			if _turn == -1 and not _two_player: _ai_timer = 0.25
			queue_redraw()
			return
	else:
		AudioSfx.play_tetris_move()

	_chain_pos = Vector2i(-1, -1)
	_selected = Vector2i(-1, -1)
	_turn = -_turn
	_refresh_legal()
	if _legal.is_empty():
		game_over = true
		if _turn == -1:
			add_score(400); AudioSfx.play_fanfare()
			_banner = ConfigManager.t("mg_p1_wins_title", "ПЕРЕМІГ ГРАВЕЦЬ 1!") if _two_player else ConfigManager.t("mg_win", "ВИ ПЕРЕМОГЛИ!")
		else:
			AudioSfx.play_fanfare() if _two_player else AudioSfx.play_hit()
			_banner = ConfigManager.t("mg_p2_wins_title", "ПЕРЕМІГ ГРАВЕЦЬ 2!") if _two_player else ConfigManager.t("mg_chk_ai_win", "ПЕРЕМІГ ШІ!")
		status_changed.emit(_banner)
	elif _turn == -1:
		if not _two_player:
			_ai_timer = 0.30
		_emit_turn_status()
	else:
		_emit_turn_status()
	queue_redraw()


func _ai_score(b: Array) -> int:
	var sc := 0
	for r in range(8):
		for c in range(8):
			var v := int(b[r][c])
			if v == 1: sc -= 100 + (7 - r) * 6 + (4 if c >= 2 and c <= 5 else 0)
			elif v == 2: sc -= 300
			elif v == -1: sc += 100 + r * 6 + (4 if c >= 2 and c <= 5 else 0)
			elif v == -2: sc += 300
	return sc


func _pick_ai_move() -> Dictionary:
	if _legal.is_empty(): return {}
	var best_mv: Dictionary = _legal[0]
	var best_val := -999999
	var cands := _legal.duplicate()
	cands.shuffle()
	for mv: Dictionary in cands:
		var nb := []
		for r in range(8): nb.append((_board[r] as Array).duplicate())
		var f: Vector2i = mv["from"]; var t: Vector2i = mv["to"]; var cap: Vector2i = mv["cap"]
		var p := int(nb[f.y][f.x])
		nb[t.y][t.x] = p; nb[f.y][f.x] = 0
		if cap.x >= 0: nb[cap.y][cap.x] = 0
		if p == -1 and t.y == 7: nb[t.y][t.x] = -2
		var val := _ai_score(nb)
		# Multi-jump continuation bonus (AI keeps turn!)
		if cap.x >= 0 and not _captures_for_piece(nb, t.y, t.x).is_empty():
			val += 130
			if val > best_val:
				best_val = val; best_mv = mv
			continue
		# Check worst reply by player (including player king promotion & win detection)
		var replies := _all_moves_for(nb, 1)
		if replies.is_empty():
			return mv # Immediate blocking victory!
		var min_rep := 999999
		for rmv in replies:
			var nb2 := []
			for r2 in range(8): nb2.append((nb[r2] as Array).duplicate())
			var rf: Vector2i = rmv["from"]; var rt: Vector2i = rmv["to"]; var rcap: Vector2i = rmv["cap"]
			var rp := int(nb2[rf.y][rf.x])
			nb2[rt.y][rt.x] = rp; nb2[rf.y][rf.x] = 0
			if rcap.x >= 0: nb2[rcap.y][rcap.x] = 0
			if rp == 1 and rt.y == 0: nb2[rt.y][rt.x] = 2
			var rep_val := _ai_score(nb2)
			if rcap.x >= 0 and not _captures_for_piece(nb2, rt.y, rt.x).is_empty():
				rep_val -= 110
			min_rep = mini(min_rep, rep_val)
		if min_rep > best_val:
			best_val = min_rep
			best_mv = mv
	return best_mv


func step_game(delta: float) -> void:
	if game_over: return
	if _turn == -1 and not _two_player:
		_ai_timer -= delta
		if _ai_timer <= 0.0:
			var mv := _pick_ai_move()
			if not mv.is_empty():
				_apply_step(mv)


func _do_undo() -> void:
	if _undo_stack.is_empty() or (not _two_player and _turn != 1) or game_over:
		return
	var st: Dictionary = _undo_stack.pop_back()
	_board = st["b"]; _turn = int(st.get("t", 1)); _selected = Vector2i(-1, -1); _chain_pos = Vector2i(-1, -1)
	_last_from = st.get("lf", Vector2i(-1, -1)); _last_to = st.get("lt", Vector2i(-1, -1))
	if st.has("sc"):
		score = int(st["sc"])
		score_changed.emit(score)
	_refresh_legal(); _emit_turn_status(); AudioSfx.play_ui_click(); queue_redraw()


func _has_legal_from(pos: Vector2i) -> bool:
	for mv in _legal:
		if (mv["from"] as Vector2i) == pos:
			return true
	return false


func _click_cell(gc: int, gr: int) -> void:
	if not _in_b(gr, gc) or game_over or (not _two_player and _turn != 1): return
	for mv in _legal:
		if (mv["from"] as Vector2i) == _selected and (mv["to"] as Vector2i) == Vector2i(gc, gr):
			if _chain_pos.x < 0:
				var nb := []
				for r in range(8): nb.append((_board[r] as Array).duplicate())
				_undo_stack.append({"b": nb, "t": _turn, "sc": score, "lf": _last_from, "lt": _last_to})
				if _undo_stack.size() > 24: _undo_stack.pop_front()
			_apply_step(mv)
			return
	if _chain_pos.x < 0:
		var clicked := Vector2i(gc, gr)
		if int(_board[gr][gc]) * _turn > 0 and _has_legal_from(clicked):
			_selected = clicked
			queue_redraw()
		elif _selected.x >= 0:
			_selected = Vector2i(-1, -1)
			queue_redraw()


func on_mouse_click(pos: Vector2) -> void:
	if BTN_MODE.has_point(pos):
		_two_player = not _two_player; AudioSfx.play_ui_click(); reset_game(); return
	if BTN_UNDO.has_point(pos):
		_do_undo(); return
	var gc := floori((pos.x - OX) / CELL)
	var gr := floori((pos.y - OY) / CELL)
	if _in_b(gr, gc):
		_cursor = Vector2i(gc, gr)
	_click_cell(gc, gr)


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_Z:
		_do_undo(); return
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


func _draw_crown(ctr: Vector2) -> void:
	var pts := PackedVector2Array([
		ctr + Vector2(-7.0, 4.5), ctr + Vector2(-8.0, -3.0), ctr + Vector2(-3.5, 0.5),
		ctr + Vector2(0.0, -6.0), ctr + Vector2(3.5, 0.5), ctr + Vector2(8.0, -3.0),
		ctr + Vector2(7.0, 4.5)
	])
	draw_colored_polygon(pts, Color(0.99, 0.84, 0.24))
	draw_polyline(pts, Color(0.45, 0.28, 0.04), 1.2, true)
	draw_circle(ctr + Vector2(0.0, -6.0), 1.6, Color(1.0, 0.96, 0.72))


func _draw() -> void:
	draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.14, 0.09, 0.06), Color(0.06, 0.04, 0.03))
	var frame_r := Rect2(OX - 12, OY - 12, CELL * 8 + 24, CELL * 8 + 24)
	draw_rect(Rect2(frame_r.position + Vector2(5, 6), frame_r.size), Color(0, 0, 0, 0.44))
	draw_bevel_rect(self, frame_r, Color(0.28, 0.16, 0.09), Color(0.78, 0.60, 0.25), 0.24)
	draw_rect(Rect2(OX - 2, OY - 2, CELL * 8 + 4, CELL * 8 + 4), Color(0.14, 0.08, 0.04), false, 2.0)

	var f := ConfigManager.get_ui_font()
	var w_cnt := 0; var b_cnt := 0
	for r in range(8):
		draw_shadow_string(self, f, Vector2(OX - 25, OY + r * CELL + 28), str(8 - r), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.88, 0.78, 0.56))
		for c in range(8):
			var sq := Rect2(OX + c * CELL, OY + r * CELL, CELL, CELL)
			var col := Color(0.89, 0.79, 0.61) if (r + c) % 2 == 0 else Color(0.32, 0.18, 0.10)
			if Vector2i(c, r) == _last_from or Vector2i(c, r) == _last_to:
				col = col.lerp(Color(0.92, 0.78, 0.22), 0.34)
			if Vector2i(c, r) == _selected:
				col = Color(0.26, 0.64, 0.38)
			draw_bg_gradient(self, sq, col.lightened(0.05), col.darkened(0.06))

			var v := int(_board[r][c])
			if v != 0:
				if v > 0: w_cnt += 1
				else: b_cnt += 1
				var ctr := sq.get_center()
				var base_c := Color(0.93, 0.88, 0.76) if v > 0 else Color(0.72, 0.14, 0.16)
				draw_gloss_orb(self, ctr, 16.5, base_c, Vector2(2.0, 2.8))
				draw_arc(ctr, 11.8, 0, TAU, 22, base_c.darkened(0.32), 1.8)
				draw_arc(ctr, 7.6, 0, TAU, 18, base_c.lightened(0.20) * Color(1, 1, 1, 0.55), 1.1)
				draw_arc(ctr, 16.5, 0, TAU, 24, Color(0.20, 0.12, 0.08, 0.85), 1.4)
				if absi(v) == 2:
					_draw_crown(ctr)

	for c in range(8):
		draw_shadow_string(self, f, Vector2(OX + c * CELL + 17, OY + CELL * 8 + 20), char(65 + c), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.88, 0.78, 0.56))

	var cap_sources: Dictionary = {}
	for mv in _legal:
		if (mv["cap"] as Vector2i).x >= 0:
			cap_sources[mv["from"]] = true
		if _selected.x >= 0 and (mv["from"] as Vector2i) == _selected:
			var t: Vector2i = mv["to"]
			var ctr := Vector2(OX + t.x * CELL + CELL * 0.5, OY + t.y * CELL + CELL * 0.5)
			if (mv["cap"] as Vector2i).x >= 0:
				draw_arc(ctr, 14.0, 0, TAU, 22, Color(0.98, 0.76, 0.20, 0.92), 2.8)
			draw_circle(ctr, 7.2, Color(0.24, 0.90, 0.42, 0.90))
	if not game_over and (_two_player or _turn == 1):
		for fpos_v in cap_sources.keys():
			var fpos: Vector2i = fpos_v
			draw_rect(Rect2(OX + fpos.x * CELL + 2, OY + fpos.y * CELL + 2, CELL - 4, CELL - 4), Color(0.98, 0.80, 0.20, 0.92), false, 2.6)

	if _show_cursor and not game_over and (_two_player or _turn == 1):
		draw_rect(Rect2(OX + _cursor.x * CELL + 2, OY + _cursor.y * CELL + 2, CELL - 4, CELL - 4), Color(0.98, 0.88, 0.25) if _turn == 1 else Color(0.38, 0.84, 1.0), false, 2.5)

	var panel_r := Rect2(432, 24, 188, 352)
	draw_rect(Rect2(panel_r.position + Vector2(3, 4), panel_r.size), Color(0, 0, 0, 0.40))
	draw_bevel_rect(self, panel_r, Color(0.11, 0.08, 0.06), Color(0.76, 0.58, 0.24), 0.16)
	draw_shadow_string(self, f, Vector2(446, 56), ConfigManager.t("mg_chk_hdr", "ШАШКИ"), HORIZONTAL_ALIGNMENT_CENTER, 160, 22, Color(0.98, 0.86, 0.42))
	draw_line(Vector2(448, 68), Vector2(604, 68), Color(0.76, 0.58, 0.24, 0.55), 1.2)
	var t_lbl := (ConfigManager.t("mg_chk_turn_p1", "Гр.1 (Світлі)") if _turn == 1 else ConfigManager.t("mg_chk_turn_p2", "Гр.2 (Темні)")) if _two_player else (ConfigManager.t("mg_chk_turn_you", "Ваш хід (Світлі)") if _turn == 1 else ConfigManager.t("mg_turn_ai", "Думає ШІ..."))
	draw_bevel_rect(self, Rect2(446, 76, 160, 30), Color(0.18, 0.15, 0.10) if _turn == 1 else Color(0.18, 0.09, 0.09), Color(0.92, 0.76, 0.34, 0.6), 0.14)
	draw_shadow_string(self, f, Vector2(446, 96), t_lbl, HORIZONTAL_ALIGNMENT_CENTER, 160, 14, Color(0.96, 0.94, 0.84))
	draw_gloss_orb(self, Vector2(458, 138), 9.0, Color(0.93, 0.88, 0.76), Vector2(1.0, 1.5))
	draw_shadow_string(self, f, Vector2(474, 143), "%s: %d" % [ConfigManager.t("mg_p1_label", "Гр. 1") if _two_player else ConfigManager.t("mg_chk_yours", "Ваші шашки"), w_cnt], HORIZONTAL_ALIGNMENT_LEFT, 136, 13, Color(0.96, 0.92, 0.82))
	draw_gloss_orb(self, Vector2(458, 168), 9.0, Color(0.72, 0.14, 0.16), Vector2(1.0, 1.5))
	draw_shadow_string(self, f, Vector2(474, 173), "%s: %d" % [ConfigManager.t("mg_p2_label", "Гр. 2") if _two_player else ConfigManager.t("mg_chk_ais", "ШІ шашки"), b_cnt], HORIZONTAL_ALIGNMENT_LEFT, 136, 13, Color(0.94, 0.44, 0.42))
	draw_mode_btn(self, BTN_MODE, _two_player)
	draw_ui_btn(self, BTN_UNDO, ConfigManager.t("mg_undo_z", "Назад [Z]"), not _undo_stack.is_empty() and (_two_player or _turn == 1) and not game_over, Color(0.32, 0.68, 0.92))
	draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.26)
	draw_game_over_banner(ConfigManager.t("mg_banner_restart", "%s — [R] Restart") % _banner)
