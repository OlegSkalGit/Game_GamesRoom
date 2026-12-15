extends MinigameBase

# Classic 5x5 Ukrainian Word Board Game ("Балда" from Балда.html / Балда dic.html):
# Place 1 letter orthogonally next to existing letters, then click a contiguous path to spell a word vs AI!

const GRID_N := 5
const BOARD_ORG := Vector2(22.0, 24.0)
const CELL := 48.0
const SEED_WORDS := ["КАЗКА", "МІСТО", "СОКІЛ", "ВІТЕР", "ОЗЕРО", "ЗІРКА", "КНИГА", "СЛОВО", "СОНЦЕ", "ВЕСНА", "КВІТИ", "ЗЕМЛЯ"]
const DICT := [
	"КАЗКА", "МІСТО", "СОКІЛ", "ВІТЕР", "ОЗЕРО", "ЗІРКА", "КНИГА", "СЛОВО", "КІТ", "ЛІС",
	"ДІМ", "НІЧ", "СІК", "ТІК", "МІР", "САД", "ДАР", "СИР", "РІК", "БІК", "СОН", "ТОН",
	"ДУБ", "ЗУБ", "ЖУК", "РАК", "ЛАК", "МАК", "БАК", "ПАР", "ГАЗ", "ЧАС", "ВІК", "РОТ",
	"ГОЛ", "БІЙ", "РІЙ", "ВІЛ", "ДІД", "БАЛ", "ЗАЛ", "ВАЛ", "ЛОВ", "БІГ", "ДИМ", "ЗІР",
	"ВОР", "КУБ", "ДУХ", "РУХ", "КУТ", "ШУМ", "ГОРА", "МОРЕ", "ПОЛЕ", "НЕБО", "РІКА",
	"РУКА", "НОГА", "ОКО", "ВУХО", "СЕЛО", "ДИВО", "СИЛА", "ВІРА", "ВОЛЯ", "ДОЛЯ",
	"ВЕЖА", "РАМА", "ЛУК", "МЕЧ", "ЩИТ", "ТРОН", "КЛЮЧ", "СЕЙФ", "ДАХ", "СХІД", "ЗАХІД",
	"ПОРТ", "МОСТ", "ШТОРМ", "ДОЩ", "СНІГ", "ГРОМ", "ЛІТО", "ЗИМА", "ДЕНЬ", "КАВА", "ЧАЙ",
	"ВИНО", "ХЛІБ", "СІЛЬ", "МЕД", "ГРИБ", "СЛИВА", "ВИШНЯ", "КАВУН", "БАНАН", "ГРУША",
	"ТРАСА", "КОЛО", "ШИНА", "ПЕТЛЯ", "БОЛІД", "СТАРТ", "ФІНІШ", "ІСКРА", "СЯЙВО", "ТІНЬ",
	"ЗВУК", "НОТА", "РИТМ", "ТЕМП", "АРКА", "ЗАМОК", "КАРТА", "ФІШКА", "ЛАД", "КРОК",
	"СОСНА", "ПТАХ", "СОВА", "ЛИС", "ОЛЕНЬ", "КАЧКА", "ТРАВА", "ВОДА", "ЗЕМЛЯ", "ХМАРА",
	"ЗОЛОТО", "БРОНЗА", "КАМІНЬ", "СКЕЛЯ", "ДОЛИНА", "КУБОК", "ПРАПОР", "СКАРБ", "САПФІР",
	"ВОГОНЬ", "МОРОЗ", "РАНОК", "ВЕЧІР", "ОСІНЬ", "ВЕСНА", "ДРУГ", "СЛУХ", "СВІТ", "КОТ",
	"ЛАПА", "ХВІСТ", "РОГИ", "КРИЛО", "ДЗЬОБ", "ГІЛКА", "ЛИСТ", "КОРІНЬ", "ПЛОД", "ЦВІТ",
	"МАМА", "ТАТО", "БРАТ", "СИН", "ОРАЧ", "РОСА", "ТУМАН", "ГІСТЬ", "ЦАР", "ПАН",
	"ТОРТ", "СУП", "КАША", "БОРЩ", "МЯСО", "РИБА", "ІКРА", "КОРА", "БОРТ", "ВАЗА",
	"СТОЛ", "ЛАВА", "ЛІЖКО", "ВІКНО", "ДВЕРІ", "СТІНА", "СТЕЛЯ", "ПІДВАЛ", "ГОРИЩЕ", "БІР",
	"СОНЦЕ", "КВІТИ", "ПІСНЯ", "ТАНЕЦЬ", "МУЗИКА", "ГІТАРА", "СКРИПКА", "БЕРЕГ", "ОСТРІВ",
	"ПОЇЗД", "РАКЕТА", "КОСМОС", "ПЛАНЕТА", "ОРБІТА", "МАЯК", "ПАРУС", "ЯКІР", "ШХУНА",
	"ЗБРОЯ", "ШОЛОМ", "ЛАТИ", "СТРІЛА", "КОРОНА", "КНЯЗЬ", "ВОЇН", "ПАЛАЦ", "ТЮРМА",
	"ДОБРО", "ПРАВДА", "МРІЯ", "ЩАСТЯ", "СМІХ", "РАДІСТЬ", "СПОКІЙ", "ТИША", "СВІТАН",
	"ЛИСТОК", "ЯБЛУКО", "ГРУДКА", "КРИГА", "КРІТ", "ВОВК", "ЗАЄЦЬ", "БІЛКА", "ЇЖАК", "ОРЕЛ"
]
const UKR_KEYS := "АБВГҐДЕЄЖЗИІЇЙКЛМНОПРСТУФХЦЧШЩЬЮЯ"

