extends MinigameBase

# Heads-Up No-Limit Texas Hold'em Poker vs AI with 7-card best-5 Evaluator
const RANKS := ["", "", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"]
const HAND_NAMES := ["Старша карта", "Пара", "Дві пари", "Трійка", "Стріт", "Флеш", "Фул-хаус", "Каре", "Стріт-флеш"]
const CARD_SZ := Vector2(54, 78)

const BTN_CHECK_CALL := Rect2(80, 342, 130, 36)
const BTN_RAISE := Rect2(225, 342, 130, 36)
const BTN_FOLD := Rect2(370, 342, 100, 36)
const BTN_NEXT := Rect2(235, 342, 170, 36)

var _deck: Array[Dictionary] = []
var _p_cards: Array[Dictionary] = []
var _ai_cards: Array[Dictionary] = []
var _board_cards: Array[Dictionary] = []
var _p_chips: int = 1000
var _ai_chips: int = 1000
var _pot: int = 0
var _pending_bet: int = 0
var _street: int = 0 # 0=Preflop, 1=Flop, 2=Turn, 3=River, 4=Showdown
var _msg: String = ""
var _reveal_ai: bool = false
var _last_winner: int = 0 # 0=none, 1=player, -1=ai, 2=split


func get_game_title() -> String:
	return ConfigManager.t("g_poker", "Покер")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_poker", "ЛКМ — Чек/Кол, Рейз +40, Фолд | R — перезапуск | Esc — вийти")


func reset_game() -> void:
	_p_chips = 1000; _ai_chips = 1000
	super.reset_game()
	_deal_hand()


func _deal_hand() -> void:
	if _p_chips < 20: _p_chips = 1000
	if _ai_chips < 20: _ai_chips = 1000
	_deck.clear()
	for s in range(4):
		for r in range(2, 15):
			_deck.append({"r": r, "s": s})
	_deck.shuffle()
	_p_cards = [_deck.pop_back(), _deck.pop_back()]
	_ai_cards = [_deck.pop_back(), _deck.pop_back()]
	_board_cards.clear()
	_pot = 40
	_pending_bet = 0
	_last_winner = 0
	_p_chips -= 20; _ai_chips -= 20
	_street = 0; _reveal_ai = false
	_msg = ConfigManager.t("mg_pk_preflop", "Префлоп: Чек, Рейз або Фолд?")
	AudioSfx.play_tetris_move()
	status_changed.emit(ConfigManager.t("mg_pk_chips_pot", "Ваші фішки: %d  |  Банк: %d") % [_p_chips, _pot])
	queue_redraw()


func _score_5(five: Array[Dictionary]) -> int:
	var rs: Array[int] = []
	var ss: Array[int] = []
	var counts: Dictionary = {}
	for c in five:
		var r := int(c["r"]); var s := int(c["s"])
		rs.append(r); ss.append(s)
		counts[r] = int(counts.get(r, 0)) + 1
	rs.sort(); rs.reverse()

	var is_flush := ss[0] == ss[1] and ss[1] == ss[2] and ss[2] == ss[3] and ss[3] == ss[4]
	var is_straight := (rs[0] - rs[4] == 4 and counts.size() == 5) or (rs == [14, 5, 4, 3, 2])
	var hi_str := 5 if rs == [14, 5, 4, 3, 2] else rs[0]

	var groups: Array[Vector2i] = []
	for k in counts.keys():
		groups.append(Vector2i(int(counts[k]), int(k)))
	groups.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.x > b.x if a.x != b.x else a.y > b.y
	)

	var cat := 0
	if is_straight and is_flush: cat = 8
	elif groups[0].x == 4: cat = 7
	elif groups[0].x == 3 and groups.size() > 1 and groups[1].x == 2: cat = 6
	elif is_flush: cat = 5
	elif is_straight: cat = 4
	elif groups[0].x == 3: cat = 3
	elif groups[0].x == 2 and groups.size() > 1 and groups[1].x == 2: cat = 2
	elif groups[0].x == 2: cat = 1

	var tie := hi_str * 160000 if is_straight else 0
	if not is_straight:
		var mult := 50625
		for g_item: Vector2i in groups:
			tie += g_item.y * mult
			mult /= 15
	return cat * 10000000 + tie


