extends MinigameBase

const COLS := 16
const ROWS := 12
const CELL := 32.0
const OX := 64.0
const OY := 8.0
const BTN_MODE := Rect2(2.0, 10.0, 60.0, 26.0)
const P1_SPAWN := Vector2(OX + 5 * CELL + 16, OY + 10 * CELL + 16)
const P2_SPAWN := Vector2(OX + 10 * CELL + 16, OY + 10 * CELL + 16)

const MAPS := [
	["................", "..BB.B....B.BB..", "..BB.B....B.BB..", "................", ".F............F.", ".......SS.......", "..BB.B....B.BB..", "..BB.B....B.BB..", "................", "................", "......BBBB......", "......BEEB......"],
	["................", "................", ".......SS.......", ".....BB..BB.....", ".....BB..BB.....", "..WW........WW..", "................", ".....FF..FF.....", "................", "..BB........BB..", "......BBBB......", "......BEEB......"],
	["................", "...B..B..B..B...", "................", "....SS....SS....", ".F............F.", "................", "...F..F..F..F...", "..S..........S..", "...B..B..B..B...", "................", "......BBBB......", "......BEEB......"],
	["................", ".BB..SS..S...BB.", ".BB..........BB.", "....BB....BB....", "..WW..F..F..WW..", "................", ".BB..B....B..BB.", "......SSSS......", "..BB........BB..", "................", "......BBBB......", "......BEEB......"],
	["................", "..BB.BBBBBB.BB..", "................", ".SS..B....B..SS.", ".....B.WW.B.....", "..FF...WW...FF..", "................", ".BB..BB..BB..BB.", "....S......S....", "................", "......BBBB......", "......BEEB......"],
	["................", ".B..B.S..S.B..B.", ".B..B......B..B.", "...WW......WW...", ".....BB..BB.....", ".FF....SS....FF.", ".....BB..BB.....", "..B..........B..", "..B..S....S..B..", "................", "......BBBB......", "......BEEB......"],
	["................", "..SS..BBBB..S...", "......BBBB......", ".BB..........BB.", ".BB..WW..WW..BB.", ".....FF..FF.....", "..S..........S..", "....BB....BB....", "..B..........B..", "................", "......BBBB......", "......BEEB......"],
	["................", ".BBB..S..S..BBB.", "......B..B......", ".WW..........WW.", "...B..SSSS..B...", ".F............F.", "...B........B...", "..SS..BBBB..SS..", "................", "................", "......BBBB......", "......BEEB......"],
	["................", "..B...B..B.S.B..", "..B..........B..", "....WW.SS.WW....", ".FF..........FF.", "..BB..B..B..BB..", "......B..B......", "..S..........S..", ".BB..BB..BB..BB.", "................", "......BBBB......", "......BEEB......"],
	["................", "..S.B......B..S.", "....B..SS..B....", "..BB........BB..", ".WW...F..F...WW.", ".......SS.......", "..BB........BB..", "....B......B....", ".F....B..B....F.", "................", "......BBBB......", "......BEEB......"],
	["................", "..BBB.S..S.BBB..", ".......BB.......", ".S..WW....WW..S.", "....FF....FF....", "..BB...SS...BB..", "......BBBB......", "..SS........SS..", ".BB..........BB.", "................", "......BBBB......", "......BEEB......"],
	["................", "...BB.S..S.BB.S.", "......BBBB......", "..WW..SSSS..WW..", ".F...B....B...F.", "......B..B......", ".BB..S....S..BB.", "....B......B....", "..S..........S..", "................", "......BBBB......", "......BEEB......"]
]

# 0=empty, 1=brick, 2=steel, 3=base eagle, 4=water moat, 5=camo foliage
var _two_player: bool = false
var _grid: Array = []
var _p_pos: Vector2 = P1_SPAWN
var _p_dir: Vector2 = Vector2(0, -1)
var _shoot_cd: float = 0.0
var _lives: int = 3
var _p2_pos: Vector2 = P2_SPAWN
var _p2_dir: Vector2 = Vector2(0, -1)
var _p2_shoot_cd: float = 0.0
var _p2_lives: int = 3
var _p2_star_lvl: int = 0
var _wave: int = 1
var _star_lvl: int = 0
var _shovel_t: float = 0.0
var _bullets: Array = []
var _enemies: Array = []
var _booms: Array = []
var _drops: Array = []
var _anim_t: float = 0.0


