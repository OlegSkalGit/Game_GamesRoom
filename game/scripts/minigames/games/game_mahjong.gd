extends MinigameBase

const TOTAL_LEVELS := 16
const BTN_PREV := Rect2(14.0, 10.0, 74.0, 26.0)
const BTN_NEXT := Rect2(552.0, 10.0, 74.0, 26.0)
const BTN_HINT := Rect2(228.0, 366.0, 88.0, 26.0)
const BTN_UNDO := Rect2(326.0, 366.0, 88.0, 26.0)
const BTN_SHUFFLE := Rect2(424.0, 366.0, 96.0, 26.0)

var _lvl: int = 1
var _tiles: Array = [] # {"x": int, "y": int, "z": int, "kind": int, "alive": bool}
var _selected_i: int = -1
var _hint_pair: Array = []
var _undo_stack: Array = []
var _shuffles_left: int = 3
var _solved_lvls: Dictionary = {}
var _won_board: bool = false


func get_game_title() -> String:
	return ConfigManager.t("g_mahjong", "Маджонг Пасьянс")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_mj_hint", "Знайди пари однакових вільних плиток | H — підказка | Z — назад | PgUp/PgDn — розкладка")


func reset_game() -> void:
	_lvl = clampi(_lvl, 1, TOTAL_LEVELS)
	_load_level(_lvl)
	super.reset_game()


func _rect_layer(x0: int, y0: int, cols: int, rows: int, z: int) -> Array:
	var out: Array = []
	for r in range(rows):
		for c in range(cols):
			out.append(Vector3i(x0 + c * 2, y0 + r * 2, z))
	return out


func _layout_spec(lv: int) -> Dictionary:
	var pts: Array = []
	var l_name := ""
	match lv:
		1:
			l_name = "Піраміда"
			pts = _rect_layer(4, 2, 6, 4, 0) + _rect_layer(6, 3, 4, 2, 1) + _rect_layer(8, 3, 2, 2, 2) + [Vector3i(8, 4, 3), Vector3i(10, 4, 3)]
		2:
			l_name = "Дві вежі"
			pts = _rect_layer(0, 0, 3, 6, 0) + _rect_layer(8, 0, 3, 6, 0) + _rect_layer(1, 1, 2, 4, 1) + _rect_layer(9, 1, 2, 4, 1) + [Vector3i(4, 4, 0), Vector3i(6, 4, 0), Vector3i(4, 6, 0), Vector3i(6, 6, 0)]
		3:
			l_name = "Храм"
			pts = _rect_layer(2, 0, 6, 6, 0) + _rect_layer(4, 2, 4, 4, 1) + _rect_layer(6, 4, 2, 2, 2)
		4:
			l_name = "Міст"
			pts = _rect_layer(0, 0, 8, 2, 0) + _rect_layer(0, 6, 8, 2, 0) + _rect_layer(2, 2, 6, 2, 0) + _rect_layer(4, 2, 4, 2, 1) + _rect_layer(6, 2, 2, 2, 2)
		5:
			l_name = "Фортеця"
			pts = _rect_layer(0, 0, 8, 5, 0) + _rect_layer(2, 2, 6, 3, 1) + _rect_layer(4, 3, 4, 1, 2) + _rect_layer(6, 2, 2, 2, 2)
		6:
			l_name = "Корона"
			pts = _rect_layer(0, 4, 9, 4, 0) + [Vector3i(0, 2, 0), Vector3i(4, 2, 0), Vector3i(8, 2, 0), Vector3i(12, 2, 0), Vector3i(16, 2, 0), Vector3i(8, 0, 0)] + _rect_layer(2, 4, 7, 2, 1) + _rect_layer(4, 4, 5, 2, 2)
		7:
			l_name = "Метелик"
			pts = _rect_layer(0, 0, 4, 6, 0) + _rect_layer(10, 0, 4, 6, 0) + _rect_layer(6, 2, 2, 4, 0) + _rect_layer(2, 2, 2, 4, 1) + _rect_layer(10, 2, 2, 4, 1)
		8:
			l_name = "Діамант"
			pts = _rect_layer(2, 2, 8, 4, 0) + [Vector3i(8, 0, 0), Vector3i(10, 0, 0), Vector3i(8, 10, 0), Vector3i(10, 10, 0)] + _rect_layer(4, 3, 6, 2, 1) + _rect_layer(6, 3, 4, 2, 2) + [Vector3i(8, 4, 3), Vector3i(10, 4, 3)]
		9:
			l_name = "Колізей"
			for t: Vector3i in _rect_layer(0, 0, 10, 6, 0):
				if not (t.x >= 6 and t.x <= 10 and t.y >= 4 and t.y <= 6):
					pts.append(t)
			pts += _rect_layer(2, 2, 8, 2, 1) + _rect_layer(4, 2, 4, 2, 2)
		10:
			l_name = "Лотос"
			pts = _rect_layer(2, 0, 8, 6, 0) + _rect_layer(4, 1, 6, 4, 1) + _rect_layer(6, 2, 4, 2, 2) + [Vector3i(0, 4, 0), Vector3i(18, 4, 0)]
		11:
			l_name = "Лабіринт"
			pts = _rect_layer(0, 0, 10, 6, 0) + _rect_layer(0, 2, 4, 2, 1) + _rect_layer(12, 2, 4, 2, 1) + _rect_layer(6, 0, 4, 6, 1)
		12:
			l_name = "Арена"
			pts = _rect_layer(0, 0, 10, 6, 0) + _rect_layer(2, 2, 8, 4, 1) + _rect_layer(4, 2, 6, 2, 2)
		13:
			l_name = "Тріумф"
			pts = _rect_layer(0, 0, 10, 6, 0) + _rect_layer(2, 1, 8, 4, 1) + _rect_layer(4, 2, 6, 2, 2) + [Vector3i(8, 4, 3), Vector3i(10, 4, 3), Vector3i(8, 6, 3), Vector3i(10, 6, 3)]
		14:
			l_name = "Пагода"
			pts = _rect_layer(0, 0, 10, 6, 0) + _rect_layer(2, 1, 8, 4, 1) + _rect_layer(4, 2, 6, 2, 2) + _rect_layer(6, 2, 4, 2, 3)
		15:
			l_name = "Дракон"
			pts = _rect_layer(0, 0, 12, 6, 0) + _rect_layer(2, 2, 10, 4, 1) + _rect_layer(6, 2, 6, 2, 2) + _rect_layer(8, 3, 4, 1, 3)
		_:
			l_name = "Класична Черепаха"
			pts = _rect_layer(2, 0, 11, 7, 0) + [Vector3i(0, 6, 0), Vector3i(24, 6, 0), Vector3i(26, 6, 0), Vector3i(0, 4, 0)] + _rect_layer(6, 1, 6, 5, 1) + _rect_layer(8, 2, 4, 3, 2) + _rect_layer(10, 3, 2, 2, 3)

	var seen := {}
	var uniq: Array = []
	for p: Vector3i in pts:
		if not seen.has(p):
			seen[p] = true
			uniq.append(p)
	if uniq.size() % 2 == 1:
		uniq.pop_back()
	return {"name": ConfigManager.t("mg_mj_lvl_%d" % lv, l_name), "pts": uniq}


