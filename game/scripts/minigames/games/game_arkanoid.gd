extends MinigameBase

const WALL_PAD := 10.0
const TOP_HUD_H := 28.0
const TOTAL_LEVELS := 24
const MAX_BALLS := 10

var _paddle_x: float = 320.0
var _paddle_w: float = 96.0
var _balls: Array[Dictionary] = []
var _bricks: Array[Dictionary] = []
var _drops: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _popups: Array[Dictionary] = []
var _lives: int = 3
var _wide_timer: float = 0.0
var _level: int = 1
var _anim_t: float = 0.0


func get_game_title() -> String:
	return ConfigManager.t("g_arkanoid", "Цеглобій")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_arkanoid", "A/D або ◀/▶ — ракетка | Пробіл — запуск кулі | R — заново | Esc — вийти")


func reset_game() -> void:
	_lives = 3; _level = 1; _paddle_x = 320.0; _paddle_w = 96.0; _wide_timer = 0.0
	_drops.clear(); _sparks.clear(); _popups.clear()
	_build_level()
	_spawn_ball()
	super.reset_game()


func _on_state_restored() -> void:
	_level = maxi(1, _level)
	_paddle_w = clampf(_paddle_w, 80.0, 160.0)
	if _bricks.is_empty():
		_build_level()
	if _balls.is_empty() and not game_over:
		_spawn_ball()


func _breakable_count() -> int:
	var n := 0
	for br in _bricks:
		if int(br.get("hp", 1)) > 0:
			n += 1
	return n


