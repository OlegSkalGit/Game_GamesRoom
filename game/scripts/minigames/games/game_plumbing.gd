extends MinigameBase

# Класичний «Водопровід» (Pipe Rotation Puzzle):
# Обертайте ділянки труб (пряма, коліно, трійник, хрестовина), щоб пустити воду
# від Насоса (Крана) до всіх Зливів без жодного протікання у вільні кінці або в каміння.

enum {
	KIND_EMPTY = 0,
	KIND_BLOCK = 1,
	KIND_STRAIGHT = 2,
	KIND_BEND = 3,
	KIND_TEE = 4,
	KIND_CROSS = 5,
	KIND_SOURCE = 6,
	KIND_DRAIN = 7,
}

const DIR_N := 1
const DIR_E := 2
const DIR_S := 4
const DIR_W := 8
const DIR_BITS: Array[int] = [DIR_N, DIR_E, DIR_S, DIR_W]
const OPP_BITS: Array[int] = [DIR_S, DIR_W, DIR_N, DIR_E]
const DX: Array[int] = [0, 1, 0, -1]
const DY: Array[int] = [-1, 0, 1, 0]

const TOTAL_LEVELS := 40
const BOARD_ORIGIN := Vector2(28.0, 22.0)
const BOARD_PX := 352.0
const BTN_HINT := Rect2(404.0, 224.0, 212.0, 32.0)
const BTN_RESET := Rect2(404.0, 266.0, 212.0, 32.0)
const BTN_PREV := Rect2(404.0, 308.0, 102.0, 32.0)
const BTN_NEXT := Rect2(514.0, 308.0, 102.0, 32.0)

static var _levels_cache: Array[Dictionary] = []

var _lvl_idx: int = 0
var _n: int = 5
var _types: Array = []          # n*n ints (KIND_*)
var _fixed_masks: Array = []    # n*n ints (base or source/drain bitmask)
var _rots: Array = []           # n*n ints (current 0..3 rotation)
var _sol_rots: Array = []       # n*n ints (verified solution rotations)
var _water: Dictionary = {}     # idx -> true if reached from pump
var _leak_edges: Array = []     # [{"cell": idx, "dir": d}]
var _drains_total: int = 1
var _drains_fed: int = 0
var _moves: int = 0
var _par_moves: int = 10
var _solved: bool = false
var _solved_lvls: Dictionary = {}
var _cursor := Vector2i(0, 0)
var _hint_cell: int = -1
var _hint_t: float = 0.0
var _anim_t: float = 0.0
var _rot_anim: Dictionary = {} # cell_idx -> residual angle in radians for smooth pipe twist


static func _rot_mask(mask: int, rot: int) -> int:
	var r := posmod(rot, 4)
	if r == 0:
		return mask & 15
	return ((mask << r) | (mask >> (4 - r))) & 15


static func _classify_mask(mask: int) -> Array:
	# Returns [kind, base_mask, sol_rot] for degree >= 1 bitmask
	if mask == 0:
		return [KIND_EMPTY, 0, 0]
	var cnt := 0
	for d in range(4):
		if (mask & DIR_BITS[d]) != 0:
			cnt += 1
	if cnt == 4:
		return [KIND_CROSS, 15, 0]
	if cnt == 2:
		if mask == (DIR_E | DIR_W):
			return [KIND_STRAIGHT, DIR_E | DIR_W, 0]
		if mask == (DIR_N | DIR_S):
			return [KIND_STRAIGHT, DIR_E | DIR_W, 1]
		var bend_base := DIR_N | DIR_E
		for r in range(4):
			if _rot_mask(bend_base, r) == mask:
				return [KIND_BEND, bend_base, r]
	if cnt == 3:
		var tee_base := DIR_N | DIR_E | DIR_W
		for r in range(4):
			if _rot_mask(tee_base, r) == mask:
				return [KIND_TEE, tee_base, r]
	return [KIND_EMPTY, mask, 0]


static func _valid_rot_count(kind: int) -> int:
	if kind == KIND_STRAIGHT:
		return 2
	if kind == KIND_BEND or kind == KIND_TEE:
		return 4
	return 1


static func _cell_mask(kind: int, fixed_m: int, rot: int) -> int:
	if kind == KIND_EMPTY or kind == KIND_BLOCK:
		return 0
	if kind == KIND_CROSS or kind == KIND_SOURCE or kind == KIND_DRAIN:
		return fixed_m
	return _rot_mask(fixed_m, rot)


