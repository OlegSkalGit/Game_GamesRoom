extends MinigameBase

# Full 8x8 Chess vs Alpha-Beta AI (White = Player +1..+6, Black = AI -1..-6)
# 1=Pawn, 2=Knight, 3=Bishop, 4=Rook, 5=Queen, 6=King
const CELL := 44.0
const OX := 52.0
const OY := 24.0
const PIECE_VALS := [0, 100, 320, 330, 500, 900, 20000]

var _two_player: bool = false
var _cursor: Vector2i = Vector2i(4, 6)
var _show_cursor: bool = false
var _board: Array = [] # 8x8 ints
var _turn: int = 1 # 1=White (Player), -1=Black (AI / Player 2)
var _selected: Vector2i = Vector2i(-1, -1)
var _legal_for_sel: Array[Dictionary] = []
var _last_from: Vector2i = Vector2i(-1, -1)
var _last_to: Vector2i = Vector2i(-1, -1)
var _en_passant: Vector2i = Vector2i(-1, -1)
var _castle_wk: bool = true; var _castle_wq: bool = true
var _castle_bk: bool = true; var _castle_bq: bool = true
var _ai_timer: float = 0.0
var _cap_white: Array[int] = []
var _cap_black: Array[int] = []
var _halfmove_clock: int = 0
var _banner: String = ""
var _undo_stack: Array = []
const BTN_MODE := Rect2(446, 258, 160, 32)
const BTN_UNDO := Rect2(446, 304, 160, 32)


func get_game_title() -> String:
	return ConfigManager.t("g_chess", "Шахи")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_chess", "ЛКМ або WASD+Пробіл / Стрілки+Ctrl(0) — хід | Z — назад | R — нова партія")


func reset_game() -> void:
	_undo_stack.clear()
	_board = [
		[-4, -2, -3, -5, -6, -3, -2, -4],
		[-1, -1, -1, -1, -1, -1, -1, -1],
		[0, 0, 0, 0, 0, 0, 0, 0],
		[0, 0, 0, 0, 0, 0, 0, 0],
		[0, 0, 0, 0, 0, 0, 0, 0],
		[0, 0, 0, 0, 0, 0, 0, 0],
		[1, 1, 1, 1, 1, 1, 1, 1],
		[4, 2, 3, 5, 6, 3, 2, 4]
	]
	_turn = 1
	_selected = Vector2i(-1, -1)
	_legal_for_sel.clear()
	_last_from = Vector2i(-1, -1); _last_to = Vector2i(-1, -1)
	_en_passant = Vector2i(-1, -1)
	_castle_wk = true; _castle_wq = true; _castle_bk = true; _castle_bq = true
	_ai_timer = 0.0; _cap_white.clear(); _cap_black.clear(); _halfmove_clock = 0; _banner = ""
	_cursor = Vector2i(4, 6); _show_cursor = false
	super.reset_game()
	status_changed.emit(ConfigManager.t("mg_chess_turn_p1", "Хід Гравця 1 (Білі)") if _two_player else ConfigManager.t("mg_chess_turn_you", "Ваш хід (Білі)"))


func _clone_board(b: Array) -> Array:
	var nb := []
	for r in range(8):
		nb.append((b[r] as Array).duplicate())
	return nb


func _in_b(r: int, c: int) -> bool:
	return r >= 0 and r < 8 and c >= 0 and c < 8


