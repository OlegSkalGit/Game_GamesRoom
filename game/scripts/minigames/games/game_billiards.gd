extends MinigameBase

const TOTAL_LEVELS := 12
const TABLE_RECT := Rect2(56.0, 56.0, 528.0, 290.0)
const POCKET_RAD := 16.5
const BALL_RAD := 9.8
const POCKETS := [
	Vector2(62.0, 62.0),
	Vector2(320.0, 56.0),
	Vector2(578.0, 62.0),
	Vector2(62.0, 340.0),
	Vector2(320.0, 346.0),
	Vector2(578.0, 340.0)
]

const BTN_PREV := Rect2(14.0, 5.0, 80.0, 24.0)
const BTN_NEXT := Rect2(546.0, 5.0, 80.0, 24.0)

var _two_player: bool = false
var _kb_power: float = 560.0
var _winner_2p: int = 0

# Curated Trick-Shot & Clear Levels (1-10) + Full 8-Ball Racks (11-12)
# Types: 0=cue, 1..7=solid, 8=8-ball, 9..15=stripe
const LEVELS := [
	{"name": "Прямий удар", "shots": 3, "balls": [{"t": 0, "p": [180, 200]}, {"t": 1, "p": [410, 200]}, {"t": 8, "p": [510, 110]}]},
	{"name": "Три кулі", "shots": 4, "balls": [{"t": 0, "p": [150, 200]}, {"t": 2, "p": [320, 130]}, {"t": 3, "p": [320, 270]}, {"t": 8, "p": [500, 200]}]},
	{"name": "Кутова комбінація", "shots": 5, "balls": [{"t": 0, "p": [140, 280]}, {"t": 1, "p": [280, 180]}, {"t": 4, "p": [440, 120]}, {"t": 5, "p": [480, 280]}, {"t": 8, "p": [540, 96]}]},
	{"name": "Діамантовий ромб", "shots": 5, "balls": [{"t": 0, "p": [160, 200]}, {"t": 1, "p": [360, 165]}, {"t": 2, "p": [360, 235]}, {"t": 3, "p": [410, 200]}, {"t": 6, "p": [320, 96]}, {"t": 8, "p": [520, 200]}]},
	{"name": "Коридор бортів", "shots": 6, "balls": [{"t": 0, "p": [130, 120]}, {"t": 1, "p": [250, 110]}, {"t": 2, "p": [390, 110]}, {"t": 3, "p": [250, 290]}, {"t": 4, "p": [440, 290]}, {"t": 8, "p": [535, 200]}]},
	{"name": "Трикутник 6", "shots": 6, "balls": [{"t": 0, "p": [165, 200]}, {"t": 1, "p": [380, 200]}, {"t": 2, "p": [400, 188]}, {"t": 3, "p": [400, 212]}, {"t": 4, "p": [420, 176]}, {"t": 8, "p": [420, 200]}, {"t": 5, "p": [420, 224]}]},
	{"name": "Перехрестя", "shots": 7, "balls": [{"t": 0, "p": [170, 200]}, {"t": 1, "p": [320, 140]}, {"t": 2, "p": [320, 260]}, {"t": 3, "p": [260, 200]}, {"t": 4, "p": [440, 130]}, {"t": 5, "p": [440, 270]}, {"t": 8, "p": [525, 200]}]},
	{"name": "Снайперський брейк", "shots": 7, "balls": [{"t": 0, "p": [140, 200]}, {"t": 1, "p": [380, 200]}, {"t": 2, "p": [399, 189]}, {"t": 3, "p": [399, 211]}, {"t": 4, "p": [418, 178]}, {"t": 8, "p": [418, 200]}, {"t": 5, "p": [418, 222]}, {"t": 6, "p": [437, 167]}, {"t": 7, "p": [437, 233]}]},
	{"name": "Подвійна лінія", "shots": 8, "balls": [{"t": 0, "p": [130, 200]}, {"t": 1, "p": [240, 130]}, {"t": 2, "p": [240, 270]}, {"t": 3, "p": [340, 130]}, {"t": 4, "p": [340, 270]}, {"t": 5, "p": [460, 130]}, {"t": 6, "p": [460, 270]}, {"t": 8, "p": [515, 200]}]},
	{"name": "Повний трикутник (9 куль)", "shots": 10, "balls": [{"t": 0, "p": [165, 200]}, {"t": 1, "p": [390, 200]}, {"t": 2, "p": [409, 189]}, {"t": 3, "p": [409, 211]}, {"t": 4, "p": [428, 178]}, {"t": 8, "p": [428, 200]}, {"t": 5, "p": [428, 222]}, {"t": 6, "p": [447, 167]}, {"t": 7, "p": [447, 189]}, {"t": 9, "p": [447, 211]}, {"t": 10, "p": [447, 233]}]},
	{"name": "Класика 8-Ball (AI Новачок)", "shots": 99, "rack": true, "ai": 1},
	{"name": "Турнір 8-Ball (AI Майстер)", "shots": 99, "rack": true, "ai": 2}
]

