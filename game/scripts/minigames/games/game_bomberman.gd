extends MinigameBase

const COLS := 15
const ROWS := 11
const CELL := 34.0
const OX := 65.0
const OY := 13.0
const TOTAL_STAGES := 12

var _map: Array = []
var _p_pos: Vector2i = Vector2i(1, 1)
var _p_vis: Vector2 = Vector2(1, 1)
var _move_cd: float = 0.0
var _bomb_range: int = 2
var _max_bombs: int = 2
var _speed_lvl: int = 0
var _shield: int = 0
var _bombs: Array = []
var _flames: Array = []
var _enemies: Array = []
var _powerups: Array = []
var _anim_t: float = 0.0
var _stage: int = 1


func get_game_title() -> String:
	return ConfigManager.t("g_bomberman", "Підривник")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_bomberman", "WASD / Стрілки — рух | Пробіл — бомба | Ланцюгові вибухи | PgUp/PgDn — етап | R — заново")


func reset_game() -> void:
	_stage = 1
	_shield = 0
	_start_stage()
	super.reset_game()


func _start_stage() -> void:
	_map = []
	var seed_rng := RandomNumberGenerator.new()
	seed_rng.seed = 4000 + _stage * 137
	for r in range(ROWS):
		var row := []
		for c in range(COLS):
			if r == 0 or r == ROWS - 1 or c == 0 or c == COLS - 1 or (r % 2 == 0 and c % 2 == 0):
				row.append(1)
			elif _stage >= 4 and r == 5 and c in [5, 9]:
				row.append(1) # Extra stone pillars on mid/late stages, still leaving open lanes above/below!
			elif r <= 2 and c <= 2:
				row.append(0)
			elif seed_rng.randf() < minf(0.68, 0.44 + float(_stage) * 0.025):
				row.append(2)
			else:
				row.append(0)
		_map.append(row)
	_p_pos = Vector2i(1, 1); _p_vis = Vector2(1, 1)
	_bomb_range = 2; _max_bombs = 2; _speed_lvl = 0
	_bombs.clear(); _flames.clear(); _powerups.clear()
	_enemies = [
		{"pos": Vector2i(COLS - 2, 1), "vis": Vector2(COLS - 2, 1), "timer": 0.0, "dir": Vector2i(-1, 0), "kind": 0},
		{"pos": Vector2i(COLS - 2, ROWS - 2), "vis": Vector2(COLS - 2, ROWS - 2), "timer": 0.0, "dir": Vector2i(0, -1), "kind": 1 if _stage >= 2 else 0},
		{"pos": Vector2i(1, ROWS - 2), "vis": Vector2(1, ROWS - 2), "timer": 0.0, "dir": Vector2i(1, 0), "kind": 2 if _stage >= 4 else 0}
	]
	if _stage >= 3:
		_enemies.append({"pos": Vector2i(7, 5), "vis": Vector2(7, 5), "timer": 0.0, "dir": Vector2i(1, 0), "kind": 1})
	if _stage >= 7:
		_enemies.append({"pos": Vector2i(7, 1), "vis": Vector2(7, 1), "timer": 0.0, "dir": Vector2i(-1, 0), "kind": 2})
	for e in _enemies:
		var p: Vector2i = e["pos"]
		_map[p.y][p.x] = 0
		if p.x - 1 >= 1 and _map[p.y][p.x - 1] == 2: _map[p.y][p.x - 1] = 0
		if p.x + 1 <= COLS - 2 and _map[p.y][p.x + 1] == 2: _map[p.y][p.x + 1] = 0
	status_changed.emit(ConfigManager.t("mg_bm_hud", "Етап %d/%d  |  Бомб: %d  |  Сила: %d") % [_stage, TOTAL_STAGES, _max_bombs, _bomb_range])
	queue_redraw()