func _is_pos_free(idx: int, active_tiles: Array) -> bool:
	var t: Dictionary = active_tiles[idx]
	if not bool(t["alive"]):
		return false
	var tx := int(t["x"]); var ty := int(t["y"]); var tz := int(t["z"])
	var left_blk := false
	var right_blk := false
	for other: Dictionary in active_tiles:
		if not bool(other["alive"]): continue
		var ox := int(other["x"]); var oy := int(other["y"]); var oz := int(other["z"])
		if oz == tz + 1 and abs(ox - tx) < 2 and abs(oy - ty) < 2:
			return false
		if oz == tz and abs(oy - ty) < 2:
			if ox == tx - 2: left_blk = true
			elif ox == tx + 2: right_blk = true
	return not (left_blk and right_blk)


func _load_level(lv: int) -> void:
	_lvl = clampi(lv, 1, TOTAL_LEVELS)
	var spec := _layout_spec(_lvl)
	var pts: Array = spec["pts"]
	var total := pts.size()
	var num_pairs := total / 2

	# Create randomized reverse-peel order guaranteeing 100% solvability!
	var peel_pairs: Array = []
	for _attempt in range(30):
		var tmp: Array = []
		for p: Vector3i in pts:
			tmp.append({"x": p.x, "y": p.y, "z": p.z, "alive": true})
		var seq: Array = []
		var ok := true
		for _step in range(num_pairs):
			var free_idxs: Array = []
			for i in range(tmp.size()):
				if _is_pos_free(i, tmp):
					free_idxs.append(i)
			if free_idxs.size() < 2:
				ok = false; break
			free_idxs.shuffle()
			if _attempt >= 5 or randf() < 0.85:
				free_idxs.sort_custom(func(a, b): return int(tmp[a]["z"]) > int(tmp[b]["z"]))
			var ia := int(free_idxs[0])
			var ib := int(free_idxs[1])
			tmp[ia]["alive"] = false
			tmp[ib]["alive"] = false
			seq.append([ia, ib])
		if ok and seq.size() == num_pairs:
			peel_pairs = seq
			break

	var pair_kinds: Array = []
	for pi in range(num_pairs):
		pair_kinds.append(pi % 28) # 28 crisp recognizable Mahjong symbols
	pair_kinds.shuffle()

	_tiles.clear()
	for p: Vector3i in pts:
		_tiles.append({"x": p.x, "y": p.y, "z": p.z, "kind": 0, "alive": true})
	for pi in range(peel_pairs.size()):
		var pr: Array = peel_pairs[pi]
		_tiles[int(pr[0])]["kind"] = int(pair_kinds[pi])
		_tiles[int(pr[1])]["kind"] = int(pair_kinds[pi])

	# Sort draw order back-to-front by z, y, x
	_tiles.sort_custom(func(a, b):
		if int(a["z"]) != int(b["z"]): return int(a["z"]) < int(b["z"])
		if int(a["y"]) != int(b["y"]): return int(a["y"]) < int(b["y"])
		return int(a["x"]) < int(b["x"])
	)
	_selected_i = -1
	_hint_pair.clear()
	_undo_stack.clear()
	_shuffles_left = 3
	_won_board = false
	game_over = false
	status_changed.emit(ConfigManager.t("mg_mj_start", "Розкладка %d/%d «%s» (%d плиток)") % [_lvl, TOTAL_LEVELS, str(spec["name"]), _tiles.size()])
	queue_redraw()


