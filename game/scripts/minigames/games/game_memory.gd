extends MinigameBase

# Casino Memory Pairs Game with selectable card decks (Symbols, Colors, Numbers, Letters, Pictures, Shapes)
# and 6 board sizes from 4x3 up to 6x6 (18 pairs).

const PANEL_RECT := Rect2(476.0, 22.0, 148.0, 356.0)
const BTN_MODE := Rect2(486.0, 62.0, 128.0, 32.0)
const GRIDS := [Vector2i(4, 3), Vector2i(4, 4), Vector2i(5, 4), Vector2i(6, 4), Vector2i(6, 5), Vector2i(6, 6)]

const DECK_KEYS := ["mg_mem_deck_0", "mg_mem_deck_1", "mg_mem_deck_2", "mg_mem_deck_3", "mg_mem_deck_4", "mg_mem_deck_5"]
const DECK_DEFAULTS := ["Символи", "Кольори", "Цифри", "Букви", "Картинки", "Фігури"]

const PALETTE: Array[Color] = [
	Color(0.94, 0.22, 0.24), # 0 Crimson Red
	Color(0.18, 0.56, 0.98), # 1 Sky Blue
	Color(0.16, 0.82, 0.38), # 2 Emerald
	Color(0.98, 0.80, 0.14), # 3 Gold
	Color(0.68, 0.32, 0.96), # 4 Violet
	Color(0.16, 0.88, 0.88), # 5 Cyan
	Color(0.98, 0.50, 0.14), # 6 Orange
	Color(0.96, 0.34, 0.68), # 7 Pink
	Color(0.58, 0.88, 0.18), # 8 Lime
	Color(0.28, 0.34, 0.88), # 9 Indigo
	Color(0.10, 0.62, 0.56), # 10 Teal
	Color(0.96, 0.44, 0.38), # 11 Coral
	Color(0.84, 0.16, 0.66), # 12 Magenta
	Color(0.84, 0.60, 0.18), # 13 Amber
	Color(0.36, 0.94, 0.68), # 14 Mint
	Color(0.64, 0.14, 0.24), # 15 Burgundy
	Color(0.46, 0.76, 0.98), # 16 Ice Blue
	Color(0.88, 0.88, 0.28)  # 17 Canary
]

const SYMBOLS: Array[String] = ["♦", "♠", "♣", "♥", "★", "☀", "☾", "♛", "✦", "⚓", "⚡", "✿", "❖", "♫", "⚑", "❄", "♟", "⌘"]

var _grid_idx: int = 1
var _deck_idx: int = 0 # 0=Symbols, 1=Colors, 2=Numbers, 3=Letters, 4=Pictures, 5=Shapes
var _cols: int = 4
var _rows: int = 4
var _cards: Array[Dictionary] = []
var _open: Array[int] = []
var _hide_t: float = 0.0
var _moves: int = 0
var _matched_pairs: int = 0
var _combo: int = 0


func get_game_title() -> String:
	return ConfigManager.t("g_memory", "Меморі")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_memory", "Миша — відкривати карти | Праворуч — розмір поля та набір карток (1–6) | R — новий розклад")


func reset_game() -> void:
	_grid_idx = clampi(_grid_idx, 0, GRIDS.size() - 1)
	_deck_idx = clampi(_deck_idx, 0, DECK_KEYS.size() - 1)
	_cols = GRIDS[_grid_idx].x
	_rows = GRIDS[_grid_idx].y
	super.reset_game()
	_deal_board()


func _on_state_restored() -> void:
	_grid_idx = clampi(_grid_idx, 0, GRIDS.size() - 1)
	_deck_idx = clampi(_deck_idx, 0, DECK_KEYS.size() - 1)
	_cols = GRIDS[_grid_idx].x
	_rows = GRIDS[_grid_idx].y
	_update_status()


