extends MinigameBase

# Full 8x8 Chess vs Alpha-Beta AI (White = Player +1..+6, Black = AI -1..-6)
# 1=Pawn, 2=Knight, 3=Bishop, 4=Rook, 5=Queen, 6=King
const CELL := 44.0
const OX := 52.0
const OY := 24.0
const PIECE_VALS := [0, 100, 320, 335, 500, 900, 20000]
const DIFF_KEYS := ["mg_c4_tier_1", "mg_c4_tier_2", "mg_c4_tier_3"]
const DIFF_DEFAULTS := ["Новачок", "Стратег", "Гросмейстер"]
const DIFF_DEPTHS := [2, 3, 4]
const DIFF_QUIESCE := [0, 3, 4]
const DIFF_NOISE := [42, 6, 0]
const DIFF_BUDGET_MS := [60, 180, 480]

# Piece-Square Tables (White's perspective, index = row*8+col, Black mirrors via sq ^ 56)
const PST_PAWN := [
	 0,  0,  0,  0,  0,  0,  0,  0,
	50, 50, 50, 50, 50, 50, 50, 50,
	10, 10, 20, 32, 32, 20, 10, 10,
	 5,  5, 12, 28, 28, 12,  5,  5,
	 0,  0,  4, 24, 24,  4,  0,  0,
	 5, -4, -8,  0,  0, -8, -4,  5,
	 5, 10, 10,-20,-20, 10, 10,  5,
	 0,  0,  0,  0,  0,  0,  0,  0
]
const PST_KNIGHT := [
	-50,-40,-30,-30,-30,-30,-40,-50,
	-40,-20,  0,  0,  0,  0,-20,-40,
	-30,  0, 12, 16, 16, 12,  0,-30,
	-30,  5, 16, 22, 22, 16,  5,-30,
	-30,  0, 16, 22, 22, 16,  0,-30,
	-30,  5, 12, 16, 16, 12,  5,-30,
	-40,-20,  0,  5,  5,  0,-20,-40,
	-50,-40,-30,-30,-30,-30,-40,-50
]
const PST_BISHOP := [
	-20,-10,-10,-10,-10,-10,-10,-20,
	-10,  0,  0,  0,  0,  0,  0,-10,
	-10,  0,  6, 12, 12,  6,  0,-10,
	-10,  6,  8, 12, 12,  8,  6,-10,
	-10,  0, 12, 12, 12, 12,  0,-10,
	-10, 10, 10, 10, 10, 10, 10,-10,
	-10,  6,  0,  0,  0,  0,  6,-10,
	-20,-10,-10,-10,-10,-10,-10,-20
]
const PST_ROOK := [
	 0,  0,  2,  6,  6,  2,  0,  0,
	 8, 14, 14, 14, 14, 14, 14,  8,
	-5,  0,  0,  0,  0,  0,  0, -5,
	-5,  0,  0,  0,  0,  0,  0, -5,
	-5,  0,  0,  0,  0,  0,  0, -5,
	-5,  0,  0,  0,  0,  0,  0, -5,
	-5,  0,  0,  0,  0,  0,  0, -5,
	 0,  0,  2,  8,  8,  2,  0,  0
]
const PST_QUEEN := [
	-20,-10,-10, -5, -5,-10,-10,-20,
	-10,  0,  0,  0,  0,  0,  0,-10,
	-10,  0,  5,  5,  5,  5,  0,-10,
	 -5,  0,  5,  5,  5,  5,  0, -5,
	  0,  0,  5,  5,  5,  5,  0, -5,
	-10,  5,  5,  5,  5,  5,  0,-10,
	-10,  0,  5,  0,  0,  0,  0,-10,
	-20,-10,-10, -5, -5,-10,-10,-20
]
const PST_KING_MG := [
	-30,-40,-40,-50,-50,-40,-40,-30,
	-30,-40,-40,-50,-50,-40,-40,-30,
	-30,-40,-40,-50,-50,-40,-40,-30,
	-30,-40,-40,-50,-50,-40,-40,-30,
	-20,-30,-30,-40,-40,-30,-30,-20,
	-10,-20,-20,-20,-20,-20,-20,-10,
	 20, 20,  0,  0,  0,  0, 20, 20,
	 20, 32, 12,  0,  0, 12, 32, 20
]
const PST_KING_EG := [
	-50,-30,-30,-30,-30,-30,-30,-50,
	-30,-10,  0,  0,  0,  0,-10,-30,
	-30, -5, 16, 22, 22, 16, -5,-30,
	-30, -5, 22, 30, 30, 22, -5,-30,
	-30, -5, 22, 30, 30, 22, -5,-30,
	-30, -5, 16, 22, 22, 16, -5,-30,
	-30,-18, -5,  0,  0, -5,-18,-30,
	-50,-30,-30,-30,-30,-30,-30,-50
]

