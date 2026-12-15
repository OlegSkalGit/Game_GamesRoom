extends Control

signal game_selected(game_id: String)
signal hovered_changed(info_text: String)

const MAP_OUTDOOR_FALLBACKS := {
	"ferris": "◀ Колесо огляду (західний пагорб, 1 хв)",
	"lakes": "▼ Озера й ліс (південні двері казино)",
	"race": "▶ Болід і 4-петлева траса (справа надворі)",
	"sky": "▲ Повітряні кулі й Астероїди (50 артефактів)",
	"abyss": "▼ Лабіринт Безодні та Лава (підземні вівтарі)",
	"saves": "★ Усі локації й випадкові вівтарі мають спільне збереження гри!",
}

# Explicit blueprint placement (exact world X, Z pin + optional callout offset in world meters so labels never collide)
const GAME_MAP_SPOTS: Dictionary = {
	# 1F Main Hall (7)
	"mario": {"floor": 0, "zone": "main", "xz": Vector2(-5.2, -8.68), "off": Vector2(-0.9, 1.0), "col": Color(0.95, 0.78, 0.30)},
	"pacman": {"floor": 0, "zone": "main", "xz": Vector2(0.0, -8.68), "off": Vector2(0.0, 1.4), "col": Color(0.95, 0.78, 0.30)},
	"bomberman": {"floor": 0, "zone": "main", "xz": Vector2(5.2, -8.68), "off": Vector2(0.9, 1.0), "col": Color(0.95, 0.78, 0.30)},
	"arcade": {"floor": 0, "zone": "main", "xz": Vector2(-8.68, -4.6), "off": Vector2(2.6, 0.4), "col": Color(0.95, 0.78, 0.30)},
	"tanks": {"floor": 0, "zone": "main", "xz": Vector2(-8.68, 4.6), "off": Vector2(2.6, -0.4), "col": Color(0.95, 0.78, 0.30)},
	"arkanoid": {"floor": 0, "zone": "main", "xz": Vector2(8.68, -4.6), "off": Vector2(-2.6, 0.4), "col": Color(0.95, 0.78, 0.30)},
	"pong": {"floor": 0, "zone": "main", "xz": Vector2(8.68, 4.6), "off": Vector2(-2.6, -0.4), "col": Color(0.95, 0.78, 0.30)},

	# 1F West Wing (7)
	"tictactoe": {"floor": 0, "zone": "west", "xz": Vector2(-14.5, -8.68), "off": Vector2(0.0, 0.9), "col": Color(0.92, 0.64, 0.32)},
	"chess": {"floor": 0, "zone": "west", "xz": Vector2(-19.68, -5.0), "off": Vector2(2.4, 0.1), "col": Color(0.92, 0.64, 0.32)},
	"checkers": {"floor": 0, "zone": "west", "xz": Vector2(-19.68, 0.0), "off": Vector2(2.5, 0.0), "col": Color(0.92, 0.64, 0.32)},
	"corners": {"floor": 0, "zone": "west", "xz": Vector2(-19.68, 5.0), "off": Vector2(2.4, -0.1), "col": Color(0.92, 0.64, 0.32)},
	"battleship": {"floor": 0, "zone": "west", "xz": Vector2(-14.5, 8.68), "off": Vector2(0.0, -1.0), "col": Color(0.92, 0.64, 0.32)},
	"connect4": {"floor": 0, "zone": "west", "xz": Vector2(-9.32, -5.4), "off": Vector2(-2.5, 0.3), "col": Color(0.92, 0.64, 0.32)},
	"reversi": {"floor": 0, "zone": "west", "xz": Vector2(-9.32, 5.4), "off": Vector2(-2.5, -0.3), "col": Color(0.92, 0.64, 0.32)},

	# 1F East Wing (6)
	"soccer": {"floor": 0, "zone": "east", "xz": Vector2(11.9, -8.68), "off": Vector2(-0.3, 1.0), "col": Color(0.45, 0.88, 0.56)},
	"volleyball": {"floor": 0, "zone": "east", "xz": Vector2(15.8, -8.68), "off": Vector2(1.3, 1.5), "col": Color(0.45, 0.88, 0.56)},
	"billiards": {"floor": 0, "zone": "east", "xz": Vector2(9.32, -4.4), "off": Vector2(2.7, 0.4), "col": Color(0.45, 0.88, 0.56)},
	"airhockey": {"floor": 0, "zone": "east", "xz": Vector2(9.32, 4.4), "off": Vector2(2.7, -0.4), "col": Color(0.45, 0.88, 0.56)},
	"wolfeggs": {"floor": 0, "zone": "east", "xz": Vector2(11.9, 8.68), "off": Vector2(-0.3, -1.0), "col": Color(0.45, 0.88, 0.56)},
	"asteroids": {"floor": 0, "zone": "east", "xz": Vector2(15.8, 8.68), "off": Vector2(1.3, -1.5), "col": Color(0.45, 0.88, 0.56)},

	# Basement Card Club (4)
	"durak": {"floor": 1, "zone": "club", "xz": Vector2(8.0, -8.12), "off": Vector2(0.0, 1.0), "col": Color(0.32, 0.88, 0.58)},
	"blackjack": {"floor": 1, "zone": "club", "xz": Vector2(12.2, -8.12), "off": Vector2(2.4, 1.0), "col": Color(0.32, 0.88, 0.58)},
	"poker": {"floor": 1, "zone": "club", "xz": Vector2(5.68, -4.0), "off": Vector2(2.6, 0.5), "col": Color(0.32, 0.88, 0.58)},
	"solitaire": {"floor": 1, "zone": "club", "xz": Vector2(8.6, 8.12), "off": Vector2(0.4, -1.0), "col": Color(0.32, 0.88, 0.58)},

	# Basement Tripod Exhibition (7)
	"puzzle": {"floor": 1, "zone": "ex", "xz": Vector2(-0.6, -6.8), "off": Vector2(0.0, -0.2), "col": Color(0.40, 0.82, 0.96)},
	"tetris": {"floor": 1, "zone": "ex", "xz": Vector2(-3.4, -3.9), "off": Vector2(-0.4, 0.0), "col": Color(0.40, 0.82, 0.96)},
	"match3": {"floor": 1, "zone": "ex", "xz": Vector2(2.4, -3.9), "off": Vector2(0.4, 0.0), "col": Color(0.40, 0.82, 0.96)},
	"2048": {"floor": 1, "zone": "ex", "xz": Vector2(-3.8, 0.0), "off": Vector2(-0.2, 0.0), "col": Color(0.40, 0.82, 0.96)},
	"hexa": {"floor": 1, "zone": "ex", "xz": Vector2(-3.4, 4.0), "off": Vector2(-0.4, 0.0), "col": Color(0.40, 0.82, 0.96)},
	"zuma": {"floor": 1, "zone": "ex", "xz": Vector2(2.4, 4.0), "off": Vector2(0.4, 0.0), "col": Color(0.40, 0.82, 0.96)},
	"pipes": {"floor": 1, "zone": "ex", "xz": Vector2(-0.6, 6.8), "off": Vector2(0.0, 0.2), "col": Color(0.40, 0.82, 0.96)},

	# Basement Cellar & Secret Vault (2)
	"sudoku": {"floor": 1, "zone": "cellar", "xz": Vector2(-11.2, -5.2), "off": Vector2(0.0, 0.0), "col": Color(0.95, 0.74, 0.36)},
	"codelock": {"floor": 1, "zone": "vault", "xz": Vector2(-11.2, 5.2), "off": Vector2(0.0, 0.0), "col": Color(0.50, 0.92, 1.0)},

	# Mansard Attic 12-Tripod Gallery (12)
	"mahjong": {"floor": 2, "zone": "attic", "xz": Vector2(-15.5, -5.0), "off": Vector2(0.0, 0.0), "col": Color(0.36, 0.84, 0.98)},
	"bullscows": {"floor": 2, "zone": "attic", "xz": Vector2(-9.2, -4.6), "off": Vector2(0.0, 0.0), "col": Color(0.36, 0.84, 0.98)},
	"memory": {"floor": 2, "zone": "attic", "xz": Vector2(-3.6, -4.6), "off": Vector2(0.0, 0.0), "col": Color(0.36, 0.84, 0.98)},
	"fifteen": {"floor": 2, "zone": "attic", "xz": Vector2(1.8, -4.6), "off": Vector2(0.0, 0.0), "col": Color(0.36, 0.84, 0.98)},
	"flappy": {"floor": 2, "zone": "attic", "xz": Vector2(7.2, -4.6), "off": Vector2(0.0, 0.0), "col": Color(0.36, 0.84, 0.98)},
	"snake": {"floor": 2, "zone": "attic", "xz": Vector2(12.6, -4.6), "off": Vector2(0.0, 0.0), "col": Color(0.36, 0.84, 0.98)},
	"plumbing": {"floor": 2, "zone": "attic", "xz": Vector2(-15.5, 5.0), "off": Vector2(0.0, 0.0), "col": Color(0.36, 0.84, 0.98)},
	"balda": {"floor": 2, "zone": "attic", "xz": Vector2(-9.2, 4.6), "off": Vector2(0.0, 0.0), "col": Color(0.36, 0.84, 0.98)},
	"nonogram": {"floor": 2, "zone": "attic", "xz": Vector2(-3.6, 4.6), "off": Vector2(0.0, 0.0), "col": Color(0.36, 0.84, 0.98)},
	"minesweeper": {"floor": 2, "zone": "attic", "xz": Vector2(1.8, 4.6), "off": Vector2(0.0, 0.0), "col": Color(0.36, 0.84, 0.98)},
	"sokoban": {"floor": 2, "zone": "attic", "xz": Vector2(7.2, 4.6), "off": Vector2(0.0, 0.0), "col": Color(0.36, 0.84, 0.98)},
	"python3d": {"floor": 2, "zone": "attic", "xz": Vector2(12.6, 4.6), "off": Vector2(0.0, 0.0), "col": Color(0.36, 0.84, 0.98)},
}

