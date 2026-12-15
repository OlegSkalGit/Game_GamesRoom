extends MinigameBase

const BOARD_POS := Vector2(26.0, 44.0)
const BOARD_SIZE := Vector2(360.0, 280.0)
const TRAY_POS := Vector2(408.0, 44.0)
const TRAY_W := 214.0
const TRAY_PAGE_SIZE := 20
const LEVELS := [
	{"title": "Казино біля Озера", "cols": 4, "rows": 4},
	{"title": "Болід на Петлі", "cols": 5, "rows": 4},
	{"title": "Таємне Сховище", "cols": 5, "rows": 4},
	{"title": "Нічна Обсерваторія", "cols": 5, "rows": 5},
	{"title": "Чортове Колесо", "cols": 5, "rows": 5},
	{"title": "Підземний Лабіринт", "cols": 6, "rows": 4},
	{"title": "Гранд-Зал Ігор", "cols": 6, "rows": 4},
	{"title": "Політ над Каньйоном", "cols": 6, "rows": 5},
	{"title": "Космічна Аркада", "cols": 6, "rows": 5},
	{"title": "Олені на Світанку", "cols": 6, "rows": 5},
	{"title": "Королівські Шахи", "cols": 7, "rows": 5},
	{"title": "Кібер-Пітон 3D", "cols": 7, "rows": 5},
	{"title": "Гроза в Альпах", "cols": 7, "rows": 6},
	{"title": "Танковий Штурм", "cols": 7, "rows": 6},
	{"title": "Перлини Піраміди", "cols": 8, "rows": 6},
	{"title": "Квантова Цитадель", "cols": 8, "rows": 6}
]

var _lvl_idx: int = 0
var _art_vp: SubViewport
var _art_canvas: Control
var _art_tex: Texture2D
var _cols: int = 4
var _rows: int = 4
var _placed: Dictionary = {} # Vector2i(c, r) -> source Vector2i (locked if matching!)
var _tray: Array[Vector2i] = []
var _tray_page: int = 0
var _selected_tray_i: int = -1
var _dragging: bool = false
var _drag_src: Vector2i = Vector2i(-1, -1)
var _drag_from_tray_i: int = -1
var _drag_pos: Vector2 = Vector2.ZERO
var _show_hint: bool = false
var _solved: bool = false
var _solved_lvls: Dictionary = {}
var _sparks: Array[Dictionary] = []

const BTN_PREV := Rect2(26.0, 342.0, 96.0, 34.0)
const BTN_HINT := Rect2(134.0, 342.0, 144.0, 34.0)
const BTN_NEXT := Rect2(290.0, 342.0, 96.0, 34.0)
const BTN_TRAY_PREV := Rect2(410.0, 342.0, 56.0, 30.0)
const BTN_TRAY_NEXT := Rect2(564.0, 342.0, 56.0, 30.0)


func get_game_title() -> String:
	return ConfigManager.t("g_puzzle", "Пазли")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_puzzle", "Миша: тягніть або клікайте фрагменти | H — підказка | Пробіл — авто-крок | Esc — вийти")


func _ready() -> void:
	super._ready()
	_art_vp = SubViewport.new()
	_art_vp.size = Vector2i(360, 280)
	_art_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_art_vp.transparent_bg = false
	add_child(_art_vp)
	_art_canvas = _ArtPainter.new()
	_art_canvas.custom_minimum_size = BOARD_SIZE
	_art_canvas.size = BOARD_SIZE
	_art_vp.add_child(_art_canvas)
	_art_tex = _art_vp.get_texture()


func reset_game() -> void:
	_lvl_idx = 0
	_load_level(0)
	super.reset_game()


func _clamp_tray_page() -> void:
	var max_page := maxi(0, (_tray.size() - 1) / TRAY_PAGE_SIZE)
	_tray_page = clampi(_tray_page, 0, max_page)


func _refresh_art_vp() -> void:
	if _art_canvas and _art_vp:
		(_art_canvas as _ArtPainter).scene_idx = _lvl_idx
		_art_canvas.queue_redraw()
		_art_vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _on_state_restored() -> void:
	_lvl_idx = clampi(_lvl_idx, 0, LEVELS.size() - 1)
	var spec: Dictionary = LEVELS[_lvl_idx]
	_cols = int(spec["cols"])
	_rows = int(spec["rows"])
	_dragging = false
	_drag_from_tray_i = -1
	_selected_tray_i = -1
	_clamp_tray_page()
	_refresh_art_vp()
	if _solved:
		status_changed.emit(ConfigManager.t("mg_pz_solved", "КАРТИНУ ЗІБРАНО! Натисніть «Далі»"))
	else:
		status_changed.emit(ConfigManager.t("mg_pz_prog_grid", "%s (%dx%d) — Зібрано: %d/%d") % [ConfigManager.t("mg_pz_lvl_%d" % (_lvl_idx + 1), str(spec["title"])), _cols, _rows, _placed.size(), _cols * _rows])


