extends MinigameBase

const LEVELS: Array = [
	["#####", "#   #", "#.$@#", "#   #", "#####"],
	["#####", "# . #", "# $ #", "# @ #", "# $ #", "# . #", "#####"],
	["######", "#    #", "# #.@#", "#  $ #", "#  $.#", "#    #", "######"],
	["######", "# .. #", "# $$ #", "#  $.#", "#  @ #", "######"],
	["#######", "#  .  #", "# .$. #", "# $@$ #", "#  $  #", "#  .  #", "#######"],
	["  ###", "  #.#", "  # ####", "###$ $.#", "#. $@###", "####$#", "   #.#", "   ###"],
	["  #####", "###   #", "# $ # #", "# . @ #", "# $ # #", "#.#   #", "#######"],
	["#######", "#  .  #", "# .$. #", "#  $  #", "#  @  #", "#  $  #", "#     #", "#######"],
	["  ####", "###  #", "#  $ #", "#.#  #", "#. $@#", "#  $ #", "# .  #", "######"],
	[" #######", " #  .  #", " # #$# #", " #  $  #", "##.@. ##", "#  $  #", "#     #", "#######"],
	["########", "#   #  #", "# $ .  #", "# #$## #", "#  .@. #", "#   $  #", "#      #", "########"],
	["########", "#  #   #", "# .$ $ #", "#  # . #", "## ##  #", "#  @$. #", "#      #", "########"],
	["########", "#  ... #", "#  ##  #", "#      #", "# $$$  #", "#   @  #", "#      #", "########"],
	["########", "#  .   #", "# # ## #", "# $  . #", "# . $@ #", "#  $$. #", "#      #", "########"],
	["#######", "#.   .#", "# $ $ #", "#  @  #", "# $ $ #", "#.   .#", "#######"],
	["#########", "# . . . #", "# $#$#$ #", "# . @ . #", "#  $ $  #", "#       #", "#########"],
	["#######", "#  .  #", "# $#$ #", "#  .  #", "# $@. #", "#     #", "#######"],
	["#######", "#..   #", "# #$# #", "#  $@ #", "# .$  #", "#     #", "#######"],
	["#######", "#.    #", "# $#  #", "# .$@ #", "#  #  #", "#. $  #", "#######"],
	["#######", "# ... #", "#     #", "# $$$ #", "#  @  #", "#######"],
	["#######", "# . . #", "# $#$ #", "#  @  #", "# $#$ #", "# . . #", "#######"],
	[" ##### ", "#  .  #", "# #.# #", "# $ $ #", "#  $  #", "#  .@ #", " ##### "],
	["########", "#  ..  #", "#  $$  #", "# #..# #", "#  $$  #", "#   @  #", "########"],
	["########", "# .  . #", "# $##$ #", "#  @   #", "# $##$ #", "# .  . #", "########"],
	["########", "#.    .#", "# $##$ #", "#  .@  #", "# $  $ #", "# .    #", "########"],
	["#########", "#  . .  #", "# $# #$ #", "#   @   #", "# $# #$ #", "#  . .  #", "#########"],
	["########", "#  .   #", "# # #$ #", "#   @  #", "# #$#$ #", "#  . . #", "########"],
	["########", "# .  . #", "#  $$  #", "# #@ # #", "#  $$  #", "# .  . #", "########"],
	["#########", "#   .   #", "# #$ $# #", "# . @ . #", "# #$ $# #", "#   .   #", "#########"],
	["########", "# .  . #", "# $  $ #", "# #  # #", "# $  $ #", "# .@ . #", "########"],
	["########", "# $ .*.#", "#@## # #", "#$$    #", "# # ## #", "#.     #", "########"],
	["#########", "#.$     #", "# # # # #", "#@$    $#", "# # # # #", "#.*    .#", "#########"],
	["########", "#. . . #", "# $#$  #", "#   $@ #", "#  $#  #", "#  .   #", "########"],
	["#########", "#  ...  #", "#  $$$  #", "# ##@## #", "#   $   #", "#   .   #", "#########"],
	["########", "#  ..  #", "# #$## #", "# $    #", "#  @.  #", "#  $.$ #", "#      #", "########"],
	["#########", "# .   . #", "#  $#$  #", "#   @   #", "#  $#$  #", "# .   . #", "#########"]
]

var _lvl: int = 0
var _grid: Array = []
var _targets: Dictionary = {}
var _crates: Dictionary = {}
var _player: Vector2i = Vector2i.ZERO
var _face_dir: Vector2i = Vector2i(0, 1)
var _undo: Array = []
var _moves: int = 0
var _won: bool = false
var _solved_lvls: Dictionary = {}

