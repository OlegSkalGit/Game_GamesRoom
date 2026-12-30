class_name MinigameBase
extends Control

signal score_changed(new_score: int)
signal status_changed(text: String)
signal two_player_changed(enabled: bool)
signal difficulty_changed

const CANVAS_SIZE := Vector2(640.0, 400.0)
const STATE_VERSION := 2
const _SKIP_STATE_KEYS: Array[String] = ["_keys_held", "_mods_held", "_right_ctrl_held", "_last_key_location", "_dragging", "_drag_active", "_drag_from_tray_i", "_drag_pos", "_drag_start"]
const _PROGRESS_KEYS: Array[String] = ["_best", "_best_score", "_wins_p", "_wins_ai", "_draws", "_solved_lvls"]

var score: int = 0
var game_over: bool = false
var _keys_held: Dictionary = {}
var _mods_held: Dictionary = {}
var _right_ctrl_held: bool = false
var _last_key_location: int = KEY_LOCATION_UNSPECIFIED


static func _sanitize_state_val(v: Variant) -> Variant:
	if v is Object:
		return null
	if v is Dictionary:
		var out := {}
		for k in (v as Dictionary).keys():
			if k is Object:
				continue
			var raw_v: Variant = v[k]
			var sv: Variant = _sanitize_state_val(raw_v)
			if sv != null or raw_v == null:
				out[_sanitize_state_val(k)] = sv
		return out
	if v is Array:
		var out := []
		for item in (v as Array):
			if item is Object:
				continue
			out.append(_sanitize_state_val(item))
		return out
	return v