func _deal_board() -> void:
	var pair_cnt := (_cols * _rows) / 2
	var ids: Array[int] = []
	for i: int in range(pair_cnt):
		ids.append(i)
		ids.append(i)
	ids.shuffle()
	_cards.clear()
	for id: int in ids:
		_cards.append({"id": id, "face": false, "matched": false})
	_open.clear()
	_hide_t = 0.0
	_moves = 0
	_matched_pairs = 0
	_combo = 0
	_update_status()
	queue_redraw()


func _deck_btn_rect(i: int) -> Rect2:
	return Rect2(486.0, 122.0 + float(i) * 36.0, 128.0, 30.0)


func _card_rect(i: int) -> Rect2:
	var area_w := 440.0
	var area_h := 340.0
	var cw := area_w / float(_cols)
	var ch := area_h / float(_rows)
	var c := i % _cols
	var r := i / _cols
	return Rect2(26.0 + float(c) * cw, 30.0 + float(r) * ch, cw, ch).grow(-5.0)


func step_game(delta: float) -> void:
	if _hide_t > 0.0:
		_hide_t -= delta
		if _hide_t <= 0.0:
			for idx: int in _open:
				if idx >= 0 and idx < _cards.size():
					_cards[idx]["face"] = false
			_open.clear()
			queue_redraw()


func _select_deck(idx: int) -> void:
	_deck_idx = clampi(idx, 0, DECK_KEYS.size() - 1)
	AudioSfx.play_ui_click()
	reset_game()


func _cycle_grid(step_g: int) -> void:
	_grid_idx = posmod(_grid_idx + step_g, GRIDS.size())
	_cols = GRIDS[_grid_idx].x
	_rows = GRIDS[_grid_idx].y
	AudioSfx.play_ui_click()
	reset_game()


func on_key_pressed(phys_key: int) -> void:
	if phys_key >= KEY_1 and phys_key <= KEY_6:
		_select_deck(phys_key - KEY_1)
	elif phys_key == KEY_PAGEDOWN:
		_cycle_grid(1)
	elif phys_key == KEY_PAGEUP:
		_cycle_grid(-1)


func on_mouse_click(pos: Vector2) -> void:
	if BTN_MODE.has_point(pos):
		_cycle_grid(1)
		return
	for di: int in range(DECK_KEYS.size()):
		if _deck_btn_rect(di).has_point(pos):
			_select_deck(di)
			return
	if _hide_t > 0.0 or game_over:
		return
	for i: int in range(_cards.size()):
		if _card_rect(i).has_point(pos):
			if bool(_cards[i]["face"]) or bool(_cards[i]["matched"]):
				return
			_cards[i]["face"] = true
			_open.append(i)
			AudioSfx.play_card_flip()
			if _open.size() == 2:
				_moves += 1
				var c0: Dictionary = _cards[_open[0]]
				var c1: Dictionary = _cards[_open[1]]
				if int(c0["id"]) == int(c1["id"]):
					c0["matched"] = true
					c1["matched"] = true
					_open.clear()
					_matched_pairs += 1
					_combo += 1
					add_score(60 + _combo * 25)
					AudioSfx.play_coin()
					if _matched_pairs >= (_cols * _rows) / 2:
						game_over = true
						add_score(maxi(0, 300 - _moves * 5))
						AudioSfx.play_fanfare()
				else:
					_combo = 0
					_hide_t = 0.65
			_update_status()
			queue_redraw()
			return


func _update_status() -> void:
	var tot := (_cols * _rows) / 2
	if game_over:
		status_changed.emit(ConfigManager.t("mg_mem_win", "Усі %d пар знайдено за %d ходів! R — нова гра") % [tot, _moves])
	else:
		status_changed.emit(ConfigManager.t("mg_mem_hud", "Пари: %d/%d  |  Ходи: %d  |  Рахунок: %d") % [_matched_pairs, tot, _moves, score])


