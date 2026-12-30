class_name MinigameHost
extends CanvasLayer

signal exit_requested

const GAME_SCRIPTS: Dictionary = {
	"mario": "res://scripts/minigames/games/game_mario.gd",
	"tetris": "res://scripts/minigames/games/game_tetris.gd",
	"snake": "res://scripts/minigames/games/game_snake.gd",
	"bomberman": "res://scripts/minigames/games/game_bomberman.gd",
	"soccer": "res://scripts/minigames/games/game_soccer.gd",
	"arkanoid": "res://scripts/minigames/games/game_arkanoid.gd",
	"arcade": "res://scripts/minigames/games/game_space_arcade.gd",
	"pacman": "res://scripts/minigames/games/game_pacman.gd",
	"tanks": "res://scripts/minigames/games/game_tanks.gd",
	"chess": "res://scripts/minigames/games/game_chess.gd",
	"checkers": "res://scripts/minigames/games/game_checkers.gd",
	"corners": "res://scripts/minigames/games/game_corners.gd",
	"battleship": "res://scripts/minigames/games/game_battleship.gd",
	"durak": "res://scripts/minigames/games/game_durak.gd",
	"blackjack": "res://scripts/minigames/games/game_blackjack.gd",
	"poker": "res://scripts/minigames/games/game_poker.gd",
	"2048": "res://scripts/minigames/games/game_2048.gd",
	"zuma": "res://scripts/minigames/games/game_zuma.gd",
	"puzzle": "res://scripts/minigames/games/game_puzzle.gd",
	"match3": "res://scripts/minigames/games/game_match3.gd",
	"minesweeper": "res://scripts/minigames/games/game_minesweeper.gd",
	"solitaire": "res://scripts/minigames/games/game_solitaire.gd",
	"flappy": "res://scripts/minigames/games/game_flappy.gd",
	"sudoku": "res://scripts/minigames/games/game_sudoku.gd",
	"python3d": "res://scripts/minigames/games/game_python3d.gd",
	"hexa": "res://scripts/minigames/games/game_hexa.gd",
	"sokoban": "res://scripts/minigames/games/game_sokoban.gd",
	"fifteen": "res://scripts/minigames/games/game_fifteen.gd",
	"pong": "res://scripts/minigames/games/game_pong.gd",
	"memory": "res://scripts/minigames/games/game_memory.gd",
	"codelock": "res://scripts/minigames/games/game_codelock.gd",
	"bullscows": "res://scripts/minigames/games/game_bullscows.gd",
	"tictactoe": "res://scripts/minigames/games/game_tictactoe.gd",
	"balda": "res://scripts/minigames/games/game_balda.gd",
	"connect4": "res://scripts/minigames/games/game_connect4.gd",
	"reversi": "res://scripts/minigames/games/game_reversi.gd",
	"billiards": "res://scripts/minigames/games/game_billiards.gd",
	"airhockey": "res://scripts/minigames/games/game_airhockey.gd",
	"asteroids": "res://scripts/minigames/games/game_asteroids.gd",
	"nonogram": "res://scripts/minigames/games/game_nonogram.gd",
	"pipes": "res://scripts/minigames/games/game_pipes.gd",
	"mahjong": "res://scripts/minigames/games/game_mahjong.gd",
	"plumbing": "res://scripts/minigames/games/game_plumbing.gd",
	"volleyball": "res://scripts/minigames/games/game_volleyball.gd",
	"wolfeggs": "res://scripts/minigames/games/game_wolfeggs.gd"
}

var _root_panel: ColorRect
var _title_lbl: Label
var _score_lbl: Label
var _hint_lbl: Label
var _ctrl_badge_lbl: Label
var _ctrl_chips_box: HFlowContainer
var _btn_opponent: Button
var _btn_difficulty: Button
var _btn_help: Button
var _btn_restart: Button
var _btn_exit: Button
var _help_backdrop: ColorRect
var _help_panel: PanelContainer
var _help_title_lbl: Label
var _help_body_lbl: RichTextLabel
var _help_plain_text: String = ""
var _btn_help_close: Button
var _viewport_container: SubViewportContainer
var _subviewport: SubViewport
var _active_game: MinigameBase
var _active_game_id: String = ""
var _joy_emitted: Dictionary = {}
var _vcursor_pos: Vector2 = Vector2(320.0, 200.0)
var _vcursor_vis: bool = false
var _vcursor_lmb: bool = false
var _vcursor_rmb: bool = false
var _vcursor_ctrl: Control