func _is_free(p: Vector2i) -> bool:
	if p.x < 0 or p.x >= COLS or p.y < 0 or p.y >= ROWS:
		return false
	if int(_map[p.y][p.x]) != 0:
		return false
	for b in _bombs:
		if b["pos"] == p:
			return false
	return true


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEDOWN:
		_stage = 1 if _stage >= TOTAL_STAGES else _stage + 1
		_start_stage(); return
	elif phys_key == KEY_PAGEUP:
		_stage = TOTAL_STAGES if _stage <= 1 else _stage - 1
		_start_stage(); return
	if game_over:
		return
	if is_action_key(phys_key) and _bombs.size() < _max_bombs:
		for b in _bombs:
			if b["pos"] == _p_pos:
				return
		_bombs.append({"pos": _p_pos, "fuse": 2.2, "range": _bomb_range})
		AudioSfx.play_bomb_place()
		queue_redraw()


func _detonate(bomb: Dictionary) -> void:
	AudioSfx.play_explosion()
	var origin: Vector2i = bomb["pos"]
	var rng_len: int = int(bomb["range"])
	_flames.append({"pos": origin, "t": 0.45})
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for step in range(1, rng_len + 1):
			var p: Vector2i = origin + d * step
			if p.x < 0 or p.x >= COLS or p.y < 0 or p.y >= ROWS:
				break
			var tile := int(_map[p.y][p.x])
			if tile == 1:
				break
			_flames.append({"pos": p, "t": 0.45})
			# Classic chain detonation!
			for bi in range(_bombs.size() - 1, -1, -1):
				if _bombs[bi]["pos"] == p:
					var cb: Dictionary = _bombs[bi]
					_bombs.remove_at(bi)
					_detonate(cb)
					break
			if tile == 2:
				_map[p.y][p.x] = 0
				add_score(20)
				if randf() < 0.30:
					var kinds := ["range", "bomb", "speed", "shield"]
					_powerups.append({"pos": p, "kind": kinds[randi() % kinds.size()]})
				break


func _damage_player(msg: String) -> void:
	if _shield > 0:
		_shield -= 1
		_p_pos = Vector2i(1, 1); _p_vis = Vector2(1, 1)
		AudioSfx.play_hit()
		status_changed.emit(ConfigManager.t("mg_bm_shield", "Щит поглинув удар! Залишилось щитів: %d") % _shield)
		return
	game_over = true
	AudioSfx.play_hit()
	status_changed.emit(msg)