var _two_player: bool = false
var _diff_idx: int = 1 # 0=Novice, 1=Strategist, 2=Grandmaster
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
var _ai_deadline_ms: int = 0
var _ai_aborted: bool = false
var _ai_nodes: int = 0
var _cap_white: Array[int] = []
var _cap_black: Array[int] = []
var _halfmove_clock: int = 0
var _banner: String = ""
var _undo_stack: Array = []
var _pos_hashes: Array[int] = []
var _fb: PackedInt32Array = PackedInt32Array()
var _f_wk: int = 60
var _f_bk: int = 4
var _f_ep: int = -1
var _f_cas: int = 15
const BTN_UNDO := Rect2(446, 304, 160, 32)


func supports_difficulty() -> bool:
	return not _two_player


func get_difficulty_label() -> String:
	return ConfigManager.t(DIFF_KEYS[_diff_idx], DIFF_DEFAULTS[_diff_idx])


func cycle_difficulty() -> void:
	if not _two_player:
		_diff_idx = posmod(_diff_idx + 1, 3)
		difficulty_changed.emit()
		AudioSfx.play_ui_click()
		queue_redraw()


func _on_state_restored() -> void:
	_diff_idx = clampi(_diff_idx, 0, 2)
	difficulty_changed.emit()
	queue_redraw()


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
	_pos_hashes.clear()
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
	_pos_hashes.append(hash(_board))
	if _pos_hashes.size() > 16: _pos_hashes.pop_front()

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


func _sync_fast_board() -> void:
	_fb.resize(64)
	_f_wk = -1; _f_bk = -1
	for r in range(8):
		for c in range(8):
			var v := int(_board[r][c])
			var sq := r * 8 + c
			_fb[sq] = v
			if v == 6: _f_wk = sq
			elif v == -6: _f_bk = sq
	_f_ep = (_en_passant.y * 8 + _en_passant.x) if _en_passant.x >= 0 else -1
	_f_cas = (1 if _castle_wk else 0) | (2 if _castle_wq else 0) | (4 if _castle_bk else 0) | (8 if _castle_bq else 0)


func _f_attacked(sq: int, by_side: int) -> bool:
	var r := sq >> 3; var c := sq & 7
	var pr := r + (1 if by_side == 1 else -1)
	if pr >= 0 and pr < 8:
		if c > 0 and _fb[pr * 8 + c - 1] == by_side: return true
		if c < 7 and _fb[pr * 8 + c + 1] == by_side: return true
	var kn := by_side * 2
	for off in [-17, -15, -10, -6, 6, 10, 15, 17]:
		var ns: int = sq + int(off)
		if ns >= 0 and ns < 64 and absi((ns & 7) - c) <= 2 and absi((ns >> 3) - r) <= 2:
			if _fb[ns] == kn: return true
	var bi := by_side * 3; var rk := by_side * 4; var qn := by_side * 5
	for d in [Vector2i(1,1), Vector2i(1,-1), Vector2i(-1,1), Vector2i(-1,-1)]:
		var nr: int = r + d.y; var nc: int = c + d.x
		while nr >= 0 and nr < 8 and nc >= 0 and nc < 8:
			var t := _fb[nr * 8 + nc]
			if t != 0:
				if t == bi or t == qn: return true
				break
			nr += d.y; nc += d.x
	for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
		var nr: int = r + d.y; var nc: int = c + d.x
		while nr >= 0 and nr < 8 and nc >= 0 and nc < 8:
			var t := _fb[nr * 8 + nc]
			if t != 0:
				if t == rk or t == qn: return true
				break
			nr += d.y; nc += d.x
	var kg := by_side * 6
	for dr in [-1, 0, 1]:
		for dc in [-1, 0, 1]:
			if dr == 0 and dc == 0: continue
			var nr: int = r + dr; var nc: int = c + dc
			if nr >= 0 and nr < 8 and nc >= 0 and nc < 8 and _fb[nr * 8 + nc] == kg:
				return true
	return false