func _board_metrics() -> Dictionary:
	var min_x := 999; var max_x := -999; var min_y := 999; var max_y := -999
	for t in _tiles:
		min_x = mini(min_x, int(t["x"]))
		max_x = maxi(max_x, int(t["x"]) + 2)
		min_y = mini(min_y, int(t["y"]))
		max_y = maxi(max_y, int(t["y"]) + 2)
	var span_x := maxf(1.0, float(max_x - min_x) * 0.5)
	var span_y := maxf(1.0, float(max_y - min_y) * 0.5)
	var tw := minf(42.0, floorf(570.0 / span_x))
	var th := minf(52.0, floorf(300.0 / span_y))
	tw = minf(tw, th * 0.82)
	th = tw * 1.24
	var total_w := span_x * tw
	var total_h := span_y * th
	var ox := (CANVAS_SIZE.x - total_w) * 0.5
	var oy := 44.0 + (312.0 - total_h) * 0.5
	return {"ox": ox, "oy": oy, "min_x": min_x, "min_y": min_y, "tw": tw, "th": th}


func _tile_rect(t: Dictionary, met: Dictionary) -> Rect2:
	var tw := float(met["tw"]); var th := float(met["th"])
	var px := float(met["ox"]) + float(int(t["x"]) - int(met["min_x"])) * 0.5 * tw - float(int(t["z"])) * 4.5
	var py := float(met["oy"]) + float(int(t["y"]) - int(met["min_y"])) * 0.5 * th - float(int(t["z"])) * 4.5
	return Rect2(px, py, tw - 1.0, th - 1.0)


func _available_pairs() -> Array:
	var by_kind := {}
	for i in range(_tiles.size()):
		if _is_pos_free(i, _tiles):
			var k := int(_tiles[i]["kind"])
			if not by_kind.has(k): by_kind[k] = []
			(by_kind[k] as Array).append(i)
	var pairs: Array = []
	for k in by_kind.keys():
		var arr: Array = by_kind[k]
		if arr.size() >= 2:
			pairs.append([arr[0], arr[1]])
	return pairs


func _alive_count() -> int:
	var c := 0
	for t in _tiles:
		if bool(t["alive"]): c += 1
	return c


func _shuffle_remaining() -> void:
	if _shuffles_left <= 0 or _won_board:
		return
	var kinds: Array = []
	var alive_idxs: Array = []
	for i in range(_tiles.size()):
		if bool(_tiles[i]["alive"]):
			kinds.append(int(_tiles[i]["kind"]))
			alive_idxs.append(i)
	if alive_idxs.size() < 2:
		return
	_shuffles_left -= 1
	# Shuffle until at least 1 valid pair exists
	for _try in range(25):
		kinds.shuffle()
		for k_i in range(alive_idxs.size()):
			_tiles[int(alive_idxs[k_i])]["kind"] = int(kinds[k_i])
		if not _available_pairs().is_empty():
			break
	_selected_i = -1
	_hint_pair.clear()
	AudioSfx.play_card_flip()
	status_changed.emit(ConfigManager.t("mg_mj_shuffled", "Перемішано! Залишилось перемішувань: %d") % _shuffles_left)
	queue_redraw()


