extends MinigameBase

# Вовк та яйця (класична аркада у стилі «Ну, постривай!»):
# - Керування: Q/4 (верх ліво), A/1 (низ ліво), E/6 (верх право), D/3 (низ право) + NumPad 1/3/4/6 + клік
# - 20 рівнів, по 3 життя та по 50 яєць на рівень
# - Яйце безперервно котиться по поличці (на 1-му рівні повний прохід за 1*3 = 3.0 с без візуальних пауз)
# - На кожному наступному рівні швидкість зростає на 10% від швидкості 1-го рівня (1.0 + 0.10 * (lvl - 1)).

const TOTAL_LEVELS := 20
const MAX_LIVES := 3
const EGGS_PER_LEVEL := 50
const STEPS_BEFORE_FALL := 3
const BASE_STEP_TIME := 1.0
const LEVEL_SPEED_INC := 0.10

const BTN_LVL_PREV := Rect2(18.0, 7.0, 24.0, 22.0)
const BTN_LVL_NEXT := Rect2(180.0, 7.0, 24.0, 22.0)
const CHUTE_KEY_BADGES := ["Q / 4", "A / 1", "E / 6", "D / 3"]

var _level: int = 1
var _lives: int = MAX_LIVES
var _eggs_spawned: int = 0
var _eggs_caught: int = 0
var _eggs_missed: int = 0
var _eggs_resolved: int = 0

var _wolf_side: int = 0 # 0 = Left, 1 = Right
var _wolf_tier: int = 0 # 0 = Top shelf, 1 = Bottom shelf
var _vis_side: float = 0.0
var _vis_tier: float = 0.0

var _eggs: Array = [] # [{chute, step, timer, vis_step, rot, vis_rot}]
var _falling: Array = [] # [{pos, vel, rot, life, max_life, splat, chick_dir, trail}]
var _caught_fly: Array = [] # [{from, side, tier, t, dur, rot}]
var _hen_pops: Array[float] = [0.0, 0.0, 0.0, 0.0]

var _spawn_t: float = 0.35
var _spawn_dur: float = 0.35
var _next_chute: int = -1
var _last_chute: int = -1
var _anim_t: float = 0.0
var _catch_flash: float = 0.0
var _catch_pos := Vector2(204.0, 182.0)
var _miss_flinch: float = 0.0
var _level_clear_t: float = 0.0
var _won_all: bool = false
var _banner_msg: String = ""
var _banner_t: float = 0.0
var _banner_col := Color.WHITE


static func get_level_speed_mult(lvl: int) -> float:
	return 1.0 + LEVEL_SPEED_INC * float(maxi(1, lvl) - 1)


static func get_step_time(lvl: int) -> float:
	return BASE_STEP_TIME / get_level_speed_mult(lvl)


static func _chute_geom(chute: int) -> Dictionary:
	var side := chute / 2
	var tier := chute % 2
	var top_y := 124.0 if tier == 0 else 218.0
	var start_x := 82.0 if side == 0 else (CANVAS_SIZE.x - 82.0)
	var end_x := 188.0 if side == 0 else (CANVAS_SIZE.x - 188.0)
	return {
		"side": side,
		"tier": tier,
		"nest": Vector2(44.0 if side == 0 else (CANVAS_SIZE.x - 44.0), top_y - 10.0),
		"start": Vector2(start_x, top_y),
		"end": Vector2(end_x, top_y + 44.0),
		"catch": Vector2(end_x + (18.0 if side == 0 else -18.0), top_y + 56.0),
	}


func get_game_title() -> String:
	return ConfigManager.t("g_wolfeggs", "Вовк та яйця")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_wolfeggs", "Q/4 (верх-лів), A/1 (низ-лів), E/6 (верх-прав), D/3 (низ-прав) | PgUp/PgDn — рівень | R — заново")


func reset_game() -> void:
	_keys_held.clear()
	_won_all = false
	_start_level(1)
	AudioSfx.play_whistle()
	super.reset_game()
	_emit_status()


func _start_level(lvl: int) -> void:
	_level = clampi(lvl, 1, TOTAL_LEVELS)
	_lives = MAX_LIVES
	_eggs_spawned = 0
	_eggs_caught = 0
	_eggs_missed = 0
	_eggs_resolved = 0
	_eggs.clear()
	_falling.clear()
	_caught_fly.clear()
	_hen_pops = [0.0, 0.0, 0.0, 0.0]
	_spawn_t = 0.35
	_spawn_dur = 0.35
	_last_chute = -1
	_next_chute = _pick_next_chute(_spawn_t)
	_catch_flash = 0.0
	_miss_flinch = 0.0
	_level_clear_t = 0.0
	_won_all = false
	game_over = false
	_banner_msg = ConfigManager.t("mg_we_lvl_banner", "РІВЕНЬ %d / %d  (Швидкість %.1fx)") % [_level, TOTAL_LEVELS, get_level_speed_mult(_level)]
	_banner_t = 1.5
	_banner_col = Color(0.98, 0.90, 0.38)
	_emit_status()
	queue_redraw()