const BTN_MODE := Rect2(454, 244, 162, 36)
const BTN_SUBMIT := Rect2(290, 290, 154, 36)
const BTN_CANCEL := Rect2(454, 290, 162, 36)
const BTN_PASS := Rect2(290, 336, 326, 34)

var _two_player: bool = false
var _turn: int = 1 # 1=Player 1, 2=Player 2
var _pass_streak: int = 0
var _cursor: Vector2i = Vector2i(2, 2)
var _kb_idx: int = 0
var _show_cursor: bool = false
var _board: Array[String] = [] # 25 chars ("" = empty)
var _used: Dictionary = {}
var _p_score: int = 0
var _ai_score: int = 0
var _placed_idx: int = -1
var _path: Array[int] = []
var _last_ai_word: String = ""
var _msg: String = ""


func get_game_title() -> String:
	return ConfigManager.t("g_balda", "Балда")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_balda", "1) Клік по сусідній порожній клітинці й літері  2) Клік по літерах слова -> Enter/Здати | Backspace — відміна")


func reset_game() -> void:
	_board.clear()
	for _i: int in range(25):
		_board.append("")
	_used.clear()
	var seed_w: String = SEED_WORDS[randi() % SEED_WORDS.size()]
	for c: int in range(5):
		_board[2 * 5 + c] = seed_w[c]
	_used[seed_w] = true
	_p_score = 0
	_ai_score = 0
	_turn = 1
	_pass_streak = 0
	_placed_idx = -1
	_path.clear()
	_last_ai_word = ""
	_cursor = Vector2i(2, 2)
	_kb_idx = 0
	_show_cursor = false
	_msg = ConfigManager.t("mg_ba_start", "Початкове слово: %s. Оберіть клітинку!") % seed_w
	super.reset_game()
	status_changed.emit(_status_str())
	queue_redraw()


func _status_str() -> String:
	if _two_player:
		var t := ConfigManager.t("mg_balda_turn_p1", "Хід Гр.1") if _turn == 1 else ConfigManager.t("mg_balda_turn_p2", "Хід Гр.2")
		return ConfigManager.t("mg_ba_stat_2p", "%s | Г1 %d : %d Г2 | %s") % [t, _p_score, _ai_score, _msg]
	return ConfigManager.t("mg_ba_stat_1p", "Ви %d : %d Бот | %s") % [_p_score, _ai_score, _msg]


func _has_filled_neighbor(idx: int) -> bool:
	var r := idx / 5; var c := idx % 5
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var rr := r + d.y; var cc := c + d.x
		if rr >= 0 and rr < 5 and cc >= 0 and cc < 5 and _board[rr * 5 + cc] != "":
			return true
	return false