func _build_level() -> void:
	_bricks.clear()
	var cols := [Color(0.95, 0.24, 0.30), Color(0.98, 0.56, 0.16), Color(0.96, 0.84, 0.22), Color(0.24, 0.86, 0.44), Color(0.24, 0.68, 0.98), Color(0.76, 0.36, 0.96)]
	var pat := (_level - 1) % TOTAL_LEVELS
	for r in range(6):
		for c in range(10):
			var keep := false
			var hp := 1 # -1 = indestructible steel bumper (never seals any breakable brick!)
			match pat:
				0: # Classic Wall
					keep = r < 5
					hp = 2 if (r == 0 and (c % 2 == 0)) else 1
				1: # Pyramid
					keep = absf(float(c) - 4.5) <= float(r) + 0.8
					hp = 2 if r == 5 else 1
				2: # Vault Frame
					keep = (r == 0 or r == 5 or c == 0 or c == 9 or ((r == 2 or r == 3) and c >= 3 and c <= 6))
					hp = 2 if (r == 5 and (c >= 2 and c <= 7)) else 1
				3: # Checker Matrix
					keep = ((r + c) % 2 == 0) or (r == 1 and c >= 2 and c <= 7)
					hp = 2 if r == 0 else 1
				4: # Diamond
					keep = absf(float(c) - 4.5) + absf(float(r) - 2.5) * 1.4 <= 4.8
					hp = 2 if (r == 2 and c in [4, 5]) else 1
				5: # Twin Towers
					keep = (c <= 2 or c >= 7 or (r == 2 and c >= 3 and c <= 6))
					hp = 2 if r == 5 else 1
				6: # Heart
					keep = (r == 0 and c in [1,2,3,6,7,8]) or (r == 1 and c in [0,1,2,3,4,5,6,7,8,9]) or (r == 2 and c >= 1 and c <= 8) or (r == 3 and c >= 2 and c <= 7) or (r == 4 and c >= 3 and c <= 6) or (r == 5 and c in [4, 5])
					hp = 2 if r == 2 else 1
				7: # Cosmic Shuttle
					keep = (c in [4, 5]) or (r >= 2 and c in [2, 3, 6, 7]) or (r >= 4 and c in [0, 1, 8, 9])
					hp = 2 if (r == 3 or c in [4, 5]) else 1
				8: # Sine Wave
					keep = absf(float(r) - (2.5 + sin(float(c) * 0.85) * 2.0)) <= 1.35
					hp = 3 if (c % 4 == 0 and r >= 2) else 1
				9: # Armored Stripes
					keep = (r % 2 == 0) or (c % 3 == 1)
					hp = 2 if r == 4 else (3 if r == 0 and c in [4, 5] else 1)
				10: # Crown
					keep = (r >= 4) or (c in [0, 4, 5, 9]) or (r == 2 and c in [1, 2, 7, 8])
					hp = 2 if r == 5 else 1
				11: # Concentric Rings
					keep = (r in [0, 5] or c in [0, 9] or (r in [2, 3] and c in [4, 5]))
					hp = 3 if (r in [2, 3] and c in [4, 5]) else 1
				12: # Crosshair
					keep = (r in [2, 3] or c in [4, 5] or ((r == 0 or r == 5) and (c <= 1 or c >= 8)))
					hp = 2 if (r in [2, 3] and c in [4, 5]) else 1
				13: # Citadel
					keep = true
					hp = 3 if r == 5 and c in [3, 4, 5, 6] else (2 if r % 2 == 0 else 1)
				14: # Hourglass (with open center flanks & two steel side posts)
					keep = (r in [0, 5]) or (r in [1, 4] and c >= 1 and c <= 8) or (r in [2, 3] and c in [3, 4, 5, 6]) or (r == 3 and c in [0, 9])
					hp = -1 if (r == 3 and c in [0, 9]) else (2 if r in [0, 5] else 1)
				15: # Invader Mothership (open side alleys, steel wingtips)
					keep = (r == 0 and c in [2, 7]) or (r == 1 and c in [3, 4, 5, 6]) or (r == 2 and c >= 2 and c <= 7) or (r == 3 and c in [1, 2, 4, 5, 7, 8]) or (r == 4 and c >= 1 and c <= 8) or (r == 5 and c in [1, 3, 6, 8])
					hp = -1 if (r == 4 and c in [1, 8]) else (3 if r == 2 and c in [4, 5] else (2 if r == 4 else 1))
				16: # Double Helix (staggered diagonal waves)
					keep = ((c + r) % 4 == 0) or ((c - r + 8) % 4 == 0) or (r in [2, 3] and c in [4, 5])
					hp = 3 if (r in [2, 3] and c in [4, 5]) else (2 if r == 5 else 1)
				17: # Twin Gates (two steel gate piers with wide open center & side channels)
					keep = (r <= 4 and c != 4 and c != 5) or (r == 5 and c in [2, 3, 6, 7]) or (r == 0 and c in [4, 5])
					hp = -1 if (r == 5 and c in [2, 7]) else (2 if r in [0, 4] else 1)
				18: # Starburst
					keep = (r in [2, 3] and c in [3, 4, 5, 6]) or (r in [0, 5] and c in [0, 4, 5, 9]) or (r in [1, 4] and c in [1, 2, 7, 8]) or (r in [2, 3] and c in [0, 1, 8, 9])
					hp = 3 if (r in [2, 3] and c in [4, 5]) else (2 if r in [1, 4] else 1)
				19: # Quantum Core (open corridors around armored reactor, steel deflectors at corners)
					keep = (r in [0, 5] and c >= 1 and c <= 8) or (r in [1, 4] and c in [0, 2, 3, 4, 5, 6, 7, 9]) or (r in [2, 3] and c in [0, 3, 4, 5, 6, 9])
					hp = -1 if (r == 4 and c in [0, 9]) else (3 if (r in [2, 3] and c in [4, 5]) else (2 if r == 5 else 1))
				20: # Spiral Vortex
					keep = (r == 0 and c >= 1) or (c == 9 and r <= 4) or (r == 5 and c <= 8 and c >= 1) or (c == 1 and r >= 2 and r <= 4) or (r == 2 and c >= 2 and c <= 7) or (r == 3 and c in [5, 6, 7])
					hp = 3 if (r == 2 and c == 4) else (2 if r in [0, 5] else 1)
				21: # Twin Chalice
					keep = (r == 0 and c in [1, 2, 3, 6, 7, 8]) or (r == 1 and c in [1, 3, 6, 8]) or (r in [2, 3] and c in [2, 7]) or (r == 4 and c in [1, 2, 3, 6, 7, 8]) or (r == 5 and c >= 1 and c <= 8)
					hp = 2 if r in [0, 5] else 1
				22: # Dragon Wing
					keep = (r + c <= 4) or (r + (9 - c) <= 4) or (r >= 3 and c in [2, 3, 6, 7]) or (r == 5 and c in [4, 5])
					hp = -1 if (r == 5 and c in [3, 6]) else (3 if r == 5 and c in [4, 5] else (2 if r == 4 else 1))
				_: # Prism Matrix
					keep = ((r + c) % 2 == 0) or (r == 2 and c in [3, 6]) or (r == 3 and c in [3, 6])
					hp = 3 if (r in [2, 3] and c in [3, 6]) else (2 if r in [0, 5] else 1)
			if not keep:
				continue
			var col: Color
			if hp < 0:
				col = Color(0.56, 0.62, 0.72)
			elif hp >= 3:
				col = Color(0.96, 0.80, 0.24)
			elif hp == 2:
				col = Color(0.76, 0.84, 0.94)
			else:
				col = cols[(r + pat) % cols.size()]
			_bricks.append({
				"rect": Rect2(44 + c * 56, 46 + r * 22, 50, 16),
				"color": col,
				"hp": hp,
				"max_hp": hp,
				"flash": 0.0
			})