func _on_state_restored() -> void:
	_level = clampi(_level, 1, TOTAL_LEVELS)
	_lives = clampi(_lives, 0, MAX_LIVES)
	_wolf_side = clampi(_wolf_side, 0, 1)
	_wolf_tier = clampi(_wolf_tier, 0, 1)
	_vis_side = float(_wolf_side)
	_vis_tier = float(_wolf_tier)
	if _hen_pops.size() != 4:
		_hen_pops = [0.0, 0.0, 0.0, 0.0]
	_caught_fly.clear()
	if _eggs_spawned < EGGS_PER_LEVEL and (_next_chute < 0 or _next_chute > 3):
		_next_chute = _pick_next_chute(_spawn_t)
	var step_t := get_step_time(_level)
	for eg_v in _eggs:
		var eg: Dictionary = eg_v
		if not eg.has("elapsed"):
			eg["elapsed"] = float(int(eg.get("step", 0))) * step_t + float(eg.get("timer", 0.0))
	_keys_held.clear()
	_emit_status()


func _emit_status() -> void:
	var spd := get_level_speed_mult(_level)
	if game_over:
		if _won_all:
			status_changed.emit(ConfigManager.t("mg_we_win", "ПЕРЕМОГА! ПРОЙДЕНО ВСІ %d РІВНІВ! Очки: %d — [R] Реванш") % [TOTAL_LEVELS, score])
		else:
			status_changed.emit(ConfigManager.t("mg_we_lose", "РОЗБИТО 3 ЯЙЦЯ на рівні %d/%d | Очки: %d — [R] Заново") % [_level, TOTAL_LEVELS, score])
	else:
		status_changed.emit(ConfigManager.t("mg_we_status", "Рівень %d/%d (%.1fx) | Яйця: %d/%d | Життя: %d/%d") % [_level, TOTAL_LEVELS, spd, _eggs_resolved, EGGS_PER_LEVEL, _lives, MAX_LIVES])


static func _chute_for_key(phys_key: int) -> int:
	match phys_key:
		KEY_Q, KEY_4, KEY_KP_4:
			return 0
		KEY_A, KEY_1, KEY_KP_1:
			return 1
		KEY_E, KEY_6, KEY_KP_6:
			return 2
		KEY_D, KEY_3, KEY_KP_3:
			return 3
		_:
			return -1


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEUP:
		AudioSfx.play_ui_click()
		_start_level(posmod(_level - 2, TOTAL_LEVELS) + 1)
		return
	elif phys_key == KEY_PAGEDOWN:
		AudioSfx.play_ui_click()
		_start_level(posmod(_level, TOTAL_LEVELS) + 1)
		return

	if game_over:
		return

	var ch := _chute_for_key(phys_key)
	if ch >= 0:
		_wolf_side = ch / 2
		_wolf_tier = ch % 2
		queue_redraw()


func on_mouse_click(pos: Vector2) -> void:
	if BTN_LVL_PREV.has_point(pos):
		AudioSfx.play_ui_click()
		_start_level(posmod(_level - 2, TOTAL_LEVELS) + 1)
		return
	if BTN_LVL_NEXT.has_point(pos):
		AudioSfx.play_ui_click()
		_start_level(posmod(_level, TOTAL_LEVELS) + 1)
		return
	if game_over:
		return
	_wolf_side = 0 if pos.x < CANVAS_SIZE.x * 0.5 else 1
	_wolf_tier = 0 if pos.y < 216.0 else 1
	queue_redraw()


func _pick_next_chute(delay_s: float = 0.0) -> int:
	var step_t := get_step_time(_level)
	var shelf_t := float(STEPS_BEFORE_FALL) * step_t
	var arrive_t := delay_s + shelf_t
	var safe_chutes: Array[int] = []
	var fallback_chutes: Array[int] = []
	for c in range(4):
		var conflict := false
		var same_busy := false
		for eg_v in _eggs:
			var eg: Dictionary = eg_v
			var el := float(eg.get("elapsed", float(int(eg.get("step", 0))) * step_t + float(eg.get("timer", 0.0))))
			var rem: float = shelf_t - el
			if int(eg["chute"]) == c:
				if el < step_t * 0.85 and delay_s < step_t * 0.65:
					same_busy = true
			elif absf(rem - arrive_t) < step_t * 0.72:
				conflict = true
		if not same_busy and not conflict:
			safe_chutes.append(c)
		elif not same_busy:
			fallback_chutes.append(c)

	var pool := safe_chutes if not safe_chutes.is_empty() else fallback_chutes
	if pool.is_empty():
		return -1

	var choices := pool
	if pool.size() > 1 and pool.has(_last_chute):
		choices = []
		for ch in pool:
			if ch != _last_chute:
				choices.append(ch)
	return int(choices[randi() % choices.size()])


func _spawn_next_egg() -> void:
	var step_t := get_step_time(_level)
	var chosen := _next_chute if (_next_chute >= 0 and _next_chute < 4) else _pick_next_chute(0.0)
	if chosen < 0:
		_spawn_t = step_t * 0.45
		_spawn_dur = _spawn_t
		return

	_last_chute = chosen
	_eggs_spawned += 1
	_hen_pops[chosen] = 1.0
	_eggs.append({
		"chute": chosen,
		"elapsed": 0.0,
		"step": 0,
		"timer": 0.0,
		"vis_step": 0.0,
		"rot": 0.0,
		"vis_rot": 0.0,
	})
	AudioSfx.play_tone(780.0, 0.032, "triangle", -1.0, 0.14, -0.55 if (chosen / 2) == 0 else 0.55)

	if _eggs_spawned < EGGS_PER_LEVEL:
		var frac := float(_eggs_spawned) / float(EGGS_PER_LEVEL)
		var mult_gap := lerpf(1.38, 0.96, clampf(frac, 0.0, 1.0))
		_spawn_t = step_t * mult_gap
		_spawn_dur = _spawn_t
		_next_chute = _pick_next_chute(_spawn_t)
		if _next_chute < 0:
			_next_chute = randi() % 4
	else:
		_next_chute = -1
		_spawn_t = 0.0
		_spawn_dur = 1.0