func _f_in_check(side: int) -> bool:
	var k := _f_wk if side == 1 else _f_bk
	if k < 0: return true
	return _f_attacked(k, -side)


func _f_gen_pseudo(side: int, caps_only: bool) -> PackedInt32Array:
	var out := PackedInt32Array()
	var promo_r := 0 if side == 1 else 7
	var p_dir := -1 if side == 1 else 1
	var p_start := 6 if side == 1 else 1
	for sq in range(64):
		var p := _fb[sq]
		if p == 0 or (p > 0) != (side > 0): continue
		var r := sq >> 3; var c := sq & 7
		var kind := absi(p)
		match kind:
			1:
				var nr := r + p_dir
				if nr >= 0 and nr < 8:
					var fwd := nr * 8 + c
					if _fb[fwd] == 0:
						if nr == promo_r:
							out.append(sq | (fwd << 6) | (4 << 12))
						elif not caps_only:
							out.append(sq | (fwd << 6))
							if r == p_start and _fb[(nr + p_dir) * 8 + c] == 0:
								out.append(sq | (((nr + p_dir) * 8 + c) << 6))
					for dc in [-1, 1]:
						var nc: int = c + int(dc)
						if nc >= 0 and nc < 8:
							var to := nr * 8 + nc
							var t := _fb[to]
							if t != 0 and (t > 0) != (side > 0):
								out.append(sq | (to << 6) | ((4 if nr == promo_r else 0) << 12))
							elif to == _f_ep:
								out.append(sq | (to << 6) | (1 << 12))
			2:
				for off in [-17, -15, -10, -6, 6, 10, 15, 17]:
					var to: int = sq + int(off)
					if to >= 0 and to < 64 and absi((to & 7) - c) <= 2 and absi((to >> 3) - r) <= 2:
						var t := _fb[to]
						if t == 0:
							if not caps_only: out.append(sq | (to << 6))
						elif (t > 0) != (side > 0):
							out.append(sq | (to << 6))
			3, 4, 5:
				var dirs := []
				if kind != 4: dirs.append_array([Vector2i(1,1), Vector2i(1,-1), Vector2i(-1,1), Vector2i(-1,-1)])
				if kind != 3: dirs.append_array([Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)])
				for d in dirs:
					var nr: int = r + d.y; var nc: int = c + d.x
					while nr >= 0 and nr < 8 and nc >= 0 and nc < 8:
						var to := nr * 8 + nc
						var t := _fb[to]
						if t == 0:
							if not caps_only: out.append(sq | (to << 6))
						else:
							if (t > 0) != (side > 0): out.append(sq | (to << 6))
							break
						nr += d.y; nc += d.x
			6:
				for dr in [-1, 0, 1]:
					for dc in [-1, 0, 1]:
						if dr == 0 and dc == 0: continue
						var nr: int = r + dr; var nc: int = c + dc
						if nr >= 0 and nr < 8 and nc >= 0 and nc < 8:
							var to := nr * 8 + nc
							var t := _fb[to]
							if t == 0:
								if not caps_only: out.append(sq | (to << 6))
							elif (t > 0) != (side > 0):
								out.append(sq | (to << 6))
				if not caps_only:
					if side == 1 and sq == 60:
						if (_f_cas & 1) != 0 and _fb[61] == 0 and _fb[62] == 0 and _fb[63] == 4:
							if not _f_attacked(60, -1) and not _f_attacked(61, -1) and not _f_attacked(62, -1):
								out.append(60 | (62 << 6) | (2 << 12))
						if (_f_cas & 2) != 0 and _fb[59] == 0 and _fb[58] == 0 and _fb[57] == 0 and _fb[56] == 4:
							if not _f_attacked(60, -1) and not _f_attacked(59, -1) and not _f_attacked(58, -1):
								out.append(60 | (58 << 6) | (3 << 12))
					elif side == -1 and sq == 4:
						if (_f_cas & 4) != 0 and _fb[5] == 0 and _fb[6] == 0 and _fb[7] == -4:
							if not _f_attacked(4, 1) and not _f_attacked(5, 1) and not _f_attacked(6, 1):
								out.append(4 | (6 << 6) | (2 << 12))
						if (_f_cas & 8) != 0 and _fb[3] == 0 and _fb[2] == 0 and _fb[1] == 0 and _fb[0] == -4:
							if not _f_attacked(4, 1) and not _f_attacked(3, 1) and not _f_attacked(2, 1):
								out.append(4 | (2 << 6) | (3 << 12))
	return out


