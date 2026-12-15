extends MinigameBase

const TOTAL_STAGES := 8
const PADDLE_H := 82.0
const PADDLE_W := 14.0
const BALL_R := 8.5
const BTN_MODE := Rect2(496.0, 14.0, 118.0, 24.0)

var _two_player: bool = false
var _stage: int = 1
var _p_y: float = 200.0
var _ai_y: float = 200.0
var _ball: Vector2 = Vector2(320, 200)
var _vel: Vector2 = Vector2(280, 140)
var _trail: Array = []
var _p_pts: int = 0
var _ai_pts: int = 0
var _bumpers: Array = []
var _anim_t: float = 0.0
var _stage_clear: bool = false


func get_game_title() -> String:
	return ConfigManager.t("g_pong", "Теніс")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_pong", "W/S або ↑/↓ або Миша — ракетка | Сет до 5 очок (8 етапів турніру) | PgUp/PgDn — етап | R — заново")


func reset_game() -> void:
	_stage = clampi(_stage, 1, TOTAL_STAGES)
	_start_stage(_stage)
	super.reset_game()


func _start_stage(st: int) -> void:
	_stage = clampi(st, 1, TOTAL_STAGES)
	_p_pts = 0
	_ai_pts = 0
	_p_y = 200.0
	_ai_y = 200.0
	_stage_clear = false
	game_over = false
	_bumpers.clear()
	match _stage:
		3: _bumpers = [{"p": Vector2(320, 130), "r": 16.0}, {"p": Vector2(320, 270), "r": 16.0}]
		4: _bumpers = [{"p": Vector2(320, 200), "r": 22.0}]
		5: _bumpers = [{"p": Vector2(250, 120), "r": 15.0}, {"p": Vector2(390, 280), "r": 15.0}]
		6: _bumpers = [{"p": Vector2(320, 100), "r": 16.0}, {"p": Vector2(320, 200), "r": 18.0}, {"p": Vector2(320, 300), "r": 16.0}]
		7: _bumpers = [{"p": Vector2(240, 140), "r": 15.0}, {"p": Vector2(240, 260), "r": 15.0}, {"p": Vector2(400, 140), "r": 15.0}, {"p": Vector2(400, 260), "r": 15.0}]
		8: _bumpers = [{"p": Vector2(320, 95), "r": 16.0}, {"p": Vector2(320, 200), "r": 20.0}, {"p": Vector2(320, 305), "r": 16.0}]
	_serve(true)


func _serve(to_right: bool) -> void:
	_ball = Vector2(320.0, 200.0)
	var ang := randf_range(-0.50, 0.50)
	var spd := 305.0 + float(_stage - 1) * 20.0
	_vel = Vector2(cos(ang) * (1.0 if to_right else -1.0), sin(ang)) * spd
	_trail.clear()
	status_changed.emit((ConfigManager.t("mg_pong_status_2p", "Етап %d/%d  |  Гр.1 %d — %d Гр.2") if _two_player else ConfigManager.t("mg_pong_status_1p", "Турнір %d/%d  |  Рахунок: Ви %d — %d Бот")) % [_stage, TOTAL_STAGES, _p_pts, _ai_pts])
	queue_redraw()


func on_mouse_click(pos: Vector2) -> void:
	if BTN_MODE.has_point(pos):
		_two_player = not _two_player
		AudioSfx.play_ui_click()
		reset_game()


func on_mouse_move(pos: Vector2) -> void:
	if game_over or _two_player:
		return
	_p_y = clampf(pos.y, PADDLE_H * 0.5 + 10.0, CANVAS_SIZE.y - PADDLE_H * 0.5 - 10.0)


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEDOWN:
		_start_stage(1 if _stage >= TOTAL_STAGES else _stage + 1)
	elif phys_key == KEY_PAGEUP:
		_start_stage(TOTAL_STAGES if _stage <= 1 else _stage - 1)


