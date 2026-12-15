extends MinigameBase

const CODE_LENS := [4, 5, 6, 3]
const MAX_TRIES := 10
const BTN_CHECK := Rect2(396, 330, 212, 38)
const BTN_BACK := Rect2(538, 250, 70, 52)
const BTN_LEN := Rect2(396, 20, 212, 32)

var _len_idx: int = 0
var _code_len: int = 4
var _secret: String = ""
var _cur: String = ""
var _history: Array = []
var _eliminated: Dictionary = {} # digit string -> bool scratchpad


func get_game_title() -> String:
	return ConfigManager.t("g_bullscows", "Числокод")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_bullscows", "Цифри 0..9 — ввід | ПКМ по цифрі — нотатка виключення | PgUp/PgDn — довжина коду | Enter — перевірити")


func reset_game() -> void:
	_len_idx = clampi(_len_idx, 0, CODE_LENS.size() - 1)
	_code_len = CODE_LENS[_len_idx]
	var digits := ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]
	digits.shuffle()
	_secret = ""
	for i in range(_code_len):
		_secret += digits[i]
	_cur = ""
	_history.clear()
	_eliminated.clear()
	super.reset_game()
	status_changed.emit(ConfigManager.t("mg_bc_start", "Вгадайте %d різні цифри (0..9) | Спроба 0/%d") % [_code_len, MAX_TRIES])
	queue_redraw()


func _add_digit(d: String) -> void:
	if game_over or _cur.length() >= _code_len:
		return
	if _cur.contains(d):
		AudioSfx.play_brick_bump()
		return
	_cur += d
	AudioSfx.play_ui_click()
	queue_redraw()


func _submit() -> void:
	if game_over or _cur.length() < _code_len:
		AudioSfx.play_brick_bump()
		return
	var bulls := 0
	var cows := 0
	for i: int in range(_code_len):
		if _cur[i] == _secret[i]:
			bulls += 1
		elif _secret.contains(_cur[i]):
			cows += 1
	_history.append({"g": _cur, "b": bulls, "c": cows})
	_cur = ""

	if bulls == _code_len:
		game_over = true
		add_score(1000 + _code_len * 100 - (_history.size() - 1) * 85)
		AudioSfx.play_fanfare()
		status_changed.emit(ConfigManager.t("mg_bc_win", "ПЕРЕМОГА! %s вгадано за %d спроб! | R — знову") % [_secret, _history.size()])
	elif _history.size() >= MAX_TRIES:
		game_over = true
		AudioSfx.play_hit()
		status_changed.emit(ConfigManager.t("mg_bc_lose", "Спроби закінчилися! Код: %s | R — заново") % _secret)
	else:
		AudioSfx.play_coin() if bulls > 0 else AudioSfx.play_paddle_hit(0.0)
		status_changed.emit(ConfigManager.t("mg_bc_step", "Биків: %d  |  Корів: %d  (Спроба %d/%d)") % [bulls, cows, _history.size(), MAX_TRIES])
	queue_redraw()


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEDOWN:
		_len_idx = (_len_idx + 1) % CODE_LENS.size(); reset_game(); return
	elif phys_key == KEY_PAGEUP:
		_len_idx = posmod(_len_idx - 1, CODE_LENS.size()); reset_game(); return
	if phys_key >= KEY_0 and phys_key <= KEY_9:
		_add_digit(str(phys_key - KEY_0))
	elif phys_key >= KEY_KP_0 and phys_key <= KEY_KP_9:
		_add_digit(str(phys_key - KEY_KP_0))
	elif phys_key == KEY_BACKSPACE and _cur.length() > 0:
		_cur = _cur.substr(0, _cur.length() - 1)
		AudioSfx.play_switch()
		queue_redraw()
	elif phys_key == KEY_ENTER or phys_key == KEY_KP_ENTER or phys_key == KEY_SPACE:
		_submit()


func _pad_rect(d_idx: int) -> Rect2:
	if d_idx == 0:
		return Rect2(468, 250, 62, 52)
	var i := d_idx - 1
	return Rect2(396 + float(i % 3) * 72.0, 74.0 + float(i / 3) * 58.0, 62.0, 50.0)


