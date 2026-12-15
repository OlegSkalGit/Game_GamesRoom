extends MinigameBase

const PALETTE := [
	{"name": "Черв.", "col": Color(0.92, 0.22, 0.22)},
	{"name": "Син.", "col": Color(0.22, 0.54, 0.96)},
	{"name": "Зел.", "col": Color(0.20, 0.82, 0.40)},
	{"name": "Жовт.", "col": Color(0.96, 0.82, 0.16)},
	{"name": "Фіол.", "col": Color(0.68, 0.30, 0.92)},
	{"name": "Пом.", "col": Color(0.96, 0.52, 0.14)},
	{"name": "Бірюз.", "col": Color(0.18, 0.88, 0.88)},
	{"name": "Рож.", "col": Color(0.96, 0.38, 0.72)}
]
const LEVELS := [
	{"len": 4, "cols": 6, "tries": 10},
	{"len": 4, "cols": 7, "tries": 10},
	{"len": 4, "cols": 8, "tries": 10},
	{"len": 5, "cols": 6, "tries": 10},
	{"len": 5, "cols": 7, "tries": 10},
	{"len": 5, "cols": 8, "tries": 11},
	{"len": 6, "cols": 6, "tries": 11},
	{"len": 6, "cols": 8, "tries": 12},
	{"len": 4, "cols": 6, "tries": 5, "secret": [2, 3, 5, 2], "clues": [{"g": [2, 3, 2, 2], "exact": 3, "near": 0}, {"g": [0, 2, 5, 3], "exact": 1, "near": 2}, {"g": [0, 2, 5, 4], "exact": 1, "near": 1}, {"g": [3, 4, 2, 2], "exact": 1, "near": 2}]},
	{"len": 4, "cols": 7, "tries": 5, "secret": [1, 2, 0, 2], "clues": [{"g": [0, 2, 5, 2], "exact": 2, "near": 1}, {"g": [1, 1, 0, 5], "exact": 2, "near": 0}, {"g": [0, 0, 1, 2], "exact": 1, "near": 2}, {"g": [2, 2, 0, 1], "exact": 2, "near": 2}]},
	{"len": 4, "cols": 8, "tries": 5, "secret": [0, 6, 3, 2], "clues": [{"g": [0, 6, 3, 5], "exact": 3, "near": 0}, {"g": [4, 2, 6, 2], "exact": 1, "near": 1}, {"g": [7, 6, 2, 4], "exact": 1, "near": 1}, {"g": [1, 6, 7, 3], "exact": 1, "near": 1}, {"g": [6, 6, 0, 7], "exact": 1, "near": 1}]},
	{"len": 5, "cols": 6, "tries": 5, "secret": [5, 1, 5, 2, 0], "clues": [{"g": [5, 5, 0, 2, 1], "exact": 2, "near": 3}, {"g": [2, 1, 3, 0, 0], "exact": 2, "near": 1}, {"g": [1, 3, 3, 0, 0], "exact": 1, "near": 1}, {"g": [1, 4, 2, 2, 1], "exact": 1, "near": 1}, {"g": [2, 4, 5, 1, 2], "exact": 1, "near": 2}]},
	{"len": 5, "cols": 7, "tries": 6, "secret": [3, 3, 5, 3, 3], "clues": [{"g": [6, 2, 2, 1, 4], "exact": 0, "near": 0}, {"g": [1, 3, 5, 3, 1], "exact": 3, "near": 0}, {"g": [5, 2, 0, 3, 3], "exact": 2, "near": 1}, {"g": [4, 5, 4, 3, 6], "exact": 1, "near": 1}, {"g": [1, 3, 0, 2, 5], "exact": 1, "near": 1}]},
	{"len": 5, "cols": 8, "tries": 6, "secret": [4, 1, 6, 1, 7], "clues": [{"g": [4, 1, 2, 1, 6], "exact": 3, "near": 1}, {"g": [5, 4, 6, 7, 7], "exact": 2, "near": 1}, {"g": [1, 4, 6, 7, 5], "exact": 1, "near": 3}, {"g": [5, 1, 7, 6, 3], "exact": 1, "near": 2}, {"g": [5, 1, 0, 3, 1], "exact": 1, "near": 1}, {"g": [2, 2, 7, 1, 1], "exact": 1, "near": 2}]},
	{"len": 6, "cols": 6, "tries": 6, "secret": [4, 1, 5, 0, 2, 4], "clues": [{"g": [0, 1, 2, 4, 5, 4], "exact": 2, "near": 4}, {"g": [4, 5, 1, 0, 2, 1], "exact": 3, "near": 2}, {"g": [3, 1, 5, 4, 2, 4], "exact": 4, "near": 1}, {"g": [1, 4, 0, 5, 4, 2], "exact": 0, "near": 6}, {"g": [4, 0, 5, 1, 2, 3], "exact": 3, "near": 2}]},
	{"len": 6, "cols": 7, "tries": 6, "secret": [6, 2, 0, 5, 1, 3], "clues": [{"g": [2, 6, 0, 5, 3, 1], "exact": 2, "near": 4}, {"g": [6, 0, 2, 1, 5, 3], "exact": 2, "near": 4}, {"g": [5, 2, 6, 0, 1, 3], "exact": 3, "near": 3}, {"g": [1, 2, 0, 6, 5, 4], "exact": 2, "near": 3}, {"g": [6, 2, 4, 5, 0, 3], "exact": 4, "near": 1}]},
	{"len": 6, "cols": 7, "tries": 6, "secret": [2, 6, 4, 2, 0, 5], "clues": [{"g": [6, 2, 4, 0, 2, 5], "exact": 2, "near": 4}, {"g": [2, 4, 6, 2, 5, 0], "exact": 2, "near": 4}, {"g": [0, 6, 2, 4, 2, 5], "exact": 2, "near": 4}, {"g": [2, 5, 4, 1, 0, 6], "exact": 3, "near": 2}, {"g": [4, 6, 2, 2, 5, 0], "exact": 2, "near": 4}]},
	{"len": 6, "cols": 8, "tries": 6, "secret": [7, 3, 1, 5, 7, 2], "clues": [{"g": [3, 7, 1, 5, 2, 7], "exact": 2, "near": 4}, {"g": [7, 1, 3, 7, 5, 2], "exact": 2, "near": 4}, {"g": [5, 3, 7, 1, 2, 7], "exact": 1, "near": 5}, {"g": [7, 3, 0, 5, 6, 2], "exact": 4, "near": 0}, {"g": [2, 3, 1, 7, 5, 7], "exact": 2, "near": 4}]}
]