const BALL_PALETTE := [
	Color(0.96, 0.96, 0.94), # 0 Cue
	Color(0.96, 0.80, 0.14), # 1
	Color(0.18, 0.44, 0.92), # 2
	Color(0.90, 0.18, 0.18), # 3
	Color(0.48, 0.18, 0.72), # 4
	Color(0.96, 0.46, 0.14), # 5
	Color(0.14, 0.62, 0.28), # 6
	Color(0.56, 0.12, 0.16), # 7
	Color(0.10, 0.10, 0.12), # 8 Eight ball
	Color(0.96, 0.80, 0.14),
	Color(0.18, 0.44, 0.92),
	Color(0.90, 0.18, 0.18),
	Color(0.48, 0.18, 0.72),
	Color(0.96, 0.46, 0.14),
	Color(0.14, 0.62, 0.28),
	Color(0.56, 0.12, 0.16)
]

var _lvl: int = 1
var _balls: Array = [] # {"t": int, "p": Vector2, "v": Vector2, "alive": bool}
var _aim_pos: Vector2 = Vector2(400.0, 200.0)
var _pulling: bool = false
var _pull_power: float = 0.0
var _shots_left: int = 5
var _moving: bool = false
var _ball_in_hand: bool = false
var _player_group: int = 0 # 0=unset, 1=solids(1-7), 2=stripes(9-15) (vs AI on rack levels)
var _player_turn: bool = true
var _ai_wait: float = 0.0
var _potted_this_turn: Array = []
var _scratch_this_turn: bool = false
var _won_stage: bool = false
var _solved_lvls: Dictionary = {}


func get_game_title() -> String:
	return ConfigManager.t("g_billiards", "Більярд")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_bl_hint", "Миша — приціл | Затиснути ЛКМ або Пробіл — удар | Куля в руці: клік по столу | PgUp/PgDn — рівень")


func set_two_player(enabled: bool) -> void:
	if enabled and not _two_player and _lvl < 11:
		_lvl = 11
	super.set_two_player(enabled)


func reset_game() -> void:
	_lvl = clampi(_lvl, 1, TOTAL_LEVELS)
	_load_level(_lvl)
	super.reset_game()