var floor_filter: int = -1 # -1 = All 3 floors overview, 0 = 1F, 1 = Basement, 2 = Mansard
var _buttons: Dictionary = {} # gid -> Button
var _pin_centers: Dictionary = {} # gid -> {"pin": Vector2, "btn_center": Vector2, "col": Color, "saved": bool}
var _hovered_gid: String = ""
var _pin_style_cache: Dictionary = {} # key -> [sb_normal, sb_hover]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_buttons()
	resized.connect(_layout_buttons)


func set_floor_filter(flt: int) -> void:
	floor_filter = clampi(flt, -1, 2)
	refresh_map()


func refresh_map() -> void:
	for gid_v: Variant in _buttons.keys():
		var gid := str(gid_v)
		var btn := _buttons[gid] as Button
		if not is_instance_valid(btn):
			continue
		var spot: Dictionary = GAME_MAP_SPOTS.get(gid, {})
		var show_btn := (floor_filter == -1) or (int(spot.get("floor", 0)) == floor_filter)
		btn.visible = show_btn
		var title := ConfigManager.t("g_" + gid, gid)
		var st := ConfigManager.load_minigame_state(gid)
		var has_prog := _has_active_progress(st)
		var prefix := "★ " if has_prog else ""
		btn.text = prefix + _short_label(title, 11 if floor_filter == -1 else 18)
		btn.tooltip_text = "%s (%s)" % [title, _zone_label(str(spot.get("zone", "main")))]
		_style_pin_btn(btn, spot.get("col", Color(0.9, 0.8, 0.4)) as Color, has_prog)
	_layout_buttons()
	queue_redraw()