func _spawn_ball() -> void:
	var spd_mult := clampf(1.0 + float(_level - 1) * 0.025, 1.0, 1.45)
	_balls = [{"pos": Vector2(_paddle_x, 350), "vel": Vector2(175.0, -268.0) * spd_mult, "stuck": true, "trail": [], "flat_bounces": 0}]


func _enforce_min_vy(v: Vector2, flat_bounces: int) -> Vector2:
	var spd := maxf(v.length(), 295.0)
	var min_vy := spd * (0.32 if flat_bounces >= 4 else 0.24)
	if absf(v.y) < min_vy:
		var sy := -1.0 if v.y < 0.0 else 1.0
		if absf(v.y) < 1.0:
			sy = 1.0
		var sx := -1.0 if v.x < 0.0 else 1.0
		var nx := sqrt(maxf(0.05, 1.0 - (min_vy / spd) * (min_vy / spd)))
		v = Vector2(sx * nx * spd, sy * min_vy)
	return v


func _emit_sparks(pos: Vector2, col: Color, count: int = 8) -> void:
	for _i in range(count):
		var a := randf() * TAU
		var spd := randf_range(45.0, 165.0)
		_sparks.append({"pos": pos, "vel": Vector2(cos(a), sin(a)) * spd, "col": col, "t": 0.40})


func _add_popup(pos: Vector2, txt: String, col: Color) -> void:
	_popups.append({"pos": pos, "txt": txt, "col": col, "t": 0.65})


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEDOWN:
		if game_over: _lives = 3; game_over = false
		_level = 1 if _level >= TOTAL_LEVELS else _level + 1
		_drops.clear(); _build_level(); _spawn_ball(); queue_redraw(); return
	elif phys_key == KEY_PAGEUP:
		if game_over: _lives = 3; game_over = false
		_level = TOTAL_LEVELS if _level <= 1 else _level - 1
		_drops.clear(); _build_level(); _spawn_ball(); queue_redraw(); return
	if game_over:
		return
	if is_action_key(phys_key):
		_launch_stuck_balls()


func on_mouse_click(_pos: Vector2) -> void:
	if not game_over:
		_launch_stuck_balls()


func _launch_stuck_balls() -> void:
	var launched := false
	for b in _balls:
		if bool(b["stuck"]):
			b["stuck"] = false
			launched = true
	if launched:
		AudioSfx.play_ui_click()


