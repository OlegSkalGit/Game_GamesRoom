extends MinigameBase

# Пляжний волейбол «Blobby Volley» (1-на-1 проти комп'ютера):
# - Керування незалежно від мови й регістру: фізичні A / D / W або стрілки ◀ / ▶ / ▲
# - Класичні правила волейболу: 1–3 дотики на сторону (4-й дотик = фол!), до 15 очок (перевага ≥ 2)
# - Хто виграв розіграш, той отримує очко й подає наступним.

const FLOOR_Y := 352.0
const NET_X := 320.0
const NET_TOP_Y := 234.0
const NET_HALF_W := 5.5

const BLOB_BOT_R := 22.0
const BLOB_BOT_DY := -20.0
const BLOB_TOP_R := 14.5
const BLOB_TOP_DY := -44.0
const BALL_R := 16.0

const BLOB_SPEED := 272.0
const BLOB_JUMP_VY := -480.0
const BLOB_GRAV := 1050.0
const BLOB_GRAV_HOLD_UP := BLOB_GRAV / 1.30 # Held jump reaches exact +30% height vs quick tap
const BLOB_GRAV_FALL := BLOB_GRAV * 0.81 # 10% slower descent speed (v_down * 0.90)
const BALL_SPD_SCALE := 0.75 # 25% slower ball speed across serves, hits & gravity arc
const BALL_GRAV := 600.0 * BALL_SPD_SCALE * BALL_SPD_SCALE
const MAX_BALL_SPD := 660.0 * BALL_SPD_SCALE
const WIN_POINTS := 15
const MAX_TOUCHES := 3

const DIFF_NAMES_KEYS := ["mg_vb_d1", "mg_vb_d2", "mg_vb_d3"]
const DIFF_DEFAULTS := ["Любитель", "Профі", "Чемпіон"]
const BTN_MODE := Rect2(200.0, 6.0, 112.0, 24.0)
const BTN_DIFF := Rect2(318.0, 6.0, 124.0, 24.0)

var _two_player: bool = false
var _diff_idx: int = 1 # 0=Easy, 1=Normal, 2=Pro
var _p_pos := Vector2(150.0, FLOOR_Y)
var _p_vel := Vector2.ZERO
var _ai_pos := Vector2(490.0, FLOOR_Y)
var _ai_vel := Vector2.ZERO
var _p_squash := 0.0
var _ai_squash := 0.0
var _p_jump_hold: bool = false
var _ai_jump_hold: bool = false
var _p_anim: Dictionary = _make_blob_anim(0.0)
var _ai_anim: Dictionary = _make_blob_anim(1.7)

var _ball_pos := Vector2(150.0, 204.0)
var _ball_vel := Vector2.ZERO
var _ball_rot := 0.0

var _score_l := 0
var _score_r := 0
var _touches_l := 0
var _touches_r := 0
var _serve_side := 0 # 0=Player (Left), 1=AI (Right)
var _serving := true
var _point_pause := 0.0
var _ai_serve_t := 0.0
var _hit_cd_l := 0.0
var _hit_cd_r := 0.0
var _net_cd := 0.0

var _banner_msg := ""
var _banner_t := 0.0
var _banner_col := Color.WHITE
var _anim_t := 0.0
var _hit_flash := 0.0
var _hit_flash_pos := Vector2.ZERO
var _sand_puff_t := 0.0
var _sand_puff_x := 320.0
var _winner := -1 # -1 ongoing, 0=Player won, 1=AI won


func get_game_title() -> String:
	return ConfigManager.t("g_volleyball", "Волейбол")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_volleyball", "A/D або ◀/▶ — рух | W або ▲ — стрибок | Пробіл — пас/подача | 1–3 дотики | PgUp/PgDn — складність")


func reset_game() -> void:
	_keys_held.clear()
	_diff_idx = clampi(_diff_idx, 0, 2)
	_score_l = 0
	_score_r = 0
	_serve_side = 0
	_winner = -1
	_banner_msg = ""
	_banner_t = 0.0
	_hit_flash = 0.0
	_sand_puff_t = 0.0
	_reset_rally(0)
	AudioSfx.play_whistle()
	super.reset_game()
	_emit_status()


func _on_state_restored() -> void:
	_diff_idx = clampi(_diff_idx, 0, 2)
	_keys_held.clear()
	_emit_status()


func _emit_status() -> void:
	var tag := ConfigManager.t("mg_mode_2p", "2P: Удвох") if _two_player else ConfigManager.t(DIFF_NAMES_KEYS[_diff_idx], DIFF_DEFAULTS[_diff_idx])
	if _winner == 0:
		var k := "mg_vb_p1_win" if _two_player else "mg_vb_win"
		var def := "ПЕРЕМОГА ГРАВЦЯ 1! %d:%d (%s) — [R] Реванш" if _two_player else "ПЕРЕМОГА У МАТЧІ! %d:%d (%s) — [R] Реванш"
		status_changed.emit(ConfigManager.t(k, def) % [_score_l, _score_r, tag])
	elif _winner == 1:
		var k := "mg_vb_p2_win" if _two_player else "mg_vb_lose"
		var def := "ПЕРЕМОГА ГРАВЦЯ 2! %d:%d (%s) — [R] Реванш" if _two_player else "ПОРАЗКА %d:%d (%s) — [R] Спробувати ще"
		status_changed.emit(ConfigManager.t(k, def) % [_score_l, _score_r, tag])
	elif _score_l >= WIN_POINTS - 1 and _score_r >= WIN_POINTS - 1:
		status_changed.emit(ConfigManager.t("mg_vb_deuce", "БОРОТЬБА ЗА ПЕРЕВАГУ (+2): %d:%d | %s") % [_score_l, _score_r, tag])
	else:
		status_changed.emit(ConfigManager.t("mg_vb_play_to", "Гра до %d (різниця ≥2) | %d:%d | %s") % [WIN_POINTS, _score_l, _score_r, tag])


func _make_blob_anim(phase0: float = 0.0) -> Dictionary:
	return {
		"state": "idle",
		"phase": phase0,
		"tilt": 0.0,
		"bob_y": 0.0,
		"land_t": 0.0,
		"land_x": 0.0,
		"land_str": 0.0,
		"blink_t": 0.0,
		"blink_cd": 2.2 + phase0 * 0.6,
	}


func _reset_rally(server: int) -> void:
	_serve_side = server
	_serving = true
	_point_pause = 0.0
	_ai_serve_t = 0.70
	_touches_l = 0
	_touches_r = 0
	_hit_cd_l = 0.0
	_hit_cd_r = 0.0
	_net_cd = 0.0
	_p_pos = Vector2(150.0, FLOOR_Y)
	_p_vel = Vector2.ZERO
	_ai_pos = Vector2(490.0, FLOOR_Y)
	_ai_vel = Vector2.ZERO
	_p_squash = 0.0
	_ai_squash = 0.0
	_p_jump_hold = false
	_ai_jump_hold = false
	_p_anim = _make_blob_anim(0.0)
	_ai_anim = _make_blob_anim(1.7)
	_ball_pos = Vector2(150.0, 202.0) if server == 0 else Vector2(490.0, 202.0)
	_ball_vel = Vector2.ZERO
	queue_redraw()


func _cycle_diff(step_d: int) -> void:
	_diff_idx = posmod(_diff_idx + step_d, 3)
	AudioSfx.play_ui_click()
	_emit_status()
	queue_redraw()


func on_mouse_click(pos: Vector2) -> void:
	if BTN_MODE.has_point(pos):
		_two_player = not _two_player
		AudioSfx.play_ui_click()
		reset_game()
		return
	if not _two_player and BTN_DIFF.has_point(pos):
		_cycle_diff(1)