func _f_make(mv: int) -> Array:
	var f := mv & 63
	var t := (mv >> 6) & 63
	var fl := (mv >> 12) & 7
	var mover := _fb[f]
	var cap := _fb[t]
	var prev := [f, t, fl, mover, cap, _f_ep, _f_cas, _f_wk, _f_bk]
	_fb[f] = 0
	if fl == 1:
		var ep_c_sq := (f & 56) | (t & 7)
		prev[4] = _fb[ep_c_sq]
		_fb[ep_c_sq] = 0
	_fb[t] = (5 if mover > 0 else -5) if fl == 4 else mover
	if fl == 2:
		var rr := t & 56
		_fb[rr + 5] = _fb[rr + 7]; _fb[rr + 7] = 0
	elif fl == 3:
		var rr := t & 56
		_fb[rr + 3] = _fb[rr]; _fb[rr] = 0
	if mover == 6: _f_wk = t; _f_cas &= ~3
	elif mover == -6: _f_bk = t; _f_cas &= ~12
	if f == 63 or t == 63: _f_cas &= ~1
	if f == 56 or t == 56: _f_cas &= ~2
	if f == 7 or t == 7: _f_cas &= ~4
	if f == 0 or t == 0: _f_cas &= ~8
	_f_ep = -1
	if absi(mover) == 1 and absi((t >> 3) - (f >> 3)) == 2:
		_f_ep = ((f >> 3) + (t >> 3)) / 2 * 8 + (f & 7)
	return prev


func _f_unmake(prev: Array) -> void:
	var f: int = prev[0]; var t: int = prev[1]; var fl: int = prev[2]
	var mover: int = prev[3]; var cap: int = prev[4]
	_f_ep = prev[5]; _f_cas = prev[6]; _f_wk = prev[7]; _f_bk = prev[8]
	_fb[f] = mover
	if fl == 1:
		_fb[t] = 0
		_fb[(f & 56) | (t & 7)] = cap
	else:
		_fb[t] = cap
	if fl == 2:
		var rr := t & 56
		_fb[rr + 7] = _fb[rr + 5]; _fb[rr + 5] = 0
	elif fl == 3:
		var rr := t & 56
		_fb[rr] = _fb[rr + 3]; _fb[rr + 3] = 0