func _load_level(idx: int) -> void:
	_lvl_idx = wrapi(idx, 0, LEVELS.size())
	var spec: Dictionary = LEVELS[_lvl_idx]
	_cols = int(spec["cols"])
	_rows = int(spec["rows"])
	_placed.clear()
	_tray.clear()
	_tray_page = 0
	_selected_tray_i = -1
	_dragging = false
	_solved = false
	_show_hint = false
	_sparks.clear()

	for r in range(_rows):
		for c in range(_cols):
			_tray.append(Vector2i(c, r))
	_tray.shuffle()

	_refresh_art_vp()
	status_changed.emit(ConfigManager.t("mg_pz_prog_grid", "%s (%dx%d) — Зібрано: %d/%d") % [ConfigManager.t("mg_pz_lvl_%d" % (_lvl_idx + 1), str(spec["title"])), _cols, _rows, 0, _cols * _rows])
	queue_redraw()


func _cell_rect(c: int, r: int) -> Rect2:
	var cw := BOARD_SIZE.x / float(_cols)
	var ch := BOARD_SIZE.y / float(_rows)
	return Rect2(BOARD_POS.x + float(c) * cw, BOARD_POS.y + float(r) * ch, cw, ch)


func _tray_slot_rect(slot_i: int) -> Rect2:
	var cols_t := 4
	var slot_w := 48.0
	var slot_h := 48.0
	var row := slot_i / cols_t
	var col := slot_i % cols_t
	return Rect2(TRAY_POS.x + 2.0 + float(col) * (slot_w + 5.0), TRAY_POS.y + float(row) * (slot_h + 6.0), slot_w, slot_h)


func _try_place(src_piece: Vector2i, target_cell: Vector2i) -> void:
	if _solved or _placed.has(target_cell):
		return
	if src_piece == target_cell:
		_placed[target_cell] = src_piece
		add_score(100)
		AudioSfx.play_puzzle_snap()
		var center := _cell_rect(target_cell.x, target_cell.y).get_center()
		for _s in range(12):
			var a := randf() * TAU
			var spd := randf_range(30.0, 120.0)
			_sparks.append({"pos": center, "vel": Vector2(cos(a), sin(a)) * spd, "t": 0.55})
		if _placed.size() == _cols * _rows:
			_solved = true
			_solved_lvls[_lvl_idx] = true
			add_score(300)
			AudioSfx.play_fanfare()
			status_changed.emit(ConfigManager.t("mg_pz_solved", "КАРТИНУ ЗІБРАНО! Натисніть «Далі»"))
		else:
			status_changed.emit(ConfigManager.t("mg_pz_prog", "%s — Зібрано: %d/%d") % [ConfigManager.t("mg_pz_lvl_%d" % (_lvl_idx + 1), str(LEVELS[_lvl_idx]["title"])), _placed.size(), _cols * _rows])
	else:
		# Wrong cell -> bounce gently back into tray
		_tray.append(src_piece)
		AudioSfx.play_hit()
	_clamp_tray_page()