func get_game_title() -> String:
	return ConfigManager.t("g_tanks", "Танчики")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_tanks", "WASD / Стрілки — танк | Пробіл — постріл | PgUp/PgDn — карта | Захищайте штаб!")


func reset_game() -> void:
	_lives = 3; _p2_lives = 3; _wave = 1; _star_lvl = 0; _p2_star_lvl = 0; _shovel_t = 0.0
	_build_map()
	_p_pos = P1_SPAWN
	_p_dir = Vector2(0, -1)
	_shoot_cd = 0.0
	_p2_pos = P2_SPAWN
	_p2_dir = Vector2(0, -1)
	_p2_shoot_cd = 0.0
	_bullets.clear(); _booms.clear(); _drops.clear()
	_spawn_enemies()
	super.reset_game()


func on_mouse_click(pos: Vector2) -> void:
	if BTN_MODE.has_point(pos):
		_two_player = not _two_player
		AudioSfx.play_ui_click()
		reset_game()


func _build_map() -> void:
	_grid = []
	var m: Array = MAPS[(_wave - 1) % MAPS.size()]
	for r in range(ROWS):
		var row := []
		var rs := str(m[r])
		for c in range(COLS):
			var ch := rs[c]
			if ch == "B": row.append(1)
			elif ch == "S": row.append(2)
			elif ch == "E": row.append(3)
			elif ch == "W": row.append(4)
			elif ch == "F": row.append(5)
			else: row.append(0)
		_grid.append(row)


func _set_fortress(tile: int) -> void:
	for p: Vector2i in [Vector2i(6, 10), Vector2i(7, 10), Vector2i(8, 10), Vector2i(9, 10), Vector2i(6, 11), Vector2i(9, 11)]:
		if int(_grid[p.y][p.x]) != 3:
			_grid[p.y][p.x] = tile


func _spawn_enemies() -> void:
	_enemies.clear()
	var cnt := mini(3 + _wave / 2, 7)
	var cols_pool := [1, 4, 7, 10, 13]
	for i in range(cnt):
		var col := int(cols_pool[i % cols_pool.size()])
		if int(_grid[1][col]) in [1, 2, 4]:
			_grid[1][col] = 0
		var kind := 0
		if _wave >= 3 and i % 3 == 1: kind = 1 # Fast scout
		elif _wave >= 5 and i % 4 == 2: kind = 2 # Heavy 2-HP tank
		elif _wave >= 8 and i == cnt - 1: kind = 3 # Armored Sniper
		_enemies.append({
			"pos": Vector2(OX + col * CELL + 16, OY + 1 * CELL + 16),
			"dir": Vector2(0, 1),
			"kind": kind,
			"hp": 2 if kind >= 2 else 1,
			"fire_t": randf_range(0.7, 1.8),
			"turn_t": randf_range(0.6, 1.6)
		})


func _collides_world(pos: Vector2, half: float) -> bool:
	var min_x := pos.x - OX - half
	var max_x := pos.x - OX + half
	var min_y := pos.y - OY - half
	var max_y := pos.y - OY + half
	if min_x < 1.0 or max_x > COLS * CELL - 1.0 or min_y < 1.0 or max_y > ROWS * CELL - 1.0:
		return true
	for r in range(maxi(0, int(min_y / CELL)), mini(ROWS, int(max_y / CELL) + 1)):
		for c in range(maxi(0, int(min_x / CELL)), mini(COLS, int(max_x / CELL) + 1)):
			var gt := int(_grid[r][c])
			if gt in [1, 2, 3, 4]:
				return true
	return false


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEDOWN:
		_wave = 1 if _wave >= MAPS.size() else _wave + 1
		_build_map(); _spawn_enemies(); _bullets.clear(); queue_redraw()
	elif phys_key == KEY_PAGEUP:
		_wave = MAPS.size() if _wave <= 1 else _wave - 1
		_build_map(); _spawn_enemies(); _bullets.clear(); queue_redraw()