func _best_hand(hole: Array[Dictionary], board: Array[Dictionary]) -> int:
	var all: Array[Dictionary] = []
	all.append_array(hole); all.append_array(board)
	if all.size() < 5:
		return maxi(int(hole[0]["r"]), int(hole[1]["r"]))
	var best := 0
	var n := all.size()
	for a in range(n - 4):
		for b in range(a + 1, n - 3):
			for c in range(b + 1, n - 2):
				for d in range(c + 1, n - 1):
					for e in range(d + 1, n):
						var s := _score_5([all[a], all[b], all[c], all[d], all[e]])
						if s > best: best = s
	return best


func _ai_wants_call(raise_amt: int) -> bool:
	if _board_cards.size() < 3:
		var r0 := int(_ai_cards[0]["r"]); var r1 := int(_ai_cards[1]["r"])
		var paired := (r0 == r1) or (int(_ai_cards[0]["s"]) == int(_ai_cards[1]["s"])) or maxi(r0, r1) >= 11
		return paired or raise_amt == 0 or randf() < 0.45
	var sc := _best_hand(_ai_cards, _board_cards)
	var cat := sc / 10000000
	if cat >= 2: return true
	if cat == 1: return raise_amt <= 40 or randf() < 0.65
	return raise_amt == 0 or randf() < 0.22


func _advance_street(raise_amt: int) -> void:
	# If facing an AI bet, Check/Call matches the bet (or Raise matches + raises)
	if _pending_bet > 0:
		var call_pay := mini(_pending_bet, _p_chips)
		_p_chips -= call_pay
		_pot += call_pay
		_pending_bet = 0
		AudioSfx.play_coin()
	if raise_amt > 0:
		if not _ai_wants_call(raise_amt):
			_p_chips += _pot
			add_score(_pot)
			_street = 4; _reveal_ai = false; _last_winner = 1
			AudioSfx.play_fanfare()
			_msg = ConfigManager.t("mg_pk_ai_fold", "ШІ пасує (Фолд) — ви забрали банк +%d!") % _pot
			status_changed.emit(ConfigManager.t("mg_pk_hud", "Фішки: %d | ШІ: %d | Банк: %d") % [_p_chips, _ai_chips, _pot])
			queue_redraw()
			return
		var pay := mini(raise_amt, mini(_p_chips, _ai_chips))
		_p_chips -= pay; _ai_chips -= pay; _pot += pay * 2
		AudioSfx.play_coin()
	elif _street >= 1 and _street <= 2 and _ai_chips >= 40 and _p_chips >= 40:
		# Strong AI makes an explicit value-bet so player can choose to Call, Raise, or Fold!
		var ais_cur := _best_hand(_ai_cards, _board_cards)
		if ais_cur / 10000000 >= 2 and randf() < 0.50:
			_ai_chips -= 40
			_pot += 40
			_pending_bet = 40
			AudioSfx.play_coin()
			_msg = ConfigManager.t("mg_pk_raise", "Рейз +40") + " (AI)!"
			status_changed.emit(ConfigManager.t("mg_pk_hud", "Фішки: %d | ШІ: %d | Банк: %d") % [_p_chips, _ai_chips, _pot])
			queue_redraw()
			return

	if _street == 0:
		for _i in range(3): _board_cards.append(_deck.pop_back())
		_street = 1; _msg = ConfigManager.t("mg_pk_flop", "Флоп — ваш хід!")
	elif _street == 1:
		_board_cards.append(_deck.pop_back())
		_street = 2; _msg = ConfigManager.t("mg_pk_turn", "Терн — ваш хід!")
	elif _street == 2:
		_board_cards.append(_deck.pop_back())
		_street = 3; _msg = ConfigManager.t("mg_pk_river", "Рівер — останній торг!")
	elif _street == 3:
		_street = 4; _reveal_ai = true
		var ps := _best_hand(_p_cards, _board_cards)
		var ais := _best_hand(_ai_cards, _board_cards)
		var pi := ps / 10000000
		var aii := ais / 10000000
		var pname: String = ConfigManager.t("mg_pk_hand_%d" % pi, HAND_NAMES[pi])
		var ainame: String = ConfigManager.t("mg_pk_hand_%d" % aii, HAND_NAMES[aii])
		if ps > ais:
			_last_winner = 1
			_p_chips += _pot; add_score(_pot); AudioSfx.play_fanfare()
			_msg = ConfigManager.t("mg_pk_win", "ВИГРАШ (%s > %s) +%d!") % [pname, ainame, _pot]
		elif ais > ps:
			_last_winner = -1
			_ai_chips += _pot; AudioSfx.play_hit()
			_msg = ConfigManager.t("mg_pk_lose", "ШІ ВИГРАВ (%s > %s)") % [ainame, pname]
		else:
			_last_winner = 2
			var half := _pot / 2
			_p_chips += half; _ai_chips += _pot - half; AudioSfx.play_ui_click()
			_msg = ConfigManager.t("mg_pk_split", "ДІЛЕННЯ БАНКУ (%s)") % pname
	AudioSfx.play_tetris_move()
	status_changed.emit(ConfigManager.t("mg_pk_hud", "Фішки: %d | ШІ: %d | Банк: %d") % [_p_chips, _ai_chips, _pot])
	queue_redraw()