func _do_hint() -> void:
	var ap := _available_pairs()
	if ap.is_empty():
		status_changed.emit(ConfigManager.t("mg_mj_no_pairs", "Вільних пар немає — натисніть «Перемішати»!"))
		return
	_hint_pair = ap[0]
	AudioSfx.play_switch()
	queue_redraw()


func _do_undo() -> void:
	if _undo_stack.is_empty() or _won_board:
		return
	var pr: Array = _undo_stack.pop_back()
	_tiles[int(pr[0])]["alive"] = true
	_tiles[int(pr[1])]["alive"] = true
	_selected_i = -1
	_hint_pair.clear()
	AudioSfx.play_ui_click()
	queue_redraw()


func on_mouse_click(pos: Vector2) -> void:
	if BTN_PREV.has_point(pos): _load_level(TOTAL_LEVELS if _lvl <= 1 else _lvl - 1); AudioSfx.play_ui_click(); return
	if BTN_NEXT.has_point(pos): _load_level(1 if _lvl >= TOTAL_LEVELS else _lvl + 1); AudioSfx.play_ui_click(); return
	if BTN_HINT.has_point(pos): _do_hint(); return
	if BTN_UNDO.has_point(pos): _do_undo(); return
	if BTN_SHUFFLE.has_point(pos): _shuffle_remaining(); return
	if _won_board or game_over:
		return

	var met := _board_metrics()
	var clicked := -1
	for i in range(_tiles.size() - 1, -1, -1):
		if not bool(_tiles[i]["alive"]): continue
		if _tile_rect(_tiles[i], met).has_point(pos):
			clicked = i; break
	if clicked < 0:
		return
	if not _is_pos_free(clicked, _tiles):
		AudioSfx.play_hit()
		status_changed.emit(ConfigManager.t("mg_mj_blocked", "Ця плитка заблокована зверху або з обох боків!"))
		return
	if _selected_i == clicked:
		_selected_i = -1
		queue_redraw()
		return
	if _selected_i < 0:
		_selected_i = clicked
		AudioSfx.play_switch()
		queue_redraw()
		return
	if int(_tiles[_selected_i]["kind"]) == int(_tiles[clicked]["kind"]):
		_tiles[_selected_i]["alive"] = false
		_tiles[clicked]["alive"] = false
		_undo_stack.append([_selected_i, clicked])
		_selected_i = -1
		_hint_pair.clear()
		add_score(40)
		AudioSfx.play_puzzle_snap()
		if _alive_count() == 0:
			_won_board = true
			_solved_lvls[_lvl] = true
			add_score(300)
			AudioSfx.play_fanfare()
			status_changed.emit(ConfigManager.t("mg_mj_win", "РОЗКЛАДКУ РОЗІБРАНО! Натисніть «Наст. ▶» або [PgDn]"))
		else:
			var pairs := _available_pairs().size()
			if pairs == 0:
				status_changed.emit(ConfigManager.t("mg_mj_stuck", "Ходи скінчились! Скористайтесь «Перемішати» або [Z]."))
			else:
				status_changed.emit(ConfigManager.t("mg_mj_status", "Залишилось плиток: %d  |  Доступних пар: %d") % [_alive_count(), pairs])
	else:
		_selected_i = clicked
		AudioSfx.play_switch()
	queue_redraw()


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEUP: _load_level(TOTAL_LEVELS if _lvl <= 1 else _lvl - 1)
	elif phys_key == KEY_PAGEDOWN: _load_level(1 if _lvl >= TOTAL_LEVELS else _lvl + 1)
	elif phys_key == KEY_H: _do_hint()
	elif phys_key == KEY_Z: _do_undo()