func step_game(delta: float) -> void:
	var dt := minf(delta, 0.05)
	_anim_t += dt
	_banner_t = maxf(0.0, _banner_t - dt)
	_catch_flash = maxf(0.0, _catch_flash - dt * 3.4)
	_miss_flinch = maxf(0.0, _miss_flinch - dt * 2.2)
	for i in range(4):
		_hen_pops[i] = maxf(0.0, _hen_pops[i] - dt * 4.5)

	_vis_side = lerpf(_vis_side, float(_wolf_side), minf(1.0, dt * 22.0))
	_vis_tier = lerpf(_vis_tier, float(_wolf_tier), minf(1.0, dt * 22.0))

	# Update caught-egg flights into basket & falling/cracked eggs
	for ci in range(_caught_fly.size() - 1, -1, -1):
		var cf: Dictionary = _caught_fly[ci]
		cf["t"] = float(cf["t"]) + dt
		cf["rot"] = float(cf["rot"]) + 8.5 * dt
		if float(cf["t"]) >= float(cf["dur"]):
			_caught_fly.remove_at(ci)

	for fi in range(_falling.size() - 1, -1, -1):
		var fe: Dictionary = _falling[fi]
		fe["life"] = float(fe["life"]) - dt
		if not bool(fe["splat"]):
			var p: Vector2 = fe["pos"]
			var v: Vector2 = fe["vel"]
			var tr: Array = fe.get("trail", [])
			tr.append(p)
			if tr.size() > 5:
				tr.remove_at(0)
			fe["trail"] = tr
			v.y += 880.0 * dt
			p += v * dt
			fe["rot"] = float(fe["rot"]) + (8.2 if v.x >= 0.0 else -8.2) * dt
			if p.y >= 342.0:
				p.y = 342.0
				fe["splat"] = true
				fe["life"] = 0.85
				fe["chick_x"] = p.x
				AudioSfx.play_brick_bump()
			fe["pos"] = p
			fe["vel"] = v
		else:
			fe["chick_x"] = float(fe.get("chick_x", (fe["pos"] as Vector2).x)) + float(fe.get("chick_dir", 1.0)) * 54.0 * dt
		if float(fe["life"]) <= 0.0:
			_falling.remove_at(fi)

	if game_over:
		queue_redraw()
		return

	# Sync single held corner key cleanly (Q/4, A/1, E/6, D/3 incl. NumPad)
	var held_chute := -1
	var multi_held := false
	for k_v: Variant in _keys_held.keys():
		if not bool(_keys_held[k_v]):
			continue
		var kc := _chute_for_key(int(k_v))
		if kc >= 0:
			if held_chute < 0:
				held_chute = kc
			elif held_chute != kc:
				multi_held = true
				break
	if held_chute >= 0 and not multi_held:
		_wolf_side = held_chute / 2
		_wolf_tier = held_chute % 2

	if _level_clear_t > 0.0:
		_level_clear_t -= dt
		if _level_clear_t <= 0.0:
			_start_level(_level + 1)
		queue_redraw()
		return

	if _eggs_spawned < EGGS_PER_LEVEL:
		_spawn_t -= dt
		if _spawn_t <= 0.0:
			_spawn_next_egg()

	var step_t := get_step_time(_level)
	var shelf_t := float(STEPS_BEFORE_FALL) * step_t
	for ei in range(_eggs.size() - 1, -1, -1):
		var eg: Dictionary = _eggs[ei]
		var chute := int(eg["chute"])
		var side := chute / 2
		var dir_s := 1.0 if side == 0 else -1.0
		var prev_step := int(eg["step"])
		var el := float(eg.get("elapsed", float(prev_step) * step_t + float(eg.get("timer", 0.0)))) + dt
		eg["elapsed"] = el
		var cont_step := clampf(el / step_t, 0.0, float(STEPS_BEFORE_FALL))
		var cur_step := int(floor(cont_step))
		eg["step"] = cur_step
		eg["timer"] = fmod(el, step_t)
		eg["vis_step"] = cont_step
		var cur_vrot := (el / maxf(shelf_t, 0.01)) * (TAU * 1.35) * dir_s
		eg["vis_rot"] = cur_vrot
		eg["rot"] = cur_vrot
		if cur_step >= STEPS_BEFORE_FALL:
			var tier := chute % 2
			var cg := _chute_geom(chute)
			_eggs.remove_at(ei)
			_eggs_resolved += 1
			if _wolf_side == side and _wolf_tier == tier:
				_eggs_caught += 1
				add_score(10 + _level)
				_catch_flash = 1.0
				_catch_pos = cg["catch"] as Vector2
				_caught_fly.append({
					"from": (cg["end"] as Vector2) + Vector2(0.0, -10.0),
					"side": side,
					"tier": tier,
					"t": 0.0,
					"dur": 0.20,
					"rot": cur_vrot,
				})
				AudioSfx.play_coin()
			else:
				_eggs_missed += 1
				_lives = maxi(0, _lives - 1)
				_miss_flinch = 1.0
				var ep: Vector2 = cg["end"] as Vector2
				_falling.append({
					"pos": ep + Vector2(0.0, -10.0),
					"vel": Vector2(86.0 * dir_s, 48.0),
					"rot": cur_vrot,
					"life": 1.4,
					"max_life": 1.4,
					"splat": false,
					"chick_dir": 1.0 if ep.x < CANVAS_SIZE.x * 0.5 else -1.0,
					"chick_x": ep.x,
					"trail": [],
				})
				AudioSfx.play_hit()
				if _lives <= 0:
					game_over = true
					_won_all = false
					AudioSfx.play_whistle()
					_emit_status()
					queue_redraw()
					return
			_emit_status()
		elif cur_step > prev_step:
			AudioSfx.play_tone(760.0 - float(cur_step) * 85.0, 0.035, "triangle", -1.0, 0.15, -0.55 if side == 0 else 0.55)

	if _lives > 0 and _eggs_resolved >= EGGS_PER_LEVEL and _eggs.is_empty():
		if _level >= TOTAL_LEVELS:
			_won_all = true
			game_over = true
			add_score(500)
			AudioSfx.play_fanfare()
			_emit_status()
		else:
			add_score(100 + _level * 10)
			_level_clear_t = 1.55
			_banner_msg = ConfigManager.t("mg_we_lvl_clear", "РІВЕНЬ %d ПРОЙДЕНО!") % _level
			_banner_t = 1.55
			_banner_col = Color(0.36, 0.96, 0.56)
			AudioSfx.play_goal()

	queue_redraw()