func _letter_for_id(id: int) -> String:
	var lc := ConfigManager.get_current_language().to_lower()
	var alpha := "ABCDEFGHIJKLMNOPQR"
	if lc == "uk":
		alpha = "АБВГДЕЄЖЗИІКЛМНОПР"
	elif lc == "ru":
		alpha = "АБВГДЕЖЗИКЛМНОПРСТ"
	elif lc == "el":
		alpha = "ΑΒΓΔΕΖΗΘΙΚΛΜΝΞΟΠΡΣ"
	return alpha[id % alpha.length()]


func _draw_picture(ctr: Vector2, r: float, id: int, col: Color) -> void:
	var s := r * 0.88
	match id % 18:
		0: # Sun
			draw_circle(ctr, s * 0.46, Color(0.98, 0.78, 0.14))
			for ri in range(8):
				var a := float(ri) * TAU / 8.0
				draw_line(ctr + Vector2.from_angle(a) * (s * 0.58), ctr + Vector2.from_angle(a) * (s * 0.92), Color(0.98, 0.64, 0.12), 2.2)
		1: # Crescent Moon
			draw_circle(ctr, s * 0.70, Color(0.96, 0.84, 0.24))
			draw_circle(ctr + Vector2(s * 0.28, -s * 0.16), s * 0.56, Color(0.14, 0.18, 0.30))
			draw_circle(ctr + Vector2(s * 0.44, -s * 0.24), s * 0.12, Color(1.0, 0.96, 0.70))
		2: # Pine Tree
			draw_rect(Rect2(ctr.x - s * 0.14, ctr.y + s * 0.36, s * 0.28, s * 0.48), Color(0.48, 0.28, 0.12))
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(0, -s * 0.85), ctr + Vector2(s * 0.58, -s * 0.05), ctr + Vector2(-s * 0.58, -s * 0.05)]), Color(0.16, 0.70, 0.30))
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(0, -s * 0.40), ctr + Vector2(s * 0.74, s * 0.42), ctr + Vector2(-s * 0.74, s * 0.42)]), Color(0.12, 0.58, 0.24))
		3: # House
			draw_rect(Rect2(ctr.x - s * 0.58, ctr.y - s * 0.06, s * 1.16, s * 0.84), Color(0.88, 0.82, 0.68))
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(0, -s * 0.82), ctr + Vector2(s * 0.76, -s * 0.04), ctr + Vector2(-s * 0.76, -s * 0.04)]), Color(0.86, 0.24, 0.20))
			draw_rect(Rect2(ctr.x - s * 0.16, ctr.y + s * 0.28, s * 0.32, s * 0.50), Color(0.46, 0.26, 0.12))
		4: # Sailboat
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.78, s * 0.30), ctr + Vector2(s * 0.78, s * 0.30), ctr + Vector2(s * 0.52, s * 0.72), ctr + Vector2(-s * 0.52, s * 0.72)]), Color(0.55, 0.30, 0.14))
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.04, -s * 0.82), ctr + Vector2(s * 0.64, s * 0.22), ctr + Vector2(-s * 0.04, s * 0.22)]), Color(0.24, 0.66, 0.96))
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.12, -s * 0.62), ctr + Vector2(-s * 0.12, s * 0.22), ctr + Vector2(-s * 0.64, s * 0.22)]), Color(0.96, 0.96, 0.92))
		5: # Rocket
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(0, -s * 0.88), ctr + Vector2(s * 0.32, -s * 0.20), ctr + Vector2(s * 0.32, s * 0.45), ctr + Vector2(-s * 0.32, s * 0.45), ctr + Vector2(-s * 0.32, -s * 0.20)]), Color(0.86, 0.90, 0.95))
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(0, -s * 0.88), ctr + Vector2(s * 0.30, -s * 0.22), ctr + Vector2(-s * 0.30, -s * 0.22)]), Color(0.92, 0.22, 0.22))
			draw_circle(ctr + Vector2(0, -s * 0.02), s * 0.16, Color(0.24, 0.72, 0.98))
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.22, s * 0.45), ctr + Vector2(s * 0.22, s * 0.45), ctr + Vector2(0, s * 0.88)]), Color(0.98, 0.62, 0.14))
		6: # Apple
			draw_circle(ctr + Vector2(-s * 0.14, s * 0.08), s * 0.54, Color(0.90, 0.18, 0.20))
			draw_circle(ctr + Vector2(s * 0.14, s * 0.08), s * 0.54, Color(0.90, 0.18, 0.20))
			draw_line(ctr + Vector2(0, -s * 0.36), ctr + Vector2(s * 0.10, -s * 0.76), Color(0.45, 0.26, 0.10), 2.4)
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(s * 0.06, -s * 0.54), ctr + Vector2(s * 0.50, -s * 0.72), ctr + Vector2(s * 0.32, -s * 0.38)]), Color(0.22, 0.78, 0.32))
		7: # Fish
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(s * 0.35, 0), ctr + Vector2(s * 0.82, -s * 0.44), ctr + Vector2(s * 0.82, s * 0.44)]), Color(0.98, 0.52, 0.16))
			draw_circle(ctr + Vector2(-s * 0.16, 0), s * 0.52, Color(0.98, 0.62, 0.20))
			draw_circle(ctr + Vector2(-s * 0.42, -s * 0.12), s * 0.10, Color(0.08, 0.10, 0.14))
		8: # Flower
			for pi in range(5):
				var a := float(pi) * TAU / 5.0 - PI * 0.5
				draw_circle(ctr + Vector2.from_angle(a) * (s * 0.42), s * 0.28, Color(0.96, 0.38, 0.72))
			draw_circle(ctr, s * 0.28, Color(0.98, 0.84, 0.18))
		9: # Crown
			draw_colored_polygon(PackedVector2Array([
				ctr + Vector2(-s * 0.72, s * 0.50), ctr + Vector2(-s * 0.78, -s * 0.32),
				ctr + Vector2(-s * 0.34, s * 0.08), ctr + Vector2(0, -s * 0.62),
				ctr + Vector2(s * 0.34, s * 0.08), ctr + Vector2(s * 0.78, -s * 0.32),
				ctr + Vector2(s * 0.72, s * 0.50)
			]), Color(0.96, 0.78, 0.16))
			draw_circle(ctr + Vector2(0, s * 0.18), s * 0.14, Color(0.92, 0.18, 0.24))
		10: # Heart
			draw_circle(ctr + Vector2(-s * 0.28, -s * 0.18), s * 0.34, Color(0.92, 0.18, 0.34))
			draw_circle(ctr + Vector2(s * 0.28, -s * 0.18), s * 0.34, Color(0.92, 0.18, 0.34))
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.60, -s * 0.05), ctr + Vector2(s * 0.60, -s * 0.05), ctr + Vector2(0, s * 0.74)]), Color(0.92, 0.18, 0.34))
		11: # Umbrella
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(0, -s * 0.72), ctr + Vector2(s * 0.76, s * 0.04), ctr + Vector2(-s * 0.76, s * 0.04)]), Color(0.24, 0.66, 0.96))
			draw_line(ctr + Vector2(0, s * 0.04), ctr + Vector2(0, s * 0.68), Color(0.45, 0.30, 0.16), 2.5)
			draw_arc(ctr + Vector2(-s * 0.14, s * 0.68), s * 0.14, 0.0, PI, 10, Color(0.45, 0.30, 0.16), 2.5)
		12: # Clock
			draw_circle(ctr, s * 0.74, Color(0.22, 0.44, 0.76))
			draw_circle(ctr, s * 0.60, Color(0.98, 0.97, 0.92))
			draw_line(ctr, ctr + Vector2(0, -s * 0.42), Color(0.14, 0.14, 0.18), 2.2)
			draw_line(ctr, ctr + Vector2(s * 0.30, s * 0.14), Color(0.86, 0.20, 0.20), 2.0)
		13: # Car
			draw_rect(Rect2(ctr.x - s * 0.74, ctr.y, s * 1.48, s * 0.42), Color(0.20, 0.60, 0.96))
			draw_rect(Rect2(ctr.x - s * 0.44, ctr.y - s * 0.36, s * 0.88, s * 0.38), Color(0.46, 0.82, 1.0))
			draw_circle(ctr + Vector2(-s * 0.42, s * 0.46), s * 0.22, Color(0.14, 0.14, 0.18))
			draw_circle(ctr + Vector2(s * 0.42, s * 0.46), s * 0.22, Color(0.14, 0.14, 0.18))
		14: # Mushroom
			draw_rect(Rect2(ctr.x - s * 0.22, ctr.y + s * 0.04, s * 0.44, s * 0.68), Color(0.92, 0.86, 0.74))
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.74, s * 0.08), ctr + Vector2(-s * 0.48, -s * 0.64), ctr + Vector2(s * 0.48, -s * 0.64), ctr + Vector2(s * 0.74, s * 0.08)]), Color(0.90, 0.20, 0.20))
			draw_circle(ctr + Vector2(-s * 0.24, -s * 0.28), s * 0.14, Color.WHITE)
			draw_circle(ctr + Vector2(s * 0.26, -s * 0.20), s * 0.12, Color.WHITE)
		15: # Cat
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.52, -s * 0.10), ctr + Vector2(-s * 0.58, -s * 0.78), ctr + Vector2(-s * 0.10, -s * 0.44)]), Color(0.96, 0.64, 0.22))
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(s * 0.52, -s * 0.10), ctr + Vector2(s * 0.58, -s * 0.78), ctr + Vector2(s * 0.10, -s * 0.44)]), Color(0.96, 0.64, 0.22))
			draw_circle(ctr + Vector2(0, s * 0.06), s * 0.56, Color(0.96, 0.64, 0.22))
			draw_circle(ctr + Vector2(-s * 0.20, -s * 0.02), s * 0.09, Color(0.10, 0.12, 0.14))
			draw_circle(ctr + Vector2(s * 0.20, -s * 0.02), s * 0.09, Color(0.10, 0.12, 0.14))
			draw_circle(ctr + Vector2(0, s * 0.16), s * 0.09, Color(0.90, 0.34, 0.44))
		16: # Anchor
			draw_arc(ctr + Vector2(0, -s * 0.56), s * 0.18, 0, TAU, 16, col, 2.4)
			draw_line(ctr + Vector2(0, -s * 0.38), ctr + Vector2(0, s * 0.66), col, 2.6)
			draw_line(ctr + Vector2(-s * 0.36, -s * 0.14), ctr + Vector2(s * 0.36, -s * 0.14), col, 2.4)
			draw_arc(ctr + Vector2(0, s * 0.20), s * 0.54, 0.25, PI - 0.25, 16, col, 2.8)
		_: # Diamond Gem
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.44, -s * 0.48), ctr + Vector2(s * 0.44, -s * 0.48), ctr + Vector2(s * 0.74, -s * 0.08), ctr + Vector2(0, s * 0.72), ctr + Vector2(-s * 0.74, -s * 0.08)]), Color(0.18, 0.84, 0.96))
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.44, -s * 0.48), ctr + Vector2(s * 0.44, -s * 0.48), ctr + Vector2(0, -s * 0.08)]), Color(0.68, 0.96, 1.0))