const BTN_PREV := Rect2(148.0, 348.0, 96.0, 34.0)
const BTN_UNDO := Rect2(272.0, 348.0, 96.0, 34.0)
const BTN_NEXT := Rect2(396.0, 348.0, 96.0, 34.0)


func get_game_title() -> String:
	return ConfigManager.t("g_sokoban", "Комірник")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_sokoban", "WASD / Стрілки — штовхати ящики | Z — крок назад | N/P або PgUp/PgDn — рівень | R — спочатку")


func reset_game() -> void:
	_lvl = clampi(_lvl, 0, LEVELS.size() - 1)
	super.reset_game()
	_load_level(_lvl)


func _load_level(idx: int) -> void:
	_lvl = wrapi(idx, 0, LEVELS.size())
	var lines: Array = LEVELS[_lvl]
	_grid.clear()
	_targets.clear()
	_crates.clear()
	_undo.clear()
	_moves = 0
	_won = false
	_face_dir = Vector2i(0, 1)

	for y: int in range(lines.size()):
		var row_str := str(lines[y])
		var row_arr: Array = []
		for x: int in range(row_str.length()):
			var ch := row_str[x]
			var k := Vector2i(x, y)
			if ch == "#":
				row_arr.append("#")
			else:
				row_arr.append(" ")
				if ch == "." or ch == "*" or ch == "+":
					_targets[k] = true
				if ch == "$" or ch == "*":
					_crates[k] = true
				if ch == "@" or ch == "+":
					_player = k
		_grid.append(row_arr)
	_update_status()
	queue_redraw()


func _is_wall(p: Vector2i) -> bool:
	if p.y < 0 or p.y >= _grid.size():
		return true
	var row: Array = _grid[p.y]
	if p.x < 0 or p.x >= row.size():
		return true
	return str(row[p.x]) == "#"


func _move(d: Vector2i) -> void:
	if _won:
		return
	_face_dir = d
	var nxt := _player + d
	if _is_wall(nxt):
		AudioSfx.play_brick_bump()
		queue_redraw()
		return
	_undo.append({"p": _player, "c": _crates.duplicate(), "m": _moves})
	if _undo.size() > 80:
		_undo.remove_at(0)

	if _crates.has(nxt):
		var beyond := nxt + d
		if _is_wall(beyond) or _crates.has(beyond):
			_undo.pop_back()
			AudioSfx.play_brick_bump()
			queue_redraw()
			return
		_crates.erase(nxt)
		_crates[beyond] = true
		AudioSfx.play_puzzle_snap()
	else:
		AudioSfx.play_step("carpet")

	_player = nxt
	_moves += 1

	var all_on := true
	for tk: Vector2i in _targets.keys():
		if not _crates.has(tk):
			all_on = false
			break
	if all_on:
		_won = true
		_solved_lvls[_lvl] = true
		add_score(250)
		AudioSfx.play_fanfare()
	_update_status()
	queue_redraw()


func _update_status() -> void:
	if _won:
		status_changed.emit(ConfigManager.t("mg_sk_win_status", "Рівень %d/%d пройдено за %d ходів! Натисніть Пробіл / Далі") % [_lvl + 1, LEVELS.size(), _moves])
	else:
		status_changed.emit(ConfigManager.t("mg_sk_hud", "Комірник • Рівень %d/%d • Ходи: %d • Пройдено: %d/%d") % [_lvl + 1, LEVELS.size(), _moves, _solved_lvls.size(), LEVELS.size()])


func on_key_pressed(phys_key: int) -> void:
	if is_up_key(phys_key): _move(Vector2i(0, -1))
	elif is_down_key(phys_key): _move(Vector2i(0, 1))
	elif is_left_key(phys_key): _move(Vector2i(-1, 0))
	elif is_right_key(phys_key): _move(Vector2i(1, 0))
	elif is_action_key(phys_key):
		if _won:
			_load_level(_lvl + 1)
	else:
		match phys_key:
			KEY_Z, KEY_BACKSPACE: _do_undo()
			KEY_N, KEY_PAGEDOWN: _load_level(_lvl + 1)
			KEY_P, KEY_PAGEUP: _load_level(_lvl - 1)


func on_mouse_click(pos: Vector2) -> void:
	if BTN_PREV.has_point(pos):
		_load_level(_lvl - 1); AudioSfx.play_ui_click()
	elif BTN_UNDO.has_point(pos):
		_do_undo(); AudioSfx.play_ui_click()
	elif BTN_NEXT.has_point(pos):
		_load_level(_lvl + 1); AudioSfx.play_ui_click()


