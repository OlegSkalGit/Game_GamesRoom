extends MinigameBase

const RANKS := ["", "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const CARD_SZ := Vector2(62.0, 88.0)

var _stock: Array[Dictionary] = []
var _waste: Array[Dictionary] = []
var _foundations: Array = [[], [], [], []]
var _tableau: Array = [[], [], [], [], [], [], []]
var _sel_kind: String = "" # "waste", "tab", "found"
var _sel_idx: int = -1
var _sel_card_i: int = -1
var _won: bool = false
var _undo_stack: Array = []
const BTN_UNDO := Rect2(544.0, 352.0, 82.0, 30.0)


func get_game_title() -> String:
	return ConfigManager.t("g_solitaire", "Косинка")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_solitaire", "ЛКМ — перенос карт (вкл. з бази) | ПКМ / Пробіл — авто-збір | Z — назад | R — роздати")


func reset_game() -> void:
	_won = false
	_sel_kind = ""
	_undo_stack.clear()
	_stock.clear(); _waste.clear()
	_foundations = [[], [], [], []]
	_tableau = [[], [], [], [], [], [], []]

	var deck: Array[Dictionary] = []
	for s in range(4):
		for r in range(1, 14):
			deck.append({"suit": s, "rank": r, "up": false})
	deck.shuffle()

	for col in range(7):
		for row in range(col + 1):
			var c: Dictionary = deck.pop_back()
			c["up"] = (row == col)
			(_tableau[col] as Array).append(c)
	_stock = deck
	super.reset_game()
	status_changed.emit(ConfigManager.t("mg_sol_start", "Розкладіть масті від Туза до Короля"))


func _is_red(suit: int) -> bool:
	return suit == 1 or suit == 2


func _can_stack_tab(card: Dictionary, col: int) -> bool:
	var pile: Array = _tableau[col]
	if pile.is_empty():
		return int(card["rank"]) == 13
	var top: Dictionary = pile[pile.size() - 1]
	return bool(top["up"]) and _is_red(int(card["suit"])) != _is_red(int(top["suit"])) and int(card["rank"]) == int(top["rank"]) - 1


func _can_place_foundation(card: Dictionary, fi: int) -> bool:
	var pile: Array = _foundations[fi]
	if pile.is_empty():
		return int(card["rank"]) == 1
	var top: Dictionary = pile[pile.size() - 1]
	return int(card["suit"]) == int(top["suit"]) and int(card["rank"]) == int(top["rank"]) + 1


func _flip_exposed_tops() -> void:
	for col in range(7):
		var pile: Array = _tableau[col]
		if not pile.is_empty() and not bool(pile[pile.size() - 1]["up"]):
			pile[pile.size() - 1]["up"] = true
			add_score(15)


func _check_win() -> void:
	var total := 0
	for fi in range(4):
		total += (_foundations[fi] as Array).size()
	if total == 52:
		_won = true
		game_over = true
		add_score(500)
		AudioSfx.play_fanfare()
		status_changed.emit(ConfigManager.t("mg_sol_win", "ПАСЬЯНС ЗІБРАНО!"))
	else:
		status_changed.emit(ConfigManager.t("mg_sol_hud", "На базі: %d / 52  |  Колода: %d") % [total, _stock.size()])


func _push_undo() -> void:
	_undo_stack.append({
		"stock": _stock.duplicate(true), "waste": _waste.duplicate(true),
		"found": _foundations.duplicate(true), "tab": _tableau.duplicate(true)
	})
	if _undo_stack.size() > 25:
		_undo_stack.pop_front()


func _do_undo() -> void:
	if _undo_stack.is_empty() or _won:
		return
	var st: Dictionary = _undo_stack.pop_back()
	_stock.assign(st["stock"])
	_waste.assign(st["waste"])
	_foundations = st["found"]
	_tableau = st["tab"]
	_sel_kind = ""
	AudioSfx.play_ui_click()
	queue_redraw()


func _try_auto_foundation_from(kind: String, col: int, record_undo: bool = true) -> bool:
	var card: Dictionary = {}
	if kind == "waste" and not _waste.is_empty():
		card = _waste[_waste.size() - 1]
	elif kind == "tab" and not (_tableau[col] as Array).is_empty():
		var pile: Array = _tableau[col]
		card = pile[pile.size() - 1]
	else:
		return false
	for fi in range(4):
		if _can_place_foundation(card, fi):
			if record_undo:
				_push_undo()
			if kind == "waste":
				(_foundations[fi] as Array).append(_waste.pop_back())
			else:
				(_foundations[fi] as Array).append((_tableau[col] as Array).pop_back())
				_flip_exposed_tops()
			add_score(50)
			AudioSfx.play_puzzle_snap()
			_sel_kind = ""
			_check_win()
			queue_redraw()
			return true
	return false


func _auto_any_step() -> void:
	if _try_auto_foundation_from("waste", 0):
		return
	for col in range(7):
		if _try_auto_foundation_from("tab", col):
			return
	_push_undo()
	_draw_stock()


func _draw_stock() -> void:
	_sel_kind = ""
	if not _stock.is_empty():
		var c: Dictionary = _stock.pop_back()
		c["up"] = true
		_waste.append(c)
		AudioSfx.play_card_flip()
	elif not _waste.is_empty():
		while not _waste.is_empty():
			var c2: Dictionary = _waste.pop_back()
			c2["up"] = false
			_stock.append(c2)
		AudioSfx.play_switch()
	_check_win()
	queue_redraw()


func _tab_card_pos(col: int, row: int) -> Vector2:
	var n: int = (_tableau[col] as Array).size() if col >= 0 and col < _tableau.size() else 1
	var step_y := minf(20.0, 178.0 / float(maxi(n - 1, 1)))
	return Vector2(46.0 + float(col) * 80.0, 134.0 + float(row) * step_y)


func on_mouse_click(pos: Vector2) -> void:
	if _won:
		return
	if BTN_UNDO.has_point(pos):
		_do_undo(); return
	# 1. Stock click
	if Rect2(Vector2(46, 20), CARD_SZ).has_point(pos):
		_push_undo(); _draw_stock(); return

	# 2. Waste click
	if Rect2(Vector2(126, 20), CARD_SZ).has_point(pos) and not _waste.is_empty():
		if _sel_kind == "waste":
			_push_undo()
			if not _try_auto_foundation_from("waste", 0, false):
				_undo_stack.pop_back()
				_sel_kind = ""
		else:
			_sel_kind = "waste"
			AudioSfx.play_ui_click()
		queue_redraw(); return

	# 3. Foundation click (place onto foundation OR select top foundation card to move down!)
	for fi in range(4):
		var fr := Rect2(Vector2(286.0 + float(fi) * 80.0, 20.0), CARD_SZ)
		if fr.has_point(pos):
			if _sel_kind != "":
				_push_undo()
				var moved := false
				if _sel_kind == "waste" and not _waste.is_empty() and _can_place_foundation(_waste[_waste.size() - 1], fi):
					(_foundations[fi] as Array).append(_waste.pop_back()); add_score(50); AudioSfx.play_puzzle_snap(); moved = true
				elif _sel_kind == "tab":
					var tp: Array = _tableau[_sel_idx]
					if _sel_card_i == tp.size() - 1 and _can_place_foundation(tp[_sel_card_i], fi):
						(_foundations[fi] as Array).append(tp.pop_back()); _flip_exposed_tops(); add_score(50); AudioSfx.play_puzzle_snap(); moved = true
				if not moved: _undo_stack.pop_back()
				_sel_kind = ""; _check_win(); queue_redraw(); return
			elif not (_foundations[fi] as Array).is_empty():
				_sel_kind = "found"; _sel_idx = fi; AudioSfx.play_ui_click(); queue_redraw(); return

	# 4. Tableau click (from top card downward!)
	for col in range(7):
		var pile: Array = _tableau[col]
		if pile.is_empty():
			var empty_r := Rect2(_tab_card_pos(col, 0), CARD_SZ)
			if empty_r.has_point(pos) and _sel_kind != "":
				_move_selection_to_tab(col)
				return
			continue
		for row in range(pile.size() - 1, -1, -1):
			var cr := Rect2(_tab_card_pos(col, row), Vector2(CARD_SZ.x, CARD_SZ.y if row == pile.size() - 1 else 20.0))
			if cr.has_point(pos):
				if _sel_kind != "" and (_sel_kind != "tab" or _sel_idx != col):
					if _move_selection_to_tab(col):
						return
				if bool(pile[row]["up"]):
					if _sel_kind == "tab" and _sel_idx == col and _sel_card_i == row and row == pile.size() - 1:
						_try_auto_foundation_from("tab", col)
					else:
						_sel_kind = "tab"; _sel_idx = col; _sel_card_i = row
						AudioSfx.play_ui_click()
						queue_redraw()
				return


func _move_selection_to_tab(dst_col: int) -> bool:
	if _sel_kind == "waste" and not _waste.is_empty():
		var c: Dictionary = _waste[_waste.size() - 1]
		if _can_stack_tab(c, dst_col):
			_push_undo()
			(_tableau[dst_col] as Array).append(_waste.pop_back())
			_sel_kind = ""; add_score(20); AudioSfx.play_card_flip(); _check_win(); queue_redraw()
			return true
	elif _sel_kind == "found" and _sel_idx >= 0 and _sel_idx < 4:
		var fp: Array = _foundations[_sel_idx]
		if not fp.is_empty() and _can_stack_tab(fp[fp.size() - 1], dst_col):
			_push_undo()
			(_tableau[dst_col] as Array).append(fp.pop_back())
			_sel_kind = ""; AudioSfx.play_card_flip(); queue_redraw()
			return true
	elif _sel_kind == "tab":
		var src: Array = _tableau[_sel_idx]
		if _sel_card_i >= 0 and _sel_card_i < src.size() and _can_stack_tab(src[_sel_card_i], dst_col):
			_push_undo()
			while _sel_card_i < src.size():
				(_tableau[dst_col] as Array).append(src.pop_at(_sel_card_i))
			_flip_exposed_tops()
			_sel_kind = ""; add_score(25); AudioSfx.play_card_flip(); _check_win(); queue_redraw()
			return true
	return false


func on_right_click(pos: Vector2) -> void:
	if Rect2(Vector2(126, 20), CARD_SZ).has_point(pos):
		_try_auto_foundation_from("waste", 0); return
	for col in range(7):
		var pile: Array = _tableau[col]
		if not pile.is_empty() and Rect2(_tab_card_pos(col, pile.size() - 1), CARD_SZ).has_point(pos):
			_try_auto_foundation_from("tab", col); return


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_Z:
		_do_undo(); return
	if is_action_key(phys_key):
		_auto_any_step()


func _draw() -> void:
	MinigameBase.draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.06, 0.28, 0.16), Color(0.03, 0.13, 0.08))
	draw_rect(Rect2(14, 10, 612, 380), Color(0.84, 0.68, 0.28, 0.62), false, 2.0)

	# Stock & Waste
	if _stock.is_empty():
		MinigameBase.draw_bevel_rect(self, Rect2(Vector2(46, 20), CARD_SZ), Color(0.04, 0.16, 0.10), Color(0.65, 0.72, 0.68, 0.55), 0.16)
	else:
		draw_playing_card(self, Vector2(46, 20), CARD_SZ, "", 0, false)
	if not _waste.is_empty():
		var w: Dictionary = _waste[_waste.size() - 1]
		draw_playing_card(self, Vector2(126, 20), CARD_SZ, RANKS[int(w["rank"])], int(w["suit"]), true, _sel_kind == "waste")

	# Foundations
	for fi in range(4):
		var fp := Vector2(286.0 + float(fi) * 80.0, 20.0)
		var pile: Array = _foundations[fi]
		if pile.is_empty():
			MinigameBase.draw_bevel_rect(self, Rect2(fp, CARD_SZ), Color(0.04, 0.18, 0.11), Color(0.84, 0.68, 0.28, 0.65), 0.16)
			draw_suit_pip(self, fp + CARD_SZ * 0.5, fi, 12.0, Color(0.84, 0.68, 0.28, 0.35))
		else:
			var top: Dictionary = pile[pile.size() - 1]
			draw_playing_card(self, fp, CARD_SZ, RANKS[int(top["rank"])], int(top["suit"]), true, _sel_kind == "found" and _sel_idx == fi)

	draw_ui_btn(self, BTN_UNDO, ConfigManager.t("mg_undo_z", "Назад [Z]"), not _undo_stack.is_empty() and not _won, Color(0.32, 0.70, 0.94))

	# Tableau
	for col in range(7):
		var pile: Array = _tableau[col]
		if pile.is_empty():
			draw_rect(Rect2(_tab_card_pos(col, 0), CARD_SZ), Color(0.04, 0.17, 0.10), false, 1.4)
			continue
		for row in range(pile.size()):
			var c: Dictionary = pile[row]
			var hi := (_sel_kind == "tab" and _sel_idx == col and row >= _sel_card_i)
			draw_playing_card(self, _tab_card_pos(col, row), CARD_SZ, RANKS[int(c["rank"])], int(c["suit"]), bool(c["up"]), hi)

	MinigameBase.draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.24)
	if _won:
		draw_game_over_banner(ConfigManager.t("mg_banner_win", "VICTORY! — [R] Play again"))