func _step_human_tank(pos: Vector2, dir: Vector2, cd: float, star: int, lives: int, player_idx: int, delta: float) -> Dictionary:
	cd = maxf(0.0, cd - delta)
	if lives <= 0:
		return {"pos": pos, "dir": dir, "cd": cd, "star": star, "lives": lives}
	var raw_mv := get_move_vec(player_idx, _two_player)
	var mv := Vector2.ZERO
	if absf(raw_mv.x) > 0.1: mv = Vector2(signf(raw_mv.x), 0.0)
	elif absf(raw_mv.y) > 0.1: mv = Vector2(0.0, signf(raw_mv.y))
	if mv != Vector2.ZERO:
		dir = mv
		var np := pos + mv * 128.0 * delta
		if not _collides_world(np, 12.5):
			pos = np
	for di in range(_drops.size() - 1, -1, -1):
		if pos.distance_to(_drops[di]["pos"]) < 20.0:
			var dk := str(_drops[di]["kind"])
			if dk == "star": star = mini(star + 1, 2)
			elif dk == "shovel": _shovel_t = 12.0; _set_fortress(2)
			else: lives += 1
			add_score(100)
			AudioSfx.play_powerup()
			_drops.remove_at(di)
	var reload_t := 0.19 if star >= 1 else 0.34
	if is_player_action_held(player_idx, _two_player) and cd <= 0.0:
		cd = reload_t
		_bullets.append({"pos": pos + dir * 13.0, "vel": dir * (360.0 if star >= 1 else 310.0), "from_player": true, "pierce": star >= 2})
		AudioSfx.play_explosion()
	return {"pos": pos, "dir": dir, "cd": cd, "star": star, "lives": lives}