func _draw_tile_face(rect: Rect2, kind: int, f: Font) -> void:
	var c := rect.get_center()
	var cat := kind % 4
	var num := (kind / 4) + 1 # 1..7
	if cat == 0: # Crimson Diamonds / Dots
		draw_circle(c, rect.size.x * 0.24, Color(0.84, 0.16, 0.18))
		draw_string(f, rect.position + Vector2(0, rect.size.y * 0.62), str(num), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 12, Color.WHITE)
	elif cat == 1: # Emerald Bamboo
		var bar_col := Color(0.10, 0.58, 0.28)
		draw_rect(Rect2(c.x - 3, rect.position.y + 6, 6, rect.size.y - 12), bar_col)
		draw_circle(c, 5.5, Color(0.95, 0.96, 0.92))
		draw_string(f, rect.position + Vector2(2, 13), str(num), HORIZONTAL_ALIGNMENT_LEFT, rect.size.x, 11, bar_col)
	elif cat == 2: # Azure Symbols / Winds
		var sym: String = (["N", "E", "S", "W", "★", "♦", "♣"] as Array[String])[(num - 1) % 7]
		draw_circle(c, rect.size.x * 0.27, Color(0.14, 0.36, 0.78), false, 2.0)
		draw_string(f, rect.position + Vector2(0, rect.size.y * 0.65), sym, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 14, Color(0.12, 0.30, 0.72))
	else: # Royal Gold Dragons / Flowers
		var label: String = (["R", "G", "B", "✦", "❖", "☀", "✿"] as Array[String])[(num - 1) % 7]
		var col := Color(0.76, 0.18, 0.18) if num == 1 else (Color(0.12, 0.56, 0.26) if num == 2 else Color(0.68, 0.44, 0.08))
		draw_string(f, rect.position + Vector2(0, rect.size.y * 0.66), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 15, col)


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	draw_rect(Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.05, 0.14, 0.10))

	var met := _board_metrics()
	for i in range(_tiles.size()):
		var t: Dictionary = _tiles[i]
		if not bool(t["alive"]): continue
		var tr := _tile_rect(t, met)
		var is_free := _is_pos_free(i, _tiles)
		var is_sel := (_selected_i == i)
		var is_hint := _hint_pair.has(i)

		# 3D Tile side extrusion (jade back + ivory face)
		draw_rect(Rect2(tr.position + Vector2(4, 4), tr.size), Color(0.08, 0.36, 0.22))
		var face := Color(0.98, 0.96, 0.88) if is_free else Color(0.72, 0.72, 0.68)
		if is_sel: face = Color(1.0, 0.90, 0.46)
		elif is_hint: face = Color(0.66, 0.98, 0.74)
		draw_rect(tr, face)
		draw_rect(tr, Color(0.98, 0.72, 0.14) if is_sel else Color(0.28, 0.26, 0.22), false, 2.2 if is_sel else 1.2)
		_draw_tile_face(tr, int(t["kind"]), f)

	var spec := _layout_spec(_lvl)
	draw_string(f, Vector2(94, 28), ConfigManager.t("mg_mj_hdr", "Маджонг %d/%d: %s  |  Пройдено: %d/%d") % [_lvl, TOTAL_LEVELS, str(spec["name"]), _solved_lvls.size(), TOTAL_LEVELS], HORIZONTAL_ALIGNMENT_CENTER, 452, 13, Color(1.0, 0.88, 0.42))
	draw_ui_btn(self, BTN_PREV, ConfigManager.t("mg_prev", "◀ Попер."), true, Color(0.82, 0.66, 0.28))
	draw_ui_btn(self, BTN_NEXT, ConfigManager.t("mg_next", "Наст. ▶"), true, Color(0.28, 0.86, 0.56) if _won_board else Color(0.82, 0.66, 0.28))

	draw_string(f, Vector2(18, 384), ConfigManager.t("mg_mj_hud_left", "Залишилось: %d  |  Пар: %d") % [_alive_count(), _available_pairs().size()], HORIZONTAL_ALIGNMENT_LEFT, 204, 13, Color.WHITE)
	draw_ui_btn(self, BTN_HINT, ConfigManager.t("mg_hint", "Підказка"), not _won_board, Color(0.28, 0.86, 0.48))
	draw_ui_btn(self, BTN_UNDO, ConfigManager.t("mg_undo_z", "Назад [Z]"), not _undo_stack.is_empty() and not _won_board, Color(0.32, 0.68, 0.92))
	draw_ui_btn(self, BTN_SHUFFLE, ConfigManager.t("mg_mj_mix", "Мікс (%d)") % _shuffles_left, _shuffles_left > 0 and not _won_board, Color(0.90, 0.56, 0.20))

	if _won_board:
		draw_rect(Rect2(130, 175, 380, 56), Color(0.08, 0.38, 0.18, 0.94))
		draw_rect(Rect2(130, 175, 380, 56), Color(0.42, 0.98, 0.56), false, 2.5)
		draw_string(f, Vector2(140, 210), ConfigManager.t("mg_mj_banner_win", "УСІ ПЛИТКИ РОЗІБРАНО! [PgDn] — далі"), HORIZONTAL_ALIGNMENT_CENTER, 360, 16, Color.WHITE)