func step_game(delta: float) -> void:
	delta = minf(delta, 0.05)
	_anim_t += delta
	for i in range(_sparks.size() - 1, -1, -1):
		_sparks[i]["t"] = float(_sparks[i]["t"]) - delta
		_sparks[i]["pos"] = (_sparks[i]["pos"] as Vector2) + (_sparks[i]["vel"] as Vector2) * delta
		_sparks[i]["vel"] = (_sparks[i]["vel"] as Vector2) * pow(0.35, delta)
		if float(_sparks[i]["t"]) <= 0.0:
			_sparks.remove_at(i)
	for i in range(_popups.size() - 1, -1, -1):
		_popups[i]["t"] = float(_popups[i]["t"]) - delta
		_popups[i]["pos"] = (_popups[i]["pos"] as Vector2) + Vector2(0.0, -32.0 * delta)
		if float(_popups[i]["t"]) <= 0.0:
			_popups.remove_at(i)
	for br in _bricks:
		if float(br.get("flash", 0.0)) > 0.0:
			br["flash"] = maxf(0.0, float(br["flash"]) - delta)

	if game_over:
		queue_redraw()
		return
	if _wide_timer > 0.0:
		_wide_timer -= delta
		if _wide_timer <= 0.0:
			_paddle_w = 96.0

	var mv := 0.0
	if is_left_held(): mv -= 1.0
	if is_right_held(): mv += 1.0
	_paddle_x = clampf(_paddle_x + mv * 430.0 * delta, _paddle_w * 0.5 + WALL_PAD, CANVAS_SIZE.x - _paddle_w * 0.5 - WALL_PAD)
	var paddle_rect := Rect2(_paddle_x - _paddle_w * 0.5, 360, _paddle_w, 13)
	var r_ball := 6.5
	var top_wall := TOP_HUD_H + 4.0

	for bi in range(_balls.size() - 1, -1, -1):
		var b: Dictionary = _balls[bi]
		if bool(b["stuck"]):
			b["pos"] = Vector2(_paddle_x, paddle_rect.position.y - r_ball - 1.0)
			continue

		var trail: Array = b["trail"]
		trail.push_front(b["pos"])
		if trail.size() > 9:
			trail.pop_back()

		var p: Vector2 = b["pos"]
		var v: Vector2 = b["vel"]
		var flat_bounces: int = int(b.get("flat_bounces", 0))
		var steps := clampi(int(ceilf((v.length() * delta) / 4.5)), 2, 8)
		var sub_dt := delta / float(steps)

		for _sub in range(steps):
			p += v * sub_dt
			if p.x < WALL_PAD + r_ball:
				p.x = WALL_PAD + r_ball; v.x = absf(v.x); flat_bounces += 1
				v = _enforce_min_vy(v, flat_bounces); AudioSfx.play_ricochet()
			elif p.x > CANVAS_SIZE.x - WALL_PAD - r_ball:
				p.x = CANVAS_SIZE.x - WALL_PAD - r_ball; v.x = -absf(v.x); flat_bounces += 1
				v = _enforce_min_vy(v, flat_bounces); AudioSfx.play_ricochet()
			if p.y < top_wall + r_ball:
				p.y = top_wall + r_ball; v.y = absf(v.y); flat_bounces += 1
				v = _enforce_min_vy(v, flat_bounces); AudioSfx.play_ricochet()

			if v.y > 0.0 and p.y + r_ball >= paddle_rect.position.y and p.y - r_ball <= paddle_rect.end.y and p.x >= paddle_rect.position.x - r_ball and p.x <= paddle_rect.end.x + r_ball:
				var hit_off := clampf((p.x - _paddle_x) / (_paddle_w * 0.5), -0.92, 0.92)
				var spd := clampf(v.length() * 1.014, 305.0, 520.0)
				v = Vector2(sin(hit_off * 1.05), -cos(hit_off * 1.05)).normalized() * spd
				p.y = paddle_rect.position.y - r_ball - 1.0
				flat_bounces = 0
				_emit_sparks(Vector2(p.x, paddle_rect.position.y), Color(0.42, 0.88, 1.0), 4)
				AudioSfx.play_paddle_hit(hit_off)

			for k in range(_bricks.size() - 1, -1, -1):
				var br: Rect2 = _bricks[k]["rect"]
				var closest := Vector2(clampf(p.x, br.position.x, br.end.x), clampf(p.y, br.position.y, br.end.y))
				var diff := p - closest
				if diff.length_squared() <= r_ball * r_ball:
					if absf(diff.x) > absf(diff.y):
						if p.x > br.get_center().x:
							p.x = br.end.x + r_ball + 0.5
							v.x = absf(v.x)
						else:
							p.x = br.position.x - r_ball - 0.5
							v.x = -absf(v.x)
					else:
						if p.y > br.get_center().y:
							p.y = br.end.y + r_ball + 0.5
							v.y = absf(v.y)
						else:
							p.y = br.position.y - r_ball - 0.5
							v.y = -absf(v.y)
					var cur_hp := int(_bricks[k]["hp"])
					if cur_hp < 0:
						# Indestructible steel bumper
						_bricks[k]["flash"] = 0.14
						flat_bounces += 1
						v = _enforce_min_vy(v, flat_bounces)
						_emit_sparks(closest, Color(0.86, 0.92, 1.0), 4)
						AudioSfx.play_ricochet()
					else:
						flat_bounces = 0
						v = _enforce_min_vy(v, 0)
						cur_hp -= 1
						_bricks[k]["hp"] = cur_hp
						if cur_hp <= 0:
							_emit_sparks(br.get_center(), _bricks[k]["color"], 9)
							if randf() < 0.22:
								var rk := randf()
								_drops.append({"pos": br.get_center(), "kind": "life" if rk < 0.15 else ("wide" if rk < 0.58 else "multi")})
							_bricks.remove_at(k)
							add_score(30)
							_add_popup(br.get_center(), "+30", Color(1.0, 0.94, 0.45))
							AudioSfx.play_brick_break()
						else:
							_bricks[k]["color"] = (_bricks[k]["color"] as Color).darkened(0.22)
							_bricks[k]["flash"] = 0.15
							AudioSfx.play_ricochet()
					break

		b["pos"] = p; b["vel"] = v; b["flat_bounces"] = flat_bounces
		if p.y > CANVAS_SIZE.y + 14:
			_balls.remove_at(bi)

	for di in range(_drops.size() - 1, -1, -1):
		var d: Dictionary = _drops[di]
		var dp: Vector2 = d["pos"] + Vector2(0, 132.0 * delta)
		d["pos"] = dp
		if paddle_rect.grow(8.0).has_point(dp):
			var knd := str(d["kind"])
			if knd == "wide":
				_paddle_w = 148.0; _wide_timer = 11.0
				_add_popup(dp, "WIDE", Color(1.0, 0.88, 0.30))
			elif knd == "life":
				_lives += 1
				_add_popup(dp, "+1 ♥", Color(1.0, 0.38, 0.48))
			elif not _balls.is_empty() and _balls.size() < MAX_BALLS:
				var ref_b: Dictionary = _balls[0]
				var base_v := (ref_b["vel"] as Vector2)
				if bool(ref_b["stuck"]):
					ref_b["stuck"] = false
				var rot_v := _enforce_min_vy(base_v.rotated(0.42 if base_v.x <= 0.0 else -0.42), 0)
				if rot_v.y > 0.0 and (ref_b["pos"] as Vector2).y > 300.0:
					rot_v.y = -absf(rot_v.y)
				_balls.append({"pos": ref_b["pos"], "vel": rot_v, "stuck": false, "trail": [], "flat_bounces": 0})
				_add_popup(dp, "MULTI", Color(0.36, 0.96, 1.0))
			add_score(50)
			AudioSfx.play_powerup()
			_drops.remove_at(di)
		elif dp.y > CANVAS_SIZE.y + 12:
			_drops.remove_at(di)

	if _balls.is_empty():
		_lives -= 1
		_paddle_w = 96.0
		_wide_timer = 0.0
		AudioSfx.play_hit()
		if _lives <= 0:
			game_over = true
			status_changed.emit(ConfigManager.t("mg_ark_over", "Кінець гри!"))
		else:
			_spawn_ball()

	if _breakable_count() == 0:
		_level += 1
		add_score(250)
		_drops.clear()
		AudioSfx.play_fanfare()
		_build_level()
		_spawn_ball()

	if not game_over:
		status_changed.emit(ConfigManager.t("mg_ark_hud", "Рівень %d  |  Життів: %d") % [_level, _lives])
	queue_redraw()


