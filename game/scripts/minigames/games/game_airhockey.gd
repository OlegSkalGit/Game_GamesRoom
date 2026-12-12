extends MinigameBase

const TOTAL_LEVELS := 10
const RINK := Rect2(32.0, 44.0, 576.0, 320.0)
const GOAL_TOP := 146.0
const GOAL_BOT := 262.0
const MALLET_R := 20.0
const PUCK_R := 13.0
const BTN_PREV := Rect2(14.0, 10.0, 82.0, 26.0)
const BTN_MODE := Rect2(420.0, 10.0, 114.0, 26.0)
const BTN_NEXT := Rect2(544.0, 10.0, 82.0, 26.0)

var _two_player: bool = false
var _lvl: int = 1
var _p_pos: Vector2 = Vector2(120, 204)
var _p_vel: Vector2 = Vector2.ZERO
var _ai_pos: Vector2 = Vector2(520, 204)
var _ai_vel: Vector2 = Vector2.ZERO
var _puck_pos: Vector2 = Vector2(320, 204)
var _puck_vel: Vector2 = Vector2.ZERO
var _mouse_target: Vector2 = Vector2(120, 204)
var _p_goals: int = 0
var _ai_goals: int = 0
var _target_goals: int = 3
var _bumpers: Array = [] # {"pos": Vector2, "r": float}
var _sparks: Array = []
var _stage_clear: bool = false
var _solved_lvls: Dictionary = {}


func get_game_title() -> String:
	return ConfigManager.t("g_airhockey", "Аерохокей")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_ah_hint", "Миша або WASD/Стрілки — рух битки | Забий 3 голи для перемоги | PgUp/PgDn — арена")


func reset_game() -> void:
	_lvl = clampi(_lvl, 1, TOTAL_LEVELS)
	_load_level(_lvl)
	super.reset_game()


func _load_level(lv: int) -> void:
	_lvl = clampi(lv, 1, TOTAL_LEVELS)
	_p_goals = 0
	_ai_goals = 0
	_target_goals = 3 if _lvl < 8 else 5
	_stage_clear = false
	game_over = false
	_bumpers.clear()
	match _lvl:
		4:
			_bumpers = [{"pos": Vector2(320, 118), "r": 16.0}, {"pos": Vector2(320, 290), "r": 16.0}]
		5:
			_bumpers = [{"pos": Vector2(230, 130), "r": 14.0}, {"pos": Vector2(410, 278), "r": 14.0}]
		6:
			_bumpers = [{"pos": Vector2(240, 204), "r": 16.0}, {"pos": Vector2(400, 204), "r": 16.0}]
		7:
			_bumpers = [{"pos": Vector2(320, 110), "r": 15.0}, {"pos": Vector2(320, 204), "r": 18.0}, {"pos": Vector2(320, 298), "r": 15.0}]
		8:
			_bumpers = [{"pos": Vector2(215, 115), "r": 15.0}, {"pos": Vector2(215, 293), "r": 15.0}, {"pos": Vector2(425, 115), "r": 15.0}, {"pos": Vector2(425, 293), "r": 15.0}]
		9:
			_bumpers = [{"pos": Vector2(260, 145), "r": 16.0}, {"pos": Vector2(260, 263), "r": 16.0}, {"pos": Vector2(380, 145), "r": 16.0}, {"pos": Vector2(380, 263), "r": 16.0}]
		10:
			_bumpers = [{"pos": Vector2(320, 102), "r": 15.0}, {"pos": Vector2(320, 204), "r": 18.0}, {"pos": Vector2(320, 306), "r": 15.0}, {"pos": Vector2(215, 152), "r": 13.0}, {"pos": Vector2(425, 256), "r": 13.0}]
	_reset_round(1)
	status_changed.emit(ConfigManager.t("mg_ah_start", "Арена %d/%d — Перший до %d голів!") % [_lvl, TOTAL_LEVELS, _target_goals])
	queue_redraw()


func _reset_round(serve_dir: int) -> void:
	_p_pos = Vector2(115.0, 204.0)
	_p_vel = Vector2.ZERO
	_mouse_target = _p_pos
	_ai_pos = Vector2(525.0, 204.0)
	_ai_vel = Vector2.ZERO
	_puck_pos = Vector2(280.0 if serve_dir < 0 else 360.0, 204.0)
	_puck_vel = Vector2(float(serve_dir) * 165.0, randf_range(-110.0, 110.0))