func _is_adj(a: int, b: int) -> bool:
	return abs(a / 5 - b / 5) + abs(a % 5 - b % 5) == 1


func _cur_word() -> String:
	var w := ""
	for idx: int in _path:
		w += _board[idx]
	return w


func _kb_rect(i: int) -> Rect2:
	var col := i % 9
	var row := i / 9
	return Rect2(290.0 + float(col) * 36.0, 92.0 + float(row) * 34.0, 32.0, 30.0)


func _click_board_idx(idx: int) -> void:
	if _board[idx] == "" and _placed_idx < 0:
		if _has_filled_neighbor(idx):
			_placed_idx = idx
			_msg = ConfigManager.t("mg_ba_pick_let", "Оберіть літеру справа!")
			AudioSfx.play_ui_click()
		else:
			AudioSfx.play_brick_bump()
			_msg = ConfigManager.t("mg_ba_adj", "Клітинка має межувати з літерою!")
		queue_redraw()
	elif _board[idx] != "":
		if _placed_idx < 0 or _board[_placed_idx] == "":
			_msg = ConfigManager.t("mg_ba_need_let", "Спочатку впишіть нову літеру!")
			queue_redraw(); return
		if idx in _path:
			if _path[_path.size() - 1] == idx:
				_path.pop_back(); AudioSfx.play_switch()
		elif _path.is_empty() or _is_adj(_path[_path.size() - 1], idx):
			_path.append(idx); AudioSfx.play_ui_click()
		queue_redraw()


func _pick_kb_letter(i: int) -> void:
	if _placed_idx < 0 or _board[_placed_idx] != "":
		return
	_board[_placed_idx] = UKR_KEYS[i]
	_path.clear()
	_path.append(_placed_idx)
	_msg = ConfigManager.t("mg_ba_trace", "З'єднайте літери слова (клік) і натисніть Здати!")
	AudioSfx.play_puzzle_snap()
	queue_redraw()


func on_mouse_click(pos: Vector2) -> void:
	if BTN_MODE.has_point(pos):
		_two_player = not _two_player
		AudioSfx.play_ui_click()
		reset_game()
		return
	if game_over:
		return
	if BTN_SUBMIT.has_point(pos):
		_submit_player_word(); return
	if BTN_CANCEL.has_point(pos):
		_cancel_turn(); return
	if BTN_PASS.has_point(pos):
		_cancel_turn()
		if _two_player:
			_pass_streak += 1
			if _pass_streak >= 2:
				_finish_game()
			else:
				_turn = 2 if _turn == 1 else 1
				_msg = ConfigManager.t("mg_balda_pass_next", "Пас — хід наступного гравця!")
				status_changed.emit(_status_str())
				queue_redraw()
		else:
			_msg = ConfigManager.t("mg_ba_pass_bot", "Пас — хід Бота!")
			_ai_turn()
		return

	# Check board cells
	for r: int in range(5):
		for c: int in range(5):
			var rect := Rect2(BOARD_ORG + Vector2(float(c), float(r)) * CELL, Vector2(CELL, CELL))
			if rect.has_point(pos):
				_cursor = Vector2i(c, r)
				_click_board_idx(r * 5 + c)
				return

	# Check Ukrainian on-screen keyboard
	if _placed_idx >= 0 and _board[_placed_idx] == "":
		for i: int in range(UKR_KEYS.length()):
			if _kb_rect(i).has_point(pos):
				_kb_idx = i
				_pick_kb_letter(i)
				return


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_BACKSPACE:
		_cancel_turn(); return
	if phys_key == KEY_ENTER or phys_key == KEY_KP_ENTER:
		_submit_player_word(); return
	if game_over:
		return
	var active_p := 1 if (_two_player and _turn == 2) else 0
	var picking_alpha := _placed_idx >= 0 and _board[_placed_idx] == ""
	var step := get_key_move_step(phys_key, active_p, _two_player)
	if step != Vector2i.ZERO:
		_show_cursor = true
		if picking_alpha:
			var col := (_kb_idx % 9 + step.x + 9) % 9
			var row := clampi(_kb_idx / 9 + step.y, 0, 3)
			_kb_idx = clampi(row * 9 + col, 0, UKR_KEYS.length() - 1)
		else:
			_cursor = Vector2i(clampi(_cursor.x + step.x, 0, 4), clampi(_cursor.y + step.y, 0, 4))
		queue_redraw()
		return
	if is_player_action_key(phys_key, active_p, _two_player):
		_show_cursor = true
		if picking_alpha:
			_pick_kb_letter(_kb_idx)
		elif _cur_word().length() >= 3 and (_placed_idx in _path) and (_cursor.y * 5 + _cursor.x == _path[_path.size() - 1]):
			_submit_player_word()
		else:
			_click_board_idx(_cursor.y * 5 + _cursor.x)


