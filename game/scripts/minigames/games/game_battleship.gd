extends MinigameBase

# Classic 10x10 Naval Sea Battle vs Smart Hunt/Target AI
const CELL := 24.0
const P_OX := 44.0
const E_OX := 348.0
const OY := 72.0
const FLEET_SIZES := [4, 3, 3, 2, 2, 2, 1, 1, 1, 1]

var _p_ships: Array = []
var _e_ships: Array = []
var _p_grid: Array = [] # 0=water, 1=ship
var _e_grid: Array = []
var _p_shots: Array = [] # Player shots at Enemy grid: 0=unknown, 1=miss, 2=hit
var _e_shots: Array = [] # AI shots at Player grid
var _ai_targets: Array[Vector2i] = []
var _ai_active_hits: Array[Vector2i] = []
var _player_turn: bool = true
var _started: bool = false
var _ai_timer: float = 0.0
var _banner: String = ""
var _last_p_shot: Vector2i = Vector2i(-1, -1)
var _last_e_shot: Vector2i = Vector2i(-1, -1)
var _cursor: Vector2i = Vector2i(4, 4)
var _show_cursor: bool = false
var _anim_t: float = 0.0
const BTN_SHUFFLE := Rect2(44, 344, 175, 34)


func get_game_title() -> String:
	return ConfigManager.t("g_battleship", "Армада")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_battleship", "ЛКМ по правому полю — постріл | R — новий бій | Esc — вийти")


func reset_game() -> void:
	_p_ships.clear(); _e_ships.clear()
	_p_grid = _empty_grid(); _e_grid = _empty_grid()
	_p_shots = _empty_grid(); _e_shots = _empty_grid()
	_ai_targets.clear(); _ai_active_hits.clear()
	_player_turn = true; _started = false; _ai_timer = 0.0; _banner = ""
	_last_p_shot = Vector2i(-1, -1); _last_e_shot = Vector2i(-1, -1)
	_cursor = Vector2i(4, 4); _show_cursor = false
	_place_fleet(_p_grid, _p_ships)
	_place_fleet(_e_grid, _e_ships)
	super.reset_game()
	status_changed.emit(ConfigManager.t("mg_bs_shoot", "Стріляйте по правому полю ворога!"))


func _empty_grid() -> Array:
	var g := []
	for _r in range(10):
		var row := []
		row.resize(10); row.fill(0)
		g.append(row)
	return g


func _place_fleet(grid: Array, ships: Array) -> void:
	# Guarantee 100% full 10-ship placement with strict 1-cell separation halo
	for _attempt in range(30):
		ships.clear()
		for r in range(10):
			for c in range(10):
				grid[r][c] = 0
		var all_ok := true
		for sz: int in FLEET_SIZES:
			var placed := false
			for _try in range(250):
				var horiz := randf() < 0.5
				var r := randi() % (10 if horiz else (11 - sz))
				var c := randi() % ((11 - sz) if horiz else 10)
				var ok := true
				var cells: Array[Vector2i] = []
				for i in range(sz):
					var cr := r + (0 if horiz else i)
					var cc := c + (i if horiz else 0)
					cells.append(Vector2i(cc, cr))
					for dr: int in [-1, 0, 1]:
						for dc: int in [-1, 0, 1]:
							var nr: int = cr + dr; var nc: int = cc + dc
							if nr >= 0 and nr < 10 and nc >= 0 and nc < 10 and int(grid[nr][nc]) == 1:
								ok = false
				if ok:
					for p in cells: grid[p.y][p.x] = 1
					ships.append({"cells": cells, "sunk": false})
					placed = true
					break
			if not placed:
				all_ok = false
				break
		if all_ok:
			return


func _mark_sunk_perimeter(shots: Array, ship: Dictionary) -> void:
	for p: Vector2i in ship["cells"]:
		for dr: int in [-1, 0, 1]:
			for dc: int in [-1, 0, 1]:
				var nr: int = p.y + dr; var nc: int = p.x + dc
				if nr >= 0 and nr < 10 and nc >= 0 and nc < 10 and int(shots[nr][nc]) == 0:
					shots[nr][nc] = 1


func _check_sunk(grid_ships: Array, shots: Array) -> int:
	var newly := 0
	var all_sunk := true
	for sh: Dictionary in grid_ships:
		if not bool(sh["sunk"]):
			var down := true
			for p: Vector2i in sh["cells"]:
				if int(shots[p.y][p.x]) != 2:
					down = false; break
			if down:
				sh["sunk"] = true
				_mark_sunk_perimeter(shots, sh)
				newly += 1
		if not bool(sh["sunk"]):
			all_sunk = false
	if all_sunk: return 2
	return 1 if newly > 0 else 0