func _load_level(lv: int) -> void:
	_lvl = clampi(lv, 1, TOTAL_LEVELS)
	_balls.clear()
	_pulling = false
	_pull_power = 0.0
	_moving = false
	_ball_in_hand = false
	_player_group = 0
	_player_turn = true
	_ai_wait = 0.0
	_potted_this_turn.clear()
	_scratch_this_turn = false
	_won_stage = false
	_winner_2p = 0
	game_over = false
	var spec: Dictionary = LEVELS[_lvl - 1]
	_shots_left = int(spec.get("shots", 10))
	if bool(spec.get("rack", false)):
		_balls.append({"t": 0, "p": Vector2(180.0, 200.0), "v": Vector2.ZERO, "alive": true})
		var order := [1, 9, 2, 10, 8, 3, 11, 4, 12, 5, 13, 6, 14, 7, 15]
		var idx := 0
		var dx := BALL_RAD * 1.76
		var dy := BALL_RAD * 2.04
		for col in range(5):
			for row in range(col + 1):
				var bx := 420.0 + float(col) * dx
				var by := 200.0 + (float(row) - float(col) * 0.5) * dy
				_balls.append({"t": order[idx], "p": Vector2(bx, by), "v": Vector2.ZERO, "alive": true})
				idx += 1
		status_changed.emit(ConfigManager.t("mg_bl_rack_start", "8-Ball Партія (%d/%d): розбий піраміду! Забий свою групу та 8-ку!") % [_lvl, TOTAL_LEVELS])
	else:
		_player_group = 0 # Trick-shot levels: pot all target balls (1..7, 9..15) before 8-ball
		for b: Dictionary in spec["balls"]:
			var pt: Array = b["p"]
			_balls.append({"t": int(b["t"]), "p": Vector2(float(pt[0]), float(pt[1])), "v": Vector2.ZERO, "alive": true})
		status_changed.emit(ConfigManager.t("mg_bl_puzzle_start", "Рівень %d/%d «%s»: забий кулі та 8-ку за %d удар(ів)!") % [_lvl, TOTAL_LEVELS, ConfigManager.t("mg_bl_lvl_%d" % _lvl, str(spec["name"])), _shots_left])
	queue_redraw()


func _cue_idx() -> int:
	for i in range(_balls.size()):
		if int(_balls[i]["t"]) == 0:
			return i
	return -1


func _remaining_targets(for_group: int) -> int:
	var cnt := 0
	for b in _balls:
		if not bool(b["alive"]): continue
		var t := int(b["t"])
		if t == 0 or t == 8: continue
		if for_group == 0:
			cnt += 1
		elif for_group == 1 and t >= 1 and t <= 7:
			cnt += 1
		elif for_group == 2 and t >= 9 and t <= 15:
			cnt += 1
	return cnt


func _shoot(dir: Vector2, power: float) -> void:
	if _moving or _won_stage or game_over:
		return
	var ci := _cue_idx()
	if ci < 0: return
	_balls[ci]["v"] = dir.normalized() * clampf(power, 90.0, 860.0)
	_moving = true
	_pulling = false
	_pull_power = 0.0
	_potted_this_turn.clear()
	_scratch_this_turn = false
	if _player_turn and not _two_player and _lvl <= 10:
		_shots_left -= 1
	AudioSfx.play_paddle_hit()