func _pseudo_moves_for(b: Array, r: int, c: int, ep: Vector2i, cwk: bool, cwq: bool, cbk: bool, cbq: bool) -> Array[Dictionary]:
	var moves: Array[Dictionary] = []
	var p := int(b[r][c])
	if p == 0: return moves
	var side := 1 if p > 0 else -1
	var kind := absi(p)

	match kind:
		1: # Pawn
			var dir := -1 if side == 1 else 1
			var start_r := 6 if side == 1 else 1
			if _in_b(r + dir, c) and int(b[r + dir][c]) == 0:
				moves.append({"from": Vector2i(c, r), "to": Vector2i(c, r + dir), "ep": false, "castle": 0})
				if r == start_r and int(b[r + dir * 2][c]) == 0:
					moves.append({"from": Vector2i(c, r), "to": Vector2i(c, r + dir * 2), "ep": false, "castle": 0})
			for dc: int in [-1, 1]:
				var nc: int = c + dc
				var nr: int = r + dir
				if _in_b(nr, nc):
					var t := int(b[nr][nc])
					if t != 0 and (1 if t > 0 else -1) != side:
						moves.append({"from": Vector2i(c, r), "to": Vector2i(nc, nr), "ep": false, "castle": 0})
					elif Vector2i(nc, nr) == ep:
						moves.append({"from": Vector2i(c, r), "to": Vector2i(nc, nr), "ep": true, "castle": 0})
		2: # Knight
			for off: Vector2i in [Vector2i(-2,-1),Vector2i(-2,1),Vector2i(2,-1),Vector2i(2,1),Vector2i(-1,-2),Vector2i(-1,2),Vector2i(1,-2),Vector2i(1,2)]:
				var nr := r + off.y; var nc := c + off.x
				if _in_b(nr, nc):
					var t := int(b[nr][nc])
					if t == 0 or (1 if t > 0 else -1) != side:
						moves.append({"from": Vector2i(c, r), "to": Vector2i(nc, nr), "ep": false, "castle": 0})
		3, 4, 5: # Bishop / Rook / Queen
			var dirs: Array[Vector2i] = []
			if kind in [3, 5]:
				dirs.append_array([Vector2i(1,1), Vector2i(1,-1), Vector2i(-1,1), Vector2i(-1,-1)])
			if kind in [4, 5]:
				dirs.append_array([Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)])
			for d in dirs:
				var nr := r + d.y; var nc := c + d.x
				while _in_b(nr, nc):
					var t := int(b[nr][nc])
					if t == 0:
						moves.append({"from": Vector2i(c, r), "to": Vector2i(nc, nr), "ep": false, "castle": 0})
					else:
						if (1 if t > 0 else -1) != side:
							moves.append({"from": Vector2i(c, r), "to": Vector2i(nc, nr), "ep": false, "castle": 0})
						break
					nr += d.y; nc += d.x
		6: # King
			for dr: int in [-1, 0, 1]:
				for dc: int in [-1, 0, 1]:
					if dr == 0 and dc == 0: continue
					var nr: int = r + dr; var nc: int = c + dc
					if _in_b(nr, nc):
						var t := int(b[nr][nc])
						if t == 0 or (1 if t > 0 else -1) != side:
							moves.append({"from": Vector2i(c, r), "to": Vector2i(nc, nr), "ep": false, "castle": 0})
			if side == 1 and r == 7 and c == 4:
				if cwk and int(b[7][5]) == 0 and int(b[7][6]) == 0 and int(b[7][7]) == 4:
					if not _is_attacked(b, 7, 4, -1) and not _is_attacked(b, 7, 5, -1) and not _is_attacked(b, 7, 6, -1):
						moves.append({"from": Vector2i(4, 7), "to": Vector2i(6, 7), "ep": false, "castle": 1})
				if cwq and int(b[7][3]) == 0 and int(b[7][2]) == 0 and int(b[7][1]) == 0 and int(b[7][0]) == 4:
					if not _is_attacked(b, 7, 4, -1) and not _is_attacked(b, 7, 3, -1) and not _is_attacked(b, 7, 2, -1):
						moves.append({"from": Vector2i(4, 7), "to": Vector2i(2, 7), "ep": false, "castle": 2})
			elif side == -1 and r == 0 and c == 4:
				if cbk and int(b[0][5]) == 0 and int(b[0][6]) == 0 and int(b[0][7]) == -4:
					if not _is_attacked(b, 0, 4, 1) and not _is_attacked(b, 0, 5, 1) and not _is_attacked(b, 0, 6, 1):
						moves.append({"from": Vector2i(4, 0), "to": Vector2i(6, 0), "ep": false, "castle": 1})
				if cbq and int(b[0][3]) == 0 and int(b[0][2]) == 0 and int(b[0][1]) == 0 and int(b[0][0]) == -4:
					if not _is_attacked(b, 0, 4, 1) and not _is_attacked(b, 0, 3, 1) and not _is_attacked(b, 0, 2, 1):
						moves.append({"from": Vector2i(4, 0), "to": Vector2i(2, 0), "ep": false, "castle": 2})
	return moves


func _is_attacked(b: Array, r: int, c: int, by_side: int) -> bool:
	var pawn_row := r + (1 if by_side == 1 else -1)
	for dc in [-1, 1]:
		if _in_b(pawn_row, c + dc) and int(b[pawn_row][c + dc]) == by_side:
			return true
	for off: Vector2i in [Vector2i(-2,-1),Vector2i(-2,1),Vector2i(2,-1),Vector2i(2,1),Vector2i(-1,-2),Vector2i(-1,2),Vector2i(1,-2),Vector2i(1,2)]:
		if _in_b(r + off.y, c + off.x) and int(b[r + off.y][c + off.x]) == by_side * 2:
			return true
	for d: Vector2i in [Vector2i(1,1), Vector2i(1,-1), Vector2i(-1,1), Vector2i(-1,-1)]:
		var nr := r + d.y; var nc := c + d.x
		while _in_b(nr, nc):
			var t := int(b[nr][nc])
			if t != 0:
				if t == by_side * 3 or t == by_side * 5: return true
				break
			nr += d.y; nc += d.x
	for d: Vector2i in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
		var nr := r + d.y; var nc := c + d.x
		while _in_b(nr, nc):
			var t := int(b[nr][nc])
			if t != 0:
				if t == by_side * 4 or t == by_side * 5: return true
				break
			nr += d.y; nc += d.x
	for dr in [-1, 0, 1]:
		for dc in [-1, 0, 1]:
			if dr != 0 or dc != 0:
				if _in_b(r + dr, c + dc) and int(b[r + dr][c + dc]) == by_side * 6:
					return true
	return false


