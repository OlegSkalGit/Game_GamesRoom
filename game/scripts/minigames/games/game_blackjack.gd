extends MinigameBase

# Casino Blackjack 21 (Блекджек) vs Dealer AI
const RANKS := ["", "", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"]
const CARD_SZ := Vector2(58, 84)
const BTN_HIT := Rect2(140, 336, 110, 38)
const BTN_STAND := Rect2(265, 336, 110, 38)
const BTN_DOUBLE := Rect2(390, 336, 110, 38)
const BTN_DEAL := Rect2(245, 336, 150, 38)

var _deck: Array[Dictionary] = []
var _chips: int = 1000
var _bet: int = 50
var _p_hand: Array[Dictionary] = []
var _d_hand: Array[Dictionary] = []
var _state: String = "PLAYER" # "PLAYER", "DEALER", "DONE"
var _msg: String = ""
var _dealer_t: float = 0.0
var _doubled: bool = false


func get_game_title() -> String:
	return ConfigManager.t("g_blackjack", "Блекджек")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_blackjack", "ЛКМ або H/Пробіл — Ще | S — Досить | D — Подвоїти | R — новий банк | Esc — вийти")


func reset_game() -> void:
	_chips = 1000; _bet = 50
	_new_deck()
	super.reset_game()
	_deal_round()


func _new_deck() -> void:
	_deck.clear()
	for _shoe in range(2):
		for s in range(4):
			for r in range(2, 15):
				_deck.append({"r": r, "s": s})
	_deck.shuffle()


func _hand_value(hand: Array[Dictionary]) -> int:
	var sum := 0; var aces := 0
	for c in hand:
		var r := int(c["r"])
		if r == 14: aces += 1; sum += 11
		elif r >= 10: sum += 10
		else: sum += r
	while sum > 21 and aces > 0:
		sum -= 10; aces -= 1
	return sum


func _deal_round() -> void:
	_doubled = false
	if _chips < _bet:
		_chips = 1000
		_msg = ConfigManager.t("mg_bj_bankrupt", "Банкрот! Новий кредит 1000 фішок")
	if _deck.size() < 20:
		_new_deck()
	_chips -= _bet
	_p_hand.clear(); _d_hand.clear()
	_p_hand.append(_deck.pop_back()); _d_hand.append(_deck.pop_back())
	_p_hand.append(_deck.pop_back()); _d_hand.append(_deck.pop_back())
	_state = "PLAYER"
	AudioSfx.play_tetris_move()

	if _hand_value(_p_hand) == 21:
		if _hand_value(_d_hand) == 21:
			_chips += _bet
			_state = "DONE"
			_msg = ConfigManager.t("mg_bj_push_nat", "ОБОПІЛЬНИЙ БЛЕКДЖЕК — Нічия (Push)")
			AudioSfx.play_ui_click()
		else:
			_chips += int(_bet * 2.5)
			add_score(150)
			_state = "DONE"
			_msg = ConfigManager.t("mg_bj_nat", "БЛЕКДЖЕК! Ви виграли +%d!") % int(_bet * 1.5)
			AudioSfx.play_fanfare()
	else:
		_msg = ConfigManager.t("mg_bj_turn", "Ваш хід: Ще чи Досить?")
	status_changed.emit(ConfigManager.t("mg_bj_status", "Фішки: %d  |  Ставка: %d") % [_chips, _bet])
	queue_redraw()


func _hit() -> void:
	if _state != "PLAYER": return
	_p_hand.append(_deck.pop_back())
	AudioSfx.play_tetris_move()
	var pv := _hand_value(_p_hand)
	if pv > 21:
		_state = "DONE"
		_msg = ConfigManager.t("mg_bj_bust", "ПЕРЕБІР (%d)! Дилер виграв") % pv
		AudioSfx.play_hit()
	elif pv == 21:
		_stand()
		return
	queue_redraw()


func _stand() -> void:
	if _state != "PLAYER": return
	_state = "DEALER"
	_dealer_t = 0.42
	_msg = ConfigManager.t("mg_bj_dealer_turn", "Хід дилера...")
	queue_redraw()


func _double_down() -> void:
	if _state != "PLAYER" or _p_hand.size() != 2 or _chips < _bet: return
	_chips -= _bet
	_bet *= 2
	_p_hand.append(_deck.pop_back())
	AudioSfx.play_coin()
	if _hand_value(_p_hand) > 21:
		_state = "DONE"
		_msg = ConfigManager.t("mg_bj_bust_dbl", "ПЕРЕБІР ПІСЛЯ ПОДВОЄННЯ!")
		_bet /= 2
		AudioSfx.play_hit()
	else:
		_doubled = true
		_stand()
	queue_redraw()


func on_key_pressed(phys_key: int) -> void:
	if _state == "DONE":
		if is_action_key(phys_key): _deal_round()
		return
	if phys_key == KEY_H or is_action_key(phys_key): _hit()
	elif phys_key == KEY_S: _stand()
	elif phys_key == KEY_D: _double_down()


func step_game(delta: float) -> void:
	if _state == "DEALER":
		_dealer_t -= delta
		if _dealer_t <= 0.0:
			var dv := _hand_value(_d_hand)
			if dv < 17:
				_d_hand.append(_deck.pop_back())
				AudioSfx.play_tetris_move()
				_dealer_t = 0.45
			else:
				var pv := _hand_value(_p_hand)
				_state = "DONE"
				if dv > 21 or pv > dv:
					_chips += _bet * 2
					add_score(_bet)
					_msg = ConfigManager.t("mg_bj_win", "ПЕРЕМОГА! (%d проти %d)") % [pv, dv]
					AudioSfx.play_fanfare()
				elif pv == dv:
					_chips += _bet
					_msg = ConfigManager.t("mg_bj_tie", "РІВНО (%d:%d) — ставка повернена") % [pv, dv]
					AudioSfx.play_ui_click()
				else:
					_msg = ConfigManager.t("mg_bj_dealer_win", "Дилер виграв (%d проти %d)") % [dv, pv]
					AudioSfx.play_hit()
				status_changed.emit(ConfigManager.t("mg_bj_status", "Фішки: %d  |  Ставка: %d") % [_chips, _bet])
				if _doubled:
					_bet = maxi(50, _bet / 2)
					_doubled = false
			queue_redraw()


func on_mouse_click(pos: Vector2) -> void:
	if _state == "PLAYER":
		if BTN_HIT.has_point(pos): _hit()
		elif BTN_STAND.has_point(pos): _stand()
		elif BTN_DOUBLE.has_point(pos): _double_down()
	elif _state == "DONE":
		if BTN_DEAL.has_point(pos): _deal_round()


func _draw() -> void:
	draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.05, 0.25, 0.15), Color(0.02, 0.12, 0.08))
	draw_arc(Vector2(320, 40), 272.0, 0.24, PI - 0.24, 48, Color(0.86, 0.70, 0.28, 0.62), 2.5)
	draw_arc(Vector2(320, 40), 265.0, 0.26, PI - 0.26, 48, Color(0.86, 0.70, 0.28, 0.24), 1.0)
	var f := ConfigManager.get_ui_font()
	draw_shadow_string(self, f, Vector2(120, 198), "BLACKJACK PAYS 3:2  •  DEALER STANDS ON 17", HORIZONTAL_ALIGNMENT_CENTER, 400, 12, Color(0.88, 0.78, 0.45, 0.85))

	# Dealer Hand
	var dx := 320.0 - float(_d_hand.size()) * 32.0
	for i in range(_d_hand.size()):
		var show := (i == 0 or _state != "PLAYER")
		var c: Dictionary = _d_hand[i]
		draw_playing_card(self, Vector2(dx + float(i) * 64.0, 26), CARD_SZ, RANKS[int(c["r"])], int(c["s"]), show)
	var dv_txt := "?" if _state == "PLAYER" else str(_hand_value(_d_hand))
	draw_shadow_string(self, f, Vector2(20, 68), ConfigManager.t("mg_bj_dealer_lbl", "Дилер: %s") % dv_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.95, 0.88, 0.75))

	# Player Hand
	var px := 320.0 - float(_p_hand.size()) * 32.0
	for i in range(_p_hand.size()):
		var c: Dictionary = _p_hand[i]
		draw_playing_card(self, Vector2(px + float(i) * 64.0, 214), CARD_SZ, RANKS[int(c["r"])], int(c["s"]), true)
	draw_shadow_string(self, f, Vector2(20, 260), ConfigManager.t("mg_bj_you_lbl", "Ви: %d") % _hand_value(_p_hand), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.98, 0.94, 0.72))
	draw_shadow_string(self, f, Vector2(20, 290), ConfigManager.t("mg_bj_bank_lbl", "Банк: %d") % _chips, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.45, 0.95, 0.58))

	draw_shadow_string(self, f, Vector2(100, 158), _msg, HORIZONTAL_ALIGNMENT_CENTER, 440, 17, Color(1.0, 0.94, 0.65))

	if _state == "PLAYER":
		draw_ui_btn(self, BTN_HIT, ConfigManager.t("mg_bj_hit", "Ще (H)"), true)
		draw_ui_btn(self, BTN_STAND, ConfigManager.t("mg_bj_stand", "Досить (S)"), true)
		draw_ui_btn(self, BTN_DOUBLE, ConfigManager.t("mg_bj_double", "Подвоїти (D)"), _p_hand.size() == 2 and _chips >= _bet)
	elif _state == "DONE":
		draw_ui_btn(self, BTN_DEAL, ConfigManager.t("mg_bj_deal", "Нова роздача"), true)
	draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.28)