func step_game(delta: float) -> void:
	_anim_t += delta
	if game_over or _stage_clear:
		return
	var move_dir := get_move_vec(0, _two_player).y
	_p_y = clampf(_p_y + move_dir * 400.0 * delta, PADDLE_H * 0.5 + 10.0, CANVAS_SIZE.y - PADDLE_H * 0.5 - 10.0)

	if _two_player:
		var mv2 := get_move_vec(1, true).y
		_ai_y = clampf(_ai_y + mv2 * 400.0 * delta, PADDLE_H * 0.5 + 10.0, CANVAS_SIZE.y - PADDLE_H * 0.5 - 10.0)
	else:
		var ai_spd := 255.0 + float(_stage) * 24.0
		var target_ai := _ball.y if _vel.x > 0.0 else 200.0
		_ai_y = move_toward(_ai_y, target_ai, ai_spd * delta)
		_ai_y = clampf(_ai_y, PADDLE_H * 0.5 + 10.0, CANVAS_SIZE.y - PADDLE_H * 0.5 - 10.0)

	_ball += _vel * delta
	_trail.push_front(_ball)
	if _trail.size() > 10:
		_trail.pop_back()

	if _ball.y < BALL_R + 10.0:
		_ball.y = BALL_R + 10.0
		_vel.y = absf(_vel.y)
		AudioSfx.play_paddle_hit(-0.3)
	elif _ball.y > CANVAS_SIZE.y - BALL_R - 10.0:
		_ball.y = CANVAS_SIZE.y - BALL_R - 10.0
		_vel.y = -absf(_vel.y)
		AudioSfx.play_paddle_hit(-0.3)

	for bmp in _bumpers:
		var bp: Vector2 = bmp["p"]; var br := float(bmp["r"])
		var bd := _ball - bp
		var dist := bd.length()
		if dist < br + BALL_R and dist > 0.001:
			var bn := bd / dist
			_ball = bp + bn * (br + BALL_R + 1.0)
			_vel = _vel.bounce(bn)
			AudioSfx.play_ricochet()

	if _vel.x < 0.0 and _ball.x - BALL_R <= 32.0 + PADDLE_W and _ball.x > 20.0:
		if absf(_ball.y - _p_y) <= PADDLE_H * 0.5 + BALL_R:
			var rel := clampf((_ball.y - _p_y) / (PADDLE_H * 0.5), -1.0, 1.0)
			var boost := 1.12 if is_player_action_held(0, _two_player) else 1.06
			var spd := minf(_vel.length() * boost, 650.0)
			var ang := rel * 0.95
			_vel = Vector2(cos(ang), sin(ang)) * spd
			_ball.x = 32.0 + PADDLE_W + BALL_R
			add_score(10)
			AudioSfx.play_paddle_hit(0.2)

	if _vel.x > 0.0 and _ball.x + BALL_R >= 594.0 and _ball.x < 620.0:
		if absf(_ball.y - _ai_y) <= PADDLE_H * 0.5 + BALL_R:
			var rel := clampf((_ball.y - _ai_y) / (PADDLE_H * 0.5), -1.0, 1.0)
			var boost2 := 1.12 if (_two_player and is_player_action_held(1, true)) else 1.05
			var spd := minf(_vel.length() * boost2, 650.0)
			var ang := rel * 0.95
			_vel = Vector2(-cos(ang), sin(ang)) * spd
			_ball.x = 594.0 - BALL_R
			AudioSfx.play_paddle_hit(-0.1)

	var win_pts := 5
	if _ball.x < -12.0:
		_ai_pts += 1
		AudioSfx.play_hit()
		if _ai_pts >= win_pts:
			game_over = true
			if _two_player:
				AudioSfx.play_fanfare()
				status_changed.emit(ConfigManager.t("mg_p2_wins_score", "ПЕРЕМОГА ГРАВЦЯ 2 (%d:%d)! [R] — реванш") % [_p_pts, _ai_pts])
			else:
				status_changed.emit(ConfigManager.t("mg_pong_lose_stage", "Бот виграв етап %d (%d:%d)! R — реванш") % [_stage, _p_pts, _ai_pts])
		else:
			_serve(true)
	elif _ball.x > CANVAS_SIZE.x + 12.0:
		_p_pts += 1
		add_score(100)
		AudioSfx.play_goal()
		if _p_pts >= win_pts:
			add_score(250 + _stage * 60)
			AudioSfx.play_fanfare()
			if _two_player:
				game_over = true
				status_changed.emit(ConfigManager.t("mg_p1_wins_score", "ПЕРЕМОГА ГРАВЦЯ 1 (%d:%d)! [R] — реванш") % [_p_pts, _ai_pts])
			elif _stage < TOTAL_STAGES:
				_start_stage(_stage + 1)
			else:
				game_over = true
				status_changed.emit(ConfigManager.t("mg_pong_champ", "ЧЕМПІОН УСІХ 8 ЕТАПІВ (%d:%d)! [R] — заново") % [_p_pts, _ai_pts])
		else:
			_serve(false)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.04, 0.08, 0.06))
	draw_rect(Rect2(10, 10, CANVAS_SIZE.x - 20, CANVAS_SIZE.y - 20), Color(0.22, 0.65, 0.44), false, 2.0)
	for dy: int in range(20, 385, 22):
		draw_rect(Rect2(318, dy, 4, 12), Color(0.85, 0.90, 0.86, 0.35))
	for bmp in _bumpers:
		draw_circle(bmp["p"], float(bmp["r"]), Color(0.96, 0.72, 0.18))
		draw_circle(bmp["p"], float(bmp["r"]) * 0.55, Color(0.24, 0.16, 0.06))
	for i: int in range(_trail.size()):
		var a := 0.45 * (1.0 - float(i) / float(_trail.size()))
		draw_circle(_trail[i], BALL_R * (1.0 - float(i) * 0.06), Color(0.98, 0.84, 0.24, a))
	draw_circle(_ball, BALL_R, Color.WHITE)
	draw_rect(Rect2(32.0, _p_y - PADDLE_H * 0.5, PADDLE_W, PADDLE_H), Color(0.22, 0.78, 0.98))
	draw_rect(Rect2(594.0, _ai_y - PADDLE_H * 0.5, PADDLE_W, PADDLE_H), Color(0.96, 0.34, 0.30))
	var f := ConfigManager.get_ui_font()
	draw_string(f, Vector2(20, 34), ConfigManager.t("mg_pong_stage_lbl", "Етап %d/%d") % [_stage, TOTAL_STAGES], HORIZONTAL_ALIGNMENT_LEFT, 160, 15, Color(0.36, 0.88, 1.0))
	draw_string(f, Vector2(210, 56), "%d   :   %d" % [_p_pts, _ai_pts], HORIZONTAL_ALIGNMENT_CENTER, 220, 34, Color(0.98, 0.92, 0.56))
	draw_mode_btn(self, BTN_MODE, _two_player)
	if _two_player and game_over:
		var ov := (ConfigManager.t("mg_p1_wins_short", "ГР. 1 ПЕРЕМІГ (%d:%d)") if _p_pts > _ai_pts else ConfigManager.t("mg_p2_wins_short", "ГР. 2 ПЕРЕМІГ (%d:%d)")) % [_p_pts, _ai_pts]
		draw_game_over_banner(ConfigManager.t("mg_banner_restart", "%s — [R] Restart") % ov)
	else:
		draw_game_over_banner()