func get_game_buttons() -> Dictionary:
	return _buttons


static func _has_active_progress(st: Dictionary) -> bool:
	if st.is_empty():
		return false
	if bool(st.get("_progress_only", false)):
		return true
	if int(st.get("score", 0)) > 0:
		return true
	return not st.get("game_over", false)


static func _short_label(txt: String, max_len: int) -> String:
	if txt.length() <= max_len:
		return txt
	return txt.substr(0, max_len - 1) + "…"


static func _zone_label(zone: String) -> String:
	match zone:
		"main": return ConfigManager.t("map_z1_main", "1 поверх • Головний зал")
		"west": return ConfigManager.t("map_z1_west", "1 поверх • Західне крило")
		"east": return ConfigManager.t("map_z1_east", "1 поверх • Східне крило")
		"club": return ConfigManager.t("map_z2_club", "Підвал • Картковий клуб")
		"ex": return ConfigManager.t("map_z2_ex", "Підвал • Зал пазлів")
		"cellar": return ConfigManager.t("map_z2_cellar", "Підвал • Винний погріб")
		"vault": return ConfigManager.t("map_z2_vault", "Підвал • Секретне сховище")
		_: return ConfigManager.t("map_z3_attic", "Мансарда • Галерея триног")


func _style_pin_btn(btn: Button, accent: Color, has_save: bool) -> void:
	var key := "%s_%d" % [accent.to_html(false), 1 if has_save else 0]
	var pair: Array
	if _pin_style_cache.has(key):
		pair = _pin_style_cache[key]
	else:
		var bg := Color(0.09, 0.22, 0.17, 0.94) if has_save else Color(0.08, 0.13, 0.16, 0.92)
		var bd := Color(0.34, 0.95, 0.62, 0.95) if has_save else accent.lerp(Color.WHITE, 0.18)
		var hov := bg.lightened(0.16)
		var sb_n := StyleBoxFlat.new()
		sb_n.bg_color = bg
		sb_n.border_color = bd
		sb_n.set_border_width_all(2 if has_save else 1)
		sb_n.set_corner_radius_all(4)
		sb_n.content_margin_left = 4; sb_n.content_margin_right = 4
		sb_n.content_margin_top = 1; sb_n.content_margin_bottom = 1

		var sb_h := sb_n.duplicate() as StyleBoxFlat
		sb_h.bg_color = hov
		sb_h.border_color = Color(1.0, 0.92, 0.45)
		sb_h.set_border_width_all(2)
		pair = [sb_n, sb_h]
		_pin_style_cache[key] = pair

	var sb_n_ref: StyleBoxFlat = pair[0]
	var sb_h_ref: StyleBoxFlat = pair[1]
	btn.add_theme_stylebox_override("normal", sb_n_ref)
	btn.add_theme_stylebox_override("hover", sb_h_ref)
	btn.add_theme_stylebox_override("pressed", sb_h_ref)
	btn.add_theme_stylebox_override("focus", sb_h_ref)
	btn.add_theme_color_override("font_color", Color(0.84, 1.0, 0.88) if has_save else Color(0.95, 0.94, 0.88))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.66))
	btn.add_theme_font_size_override("font_size", 10 if floor_filter == -1 else 13)