func _f_eval(side: int) -> int:
	var mg := 0; var eg := 0; var phase := 0
	var wb_cnt := 0; var bb_cnt := 0
	var w_files := [0, 0, 0, 0, 0, 0, 0, 0]
	var b_files := [0, 0, 0, 0, 0, 0, 0, 0]
	var w_min_r := [8, 8, 8, 8, 8, 8, 8, 8]
	var w_max_r := [-1, -1, -1, -1, -1, -1, -1, -1]
	var b_min_r := [8, 8, 8, 8, 8, 8, 8, 8]
	var b_max_r := [-1, -1, -1, -1, -1, -1, -1, -1]
	for sq in range(64):
		var p := _fb[sq]
		if p == 0: continue
		var s := 1 if p > 0 else -1
		var k := absi(p)
		var psq := sq if s == 1 else (sq ^ 56)
		var v: int = PIECE_VALS[k]
		match k:
			1:
				var pv: int = PST_PAWN[psq]
				mg += s * (v + pv); eg += s * (v + pv)
				var f_i := sq & 7; var r_i := sq >> 3
				if s == 1:
					w_files[f_i] += 1
					w_min_r[f_i] = mini(w_min_r[f_i], r_i)
					w_max_r[f_i] = maxi(w_max_r[f_i], r_i)
				else:
					b_files[f_i] += 1
					b_min_r[f_i] = mini(b_min_r[f_i], r_i)
					b_max_r[f_i] = maxi(b_max_r[f_i], r_i)
			2:
				var nv: int = PST_KNIGHT[psq]
				mg += s * (v + nv); eg += s * (v + nv); phase += 1
			3:
				var bv: int = PST_BISHOP[psq]
				mg += s * (v + bv); eg += s * (v + bv); phase += 1
				if s == 1: wb_cnt += 1
				else: bb_cnt += 1
			4:
				var rv: int = PST_ROOK[psq]
				mg += s * (v + rv); eg += s * (v + rv); phase += 2
			5:
				var qv: int = PST_QUEEN[psq]
				mg += s * (v + qv); eg += s * (v + qv); phase += 4
			6:
				mg += s * (v + PST_KING_MG[psq])
				eg += s * (v + PST_KING_EG[psq])
	if wb_cnt >= 2: mg += 32; eg += 36
	if bb_cnt >= 2: mg -= 32; eg -= 36
	var passed_b := [0, 10, 16, 26, 42, 68, 105, 0]
	for f_i in range(8):
		if w_files[f_i] > 1: mg -= 14 * (w_files[f_i] - 1); eg -= 16 * (w_files[f_i] - 1)
		if b_files[f_i] > 1: mg += 14 * (b_files[f_i] - 1); eg += 16 * (b_files[f_i] - 1)
		if int(w_files[f_i]) > 0:
			var iso_w: bool = (f_i == 0 or int(w_files[f_i - 1]) == 0) and (f_i == 7 or int(w_files[f_i + 1]) == 0)
			if iso_w: mg -= 12; eg -= 14
			# White promotes toward row 0: passed iff no Black pawn on same/adjacent file has row < w_min_r[f_i]
			if int(b_min_r[f_i]) >= int(w_min_r[f_i]) and (f_i == 0 or int(b_min_r[f_i - 1]) >= int(w_min_r[f_i])) and (f_i == 7 or int(b_min_r[f_i + 1]) >= int(w_min_r[f_i])):
				var pb_w: int = passed_b[7 - int(w_min_r[f_i])]
				mg += pb_w >> 1; eg += pb_w
		if int(b_files[f_i]) > 0:
			var iso_b: bool = (f_i == 0 or int(b_files[f_i - 1]) == 0) and (f_i == 7 or int(b_files[f_i + 1]) == 0)
			if iso_b: mg += 12; eg += 14
			# Black promotes toward row 7: passed iff no White pawn on same/adjacent file has row > b_max_r[f_i]
			if int(w_max_r[f_i]) <= int(b_max_r[f_i]) and (f_i == 0 or int(w_max_r[f_i - 1]) <= int(b_max_r[f_i])) and (f_i == 7 or int(w_max_r[f_i + 1]) <= int(b_max_r[f_i])):
				var pb_b: int = passed_b[int(b_max_r[f_i])]
				mg -= pb_b >> 1; eg -= pb_b
	# Rook open / semi-open file bonuses
	for sq in range(64):
		var p := _fb[sq]
		if p == 4:
			var fi := sq & 7
			if w_files[fi] == 0: mg += (20 if b_files[fi] == 0 else 10)
		elif p == -4:
			var fi := sq & 7
			if b_files[fi] == 0: mg -= (20 if w_files[fi] == 0 else 10)
	var ph := mini(phase, 24)
	var white_sc := (mg * ph + eg * (24 - ph)) / 24
	return white_sc if side == 1 else -white_sc


