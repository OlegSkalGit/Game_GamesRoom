extends MinigameBase

const ROWS := 8
const COLS := 8
const CELL := 43.0
const OX := 52.0
const OY := 28.0
const SWAP_DUR := 0.11
const CLEAR_DUR := 0.34
const FALL_DUR := 0.20

const GEM_COLORS: Array[Color] = [
	Color(0.96, 0.22, 0.26), # Ruby
	Color(0.20, 0.58, 0.98), # Sapphire
	Color(0.20, 0.86, 0.42), # Emerald
	Color(0.98, 0.80, 0.14), # Topaz
	Color(0.76, 0.28, 0.96), # Amethyst
	Color(0.22, 0.90, 0.92)  # Diamond
]

var _grid: Array = []
var _sel: Vector2i = Vector2i(-1, -1)
var _cursor: Vector2i = Vector2i(3, 3)
var _moves_left: int = 24
var _level: int = 1
var _target: int = 800
var _combo: int = 0
var _sparks: Array[Dictionary] = []
var _shards: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _popups: Array[Dictionary] = []
var _anim_t: float = 0.0

var _anim_phase: String = "idle" # "idle", "swap", "swap_back", "clear", "fall"
var _phase_t: float = 0.0
var _swap_a: Vector2i = Vector2i(-1, -1)
var _swap_b: Vector2i = Vector2i(-1, -1)
var _clear_cells: Dictionary = {} # Vector2i -> gem kind
var _clear_runs: Array[Dictionary] = [] # {"a": Vector2i, "b": Vector2i, "col": Color}
var _shattered: bool = false
var _fall_dist: Dictionary = {} # Vector2i -> float row distance


func get_game_title() -> String:
	return ConfigManager.t("g_match3", "Самоцвіти")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_match3", "Миша або WASD + Пробіл — міняйте сусідні камені місцями | R — заново | Esc — вийти")


func reset_game() -> void:
	_level = 1
	_target = 800
	_moves_left = 24
	_sel = Vector2i(-1, -1)
	_cursor = Vector2i(3, 3)
	_combo = 0
	_clear_fx()
	_init_board()
	for _rtry in range(10):
		if _has_valid_move(): break
		_init_board()
	super.reset_game()
	status_changed.emit(ConfigManager.t("mg_m3_status", "Рівень %d  |  Ціль: %d  |  Ходів: %d") % [_level, _target, _moves_left])


func _clear_fx() -> void:
	_sparks.clear()
	_shards.clear()
	_rings.clear()
	_popups.clear()
	_anim_phase = "idle"
	_phase_t = 0.0
	_swap_a = Vector2i(-1, -1)
	_swap_b = Vector2i(-1, -1)
	_clear_cells.clear()
	_clear_runs.clear()
	_shattered = false
	_fall_dist.clear()


func _on_state_restored() -> void:
	_clear_fx()
	status_changed.emit(ConfigManager.t("mg_m3_status", "Рівень %d  |  Ціль: %d  |  Ходів: %d") % [_level, _target, _moves_left])


func _init_board() -> void:
	_grid = []
	for r in range(ROWS):
		var row: Array = []
		for c in range(COLS):
			var pick := randi() % GEM_COLORS.size()
			while (c >= 2 and int(row[c - 1]) == pick and int(row[c - 2]) == pick) or (r >= 2 and int(_grid[r - 1][c]) == pick and int(_grid[r - 2][c]) == pick):
				pick = (pick + 1) % GEM_COLORS.size()
			row.append(pick)
		_grid.append(row)