func _find_king(b: Array, side: int) -> Vector2i:
	for r in range(8):
		for c in range(8):
			if int(b[r][c]) == side * 6:
				return Vector2i(c, r)
	return Vector2i(-1, -1)


func _in_check(b: Array, side: int) -> bool:
	var k := _find_king(b, side)
	if k.x < 0: return true
	return _is_attacked(b, k.y, k.x, -side)


func _apply_sim(b: Array, mv: Dictionary) -> Array:
	var nb := _clone_board(b)
	var f: Vector2i = mv["from"]; var t: Vector2i = mv["to"]
	var p := int(nb[f.y][f.x])
	nb[t.y][t.x] = p
	nb[f.y][f.x] = 0
	if bool(mv["ep"]):
		nb[f.y][t.x] = 0
	if int(mv["castle"]) == 1:
		nb[t.y][5] = nb[t.y][7]; nb[t.y][7] = 0
	elif int(mv["castle"]) == 2:
		nb[t.y][3] = nb[t.y][0]; nb[t.y][0] = 0
	if p == 1 and t.y == 0: nb[t.y][t.x] = 5
	elif p == -1 and t.y == 7: nb[t.y][t.x] = -5
	return nb


func _legal_moves(b: Array, side: int, ep: Vector2i, cwk: bool, cwq: bool, cbk: bool, cbq: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in range(8):
		for c in range(8):
			var p := int(b[r][c])
			if p == 0 or (1 if p > 0 else -1) != side: continue
			for mv in _pseudo_moves_for(b, r, c, ep, cwk, cwq, cbk, cbq):
				var nb := _apply_sim(b, mv)
				if not _in_check(nb, side):
					out.append(mv)
	return out


func _is_insufficient_material(b: Array) -> bool:
	var minors: Array[Vector2i] = [] # (abs_kind, square_color)
	for r in range(8):
		for c in range(8):
			var p := absi(int(b[r][c]))
			if p == 0 or p == 6:
				continue
			if p == 1 or p == 4 or p == 5:
				return false
			minors.append(Vector2i(p, (r + c) % 2))
	if minors.size() <= 1:
		return true # K vs K, K+B vs K, K+N vs K
	if minors.size() == 2 and minors[0].x == 3 and minors[1].x == 3 and minors[0].y == minors[1].y:
		return true # Same-colored bishops only
	return false


func _emit_turn_status() -> void:
	if _turn == -1:
		if _two_player:
			status_changed.emit(ConfigManager.t("mg_chess_turn_p2", "Хід Гравця 2 (Чорні)") + (ConfigManager.t("mg_chess_check_sfx", " (ШАХ!)") if _in_check(_board, -1) else ""))
		else:
			status_changed.emit(ConfigManager.t("mg_chess_ai_turn", "Хід комп'ютера...") + (ConfigManager.t("mg_chess_check_sfx", " (ШАХ!)") if _in_check(_board, -1) else ""))
	else:
		var lbl1 := ConfigManager.t("mg_chess_turn_p1", "Хід Гравця 1 (Білі)") if _two_player else ConfigManager.t("mg_turn_you", "Ваш хід")
		status_changed.emit(lbl1 + (ConfigManager.t("mg_chess_check_sfx", " (ШАХ!)") if _in_check(_board, 1) else ""))


func _execute_move(mv: Dictionary) -> void:
	var f: Vector2i = mv["from"]; var t: Vector2i = mv["to"]
	var cap := int(_board[t.y][t.x])
	if bool(mv["ep"]):
		cap = int(_board[f.y][t.x])
	var mover := int(_board[f.y][f.x])

	if cap > 0: _cap_white.append(cap)
	elif cap < 0: _cap_black.append(cap)

	_board = _apply_sim(_board, mv)
	_last_from = f; _last_to = t

	# Update castling rights, en-passant & 50-move halfmove clock
	if mover == 6: _castle_wk = false; _castle_wq = false
	elif mover == -6: _castle_bk = false; _castle_bq = false
	if f == Vector2i(7, 7) or t == Vector2i(7, 7): _castle_wk = false
	if f == Vector2i(0, 7) or t == Vector2i(0, 7): _castle_wq = false
	if f == Vector2i(7, 0) or t == Vector2i(7, 0): _castle_bk = false
	if f == Vector2i(0, 0) or t == Vector2i(0, 0): _castle_bq = false

	_en_passant = Vector2i(-1, -1)
	if absi(mover) == 1 and absi(t.y - f.y) == 2:
		_en_passant = Vector2i(f.x, (f.y + t.y) / 2)

	if absi(mover) == 1 or cap != 0:
		_halfmove_clock = 0
	else:
		_halfmove_clock += 1

	if cap != 0:
		AudioSfx.play_brick_break()
		if _turn == 1: add_score(PIECE_VALS[absi(cap)] / 10)
	else:
		AudioSfx.play_tetris_move()

	_turn = -_turn
	_selected = Vector2i(-1, -1)
	_legal_for_sel.clear()

	var next_moves := _legal_moves(_board, _turn, _en_passant, _castle_wk, _castle_wq, _castle_bk, _castle_bq)
	if next_moves.is_empty():
		game_over = true
		if _in_check(_board, _turn):
			if _turn == -1:
				add_score(500); AudioSfx.play_fanfare()
				_banner = ConfigManager.t("mg_chess_mate_p1", "ШАХ І МАТ! ПЕРЕМІГ ГРАВЕЦЬ 1!") if _two_player else ConfigManager.t("mg_chess_mate_you", "ШАХ І МАТ! ВИ ПЕРЕМОГЛИ!")
			else:
				AudioSfx.play_fanfare() if _two_player else AudioSfx.play_hit()
				_banner = ConfigManager.t("mg_chess_mate_p2", "ШАХ І МАТ! ПЕРЕМІГ ГРАВЕЦЬ 2!") if _two_player else ConfigManager.t("mg_chess_mate_ai", "ШАХ І МАТ! ПЕРЕМІГ ШІ")
		else:
			_banner = ConfigManager.t("mg_chess_stalemate", "ПАТ — НІЧИЯ")
		status_changed.emit(_banner)
	elif _halfmove_clock >= 100 or _is_insufficient_material(_board):
		game_over = true
		_banner = ConfigManager.t("mg_chess_stalemate", "ПАТ — НІЧИЯ")
		status_changed.emit(_banner)
	elif _turn == -1:
		if not _two_player:
			_ai_timer = 0.28
		_emit_turn_status()
	else:
		_emit_turn_status()
	queue_redraw()


func _eval_board(b: Array) -> int:
	var sc := 0
	for r in range(8):
		for c in range(8):
			var p := int(b[r][c])
			if p == 0: continue
			var s := 1 if p > 0 else -1
			var k := absi(p)
			var v: int = PIECE_VALS[k]
			var center := 4 - absi(3 - r) - absi(3 - c)
			if k == 1:
				v += (6 - r if s == 1 else r - 1) * 12 + (center * 3 if c >= 2 and c <= 5 else 0)
			elif k in [2, 3]:
				v += center * 11
			elif k == 4:
				if (s == 1 and r == 1) or (s == -1 and r == 6):
					v += 20
			elif k == 6:
				# Encourage castled king safety behind corner pawns
				if (s == 1 and r == 7 and (c <= 2 or c >= 6)) or (s == -1 and r == 0 and (c <= 2 or c >= 6)):
					v += 28
			sc += s * v
	return sc


func _minimax(b: Array, depth: int, alpha: int, beta: int, maximizing: bool) -> int:
	if depth == 0:
		return _eval_board(b)
	var side := 1 if maximizing else -1
	var moves := _legal_moves(b, side, Vector2i(-1, -1), false, false, false, false)
	if moves.is_empty():
		if _in_check(b, side):
			return (-19000 - depth) if maximizing else (19000 + depth)
		return 0
	if maximizing:
		var best := -999999
		for mv in moves:
			var val := _minimax(_apply_sim(b, mv), depth - 1, alpha, beta, false)
			best = maxi(best, val)
			alpha = maxi(alpha, best)
			if beta <= alpha: break
		return best
	else:
		var best := 999999
		for mv in moves:
			var val := _minimax(_apply_sim(b, mv), depth - 1, alpha, beta, true)
			best = mini(best, val)
			beta = mini(beta, best)
			if beta <= alpha: break
		return best


func _pick_ai_move() -> Dictionary:
	var moves := _legal_moves(_board, -1, _en_passant, _castle_wk, _castle_wq, _castle_bk, _castle_bq)
	if moves.is_empty():
		return {}
	moves.shuffle()
	# Capture & castle ordering for fast alpha-beta pruning
	moves.sort_custom(func(a: Dictionary, b_mv: Dictionary) -> bool:
		var ta: Vector2i = a["to"]; var tb: Vector2i = b_mv["to"]
		var sa := absi(int(_board[ta.y][ta.x])) * 10 + (4 if int(a["castle"]) != 0 else 0)
		var sb := absi(int(_board[tb.y][tb.x])) * 10 + (4 if int(b_mv["castle"]) != 0 else 0)
		return sa > sb
	)
	var best_mv: Dictionary = moves[0]
	var best_val := 999999
	for mv in moves:
		var val := _minimax(_apply_sim(_board, mv), 1, -999999, best_val, true)
		if val < best_val:
			best_val = val
			best_mv = mv
	return best_mv


func step_game(delta: float) -> void:
	if game_over:
		return
	if _turn == -1 and not _two_player:
		_ai_timer -= delta
		if _ai_timer <= 0.0:
			var mv := _pick_ai_move()
			if not mv.is_empty():
				_execute_move(mv)


func _do_undo() -> void:
	if _undo_stack.is_empty() or (not _two_player and _turn != 1) or game_over:
		return
	var st: Dictionary = _undo_stack.pop_back()
	_board = st["b"]; _en_passant = st["ep"]
	_castle_wk = bool(st["cwk"]); _castle_wq = bool(st["cwq"])
	_castle_bk = bool(st["cbk"]); _castle_bq = bool(st["cbq"])
	_cap_white.assign(st["cw"]); _cap_black.assign(st["cb"])
	_last_from = st["lf"]; _last_to = st["lt"]
	_halfmove_clock = int(st.get("hm", 0))
	if st.has("sc"):
		score = int(st["sc"])
		score_changed.emit(score)
	_turn = int(st.get("t", 1)); _selected = Vector2i(-1, -1); _legal_for_sel.clear()
	_emit_turn_status()
	AudioSfx.play_ui_click(); queue_redraw()


func _click_cell(gc: int, gr: int) -> void:
	if not _in_b(gr, gc) or game_over or (not _two_player and _turn != 1):
		return
	for mv in _legal_for_sel:
		if (mv["to"] as Vector2i) == Vector2i(gc, gr):
			_undo_stack.append({
				"b": _clone_board(_board), "ep": _en_passant, "t": _turn,
				"cwk": _castle_wk, "cwq": _castle_wq, "cbk": _castle_bk, "cbq": _castle_bq,
				"cw": _cap_white.duplicate(), "cb": _cap_black.duplicate(),
				"lf": _last_from, "lt": _last_to, "hm": _halfmove_clock, "sc": score
			})
			if _undo_stack.size() > 24: _undo_stack.pop_front()
			_execute_move(mv)
			return
	var clicked := int(_board[gr][gc])
	if clicked * _turn > 0:
		_selected = Vector2i(gc, gr)
		_legal_for_sel.clear()
		var all := _legal_moves(_board, _turn, _en_passant, _castle_wk, _castle_wq, _castle_bk, _castle_bq)
		for mv in all:
			if (mv["from"] as Vector2i) == _selected:
				_legal_for_sel.append(mv)
		queue_redraw()
	elif _selected.x >= 0:
		_selected = Vector2i(-1, -1)
		_legal_for_sel.clear()
		queue_redraw()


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


func _draw_lathe(cx: float, by: float, prof: Array, fill: Color, shade: Color, hi: Color, rim: Color, ring_rows: Array = []) -> void:
	var poly := PackedVector2Array()
	var sh_poly := PackedVector2Array()
	var hi_poly := PackedVector2Array()
	for pt in prof:
		poly.append(Vector2(cx - float(pt[1]), by + float(pt[0])))
		hi_poly.append(Vector2(cx - float(pt[1]) * 0.72, by + float(pt[0])))
		sh_poly.append(Vector2(cx + float(pt[1]) * 0.08, by + float(pt[0])))
	for i in range(prof.size() - 1, -1, -1):
		var pt: Array = prof[i]
		poly.append(Vector2(cx + float(pt[1]), by + float(pt[0])))
		hi_poly.append(Vector2(cx - float(pt[1]) * 0.36, by + float(pt[0])))
		sh_poly.append(Vector2(cx + float(pt[1]), by + float(pt[0])))
	draw_colored_polygon(poly, fill)
	draw_colored_polygon(sh_poly, shade)
	draw_colored_polygon(hi_poly, hi)
	draw_polyline(poly, rim, 1.25, true)
	for ri in ring_rows:
		var pt: Array = prof[int(ri)]
		draw_line(Vector2(cx - float(pt[1]) + 0.8, by + float(pt[0])), Vector2(cx + float(pt[1]) - 0.8, by + float(pt[0])), rim, 1.0)


func _draw_staunton(center: Vector2, p: int) -> void:
	var is_w := p > 0
	var fill := Color(0.89, 0.72, 0.51) if is_w else Color(0.13, 0.12, 0.14)
	var shade := Color(0.68, 0.45, 0.24, 0.62) if is_w else Color(0.03, 0.03, 0.04, 0.70)
	var hi := Color(1.0, 0.95, 0.85, 0.56) if is_w else Color(0.56, 0.55, 0.62, 0.48)
	var rim := Color(0.32, 0.19, 0.09) if is_w else Color(0.42, 0.40, 0.46)
	var kind := absi(p)
	var cx := center.x
	var by := center.y + 19.0
	var base_w: float = float([0.0, 11.2, 12.8, 12.2, 12.6, 13.4, 14.0][kind])
	# Soft shadow + classic green felt bottom pad
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx - base_w, by + 0.8), Vector2(cx + base_w + 2.5, by + 0.8),
		Vector2(cx + base_w + 1.0, by + 2.8), Vector2(cx - base_w + 2.0, by + 2.8)
	]), Color(0, 0, 0, 0.28))
	draw_line(Vector2(cx - base_w * 0.92, by + 0.5), Vector2(cx + base_w * 0.92, by + 0.5), Color(0.11, 0.36, 0.16), 2.0)

	match kind:
		1: # Pawn
			var prof := [[0.0, 11.2], [-2.2, 11.6], [-3.4, 10.2], [-5.2, 10.6], [-6.6, 7.6], [-9.5, 4.4], [-14.0, 3.6], [-15.2, 6.2], [-16.6, 5.2], [-17.6, 3.4]]
			_draw_lathe(cx, by, prof, fill, shade, hi, rim, [2, 7, 9])
			var hc := Vector2(cx, by - 21.8)
			draw_circle(hc, 6.1, fill)
			draw_arc(hc, 4.3, -0.5, 1.3, 10, shade, 2.5)
			draw_circle(hc + Vector2(-2.1, -2.0), 1.9, hi)
			draw_arc(hc, 6.1, 0, TAU, 20, rim, 1.25)
		2: # Knight (sculpted horse head + mane ridges + open muzzle)
			var bprof := [[0.0, 12.8], [-2.3, 13.2], [-3.6, 11.5], [-5.4, 11.9], [-7.0, 8.8], [-8.8, 8.2]]
			_draw_lathe(cx, by, bprof, fill, shade, hi, rim, [2, 4])
			var head := PackedVector2Array([
				Vector2(cx - 7.8, by - 8.6), Vector2(cx - 5.2, by - 13.4), Vector2(cx - 8.0, by - 11.4),
				Vector2(cx - 11.2, by - 11.8), Vector2(cx - 12.6, by - 14.0), Vector2(cx - 10.0, by - 15.8),
				Vector2(cx - 12.2, by - 15.6), Vector2(cx - 13.2, by - 18.0), Vector2(cx - 6.6, by - 25.8),
				Vector2(cx - 2.4, by - 28.4), Vector2(cx - 1.4, by - 31.4), Vector2(cx + 1.0, by - 29.2),
				Vector2(cx + 3.2, by - 31.2), Vector2(cx + 3.6, by - 28.0), Vector2(cx + 7.4, by - 25.6),
				Vector2(cx + 9.8, by - 21.2), Vector2(cx + 10.6, by - 15.5), Vector2(cx + 9.2, by - 11.0),
				Vector2(cx + 8.0, by - 8.6)
			])
			draw_colored_polygon(head, fill)
			var mane := PackedVector2Array([
				Vector2(cx + 3.6, by - 28.0), Vector2(cx + 7.4, by - 25.6), Vector2(cx + 9.8, by - 21.2),
				Vector2(cx + 10.6, by - 15.5), Vector2(cx + 9.2, by - 11.0), Vector2(cx + 8.0, by - 8.6),
				Vector2(cx + 4.4, by - 8.6), Vector2(cx + 5.8, by - 15.5), Vector2(cx + 3.8, by - 22.8)
			])
			draw_colored_polygon(mane, shade)
			draw_line(Vector2(cx - 6.4, by - 24.0), Vector2(cx - 11.2, by - 17.8), hi, 2.0)
			for my in [-23.5, -20.0, -16.2, -12.6]:
				draw_line(Vector2(cx + 5.2, by + my), Vector2(cx + 9.2, by + my + 1.4), rim, 1.1)
			draw_polyline(head, rim, 1.25, true)
			draw_circle(Vector2(cx - 5.2, by - 23.0), 1.4, rim)
		3: # Bishop (tall tapered mitre + diagonal cleft + finial orb)
			var prof := [
				[0.0, 12.2], [-2.3, 12.6], [-3.6, 11.0], [-5.4, 11.4], [-7.0, 7.6],
				[-12.0, 4.6], [-17.2, 3.8], [-18.5, 6.8], [-19.8, 5.4],
				[-21.2, 6.6], [-24.8, 7.4], [-28.8, 5.2], [-31.4, 1.8]
			]
			_draw_lathe(cx, by, prof, fill, shade, hi, rim, [2, 7, 9])
			draw_line(Vector2(cx + 1.2, by - 26.8), Vector2(cx + 5.4, by - 23.4), rim, 1.8)
			var fin := Vector2(cx, by - 32.8)
			draw_circle(fin, 2.1, fill)
			draw_arc(fin, 2.1, 0, TAU, 12, rim, 1.15)
		4: # Rook (stout column + 3 battlement merlons)
			var prof := [
				[0.0, 12.6], [-2.4, 13.0], [-3.8, 11.2], [-5.6, 11.6], [-7.4, 8.2],
				[-15.0, 6.2], [-20.4, 6.2], [-21.8, 8.6], [-23.0, 7.8], [-25.6, 9.2]
			]
			_draw_lathe(cx, by, prof, fill, shade, hi, rim, [2, 7, 8])
			for mx in [-7.6, -2.0, 3.8]:
				var w := 4.0 if absf(mx) < 3.0 else 3.8
				var mr := Rect2(cx + mx, by - 29.4, w, 4.0)
				draw_rect(mr, fill if mx < 2.0 else fill.lerp(shade, 0.35))
				draw_rect(mr, rim, false, 1.15)
		5: # Queen (tall stem + flared scalloped 5-tip coronet + orb)
			var prof := [
				[0.0, 13.4], [-2.5, 13.8], [-4.0, 11.8], [-5.8, 12.2], [-7.8, 8.4],
				[-16.0, 4.8], [-23.8, 4.2], [-25.2, 8.0], [-26.6, 6.0], [-31.4, 9.4]
			]
			_draw_lathe(cx, by, prof, fill, shade, hi, rim, [2, 7, 8])
			var crown := PackedVector2Array([
				Vector2(cx - 9.4, by - 31.2), Vector2(cx - 10.6, by - 34.4), Vector2(cx - 6.8, by - 32.2),
				Vector2(cx - 4.4, by - 35.6), Vector2(cx - 2.0, by - 32.6), Vector2(cx, by - 36.2),
				Vector2(cx + 2.0, by - 32.6), Vector2(cx + 4.4, by - 35.6), Vector2(cx + 6.8, by - 32.2),
				Vector2(cx + 10.6, by - 34.4), Vector2(cx + 9.4, by - 31.2)
			])
			draw_colored_polygon(crown, fill)
			draw_polyline(crown, rim, 1.15, false)
			var qf := Vector2(cx, by - 36.6)
			draw_circle(qf, 2.2, fill)
			draw_arc(qf, 2.2, 0, TAU, 12, rim, 1.1)
		6: # King (tallest royal column + flared bowl + dome + Maltese cross)
			var prof := [
				[0.0, 14.0], [-2.5, 14.4], [-3.9, 12.2], [-5.8, 12.6], [-7.6, 8.8],
				[-16.2, 5.2], [-24.0, 4.6], [-25.4, 8.6], [-26.8, 6.2], [-31.0, 9.4], [-33.0, 4.2]
			]
			_draw_lathe(cx, by, prof, fill, shade, hi, rim, [2, 7, 8, 10])
			var kf := Vector2(cx, by - 34.0)
			draw_circle(kf, 2.0, fill)
			draw_arc(kf, 2.0, 0, TAU, 12, rim, 1.1)
			# Maltese flared cross
			var cross := PackedVector2Array([
				Vector2(cx - 1.5, by - 35.6), Vector2(cx - 2.0, by - 36.8), Vector2(cx - 4.4, by - 36.0),
				Vector2(cx - 4.4, by - 38.6), Vector2(cx - 1.8, by - 37.8), Vector2(cx - 2.2, by - 39.8),
				Vector2(cx + 2.2, by - 39.8), Vector2(cx + 1.8, by - 37.8), Vector2(cx + 4.4, by - 38.6),
				Vector2(cx + 4.4, by - 36.0), Vector2(cx + 2.0, by - 36.8), Vector2(cx + 1.5, by - 35.6)
			])
			draw_colored_polygon(cross, fill)
			draw_polyline(cross, rim, 1.1, true)