class _VCursorOverlay extends Control:
	var pos_canvas: Vector2 = Vector2(320.0, 200.0)
	func _draw() -> void:
		if size.x <= 1.0 or size.y <= 1.0:
			return
		var p := Vector2(pos_canvas.x / MinigameBase.CANVAS_SIZE.x * size.x, pos_canvas.y / MinigameBase.CANVAS_SIZE.y * size.y)
		draw_circle(p, 9.0, Color(0.0, 0.0, 0.0, 0.55))
		draw_arc(p, 7.5, 0.0, TAU, 20, Color(0.99, 0.85, 0.36, 0.96), 2.2)
		draw_circle(p, 2.2, Color.WHITE)


func _ready() -> void:
	layer = 40
	visible = false
	_build_ui()
	ConfigManager.language_changed.connect(_refresh_language)
	ConfigManager.controls_changed.connect(_refresh_controls)
	ConfigManager.gamepad_changed.connect(_refresh_controls)


func _refresh_controls() -> void:
	if _active_game:
		_apply_active_game_texts(false)


func _format_mg_p1_badge() -> String:
	var u := ConfigManager.get_bind_label("minigame_p1", "up")
	var l := ConfigManager.get_bind_label("minigame_p1", "left")
	var d := ConfigManager.get_bind_label("minigame_p1", "down")
	var r := ConfigManager.get_bind_label("minigame_p1", "right")
	var a := ConfigManager.get_bind_label("minigame_p1", "action")
	return "%s: %s/%s/%s/%s + %s" % [ConfigManager.t("ctrl_p1", "Player 1"), u, l, d, r, a]


func _format_mg_p2_badge() -> String:
	var u := ConfigManager.get_bind_label("minigame_p2", "up")
	var l := ConfigManager.get_bind_label("minigame_p2", "left")
	var d := ConfigManager.get_bind_label("minigame_p2", "down")
	var r := ConfigManager.get_bind_label("minigame_p2", "right")
	var a := ConfigManager.get_bind_label("minigame_p2", "action")
	var aa := ConfigManager.get_bind_label("minigame_p2", "action_alt")
	return "%s: %s/%s/%s/%s + %s / %s" % [ConfigManager.t("ctrl_p2", "Player 2"), u, l, d, r, a, aa]


func _refresh_language() -> void:
	if _btn_help:
		_btn_help.text = ConfigManager.t("mh_help_btn", "❓ Довідка [F1]")
	if _btn_help_close:
		_btn_help_close.text = ConfigManager.t("mh_help_close", "Закрити [F1 / Esc]")
	if _btn_restart:
		_btn_restart.text = ConfigManager.t("mh_restart")
	if _btn_exit:
		_btn_exit.text = ConfigManager.t("mh_exit")
	if _ctrl_badge_lbl:
		_ctrl_badge_lbl.text = ConfigManager.t("mh_ctrl_badge", "КЕРУВАННЯ")
	if _active_game:
		_apply_active_game_texts(true)


func _style_button(btn: Button, bg: Color, border: Color, fg: Color = Color(0.96, 0.98, 1.0)) -> void:
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", fg)
	var mk := func(c: Color, b: Color, w: int) -> StyleBoxFlat:
		var sb := StyleBoxFlat.new()
		sb.bg_color = c
		sb.border_color = b
		sb.set_border_width_all(w)
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 14
		sb.content_margin_right = 14
		sb.content_margin_top = 7
		sb.content_margin_bottom = 7
		return sb
	btn.add_theme_stylebox_override("normal", mk.call(bg, border, 1))
	btn.add_theme_stylebox_override("hover", mk.call(bg.lightened(0.14), border.lightened(0.12), 1))
	btn.add_theme_stylebox_override("pressed", mk.call(bg.darkened(0.16), border, 1))
	btn.add_theme_stylebox_override("focus", mk.call(bg.lightened(0.06), Color(0.98, 0.85, 0.40), 2))


func _sync_opponent_button() -> void:
	if _btn_opponent == null:
		return
	var can_2p := _active_game != null and _active_game.supports_two_player()
	_btn_opponent.visible = can_2p
	if not can_2p:
		return
	if _active_game.is_two_player():
		_btn_opponent.text = "👥 " + ConfigManager.t("mh_opp_human", "З ігроком")
		_style_button(_btn_opponent, Color(0.10, 0.34, 0.32), Color(0.32, 0.86, 0.72), Color(0.90, 1.0, 0.96))
	else:
		_btn_opponent.text = "🤖 " + ConfigManager.t("mh_opp_cpu", "З комп'ютером")
		_style_button(_btn_opponent, Color(0.14, 0.22, 0.36), Color(0.46, 0.70, 0.96), Color(0.92, 0.96, 1.0))