func _draw_shape(ctr: Vector2, r: float, id: int, col: Color) -> void:
	var s := r * 0.76
	match id % 18:
		0: draw_circle(ctr, s, col)
		1: draw_colored_polygon(PackedVector2Array([ctr + Vector2(0, -s), ctr + Vector2(s * 0.9, s * 0.75), ctr + Vector2(-s * 0.9, s * 0.75)]), col)
		2: draw_rect(Rect2(ctr - Vector2(s * 0.78, s * 0.78), Vector2(s * 1.56, s * 1.56)), col)
		3: draw_colored_polygon(PackedVector2Array([ctr + Vector2(0, -s), ctr + Vector2(s * 0.85, 0), ctr + Vector2(0, s), ctr + Vector2(-s * 0.85, 0)]), col)
		4, 5, 14:
			var n := 5 if id % 18 == 4 else (6 if id % 18 == 5 else 8)
			var pts := PackedVector2Array()
			for pi in range(n):
				var a := float(pi) * TAU / float(n) - PI * 0.5
				pts.append(ctr + Vector2.from_angle(a) * s)
			draw_colored_polygon(pts, col)
		6: # 5-Point Star
			var pts := PackedVector2Array()
			for pi in range(10):
				var a := float(pi) * TAU / 10.0 - PI * 0.5
				pts.append(ctr + Vector2.from_angle(a) * (s if pi % 2 == 0 else s * 0.44))
			draw_colored_polygon(pts, col)
		7: # Cross
			draw_rect(Rect2(ctr.x - s * 0.26, ctr.y - s * 0.88, s * 0.52, s * 1.76), col)
			draw_rect(Rect2(ctr.x - s * 0.88, ctr.y - s * 0.26, s * 1.76, s * 0.52), col)
		8: # Ring
			draw_arc(ctr, s * 0.74, 0, TAU, 24, col, maxf(3.5, s * 0.34))
		9: # Inverted Triangle
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.9, -s * 0.75), ctr + Vector2(s * 0.9, -s * 0.75), ctr + Vector2(0, s)]), col)
		10: # Hourglass
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.8, -s * 0.8), ctr + Vector2(s * 0.8, -s * 0.8), ctr]), col)
			draw_colored_polygon(PackedVector2Array([ctr, ctr + Vector2(s * 0.8, s * 0.8), ctr + Vector2(-s * 0.8, s * 0.8)]), col)
		11: # Right Arrow
			draw_rect(Rect2(ctr.x - s * 0.85, ctr.y - s * 0.28, s * 0.95, s * 0.56), col)
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(s * 0.05, -s * 0.78), ctr + Vector2(s * 0.92, 0), ctr + Vector2(s * 0.05, s * 0.78)]), col)
		12: # Lightning
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(s * 0.15, -s), ctr + Vector2(-s * 0.55, s * 0.10), ctr + Vector2(-s * 0.05, s * 0.10), ctr + Vector2(-s * 0.20, s), ctr + Vector2(s * 0.55, -s * 0.10), ctr + Vector2(s * 0.05, -s * 0.10)]), col)
		13: # Shield
			draw_colored_polygon(PackedVector2Array([ctr + Vector2(-s * 0.75, -s * 0.82), ctr + Vector2(s * 0.75, -s * 0.82), ctr + Vector2(s * 0.75, s * 0.10), ctr + Vector2(0, s * 0.92), ctr + Vector2(-s * 0.75, s * 0.10)]), col)
		15: # Parallel Bars
			draw_rect(Rect2(ctr.x - s * 0.82, ctr.y - s * 0.52, s * 1.64, s * 0.36), col)
			draw_rect(Rect2(ctr.x - s * 0.82, ctr.y + s * 0.16, s * 1.64, s * 0.36), col)
		16: # 4-Point Sparkle
			var pts := PackedVector2Array()
			for pi in range(8):
				var a := float(pi) * TAU / 8.0
				pts.append(ctr + Vector2.from_angle(a) * (s if pi % 2 == 0 else s * 0.34))
			draw_colored_polygon(pts, col)
		_: # 2x2 Grid
			var g := s * 0.18
			var q := s * 0.64
			for dr in [-1.0, 1.0]:
				for dc in [-1.0, 1.0]:
					draw_rect(Rect2(ctr.x + (dc * 0.5 - 0.5) * q + dc * g * 0.5, ctr.y + (dr * 0.5 - 0.5) * q + dr * g * 0.5, q, q), col)