func _f_move_score(mv: int, pv_mv: int) -> int:
	if mv == pv_mv: return 100000
	var f := mv & 63; var t := (mv >> 6) & 63; var fl := (mv >> 12) & 7
	var s := 0
	if fl == 4: s += 9000
	elif fl == 1: s += 1100
	elif fl == 2 or fl == 3: s += 120
	var vic := absi(_fb[t])
	if vic > 0:
		var att := absi(_fb[f])
		s += 1000 + vic * 16 - att
	return s


func _f_sort_moves(moves: PackedInt32Array, pv_mv: int) -> PackedInt32Array:
	if moves.size() <= 1:
		return moves
	var arr: Array[int] = []
	arr.resize(moves.size())
	var scores := {}
	for i in range(moves.size()):
		var mv := moves[i]
		arr[i] = mv
		scores[mv] = _f_move_score(mv, pv_mv)
	arr.sort_custom(func(a: int, b: int) -> bool: return int(scores[a]) > int(scores[b]))
	return PackedInt32Array(arr)


func _f_quiesce(side: int, alpha: int, beta: int, q_left: int) -> int:
	_ai_nodes += 1
	if (_ai_nodes & 255) == 0 and Time.get_ticks_msec() >= _ai_deadline_ms:
		_ai_aborted = true
		return 0
	var stand := _f_eval(side)
	if stand >= beta: return beta
	if stand > alpha: alpha = stand
	if q_left <= 0: return alpha
	var caps := _f_sort_moves(_f_gen_pseudo(side, true), -1)
	for mv in caps:
		var prev := _f_make(mv)
		if _f_in_check(side):
			_f_unmake(prev); continue
		var val := -_f_quiesce(-side, -beta, -alpha, q_left - 1)
		_f_unmake(prev)
		if _ai_aborted: return 0
		if val >= beta: return beta
		if val > alpha: alpha = val
	return alpha


func _f_negamax(side: int, depth: int, alpha: int, beta: int, q_max: int, chk_ext: int) -> int:
	_ai_nodes += 1
	if (_ai_nodes & 255) == 0 and Time.get_ticks_msec() >= _ai_deadline_ms:
		_ai_aborted = true
		return 0
	var in_chk := _f_in_check(side)
	if in_chk and chk_ext > 0:
		depth += 1
		chk_ext -= 1
	if depth <= 0:
		return _f_quiesce(side, alpha, beta, q_max) if q_max > 0 else _f_eval(side)
	var moves := _f_sort_moves(_f_gen_pseudo(side, false), -1)
	var legal_cnt := 0
	var best := -999999
	for mv in moves:
		var prev := _f_make(mv)
		if _f_in_check(side):
			_f_unmake(prev); continue
		legal_cnt += 1
		var val := -_f_negamax(-side, depth - 1, -beta, -alpha, q_max, chk_ext)
		_f_unmake(prev)
		if _ai_aborted: return 0
		if val > best: best = val
		if best > alpha: alpha = best
		if alpha >= beta: break
	if legal_cnt == 0:
		return (-19000 - depth) if in_chk else 0
	return best