static func _evaluate_network(n: int, types: Array, fixed_masks: Array, rots: Array) -> Dictionary:
	var masks := []
	masks.resize(n * n)
	var queue: Array[int] = []
	var water := {}
	var drains_total := 0
	for i in range(n * n):
		var k := int(types[i])
		masks[i] = _cell_mask(k, int(fixed_masks[i]), int(rots[i]))
		if k == KIND_SOURCE:
			water[i] = true
			queue.append(i)
		elif k == KIND_DRAIN:
			drains_total += 1

	var leak_edges: Array = []
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		var cx := cur % n
		var cy := cur / n
		var cm := int(masks[cur])
		for d in range(4):
			if (cm & DIR_BITS[d]) == 0:
				continue
			var nx := cx + DX[d]
			var ny := cy + DY[d]
			if nx < 0 or nx >= n or ny < 0 or ny >= n:
				leak_edges.append({"cell": cur, "dir": d})
				continue
			var ni := ny * n + nx
			if (int(masks[ni]) & OPP_BITS[d]) == 0:
				leak_edges.append({"cell": cur, "dir": d})
				continue
			if not water.has(ni):
				water[ni] = true
				queue.append(ni)

	var drains_fed := 0
	for i in range(n * n):
		if int(types[i]) == KIND_DRAIN and water.has(i):
			drains_fed += 1

	var all_pipes_ok := drains_total > 0 and drains_fed == drains_total and leak_edges.is_empty()
	return {
		"water": water,
		"leak_edges": leak_edges,
		"drains_total": drains_total,
		"drains_fed": drains_fed,
		"solved": all_pipes_ok,
	}


static func solve_level_csp(lvl: Dictionary) -> Dictionary:
	# Pure constraint-propagation + backtracking solver starting ONLY from scrambled types & fixed ports.
	var n := int(lvl["n"])
	var types: Array = lvl["types"]
	var fixed_masks: Array = lvl["fixed_masks"]
	var cnt := n * n

	var domains: Array = []
	domains.resize(cnt)
	for i in range(cnt):
		var k := int(types[i])
		var fm := int(fixed_masks[i])
		var opts: Array[int] = []
		var rmax := _valid_rot_count(k)
		for r in range(rmax):
			var m := _cell_mask(k, fm, r)
			var ok_border := true
			var x := i % n
			var y := i / n
			for d in range(4):
				if (m & DIR_BITS[d]) != 0:
					var nx := x + DX[d]
					var ny := y + DY[d]
					if nx < 0 or nx >= n or ny < 0 or ny >= n:
						ok_border = false
						break
					var nk := int(types[ny * n + nx])
					if nk == KIND_EMPTY or nk == KIND_BLOCK:
						ok_border = false
						break
			if ok_border and not opts.has(r):
				opts.append(r)
		if opts.is_empty():
			return {"ok": false}
		domains[i] = opts

	var chosen: Array = []
	chosen.resize(cnt)
	chosen.fill(0)

	var propagate := func(doms: Array) -> bool:
		var changed := true
		while changed:
			changed = false
			for i in range(cnt):
				var opts: Array = doms[i]
				if opts.is_empty():
					return false
				var x := i % n
				var y := i / n
				var k := int(types[i])
				var fm := int(fixed_masks[i])
				var kept: Array[int] = []
				for r_val in opts:
					var m := _cell_mask(k, fm, int(r_val))
					var valid := true
					for d in range(4):
						var want := (m & DIR_BITS[d]) != 0
						var nx := x + DX[d]
						var ny := y + DY[d]
						if nx < 0 or nx >= n or ny < 0 or ny >= n:
							if want:
								valid = false; break
							continue
						var ni := ny * n + nx
						var nk := int(types[ni])
						var nfm := int(fixed_masks[ni])
						var can_match := false
						for nr in (doms[ni] as Array):
							var nm := _cell_mask(nk, nfm, int(nr))
							if ((nm & OPP_BITS[d]) != 0) == want:
								can_match = true
								break
						if not can_match:
							valid = false
							break
					if valid:
						kept.append(int(r_val))
				if kept.is_empty():
					return false
				if kept.size() < opts.size():
					doms[i] = kept
					changed = true
		return true

	var clone_doms := func(doms: Array) -> Array:
		var out := []
		out.resize(cnt)
		for i in range(cnt):
			out[i] = (doms[i] as Array).duplicate()
		return out

	var step_count := [0]
	var search := Callable()
	search = func(doms: Array) -> bool:
		step_count[0] = int(step_count[0]) + 1
		if int(step_count[0]) > 60000:
			return false
		if not propagate.call(doms):
			return false
		var pick := -1
		var best_len := 999
		for i in range(cnt):
			var sz := (doms[i] as Array).size()
			if sz > 1 and sz < best_len:
				best_len = sz
				pick = i
		if pick < 0:
			var test_rots := []
			test_rots.resize(cnt)
			for i in range(cnt):
				test_rots[i] = int((doms[i] as Array)[0])
			var ev := _evaluate_network(n, types, fixed_masks, test_rots)
			if bool(ev["solved"]):
				chosen = test_rots
				return true
			return false
		for cand in (doms[pick] as Array):
			var next_doms: Array = clone_doms.call(doms)
			next_doms[pick] = [int(cand)]
			if search.call(next_doms):
				return true
		return false

	if search.call(domains):
		return {"ok": true, "rots": chosen}
	return {"ok": false}