func _draw_card_face(rect: Rect2, id: int, matched: bool, f: Font) -> void:
	var col: Color = PALETTE[id % PALETTE.size()]
	var bg := Color(0.18, 0.36, 0.23) if matched else Color(0.96, 0.95, 0.90)
	var min_d := minf(rect.size.x, rect.size.y)
	if _deck_idx == 1: # Colors deck: vivid full color card with glossy center orb
		var sw_bg := col.darkened(0.18) if matched else col
		draw_bevel_rect(self, rect, sw_bg, Color(0.35, 0.95, 0.55) if matched else Color.WHITE, 0.25)
		draw_gloss_orb(self, rect.get_center(), min_d * 0.24, col.lightened(0.18))
		draw_arc(rect.get_center(), min_d * 0.26, 0, TAU, 20, Color(1, 1, 1, 0.65), 1.6)
		return

	draw_bevel_rect(self, rect, bg, Color(0.35, 0.95, 0.55) if matched else col, 0.20)
	var fsz := clampi(int(min_d * 0.50), 16, 28)
	var ctr := rect.get_center()
	match _deck_idx:
		0: # Symbols
			draw_shadow_string(self, f, Vector2(rect.position.x, ctr.y + float(fsz) * 0.36), SYMBOLS[id % SYMBOLS.size()], HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fsz, col, Color(0, 0, 0, 0.35))
		2: # Numbers
			draw_shadow_string(self, f, Vector2(rect.position.x, ctr.y + float(fsz) * 0.36), str(id + 1), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fsz, col, Color(0, 0, 0, 0.35))
		3: # Letters
			draw_shadow_string(self, f, Vector2(rect.position.x, ctr.y + float(fsz) * 0.36), _letter_for_id(id), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fsz, col, Color(0, 0, 0, 0.35))
		4: # Pictures
			_draw_picture(ctr, min_d * 0.36, id, col)
		5: # Shapes
			_draw_shape(ctr, min_d * 0.38, id, col)