func _cancel_turn() -> void:
	if _placed_idx >= 0:
		_board[_placed_idx] = ""
	_placed_idx = -1
	_path.clear()
	AudioSfx.play_switch()
	queue_redraw()


func _submit_player_word() -> void:
	if game_over or _placed_idx < 0 or not (_placed_idx in _path):
		AudioSfx.play_brick_bump(); return
	var w := _cur_word()
	if w.length() < 3:
		_msg = ConfigManager.t("mg_ba_min3", "Слово має бути від 3 літер!"); AudioSfx.play_brick_bump(); queue_redraw(); return
	if _used.has(w):
		_msg = ConfigManager.t("mg_ba_used", "Слово '%s' вже було!") % w; AudioSfx.play_brick_bump(); queue_redraw(); return
	# Accept any dictionary word cleanly (plus allow creative 4+ words? Better verify dictionary or allow 3+ words if valid in DICT — keep fair against AI!)
	if not (w in DICT):
		_msg = ConfigManager.t("mg_ba_not_found", "'%s' відсутнє у словнику гри!") % w
		AudioSfx.play_brick_bump()
		queue_redraw()
		return

	_used[w] = true
	_pass_streak = 0
	var pts := w.length() * 20
	if _two_player and _turn == 2:
		_ai_score += pts
		_last_ai_word = "%s (+%d)" % [w, pts]
		_msg = ConfigManager.t("mg_ba_p2_made", "Гр.2 склав: %s (+%d)") % [w, pts]
	else:
		_p_score += pts
		add_score(pts)
		_msg = (ConfigManager.t("mg_ba_p1_made", "Гр.1 склав: %s (+%d)") if _two_player else ConfigManager.t("mg_ba_you_made", "Ви склали: %s (+%d)")) % [w, pts]
	_placed_idx = -1
	_path.clear()
	AudioSfx.play_coin()
	if _two_player:
		if not ("" in _board):
			_finish_game()
		else:
			_turn = 2 if _turn == 1 else 1
			status_changed.emit(_status_str())
		queue_redraw()
	else:
		_ai_turn()


func _ai_turn() -> void:
	if not ("" in _board):
		_finish_game(); return
	# Search dictionary for any unused word fitable by adding 1 letter adjacent to existing board
	var best_w := ""
	var best_cell := -1
	var best_ch := ""
	for cand: String in DICT:
		if _used.has(cand) or cand.length() <= best_w.length():
			continue
		var fit := _find_ai_placement(cand)
		if int(fit["cell"]) >= 0:
			best_w = cand
			best_cell = int(fit["cell"])
			best_ch = str(fit["ch"])
	if best_cell >= 0:
		_board[best_cell] = best_ch
		_used[best_w] = true
		var pts := best_w.length() * 20
		_ai_score += pts
		_last_ai_word = "%s (+%d)" % [best_w, pts]
	else:
		_last_ai_word = ConfigManager.t("mg_ba_pass_word", "Пас")
	if not ("" in _board):
		_finish_game()
	else:
		status_changed.emit(ConfigManager.t("mg_ba_bot_stat", "Ви %d : %d Бот | Бот: %s") % [_p_score, _ai_score, _last_ai_word])
	queue_redraw()