static func _generate_level(li: int) -> Dictionary:
	var n := 5
	var drains_want := 1
	var rocks_want := 2
	if li >= 6 and li <= 12:
		n = 6
		drains_want = 1 if li < 9 else 2
		rocks_want = 3
	elif li >= 13 and li <= 19:
		n = 7
		drains_want = 2
		rocks_want = 4
	elif li >= 20 and li <= 25:
		n = 8
		drains_want = 2 if li < 23 else 3
		rocks_want = 6
	elif li >= 26 and li <= 29:
		n = 9
		drains_want = 3
		rocks_want = 7
	elif li >= 30 and li <= 34:
		n = 9
		drains_want = 3 if li < 33 else 4
		rocks_want = 8
	elif li >= 35:
		n = 10
		drains_want = 4
		rocks_want = 9

	for attempt in range(64):
		var rng := RandomNumberGenerator.new()
		rng.seed = 884210 + li * 131 + attempt * 19
		var cnt := n * n
		var blocked := {}
		var src := Vector2i(rng.randi_range(0, n - 1), rng.randi_range(0, n - 1))
		if li == 0:
			src = Vector2i(0, 2)
		var drains: Array[Vector2i] = []
		var tries_d := 0
		while drains.size() < drains_want and tries_d < 80:
			tries_d += 1
			var dc := Vector2i(rng.randi_range(0, n - 1), rng.randi_range(0, n - 1))
			if dc == src or drains.has(dc):
				continue
			if abs(dc.x - src.x) + abs(dc.y - src.y) < maxi(3, n / 2 + 1):
				continue
			var far_enough := true
			for old_d in drains:
				if abs(dc.x - old_d.x) + abs(dc.y - old_d.y) < 2:
					far_enough = false; break
			if far_enough:
				drains.append(dc)
		if drains.size() < drains_want:
			continue

		for _ri in range(rocks_want * 3):
			if blocked.size() >= rocks_want:
				break
			var rc := Vector2i(rng.randi_range(0, n - 1), rng.randi_range(0, n - 1))
			if rc == src or drains.has(rc):
				continue
			blocked[rc] = true

		# Randomized winding spanning tree from src across grid
		var adj := {} # Vector2i -> Array[Vector2i]
		var visited := {src: true}
		var stack: Array[Vector2i] = [src]
		while not stack.is_empty():
			var cur := stack[-1]
			var cands: Array[Vector2i] = []
			for d in range(4):
				var nb := Vector2i(cur.x + DX[d], cur.y + DY[d])
				if nb.x < 0 or nb.x >= n or nb.y < 0 or nb.y >= n:
					continue
				if blocked.has(nb) or visited.has(nb):
					continue
				cands.append(nb)
			if cands.is_empty():
				stack.pop_back()
				continue
			# Bias turns and distant drain traversal
			var nxt := cands[rng.randi_range(0, cands.size() - 1)]
			visited[nxt] = true
			if not adj.has(cur): adj[cur] = []
			if not adj.has(nxt): adj[nxt] = []
			(adj[cur] as Array).append(nxt)
			(adj[nxt] as Array).append(cur)
			stack.append(nxt)

		var all_drains_ok := true
		for dc in drains:
			if not visited.has(dc):
				all_drains_ok = false; break
		if not all_drains_ok:
			continue

		# Add 1..2 scenic closed loop cross-connections on larger grids while keeping endpoints capped <=4
		var extras := 1 if n >= 7 else 0
		if n >= 8: extras = 2
		for _ei in range(extras * 6):
			if extras <= 0:
				break
			var a := Vector2i(rng.randi_range(0, n - 1), rng.randi_range(0, n - 1))
			if not visited.has(a) or a == src or drains.has(a):
				continue
			var d := rng.randi_range(0, 3)
			var b := Vector2i(a.x + DX[d], a.y + DY[d])
			if not visited.has(b) or b == src or drains.has(b):
				continue
			if (adj.get(a, []) as Array).has(b):
				continue
			(adj[a] as Array).append(b)
			(adj[b] as Array).append(a)
			extras -= 1

		# Prune every leaf (degree == 1) that is neither src nor a drain!
		var pruning := true
		while pruning:
			pruning = false
			for cell_v in adj.keys():
				var cell := cell_v as Vector2i
				if cell == src or drains.has(cell):
					continue
				var nbs: Array = adj[cell]
				if nbs.size() <= 1:
					if nbs.size() == 1:
						var nb := nbs[0] as Vector2i
						(adj[nb] as Array).erase(cell)
					adj.erase(cell)
					pruning = true
					break

		# Ensure src/drain keep exactly clean connections (at least 1 each)
		var ok_deg := adj.has(src) and (adj[src] as Array).size() >= 1
		for dc in drains:
			if not adj.has(dc) or (adj[dc] as Array).size() < 1:
				ok_deg = false; break
		if not ok_deg:
			continue
		if adj.size() < maxi(6, int(float(cnt) * 0.48)):
			continue

		var types := []
		var fixed_masks := []
		var sol_rots := []
		var init_rots := []
		types.resize(cnt); types.fill(KIND_EMPTY)
		fixed_masks.resize(cnt); fixed_masks.fill(0)
		sol_rots.resize(cnt); sol_rots.fill(0)
		init_rots.resize(cnt); init_rots.fill(0)

		for rc in blocked.keys():
			var rcv := rc as Vector2i
			types[rcv.y * n + rcv.x] = KIND_BLOCK

		var rot_cells := 0
		var rotated_cnt := 0
		var par := 0
		for cell_v in adj.keys():
			var cell := cell_v as Vector2i
			var idx := cell.y * n + cell.x
			var mask := 0
			for nb_v in (adj[cell] as Array):
				var nb := nb_v as Vector2i
				for d in range(4):
					if nb.x == cell.x + DX[d] and nb.y == cell.y + DY[d]:
						mask |= DIR_BITS[d]
			if cell == src:
				types[idx] = KIND_SOURCE
				fixed_masks[idx] = mask
			elif drains.has(cell):
				types[idx] = KIND_DRAIN
				fixed_masks[idx] = mask
			else:
				var cl := _classify_mask(mask)
				var k := int(cl[0])
				var bm := int(cl[1])
				var sr := int(cl[2])
				types[idx] = k
				fixed_masks[idx] = bm
				sol_rots[idx] = sr
				var rmax := _valid_rot_count(k)
				if rmax > 1:
					rot_cells += 1
					var spin := rng.randi_range(1, rmax - 1) if rng.randf() < 0.78 else 0
					var ir := posmod(sr + spin, rmax)
					init_rots[idx] = ir
					if ir != sr:
						rotated_cnt += 1
						par += posmod(sr - ir, rmax)

		if rot_cells < 4 or rotated_cnt < maxi(3, rot_cells / 2):
			continue
		var ev_init := _evaluate_network(n, types, fixed_masks, init_rots)
		if bool(ev_init["solved"]):
			continue

		var lvl := {
			"n": n,
			"types": types,
			"fixed_masks": fixed_masks,
			"init_rots": init_rots,
			"sol_rots": sol_rots,
			"par": maxi(par, 1),
		}
		var csp := solve_level_csp(lvl)
		if bool(csp.get("ok", false)):
			return lvl

	# Deterministic guaranteed fallback if rare random attempt missed
	var fn := 5
	var ftypes := [
		KIND_SOURCE, KIND_STRAIGHT, KIND_BEND, KIND_EMPTY, KIND_EMPTY,
		KIND_BLOCK, KIND_EMPTY, KIND_STRAIGHT, KIND_EMPTY, KIND_EMPTY,
		KIND_EMPTY, KIND_EMPTY, KIND_BEND, KIND_STRAIGHT, KIND_BEND,
		KIND_EMPTY, KIND_EMPTY, KIND_EMPTY, KIND_BLOCK, KIND_STRAIGHT,
		KIND_EMPTY, KIND_EMPTY, KIND_EMPTY, KIND_EMPTY, KIND_DRAIN,
	]
	var fmasks := [
		DIR_E, DIR_E | DIR_W, DIR_N | DIR_E, 0, 0,
		0, 0, DIR_E | DIR_W, 0, 0,
		0, 0, DIR_N | DIR_E, DIR_E | DIR_W, DIR_N | DIR_E,
		0, 0, 0, 0, DIR_E | DIR_W,
		0, 0, 0, 0, DIR_N,
	]
	var fsol := [
		0, 0, 2, 0, 0,
		0, 0, 1, 0, 0,
		0, 0, 0, 0, 2,
		0, 0, 0, 0, 1,
		0, 0, 0, 0, 0,
	]
	var finit := [
		0, 1, 0, 0, 0,
		0, 0, 0, 0, 0,
		0, 0, 2, 1, 1,
		0, 0, 0, 0, 0,
		0, 0, 0, 0, 0,
	]
	return {"n": fn, "types": ftypes, "fixed_masks": fmasks, "init_rots": finit, "sol_rots": fsol, "par": 7}