func _resolve_turn_end() -> void:
	var potted_8 := 8 in _potted_this_turn
	var is_duel := bool(LEVELS[_lvl - 1].get("rack", false))
	var turn_based := is_duel or _two_player
	var actor_group := _player_group if _player_turn else (0 if _player_group == 0 else (3 - _player_group))

	# Assign group on first non-8 pot in 8-Ball Duel
	if is_duel and _player_group == 0:
		for t in _potted_this_turn:
			var ti := int(t)
			if ti >= 1 and ti <= 7:
				_player_group = 1 if _player_turn else 2
				actor_group = 1 if _player_turn else 2
				break
			elif ti >= 9 and ti <= 15:
				_player_group = 2 if _player_turn else 1
				actor_group = 2 if _player_turn else 1
				break

	# Handle scratch (cue ball respawn as ball in hand)
	if _scratch_this_turn:
		var ci := _cue_idx()
		if ci >= 0:
			_balls[ci]["alive"] = true
			_balls[ci]["v"] = Vector2.ZERO
			_balls[ci]["p"] = Vector2(180.0, 200.0)
			_ball_in_hand = _player_turn or _two_player or not is_duel

	if potted_8:
		var had_own := _remaining_targets(actor_group) > 0
		# Check if actor cleared group BEFORE this turn ended (note remaining checks alive balls now; if no targets remain & no scratch, legal 8-ball!)
		if _scratch_this_turn or had_own:
			if _two_player:
				_winner_2p = 2 if _player_turn else 1
				game_over = true
				AudioSfx.play_fanfare()
				var k_f := "mg_bl_2p_foul_p1" if _player_turn else "mg_bl_2p_foul_p2"
				var def_f := "ФОЛ ГРАВЦЯ 1 НА 8-ЦІ! ПЕРЕМІГ ГРАВЕЦЬ 2!" if _player_turn else "ФОЛ ГРАВЦЯ 2 НА 8-ЦІ! ПЕРЕМІГ ГРАВЕЦЬ 1!"
				status_changed.emit(ConfigManager.t(k_f, def_f))
			elif _player_turn or not is_duel:
				game_over = true
				AudioSfx.play_hit()
				status_changed.emit(ConfigManager.t("mg_bl_foul8", "ФОЛ НА 8-ЦІ! Передчасне забиття чорної кулі. [R] — заново"))
			else:
				_won_stage = true
				_solved_lvls[_lvl] = true
				add_score(400)
				AudioSfx.play_fanfare()
				status_changed.emit(ConfigManager.t("mg_bl_ai_foul8", "AI сфолив на 8-ці! ПЕРЕМОГА!"))
		else:
			if _two_player:
				_winner_2p = 1 if _player_turn else 2
				game_over = true
				AudioSfx.play_fanfare()
				var k_w := "mg_p1_wins_title" if _player_turn else "mg_p2_wins_title"
				var def_w := "ПЕРЕМІГ ГРАВЕЦЬ 1!" if _player_turn else "ПЕРЕМІГ ГРАВЕЦЬ 2!"
				status_changed.emit(ConfigManager.t(k_w, def_w))
			elif _player_turn or not is_duel:
				_won_stage = true
				_solved_lvls[_lvl] = true
				add_score(250 + maxi(0, _shots_left) * 40)
				AudioSfx.play_fanfare()
				status_changed.emit(ConfigManager.t("mg_bl_clear8", "ЧІТКА 8-КА! Рівень %d пройдено! [PgDn] або «Наст.»") % _lvl)
			else:
				game_over = true
				AudioSfx.play_hit()
				status_changed.emit(ConfigManager.t("mg_bl_ai_win8", "AI забив 8-ку! [R] — реванш"))
		queue_redraw()
		return

	if not turn_based and _shots_left <= 0:
		game_over = true
		AudioSfx.play_hit()
		status_changed.emit(ConfigManager.t("mg_bl_no_shots", "Удари закінчились! [R] — повторити рівень"))
		queue_redraw()
		return

	var potted_own := false
	for t in _potted_this_turn:
		var ti := int(t)
		if actor_group == 0 and ti != 8: potted_own = true
		elif actor_group == 1 and ti >= 1 and ti <= 7: potted_own = true
		elif actor_group == 2 and ti >= 9 and ti <= 15: potted_own = true

	if turn_based:
		if _scratch_this_turn or not potted_own:
			_player_turn = not _player_turn
			_ball_in_hand = _scratch_this_turn
		if not _player_turn and not _two_player:
			_ai_wait = 0.65
			status_changed.emit(ConfigManager.t("mg_turn_ai", "Хід суперника AI..."))
		else:
			var bih := ConfigManager.t("mg_bl_ball_in_hand", "(Куля в руці: клік по столу)") if _ball_in_hand else ""
			if _two_player:
				var tk := "mg_bl_turn_p1" if _player_turn else "mg_bl_turn_p2"
				var tdef := "Хід Гравця 1! %s" if _player_turn else "Хід Гравця 2! %s"
				status_changed.emit(ConfigManager.t(tk, tdef) % bih)
			else:
				status_changed.emit(ConfigManager.t("mg_bl_your_turn", "Ваш хід! %s") % bih)
	else:
		status_changed.emit(ConfigManager.t("mg_bl_shots_rem", "Залишилось ударів: %d | Цільових куль: %d") % [_shots_left, _remaining_targets(actor_group)])
	queue_redraw()