func _draw_cloud(c: Vector2, scale_k: float) -> void:
	for off: Array in [[Vector2(-18, 4), 14.0], [Vector2(0, -2), 18.0], [Vector2(18, 4), 13.0]]:
		draw_circle(c + (off[0] as Vector2) * scale_k, float(off[1]) * scale_k, Color(0.95, 0.99, 1.0, 0.58))


func _draw_bush_cluster(base: Vector2, flip_x: float, sc: float) -> void:
	var dark_g := Color(0.08, 0.44, 0.14)
	var mid_g := Color(0.14, 0.62, 0.20)
	var hi_g := Color(0.28, 0.78, 0.26)
	for lob: Array in [[Vector2(-24, -10), 22.0, dark_g], [Vector2(18, -12), 20.0, dark_g], [Vector2(0, -22), 26.0, mid_g], [Vector2(-14, -18), 16.0, hi_g], [Vector2(14, -20), 15.0, hi_g]]:
		var p := base + Vector2((lob[0] as Vector2).x * flip_x, (lob[0] as Vector2).y) * sc
		draw_circle(p, float(lob[1]) * sc, lob[2] as Color)


func _draw_hen_and_chute(chute: int) -> void:
	var cg := _chute_geom(chute)
	var side := int(cg["side"])
	var sx := 1.0 if side == 0 else -1.0
	var nest := cg["nest"] as Vector2
	var start := cg["start"] as Vector2
	var end := cg["end"] as Vector2
	var pop := _hen_pops[chute] * 4.0

	# Greenery behind nest
	draw_circle(nest + Vector2(-10.0 * sx, -6.0), 28.0, Color(0.10, 0.50, 0.16))
	draw_circle(nest + Vector2(6.0 * sx, 8.0), 22.0, Color(0.16, 0.64, 0.22))

	# Slanted wooden plank chute + support bracket
	var plank_n := (end - start).normalized().orthogonal() * sx * 6.5
	var chute_poly := PackedVector2Array([
		start - plank_n,
		end - plank_n,
		end + plank_n,
		start + plank_n,
	])
	draw_colored_polygon(chute_poly, Color(0.56, 0.36, 0.15))
	draw_line(start - plank_n * 0.55, end - plank_n * 0.55, Color(0.78, 0.54, 0.24), 2.5)
	draw_polyline(chute_poly, Color(0.18, 0.10, 0.04), 1.8, true)

	# Yellow straw nest
	var straw := PackedVector2Array([
		nest + Vector2(-28.0, 12.0),
		nest + Vector2(28.0, 12.0),
		nest + Vector2(22.0, 22.0),
		nest + Vector2(-22.0, 22.0),
	])
	draw_colored_polygon(straw, Color(0.95, 0.80, 0.24))
	draw_polyline(straw, Color(0.45, 0.30, 0.06), 1.5, true)

	# Plump cartoon hen on straw nest
	var hc := nest + Vector2(-2.0 * sx, -2.0 - pop)
	draw_circle(hc + Vector2(0.0, 5.0), 15.0, Color(0.96, 0.96, 0.94)) # Body
	draw_circle(hc + Vector2(8.0 * sx, -9.0), 9.5, Color(0.98, 0.98, 0.96)) # Head
	draw_circle(hc + Vector2(-8.0 * sx, 4.0), 7.5, Color(0.84, 0.86, 0.90)) # Wing
	# Red comb & orange beak facing inward
	for c_i in range(3):
		draw_circle(hc + Vector2((6.0 + float(c_i) * 2.5) * sx, -18.5 + absf(float(c_i - 1)) * 1.4), 3.0, Color(0.88, 0.14, 0.14))
	var beak := PackedVector2Array([
		hc + Vector2(15.0 * sx, -10.5),
		hc + Vector2(24.0 * sx, -8.0),
		hc + Vector2(15.0 * sx, -5.5),
	])
	draw_colored_polygon(beak, Color(0.96, 0.66, 0.12))
	draw_circle(hc + Vector2(11.0 * sx, -10.5), 2.2, Color.BLACK)