func _sync_difficulty_button() -> void:
	if _btn_difficulty == null:
		return
	var can_diff := _active_game != null and _active_game.supports_difficulty()
	_btn_difficulty.visible = can_diff
	if not can_diff:
		return
	_btn_difficulty.text = "🏆 " + _active_game.get_difficulty_label()
	_style_button(_btn_difficulty, Color(0.14, 0.28, 0.20), Color(0.96, 0.80, 0.28), Color(0.99, 0.94, 0.78))


func _make_key_chip(key_part: String, desc_part: String, accent: Color = Color(0.46, 0.82, 0.98)) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.12, 0.18, 0.95)
	sb.border_color = Color(0.24, 0.32, 0.44, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 9
	sb.content_margin_right = 9
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	pc.add_theme_stylebox_override("panel", sb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 5)
	pc.add_child(hb)

	if key_part != "":
		var kl := Label.new()
		kl.text = key_part
		kl.add_theme_font_size_override("font_size", 13)
		kl.add_theme_color_override("font_color", accent)
		hb.add_child(kl)
	if desc_part != "":
		var dl := Label.new()
		dl.text = desc_part
		dl.add_theme_font_size_override("font_size", 13)
		dl.add_theme_color_override("font_color", Color(0.84, 0.89, 0.94))
		hb.add_child(dl)
	return pc


func _rebuild_ctrl_chips() -> void:
	if _ctrl_chips_box == null:
		return
	for ch in _ctrl_chips_box.get_children():
		ch.queue_free()
	var raw_hint := _hint_lbl.text if _hint_lbl else ""
	for seg in raw_hint.split("|", false):
		var s := seg.strip_edges()
		if s == "":
			continue
		var sep_idx := s.find(" — ")
		if sep_idx > 0:
			var kp := s.substr(0, sep_idx).strip_edges()
			var dp := "— " + s.substr(sep_idx + 3).strip_edges()
			_ctrl_chips_box.add_child(_make_key_chip(kp, dp))
		else:
			_ctrl_chips_box.add_child(_make_key_chip("", s, Color(0.86, 0.90, 0.94)))
	if _active_game != null and _active_game.supports_two_player() and _active_game.is_two_player():
		_ctrl_chips_box.add_child(_make_key_chip(_format_mg_p1_badge(), "", Color(0.45, 0.92, 0.72)))
		_ctrl_chips_box.add_child(_make_key_chip(_format_mg_p2_badge(), "", Color(0.98, 0.76, 0.36)))


func _apply_active_game_texts(update_score: bool) -> void:
	if _active_game == null or _active_game_id == "":
		return
	var g_name := ConfigManager.t("g_" + _active_game_id, _active_game.get_game_title())
	_title_lbl.text = ConfigManager.t("mh_title") % g_name
	if update_score:
		_score_lbl.text = ConfigManager.t("mh_score") % _active_game.score
	var base_hint := ConfigManager.t("mg_hint_" + _active_game_id, _active_game.get_controls_hint())
	if _active_game.supports_two_player() and _active_game.is_two_player():
		_hint_lbl.text = base_hint + " | " + _format_mg_p2_badge()
	else:
		_hint_lbl.text = base_hint
	_sync_opponent_button()
	_sync_difficulty_button()
	_rebuild_ctrl_chips()
	_refresh_help_content()


func _on_two_player_changed(_enabled: bool) -> void:
	_apply_active_game_texts(false)


func _on_difficulty_changed() -> void:
	_sync_difficulty_button()


func _build_ui() -> void:
	_root_panel = ColorRect.new()
	_root_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_panel.color = Color(0.025, 0.035, 0.055, 0.98)
	add_child(_root_panel)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 10)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_root_panel.add_child(margin)
	margin.add_child(vbox)

	# Modern Glassmorphic Top Header Bar
	var top_card := PanelContainer.new()
	var top_sb := StyleBoxFlat.new()
	top_sb.bg_color = Color(0.06, 0.085, 0.135, 0.96)
	top_sb.border_color = Color(0.24, 0.34, 0.50, 0.85)
	top_sb.set_border_width_all(1)
	top_sb.set_corner_radius_all(12)
	top_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	top_sb.shadow_size = 6
	top_sb.content_margin_left = 14
	top_sb.content_margin_right = 14
	top_sb.content_margin_top = 8
	top_sb.content_margin_bottom = 8
	top_card.add_theme_stylebox_override("panel", top_sb)
	vbox.add_child(top_card)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 12)
	top_card.add_child(top_bar)

	var title_pill := PanelContainer.new()
	var tp_sb := StyleBoxFlat.new()
	tp_sb.bg_color = Color(0.11, 0.13, 0.19, 0.95)
	tp_sb.border_color = Color(0.84, 0.66, 0.28, 0.80)
	tp_sb.set_border_width_all(1)
	tp_sb.set_corner_radius_all(8)
	tp_sb.content_margin_left = 12; tp_sb.content_margin_right = 12
	tp_sb.content_margin_top = 5; tp_sb.content_margin_bottom = 5
	title_pill.add_theme_stylebox_override("panel", tp_sb)
	top_bar.add_child(title_pill)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.add_theme_color_override("font_color", Color(0.99, 0.85, 0.40))
	title_pill.add_child(_title_lbl)

	var score_pill := PanelContainer.new()
	score_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sp_sb := StyleBoxFlat.new()
	sp_sb.bg_color = Color(0.035, 0.05, 0.085, 0.85)
	sp_sb.border_color = Color(0.18, 0.26, 0.38, 0.75)
	sp_sb.set_border_width_all(1)
	sp_sb.set_corner_radius_all(8)
	sp_sb.content_margin_left = 12; sp_sb.content_margin_right = 12
	sp_sb.content_margin_top = 5; sp_sb.content_margin_bottom = 5
	score_pill.add_theme_stylebox_override("panel", sp_sb)
	top_bar.add_child(score_pill)

	_score_lbl = Label.new()
	_score_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score_lbl.add_theme_font_size_override("font_size", 19)
	_score_lbl.add_theme_color_override("font_color", Color(0.91, 0.97, 0.93))
	score_pill.add_child(_score_lbl)

	_btn_opponent = Button.new()
	_btn_opponent.visible = false
	_btn_opponent.add_theme_font_size_override("font_size", 15)
	_btn_opponent.pressed.connect(press_opponent_toggle)
	top_bar.add_child(_btn_opponent)

	_btn_difficulty = Button.new()
	_btn_difficulty.visible = false
	_btn_difficulty.add_theme_font_size_override("font_size", 15)
	_btn_difficulty.pressed.connect(press_difficulty_cycle)
	top_bar.add_child(_btn_difficulty)

	_btn_help = Button.new()
	_btn_help.text = ConfigManager.t("mh_help_btn", "❓ Довідка [F1]")
	_btn_help.add_theme_font_size_override("font_size", 15)
	_style_button(_btn_help, Color(0.11, 0.26, 0.44), Color(0.42, 0.82, 0.98))
	_btn_help.pressed.connect(_toggle_help)
	top_bar.add_child(_btn_help)

	_btn_restart = Button.new()
	_btn_restart.text = ConfigManager.t("mh_restart")
	_btn_restart.add_theme_font_size_override("font_size", 15)
	_style_button(_btn_restart, Color(0.16, 0.21, 0.30), Color(0.58, 0.68, 0.80))
	_btn_restart.pressed.connect(func():
		AudioSfx.play_ui_click()
		if _active_game:
			_active_game.reset_game()
	)
	top_bar.add_child(_btn_restart)

	_btn_exit = Button.new()
	_btn_exit.text = ConfigManager.t("mh_exit")
	_btn_exit.add_theme_font_size_override("font_size", 15)
	_style_button(_btn_exit, Color(0.48, 0.13, 0.16), Color(0.94, 0.44, 0.44))
	_btn_exit.pressed.connect(func():
		AudioSfx.play_ui_click()
		exit_requested.emit()
	)
	top_bar.add_child(_btn_exit)

	# Frame container maintaining crisp 16:10 canvas inside ornate golden border
	var aspect := AspectRatioContainer.new()
	aspect.ratio = 1.6
	aspect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	aspect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(aspect)

	var frame_panel := PanelContainer.new()
	var frame_sb := StyleBoxFlat.new()
	frame_sb.bg_color = Color(0.02, 0.02, 0.03)
	frame_sb.border_color = Color(0.86, 0.68, 0.30)
	frame_sb.set_border_width_all(5)
	frame_sb.set_corner_radius_all(10)
	frame_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	frame_sb.shadow_size = 8
	frame_panel.add_theme_stylebox_override("panel", frame_sb)
	aspect.add_child(frame_panel)

	_viewport_container = SubViewportContainer.new()
	_viewport_container.stretch = true
	_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_viewport_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame_panel.add_child(_viewport_container)

	_subviewport = SubViewport.new()
	_subviewport.size = Vector2i(640, 400)
	_subviewport.size_2d_override = Vector2i(640, 400)
	_subviewport.size_2d_override_stretch = true
	_subviewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_viewport_container.add_child(_subviewport)

	_vcursor_ctrl = _VCursorOverlay.new()
	_vcursor_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vcursor_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vcursor_ctrl.visible = false
	frame_panel.add_child(_vcursor_ctrl)

	# Modern Bottom Controls Key-Cap Footer
	var ctrl_card := PanelContainer.new()
	var ctrl_sb := StyleBoxFlat.new()
	ctrl_sb.bg_color = Color(0.055, 0.075, 0.12, 0.95)
	ctrl_sb.border_color = Color(0.20, 0.28, 0.40, 0.85)
	ctrl_sb.set_border_width_all(1)
	ctrl_sb.set_corner_radius_all(10)
	ctrl_sb.content_margin_left = 12
	ctrl_sb.content_margin_right = 12
	ctrl_sb.content_margin_top = 6
	ctrl_sb.content_margin_bottom = 6
	ctrl_card.add_theme_stylebox_override("panel", ctrl_sb)
	vbox.add_child(ctrl_card)

	var ctrl_hb := HBoxContainer.new()
	ctrl_hb.add_theme_constant_override("separation", 10)
	ctrl_card.add_child(ctrl_hb)

	var badge_pc := PanelContainer.new()
	var badge_sb := StyleBoxFlat.new()
	badge_sb.bg_color = Color(0.14, 0.17, 0.24)
	badge_sb.border_color = Color(0.84, 0.68, 0.32, 0.70)
	badge_sb.set_border_width_all(1)
	badge_sb.set_corner_radius_all(6)
	badge_sb.content_margin_left = 8; badge_sb.content_margin_right = 8
	badge_sb.content_margin_top = 4; badge_sb.content_margin_bottom = 4
	badge_pc.add_theme_stylebox_override("panel", badge_sb)
	ctrl_hb.add_child(badge_pc)

	_ctrl_badge_lbl = Label.new()
	_ctrl_badge_lbl.text = ConfigManager.t("mh_ctrl_badge", "КЕРУВАННЯ")
	_ctrl_badge_lbl.add_theme_font_size_override("font_size", 12)
	_ctrl_badge_lbl.add_theme_color_override("font_color", Color(0.96, 0.82, 0.40))
	badge_pc.add_child(_ctrl_badge_lbl)

	_ctrl_chips_box = HFlowContainer.new()
	_ctrl_chips_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ctrl_chips_box.add_theme_constant_override("h_separation", 8)
	_ctrl_chips_box.add_theme_constant_override("v_separation", 4)
	ctrl_hb.add_child(_ctrl_chips_box)

	_hint_lbl = Label.new()
	_hint_lbl.visible = false
	ctrl_hb.add_child(_hint_lbl)

	# Scrollable Detailed Game Help Modal (pauses active minigame while open)
	_help_backdrop = ColorRect.new()
	_help_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_help_backdrop.color = Color(0.0, 0.0, 0.0, 0.68)
	_help_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_help_backdrop.visible = false
	_root_panel.add_child(_help_backdrop)

	_help_panel = PanelContainer.new()
	_help_panel.set_anchors_preset(Control.PRESET_CENTER)
	_help_panel.offset_left = -410
	_help_panel.offset_right = 410
	_help_panel.offset_top = -270
	_help_panel.offset_bottom = 270
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color(0.055, 0.08, 0.125, 0.98)
	hsb.border_color = Color(0.90, 0.74, 0.34)
	hsb.set_border_width_all(2)
	hsb.set_corner_radius_all(12)
	hsb.shadow_color = Color(0.0, 0.0, 0.0, 0.6)
	hsb.shadow_size = 12
	hsb.content_margin_left = 24; hsb.content_margin_right = 24
	hsb.content_margin_top = 18; hsb.content_margin_bottom = 18
	_help_panel.add_theme_stylebox_override("panel", hsb)
	_help_backdrop.add_child(_help_panel)

	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 12)
	_help_panel.add_child(hv)

	_help_title_lbl = Label.new()
	_help_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_help_title_lbl.add_theme_font_size_override("font_size", 22)
	_help_title_lbl.add_theme_color_override("font_color", Color(0.99, 0.86, 0.38))
	hv.add_child(_help_title_lbl)

	hv.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hv.add_child(scroll)

	_help_body_lbl = RichTextLabel.new()
	_help_body_lbl.bbcode_enabled = true
	_help_body_lbl.fit_content = true
	_help_body_lbl.selection_enabled = true
	_help_body_lbl.scroll_active = false
	_help_body_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_help_body_lbl.add_theme_font_size_override("normal_font_size", 16)
	_help_body_lbl.add_theme_font_size_override("bold_font_size", 16)
	_help_body_lbl.add_theme_color_override("default_color", Color(0.92, 0.96, 0.98))
	_help_body_lbl.add_theme_constant_override("line_separation", 4)
	scroll.add_child(_help_body_lbl)

	_btn_help_close = Button.new()
	_btn_help_close.text = ConfigManager.t("mh_help_close", "Закрити [F1 / Esc]")
	_btn_help_close.add_theme_font_size_override("font_size", 16)
	_style_button(_btn_help_close, Color(0.14, 0.25, 0.40), Color(0.45, 0.78, 0.96))
	_btn_help_close.pressed.connect(func():
		AudioSfx.play_ui_click()
		_set_help_open(false)
	)
	hv.add_child(_btn_help_close)