func _find_ai_placement(word: String) -> Dictionary:
	# Quick DFS from every cell allowing at most 1 blank insertion
	for r: int in range(5):
		for c: int in range(5):
			var idx := r * 5 + c
			var b_ch := _board[idx]
			if b_ch == word[0] or (b_ch == "" and _has_filled_neighbor(idx)):
				var res := _dfs_word(word, 0, idx, [idx], idx if b_ch == "" else -1, word[0] if b_ch == "" else "")
				if int(res["cell"]) >= 0:
					return res
	return {"cell": -1, "ch": ""}


func _dfs_word(w: String, wi: int, cur: int, vis: Array, ins_cell: int, ins_ch: String) -> Dictionary:
	if wi == w.length() - 1:
		return {"cell": ins_cell, "ch": ins_ch} if ins_cell >= 0 else {"cell": -1, "ch": ""}
	var r := cur / 5; var c := cur % 5
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var rr := r + d.y; var cc := c + d.x
		if rr < 0 or rr >= 5 or cc < 0 or cc >= 5: continue
		var ni := rr * 5 + cc
		if ni in vis: continue
		var nxt := _board[ni]
		var target := w[wi + 1]
		if nxt == target:
			var r1 := _dfs_word(w, wi + 1, ni, vis + [ni], ins_cell, ins_ch)
			if int(r1["cell"]) >= 0: return r1
		elif nxt == "" and ins_cell < 0 and _has_filled_neighbor(ni):
			var r2 := _dfs_word(w, wi + 1, ni, vis + [ni], ni, target)
			if int(r2["cell"]) >= 0: return r2
	return {"cell": -1, "ch": ""}