func _ai_shoot() -> void:
	var ci := _cue_idx()
	if ci < 0: return
	var cue_p: Vector2 = _balls[ci]["p"]
	var ai_group := 0 if _player_group == 0 else (3 - _player_group)
	var rem := _remaining_targets(ai_group)
	var best_dir := Vector2.RIGHT
	var best_score := -99999.0
	for b in _balls:
		if not bool(b["alive"]): continue
		var t := int(b["t"])
		if t == 0: continue
		if rem > 0 and t == 8: continue
		if rem == 0 and t != 8: continue
		if ai_group == 1 and (t < 1 or t > 7): continue
		if ai_group == 2 and (t < 9 or t > 15): continue
		var bp: Vector2 = b["p"]
		for pk: Vector2 in POCKETS:
			var to_pk := (pk - bp).normalized()
			var ghost := bp - to_pk * (BALL_RAD * 2.0)
			var to_ghost := ghost - cue_p
			var align := to_ghost.normalized().dot(to_pk)
			if align > 0.25:
				var sc := align * 120.0 - bp.distance_to(pk) * 0.15
				if sc > best_score:
					best_score = sc
					best_dir = to_ghost.normalized()
	if _lvl == 11:
		best_dir = best_dir.rotated(randf_range(-0.08, 0.08))
	else:
		best_dir = best_dir.rotated(randf_range(-0.02, 0.02))
	_shoot(best_dir, clampf(480.0 + randf_range(-60, 120), 340.0, 680.0))


func _is_cue_spot_clear(ci: int, pos: Vector2) -> bool:
	for i in range(_balls.size()):
		if i != ci and bool(_balls[i]["alive"]) and pos.distance_to(_balls[i]["p"]) < BALL_RAD * 2.2:
			return false
	return true


func on_mouse_move(pos: Vector2) -> void:
	if not _player_turn and not _two_player:
		return
	_aim_pos = pos
	if _pulling and not _moving:
		var ci := _cue_idx()
		if ci >= 0:
			var cp: Vector2 = _balls[ci]["p"]
			_pull_power = clampf(cp.distance_to(pos) * 3.8, 120.0, 840.0)
	queue_redraw()


func on_mouse_click(pos: Vector2) -> void:
	if BTN_PREV.has_point(pos):
		_load_level(TOTAL_LEVELS if _lvl <= 1 else _lvl - 1); AudioSfx.play_ui_click(); return
	if BTN_NEXT.has_point(pos):
		_load_level(1 if _lvl >= TOTAL_LEVELS else _lvl + 1); AudioSfx.play_ui_click(); return
	if _moving or _won_stage or game_over or (not _player_turn and not _two_player):
		return
	var ci := _cue_idx()
	if ci < 0: return
	if _ball_in_hand:
		var clamped := Vector2(
			clampf(pos.x, TABLE_RECT.position.x + BALL_RAD + 2.0, TABLE_RECT.end.x - BALL_RAD - 2.0),
			clampf(pos.y, TABLE_RECT.position.y + BALL_RAD + 2.0, TABLE_RECT.end.y - BALL_RAD - 2.0)
		)
		if _is_cue_spot_clear(ci, clamped):
			_balls[ci]["p"] = clamped
			_ball_in_hand = false
			AudioSfx.play_switch()
			queue_redraw()
		return
	_aim_pos = pos
	_pulling = true
	_pull_power = clampf((_balls[ci]["p"] as Vector2).distance_to(pos) * 3.8, 140.0, 820.0)