func _rebuild_ai_targets() -> void:
	_ai_targets.clear()
	if _ai_active_hits.is_empty():
		return
	if _ai_active_hits.size() >= 2:
		# Ship orientation is known! Prioritize collinear axis ends first
		var same_y := _ai_active_hits[0].y == _ai_active_hits[1].y
		var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0)] if same_y else [Vector2i(0, 1), Vector2i(0, -1)]
		for h in _ai_active_hits:
			for d in dirs:
				var nb := h + d
				if nb.x >= 0 and nb.x < 10 and nb.y >= 0 and nb.y < 10 and int(_e_shots[nb.y][nb.x]) == 0 and not _ai_targets.has(nb):
					_ai_targets.append(nb)
	else:
		var h := _ai_active_hits[0]
		var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		dirs.shuffle()
		for d in dirs:
			var nb := h + d
			if nb.x >= 0 and nb.x < 10 and nb.y >= 0 and nb.y < 10 and int(_e_shots[nb.y][nb.x]) == 0:
				_ai_targets.append(nb)


func _ai_shoot() -> void:
	var target := Vector2i(-1, -1)
	while not _ai_targets.is_empty():
		var cand: Vector2i = _ai_targets.pop_back()
		if cand.x >= 0 and cand.x < 10 and cand.y >= 0 and cand.y < 10 and int(_e_shots[cand.y][cand.x]) == 0:
			target = cand; break
	if target.x < 0:
		var parity: Array[Vector2i] = []
		var cands: Array[Vector2i] = []
		for r in range(10):
			for c in range(10):
				if int(_e_shots[r][c]) == 0:
					var cell := Vector2i(c, r)
					cands.append(cell)
					if (r + c) % 2 == 0:
						parity.append(cell)
		var pool := parity if not parity.is_empty() else cands
		if pool.is_empty(): return
		target = pool[randi() % pool.size()]

	_last_e_shot = target
	if int(_p_grid[target.y][target.x]) == 1:
		_e_shots[target.y][target.x] = 2
		_ai_active_hits.append(target)
		AudioSfx.play_explosion()
		var res := _check_sunk(_p_ships, _e_shots)
		if res == 1:
			_ai_active_hits.clear()
			_ai_targets.clear()
		else:
			_rebuild_ai_targets()
		if res == 2:
			game_over = true; _banner = ConfigManager.t("mg_bs_lost", "ВАШ ФЛОТ ПОТОПЛЕНО!")
			AudioSfx.play_hit()
			status_changed.emit(_banner); queue_redraw(); return
		_ai_timer = 0.32 # Hit -> AI shoots again!
	else:
		_e_shots[target.y][target.x] = 1
		AudioSfx.play_brick_bump()
		_player_turn = true
		status_changed.emit(ConfigManager.t("mg_bs_your_shot", "Ваш постріл!"))
	queue_redraw()


func step_game(delta: float) -> void:
	_anim_t += delta
	if game_over: return
	if not _player_turn:
		_ai_timer -= delta
		if _ai_timer <= 0.0:
			_ai_shoot()


func _fire_player_at(gc: int, gr: int) -> void:
	if game_over or not _player_turn:
		return
	if gc < 0 or gc >= 10 or gr < 0 or gr >= 10 or int(_p_shots[gr][gc]) != 0:
		return
	_started = true
	_last_p_shot = Vector2i(gc, gr)
	if int(_e_grid[gr][gc]) == 1:
		_p_shots[gr][gc] = 2
		add_score(40)
		AudioSfx.play_explosion()
		var res := _check_sunk(_e_ships, _p_shots)
		if res == 1:
			add_score(100); status_changed.emit(ConfigManager.t("mg_bs_sunk", "КОРАБЕЛЬ ПОТОПЛЕНО! Стріляйте ще!"))
		elif res == 2:
			add_score(400); game_over = true; AudioSfx.play_fanfare()
			_banner = ConfigManager.t("mg_bs_won", "ПЕРЕМОГА НА МОРІ!")
			status_changed.emit(_banner)
		else:
			status_changed.emit(ConfigManager.t("mg_bs_hit", "Влучили! Ваш хід триває!"))
	else:
		_p_shots[gr][gc] = 1
		AudioSfx.play_ricochet()
		_player_turn = false
		_ai_timer = 0.35
		status_changed.emit(ConfigManager.t("mg_bs_miss", "Мимо! Стріляє ворог..."))
	queue_redraw()