func _do_undo() -> void:
	if _won or _undo.is_empty():
		return
	var u: Dictionary = _undo.pop_back()
	_player = u["p"]
	_crates = u["c"]
	_moves = int(u["m"])
	_won = false
	_update_status()
	queue_redraw()


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	MinigameBase.draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.09, 0.12, 0.17), Color(0.04, 0.05, 0.08))
	var rows := _grid.size()
	var cols := 0
	for row: Array in _grid:
		cols = maxi(cols, row.size())
	var cell := minf(38.0, minf(560.0 / maxf(cols, 1), 278.0 / maxf(rows, 1)))
	var org := Vector2((CANVAS_SIZE.x - cols * cell) * 0.5, 36.0 + (296.0 - rows * cell) * 0.5)

	MinigameBase.draw_shadow_string(self, f, Vector2(20, 24), ConfigManager.t("mg_sk_top_hud", "Рівень %d / %d  |  Пройдено: %d/%d  |  Ходи: %d") % [_lvl + 1, LEVELS.size(), _solved_lvls.size(), LEVELS.size(), _moves], HORIZONTAL_ALIGNMENT_CENTER, 600, 14, Color(1.0, 0.86, 0.38))

	for y: int in range(rows):
		var row: Array = _grid[y]
		for x: int in range(row.size()):
			var k := Vector2i(x, y)
			var rect := Rect2(org + Vector2(float(x), float(y)) * cell, Vector2(cell, cell))
			if str(row[x]) == "#":
				MinigameBase.draw_bevel_rect(self, rect.grow(-1), Color(0.32, 0.37, 0.46), Color(0.18, 0.21, 0.28), 0.28)
			else:
				var checker := Color(0.15, 0.19, 0.25) if (x + y) % 2 == 0 else Color(0.13, 0.17, 0.22)
				draw_rect(rect, checker)
				if _targets.has(k):
					var c := rect.get_center()
					draw_circle(c, cell * 0.28, Color(0.20, 0.86, 0.50, 0.22))
					MinigameBase.draw_gloss_orb(self, c, cell * 0.15, Color(0.28, 0.94, 0.58), Vector2(1.0, 1.4))
				if _crates.has(k):
					var on_t := _targets.has(k)
					var cr := rect.grow(-4.0)
					draw_rect(Rect2(cr.position + Vector2(2, 3), cr.size), Color(0, 0, 0, 0.38))
					MinigameBase.draw_bevel_rect(self, cr, Color(0.22, 0.78, 0.42) if on_t else Color(0.72, 0.46, 0.18), Color(0.84, 1.0, 0.72) if on_t else Color(0.96, 0.78, 0.38), 0.26)
					draw_line(cr.position + Vector2(3, 3), cr.end - Vector2(3, 3), Color(0.14, 0.46, 0.24) if on_t else Color(0.42, 0.24, 0.08), 1.8)
					draw_line(Vector2(cr.end.x - 3, cr.position.y + 3), Vector2(cr.position.x + 3, cr.end.y - 3), Color(0.14, 0.46, 0.24) if on_t else Color(0.42, 0.24, 0.08), 1.8)
				if k == _player:
					var pc := rect.get_center()
					MinigameBase.draw_gloss_orb(self, pc, cell * 0.33, Color(0.20, 0.72, 0.98), Vector2(2.0, 2.5))
					draw_arc(pc, cell * 0.33, 0.0, TAU, 18, Color(0.82, 0.96, 1.0), 1.6)
					var look := Vector2(_face_dir) * (cell * 0.12)
					draw_circle(pc + look + Vector2(-look.y, look.x) * 0.45, cell * 0.08, Color.WHITE)
					draw_circle(pc + look - Vector2(-look.y, look.x) * 0.45, cell * 0.08, Color.WHITE)

	MinigameBase.draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.24)
	if _won:
		MinigameBase.draw_bevel_rect(self, Rect2(130, 148, 380, 48), Color(0.10, 0.42, 0.20, 0.94), Color(0.42, 0.98, 0.56), 0.24)
		MinigameBase.draw_shadow_string(self, f, Vector2(140, 178), ConfigManager.t("mg_sk_win_banner", "РІВЕНЬ ПРОЙДЕНО! [Пробіл] — далі"), HORIZONTAL_ALIGNMENT_CENTER, 360, 16, Color.WHITE)

	MinigameBase.draw_ui_btn(self, BTN_PREV, ConfigManager.t("mg_prev", "◀ Попер."), true)
	MinigameBase.draw_ui_btn(self, BTN_UNDO, ConfigManager.t("mg_undo_z", "Назад [Z]"), not _undo.is_empty(), Color(0.32, 0.82, 0.96))
	MinigameBase.draw_ui_btn(self, BTN_NEXT, ConfigManager.t("mg_next", "Наст. ▶"), true, Color(0.32, 0.92, 0.48) if _won else Color(0.85, 0.68, 0.28))