func _build_buttons() -> void:
	for gid_v: Variant in MinigameHost.GAME_SCRIPTS.keys():
		var gid := str(gid_v)
		var btn := Button.new()
		btn.name = "MapGameBtn_" + gid
		btn.clip_text = true
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.focus_mode = Control.FOCUS_ALL
		btn.pressed.connect(func():
			AudioSfx.play_ui_click()
			game_selected.emit(gid)
		)
		btn.mouse_entered.connect(func(): _on_pin_hover(gid))
		btn.mouse_exited.connect(func(): _on_pin_unhover(gid))
		add_child(btn)
		_buttons[gid] = btn


func _on_pin_hover(gid: String) -> void:
	_hovered_gid = gid
	var spot: Dictionary = GAME_MAP_SPOTS.get(gid, {})
	var title := ConfigManager.t("g_" + gid, gid)
	var zone_s := _zone_label(str(spot.get("zone", "main")))
	var st := ConfigManager.load_minigame_state(gid)
	var save_s: String
	if st.is_empty():
		save_s = ConfigManager.t("map_click_play", "Клікніть мишкою щоб запустити")
	elif bool(st.get("_progress_only", false)):
		save_s = ConfigManager.t("map_has_record", "Є статистика/рекорд — клікніть щоб грати")
	else:
		save_s = ConfigManager.t("map_has_save", "★ Збережена гра (очки: %d) — клікніть щоб продовжити") % int(st.get("score", 0))
	hovered_changed.emit("%s  •  %s  •  %s" % [title, zone_s, save_s])
	queue_redraw()