func _collect_match_data() -> Dictionary:
	var matched: Dictionary = {}
	var runs: Array[Dictionary] = []
	for r in range(ROWS):
		var run := 1
		for c in range(1, COLS):
			if int(_grid[r][c]) == int(_grid[r][c - 1]) and int(_grid[r][c]) >= 0:
				run += 1
			else:
				if run >= 3:
					runs.append({"a": Vector2i(c - run, r), "b": Vector2i(c - 1, r), "col": GEM_COLORS[int(_grid[r][c - 1]) % GEM_COLORS.size()]})
					for k in range(c - run, c):
						matched[Vector2i(k, r)] = true
				run = 1
		if run >= 3:
			runs.append({"a": Vector2i(COLS - run, r), "b": Vector2i(COLS - 1, r), "col": GEM_COLORS[int(_grid[r][COLS - 1]) % GEM_COLORS.size()]})
			for k in range(COLS - run, COLS):
				matched[Vector2i(k, r)] = true

	for c in range(COLS):
		var run := 1
		for r in range(1, ROWS):
			if int(_grid[r][c]) == int(_grid[r - 1][c]) and int(_grid[r][c]) >= 0:
				run += 1
			else:
				if run >= 3:
					runs.append({"a": Vector2i(c, r - run), "b": Vector2i(c, r - 1), "col": GEM_COLORS[int(_grid[r - 1][c]) % GEM_COLORS.size()]})
					for k in range(r - run, r):
						matched[Vector2i(c, k)] = true
				run = 1
		if run >= 3:
			runs.append({"a": Vector2i(c, ROWS - run), "b": Vector2i(c, ROWS - 1), "col": GEM_COLORS[int(_grid[ROWS - 1][c]) % GEM_COLORS.size()]})
			for k in range(ROWS - run, ROWS):
				matched[Vector2i(c, k)] = true

	var cells: Array[Vector2i] = []
	for k in matched.keys():
		cells.append(k)
	return {"cells": cells, "runs": runs}


func _find_matches() -> Array[Vector2i]:
	return _collect_match_data()["cells"]


func _cell_center(c: int, r: int) -> Vector2:
	return Vector2(OX + (float(c) + 0.5) * CELL, OY + (float(r) + 0.5) * CELL)


func _swap_grid(a: Vector2i, b: Vector2i) -> void:
	var tmp := int(_grid[a.y][a.x])
	_grid[a.y][a.x] = int(_grid[b.y][b.x])
	_grid[b.y][b.x] = tmp


func _try_swap(a: Vector2i, b: Vector2i) -> void:
	if game_over or _anim_phase != "idle":
		return
	if abs(a.x - b.x) + abs(a.y - b.y) != 1:
		return
	_swap_grid(a, b)
	_swap_a = a
	_swap_b = b
	_anim_phase = "swap"
	_phase_t = 0.0
	_sel = Vector2i(-1, -1)
	AudioSfx.play_switch()
	queue_redraw()


func _begin_clear(mdata: Dictionary) -> void:
	var m: Array[Vector2i] = mdata["cells"]
	_clear_runs = mdata["runs"]
	_clear_cells.clear()
	_combo += 1
	var bonus := (120 if m.size() >= 5 else (45 if m.size() == 4 else 0))
	var pts := m.size() * 25 * _combo + bonus
	add_score(pts)
	var sum_p := Vector2.ZERO
	for p: Vector2i in m:
		_clear_cells[p] = int(_grid[p.y][p.x])
		sum_p += _cell_center(p.x, p.y)
	_popups.append({"pos": sum_p / float(m.size()), "txt": "+%d" % pts + (" x%d!" % _combo if _combo > 1 else ""), "t": 0.78})
	AudioSfx.play_marble_pop(_combo)
	_anim_phase = "clear"
	_phase_t = 0.0
	_shattered = false
	queue_redraw()


func _spawn_shatter_fx() -> void:
	for pv in _clear_cells.keys():
		var p: Vector2i = pv
		var kind := int(_clear_cells[p])
		var gcol: Color = GEM_COLORS[kind % GEM_COLORS.size()]
		var cp := _cell_center(p.x, p.y)
		_rings.append({"pos": cp, "col": gcol, "t": 0.0, "dur": 0.30})
		for _s in range(8):
			var ang := randf() * TAU
			_sparks.append({"pos": cp, "vel": Vector2.from_angle(ang) * randf_range(50.0, 155.0), "col": gcol.lightened(0.35), "t": 0.36})
		for si in range(6):
			var ang := float(si) * TAU / 6.0 + randf_range(-0.25, 0.25)
			_shards.append({
				"pos": cp + Vector2.from_angle(ang) * 4.0,
				"vel": Vector2.from_angle(ang) * randf_range(65.0, 145.0) + Vector2(0, -35.0),
				"rot": randf() * TAU,
				"vrot": randf_range(-10.0, 10.0),
				"sz": randf_range(4.2, 6.8),
				"col": gcol.lightened(0.15) if si % 2 == 0 else gcol,
				"t": 0.36
			})