func on_mouse_move(pos: Vector2) -> void:
	if game_over:
		return
	var gc := floori((pos.x - E_OX) / CELL)
	var gr := floori((pos.y - OY) / CELL)
	if gc >= 0 and gc < 10 and gr >= 0 and gr < 10:
		if _cursor != Vector2i(gc, gr) or not _show_cursor:
			_cursor = Vector2i(gc, gr)
			_show_cursor = true
			queue_redraw()


func on_key_pressed(phys_key: int) -> void:
	if game_over:
		return
	var step := get_key_move_step(phys_key, 0, false)
	if step != Vector2i.ZERO:
		_cursor = Vector2i(clampi(_cursor.x + step.x, 0, 9), clampi(_cursor.y + step.y, 0, 9))
		_show_cursor = true
		queue_redraw()
		return
	if is_action_key(phys_key):
		_show_cursor = true
		_fire_player_at(_cursor.x, _cursor.y)


func on_mouse_click(pos: Vector2) -> void:
	if game_over: return
	if not _started and BTN_SHUFFLE.has_point(pos):
		_p_ships.clear(); _p_grid = _empty_grid()
		_place_fleet(_p_grid, _p_ships)
		AudioSfx.play_ui_click()
		queue_redraw()
		return
	if not _player_turn: return
	var gc := floori((pos.x - E_OX) / CELL)
	var gr := floori((pos.y - OY) / CELL)
	if gc >= 0 and gc < 10 and gr >= 0 and gr < 10:
		_cursor = Vector2i(gc, gr)
		_fire_player_at(gc, gr)


func _alive_ship_count(ships: Array) -> int:
	var n := 0
	for sh: Dictionary in ships:
		if not bool(sh["sunk"]): n += 1
	return n