const BTN_CHECK := Rect2(422, 330, 192, 40)
const BTN_CLEAR := Rect2(422, 282, 192, 38)
const BTN_PREV := Rect2(422, 240, 92, 32)
const BTN_NEXT := Rect2(522, 240, 92, 32)

var _lvl: int = 0
var _code_len: int = 4
var _num_cols: int = 6
var _max_tries: int = 10
var _secret: Array = []
var _clues: Array = []
var _cur_guess: Array = []
var _history: Array = []
var _won: bool = false
var _solved_lvls: Dictionary = {}
var _anim_t: float = 0.0


func get_game_title() -> String:
	return ConfigManager.t("g_codelock", "Кодозамок")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_codelock", "1..8 або Миша — вибір кольору | Enter/Пробіл — перевірити | PgUp/PgDn — 18 замків | R — знову")


func reset_game() -> void:
	_lvl = clampi(_lvl, 0, LEVELS.size() - 1)
	var sp: Dictionary = LEVELS[_lvl]
	_code_len = int(sp["len"])
	_num_cols = int(sp["cols"])
	_max_tries = int(sp["tries"])
	_secret.clear()
	_clues.clear()
	_cur_guess.clear()
	if sp.has("secret"):
		for sv in (sp["secret"] as Array):
			_secret.append(int(sv))
		for cl: Dictionary in (sp.get("clues", []) as Array):
			_clues.append({"g": (cl["g"] as Array).duplicate(), "exact": int(cl["exact"]), "near": int(cl["near"])})
	else:
		for _i in range(_code_len):
			_secret.append(randi() % _num_cols)
	for _i in range(_code_len):
		_cur_guess.append(-1)
	_history.clear()
	_won = false
	super.reset_game()
	status_changed.emit(ConfigManager.t("mg_cl_start", "Замок %d/%d (%d фішок, %d кол.) | Спроб: 0/%d") % [_lvl + 1, LEVELS.size(), _code_len, _num_cols, _max_tries])
	queue_redraw()