func step_game(delta: float) -> void:
	_anim_t += delta
	for i in range(_booms.size() - 1, -1, -1):
		_booms[i]["t"] = float(_booms[i]["t"]) - delta
		if float(_booms[i]["t"]) <= 0.0:
			_booms.remove_at(i)
	if game_over:
		queue_redraw()
		return
	if _shovel_t > 0.0:
		_shovel_t = maxf(0.0, _shovel_t - delta)
		if _shovel_t <= 0.0:
			_set_fortress(1)

	var r1 := _step_human_tank(_p_pos, _p_dir, _shoot_cd, _star_lvl, _lives, 0, delta)
	_p_pos = r1["pos"]; _p_dir = r1["dir"]; _shoot_cd = float(r1["cd"]); _star_lvl = int(r1["star"]); _lives = int(r1["lives"])
	if _two_player:
		var r2 := _step_human_tank(_p2_pos, _p2_dir, _p2_shoot_cd, _p2_star_lvl, _p2_lives, 1, delta)
		_p2_pos = r2["pos"]; _p2_dir = r2["dir"]; _p2_shoot_cd = float(r2["cd"]); _p2_star_lvl = int(r2["star"]); _p2_lives = int(r2["lives"])

	for e in _enemies:
		var ep: Vector2 = e["pos"]
		var ed: Vector2 = e["dir"]
		var ek := int(e.get("kind", 0))
		var spd := 112.0 if ek == 1 else (66.0 if ek == 2 else 82.0)
		var next_ep := ep + ed * spd * delta
		e["turn_t"] = float(e.get("turn_t", 1.0)) - delta
		if _collides_world(next_ep, 12.5) or float(e["turn_t"]) <= 0.0:
			e["turn_t"] = randf_range(0.7, 2.0)
			var dirs := [Vector2(0, 1), Vector2(0, 1), Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1)]
			e["dir"] = dirs[randi() % dirs.size()]
		else:
			e["pos"] = next_ep

		e["fire_t"] = float(e.get("fire_t", 1.0)) - delta
		if float(e["fire_t"]) <= 0.0:
			e["fire_t"] = 0.85 if ek == 3 else randf_range(1.0, 2.1)
			_bullets.append({"pos": (e["pos"] as Vector2) + ed * 13.0, "vel": ed * (310.0 if ek == 3 else 255.0), "from_player": false, "pierce": false})

	# Bullet vs Bullet mutual cancellation!
	var cancelled := {}
	for i in range(_bullets.size()):
		if cancelled.has(i): continue
		for j in range(i + 1, _bullets.size()):
			if cancelled.has(j): continue
			if bool(_bullets[i]["from_player"]) != bool(_bullets[j]["from_player"]):
				if (_bullets[i]["pos"] as Vector2).distance_to(_bullets[j]["pos"]) < 10.0:
					cancelled[i] = true; cancelled[j] = true
					_booms.append({"pos": _bullets[i]["pos"], "t": 0.16})
	var c_idxs := cancelled.keys()
	c_idxs.sort(); c_idxs.reverse()
	for ci in c_idxs:
		_bullets.remove_at(int(ci))

	for bi in range(_bullets.size() - 1, -1, -1):
		var b: Dictionary = _bullets[bi]
		var bp: Vector2 = b["pos"] + (b["vel"] as Vector2) * delta
		b["pos"] = bp
		if bp.x < OX + 3 or bp.x > OX + COLS * CELL - 3 or bp.y < OY + 3 or bp.y > OY + ROWS * CELL - 3:
			_bullets.remove_at(bi); continue
		var gc := int((bp.x - OX) / CELL)
		var gr := int((bp.y - OY) / CELL)
		if gr >= 0 and gr < ROWS and gc >= 0 and gc < COLS:
			var tile := int(_grid[gr][gc])
			if tile == 1:
				_grid[gr][gc] = 0
				_booms.append({"pos": bp, "t": 0.25})
				AudioSfx.play_brick_break()
				_bullets.remove_at(bi); continue
			elif tile == 2:
				if bool(b.get("pierce", false)):
					_grid[gr][gc] = 0
					_booms.append({"pos": bp, "t": 0.25})
					AudioSfx.play_brick_break()
				else:
					_booms.append({"pos": bp, "t": 0.16})
					AudioSfx.play_ricochet()
				_bullets.remove_at(bi); continue
			elif tile == 3:
				_grid[gr][gc] = 0
				_booms.append({"pos": bp, "t": 0.45})
				_bullets.remove_at(bi)
				game_over = true
				AudioSfx.play_hit()
				status_changed.emit(ConfigManager.t("mg_tk_hq_lost", "ШТАБ ЗНИЩЕНО!"))
				break

		if bool(b["from_player"]):
			var hit_e := false
			for ei in range(_enemies.size() - 1, -1, -1):
				if bp.distance_to(_enemies[ei]["pos"]) < 15.0:
					_enemies[ei]["hp"] = int(_enemies[ei].get("hp", 1)) - 1
					if int(_enemies[ei]["hp"]) <= 0:
						_booms.append({"pos": _enemies[ei]["pos"], "t": 0.35})
						if randf() < 0.28:
							_drops.append({"pos": _enemies[ei]["pos"], "kind": ["star", "shovel", "life"][randi() % 3]})
						_enemies.remove_at(ei)
						add_score(120)
						AudioSfx.play_coin()
					else:
						_booms.append({"pos": bp, "t": 0.16})
						AudioSfx.play_ricochet()
					hit_e = true; break
			if hit_e:
				_bullets.remove_at(bi)
		else:
			if _lives > 0 and bp.distance_to(_p_pos) < 15.0:
				_booms.append({"pos": _p_pos, "t": 0.35})
				_bullets.remove_at(bi)
				_lives -= 1
				_star_lvl = 0
				AudioSfx.play_hit()
				_p_pos = P1_SPAWN
			elif _two_player and _p2_lives > 0 and bp.distance_to(_p2_pos) < 15.0:
				_booms.append({"pos": _p2_pos, "t": 0.35})
				_bullets.remove_at(bi)
				_p2_lives -= 1
				_p2_star_lvl = 0
				AudioSfx.play_hit()
				_p2_pos = P2_SPAWN
			if _lives <= 0 and (not _two_player or _p2_lives <= 0):
				game_over = true
				status_changed.emit(ConfigManager.t("mg_tk_lost", "Танк знищено!") if not _two_player else ConfigManager.t("mg_tanks_both_lost", "Обидва танки знищено!"))

	if _enemies.is_empty() and not game_over:
		_wave += 1
		add_score(250 + _wave * 40)
		AudioSfx.play_fanfare()
		_bullets.clear()
		_p_pos = P1_SPAWN
		_p_dir = Vector2.UP
		_p2_pos = P2_SPAWN
		_p2_dir = Vector2.UP
		_build_map()
		_spawn_enemies()

	if not game_over:
		if _two_player:
			status_changed.emit(ConfigManager.t("mg_tanks_status_2p", "Хвиля %d/%d  |  Гр.1 ♥%d  Гр.2 ♥%d") % [_wave, MAPS.size(), maxi(0, _lives), maxi(0, _p2_lives)])
		else:
			status_changed.emit(ConfigManager.t("mg_tk_hud", "Хвиля %d/%d  |  Життів: %d  |  Рівень гармати: %d") % [_wave, MAPS.size(), _lives, _star_lvl + 1])
	queue_redraw()