func _try_opening_book(legal: Array[Dictionary]) -> Dictionary:
	# Compact classic Black repertoire for first 2 moves (verified against legal moves)
	var p_cnt := _cap_white.size() + _cap_black.size()
	if p_cnt > 0 or _halfmove_clock > 4:
		return {}
	var full_moves := 0
	for r in range(8):
		for c in range(8):
			if int(_board[r][c]) != 0: full_moves += 1
	if full_moves < 32:
		return {}
	var cands: Array[Vector4i] = []
	# First Black move: respond soundly to e4, d4, c4, Nf3
	if int(_board[4][4]) == 1 and int(_board[1][4]) == -1 and int(_board[1][2]) == -1 and int(_board[0][1]) == -2:
		cands = [Vector4i(2, 1, 2, 3), Vector4i(4, 1, 4, 3), Vector4i(4, 1, 4, 2), Vector4i(2, 1, 2, 2)]
	elif int(_board[4][3]) == 1 and int(_board[1][3]) == -1 and int(_board[0][6]) == -2:
		cands = [Vector4i(3, 1, 3, 3), Vector4i(6, 0, 5, 2), Vector4i(4, 1, 4, 2)]
	elif int(_board[4][2]) == 1 and int(_board[1][4]) == -1:
		cands = [Vector4i(4, 1, 4, 3), Vector4i(6, 0, 5, 2), Vector4i(2, 1, 2, 3)]
	elif int(_board[5][5]) == 2 and int(_board[1][3]) == -1:
		cands = [Vector4i(3, 1, 3, 3), Vector4i(6, 0, 5, 2)]
	# Second Black move vs 1.e4 e5 2.Nf3 or 1.e4 c5 2.Nf3
	elif int(_board[4][4]) == 1 and int(_board[5][5]) == 2 and int(_board[3][4]) == -1 and int(_board[0][1]) == -2:
		cands = [Vector4i(1, 0, 2, 2)]
	elif int(_board[4][4]) == 1 and int(_board[5][5]) == 2 and int(_board[3][2]) == -1 and int(_board[1][3]) == -1:
		cands = [Vector4i(3, 1, 3, 2), Vector4i(1, 0, 2, 2)]
	if cands.is_empty():
		return {}
	cands.shuffle()
	for cv in cands:
		for mv in legal:
			if (mv["from"] as Vector2i) == Vector2i(cv.x, cv.y) and (mv["to"] as Vector2i) == Vector2i(cv.z, cv.w):
				return mv
	return {}


func _mv_dict_to_fast(mv: Dictionary) -> int:
	var f: Vector2i = mv["from"]; var t: Vector2i = mv["to"]
	var fl := 0
	if bool(mv["ep"]): fl = 1
	elif int(mv["castle"]) == 1: fl = 2
	elif int(mv["castle"]) == 2: fl = 3
	elif int(_board[f.y][f.x]) == -1 and t.y == 7: fl = 4
	return (f.y * 8 + f.x) | ((t.y * 8 + t.x) << 6) | (fl << 12)


func _eval_board(b: Array) -> int:
	var prev_fb := _fb.duplicate()
	var sc := 0
	_fb.resize(64)
	for r in range(8):
		for c in range(8):
			_fb[r * 8 + c] = int(b[r][c])
	sc = _f_eval(1)
	_fb = prev_fb
	return sc