func on_mouse_release(_pos: Vector2) -> void:
	if _pulling and not _moving and not _won_stage and not game_over and (_player_turn or _two_player):
		var ci := _cue_idx()
		if ci >= 0:
			var d := _aim_pos - (_balls[ci]["p"] as Vector2)
			if d.length() < 4.0: d = Vector2.RIGHT
			_shoot(d, _pull_power)
	_pulling = false


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEUP: _load_level(TOTAL_LEVELS if _lvl <= 1 else _lvl - 1); return
	if phys_key == KEY_PAGEDOWN: _load_level(1 if _lvl >= TOTAL_LEVELS else _lvl + 1); return
	if _moving or _won_stage or game_over or (not _player_turn and not _two_player):
		return
	var active_p := 1 if (_two_player and not _player_turn) else 0
	if is_player_action_key(phys_key, active_p, _two_player):
		var ci := _cue_idx()
		if ci >= 0:
			if _ball_in_hand:
				if _is_cue_spot_clear(ci, _balls[ci]["p"]):
					_ball_in_hand = false
					AudioSfx.play_switch()
					queue_redraw()
				return
			var d := _aim_pos - (_balls[ci]["p"] as Vector2)
			if d.length() < 4.0: d = Vector2.RIGHT
			_shoot(d, _kb_power)