func _format_help_bbcode(plain: String) -> String:
	var lines := plain.split("\n")
	var out: PackedStringArray = []
	for raw_line in lines:
		var line := raw_line.replace("[", "[lb]")
		var trimmed := line.strip_edges()
		if trimmed == "":
			out.append("")
		elif trimmed.ends_with(":") or trimmed.ends_with("："):
			out.append("[color=#fcd34d][b]%s[/b][/color]" % line)
		elif trimmed.begins_with("•"):
			out.append("[color=#f59e0b][b]•[/b][/color]" + line.substr(line.find("•") + 1))
		else:
			var colon_idx := line.find(": ")
			if colon_idx <= 0:
				colon_idx = line.find("：")
			if colon_idx > 0 and colon_idx <= 34:
				var prefix := line.substr(0, colon_idx)
				if prefix.to_upper() == prefix:
					var rest := line.substr(colon_idx)
					out.append("[color=#7dd3fc][b]%s[/b][/color]%s" % [prefix, rest])
					continue
			out.append(line)
	return "\n".join(out)


func _refresh_help_content() -> void:
	if _active_game == null or _active_game_id == "":
		return
	var g_name := ConfigManager.t("g_" + _active_game_id, _active_game.get_game_title())
	if _help_title_lbl:
		_help_title_lbl.text = ConfigManager.t("mh_help_title", "📖 ДОВІДКА: %s") % g_name
	var raw_help := ConfigManager.t("mg_help_" + _active_game_id, _active_game.get_controls_hint())
	var plain := raw_help.replace("\\n", "\n")
	if _active_game.supports_two_player():
		plain += "\n\n%s:\n• %s" % [
			ConfigManager.t("mh_help_2p", "ГРА УДВОХ НА ОДНОМУ ПК (2P)"),
			ConfigManager.t("mh_help_2p_body", "Увімкніть «З ігроком» у верхній панелі: Гравець 1 — WASD + Пробіл, Гравець 2 — Стрілки + Правий Ctrl або Num 0 (лівий Ctrl не діє).")
		]
	_help_plain_text = plain
	if _help_body_lbl:
		_help_body_lbl.text = _format_help_bbcode(plain)