func _draw_egg_oval(pos: Vector2, rot: float, sc: float = 1.0, show_roll: bool = false) -> void:
	var pts := PackedVector2Array()
	var cr := cos(rot)
	var sr := sin(rot)
	for i in range(16):
		var a := float(i) / 16.0 * TAU
		var lx := cos(a) * 9.5 * sc
		var ly := sin(a) * 12.2 * sc * (0.90 if sin(a) < 0.0 else 1.06)
		var rx := lx * cr - ly * sr
		var ry := lx * sr + ly * cr
		pts.append(pos + Vector2(rx, ry))
	draw_colored_polygon(pts, Color(0.97, 0.96, 0.91))
	if show_roll:
		# Soft belly band & rotating speckles so egg rolling is unmistakably readable
		var p_band1 := pos + Vector2(-5.5 * sc * cr + 1.5 * sc * sr, -5.5 * sc * sr - 1.5 * sc * cr)
		var p_band2 := pos + Vector2(5.5 * sc * cr - 1.5 * sc * sr, 5.5 * sc * sr + 1.5 * sc * cr)
		draw_line(p_band1, p_band2, Color(0.86, 0.78, 0.58, 0.75), 2.2 * sc)
		draw_circle(pos + Vector2(-3.2 * sc * sr, 3.2 * sc * cr), 2.0 * sc, Color(0.78, 0.68, 0.48, 0.85))
		draw_circle(pos + Vector2(2.6 * sc * cr + 3.0 * sc * sr, 2.6 * sc * sr - 3.0 * sc * cr), 1.6 * sc, Color(0.78, 0.68, 0.48, 0.80))
	draw_circle(pos + Vector2(-2.2 * sc, -3.5 * sc), 2.6 * sc, Color(1.0, 1.0, 1.0, 0.85))
	draw_polyline(pts, Color(0.24, 0.26, 0.30), 1.5, true)


