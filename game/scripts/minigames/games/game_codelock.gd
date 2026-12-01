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
	{"len": 6, "cols": 8, "tries": 12}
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
var _cur_guess: Array = []
var _history: Array = []
var _won: bool = false


func get_game_title() -> String:
	return "Кодовий замок"


func get_controls_hint() -> String:
	return "1..8 або Миша — вибір кольору | Enter/Пробіл — перевірити | PgUp/PgDn — 8 замків | R — знову"


func reset_game() -> void:
	_lvl = clampi(_lvl, 0, LEVELS.size() - 1)
	var sp: Dictionary = LEVELS[_lvl]
	_code_len = int(sp["len"])
	_num_cols = int(sp["cols"])
	_max_tries = int(sp["tries"])
	_secret.clear()
	_cur_guess.clear()
	for _i in range(_code_len):
		_secret.append(randi() % _num_cols)
		_cur_guess.append(-1)
	_history.clear()
	_won = false
	super.reset_game()
	status_changed.emit("Замок %d/%d (%d фішок, %d кол.) | Спроб: 0/%d" % [_lvl + 1, LEVELS.size(), _code_len, _num_cols, _max_tries])
	queue_redraw()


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
		add_score(1000 + _lvl * 150 - (_history.size() - 1) * 75)
		AudioSfx.play_fanfare()
		status_changed.emit("ЗАМОК #%d ВІДКРИТО за %d спроб!" % [_lvl + 1, _history.size()])
	elif _history.size() >= _max_tries:
		game_over = true
		AudioSfx.play_hit()
		status_changed.emit("Спроби вичерпано! Код відкрито нижче | R — знову")
	else:
		AudioSfx.play_coin() if exact > 0 else AudioSfx.play_paddle_hit(0.0)
		status_changed.emit("Точно: %d | Не на місці: %d (Спроба %d/%d)" % [exact, near, _history.size(), _max_tries])
	queue_redraw()


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEDOWN:
		_lvl = (_lvl + 1) % LEVELS.size(); reset_game(); return
	elif phys_key == KEY_PAGEUP:
		_lvl = posmod(_lvl - 1, LEVELS.size()); reset_game(); return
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
		var cpos := Vector2(448.0 + float(ci % 4) * 46.0, 114.0 + float(ci / 4) * 52.0)
		if pos.distance_to(cpos) <= 20.0:
			_push_color(ci); return
	var step_x := minf(48.0, 260.0 / float(_code_len))
	for i in range(_code_len):
		var gpos := Vector2(70.0 + float(i) * step_x, 353.0)
		if pos.distance_to(gpos) <= 18.0 and not game_over:
			_cur_guess[i] = (int(_cur_guess[i]) + 1) % _num_cols
			AudioSfx.play_ui_click(); queue_redraw(); return


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.07, 0.08, 0.11))
	draw_rect(Rect2(24, 16, 376, 306), Color(0.11, 0.13, 0.18))
	draw_rect(Rect2(24, 16, 376, 306), Color(0.32, 0.38, 0.48), false, 1.5)
	var f := ConfigManager.get_ui_font()

	var row_h := minf(28.0, 286.0 / float(_max_tries))
	var col_step := minf(36.0, 180.0 / float(_code_len))
	for ri in range(_max_tries):
		var y := 32.0 + float(ri) * row_h
		draw_string(f, Vector2(32, y + 6), "%2d." % (ri + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.60, 0.68))
		var has_row := ri < _history.size()
		for i in range(_code_len):
			var p := Vector2(74.0 + float(i) * col_step, y)
			if has_row:
				draw_circle(p, 9.5, PALETTE[int(_history[ri]["g"][i])]["col"])
			else:
				draw_circle(p, 8.5, Color(0.18, 0.21, 0.28))
		if has_row:
			var ex := int(_history[ri]["exact"]); var nr := int(_history[ri]["near"])
			var dot_step := minf(18.0, 118.0 / float(_code_len))
			for k in range(_code_len):
				var kp := Vector2(274.0 + float(k) * dot_step, y)
				if k < ex: draw_circle(kp, 5.5, Color(0.22, 0.90, 0.44))
				elif k < ex + nr: draw_circle(kp, 5.5, Color(0.96, 0.80, 0.18))
				else: draw_circle(kp, 3.8, Color(0.25, 0.28, 0.34))

	draw_rect(Rect2(24, 330, 376, 46), Color(0.14, 0.18, 0.24))
	var g_step := minf(48.0, 260.0 / float(_code_len))
	for i in range(_code_len):
		var gp := Vector2(70.0 + float(i) * g_step, 353.0)
		if game_over and _secret.size() == _code_len:
			draw_circle(gp, 15.0, PALETTE[int(_secret[i])]["col"])
		elif int(_cur_guess[i]) >= 0:
			draw_circle(gp, 15.0, PALETTE[int(_cur_guess[i])]["col"])
		else:
			draw_circle(gp, 15.0, Color(0.22, 0.26, 0.34))
			draw_string(f, gp + Vector2(-6, 5), "?", HORIZONTAL_ALIGNMENT_CENTER, 12, 13, Color.WHITE)

	draw_string(f, Vector2(420, 42), "ЗАМОК %d/%d  |  1..%d" % [_lvl + 1, LEVELS.size(), _num_cols], HORIZONTAL_ALIGNMENT_CENTER, 196, 15, Color(0.98, 0.86, 0.36))
	draw_string(f, Vector2(420, 66), "Зелен.=точн | Жовт.=інше", HORIZONTAL_ALIGNMENT_CENTER, 196, 12, Color(0.75, 0.82, 0.80))
	for ci in range(_num_cols):
		var cpos := Vector2(448.0 + float(ci % 4) * 46.0, 114.0 + float(ci / 4) * 52.0)
		draw_circle(cpos, 17.5, PALETTE[ci]["col"])
		draw_string(f, cpos + Vector2(-9, 5), str(ci + 1), HORIZONTAL_ALIGNMENT_CENTER, 18, 13, Color(0.05, 0.05, 0.05))

	draw_ui_btn(self, BTN_PREV, "◀ Замок", true, Color(0.82, 0.66, 0.28))
	draw_ui_btn(self, BTN_NEXT, "Далі ▶", true, Color(0.28, 0.86, 0.56) if _won else Color(0.82, 0.66, 0.28))
	draw_ui_btn(self, BTN_CLEAR, "Стерти [Bksp]", not game_over, Color(0.86, 0.56, 0.24))
	draw_ui_btn(self, BTN_CHECK, "Перевірити [Enter]", not (-1 in _cur_guess) and not game_over, Color(0.24, 0.90, 0.48))