func _draw_radar_grid(ox: float, show_ships: bool, grid: Array, shots: Array, ships: Array, last_shot: Vector2i, is_enemy: bool) -> void:
	var f := ConfigManager.get_ui_font()
	var grid_r := Rect2(ox, OY, CELL * 10, CELL * 10)
	draw_rect(Rect2(grid_r.position + Vector2(3, 5), grid_r.size), Color(0, 0, 0, 0.42))
	draw_bg_gradient(self, grid_r, Color(0.05, 0.22, 0.38), Color(0.03, 0.12, 0.24))
	# Subtle radar range rings
	var rc := grid_r.get_center()
	draw_arc(rc, 48.0, 0, TAU, 28, Color(0.20, 0.62, 0.85, 0.12), 1.0)
	draw_arc(rc, 96.0, 0, TAU, 36, Color(0.20, 0.62, 0.85, 0.12), 1.0)

	for i in range(10):
		draw_shadow_string(self, f, Vector2(ox + i * CELL + 8, OY - 8), char(65 + i), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.76, 0.90, 1.0))
		draw_shadow_string(self, f, Vector2(ox - 20, OY + i * CELL + 17), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.76, 0.90, 1.0))

	# Draw ship hulls (player fleet always; enemy unsunk ships revealed softly on defeat)
	if show_ships or game_over:
		for sh: Dictionary in ships:
			var cells: Array = sh["cells"]
			if cells.is_empty(): continue
			var p0: Vector2i = cells[0]
			var p1: Vector2i = cells[cells.size() - 1]
			var hull_r := Rect2(ox + float(mini(p0.x, p1.x)) * CELL + 3.0, OY + float(mini(p0.y, p1.y)) * CELL + 3.0, float(absi(p1.x - p0.x) + 1) * CELL - 6.0, float(absi(p1.y - p0.y) + 1) * CELL - 6.0)
			if show_ships:
				draw_bevel_rect(self, hull_r, Color(0.42, 0.50, 0.58), Color(0.74, 0.82, 0.90), 0.26)
				for cp: Vector2i in cells:
					draw_circle(Vector2(ox + (float(cp.x) + 0.5) * CELL, OY + (float(cp.y) + 0.5) * CELL), 3.4, Color(0.24, 0.30, 0.36))
			elif not bool(sh["sunk"]):
				draw_rect(hull_r, Color(0.95, 0.68, 0.22, 0.38))
				draw_rect(hull_r, Color(1.0, 0.80, 0.32, 0.85), false, 1.6)

	for r in range(10):
		for c in range(10):
			var sq := Rect2(ox + c * CELL, OY + r * CELL, CELL, CELL)
			draw_rect(sq, Color(0.20, 0.52, 0.76, 0.34), false, 1.0)
			var st := int(shots[r][c])
			if st == 1:
				draw_circle(sq.get_center(), 3.6, Color(0.55, 0.84, 1.0, 0.85))
				draw_arc(sq.get_center(), 6.0, 0, TAU, 12, Color(0.55, 0.84, 1.0, 0.28), 1.0)
			elif st == 2:
				draw_bevel_rect(self, sq.grow(-2.5), Color(0.88, 0.26, 0.12), Color(1.0, 0.72, 0.24), 0.24)
				draw_line(sq.position + Vector2(5, 5), sq.end - Vector2(5, 5), Color(1.0, 0.96, 0.48), 2.2)
				draw_line(Vector2(sq.end.x - 5, sq.position.y + 5), Vector2(sq.position.x + 5, sq.end.y - 5), Color(1.0, 0.96, 0.48), 2.2)
	for sh: Dictionary in ships:
		if bool(sh["sunk"]):
			for p: Vector2i in sh["cells"]:
				draw_rect(Rect2(ox + p.x * CELL + 1, OY + p.y * CELL + 1, CELL - 2, CELL - 2), Color(1.0, 0.24, 0.22), false, 2.2)

	if last_shot.x >= 0:
		var lsq := Rect2(ox + last_shot.x * CELL + 1.5, OY + last_shot.y * CELL + 1.5, CELL - 3, CELL - 3)
		draw_rect(lsq, Color(1.0, 0.92, 0.34, 0.92), false, 2.0)

	if is_enemy and _show_cursor and not game_over and _player_turn:
		var cc := Vector2(ox + (float(_cursor.x) + 0.5) * CELL, OY + (float(_cursor.y) + 0.5) * CELL)
		draw_rect(Rect2(ox + _cursor.x * CELL + 1, OY + _cursor.y * CELL + 1, CELL - 2, CELL - 2), Color(0.32, 0.98, 0.62, 0.92), false, 2.0)
		draw_line(cc + Vector2(-9, 0), cc + Vector2(9, 0), Color(0.32, 0.98, 0.62, 0.65), 1.2)
		draw_line(cc + Vector2(0, -9), cc + Vector2(0, 9), Color(0.32, 0.98, 0.62, 0.65), 1.2)

	draw_rect(grid_r, Color(0.84, 0.68, 0.28), false, 2.2)
	# Remaining fleet hull counter underneath each radar
	var alive_n := _alive_ship_count(ships)
	draw_shadow_string(self, f, Vector2(ox, OY + CELL * 10 + 18), "%d / %d" % [alive_n, ships.size()], HORIZONTAL_ALIGNMENT_RIGHT, CELL * 10, 12, Color(0.76, 0.92, 1.0) if show_ships else Color(1.0, 0.80, 0.48))


func _draw() -> void:
	draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.04, 0.11, 0.20), Color(0.02, 0.05, 0.10))
	draw_hud_bar(self, Rect2(0, 0, CANVAS_SIZE.x, 46), Color(0.06, 0.13, 0.22, 0.95), Color(0.03, 0.08, 0.15, 0.96), Color(0.84, 0.68, 0.28, 0.72))
	var f := ConfigManager.get_ui_font()
	draw_shadow_string(self, f, Vector2(P_OX, 31), ConfigManager.t("mg_bs_your_fleet", "ВАШ ФЛОТ"), HORIZONTAL_ALIGNMENT_CENTER, CELL * 10, 16, Color(0.86, 0.95, 1.0))
	draw_shadow_string(self, f, Vector2(E_OX, 31), ConfigManager.t("mg_bs_enemy_sea", "АКВАТОРІЯ ВОРОГА"), HORIZONTAL_ALIGNMENT_CENTER, CELL * 10, 16, Color(1.0, 0.82, 0.46))

	_draw_radar_grid(P_OX, true, _p_grid, _e_shots, _p_ships, _last_e_shot, false)
	_draw_radar_grid(E_OX, false, _e_grid, _p_shots, _e_ships, _last_p_shot, true)

	if not _started and not game_over:
		draw_ui_btn(self, BTN_SHUFFLE, ConfigManager.t("mg_bs_shuffle", "Перемішати флот"), true)
	draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.24)
	draw_game_over_banner(ConfigManager.t("mg_banner_restart", "%s — [R] Restart") % _banner)