func on_key_pressed(phys_key: int) -> void:
	if not _two_player:
		if phys_key == KEY_PAGEDOWN or phys_key == KEY_TAB:
			_cycle_diff(1)
			return
		elif phys_key == KEY_PAGEUP:
			_cycle_diff(-1)
			return
		elif phys_key == KEY_1:
			_diff_idx = 0; AudioSfx.play_ui_click(); _emit_status(); queue_redraw(); return
		elif phys_key == KEY_2:
			_diff_idx = 1; AudioSfx.play_ui_click(); _emit_status(); queue_redraw(); return
		elif phys_key == KEY_3:
			_diff_idx = 2; AudioSfx.play_ui_click(); _emit_status(); queue_redraw(); return

	if game_over:
		return

	if get_key_move_step(phys_key, 0, _two_player).y < 0 and _p_pos.y >= FLOOR_Y - 1.5 and _point_pause <= 0.0:
		_p_vel.y = _trigger_blob_jump(_p_pos, _p_anim)
		_p_squash = -0.25
		_p_jump_hold = true

	if _two_player and get_key_move_step(phys_key, 1, true).y < 0 and _ai_pos.y >= FLOOR_Y - 1.5 and _point_pause <= 0.0:
		_ai_vel.y = _trigger_blob_jump(_ai_pos, _ai_anim)
		_ai_squash = -0.25
		_ai_jump_hold = true

	if is_player_action_key(phys_key, 0, _two_player) and _serving and _serve_side == 0 and _point_pause <= 0.0:
		_serving = false
		_touches_l = 1
		_hit_cd_l = 0.16
		_ball_vel = Vector2(195.0, -390.0) * BALL_SPD_SCALE
		AudioSfx.play_kick()
	elif _two_player and is_player_action_key(phys_key, 1, true) and _serving and _serve_side == 1 and _point_pause <= 0.0:
		_serving = false
		_touches_r = 1
		_hit_cd_r = 0.16
		_ball_vel = Vector2(-195.0, -390.0) * BALL_SPD_SCALE
		AudioSfx.play_kick()


func _is_player_left() -> bool:
	return get_move_vec(0, _two_player).x < 0.0 or Input.is_physical_key_pressed(KEY_A) or (not _two_player and Input.is_physical_key_pressed(KEY_LEFT))


func _is_player_right() -> bool:
	return get_move_vec(0, _two_player).x > 0.0 or Input.is_physical_key_pressed(KEY_D) or (not _two_player and Input.is_physical_key_pressed(KEY_RIGHT))


func _is_player_jump() -> bool:
	return get_move_vec(0, _two_player).y < 0.0 or Input.is_physical_key_pressed(KEY_W) or (not _two_player and Input.is_physical_key_pressed(KEY_UP))


func _trigger_blob_jump(pos: Vector2, anim: Dictionary) -> float:
	anim["state"] = "jump"
	anim["phase"] = 0.0
	anim["land_t"] = 0.22
	anim["land_x"] = pos.x
	anim["land_str"] = 0.16
	AudioSfx.play_jump()
	return BLOB_JUMP_VY


func _step_blob_vertical(pos: Vector2, vel: Vector2, min_x: float, max_x: float, jump_hold: bool, squash: float, anim: Dictionary, dt: float) -> Dictionary:
	var was_air := pos.y < FLOOR_Y - 0.5
	var grav := BLOB_GRAV_HOLD_UP if (vel.y < 0.0 and jump_hold) else (BLOB_GRAV if vel.y < 0.0 else BLOB_GRAV_FALL)
	vel.y += grav * dt
	pos += vel * dt
	pos.x = clampf(pos.x, min_x, max_x)
	if pos.y >= FLOOR_Y:
		var impact_vy := vel.y
		pos.y = FLOOR_Y
		vel.y = 0.0
		if was_air:
			var land_k := clampf(impact_vy / 440.0, 0.16, 0.36)
			squash = land_k
			anim["state"] = "land"
			anim["land_t"] = 0.28
			anim["land_x"] = pos.x
			anim["land_str"] = land_k
			anim["phase"] = 0.0
	return {"pos": pos, "vel": vel, "squash": squash}


func _update_blob_anim(pos: Vector2, vel: Vector2, anim: Dictionary, dt: float) -> void:
	anim["land_t"] = maxf(0.0, float(anim.get("land_t", 0.0)) - dt * 1.4)
	var b_t := float(anim.get("blink_t", 0.0))
	var b_cd := float(anim.get("blink_cd", 2.0))
	if b_t > 0.0:
		anim["blink_t"] = maxf(0.0, b_t - dt)
	else:
		b_cd -= dt
		if b_cd <= 0.0:
			anim["blink_t"] = 0.12
			b_cd = 2.6 + fmod(_anim_t * 1.7 + pos.x * 0.01, 2.2)
		anim["blink_cd"] = b_cd

	var phase := float(anim.get("phase", 0.0))
	var target_tilt := 0.0
	var target_bob := 0.0
	if pos.y < FLOOR_Y - 0.5:
		anim["state"] = "jump" if vel.y <= 40.0 else "fall"
		phase += dt * 7.0
		target_tilt = clampf(vel.x / BLOB_SPEED * 0.13 + clampf(-vel.y / 650.0, -0.05, 0.05) * (1.0 if vel.x >= 0.0 else -1.0), -0.16, 0.16)
	elif float(anim.get("land_t", 0.0)) > 0.08 and float(anim.get("land_str", 0.0)) >= 0.16:
		anim["state"] = "land"
		target_tilt = float(anim.get("tilt", 0.0)) * 0.5
	elif absf(vel.x) > 12.0:
		anim["state"] = "move"
		phase += dt * 13.5 * clampf(absf(vel.x) / BLOB_SPEED, 0.55, 1.2)
		target_tilt = clampf(vel.x / BLOB_SPEED, -1.2, 1.2) * 0.15
		target_bob = -absf(sin(phase)) * 4.2
	else:
		anim["state"] = "idle"
		phase += dt * 3.4
		target_tilt = sin(phase * 0.5) * 0.018

	anim["phase"] = phase
	var sm := minf(1.0, dt * 14.0)
	anim["tilt"] = lerpf(float(anim.get("tilt", 0.0)), target_tilt, sm)
	anim["bob_y"] = lerpf(float(anim.get("bob_y", 0.0)), target_bob, minf(1.0, dt * 18.0))