func _on_pin_unhover(gid: String) -> void:
	if _hovered_gid == gid:
		_hovered_gid = ""
		hovered_changed.emit("")
		queue_redraw()


func _get_layout_rects() -> Dictionary:
	var w := maxf(size.x, 820.0)
	var h := maxf(size.y, 440.0)
	if floor_filter != -1:
		return {
			"single": floor_filter,
			0: Rect2(0.0, 0.0, w, h) if floor_filter == 0 else Rect2(),
			1: Rect2(0.0, 0.0, w, h) if floor_filter == 1 else Rect2(),
			2: Rect2(0.0, 0.0, w, h) if floor_filter == 2 else Rect2(),
			3: Rect2(),
		}
	var top_h := floorf(h * 0.54)
	var bot_h := h - top_h - 10.0
	var half_w := floorf((w - 12.0) * 0.5)
	var man_w := floorf(w * 0.62)
	return {
		"single": -1,
		0: Rect2(0.0, 0.0, half_w, top_h),
		1: Rect2(half_w + 12.0, 0.0, w - half_w - 12.0, top_h),
		2: Rect2(0.0, top_h + 10.0, man_w, bot_h),
		3: Rect2(man_w + 12.0, top_h + 10.0, w - man_w - 12.0, bot_h),
	}


static func _inner_plan_rect(box: Rect2) -> Rect2:
	return Rect2(box.position.x + 10.0, box.position.y + 30.0, maxf(box.size.x - 20.0, 80.0), maxf(box.size.y - 38.0, 60.0))


static func _world_to_plan(xz: Vector2, bounds: Rect2, plan_rect: Rect2) -> Vector2:
	var nx := (xz.x - bounds.position.x) / maxf(bounds.size.x, 0.001)
	var nz := (xz.y - bounds.position.y) / maxf(bounds.size.y, 0.001)
	return Vector2(plan_rect.position.x + nx * plan_rect.size.x, plan_rect.position.y + nz * plan_rect.size.y)


static func _floor_bounds(fl: int) -> Rect2:
	if fl == 0:
		return Rect2(-21.2, -10.2, 42.4, 20.4)
	if fl == 1:
		return Rect2(-20.4, -9.6, 40.4, 19.2)
	return Rect2(-19.5, -8.8, 40.0, 17.6)


func _layout_buttons() -> void:
	if _buttons.is_empty():
		return
	var rects := _get_layout_rects()
	var is_single := (floor_filter != -1)
	var bw := 114.0 if is_single else 60.0
	var bh := 28.0 if is_single else 19.0
	_pin_centers.clear()

	for gid_v: Variant in _buttons.keys():
		var gid := str(gid_v)
		var btn := _buttons[gid] as Button
		if not is_instance_valid(btn) or not btn.visible:
			continue
		var spot: Dictionary = GAME_MAP_SPOTS.get(gid, {})
		var fl := int(spot.get("floor", 0))
		var box: Rect2 = rects.get(fl, Rect2())
		if box.size.x <= 1.0:
			continue
		var plan := _inner_plan_rect(box)
		var bounds := _floor_bounds(fl)
		var xz: Vector2 = spot.get("xz", Vector2.ZERO)
		var off: Vector2 = spot.get("off", Vector2.ZERO)
		var pin_pos := _world_to_plan(xz, bounds, plan)
		var target_xz := xz + (off * (0.72 if is_single else 1.0))
		var center_pos := _world_to_plan(target_xz, bounds, plan)
		var bx := clampf(center_pos.x - bw * 0.5, plan.position.x + 2.0, plan.end.x - bw - 2.0)
		var by := clampf(center_pos.y - bh * 0.5, plan.position.y + 2.0, plan.end.y - bh - 2.0)
		btn.position = Vector2(bx, by)
		btn.size = Vector2(bw, bh)
		btn.add_theme_font_size_override("font_size", 12 if is_single else 10)
		_pin_centers[gid] = {
			"pin": pin_pos,
			"center": btn.position + btn.size * 0.5,
			"col": spot.get("col", Color.GOLD),
		}