func _draw_wolf() -> void:
	var dir_x := -1.0 if _vis_side < 0.5 else 1.0
	var side_mix := lerpf(-1.0, 1.0, _vis_side)
	var wp := Vector2(320.0 + side_mix * 28.0, 336.0)
	var lean_x := side_mix * 10.0

	# Ground shadow
	draw_circle(Vector2(wp.x, 344.0), 42.0, Color(0.18, 0.14, 0.05, 0.34))

	# Grey bushy tail sticking opposite basket side
	var tail := PackedVector2Array([
		wp + Vector2(-14.0 * dir_x, -42.0),
		wp + Vector2(-42.0 * dir_x, -30.0),
		wp + Vector2(-34.0 * dir_x, -20.0),
		wp + Vector2(-10.0 * dir_x, -30.0),
	])
	draw_colored_polygon(tail, Color(0.62, 0.64, 0.68))
	draw_polyline(tail, Color(0.12, 0.12, 0.14), 1.6, true)

	# Wolf paws / sneakers & bent black trousers
	for leg_dx: float in [-16.0, 14.0]:
		var foot := Vector2(wp.x + leg_dx, 336.0)
		draw_rect(Rect2(foot + Vector2(-11.0, -5.0), Vector2(24.0, 10.0)), Color(0.84, 0.84, 0.86))
		draw_rect(Rect2(foot + Vector2(-11.0, -5.0), Vector2(24.0, 10.0)), Color(0.12, 0.12, 0.14), false, 1.4)
		var hip := wp + Vector2(lean_x * 0.4 + leg_dx * 0.45, -44.0)
		var knee := wp + Vector2(leg_dx * 0.85 + 6.0 * side_mix, -20.0)
		draw_line(hip, knee, Color(0.10, 0.10, 0.13), 11.0)
		draw_line(knee, foot + Vector2(0.0, -4.0), Color(0.10, 0.10, 0.13), 10.0)

	# Iconic magenta-pink shirt torso
	var shoulder := wp + Vector2(lean_x, -86.0)
	var waist := wp + Vector2(lean_x * 0.35, -42.0)
	var shirt := PackedVector2Array([
		shoulder + Vector2(-14.0, 0.0),
		shoulder + Vector2(14.0, 0.0),
		waist + Vector2(16.0, 4.0),
		waist + Vector2(-16.0, 4.0),
	])
	draw_colored_polygon(shirt, Color(0.90, 0.24, 0.72))
	draw_polyline(shirt, Color(0.16, 0.06, 0.14), 1.8, true)
	draw_line(shoulder + Vector2(3.0 * side_mix, 4.0), waist + Vector2(2.0 * side_mix, 2.0), Color(0.55, 0.10, 0.42), 1.6)

	# Wolf Head, Ears, Shaggy Hair, Snout & Smile
	var head := shoulder + Vector2(4.0 * side_mix, -22.0)
	var ear := PackedVector2Array([head + Vector2(-9.0 * dir_x, -8.0), head + Vector2(-18.0 * dir_x, -26.0), head + Vector2(-2.0 * dir_x, -16.0)])
	draw_colored_polygon(ear, Color(0.56, 0.58, 0.62))
	draw_polyline(ear, Color(0.10, 0.10, 0.12), 1.4, true)
	draw_circle(head, 15.5, Color(0.60, 0.62, 0.66)) # Cranium
	# Dark spiky bangs/mane
	for tuft_dx: float in [-8.0, -2.0, 5.0]:
		draw_circle(head + Vector2(tuft_dx * dir_x, -14.0), 6.2, Color(0.10, 0.11, 0.14))
	# Elongated snout + nose + mouth
	var snout := PackedVector2Array([
		head + Vector2(6.0 * dir_x, -4.0),
		head + Vector2(24.0 * dir_x, -1.0),
		head + Vector2(22.0 * dir_x, 8.0),
		head + Vector2(5.0 * dir_x, 10.0),
	])
	draw_colored_polygon(snout, Color(0.68, 0.70, 0.74))
	draw_circle(head + Vector2(24.0 * dir_x, -1.0), 3.6, Color(0.08, 0.08, 0.10)) # Nose
	draw_line(head + Vector2(10.0 * dir_x, 5.0), head + Vector2(20.0 * dir_x, 5.5), Color(0.75, 0.18, 0.22) if _miss_flinch <= 0.0 else Color.BLACK, 2.2)
	draw_circle(head + Vector2(7.5 * dir_x, -5.5), 3.4, Color.WHITE)
	draw_circle(head + Vector2(8.8 * dir_x, -5.5 + (_vis_tier - 0.5) * 1.4), 1.7, Color.BLACK)

	# Extended arms + Woven Straw Basket tracking active chute
	var target_l := _chute_geom(0 if _vis_tier < 0.5 else 1)["catch"] as Vector2
	var target_r := _chute_geom(2 if _vis_tier < 0.5 else 3)["catch"] as Vector2
	var basket_base := target_l.lerp(target_r, _vis_side)
	var b_bounce := sin(_catch_flash * PI) * 8.0
	var bpos := basket_base + Vector2(-42.0 * side_mix * 0.45, b_bounce)

	draw_line(shoulder + Vector2(8.0 * side_mix, 6.0), bpos + Vector2(-12.0 * side_mix, 2.0), Color(0.90, 0.24, 0.72), 6.5)
	draw_circle(bpos + Vector2(-12.0 * side_mix, 2.0), 4.5, Color(0.62, 0.64, 0.68))

	# Woven brown basket angled slightly open upward
	var b_poly := PackedVector2Array([
		bpos + Vector2(-28.0, -10.0),
		bpos + Vector2(28.0, -10.0),
		bpos + Vector2(20.0, 14.0),
		bpos + Vector2(-20.0, 14.0),
	])
	draw_colored_polygon(b_poly, Color(0.76, 0.54, 0.22))
	draw_rect(Rect2(bpos + Vector2(-30.0, -13.0), Vector2(60.0, 6.5)), Color(0.88, 0.68, 0.30))
	draw_line(bpos + Vector2(-22.0, -2.0), bpos + Vector2(22.0, -2.0), Color(0.46, 0.28, 0.08), 1.6)
	draw_line(bpos + Vector2(-19.0, 6.0), bpos + Vector2(19.0, 6.0), Color(0.46, 0.28, 0.08), 1.6)
	draw_polyline(b_poly, Color(0.24, 0.14, 0.04), 1.8, true)


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	# 1. Sky, Horizon Meadow & Sunlit Dirt Farm Path (matching classic cartoon art)
	draw_rect(Rect2(0, 0, CANVAS_SIZE.x, 118), Color(0.32, 0.80, 0.98))
	draw_rect(Rect2(0, 118, CANVAS_SIZE.x, 128), Color(0.58, 0.91, 1.0))
	_draw_cloud(Vector2(170.0 + sin(_anim_t * 0.2) * 14.0, 68.0), 1.15)
	_draw_cloud(Vector2(455.0 + cos(_anim_t * 0.18) * 14.0, 82.0), 1.0)

	# Rolling green bush backdrop & golden farm dirt ground
	draw_rect(Rect2(0, 232, CANVAS_SIZE.x, CANVAS_SIZE.y - 232), Color(0.14, 0.54, 0.18))
	var path_poly := PackedVector2Array([
		Vector2(215, 254), Vector2(425, 254),
		Vector2(540, CANVAS_SIZE.y), Vector2(100, CANVAS_SIZE.y),
	])
	draw_colored_polygon(path_poly, Color(0.84, 0.64, 0.24))
	draw_circle(Vector2(320, 336), 86.0, Color(0.74, 0.54, 0.18, 0.55))

	# Side trees / bush clumps behind chutes
	for cx_b: float in [115.0, 220.0, 320.0, 420.0, 525.0]:
		_draw_bush_cluster(Vector2(cx_b, 266.0), 1.0 if cx_b < 320.0 else -1.0, 0.92)

	# 2. 4 Wooden Chutes, Hens & On-Screen Key Badges
	for c in range(4):
		_draw_hen_and_chute(c)
		var b_cg := _chute_geom(c)
		var b_side := int(b_cg["side"])
		var b_tier := int(b_cg["tier"])
		var b_cx := 112.0 if b_side == 0 else (CANVAS_SIZE.x - 112.0)
		var b_cy := 168.0 if b_tier == 0 else 266.0
		var b_rect := Rect2(b_cx - 28.0, b_cy - 10.0, 56.0, 20.0)
		var is_cur := (_wolf_side == b_side and _wolf_tier == b_tier)
		var b_bg := Color(0.98, 0.80, 0.20, 0.94) if is_cur else Color(0.06, 0.12, 0.20, 0.80)
		var b_bd := Color(1.0, 0.96, 0.65) if is_cur else Color(0.68, 0.86, 0.98, 0.85)
		var b_fg := Color(0.10, 0.08, 0.04) if is_cur else Color(0.95, 0.98, 1.0)
		draw_rect(b_rect, b_bg)
		draw_rect(b_rect, b_bd, false, 1.8 if is_cur else 1.2)
		draw_string(f, Vector2(b_rect.position.x + 2.0, b_cy + 4.5), CHUTE_KEY_BADGES[c], HORIZONTAL_ALIGNMENT_CENTER, b_rect.size.x - 4.0, 12, b_fg)

	# 2.5 Next-egg preview sitting beside the upcoming shelf nest!
	if not game_over and _level_clear_t <= 0.0 and _next_chute >= 0 and _eggs_spawned < EGGS_PER_LEVEL:
		var ncg := _chute_geom(_next_chute)
		var nsx := 1.0 if int(ncg["side"]) == 0 else -1.0
		var prep := clampf(1.0 - _spawn_t / maxf(_spawn_dur, 0.05), 0.0, 1.0)
		var nest_side := (ncg["nest"] as Vector2) + Vector2(18.0 * nsx, 1.0)
		var ready_edge := (ncg["start"] as Vector2) + Vector2(-10.0 * nsx, -11.0)
		var preview_pos := nest_side.lerp(ready_edge, prep * 0.55) + Vector2(0.0, -absf(sin(_anim_t * 6.5)) * 2.0)
		var pulse_a := 0.45 + 0.35 * sin(_anim_t * 8.0)
		draw_circle(preview_pos, 14.0, Color(1.0, 0.92, 0.36, pulse_a * 0.32))
		draw_circle(preview_pos, 13.0, Color(1.0, 0.90, 0.28, pulse_a), false, 1.6)
		_draw_egg_oval(preview_pos, -0.35 * nsx * prep, lerpf(0.76, 0.92, prep), true)

	# 3. Continuously rolling eggs along wooden chutes (0..1 across full 3*step_t duration, zero pauses)
	for eg_v in _eggs:
		var eg: Dictionary = eg_v
		var cg := _chute_geom(int(eg["chute"]))
		var start := cg["start"] as Vector2
		var end := cg["end"] as Vector2
		var u := clampf(float(eg["vis_step"]) / float(STEPS_BEFORE_FALL), 0.0, 1.0)
		var erot := float(eg.get("vis_rot", float(eg["rot"])))
		var roll_wobble := -absf(cos(erot)) * 2.2
		var pos := start.lerp(end, u) + Vector2(0.0, -10.0 + roll_wobble)
		_draw_egg_oval(pos, erot, 1.0, true)

	# 4. Wolf & Basket + flying caught eggs arcing into basket
	_draw_wolf()
	for cf_v in _caught_fly:
		var cf: Dictionary = cf_v
		var p_t := clampf(float(cf["t"]) / maxf(float(cf["dur"]), 0.01), 0.0, 1.0)
		var cg_f := _chute_geom(int(cf["side"]) * 2 + int(cf["tier"]))
		var p_from := cf["from"] as Vector2
		var p_to := (cg_f["catch"] as Vector2) + Vector2(0.0, -4.0)
		var arc_p := p_from.lerp(p_to, p_t) + Vector2(0.0, -sin(p_t * PI) * 20.0)
		_draw_egg_oval(arc_p, float(cf["rot"]), lerpf(1.0, 0.62, p_t), true)

	# 5. Foreground corner bushes framing the dirt courtyard
	_draw_bush_cluster(Vector2(42.0, 388.0), 1.0, 1.25)
	_draw_bush_cluster(Vector2(104.0, 396.0), 1.0, 1.05)
	_draw_bush_cluster(Vector2(598.0, 388.0), -1.0, 1.25)
	_draw_bush_cluster(Vector2(536.0, 396.0), -1.0, 1.05)

	# 6. Flying / Cracked Eggs + escaping chick
	for fe_v in _falling:
		var fe: Dictionary = fe_v
		var fp := fe["pos"] as Vector2
		if not bool(fe["splat"]):
			var tr: Array = fe.get("trail", [])
			for ti in range(tr.size()):
				var ta := float(ti + 1) / float(tr.size() + 1) * 0.38
				draw_circle(tr[ti] as Vector2, 5.5, Color(0.98, 0.96, 0.88, ta))
			_draw_egg_oval(fp, float(fe["rot"]), 0.95, true)
		else:
			var a_k := clampf(float(fe["life"]) / 0.85, 0.0, 1.0)
			draw_circle(fp, 14.0, Color(0.98, 0.78, 0.14, a_k))
			draw_circle(fp + Vector2(-7.0, 1.0), 7.0, Color(0.97, 0.96, 0.92, a_k))
			draw_circle(fp + Vector2(8.0, 2.0), 6.0, Color(0.97, 0.96, 0.92, a_k))
			# Tiny yellow chick scurrying off when egg breaks
			var cx_c := float(fe.get("chick_x", fp.x))
			var cdir := float(fe.get("chick_dir", 1.0))
			var cy_c := 336.0 - absf(sin(a_k * 14.0)) * 4.0
			draw_circle(Vector2(cx_c, cy_c), 5.5, Color(1.0, 0.88, 0.22, a_k))
			draw_circle(Vector2(cx_c + 4.0 * cdir, cy_c - 4.0), 4.0, Color(1.0, 0.90, 0.26, a_k))
			draw_circle(Vector2(cx_c + 5.5 * cdir, cy_c - 4.5), 1.1, Color(0.08, 0.08, 0.10, a_k))

	if _catch_flash > 0.0:
		draw_circle(_catch_pos, 18.0 * (1.2 - _catch_flash * 0.4), Color(1.0, 0.94, 0.42, _catch_flash * 0.8), false, 2.6)
		draw_string(f, _catch_pos + Vector2(-24.0, -24.0 - (1.0 - _catch_flash) * 16.0), "+%d" % (10 + _level), HORIZONTAL_ALIGNMENT_CENTER, 48.0, 13, Color(1.0, 0.96, 0.35, _catch_flash))

	# 7. Crisp Top Bar (Level +/–, Speed x, Eggs n/50, 3 Egg Lives)
	draw_rect(Rect2(0, 0, CANVAS_SIZE.x, 36), Color(0.06, 0.11, 0.18, 0.86))
	draw_line(Vector2(0, 36), Vector2(CANVAS_SIZE.x, 36), Color(0.45, 0.78, 0.96, 0.55), 1.5)
	draw_ui_btn(self, BTN_LVL_PREV, "◀", true, Color(0.96, 0.80, 0.28))
	draw_ui_btn(self, BTN_LVL_NEXT, "▶", true, Color(0.96, 0.80, 0.28))
	draw_string(f, Vector2(44, 24), ConfigManager.t("mg_we_lvl", "Рівень %d/%d") % [_level, TOTAL_LEVELS], HORIZONTAL_ALIGNMENT_CENTER, 134, 15, Color(0.98, 0.90, 0.42))

	var spd := get_level_speed_mult(_level)
	draw_string(f, Vector2(216, 24), ConfigManager.t("mg_we_spd", "Швидк: %.1fx") % spd, HORIZONTAL_ALIGNMENT_LEFT, 120, 14, Color(0.48, 0.90, 1.0))
	draw_string(f, Vector2(342, 24), ConfigManager.t("mg_we_eggs", "Яйця: %d/%d") % [_eggs_resolved, EGGS_PER_LEVEL], HORIZONTAL_ALIGNMENT_LEFT, 145, 14, Color.WHITE)

	# 3 Lives indicator at top-right (3 whole eggs -> cracked/dim when lost)
	for li in range(MAX_LIVES):
		var ec := Vector2(534.0 + float(li) * 32.0, 18.0)
		if li < _lives:
			_draw_egg_oval(ec, 0.0, 0.78)
		else:
			draw_circle(ec, 8.0, Color(0.35, 0.16, 0.16, 0.70))
			draw_line(ec + Vector2(-5, -5), ec + Vector2(5, 5), Color(0.96, 0.30, 0.28), 2.2)
			draw_line(ec + Vector2(5, -5), ec + Vector2(-5, 5), Color(0.96, 0.30, 0.28), 2.2)

	if _banner_t > 0.0 and not game_over:
		draw_rect(Rect2(140, 88, 360, 34), Color(0.04, 0.08, 0.16, 0.84))
		draw_rect(Rect2(140, 88, 360, 34), _banner_col, false, 1.8)
		draw_string(f, Vector2(144, 111), _banner_msg, HORIZONTAL_ALIGNMENT_CENTER, 352, 14, _banner_col)

	if game_over:
		var msg := (ConfigManager.t("mg_we_over_win", "ПЕРЕМОГА! УСІ %d РІВНІВ! [R] Реванш") % TOTAL_LEVELS) if _won_all else (ConfigManager.t("mg_we_over_lose", "ГРА ЗАКІНЧЕНА (Рів.%d) [R] Заново") % _level)
		draw_game_over_banner(msg)