func _collect_valid_prop_names() -> Dictionary:
	var valid := {}
	for p: Dictionary in get_property_list():
		if (int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0:
			continue
		var pname := str(p["name"])
		if _SKIP_STATE_KEYS.has(pname):
			continue
		var hs := str(p.get("hint_string", ""))
		if hs.begins_with("Node") or hs.contains("Material") or hs.contains("Texture") or hs.contains("Viewport") or hs.contains("Control") or hs.begins_with("Object"):
			continue
		valid[pname] = true
	return valid


func export_state() -> Dictionary:
	var valid := _collect_valid_prop_names()
	if game_over:
		var prog := {}
		for pk in _PROGRESS_KEYS:
			if valid.has(pk):
				var pval: Variant = _sanitize_state_val(get(pk))
				if pval != null:
					prog[pk] = pval
		if prog.is_empty():
			return {}
		prog["_progress_only"] = true
		prog["_state_ver"] = STATE_VERSION
		return prog
	var out := {}
	for pname in valid.keys():
		var val: Variant = get(pname)
		if val is Object:
			continue
		out[pname] = _sanitize_state_val(val)
	out["score"] = score
	out["game_over"] = game_over
	out["_state_ver"] = STATE_VERSION
	return out


func _apply_saved_props(data: Dictionary) -> void:
	var valid := _collect_valid_prop_names()
	valid["score"] = true
	valid["game_over"] = true
	for k in data.keys():
		var ks := str(k)
		if ks == "_progress_only" or ks == "_state_ver" or not valid.has(ks):
			continue
		var cur: Variant = get(ks)
		var v: Variant = data[k]
		if cur is Array and v is Array:
			(cur as Array).assign((v as Array).duplicate(true))
		elif cur is Dictionary and v is Dictionary:
			set(ks, (v as Dictionary).duplicate(true))
		else:
			set(ks, v)


func import_state(data: Dictionary) -> void:
	if data.is_empty():
		return
	if int(data.get("_state_ver", 0)) != STATE_VERSION:
		return
	_apply_saved_props(data)
	_keys_held.clear()
	_mods_held.clear()
	_right_ctrl_held = false
	_last_key_location = KEY_LOCATION_UNSPECIFIED
	_on_state_restored()
	score_changed.emit(score)
	if supports_two_player():
		two_player_changed.emit(is_two_player())
	queue_redraw()


func _on_state_restored() -> void:
	pass


func supports_two_player() -> bool:
	return "_two_player" in self


func is_two_player() -> bool:
	return bool(get("_two_player")) if supports_two_player() else false


func set_two_player(enabled: bool) -> void:
	if not supports_two_player() or is_two_player() == enabled:
		return
	set("_two_player", enabled)
	reset_game()


func supports_difficulty() -> bool:
	return false


func get_difficulty_label() -> String:
	return ""


func cycle_difficulty() -> void:
	pass


func get_game_title() -> String:
	return ConfigManager.t("menu_play", "Game")


func get_controls_hint() -> String:
	return ConfigManager.t("mh_hint_default", "Arrows / WASD — move | Space — action | R — restart | Esc — exit")


func reset_game() -> void:
	score = 0
	game_over = false
	_mods_held.clear()
	_right_ctrl_held = false
	_last_key_location = KEY_LOCATION_UNSPECIFIED
	score_changed.emit(score)
	status_changed.emit("")
	if supports_two_player():
		two_player_changed.emit(is_two_player())
	queue_redraw()


func _ready() -> void:
	clip_contents = true


func add_score(pts: int) -> void:
	score += pts
	score_changed.emit(score)


func handle_input_event(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		var phys := k.physical_keycode
		if phys == 0:
			phys = k.keycode
		if phys == KEY_CTRL and k.location != KEY_LOCATION_LEFT:
			if k.location == KEY_LOCATION_RIGHT:
				_right_ctrl_held = k.pressed
			elif not k.pressed:
				_right_ctrl_held = false
		var enc := ConfigManager.encode_key_event(k)
		if k.pressed and not k.echo:
			_keys_held[phys] = true
			_mods_held[enc] = true
			_last_key_location = k.location
			if phys == KEY_R:
				reset_game()
				return
			on_key_pressed(phys)
		elif not k.pressed:
			_keys_held[phys] = false
			if phys == KEY_CTRL or phys == KEY_SHIFT or phys == KEY_ALT:
				if k.location == KEY_LOCATION_RIGHT:
					_mods_held[phys | ConfigManager.BIND_RIGHT_FLAG] = false
				elif k.location == KEY_LOCATION_LEFT:
					_mods_held[phys] = false
				else:
					_mods_held[phys] = false
					_mods_held[phys | ConfigManager.BIND_RIGHT_FLAG] = false
			else:
				_mods_held[enc] = false
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			on_mouse_click(mb.position)
		elif not mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			on_mouse_release(mb.position)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			on_right_click(mb.position)
	elif event is InputEventMouseMotion:
		on_mouse_move((event as InputEventMouseMotion).position)


func on_key_pressed(_phys_key: int) -> void:
	pass


func on_mouse_click(_pos: Vector2) -> void:
	pass


func on_mouse_release(_pos: Vector2) -> void:
	pass


func on_right_click(_pos: Vector2) -> void:
	pass


func on_mouse_move(_pos: Vector2) -> void:
	pass


static func draw_ui_btn(ci: CanvasItem, rect: Rect2, label: String, active: bool = true, accent: Color = Color(0.85, 0.68, 0.28)) -> void:
	var bg := Color(0.14, 0.30, 0.22) if active else Color(0.12, 0.14, 0.16)
	var bd := accent if active else Color(0.35, 0.38, 0.42)
	ci.draw_rect(rect, bg)
	ci.draw_rect(rect, bd, false, 1.8)
	var f := ConfigManager.get_ui_font()
	var tc := Color(0.98, 0.94, 0.82) if active else Color(0.55, 0.58, 0.62)
	var fsz := 13
	if f != null and rect.size.x > 16.0:
		while fsz > 9 and f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x > rect.size.x - 8.0:
			fsz -= 1
	ci.draw_string(f, Vector2(rect.position.x + 4, rect.position.y + rect.size.y * 0.64), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x - 8, fsz, tc)


static func draw_suit_pip(ci: CanvasItem, center: Vector2, suit: int, s: float, col: Color) -> void:
	# 0=Spades, 1=Hearts, 2=Diamonds, 3=Clubs
	match suit:
		0:
			ci.draw_colored_polygon(PackedVector2Array([center + Vector2(0, -s), center + Vector2(s * 0.9, s * 0.25), center + Vector2(-s * 0.9, s * 0.25)]), col)
			ci.draw_circle(center + Vector2(-s * 0.36, s * 0.25), s * 0.42, col)
			ci.draw_circle(center + Vector2(s * 0.36, s * 0.25), s * 0.42, col)
			ci.draw_colored_polygon(PackedVector2Array([center + Vector2(0, s * 0.2), center + Vector2(-s * 0.32, s * 0.95), center + Vector2(s * 0.32, s * 0.95)]), col)
		1:
			ci.draw_circle(center + Vector2(-s * 0.38, -s * 0.25), s * 0.45, col)
			ci.draw_circle(center + Vector2(s * 0.38, -s * 0.25), s * 0.45, col)
			ci.draw_colored_polygon(PackedVector2Array([center + Vector2(-s * 0.82, -s * 0.10), center + Vector2(s * 0.82, -s * 0.10), center + Vector2(0, s * 0.95)]), col)
		2:
			ci.draw_colored_polygon(PackedVector2Array([center + Vector2(0, -s), center + Vector2(s * 0.72, 0), center + Vector2(0, s), center + Vector2(-s * 0.72, 0)]), col)
		3:
			ci.draw_circle(center + Vector2(0, -s * 0.42), s * 0.40, col)
			ci.draw_circle(center + Vector2(-s * 0.44, s * 0.18), s * 0.40, col)
			ci.draw_circle(center + Vector2(s * 0.44, s * 0.18), s * 0.40, col)
			ci.draw_colored_polygon(PackedVector2Array([center + Vector2(0, s * 0.1), center + Vector2(-s * 0.28, s * 0.92), center + Vector2(s * 0.28, s * 0.92)]), col)


static func draw_playing_card(ci: CanvasItem, pos: Vector2, card_size: Vector2, rank_str: String, suit: int, face_up: bool = true, highlighted: bool = false) -> void:
	var r := Rect2(pos, card_size)
	ci.draw_rect(Rect2(pos + Vector2(2, 3), card_size), Color(0, 0, 0, 0.35))
	if not face_up:
		ci.draw_rect(r, Color(0.14, 0.22, 0.48))
		ci.draw_rect(r.grow(-3), Color(0.75, 0.22, 0.24), false, 1.5)
		ci.draw_rect(r, Color(0.92, 0.90, 0.86), false, 1.5)
		return
	ci.draw_rect(r, Color(0.98, 0.97, 0.94))
	ci.draw_rect(r, Color(0.96, 0.80, 0.22) if highlighted else Color(0.25, 0.24, 0.22), false, 2.5 if highlighted else 1.4)
	var col := Color(0.82, 0.12, 0.14) if (suit == 1 or suit == 2) else Color(0.12, 0.12, 0.15)
	var f := ConfigManager.get_ui_font()
	ci.draw_string(f, pos + Vector2(5, 16), rank_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)
	draw_suit_pip(ci, pos + Vector2(card_size.x - 10, 12), suit, 4.5, col)
	draw_suit_pip(ci, pos + card_size * 0.52, suit, minf(card_size.x, card_size.y) * 0.22, col)


static func _cfg_bind(scope: String, action: String, fallback: int) -> int:
	var ml := Engine.get_main_loop() as SceneTree
	if ml != null and ml.root != null:
		var cm := ml.root.get_node_or_null("ConfigManager")
		if cm != null:
			return int(cm.call("get_bind", scope, action))
	return fallback


func _encoded_press(phys: int) -> int:
	if (phys == KEY_CTRL or phys == KEY_SHIFT or phys == KEY_ALT) and _last_key_location == KEY_LOCATION_RIGHT:
		return phys | ConfigManager.BIND_RIGHT_FLAG
	return phys


func _is_mg_bind_held(scope: String, action: String) -> bool:
	var b := ConfigManager.get_bind(scope, action)
	if b <= 0:
		return false
	if ConfigManager.is_right_mod(b):
		return bool(_mods_held.get(b, false))
	var raw := ConfigManager.raw_keycode(b)
	if raw == KEY_CTRL or raw == KEY_SHIFT or raw == KEY_ALT:
		return bool(_mods_held.get(raw, false))
	return is_phys_held(raw)


func _matches_mg_bind_key(phys: int, scope: String, action: String) -> bool:
	var b := ConfigManager.get_bind(scope, action)
	if b <= 0:
		return false
	var enc := _encoded_press(phys)
	if enc == b:
		return true
	var raw := ConfigManager.raw_keycode(b)
	if not ConfigManager.is_right_mod(b) and (raw == KEY_CTRL or raw == KEY_SHIFT or raw == KEY_ALT):
		return phys == raw and _last_key_location != KEY_LOCATION_RIGHT
	return false


func is_phys_held(phys_key: int) -> bool:
	return bool(_keys_held.get(phys_key, false))


func is_left_held() -> bool:
	return _is_mg_bind_held("minigame_p1", "left") or _is_mg_bind_held("minigame_p2", "left")


func is_right_held() -> bool:
	return _is_mg_bind_held("minigame_p1", "right") or _is_mg_bind_held("minigame_p2", "right")


func is_up_held() -> bool:
	return _is_mg_bind_held("minigame_p1", "up") or _is_mg_bind_held("minigame_p2", "up")


func is_down_held() -> bool:
	return _is_mg_bind_held("minigame_p1", "down") or _is_mg_bind_held("minigame_p2", "down")


func is_action_held() -> bool:
	return _is_mg_bind_held("minigame_p1", "action") or _is_mg_bind_held("minigame_p1", "action_alt")


func step_game(_delta: float) -> void:
	pass


static func is_left_key(phys: int) -> bool:
	return phys == _cfg_bind("minigame_p1", "left", KEY_A) or phys == _cfg_bind("minigame_p2", "left", KEY_LEFT)


static func is_right_key(phys: int) -> bool:
	return phys == _cfg_bind("minigame_p1", "right", KEY_D) or phys == _cfg_bind("minigame_p2", "right", KEY_RIGHT)


static func is_up_key(phys: int) -> bool:
	return phys == _cfg_bind("minigame_p1", "up", KEY_W) or phys == _cfg_bind("minigame_p2", "up", KEY_UP)


static func is_down_key(phys: int) -> bool:
	return phys == _cfg_bind("minigame_p1", "down", KEY_S) or phys == _cfg_bind("minigame_p2", "down", KEY_DOWN)


static func is_action_key(phys: int) -> bool:
	return phys == _cfg_bind("minigame_p1", "action", KEY_SPACE) or phys == _cfg_bind("minigame_p1", "action_alt", KEY_ENTER)


func get_move_vec(player: int = 0, two_player: bool = false) -> Vector2:
	var v := Vector2.ZERO
	if not two_player and player == 0:
		if is_left_held(): v.x -= 1.0
		if is_right_held(): v.x += 1.0
		if is_up_held(): v.y -= 1.0
		if is_down_held(): v.y += 1.0
		return v
	var scope := "minigame_p1" if player == 0 else "minigame_p2"
	if _is_mg_bind_held(scope, "left"): v.x -= 1.0
	if _is_mg_bind_held(scope, "right"): v.x += 1.0
	if _is_mg_bind_held(scope, "up"): v.y -= 1.0
	if _is_mg_bind_held(scope, "down"): v.y += 1.0
	return v


func is_player_action_held(player: int = 0, two_player: bool = false) -> bool:
	if player == 0:
		return _is_mg_bind_held("minigame_p1", "action") if two_player else is_action_held()
	return _is_mg_bind_held("minigame_p2", "action") or _is_mg_bind_held("minigame_p2", "action_alt")


static func get_key_move_step(phys: int, player: int = 0, two_player: bool = false) -> Vector2i:
	if not two_player and player == 0:
		if is_left_key(phys): return Vector2i(-1, 0)
		if is_right_key(phys): return Vector2i(1, 0)
		if is_up_key(phys): return Vector2i(0, -1)
		if is_down_key(phys): return Vector2i(0, 1)
		return Vector2i.ZERO
	var scope := "minigame_p1" if player == 0 else "minigame_p2"
	var fl := KEY_A if player == 0 else KEY_LEFT
	var fr := KEY_D if player == 0 else KEY_RIGHT
	var fu := KEY_W if player == 0 else KEY_UP
	var fd := KEY_S if player == 0 else KEY_DOWN
	if phys == _cfg_bind(scope, "left", fl): return Vector2i(-1, 0)
	if phys == _cfg_bind(scope, "right", fr): return Vector2i(1, 0)
	if phys == _cfg_bind(scope, "up", fu): return Vector2i(0, -1)
	if phys == _cfg_bind(scope, "down", fd): return Vector2i(0, 1)
	return Vector2i.ZERO


func is_player_action_key(phys: int, player: int = 0, two_player: bool = false) -> bool:
	if player == 0:
		return _matches_mg_bind_key(phys, "minigame_p1", "action") if two_player else (_matches_mg_bind_key(phys, "minigame_p1", "action") or _matches_mg_bind_key(phys, "minigame_p1", "action_alt"))
	return _matches_mg_bind_key(phys, "minigame_p2", "action") or _matches_mg_bind_key(phys, "minigame_p2", "action_alt")


static func draw_bg_gradient(ci: CanvasItem, rect: Rect2, top_col: Color, bot_col: Color) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var pts := PackedVector2Array([
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	])
	var cols := PackedColorArray([top_col, top_col, bot_col, bot_col])
	ci.draw_polygon(pts, cols)


static func draw_hud_bar(ci: CanvasItem, rect: Rect2, top_col: Color, bot_col: Color, border_col: Color = Color(0.84, 0.68, 0.28, 0.72)) -> void:
	draw_bg_gradient(ci, rect, top_col, bot_col)
	ci.draw_line(Vector2(rect.position.x, rect.end.y), rect.end, border_col, 1.5)


static func draw_shadow_string(ci: CanvasItem, font: Font, pos: Vector2, text: String, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, font_size: int = 16, col: Color = Color.WHITE, shadow_col: Color = Color(0.0, 0.0, 0.0, -1.0)) -> void:
	if font == null or text == "":
		return
	var sc := Color(0.0, 0.0, 0.0, 0.68 * col.a) if shadow_col.a < 0.0 else shadow_col
	ci.draw_string(font, pos + Vector2(1.2, 1.4), text, align, width, font_size, sc)
	ci.draw_string(font, pos, text, align, width, font_size, col)


static func draw_bevel_rect(ci: CanvasItem, rect: Rect2, fill_col: Color, border_col: Color, bevel_strength: float = 0.24) -> void:
	if rect.size.x < 1.0 or rect.size.y < 1.0:
		return
	draw_bg_gradient(ci, rect, fill_col.lightened(bevel_strength * 0.30), fill_col.darkened(bevel_strength * 0.28))
	var hi := Color(1.0, 1.0, 1.0, clampf(bevel_strength * 0.9, 0.08, 0.42))
	var lo := Color(0.0, 0.0, 0.0, clampf(bevel_strength * 1.1, 0.10, 0.50))
	ci.draw_line(rect.position + Vector2(1.0, 1.0), Vector2(rect.end.x - 1.0, rect.position.y + 1.0), hi, 1.2)
	ci.draw_line(rect.position + Vector2(1.0, 1.0), Vector2(rect.position.x + 1.0, rect.end.y - 1.0), hi, 1.2)
	ci.draw_line(Vector2(rect.position.x + 1.0, rect.end.y - 1.0), rect.end - Vector2(1.0, 1.0), lo, 1.2)
	ci.draw_line(Vector2(rect.end.x - 1.0, rect.position.y + 1.0), rect.end - Vector2(1.0, 1.0), lo, 1.2)
	ci.draw_rect(rect, border_col, false, 1.4)


static func draw_gloss_orb(ci: CanvasItem, center: Vector2, radius: float, col: Color, highlight_offset: Vector2 = Vector2.ZERO) -> void:
	if radius <= 0.5:
		return
	ci.draw_circle(center + Vector2(1.2, 1.8), radius, Color(0.0, 0.0, 0.0, 0.30))
	ci.draw_circle(center, radius, col.darkened(0.32))
	ci.draw_circle(center - Vector2(radius * 0.06, radius * 0.08), radius * 0.88, col)
	var hl := highlight_offset if highlight_offset.length_squared() > 0.01 else Vector2(radius * 0.28, radius * 0.30)
	ci.draw_circle(center - hl, maxf(1.2, radius * 0.26), Color(1.0, 1.0, 1.0, 0.46))


static func draw_vignette(ci: CanvasItem, rect: Rect2, strength: float = 0.25) -> void:
	if rect.size.x <= 2.0 or rect.size.y <= 2.0 or strength <= 0.0:
		return
	var e := clampf(strength, 0.0, 0.85)
	var edge := Color(0.0, 0.0, 0.0, e)
	var clear := Color(0.0, 0.0, 0.0, 0.0)
	var bh := minf(48.0, rect.size.y * 0.16)
	var bw := minf(48.0, rect.size.x * 0.12)
	draw_bg_gradient(ci, Rect2(rect.position.x, rect.position.y, rect.size.x, bh), edge, clear)
	draw_bg_gradient(ci, Rect2(rect.position.x, rect.end.y - bh, rect.size.x, bh), clear, edge)
	ci.draw_polygon(PackedVector2Array([
		rect.position,
		Vector2(rect.position.x + bw, rect.position.y),
		Vector2(rect.position.x + bw, rect.end.y),
		Vector2(rect.position.x, rect.end.y),
	]), PackedColorArray([edge, clear, clear, edge]))
	ci.draw_polygon(PackedVector2Array([
		Vector2(rect.end.x - bw, rect.position.y),
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.end.x - bw, rect.end.y),
	]), PackedColorArray([clear, edge, edge, clear]))


func draw_game_over_banner(msg: String = "") -> void:
	if not game_over:
		return
	var banner := ConfigManager.t("mh_game_over", "GAME OVER — [R] Restart") if msg == "" else msg
	draw_rect(Rect2(90, 155, 460, 90), Color(0.05, 0.05, 0.08, 0.86))
	draw_rect(Rect2(90, 155, 460, 90), Color(0.95, 0.78, 0.3), false, 2.5)
	var font := ConfigManager.get_ui_font()
	draw_string(font, Vector2(110, 206), banner, HORIZONTAL_ALIGNMENT_CENTER, 420, 20, Color(1.0, 0.92, 0.72))


# Used on the 3D wall paintings in the Casino Room to show animated iconic artwork!
func draw_wall_preview(_ci: CanvasItem, _rect: Rect2, _anim_t: float) -> void:
	pass
