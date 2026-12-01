extends MinigameBase

const TOTAL_WAVES := 12

var _wave: int = 1
var _lives: int = 3
var _px: float = 320.0
var _py: float = 200.0
var _vx: float = 0.0
var _vy: float = 0.0
var _angle: float = -PI * 0.5
var _invuln_t: float = 0.0
var _fire_cd: float = 0.0
var _spread_t: float = 0.0
var _rapid_t: float = 0.0
var _shield_t: float = 0.0
var _thrusting: bool = false
var _asteroids: Array = []
var _bullets: Array = []
var _enemy_bullets: Array = []
var _ufo: Dictionary = {}
var _ufo_spawn_t: float = 12.0
var _pickups: Array = []
var _sparks: Array = []
var _stars: Array = []


func get_game_title() -> String:
	return ConfigManager.t("g_asteroids", "Астероїди")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_as_hint", "A/D — поворот | W — тяга | Пробіл — вогонь | Shift — гіперстрибок | PgUp/PgDn — хвиля")


func _ready() -> void:
	for i in range(42):
		_stars.append(Vector2(fmod(float(i) * 97.0 + 31.0, CANVAS_SIZE.x), fmod(float(i) * 61.0 + 19.0, CANVAS_SIZE.y)))
	super._ready()


func reset_game() -> void:
	_wave = clampi(_wave, 1, TOTAL_WAVES)
	_lives = 3
	_load_wave(_wave)
	super.reset_game()


func _load_wave(w: int) -> void:
	_wave = clampi(w, 1, TOTAL_WAVES)
	_px = 320.0; _py = 200.0; _vx = 0.0; _vy = 0.0; _angle = -PI * 0.5
	_invuln_t = 2.0; _fire_cd = 0.0
	_asteroids.clear(); _bullets.clear(); _enemy_bullets.clear(); _ufo.clear(); _pickups.clear()
	_ufo_spawn_t = maxf(6.0, 16.0 - float(_wave) * 0.8)
	var cnt := mini(3 + _wave, 11)
	for i in range(cnt):
		var a := float(i) * TAU / float(cnt) + randf_range(-0.2, 0.2)
		var dist := randf_range(135.0, 240.0)
		var pos := Vector2(fposmod(_px + cos(a) * dist, CANVAS_SIZE.x), fposmod(_py + sin(a) * dist * 0.72, CANVAS_SIZE.y))
		_spawn_asteroid(pos, 2, 55.0 + float(_wave) * 8.0)
	status_changed.emit(ConfigManager.t("mg_as_wave_start", "Хвиля %d/%d — Знищ усі астероїди!") % [_wave, TOTAL_WAVES])
	queue_redraw()


func _spawn_asteroid(pos: Vector2, tier: int, spd: float) -> void:
	var rad := 26.0 if tier == 2 else (15.0 if tier == 1 else 8.5)
	var vel := Vector2.from_angle(randf() * TAU) * randf_range(spd * 0.75, spd * 1.25)
	var verts: Array = []
	for i in range(9):
		var ang := float(i) * TAU / 9.0
		verts.append(Vector2.from_angle(ang) * rad * randf_range(0.76, 1.15))
	_asteroids.append({"p": pos, "v": vel, "r": rad, "tier": tier, "rot": randf() * TAU, "spin": randf_range(-1.8, 1.8), "verts": verts})


func _boom(pos: Vector2, col: Color, cnt: int = 8) -> void:
	for _i in range(cnt):
		_sparks.append({"p": pos, "v": Vector2.from_angle(randf() * TAU) * randf_range(40, 160), "t": 0.45, "col": col})


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEUP: _load_wave(TOTAL_WAVES if _wave <= 1 else _wave - 1); return
	if phys_key == KEY_PAGEDOWN: _load_wave(1 if _wave >= TOTAL_WAVES else _wave + 1); return
	if game_over:
		return
	if phys_key == KEY_SHIFT:
		# Classic Asteroids Hyperspace escape
		_px = randf_range(60.0, CANVAS_SIZE.x - 60.0)
		_py = randf_range(60.0, CANVAS_SIZE.y - 60.0)
		_vx = 0.0; _vy = 0.0; _invuln_t = 0.65
		AudioSfx.play_switch()