func _draw() -> void:
	var f := ConfigManager.get_ui_font()
	var rects := _get_layout_rects()

	if rects[0].size.x > 1.0:
		_draw_floor_card(rects[0], ConfigManager.t("map_z1", "1 ПОВЕРХ • АРКАДИ, СПОРТ І НАСТІЛЬНІ (20)"), Color(0.95, 0.78, 0.30))
		_draw_1f_blueprint(_inner_plan_rect(rects[0]), f)
	if rects[1].size.x > 1.0:
		_draw_floor_card(rects[1], ConfigManager.t("map_z2", "ПІДВАЛ • КАРТИ, ПАЗЛИ Й КОДИ (13)"), Color(0.28, 0.86, 0.56))
		_draw_basement_blueprint(_inner_plan_rect(rects[1]), f)
	if rects[2].size.x > 1.0:
		_draw_floor_card(rects[2], ConfigManager.t("map_z3", "МАНСАРДА • ЗМІЙКИ, ЛОГІКА Й СЛОВА (12)"), Color(0.32, 0.80, 0.98))
		_draw_mansard_blueprint(_inner_plan_rect(rects[2]), f)
	if rects[3].size.x > 1.0:
		_draw_floor_card(rects[3], ConfigManager.t("map_z4", "НАВІГАЦІЯ ТА ДВІР НАЗОВНІ"), Color(0.98, 0.58, 0.32))
		_draw_outdoor_legend(rects[3], f)

	# Draw leader lines & exact wall/easel dots behind buttons
	for gid_v: Variant in _pin_centers.keys():
		var gid := str(gid_v)
		var info: Dictionary = _pin_centers[gid]
		var pin_p: Vector2 = info["pin"]
		var ctr_p: Vector2 = info["center"]
		var pcol: Color = info["col"]
		if gid == _hovered_gid:
			pcol = Color(1.0, 0.94, 0.45)
		if pin_p.distance_to(ctr_p) > 4.0:
			draw_line(pin_p, ctr_p, Color(pcol.r, pcol.g, pcol.b, 0.55), 1.4)
		draw_circle(pin_p, 3.2, pcol)


func _draw_floor_card(r: Rect2, title: String, accent: Color) -> void:
	draw_rect(r, Color(0.05, 0.08, 0.10, 0.96))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 26.0)), Color(accent.r * 0.22, accent.g * 0.22, accent.b * 0.22))
	draw_rect(r, Color(accent.r, accent.g, accent.b, 0.72), false, 1.6)
	var f := ConfigManager.get_ui_font()
	draw_string(f, Vector2(r.position.x + 10.0, r.position.y + 18.0), title, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 16.0, 12, accent)


func _draw_room_box(plan: Rect2, bounds: Rect2, x0: float, z0: float, x1: float, z1: float, fill: Color, stroke: Color) -> Rect2:
	var a := _world_to_plan(Vector2(x0, z0), bounds, plan)
	var b := _world_to_plan(Vector2(x1, z1), bounds, plan)
	var rr := Rect2(a, b - a)
	draw_rect(rr, fill)
	draw_rect(rr, stroke, false, 1.5)
	return rr


