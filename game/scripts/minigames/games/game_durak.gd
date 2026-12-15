extends MinigameBase

# Classic 36-Card Podkidnoy Durak (Підкидний Дурак) vs Smart AI
const CARD_SZ := Vector2(56, 82)
const RANKS := ["", "", "", "", "", "", "6", "7", "8", "9", "10", "В", "Д", "К", "Т"]
const BTN_ACTION := Rect2(506, 246, 114, 36)

var _deck: Array[Dictionary] = []
var _trump_suit: int = 0
var _p_hand: Array[Dictionary] = []
var _ai_hand: Array[Dictionary] = []
var _table: Array[Dictionary] = [] # [{"atk": card, "def": card_or_null}]
var _discard_cnt: int = 0
var _attacker: int = 1 # 1=Player, -1=AI
var _turn_owner: int = 1 # Who acts right now
var _ai_timer: float = 0.0
var _msg: String = ""
var _banner: String = ""


func _rank_lbl(r: int) -> String:
	match r:
		11: return ConfigManager.t("mg_card_j", "В")
		12: return ConfigManager.t("mg_card_q", "Д")
		13: return ConfigManager.t("mg_card_k", "К")
		14: return ConfigManager.t("mg_card_a", "Т")
	return RANKS[r]


func get_game_title() -> String:
	return ConfigManager.t("g_durak", "Дурак")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_durak", "ЛКМ по карті — хід / підкинути / відбити | Кнопка справа — Бито / Взяти | R — нова гра")


func reset_game() -> void:
	_deck.clear()
	for s in range(4):
		for r in range(6, 15):
			_deck.append({"r": r, "s": s})
	_deck.shuffle()
	_trump_suit = int(_deck[0]["s"])
	_p_hand.clear(); _ai_hand.clear(); _table.clear(); _discard_cnt = 0
	for _i in range(6):
		_p_hand.append(_deck.pop_back())
		_ai_hand.append(_deck.pop_back())
	_sort_hand(_p_hand); _sort_hand(_ai_hand)
	_attacker = 1; _turn_owner = 1; _ai_timer = 0.0; _banner = ""
	_msg = ConfigManager.t("mg_dk_atk", "Ваш хід — атакуйте!")
	super.reset_game()
	status_changed.emit(_msg)


func _sort_hand(hand: Array[Dictionary]) -> void:
	hand.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var at := 1 if int(a["s"]) == _trump_suit else 0
		var bt := 1 if int(b["s"]) == _trump_suit else 0
		if at != bt: return at < bt
		return int(a["r"]) < int(b["r"])
	)


func _can_beat(atk: Dictionary, def_c: Dictionary) -> bool:
	var sa := int(atk["s"]); var ra := int(atk["r"])
	var sd := int(def_c["s"]); var rd := int(def_c["r"])
	if sd == sa and rd > ra:
		return true
	if sd == _trump_suit and sa != _trump_suit:
		return true
	return false


func _table_ranks() -> Array[int]:
	var ranks: Array[int] = []
	for p: Dictionary in _table:
		var ar := int((p["atk"] as Dictionary)["r"])
		if not ranks.has(ar): ranks.append(ar)
		if p["def"] != null:
			var dr := int((p["def"] as Dictionary)["r"])
			if not ranks.has(dr): ranks.append(dr)
	return ranks


func _all_defended() -> bool:
	for p: Dictionary in _table:
		if p["def"] == null:
			return false
	return true