func press_opponent_toggle() -> void:
	if _active_game == null or not _active_game.supports_two_player():
		return
	AudioSfx.play_ui_click()
	_active_game.set_two_player(not _active_game.is_two_player())


func is_opponent_toggle_visible() -> bool:
	return _btn_opponent != null and _btn_opponent.visible


func get_opponent_button_text() -> String:
	return _btn_opponent.text if _btn_opponent else ""


func press_difficulty_cycle() -> void:
	if _active_game == null or not _active_game.supports_difficulty():
		return
	_active_game.cycle_difficulty()


func is_difficulty_button_visible() -> bool:
	return _btn_difficulty != null and _btn_difficulty.visible


func get_difficulty_button_text() -> String:
	return _btn_difficulty.text if _btn_difficulty else ""


func get_controls_bar_text() -> String:
	return _hint_lbl.text if _hint_lbl else ""


func _set_help_open(opened: bool) -> void:
	if _help_backdrop == null:
		return
	_help_backdrop.visible = opened
	if opened:
		_refresh_help_content()


func _toggle_help() -> void:
	if not is_active():
		return
	AudioSfx.play_ui_click()
	_set_help_open(not is_help_open())


func is_help_open() -> bool:
	return _help_backdrop != null and _help_backdrop.visible


func get_help_text() -> String:
	return _help_plain_text