func _draw_1f_blueprint(plan: Rect2, f: Font) -> void:
	var b := _floor_bounds(0)
	_draw_room_box(plan, b, -20.0, -9.0, -9.0, 9.0, Color(0.08, 0.10, 0.12), Color(0.68, 0.54, 0.28))
	_draw_room_box(plan, b, -9.0, -9.0, 9.0, 9.0, Color(0.07, 0.13, 0.10), Color(0.84, 0.68, 0.30))
	_draw_room_box(plan, b, 9.0, -9.0, 20.0, 9.0, Color(0.07, 0.12, 0.11), Color(0.45, 0.78, 0.52))

	# Arched doorways X=+-9, Z=-2..+2 & South exit Z=+9, X=-3..+3
	for ax in [-9.0, 9.0]:
		var d0 := _world_to_plan(Vector2(ax, -2.0), b, plan)
		var d1 := _world_to_plan(Vector2(ax, 2.0), b, plan)
		draw_line(d0, d1, Color(0.14, 0.22, 0.18), 4.0)
	var ex0 := _world_to_plan(Vector2(-3.0, 9.0), b, plan)
	var ex1 := _world_to_plan(Vector2(3.0, 9.0), b, plan)
	draw_line(ex0, ex1, Color(0.24, 0.92, 0.54), 4.0)
	draw_string(f, Vector2(ex0.x, ex0.y + 11.0), ConfigManager.t("map_exit_south", "ВИХІД ↓"), HORIZONTAL_ALIGNMENT_CENTER, ex1.x - ex0.x, 9, Color(0.68, 0.96, 0.78))

	# Central Roulette & South Slots 777
	var r_ctr := _world_to_plan(Vector2(0.0, 0.0), b, plan)
	draw_circle(r_ctr, 14.0, Color(0.08, 0.32, 0.18))
	draw_circle(r_ctr, 14.0, Color(0.92, 0.76, 0.28), false, 1.5)
	draw_string(f, r_ctr + Vector2(-24, 4), "3D", HORIZONTAL_ALIGNMENT_CENTER, 48.0, 9, Color(0.98, 0.90, 0.56))
	for sx in [-5.8, 5.8]:
		var sp := _world_to_plan(Vector2(sx, 7.2), b, plan)
		draw_rect(Rect2(sp - Vector2(10, 5), Vector2(20, 10)), Color(0.55, 0.16, 0.16))
		draw_string(f, sp + Vector2(-12, 3), "777", HORIZONTAL_ALIGNMENT_CENTER, 24.0, 8, Color(1.0, 0.88, 0.38))

	# East stairs to Basement (X 12..17, Z -2.2..+5.8) & Mansard (X 17.5..19.8, Z -5.6..+6.6)
	var sb_rect := _draw_room_box(plan, b, 12.2, -2.0, 16.8, 5.2, Color(0.14, 0.12, 0.10), Color(0.75, 0.58, 0.26))
	draw_string(f, Vector2(sb_rect.position.x, sb_rect.get_center().y + 4), "▼", HORIZONTAL_ALIGNMENT_CENTER, sb_rect.size.x, 11, Color(1.0, 0.82, 0.36))
	var sm_rect := _draw_room_box(plan, b, 17.4, -5.2, 19.7, 5.8, Color(0.12, 0.16, 0.20), Color(0.45, 0.82, 0.98))
	draw_string(f, Vector2(sm_rect.position.x, sm_rect.get_center().y + 4), "▲", HORIZONTAL_ALIGNMENT_CENTER, sm_rect.size.x, 10, Color(0.55, 0.92, 1.0))

	# YOU ARE HERE marker at GamesMapStand (3.95, 8.10)
	var you := _world_to_plan(Vector2(3.95, 8.10), b, plan)
	draw_circle(you, 6.0, Color(0.98, 0.24, 0.22))
	draw_circle(you, 8.5, Color(1.0, 0.88, 0.34), false, 1.5)
	draw_string(f, you + Vector2(-28, -9), ConfigManager.t("map_you_here", "ВИ ТУТ"), HORIZONTAL_ALIGNMENT_CENTER, 64.0, 9, Color(1.0, 0.90, 0.36))