func on_mouse_click(pos: Vector2) -> void:
	if BTN_LEN.has_point(pos):
		_len_idx = (_len_idx + 1) % CODE_LENS.size(); AudioSfx.play_ui_click(); reset_game(); return
	if BTN_CHECK.has_point(pos):
		_submit(); return
	if BTN_BACK.has_point(pos):
		if _cur.length() > 0:
			_cur = _cur.substr(0, _cur.length() - 1)
			AudioSfx.play_switch()
			queue_redraw()
		return
	for d: int in range(10):
		if _pad_rect(d).has_point(pos):
			_add_digit(str(d))
			return


func on_right_click(pos: Vector2) -> void:
	for d: int in range(10):
		if _pad_rect(d).has_point(pos):
			var k := str(d)
			_eliminated[k] = not bool(_eliminated.get(k, false))
			AudioSfx.play_switch()
			queue_redraw()
			return


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.06, 0.08, 0.11))
	draw_rect(Rect2(24, 18, 344, 304), Color(0.11, 0.13, 0.18))
	draw_rect(Rect2(24, 18, 344, 304), Color(0.32, 0.38, 0.48), false, 1.5)
	var f := ConfigManager.get_ui_font()

	for ri: int in range(MAX_TRIES):
		var y := 44.0 + float(ri) * 28.0
		if ri < _history.size():
			var row: Dictionary = _history[ri]
			draw_string(f, Vector2(36, y), "%2d.  %s" % [ri + 1, row["g"]], HORIZONTAL_ALIGNMENT_LEFT, 160, 16, Color.WHITE)
			draw_rect(Rect2(190, y - 16, 74, 22), Color(0.14, 0.56, 0.28))
			draw_string(f, Vector2(190, y), ConfigManager.t("mg_bc_bulls", "%d Бик.") % int(row["b"]), HORIZONTAL_ALIGNMENT_CENTER, 74, 13, Color.WHITE)
			draw_rect(Rect2(274, y - 16, 82, 22), Color(0.76, 0.56, 0.10))
			draw_string(f, Vector2(274, y), ConfigManager.t("mg_bc_cows", "%d Кор.") % int(row["c"]), HORIZONTAL_ALIGNMENT_CENTER, 82, 13, Color.WHITE)
		else:
			draw_string(f, Vector2(36, y), "%2d.  %s" % [ri + 1, "_ ".repeat(_code_len)], HORIZONTAL_ALIGNMENT_LEFT, 160, 15, Color(0.40, 0.45, 0.52))

	var b_step := minf(58.0, 326.0 / float(_code_len))
	var bw := b_step - 8.0
	for i: int in range(_code_len):
		var br := Rect2(32 + float(i) * b_step, 334, bw, 46)
		draw_rect(br, Color(0.16, 0.20, 0.28))
		draw_rect(br, Color(0.88, 0.72, 0.28), false, 2.0)
		var ch := _secret[i] if game_over else (_cur[i] if i < _cur.length() else "")
		draw_string(f, Vector2(br.position.x, br.position.y + 32), ch, HORIZONTAL_ALIGNMENT_CENTER, bw, 24, Color(0.32, 0.96, 0.56) if game_over else Color.WHITE)

	MinigameBase.draw_ui_btn(self, BTN_LEN, ConfigManager.t("mg_bc_code_len", "Код: %d цифри") % _code_len, true, Color(0.32, 0.74, 0.96))
	for d: int in range(10):
		var used := _cur.contains(str(d))
		var elim := bool(_eliminated.get(str(d), false))
		MinigameBase.draw_ui_btn(self, _pad_rect(d), str(d), not used and not game_over, Color(0.45, 0.24, 0.24) if elim else Color(0.85, 0.68, 0.28))
	MinigameBase.draw_ui_btn(self, BTN_BACK, "⌫", _cur.length() > 0 and not game_over, Color(0.86, 0.52, 0.24))
	MinigameBase.draw_ui_btn(self, BTN_CHECK, ConfigManager.t("mg_bc_check", "Перевірити [Enter]"), _cur.length() == _code_len and not game_over, Color(0.24, 0.90, 0.48))