func _apply_clear_and_gravity() -> void:
	for pv in _clear_cells.keys():
		var p: Vector2i = pv
		_grid[p.y][p.x] = -1
	_clear_cells.clear()
	_clear_runs.clear()
	_fall_dist.clear()
	for c in range(COLS):
		var write_r := ROWS - 1
		for r in range(ROWS - 1, -1, -1):
			if int(_grid[r][c]) >= 0:
				_grid[write_r][c] = int(_grid[r][c])
				if write_r != r:
					_grid[r][c] = -1
					_fall_dist[Vector2i(c, write_r)] = float(write_r - r)
				write_r -= 1
		var spawn_above := write_r + 1
		while write_r >= 0:
			_grid[write_r][c] = randi() % GEM_COLORS.size()
			_fall_dist[Vector2i(c, write_r)] = float(spawn_above)
			write_r -= 1
	_anim_phase = "fall"
	_phase_t = 0.0
	queue_redraw()


func _finish_turn_checks() -> void:
	_anim_phase = "idle"
	if score >= _target:
		_level += 1
		_target += 700 + _level * 300
		_moves_left += 15
		AudioSfx.play_fanfare()
		_popups.append({"pos": Vector2(OX + 170, OY + 170), "txt": ConfigManager.t("mg_m3_lvl_pop", "РІВЕНЬ %d!") % _level, "t": 1.0})
	elif _moves_left <= 0:
		game_over = true
		AudioSfx.play_hit()

	var shuffled := false
	if not game_over and not _has_valid_move():
		_init_board()
		for _retry in range(10):
			if _has_valid_move(): break
			_init_board()
		shuffled = true

	if shuffled:
		status_changed.emit(ConfigManager.t("mg_reshuffled"))
	else:
		status_changed.emit(ConfigManager.t("mg_m3_status", "Рівень %d  |  Ціль: %d  |  Ходів: %d") % [_level, _target, _moves_left])
	queue_redraw()


func _has_valid_move() -> bool:
	for r in range(ROWS):
		for c in range(COLS):
			if c + 1 < COLS:
				var a := int(_grid[r][c])
				_grid[r][c] = int(_grid[r][c + 1])
				_grid[r][c + 1] = a
				var ok := not _find_matches().is_empty()
				_grid[r][c + 1] = int(_grid[r][c])
				_grid[r][c] = a
				if ok: return true
			if r + 1 < ROWS:
				var b := int(_grid[r][c])
				_grid[r][c] = int(_grid[r + 1][c])
				_grid[r + 1][c] = b
				var ok2 := not _find_matches().is_empty()
				_grid[r + 1][c] = int(_grid[r][c])
				_grid[r][c] = b
				if ok2: return true
	return false


func _select_cell(cell: Vector2i) -> void:
	if _anim_phase != "idle":
		return
	_cursor = cell
	if _sel == Vector2i(-1, -1):
		_sel = cell
		AudioSfx.play_ui_click()
	elif _sel == cell:
		_sel = Vector2i(-1, -1)
		AudioSfx.play_switch()
	elif abs(_sel.x - cell.x) + abs(_sel.y - cell.y) == 1:
		_try_swap(_sel, cell)
	else:
		_sel = cell
		AudioSfx.play_ui_click()
	queue_redraw()


func on_mouse_click(pos: Vector2) -> void:
	if game_over or _anim_phase != "idle":
		return
	var c := int((pos.x - OX) / CELL)
	var r := int((pos.y - OY) / CELL)
	if c >= 0 and c < COLS and r >= 0 and r < ROWS and pos.x >= OX and pos.y >= OY:
		_select_cell(Vector2i(c, r))


func on_key_pressed(phys_key: int) -> void:
	if game_over or _anim_phase != "idle":
		return
	if is_left_key(phys_key): _cursor.x = maxi(0, _cursor.x - 1)
	elif is_right_key(phys_key): _cursor.x = mini(COLS - 1, _cursor.x + 1)
	elif is_up_key(phys_key): _cursor.y = maxi(0, _cursor.y - 1)
	elif is_down_key(phys_key): _cursor.y = mini(ROWS - 1, _cursor.y + 1)
	elif is_action_key(phys_key):
		_select_cell(_cursor)
		return
	if _sel != Vector2i(-1, -1) and abs(_sel.x - _cursor.x) + abs(_sel.y - _cursor.y) == 1:
		_try_swap(_sel, _cursor)
	queue_redraw()