func _do_fold() -> void:
	_ai_chips += _pot; _pending_bet = 0; _street = 4; _reveal_ai = true; _last_winner = -1
	_msg = ConfigManager.t("mg_pk_you_fold", "Ви скинули карти (Фолд)")
	AudioSfx.play_hit()
	status_changed.emit(ConfigManager.t("mg_pk_hud", "Фішки: %d | ШІ: %d | Банк: %d") % [_p_chips, _ai_chips, _pot])
	queue_redraw()


func on_key_pressed(phys_key: int) -> void:
	if _street == 4:
		if is_action_key(phys_key): _deal_hand()
		return
	if is_action_key(phys_key) or phys_key == KEY_C:
		_advance_street(0)
	elif (phys_key == KEY_E or phys_key == KEY_B) and _p_chips >= (_pending_bet + 40) and _ai_chips >= 40:
		_advance_street(40)
	elif phys_key == KEY_F:
		_do_fold()


func on_mouse_click(pos: Vector2) -> void:
	if _street == 4:
		if BTN_NEXT.has_point(pos): _deal_hand()
		return
	if BTN_CHECK_CALL.has_point(pos):
		_advance_street(0)
	elif BTN_RAISE.has_point(pos) and _p_chips >= (_pending_bet + 40) and _ai_chips >= 40:
		_advance_street(40)
	elif BTN_FOLD.has_point(pos):
		_do_fold()