func _end_bout(defender_took: bool) -> void:
	var defender := -_attacker
	if defender_took:
		var target_h := _p_hand if defender == 1 else _ai_hand
		for p: Dictionary in _table:
			target_h.append(p["atk"])
			if p["def"] != null: target_h.append(p["def"])
	else:
		for p: Dictionary in _table:
			_discard_cnt += 1
			if p["def"] != null: _discard_cnt += 1
	_table.clear()

	# Refill hands to 6 (attacker draws first!)
	var first_h := _p_hand if _attacker == 1 else _ai_hand
	var sec_h := _ai_hand if _attacker == 1 else _p_hand
	while first_h.size() < 6 and not _deck.is_empty():
		first_h.append(_deck.pop_back())
	while sec_h.size() < 6 and not _deck.is_empty():
		sec_h.append(_deck.pop_back())
	_sort_hand(_p_hand); _sort_hand(_ai_hand)

	if _p_hand.is_empty() and _ai_hand.is_empty() and _deck.is_empty():
		game_over = true; _banner = ConfigManager.t("mg_dk_draw", "НІЧИЯ!"); add_score(150); AudioSfx.play_goal()
		status_changed.emit(_banner); queue_redraw(); return
	elif _p_hand.is_empty() and _deck.is_empty():
		game_over = true; _banner = ConfigManager.t("mg_win", "ВИ ПЕРЕМОГЛИ!"); add_score(400); AudioSfx.play_fanfare()
		status_changed.emit(_banner); queue_redraw(); return
	elif _ai_hand.is_empty() and _deck.is_empty():
		game_over = true; _banner = ConfigManager.t("mg_dk_lose", "ШІ ПЕРЕМІГ — ВИ ДУРАК!"); AudioSfx.play_hit()
		status_changed.emit(_banner); queue_redraw(); return

	if not defender_took:
		_attacker = -_attacker
	_turn_owner = _attacker
	if _turn_owner == -1:
		_ai_timer = 0.40
		_msg = ConfigManager.t("mg_dk_ai_atk", "Атакує комп'ютер...")
	else:
		_msg = ConfigManager.t("mg_dk_atk", "Ваш хід — атакуйте!")
	status_changed.emit(_msg)
	queue_redraw()


func _pick_ai_defense(atk: Dictionary) -> int:
	var best_i := -1; var best_val := 999
	for i in range(_ai_hand.size()):
		if _can_beat(atk, _ai_hand[i]):
			var v := int(_ai_hand[i]["r"]) + (20 if int(_ai_hand[i]["s"]) == _trump_suit else 0)
			if v < best_val:
				best_val = v; best_i = i
	return best_i


func _ai_step() -> void:
	if _attacker == -1:
		# AI attacking or throwing in
		if _table.is_empty():
			if _ai_hand.is_empty():
				_end_bout(false)
				return
			var c: Dictionary = _ai_hand[0]
			_ai_hand.remove_at(0)
			_table.append({"atk": c, "def": null})
			AudioSfx.play_tetris_move()
			_turn_owner = 1
			_msg = ConfigManager.t("mg_dk_def", "Відбийтеся або натисніть Взяти!")
		elif _all_defended():
			var tr := _table_ranks()
			var max_cards := mini(6, _table.size() + _p_hand.size())
			var open_cnt := 0
			for tp: Dictionary in _table:
				if tp["def"] == null: open_cnt += 1
			var threw := false
			if _table.size() < max_cards and open_cnt < _p_hand.size():
				for i in range(_ai_hand.size()):
					if tr.has(int(_ai_hand[i]["r"])) and (int(_ai_hand[i]["s"]) != _trump_suit or _deck.size() < 4):
						var tc: Dictionary = _ai_hand[i]
						_ai_hand.remove_at(i)
						_table.append({"atk": tc, "def": null})
						AudioSfx.play_tetris_move()
						_turn_owner = 1
						_msg = ConfigManager.t("mg_dk_ai_throw", "ШІ підкинув карту!")
						threw = true; break
			if not threw:
				_msg = ConfigManager.t("mg_dk_bito", "Бито!")
				AudioSfx.play_ui_click()
				_end_bout(false)
				return
		status_changed.emit(_msg)
		queue_redraw()
	else:
		# AI defending against player's unbeaten attack(s)
		var open_idx := -1
		for i in range(_table.size()):
			if _table[i]["def"] == null:
				open_idx = i; break
		if open_idx >= 0:
			var di := _pick_ai_defense(_table[open_idx]["atk"])
			if di >= 0:
				_table[open_idx]["def"] = _ai_hand[di]
				_ai_hand.remove_at(di)
				add_score(10)
				AudioSfx.play_tetris_move()
				if (_p_hand.is_empty() or _ai_hand.is_empty() or _table.size() >= 6) and _all_defended():
					_end_bout(false)
					return
				_turn_owner = 1
				_msg = ConfigManager.t("mg_dk_ai_def", "ШІ відбився — підкиньте або тисніть Бито")
			else:
				_msg = ConfigManager.t("mg_dk_ai_take", "ШІ забирає карти!")
				AudioSfx.play_hit()
				_end_bout(true)
				return
		status_changed.emit(_msg)
		queue_redraw()