func _draw() -> void:
	draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.07, 0.14, 0.11), Color(0.03, 0.07, 0.05))
	var f := ConfigManager.get_ui_font()
	for i: int in range(_cards.size()):
		var rect := _card_rect(i)
		var card: Dictionary = _cards[i]
		var shown := bool(card["face"]) or bool(card["matched"])
		if not shown:
			draw_bevel_rect(self, rect, Color(0.15, 0.26, 0.48), Color(0.10, 0.18, 0.34), 0.26)
			draw_rect(rect.grow(-4), Color(0.78, 0.62, 0.26, 0.85), false, 1.5)
			draw_shadow_string(self, f, Vector2(rect.position.x, rect.position.y + rect.size.y * 0.62), "?", HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 22, Color(0.95, 0.85, 0.45))
		else:
			_draw_card_face(rect, int(card["id"]), bool(card["matched"]), f)

	draw_bevel_rect(self, PANEL_RECT, Color(0.08, 0.13, 0.11), Color(0.76, 0.60, 0.26), 0.20)
	draw_shadow_string(self, f, Vector2(486.0, 48.0), ConfigManager.t("mg_mem_hdr", "МЕМОРІ"), HORIZONTAL_ALIGNMENT_CENTER, 128.0, 19, Color(0.98, 0.85, 0.36))
	MinigameBase.draw_ui_btn(self, BTN_MODE, ConfigManager.t("mg_mem_size", "Поле %dx%d") % [_cols, _rows], true, Color(0.32, 0.86, 0.96))
	draw_string(f, Vector2(486.0, 114.0), ConfigManager.t("mg_mem_deck_lbl", "Картки:"), HORIZONTAL_ALIGNMENT_CENTER, 128.0, 12, Color(0.78, 0.88, 0.84))
	for di: int in range(DECK_KEYS.size()):
		var lbl := ConfigManager.t(DECK_KEYS[di], DECK_DEFAULTS[di])
		MinigameBase.draw_ui_btn(self, _deck_btn_rect(di), lbl, _deck_idx == di, Color(0.96, 0.78, 0.24) if _deck_idx == di else Color(0.35, 0.42, 0.44))
	draw_string(f, Vector2(486.0, 360.0), "%d / %d" % [_matched_pairs, (_cols * _rows) / 2], HORIZONTAL_ALIGNMENT_CENTER, 128.0, 14, Color(0.56, 0.96, 0.66))
	draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.24)