func _draw_tank(pos: Vector2, dir: Vector2, col: Color) -> void:
	var perp := Vector2(-dir.y, dir.x)
	for side: float in [-1.0, 1.0]:
		var tc: Vector2 = pos + perp * (9.5 * side)
		var tread_sz := Vector2(6, 23) if absf(dir.y) > 0.5 else Vector2(23, 6)
		draw_rect(Rect2(tc - tread_sz * 0.5, tread_sz), Color(0.16, 0.16, 0.18))
	draw_rect(Rect2(pos - Vector2(9, 9), Vector2(18, 18)), col)
	draw_rect(Rect2(pos - Vector2(9, 9), Vector2(18, 18)), col.darkened(0.4), false, 1.4)
	draw_circle(pos, 5.5, col.lightened(0.22))
	draw_line(pos, pos + dir * 13.0, col.lightened(0.45), 3.4)


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	draw_rect(Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.06, 0.06, 0.07))
	draw_rect(Rect2(OX, OY, COLS * CELL, ROWS * CELL), Color(0.09, 0.11, 0.09))
	draw_rect(Rect2(OX - 2, OY - 2, COLS * CELL + 4, ROWS * CELL + 4), Color(0.60, 0.56, 0.42), false, 2.0)
	for r in range(ROWS):
		for c in range(COLS):
			var t := int(_grid[r][c])
			var p := Vector2(OX + c * CELL, OY + r * CELL)
			if t == 1:
				draw_rect(Rect2(p + Vector2(1, 1), Vector2(CELL - 2, CELL - 2)), Color(0.68, 0.28, 0.14))
				draw_line(p + Vector2(1, CELL * 0.5), p + Vector2(CELL - 1, CELL * 0.5), Color(0.32, 0.14, 0.06), 2.0)
				draw_line(p + Vector2(CELL * 0.5, 1), p + Vector2(CELL * 0.5, CELL * 0.5), Color(0.32, 0.14, 0.06), 2.0)
			elif t == 2:
				draw_rect(Rect2(p + Vector2(1, 1), Vector2(CELL - 2, CELL - 2)), Color(0.68, 0.72, 0.78))
				draw_rect(Rect2(p + Vector2(5, 5), Vector2(CELL - 10, CELL - 10)), Color(0.86, 0.90, 0.96))
			elif t == 4:
				draw_rect(Rect2(p, Vector2(CELL, CELL)), Color(0.10, 0.34, 0.68))
				draw_line(p + Vector2(4, 10 + sin(_anim_t * 3.0) * 2.0), p + Vector2(CELL - 4, 10 + sin(_anim_t * 3.0) * 2.0), Color(0.45, 0.78, 0.98), 2.0)
				draw_line(p + Vector2(6, 22 - sin(_anim_t * 3.0) * 2.0), p + Vector2(CELL - 6, 22 - sin(_anim_t * 3.0) * 2.0), Color(0.45, 0.78, 0.98), 2.0)
			elif t == 3:
				draw_rect(Rect2(p + Vector2(2, 2), Vector2(CELL - 4, CELL - 4)), Color(0.18, 0.16, 0.14))
				draw_colored_polygon(PackedVector2Array([
					p + Vector2(16, 4), p + Vector2(27, 14), p + Vector2(22, 26),
					p + Vector2(16, 22), p + Vector2(10, 26), p + Vector2(5, 14)
				]), Color(0.95, 0.78, 0.20))

	if _lives > 0:
		_draw_tank(_p_pos, _p_dir, Color(0.84, 0.70, 0.22))
	if _two_player and _p2_lives > 0:
		_draw_tank(_p2_pos, _p2_dir, Color(0.22, 0.78, 0.92))
	for e in _enemies:
		var k := int(e.get("kind", 0))
		var ecol := Color(0.66, 0.72, 0.78)
		if k == 1: ecol = Color(0.24, 0.80, 0.52)
		elif k == 2: ecol = Color(0.82, 0.28, 0.26) if int(e.get("hp", 1)) == 1 else Color(0.96, 0.58, 0.18)
		elif k == 3: ecol = Color(0.76, 0.28, 0.88)
		_draw_tank(e["pos"], e["dir"], ecol)

	for r in range(ROWS):
		for c in range(COLS):
			if int(_grid[r][c]) == 5:
				var fp := Vector2(OX + c * CELL, OY + r * CELL)
				draw_rect(Rect2(fp + Vector2(2, 2), Vector2(CELL - 4, CELL - 4)), Color(0.14, 0.48, 0.20, 0.85))
				draw_circle(fp + Vector2(10, 12), 7.0, Color(0.22, 0.64, 0.28, 0.9))
				draw_circle(fp + Vector2(22, 20), 6.5, Color(0.18, 0.56, 0.22, 0.9))
	for dr in _drops:
		var dp: Vector2 = dr["pos"]
		var knd := str(dr["kind"])
		var dcol := Color(0.98, 0.84, 0.18) if knd == "star" else (Color(0.68, 0.80, 0.92) if knd == "shovel" else Color(0.95, 0.26, 0.34))
		draw_rect(Rect2(dp - Vector2(10, 10), Vector2(20, 20)), dcol)
		draw_string(f, dp + Vector2(-4, 4), "★" if knd == "star" else ("B" if knd == "shovel" else "+"), HORIZONTAL_ALIGNMENT_CENTER, 8, 12, Color.BLACK)
	for b in _bullets:
		draw_circle(b["pos"], 3.5, Color(1.0, 0.94, 0.35) if bool(b["from_player"]) else Color(1.0, 0.38, 0.30))
	for bm in _booms:
		var t := float(bm["t"])
		draw_circle(bm["pos"], (0.35 - t) * 55.0 + 4.0, Color(1.0, 0.55, 0.14, t * 2.5))
	draw_ui_btn(self, BTN_MODE, "2P" if _two_player else "1P", _two_player, Color(0.28, 0.86, 0.56) if _two_player else Color(0.45, 0.74, 0.98))
	draw_string(f, Vector2(4, 56), "P1 ♥%d" % maxi(0, _lives), HORIZONTAL_ALIGNMENT_LEFT, 56, 11, Color(0.95, 0.82, 0.34))
	draw_string(f, Vector2(4, 72), "★%d" % (_star_lvl + 1), HORIZONTAL_ALIGNMENT_LEFT, 56, 11, Color(0.95, 0.82, 0.34))
	draw_string(f, Vector2(580, 26), "W%d" % _wave, HORIZONTAL_ALIGNMENT_CENTER, 56, 13, Color(0.85, 0.90, 0.95))
	if _two_player:
		draw_string(f, Vector2(580, 56), "P2 ♥%d" % maxi(0, _p2_lives), HORIZONTAL_ALIGNMENT_LEFT, 56, 11, Color(0.32, 0.86, 0.98))
		draw_string(f, Vector2(580, 72), "★%d" % (_p2_star_lvl + 1), HORIZONTAL_ALIGNMENT_LEFT, 56, 11, Color(0.32, 0.86, 0.98))
	draw_game_over_banner()