func _on_state_restored() -> void:
	_lvl = clampi(_lvl, 0, LEVELS.size() - 1)
	var sp: Dictionary = LEVELS[_lvl]
	var exp_len := int(sp["len"])
	var exp_cols := int(sp["cols"])
	if _code_len != exp_len or _num_cols != exp_cols or _secret.size() != exp_len or _cur_guess.size() != exp_len:
		reset_game()
		return
	status_changed.emit(ConfigManager.t("mg_cl_start", "Замок %d/%d (%d фішок, %d кол.) | Спроб: 0/%d") % [_lvl + 1, LEVELS.size(), _code_len, _num_cols, _max_tries])


func _push_color(ci: int) -> void:
	if game_over or _won or ci >= _num_cols:
		return
	for i in range(_code_len):
		if int(_cur_guess[i]) == -1:
			_cur_guess[i] = ci
			AudioSfx.play_ui_click()
			queue_redraw()
			return


func _pop_color() -> void:
	if game_over or _won:
		return
	for i in range(_code_len - 1, -1, -1):
		if int(_cur_guess[i]) != -1:
			_cur_guess[i] = -1
			AudioSfx.play_switch()
			queue_redraw()
			return


func _submit_guess() -> void:
	if game_over or _won:
		return
	if -1 in _cur_guess:
		AudioSfx.play_brick_bump()
		return

	var exact := 0
	var s_used: Array = []; s_used.resize(_code_len); s_used.fill(false)
	var g_used: Array = []; g_used.resize(_code_len); g_used.fill(false)
	for i in range(_code_len):
		if int(_cur_guess[i]) == int(_secret[i]):
			exact += 1; s_used[i] = true; g_used[i] = true
	var near := 0
	for i in range(_code_len):
		if bool(g_used[i]): continue
		for j in range(_code_len):
			if not bool(s_used[j]) and int(_cur_guess[i]) == int(_secret[j]):
				near += 1; s_used[j] = true; break

	_history.append({"g": _cur_guess.duplicate(), "exact": exact, "near": near})
	for i in range(_code_len):
		_cur_guess[i] = -1

	if exact == _code_len:
		_won = true
		game_over = true
		_solved_lvls[_lvl] = true
		add_score(maxi(150, 1000 + _lvl * 150 - (_history.size() - 1) * 75))
		AudioSfx.play_fanfare()
		status_changed.emit(ConfigManager.t("mg_cl_win", "ЗАМОК #%d ВІДКРИТО за %d спроб!") % [_lvl + 1, _history.size()])
	elif _history.size() >= _max_tries:
		game_over = true
		AudioSfx.play_hit()
		status_changed.emit(ConfigManager.t("mg_cl_lose", "Спроби вичерпано! Код відкрито нижче | R — знову"))
	else:
		AudioSfx.play_coin() if exact > 0 else AudioSfx.play_paddle_hit(0.0)
		status_changed.emit(ConfigManager.t("mg_cl_step", "Точно: %d | Не на місці: %d (Спроба %d/%d)") % [exact, near, _history.size(), _max_tries])
	queue_redraw()


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEDOWN:
		_lvl = (_lvl + 1) % LEVELS.size(); reset_game(); return
	elif phys_key == KEY_PAGEUP:
		_lvl = posmod(_lvl - 1, LEVELS.size()); reset_game(); return
	if _won and (phys_key == KEY_ENTER or phys_key == KEY_KP_ENTER or phys_key == KEY_SPACE):
		_lvl = (_lvl + 1) % LEVELS.size(); reset_game(); return
	if phys_key >= KEY_1 and phys_key <= KEY_8:
		_push_color(phys_key - KEY_1)
	elif phys_key >= KEY_KP_1 and phys_key <= KEY_KP_8:
		_push_color(phys_key - KEY_KP_1)
	elif phys_key == KEY_BACKSPACE:
		_pop_color()
	elif phys_key == KEY_ENTER or phys_key == KEY_KP_ENTER or phys_key == KEY_SPACE:
		_submit_guess()


func on_mouse_click(pos: Vector2) -> void:
	if BTN_CHECK.has_point(pos): _submit_guess(); return
	if BTN_CLEAR.has_point(pos): _pop_color(); return
	if BTN_PREV.has_point(pos): _lvl = posmod(_lvl - 1, LEVELS.size()); reset_game(); return
	if BTN_NEXT.has_point(pos): _lvl = (_lvl + 1) % LEVELS.size(); reset_game(); return
	for ci in range(_num_cols):
		var cpos := Vector2(448.0 + float(ci % 4) * 46.0, 118.0 + float(ci / 4) * 52.0)
		if pos.distance_to(cpos) <= 20.0:
			_push_color(ci); return
	var step_x := minf(48.0, 260.0 / float(_code_len))
	for i in range(_code_len):
		var gpos := Vector2(70.0 + float(i) * step_x, 353.0)
		if pos.distance_to(gpos) <= 18.0 and not game_over:
			_cur_guess[i] = (int(_cur_guess[i]) + 1) % _num_cols
			AudioSfx.play_ui_click(); queue_redraw(); return