static func _ensure_levels() -> void:
	if not _levels_cache.is_empty():
		return
	for li in range(TOTAL_LEVELS):
		_levels_cache.append(_generate_level(li))


static func verify_all_levels() -> Dictionary:
	_ensure_levels()
	for li in range(_levels_cache.size()):
		var lvl: Dictionary = _levels_cache[li]
		var n := int(lvl["n"])
		var types: Array = lvl["types"]
		var fixed_masks: Array = lvl["fixed_masks"]
		var init_rots: Array = lvl["init_rots"]
		var ev_init := _evaluate_network(n, types, fixed_masks, init_rots)
		if bool(ev_init["solved"]):
			return {"ok": false, "failed_level": li + 1, "reason": "initial state already solved"}
		var csp := solve_level_csp(lvl)
		if not bool(csp.get("ok", false)):
			return {"ok": false, "failed_level": li + 1, "reason": "CSP solver found no leak-free path"}
	return {"ok": true, "count": _levels_cache.size()}


func get_game_title() -> String:
	return ConfigManager.t("g_plumbing", "Водопровід")


func get_controls_hint() -> String:
	return ConfigManager.t("mg_hint_plumbing", "ЛКМ / Пробіл — обертати трубу за год. | ПКМ — проти | H — підказка | PgUp/PgDn — рівень")