func _draw() -> void:
	draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.05, 0.24, 0.19), Color(0.02, 0.11, 0.09))
	draw_circle(Vector2(320.0, 178.0), 225.0, Color(0.14, 0.44, 0.34, 0.18))
	# Mahogany casino poker table rail & gold stitching
	draw_rect(Rect2(10, 10, 620, 380), Color(0.32, 0.17, 0.09), false, 6.0)
	draw_rect(Rect2(16, 16, 608, 368), Color(0.86, 0.70, 0.28, 0.58), false, 1.6)
	var f := ConfigManager.get_ui_font()

	# AI Hand
	for i in range(_ai_cards.size()):
		var c: Dictionary = _ai_cards[i]
		draw_playing_card(self, Vector2(262 + float(i) * 60, 24), CARD_SZ, RANKS[int(c["r"])], int(c["s"]), _reveal_ai, _last_winner == -1)
	draw_bevel_rect(self, Rect2(26, 36, 146, 42), Color(0.04, 0.14, 0.12), Color(0.84, 0.68, 0.28, 0.58), 0.14)
	draw_shadow_string(self, f, Vector2(34, 62), ConfigManager.t("mg_pk_ai_chips", "ШІ банк: %d") % _ai_chips, HORIZONTAL_ALIGNMENT_LEFT, 132, 14, Color(0.95, 0.88, 0.74))

	# Pot chip stack badge on top-right
	draw_bevel_rect(self, Rect2(458, 34, 152, 46), Color(0.06, 0.16, 0.13), Color(0.96, 0.80, 0.30, 0.72), 0.16)
	var pot_chips := clampi(_pot / 40, 1, 5)
	for ci in range(pot_chips):
		draw_gloss_orb(self, Vector2(478.0, 64.0 - float(ci) * 3.8), 9.5, Color(0.96, 0.78, 0.20) if ci % 2 == 0 else Color(0.84, 0.20, 0.22), Vector2(1.0, 1.5))
	draw_shadow_string(self, f, Vector2(494, 63), ConfigManager.t("mg_pk_pot", "БАНК: %d") % _pot, HORIZONTAL_ALIGNMENT_LEFT, 114, 16, Color(1.0, 0.88, 0.34))

	# Community 5-Card Board with embossed card slots
	draw_rect(Rect2(150, 124, 340, 98), Color(0.03, 0.13, 0.10, 0.40))
	draw_rect(Rect2(150, 124, 340, 98), Color(0.84, 0.68, 0.28, 0.28), false, 1.3)
	for i in range(5):
		var bx := 162.0 + float(i) * 64.0
		if i < _board_cards.size():
			var c: Dictionary = _board_cards[i]
			draw_playing_card(self, Vector2(bx, 134), CARD_SZ, RANKS[int(c["r"])], int(c["s"]), true)
		else:
			draw_rect(Rect2(bx, 134, CARD_SZ.x, CARD_SZ.y), Color(0.03, 0.14, 0.11, 0.55))
			draw_rect(Rect2(bx, 134, CARD_SZ.x, CARD_SZ.y), Color(0.84, 0.68, 0.28, 0.25), false, 1.4)

	# Player Hand
	for i in range(_p_cards.size()):
		var c: Dictionary = _p_cards[i]
		draw_playing_card(self, Vector2(262 + float(i) * 60, 250), CARD_SZ, RANKS[int(c["r"])], int(c["s"]), true, _last_winner == 1)
	draw_bevel_rect(self, Rect2(26, 260, 160, 42), Color(0.04, 0.14, 0.12), Color(0.45, 0.90, 0.58, 0.55), 0.14)
	draw_shadow_string(self, f, Vector2(34, 286), ConfigManager.t("mg_pk_your_chips", "Ваші фішки: %d") % _p_chips, HORIZONTAL_ALIGNMENT_LEFT, 146, 14, Color(0.45, 0.98, 0.60))

	# Live player hand category badge from Flop onward
	if _board_cards.size() >= 3:
		var p_cat := _best_hand(_p_cards, _board_cards) / 10000000
		var p_hand_lbl: String = ConfigManager.t("mg_pk_hand_%d" % p_cat, HAND_NAMES[p_cat])
		draw_bevel_rect(self, Rect2(448, 260, 162, 42), Color(0.06, 0.18, 0.15), Color(0.92, 0.78, 0.34, 0.65), 0.14)
		draw_shadow_string(self, f, Vector2(452, 286), p_hand_lbl, HORIZONTAL_ALIGNMENT_CENTER, 154, 13, Color(1.0, 0.92, 0.56))

	draw_shadow_string(self, f, Vector2(110, 240), _msg, HORIZONTAL_ALIGNMENT_CENTER, 420, 15, Color(1.0, 0.95, 0.68))

	if _street < 4:
		var call_lbl := (ConfigManager.t("mg_pk_call", "Чек / Далі") + " (+%d)" % _pending_bet) if _pending_bet > 0 else ConfigManager.t("mg_pk_call", "Чек / Далі")
		draw_ui_btn(self, BTN_CHECK_CALL, call_lbl, true, Color(0.28, 0.88, 0.54))
		draw_ui_btn(self, BTN_RAISE, ConfigManager.t("mg_pk_raise", "Рейз +40"), _p_chips >= (_pending_bet + 40) and _ai_chips >= 40, Color(0.94, 0.78, 0.28))
		draw_ui_btn(self, BTN_FOLD, ConfigManager.t("mg_pk_fold", "Фолд"), true, Color(0.92, 0.35, 0.30))
	else:
		draw_ui_btn(self, BTN_NEXT, ConfigManager.t("mg_pk_next", "Наступна роздача"), true, Color(0.28, 0.88, 0.54))
	draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.26)