func _first_open_attack() -> Dictionary:
	for p: Dictionary in _table:
		if p["def"] == null:
			return p["atk"] as Dictionary
	return {}


func _trigger_action_btn() -> void:
	if game_over or _turn_owner != 1 or _table.is_empty():
		return
	if _attacker == 1 and _all_defended():
		add_score(25); AudioSfx.play_ui_click()
		_end_bout(false)
	elif _attacker == -1 and not _all_defended():
		AudioSfx.play_hit()
		_end_bout(true)


func on_key_pressed(phys_key: int) -> void:
	if is_action_key(phys_key):
		_trigger_action_btn()


func step_game(delta: float) -> void:
	if game_over: return
	if _turn_owner == -1:
		_ai_timer -= delta
		if _ai_timer <= 0.0:
			_ai_step()


func on_mouse_click(pos: Vector2) -> void:
	if game_over or _turn_owner != 1:
		return
	if not _table.is_empty() and BTN_ACTION.has_point(pos):
		_trigger_action_btn()
		return

	# Check click on player's hand cards
	var n := _p_hand.size()
	if n == 0: return
	var total_w := minf(float(n) * 62.0, 560.0)
	var start_x := (CANVAS_SIZE.x - total_w) * 0.5
	var step_x := (total_w - CARD_SZ.x) / maxf(float(n - 1), 1.0) if n > 1 else 0.0

	for i in range(n - 1, -1, -1):
		var cp := Vector2(start_x + float(i) * step_x, 302.0)
		if Rect2(cp, CARD_SZ).has_point(pos):
			var c: Dictionary = _p_hand[i]
			if _attacker == 1:
				var open_cnt := 0
				for tp: Dictionary in _table:
					if tp["def"] == null: open_cnt += 1
				if _table.is_empty() or (_table_ranks().has(int(c["r"])) and _table.size() < 6 and open_cnt < _ai_hand.size()):
					if not _all_defended(): return
					_p_hand.remove_at(i)
					_table.append({"atk": c, "def": null})
					AudioSfx.play_tetris_move()
					_turn_owner = -1; _ai_timer = 0.36
					_msg = ConfigManager.t("mg_dk_ai_think", "ШІ думає...")
					status_changed.emit(_msg)
					queue_redraw()
			else:
				for p: Dictionary in _table:
					if p["def"] == null and _can_beat(p["atk"], c):
						p["def"] = c
						_p_hand.remove_at(i)
						add_score(20)
						AudioSfx.play_tetris_move()
						if _all_defended():
							_turn_owner = -1; _ai_timer = 0.38
							_msg = ConfigManager.t("mg_dk_def_ok", "Відбито!")
							status_changed.emit(_msg)
						queue_redraw()
						return
			return