func _on_state_restored() -> void:
	_ensure_levels()
	_lvl_idx = clampi(_lvl_idx, 0, _levels_cache.size() - 1)
	var lvl: Dictionary = _levels_cache[_lvl_idx]
	var same_layout: bool = (_n == int(lvl["n"]) and _types == (lvl["types"] as Array))
	_n = int(lvl["n"])
	_types = (lvl["types"] as Array).duplicate()
	_fixed_masks = (lvl["fixed_masks"] as Array).duplicate()
	_sol_rots = (lvl["sol_rots"] as Array).duplicate()
	_par_moves = int(lvl["par"])
	if not same_layout or _rots.size() != _n * _n:
		_rots = (lvl["init_rots"] as Array).duplicate()
		_moves = 0
		_solved = false
	_hint_cell = -1
	_rot_anim.clear()
	_recompute_flow(false)


func reset_game() -> void:
	_ensure_levels()
	_lvl_idx = clampi(_lvl_idx, 0, _levels_cache.size() - 1)
	_load_level(_lvl_idx)
	super.reset_game()


func _load_level(idx: int) -> void:
	_ensure_levels()
	_lvl_idx = posmod(idx, _levels_cache.size())
	var lvl: Dictionary = _levels_cache[_lvl_idx]
	_n = int(lvl["n"])
	_types = (lvl["types"] as Array).duplicate()
	_fixed_masks = (lvl["fixed_masks"] as Array).duplicate()
	_rots = (lvl["init_rots"] as Array).duplicate()
	_sol_rots = (lvl["sol_rots"] as Array).duplicate()
	_par_moves = int(lvl["par"])
	_moves = 0
	_solved = false
	_hint_cell = -1
	_hint_t = 0.0
	_rot_anim.clear()
	_cursor = Vector2i(_n / 2, _n / 2)
	_recompute_flow(false)
	status_changed.emit(ConfigManager.t("mg_pl_start", "Водопровід %d/%d (%dx%d): з'єднайте Насос зі Зливами без витоків!") % [_lvl_idx + 1, TOTAL_LEVELS, _n, _n])
	queue_redraw()


func _recompute_flow(allow_win: bool) -> void:
	var ev := _evaluate_network(_n, _types, _fixed_masks, _rots)
	_water = ev["water"]
	_leak_edges = ev["leak_edges"]
	_drains_total = int(ev["drains_total"])
	_drains_fed = int(ev["drains_fed"])
	if allow_win and not _solved and bool(ev["solved"]):
		_solved = true
		if not _solved_lvls.has(_lvl_idx):
			_solved_lvls[_lvl_idx] = true
			var bonus := maxi(25, (_par_moves - _moves) * 15) if _moves <= _par_moves + 4 else 15
			add_score(140 + _n * 22 + bonus)
		AudioSfx.play_fanfare()
		status_changed.emit(ConfigManager.t("mg_pl_win", "ВОДОПРОВІД ЗАПУЩЕНО! Тиск стабільний (0 витоків)! Натисніть «Наст. ▶» або [PgDn]"))


func _cell_size() -> float:
	return BOARD_PX / float(_n)


func _cell_at(pos: Vector2) -> Vector2i:
	var cs := _cell_size()
	var c := int(floorf((pos.x - BOARD_ORIGIN.x) / cs))
	var r := int(floorf((pos.y - BOARD_ORIGIN.y) / cs))
	if c >= 0 and c < _n and r >= 0 and r < _n:
		return Vector2i(c, r)
	return Vector2i(-1, -1)


func _rotate_cell(c: int, r: int, delta_rot: int) -> void:
	if _solved or c < 0 or c >= _n or r < 0 or r >= _n:
		return
	var idx := r * _n + c
	var k := int(_types[idx])
	var rmax := _valid_rot_count(k)
	if rmax <= 1:
		return
	_rots[idx] = posmod(int(_rots[idx]) + delta_rot, rmax)
	_rot_anim[idx] = -float(delta_rot) * (PI * 0.5)
	_moves += 1
	_hint_cell = -1
	_recompute_flow(true)
	if not _solved:
		AudioSfx.play_switch()
	queue_redraw()


func _apply_hint() -> void:
	if _solved:
		return
	for i in range(_n * _n):
		var k := int(_types[i])
		var rmax := _valid_rot_count(k)
		if rmax > 1 and posmod(int(_rots[i]), rmax) != posmod(int(_sol_rots[i]), rmax):
			_rots[i] = int(_sol_rots[i])
			_hint_cell = i
			_hint_t = 1.6
			_moves += 1
			_cursor = Vector2i(i % _n, i / _n)
			_recompute_flow(true)
			if not _solved:
				AudioSfx.play_puzzle_snap()
			queue_redraw()
			return