func open_game(game_id: String) -> bool:
	if not GAME_SCRIPTS.has(game_id):
		return false
	close_game()

	var script_res := load(str(GAME_SCRIPTS[game_id])) as GDScript
	if script_res == null:
		return false
	var inst := script_res.new() as MinigameBase
	if inst == null:
		return false

	_active_game = inst
	_active_game_id = game_id
	_active_game.custom_minimum_size = MinigameBase.CANVAS_SIZE
	_active_game.size = MinigameBase.CANVAS_SIZE
	_subviewport.add_child(_active_game)
	_active_game.score_changed.connect(func(s: int):
		if _active_game == inst and is_instance_valid(_score_lbl):
			_score_lbl.text = ConfigManager.t("mh_score") % s
	)
	_active_game.status_changed.connect(func(t: String):
		if _active_game == inst and is_instance_valid(_score_lbl) and t != "":
			_score_lbl.text = ConfigManager.t("mh_score_status") % [inst.score, t]
	)
	_active_game.two_player_changed.connect(_on_two_player_changed)
	_active_game.difficulty_changed.connect(_on_difficulty_changed)
	_active_game.reset_game()
	var saved_state := ConfigManager.load_minigame_state(game_id)
	var restored_status := false
	if not saved_state.is_empty():
		var cb := func(t: String):
			if t != "":
				restored_status = true
		_active_game.status_changed.connect(cb)
		_active_game.import_state(saved_state)
		if _active_game.status_changed.is_connected(cb):
			_active_game.status_changed.disconnect(cb)

	_apply_active_game_texts(not restored_status)
	_set_help_open(false)

	visible = true
	_root_panel.modulate.a = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var rm := ShaderMaterial.new()
	rm.shader = load("res://shaders/minigame_reveal.gdshader") as Shader
	rm.set_shader_parameter("reveal", 0.25)
	_viewport_container.material = rm
	var tw := create_tween()
	tw.tween_method(func(v: float):
		if is_instance_valid(_viewport_container) and _viewport_container.material == rm:
			rm.set_shader_parameter("reveal", v)
	, 0.25, 1.0, 0.50)
	tw.finished.connect(func():
		if is_instance_valid(_viewport_container):
			_viewport_container.material = null
	)
	return true