func step_game(delta: float) -> void:
	_anim_t += delta
	var dirty := false

	if _anim_phase == "swap":
		_phase_t = minf(1.0, _phase_t + delta / SWAP_DUR)
		dirty = true
		if _phase_t >= 1.0:
			var mdata := _collect_match_data()
			if (mdata["cells"] as Array).is_empty():
				_swap_grid(_swap_a, _swap_b)
				AudioSfx.play_hit()
				_anim_phase = "swap_back"
				_phase_t = 0.0
			else:
				_moves_left -= 1
				_combo = 0
				_begin_clear(mdata)
	elif _anim_phase == "swap_back":
		_phase_t = minf(1.0, _phase_t + delta / SWAP_DUR)
		dirty = true
		if _phase_t >= 1.0:
			_anim_phase = "idle"
	elif _anim_phase == "clear":
		_phase_t = minf(1.0, _phase_t + delta / CLEAR_DUR)
		dirty = true
		if _phase_t >= 0.36 and not _shattered:
			_shattered = true
			_spawn_shatter_fx()
		if _phase_t >= 1.0:
			_apply_clear_and_gravity()
	elif _anim_phase == "fall":
		_phase_t = minf(1.0, _phase_t + delta / FALL_DUR)
		dirty = true
		if _phase_t >= 1.0:
			_fall_dist.clear()
			var next_m := _collect_match_data()
			if not (next_m["cells"] as Array).is_empty():
				_begin_clear(next_m)
			else:
				_finish_turn_checks()

	for i in range(_rings.size() - 1, -1, -1):
		_rings[i]["t"] = float(_rings[i]["t"]) + delta
		dirty = true
		if float(_rings[i]["t"]) >= float(_rings[i]["dur"]):
			_rings.remove_at(i)
	for i in range(_shards.size() - 1, -1, -1):
		var sh: Dictionary = _shards[i]
		sh["t"] = float(sh["t"]) - delta
		sh["vel"] = (sh["vel"] as Vector2) + Vector2(0, 240.0) * delta
		sh["pos"] = (sh["pos"] as Vector2) + (sh["vel"] as Vector2) * delta
		sh["rot"] = float(sh["rot"]) + float(sh["vrot"]) * delta
		dirty = true
		if float(sh["t"]) <= 0.0:
			_shards.remove_at(i)
	for i in range(_sparks.size() - 1, -1, -1):
		_sparks[i]["t"] = float(_sparks[i]["t"]) - delta
		_sparks[i]["pos"] = (_sparks[i]["pos"] as Vector2) + (_sparks[i]["vel"] as Vector2) * delta
		dirty = true
		if float(_sparks[i]["t"]) <= 0.0:
			_sparks.remove_at(i)
	for i in range(_popups.size() - 1, -1, -1):
		_popups[i]["t"] = float(_popups[i]["t"]) - delta
		_popups[i]["pos"] = (_popups[i]["pos"] as Vector2) + Vector2(0, -30.0 * delta)
		dirty = true
		if float(_popups[i]["t"]) <= 0.0:
			_popups.remove_at(i)
	if dirty or _sel != Vector2i(-1, -1):
		queue_redraw()