func on_mouse_click(pos: Vector2) -> void:
	if BTN_PREV.has_point(pos):
		_load_level(_lvl_idx - 1); AudioSfx.play_ui_click(); return
	if BTN_NEXT.has_point(pos):
		_load_level(_lvl_idx + 1); AudioSfx.play_ui_click(); return
	if BTN_HINT.has_point(pos):
		_show_hint = not _show_hint; AudioSfx.play_switch(); queue_redraw(); return
	if _tray.size() > TRAY_PAGE_SIZE:
		if BTN_TRAY_PREV.has_point(pos) and _tray_page > 0:
			_tray_page -= 1; _selected_tray_i = -1; AudioSfx.play_ui_click(); queue_redraw(); return
		var max_p := (_tray.size() - 1) / TRAY_PAGE_SIZE
		if BTN_TRAY_NEXT.has_point(pos) and _tray_page < max_p:
			_tray_page += 1; _selected_tray_i = -1; AudioSfx.play_ui_click(); queue_redraw(); return

	if _solved:
		_load_level(_lvl_idx + 1)
		return

	# Pick up piece from current Tray page to Drag or Select
	var base := _tray_page * TRAY_PAGE_SIZE
	var visible_cnt := mini(_tray.size() - base, TRAY_PAGE_SIZE)
	for si in range(visible_cnt):
		if _tray_slot_rect(si).has_point(pos):
			var idx := base + si
			_selected_tray_i = idx
			_dragging = true
			_drag_from_tray_i = idx
			_drag_src = _tray[idx]
			_drag_pos = pos
			AudioSfx.play_ui_click()
			queue_redraw()
			return

	if _selected_tray_i >= 0 and _selected_tray_i < _tray.size() and BOARD_POS.x <= pos.x and pos.x <= BOARD_POS.x + BOARD_SIZE.x and BOARD_POS.y <= pos.y and pos.y <= BOARD_POS.y + BOARD_SIZE.y:
		var cw := BOARD_SIZE.x / float(_cols)
		var ch := BOARD_SIZE.y / float(_rows)
		var gc := clampi(int((pos.x - BOARD_POS.x) / cw), 0, _cols - 1)
		var gr := clampi(int((pos.y - BOARD_POS.y) / ch), 0, _rows - 1)
		var target_cell := Vector2i(gc, gr)
		if _placed.has(target_cell):
			return
		var sp := _tray[_selected_tray_i]
		_tray.remove_at(_selected_tray_i)
		_selected_tray_i = -1
		_try_place(sp, target_cell)
		queue_redraw()


func on_mouse_move(pos: Vector2) -> void:
	if _dragging:
		_drag_pos = pos
		queue_redraw()


func on_mouse_release(pos: Vector2) -> void:
	if not _dragging:
		return
	_dragging = false
	var placed_ok := false
	if pos.x >= BOARD_POS.x and pos.x <= BOARD_POS.x + BOARD_SIZE.x and pos.y >= BOARD_POS.y and pos.y <= BOARD_POS.y + BOARD_SIZE.y:
		var cw := BOARD_SIZE.x / float(_cols)
		var ch := BOARD_SIZE.y / float(_rows)
		var gc := clampi(int((pos.x - BOARD_POS.x) / cw), 0, _cols - 1)
		var gr := clampi(int((pos.y - BOARD_POS.y) / ch), 0, _rows - 1)
		if not _placed.has(Vector2i(gc, gr)) and _drag_from_tray_i >= 0 and _drag_from_tray_i < _tray.size():
			_tray.remove_at(_drag_from_tray_i)
			_selected_tray_i = -1
			_try_place(_drag_src, Vector2i(gc, gr))
			placed_ok = true
	if not placed_ok:
		queue_redraw()


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_H:
		_show_hint = not _show_hint; AudioSfx.play_switch(); queue_redraw()
	elif phys_key == KEY_PAGEUP and _tray_page > 0:
		_tray_page -= 1; queue_redraw()
	elif phys_key == KEY_PAGEDOWN and _tray_page < maxi(0, (_tray.size() - 1) / TRAY_PAGE_SIZE):
		_tray_page += 1; queue_redraw()
	elif is_left_key(phys_key):
		_load_level(_lvl_idx - 1)
	elif is_right_key(phys_key):
		_load_level(_lvl_idx + 1)
	elif is_action_key(phys_key):
		if _solved:
			_load_level(_lvl_idx + 1)
		elif not _tray.is_empty():
			var next_p := _tray.pop_front() as Vector2i
			_selected_tray_i = -1
			_try_place(next_p, next_p)
			queue_redraw()


func step_game(delta: float) -> void:
	if _sparks.is_empty():
		return
	for i in range(_sparks.size() - 1, -1, -1):
		_sparks[i]["t"] = float(_sparks[i]["t"]) - delta
		_sparks[i]["pos"] = (_sparks[i]["pos"] as Vector2) + (_sparks[i]["vel"] as Vector2) * delta
		if float(_sparks[i]["t"]) <= 0.0:
			_sparks.remove_at(i)
	queue_redraw()