func on_mouse_click(pos: Vector2) -> void:
	if BTN_HINT.has_point(pos):
		_apply_hint()
		return
	if BTN_RESET.has_point(pos):
		_load_level(_lvl_idx)
		AudioSfx.play_ui_click()
		return
	if BTN_PREV.has_point(pos):
		_load_level(_lvl_idx - 1)
		AudioSfx.play_ui_click()
		return
	if BTN_NEXT.has_point(pos):
		_load_level(_lvl_idx + 1)
		AudioSfx.play_ui_click()
		return
	var cell := _cell_at(pos)
	if cell.x >= 0:
		_cursor = cell
		_rotate_cell(cell.x, cell.y, 1)


func on_right_click(pos: Vector2) -> void:
	var cell := _cell_at(pos)
	if cell.x >= 0:
		_cursor = cell
		_rotate_cell(cell.x, cell.y, -1)


func on_key_pressed(phys_key: int) -> void:
	if phys_key == KEY_PAGEUP:
		_load_level(_lvl_idx - 1)
	elif phys_key == KEY_PAGEDOWN:
		_load_level(_lvl_idx + 1)
	elif phys_key == KEY_H:
		_apply_hint()
	elif phys_key == KEY_LEFT or phys_key == KEY_A:
		_cursor.x = posmod(_cursor.x - 1, _n); queue_redraw()
	elif phys_key == KEY_RIGHT or phys_key == KEY_D:
		_cursor.x = posmod(_cursor.x + 1, _n); queue_redraw()
	elif phys_key == KEY_UP or phys_key == KEY_W:
		_cursor.y = posmod(_cursor.y - 1, _n); queue_redraw()
	elif phys_key == KEY_DOWN or phys_key == KEY_S:
		_cursor.y = posmod(_cursor.y + 1, _n); queue_redraw()
	elif phys_key == KEY_SPACE or phys_key == KEY_ENTER:
		if _solved:
			_load_level(_lvl_idx + 1)
		else:
			_rotate_cell(_cursor.x, _cursor.y, 1)