func _draw() -> void:
	draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.15, 0.10, 0.07), Color(0.07, 0.04, 0.03))
	# Walnut board cabinet frame with drop shadow & brass inlay
	var frame_r := Rect2(OX - 12, OY - 12, CELL * 8 + 24, CELL * 8 + 24)
	draw_rect(Rect2(frame_r.position + Vector2(5, 6), frame_r.size), Color(0.0, 0.0, 0.0, 0.45))
	draw_bevel_rect(self, frame_r, Color(0.28, 0.16, 0.09), Color(0.78, 0.60, 0.25), 0.24)
	draw_rect(Rect2(OX - 2, OY - 2, CELL * 8 + 4, CELL * 8 + 4), Color(0.14, 0.08, 0.04), false, 2.0)

	var f := ConfigManager.get_ui_font()
	var chk_pos := _find_king(_board, _turn) if _in_check(_board, _turn) else Vector2i(-1, -1)

	for r in range(8):
		draw_shadow_string(self, f, Vector2(OX - 25, OY + r * CELL + 28), str(8 - r), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.88, 0.78, 0.56))
		for c in range(8):
			var sq := Rect2(OX + c * CELL, OY + r * CELL, CELL, CELL)
			var is_light := (r + c) % 2 == 0
			var col := Color(0.89, 0.80, 0.63) if is_light else Color(0.43, 0.26, 0.16)
			if Vector2i(c, r) == _last_from or Vector2i(c, r) == _last_to:
				col = col.lerp(Color(0.92, 0.80, 0.24), 0.40)
			if Vector2i(c, r) == _selected:
				col = Color(0.28, 0.66, 0.40)
			elif Vector2i(c, r) == chk_pos:
				col = Color(0.86, 0.18, 0.18)
			draw_bg_gradient(self, sq, col.lightened(0.05), col.darkened(0.06))
			if Vector2i(c, r) == chk_pos:
				draw_rect(sq.grow(-1.5), Color(1.0, 0.84, 0.28, 0.9), false, 2.2)

			var p := int(_board[r][c])
			if p != 0:
				_draw_staunton(sq.get_center(), p)

	for mv in _legal_for_sel:
		var t: Vector2i = mv["to"]
		var ctr := Vector2(OX + t.x * CELL + CELL * 0.5, OY + t.y * CELL + CELL * 0.5)
		if int(_board[t.y][t.x]) != 0 or bool(mv["ep"]):
			draw_arc(ctr, 19.5, 0, TAU, 24, Color(0.98, 0.26, 0.22, 0.90), 3.2)
			draw_arc(ctr, 16.5, 0, TAU, 24, Color(1.0, 0.82, 0.36, 0.45), 1.4)
		else:
			draw_circle(ctr, 7.5, Color(0.0, 0.0, 0.0, 0.28))
			draw_circle(ctr, 6.2, Color(0.24, 0.88, 0.44, 0.86))

	if _show_cursor and not game_over and (_two_player or _turn == 1):
		var csq := Rect2(OX + _cursor.x * CELL + 2, OY + _cursor.y * CELL + 2, CELL - 4, CELL - 4)
		draw_rect(csq, Color(0.98, 0.88, 0.25) if _turn == 1 else Color(0.38, 0.84, 1.0), false, 2.5)

	for c in range(8):
		draw_shadow_string(self, f, Vector2(OX + c * CELL + 17, OY + CELL * 8 + 20), char(65 + c), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.88, 0.78, 0.56))

	# Right Info Side Panel strictly inside 640x400
	var panel_r := Rect2(432, 24, 188, 352)
	draw_rect(Rect2(panel_r.position + Vector2(3, 4), panel_r.size), Color(0, 0, 0, 0.40))
	draw_bevel_rect(self, panel_r, Color(0.11, 0.08, 0.06), Color(0.76, 0.58, 0.24), 0.16)
	draw_shadow_string(self, f, Vector2(446, 54), ConfigManager.t("mg_chess_hdr", "ШАХИ"), HORIZONTAL_ALIGNMENT_CENTER, 160, 22, Color(0.98, 0.86, 0.42))
	draw_line(Vector2(448, 66), Vector2(604, 66), Color(0.76, 0.58, 0.24, 0.55), 1.2)
	var turn_txt := ""
	if _two_player:
		turn_txt = ConfigManager.t("mg_chess_turn_p1", "Гр.1 (Білі)") if _turn == 1 else ConfigManager.t("mg_chess_turn_p2", "Гр.2 (Чорні)")
	else:
		turn_txt = ConfigManager.t("mg_chess_turn_you", "Ваш хід (Білі)") if _turn == 1 else ConfigManager.t("mg_turn_ai", "Думає ШІ...")
	draw_bevel_rect(self, Rect2(446, 74, 160, 30), Color(0.18, 0.15, 0.10) if _turn == 1 else Color(0.12, 0.13, 0.18), Color(0.92, 0.76, 0.34, 0.6), 0.14)
	draw_shadow_string(self, f, Vector2(446, 94), turn_txt, HORIZONTAL_ALIGNMENT_CENTER, 160, 14, Color(0.96, 0.94, 0.82))
	draw_shadow_string(self, f, Vector2(446, 134), ConfigManager.t("mg_chess_cap_w", "Взяті білими: %d") % _cap_black.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.90, 0.88, 0.82))
	draw_shadow_string(self, f, Vector2(446, 160), ConfigManager.t("mg_chess_cap_b", "Взяті чорними: %d") % _cap_white.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.84, 0.82, 0.80))
	# Material pips preview for captured pieces
	for wi in range(mini(_cap_black.size(), 10)):
		draw_circle(Vector2(452.0 + float(wi) * 14.0, 145.0), 4.2, Color(0.16, 0.16, 0.20))
		draw_arc(Vector2(452.0 + float(wi) * 14.0, 145.0), 4.2, 0, TAU, 10, Color(0.65, 0.65, 0.72), 1.0)
	for bi in range(mini(_cap_white.size(), 10)):
		draw_circle(Vector2(452.0 + float(bi) * 14.0, 171.0), 4.2, Color(0.90, 0.78, 0.56))
		draw_arc(Vector2(452.0 + float(bi) * 14.0, 171.0), 4.2, 0, TAU, 10, Color(0.40, 0.26, 0.14), 1.0)
	draw_mode_btn(self, BTN_MODE, _two_player)
	draw_ui_btn(self, BTN_UNDO, ConfigManager.t("mg_undo_z", "Назад [Z]"), not _undo_stack.is_empty() and (_two_player or _turn == 1) and not game_over, Color(0.32, 0.68, 0.92))
	draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.26)

	if game_over:
		draw_game_over_banner(ConfigManager.t("mg_banner_restart", "%s — [R] Restart") % _banner)