func _draw_piece_tex(dest: Rect2, src_cell: Vector2i, alpha: float = 1.0) -> void:
	if _art_tex == null:
		return
	var cw := BOARD_SIZE.x / float(_cols)
	var ch := BOARD_SIZE.y / float(_rows)
	var src_r := Rect2(float(src_cell.x) * cw, float(src_cell.y) * ch, cw, ch)
	draw_texture_rect_region(_art_tex, dest, src_r, Color(1, 1, 1, alpha))


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	draw_rect(Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.11, 0.08, 0.06))
	var star := " ★" if _solved_lvls.has(_lvl_idx) else ""
	draw_string(f, Vector2(26, 28), ConfigManager.t("mg_pz_hdr", "ПАЗЛ %d/%d: «%s» (%dx%d)%s") % [_lvl_idx + 1, LEVELS.size(), ConfigManager.t("mg_pz_lvl_%d" % (_lvl_idx + 1), str(LEVELS[_lvl_idx]["title"])), _cols, _rows, star], HORIZONTAL_ALIGNMENT_LEFT, 376, 17, Color(0.98, 0.84, 0.36))

	# Wooden frame + target canvas backdrop
	draw_rect(Rect2(BOARD_POS - Vector2(6, 6), BOARD_SIZE + Vector2(12, 12)), Color(0.22, 0.15, 0.09))
	draw_rect(Rect2(BOARD_POS - Vector2(6, 6), BOARD_SIZE + Vector2(12, 12)), Color(0.84, 0.68, 0.28), false, 2.5)
	draw_rect(Rect2(BOARD_POS, BOARD_SIZE), Color(0.06, 0.05, 0.05))
	if _art_tex:
		draw_texture_rect(_art_tex, Rect2(BOARD_POS, BOARD_SIZE), false, Color(1, 1, 1, 0.92 if _show_hint else 0.14))

	for r in range(_rows):
		for c in range(_cols):
			var cr := _cell_rect(c, r)
			if _placed.has(Vector2i(c, r)):
				_draw_piece_tex(cr, _placed[Vector2i(c, r)])
				draw_rect(cr, Color(0.98, 0.86, 0.42, 0.45), false, 1.0)
			else:
				draw_rect(cr, Color(0.75, 0.68, 0.55, 0.28), false, 1.0)
				draw_circle(Vector2(cr.end.x, cr.get_center().y), 3.2, Color(0.75, 0.68, 0.55, 0.18))

	# Right Pieces Tray (paged 4x5 slots = 20 visible per page + progress footer)
	draw_rect(Rect2(TRAY_POS - Vector2(8, 8), Vector2(TRAY_W + 16, 336)), Color(0.08, 0.06, 0.05))
	draw_rect(Rect2(TRAY_POS - Vector2(8, 8), Vector2(TRAY_W + 16, 336)), Color(0.60, 0.46, 0.22), false, 1.8)
	draw_string(f, Vector2(TRAY_POS.x, 28), ConfigManager.t("mg_pz_pieces", "Фрагменти: %d  |  Прогрес: %d/%d") % [_tray.size(), _solved_lvls.size(), LEVELS.size()], HORIZONTAL_ALIGNMENT_LEFT, 224, 13, Color(0.88, 0.86, 0.78))

	var base := _tray_page * TRAY_PAGE_SIZE
	var show_n := mini(_tray.size() - base, TRAY_PAGE_SIZE)
	for si in range(show_n):
		var idx := base + si
		if _dragging and idx == _drag_from_tray_i:
			continue
		var sr := _tray_slot_rect(si)
		draw_rect(Rect2(sr.position + Vector2(2, 3), sr.size), Color(0, 0, 0, 0.35))
		_draw_piece_tex(sr, _tray[idx])
		var sel := (idx == _selected_tray_i)
		draw_rect(sr, Color(0.32, 0.96, 0.58) if sel else Color(0.84, 0.68, 0.28), false, 2.4 if sel else 1.2)

	var total_pages := maxi(1, (_tray.size() + TRAY_PAGE_SIZE - 1) / TRAY_PAGE_SIZE)
	draw_ui_btn(self, BTN_TRAY_PREV, "<", _tray_page > 0)
	draw_string(f, Vector2(468, 362), ConfigManager.t("mg_pz_page", "Стор. %d/%d") % [_tray_page + 1, total_pages], HORIZONTAL_ALIGNMENT_CENTER, 94, 13, Color(0.88, 0.85, 0.75))
	draw_ui_btn(self, BTN_TRAY_NEXT, ">", _tray_page < total_pages - 1)

	if _dragging:
		var cw := BOARD_SIZE.x / float(_cols)
		var ch := BOARD_SIZE.y / float(_rows)
		var dr := Rect2(_drag_pos - Vector2(cw, ch) * 0.5, Vector2(cw, ch))
		draw_rect(Rect2(dr.position + Vector2(4, 6), dr.size), Color(0, 0, 0, 0.45))
		_draw_piece_tex(dr, _drag_src)
		draw_rect(dr, Color(1.0, 0.90, 0.36), false, 2.2)

	for sp in _sparks:
		draw_circle(sp["pos"], 3.0, Color(1.0, 0.92, 0.35))

	draw_ui_btn(self, BTN_PREV, ConfigManager.t("mg_pz_prev", "< Картина"), true)
	draw_ui_btn(self, BTN_HINT, ConfigManager.t("mg_hint_h", "Підказка [H]"), _show_hint)
	draw_ui_btn(self, BTN_NEXT, ConfigManager.t("mg_next", "Далі ▶"), true)

	if _solved:
		draw_rect(Rect2(66, 150, 280, 74), Color(0.05, 0.14, 0.08, 0.90))
		draw_rect(Rect2(66, 150, 280, 74), Color(0.98, 0.84, 0.26), false, 2.5)
		draw_string(f, Vector2(74, 184), ConfigManager.t("mg_pz_banner_win", "ПАЗЛ ЗІБРАНО!"), HORIZONTAL_ALIGNMENT_CENTER, 264, 21, Color(1.0, 0.92, 0.38))
		draw_string(f, Vector2(74, 208), ConfigManager.t("mg_pz_banner_sub", "Клік — наступна картина"), HORIZONTAL_ALIGNMENT_CENTER, 264, 14, Color(0.88, 0.95, 0.88))