func step_game(delta: float) -> void:
	if not _player_turn and not _two_player and not _moving and not _won_stage and not game_over:
		_ai_wait -= delta
		if _ai_wait <= 0.0:
			_ai_shoot()
		return
	if not _moving and not _won_stage and not game_over and (_player_turn or _two_player):
		var active_p := 1 if (_two_player and not _player_turn) else 0
		var mv := get_move_vec(active_p, _two_player)
		if mv != Vector2.ZERO:
			var ci := _cue_idx()
			if ci >= 0:
				var cp: Vector2 = _balls[ci]["p"]
				if _ball_in_hand:
					cp += mv.normalized() * 190.0 * delta
					cp.x = clampf(cp.x, TABLE_RECT.position.x + BALL_RAD + 2.0, TABLE_RECT.end.x - BALL_RAD - 2.0)
					cp.y = clampf(cp.y, TABLE_RECT.position.y + BALL_RAD + 2.0, TABLE_RECT.end.y - BALL_RAD - 2.0)
					_balls[ci]["p"] = cp
				else:
					var d := _aim_pos - cp
					var ang := d.angle() if d.length_squared() > 1.0 else 0.0
					ang += mv.x * 1.9 * delta
					_aim_pos = cp + Vector2.from_angle(ang) * 145.0
					_kb_power = clampf(_kb_power - mv.y * 340.0 * delta, 160.0, 840.0)
				queue_redraw()
	if not _moving:
		return

	var steps := 4
	var sub_dt := delta / float(steps)
	for _s in range(steps):
		for b in _balls:
			if not bool(b["alive"]): continue
			var p: Vector2 = b["p"]
			var v: Vector2 = b["v"]
			p += v * sub_dt
			v *= pow(0.32, sub_dt)
			if v.length() < 8.0: v = Vector2.ZERO
			# Pockets check
			var potted := false
			for pk: Vector2 in POCKETS:
				if p.distance_to(pk) <= POCKET_RAD:
					potted = true
					break
			if potted:
				b["v"] = Vector2.ZERO
				if int(b["t"]) == 0:
					b["alive"] = false
					_scratch_this_turn = true
				else:
					b["alive"] = false
					_potted_this_turn.append(int(b["t"]))
					add_score(60)
				AudioSfx.play_goal()
				continue
			# Cushion rails
			if p.x < TABLE_RECT.position.x + BALL_RAD:
				p.x = TABLE_RECT.position.x + BALL_RAD; v.x = absf(v.x) * 0.86; AudioSfx.play_ricochet()
			elif p.x > TABLE_RECT.end.x - BALL_RAD:
				p.x = TABLE_RECT.end.x - BALL_RAD; v.x = -absf(v.x) * 0.86; AudioSfx.play_ricochet()
			if p.y < TABLE_RECT.position.y + BALL_RAD:
				p.y = TABLE_RECT.position.y + BALL_RAD; v.y = absf(v.y) * 0.86; AudioSfx.play_ricochet()
			elif p.y > TABLE_RECT.end.y - BALL_RAD:
				p.y = TABLE_RECT.end.y - BALL_RAD; v.y = -absf(v.y) * 0.86; AudioSfx.play_ricochet()
			b["p"] = p
			b["v"] = v

		# Elastic ball-to-ball collisions
		for i in range(_balls.size()):
			if not bool(_balls[i]["alive"]): continue
			for j in range(i + 1, _balls.size()):
				if not bool(_balls[j]["alive"]): continue
				var p1: Vector2 = _balls[i]["p"]
				var p2: Vector2 = _balls[j]["p"]
				var d := p2 - p1
				var dist := d.length()
				if dist < BALL_RAD * 2.0 and dist > 0.001:
					var n := d / dist
					var overlap := BALL_RAD * 2.0 - dist
					p1 -= n * overlap * 0.5
					p2 += n * overlap * 0.5
					var v1: Vector2 = _balls[i]["v"]
					var v2: Vector2 = _balls[j]["v"]
					var rel := (v1 - v2).dot(n)
					if rel > 0.0:
						v1 -= n * rel * 0.96
						v2 += n * rel * 0.96
						AudioSfx.play_brick_bump()
					_balls[i]["p"] = p1; _balls[i]["v"] = v1
					_balls[j]["p"] = p2; _balls[j]["v"] = v2

	var any_fast := false
	for b in _balls:
		if bool(b["alive"]) and (b["v"] as Vector2).length() > 1.0:
			any_fast = true; break
	if not any_fast:
		_moving = false
		_resolve_turn_end()
	queue_redraw()


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	draw_rect(Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.05, 0.07, 0.09))

	# Outer walnut frame + golden diamonds
	draw_rect(TABLE_RECT.grow(20.0), Color(0.30, 0.16, 0.08))
	draw_rect(TABLE_RECT.grow(20.0), Color(0.84, 0.68, 0.28), false, 2.5)
	draw_rect(TABLE_RECT, Color(0.07, 0.42, 0.22))
	draw_line(Vector2(180, TABLE_RECT.position.y), Vector2(180, TABLE_RECT.end.y), Color(1, 1, 1, 0.18), 1.5)
	draw_circle(Vector2(420, 200), 3.0, Color(1, 1, 1, 0.35))

	for pk: Vector2 in POCKETS:
		draw_circle(pk, POCKET_RAD, Color(0.03, 0.03, 0.04))
		draw_circle(pk, POCKET_RAD + 1.5, Color(0.76, 0.60, 0.24), false, 2.0)

	for b in _balls:
		if not bool(b["alive"]): continue
		var p: Vector2 = b["p"]
		var t := int(b["t"])
		var col: Color = BALL_PALETTE[t % BALL_PALETTE.size()]
		draw_circle(p + Vector2(2, 2.5), BALL_RAD, Color(0, 0, 0, 0.38))
		draw_circle(p, BALL_RAD, col)
		if t >= 9:
			draw_rect(Rect2(p - Vector2(BALL_RAD * 0.85, 3.8), Vector2(BALL_RAD * 1.7, 7.6)), Color.WHITE)
		if t != 0:
			draw_circle(p, 4.4, Color.WHITE)
			draw_string(f, p + Vector2(-4.5, 3.2), str(t), HORIZONTAL_ALIGNMENT_CENTER, 9, 8, Color.BLACK)

	# Aim guide & cue stick
	if not _moving and not _won_stage and not game_over and (_player_turn or _two_player):
		var ci := _cue_idx()
		if ci >= 0:
			var cp: Vector2 = _balls[ci]["p"]
			var dir := _aim_pos - cp
			if dir.length() > 3.0:
				var u := dir.normalized()
				draw_line(cp, cp + u * 210.0, Color(1.0, 1.0, 1.0, 0.40), 1.5)
				var disp_pwr := _pull_power if _pulling else _kb_power
				var back_off := 16.0 + (disp_pwr / 840.0) * 46.0 if (_pulling or not is_equal_approx(_kb_power, 560.0)) else 18.0
				draw_line(cp - u * back_off, cp - u * (back_off + 125.0), Color(0.84, 0.66, 0.36) if _player_turn else Color(0.76, 0.44, 0.36), 5.0)
				draw_line(cp - u * back_off, cp - u * (back_off + 14.0), Color(0.22, 0.66, 0.92) if _player_turn else Color(0.96, 0.36, 0.34), 5.0)

	# Top HUD bar (kept strictly above the walnut rail at y=36)
	var fit_fsz := func(txt: String, max_w: float) -> int:
		var sz := 13
		if f != null:
			while sz > 9 and f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > max_w:
				sz -= 1
		return sz
	var lvl_txt := ConfigManager.t("mg_bl_lvl_hdr", "Рівень %d/%d: %s") % [_lvl, TOTAL_LEVELS, ConfigManager.t("mg_bl_lvl_%d" % _lvl, str(LEVELS[_lvl - 1]["name"]))]
	draw_string(f, Vector2(102, 22), lvl_txt, HORIZONTAL_ALIGNMENT_LEFT, 312, fit_fsz.call(lvl_txt, 312.0), Color(1.0, 0.86, 0.38))
	var active_grp := _player_group if (_player_turn or not _two_player or _player_group == 0) else (3 - _player_group)
	var grp_str := ConfigManager.t("mg_bl_grp_any", "Усі") if active_grp == 0 else (ConfigManager.t("mg_bl_grp_solids", "Цілі") if active_grp == 1 else ConfigManager.t("mg_bl_grp_stripes", "Смугасті"))
	var right_info := ""
	if _two_player:
		right_info = "%s: %s" % [ConfigManager.t("mg_p1_label", "Гр.1") if _player_turn else ConfigManager.t("mg_p2_label", "Гр.2"), grp_str]
	else:
		right_info = (ConfigManager.t("mg_bl_shots", "Удари: %d") % _shots_left) if _lvl <= 10 else (ConfigManager.t("mg_bl_group", "Група: %s") % grp_str)
	draw_string(f, Vector2(420, 22), right_info, HORIZONTAL_ALIGNMENT_RIGHT, 118, fit_fsz.call(right_info, 118.0), Color(0.36, 0.92, 1.0) if _player_turn else Color(1.0, 0.56, 0.36))
	draw_ui_btn(self, BTN_PREV, ConfigManager.t("mg_prev", "◀ Попер."), true, Color(0.82, 0.66, 0.28))
	draw_ui_btn(self, BTN_NEXT, ConfigManager.t("mg_next", "Наст. ▶"), true, Color(0.28, 0.86, 0.56) if _won_stage else Color(0.82, 0.66, 0.28))

	if _won_stage:
		draw_rect(Rect2(130, 368, 380, 26), Color(0.10, 0.44, 0.20, 0.92))
		draw_string(f, Vector2(130, 386), ConfigManager.t("mg_victory_next", "ПЕРЕМОГА! Натисніть «Наст. ▶» або [PgDn]"), HORIZONTAL_ALIGNMENT_CENTER, 380, 13, Color.WHITE)
	elif game_over:
		if _winner_2p > 0:
			var ov := ConfigManager.t("mg_p1_wins_title", "ПЕРЕМІГ ГРАВЕЦЬ 1!") if _winner_2p == 1 else ConfigManager.t("mg_p2_wins_title", "ПЕРЕМІГ ГРАВЕЦЬ 2!")
			draw_game_over_banner(ConfigManager.t("mg_banner_restart", "%s — [R] Restart") % ov)
		else:
			draw_game_over_banner()