func step_game(delta: float) -> void:
	_anim_t += delta
	var anim_dirty := false
	if _hint_t > 0.0:
		_hint_t = maxf(0.0, _hint_t - delta)
		anim_dirty = true
		if _hint_t <= 0.0:
			_hint_cell = -1
	if not _rot_anim.is_empty():
		for rk in _rot_anim.keys():
			var v := float(_rot_anim[rk])
			var nxt := move_toward(v, 0.0, delta * 14.0)
			if absf(nxt) < 0.01:
				_rot_anim.erase(rk)
			else:
				_rot_anim[rk] = nxt
		anim_dirty = true
	if anim_dirty or not _water.is_empty() or _solved:
		queue_redraw()


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	MinigameBase.draw_bg_gradient(self, Rect2(Vector2.ZERO, CANVAS_SIZE), Color(0.05, 0.09, 0.14), Color(0.02, 0.04, 0.07))

	var cs := _cell_size()
	var frame_r := Rect2(BOARD_ORIGIN - Vector2(6, 6), Vector2(BOARD_PX + 12, BOARD_PX + 12))
	draw_rect(Rect2(frame_r.position + Vector2(3, 4), frame_r.size), Color(0.0, 0.0, 0.0, 0.45))
	MinigameBase.draw_bg_gradient(self, frame_r, Color(0.09, 0.14, 0.21), Color(0.05, 0.08, 0.13))
	draw_rect(frame_r, Color(0.28, 0.76, 0.94), false, 2.4)

	var pw := cs * 0.30
	var flow_pulse := 0.5 + 0.5 * sin(_anim_t * 5.2)

	for r in range(_n):
		for c in range(_n):
			var idx := r * _n + c
			var k := int(_types[idx])
			var wet := _water.has(idx)
			var cr := Rect2(BOARD_ORIGIN + Vector2(float(c) * cs, float(r) * cs), Vector2(cs, cs))
			var tile_bg := Color(0.11, 0.16, 0.23) if (r + c) % 2 == 0 else Color(0.09, 0.14, 0.20)
			if k == KIND_BLOCK:
				tile_bg = Color(0.14, 0.14, 0.16)
			elif wet:
				tile_bg = Color(0.08, 0.23, 0.32)
			draw_rect(cr.grow(-0.8), tile_bg)
			draw_rect(cr, Color(0.18, 0.28, 0.38, 0.72), false, 1.0)

			var center := cr.position + cr.size * 0.5
			if k == KIND_BLOCK:
				var st_pad := cs * 0.14
				var br := cr.grow(-st_pad)
				MinigameBase.draw_bevel_rect(self, br, Color(0.32, 0.35, 0.40), Color(0.50, 0.54, 0.62), 0.24)
				draw_line(br.position + Vector2(3, 3), br.end - Vector2(3, 3), Color(0.18, 0.20, 0.24, 0.75), 1.8)
				draw_line(Vector2(br.end.x - 3, br.position.y + 3), Vector2(br.position.x + 3, br.end.y - 3), Color(0.18, 0.20, 0.24, 0.55), 1.4)
				continue
			if k == KIND_EMPTY:
				continue

			var m := _cell_mask(k, int(_fixed_masks[idx]), int(_rots[idx]))
			var rot_off := float(_rot_anim.get(idx, 0.0))
			var rim_col := Color(0.80, 0.58, 0.28) if _valid_rot_count(k) > 1 else Color(0.50, 0.64, 0.74)
			var pipe_col := Color(0.62, 0.44, 0.22) if not wet else Color(0.28, 0.58, 0.76)
			var water_col := Color(0.18, 0.80 + flow_pulse * 0.18, 1.0)

			for d in range(4):
				if (m & DIR_BITS[d]) == 0:
					continue
				var dir_v := Vector2(float(DX[d]), float(DY[d])).rotated(rot_off)
				var perp := Vector2(-dir_v.y, dir_v.x)
				var edge_pt := center + dir_v * (cs * 0.50)
				draw_line(center + Vector2(1.2, 1.8), edge_pt + Vector2(1.2, 1.8), Color(0, 0, 0, 0.32), pw + 4.0)
				draw_line(center, edge_pt, rim_col, pw + 3.8)
				draw_line(center, edge_pt, pipe_col, pw)
				draw_line(center - perp * (pw * 0.22), edge_pt - perp * (pw * 0.22), Color(1.0, 1.0, 1.0, 0.22), maxf(1.2, pw * 0.16))
				if wet:
					draw_line(center, edge_pt, water_col, pw * 0.56)
					var wave_u := fmod(_anim_t * 1.9 + float((r + c) % 4) * 0.25, 1.0)
					var bead_pt := center.lerp(edge_pt, wave_u)
					draw_circle(bead_pt, pw * 0.20, Color(0.76, 0.98, 1.0, 0.80))
				# Metallic flange collar at tile edge
				var fl_c := center + dir_v * (cs * 0.44)
				draw_line(fl_c - perp * (pw * 0.72), fl_c + perp * (pw * 0.72), Color(0.94, 0.78, 0.38), 3.0)

			draw_circle(center + Vector2(1.0, 1.5), pw * 0.56, Color(0, 0, 0, 0.28))
			draw_circle(center, pw * 0.56, rim_col)
			draw_circle(center, pw * 0.44, pipe_col)
			if wet:
				draw_circle(center, pw * 0.28, water_col)
				draw_circle(center - Vector2(pw * 0.10, pw * 0.10), pw * 0.11, Color(0.85, 0.99, 1.0, 0.85))

			if k == KIND_SOURCE:
				MinigameBase.draw_gloss_orb(self, center, cs * 0.31, Color(0.14, 0.66, 0.96), Vector2(1.5, 2.0))
				var spin_a := _anim_t * 3.8
				for bi in range(4):
					var ba := spin_a + float(bi) * (PI * 0.5)
					draw_line(center, center + Vector2(cos(ba), sin(ba)) * (cs * 0.18), Color(0.98, 0.90, 0.42), 2.2)
				draw_circle(center, cs * 0.08, Color(1.0, 0.96, 0.72))
			elif k == KIND_DRAIN:
				var d_col := Color(0.18, 0.90, 0.48) if wet else Color(0.88, 0.38, 0.24)
				draw_circle(center, cs * 0.30, Color(0.14, 0.19, 0.26))
				draw_arc(center, cs * 0.25, 0.0, TAU, 20, d_col, 3.0)
				MinigameBase.draw_gloss_orb(self, center, cs * 0.14, d_col, Vector2.ZERO)

			if idx == _hint_cell:
				draw_rect(cr.grow(-2.0), Color(0.28, 1.0, 0.58, 0.45 + 0.45 * sin(_anim_t * 10.0)), false, 3.0)

	# Draw red leak warning splashes on open pressurized ends
	for le: Dictionary in _leak_edges:
		var li := int(le["cell"])
		var d := int(le["dir"])
		var lc := li % _n
		var lr := li / _n
		var center := BOARD_ORIGIN + Vector2((float(lc) + 0.5) * cs, (float(lr) + 0.5) * cs)
		var lpos := center + Vector2(float(DX[d]), float(DY[d])) * (cs * 0.47)
		var pulse_r := 4.5 + 2.2 * sin(_anim_t * 9.0)
		draw_circle(lpos, pulse_r, Color(1.0, 0.24, 0.22, 0.92))
		draw_arc(lpos, pulse_r + 2.6, 0.0, TAU, 14, Color(1.0, 0.65, 0.30, 0.70), 1.8)

	# Cursor frame
	if _cursor.x >= 0 and _cursor.x < _n and _cursor.y >= 0 and _cursor.y < _n:
		var cur_r := Rect2(BOARD_ORIGIN + Vector2(float(_cursor.x) * cs, float(_cursor.y) * cs), Vector2(cs, cs))
		draw_rect(cur_r.grow(-1.5), Color(1.0, 0.90, 0.32, 0.88), false, 2.2)

	# Right Info Panel
	var panel_r := Rect2(396, 20, 228, 342)
	draw_rect(Rect2(panel_r.position + Vector2(3, 4), panel_r.size), Color(0, 0, 0, 0.42))
	MinigameBase.draw_bg_gradient(self, panel_r, Color(0.09, 0.14, 0.21), Color(0.05, 0.08, 0.13))
	draw_rect(panel_r, Color(0.86, 0.70, 0.30), false, 2.0)
	MinigameBase.draw_shadow_string(self, f, Vector2(404, 48), ConfigManager.t("mg_pl_hdr", "ВОДОПРОВІД %d / %d") % [_lvl_idx + 1, TOTAL_LEVELS], HORIZONTAL_ALIGNMENT_CENTER, 212, 17, Color(0.40, 0.95, 1.0))
	draw_string(f, Vector2(404, 74), ConfigManager.t("mg_pl_grid", "Поле: %dx%d  |  Ходів: %d (пар %d)") % [_n, _n, _moves, _par_moves], HORIZONTAL_ALIGNMENT_CENTER, 212, 13, Color(0.86, 0.92, 0.98))
	draw_string(f, Vector2(404, 102), ConfigManager.t("mg_pl_drains", "Зливи: %d / %d") % [_drains_fed, _drains_total], HORIZONTAL_ALIGNMENT_CENTER, 212, 15, Color(0.36, 0.96, 0.56) if _drains_fed == _drains_total else Color.WHITE)
	# Pressure gauge bar
	var gauge_r := Rect2(414, 110, 192, 8)
	draw_rect(gauge_r, Color(0.04, 0.07, 0.11))
	var fill_ratio := clampf(float(_drains_fed) / maxf(1.0, float(_drains_total)), 0.0, 1.0)
	if fill_ratio > 0.0:
		draw_rect(Rect2(gauge_r.position, Vector2(gauge_r.size.x * fill_ratio, gauge_r.size.y)), Color(0.24, 0.92, 0.58) if _leak_edges.is_empty() else Color(0.24, 0.78, 0.98))
	draw_rect(gauge_r, Color(0.36, 0.52, 0.66), false, 1.0)

	var leak_col := Color(0.36, 0.96, 0.56) if _leak_edges.is_empty() else Color(1.0, 0.42, 0.36)
	draw_string(f, Vector2(404, 140), ConfigManager.t("mg_pl_leaks", "Витоки: %d") % _leak_edges.size(), HORIZONTAL_ALIGNMENT_CENTER, 212, 15, leak_col)
	draw_string(f, Vector2(404, 170), ConfigManager.t("mg_solved", "Пройдено: %d/%d") % [_solved_lvls.size(), TOTAL_LEVELS], HORIZONTAL_ALIGNMENT_CENTER, 212, 14, Color(0.95, 0.82, 0.36))
	draw_string(f, Vector2(404, 196), ConfigManager.t("mg_pl_sub", "Зберіть мережу з 0 витоків"), HORIZONTAL_ALIGNMENT_CENTER, 212, 12, Color(0.68, 0.80, 0.90))

	draw_ui_btn(self, BTN_HINT, ConfigManager.t("mg_pl_hint_btn", "Підказка [H]"), not _solved, Color(0.28, 0.78, 0.92))
	draw_ui_btn(self, BTN_RESET, ConfigManager.t("mg_pp_reset_lvl", "Скинути рівень"), true, Color(0.84, 0.34, 0.28))
	draw_ui_btn(self, BTN_PREV, ConfigManager.t("mg_prev", "◀ Попер."), true, Color(0.82, 0.66, 0.28))
	draw_ui_btn(self, BTN_NEXT, ConfigManager.t("mg_next", "Наст. ▶"), true, Color(0.28, 0.86, 0.56) if _solved else Color(0.82, 0.66, 0.28))

	MinigameBase.draw_vignette(self, Rect2(Vector2.ZERO, CANVAS_SIZE), 0.26)

	if _solved:
		MinigameBase.draw_bg_gradient(self, Rect2(28, 378, 352, 20), Color(0.14, 0.56, 0.28, 0.96), Color(0.08, 0.36, 0.18, 0.96))
		draw_rect(Rect2(28, 378, 352, 20), Color(0.46, 0.98, 0.62), false, 1.4)
		MinigameBase.draw_shadow_string(self, f, Vector2(28, 392), ConfigManager.t("mg_victory_next", "ПЕРЕМОГА! Натисніть «Наст. ▶» або [PgDn]"), HORIZONTAL_ALIGNMENT_CENTER, 352, 13, Color.WHITE)