func _save_active_game() -> void:
	if _active_game == null or _active_game_id == "":
		return
	var st := _active_game.export_state()
	if st.is_empty():
		ConfigManager.clear_minigame_state(_active_game_id)
	else:
		ConfigManager.save_minigame_state(_active_game_id, st)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		_save_active_game()


func _exit_tree() -> void:
	if ConfigManager.language_changed.is_connected(_refresh_language):
		ConfigManager.language_changed.disconnect(_refresh_language)
	if ConfigManager.controls_changed.is_connected(_refresh_controls):
		ConfigManager.controls_changed.disconnect(_refresh_controls)
	if ConfigManager.gamepad_changed.is_connected(_refresh_controls):
		ConfigManager.gamepad_changed.disconnect(_refresh_controls)
	_save_active_game()
	_active_game_id = ""


func _clear_joy_state() -> void:
	if _active_game != null:
		for jk: String in _joy_emitted.keys():
			if bool(_joy_emitted[jk]):
				var p := jk.split(".")
				if p.size() == 2:
					_emit_joy_key(p[0], p[1], false)
		if _vcursor_lmb:
			_emit_vcursor_btn(MOUSE_BUTTON_LEFT, false)
		if _vcursor_rmb:
			_emit_vcursor_btn(MOUSE_BUTTON_RIGHT, false)
	_joy_emitted.clear()
	_vcursor_lmb = false
	_vcursor_rmb = false
	_vcursor_vis = false
	if _vcursor_ctrl:
		_vcursor_ctrl.visible = false


func _emit_joy_key(scope: String, act: String, pressed: bool) -> void:
	if _active_game == null:
		return
	var bind := ConfigManager.get_bind(scope, act)
	var raw := ConfigManager.raw_keycode(bind)
	if raw <= 0:
		return
	var ev := InputEventKey.new()
	ev.physical_keycode = raw
	ev.keycode = raw
	ev.pressed = pressed
	ev.location = KEY_LOCATION_RIGHT if ConfigManager.is_right_mod(bind) else KEY_LOCATION_LEFT if (raw == KEY_CTRL or raw == KEY_SHIFT or raw == KEY_ALT) else KEY_LOCATION_UNSPECIFIED
	_active_game.handle_input_event(ev)


func _emit_vcursor_motion() -> void:
	if _active_game == null:
		return
	var mev := InputEventMouseMotion.new()
	mev.position = _vcursor_pos
	_active_game.handle_input_event(mev)


func _emit_vcursor_btn(btn_idx: MouseButton, pressed: bool) -> void:
	if _active_game == null:
		return
	var mb := InputEventMouseButton.new()
	mb.button_index = btn_idx
	mb.pressed = pressed
	mb.position = _vcursor_pos
	_active_game.handle_input_event(mb)