func step_game(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_anim_t += dt
	_banner_t = maxf(0.0, _banner_t - dt)
	_hit_flash = maxf(0.0, _hit_flash - dt * 3.8)
	_sand_puff_t = maxf(0.0, _sand_puff_t - dt * 2.4)
	_p_squash = move_toward(_p_squash, 0.0, dt * 1.9)
	_ai_squash = move_toward(_ai_squash, 0.0, dt * 1.9)

	if game_over:
		queue_redraw()
		return

	if _point_pause > 0.0:
		_point_pause -= dt
		if _point_pause <= 0.0:
			_reset_rally(_serve_side)
		queue_redraw()
		return

	var sub_n := 3
	var sub_dt := dt / float(sub_n)
	for _s in range(sub_n):
		if game_over or _point_pause > 0.0:
			break
		_step_sub(sub_dt)

	_update_blob_anim(_p_pos, _p_vel, _p_anim, dt)
	_update_blob_anim(_ai_pos, _ai_vel, _ai_anim, dt)
	queue_redraw()


func _step_sub(dt: float) -> void:
	_hit_cd_l = maxf(0.0, _hit_cd_l - dt)
	_hit_cd_r = maxf(0.0, _hit_cd_r - dt)
	_net_cd = maxf(0.0, _net_cd - dt)

	# 1. Player blob movement (strictly physical keys A/D/W or Left/Right/Up)
	var mv_x := 0.0
	if _is_player_left():
		mv_x -= 1.0
	if _is_player_right():
		mv_x += 1.0
	_p_vel.x = mv_x * BLOB_SPEED
	var jump_held := _is_player_jump()
	if jump_held and _p_pos.y >= FLOOR_Y - 1.5:
		_p_vel.y = _trigger_blob_jump(_p_pos, _p_anim)
		_p_squash = -0.25
		_p_jump_hold = true
	if _p_vel.y >= 0.0 or not jump_held:
		_p_jump_hold = false

	var p_res := _step_blob_vertical(_p_pos, _p_vel, BLOB_BOT_R + 6.0, NET_X - NET_HALF_W - BLOB_BOT_R, _p_jump_hold, _p_squash, _p_anim, dt)
	_p_pos = p_res["pos"]
	_p_vel = p_res["vel"]
	_p_squash = float(p_res["squash"])
	if _p_pos.y >= FLOOR_Y:
		_p_jump_hold = false

	# 2. Right blob movement (Player 2 controls in 2P mode, otherwise Computer AI)
	if _two_player:
		_step_p2_blob(dt)
	else:
		_step_ai_blob(dt)

	# 3. Ball physics
	if _serving:
		_ball_pos.y = 202.0 + sin(_anim_t * 4.2) * 5.0
		_ball_rot += dt * 0.6
	else:
		_ball_vel.y += BALL_GRAV * dt
		if _ball_vel.length() > MAX_BALL_SPD:
			_ball_vel = _ball_vel.normalized() * MAX_BALL_SPD
		_ball_pos += _ball_vel * dt
		_ball_rot += (_ball_vel.x * 0.015 + _ball_vel.y * 0.004) * dt

		# Side walls & top soft sky rebound
		if _ball_pos.x < BALL_R + 4.0:
			_ball_pos.x = BALL_R + 4.0
			_ball_vel.x = absf(_ball_vel.x) * 0.88
			AudioSfx.play_brick_bump()
		elif _ball_pos.x > CANVAS_SIZE.x - BALL_R - 4.0:
			_ball_pos.x = CANVAS_SIZE.x - BALL_R - 4.0
			_ball_vel.x = -absf(_ball_vel.x) * 0.88
			AudioSfx.play_brick_bump()
		if _ball_pos.y < BALL_R + 36.0:
			_ball_pos.y = BALL_R + 36.0
			_ball_vel.y = absf(_ball_vel.y) * 0.65

	# 4. Collide ball with Player Blob (Left) & AI Blob (Right)
	_collide_blob(0, _p_pos, _p_vel)
	if game_over or _point_pause > 0.0:
		return
	_collide_blob(1, _ai_pos, _ai_vel)
	if game_over or _point_pause > 0.0:
		return

	# 5. Collide ball with Central Net & Top Cap (when in rally)
	if not _serving:
		_collide_net()
		# Check sand floor landing (Volleyball Point Rule!)
		if _ball_pos.y >= FLOOR_Y - BALL_R:
			_ball_pos.y = FLOOR_Y - BALL_R
			_ball_vel = Vector2.ZERO
			_sand_puff_x = _ball_pos.x
			_sand_puff_t = 1.0
			if _ball_pos.x < NET_X:
				_award_point(1, false)
			else:
				_award_point(0, false)


func _resolve_net_step(p: Vector2, v: Vector2) -> Dictionary:
	if p.y + BALL_R < NET_TOP_Y - NET_HALF_W:
		return {"pos": p, "vel": v, "hit": false}
	var cap_c := Vector2(NET_X, NET_TOP_Y)
	var d_cap := p - cap_c
	var dist_c := d_cap.length()
	if p.y <= NET_TOP_Y and dist_c < NET_HALF_W + BALL_R:
		var n := (d_cap / dist_c) if dist_c > 0.001 else Vector2.UP
		return {
			"pos": cap_c + n * (NET_HALF_W + BALL_R + 0.5),
			"vel": v.bounce(n) * 0.78,
			"hit": true,
		}
	if p.y >= NET_TOP_Y and absf(p.x - NET_X) < NET_HALF_W + BALL_R:
		var push_s := -1.0 if p.x < NET_X else 1.0
		return {
			"pos": Vector2(NET_X + push_s * (NET_HALF_W + BALL_R + 0.5), p.y),
			"vel": Vector2(push_s * absf(v.x) * 0.74, v.y),
			"hit": true,
		}
	return {"pos": p, "vel": v, "hit": false}


func _analyze_ball_for_ai() -> Dictionary:
	if _serving:
		return {
			"crosses_to_ai": _serve_side == 1,
			"air_x": _ball_pos.x,
			"air_y": _ball_pos.y,
			"air_t": 0.0,
			"air_ok": false,
			"bump_x": _ball_pos.x,
			"bump_t": 0.0,
			"ground_x": _ball_pos.x,
			"ground_t": 0.0,
		}
	var p := _ball_pos
	var v := _ball_vel
	var air_ok := false
	var air_x := p.x
	var air_y := p.y
	var air_t := 0.0
	var bump_ok := false
	var bump_x := p.x
	var bump_t := 0.0
	var ground_x := p.x
	var ground_t := 0.0
	var crosses_to_ai := p.x >= NET_X + NET_HALF_W
	var dt_s := 0.025
	for si in range(160):
		var t_now := float(si + 1) * dt_s
		v.y += BALL_GRAV * dt_s
		if v.length() > MAX_BALL_SPD:
			v = v.normalized() * MAX_BALL_SPD
		p += v * dt_s
		if p.x < BALL_R + 4.0:
			p.x = BALL_R + 4.0
			v.x = absf(v.x) * 0.88
		elif p.x > CANVAS_SIZE.x - BALL_R - 4.0:
			p.x = CANVAS_SIZE.x - BALL_R - 4.0
			v.x = -absf(v.x) * 0.88
		if p.y < BALL_R + 36.0:
			p.y = BALL_R + 36.0
			v.y = absf(v.y) * 0.65
		var nres := _resolve_net_step(p, v)
		if bool(nres["hit"]):
			p = nres["pos"] as Vector2
			v = nres["vel"] as Vector2
		if p.x >= NET_X + NET_HALF_W + 4.0:
			crosses_to_ai = true
			if not air_ok and p.y >= 166.0 and p.y <= 258.0 and v.y >= -30.0 * BALL_SPD_SCALE:
				air_ok = true
				air_x = p.x
				air_y = p.y
				air_t = t_now
			if not bump_ok and v.y > 0.0 and p.y >= 286.0:
				bump_ok = true
				bump_x = p.x
				bump_t = t_now
		if v.y > 0.0 and p.y >= FLOOR_Y - BALL_R:
			ground_x = p.x
			ground_t = t_now
			break
		ground_x = p.x
		ground_t = t_now
	return {
		"crosses_to_ai": crosses_to_ai,
		"air_x": air_x,
		"air_y": air_y,
		"air_t": air_t,
		"air_ok": air_ok,
		"bump_x": bump_x if bump_ok else ground_x,
		"bump_t": bump_t if bump_ok else ground_t,
		"ground_x": ground_x,
		"ground_t": ground_t,
	}


func _predict_ball_x_at_y(target_y: float) -> float:
	var info := _analyze_ball_for_ai()
	return float(info["ground_x"]) if target_y >= FLOOR_Y - BALL_R - 8.0 else float(info["bump_x"])


func _step_p2_blob(dt: float) -> void:
	var min_x := NET_X + NET_HALF_W + BLOB_BOT_R
	var max_x := CANVAS_SIZE.x - BLOB_BOT_R - 6.0
	var mv2 := get_move_vec(1, true)
	var mv_x := mv2.x
	if Input.is_physical_key_pressed(KEY_LEFT): mv_x = -1.0
	elif Input.is_physical_key_pressed(KEY_RIGHT): mv_x = 1.0
	_ai_vel.x = mv_x * BLOB_SPEED
	var jump_held := mv2.y < 0.0 or Input.is_physical_key_pressed(KEY_UP)
	if jump_held and _ai_pos.y >= FLOOR_Y - 1.5:
		_ai_vel.y = _trigger_blob_jump(_ai_pos, _ai_anim)
		_ai_squash = -0.25
		_ai_jump_hold = true
	if _ai_vel.y >= 0.0 or not jump_held:
		_ai_jump_hold = false
	var res := _step_blob_vertical(_ai_pos, _ai_vel, min_x, max_x, _ai_jump_hold, _ai_squash, _ai_anim, dt)
	_ai_pos = res["pos"]
	_ai_vel = res["vel"]
	_ai_squash = float(res["squash"])
	if _ai_pos.y >= FLOOR_Y:
		_ai_jump_hold = false


func _step_ai_blob(dt: float) -> void:
	var spd_mult := 0.78 if _diff_idx == 0 else (1.0 if _diff_idx == 1 else 1.18)
	var min_x := NET_X + NET_HALF_W + BLOB_BOT_R
	var max_x := CANVAS_SIZE.x - BLOB_BOT_R - 6.0
	var max_step := BLOB_SPEED * spd_mult
	var target_x := 488.0
	var want_jump := false
	var want_high_jump := false

	if _serving:
		if _serve_side == 1:
			_ai_serve_t -= dt
			var serve_offset := 10.0 if _diff_idx == 0 else (14.0 if _p_pos.x < 130.0 else 19.0)
			target_x = _ball_pos.x + serve_offset
			if _ai_serve_t <= 0.0 and absf(_ai_pos.x - target_x) < 12.0:
				want_jump = true
				want_high_jump = _diff_idx >= 1 and _p_pos.x < 160.0
		else:
			target_x = 485.0
	else:
		var traj := _analyze_ball_for_ai()
		var ball_coming := bool(traj["crosses_to_ai"]) or _ball_pos.x >= NET_X - 24.0
		var ignore_early := (_diff_idx == 0 and _ball_pos.x < 165.0 and _ball_vel.x <= 220.0 * BALL_SPD_SCALE)
		if _touches_r >= MAX_TOUCHES and _ball_pos.x >= NET_X and _ball_vel.x < -25.0 * BALL_SPD_SCALE:
			# Already on 3rd touch and heading over net: step clear to avoid 4-touch foul
			target_x = _ball_pos.x + (85.0 if _ai_pos.x >= _ball_pos.x else -85.0)
		elif ball_coming and not ignore_early:
			var air_ok := bool(traj["air_ok"])
			var air_x := float(traj["air_x"])
			var air_y := float(traj["air_y"])
			var air_t := float(traj["air_t"])
			var bump_x := float(traj["bump_x"])

			# Decide whether to go for an aerial spike/attack or a clean dig/pass
			var can_spike := air_ok and (_diff_idx >= 1 or _touches_r >= 2 or air_x < 405.0)
			if _diff_idx == 2 and _touches_r == 0 and air_x > 465.0 and float(traj["ground_t"]) > 0.75:
				# Champion digs deep first balls toward front court for a 2nd-touch spike setup
				can_spike = false

			var offset := 11.0
			if can_spike and absf(air_x - _ai_pos.x) <= max_step * maxf(air_t, 0.12) + 26.0:
				var aim_aggro := 18.0 if (_diff_idx == 2 and _p_pos.x < 155.0) else 13.0
				offset = clampf(max_x - air_x, 5.0, aim_aggro)
				target_x = air_x + offset
				var max_rise_t := 0.56 if air_y < 208.0 else 0.44
				if _ball_pos.x >= NET_X - 18.0 and absf(_ai_pos.x - target_x) < 26.0 and air_t >= 0.05 and air_t <= max_rise_t:
					want_jump = true
					want_high_jump = air_y < 214.0
			else:
				if _touches_r == 0 and _diff_idx >= 1 and bump_x > 455.0:
					offset = 6.0 # Soft upward setup pass toward front-mid court
				elif _touches_r >= 2:
					offset = clampf(max_x - bump_x, 5.0, 16.0)
				else:
					offset = clampf(max_x - bump_x, 5.0, 13.0)
				target_x = bump_x + offset
		else:
			# Anticipate across court based on player's position & airborne threat
			if _diff_idx == 0:
				target_x = 492.0
			elif _p_pos.x > 215.0 and _p_pos.y < FLOOR_Y - 22.0:
				target_x = 510.0 # Shade back to dig fast net spike
			elif _p_pos.x < 140.0 and _diff_idx == 2:
				target_x = 438.0 # Step up vs deep lobs
			else:
				target_x = clampf(482.0 - (NET_X - _p_pos.x) * 0.16, 422.0, 530.0)

	target_x = clampf(target_x, min_x, max_x)
	var dx := target_x - _ai_pos.x
	if absf(dx) > 4.0:
		_ai_vel.x = signf(dx) * minf(max_step, absf(dx) / maxf(dt, 0.008))
	else:
		_ai_vel.x = 0.0

	if want_jump and _ai_pos.y >= FLOOR_Y - 1.5:
		_ai_vel.y = _trigger_blob_jump(_ai_pos, _ai_anim)
		_ai_squash = -0.25
		_ai_jump_hold = want_high_jump
	var need_more_h := _ai_pos.y + BLOB_TOP_DY > (_ball_pos.y + 6.0)
	var ai_wants_hold := _ai_jump_hold and (_diff_idx >= 1) and (need_more_h or _ball_pos.y < 208.0)
	if _ai_vel.y >= 0.0 or not ai_wants_hold:
		_ai_jump_hold = false

	var ai_res := _step_blob_vertical(_ai_pos, _ai_vel, min_x, max_x, _ai_jump_hold, _ai_squash, _ai_anim, dt)
	_ai_pos = ai_res["pos"]
	_ai_vel = ai_res["vel"]
	_ai_squash = float(ai_res["squash"])
	if _ai_pos.y >= FLOOR_Y:
		_ai_jump_hold = false


func _closest_blob_hit(bpos: Vector2, ball_pos: Vector2) -> Dictionary:
	# Smooth convex tapered capsule joining head (c_top, BLOB_TOP_R) and torso (c_bot, BLOB_BOT_R),
	# matching _draw_blob's continuous outer silhouette without a neck notch or downward lower-head bounce.
	var c_top := bpos + Vector2(0.0, BLOB_TOP_DY)
	var c_bot := bpos + Vector2(0.0, BLOB_BOT_DY)
	var axis_len := BLOB_BOT_DY - BLOB_TOP_DY
	var b_sin := (BLOB_TOP_R - BLOB_BOT_R) / axis_len
	var a_cos := sqrt(maxf(0.0, 1.0 - b_sin * b_sin))
	var n_side := Vector2(a_cos, b_sin)
	var t_seg := Vector2(-b_sin, a_cos)
	var side_len := axis_len * a_cos
	var t1 := n_side * BLOB_TOP_R

	var d := ball_pos - c_top
	var sx := 1.0 if d.x >= 0.0 else -1.0
	var q := Vector2(absf(d.x), d.y)
	var proj := (q - t1).dot(t_seg)

	if proj <= 0.0:
		var dist := d.length()
		if (BLOB_TOP_R + BALL_R) - dist <= 0.0:
			return {"hit": false}
		var n := (d / dist) if dist > 0.001 else Vector2.UP
		return {"hit": true, "pos": c_top + n * (BLOB_TOP_R + BALL_R + 0.6), "normal": n}
	elif proj >= side_len:
		var db := ball_pos - c_bot
		var dist := db.length()
		if (BLOB_BOT_R + BALL_R) - dist <= 0.0:
			return {"hit": false}
		var n := (db / dist) if dist > 0.001 else Vector2(sx, 0.0)
		return {"hit": true, "pos": c_bot + n * (BLOB_BOT_R + BALL_R + 0.6), "normal": n}
	else:
		var dist_flank := (q - t1).dot(n_side)
		if BALL_R - dist_flank <= 0.0:
			return {"hit": false}
		if absf(d.x) < 0.001:
			return {"hit": true, "pos": c_top + Vector2(0.0, -(BLOB_TOP_R + BALL_R + 0.6)), "normal": Vector2.UP}
		var n := Vector2(sx * n_side.x, n_side.y)
		var surf_q := t1 + t_seg * proj
		var surf_world := c_top + Vector2(sx * surf_q.x, surf_q.y)
		return {"hit": true, "pos": surf_world + n * (BALL_R + 0.6), "normal": n}


func _collide_blob(side: int, bpos: Vector2, bvel: Vector2) -> void:
	var hit := _closest_blob_hit(bpos, _ball_pos)
	if not bool(hit.get("hit", false)):
		return

	var hit_n: Vector2 = hit["normal"] as Vector2
	_ball_pos = hit["pos"] as Vector2
	var cd := _hit_cd_l if side == 0 else _hit_cd_r
	if cd > 0.0:
		# Keep separating cleanly without reversing an already-upward hit or damping ball speed
		var rvn := (_ball_vel - bvel).dot(hit_n)
		if rvn < 0.0:
			_ball_vel -= hit_n * (rvn * 1.15)
		if bpos.y >= FLOOR_Y - 12.0 and hit_n.y < -0.10 and _ball_vel.y > -200.0 * BALL_SPD_SCALE:
			_ball_vel.y = -200.0 * BALL_SPD_SCALE
		return

	if _serving:
		_serving = false

	# Increment touch counter & enforce 1-3 touch volleyball rule
	if side == 0:
		_hit_cd_l = 0.13
		_touches_r = 0
		_touches_l += 1
		if _touches_l > MAX_TOUCHES:
			_award_point(1, true)
			return
	else:
		_hit_cd_r = 0.13
		_touches_l = 0
		_touches_r += 1
		if _touches_r > MAX_TOUCHES:
			_award_point(0, true)
			return

	# Crisp arcade Blobby deflection vector from hit normal + blob momentum (scaled by BALL_SPD_SCALE)
	var rel_v := _ball_vel - bvel * (0.65 * BALL_SPD_SCALE)
	var vn := rel_v.dot(hit_n)
	var out_v := _ball_vel
	if vn < 0.0:
		out_v = rel_v - hit_n * (vn * 1.92) + bvel * (0.65 * BALL_SPD_SCALE)
	else:
		out_v = hit_n * (380.0 * BALL_SPD_SCALE) + bvel * (0.55 * BALL_SPD_SCALE)

	# Keep hits responsive & prevent lower-head/body-flank touches from diving downward into the sand
	var min_up := (-355.0 if (hit_n.y < -0.15) else -250.0) * BALL_SPD_SCALE
	if bvel.y < -60.0 and out_v.y > -280.0 * BALL_SPD_SCALE:
		out_v.y = -345.0 * BALL_SPD_SCALE
	elif hit_n.y < -0.10 and (bpos.y >= FLOOR_Y - 12.0 or _ball_pos.y >= NET_TOP_Y - 12.0):
		var flank_up := (-280.0 if hit_n.y < -0.45 else -215.0) * BALL_SPD_SCALE
		if out_v.y > flank_up:
			out_v.y = flank_up
	elif out_v.y > min_up and absf(out_v.x) < 260.0 * BALL_SPD_SCALE:
		out_v.y = min_up

	# Smart AI 1-2-3 touch tactics: set up front court on touch 1, place away from player on attacks/clears
	if side == 1 and not _two_player:
		var is_deep_dig := (_touches_r == 1 and _diff_idx >= 1 and _ball_pos.x >= 455.0 and _ai_pos.y >= FLOOR_Y - 14.0)
		if is_deep_dig:
			var set_x := 392.0 if _diff_idx == 2 else 406.0
			out_v.x = clampf((set_x - _ball_pos.x) / 1.75, -140.0 * BALL_SPD_SCALE, -32.0 * BALL_SPD_SCALE)
			out_v.y = clampf(out_v.y, -460.0 * BALL_SPD_SCALE, -385.0 * BALL_SPD_SCALE)
		elif (_diff_idx >= 1 and (_ai_pos.y < FLOOR_Y - 26.0 or _touches_r >= 2)) or _touches_r == MAX_TOUCHES:
			var aim_x := (72.0 if _p_pos.x > 165.0 else 232.0) if _diff_idx >= 1 else 155.0
			var req_vy := -265.0 * BALL_SPD_SCALE if _ball_pos.y < NET_TOP_Y - 12.0 else -345.0 * BALL_SPD_SCALE
			var air_t := maxf((-2.0 * req_vy) / BALL_GRAV, 0.72)
			var req_vx := clampf((aim_x - _ball_pos.x) / air_t, -410.0 * BALL_SPD_SCALE, -185.0 * BALL_SPD_SCALE)
			var blend := 0.80 if _diff_idx == 2 else (0.52 if _diff_idx == 1 else 0.25)
			out_v.x = lerpf(out_v.x, req_vx, blend)
			if _touches_r == MAX_TOUCHES:
				out_v.x = minf(out_v.x, -195.0 * BALL_SPD_SCALE)
			elif _diff_idx >= 1:
				out_v.x = minf(out_v.x, -145.0 * BALL_SPD_SCALE)
			var dist_net := maxf(_ball_pos.x - NET_X, 18.0)
			var t_net := clampf(dist_net / maxf(-out_v.x, 40.0), 0.14, 2.4)
			var clear_y := NET_TOP_Y - NET_HALF_W - BALL_R - 10.0
			var min_clear_vy := (clear_y - _ball_pos.y - 0.5 * BALL_GRAV * t_net * t_net) / t_net
			req_vy = minf(req_vy, clampf(min_clear_vy, -465.0 * BALL_SPD_SCALE, -180.0 * BALL_SPD_SCALE))
			out_v.y = minf(out_v.y, req_vy)
			if _touches_r == MAX_TOUCHES:
				out_v.y = minf(out_v.y, clampf(min_clear_vy, -465.0 * BALL_SPD_SCALE, -320.0 * BALL_SPD_SCALE))

	var spd := out_v.length()
	if spd < 290.0 * BALL_SPD_SCALE:
		out_v = (out_v.normalized() if spd > 1.0 else hit_n) * (320.0 * BALL_SPD_SCALE)
	elif spd > MAX_BALL_SPD:
		out_v = out_v.normalized() * MAX_BALL_SPD

	_ball_vel = out_v
	_hit_flash = 1.0
	_hit_flash_pos = _ball_pos - hit_n * BALL_R
	if side == 0:
		_p_squash = 0.16
	else:
		_ai_squash = 0.16
	AudioSfx.play_kick() if absf(_ball_vel.x) > 300.0 * BALL_SPD_SCALE else AudioSfx.play_paddle_hit(0.2 if side == 0 else -0.15)


func _collide_net() -> void:
	var nres := _resolve_net_step(_ball_pos, _ball_vel)
	if bool(nres["hit"]):
		_ball_pos = nres["pos"] as Vector2
		_ball_vel = nres["vel"] as Vector2
		if _net_cd <= 0.0:
			_net_cd = 0.10
			AudioSfx.play_brick_bump()


func _award_point(winner_side: int, is_four_touches: bool) -> void:
	if winner_side == 0:
		_score_l += 1
		add_score(100)
	else:
		_score_r += 1
	_serve_side = winner_side
	_serving = true

	if is_four_touches:
		AudioSfx.play_whistle()
		_banner_msg = ConfigManager.t("mg_vb_fault_touches", "ФОЛ: 4 ДОТИКИ! Очко супернику") if winner_side == 1 else ConfigManager.t("mg_vb_fault_ai_touches", "СУПЕРНИК: 4 ДОТИКИ! Очко Вам!")
		_banner_col = Color(1.0, 0.42, 0.32) if winner_side == 1 else Color(0.32, 0.96, 0.56)
	else:
		AudioSfx.play_goal() if winner_side == 0 else AudioSfx.play_hit()
		_banner_msg = ConfigManager.t("mg_vb_point_you", "ОЧКО ВАМ! (%d : %d)") % [_score_l, _score_r] if winner_side == 0 else (ConfigManager.t("mg_vb_point_p2", "ОЧКО ГРАВЦЮ 2! (%d : %d)") % [_score_l, _score_r] if _two_player else ConfigManager.t("mg_vb_point_ai", "ОЧКО КОМП'ЮТЕРУ! (%d : %d)") % [_score_l, _score_r])
		if _two_player and winner_side == 0:
			_banner_msg = ConfigManager.t("mg_vb_point_p1", "ОЧКО ГРАВЦЮ 1! (%d : %d)") % [_score_l, _score_r]
		_banner_col = Color(0.35, 0.88, 1.0) if winner_side == 0 else Color(1.0, 0.50, 0.36)
	_banner_t = 1.45

	# Check official 15-point win-by-2 condition
	if (_score_l >= WIN_POINTS or _score_r >= WIN_POINTS) and absi(_score_l - _score_r) >= 2:
		_winner = 0 if _score_l > _score_r else 1
		game_over = true
		if _winner == 0:
			add_score(500 + _diff_idx * 250)
			AudioSfx.play_fanfare()
		else:
			AudioSfx.play_whistle()
		_emit_status()
		return

	_point_pause = 0.90
	_emit_status()


func _draw_blob(pos: Vector2, vel: Vector2, squash: float, anim: Dictionary, main_col: Color, rim_col: Color, eye_dir: Vector2) -> void:
	var a_state := str(anim.get("state", "idle"))
	var phase := float(anim.get("phase", 0.0))
	var tilt := float(anim.get("tilt", 0.0))
	var bob_y := float(anim.get("bob_y", 0.0))
	var land_t := float(anim.get("land_t", 0.0))
	var land_str := float(anim.get("land_str", 0.0))

	# Landing / takeoff sand puff at blob footprint
	if land_t > 0.0 and land_str > 0.05:
		var pk := clampf(land_t / 0.28, 0.0, 1.0)
		var lx := float(anim.get("land_x", pos.x))
		for sgn: float in [-1.0, 1.0]:
			var px := lx + sgn * (12.0 + (1.0 - pk) * 18.0)
			var py := FLOOR_Y - (1.0 - pk) * (10.0 + land_str * 16.0)
			draw_circle(Vector2(px, py), (3.4 + land_str * 7.0) * pk, Color(0.92, 0.85, 0.50, 0.65 * pk))

	# Running footprint dust puffs behind moving blob
	if a_state == "move" and absf(vel.x) > 20.0:
		var dir_back := -signf(vel.x)
		var dk := 0.5 + 0.5 * sin(phase * 2.0)
		draw_circle(Vector2(pos.x + dir_back * (16.0 + dk * 8.0), FLOOR_Y - dk * 4.5), 3.0 * (1.0 - dk * 0.45), Color(0.90, 0.82, 0.48, 0.42 * (1.0 - dk * 0.5)))

	# State-driven squash & stretch (idle breath, move stride, jump elongation, fall brace, land squish)
	var eff_sq := squash
	match a_state:
		"idle":
			eff_sq += sin(phase) * 0.042
		"move":
			eff_sq += sin(phase * 2.0) * 0.058
		"jump":
			eff_sq += clampf(vel.y / 2400.0, -0.18, 0.0)
		"fall":
			eff_sq += clampf(vel.y / 3200.0, 0.0, 0.12)
		"land":
			eff_sq += sin(minf(land_t / 0.28, 1.0) * PI) * 0.08
	eff_sq = clampf(eff_sq, -0.36, 0.40)

	var sx := 1.0 + eff_sq * 0.72
	var sy := 1.0 - eff_sq * 0.68
	var render_pos := pos + Vector2(0.0, bob_y)
	var xf := func(lx: float, ly: float) -> Vector2:
		var px := lx * sx
		var py := ly * sy
		return render_pos + Vector2(px + tilt * (-py), py)

	var pts := PackedVector2Array()
	# Lower rounded belly arc (bottom half)
	for i in range(13):
		var a := float(i) / 12.0 * PI
		pts.append(xf.call(cos(a) * BLOB_BOT_R, BLOB_BOT_DY + sin(a) * (BLOB_BOT_R * 0.92)))
	# Upper tapered Blobby dome (pear profile)
	for j in range(13):
		var a2 := PI + float(j) / 12.0 * PI
		var t := absf(cos(a2))
		var rx := lerpf(BLOB_TOP_R, BLOB_BOT_R * 0.86, pow(t, 1.4) * 0.32)
		pts.append(xf.call(cos(a2) * rx, BLOB_TOP_DY + sin(a2) * (BLOB_TOP_R * 1.10)))
	draw_colored_polygon(pts, main_col)

	# Smooth side rim shading & glossy white specular shine (matches Blobby Volley!)
	var head_c: Vector2 = xf.call(0.0, BLOB_TOP_DY)
	var body_c: Vector2 = xf.call(0.0, BLOB_BOT_DY - 4.0)
	draw_circle(body_c + Vector2(-4.0, -3.0), BLOB_BOT_R * 0.62 * sx, Color(rim_col.r, rim_col.g, rim_col.b, 0.35))
	draw_circle(head_c + Vector2(-4.0, -4.0), BLOB_TOP_R * 0.42, Color(1.0, 1.0, 1.0, 0.40))
	draw_circle(head_c + Vector2(-5.5, -6.5), 3.0, Color(1.0, 1.0, 1.0, 0.85))
	draw_polyline(pts, Color(0.05, 0.08, 0.16, 0.45), 1.6, true)

	# Expressive eyes (track the ball + blink + landing squint)
	var facing := 1.0 if eye_dir.x >= 0.0 else -1.0
	var look := (eye_dir.normalized() * 2.1) if eye_dir.length_squared() > 0.01 else Vector2(facing * 2.1, 0.0)
	var blinking := float(anim.get("blink_t", 0.0)) > 0.0
	var heavy_land := a_state == "land" and eff_sq > 0.22
	for ex: float in [facing * 3.8 - 2.6, facing * 3.8 + 4.2]:
		var ec := head_c + Vector2(ex, -2.0)
		if blinking or heavy_land:
			draw_line(ec + Vector2(-2.6, 0.2), ec + Vector2(2.6, 0.2), Color(0.06, 0.08, 0.14), 1.8)
		else:
			draw_circle(ec, 3.3, Color.WHITE)
			draw_circle(ec + look, 1.6, Color(0.06, 0.08, 0.14))


func _draw_palm(base: Vector2, h: float, lean: float, scale_k: float) -> void:
	var sway := sin(_anim_t * 1.4 + base.x * 0.03) * 3.2 * scale_k
	var prev := base
	for i in range(1, 7):
		var t := float(i) / 6.0
		var np := base + Vector2(lean * pow(t, 1.4) + sway * t, -h * t)
		draw_line(prev, np, Color(0.42, 0.27, 0.13), (7.5 - t * 3.5) * scale_k)
		prev = np
	var crown := prev
	for frond_i in range(6):
		var a := -0.25 + float(frond_i) / 5.0 * (PI + 0.5) - PI * 0.5
		if frond_i >= 3:
			a = float(frond_i - 3) * 0.42 - 0.15
		else:
			a = PI - float(frond_i) * 0.42 + 0.15
		var tip := crown + Vector2(cos(a) * 38.0 * scale_k + sway * 0.4, sin(a) * 20.0 * scale_k + 8.0 * scale_k)
		var mid := (crown + tip) * 0.5 + Vector2(0.0, -8.0 * scale_k)
		draw_line(crown, mid, Color(0.08, 0.52, 0.14), 4.0 * scale_k)
		draw_line(mid, tip, Color(0.14, 0.70, 0.20), 2.8 * scale_k)


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	# 1. Sunny Tropical Beach Sky & Sea Background (inspired by classic Blobby Volley)
	draw_rect(Rect2(0, 0, CANVAS_SIZE.x, 125), Color(0.08, 0.24, 0.88))
	draw_rect(Rect2(0, 125, CANVAS_SIZE.x, 115), Color(0.26, 0.46, 0.96))
	draw_rect(Rect2(0, 212, CANVAS_SIZE.x, 56), Color(0.10, 0.28, 0.90)) # Deep azure sea
	# Subtle horizon glints & coastal rocky headland on the left
	draw_line(Vector2(0, 212), Vector2(CANVAS_SIZE.x, 212), Color(0.58, 0.82, 1.0, 0.55), 1.5)
	draw_colored_polygon(PackedVector2Array([Vector2(0, 212), Vector2(0, 146), Vector2(28, 152), Vector2(44, 188), Vector2(58, 212)]), Color(0.32, 0.28, 0.22))
	draw_colored_polygon(PackedVector2Array([Vector2(86, 212), Vector2(96, 188), Vector2(108, 212)]), Color(0.38, 0.34, 0.28))

	# 2. Golden Beach Sand Court (with subtle receding shore line)
	draw_rect(Rect2(0, 266, CANVAS_SIZE.x, CANVAS_SIZE.y - 266), Color(0.78, 0.72, 0.36))
	draw_rect(Rect2(0, FLOOR_Y - 12, CANVAS_SIZE.x, CANVAS_SIZE.y - FLOOR_Y + 12), Color(0.70, 0.63, 0.30))
	draw_line(Vector2(0, FLOOR_Y), Vector2(CANVAS_SIZE.x, FLOOR_Y), Color(0.56, 0.49, 0.22, 0.45), 1.5)
	draw_line(Vector2(18, FLOOR_Y + 2), Vector2(CANVAS_SIZE.x - 18, FLOOR_Y + 2), Color(0.95, 0.92, 0.76, 0.40), 1.5)

	# Tropical palms on far edges behind court
	_draw_palm(Vector2(18.0, 268.0), 145.0, 14.0, 1.05)
	_draw_palm(Vector2(576.0, 266.0), 132.0, -18.0, 0.92)
	_draw_palm(Vector2(624.0, 272.0), 156.0, -14.0, 1.08)

	# 3. Ground Shadows (Blobs, Net, Ball — crisp perspective feel!)
	draw_colored_polygon(PackedVector2Array([
		Vector2(NET_X - 4, FLOOR_Y), Vector2(NET_X + 6, FLOOR_Y),
		Vector2(NET_X + 56, FLOOR_Y + 34), Vector2(NET_X + 38, FLOOR_Y + 34)
	]), Color(0.22, 0.20, 0.08, 0.32))
	var sp_r := clampf(22.0 - (FLOOR_Y - _p_pos.y) * 0.09, 9.0, 22.0)
	draw_circle(Vector2(_p_pos.x + 8.0, FLOOR_Y + 4.0), sp_r * 0.7, Color(0.18, 0.16, 0.06, 0.34))
	var sai_r := clampf(22.0 - (FLOOR_Y - _ai_pos.y) * 0.09, 9.0, 22.0)
	draw_circle(Vector2(_ai_pos.x + 8.0, FLOOR_Y + 4.0), sai_r * 0.7, Color(0.18, 0.16, 0.06, 0.34))
	var sb_r := clampf(BALL_R * 0.9 - (FLOOR_Y - _ball_pos.y) * 0.035, 5.0, BALL_R)
	draw_circle(Vector2(_ball_pos.x + 6.0, FLOOR_Y + 3.0), sb_r, Color(0.18, 0.16, 0.06, 0.30))

	# 4. Central Volleyball Net & Pole (matching screenshot!)
	for ny in range(int(NET_TOP_Y + 8.0), int(NET_TOP_Y + 84.0), 9):
		draw_line(Vector2(NET_X + 4.0, float(ny)), Vector2(NET_X + 32.0, float(ny) + 12.0), Color(0.92, 0.94, 0.98, 0.42), 1.0)
	for nx in range(int(NET_X + 6.0), int(NET_X + 32.0), 8):
		draw_line(Vector2(float(nx), NET_TOP_Y + 6.0 + (float(nx) - NET_X) * 0.42), Vector2(float(nx), NET_TOP_Y + 86.0 + (float(nx) - NET_X) * 0.42), Color(0.92, 0.94, 0.98, 0.40), 1.0)
	# Vertical physical post & rounded top cap
	draw_rect(Rect2(NET_X - NET_HALF_W, NET_TOP_Y, NET_HALF_W * 2.0, FLOOR_Y - NET_TOP_Y + 26.0), Color(0.76, 0.78, 0.82))
	draw_rect(Rect2(NET_X - NET_HALF_W, NET_TOP_Y, 4.0, FLOOR_Y - NET_TOP_Y + 26.0), Color(0.92, 0.94, 0.98))
	draw_circle(Vector2(NET_X, NET_TOP_Y), NET_HALF_W, Color(0.86, 0.88, 0.92))

	# 5. Blobby Players (Blue Player vs Red AI)
	_draw_blob(_p_pos, _p_vel, _p_squash, _p_anim, Color(0.06, 0.28, 0.86), Color(0.35, 0.62, 1.0), _ball_pos - _p_pos)
	_draw_blob(_ai_pos, _ai_vel, _ai_squash, _ai_anim, Color(0.84, 0.08, 0.08), Color(1.0, 0.44, 0.36), _ball_pos - _ai_pos)

	# Touch limit pips (1-3 дотики!) softly floating above each side
	for ti in range(MAX_TOUCHES):
		var col_l := Color(0.32, 0.86, 1.0) if ti < _touches_l else Color(0.10, 0.16, 0.28, 0.45)
		if _touches_l == MAX_TOUCHES and ti < _touches_l:
			col_l = Color(1.0, 0.78, 0.20)
		draw_circle(Vector2(78.0 + float(ti) * 16.0, 56.0), 5.0, col_l)
		draw_circle(Vector2(78.0 + float(ti) * 16.0, 56.0), 5.0, Color.WHITE, false, 1.2)

		var col_r := Color(1.0, 0.36, 0.32) if ti < _touches_r else Color(0.28, 0.12, 0.14, 0.45)
		if _touches_r == MAX_TOUCHES and ti < _touches_r:
			col_r = Color(1.0, 0.78, 0.20)
		draw_circle(Vector2(562.0 - float(ti) * 16.0, 56.0), 5.0, col_r)
		draw_circle(Vector2(562.0 - float(ti) * 16.0, 56.0), 5.0, Color.WHITE, false, 1.2)

	# 6. Spinning Beach Volleyball
	draw_circle(_ball_pos, BALL_R, Color(0.97, 0.96, 0.92))
	for s_i in range(3):
		var a := _ball_rot + float(s_i) * (TAU / 3.0)
		var p1 := _ball_pos + Vector2(cos(a), sin(a)) * (BALL_R * 0.94)
		var p2 := _ball_pos + Vector2(cos(a + 0.85), sin(a + 0.85)) * (BALL_R * 0.38)
		var seg_col := Color(0.95, 0.72, 0.16) if s_i == 0 else (Color(0.14, 0.42, 0.86) if s_i == 1 else Color(0.86, 0.22, 0.18))
		draw_line(_ball_pos, p2, seg_col, 3.0)
		draw_line(p2, p1, seg_col, 2.2)
	draw_circle(_ball_pos + Vector2(-4.5, -5.0), 3.6, Color(1, 1, 1, 0.75))
	draw_circle(_ball_pos, BALL_R, Color(0.18, 0.20, 0.28), false, 1.6)

	if _serving and _point_pause <= 0.0:
		var arrow_y := _ball_pos.y - BALL_R - 14.0 + sin(_anim_t * 6.0) * 3.0
		var srv_txt := ConfigManager.t("mg_vb_serve_p1", "ПОДАЧА ГР.1!") if (_two_player and _serve_side == 0) else (ConfigManager.t("mg_vb_serve_p2", "ПОДАЧА ГР.2!") if _two_player else (ConfigManager.t("mg_vb_serve_you", "ПОДАЧА!") if _serve_side == 0 else ConfigManager.t("mg_vb_serve_ai", "ПОДАЧА КОМПА")))
		draw_string(f, Vector2(_ball_pos.x - 70.0, arrow_y), srv_txt, HORIZONTAL_ALIGNMENT_CENTER, 140.0, 12, Color.WHITE)

	if _hit_flash > 0.0:
		draw_circle(_hit_flash_pos, 18.0 * (1.2 - _hit_flash * 0.5), Color(1.0, 0.95, 0.65, _hit_flash * 0.75), false, 2.4)

	if _sand_puff_t > 0.0:
		for pf in [-14.0, -5.0, 6.0, 15.0]:
			draw_circle(Vector2(_sand_puff_x + pf * (1.5 - _sand_puff_t), FLOOR_Y - (1.0 - _sand_puff_t) * 14.0), 4.5 * _sand_puff_t, Color(0.92, 0.84, 0.48, _sand_puff_t * 0.8))

	# 7. Clean Top Scoreboard & Touch Bar + 1P/2P Mode & AI Difficulty Button
	draw_rect(Rect2(0, 0, CANVAS_SIZE.x, 36), Color(0.05, 0.09, 0.18, 0.84))
	draw_line(Vector2(0, 36), Vector2(CANVAS_SIZE.x, 36), Color(0.45, 0.74, 0.98, 0.55), 1.5)
	var lbl_l := (ConfigManager.t("mg_vb_p1", "ГР.1: %d") if _two_player else ConfigManager.t("mg_vb_you", "ВИ: %d")) % _score_l
	var lbl_r := (ConfigManager.t("mg_vb_p2", "ГР.2: %d") if _two_player else ConfigManager.t("mg_vb_ai", "КОМП: %d")) % _score_r
	draw_string(f, Vector2(18, 24), lbl_l, HORIZONTAL_ALIGNMENT_LEFT, 160, 17, Color(0.42, 0.82, 1.0))
	draw_string(f, Vector2(CANVAS_SIZE.x - 178, 24), lbl_r, HORIZONTAL_ALIGNMENT_RIGHT, 160, 17, Color(1.0, 0.45, 0.42))
	draw_mode_btn(self, BTN_MODE, _two_player)
	if not _two_player:
		var diff_txt := ConfigManager.t(DIFF_NAMES_KEYS[_diff_idx], DIFF_DEFAULTS[_diff_idx])
		draw_ui_btn(self, BTN_DIFF, diff_txt, true, Color(0.96, 0.80, 0.28))

	draw_string(f, Vector2(18, 56), ConfigManager.t("mg_vb_touches", "Дотики:"), HORIZONTAL_ALIGNMENT_LEFT, 60, 11, Color(0.95, 0.97, 1.0, 0.90))
	draw_string(f, Vector2(444, 56), "%d/%d" % [_touches_r, MAX_TOUCHES], HORIZONTAL_ALIGNMENT_LEFT, 60, 11, Color(0.95, 0.97, 1.0, 0.90))
	draw_string(f, Vector2(130, 56), "%d/%d" % [_touches_l, MAX_TOUCHES], HORIZONTAL_ALIGNMENT_LEFT, 60, 11, Color(0.95, 0.97, 1.0, 0.90))

	if _banner_t > 0.0 and not game_over:
		draw_rect(Rect2(130, 100, 380, 34), Color(0.04, 0.08, 0.16, 0.82))
		draw_rect(Rect2(130, 100, 380, 34), _banner_col, false, 1.8)
		draw_string(f, Vector2(134, 123), _banner_msg, HORIZONTAL_ALIGNMENT_CENTER, 372, 15, _banner_col)

	if game_over:
		var ov_msg := ""
		if _two_player:
			ov_msg = (ConfigManager.t("mg_vb_over_p1", "ПЕРЕМОГА ГРАВЦЯ 1! %d:%d [R] Реванш") if _winner == 0 else ConfigManager.t("mg_vb_over_p2", "ПЕРЕМОГА ГРАВЦЯ 2! %d:%d [R] Реванш")) % [_score_l, _score_r]
		else:
			ov_msg = (ConfigManager.t("mg_vb_over_win", "ПЕРЕМОГА %d:%d! [R] Реванш") if _winner == 0 else ConfigManager.t("mg_vb_over_lose", "ПОРАЗКА %d:%d! [R] Реванш")) % [_score_l, _score_r]
		draw_game_over_banner(ov_msg)


func draw_wall_preview(ci: CanvasItem, rect: Rect2, anim_t: float) -> void:
	ci.draw_rect(rect, Color(0.14, 0.34, 0.90))
	ci.draw_rect(Rect2(rect.position.x, rect.position.y + rect.size.y * 0.56, rect.size.x, rect.size.y * 0.44), Color(0.76, 0.70, 0.34))
	var nx := rect.position.x + rect.size.x * 0.5
	var bot := rect.position.y + rect.size.y * 0.88
	var top := rect.position.y + rect.size.y * 0.48
	ci.draw_line(Vector2(nx, top), Vector2(nx, bot), Color(0.88, 0.90, 0.95), 4.0)
	ci.draw_circle(Vector2(nx, top), 3.0, Color.WHITE)
	var by_l := bot - 8.0 - absf(sin(anim_t * 3.1)) * 18.0
	var by_r := bot - 8.0 - absf(cos(anim_t * 2.7)) * 16.0
	ci.draw_circle(Vector2(nx - 48.0, by_l), 13.0, Color(0.06, 0.30, 0.88))
	ci.draw_circle(Vector2(nx - 48.0, by_l - 13.0), 9.0, Color(0.06, 0.30, 0.88))
	ci.draw_circle(Vector2(nx + 48.0, by_r), 13.0, Color(0.86, 0.10, 0.10))
	ci.draw_circle(Vector2(nx + 48.0, by_r - 13.0), 9.0, Color(0.86, 0.10, 0.10))
	var bx := nx + sin(anim_t * 2.5) * 44.0
	var b_y := top - 16.0 - absf(cos(anim_t * 2.5)) * 24.0
	ci.draw_circle(Vector2(bx, b_y), 7.5, Color(0.98, 0.96, 0.88))