func step_game(delta: float) -> void:
	if game_over:
		queue_redraw(); return

	if _invuln_t > 0.0: _invuln_t = maxf(0.0, _invuln_t - delta)
	if _fire_cd > 0.0: _fire_cd = maxf(0.0, _fire_cd - delta)
	if _spread_t > 0.0: _spread_t = maxf(0.0, _spread_t - delta)
	if _rapid_t > 0.0: _rapid_t = maxf(0.0, _rapid_t - delta)
	if _shield_t > 0.0: _shield_t = maxf(0.0, _shield_t - delta)

	if is_left_held(): _angle -= 4.2 * delta
	if is_right_held(): _angle += 4.2 * delta
	_thrusting = is_up_held()
	if _thrusting:
		_vx += cos(_angle) * 280.0 * delta
		_vy += sin(_angle) * 280.0 * delta
	_vx *= pow(0.65, delta)
	_vy *= pow(0.65, delta)
	var v_vec := Vector2(_vx, _vy)
	if v_vec.length() > 260.0:
		v_vec = v_vec.normalized() * 260.0
		_vx = v_vec.x; _vy = v_vec.y

	_px = fposmod(_px + _vx * delta, CANVAS_SIZE.x)
	_py = fposmod(_py + _vy * delta, CANVAS_SIZE.y)

	if is_action_held() and _fire_cd <= 0.0:
		_fire_cd = 0.11 if _rapid_t > 0.0 else 0.20
		var dirs := [_angle - 0.16, _angle, _angle + 0.16] if _spread_t > 0.0 else [_angle]
		for da: float in dirs:
			_bullets.append({"p": Vector2(_px, _py) + Vector2.from_angle(da) * 14.0, "v": Vector2.from_angle(da) * 440.0 + Vector2(_vx, _vy) * 0.2, "t": 1.15})
		AudioSfx.play_laser()

	# Move player bullets & wrap
	for i in range(_bullets.size() - 1, -1, -1):
		_bullets[i]["t"] = float(_bullets[i]["t"]) - delta
		var bp: Vector2 = (_bullets[i]["p"] as Vector2) + (_bullets[i]["v"] as Vector2) * delta
		bp.x = fposmod(bp.x, CANVAS_SIZE.x); bp.y = fposmod(bp.y, CANVAS_SIZE.y)
		_bullets[i]["p"] = bp
		if float(_bullets[i]["t"]) <= 0.0:
			_bullets.remove_at(i)

	# UFO spawns on Wave 2+
	if _ufo.is_empty() and _wave >= 2:
		_ufo_spawn_t -= delta
		if _ufo_spawn_t <= 0.0:
			var from_l := randf() < 0.5
			_ufo = {"p": Vector2(10.0 if from_l else CANVAS_SIZE.x - 10.0, randf_range(50.0, 350.0)), "vx": 95.0 if from_l else -95.0, "shoot": 1.3}
	elif not _ufo.is_empty():
		var up: Vector2 = _ufo["p"]
		up.x += float(_ufo["vx"]) * delta
		up.y += sin(up.x * 0.04) * 55.0 * delta
		_ufo["p"] = up
		_ufo["shoot"] = float(_ufo["shoot"]) - delta
		if float(_ufo["shoot"]) <= 0.0:
			_ufo["shoot"] = maxf(0.85, 1.9 - float(_wave) * 0.08)
			var udir := (Vector2(_px, _py) - up).normalized()
			_enemy_bullets.append({"p": up, "v": udir * 230.0, "t": 2.2})
			AudioSfx.play_enemy_pew()
		if up.x < -25.0 or up.x > CANVAS_SIZE.x + 25.0:
			_ufo.clear()
			_ufo_spawn_t = randf_range(8.0, 14.0)

	for i in range(_enemy_bullets.size() - 1, -1, -1):
		_enemy_bullets[i]["t"] = float(_enemy_bullets[i]["t"]) - delta
		_enemy_bullets[i]["p"] = (_enemy_bullets[i]["p"] as Vector2) + (_enemy_bullets[i]["v"] as Vector2) * delta
		if float(_enemy_bullets[i]["t"]) <= 0.0:
			_enemy_bullets.remove_at(i)

	# Bullet vs Asteroids & UFO
	for bi in range(_bullets.size() - 1, -1, -1):
		var bp: Vector2 = _bullets[bi]["p"]
		var hit_done := false
		if not _ufo.is_empty() and bp.distance_to(_ufo["p"]) < 18.0:
			add_score(200)
			_boom(_ufo["p"], Color(0.98, 0.36, 0.88), 12)
			_pickups.append({"p": _ufo["p"], "kind": randi() % 3, "t": 9.0})
			_ufo.clear(); _ufo_spawn_t = 12.0; hit_done = true; AudioSfx.play_explosion()
		if not hit_done:
			for ai in range(_asteroids.size() - 1, -1, -1):
				var ast: Dictionary = _asteroids[ai]
				if bp.distance_to(ast["p"]) < float(ast["r"]) + 4.0:
					var tier := int(ast["tier"])
					add_score(25 * (3 - tier) + 25)
					_boom(ast["p"], Color(0.85, 0.72, 0.45), 7)
					AudioSfx.play_brick_break()
					if tier > 0:
						for _k in range(2):
							_spawn_asteroid(ast["p"], tier - 1, 75.0 + float(_wave) * 7.0)
					elif randf() < 0.14:
						_pickups.append({"p": ast["p"], "kind": randi() % 3, "t": 8.0})
					_asteroids.remove_at(ai)
					hit_done = true
					break
		if hit_done:
			_bullets.remove_at(bi)

	# Move Asteroids + player crash check
	var ship_p := Vector2(_px, _py)
	var crashed := false
	for ast: Dictionary in _asteroids:
		var ap: Vector2 = (ast["p"] as Vector2) + (ast["v"] as Vector2) * delta
		ap.x = fposmod(ap.x, CANVAS_SIZE.x); ap.y = fposmod(ap.y, CANVAS_SIZE.y)
		ast["p"] = ap
		ast["rot"] = float(ast["rot"]) + float(ast["spin"]) * delta
		if _invuln_t <= 0.0 and _shield_t <= 0.0 and ap.distance_to(ship_p) < float(ast["r"]) + 10.0:
			crashed = true

	if not crashed and _invuln_t <= 0.0 and _shield_t <= 0.0:
		for eb in _enemy_bullets:
			if (eb["p"] as Vector2).distance_to(ship_p) < 12.0:
				crashed = true; break
		if not _ufo.is_empty() and (_ufo["p"] as Vector2).distance_to(ship_p) < 22.0:
			crashed = true

	if crashed:
		_lives -= 1
		_boom(ship_p, Color(1.0, 0.42, 0.18), 14)
		AudioSfx.play_explosion()
		if _lives <= 0:
			game_over = true
			status_changed.emit(ConfigManager.t("mg_as_lose", "ЗНИЩЕНО на хвилі %d! [R] — нова гра") % _wave)
		else:
			_px = 320.0; _py = 200.0; _vx = 0.0; _vy = 0.0; _invuln_t = 2.4
			status_changed.emit(ConfigManager.t("mg_as_hit", "Корабель пошкоджено! Життів: %d") % _lives)

	for pi in range(_pickups.size() - 1, -1, -1):
		_pickups[pi]["t"] = float(_pickups[pi]["t"]) - delta
		if (_pickups[pi]["p"] as Vector2).distance_to(ship_p) < 20.0:
			var k := int(_pickups[pi]["kind"])
			if k == 0: _shield_t = 8.0
			elif k == 1: _spread_t = 9.0
			else: _rapid_t = 9.0
			AudioSfx.play_powerup()
			_pickups.remove_at(pi)
		elif float(_pickups[pi]["t"]) <= 0.0:
			_pickups.remove_at(pi)

	for si in range(_sparks.size() - 1, -1, -1):
		_sparks[si]["t"] = float(_sparks[si]["t"]) - delta
		_sparks[si]["p"] = (_sparks[si]["p"] as Vector2) + (_sparks[si]["v"] as Vector2) * delta
		if float(_sparks[si]["t"]) <= 0.0: _sparks.remove_at(si)

	if _asteroids.is_empty() and _ufo.is_empty() and not game_over:
		add_score(150 * _wave)
		AudioSfx.play_fanfare()
		_load_wave(1 if _wave >= TOTAL_WAVES else _wave + 1)

	queue_redraw()


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	draw_rect(Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.02, 0.03, 0.06))
	for st: Vector2 in _stars:
		draw_circle(st, 1.2, Color(0.75, 0.82, 0.96, 0.65))

	for ast: Dictionary in _asteroids:
		var ap: Vector2 = ast["p"]
		var rot := float(ast["rot"])
		var pts := PackedVector2Array()
		for v: Vector2 in (ast["verts"] as Array):
			pts.append(ap + v.rotated(rot))
		pts.append(pts[0])
		draw_polyline(pts, Color(0.76, 0.80, 0.88), 2.0)

	if not _ufo.is_empty():
		var up: Vector2 = _ufo["p"]
		draw_colored_polygon(PackedVector2Array([up + Vector2(-16, 0), up + Vector2(-8, -8), up + Vector2(8, -8), up + Vector2(16, 0), up + Vector2(8, 7), up + Vector2(-8, 7)]), Color(0.88, 0.24, 0.72))

	for pk: Dictionary in _pickups:
		var k := int(pk["kind"])
		var col := Color(0.24, 0.86, 1.0) if k == 0 else (Color(0.98, 0.80, 0.16) if k == 1 else Color(0.32, 0.96, 0.44))
		draw_circle(pk["p"], 8.0, col)
		draw_string(f, (pk["p"] as Vector2) + Vector2(-5, 4), ["S", "T", "R"][k], HORIZONTAL_ALIGNMENT_CENTER, 10, 10, Color.BLACK)

	for b in _bullets:
		draw_circle(b["p"], 3.0, Color(0.32, 1.0, 0.56))
	for eb in _enemy_bullets:
		draw_circle(eb["p"], 3.5, Color(1.0, 0.28, 0.34))
	for sp in _sparks:
		var sc: Color = sp["col"]
		sc.a = clampf(float(sp["t"]) * 2.2, 0.0, 1.0)
		draw_circle(sp["p"], 2.5, sc)

	# Player starship
	if not game_over and (fmod(_invuln_t * 14.0, 2.0) < 1.2 or _invuln_t <= 0.0):
		var sp := Vector2(_px, _py)
		var nose := sp + Vector2.from_angle(_angle) * 14.0
		var left_w := sp + Vector2.from_angle(_angle + 2.45) * 12.0
		var right_w := sp + Vector2.from_angle(_angle - 2.45) * 12.0
		draw_polyline(PackedVector2Array([nose, left_w, sp, right_w, nose]), Color(0.24, 0.88, 1.0), 2.4)
		if _thrusting:
			var flame := sp - Vector2.from_angle(_angle) * randf_range(12.0, 20.0)
			draw_polyline(PackedVector2Array([left_w * 0.4 + sp * 0.6, flame, right_w * 0.4 + sp * 0.6]), Color(1.0, 0.62, 0.14), 2.0)
		if _shield_t > 0.0:
			draw_circle(sp, 18.0, Color(0.24, 0.88, 1.0, 0.65), false, 2.0)

	draw_string(f, Vector2(14, 24), ConfigManager.t("mg_as_hud", "Хвиля %d/%d  |  Життя: %d  |  Цілей: %d") % [_wave, TOTAL_WAVES, _lives, _asteroids.size()], HORIZONTAL_ALIGNMENT_LEFT, 480, 14, Color(0.95, 0.84, 0.38))
	if game_over:
		draw_game_over_banner()