func _poll_minigame_gamepads(delta: float) -> void:
	if _active_game == null:
		return
	var scopes := [["minigame_p1", "p1"], ["minigame_p2", "p2"]]
	var acts := ["up", "down", "left", "right", "action", "action_alt"]
	for pair in scopes:
		var sc: String = pair[0]
		var slot: String = pair[1]
		for act: String in acts:
			var jk := sc + "." + act
			var now := ConfigManager.is_joy_action_held(sc, act, slot)
			var prev := bool(_joy_emitted.get(jk, false))
			if now != prev:
				_joy_emitted[jk] = now
				_emit_joy_key(sc, act, now)
	# Virtual mouse cursor via P1 right stick (R3/RB = left click, LB = right click)
	var rs := ConfigManager.get_joy_right_stick("p1")
	if rs.length_squared() > 0.001:
		_vcursor_vis = true
		var spd := 280.0 * (float(ConfigManager.gamepad.get("look_sens", 2.4)) / 2.4)
		_vcursor_pos = Vector2(
			clampf(_vcursor_pos.x + rs.x * spd * delta, 0.0, MinigameBase.CANVAS_SIZE.x),
			clampf(_vcursor_pos.y + rs.y * spd * delta, 0.0, MinigameBase.CANVAS_SIZE.y)
		)
		if _vcursor_ctrl:
			_vcursor_ctrl.visible = true
			(_vcursor_ctrl as _VCursorOverlay).pos_canvas = _vcursor_pos
			_vcursor_ctrl.queue_redraw()
		_emit_vcursor_motion()
	if _vcursor_vis:
		var p1_dev := ConfigManager.resolve_joy_device("p1")
		var lmb_now := ConfigManager.is_joy_bind_active("btn:%d" % JOY_BUTTON_RIGHT_STICK, p1_dev) or ConfigManager.is_joy_bind_active("btn:%d" % JOY_BUTTON_RIGHT_SHOULDER, p1_dev)
		var rmb_now := ConfigManager.is_joy_bind_active("btn:%d" % JOY_BUTTON_LEFT_SHOULDER, p1_dev)
		if lmb_now != _vcursor_lmb:
			_vcursor_lmb = lmb_now
			_emit_vcursor_btn(MOUSE_BUTTON_LEFT, lmb_now)
		if rmb_now != _vcursor_rmb:
			_vcursor_rmb = rmb_now
			_emit_vcursor_btn(MOUSE_BUTTON_RIGHT, rmb_now)


func close_game() -> void:
	_clear_joy_state()
	_set_help_open(false)
	if _active_game:
		if _active_game.two_player_changed.is_connected(_on_two_player_changed):
			_active_game.two_player_changed.disconnect(_on_two_player_changed)
		if _active_game.difficulty_changed.is_connected(_on_difficulty_changed):
			_active_game.difficulty_changed.disconnect(_on_difficulty_changed)
		_save_active_game()
		_active_game.queue_free()
		_active_game = null
	_active_game_id = ""
	if _btn_opponent:
		_btn_opponent.visible = false
	if _btn_difficulty:
		_btn_difficulty.visible = false
	visible = false


func is_active() -> bool:
	return visible and _active_game != null


func get_active_game() -> MinigameBase:
	return _active_game


func _input(event: InputEvent) -> void:
	if not is_active():
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			if k.physical_keycode == KEY_F1 or k.keycode == KEY_F1:
				get_viewport().set_input_as_handled()
				_toggle_help()
				return
			if k.physical_keycode == KEY_ESCAPE or k.keycode == KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				if is_help_open():
					AudioSfx.play_ui_click()
					_set_help_open(false)
				else:
					exit_requested.emit()
				return
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if jb.pressed:
			var p1_dev := ConfigManager.resolve_joy_device("p1")
			if p1_dev == -1 or jb.device == p1_dev:
				if jb.button_index == JOY_BUTTON_BACK:
					get_viewport().set_input_as_handled()
					_toggle_help()
					return
				if jb.button_index == JOY_BUTTON_START:
					get_viewport().set_input_as_handled()
					if is_help_open():
						AudioSfx.play_ui_click()
						_set_help_open(false)
					else:
						exit_requested.emit()
					return
	if is_help_open():
		return
	if event is InputEventMouse:
		if _vcursor_vis:
			_vcursor_vis = false
			if _vcursor_ctrl: _vcursor_ctrl.visible = false
		var rect := _viewport_container.get_global_rect()
		if rect.size.x > 0.0 and rect.size.y > 0.0:
			var mpos := (event as InputEventMouse).position
			var is_release := (event is InputEventMouseButton and not (event as InputEventMouseButton).pressed)
			if rect.has_point(mpos) or is_release or (event is InputEventMouseMotion):
				var mev := event.duplicate() as InputEventMouse
				var scaled := (mpos - rect.position) / rect.size * MinigameBase.CANVAS_SIZE
				mev.position = Vector2(clampf(scaled.x, 0.0, MinigameBase.CANVAS_SIZE.x), clampf(scaled.y, 0.0, MinigameBase.CANVAS_SIZE.y))
				_active_game.handle_input_event(mev)
		return
	_active_game.handle_input_event(event)


func _process(delta: float) -> void:
	if is_active() and not is_help_open():
		_poll_minigame_gamepads(delta)
		_active_game.step_game(delta)