func step_game(delta: float) -> void:
	_anim_t += delta
	if game_over:
		queue_redraw()
		return
	_move_cd = maxf(0.0, _move_cd - delta)
	var mv_dt := maxf(0.085, 0.135 - float(_speed_lvl) * 0.016)
	if _move_cd <= 0.0:
		var mv := Vector2i.ZERO
		if is_left_held(): mv.x = -1
		elif is_right_held(): mv.x = 1
		elif is_up_held(): mv.y = -1
		elif is_down_held(): mv.y = 1
		if mv != Vector2i.ZERO and _is_free(_p_pos + mv):
			_p_pos += mv
			_move_cd = mv_dt
			for i in range(_powerups.size() - 1, -1, -1):
				if _powerups[i]["pos"] == _p_pos:
					var knd := str(_powerups[i]["kind"])
					if knd == "range": _bomb_range = mini(_bomb_range + 1, 6)
					elif knd == "bomb": _max_bombs = mini(_max_bombs + 1, 6)
					elif knd == "speed": _speed_lvl = mini(_speed_lvl + 1, 3)
					else: _shield = mini(_shield + 1, 2)
					add_score(80)
					AudioSfx.play_powerup()
					_powerups.remove_at(i)

	_p_vis = _p_vis.lerp(Vector2(_p_pos), minf(delta * 18.0, 1.0))

	for i in range(_bombs.size() - 1, -1, -1):
		if i >= _bombs.size(): continue
		_bombs[i]["fuse"] = float(_bombs[i]["fuse"]) - delta
		if float(_bombs[i]["fuse"]) <= 0.0:
			var b: Dictionary = _bombs[i]
			_bombs.remove_at(i)
			_detonate(b)

	for i in range(_flames.size() - 1, -1, -1):
		_flames[i]["t"] = float(_flames[i]["t"]) - delta
		var fp: Vector2i = _flames[i]["pos"]
		if fp == _p_pos and not game_over:
			_damage_player(ConfigManager.t("mg_bm_boom", "Вибух!"))
		for j in range(_enemies.size() - 1, -1, -1):
			if _enemies[j]["pos"] == fp:
				_enemies.remove_at(j)
				add_score(200)
				AudioSfx.play_goal()
		if float(_flames[i]["t"]) <= 0.0:
			_flames.remove_at(i)

	for e in _enemies:
		var ek := int(e.get("kind", 0))
		var step_dt := 0.28 if ek == 1 else (0.34 if ek == 2 else 0.40)
		e["timer"] = float(e.get("timer", 0.0)) + delta
		if float(e["timer"]) >= step_dt:
			e["timer"] = 0.0
			var ep: Vector2i = e["pos"]
			var d: Vector2i = e["dir"]
			if ek == 2:
				var dirs := [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]
				dirs.sort_custom(func(a, b): return Vector2(ep + a).distance_to(Vector2(_p_pos)) < Vector2(ep + b).distance_to(Vector2(_p_pos)))
				for nd in dirs:
					if _is_free(ep + nd):
						e["dir"] = nd; e["pos"] = ep + nd; break
			elif _is_free(ep + d) and randf() < 0.78:
				e["pos"] = ep + d
			else:
				var dirs := [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]
				dirs.shuffle()
				for nd in dirs:
					if _is_free(ep + nd):
						e["dir"] = nd; e["pos"] = ep + nd; break
		e["vis"] = (e["vis"] as Vector2).lerp(Vector2(e["pos"]), minf(delta * 10.0, 1.0))
		if e["pos"] == _p_pos and not game_over:
			_damage_player(ConfigManager.t("mg_bm_touch", "Ворог торкнувся!"))

	if _enemies.is_empty() and not game_over:
		add_score(400 + _stage * 60)
		AudioSfx.play_fanfare()
		_stage = 1 if _stage >= TOTAL_STAGES else _stage + 1
		_start_stage()

	queue_redraw()


func _cell_pt(p: Vector2) -> Vector2:
	return Vector2(OX + p.x * CELL + CELL * 0.5, OY + p.y * CELL + CELL * 0.5)