func _finish_game() -> void:
	game_over = true
	if _two_player:
		if _p_score > _ai_score:
			AudioSfx.play_fanfare()
			status_changed.emit(ConfigManager.t("mg_balda_p1_win", "ФІНАЛ: ПЕРЕМІГ ГРАВЕЦЬ 1 (%d : %d)! | R — ще") % [_p_score, _ai_score])
		elif _ai_score > _p_score:
			AudioSfx.play_fanfare()
			status_changed.emit(ConfigManager.t("mg_balda_p2_win", "ФІНАЛ: ПЕРЕМІГ ГРАВЕЦЬ 2 (%d : %d)! | R — ще") % [_p_score, _ai_score])
		else:
			AudioSfx.play_coin()
			status_changed.emit(ConfigManager.t("mg_balda_draw", "ФІНАЛ: НІЧИЯ %d : %d! | R — ще") % [_p_score, _ai_score])
		queue_redraw()
		return
	if _p_score >= _ai_score:
		AudioSfx.play_fanfare()
		add_score(150)
		status_changed.emit(ConfigManager.t("mg_ba_win_1p", "ФІНАЛ: ВИ ПЕРЕМОГЛИ %d : %d! | R — заново") % [_p_score, _ai_score])
	else:
		AudioSfx.play_hit()
		status_changed.emit(ConfigManager.t("mg_ba_lose_1p", "ФІНАЛ: Бот переміг %d : %d | R — реванш") % [_ai_score, _p_score])


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.07, 0.09, 0.12))
	var f := ConfigManager.get_ui_font()
	for r: int in range(5):
		for c: int in range(5):
			var idx := r * 5 + c
			var rect := Rect2(BOARD_ORG + Vector2(float(c), float(r)) * CELL, Vector2(CELL, CELL)).grow(-2.5)
			var bg := Color(0.14, 0.18, 0.24)
			if idx == _placed_idx: bg = Color(0.18, 0.42, 0.26)
			elif idx in _path: bg = Color(0.22, 0.36, 0.56)
			draw_rect(rect, bg)
			draw_rect(rect, Color(0.95, 0.80, 0.28) if idx in _path else Color(0.35, 0.42, 0.52), false, 1.8)
			if _board[idx] != "":
				draw_string(f, Vector2(rect.position.x, rect.position.y + 31), _board[idx], HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 22, Color.WHITE)
	if _show_cursor and not game_over and not (_placed_idx >= 0 and _board[_placed_idx] == ""):
		var crect := Rect2(BOARD_ORG + Vector2(float(_cursor.x), float(_cursor.y)) * CELL, Vector2(CELL, CELL)).grow(-1.0)
		draw_rect(crect, Color(0.32, 0.88, 1.0) if _turn == 1 else Color(1.0, 0.56, 0.34), false, 2.5)

	draw_string(f, Vector2(22, 294), ConfigManager.t("mg_ba_word_lbl", "Слово: ") + _cur_word(), HORIZONTAL_ALIGNMENT_LEFT, 250, 17, Color(0.32, 0.96, 0.62))
	draw_string(f, Vector2(22, 322), _msg, HORIZONTAL_ALIGNMENT_LEFT, 250, 12, Color(0.92, 0.88, 0.72))
	var sc_line := (ConfigManager.t("mg_ba_sc_2p", "Рахунок: Г1 %d — %d Г2") if _two_player else ConfigManager.t("mg_ba_sc_1p", "Рахунок: Ви %d — %d Бот")) % [_p_score, _ai_score]
	draw_string(f, Vector2(22, 352), sc_line, HORIZONTAL_ALIGNMENT_LEFT, 250, 15, Color(0.98, 0.84, 0.34))

	draw_string(f, Vector2(290, 44), ConfigManager.t("mg_ba_alpha", "АЛФАВІТ (для обраної клітинки)"), HORIZONTAL_ALIGNMENT_CENTER, 326, 15, Color(0.98, 0.84, 0.34))
	var last_lbl := (ConfigManager.t("mg_ba_last_p2", "Останнє Гр.2: %s") if _two_player else ConfigManager.t("mg_ba_last_bot", "Останнє слово Бота: %s")) % (_last_ai_word if _last_ai_word != "" else "—")
	draw_string(f, Vector2(290, 68), last_lbl, HORIZONTAL_ALIGNMENT_CENTER, 326, 13, Color(0.76, 0.84, 0.88))
	for i: int in range(UKR_KEYS.length()):
		var kr := _kb_rect(i)
		MinigameBase.draw_ui_btn(self, kr, UKR_KEYS[i], _placed_idx >= 0 and _board[_placed_idx] == "")
		if _show_cursor and i == _kb_idx and _placed_idx >= 0 and _board[_placed_idx] == "":
			draw_rect(kr, Color(0.98, 0.88, 0.24), false, 2.2)

	var turn_badge := (ConfigManager.t("mg_balda_turn_p1", "ХІД: ГРАВЕЦЬ 1") if _turn == 1 else ConfigManager.t("mg_balda_turn_p2", "ХІД: ГРАВЕЦЬ 2")) if _two_player else ConfigManager.t("mg_balda_your_turn", "ВАШ ХІД")
	draw_string(f, Vector2(290, 267), turn_badge, HORIZONTAL_ALIGNMENT_LEFT, 158, 13, Color(0.32, 0.88, 1.0) if _turn == 1 else Color(1.0, 0.56, 0.34))
	MinigameBase.draw_mode_btn(self, BTN_MODE, _two_player)
	MinigameBase.draw_ui_btn(self, BTN_SUBMIT, ConfigManager.t("mg_ba_submit", "Здати слово [Enter]"), _cur_word().length() >= 3 and not game_over, Color(0.24, 0.88, 0.46))
	MinigameBase.draw_ui_btn(self, BTN_CANCEL, ConfigManager.t("mg_ba_cancel", "Відміна [Bksp]"), _placed_idx >= 0 and not game_over, Color(0.86, 0.52, 0.24))
	MinigameBase.draw_ui_btn(self, BTN_PASS, ConfigManager.t("mg_ba_pass_btn", "Пропустити хід (Пас)"), not game_over)
	if _two_player and game_over:
		var fin := (ConfigManager.t("mg_p1_wins_short", "ГР. 1 ПЕРЕМІГ (%d:%d)") % [_p_score, _ai_score]) if _p_score > _ai_score else ((ConfigManager.t("mg_p2_wins_short", "ГР. 2 ПЕРЕМІГ (%d:%d)") % [_p_score, _ai_score]) if _ai_score > _p_score else (ConfigManager.t("mg_draw_score_short", "НІЧИЯ (%d:%d)") % [_p_score, _ai_score]))
		draw_game_over_banner(ConfigManager.t("mg_banner_restart", "%s — [R] Restart") % fin)
	else:
		draw_game_over_banner()