func _draw_basement_blueprint(plan: Rect2, f: Font) -> void:
	var b := _floor_bounds(1)
	var wine_r := _draw_room_box(plan, b, -19.5, -8.5, -6.8, 0.0, Color(0.11, 0.08, 0.08), Color(0.78, 0.54, 0.30))
	var vault_r := _draw_room_box(plan, b, -19.5, 0.0, -6.8, 8.5, Color(0.07, 0.11, 0.14), Color(0.42, 0.80, 0.96))
	_draw_room_box(plan, b, -6.8, -8.5, 5.2, 8.5, Color(0.08, 0.11, 0.14), Color(0.40, 0.72, 0.92))
	_draw_room_box(plan, b, 5.2, -8.5, 19.0, 8.5, Color(0.07, 0.13, 0.10), Color(0.32, 0.82, 0.56))

	# Partition openings
	for dz in [-4.15, 4.15]:
		var p0 := _world_to_plan(Vector2(-6.8, dz - 1.4), b, plan)
		var p1 := _world_to_plan(Vector2(-6.8, dz + 1.4), b, plan)
		draw_line(p0, p1, Color(0.10, 0.16, 0.18), 4.0)
	var c0 := _world_to_plan(Vector2(5.2, 2.0), b, plan)
	var c1 := _world_to_plan(Vector2(5.2, 5.2), b, plan)
	draw_line(c0, c1, Color(0.10, 0.16, 0.14), 4.0)

	draw_string(f, wine_r.position + Vector2(6, 14), ConfigManager.t("map_z2_cellar_s", "Погріб"), HORIZONTAL_ALIGNMENT_LEFT, wine_r.size.x - 10, 9, Color(0.92, 0.72, 0.42))
	draw_string(f, vault_r.position + Vector2(6, 14), ConfigManager.t("map_z2_vault_s", "Сейф / Сховище"), HORIZONTAL_ALIGNMENT_LEFT, vault_r.size.x - 10, 9, Color(0.55, 0.90, 1.0))

	# Abyss Labyrinth tunnel entrance (X 12.6..16.5, Z -7.5..-2.2)
	var lab_r := _draw_room_box(plan, b, 12.6, -7.2, 16.6, -2.0, Color(0.22, 0.08, 0.08), Color(0.96, 0.34, 0.24))
	draw_string(f, Vector2(lab_r.position.x - 6, lab_r.get_center().y + 4), ConfigManager.t("map_lab_door", "Лабіринт ▼"), HORIZONTAL_ALIGNMENT_CENTER, lab_r.size.x + 12, 9, Color(1.0, 0.48, 0.34))


func _draw_mansard_blueprint(plan: Rect2, f: Font) -> void:
	var b := _floor_bounds(2)
	_draw_room_box(plan, b, -18.5, -7.6, 19.7, 7.6, Color(0.08, 0.10, 0.14), Color(0.36, 0.78, 0.96))
	var rug := _draw_room_box(plan, b, -12.0, -2.0, 14.0, 2.0, Color(0.24, 0.07, 0.09, 0.7), Color(0.70, 0.24, 0.26, 0.6))
	draw_string(f, Vector2(rug.position.x, rug.get_center().y + 4), ConfigManager.t("map_attic_line", "Галерея 12 мольбертів"), HORIZONTAL_ALIGNMENT_CENTER, rug.size.x, 10, Color(0.94, 0.84, 0.56))
	var st_r := _draw_room_box(plan, b, 17.2, -6.8, 19.6, 1.0, Color(0.14, 0.14, 0.16), Color(0.84, 0.68, 0.30))
	draw_string(f, Vector2(st_r.position.x, st_r.get_center().y + 4), "▼ 1F", HORIZONTAL_ALIGNMENT_CENTER, st_r.size.x, 9, Color(1.0, 0.86, 0.42))


func _draw_outdoor_legend(r: Rect2, f: Font) -> void:
	var items := [
		ConfigManager.t("map_nav_ferris", MAP_OUTDOOR_FALLBACKS["ferris"]),
		ConfigManager.t("map_nav_south", MAP_OUTDOOR_FALLBACKS["lakes"]),
		ConfigManager.t("map_nav_car", MAP_OUTDOOR_FALLBACKS["race"]),
		ConfigManager.t("map_nav_sky", MAP_OUTDOOR_FALLBACKS["sky"]),
		ConfigManager.t("map_nav_abyss", MAP_OUTDOOR_FALLBACKS["abyss"]),
		ConfigManager.t("map_nav_shared_save", MAP_OUTDOOR_FALLBACKS["saves"]),
	]
	var ly := r.position.y + 46.0
	var line_h := clampf((r.size.y - 54.0) / float(items.size()), 18.0, 28.0)
	for i in range(items.size()):
		var col := Color(0.45, 0.95, 0.68) if i == items.size() - 1 else Color(0.90, 0.93, 0.90)
		draw_string(f, Vector2(r.position.x + 12.0, ly), items[i], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 22.0, 11, col)
		ly += line_h