func _pick_ai_move() -> Dictionary:
	var moves := _legal_moves(_board, -1, _en_passant, _castle_wk, _castle_wq, _castle_bk, _castle_bq)
	if moves.is_empty():
		return {}
	if moves.size() == 1:
		return moves[0]
	var tier := clampi(_diff_idx, 0, 2)
	if tier >= 1 and randi_range(0, 99) < 85:
		var book_mv := _try_opening_book(moves)
		if not book_mv.is_empty():
			return book_mv

	_sync_fast_board()
	var non_king_pcs := 0
	for sq in range(64):
		if absi(_fb[sq]) >= 2 and absi(_fb[sq]) <= 5:
			non_king_pcs += 1
	var target_depth: int = DIFF_DEPTHS[tier] + (1 if (tier == 2 and non_king_pcs <= 6) else 0)
	var q_max: int = DIFF_QUIESCE[tier]
	var noise: int = DIFF_NOISE[tier]
	var chk_ext := 1 if tier == 2 else 0
	_ai_deadline_ms = Time.get_ticks_msec() + DIFF_BUDGET_MS[tier]
	_ai_aborted = false
	_ai_nodes = 0

	var root_list: Array[Dictionary] = []
	moves.shuffle()
	for mv in moves:
		var fm := _mv_dict_to_fast(mv)
		root_list.append({"dict": mv, "fm": fm, "s": _f_move_score(fm, -1)})
	root_list.sort_custom(func(a: Dictionary, b2: Dictionary) -> bool: return int(a["s"]) > int(b2["s"]))

	var best_dict: Dictionary = root_list[0]["dict"]
	for cur_d in range(1, target_depth + 1):
		var alpha := -999999
		var iter_best_dict: Dictionary = root_list[0]["dict"]
		var iter_best_val := -999999
		for i in range(root_list.size()):
			var entry: Dictionary = root_list[i]
			var prev := _f_make(int(entry["fm"]))
			var rep_pen := 0
			# Light repetition avoidance on repeated board state
			if tier >= 1 and not _pos_hashes.is_empty():
				var nb_h := hash(_apply_sim(_board, entry["dict"]))
				if _pos_hashes.has(nb_h):
					rep_pen = -28
			var val := -_f_negamax(1, cur_d - 1, -999999, -alpha, q_max, chk_ext) + rep_pen
			_f_unmake(prev)
			if _ai_aborted:
				break
			var rank_val := val + (randi_range(-noise, noise) if (noise > 0 and cur_d == target_depth) else 0)
			entry["s"] = rank_val
			if rank_val > iter_best_val:
				iter_best_val = rank_val
				iter_best_dict = entry["dict"]
			if noise == 0 and val > alpha:
				alpha = val
		if not _ai_aborted:
			best_dict = iter_best_dict
			if iter_best_val >= 18000:
				break
			root_list.sort_custom(func(a: Dictionary, b2: Dictionary) -> bool: return int(a["s"]) > int(b2["s"]))
		else:
			break
	return best_dict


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


func _draw_captured_tray(items: Array[int], tray: Rect2, label_y: float, label_txt: String) -> void:
	var f := ConfigManager.get_ui_font()
	draw_shadow_string(self, f, Vector2(tray.position.x, label_y), label_txt, HORIZONTAL_ALIGNMENT_LEFT, tray.size.x, 13, Color(0.92, 0.88, 0.80))
	draw_bevel_rect(self, tray, Color(0.16, 0.12, 0.09, 0.85), Color(0.56, 0.43, 0.22, 0.65), 0.14)
	if items.is_empty():
		return
	var sorted := items.duplicate()
	sorted.sort_custom(func(a: int, b: int) -> bool: return absi(a) > absi(b))
	var show_n := mini(sorted.size(), 16)
	for i in range(show_n):
		var col := i % 8
		var row := i / 8
		var cx := tray.position.x + 11.0 + float(col) * 19.6
		var cy := tray.position.y + 15.0 + float(row) * 26.0
		draw_set_transform(Vector2(cx, cy), 0.0, Vector2(0.48, 0.48))
		_draw_staunton(Vector2.ZERO, int(sorted[i]))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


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
	_draw_captured_tray(_cap_black, Rect2(446, 134, 160, 58), 126.0, ConfigManager.t("mg_chess_cap_w", "Взяті білими: %d") % _cap_black.size())
	_draw_captured_tray(_cap_white, Rect2(446, 222, 160, 58), 214.0, ConfigManager.t("mg_chess_cap_b", "Взяті чорними: %d") % _cap_white.size())
	draw_ui_btn(self, BTN_UNDO, ConfigManager.t("mg_undo_z", "Назад [Z]"), not _undo_stack.is_empty() and (_two_player or _turn == 1) and not game_over, Color(0.32, 0.68, 0.92))
	draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.26)

	if game_over:
		draw_game_over_banner(ConfigManager.t("mg_banner_restart", "%s — [R] Restart") % _banner)