func _draw_gem(center: Vector2, kind: int, scale: float = 1.0, alpha: float = 1.0, rot: float = 0.0, flash: float = 0.0) -> void:
	if scale <= 0.03 or alpha <= 0.02:
		return
	var base_c := GEM_COLORS[kind % GEM_COLORS.size()]
	var c := base_c.lerp(Color.WHITE, clampf(flash, 0.0, 0.85))
	c.a = alpha
	var hi_c := c.lightened(0.36)
	hi_c.a = alpha
	var rad := 15.0 * scale
	draw_circle(center + Vector2(2.0, 3.0) * scale, rad, Color(0, 0, 0, 0.35 * alpha))
	match kind % 6:
		0, 2:
			var pts := PackedVector2Array()
			for i in range(6):
				var a := rot + float(i) * TAU / 6.0 - PI * 0.5
				pts.append(center + Vector2.from_angle(a) * rad)
			draw_colored_polygon(pts, c)
			draw_colored_polygon(PackedVector2Array([pts[0], pts[1], center, pts[5]]), hi_c)
		1, 4:
			var pts2 := PackedVector2Array([
				center + Vector2(0, -rad).rotated(rot),
				center + Vector2(rad, 0).rotated(rot),
				center + Vector2(0, rad).rotated(rot),
				center + Vector2(-rad, 0).rotated(rot)
			])
			draw_colored_polygon(pts2, c)
			draw_colored_polygon(PackedVector2Array([pts2[0], pts2[1], center]), hi_c)
		_:
			draw_circle(center, rad - 1.0 * scale, c)
			draw_circle(center - Vector2(4, 4) * scale, 4.5 * scale, Color(1, 1, 1, 0.58 * alpha))
	draw_circle(center - Vector2(3, 4) * scale, 2.5 * scale, Color(1, 1, 1, 0.72 * alpha))


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.08, 0.09, 0.16), Color(0.03, 0.04, 0.08))
	var bw := float(COLS) * CELL
	draw_bevel_rect(self, Rect2(OX - 6, OY - 6, bw + 12, bw + 12), Color(0.13, 0.15, 0.23), Color(0.86, 0.68, 0.28), 0.28)

	for r in range(ROWS):
		for c in range(COLS):
			var cr := Rect2(OX + float(c) * CELL, OY + float(r) * CELL, CELL, CELL)
			var cell_col := Color(0.11, 0.13, 0.20) if (r + c) % 2 == 0 else Color(0.08, 0.10, 0.16)
			draw_rect(cr, cell_col)
			var gp := Vector2i(c, r)
			if _anim_phase == "clear" and _clear_cells.has(gp):
				var kind := int(_clear_cells[gp])
				var gc := GEM_COLORS[kind % GEM_COLORS.size()]
				var glow_a := sin(_phase_t * PI) * 0.65
				draw_rect(cr.grow(-1.5), Color(gc.r, gc.g, gc.b, glow_a * 0.55))
				draw_rect(cr.grow(-1.5), Color(1.0, 0.96, 0.72, glow_a), false, 2.2)

	# Draw connecting energy beams along matched horizontal/vertical runs
	if _anim_phase == "clear":
		var beam_t := _phase_t
		var beam_a := clampf(sin(beam_t * PI) * 1.15, 0.0, 1.0)
		var beam_w := lerpf(16.0, 3.0, beam_t)
		for run: Dictionary in _clear_runs:
			var pa := _cell_center((run["a"] as Vector2i).x, (run["a"] as Vector2i).y)
			var pb := _cell_center((run["b"] as Vector2i).x, (run["b"] as Vector2i).y)
			var rc: Color = run["col"]
			draw_line(pa, pb, Color(rc.r, rc.g, rc.b, beam_a * 0.50), beam_w)
			draw_line(pa, pb, Color(1.0, 0.98, 0.85, beam_a * 0.90), maxf(2.0, beam_w * 0.36))

	# Draw gems with swap, clear shatter, and gravity fall animations
	var smooth_swap := _phase_t * _phase_t * (3.0 - 2.0 * _phase_t)
	var fall_ease := 1.0 - pow(1.0 - _phase_t, 2.2)
	for r in range(ROWS):
		for c in range(COLS):
			var kind := int(_grid[r][c])
			if kind < 0:
				continue
			var gp := Vector2i(c, r)
			var center := _cell_center(c, r)
			var sc := 1.0
			var al := 1.0
			var rot := 0.0
			var flash := 0.0

			if _anim_phase == "swap":
				if gp == _swap_a:
					center = _cell_center(_swap_b.x, _swap_b.y).lerp(_cell_center(_swap_a.x, _swap_a.y), smooth_swap)
					sc = 1.0 + 0.14 * sin(_phase_t * PI)
				elif gp == _swap_b:
					center = _cell_center(_swap_a.x, _swap_a.y).lerp(_cell_center(_swap_b.x, _swap_b.y), smooth_swap)
					sc = 1.0 - 0.08 * sin(_phase_t * PI)
			elif _anim_phase == "swap_back":
				if gp == _swap_a:
					center = _cell_center(_swap_b.x, _swap_b.y).lerp(_cell_center(_swap_a.x, _swap_a.y), smooth_swap)
				elif gp == _swap_b:
					center = _cell_center(_swap_a.x, _swap_a.y).lerp(_cell_center(_swap_b.x, _swap_b.y), smooth_swap)
			elif _anim_phase == "clear" and _clear_cells.has(gp):
				if _phase_t < 0.36:
					var charge := _phase_t / 0.36
					sc = 1.0 + 0.28 * charge
					flash = charge * 0.80
					center += Vector2(sin(_phase_t * 95.0 + float(c)), cos(_phase_t * 85.0 + float(r))) * (2.0 * charge)
				else:
					var fade := (_phase_t - 0.36) / 0.64
					sc = lerpf(1.28, 0.0, fade)
					al = 1.0 - fade
					rot = fade * 1.8
					flash = 0.85 * (1.0 - fade)
			elif _anim_phase == "fall" and _fall_dist.has(gp):
				var drop_px := float(_fall_dist[gp]) * CELL * (1.0 - fall_ease)
				center.y -= drop_px

			_draw_gem(center, kind, sc, al, rot, flash)

	if _anim_phase == "idle":
		if _sel != Vector2i(-1, -1):
			var sr := Rect2(OX + float(_sel.x) * CELL + 2, OY + float(_sel.y) * CELL + 2, CELL - 4, CELL - 4)
			draw_rect(sr, Color(1.0, 0.90, 0.25), false, 3.0 + sin(_anim_t * 10.0) * 0.8)
		var cur_r := Rect2(OX + float(_cursor.x) * CELL + 3, OY + float(_cursor.y) * CELL + 3, CELL - 6, CELL - 6)
		draw_rect(cur_r, Color(0.55, 0.90, 1.0, 0.55), false, 1.6)

	for rg: Dictionary in _rings:
		var rt := float(rg["t"]) / float(rg["dur"])
		var rcol: Color = rg["col"]
		var rpos: Vector2 = rg["pos"]
		var rad := lerpf(8.0, 30.0, rt)
		var ra := (1.0 - rt) * 0.85
		draw_arc(rpos, rad, 0, TAU, 24, Color(rcol.r, rcol.g, rcol.b, ra), lerpf(3.2, 1.0, rt))
		var star_l := lerpf(20.0, 4.0, rt)
		draw_line(rpos - Vector2(star_l, 0), rpos + Vector2(star_l, 0), Color(1, 1, 1, ra), 2.0)
		draw_line(rpos - Vector2(0, star_l), rpos + Vector2(0, star_l), Color(1, 1, 1, ra), 2.0)

	for sh: Dictionary in _shards:
		var sa := clampf(float(sh["t"]) / 0.36, 0.0, 1.0)
		var scol: Color = sh["col"]
		scol.a = sa
		var sp: Vector2 = sh["pos"]
		var ssz := float(sh["sz"]) * (0.5 + 0.5 * sa)
		var srot := float(sh["rot"])
		draw_colored_polygon(PackedVector2Array([
			sp + Vector2(0, -ssz).rotated(srot),
			sp + Vector2(ssz * 0.85, ssz * 0.7).rotated(srot),
			sp + Vector2(-ssz * 0.85, ssz * 0.7).rotated(srot)
		]), scol)

	for sp in _sparks:
		var spa := clampf(float(sp["t"]) / 0.36, 0.0, 1.0)
		var spc: Color = sp["col"]
		spc.a = spa
		draw_circle(sp["pos"], 2.8 * (0.4 + 0.6 * spa), spc)

	for pp in _popups:
		var pa := clampf(float(pp["t"]) / 0.35, 0.0, 1.0)
		draw_shadow_string(self, f, pp["pos"] - Vector2(45, 0), str(pp["txt"]), HORIZONTAL_ALIGNMENT_CENTER, 90, 16, Color(1.0, 0.94, 0.36, pa))

	# Right Info Panel
	draw_bevel_rect(self, Rect2(416, 28, 204, 344), Color(0.10, 0.12, 0.18), Color(0.75, 0.60, 0.26), 0.24)
	draw_shadow_string(self, f, Vector2(426, 66), ConfigManager.t("mg_m3_hdr", "САМОЦВІТИ"), HORIZONTAL_ALIGNMENT_CENTER, 184, 22, Color(0.98, 0.84, 0.34))
	draw_shadow_string(self, f, Vector2(426, 114), ConfigManager.t("mg_m3_lvl_lbl", "Рівень: %d") % _level, HORIZONTAL_ALIGNMENT_CENTER, 184, 18, Color.WHITE)
	draw_shadow_string(self, f, Vector2(426, 152), ConfigManager.t("mg_m3_goal_lbl", "Ціль: %d") % _target, HORIZONTAL_ALIGNMENT_CENTER, 184, 16, Color(0.66, 0.92, 0.72))
	draw_shadow_string(self, f, Vector2(426, 194), ConfigManager.t("mg_m3_moves_lbl", "Ходів: %d") % _moves_left, HORIZONTAL_ALIGNMENT_CENTER, 184, 19, Color(0.98, 0.65, 0.28) if _moves_left <= 5 else Color(0.95, 0.90, 0.78))
	draw_string(f, Vector2(432, 260), ConfigManager.t("mg_m3_tip1", "Збирайте по 3+"), HORIZONTAL_ALIGNMENT_CENTER, 172, 14, Color(0.75, 0.80, 0.85))
	draw_string(f, Vector2(432, 282), ConfigManager.t("mg_m3_tip2", "однакових каменів"), HORIZONTAL_ALIGNMENT_CENTER, 172, 14, Color(0.75, 0.80, 0.85))
	draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.22)
	draw_game_over_banner()