func _draw() -> void:
	var bgs: Array = [Color(0.16, 0.42, 0.18), Color(0.18, 0.24, 0.34), Color(0.28, 0.16, 0.14), Color(0.16, 0.30, 0.36)]
	var arena_bg: Color = bgs[(_stage - 1) % bgs.size()]
	draw_rect(Rect2(Vector2.ZERO, CANVAS_SIZE), arena_bg.darkened(0.65))
	draw_rect(Rect2(OX, OY, COLS * CELL, ROWS * CELL), arena_bg)
	for r in range(ROWS):
		for c in range(COLS):
			var p := Vector2(OX + c * CELL, OY + r * CELL)
			var tile := int(_map[r][c])
			if tile == 1:
				draw_rect(Rect2(p + Vector2(1, 1), Vector2(CELL - 2, CELL - 2)), Color(0.42, 0.44, 0.50))
				draw_rect(Rect2(p + Vector2(4, 4), Vector2(CELL - 8, CELL - 8)), Color(0.64, 0.67, 0.74))
				draw_line(p + Vector2(4, 4), p + Vector2(CELL - 4, 4), Color(0.84, 0.87, 0.94), 1.5)
			elif tile == 2:
				draw_rect(Rect2(p + Vector2(1, 1), Vector2(CELL - 2, CELL - 2)), Color(0.72, 0.36, 0.16))
				draw_line(p + Vector2(1, CELL * 0.5), p + Vector2(CELL - 1, CELL * 0.5), Color(0.42, 0.18, 0.06), 2.0)
				draw_line(p + Vector2(CELL * 0.5, 1), p + Vector2(CELL * 0.5, CELL * 0.5), Color(0.42, 0.18, 0.06), 2.0)
				draw_rect(Rect2(p + Vector2(2, 2), Vector2(CELL - 4, CELL - 4)), Color(0.42, 0.18, 0.06), false, 1.5)

	for pu in _powerups:
		var pp := _cell_pt(Vector2(pu["pos"]))
		var knd := str(pu["kind"])
		var pcol := Color(0.95, 0.80, 0.18) if knd == "range" else (Color(0.28, 0.78, 0.96) if knd == "bomb" else (Color(0.32, 0.92, 0.48) if knd == "speed" else Color(0.88, 0.36, 0.96)))
		draw_rect(Rect2(pp - Vector2(10, 10), Vector2(20, 20)), pcol)
		draw_string(ConfigManager.get_ui_font(), pp + Vector2(-4, 5), "F" if knd == "range" else ("B" if knd == "bomb" else ("S" if knd == "speed" else "H")), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.BLACK)

	for b in _bombs:
		var bp := _cell_pt(Vector2(b["pos"]))
		var pulse := 1.0 + sin(_anim_t * 14.0) * 0.12
		draw_circle(bp, 11.5 * pulse, Color(0.10, 0.10, 0.14))
		draw_circle(bp + Vector2(-3, -4), 3.0, Color(0.45, 0.45, 0.52))
		draw_circle(bp + Vector2(6, -9), 3.8, Color(1.0, 0.75, 0.15))

	for fl in _flames:
		var fp := Vector2(OX + fl["pos"].x * CELL, OY + fl["pos"].y * CELL)
		draw_rect(Rect2(fp + Vector2(2, 2), Vector2(CELL - 4, CELL - 4)), Color(1.0, 0.55, 0.10, 0.92))
		draw_rect(Rect2(fp + Vector2(7, 7), Vector2(CELL - 14, CELL - 14)), Color(1.0, 0.92, 0.45, 0.95))

	for e in _enemies:
		var ep := _cell_pt(e["vis"])
		var k := int(e.get("kind", 0))
		var ecol := Color(0.92, 0.25, 0.28) if k == 0 else (Color(0.96, 0.60, 0.14) if k == 1 else Color(0.68, 0.24, 0.88))
		draw_circle(ep, 11.5, ecol)
		draw_circle(ep + Vector2(-4, -3), 2.8, Color.WHITE)
		draw_circle(ep + Vector2(4, -3), 2.8, Color.WHITE)
		draw_circle(ep + Vector2(-4, -3), 1.3, Color.BLACK)
		draw_circle(ep + Vector2(4, -3), 1.3, Color.BLACK)

	var pl := _cell_pt(_p_vis)
	if _shield > 0:
		draw_circle(pl, 15.5, Color(0.32, 0.92, 1.0, 0.55), false, 2.0)
	draw_circle(pl + Vector2(0, 4), 8.5, Color(0.16, 0.44, 0.94))
	draw_circle(pl + Vector2(0, -4), 9.5, Color(0.96, 0.96, 0.98))
	draw_rect(Rect2(pl + Vector2(-6, -7), Vector2(12, 6)), Color(0.96, 0.80, 0.64))
	draw_rect(Rect2(pl + Vector2(-3, -6), Vector2(2, 3)), Color.BLACK)
	draw_rect(Rect2(pl + Vector2(2, -6), Vector2(2, 3)), Color.BLACK)
	draw_circle(pl + Vector2(0, -14), 3.0, Color(0.92, 0.30, 0.52))
	draw_game_over_banner()