class _ArtPainter extends Control:
	var scene_idx: int = 0

	func _grad_v(y0: int, y1: int, c0: Color, c1: Color) -> void:
		for y in range(y0, y1, 5):
			var u := float(y - y0) / maxf(1.0, float(y1 - y0))
			draw_rect(Rect2(0, y, size.x, 6), c0.lerp(c1, u))

	func _stars(seed_step: float, max_y: float, cnt: int = 24) -> void:
		for i in range(cnt):
			var sx := fmod(float(i) * seed_step + 21.0, size.x)
			var sy := fmod(float(i) * (seed_step * 0.61) + 14.0, max_y)
			draw_circle(Vector2(sx, sy), 1.4 if i % 3 != 0 else 2.2, Color(0.96, 0.97, 1.0, 0.88))

	func _draw() -> void:
		var sz := size
		var r := Rect2(Vector2.ZERO, sz)
		match scene_idx:
			0: # Casino by Mirror Lake at Sunset
				_grad_v(0, 175, Color(0.16, 0.24, 0.56), Color(0.96, 0.52, 0.24))
				draw_circle(Vector2(275, 86), 34.0, Color(1.0, 0.90, 0.48))
				draw_colored_polygon(PackedVector2Array([Vector2(0, 175), Vector2(75, 76), Vector2(165, 175)]), Color(0.18, 0.20, 0.32))
				draw_colored_polygon(PackedVector2Array([Vector2(115, 175), Vector2(225, 58), Vector2(360, 175)]), Color(0.22, 0.24, 0.36))
				draw_colored_polygon(PackedVector2Array([Vector2(204, 80), Vector2(225, 58), Vector2(248, 82)]), Color(0.92, 0.95, 0.98))
				draw_rect(Rect2(0, 175, sz.x, 105), Color(0.10, 0.32, 0.52))
				draw_rect(Rect2(105, 130, 150, 48), Color(0.24, 0.14, 0.12))
				draw_rect(Rect2(118, 142, 32, 20), Color(1.0, 0.84, 0.36))
				draw_rect(Rect2(210, 142, 32, 20), Color(1.0, 0.84, 0.36))
				draw_rect(Rect2(166, 144, 28, 34), Color(0.94, 0.72, 0.22))
				for px in [38, 62, 298, 325]:
					draw_colored_polygon(PackedVector2Array([Vector2(px, 118), Vector2(px - 18, 178), Vector2(px + 18, 178)]), Color(0.08, 0.24, 0.12))
			1: # Race Car on Loop
				_grad_v(0, 195, Color(0.14, 0.24, 0.54), Color(0.76, 0.46, 0.34))
				draw_rect(Rect2(0, 195, sz.x, 85), Color(0.14, 0.36, 0.16))
				draw_arc(Vector2(180, 128), 66.0, 0.0, TAU, 36, Color(0.26, 0.28, 0.32), 18.0)
				draw_arc(Vector2(180, 128), 66.0, -0.4, 1.0, 12, Color(0.26, 0.88, 1.0), 4.0)
				draw_rect(Rect2(0, 186, sz.x, 14), Color(0.24, 0.26, 0.30))
				draw_rect(Rect2(164, 52, 34, 15), Color(0.14, 0.52, 0.98))
				draw_rect(Rect2(72, 172, 36, 15), Color(0.94, 0.22, 0.20))
				draw_circle(Vector2(290, 56), 22.0, Color(1.0, 0.88, 0.40))
			2: # Secret Vault Treasures
				draw_rect(r, Color(0.08, 0.10, 0.14))
				draw_circle(Vector2(105, 140), 76.0, Color(0.32, 0.36, 0.42))
				draw_circle(Vector2(105, 140), 62.0, Color(0.18, 0.22, 0.28))
				for by in range(4):
					for bx in range(4 - by):
						draw_rect(Rect2(195 + bx * 32 + by * 16, 224 - by * 18, 28, 14), Color(0.95, 0.76, 0.18))
						draw_rect(Rect2(195 + bx * 32 + by * 16, 224 - by * 18, 28, 14), Color(1.0, 0.94, 0.55), false, 1.2)
				draw_colored_polygon(PackedVector2Array([Vector2(265, 68), Vector2(302, 108), Vector2(265, 152), Vector2(228, 108)]), Color(0.18, 0.64, 1.0))
				draw_colored_polygon(PackedVector2Array([Vector2(265, 82), Vector2(286, 108), Vector2(265, 134), Vector2(244, 108)]), Color(0.55, 0.88, 1.0))
			3: # Aurora Observatory
				draw_rect(r, Color(0.03, 0.05, 0.14))
				_stars(73.0, 125.0, 22)
				for ax in range(0, 360, 12):
					var h := 46.0 + sin(float(ax) * 0.03) * 20.0
					draw_line(Vector2(ax, 125), Vector2(ax, 125.0 - h), Color(0.22, 0.94, 0.64, 0.36), 8.0)
				draw_circle(Vector2(74, 62), 20.0, Color(0.96, 0.94, 0.82))
				draw_colored_polygon(PackedVector2Array([Vector2(0, 210), Vector2(120, 120), Vector2(240, 210), Vector2(360, 140), Vector2(360, 280), Vector2(0, 280)]), Color(0.06, 0.10, 0.18))
				draw_rect(Rect2(215, 132, 74, 58), Color(0.28, 0.22, 0.18))
				draw_circle(Vector2(252, 132), 34.0, Color(0.58, 0.44, 0.22))
				draw_rect(Rect2(0, 210, sz.x, 70), Color(0.06, 0.14, 0.28))
			4: # West Hill Ferris Wheel
				_grad_v(0, 210, Color(0.18, 0.14, 0.34), Color(0.90, 0.48, 0.42))
				draw_colored_polygon(PackedVector2Array([Vector2(0, 220), Vector2(120, 188), Vector2(260, 205), Vector2(360, 178), Vector2(360, 280), Vector2(0, 280)]), Color(0.12, 0.26, 0.14))
				var wc := Vector2(180, 124)
				draw_line(wc, Vector2(126, 250), Color(0.45, 0.48, 0.56), 6.0)
				draw_line(wc, Vector2(234, 250), Color(0.45, 0.48, 0.56), 6.0)
				draw_arc(wc, 74.0, 0.0, TAU, 36, Color(0.92, 0.78, 0.32), 4.0)
				draw_arc(wc, 52.0, 0.0, TAU, 24, Color(0.75, 0.78, 0.85), 2.0)
				for ci in range(10):
					var ca := float(ci) * (TAU / 10.0)
					var pt := wc + Vector2(cos(ca), sin(ca)) * 74.0
					draw_line(wc, pt, Color(0.75, 0.75, 0.82), 1.5)
					draw_rect(Rect2(pt + Vector2(-7, 2), Vector2(14, 12)), Color.from_hsv(float(ci) / 10.0, 0.82, 0.95))
			5: # Underground Horror Labyrinth
				draw_rect(r, Color(0.04, 0.04, 0.06))
				draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(125, 86), Vector2(125, 205), Vector2(0, 280)]), Color(0.15, 0.13, 0.14))
				draw_colored_polygon(PackedVector2Array([Vector2(360, 0), Vector2(235, 86), Vector2(235, 205), Vector2(360, 280)]), Color(0.13, 0.11, 0.12))
				draw_colored_polygon(PackedVector2Array([Vector2(0, 280), Vector2(125, 205), Vector2(235, 205), Vector2(360, 280)]), Color(0.10, 0.10, 0.12))
				draw_circle(Vector2(180, 145), 34.0, Color(0.55, 0.12, 0.78, 0.45))
				draw_circle(Vector2(180, 145), 20.0, Color(0.24, 0.88, 0.96, 0.85))
				for tx in [62.0, 298.0]:
					draw_circle(Vector2(tx, 96), 24.0, Color(1.0, 0.48, 0.14, 0.35))
					draw_circle(Vector2(tx, 96), 7.0, Color(1.0, 0.76, 0.28))
				for ex in [172, 188]:
					draw_circle(Vector2(ex, 178), 3.2, Color(1.0, 0.16, 0.12))
			6: # Grand Casino Hall Interior
				draw_rect(r, Color(0.22, 0.12, 0.10))
				draw_rect(Rect2(0, 190, sz.x, 90), Color(0.42, 0.24, 0.12))
				draw_rect(Rect2(130, 190, 100, 90), Color(0.56, 0.08, 0.10))
				draw_circle(Vector2(180, 48), 24.0, Color(1.0, 0.86, 0.44, 0.42))
				draw_rect(Rect2(144, 34, 72, 16), Color(0.95, 0.78, 0.28))
				for fx in [42, 136, 232]:
					draw_rect(Rect2(fx, 88, 86, 66), Color(0.84, 0.68, 0.24))
					draw_rect(Rect2(fx + 6, 94, 74, 54), Color(0.12, 0.34, 0.56))
			7: # Falcon over Canyon
				_grad_v(0, 165, Color(0.22, 0.54, 0.88), Color(0.98, 0.76, 0.44))
				draw_circle(Vector2(290, 62), 26.0, Color(1.0, 0.94, 0.66))
				draw_colored_polygon(PackedVector2Array([Vector2(0, 280), Vector2(0, 95), Vector2(140, 175), Vector2(96, 280)]), Color(0.62, 0.26, 0.16))
				draw_colored_polygon(PackedVector2Array([Vector2(360, 280), Vector2(360, 82), Vector2(215, 172), Vector2(265, 280)]), Color(0.54, 0.22, 0.14))
				draw_colored_polygon(PackedVector2Array([Vector2(135, 280), Vector2(170, 185), Vector2(195, 185), Vector2(235, 280)]), Color(0.14, 0.48, 0.74))
				draw_colored_polygon(PackedVector2Array([Vector2(118, 92), Vector2(168, 110), Vector2(232, 86), Vector2(174, 126)]), Color(0.22, 0.14, 0.10))
				draw_circle(Vector2(174, 114), 8.0, Color(0.95, 0.74, 0.28))
			8: # Cosmic Space Arcade
				draw_rect(r, Color(0.02, 0.03, 0.09))
				_stars(57.0, 270.0, 38)
				draw_circle(Vector2(92, 88), 38.0, Color(0.76, 0.34, 0.88, 0.30))
				draw_circle(Vector2(256, 92), 30.0, Color(0.92, 0.66, 0.34))
				draw_arc(Vector2(256, 92), 48.0, -0.3, PI + 0.3, 24, Color(0.86, 0.78, 0.56), 5.0)
				draw_colored_polygon(PackedVector2Array([Vector2(180, 178), Vector2(210, 240), Vector2(150, 240)]), Color(0.22, 0.78, 0.96))
				draw_line(Vector2(180, 165), Vector2(180, 105), Color(0.32, 1.0, 0.54), 4.0)
				draw_rect(Rect2(146, 56, 22, 16), Color(0.96, 0.26, 0.32))
				draw_rect(Rect2(192, 68, 22, 16), Color(0.32, 0.92, 0.44))
			9: # Deer at Dawn Waterfall
				_grad_v(0, 170, Color(0.24, 0.34, 0.58), Color(0.98, 0.72, 0.54))
				draw_rect(Rect2(0, 170, sz.x, 110), Color(0.14, 0.38, 0.18))
				draw_rect(Rect2(230, 140, 56, 140), Color(0.36, 0.68, 0.92))
				draw_rect(Rect2(0, 232, sz.x, 48), Color(0.16, 0.46, 0.68))
				for tx in [32, 68, 108, 318]:
					draw_colored_polygon(PackedVector2Array([Vector2(tx, 92), Vector2(tx - 24, 185), Vector2(tx + 24, 185)]), Color(0.08, 0.24, 0.12))
				draw_rect(Rect2(138, 184, 38, 20), Color(0.68, 0.44, 0.24))
				draw_rect(Rect2(168, 162, 14, 24), Color(0.68, 0.44, 0.24))
				draw_line(Vector2(174, 162), Vector2(162, 144), Color(0.82, 0.72, 0.54), 2.5)
				draw_line(Vector2(174, 162), Vector2(188, 144), Color(0.82, 0.72, 0.54), 2.5)
			10: # Royal Chessboard
				draw_rect(r, Color(0.10, 0.08, 0.08))
				for cy in range(6):
					for cx in range(8):
						var light := (cx + cy) % 2 == 0
						draw_rect(Rect2(24 + cx * 39, 102 + cy * 28, 39, 28), Color(0.86, 0.80, 0.68) if light else Color(0.24, 0.18, 0.14))
				draw_rect(Rect2(126, 54, 34, 88), Color(0.96, 0.82, 0.30))
				draw_circle(Vector2(143, 52), 12.0, Color(1.0, 0.90, 0.45))
				draw_rect(Rect2(214, 62, 34, 80), Color(0.18, 0.20, 0.26))
				draw_circle(Vector2(231, 60), 12.0, Color(0.42, 0.46, 0.56))
			11: # Cyber Python 3D
				draw_rect(r, Color(0.04, 0.06, 0.14))
				for gx in range(0, 361, 30):
					draw_line(Vector2(gx, 0), Vector2(gx, 280), Color(0.10, 0.32, 0.46, 0.45), 1.0)
				for gy in range(0, 281, 28):
					draw_line(Vector2(0, gy), Vector2(360, gy), Color(0.10, 0.32, 0.46, 0.45), 1.0)
				for i in range(9):
					var t := float(i) * 0.55
					var sp := Vector2(70 + i * 28, 150 + sin(t) * 44)
					draw_circle(sp, 16.0 - float(i) * 0.6, Color(0.16, 0.92, 0.48))
				draw_circle(Vector2(70, 150), 20.0, Color(0.22, 0.98, 0.56))
				draw_circle(Vector2(298, 102), 14.0, Color(1.0, 0.84, 0.22))
			12: # Thunderstorm over Alps
				_grad_v(0, 185, Color(0.06, 0.08, 0.16), Color(0.22, 0.28, 0.42))
				draw_polyline(PackedVector2Array([Vector2(210, 12), Vector2(182, 66), Vector2(216, 78), Vector2(174, 150)]), Color(0.90, 0.96, 1.0), 4.0)
				draw_colored_polygon(PackedVector2Array([Vector2(0, 210), Vector2(110, 96), Vector2(215, 210), Vector2(310, 88), Vector2(360, 210), Vector2(360, 280), Vector2(0, 280)]), Color(0.12, 0.14, 0.22))
				for ri in range(28):
					var rx := fmod(float(ri) * 53.0, sz.x)
					var ry := fmod(float(ri) * 37.0, sz.y)
					draw_line(Vector2(rx, ry), Vector2(rx - 8, ry + 18), Color(0.65, 0.78, 0.96, 0.45), 1.5)
			13: # Tank Assault
				draw_rect(r, Color(0.16, 0.14, 0.12))
				for by in range(4):
					for bx in range(5):
						draw_rect(Rect2(138 + bx * 18, 86 + by * 14, 16, 12), Color(0.72, 0.26, 0.16))
				draw_rect(Rect2(54, 178, 44, 28), Color(0.22, 0.76, 0.34))
				draw_rect(Rect2(72, 152, 8, 28), Color(0.32, 0.86, 0.44))
				draw_rect(Rect2(256, 72, 44, 28), Color(0.88, 0.22, 0.24))
				draw_rect(Rect2(274, 96, 8, 28), Color(0.95, 0.32, 0.32))
				draw_circle(Vector2(182, 128), 24.0, Color(1.0, 0.56, 0.14, 0.82))
				draw_circle(Vector2(182, 128), 12.0, Color(1.0, 0.94, 0.44))
			14: # Desert Pyramid & Stars
				_grad_v(0, 178, Color(0.10, 0.10, 0.30), Color(0.88, 0.46, 0.24))
				_stars(63.0, 110.0, 18)
				draw_rect(Rect2(0, 178, sz.x, 102), Color(0.82, 0.62, 0.30))
				draw_colored_polygon(PackedVector2Array([Vector2(70, 210), Vector2(180, 74), Vector2(210, 210)]), Color(0.88, 0.70, 0.34))
				draw_colored_polygon(PackedVector2Array([Vector2(180, 74), Vector2(292, 210), Vector2(210, 210)]), Color(0.64, 0.46, 0.20))
				draw_circle(Vector2(296, 62), 20.0, Color(1.0, 0.88, 0.46))
			_: # 15: Quantum Citadel
				_grad_v(0, 280, Color(0.06, 0.04, 0.18), Color(0.18, 0.08, 0.32))
				_stars(83.0, 260.0, 32)
				draw_circle(Vector2(180, 116), 56.0, Color(0.26, 0.86, 1.0, 0.32))
				draw_arc(Vector2(180, 116), 56.0, 0.0, TAU, 36, Color(0.38, 0.96, 1.0), 4.0)
				draw_rect(Rect2(96, 184, 168, 28), Color(0.32, 0.24, 0.52))
				draw_rect(Rect2(138, 122, 84, 62), Color(0.46, 0.34, 0.68))
				draw_colored_polygon(PackedVector2Array([Vector2(180, 62), Vector2(204, 92), Vector2(180, 124), Vector2(156, 92)]), Color(1.0, 0.86, 0.34))