func _hit_mallet(m_pos: Vector2, m_vel: Vector2) -> void:
	var d := _puck_pos - m_pos
	var dist := d.length()
	var min_d := MALLET_R + PUCK_R
	if dist < min_d and dist > 0.001:
		var n := d / dist
		_puck_pos = m_pos + n * (min_d + 1.5)
		var rel_spd := maxf(290.0, (_puck_vel - m_vel).length() * 0.96 + m_vel.length() * 0.45)
		_puck_vel = n * clampf(rel_spd, 240.0, 740.0) + m_vel * 0.22
		for _i in range(6):
			_sparks.append({"p": _puck_pos, "v": Vector2.from_angle(randf() * TAU) * randf_range(60, 180), "t": 0.28})
		AudioSfx.play_paddle_hit()


func on_mouse_move(pos: Vector2) -> void:
	if _two_player:
		return
	_mouse_target = Vector2(clampf(pos.x, RINK.position.x + MALLET_R, 320.0 - MALLET_R), clampf(pos.y, RINK.position.y + MALLET_R, RINK.end.y - MALLET_R))


func on_mouse_click(pos: Vector2) -> void:
	if BTN_MODE.has_point(pos): _two_player = not _two_player; AudioSfx.play_ui_click(); reset_game(); return
	if BTN_PREV.has_point(pos): _load_level(TOTAL_LEVELS if _lvl <= 1 else _lvl - 1); AudioSfx.play_ui_click(); return
	if BTN_NEXT.has_point(pos): _load_level(1 if _lvl >= TOTAL_LEVELS else _lvl + 1); AudioSfx.play_ui_click(); return
	on_mouse_move(pos)


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEUP: _load_level(TOTAL_LEVELS if _lvl <= 1 else _lvl - 1)
	elif phys_key == KEY_PAGEDOWN: _load_level(1 if _lvl >= TOTAL_LEVELS else _lvl + 1)