func _draw() -> void:
	var theme_hue := fmod(float((_level - 1) % TOTAL_LEVELS) * 0.075, 1.0)
	var bg_top := Color.from_hsv(fmod(0.62 + theme_hue * 0.35, 1.0), 0.62, 0.11)
	var bg_bot := Color.from_hsv(fmod(0.68 + theme_hue * 0.35, 1.0), 0.55, 0.04)
	MinigameBase.draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), bg_top, bg_bot)

	# Starfield & synthwave cyber grid backdrop
	for si in range(28):
		var sx := float((si * 97 + 23) % 616) + 12.0
		var sy := TOP_HUD_H + 8.0 + float((si * 61 + 17) % 350)
		var tw := 0.25 + 0.35 * sin(_anim_t * 2.6 + float(si))
		draw_circle(Vector2(sx, sy), 1.1, Color(0.82, 0.92, 1.0, tw))

	var grid_col := Color.from_hsv(fmod(0.57 + theme_hue * 0.35, 1.0), 0.65, 0.72, 0.18)
	var g_shift := fmod(_anim_t * 14.0, 32.0)
	for gx in range(10, 630, 32):
		draw_line(Vector2(gx, TOP_HUD_H + 4.0), Vector2(gx, 396.0), grid_col, 1.0)
	for gy in range(int(TOP_HUD_H) + 8, 396, 32):
		var yy := float(gy) + g_shift * 0.5
		if yy < 396.0:
			draw_line(Vector2(10.0, yy), Vector2(630.0, yy), grid_col * Color(1, 1, 1, 0.75), 1.0)

	# Glowing arena border rails
	var border_r := Rect2(WALL_PAD, TOP_HUD_H + 4.0, CANVAS_SIZE.x - WALL_PAD * 2.0, CANVAS_SIZE.y - TOP_HUD_H - 6.0)
	draw_rect(border_r.grow(1.5), Color(0.24, 0.62, 1.0, 0.20), false, 4.0)
	draw_rect(border_r, Color(0.36, 0.72, 1.0, 0.90), false, 2.2)

	# Top HUD bar
	var f := ConfigManager.get_ui_font()
	MinigameBase.draw_hud_bar(self, Rect2(0, 0, CANVAS_SIZE.x, TOP_HUD_H), Color(0.06, 0.10, 0.18, 0.95), Color(0.03, 0.05, 0.11, 0.98), Color(0.34, 0.74, 1.0, 0.75))
	MinigameBase.draw_shadow_string(self, f, Vector2(12, 19), "STAGE %d / %d" % [_level, TOTAL_LEVELS], HORIZONTAL_ALIGNMENT_LEFT, 160, 12, Color(0.76, 0.92, 1.0))
	MinigameBase.draw_shadow_string(self, f, Vector2(210, 19), "♥ %d" % _lives, HORIZONTAL_ALIGNMENT_CENTER, 220, 12, Color(1.0, 0.42, 0.48))
	MinigameBase.draw_shadow_string(self, f, Vector2(468, 19), "%06d" % score, HORIZONTAL_ALIGNMENT_RIGHT, 160, 12, Color(1.0, 0.94, 0.72))

	# Bricks with 3D bevel, steel rivets, damage cracks & hit flash
	for br in _bricks:
		var r: Rect2 = br["rect"]
		var hp := int(br["hp"])
		var max_hp := int(br["max_hp"])
		var col: Color = br["color"]
		if float(br.get("flash", 0.0)) > 0.0:
			col = col.lightened(0.45)
		draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.36))
		MinigameBase.draw_bevel_rect(self, r, col, col.darkened(0.55), 0.30 if hp < 0 else 0.25)
		if hp < 0:
			# Metallic indestructible bumper rivets
			for rv: Vector2 in [r.position + Vector2(5, 5), Vector2(r.end.x - 5, r.position.y + 5), Vector2(r.position.x + 5, r.end.y - 5), r.end - Vector2(5, 5)]:
				draw_circle(rv, 1.6, Color(0.24, 0.28, 0.36))
				draw_circle(rv + Vector2(-0.5, -0.5), 0.7, Color(0.92, 0.96, 1.0))
		elif max_hp > 1:
			draw_rect(r.grow(-2.5), Color(0.98, 0.98, 1.0, 0.50), false, 1.0)
			if hp < max_hp:
				# Damage crack lines
				var c0 := r.get_center()
				draw_line(c0 + Vector2(-10, -5), c0 + Vector2(-1, 1), Color(0.08, 0.08, 0.14, 0.75), 1.4)
				draw_line(c0 + Vector2(-1, 1), c0 + Vector2(9, -3), Color(0.08, 0.08, 0.14, 0.75), 1.4)
				draw_line(c0 + Vector2(-1, 1), c0 + Vector2(3, 6), Color(0.08, 0.08, 0.14, 0.75), 1.2)

	# Glowing beveled power-up capsules
	for d in _drops:
		var dp: Vector2 = d["pos"]
		var knd := str(d["kind"])
		var dcol := Color(0.98, 0.82, 0.20) if knd == "wide" else (Color(0.96, 0.26, 0.36) if knd == "life" else Color(0.22, 0.92, 0.98))
		var dr := Rect2(dp - Vector2(14, 8), Vector2(28, 16))
		draw_rect(dr.grow(2.5), dcol * Color(1, 1, 1, 0.24))
		MinigameBase.draw_bevel_rect(self, dr, dcol, Color(1.0, 1.0, 1.0, 0.85), 0.30)
		MinigameBase.draw_shadow_string(self, f, dp + Vector2(-10, 4.5), "L" if knd == "life" else ("W" if knd == "wide" else "M"), HORIZONTAL_ALIGNMENT_CENTER, 20, 11, Color(0.06, 0.08, 0.12), Color(1, 1, 1, 0.35))

	for sp in _sparks:
		var sa := clampf(float(sp["t"]) / 0.40, 0.0, 1.0)
		var sc: Color = sp["col"]
		draw_circle(sp["pos"], 2.8 * sa + 0.8, Color(sc.r, sc.g, sc.b, sa))

	# Sleek sci-fi beveled paddle with energy aura
	var pr := Rect2(_paddle_x - _paddle_w * 0.5, 360, _paddle_w, 13)
	var aura_col := Color(1.0, 0.84, 0.24, 0.32) if _wide_timer > 0.0 else Color(0.24, 0.76, 1.0, 0.26)
	draw_rect(pr.grow(3.0), aura_col)
	MinigameBase.draw_bevel_rect(self, pr, Color(0.80, 0.86, 0.96), Color(0.18, 0.30, 0.48), 0.32)
	MinigameBase.draw_bevel_rect(self, Rect2(pr.position.x, pr.position.y, 13, 13), Color(0.95, 0.30, 0.24), Color(0.45, 0.10, 0.08), 0.28)
	MinigameBase.draw_bevel_rect(self, Rect2(pr.end.x - 13, pr.position.y, 13, 13), Color(0.95, 0.30, 0.24), Color(0.45, 0.10, 0.08), 0.28)
	if _wide_timer > 0.0:
		var bar_w := clampf(_wide_timer / 11.0, 0.0, 1.0) * (_paddle_w - 30.0)
		draw_rect(Rect2(pr.position.x + 15, pr.end.y - 3.5, bar_w, 2.2), Color(1.0, 0.90, 0.28))

	# Glossy plasma energy balls & trails
	for b in _balls:
		var trail: Array = b["trail"]
		for ti in range(trail.size()):
			var a := 0.46 - float(ti) * 0.048
			draw_circle(trail[ti], maxf(1.8, 6.2 - ti * 0.62), Color(0.38, 0.88, 1.0, maxf(0.04, a)))
		var bp: Vector2 = b["pos"]
		draw_circle(bp, 9.5, Color(0.36, 0.88, 1.0, 0.24))
		MinigameBase.draw_gloss_orb(self, bp, 6.5, Color(0.86, 0.96, 1.0), Vector2(1.5, 2.0))

	for pop in _popups:
		var pa := clampf(float(pop["t"]) / 0.65, 0.0, 1.0)
		var pc: Color = pop["col"]
		MinigameBase.draw_shadow_string(self, f, pop["pos"] - Vector2(18, 0), str(pop["txt"]), HORIZONTAL_ALIGNMENT_CENTER, 36, 11, Color(pc.r, pc.g, pc.b, pa))

	MinigameBase.draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.24)
	draw_game_over_banner()