func draw_wall_preview(ci: CanvasItem, rect: Rect2, anim_t: float) -> void:
	ci.draw_rect(rect, Color(0.38, 0.84, 0.98))
	ci.draw_rect(Rect2(rect.position.x, rect.position.y + rect.size.y * 0.60, rect.size.x, rect.size.y * 0.40), Color(0.14, 0.56, 0.20))
	var cx := rect.position.x + rect.size.x * 0.5
	var bot := rect.position.y + rect.size.y * 0.90
	# 4 slanted perches
	for side_s: float in [-1.0, 1.0]:
		for tier_y: float in [rect.position.y + rect.size.y * 0.32, rect.position.y + rect.size.y * 0.54]:
			var sx := cx + side_s * rect.size.x * 0.42
			var ex := cx + side_s * rect.size.x * 0.22
			ci.draw_line(Vector2(sx, tier_y), Vector2(ex, tier_y + rect.size.y * 0.10), Color(0.56, 0.36, 0.15), 4.0)
			ci.draw_circle(Vector2(sx, tier_y - 6.0), 6.5, Color.WHITE)
	# Cartoon Wolf & Basket + moving egg
	var swing := sin(anim_t * 2.4)
	var wx := cx + swing * rect.size.x * 0.08
	ci.draw_rect(Rect2(wx - 7.0, bot - 28.0, 14.0, 18.0), Color(0.90, 0.24, 0.72))
	ci.draw_circle(Vector2(wx, bot - 34.0), 8.0, Color(0.60, 0.62, 0.66))
	ci.draw_rect(Rect2(wx + (10.0 if swing >= 0.0 else -24.0), bot - 22.0, 14.0, 9.0), Color(0.78, 0.54, 0.22))
	var ex_p := cx - rect.size.x * 0.28 + fmod(anim_t * 18.0, 22.0)
	var ey_p := rect.position.y + rect.size.y * 0.32 + fmod(anim_t * 10.0, 12.0)
	ci.draw_circle(Vector2(ex_p, ey_p), 5.0, Color(0.98, 0.97, 0.92))