func step_game(delta: float) -> void:
	if game_over or _stage_clear:
		queue_redraw(); return

	# Move P1 mallet (1P: WASD/Arrows/mouse; 2P: WASD + Space sprint)
	var kdir := get_move_vec(0, _two_player)
	var old_p := _p_pos
	var p1_spd := 500.0 if (_two_player and is_player_action_held(0, true)) else 380.0
	if kdir.length() > 0.1:
		_p_pos += kdir.normalized() * p1_spd * delta
		_mouse_target = _p_pos
	elif not _two_player:
		_p_pos = _p_pos.move_toward(_mouse_target, 560.0 * delta)
	_p_pos.x = clampf(_p_pos.x, RINK.position.x + MALLET_R, 320.0 - MALLET_R)
	_p_pos.y = clampf(_p_pos.y, RINK.position.y + MALLET_R, RINK.end.y - MALLET_R)
	_p_vel = (_p_pos - old_p) / maxf(delta, 0.001)

	# Move P2 mallet (2P: Arrows + Ctrl/NumPad0 sprint; 1P: AI)
	var old_ai := _ai_pos
	if _two_player:
		var kdir2 := get_move_vec(1, true)
		var p2_spd := 500.0 if is_player_action_held(1, true) else 380.0
		if kdir2.length() > 0.1:
			_ai_pos += kdir2.normalized() * p2_spd * delta
	else:
		var ai_spd := 220.0 + float(_lvl) * 28.0
		var ai_tx := 536.0
		var ai_ty := clampf(_puck_pos.y, GOAL_TOP + 12.0, GOAL_BOT - 12.0)
		if _puck_pos.x > 310.0 and _puck_pos.x < _ai_pos.x + 10.0:
			ai_tx = clampf(_puck_pos.x + 12.0, 320.0 + MALLET_R, RINK.end.x - MALLET_R)
			ai_ty = clampf(_puck_pos.y, RINK.position.y + MALLET_R, RINK.end.y - MALLET_R)
		_ai_pos = _ai_pos.move_toward(Vector2(ai_tx, ai_ty), ai_spd * delta)
	_ai_pos.x = clampf(_ai_pos.x, 320.0 + MALLET_R, RINK.end.x - MALLET_R)
	_ai_pos.y = clampf(_ai_pos.y, RINK.position.y + MALLET_R, RINK.end.y - MALLET_R)
	_ai_vel = (_ai_pos - old_ai) / maxf(delta, 0.001)

	# Sub-step puck physics
	for _s in range(3):
		var dt := delta / 3.0
		_puck_pos += _puck_vel * dt
		_puck_vel *= pow(0.92, dt)
		if _puck_vel.length() < 35.0:
			_puck_vel = _puck_vel.normalized() * 90.0 if _puck_vel.length() > 1.0 else Vector2(110.0, 50.0)

		_hit_mallet(_p_pos, _p_vel)
		_hit_mallet(_ai_pos, _ai_vel)

		for bmp: Dictionary in _bumpers:
			var bp: Vector2 = bmp["pos"]
			var br: float = float(bmp["r"])
			var bd := _puck_pos - bp
			var bdist := bd.length()
			if bdist < br + PUCK_R and bdist > 0.001:
				var bn := bd / bdist
				_puck_pos = bp + bn * (br + PUCK_R + 1.0)
				_puck_vel = _puck_vel.bounce(bn) * 1.04
				AudioSfx.play_ricochet()

		var in_goal_y := _puck_pos.y >= GOAL_TOP and _puck_pos.y <= GOAL_BOT
		if _puck_pos.x < RINK.position.x + PUCK_R:
			if in_goal_y:
				_ai_goals += 1
				AudioSfx.play_fanfare() if (_two_player and _ai_goals >= _target_goals) else AudioSfx.play_hit()
				if _ai_goals >= _target_goals:
					game_over = true
					if _two_player:
						status_changed.emit(ConfigManager.t("mg_p2_wins_score", "ПЕРЕМОГА ГРАВЦЯ 2 (%d:%d)! [R] — реванш") % [_p_goals, _ai_goals])
					else:
						status_changed.emit(ConfigManager.t("mg_ah_lose", "AI переміг %d:%d! [R] — реванш") % [_p_goals, _ai_goals])
				else:
					_reset_round(1)
				queue_redraw(); return
			_puck_pos.x = RINK.position.x + PUCK_R; _puck_vel.x = absf(_puck_vel.x); AudioSfx.play_ricochet()
		elif _puck_pos.x > RINK.end.x - PUCK_R:
			if in_goal_y:
				_p_goals += 1
				add_score(120)
				AudioSfx.play_goal()
				if _p_goals >= _target_goals:
					if _two_player:
						game_over = true
						AudioSfx.play_fanfare()
						status_changed.emit(ConfigManager.t("mg_p1_wins_score", "ПЕРЕМОГА ГРАВЦЯ 1 (%d:%d)! [R] — реванш") % [_p_goals, _ai_goals])
					else:
						_stage_clear = true
						_solved_lvls[_lvl] = true
						add_score(200)
						AudioSfx.play_fanfare()
						status_changed.emit(ConfigManager.t("mg_ah_win", "ПЕРЕМОГА на Арені %d! Натисніть «Наст. ▶» або [PgDn]") % _lvl)
				else:
					_reset_round(-1)
				queue_redraw(); return
			_puck_pos.x = RINK.end.x - PUCK_R; _puck_vel.x = -absf(_puck_vel.x); AudioSfx.play_ricochet()

		if _puck_pos.y < RINK.position.y + PUCK_R:
			_puck_pos.y = RINK.position.y + PUCK_R; _puck_vel.y = absf(_puck_vel.y); AudioSfx.play_ricochet()
		elif _puck_pos.y > RINK.end.y - PUCK_R:
			_puck_pos.y = RINK.end.y - PUCK_R; _puck_vel.y = -absf(_puck_vel.y); AudioSfx.play_ricochet()

	for i in range(_sparks.size() - 1, -1, -1):
		_sparks[i]["t"] = float(_sparks[i]["t"]) - delta
		_sparks[i]["p"] = (_sparks[i]["p"] as Vector2) + (_sparks[i]["v"] as Vector2) * delta
		if float(_sparks[i]["t"]) <= 0.0:
			_sparks.remove_at(i)
	queue_redraw()


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	draw_rect(Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.03, 0.05, 0.09))

	# Ice Rink Surface
	draw_rect(RINK, Color(0.06, 0.11, 0.18))
	draw_rect(RINK, Color(0.24, 0.82, 0.98), false, 3.0)
	draw_line(Vector2(320, RINK.position.y), Vector2(320, RINK.end.y), Color(0.92, 0.22, 0.26, 0.55), 2.5)
	draw_circle(Vector2(320, 204), 46.0, Color(0.24, 0.82, 0.98, 0.45), false, 2.0)

	# Goal zones
	draw_rect(Rect2(RINK.position.x - 10, GOAL_TOP, 14, GOAL_BOT - GOAL_TOP), Color(0.18, 0.72, 0.98))
	draw_rect(Rect2(RINK.end.x - 4, GOAL_TOP, 14, GOAL_BOT - GOAL_TOP), Color(0.96, 0.26, 0.30))

	for bmp: Dictionary in _bumpers:
		var bp: Vector2 = bmp["pos"]; var br: float = float(bmp["r"])
		draw_circle(bp, br, Color(0.98, 0.76, 0.18))
		draw_circle(bp, br * 0.55, Color(0.18, 0.12, 0.04))

	for sp: Dictionary in _sparks:
		draw_circle(sp["p"], 3.0, Color(0.98, 0.86, 0.36, clampf(float(sp["t"]) * 3.5, 0.0, 1.0)))

	# Player mallet, AI mallet & puck
	draw_circle(_p_pos, MALLET_R, Color(0.20, 0.74, 0.98))
	draw_circle(_p_pos, MALLET_R * 0.52, Color(0.10, 0.32, 0.58))
	draw_circle(_ai_pos, MALLET_R, Color(0.96, 0.28, 0.32))
	draw_circle(_ai_pos, MALLET_R * 0.52, Color(0.48, 0.08, 0.12))
	draw_circle(_puck_pos, PUCK_R, Color(0.98, 0.96, 0.42))
	draw_circle(_puck_pos, PUCK_R, Color.WHITE, false, 2.0)

	draw_string(f, Vector2(110, 28), ConfigManager.t("mg_ah_arena", "АРЕНА %d/%d") % [_lvl, TOTAL_LEVELS], HORIZONTAL_ALIGNMENT_LEFT, 130, 15, Color(0.36, 0.88, 1.0))
	draw_string(f, Vector2(240, 29), ConfigManager.t("mg_ah_score", "%d  :  %d   (до %d)") % [_p_goals, _ai_goals, _target_goals], HORIZONTAL_ALIGNMENT_CENTER, 160, 17, Color(1.0, 0.88, 0.38))
	draw_ui_btn(self, BTN_PREV, ConfigManager.t("mg_prev", "◀ Попер."), true, Color(0.82, 0.66, 0.28))
	draw_mode_btn(self, BTN_MODE, _two_player)
	draw_ui_btn(self, BTN_NEXT, ConfigManager.t("mg_next", "Наст. ▶"), true, Color(0.28, 0.86, 0.56) if _stage_clear else Color(0.82, 0.66, 0.28))

	if _stage_clear:
		draw_rect(Rect2(130, 368, 380, 28), Color(0.10, 0.44, 0.20, 0.94))
		draw_string(f, Vector2(130, 387), ConfigManager.t("mg_victory_score_next", "ПЕРЕМОГА %d:%d! «Наст. ▶» або [PgDn]") % [_p_goals, _ai_goals], HORIZONTAL_ALIGNMENT_CENTER, 380, 13, Color.WHITE)
	elif game_over:
		if _two_player:
			var ov := (ConfigManager.t("mg_p1_wins_short", "ГР. 1 ПЕРЕМІГ (%d:%d)") if _p_goals > _ai_goals else ConfigManager.t("mg_p2_wins_short", "ГР. 2 ПЕРЕМІГ (%d:%d)")) % [_p_goals, _ai_goals]
			draw_game_over_banner(ConfigManager.t("mg_banner_restart", "%s — [R] Restart") % ov)
		else:
			draw_game_over_banner()