func _draw() -> void:
	draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.06, 0.28, 0.16), Color(0.03, 0.14, 0.08))
	draw_circle(Vector2(320.0, 188.0), 210.0, Color(0.14, 0.44, 0.24, 0.18))
	# Mahogany casino table rail & gold stitching
	draw_rect(Rect2(8, 8, CANVAS_SIZE.x - 16, CANVAS_SIZE.y - 16), Color(0.32, 0.18, 0.10), false, 6.0)
	draw_rect(Rect2(13, 13, CANVAS_SIZE.x - 26, CANVAS_SIZE.y - 26), Color(0.84, 0.68, 0.28, 0.60), false, 1.6)
	var f := ConfigManager.get_ui_font()

	# AI Hand (top face-down)
	var ai_n := _ai_hand.size()
	var ai_step := minf(38.0, 380.0 / float(maxi(ai_n - 1, 1)))
	for i in range(ai_n):
		draw_playing_card(self, Vector2(180 + float(i) * ai_step, 18), Vector2(48, 68), "", 0, false)
	draw_shadow_string(self, f, Vector2(24, 48), ConfigManager.t("mg_dk_opp_cnt", "Суперник: %d") % ai_n, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.96, 0.92, 0.78))

	# Deck & clearly visible Trump card peeking cleanly to the right
	if not _deck.is_empty():
		var tc: Dictionary = _deck[0]
		draw_playing_card(self, Vector2(56, 142), Vector2(54, 48), _rank_lbl(int(tc["r"])), int(tc["s"]), true)
		if _deck.size() > 1:
			draw_playing_card(self, Vector2(18, 128), Vector2(48, 70), "", 0, false)
		draw_shadow_string(self, f, Vector2(22, 220), ConfigManager.t("mg_dk_deck_cnt", "Колода: %d") % _deck.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.90, 0.96, 0.88))
	else:
		draw_bevel_rect(self, Rect2(20, 142, 68, 68), Color(0.05, 0.20, 0.12), Color(0.86, 0.70, 0.28, 0.65), 0.14)
		draw_shadow_string(self, f, Vector2(22, 160), ConfigManager.t("mg_dk_trump", "КОЗИР:"), HORIZONTAL_ALIGNMENT_CENTER, 64, 11, Color(0.98, 0.86, 0.36))
		draw_suit_pip(self, Vector2(54, 186), _trump_suit, 14.0, Color(0.92, 0.20, 0.20) if _trump_suit in [1,2] else Color(0.96, 0.96, 0.98))

	# Play arena felt recess + Table pairs cleanly spaced
	draw_rect(Rect2(118, 112, 486, 124), Color(0.03, 0.16, 0.09, 0.34))
	draw_rect(Rect2(118, 112, 486, 124), Color(0.84, 0.68, 0.28, 0.22), false, 1.2)
	for i in range(_table.size()):
		var p: Dictionary = _table[i]
		var tx := 126.0 + float(i) * 66.0
		var atk: Dictionary = p["atk"]
		draw_playing_card(self, Vector2(tx, 120), CARD_SZ, _rank_lbl(int(atk["r"])), int(atk["s"]), true)
		if p["def"] != null:
			var df: Dictionary = p["def"]
			draw_playing_card(self, Vector2(tx + 12, 142), CARD_SZ, _rank_lbl(int(df["r"])), int(df["s"]), true)

	# Player Hand with accurate playable highlight for both Attack & Defense!
	var n := _p_hand.size()
	var open_atk := _first_open_attack()
	var tr := _table_ranks()
	var can_throw_more := _attacker == 1 and _turn_owner == 1 and (_table.is_empty() or (_all_defended() and _table.size() < 6 and _ai_hand.size() > 0))
	if n > 0:
		var total_w := minf(float(n) * 62.0, 560.0)
		var start_x := (CANVAS_SIZE.x - total_w) * 0.5
		var step_x := (total_w - CARD_SZ.x) / maxf(float(n - 1), 1.0) if n > 1 else 0.0
		for i in range(n):
			var c: Dictionary = _p_hand[i]
			var hi := false
			if not game_over and _turn_owner == 1:
				if _attacker == 1:
					hi = can_throw_more and (_table.is_empty() or tr.has(int(c["r"])))
				elif not open_atk.is_empty():
					hi = _can_beat(open_atk, c)
			var cy := 297.0 if hi else 304.0
			draw_playing_card(self, Vector2(start_x + float(i) * step_x, cy), CARD_SZ, _rank_lbl(int(c["r"])), int(c["s"]), true, hi)

	if not _table.is_empty() and _turn_owner == 1 and not game_over:
		var lbl := ConfigManager.t("mg_dk_btn_bito", "Бито") if (_attacker == 1 and _all_defended()) else (ConfigManager.t("mg_dk_btn_take", "Взяти") if (_attacker == -1 and not _all_defended()) else "")
		if lbl != "":
			draw_ui_btn(self, BTN_ACTION, lbl, true, Color(0.28, 0.88, 0.52) if _attacker == 1 else Color(0.92, 0.46, 0.28))

	draw_shadow_string(self, f, Vector2(120, 105), _msg, HORIZONTAL_ALIGNMENT_CENTER, 380, 14, Color(1.0, 0.94, 0.72))
	draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.26)
	draw_game_over_banner(ConfigManager.t("mg_banner_restart", "%s — [R] Restart") % _banner)