func on_right_click(pos: Vector2) -> void:
	if game_over:
		return
	var step_x := minf(48.0, 260.0 / float(_code_len))
	for i in range(_code_len):
		var gpos := Vector2(70.0 + float(i) * step_x, 353.0)
		if pos.distance_to(gpos) <= 18.0:
			_cur_guess[i] = -1
			AudioSfx.play_switch(); queue_redraw(); return


func step_game(delta: float) -> void:
	_anim_t += delta


func _draw() -> void:
	MinigameBase.draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.08, 0.10, 0.14), Color(0.03, 0.04, 0.07))
	var f := ConfigManager.get_ui_font()

	# Vault Left Panel (brushed steel housing)
	var left_r := Rect2(22, 16, 380, 306)
	draw_rect(Rect2(left_r.position + Vector2(3, 4), left_r.size), Color(0, 0, 0, 0.48))
	MinigameBase.draw_bg_gradient(self, left_r, Color(0.13, 0.16, 0.22), Color(0.08, 0.10, 0.15))
	draw_rect(left_r, Color(0.54, 0.62, 0.72), false, 1.8)
	# Steel corner rivets
	for rv in [Vector2(30, 24), Vector2(394, 24), Vector2(30, 314), Vector2(394, 314)]:
		MinigameBase.draw_gloss_orb(self, rv, 3.2, Color(0.56, 0.62, 0.70), Vector2.ZERO)

	var total_rows := _clues.size() + _max_tries
	var row_h := minf(26.0, 286.0 / float(maxi(total_rows, 1)))
	var col_step := minf(34.0, 180.0 / float(_code_len))
	var peg_r := clampf(row_h * 0.36, 6.8, 9.8)

	for ri in range(total_rows):
		var y := 30.0 + float(ri) * row_h
		var is_clue := ri < _clues.size()
		var hist_i := ri - _clues.size()
		var has_row := is_clue or (hist_i >= 0 and hist_i < _history.size())
		if is_clue:
			draw_rect(Rect2(28, y - row_h * 0.44, 368, row_h * 0.88), Color(0.24, 0.20, 0.10, 0.42))
			draw_string(f, Vector2(32, y + 5), "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.84, 0.30))
		else:
			if hist_i == _history.size() and not game_over:
				draw_rect(Rect2(28, y - row_h * 0.44, 368, row_h * 0.88), Color(0.18, 0.32, 0.46, 0.25))
			draw_string(f, Vector2(32, y + 5), "%2d." % (hist_i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.62, 0.68, 0.76))
		var row_data: Dictionary = _clues[ri] if is_clue else (_history[hist_i] if has_row else {})
		for i in range(_code_len):
			var p := Vector2(74.0 + float(i) * col_step, y)
			if has_row:
				var c_col: Color = PALETTE[int((row_data["g"] as Array)[i]) % PALETTE.size()]["col"]
				MinigameBase.draw_gloss_orb(self, p, peg_r, c_col, Vector2(1.0, 1.5))
			else:
				draw_circle(p, peg_r * 0.82, Color(0.14, 0.17, 0.23))
				draw_arc(p, peg_r * 0.82, 0.0, TAU, 14, Color(0.26, 0.31, 0.40), 1.0)
		if has_row:
			var ex := int(row_data["exact"]); var nr := int(row_data["near"])
			var dot_step := minf(18.0, 118.0 / float(_code_len))
			for k in range(_code_len):
				var kp := Vector2(274.0 + float(k) * dot_step, y)
				if k < ex:
					draw_circle(kp, 7.2, Color(0.22, 0.96, 0.48, 0.22))
					MinigameBase.draw_gloss_orb(self, kp, 5.2, Color(0.20, 0.92, 0.46), Vector2.ZERO)
				elif k < ex + nr:
					draw_circle(kp, 7.2, Color(0.98, 0.84, 0.20, 0.22))
					MinigameBase.draw_gloss_orb(self, kp, 5.2, Color(0.98, 0.82, 0.18), Vector2.ZERO)
				else:
					draw_circle(kp, 3.6, Color(0.22, 0.26, 0.34))

	# Bottom Input / Secret Reveal Tray
	var tray_r := Rect2(22, 330, 380, 48)
	MinigameBase.draw_bevel_rect(self, tray_r, Color(0.14, 0.18, 0.25), Color(0.84, 0.68, 0.28) if game_over else Color(0.42, 0.50, 0.62), 0.20)
	var g_step := minf(48.0, 260.0 / float(_code_len))
	for i in range(_code_len):
		var gp := Vector2(70.0 + float(i) * g_step, 354.0)
		if game_over and _secret.size() == _code_len:
			MinigameBase.draw_gloss_orb(self, gp, 15.0, PALETTE[int(_secret[i]) % PALETTE.size()]["col"], Vector2(1.5, 2.0))
			draw_arc(gp, 16.5, 0.0, TAU, 18, Color(0.32, 0.98, 0.56) if _won else Color(0.98, 0.78, 0.26), 1.6)
		elif int(_cur_guess[i]) >= 0:
			MinigameBase.draw_gloss_orb(self, gp, 15.0, PALETTE[int(_cur_guess[i]) % PALETTE.size()]["col"], Vector2(1.5, 2.0))
		else:
			draw_circle(gp, 15.0, Color(0.16, 0.20, 0.28))
			draw_arc(gp, 15.0, 0.0, TAU, 18, Color(0.38, 0.45, 0.58), 1.4)
			draw_string(f, gp + Vector2(-6, 5), "?", HORIZONTAL_ALIGNMENT_CENTER, 12, 13, Color(0.82, 0.88, 0.96))

	# Right Steel Keypad Panel
	var rpanel := Rect2(414, 16, 208, 362)
	draw_rect(Rect2(rpanel.position + Vector2(3, 4), rpanel.size), Color(0, 0, 0, 0.42))
	MinigameBase.draw_bg_gradient(self, rpanel, Color(0.12, 0.15, 0.21), Color(0.07, 0.09, 0.14))
	draw_rect(rpanel, Color(0.76, 0.62, 0.28), false, 1.8)

	var star := " ★" if _solved_lvls.has(_lvl) else ""
	MinigameBase.draw_shadow_string(self, f, Vector2(420, 44), (ConfigManager.t("mg_cl_hdr", "ЗАМОК %d/%d  |  1..%d") % [_lvl + 1, LEVELS.size(), _num_cols]) + star, HORIZONTAL_ALIGNMENT_CENTER, 196, 14, Color(0.98, 0.86, 0.36))
	draw_string(f, Vector2(420, 68), ConfigManager.t("mg_cl_legend", "Зелен.=точн | Жовт.=інше"), HORIZONTAL_ALIGNMENT_CENTER, 196, 12, Color(0.76, 0.84, 0.86))
	for ci in range(_num_cols):
		var cpos := Vector2(448.0 + float(ci % 4) * 46.0, 118.0 + float(ci / 4) * 52.0)
		MinigameBase.draw_gloss_orb(self, cpos, 17.5, PALETTE[ci]["col"], Vector2(1.5, 2.5))
		draw_arc(cpos, 17.5, 0.0, TAU, 20, Color(1, 1, 1, 0.28), 1.2)
		MinigameBase.draw_shadow_string(self, f, cpos + Vector2(-9, 5), str(ci + 1), HORIZONTAL_ALIGNMENT_CENTER, 18, 13, Color.WHITE)

	draw_ui_btn(self, BTN_PREV, ConfigManager.t("mg_cl_prev", "◀ Замок"), true, Color(0.82, 0.66, 0.28))
	draw_ui_btn(self, BTN_NEXT, ConfigManager.t("mg_next", "Далі ▶"), true, Color(0.28, 0.86, 0.56) if _won else Color(0.82, 0.66, 0.28))
	draw_ui_btn(self, BTN_CLEAR, ConfigManager.t("mg_cl_clear", "Стерти [Bksp]"), not game_over, Color(0.86, 0.56, 0.24))
	draw_ui_btn(self, BTN_CHECK, ConfigManager.t("mg_cl_check", "Перевірити [Enter]"), not (-1 in _cur_guess) and not game_over, Color(0.24, 0.90, 0.48))

	MinigameBase.draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.24)
	if _won:
		draw_game_over_banner(ConfigManager.t("mg_banner_win", "VICTORY! — [R] Play again"))
	elif game_over:
		draw_game_over_banner()
